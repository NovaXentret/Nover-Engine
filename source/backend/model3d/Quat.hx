package backend.model3d;

class QuatData
{
	public var x:Float;
	public var y:Float;
	public var z:Float;
	public var w:Float;

	public function new(x:Float, y:Float, z:Float, w:Float)
	{
		this.x = x;
		this.y = y;
		this.z = z;
		this.w = w;
	}
}

/** Rotation math. X points to the character's left, Y up, and Z to where the character is looking. **/
abstract Quat(QuatData)
{
	public var x(get, never):Float;
	public var y(get, never):Float;
	public var z(get, never):Float;
	public var w(get, never):Float;

	inline function get_x():Float return this.x;
	inline function get_y():Float return this.y;
	inline function get_z():Float return this.z;
	inline function get_w():Float return this.w;

	public inline function new(x:Float = 0, y:Float = 0, z:Float = 0, w:Float = 1)
		this = MathPool.quat(x, y, z, w);

	/** Check `MathPool` before keeping one of these for more than a frame **/
	public inline function copyFrom(q:Quat)
	{
		this.x = q.x;
		this.y = q.y;
		this.z = q.z;
		this.w = q.w;
	}

	/** Applies `b` first **/
	@:op(A * B) static function multiply(a:Quat, b:Quat):Quat
		return new Quat(a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y, a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
			a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w, a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z);

	public function inverse():Quat
		return new Quat(-x, -y, -z, w);

	public function rotate(v:Vec):Vec
	{
		var tx:Float = 2 * (y * v.z - z * v.y);
		var ty:Float = 2 * (z * v.x - x * v.z);
		var tz:Float = 2 * (x * v.y - y * v.x);
		return new Vec(v.x + w * tx + y * tz - z * ty, v.y + w * ty + z * tx - x * tz, v.z + w * tz + x * ty - y * tx);
	}

	public static function axis(v:Vec, degrees:Float):Quat
	{
		var half:Float = degrees * Math.PI / 360;
		var n:Vec = v.normalized();
		var s:Float = Math.sin(half);
		return new Quat(n.x * s, n.y * s, n.z * s, Math.cos(half));
	}

	/** Degrees. Positive X leans forward, positive Y turns to the character's left, positive Z leans to its right. **/
	public static function euler(x:Float, y:Float, z:Float):Quat
	{
		if (x == 0 && y == 0 && z == 0) return new Quat();
		return axis(new Vec(0, 1, 0), y) * axis(new Vec(0, 0, 1), z) * axis(new Vec(1, 0, 0), x);
	}

	/** The opposite of `euler` **/
	public function toEuler():Array<Float>
	{
		var side:Vec = rotate(new Vec(1, 0, 0));
		var up:Vec = rotate(new Vec(0, 1, 0));
		var front:Vec = rotate(new Vec(0, 0, 1));
		var lean:Float = Math.asin(Math.max(-1, Math.min(1, side.y)));
		// Pointing straight up or down, there are many ways to say the same
		if (Math.abs(side.y) > 0.9999) return [0, Math.atan2(front.x, front.z) * 180 / Math.PI, lean * 180 / Math.PI];
		return [Math.atan2(-front.y, up.y) * 180 / Math.PI, Math.atan2(-side.z, side.x) * 180 / Math.PI, lean * 180 / Math.PI];
	}

	/** Shortest rotation from a direction to another **/
	public static function between(from:Vec, to:Vec):Quat
	{
		var a:Vec = from.normalized();
		var b:Vec = to.normalized();
		var dot:Float = a.dot(b);
		if (dot > 0.999999) return new Quat();
		if (dot < -0.99999)
		{
			var side:Vec = Math.abs(a.x) < 0.9 ? new Vec(1, 0, 0) : new Vec(0, 1, 0);
			return axis(a.cross(side), 180);
		}
		var c:Vec = a.cross(b);
		return new Quat(c.x, c.y, c.z, 1 + dot).normalized();
	}

	public static function lerp(a:Quat, b:Quat, t:Float):Quat
	{
		var dot:Float = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w;
		var s:Float = dot < 0 ? -t : t;
		var r:Float = 1 - t;
		return new Quat(a.x * r + b.x * s, a.y * r + b.y * s, a.z * r + b.z * s, a.w * r + b.w * s).normalized();
	}

	public function normalized():Quat
	{
		var len:Float = Math.sqrt(x * x + y * y + z * z + w * w);
		return len < 0.000001 ? new Quat() : new Quat(x / len, y / len, z / len, w / len);
	}
}
