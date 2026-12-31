package backend.model3d;

#if cpp
import haxe.io.Bytes;

/**
 * Haxe side of "native/model3d.cpp", which reads the FBX files (using ufbx) and deforms their meshes.
 * Models are identified by a number, `-1` means that it couldn't be loaded.
 */
@:build(mobile.macros.LinkerMacro.xml('native/Build.xml'))
@:cppFileCode('
extern "C" {
	const char *m3d_error();
	int m3d_load(const char *path, bool onlyAnimations);
	void m3d_free(int id);
	void m3d_free_textures(int id);
	int m3d_count(int id, int what);
	const char *m3d_name(int id, int what, int i);
	int m3d_node_parent(int id, int node);
	bool m3d_node_is_bone(int id, int node);
	float m3d_node_pos(int id, int node, int axis);
	float m3d_morph_default(int id, int morph);
	int m3d_texture_size(int id, int texture);
	void m3d_texture_data(int id, int texture, unsigned char *out);
	int m3d_chunk_vertices(int id, int chunk);
	int m3d_chunk_indices(int id, int chunk);
	void m3d_chunk_index_data(int id, int chunk, unsigned char *out);
	void m3d_morph_center(int id, int chunk, int morph, const unsigned char *verts, unsigned char *sum);
	int m3d_chunk_filter(int id, int chunk, const unsigned char *mask, unsigned char *out);
	int m3d_chunk_texture(int id, int chunk);
	float m3d_chunk_color(int id, int chunk, int channel);
	float m3d_chunk_bounds(int id, int chunk, int axis, int side);
	double m3d_clip_length(int id, int clip);
	int m3d_clip_morphs(int id, int clip);
	int m3d_clip_morph_id(int id, int clip, int i);
	void m3d_clip_sample(int id, int clip, double time, unsigned char *nodesOut, unsigned char *morphsOut);
	void m3d_skin(int id, int chunk, const unsigned char *nodes, const unsigned char *morphs, unsigned char *vertsOut);
}
')
class NativeModel
{
	public static inline final NODES:Int = 0;
	public static inline final MORPHS:Int = 1;
	public static inline final TEXTURES:Int = 2;
	public static inline final CHUNKS:Int = 3;
	public static inline final CLIPS:Int = 4;
	public static inline final MATERIALS:Int = 5; // Only for name()

	@:noInline public static function error():String
		return untyped __cpp__('::String(m3d_error()).dup()');

	@:noInline public static function load(path:String, onlyAnimations:Bool):Int
		return untyped __cpp__('m3d_load({0}.utf8_str(), {1})', path, onlyAnimations);

	@:noInline public static function free(id:Int):Void
		untyped __cpp__('m3d_free({0})', id);

	@:noInline public static function freeTextures(id:Int):Void
		untyped __cpp__('m3d_free_textures({0})', id);

	@:noInline public static function count(id:Int, what:Int):Int
		return untyped __cpp__('m3d_count({0}, {1})', id, what);

	@:noInline public static function name(id:Int, what:Int, i:Int):String
		return untyped __cpp__('::String::create(m3d_name({0}, {1}, {2}))', id, what, i);

	@:noInline public static function nodeParent(id:Int, node:Int):Int
		return untyped __cpp__('m3d_node_parent({0}, {1})', id, node);

	@:noInline public static function nodeIsBone(id:Int, node:Int):Bool
		return untyped __cpp__('m3d_node_is_bone({0}, {1})', id, node);

	@:noInline public static function nodePos(id:Int, node:Int, axis:Int):Float
		return untyped __cpp__('m3d_node_pos({0}, {1}, {2})', id, node, axis);

	@:noInline public static function morphDefault(id:Int, morph:Int):Float
		return untyped __cpp__('m3d_morph_default({0}, {1})', id, morph);

	/** The image file inside of the FBX, `null` if there isn't one **/
	public static function textureFile(id:Int, texture:Int):Bytes
	{
		var size:Int = textureSize(id, texture);
		if (size < 1) return null;

		var bytes:Bytes = Bytes.alloc(size);
		copyTexture(id, texture, bytes);
		return bytes;
	}

	@:noInline static function textureSize(id:Int, texture:Int):Int
		return untyped __cpp__('m3d_texture_size({0}, {1})', id, texture);

	@:noInline static function copyTexture(id:Int, texture:Int, out:Bytes):Void
		untyped __cpp__('m3d_texture_data({0}, {1}, (unsigned char*)&{2}->b[0])', id, texture, out);

	@:noInline public static function chunkVertices(id:Int, chunk:Int):Int
		return untyped __cpp__('m3d_chunk_vertices({0}, {1})', id, chunk);

	@:noInline public static function chunkIndices(id:Int, chunk:Int):Int
		return untyped __cpp__('m3d_chunk_indices({0}, {1})', id, chunk);

	@:noInline public static function copyIndices(id:Int, chunk:Int, out:Bytes):Void
		untyped __cpp__('m3d_chunk_index_data({0}, {1}, (unsigned char*)&{2}->b[0])', id, chunk, out);

	/** Adds x, y, z and weight (floats) of the vertices that a morph moves. `verts` is the result of `skin`. **/
	@:noInline public static function morphCenter(id:Int, chunk:Int, morph:Int, verts:Bytes, sum:Bytes):Void
		untyped __cpp__('m3d_morph_center({0}, {1}, {2}, (unsigned char*)&{3}->b[0], (unsigned char*)&{4}->b[0])', id, chunk, morph, verts, sum);

	/** Like `copyIndices`, but only with the triangles that follow the nodes of the mask (one byte each). Returns how many there are. **/
	@:noInline public static function filterIndices(id:Int, chunk:Int, mask:Bytes, out:Bytes):Int
		return untyped __cpp__('m3d_chunk_filter({0}, {1}, (unsigned char*)&{2}->b[0], (unsigned char*)&{3}->b[0])', id, chunk, mask, out);

	@:noInline public static function chunkTexture(id:Int, chunk:Int):Int
		return untyped __cpp__('m3d_chunk_texture({0}, {1})', id, chunk);

	@:noInline public static function chunkColor(id:Int, chunk:Int, channel:Int):Float
		return untyped __cpp__('m3d_chunk_color({0}, {1}, {2})', id, chunk, channel);

	@:noInline public static function chunkBounds(id:Int, chunk:Int, axis:Int, side:Int):Float
		return untyped __cpp__('m3d_chunk_bounds({0}, {1}, {2}, {3})', id, chunk, axis, side);

	@:noInline public static function clipLength(id:Int, clip:Int):Float
		return untyped __cpp__('m3d_clip_length({0}, {1})', id, clip);

	@:noInline public static function clipMorphs(id:Int, clip:Int):Int
		return untyped __cpp__('m3d_clip_morphs({0}, {1})', id, clip);

	@:noInline public static function clipMorphId(id:Int, clip:Int, i:Int):Int
		return untyped __cpp__('m3d_clip_morph_id({0}, {1}, {2})', id, clip, i);

	/** Writes 7 floats for each node: rotation from the rest pose, then position **/
	@:noInline public static function sampleNodes(id:Int, clip:Int, time:Float, out:Bytes):Void
		untyped __cpp__('m3d_clip_sample({0}, {1}, {2}, (unsigned char*)&{3}->b[0], 0)', id, clip, time, out);

	@:noInline public static function sampleMorphs(id:Int, clip:Int, time:Float, out:Bytes):Void
		untyped __cpp__('m3d_clip_sample({0}, {1}, {2}, 0, (unsigned char*)&{3}->b[0])', id, clip, time, out);

	/** Writes 8 floats for each vertex: position, normal and UV **/
	@:noInline public static function skin(id:Int, chunk:Int, nodes:Bytes, morphs:Bytes, out:Bytes):Void
		untyped __cpp__('m3d_skin({0}, {1}, (unsigned char*)&{2}->b[0], (unsigned char*)&{3}->b[0], (unsigned char*)&{4}->b[0])', id, chunk, nodes, morphs, out);
}
#end
