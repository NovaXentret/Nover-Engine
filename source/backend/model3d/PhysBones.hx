package backend.model3d;

/** Settings of the "physics" on "model3D". Everything is optional. **/
typedef PhysicsData =
{
	/** How strongly it goes back to its place, from 0 (loose) to 1 (tight) **/
	@:optional var pull:Null<Float>;
	/** How much it keeps bouncing afterwards, from 0 to 1 **/
	@:optional var spring:Null<Float>;
	/** 1 hangs straight down, -1 floats up **/
	@:optional var gravity:Null<Float>;
	/** How much the movement of the body moves it: 1 is realistic, 0 ignores it, and more than 1 exaggerates it **/
	@:optional var movement:Null<Float>;
	/** How many degrees each bone can bend. Tails with a lot of bones use less, so their total is the same. **/
	@:optional var max_angle:Null<Float>;
	/** How much it moves with the music by itself, 1 is normal **/
	@:optional var sway:Null<Float>;
	/** How much the wind of the stage moves it, 0 ignores it **/
	@:optional var wind:Null<Float>;
	/** `false` goes through the other characters, instead of being pushed by them **/
	@:optional var collide:Null<Bool>;
	/** `false` makes it stiff **/
	@:optional var enabled:Null<Bool>;
}

/** A bone that's being simulated **/
private class PhysBone
{
	public var node:Int;
	public var group:String;
	/** First bone of its chain **/
	public var first:Int;
	/** From this bone to the next one, on the rest pose **/
	public var line:Vec;
	public var length:Float;

	public var pull:Float;
	public var damping:Float;
	public var gravity:Float;
	public var movement:Float;
	public var maxAngle:Float;
	public var sway:Float;
	public var wind:Float;
	/** Position on its chain, and a different number for each chain so they don't move at the same time **/
	public var index:Int;
	public var phase:Float;
	public var enabled:Bool;
	public var collide:Bool;
	/** Degrees that it can bend on top of its limit, right after something pushed it **/
	public var extraAngle:Float = 0;

	/** Where the end of the bone is, how fast it's moving, and where the start of its chain was **/
	public var end:Vec = keep(0, 0, 0);
	public var speed:Vec = keep(0, 0, 0);
	public var lastBase:Vec = keep(0, 0, 0);
	public var ready:Bool = false;

	public function new() {}

	/** `MathPool` reuses the normal ones on every frame **/
	public static function keep(x:Float, y:Float, z:Float):Vec
		return cast new backend.model3d.Vec.VecData(x, y, z);
}

/**
 * Physics for tails, hair, ears, wings, etc. similar to the PhysBones of VRChat.
 * The end of each bone is a point with weight, that gets pulled to the place where the animation wants it.
 */
class PhysBones
{
	public static final GROUPS:Array<String> = ['tail', 'hair', 'front_hair', 'ears', 'wings', 'ribbons', 'clothes', 'chest'];
	static final DEFAULTS:Map<String, PhysicsData> = [
		'tail' => {pull: 0.5, spring: 0.45, gravity: 0, movement: 1, max_angle: 12, sway: 1, wind: 0.15},
		'hair' => {pull: 0.4, spring: 0.55, gravity: 0, movement: 1, max_angle: 20, sway: 1, wind: 1},
		'front_hair' => {pull: 0.4, spring: 0.55, gravity: 0, movement: 1, max_angle: 20, sway: 1, wind: 0.2},
		'ears' => {pull: 0.45, spring: 0.6, gravity: 0, movement: 1, max_angle: 16, sway: 1, wind: 0.35},
		'wings' => {pull: 0.4, spring: 0.5, gravity: 0, movement: 1, max_angle: 12, sway: 1, wind: 0.2},
		'ribbons' => {pull: 0.25, spring: 0.6, gravity: 0.1, movement: 1, max_angle: 35, sway: 1, wind: 1},
		'clothes' => {pull: 0.35, spring: 0.4, gravity: 0, movement: 1, max_angle: 25, sway: 1, wind: 0.8},
		'chest' => {pull: 0.5, spring: 0.5, gravity: 0, movement: 0.7, max_angle: 8, sway: 1, wind: 0}
	];
	static inline final LONG_CHAIN:Int = 5;
	/** For the bones that were added by name **/
	static final OTHER:PhysicsData = {pull: 0.35, spring: 0.5, gravity: 0, movement: 1, max_angle: 25, sway: 1, wind: 0.8};

	public static function defaults(key:String):PhysicsData
		return DEFAULTS.exists(key) ? DEFAULTS.get(key) : OTHER;

	/** Which group a bone is a part of, or `null` **/
	static function groupByName(name:String):String
	{
		if (~/pony|hair|mane|bang|poof|fluff/i.match(name)) return 'hair';
		if (~/tail/i.match(name)) return 'tail';
		if (~/wing|flight/i.match(name)) return 'wings';
		if (~/(^|[^a-z])ears?([^a-z]|parent|$)/i.match(name) || ~/[a-z]Ear([^a-z]|$)/.match(name)) return 'ears';
		if (~/ribbon|tendril|antenna|scarf/i.match(name)) return 'ribbons';
		if (~/skirt|cloth|cape/i.match(name)) return 'clothes';
		if (~/breast/i.match(name)) return 'chest';
		return null;
	}

	/** Same, but knows which hair is in front of the head: moving that one too much covers the face **/
	public function groupOf(node:Int):String
	{
		var group:String = groupByName(names[node]);
		if (group != 'hair' || !rig.parts.exists('head')) return group;

		// All the bones of a strand are on the same group
		while (rig.parents[node] >= 0 && rig.isLoose(rig.parents[node]) && groupByName(names[rig.parents[node]]) == 'hair') node = rig.parents[node];
		return rig.rest[node].z > rig.rest[rig.parts.get('head')].z + rig.height * 0.02 ? 'front_hair' : 'hair';
	}

	/** Groups that this model has **/
	public var groups(default, null):Array<String> = [];
	/** Moves the entire character from side to side, for testing on the Character Editor **/
	public var shake:Bool = false;

	/** Capsules that push the bones: both ends and the radius of each one, from the point of view of this model **/
	public var colliders(default, null):Array<Float> = [];
	public var colliderCount(default, null):Int = 0;
	public static inline final COLLIDER_SIZE:Int = 7;
	/** Nothing goes below this height, or `null`. Only wings do: they're too big, and would fold over the body. **/
	public var floor:Null<Float> = null;

	/** The pose without physics, animations have to be blended with this one **/
	public var rotations(default, null):Array<Quat>;
	public var positions(default, null):Array<Vec>;

	var rig:Rig3D;
	var bones:Array<PhysBone> = [];
	/** If they are after a bone with physics, so they have to move too **/
	var moved:Array<Bool> = [];
	var names:Array<String>;
	var shakeTime:Float = 0;

	/** Where the wind goes, from the point of view of the model **/
	var windX:Float = 0;
	var windY:Float = 0;
	var windZ:Float = 0;
	var flutter:Float = 0;
	var windTime:Float = 0;

	public function new(rig:Rig3D)
	{
		this.rig = rig;
		names = rig.names;
		rotations = [for (_ in names) cast new backend.model3d.Quat.QuatData(0, 0, 0, 1)];
		positions = [for (_ in names) PhysBone.keep(0, 0, 0)];
		setup(null);
	}

	/** `settings` has the options of each group or bone: {"tail": {"pull": 0.3}, "NameOfABone": {"gravity": 0.5}} **/
	public function setup(settings:Dynamic)
	{
		var last:Array<PhysBone> = bones;
		bones = [for (_ in names) null];
		moved = [for (_ in names) false];
		groups = [];

		var custom:Array<Bool> = [for (name in names) settings != null && name.length > 0 && !GROUPS.contains(name) && Reflect.field(settings, name) != null];
		// Bones that were added by name include everything attached to them
		var added:Array<Int> = [];
		for (i in 0...names.length)
		{
			var parent:Int = rig.parents[i];
			added[i] = custom[i] ? i : (parent >= 0 && @:privateAccess !rig.partOf.exists(i) ? added[parent] : -1);
		}

		for (i => name in names)
		{
			var loose:Bool = rig.isLoose(i);
			if (@:privateAccess rig.partOf.exists(i) || (!loose && added[i] < 0)) continue;

			var group:String = loose ? groupOf(i) : null;
			if (group != null && !groups.contains(group)) groups.push(group);

			// The ones that only hold other bones don't move
			var next:Int = -1;
			var children:Int = 0;
			for (child in i + 1...names.length)
				if (rig.parents[child] == i && (rig.isLoose(child) ? groupOf(child) == group : added[child] >= 0))
				{
					next = child;
					children++;
				}
			if (added[i] != i && (children > 1 || ~/root|parent/i.match(name))) continue;

			var bone:PhysBone = new PhysBone();
			bone.node = i;
			bone.group = group;
			var parent:Int = rig.parents[i];
			bone.first = parent >= 0 && bones[parent] != null && bones[parent].group == group ? bones[parent].first : i;

			var line:Vec = next >= 0 && children == 1 ? rig.rest[next].sub(rig.rest[i]) : (parent >= 0 ? rig.rest[i].sub(rig.rest[parent]) : new Vec(0, 0.1, 0));
			if (line.length() < 0.001) line = new Vec(0, 0.05, 0);
			bone.length = line.length();
			line = line.normalized();
			bone.line = PhysBone.keep(line.x, line.y, line.z);

			var normal:PhysicsData = defaults(group);
			var forGroup:PhysicsData = settings != null && group != null ? Reflect.field(settings, group) : null;
			var forBone:PhysicsData = added[i] >= 0 ? Reflect.field(settings, names[added[i]]) : null;
			function get(field:String):Dynamic
			{
				for (data in [forBone, forGroup, normal])
					if (data != null && Reflect.field(data, field) != null) return Reflect.field(data, field);
				return null;
			}
			var pull:Float = clamp(get('pull'), 0, 1);
			bone.pull = 4 + 36 * Math.pow(pull, 1.4);
			bone.damping = Math.max(0.04, 1 - clamp(get('spring'), 0, 1));
			bone.gravity = clamp(get('gravity'), -1, 1);
			bone.movement = clamp(get('movement'), 0, 10);
			bone.maxAngle = clamp(get('max_angle'), 0, 180);
			bone.sway = get('sway');
			bone.wind = clamp(get('wind'), 0, 10);
			bone.index = bone.first == i ? 0 : bones[parent].index + 1;
			bone.phase = bone.first * 1.7;
			bone.enabled = get('enabled') != false;
			bone.collide = get('collide') != false;
			bones[i] = bone;

			if (last[i] != null && last[i].ready) // So changing a setting doesn't make it jump
			{
				bone.end = last[i].end;
				bone.speed = last[i].speed;
				bone.lastBase = last[i].lastBase;
				bone.ready = last[i].length == bone.length;
			}
		}
		// Each bone adds its own movement, so the ones of long chains have to move less to not curl up
		var lengths:Map<Int, Int> = [];
		for (bone in bones)
			if (bone != null) lengths.set(bone.first, (lengths.exists(bone.first) ? lengths.get(bone.first) : 0) + 1);
		for (bone in bones)
		{
			if (bone == null) continue;
			var amount:Float = Math.min(1, LONG_CHAIN / lengths.get(bone.first));
			bone.maxAngle *= amount;
			bone.wind *= amount;
			bone.pull /= Math.sqrt(amount);
		}
		for (i in 0...names.length) moved[i] = bones[i] != null || (rig.parents[i] >= 0 && moved[rig.parents[i]]);
	}

	static inline function clamp(value:Float, min:Float, max:Float):Float
		return Math.max(min, Math.min(max, value));

	public function swayOf(node:Int):Float
		return bones[node] != null ? bones[node].sway : 1;

	/** `yaw` is where the model is looking, in degrees **/
	public function setWind(x:Float, y:Float, flutter:Float, yaw:Float)
	{
		windX = x * Math.cos(yaw * Math.PI / 180);
		windZ = x * Math.sin(yaw * Math.PI / 180);
		windY = y;
		this.flutter = flutter;
	}

	/** Where the wind takes a bone that was pointing to `direction` **/
	function blow(bone:PhysBone, direction:Vec):Vec
	{
		var strength:Float = Math.sqrt(windX * windX + windY * windY + windZ * windZ) * bone.wind;
		if (strength < 0.001) return direction;

		// Goes through the chain from the first bone to the last one, like a flag
		var time:Float = windTime - bone.index * 0.1;
		var gust:Float = bone.wind * Math.max(0, 1 + flutter * (Math.sin(time * 7.3 + bone.phase) * 0.3 + Math.sin(time * 3.1 + bone.phase * 1.7) * 0.2));
		var flap:Float = strength * flutter * Math.sin(time * 10.5 + bone.phase * 0.6) * 0.3;
		return direction.add(new Vec(windX * gust, windY * gust + flap, windZ * gust)).normalized();
	}

	public inline function clearColliders()
		colliderCount = 0;

	public function addCollider(from:Vec, to:Vec, radius:Float)
	{
		var i:Int = colliderCount++ * COLLIDER_SIZE;
		colliders[i] = from.x;
		colliders[i + 1] = from.y;
		colliders[i + 2] = from.z;
		colliders[i + 3] = to.x;
		colliders[i + 4] = to.y;
		colliders[i + 5] = to.z;
		colliders[i + 6] = radius;
	}

	/** How far a point has to move to not be inside of anything, or `null` if it isn't **/
	function pushOut(point:Vec):Vec
	{
		// Without vectors, since this runs for every bone and collider
		var x:Float = point.x;
		var y:Float = point.y;
		var z:Float = point.z;
		var pushed:Bool = false;
		var i:Int = 0;
		for (_ in 0...colliderCount)
		{
			var fromX:Float = colliders[i];
			var fromY:Float = colliders[i + 1];
			var fromZ:Float = colliders[i + 2];
			var lineX:Float = colliders[i + 3] - fromX;
			var lineY:Float = colliders[i + 4] - fromY;
			var lineZ:Float = colliders[i + 5] - fromZ;
			var radius:Float = colliders[i + 6];
			i += COLLIDER_SIZE;

			var size:Float = lineX * lineX + lineY * lineY + lineZ * lineZ;
			var along:Float = size > 0.000001 ? clamp(((x - fromX) * lineX + (y - fromY) * lineY + (z - fromZ) * lineZ) / size, 0, 1) : 0;
			var awayX:Float = x - fromX - lineX * along;
			var awayY:Float = y - fromY - lineY * along;
			var awayZ:Float = z - fromZ - lineZ * along;
			var distance:Float = awayX * awayX + awayY * awayY + awayZ * awayZ;
			if (distance >= radius * radius || distance < 0.00000001) continue;

			distance = Math.sqrt(distance);
			var amount:Float = (radius - distance) / distance;
			x += awayX * amount;
			y += awayY * amount;
			z += awayZ * amount;
			pushed = true;
		}
		return pushed ? new Vec(x - point.x, y - point.y, z - point.z) : null;
	}

	/** Call it once per frame, after moving the bones of the rig **/
	public function update(elapsed:Float)
	{
		if (shake)
		{
			shakeTime += elapsed;
			// Stops for a moment, to see how long it takes to calm down
			var time:Float = shakeTime % 3;
			var move:Vec = time < 1.8 ? new Vec(Math.sin(time / 0.6 * Math.PI) * rig.height * 0.09, 0, 0) : new Vec();
			for (i in 0...names.length) rig.positions[i] = rig.positions[i].add(move);
		}
		else shakeTime = 0;

		for (i in 0...names.length)
		{
			rotations[i].copyFrom(rig.rotations[i]);
			positions[i].copyFrom(rig.positions[i]);
		}
		elapsed = Math.min(elapsed, 1 / 20);
		windTime += elapsed;

		for (i in 0...names.length)
		{
			if (!moved[i]) continue;
			var parent:Int = rig.parents[i];
			if (parent >= 0)
			{
				var base:Int = rig.hangsFrom(i);
				if (base < 0) base = parent;
				// Same as the animation, but following the bones that were already moved
				rig.positions[i] = rig.positions[parent].add(rig.rotations[parent].rotate(rotations[parent].inverse().rotate(positions[i].sub(positions[parent]))));
				rig.rotations[i] = rig.rotations[base] * (rotations[base].inverse() * rotations[i]);
			}
			if (bones[i] != null) simulate(bones[i], elapsed);
		}
	}

	function simulate(bone:PhysBone, elapsed:Float)
	{
		if (!bone.enabled) return;

		var node:Int = bone.node;
		var start:Vec = rig.positions[node];
		var direction:Vec = rig.rotations[node].rotate(bone.line);
		var wanted:Vec = direction;
		if (bone.gravity != 0)
		{
			var amount:Float = Math.abs(bone.gravity);
			wanted = direction.scale(1 - amount).add(new Vec(0, bone.gravity > 0 ? -amount : amount, 0)).normalized();
		}
		wanted = blow(bone, wanted);
		var target:Vec = start.add(wanted.scale(bone.length));

		var base:Vec = rig.positions[bone.first];
		// Teleported, or it's the first frame
		if (!bone.ready || bone.end.sub(target).length() > bone.length * 3 + rig.height * 0.3)
		{
			bone.end.copyFrom(target);
			bone.speed.copyFrom(new Vec());
			bone.lastBase.copyFrom(base);
			bone.ready = true;
		}
		var end:Vec = bone.end.sub(base.sub(bone.lastBase).scale(bone.movement - 1));
		bone.lastBase.copyFrom(base);

		var speed:Vec = bone.speed;
		if (elapsed > 0)
		{
			var steps:Int = Math.ceil(elapsed * 120);
			var step:Float = elapsed / steps;
			var slow:Float = Math.exp(-2 * bone.damping * bone.pull * step);
			for (_ in 0...steps)
			{
				speed = speed.add(target.sub(end).scale(bone.pull * bone.pull * step)).scale(slow);
				end = end.add(speed.scale(step));
			}
		}

		bone.extraAngle *= Math.exp(-5 * elapsed);
		if (colliderCount > 0 && bone.collide)
		{
			var push:Vec = pushOut(end);
			if (push == null) // The tip can be out while the rest of the bone isn't
			{
				push = pushOut(start.add(end).scale(0.5));
				if (push != null) push = push.scale(1.5);
			}
			if (push != null)
			{
				var depth:Float = push.length();
				var normal:Vec = push.normalized();
				var inside:Float = speed.dot(normal);
				if (inside < 0) speed = speed.sub(normal.scale(inside));
				speed = speed.add(normal.scale(depth * 6)); // Hits send it away
				end = end.add(push);
				bone.extraAngle = Math.min(45, bone.extraAngle + elapsed * 600);
			}
		}

		// Bones can't stretch
		var line:Vec = end.sub(start);
		var now:Vec = line.length() > bone.length * 0.01 ? line.normalized() : wanted;
		var angle:Float = Math.acos(clamp(now.dot(wanted), -1, 1)) * 180 / Math.PI;
		var maxAngle:Float = bone.maxAngle > 0 ? bone.maxAngle + bone.extraAngle : 0;
		if (angle > maxAngle)
		{
			var side:Vec = wanted.cross(now);
			now = side.length() > 0.0001 ? Quat.axis(side, maxAngle).rotate(wanted) : wanted;
			speed = speed.scale(0.8);
		}
		if (floor != null && bone.group != 'wings' && start.y + now.y * bone.length < floor)
		{
			// Lies on the floor, even if it has to bend more than what it can
			var up:Float = clamp((floor - start.y) / bone.length, -1, 1);
			var flat:Vec = new Vec(now.x, 0, now.z);
			if (flat.length() < 0.05) flat = new Vec(0, 0, -1);
			now = flat.normalized().scale(Math.sqrt(1 - up * up)).add(new Vec(0, up, 0));
			speed = new Vec(speed.x * 0.8, Math.max(0, speed.y), speed.z * 0.8);
		}
		speed = speed.sub(now.scale(speed.dot(now)));

		bone.speed.copyFrom(speed);
		bone.end.copyFrom(start.add(now.scale(bone.length)));
		rig.rotations[node] = Quat.between(direction, now) * rig.rotations[node];
	}
}
