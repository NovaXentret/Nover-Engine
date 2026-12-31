package backend.model3d;

/** Follows the movement of the body, like a tail or hair **/
typedef LooseChain =
{
	var node:Int;
	/** Position on its chain, 0 is the closest to the body **/
	var index:Int;
	var first:Int;
	var isTail:Bool;
	/** Things attached to a wing hang from this bone's rotation instead, so they still point down when the wings are lowered. -1 for the rest. **/
	var hangsFrom:Int;
}

typedef WingBone =
{
	/** 0 is the closest to the body **/
	var index:Int;
	var first:Int;
	/** Bones of the entire wing, only on the first one **/
	var length:Int;
	/** 1 is left, -1 is right **/
	var side:Int;
}

/** Finds out which bones are the arms, legs, etc. and moves them **/
class Rig3D
{
	public static final SIDED:Array<String> = ['shoulder', 'arm', 'forearm', 'hand', 'thigh', 'shin', 'foot'];

	public var names(default, null):Array<String>;
	public var parents(default, null):Array<Int>;
	public var rest(default, null):Array<Vec>;

	/** Node of each body part, like "hips" or "forearmL" **/
	public var parts(default, null):Map<String, Int> = [];
	/** Bones between the hips and the neck **/
	public var spine(default, null):Array<Int> = [];
	/** Without the hips and arms the entire model gets moved instead **/
	public var isHumanoid(default, null):Bool = false;

	/** Makes the head look at the camera, from 0 to 1. `cameraYaw` is where the entire body is looking, in degrees. **/
	public var lookAmount:Float = 0;
	public var cameraYaw:Float = 0;
	/** Degrees that the wings are lowered, since open wings can take a lot of space **/
	public var wingsDown:Float = 0;

	/** Of the highest bone **/
	public var height(default, null):Float;
	public var physics(default, null):PhysBones;

	public var rotations:Array<Quat>;
	public var positions:Array<Vec>;

	var partOf:Map<Int, String> = [];
	var fingers:Map<Int, Bool> = []; // true is left
	var chains:Map<Int, LooseChain> = [];
	var wings:Map<Int, WingBone> = [];

	// Found only once, since looking for these on every frame is slow
	var restDirections:Array<Vec> = [];
	var thumbs:Array<Bool> = [];
	var indexes:Array<Bool> = [];
	/** Like "L-index-1", so they can be found on another skeleton **/
	var fingerKeys:Map<Int, String> = [];
	var fingerNodes:Map<String, Int> = [];

	/** Capsules that go from a part to another, and their size compared to the height. Physics of other characters collide with them. **/
	static final BODY:Array<{from:String, to:String, size:Float}> = [
		{from: 'hips', to: 'neck', size: 0.085}, {from: 'neck', to: 'head', size: 0.06}, {from: 'head', to: 'head', size: 0.085},
		{from: 'armL', to: 'forearmL', size: 0.032}, {from: 'forearmL', to: 'handL', size: 0.028}, {from: 'handL', to: 'handL', size: 0.035},
		{from: 'armR', to: 'forearmR', size: 0.032}, {from: 'forearmR', to: 'handR', size: 0.028}, {from: 'handR', to: 'handR', size: 0.035},
		{from: 'thighL', to: 'shinL', size: 0.052}, {from: 'shinL', to: 'footL', size: 0.038},
		{from: 'thighR', to: 'shinR', size: 0.052}, {from: 'shinR', to: 'footR', size: 0.038}
	];
	/** Two nodes and a size in meters **/
	public var body(get, null):Array<{from:Int, to:Int, size:Float}>;
	function get_body()
	{
		if (body == null) body = [
			for (shape in BODY) if (parts.exists(shape.from) && parts.exists(shape.to)) {from: parts.get(shape.from), to: parts.get(shape.to), size: shape.size * height}
		];
		return body;
	}

	/** `custom` can have the names of the bones, for the ones that aren't found automatically. An empty name means that there isn't one. **/
	public function new(names:Array<String>, parents:Array<Int>, rest:Array<Vec>, ?custom:Map<String, String>)
	{
		this.names = names;
		this.parents = parents;
		this.rest = rest;
		reset();
		findParts(custom);
		height = 0.01;
		for (pos in rest) height = Math.max(height, pos.y);
		physics = new PhysBones(this);
	}

	public function reset()
	{
		rotations = [for (_ in names) new Quat()];
		positions = rest.copy();
	}

	// ------------------------------------------------------------------ Finding the bones

	static function clean(name:String):String
	{
		var colon:Int = name.lastIndexOf(':'); // "mixamorig:Hips"
		if (colon >= 0) name = name.substr(colon + 1);
		name = ~/^(mixamorig[0-9]*|bip0*1|j_bip|def|org|bone|b)[_\-. ]+/i.replace(name, '');
		return name;
	}

	/** Returns 'L', 'R' or an empty string **/
	static function sideOf(name:String):String
	{
		if (~/(^|[_\-. ])(l|left)([_\-. ]|$)/i.match(name) || ~/left/i.match(name)) return 'L';
		if (~/(^|[_\-. ])(r|right)([_\-. ]|$)/i.match(name) || ~/right/i.match(name)) return 'R';
		return '';
	}

	static function partName(name:String):String
	{
		var side:String = sideOf(name);
		var n:String = ~/(^|[_\-. ])(l|r|c|left|right)(?=[_\-. ]|$)/gi.replace(name, ' ');
		n = ~/left|right/gi.replace(n, '').toLowerCase();
		n = ~/[^a-z0-9]/g.replace(n, '');
		if (~/twist|roll|ik|pole|target|helper|end$/.match(n)) return null;

		if (side == '')
			return switch (n)
			{
				case 'hips', 'hip', 'pelvis', 'cog': 'hips';
				case 'neck', 'neck1', 'neck01': 'neck';
				case 'head': 'head';
				case 'jaw', 'chin', 'mandible': 'jaw';
				default: null;
			}

		n = ~/0*1?$/.replace(n, '');
		return switch (n)
		{
			case 'shoulder', 'clavicle', 'collar', 'collarbone': 'shoulder$side';
			case 'upperarm', 'arm', 'uparm', 'armupper', 'bicep': 'arm$side';
			case 'forearm', 'lowerarm', 'elbow', 'armlower', 'lowarm': 'forearm$side';
			case 'hand', 'wrist', 'palm': 'hand$side';
			case 'thigh', 'upleg', 'upperleg', 'legupper', 'upperthigh': 'thigh$side';
			case 'shin', 'calf', 'lowerleg', 'leg', 'knee', 'leglower', 'lowleg': 'shin$side';
			case 'foot', 'ankle': 'foot$side';
			default: null;
		}
	}

	function findParts(custom:Map<String, String>)
	{
		for (i => name in names)
		{
			var part:String = null;
			if (custom != null)
				for (key => bone in custom)
					if (bone == name) part = key;
			if (part != null || (part = partName(clean(name))) != null)
				if (!parts.exists(part) || (custom != null && custom.get(part) == name)) parts.set(part, i);
		}
		if (!parts.exists('hips')) // Not in the list above because some skeletons have both
			for (i => name in names)
				if (!parts.exists('hips') && ~/^(waist|lower_?body|hip_?bone)$/i.match(clean(name))) parts.set('hips', i);
		if (custom != null)
			for (key => bone in custom)
				if (bone == '') parts.remove(key);
		for (part => node in parts) partOf.set(node, part);

		isHumanoid = parts.exists('hips') && parts.exists('armL') && parts.exists('armR');

		var top:Int = parts.exists('neck') ? parts.get('neck') : (parts.exists('head') ? parts.get('head') : -1);
		if (isHumanoid && top >= 0 && isInside(top, parts.get('hips')))
		{
			var node:Int = parents[top];
			while (node != parts.get('hips'))
			{
				spine.unshift(node);
				node = parents[node];
			}
		}

		restDirections = [for (i in 0...names.length) partOf.exists(i) ? restDirection(partOf.get(i)) : null];
		thumbs = [for (name in names) ~/thumb/i.match(name)];
		indexes = [for (name in names) ~/index/i.match(name)];

		var fingerName:EReg = ~/thumb|index|middle|ring|pinky|little|finger/i;
		var looseName:EReg = ~/tail|hair|mane|bang|poof|fluff|skirt|cloth|scarf|cape|antenna|breast|ribbon|tendril|(^|[^a-z])ears?([^a-z]|parent|$)/i;
		var camelEar:EReg = ~/[a-z]Ear([^a-z]|$)/;
		for (i => name in names)
		{
			if (partOf.exists(i)) continue;
			if (parts.exists('handL') && isInside(i, parts.get('handL')) && fingerName.match(name)) fingers.set(i, true);
			else if (parts.exists('handR') && isInside(i, parts.get('handR')) && fingerName.match(name)) fingers.set(i, false);

			if (fingers.exists(i))
			{
				var key:String = fingerKey(name, fingers.get(i));
				if (key == null || fingerNodes.exists(key)) continue;
				fingerKeys.set(i, key);
				fingerNodes.set(key, i);
			}
			else if (~/wing|flight/i.match(name) && !~/root|parent/i.match(name) && Math.abs(rest[i].x) > 0.001)
			{
				var before:WingBone = wings.get(parents[i]);
				var wing:WingBone = {index: before != null ? before.index + 1 : 0, first: before != null ? before.first : i, length: 1, side: rest[i].x > 0 ? 1 : -1};
				wings.set(i, wing);
				var first:WingBone = wings.get(wing.first);
				if (first.length <= wing.index) first.length = wing.index + 1;
			}
			else if (looseName.match(name) || camelEar.match(name))
			{
				var before:LooseChain = chains.get(parents[i]);
				chains.set(i, {
					node: i,
					index: before != null ? before.index + 1 : 0,
					first: before != null ? before.first : i,
					isTail: ~/tail/i.match(name) && !~/pony|hair|mane/i.match(name),
					hangsFrom: before == null && wings.exists(parents[i]) ? parents[wings.get(parents[i]).first] : -1
				});
			}
		}
	}

	static function fingerKey(name:String, isLeft:Bool):String
	{
		var finger:EReg = ~/thumb|index|middle|ring|pinky|little/i;
		if (!finger.match(name)) return null;
		var type:String = finger.matched(0).toLowerCase();
		if (type == 'little') type = 'pinky';

		var rest:String = finger.matchedRight();
		var number:EReg = ~/[0-9]+/;
		var index:Int = 1;
		if (number.match(rest)) index = Std.parseInt(number.matched(0));
		else if (~/intermediate|mid/i.match(rest)) index = 2;
		else if (~/distal|tip|end/i.match(rest)) index = 3;
		return (isLeft ? 'L-' : 'R-') + '$type-$index';
	}

	public function isInside(node:Int, parent:Int):Bool
	{
		while (node >= 0)
		{
			if (node == parent) return true;
			node = parents[node];
		}
		return false;
	}

	/** By body part, or by its name. -1 if it doesn't exist. **/
	public function findNode(name:String):Int
		return parts.exists(name) ? parts.get(name) : names.indexOf(name);

	/** The body part that a bone is, or its name. The opposite of `findNode`. **/
	public function keyOf(node:Int):String
		return partOf.exists(node) ? partOf.get(node) : names[node];

	/** 0 if it's a finger of the left hand, 1 if it's of the right one, or -1 **/
	public function fingerSide(node:Int):Int
		return fingers.exists(node) ? (fingers.get(node) ? 0 : 1) : -1;

	/** Meters that a 1 means when moving the body **/
	public function moveScale():Float
		return isHumanoid ? rest[parts.get('hips')].y : height * 0.5;

	inline function part(name:String):Int
		return parts.exists(name) ? parts.get(name) : -1;

	/** Direction of a limb on the rest pose **/
	function restDirection(name:String):Vec
	{
		var side:String = name.charAt(name.length - 1);
		var next:Int = switch (name.substr(0, name.length - 1))
		{
			case 'shoulder': part('arm$side');
			case 'arm': part('forearm$side');
			case 'forearm': part('hand$side');
			case 'thigh': part('shin$side');
			case 'shin': part('foot$side');
			default: -1;
		}
		return next < 0 ? null : rest[next].sub(rest[part(name)]);
	}

	// ------------------------------------------------------------------ Moving them

	public function applyPose(pose:Pose3D, beat:Float)
	{
		if (!isHumanoid)
		{
			applySimplePose(pose);
			return;
		}

		var hips:Int = part('hips');
		var hipHeight:Float = rest[hips].y;
		var chest:Quat = null;
		for (i in 0...names.length)
		{
			var parent:Int = parents[i];
			var parentTurn:Quat = parent >= 0 ? rotations[parent] : new Quat();
			positions[i] = parent >= 0 ? positions[parent].add(parentTurn.rotate(rest[i].sub(rest[parent]))) : rest[i];
			rotations[i] = parentTurn;

			if (i == hips)
			{
				positions[i] = rest[i].add(pose.get(Pose3D.HIPS).scale(hipHeight));
				rotations[i] = pose.turn(Pose3D.HIPS_TURN);
				continue;
			}
			var spineIndex:Int = spine.indexOf(i);
			if (spineIndex >= 0)
			{
				rotations[i] = parentTurn * pose.turn(Pose3D.SPINE, 1 / spine.length);
				if (spineIndex == spine.length - 1) chest = rotations[i];
				continue;
			}

			var name:String = partOf.get(i);
			if (name == null)
			{
				if (fingers.exists(i)) rotations[i] = parentTurn * fingerTurn(i, pose);
				else if (chains.exists(i)) rotations[i] = looseParent(chains.get(i), parentTurn) * looseTurn(chains.get(i), beat);
				else if (wings.exists(i)) rotations[i] = parentTurn * wingTurn(i, beat);
				continue;
			}

			var body:Quat = chest != null ? chest : rotations[hips];
			switch (name)
			{
				case 'neck':
					rotations[i] = parentTurn * pose.turn(Pose3D.NECK);
					lookAtCamera(i, 0.4);
				case 'head':
					rotations[i] = parentTurn * pose.turn(Pose3D.HEAD);
					lookAtCamera(i, 1);
				case 'shoulderL': rotations[i] = parentTurn * pose.turn(Pose3D.SHOULDER_L);
				case 'shoulderR': rotations[i] = parentTurn * pose.turn(Pose3D.SHOULDER_R);
				case 'armL': aim(i, parentTurn, body.rotate(pose.get(Pose3D.ARM_L)));
				case 'armR': aim(i, parentTurn, body.rotate(pose.get(Pose3D.ARM_R)));
				case 'forearmL', 'forearmR':
					var isLeft:Bool = name == 'forearmL';
					var direction:Vec = pose.get(isLeft ? Pose3D.FOREARM_L : Pose3D.FOREARM_R);
					aim(i, parentTurn, body.rotate(direction));
					var twist:Float = palmTwist(rotations[i], direction, body, isLeft ? 1 : -1);
					if (isLeft) twistL = Quat.axis(body.rotate(direction), twist * 0.45);
					else twistR = Quat.axis(body.rotate(direction), twist * 0.45);
					rotations[i] = Quat.axis(body.rotate(direction), twist * 0.55) * rotations[i];
				case 'handL': rotations[i] = twistL * parentTurn * pose.turn(Pose3D.HAND_L);
				case 'handR': rotations[i] = twistR * parentTurn * pose.turn(Pose3D.HAND_R);
				case 'thighL': bendLeg(true, pose.get(Pose3D.FOOT_L), pose.get(Pose3D.KNEE_L), hipHeight);
				case 'thighR': bendLeg(false, pose.get(Pose3D.FOOT_R), pose.get(Pose3D.KNEE_R), hipHeight);
				case 'shinL': aim(i, parentTurn, ankleL.sub(positions[i]));
				case 'shinR': aim(i, parentTurn, ankleR.sub(positions[i]));
				case 'footL', 'footR':
					// Stays flat, pointing to the same place as the knee
					var knee:Vec = pose.get(name == 'footL' ? Pose3D.KNEE_L : Pose3D.KNEE_R);
					var lift:Float = pose.get(name == 'footL' ? Pose3D.FOOT_L : Pose3D.FOOT_R).y;
					rotations[i] = Quat.euler(Math.min(60, lift * 300), Math.atan2(knee.x, Math.max(0.01, knee.z)) * 180 / Math.PI * 0.7, 0)
						* pose.turn(name == 'footL' ? Pose3D.FOOT_TURN_L : Pose3D.FOOT_TURN_R);
				default:
			}
		}
	}

	/** The bone on the other side of the body for each one, or itself if there isn't one **/
	var pairs:Array<Int> = null;
	var mirrorTurns:Array<Quat> = [];
	var mirrorMoves:Array<Vec> = [];

	/** Names can be anything, but the skeleton should be the same on both sides **/
	function findPairs()
	{
		pairs = [];
		for (i in 0...names.length)
		{
			var parent:Int = parents[i] >= 0 ? pairs[parents[i]] : -1;
			var place:Vec = flip(rest[i]);
			var best:Int = i;
			var closest:Float = height * 0.02;
			for (other in 0...names.length)
			{
				if (parents[other] != parent) continue;
				var distance:Float = rest[other].sub(place).length();
				// More than one bone can be on the same place
				if (sideOf(names[other]) == sideOf(names[i]) && other != i) distance += height * 0.005;
				if (distance < closest)
				{
					closest = distance;
					best = other;
				}
			}
			pairs.push(best);
		}
	}

	static inline function flip(v:Vec):Vec
		return new Vec(-v.x, v.y, v.z);

	/** Turns the current pose into its reflection **/
	public function mirror()
	{
		if (pairs == null) findPairs();
		for (i in 0...names.length)
		{
			var parent:Int = parents[i];
			var back:Quat = parent >= 0 ? rotations[parent].inverse() : new Quat();
			var turn:Quat = back * rotations[i];
			mirrorTurns[i] = new Quat(turn.x, -turn.y, -turn.z, turn.w);
			// Only how far it is from its place, since that depends on the pose and not on the skeleton
			mirrorMoves[i] = flip(parent >= 0 ? back.rotate(positions[i].sub(positions[parent])).sub(rest[i].sub(rest[parent])) : positions[i].sub(rest[i]));
		}
		for (i in 0...names.length)
		{
			var parent:Int = parents[i];
			var move:Vec = mirrorMoves[pairs[i]];
			var turn:Quat = mirrorTurns[pairs[i]];
			rotations[i] = parent >= 0 ? rotations[parent] * turn : turn;
			positions[i] = parent >= 0 ? positions[parent].add(rotations[parent].rotate(rest[i].sub(rest[parent]).add(move))) : rest[i].add(move);
		}
	}

	function lookAtCamera(node:Int, amount:Float)
	{
		if (lookAmount == 0) return;
		var forward:Vec = rotations[node].rotate(new Vec(0, 0, 1));
		if (Math.abs(forward.x) + Math.abs(forward.z) < 0.2) return; // Looking at the floor or the sky

		var angle:Float = Math.atan2(forward.x, forward.z) * 180 / Math.PI + cameraYaw;
		angle -= Math.round(angle / 360) * 360;
		// Not while lying down or upside down
		amount *= Math.max(0, Math.min(1, rotations[node].rotate(new Vec(0, 1, 0)).y * 2));
		rotations[node] = Quat.euler(0, -angle * lookAmount * amount, 0) * rotations[node];
	}

	/** Turns a bone as little as possible to make it point somewhere **/
	function aim(node:Int, parentTurn:Quat, direction:Vec)
	{
		var dir:Vec = restDirections[node];
		if (dir != null) rotations[node] = parentTurn * Quat.between(dir, parentTurn.inverse().rotate(direction));
	}

	// How much the hands have to turn on top of what the forearms do
	var twistL:Quat = new Quat();
	var twistR:Quat = new Quat();

	/**
	 * Degrees that a forearm has to turn around itself to have the palm on a natural place: looking forward if the arm is up,
	 * to the body if it's down, etc. Without this the palms look away from the body when the arms go up.
	 */
	static function palmTwist(forearm:Quat, direction:Vec, body:Quat, side:Int):Float
	{
		var d:Vec = direction.normalized();
		var out:Float = d.x * side;
		var up:Float = d.y > 0 ? d.y * d.y : 0;
		var down:Float = d.y < 0 ? d.y * d.y : 0;
		var front:Float = d.z > 0 ? d.z * d.z : 0;
		var back:Float = d.z < 0 ? d.z * d.z : 0;
		var outside:Float = out > 0 ? out * out : 0;
		var inside:Float = out < 0 ? out * out : 0;
		var palm:Vec = new Vec(-side * (up * 0.25 + down + front * 0.5 + back), -front * 0.85 - outside * 0.8 - inside * 0.3, up + outside * 0.6 - inside);

		var axis:Vec = body.rotate(d);
		var from:Vec = forearm.rotate(new Vec(0, -1, 0)); // The palms look down on rest poses
		from = from.sub(axis.scale(from.dot(axis)));
		var to:Vec = body.rotate(palm);
		to = to.sub(axis.scale(to.dot(axis)));
		if (from.length() < 0.05 || to.length() < 0.05) return 0;
		return Math.atan2(from.cross(to).dot(axis), from.dot(to)) * 180 / Math.PI;
	}

	var ankleL:Vec = new Vec();
	var ankleR:Vec = new Vec();

	function bendLeg(isLeft:Bool, footOffset:Vec, kneeDirection:Vec, scale:Float)
	{
		var thigh:Int = part(isLeft ? 'thighL' : 'thighR');
		var shin:Int = part(isLeft ? 'shinL' : 'shinR');
		var foot:Int = part(isLeft ? 'footL' : 'footR');
		if (shin < 0 || foot < 0) return;

		var start:Vec = positions[thigh];
		var target:Vec = rest[foot].add(footOffset.scale(scale));
		var upper:Float = rest[shin].sub(rest[thigh]).length();
		var lower:Float = rest[foot].sub(rest[shin]).length();

		var line:Vec = target.sub(start);
		var length:Float = Math.max(Math.abs(upper - lower) * 1.02, Math.min(line.length(), (upper + lower) * 0.999));
		var forward:Vec = line.normalized();
		target = start.add(forward.scale(length));

		// Distance from the hip to the point of the line that's closest to the knee
		var along:Float = (upper * upper - lower * lower + length * length) / (2 * length);
		var out:Float = Math.sqrt(Math.max(0, upper * upper - along * along));
		var bend:Vec = kneeDirection.sub(forward.scale(kneeDirection.dot(forward))).normalized();
		var knee:Vec = start.add(forward.scale(along)).add(bend.scale(out));

		if (isLeft) ankleL = target;
		else ankleR = target;
		aim(thigh, rotations[parents[thigh]], knee.sub(start));
	}

	function fingerTurn(node:Int, pose:Pose3D):Quat
	{
		var side:Int = fingers.get(node) ? 0 : 1;
		var amount:Float = pose.values[Pose3D.FISTS + side];
		if (indexes[node]) amount *= 1 - pose.values[Pose3D.POINT + side];
		return fistTurn(node, amount);
	}

	/** `amount` goes from 0 (open) to 1 (closed) **/
	public function fistTurn(node:Int, amount:Float):Quat
	{
		var isLeft:Bool = fingers.get(node);
		if (thumbs[node]) return thumbTurn(node, isLeft, amount);

		// The palms look down on rest poses
		var hand:Vec = rest[node].sub(rest[part(isLeft ? 'handL' : 'handR')]);
		return Quat.axis(hand.cross(new Vec(0, -1, 0)), 72 * amount);
	}

	var thumbAxes:Array<Array<Float>> = []; // Not vectors, since `MathPool` would reuse them
	var thumbAngles:Array<Float> = [];

	/** Folds the thumb over the other fingers **/
	function thumbTurn(node:Int, isLeft:Bool, amount:Float):Quat
	{
		if (amount == 0) return new Quat();
		if (thumbAxes[node] == null)
		{
			var first:Int = node;
			while (thumbs[parents[first]]) first = parents[first];
			var last:Int = node;
			var bones:Int = 0;
			for (i in 0...names.length)
				if (thumbs[i] && isInside(i, first))
				{
					bones++;
					if (rest[i].sub(rest[first]).length() > rest[last].sub(rest[first]).length()) last = i;
				}
			var from:Vec = rest[last].sub(rest[last == first ? part(isLeft ? 'handL' : 'handR') : first]).normalized();
			var to:Vec = new Vec(isLeft ? 0.7 : -0.7, -0.5, -0.35).normalized();
			var axis:Vec = from.cross(to);
			thumbAxes[node] = [axis.x, axis.y, axis.z];
			// The base moves less than the rest
			var share:Float = bones < 2 ? 1 : node == first ? 0.25 : 0.75 / (bones - 1);
			thumbAngles[node] = Math.acos(Math.max(-1, Math.min(1, from.dot(to)))) * 180 / Math.PI * share;
		}
		var axis:Array<Float> = thumbAxes[node];
		return Quat.axis(new Vec(axis[0], axis[1], axis[2]), thumbAngles[node] * amount);
	}

	inline function looseParent(chain:LooseChain, parentTurn:Quat):Quat
		return chain.hangsFrom >= 0 ? rotations[chain.hangsFrom] : parentTurn;

	/** These only move a bit by themselves, `PhysBones` does the rest **/
	function looseTurn(chain:LooseChain, beat:Float):Quat
	{
		var sway:Float = physics.swayOf(chain.node);
		var wave:Float = beat * Math.PI - chain.index * 0.55;
		if (chain.isTail) return Quat.euler(chain.index * 0.7 + Math.sin(wave) * 0.8 * sway, Math.cos(wave * 0.5) * 5 * sway, 0);
		return Quat.euler(Math.sin(wave) * 0.6 * sway, 0, 0);
	}

	function wingTurn(node:Int, beat:Float):Quat
	{
		var wing:WingBone = wings.get(node);
		var turn:Quat = Quat.euler(0, 0, Math.sin(beat * Math.PI * 0.5 - wing.index * 0.55) * 0.8 * physics.swayOf(node) * wing.side);
		if (wingsDown == 0) return turn;

		// The outer bones bend more, like a wing closing. Turning all of it from the first one makes the inner feathers go through the body.
		var length:Int = wings.get(wing.first).length;
		var down:Quat = Quat.euler(0, 0, -wingsDown * (wing.index * 2 + 1) / (length * length) * wing.side);
		return wing.index > 0 ? turn * down : Quat.euler(0, wingsDown * 0.4 * wing.side, 0) * turn * down;
	}

	/** If it's a tail, hair, wing, etc. **/
	public function isLoose(node:Int):Bool
		return chains.exists(node) || wings.exists(node);

	/** Bone that it copies the rotation from, or -1 if it's just its parent **/
	public function hangsFrom(node:Int):Int
		return chains.exists(node) ? chains.get(node).hangsFrom : -1;

	/** Moves a bone and everything attached to it, so it can be seen which one it is **/
	public function wiggle(node:Int, time:Float)
	{
		var turn:Quat = Quat.euler(Math.sin(time * 9) * 14, 0, Math.cos(time * 9) * 14);
		var center:Vec = positions[node];
		for (i in 0...names.length)
		{
			if (!isInside(i, node)) continue;
			rotations[i] = turn * rotations[i];
			positions[i] = center.add(turn.rotate(positions[i].sub(center)));
		}
	}

	/** For models without a humanoid skeleton: leans and moves all of it, from the ground **/
	function applySimplePose(pose:Pose3D)
	{
		moveEverything(pose.turn(Pose3D.HIPS_TURN) * pose.turn(Pose3D.SPINE, 0.8), pose.get(Pose3D.HIPS));
	}

	function moveEverything(turn:Quat, move:Vec)
	{
		var offset:Vec = move.scale(height * 0.5);
		offset.y = Math.max(offset.y, -height * 0.04);

		for (i in 0...names.length)
		{
			rotations[i] = turn;
			positions[i] = turn.rotate(rest[i]).add(offset);
		}
	}

	/**
	 * Copies the movement of another skeleton, which can have different names and proportions.
	 * `bounce` makes it follow the music too, 1 is the same as the idle animation.
	 */
	public function applyRetargeted(from:Rig3D, beat:Float, bounce:Float = 0)
	{
		if (!from.isHumanoid) return;

		var down:Float = AnimationSet3D.down(beat) * bounce;
		var headDown:Float = AnimationSet3D.down(beat - 0.08) * bounce;
		var side:Float = AnimationSet3D.side(beat) * bounce;

		var fromHips:Int = from.parts.get('hips');
		var fromHeight:Float = Math.max(0.01, from.rest[fromHips].y);
		var move:Vec = from.positions[fromHips].sub(from.rest[fromHips]).scale(1 / fromHeight).add(new Vec(side * 0.022, -down * 0.05, 0));
		if (!isHumanoid)
		{
			var top:Int = from.spine.length > 0 ? from.spine[from.spine.length - 1] : fromHips;
			moveEverything(Quat.euler(down * 5, side * 3, 0) * from.rotations[top], move);
			return;
		}

		var hips:Int = part('hips');
		var hipHeight:Float = rest[hips].y;
		// How much the bounce turns the body, on top of the animation
		var hipsExtra:Quat = Quat.euler(0, 0, side * 2.5);
		var chestExtra:Quat = hipsExtra;
		var chest:Quat = null;
		for (i in 0...names.length)
		{
			var parent:Int = parents[i];
			var parentTurn:Quat = parent >= 0 ? rotations[parent] : new Quat();
			positions[i] = parent >= 0 ? positions[parent].add(parentTurn.rotate(rest[i].sub(rest[parent]))) : rest[i];
			rotations[i] = parentTurn;

			if (i == hips)
			{
				positions[i] = rest[i].add(move.scale(hipHeight));
				rotations[i] = chest = hipsExtra * from.rotations[fromHips];
				continue;
			}
			var spineIndex:Int = spine.indexOf(i);
			if (spineIndex >= 0)
			{
				if (from.spine.length < 1) continue;
				var amount:Float = (spineIndex + 1) / spine.length;
				var index:Int = Math.round(amount * from.spine.length) - 1;
				chestExtra = hipsExtra * Quat.euler(down * 6 * amount, side * 4 * amount, -side * 3.5 * amount);
				rotations[i] = chest = chestExtra * from.rotations[index < 0 ? fromHips : from.spine[index]];
				continue;
			}

			var name:String = partOf.get(i);
			if (name == null)
			{
				if (fingerKeys.exists(i))
				{
					var finger:Null<Int> = from.fingerNodes.get(fingerKeys.get(i));
					if (finger != null) rotations[i] = parentTurn * (from.rotations[from.parents[finger]].inverse() * from.rotations[finger]);
				}
				else if (chains.exists(i)) rotations[i] = looseParent(chains.get(i), parentTurn) * looseTurn(chains.get(i), beat);
				else if (wings.exists(i)) rotations[i] = parentTurn * wingTurn(i, beat);
				continue;
			}

			var other:Int = from.part(name);
			switch (name)
			{
				case 'thighL', 'thighR':
					copyLeg(from, name == 'thighL', fromHeight, hipHeight);
				case 'shinL': aim(i, parentTurn, ankleL.sub(positions[i]));
				case 'shinR': aim(i, parentTurn, ankleR.sub(positions[i]));
				case 'footL', 'footR':
					rotations[i] = other >= 0 ? from.rotations[other] : new Quat();
				case 'head':
					if (other >= 0) rotations[i] = chestExtra * Quat.euler(headDown * 9 - 2 * bounce, 0, side * 3) * from.rotations[other];
					lookAtCamera(i, 1);
				case 'neck', 'shoulderL', 'shoulderR':
					if (other >= 0) rotations[i] = chestExtra * from.rotations[other];
					if (name == 'neck') lookAtCamera(i, 0.4);
				default: // Arms and hands
					if (other < 0) continue;
					// One of them could be on a T pose, and the other on an A pose
					var limb:Int = name == 'handL' ? part('forearmL') : (name == 'handR' ? part('forearmR') : i);
					var fromLimb:Int = name == 'handL' ? from.part('forearmL') : (name == 'handR' ? from.part('forearmR') : other);
					rotations[i] = chestExtra * from.rotations[other];
					if (limb < 0 || fromLimb < 0 || restDirections[limb] == null || from.restDirections[fromLimb] == null) continue;
					rotations[i] = rotations[i] * Quat.between(restDirections[limb], from.restDirections[fromLimb]);

					if (limb != i || down == 0) continue;
					var direction:Vec = rotations[i].rotate(restDirections[i].normalized());
					var isForearm:Bool = name == 'forearmL' || name == 'forearmR';
					rotations[i] = Quat.between(direction, direction.add(chest.rotate(isForearm ? new Vec(0, -down * 0.3, 0) : new Vec(0, 0, -down * 0.12)))) * rotations[i];
			}
		}
	}

	/** The feet go to the same place, instead of copying the angles, so they don't slide or float if the legs have another length **/
	function copyLeg(from:Rig3D, isLeft:Bool, fromHeight:Float, hipHeight:Float)
	{
		var thigh:Int = from.part(isLeft ? 'thighL' : 'thighR');
		var shin:Int = from.part(isLeft ? 'shinL' : 'shinR');
		var foot:Int = from.part(isLeft ? 'footL' : 'footR');
		if (thigh < 0 || shin < 0 || foot < 0)
		{
			bendLeg(isLeft, new Vec(), new Vec(0, 0, 1), hipHeight);
			return;
		}

		var line:Vec = from.positions[foot].sub(from.positions[thigh]);
		var knee:Vec = from.positions[shin].sub(from.positions[thigh]);
		var length:Float = line.dot(line);
		if (length > 0.000001) knee = knee.sub(line.scale(knee.dot(line) / length));
		// When the leg is straight there's no way to know where the knee goes, other than where the thigh is looking
		knee = knee.scale(1 / fromHeight).add(from.rotations[thigh].rotate(new Vec(0, 0, 0.02)));
		bendLeg(isLeft, from.positions[foot].sub(from.rest[foot]).scale(1 / fromHeight), knee, hipHeight);
	}
}
