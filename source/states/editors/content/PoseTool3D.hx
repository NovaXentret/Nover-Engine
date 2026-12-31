package states.editors.content;

#if cpp
import backend.model3d.ModelView;
import backend.model3d.PoseEdit3D;
import backend.model3d.Quat;
import backend.model3d.Rig3D;
import backend.model3d.Vec;

/** Moves the bones of a model with the mouse. Used by the 3D Character Editor. **/
class PoseTool3D
{
	public static inline final MOVE:Int = 0;
	public static inline final TURN:Int = 1;
	public static inline final ROLL:Int = 2;

	public var rig:Rig3D;
	public var view:ModelView;
	public var keepFeet:Bool = true;
	/** Joints can't turn further than what a body can, unless the animation was already doing it **/
	public var useLimits:Bool = true;

	/** Radius of the rings and length of the arrows, in pixels **/
	public static inline final HANDLE_SIZE:Float = 74;
	static inline final RING_POINTS:Int = 40;
	/** Degrees from the rest pose **/
	static final LIMITS:Map<String, Float> = [
		'neck' => 50, 'head' => 70, 'shoulder' => 40, 'arm' => 150, 'forearm' => 150, 'hand' => 90, 'thigh' => 135, 'shin' => 150, 'foot' => 75
	];
	static inline final SPINE_LIMIT:Float = 50;

	/** Puts the rig on the current moment of the animation, with the edits **/
	var pose:Void->Void;
	/** How much a bone turns right now, in degrees, or `null` **/
	var getValue:String->Array<Float>;
	var setValue:(String, Array<Float>)->Void;

	// When the mouse was pressed
	var node:Int = -1;
	var tool:Int;
	var startX:Float;
	var startY:Float;
	var startPosition:Vec;
	var startMove:Array<Float>;
	/** The arrow or ring that's being used, or `null` if the bone just follows the mouse **/
	var axis:Vec;
	var feet:Array<{position:Vec, rotation:Quat}>;

	public function new(pose:Void->Void, getValue:String->Array<Float>, setValue:(String, Array<Float>)->Void)
	{
		this.pose = pose;
		this.getValue = getValue;
		this.setValue = setValue;
	}

	function direction(x:Float, y:Float, z:Float):Vec
		return (Quat.euler(view.cameraPitch, 0, 0) * Quat.euler(0, view.yaw, 0)).inverse().rotate(new Vec(x, y, z));

	static inline function part(rig:Rig3D, name:String):Int
		return rig.parts.exists(name) ? rig.parts.get(name) : -1;

	/** [first bone, second one, end] if this is the end of an arm or leg **/
	function limbOf(node:Int):Array<Int>
	{
		for (side in ['L', 'R'])
			for (names in [['arm', 'forearm', 'hand'], ['thigh', 'shin', 'foot']])
			{
				var limb:Array<Int> = [for (name in names) part(rig, name + side)];
				if (limb[2] == node && !limb.contains(-1)) return limb;
			}
		return null;
	}

	/** If it follows the mouse with the "Move" tool. The rest of them turn. **/
	public function canMove(node:Int):Bool
		return isHips(node) || limbOf(node) != null || jointBase(node) >= 0;

	inline function isHips(node:Int):Bool
		return rig.isHumanoid && node == part(rig, 'hips');

	/** The bone that moves an elbow or knee **/
	function jointBase(node:Int):Int
	{
		for (side in ['L', 'R'])
		{
			if (node == part(rig, 'forearm$side')) return part(rig, 'arm$side');
			if (node == part(rig, 'shin$side')) return part(rig, 'thigh$side');
		}
		return -1;
	}

	// ---- Arrows and rings

	/** What a tool does with this bone **/
	public function toolFor(node:Int, tool:Int):Int
		return tool == MOVE && !canMove(node) ? TURN : tool;

	/** Where an arrow points to, or what a ring turns around. Rings are the same as the numbers of the "Pose" tab. **/
	function handleAxis(node:Int, tool:Int, index:Int):Vec
	{
		if (tool == ROLL) return direction(0, 0, 1);
		var axis:Vec = new Vec(index == 0 ? 1 : 0, index == 1 ? 1 : 0, index == 2 ? 1 : 0);
		var parent:Int = rig.parents[node];
		return tool == MOVE || parent < 0 ? axis : rig.rotations[parent].rotate(axis);
	}

	public static inline function handleCount(tool:Int):Int
		return tool == ROLL ? 1 : 3;

	/** Points of an arrow (the line, and then the tip) or a ring on the screen. `front` is if it's on the side of the camera. **/
	public function handlePoints(node:Int, tool:Int, index:Int):Array<{x:Float, y:Float, front:Bool}>
	{
		var center:Vec = rig.positions[node];
		var axis:Vec = handleAxis(node, tool, index);
		var camera:Vec = direction(0, 0, 1);
		var size:Float = HANDLE_SIZE / view.pixelsPerMeter;
		var points:Array<Vec> = [];
		if (tool == MOVE)
		{
			var side:Vec = axis.cross(camera);
			if (side.length() < 0.2) return []; // Pointing to the camera
			side = side.normalized().scale(size * 0.09);
			points = [axis.scale(size * 0.2), axis.scale(size), axis.scale(size * 0.83).add(side), axis.scale(size), axis.scale(size * 0.83).sub(side)];
		}
		else
		{
			if (tool == ROLL) size *= 1.12;
			var a:Vec = axis.cross(Math.abs(axis.y) < 0.9 ? new Vec(0, 1, 0) : new Vec(1, 0, 0)).normalized();
			var b:Vec = axis.cross(a);
			for (i in 0...RING_POINTS + 1)
			{
				var angle:Float = i / RING_POINTS * Math.PI * 2;
				points.push(a.scale(Math.cos(angle) * size).add(b.scale(Math.sin(angle) * size)));
			}
		}
		return [
			for (point in points)
			{
				var place = view.project(center.add(point));
				{x: place.x, y: place.y, front: tool != TURN || point.dot(camera) > -size * 0.05};
			}
		];
	}

	/** The arrow or ring that's under the mouse, or -1 **/
	public function findHandle(node:Int, tool:Int, x:Float, y:Float, reach:Float):Int
	{
		var found:Int = -1;
		for (index in 0...handleCount(tool))
		{
			var points = handlePoints(node, tool, index);
			for (i in 1...points.length)
			{
				var from = points[i - 1];
				var to = points[i];
				if (!from.front || !to.front) continue;
				var lineX:Float = to.x - from.x;
				var lineY:Float = to.y - from.y;
				var along:Float = Math.max(0, Math.min(1, ((x - from.x) * lineX + (y - from.y) * lineY) / Math.max(0.0001, lineX * lineX + lineY * lineY)));
				var distance:Float = Math.sqrt(Math.pow(from.x + lineX * along - x, 2) + Math.pow(from.y + lineY * along - y, 2));
				if (distance >= reach) continue;
				reach = distance;
				found = index;
			}
		}
		return found;
	}

	/** Degrees that a ring turns when the mouse moves **/
	function ringTurn(x:Float, y:Float, moveX:Float, moveY:Float):Float
	{
		var camera:Vec = direction(0, 0, 1);
		var center = view.project(startPosition);
		var facing:Float = axis.dot(camera);
		if (Math.abs(facing) < 0.3)
		{
			// Seen from the side, so it moves like a wheel
			var front = view.project(startPosition.add(axis.cross(camera).normalized()));
			var lineX:Float = front.x - center.x;
			var lineY:Float = front.y - center.y;
			return (moveX * lineX + moveY * lineY) / Math.sqrt(lineX * lineX + lineY * lineY) / HANDLE_SIZE * 180 / Math.PI;
		}

		var right:Vec = direction(1, 0, 0);
		var up:Vec = direction(0, 1, 0);
		function pointAt(x:Float, y:Float):Vec
		{
			var point:Vec = right.scale(x - center.x).add(up.scale(center.y - y));
			return point.sub(camera.scale(point.dot(axis) / facing));
		}
		var from:Vec = pointAt(x - moveX, y - moveY);
		var to:Vec = pointAt(x, y);
		return Math.atan2(from.cross(to).dot(axis), from.dot(to)) * 180 / Math.PI;
	}

	// ---- Moving

	/** `handle` is the arrow or ring that was clicked, or -1 for the bone itself **/
	public function start(node:Int, tool:Int, x:Float, y:Float, handle:Int = -1)
	{
		this.node = node;
		this.tool = tool = toolFor(node, tool);
		startX = x;
		startY = y;
		pose();
		startPosition = rig.positions[node];
		axis = handle >= 0 ? handleAxis(node, tool, handle) : null;
		startMove = getValue(PoseEdit3D.MOVE);
		if (startMove == null) startMove = [0, 0, 0];
		rememberFeet();
	}

	/** `moveX, moveY` is how much the mouse moved since the last call **/
	public function drag(x:Float, y:Float, moveX:Float, moveY:Float)
	{
		pose();
		if (axis != null && tool != MOVE) turnFrom(node, Quat.axis(axis, ringTurn(x, y, moveX, moveY)));
		else if (tool == ROLL)
		{
			var center = view.project(rig.positions[node]);
			var angle:Float = Math.atan2(y - center.y, x - center.x) - Math.atan2(y - moveY - center.y, x - moveX - center.x);
			angle = Math.atan2(Math.sin(angle), Math.cos(angle)) * 180 / Math.PI;
			turnFrom(node, Quat.axis(direction(0, 0, 1), -angle));
		}
		else if (tool == TURN)
			turnFrom(node, Quat.axis(direction(0, 1, 0), moveX * 0.5) * Quat.axis(direction(1, 0, 0), moveY * 0.5));
		else
		{
			// Follows the mouse, without getting closer or further from the camera
			var right:Vec = direction(1, 0, 0);
			var pixels:Float = view.project(startPosition.add(right)).x - view.project(startPosition).x;
			var target:Vec = startPosition.add(right.scale((x - startX) / pixels)).add(direction(0, 1, 0).scale((startY - y) / pixels));
			if (axis != null)
			{
				// Only the part that goes with the arrow
				var from = view.project(startPosition);
				var to = view.project(startPosition.add(axis));
				var lineX:Float = to.x - from.x;
				var lineY:Float = to.y - from.y;
				target = startPosition.add(axis.scale(((x - startX) * lineX + (y - startY) * lineY) / Math.max(0.0001, lineX * lineX + lineY * lineY)));
			}

			var limb:Array<Int> = limbOf(node);
			if (isHips(node))
			{
				var moved:Vec = target.sub(startPosition).scale(1 / rig.moveScale());
				moveBody([startMove[0] + moved.x, startMove[1] + moved.y, startMove[2] + moved.z]);
			}
			else if (limb != null) reach(limb, target);
			else
			{
				var base:Int = jointBase(node);
				turn(base, Quat.between(rig.positions[node].sub(rig.positions[base]), target.sub(rig.positions[base])), useLimits);
			}
		}
	}

	public function moveBody(value:Array<Float>)
	{
		setValue(PoseEdit3D.MOVE, value);
		if (keepFeet) returnFeet();
	}

	function turnFrom(node:Int, extra:Quat)
	{
		turn(node, extra, useLimits);
		if (keepFeet && isHips(node)) returnFeet();
	}

	/** Call it before moving the hips **/
	public function rememberFeet()
	{
		pose();
		feet = [
			for (name in ['footL', 'footR'])
			{
				var foot:Int = part(rig, name);
				foot >= 0 ? {position: rig.positions[foot], rotation: rig.rotations[foot]} : null;
			}
		];
	}

	/** Puts the feet back where they were **/
	public function returnFeet()
	{
		for (i => name in ['footL', 'footR'])
		{
			if (feet == null || feet[i] == null) continue;
			var limb:Array<Int> = limbOf(part(rig, name));
			if (limb != null) reach(limb, feet[i].position, feet[i].rotation);
		}
	}

	/** Adds a rotation that uses the directions of the model, instead of the ones of the bone **/
	function turn(node:Int, extra:Quat, limited:Bool = false)
	{
		pose();
		var name:String = rig.keyOf(node);
		var parent:Int = rig.parents[node];
		var base:Quat = parent >= 0 ? rig.rotations[parent] : new Quat();
		var last:Array<Float> = getValue(name);
		var now:Quat = last != null ? Quat.euler(last[0], last[1], last[2]) : new Quat();
		extra = base.inverse() * extra * base;
		if (limited)
		{
			var before:Quat = base.inverse() * rig.rotations[node];
			extra = limit(node, before, (extra * before).normalized()) * before.inverse();
		}
		setValue(name, (extra * now).normalized().toEuler());
		pose();
	}

	/** Both are from the point of view of the bone that it's attached to. The rest pose has no rotation. **/
	function limit(node:Int, before:Quat, after:Quat):Quat
	{
		var key:String = rig.keyOf(node);
		var name:String = key.endsWith('L') || key.endsWith('R') ? key.substr(0, key.length - 1) : key;
		var max:Float = LIMITS.exists(name) ? LIMITS.get(name) : (rig.isHumanoid && rig.spine.contains(node) ? SPINE_LIMIT : 180);
		if (name == 'shin' && rig.isHumanoid)
		{
			// Knees don't bend forward
			var line:Vec = new Vec(0, -1, 0);
			var forward:Float = Math.max(0.05, before.rotate(line).z);
			var now:Vec = after.rotate(line);
			if (now.z > forward)
			{
				var side:Vec = new Vec(now.x, now.y, 0).normalized().scale(Math.sqrt(1 - Math.min(1, forward * forward)));
				after = Quat.between(now, side.add(new Vec(0, 0, forward))) * after;
			}
		}
		max = Math.max(max, angleOf(before));
		var angle:Float = angleOf(after);
		if (angle <= max) return after;
		if (after.w < 0) after = new Quat(-after.x, -after.y, -after.z, -after.w);
		return Quat.axis(new Vec(after.x, after.y, after.z), max);
	}

	static function angleOf(turn:Quat):Float
		return Math.acos(Math.min(1, Math.abs(turn.w))) * 360 / Math.PI;

	/** Bends an arm or leg to put its end somewhere **/
	function reach(limb:Array<Int>, target:Vec, ?endRotation:Quat)
	{
		pose();
		var start:Vec = rig.positions[limb[0]];
		var joint:Vec = rig.positions[limb[1]];
		var end:Vec = rig.positions[limb[2]];
		var freeEnd:Bool = endRotation == null;
		if (freeEnd) endRotation = rig.rotations[limb[2]];

		var upper:Float = joint.sub(start).length();
		var lower:Float = end.sub(joint).length();
		var line:Vec = target.sub(start);
		var forward:Vec = line.normalized();
		var length:Float = Math.max(Math.abs(upper - lower) * 1.02, Math.min(line.length(), (upper + lower) * 0.9995));
		if (length < 0.0001) return;
		target = start.add(forward.scale(length));

		// The elbow or knee stays on the side where it was. If the limb is straight, knees go forward and elbows backward.
		var oldLine:Vec = end.sub(start).normalized();
		var bend:Vec = joint.sub(start);
		bend = bend.sub(oldLine.scale(bend.dot(oldLine)));
		if (bend.length() < upper * 0.03)
		{
			var isLeg:Bool = rig.keyOf(limb[2]).startsWith('foot');
			var hips:Int = part(rig, 'hips');
			bend = rig.rotations[hips].rotate(new Vec(0, 0, isLeg ? 1 : -1)).scale(upper * 0.05).add(bend);
		}
		bend = Quat.between(oldLine, forward).rotate(bend);
		bend = bend.sub(forward.scale(bend.dot(forward)));
		if (useLimits && rig.isHumanoid && rig.keyOf(limb[2]).startsWith('foot'))
		{
			// Knees go to the front of the body
			var front:Vec = rig.rotations[part(rig, 'hips')].rotate(new Vec(0, 0, 1));
			front = front.sub(forward.scale(front.dot(forward)));
			if (front.length() > 0.2 && bend.dot(front) < 0) bend = bend.sub(front.scale(bend.dot(front) / front.dot(front) * 1.02));
		}
		bend = bend.normalized();

		var along:Float = (upper * upper - lower * lower + length * length) / (2 * length);
		var out:Float = Math.sqrt(Math.max(0, upper * upper - along * along));
		var wanted:Vec = start.add(forward.scale(along)).add(bend.scale(out));

		turn(limb[0], Quat.between(joint.sub(start), wanted.sub(start)));
		turn(limb[1], Quat.between(rig.positions[limb[2]].sub(rig.positions[limb[1]]), target.sub(rig.positions[limb[1]])));
		turn(limb[2], endRotation * rig.rotations[limb[2]].inverse(), freeEnd && useLimits);
	}
}
#end
