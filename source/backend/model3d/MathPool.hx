package backend.model3d;

import backend.model3d.Quat.QuatData;
import backend.model3d.Vec.VecData;

/**
 * Animating a model uses thousands of vectors per frame. Creating them every time makes the garbage collector freeze the game
 * every few seconds, so while a pool is active they get reused instead.
 *
 * What was made while a pool was active is only valid until the next `begin` of that pool. Use `copyFrom` to keep something.
 */
class MathPool
{
	static var current:MathPool = null;

	var vecs:Array<VecData> = [];
	var quats:Array<QuatData> = [];
	var usedVecs:Int = 0;
	var usedQuats:Int = 0;

	public function new() {}

	public function begin()
	{
		usedVecs = usedQuats = 0;
		current = this;
	}

	public static function end()
		current = null;

	public static function vec(x:Float, y:Float, z:Float):VecData
	{
		var pool:MathPool = current;
		if (pool == null) return new VecData(x, y, z);
		if (pool.usedVecs >= pool.vecs.length) pool.vecs.push(new VecData(0, 0, 0));

		var v:VecData = pool.vecs[pool.usedVecs++];
		v.x = x;
		v.y = y;
		v.z = z;
		return v;
	}

	public static function quat(x:Float, y:Float, z:Float, w:Float):QuatData
	{
		var pool:MathPool = current;
		if (pool == null) return new QuatData(x, y, z, w);
		if (pool.usedQuats >= pool.quats.length) pool.quats.push(new QuatData(0, 0, 0, 1));

		var q:QuatData = pool.quats[pool.usedQuats++];
		q.x = x;
		q.y = y;
		q.z = z;
		q.w = w;
		return q;
	}
}
