package backend.model3d;

class VecData
{
	public var x:Float;
	public var y:Float;
	public var z:Float;

	public function new(x:Float, y:Float, z:Float)
	{
		this.x = x;
		this.y = y;
		this.z = z;
	}
}

/** Check `MathPool` before keeping one of these for more than a frame **/
@:forward(x, y, z)
abstract Vec(VecData)
{
	public inline function new(x:Float = 0, y:Float = 0, z:Float = 0)
		this = MathPool.vec(x, y, z);

	public inline function copyFrom(v:Vec)
	{
		this.x = v.x;
		this.y = v.y;
		this.z = v.z;
	}

	public inline function add(v:Vec):Vec
		return new Vec(this.x + v.x, this.y + v.y, this.z + v.z);

	public inline function sub(v:Vec):Vec
		return new Vec(this.x - v.x, this.y - v.y, this.z - v.z);

	public inline function scale(s:Float):Vec
		return new Vec(this.x * s, this.y * s, this.z * s);

	public inline function dot(v:Vec):Float
		return this.x * v.x + this.y * v.y + this.z * v.z;

	public inline function cross(v:Vec):Vec
		return new Vec(this.y * v.z - this.z * v.y, this.z * v.x - this.x * v.z, this.x * v.y - this.y * v.x);

	public inline function length():Float
		return Math.sqrt(this.x * this.x + this.y * this.y + this.z * this.z);

	public function normalized():Vec
	{
		var len:Float = length();
		return len < 0.000001 ? new Vec(0, 1, 0) : new Vec(this.x / len, this.y / len, this.z / len);
	}
}
