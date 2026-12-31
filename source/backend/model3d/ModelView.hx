package backend.model3d;

#if cpp
import backend.model3d.Model3D.ModelChunk;
import haxe.io.Bytes;
import openfl.display.BitmapData;
import openfl.display3D.Context3D;
import openfl.display3D.IndexBuffer3D;
import openfl.display3D.Program3D;
import openfl.display3D.VertexBuffer3D;
import openfl.display3D.textures.RectangleTexture;
import openfl.geom.Matrix3D;
import openfl.Lib;
import openfl.Vector;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;

/** Draws a model on a transparent image, which can be used by a sprite. **/
class ModelView
{
	public var model(default, null):Model3D;
	public var bitmap(default, null):BitmapData;
	public var width(default, null):Int;
	public var height(default, null):Int;

	/** Pixels from the top of the image to the ground, and how many of them make a meter **/
	public var groundY:Float;
	public var pixelsPerMeter:Float;

	/** Meters, moves the camera to the side **/
	public var centerX:Float = 0;
	/** Draws only these triangles of each chunk (`null` skips it), used for the icons. They get disposed with this. **/
	public var onlyIndices:Array<IndexBuffer3D> = null;

	/** Degrees. The yaw goes on top of the others, it's where the model is facing. **/
	public var yaw:Float = 0;
	public var cameraPitch:Float = 4;
	/** Meters, lower values exaggerate the perspective **/
	public var cameraDistance:Float = 8;

	public var ambient:Float = 0.62;
	public var light:Float = 0.55;
	public var rim:Float = 0.35;
	public var brightness:Float = 1;
	public var lightDirection:Vec = new Vec(-0.45, 0.6, 0.75);
	/** Red, green, blue and how strong it is **/
	public var tint:Array<Float> = [1, 1, 1, 0];
	/** From 0 to 1. Makes everything almost black, except for the eyes. **/
	public var darkness:Float = 0;
	/** Names of the meshes or materials that glow in the dark, `null` finds the eyes **/
	public var glowing:Array<String> = null;

	/** Another model that this one is on top of. It always looks at the front. **/
	var seat:Model3D = null;
	var seatNodes:Bytes;
	var seatMorphs:Bytes;
	var seatScale:Float = 1;
	var seatHeight:Float = 0;
	/** Nodes of the seat that move with the bass of the music, their names have "cone" **/
	var cones:Array<Int> = [];
	public var beat:Float = 0;

	/** Names of meshes or materials that shouldn't be drawn **/
	public var hidden:Array<String> = [];

	/** 7 floats per node (rotation from the rest pose, position), and one for every morph **/
	public var nodeData:Bytes;
	public var morphData:Bytes;

	static var program:Program3D;
	static var resolveProgram:Program3D;
	static var pixelProgram:Program3D;
	static var quad:VertexBuffer3D;
	static var quadIndices:IndexBuffer3D;

	// Reused on every frame, check MathPool
	var pool:MathPool = new MathPool();
	var viewValues:Matrix3D = new Matrix3D();
	var projectionValues:Matrix3D = new Matrix3D();
	var params:Matrix3D = new Matrix3D();

	/** Turns the image into blocks of this size, in pixels. 0 draws it normally. **/
	public var pixelSize(default, set):Float = 0;
	var smooth:Bool;
	/** How many times bigger the model gets drawn before reducing it **/
	var samples:Float;
	/** Nothing on it moves, so the vertices only have to be calculated once **/
	public var still:Bool = false;
	/** Where the seat is looking **/
	public var seatYaw:Float = 0;

	var target:RectangleTexture;
	var bigTarget:RectangleTexture;

	public function new(model:Model3D, width:Int, height:Int, smooth:Bool = true, samples:Float = 2)
	{
		this.model = model;
		this.width = width;
		this.height = height;

		// Always at least one, native code can't get a pointer to nothing
		nodeData = Bytes.alloc((model.nodes.length + 1) * 28);
		morphData = Bytes.alloc((model.morphs.length + 1) * 4);
		for (i => pos in model.positions) setNode(i, new Quat(), pos);
		for (i => value in model.morphDefaults) morphData.setFloat(i * 4, value);

		var context:Context3D = Lib.current.stage.context3D;
		target = context.createRectangleTexture(width, height, BGRA, true);
		this.smooth = smooth;
		this.samples = samples;
		createBigTarget();
		bitmap = BitmapData.fromTexture(target);
	}

	/** The model gets drawn on this one first, and then it's reduced **/
	function createBigTarget()
	{
		if (bigTarget != null) bigTarget.dispose();
		bigTarget = null;
		var scale:Float = pixelSize > 0 ? 4 / pixelSize : (smooth ? samples : 0); // Each block has 4x4 pixels of it
		if (scale > 0) bigTarget = Lib.current.stage.context3D.createRectangleTexture(Math.ceil(width * scale), Math.ceil(height * scale), BGRA, true);
	}

	function set_pixelSize(value:Float):Float
	{
		if (value <= 1) value = 0;
		if (value == pixelSize) return value;
		pixelSize = value;
		if (target != null) createBigTarget();
		return value;
	}

	/** `height` is in meters. The model gets released with this. **/
	public function setSeat(seat:Model3D, height:Float)
	{
		this.seat = seat;
		var top:Float = 0.0001;
		for (chunk in seat.chunks) top = Math.max(top, NativeModel.chunkBounds(seat.id, chunk.id, 1, 1));
		seatHeight = height;
		seatScale = height / top;
		seatNodes = Bytes.alloc((seat.nodes.length + 1) * 28);
		seatMorphs = Bytes.alloc((seat.morphs.length + 1) * 4);
		for (i => value in seat.morphDefaults) seatMorphs.setFloat(i * 4, value);
		cones = [for (i => name in seat.nodes) if (~/cone/i.match(name)) i];
	}

	function moveSeat()
	{
		var level:Float = MusicLevel.get();
		var push:Float = level < 0 ? AnimationSet3D.down(beat) : level;
		for (i => pos in seat.positions)
			writeNode(seatNodes, i, new Quat(), cones.contains(i) ? pos.add(new Vec(0, 0, push * 0.07 / seatScale * seatHeight)) : pos);
	}

	public inline function setNode(i:Int, rotation:Quat, pos:Vec)
		writeNode(nodeData, i, rotation, pos);

	static function writeNode(nodeData:Bytes, i:Int, rotation:Quat, pos:Vec)
	{
		var at:Int = i * 28;
		nodeData.setFloat(at, rotation.x);
		nodeData.setFloat(at + 4, rotation.y);
		nodeData.setFloat(at + 8, rotation.z);
		nodeData.setFloat(at + 12, rotation.w);
		nodeData.setFloat(at + 16, pos.x);
		nodeData.setFloat(at + 20, pos.y);
		nodeData.setFloat(at + 24, pos.z);
	}

	public function isHidden(chunk:ModelChunk):Bool
		return hidden.contains(chunk.mesh) || hidden.contains(chunk.material);

	static final EYES:EReg = ~/eye|iris|pupil|sclera/i;
	static final NOT_EYES:EReg = ~/brow|lash|lid|shadow|liner|glass|wear/i;

	public function isGlowing(chunk:ModelChunk):Bool
	{
		if (glowing != null) return glowing.contains(chunk.mesh) || glowing.contains(chunk.material);
		for (name in [chunk.material, chunk.mesh])
			if (EYES.match(name) && !NOT_EYES.match(name)) return true;
		return false;
	}

	/** `readInto` gets the pixels as RGBA, from the top **/
	public function render(?readInto:Bytes)
	{
		if (target == null) return;

		var context:Context3D = Lib.current.stage.context3D;
		model.upload(context);
		if (seat != null) seat.upload(context);
		createPrograms(context);

		keepState(context, function()
		{
			context.setRenderToTexture(bigTarget != null ? bigTarget : target, true);
			context.setDepthTest(true, LESS_EQUAL);
			context.clear(0, 0, 0, 0, 1, 0);
			drawModel(context);

			if (bigTarget != null)
			{
				var resolveProgram:Program3D = pixelSize > 0 ? pixelProgram : ModelView.resolveProgram;
				context.setProgram(resolveProgram);
				if (pixelSize > 0)
					context.setProgramConstantsFromMatrix(FRAGMENT, resolveProgram.getConstantIndex('u_params'),
						fill(params, width / pixelSize, height / pixelSize, 14, 0.45, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0));
				drawImage(context, resolveProgram, bigTarget, target);
			}

			if (readInto != null)
				@:privateAccess context.gl.readPixels(0, 0, width, height, context.gl.RGBA, context.gl.UNSIGNED_BYTE, new lime.utils.UInt8Array(readInto));
		});
	}

	/** Saves how the model looks right now on another texture, which has to be the same size **/
	public function copyTo(other:RectangleTexture)
	{
		if (target == null) return;

		var context:Context3D = Lib.current.stage.context3D;
		createPrograms(context);
		keepState(context, function()
		{
			context.setProgram(resolveProgram);
			drawImage(context, resolveProgram, target, other);
		});
	}

	/** Uses the whole image, the program should already be set **/
	static function drawImage(context:Context3D, program:Program3D, from:RectangleTexture, to:RectangleTexture)
	{
		context.setRenderToTexture(to, false);
		context.setDepthTest(false, ALWAYS);
		context.clear(0, 0, 0, 0, 1, 0);
		var sampler:Int = program.getConstantIndex('u_texture');
		context.setTextureAt(0, from);
		context.setSamplerStateAt(0, CLAMP, LINEAR, MIPNONE);
		@:privateAccess context.__flushGLProgram();
		@:privateAccess context.gl.uniform1i(cast sampler, 0);
		var position:Int = program.getAttributeIndex('a_position');
		context.setVertexBufferAt(position, quad, 0, FLOAT_2);
		context.drawTriangles(quadIndices);
		context.setVertexBufferAt(position, null);
	}

	static function keepState(context:Context3D, draw:Void->Void)
	{
		@:privateAccess
		{
			// OpenFL remembers these while drawing the rest of the game, so they have to stay like they were
			var state = context.__state;
			var lastProgram = state.program;
			var lastShader = state.shader;
			var lastTarget = state.renderToTexture;
			var lastDepthStencil = state.renderToTextureDepthStencil;
			var lastAntiAlias = state.renderToTextureAntiAlias;
			var lastSurface = state.renderToTextureSurfaceSelector;
			var lastCulling = state.culling;
			var lastDepthMask = state.depthMask;
			var lastCompare = state.depthCompareMode;
			var lastScissor = state.scissorEnabled;
			var lastBlend = [state.blendSourceRGBFactor, state.blendDestinationRGBFactor, state.blendSourceAlphaFactor, state.blendDestinationAlphaFactor];
			var lastTexture = state.textures[0];

			state.scissorEnabled = false;
			context.setCulling(NONE);
			context.setBlendFactors(ONE, ZERO);

			draw();

			context.setTextureAt(0, lastTexture);
			context.setProgram(lastProgram);
			state.shader = lastShader;
			state.renderToTexture = lastTarget;
			state.renderToTextureDepthStencil = lastDepthStencil;
			state.renderToTextureAntiAlias = lastAntiAlias;
			state.renderToTextureSurfaceSelector = lastSurface;
			state.scissorEnabled = lastScissor;
			context.setCulling(lastCulling);
			context.setDepthTest(lastDepthMask, lastCompare);
			context.setBlendFactorsSeparate(lastBlend[0], lastBlend[1], lastBlend[2], lastBlend[3]);
		}
	}

	function drawModel(context:Context3D)
	{
		context.setProgram(program);
		pool.begin();

		var position:Int = program.getAttributeIndex('a_position');
		var normal:Int = program.getAttributeIndex('a_normal');
		var uv:Int = program.getAttributeIndex('a_uv');
		var paramsIndex:Int = program.getConstantIndex('u_params');

		context.setProgramConstantsFromMatrix(VERTEX, program.getConstantIndex('u_view'), viewMatrix(yaw, seatHeight, 1));
		context.setProgramConstantsFromMatrix(VERTEX, program.getConstantIndex('u_projection'), projectionMatrix());
		@:privateAccess context.gl.uniform1i(cast program.getConstantIndex('u_texture'), 0);

		var dir:Vec = lightDirection.normalized();
		drawChunks(context, model, nodeData, morphData, position, normal, uv, paramsIndex, dir);
		if (seat != null)
		{
			moveSeat();
			context.setProgramConstantsFromMatrix(VERTEX, program.getConstantIndex('u_view'), viewMatrix(seatYaw, 0, seatScale));
			drawChunks(context, seat, seatNodes, seatMorphs, position, normal, uv, paramsIndex, dir);
		}
		context.setVertexBufferAt(position, null);
		context.setVertexBufferAt(normal, null);
		context.setVertexBufferAt(uv, null);
		MathPool.end();
	}

	function drawChunks(context:Context3D, model:Model3D, nodes:Bytes, morphs:Bytes, position:Int, normal:Int, uv:Int, paramsIndex:Int, dir:Vec)
	{
		for (chunk in model.chunks)
		{
			if (isHidden(chunk)) continue;
			var indices:IndexBuffer3D = onlyIndices != null ? onlyIndices[chunk.id] : chunk.indices;
			if (indices == null) continue;

			if (!still || chunk.owner != this)
			{
				NativeModel.skin(model.id, chunk.id, nodes, morphs, chunk.data);
				chunk.vertices.uploadFromTypedArray(chunk.view);
				chunk.owner = this;
			}

			var texture:RectangleTexture = chunk.texture >= 0 ? model.textures[chunk.texture] : null;
			context.setTextureAt(0, texture);
			context.setSamplerStateAt(0, REPEAT, LINEAR, MIPLINEAR);
			context.setProgramConstantsFromMatrix(FRAGMENT, paramsIndex, fill(params,
				chunk.color[0] * brightness, chunk.color[1] * brightness, chunk.color[2] * brightness, texture != null ? 1.0 : 0.0,
				dir.x, dir.y, dir.z, ambient,
				tint[0], tint[1], tint[2], tint[3],
				light, rim, darkness, darkness > 0 && isGlowing(chunk) ? 1.0 : 0.0
			));

			context.setVertexBufferAt(position, chunk.vertices, 0, FLOAT_3);
			context.setVertexBufferAt(normal, chunk.vertices, 3, FLOAT_3);
			context.setVertexBufferAt(uv, chunk.vertices, 6, FLOAT_2);
			context.drawTriangles(indices);
		}
	}

	/** Changes a matrix without creating another one **/
	static function fill(matrix:Matrix3D, a:Float, b:Float, c:Float, d:Float, e:Float, f:Float, g:Float, h:Float, i:Float, j:Float, k:Float, l:Float,
			m:Float, n:Float, o:Float, p:Float):Matrix3D
	{
		var v:Vector<Float> = matrix.rawData;
		v[0] = a; v[1] = b; v[2] = c; v[3] = d;
		v[4] = e; v[5] = f; v[6] = g; v[7] = h;
		v[8] = i; v[9] = j; v[10] = k; v[11] = l;
		v[12] = m; v[13] = n; v[14] = o; v[15] = p;
		return matrix;
	}

	/** Where a point of the model is on the image **/
	public function project(point:Vec):{x:Float, y:Float}
	{
		var m:Vector<Float> = viewMatrix(yaw, seatHeight, 1).rawData;
		var x:Float = m[0] * point.x + m[4] * point.y + m[8] * point.z + m[12];
		var y:Float = m[1] * point.x + m[5] * point.y + m[9] * point.z + m[13];
		var z:Float = m[2] * point.x + m[6] * point.y + m[10] * point.z + m[14];
		var scale:Float = cameraDistance * pixelsPerMeter / -z;
		return {x: width / 2 + x * scale, y: height / 2 - y * scale};
	}

	/** Column by column. The camera looks at the point of the model that's on the center of the image. **/
	function viewMatrix(yaw:Float, lift:Float, scale:Float):Matrix3D
	{
		var centerY:Float = (groundY - height / 2) / pixelsPerMeter - lift;
		var q:Quat = Quat.euler(cameraPitch, 0, 0) * Quat.euler(0, yaw, 0);
		var x:Vec = q.rotate(new Vec(1, 0, 0));
		var y:Vec = q.rotate(new Vec(0, 1, 0));
		var z:Vec = q.rotate(new Vec(0, 0, 1));
		return fill(viewValues,
			x.x * scale, x.y * scale, x.z * scale, 0,
			y.x * scale, y.y * scale, y.z * scale, 0,
			z.x * scale, z.y * scale, z.z * scale, 0,
			-y.x * centerY - centerX, -y.y * centerY, -y.z * centerY - cameraDistance, 1
		);
	}

	function projectionMatrix():Matrix3D
	{
		var near:Float = cameraDistance * 0.1;
		var far:Float = cameraDistance * 4;
		var sx:Float = cameraDistance * pixelsPerMeter / (width / 2);
		var sy:Float = -cameraDistance * pixelsPerMeter / (height / 2); // Images are stored upside down
		return fill(projectionValues,
			sx, 0, 0, 0,
			0, sy, 0, 0,
			0, 0, -(far + near) / (far - near), -1,
			0, 0, -2 * far * near / (far - near), 0
		);
	}

	static function createPrograms(context:Context3D)
	{
		if (program != null) return;

		program = context.createProgram(GLSL);
		program.uploadSources('
			attribute vec3 a_position;
			attribute vec3 a_normal;
			attribute vec2 a_uv;
			uniform mat4 u_view;
			uniform mat4 u_projection;
			varying vec3 v_normal;
			varying vec3 v_position;
			varying vec2 v_uv;
			void main() {
				vec4 pos = u_view * vec4(a_position, 1.0);
				v_position = pos.xyz;
				v_normal = (u_view * vec4(a_normal, 0.0)).xyz;
				v_uv = a_uv;
				gl_Position = u_projection * pos;
			}
		', '
			uniform sampler2D u_texture;
			uniform mat4 u_params;
			varying vec3 v_normal;
			varying vec3 v_position;
			varying vec2 v_uv;
			void main() {
				vec4 color = vec4(u_params[0].rgb, 1.0);
				if (u_params[0].a > 0.5) {
					vec4 tex = texture2D(u_texture, v_uv);
					if (tex.a < 0.5) discard;
					color.rgb *= tex.rgb / tex.a;
				}
				vec3 toCamera = normalize(-v_position);
				vec3 normal = normalize(v_normal);
				if (dot(normal, toCamera) < 0.0) normal = -normal;
				float light = dot(normal, u_params[1].xyz) * 0.5 + 0.5;
				light = smoothstep(0.2, 0.9, light);
				float rim = pow(1.0 - max(dot(normal, toCamera), 0.0), 3.0) * (0.35 + 0.65 * light);
				vec3 base = color.rgb;
				color.rgb *= u_params[1].w + u_params[3].x * light;
				color.rgb += (color.rgb * 1.5 + 0.12) * rim * u_params[3].y;
				color.rgb = mix(color.rgb, color.rgb * u_params[2].rgb, u_params[2].a);
				if (u_params[3].z > 0.0) {
					// The same colors as the dark versions of the main characters
					float value = max(base.r, max(base.g, base.b));
					vec3 dark;
					if (u_params[3].w > 0.5) {
						float saturation = (value - min(base.r, min(base.g, base.b))) / max(value, 0.001);
						vec3 own = base / max(value, 0.001) * pow(value, 0.45);
						dark = mix(vec3(0.45, 0.6, 0.86) * value, own, smoothstep(0.1, 0.5, saturation));
					}
					else {
						float grey = dot(color.rgb, vec3(0.3, 0.59, 0.11));
						dark = vec3(0.006, 0.006, 0.02) + vec3(0.035, 0.04, 0.075) * grey + vec3(0.02, 0.07, 0.12) * rim;
					}
					color.rgb = mix(color.rgb, dark, u_params[3].z);
				}
				gl_FragColor = vec4(clamp(color.rgb, 0.0, 1.0), 1.0);
			}
		');

		var wholeImage:String = '
			attribute vec2 a_position;
			varying vec2 v_uv;
			void main() {
				v_uv = a_position * 0.5 + 0.5;
				gl_Position = vec4(a_position, 0.0, 1.0);
			}
		';
		resolveProgram = context.createProgram(GLSL);
		resolveProgram.uploadSources(wholeImage, '
			uniform sampler2D u_texture;
			varying vec2 v_uv;
			void main() {
				gl_FragColor = texture2D(u_texture, v_uv);
			}
		');

		// Has the average color of each block, less shades, and a dark outline like the pixel characters
		pixelProgram = context.createProgram(GLSL);
		pixelProgram.uploadSources(wholeImage, '
			uniform sampler2D u_texture;
			uniform mat4 u_params;
			varying vec2 v_uv;
			void main() {
				vec2 cells = u_params[0].xy;
				vec2 size = 1.0 / cells;
				vec2 uv = (floor(v_uv * cells) + 0.5) * size;
				vec2 near = size * 0.25;
				vec4 color = 0.25 * (texture2D(u_texture, uv + near) + texture2D(u_texture, uv - near)
					+ texture2D(u_texture, uv + vec2(near.x, -near.y)) + texture2D(u_texture, uv + vec2(-near.x, near.y)));
				if (color.a < 0.4) {
					gl_FragColor = vec4(0.0);
					return;
				}
				color.rgb /= color.a;
				float grey = dot(color.rgb, vec3(0.3, 0.59, 0.11));
				color.rgb = clamp(mix(vec3(grey), color.rgb, 1.15), 0.0, 1.0);
				float value = max(max(color.r, color.g), max(color.b, 0.001));
				color.rgb *= min(1.0, (floor(value * u_params[0].z) + 0.5) / u_params[0].z) / value;

				float around = min(
					min(texture2D(u_texture, uv + vec2(size.x, 0.0)).a, texture2D(u_texture, uv - vec2(size.x, 0.0)).a),
					min(texture2D(u_texture, uv + vec2(0.0, size.y)).a, texture2D(u_texture, uv - vec2(0.0, size.y)).a));
				if (around < 0.4) color.rgb *= u_params[0].w;
				gl_FragColor = vec4(color.rgb, 1.0);
			}
		');

		quad = context.createVertexBuffer(4, 2);
		quad.uploadFromTypedArray(new Float32Array([-1.0, -1.0, 1.0, -1.0, -1.0, 1.0, 1.0, 1.0]));
		quadIndices = context.createIndexBuffer(6);
		quadIndices.uploadFromTypedArray(new UInt16Array([0, 1, 2, 2, 1, 3]));
	}

	public function dispose()
	{
		if (target == null) return;

		for (chunk in model.chunks)
			if (chunk.owner == this) chunk.owner = null;

		target.dispose();
		if (bigTarget != null) bigTarget.dispose();
		target = bigTarget = null;
		if (onlyIndices != null)
			for (indices in onlyIndices)
				if (indices != null) indices.dispose();
		model.release();
		if (seat != null) seat.release();
	}
}
#end
