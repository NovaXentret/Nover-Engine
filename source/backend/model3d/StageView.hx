package backend.model3d;

#if cpp
import openfl.geom.Matrix3D;

/**
 * Draws a model from the point of view of the game's camera.
 * What's at the same depth than the characters matches the positions of the game exactly, and the rest has perspective.
 */
class StageView extends ModelView
{
	public var path:String;

	/** What the camera is looking at, and the point it turns around. In meters. **/
	public var targetX:Float = 0;
	public var targetY:Float = 0;
	public var targetZ:Float = 0;
	/** Meters that the camera is raised, without moving what's at the depth of the target **/
	public var raise:Float = 0;
	/** Pixels of the game on this image **/
	public var viewWidth:Float = 1280;
	public var viewHeight:Float = 720;

	public function new(model:Model3D, width:Int, height:Int, samples:Float)
	{
		super(model, width, height, samples > 1, samples);
		still = true;
		cameraPitch = 0;
		rim = 0;
		groundY = height;
		pixelsPerMeter = 75;
	}

	override function viewMatrix(yaw:Float, lift:Float, scale:Float):Matrix3D
	{
		var q:Quat = Quat.euler(cameraPitch, 0, 0) * Quat.euler(0, yaw, 0);
		var x:Vec = q.rotate(new Vec(1, 0, 0));
		var y:Vec = q.rotate(new Vec(0, 1, 0));
		var z:Vec = q.rotate(new Vec(0, 0, 1));
		var center:Vec = q.rotate(new Vec(targetX, targetY, targetZ));
		return ModelView.fill(viewValues,
			x.x, x.y, x.z, 0,
			y.x, y.y, y.z, 0,
			z.x, z.y, z.z, 0,
			-center.x, -center.y - raise, -center.z - cameraDistance, 1
		);
	}

	override function projectionMatrix():Matrix3D
	{
		var near:Float = cameraDistance * 0.05;
		var far:Float = cameraDistance * 5;
		var sx:Float = pixelsPerMeter / (viewWidth / 2);
		var sy:Float = -pixelsPerMeter / (viewHeight / 2); // Images are stored upside down
		return ModelView.fill(projectionValues,
			sx * cameraDistance, 0, 0, 0,
			0, sy * cameraDistance, 0, 0,
			0, -sy * raise, -(far + near) / (far - near), -1,
			0, 0, -2 * far * near / (far - near), 0
		);
	}
}
#end
