package states.editors;

#if cpp
import backend.model3d.Animator3D;
import backend.model3d.ModelActor;
import backend.model3d.NativeModel;
import backend.model3d.PoseEdit3D;
import backend.model3d.Quat;
import backend.model3d.Rig3D;
import backend.model3d.Vec;
import haxe.Json;
import objects.Character;
import objects.Character3D;
import backend.StageData;
import openfl.display.BitmapData;
import openfl.display.Shape;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.net.FileReference;
import states.editors.content.ModelFaceList;
import states.editors.content.ModelTimeline;
import states.editors.content.PoseTool3D;
import states.editors.content.Prompt;
import states.editors.content.PsychJsonPrinter;

/**
 * Character editor for 3D models: poses, expressions, animations and how the model looks.
 * The changes to the animations go on the JSON of the character ("edits"), so the FBX and the animation sets stay the same.
 */
class ModelEditorState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	static inline final LEFT_WIDTH:Int = 210;
	static inline final RIGHT_WIDTH:Int = 348;
	static inline final TIMELINE_Y:Int = 618;
	static inline final LIST_ROWS:Int = 17;
	static inline final LIST_Y:Int = 172;
	static inline final FRAME:Float = 1 / 24;

	var charName:String;
	/** The entire JSON of the character. This editor only changes "animations" and "model3D". **/
	var json:Dynamic;
	var data:ModelData;
	var anims:Array<AnimArray>;
	/** `null` if the JSON had its own list of animations **/
	var defaultList:String = null;

	var actor:ModelActor;
	var modelSprite:FlxSprite;
	var missing:Array<String> = [];
	var tool:PoseTool3D;

	var curAnim:Int = 0;
	var time:Float = 0;
	/** Keeps going while an animation plays, for the ones that bounce with the music **/
	var beat:Float = 0;
	var playing:Bool = true;
	var pendingTime:Float = 0;

	// Camera
	var yaw:Float = 0;
	var pitch:Float = 4;
	var zoom:Float = 1;
	var panX:Float = 0;
	/** Height of the model that's on the center of the view, in meters **/
	var lookY:Float = 0;
	/** Pixels per meter to see the entire model **/
	var fitScale:Float = 100;

	var camHUD:FlxCamera;
	var floor:FlxSpriteGroup;
	var bones:FlxSpriteGroup;
	var dots:FlxSpriteGroup;
	var handles:FlxSpriteGroup;
	var boneLabel:FlxText;
	var status:FlxText;
	var statusTime:Float = 0;
	var help:FlxSpriteGroup;

	var selectedBone:Int = -1;
	var hoveredBone:Int = -1;
	/** Arrow or ring of the selected bone **/
	var hoveredHandle:Int = -1;
	var draggingBone:Bool = false;
	var draggingView:Int = 0;

	var history:Array<String> = [];
	var historyAt:Int = 0;
	var unsaved:Bool = false;

	public function new(?charName:String)
	{
		this.charName = charName;
		super();
	}

	// ------------------------------------------------------------------ Loading

	static function findCharacters():Array<String>
	{
		var list:Array<String> = [];
		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'characters/'))
			for (file in NativeFileSystem.readDirectory(folder))
			{
				var name:String = file.substr(0, file.length - 5);
				if (file.toLowerCase().endsWith('.json') && !list.contains(name) && Character3D.isModel(name)) list.push(name);
			}
		list.sort(Reflect.compare);
		return list;
	}

	override function create()
	{
		CacheSystem.clearStoredMemory();
		CacheSystem.clearUnusedMemory();
		if (FlxG.sound.music != null) FlxG.sound.music.stop();
		FlxG.mouse.visible = true;

		initPsychCamera().bgColor = 0xFF34343F;
		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		FlxG.cameras.add(camHUD, false);

		#if DISCORD_ALLOWED
		DiscordClient.changePresence('3D Character Editor');
		#end

		var characters:Array<String> = findCharacters();
		if (!characters.contains(charName)) charName = characters[0];

		add(floor = new FlxSpriteGroup());
		add(otherGroup = new FlxTypedGroup<Character>());
		for (_ in 0...18) floor.add(line(0xFF5A5A6C, 1));
		modelSprite = new FlxSprite();
		modelSprite.antialiasing = ClientPrefs.data.antialiasing;
		add(modelSprite);
		add(bones = new FlxSpriteGroup());
		add(handles = new FlxSpriteGroup());
		add(dots = new FlxSpriteGroup());
		boneLabel = new FlxText(0, 0, 0, '', 12);
		boneLabel.setBorderStyle(OUTLINE, FlxColor.BLACK, 1);
		add(boneLabel);

		makeAnimationList(characters);
		makeTimeline();
		makeTabs();
		makeHelp();

		if (charName != null) loadCharacter(charName);
		else say('There are no 3D characters! Add "model3D" to the JSON of one, example_mods/models/readme.txt explains how.', FlxColor.RED);
		super.create();
	}

	function loadCharacter(name:String)
	{
		charName = name;
		try json = Json.parse(NativeFileSystem.getContent(Paths.getPath('characters/$name.json', TEXT)))
		catch (e:Dynamic)
		{
			say('Could not load "$name": $e', FlxColor.RED);
			return;
		}
		data = json.model3D;
		anims = json.animations != null ? json.animations : [];
		defaultList = null;
		reloadModel();
		if (anims.length < 1 && actor != null)
		{
			anims = actor.defaultAnimations();
			defaultList = Json.stringify(anims);
			prepareAnimations();
		}
		history = [Json.stringify({anims: anims, data: data})];
		historyAt = 0;
		unsaved = false;
		characterDropDown.selectedLabel = name;
		resetView();
		selectAnimation(0);
		updateModelTab();
	}

	/** Loads the model again, for the options that can't be changed on the fly **/
	function reloadModel()
	{
		var playedBefore:Bool = actor != null;
		if (actor != null) actor.dispose();
		selectedBone = hoveredBone = -1;
		actor = ModelActor.load(data, ClientPrefs.data.antialiasing, FlxG.width, FlxG.height);
		modelSprite.visible = actor != null;
		faceList.animator = actor != null ? actor.animator : null;
		if (actor == null)
		{
			say('The model "${data.file}" could not be loaded! Change it on the "Model" tab.', FlxColor.RED);
			return;
		}
		modelSprite.frames = actor.graphic.imageFrame;
		modelSprite.setPosition();

		tool = new PoseTool3D(evaluate, boneValue, setBone);
		tool.rig = actor.animator.rig;
		tool.view = actor.view;
		tool.keepFeet = keepFeetCheckBox.checked;
		tool.useLimits = limitsCheckBox.checked;
		fitScale = actor.view.pixelsPerMeter / actor.bodyHeight * 490;
		var seatHeight:Float = seatLift();
		if (seatHeight > 0) fitScale *= 0.72;

		prepareAnimations();
		reloadBoneList();
		faceList.filter(true);
		reloadMeshList();
		updatePreview();
		if (playedBefore) selectAnimation(curAnim);
	}

	inline function seatLift():Float
		return @:privateAccess actor.view.seatHeight;

	function prepareAnimations()
	{
		if (actor == null) return;
		missing = [];
		for (anim in anims)
			if (actor.addAnimation(anim.anim, anim.name) < 1) missing.push(anim.anim);
		reloadSourceList();
	}

	// ------------------------------------------------------------------ Changing the animation

	inline function animation():AnimArray
		return anims != null ? anims[curAnim] : null;

	inline function canEdit():Bool
		return actor != null && animation() != null && !missing.contains(animation().anim) && actor.animator.current != null;

	inline function duration():Float
		return canEdit() ? Math.max(FRAME, actor.animator.current.length) : 1;

	function selectAnimation(index:Int)
	{
		curAnim = Std.int(Math.max(0, Math.min(anims.length - 1, index)));
		time = 0;
		if (animation() != null && actor != null)
		{
			if (missing.contains(animation().anim))
				say('"${animation().name}" was not found on the model or its animation set. Choose another movement on the "Animation" tab.', FlxColor.RED);
			else actor.startAnimation(animation().anim);
		}
		listScroll = Std.int(Math.max(Math.min(listScroll, curAnim), curAnim - LIST_ROWS + 1));
		updateAnimationTab();
		refresh();
	}

	/** Same as the game would show it at this moment **/
	function evaluate()
		actor.animator.pose(time, beat);

	function getEdit(make:Bool = false):PoseEditData
	{
		if (animation() == null) return null;
		var name:String = animation().anim;
		var edit:PoseEditData = data.edits != null ? Reflect.field(data.edits, name) : null;
		if (edit == null && make)
		{
			edit = {keys: []};
			if (data.edits == null) data.edits = {};
			Reflect.setField(data.edits, name, edit);
		}
		if (edit != null && edit.keys == null) edit.keys = [];
		return edit;
	}

	/** The key that's on this frame **/
	function currentKey(make:Bool = false):PoseEditKey
	{
		var edit:PoseEditData = getEdit(make);
		if (edit == null) return null;
		for (key in edit.keys)
			if (Math.abs(key.time - time) < FRAME / 2) return key;
		if (!make) return null;

		var key:PoseEditKey = {time: FlxMath.roundDecimal(time, 4)};
		edit.keys.push(key);
		edit.keys.sort((a, b) -> a.time < b.time ? -1 : 1);
		return key;
	}

	/** Changes are always on a frame, and it's easier to see them if it isn't moving **/
	function pause()
	{
		if (!playing) return;
		playing = false;
		time = Math.max(0, Math.min(duration(), Math.round(time / FRAME) * FRAME));
		updatePlayButton();
	}

	function boneValue(name:String):Array<Float>
	{
		var edit:PoseEdit3D = canEdit() ? actor.animator.current.edit : null;
		return edit != null ? edit.valueOf(name, time) : null;
	}

	function setBone(name:String, value:Array<Float>)
	{
		var key:PoseEditKey = currentKey(true);
		if (key.bones == null) key.bones = {};
		var decimals:Int = value.length == 3 && name != PoseEdit3D.MOVE ? 1 : 3;
		Reflect.setField(key.bones, name, [for (number in value) FlxMath.roundDecimal(number, decimals)]);
		actor.updateEdit(animation().anim);
	}

	function setFace(name:String, weight:Float)
	{
		var key:PoseEditKey = currentKey(true);
		if (key.face == null) key.face = {};
		Reflect.setField(key.face, name, weight);
		actor.updateEdit(animation().anim);
	}

	/** Removes a bone or blendshape from every key of this animation **/
	function removeFromEdit(field:String, names:Array<String>)
	{
		var edit:PoseEditData = getEdit();
		if (edit == null) return;
		for (key in edit.keys)
		{
			var values:Dynamic = Reflect.field(key, field);
			if (values == null) continue;
			for (name in names) Reflect.deleteField(values, name);
			if (Reflect.fields(values).length < 1) Reflect.deleteField(key, field);
		}
		edit.keys = edit.keys.filter(key -> key.bones != null || key.face != null);
		commit();
	}

	/** Shows the changes, without saving them to the history yet **/
	function refresh()
	{
		if (actor != null && animation() != null) actor.updateEdit(animation().anim);
		var edit:PoseEditData = getEdit();
		timeline.keys = edit != null ? [for (key in edit.keys) key.time] : [];
		timeline.duration = duration();
		time = Math.min(time, duration());
		faceList.curves = canEdit() ? actor.animator.faceCurves(ModelFaceList.MOMENTS) : [];
		updatePoseTab();
	}

	/** Call it after every change that could be undone **/
	function commit()
	{
		refresh();
		var now:String = Json.stringify({anims: anims, data: data});
		if (now == history[historyAt]) return;
		history.resize(historyAt + 1);
		history.push(now);
		if (history.length > 100) history.shift();
		historyAt = history.length - 1;
		unsaved = true;
	}

	function goToHistory(index:Int)
	{
		if (index < 0 || index >= history.length || draggingBone) return;
		var name:String = animation() != null ? animation().anim : null;
		var lastTime:Float = time;
		historyAt = index;
		var state:Dynamic = Json.parse(history[index]);
		var needsModel:Bool = withoutEdits(data) != withoutEdits(state.data);
		data = state.data;
		anims = state.anims;
		unsaved = true;
		if (needsModel || actor == null) reloadModel();
		else
		{
			@:privateAccess actor.data = data;
			prepareAnimations();
		}
		var found:Int = [for (anim in anims) anim.anim].indexOf(name);
		selectAnimation(found >= 0 ? found : curAnim);
		time = Math.min(lastTime, duration());
		updateModelTab();
		updatePoseTab();
	}

	static function withoutEdits(data:ModelData):String
	{
		var copy:Dynamic = Reflect.copy(data);
		Reflect.deleteField(copy, 'edits');
		return Json.stringify(copy);
	}

	// ------------------------------------------------------------------ Keys

	/** Copies how everything that's edited looks on this frame **/
	function addKey()
	{
		if (!canEdit()) return;
		pause();
		var edit:PoseEditData = getEdit(true);
		var bones:Array<String> = [];
		var shapes:Array<String> = [];
		for (key in edit.keys)
		{
			if (key.bones != null) for (name in Reflect.fields(key.bones)) if (!bones.contains(name)) bones.push(name);
			if (key.face != null) for (name in Reflect.fields(key.face)) if (!shapes.contains(name)) shapes.push(name);
		}
		if (bones.length + shapes.length < 1)
		{
			say('Move a bone or an expression first, that makes the key by itself.', FlxColor.YELLOW);
			return;
		}
		var values:Array<Array<Float>> = [for (name in bones) boneValue(name)];
		var weights:Array<Float> = [for (name in shapes) shapeWeight(name)];
		for (i => name in bones) if (values[i] != null) setBone(name, values[i]);
		for (i => name in shapes) setFace(name, weights[i]);
		commit();
	}

	/** The weight on this frame, without waiting for the model to get there **/
	function shapeWeight(name:String):Float
	{
		evaluate();
		var id:Int = actor.model.morphs.indexOf(name);
		return id >= 0 ? FlxMath.roundDecimal(@:privateAccess actor.animator.targets[id], 2) : 0;
	}

	function deleteKey()
	{
		var key:PoseEditKey = currentKey();
		if (key == null)
		{
			say('There\'s no key on this frame.', FlxColor.YELLOW);
			return;
		}
		pause();
		getEdit().keys.remove(key);
		commit();
	}

	static var copiedKey:String = null;

	function copyKey()
	{
		if (!canEdit()) return;
		pause();
		var edit:PoseEditData = getEdit();
		var copy:PoseEditKey = {time: 0, bones: {}, face: {}};
		if (edit != null)
			for (key in edit.keys)
			{
				if (key.bones != null) for (name in Reflect.fields(key.bones)) Reflect.setField(copy.bones, name, boneValue(name));
				if (key.face != null) for (name in Reflect.fields(key.face)) Reflect.setField(copy.face, name, shapeWeight(name));
			}
		if (Reflect.fields(copy.bones).length + Reflect.fields(copy.face).length < 1)
		{
			say('This animation wasn\'t edited, so there\'s nothing to copy.', FlxColor.YELLOW);
			return;
		}
		copiedKey = Json.stringify(copy);
		say('Pose copied! It can be pasted on another frame, animation or character.');
	}

	function pasteKey(mirrored:Bool = false)
	{
		if (!canEdit() || copiedKey == null) return;
		pause();
		var copy:PoseEditKey = Json.parse(copiedKey);
		for (name in Reflect.fields(copy.bones))
			setBone(mirrored ? otherSide(name) : name, mirrored ? mirror(name, Reflect.field(copy.bones, name)) : Reflect.field(copy.bones, name));
		for (name in Reflect.fields(copy.face))
			setFace(mirrored && actor.model.morphs.contains(otherSide(name)) ? otherSide(name) : name, Reflect.field(copy.face, name));
		commit();
	}

	/** The same pose, but to the other side **/
	function mirrorPose()
	{
		if (!canEdit()) return;
		pause();
		var edit:PoseEditData = getEdit();
		var names:Array<String> = [];
		if (edit != null)
			for (key in edit.keys)
				if (key.bones != null)
					for (name in Reflect.fields(key.bones))
						for (side in [name, otherSide(name)]) if (!names.contains(side)) names.push(side);
		if (names.length < 1) return;

		var values:Array<Array<Float>> = [for (name in names) boneValue(name)];
		for (i => name in names)
		{
			var value:Array<Float> = values[i];
			if (value == null) value = name == PoseEdit3D.FIST_L || name == PoseEdit3D.FIST_R ? [0] : [0, 0, 0];
			setBone(otherSide(name), mirror(name, value));
		}
		commit();
	}

	static function mirror(name:String, value:Array<Float>):Array<Float>
	{
		if (value.length < 3) return value;
		return name == PoseEdit3D.MOVE ? [-value[0], value[1], value[2]] : [value[0], -value[1], -value[2]];
	}

	function otherSide(name:String):String
	{
		var parts:Array<String> = [for (part in CharacterEditorState.BODY_PARTS) part[0]].concat([PoseEdit3D.FIST_L, PoseEdit3D.FIST_R]);
		var start:String = name.substr(0, name.length - 1);
		if (parts.contains(name))
			return name.endsWith('L') && parts.contains(start + 'R') ? start + 'R' : (name.endsWith('R') && parts.contains(start + 'L') ? start + 'L' : name);

		// "Ear.L", "ear_left", "LeftEar", etc.
		var all:Array<String> = actor.animator.rig.names.concat(actor.model.morphs);
		for (pair in [['Left', 'Right'], ['left', 'right'], ['LEFT', 'RIGHT']])
			for (i in 0...2)
			{
				var other:String = name.replace(pair[i], pair[1 - i]);
				if (other != name && all.contains(other)) return other;
			}
		for (pair in [['L', 'R'], ['l', 'r']])
			for (i in 0...2)
			{
				var side:EReg = new EReg('(^|[_\\-. ])' + pair[i] + '(?=[_\\-. ]|$)', 'g');
				var other:String = side.replace(name, '$1' + pair[1 - i]);
				if (other != name && all.contains(other)) return other;
			}
		return name;
	}

	// ------------------------------------------------------------------ Drawing

	static function line(color:FlxColor, thickness:Float):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		sprite.color = color;
		sprite.scale.y = thickness;
		sprite.origin.set(0, 0.5);
		sprite.antialiasing = true;
		return sprite;
	}

	static function putLine(sprite:FlxSprite, a:{x:Float, y:Float}, b:{x:Float, y:Float})
	{
		sprite.setPosition(a.x, a.y);
		sprite.scale.x = Math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
		sprite.angle = Math.atan2(b.y - a.y, b.x - a.x) * 180 / Math.PI;
	}

	static function dot():FlxSprite
	{
		var shape:Shape = new Shape();
		shape.graphics.lineStyle(2, 0x000000);
		shape.graphics.beginFill(0xFFFFFF);
		shape.graphics.drawCircle(8, 8, 6);
		var bitmap:BitmapData = new BitmapData(16, 16, true, 0);
		bitmap.draw(shape);
		var sprite:FlxSprite = new FlxSprite().loadGraphic(bitmap, false, 0, 0, false, 'modelEditorDot');
		sprite.antialiasing = true;
		return sprite;
	}

	/** Degrees between the camera and the model during a song **/
	inline function gameYaw():Float
		return (data.angle != null ? data.angle : 35) * (isPlayer() ? -1 : 1) + (data.rotation != null ? data.rotation : 0);

	function resetView()
	{
		if (actor == null) return;
		yaw = gameYaw();
		pitch = data.camera_pitch != null ? data.camera_pitch : 4;
		zoom = 1;
		panX = -((RIGHT_WIDTH - LEFT_WIDTH) / 2);
		if (other != null) // Both have to fit
		{
			zoom = Math.min(1, 560 / (Math.abs(otherPlace().x) * fitScale + 330));
			panX -= otherPlace().x * fitScale * zoom / 2;
		}
		lookY = (560 - FlxG.height / 2) / (fitScale * zoom) - seatLift();
	}

	// Another character next to this one, on the same places that they have on the default stage

	static final ROLES:Array<String> = ['Opponent', 'Player', 'Girlfriend'];
	static final PLACES:Array<String> = ['opponent', 'boyfriend', 'girlfriend'];

	var otherGroup:FlxTypedGroup<Character>;
	var other:Character;
	var otherCheckBox:PsychUICheckBox;
	var otherDropDown:PsychUIDropDownMenu;
	var roleDropDown:PsychUIDropDownMenu;
	var otherBeat:Int = 0;
	var stage:StageFile;

	inline function role():Int
		return roleDropDown != null ? roleDropDown.selectedIndex : 0;

	inline function isPlayer():Bool
		return role() == 1;

	static function isGirlfriend(name:String):Bool
		return name.startsWith('gf') || name.endsWith('-gf') || name.startsWith('nene') || name.endsWith('-speaker');

	/** GF goes on her place, and the others go in front of this character **/
	function otherRole():Int
		return role() != 2 && isGirlfriend(otherDropDown.selectedLabel) ? 2 : (role() == 0 ? 1 : 0);

	function reloadOther()
	{
		if (other != null)
		{
			otherGroup.remove(other, true);
			other.destroy();
			other = null;
		}
		if (otherCheckBox.checked)
		{
			other = Character3D.create(0, 0, otherDropDown.selectedLabel, otherRole() == 1);
			other.dance();
			otherGroup.add(other);
		}
		resetView();
	}

	/** Pixels of the game from the feet of this character to the ones of the other **/
	function otherPlace():{x:Float, y:Float}
	{
		if (stage == null) stage = StageData.getStageFile('stage');
		var mine:Array<Dynamic> = Reflect.field(stage, PLACES[role()]);
		var theirs:Array<Dynamic> = Reflect.field(stage, PLACES[otherRole()]);
		var size:Float = json.scale != null ? json.scale : 1;
		var offset:Array<Float> = json.position != null ? json.position : [0, 0];
		var meter:Float = gameScale();
		return {
			x: (theirs[0] + other.positionArray[0] + other.width / 2 - mine[0] - offset[0] - actor.bodyWidth * size / 2) / meter,
			y: (mine[1] + offset[1] + actor.bodyHeight * size - theirs[1] - other.positionArray[1] - other.height) / meter
		};
	}

	/** Pixels of the game that make a meter of this model **/
	inline function gameScale():Float
		return fitScale * actor.bodyHeight / 490 * (json.scale != null ? json.scale : 1);

	/** Moves it to where this camera sees it **/
	function placeOther()
	{
		var place = otherPlace();
		var turned:Float = yaw - gameYaw();
		var back:Quat = Quat.euler(0, -gameYaw(), 0);
		var feet:Vec = back.rotate(new Vec(place.x, place.y, 0)).add(new Vec(0, -seatLift(), 0));
		var to = actor.view.project(feet);
		var up = actor.view.project(feet.add(new Vec(0, 1, 0)));
		var size:Float = Math.max(0.01, (to.y - up.y) / gameScale());
		var is3D:Bool = Character3D.is3D(other);
		var sizeX:Float = size;
		if (!is3D) // Flat, like on the 3D stages
		{
			var flat:Float = Math.cos(turned * Math.PI / 180);
			sizeX *= Math.abs(flat) < 0.03 ? 0.03 : flat;
		}

		var left:Float = other.offset.x - other.origin.x;
		var top:Float = other.offset.y - other.origin.y;
		if (is3D)
		{
			var model:Character3D = cast other;
			left += model.actor.marginX;
			top += model.actor.marginY;
			model.stageYaw = turned;
			model.stagePitch = pitch - (data.camera_pitch != null ? data.camera_pitch : 4);
		}
		other.setPosition(to.x + (-left - other.width / 2) * sizeX + left, to.y + (-top - other.height) * size + top);
		other.scale.set(other.scale.x * sizeX, other.scale.y * size);
	}

	/** Close to the face, from the front **/
	function lookAtFace()
	{
		if (actor == null) return;
		var rig:Rig3D = actor.animator.rig;
		var head:Int = rig.findNode('head');
		evaluate();
		var size:Float = rig.height * 0.16;
		var center:Vec = head >= 0 ? rig.positions[head] : new Vec(0, rig.height * 0.85, 0);
		yaw = data.rotation != null ? data.rotation : 0;
		pitch = 0;
		zoom = 200 / (size * fitScale);
		panX = -((RIGHT_WIDTH - LEFT_WIDTH) / 2) - center.x * fitScale * zoom;
		lookY = center.y + size * 0.35 - 55 / (fitScale * zoom);
	}

	override function draw()
	{
		if (actor != null && actor.animator.current != null)
		{
			var view = actor.view;
			view.pixelsPerMeter = fitScale * zoom;
			view.centerX = -panX / view.pixelsPerMeter;
			view.groundY = FlxG.height / 2 + (lookY + seatLift()) * view.pixelsPerMeter;
			view.yaw = yaw;
			view.seatYaw = yaw - gameYaw();
			view.cameraPitch = pitch;
			view.beat = beat;

			var animator:Animator3D = actor.animator;
			animator.rig.cameraYaw = gameYaw(); // The head looks at the camera of the game, not at this one
			animator.previewTime = time;
			animator.update(time, beat, pendingTime);
			view.render();
			drawFloor();
			drawBones();
			drawHandles();
		}
		pendingTime = 0;
		if (other == null || actor == null)
		{
			super.draw();
			return;
		}
		var scaleX:Float = other.scale.x;
		var scaleY:Float = other.scale.y;
		placeOther();
		super.draw();
		other.scale.set(scaleX, scaleY);
		other.setPosition();
	}

	function drawFloor()
	{
		var y:Float = -seatLift();
		var size:Float = actor.animator.rig.height * 0.8;
		for (i => sprite in floor.members)
		{
			var at:Float = ((i % 9) / 4 - 1) * size;
			var isX:Bool = i < 9;
			putLine(sprite, actor.view.project(new Vec(isX ? at : -size, y, isX ? -size : at)), actor.view.project(new Vec(isX ? at : size, y, isX ? size : at)));
			sprite.visible = pitch > -2;
			sprite.color = i % 9 == 4 ? 0xFF7A7A92 : 0xFF50505F;
		}
	}

	/** Bones that can be clicked **/
	var shownBones:Array<Int> = [];

	function reloadShownBones()
	{
		shownBones = [];
		if (actor == null || !showBonesCheckBox.checked) return;
		var rig:Rig3D = actor.animator.rig;
		var meshes:Array<String> = [for (chunk in actor.model.chunks) chunk.mesh];
		for (i => name in rig.names)
		{
			if (isBodyBone(i) || i == selectedBone || ((allBonesCheckBox.checked || !rig.isHumanoid) && name.length > 0 && !meshes.contains(name))) shownBones.push(i);
		}
	}

	/** Or an optional one, like fingers, hair or a tail **/
	function isBodyBone(node:Int):Bool
	{
		var rig:Rig3D = actor.animator.rig;
		var name:String = rig.names[node];
		return rig.spine.contains(node) || rig.keyOf(node) != name || rig.parts.exists(name);
	}

	static inline final BONE_COLOR:FlxColor = 0xFF50B0FF;
	static inline final OPTIONAL_COLOR:FlxColor = 0xFF5CE6C0;

	function drawBones()
	{
		reloadShownBones();
		var rig:Rig3D = actor.animator.rig;
		while (dots.length < shownBones.length)
		{
			dots.add(dot());
			bones.add(line(FlxColor.WHITE, 2));
		}
		for (i in 0...dots.length)
		{
			var sprite:FlxSprite = dots.members[i];
			var link:FlxSprite = bones.members[i];
			sprite.visible = i < shownBones.length;
			link.visible = false;
			if (!sprite.visible) continue;

			var node:Int = shownBones[i];
			var place = actor.view.project(rig.positions[node]);
			sprite.setPosition(place.x - 8, place.y - 8);
			var edit:PoseEdit3D = actor.animator.current.edit;
			var isEdited:Bool = edit != null && edit.hasBone(rig.keyOf(node));
			var isSmall:Bool = rig.isHumanoid && !isBodyBone(node);
			var normal:FlxColor = isSmall ? (isEdited ? 0xFFFFCB80 : OPTIONAL_COLOR) : (isEdited ? 0xFFFFA030 : BONE_COLOR);
			sprite.color = node == selectedBone ? 0xFFFFE060 : (node == hoveredBone ? FlxColor.WHITE : normal);
			sprite.scale.set(isSmall ? 0.6 : 1, isSmall ? 0.6 : 1);

			var parent:Int = rig.parents[node];
			while (parent >= 0 && !shownBones.contains(parent)) parent = rig.parents[parent];
			if (parent < 0) continue;
			link.visible = true;
			link.color = sprite.color;
			link.alpha = 0.5;
			putLine(link, actor.view.project(rig.positions[parent]), place);
		}

		var named:Int = hoveredBone >= 0 ? hoveredBone : selectedBone;
		boneLabel.visible = named >= 0 && shownBones.contains(named);
		if (boneLabel.visible)
		{
			var place = actor.view.project(rig.positions[named]);
			var name:String = boneTitle(named);
			if (boneLabel.text != name) boneLabel.text = name;
			boneLabel.setPosition(place.x + 12, place.y - 20);
		}
	}

	/** Same colors as the numbers of the "Pose" tab **/
	static final AXES:Array<FlxColor> = [0xFFFF5A5A, 0xFF6EE66E, 0xFF5AA0FF];

	/** Holding a key changes it for a moment **/
	inline function heldTool():Int
		return FlxG.keys.pressed.SHIFT ? PoseTool3D.TURN : (FlxG.keys.pressed.ALT ? PoseTool3D.ROLL : curTool);

	inline function showsHandles():Bool
		return selectedBone >= 0 && canEdit() && shownBones.contains(selectedBone) && !actor.animator.ignoreEdit;

	function drawHandles()
	{
		var used:Int = 0;
		if (showsHandles())
		{
			var kind:Int = tool.toolFor(selectedBone, draggingBone ? dragTool : heldTool());
			var active:Int = draggingBone ? draggedHandle : hoveredHandle;
			for (index in 0...PoseTool3D.handleCount(kind))
			{
				if (draggingBone && active >= 0 && active != index) continue;
				var points = tool.handlePoints(selectedBone, kind, index);
				for (i in 1...points.length)
				{
					if (handles.length <= used) handles.add(line(FlxColor.WHITE, 3));
					var sprite:FlxSprite = handles.members[used++];
					var front:Bool = points[i - 1].front && points[i].front;
					sprite.visible = true;
					sprite.color = active == index ? 0xFFFFE060 : (kind == PoseTool3D.ROLL ? FlxColor.WHITE : AXES[index]);
					sprite.alpha = front ? 1 : 0.25;
					sprite.scale.y = active == index ? 4 : 3;
					putLine(sprite, points[i - 1], points[i]);
				}
			}
		}
		for (i in used...handles.length) handles.members[i].visible = false;
	}

	function boneTitle(node:Int):String
	{
		var rig:Rig3D = actor.animator.rig;
		var key:String = rig.keyOf(node);
		for (part in CharacterEditorState.BODY_PARTS) if (part[0] == key) return part[1];
		return rig.spine.contains(node) ? 'Spine: ${rig.names[node]}' : rig.names[node];
	}

	// ------------------------------------------------------------------ Moving everything

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		pendingTime += elapsed;
		if (other != null && Math.floor(beat) != otherBeat)
		{
			otherBeat = Math.floor(beat);
			if (otherBeat % other.danceEveryNumBeats == 0) other.dance();
		}
		statusTime -= elapsed;
		status.visible = statusTime > 0;

		if (playing && canEdit())
		{
			beat += elapsed * 2;
			time += elapsed * animation().fps / ModelActor.FPS * speedStepper.value;
			if (time >= duration())
			{
				if (repeatCheckBox.checked || animation().loop) time -= Math.floor(time / duration()) * duration();
				else
				{
					time = duration();
					playing = false;
					updatePlayButton();
				}
			}
		}
		timeline.time = time;
		faceList.progress = time / duration();
		timeText.text = 'Frame ${Math.round(time / FRAME)} / ${Math.round(duration() / FRAME)}';
		updateList();

		if (PsychUIInputText.focusOn != null)
		{
			ClientPrefs.toggleVolumeKeys(false);
			return;
		}
		ClientPrefs.toggleVolumeKeys(true);
		updateKeys();
		updateMouse();
		if (playing != lastPlaying || time != lastTime) updatePoseTab();
		lastPlaying = playing;
		lastTime = time;
	}

	var lastPlaying:Bool = false;
	var lastTime:Float = -1;

	function updateKeys()
	{
		var keys = FlxG.keys;
		if (keys.justPressed.F1) help.visible = !help.visible;
		if (keys.justPressed.ESCAPE)
		{
			if (help.visible) help.visible = false;
			else exit();
			return;
		}
		if (data == null) return;

		if (keys.pressed.CONTROL)
		{
			if (keys.justPressed.Z) goToHistory(historyAt + (keys.pressed.SHIFT ? 1 : -1));
			else if (keys.justPressed.Y) goToHistory(historyAt + 1);
			else if (keys.justPressed.C) copyKey();
			else if (keys.justPressed.V) pasteKey(keys.pressed.SHIFT);
			else if (keys.justPressed.S) save();
			return;
		}
		if (keys.justPressed.SPACE) togglePlay();
		if (keys.justPressed.W || keys.justPressed.UP) selectAnimation(FlxMath.wrap(curAnim - 1, 0, anims.length - 1));
		if (keys.justPressed.S || keys.justPressed.DOWN) selectAnimation(FlxMath.wrap(curAnim + 1, 0, anims.length - 1));
		if (keys.justPressed.LEFT || keys.justPressed.A) goToFrame(-1);
		if (keys.justPressed.RIGHT || keys.justPressed.D) goToFrame(1);
		if (keys.justPressed.DELETE) deleteKey();
		if (keys.justPressed.K) addKey();
		if (keys.justPressed.F) lookAtFace();
		if (keys.justPressed.R) resetView();
		for (i => pressed in [keys.justPressed.ONE, keys.justPressed.TWO, keys.justPressed.THREE]) if (pressed) selectTool(i);
		if (actor != null) actor.animator.ignoreEdit = keys.pressed.O || originalCheckBox.checked;
	}

	function togglePlay()
	{
		if (playing) pause();
		else
		{
			playing = true;
			if (time >= duration() - 0.001) time = 0;
			updatePlayButton();
		}
	}

	function goToFrame(change:Int)
	{
		pause();
		time = Math.max(0, Math.min(duration(), Math.round(time / FRAME + change) * FRAME));
	}

	function isOverUI(x:Float, y:Float):Bool
		return x < LEFT_WIDTH + 10 || x > FlxG.width - RIGHT_WIDTH - 10 || y > TIMELINE_Y - 32 || help.visible;

	function updateMouse()
	{
		if (actor == null) return;
		var mouse:FlxPoint = FlxG.mouse.getPositionInCameraView(camHUD);
		var moveX:Float = FlxG.mouse.deltaScreenX;
		var moveY:Float = FlxG.mouse.deltaScreenY;
		var canStart:Bool = !isOverUI(mouse.x, mouse.y);

		if (!draggingBone && draggingView == 0)
		{
			hoveredBone = hoveredHandle = -1;
			var best:Float = 13;
			if (canStart && canEdit())
				for (node in shownBones)
				{
					var place = actor.view.project(actor.animator.rig.positions[node]);
					var distance:Float = Math.sqrt((place.x - mouse.x) * (place.x - mouse.x) + (place.y - mouse.y) * (place.y - mouse.y));
					if (distance >= best) continue;
					best = distance;
					hoveredBone = node;
				}
			if (canStart && showsHandles())
			{
				hoveredHandle = tool.findHandle(selectedBone, tool.toolFor(selectedBone, heldTool()), mouse.x, mouse.y, Math.min(best, 8));
				if (hoveredHandle >= 0) hoveredBone = -1;
			}
		}

		if (canStart)
		{
			if (FlxG.mouse.wheel != 0)
			{
				// Zooms to where the mouse is
				var last:Float = zoom;
				zoom = Math.max(0.3, Math.min(14, zoom * Math.pow(1.15, FlxG.mouse.wheel)));
				var fromX:Float = mouse.x - FlxG.width / 2;
				panX = fromX - (fromX - panX) * zoom / last;
				lookY += (FlxG.height / 2 - mouse.y) * (1 / last - 1 / zoom) / fitScale;
			}
			if (FlxG.mouse.justPressed && (hoveredBone >= 0 || hoveredHandle >= 0))
			{
				if (hoveredHandle < 0) selectedBone = hoveredBone;
				pause();
				draggingBone = true;
				draggedFar = false;
				pressX = mouse.x;
				pressY = mouse.y;
				dragTool = heldTool();
				draggedHandle = hoveredHandle;
				tool.start(selectedBone, dragTool, mouse.x, mouse.y, draggedHandle);
				selectBoneOnList();
				updatePoseTab();
			}
			else if (FlxG.mouse.justPressed || FlxG.mouse.justPressedRight) draggingView = 1;
			else if (FlxG.mouse.justPressedMiddle) draggingView = 2;
		}

		if (draggingBone)
		{
			// So clicking a bone to select it doesn't move it
			if (!draggedFar && Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) > 4)
			{
				draggedFar = true;
				moveX = mouse.x - pressX;
				moveY = mouse.y - pressY;
			}
			if (draggedFar && (moveX != 0 || moveY != 0))
			{
				tool.drag(mouse.x, mouse.y, moveX, moveY);
				refresh();
			}
			if (!FlxG.mouse.pressed)
			{
				draggingBone = false;
				if (draggedFar) commit();
			}
		}
		else if (draggingView == 1)
		{
			yaw += moveX * 0.5;
			pitch = Math.max(-80, Math.min(89, pitch + moveY * 0.4));
			if (!FlxG.mouse.pressed && !FlxG.mouse.pressedRight) draggingView = 0;
		}
		else if (draggingView == 2)
		{
			panX += moveX;
			lookY += moveY / (fitScale * zoom);
			if (!FlxG.mouse.pressedMiddle) draggingView = 0;
		}
	}

	var draggedFar:Bool = false;
	var dragTool:Int = 0;
	var draggedHandle:Int = -1;
	var pressX:Float = 0;
	var pressY:Float = 0;

	// ------------------------------------------------------------------ Left side: animations

	var characterDropDown:PsychUIDropDownMenu;
	var listBacks:Array<FlxSprite> = [];
	var listTexts:Array<FlxText> = [];
	var listScroll:Int = 0;

	function panel(x:Float, y:Float, width:Float, height:Float):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite(x, y).makeGraphic(1, 1, FlxColor.WHITE);
		sprite.scale.set(width, height);
		sprite.updateHitbox();
		sprite.color = 0xFF18181F;
		sprite.alpha = 0.9;
		sprite.cameras = [camHUD];
		add(sprite);
		return sprite;
	}

	function put<T:FlxSprite>(sprite:T):T
	{
		sprite.cameras = [camHUD];
		add(sprite);
		return sprite;
	}

	function makeAnimationList(characters:Array<String>)
	{
		// Below the FPS counter
		panel(5, 84, LEFT_WIDTH, TIMELINE_Y - 119);
		put(new FlxText(12, 89, 100, 'Character:'));
		put(new PsychUIButton(12, 127, 'Save', save, 92));
		put(new PsychUIButton(112, 127, 'Reload', function()
		{
			if (charName == null) return;
			if (unsaved) openSubState(new Prompt('Your changes that weren\'t saved\nwill be lost.', () -> loadCharacter(charName), 'Reload'));
			else loadCharacter(charName);
		}, 92));
		put(new FlxText(12, 156, 190, 'Animations (orange = edited):'));

		for (i in 0...LIST_ROWS)
		{
			var back:FlxSprite = panel(12, LIST_Y + i * 22, LEFT_WIDTH - 14, 21);
			back.alpha = 1;
			listBacks.push(back);
			listTexts.push(put(new FlxText(16, LIST_Y + 4 + i * 22, LEFT_WIDTH - 22, '', 8)));
			listTexts[i].wordWrap = false;
		}

		var y:Float = LIST_Y + LIST_ROWS * 22 + 6;
		put(new PsychUIButton(12, y, 'New', function() addAnimation(false), 60));
		put(new PsychUIButton(78, y, 'Duplicate', function() addAnimation(true), 66));
		put(new PsychUIButton(150, y, 'Delete', deleteAnimation, 56));

		// The last one, so it opens over the others
		characterDropDown = put(new PsychUIDropDownMenu(12, 103, characters.length > 0 ? characters : ['-'], function(_, name:String)
		{
			if (name == null || name == charName || name == '-') return;
			if (!unsaved)
			{
				loadCharacter(name);
				return;
			}
			characterDropDown.selectedLabel = charName;
			openSubState(new Prompt('Your changes that weren\'t saved\nwill be lost.', () -> loadCharacter(name), 'Continue'));
		}, 170));
	}

	function updateList()
	{
		if (anims == null) return;
		var mouse:FlxPoint = FlxG.mouse.getPositionInCameraView(camHUD);
		var over:Int = PsychUIInputText.focusOn == null && mouse.x > 12 && mouse.x < LEFT_WIDTH && mouse.y >= LIST_Y ? Std.int((mouse.y - LIST_Y) / 22) : -1;
		if (over >= LIST_ROWS) over = -1;
		if (over >= 0) listScroll -= FlxG.mouse.wheel * 2;
		listScroll = Std.int(Math.max(0, Math.min(anims.length - LIST_ROWS, listScroll)));
		if (over >= 0 && FlxG.mouse.justPressed && listScroll + over < anims.length) selectAnimation(listScroll + over);

		for (i => text in listTexts)
		{
			var anim:AnimArray = anims[listScroll + i];
			var exists:Bool = listScroll + i < anims.length;
			text.visible = listBacks[i].visible = exists;
			if (!exists) continue;
			if (text.text != anim.anim) text.text = anim.anim;
			var isEdited:Bool = data.edits != null && Reflect.field(data.edits, anim.anim) != null;
			text.color = missing.contains(anim.anim) ? 0xFFFF5050 : (isEdited ? 0xFFFFA030 : FlxColor.WHITE);
			listBacks[i].color = listScroll + i == curAnim ? 0xFF46466A : (i == over ? 0xFF383848 : 0xFF26262F);
		}
	}

	function freeName(name:String):String
	{
		var used:Array<String> = [for (anim in anims) anim.anim];
		if (!used.contains(name)) return name;
		var i:Int = 2;
		while (used.contains('$name$i')) i++;
		return '$name$i';
	}

	function addAnimation(copyCurrent:Bool)
	{
		if (actor == null) return;
		var from:AnimArray = copyCurrent ? animation() : null;
		var anim:AnimArray = {
			anim: freeName(from != null ? from.anim + '-copy' : 'newAnimation'),
			name: from != null ? from.name : Animator3D.STANDING,
			fps: from != null ? from.fps : ModelActor.FPS,
			loop: from != null && from.loop,
			indices: [],
			offsets: from != null ? from.offsets.copy() : [0, 0]
		};
		var edit:PoseEditData = from != null ? getEdit() : null;
		if (edit != null) Reflect.setField(data.edits, anim.anim, Json.parse(Json.stringify(edit)));
		anims.insert(curAnim + 1, anim);
		prepareAnimations();
		selectAnimation(curAnim + 1);
		commit();
		tabs.selectedName = 'Animation';
	}

	function deleteAnimation()
	{
		if (animation() == null || anims.length < 2) return;
		if (data.edits != null) Reflect.deleteField(data.edits, animation().anim);
		anims.remove(animation());
		selectAnimation(curAnim);
		commit();
	}

	// ------------------------------------------------------------------ Bottom: time

	var timeline:ModelTimeline;
	var playButton:PsychUIButton;
	var repeatCheckBox:PsychUICheckBox;
	var speedStepper:PsychUINumericStepper;
	var timeText:FlxText;

	function makeTimeline()
	{
		var y:Float = TIMELINE_Y - 28;
		panel(5, y - 4, FlxG.width - 10, FlxG.height - y);
		playButton = put(new PsychUIButton(12, y, 'Pause', togglePlay, 70));
		put(new PsychUIButton(88, y, '<', () -> goToFrame(-1), 24));
		put(new PsychUIButton(116, y, '>', () -> goToFrame(1), 24));
		timeText = put(new FlxText(150, y + 4, 110, ''));
		repeatCheckBox = put(new PsychUICheckBox(262, y + 2, 'Repeat', 50));
		repeatCheckBox.checked = true;
		put(new FlxText(345, y + 4, 45, 'Speed:'));
		speedStepper = put(new PsychUINumericStepper(388, y + 2, 0.25, 1, 0.05, 3, 2, 40));

		put(new PsychUIButton(500, y, 'Add Key', addKey, 70));
		put(new PsychUIButton(576, y, 'Delete Key', deleteKey, 74));
		put(new PsychUIButton(656, y, 'Copy Pose', copyKey, 74));
		put(new PsychUIButton(736, y, 'Paste', () -> pasteKey(), 60));
		put(new PsychUIButton(802, y, 'Paste Mirrored', () -> pasteKey(true), 96));

		timeline = put(new ModelTimeline(12, TIMELINE_Y + 2, FlxG.width - 24, 42));
		timeline.onScrub = function(wanted:Float)
		{
			playing = false;
			updatePlayButton();
			time = wanted;
		};
		timeline.onMoveKey = function(index:Int, wanted:Float)
		{
			var keys:Array<PoseEditKey> = getEdit().keys;
			keys[index].time = FlxMath.roundDecimal(wanted, 4);
			timeline.keys[index] = keys[index].time;
			actor.updateEdit(animation().anim);
		};
		timeline.onMoveEnd = function()
		{
			getEdit().keys.sort((a, b) -> a.time < b.time ? -1 : 1);
			commit();
		};

		put(new FlxText(12, FlxG.height - 52, 1000,
			'Drag a dot, or its arrows and rings, to pose it  |  Drag the background to look around, wheel to zoom, middle button to move |  Space: Play  |  Left/Right: Frame  |  F: Face  |  R: Reset  |  F1: Help'));
		status = put(new FlxText(12, FlxG.height - 34, FlxG.width - 24, '', 12));
	}

	function updatePlayButton()
		playButton.label = playing ? 'Pause' : 'Play';

	function say(text:String, color:FlxColor = FlxColor.LIME)
	{
		status.text = text;
		status.color = color;
		statusTime = 7;
	}

	// ------------------------------------------------------------------ Right side

	var tabs:PsychUIBox;

	function makeTabs()
	{
		tabs = new PsychUIBox(FlxG.width - RIGHT_WIDTH - 5, 5, RIGHT_WIDTH, TIMELINE_Y - 40, ['Pose', 'Face', 'Animation', 'Model']);
		tabs.canMove = tabs.canMinimize = false;
		tabs.bg.alpha = 0.9;
		tabs.bg.color = 0xFF18181F;
		put(tabs);
		makePoseTab();
		makeFaceTab();
		makeAnimationTab();
		makeModelTab();
	}

	// Pose

	static final TOOLS:Array<String> = ['Move (1)', 'Turn (2)', 'Roll (3)'];
	static final TOOL_TIPS:Array<String> = [
		'Hands, feet, elbows, knees and hips follow the mouse, or go straight with the arrows. The others turn.',
		'Turns the bone to where the mouse goes, or around one of the rings. Holding Shift does this too.',
		'Turns the bone around itself, like a clock. Holding Alt does this too.'
	];

	var curTool:Int = 0;
	var toolButtons:Array<PsychUIButton> = [];
	var toolTip:FlxText;
	var boneDropDown:PsychUIDropDownMenu;
	var boneNodes:Array<Int> = [];
	var turnSteppers:Array<PsychUINumericStepper> = [];
	var moveSteppers:Array<PsychUINumericStepper> = [];
	var fistSteppers:Array<PsychUINumericStepper> = [];
	var keepFeetCheckBox:PsychUICheckBox;
	var limitsCheckBox:PsychUICheckBox;
	var showBonesCheckBox:PsychUICheckBox;
	var allBonesCheckBox:PsychUICheckBox;
	var originalCheckBox:PsychUICheckBox;

	function makePoseTab()
	{
		var group = tabs.getTab('Pose').menu;
		for (i => name in TOOLS)
		{
			var button:PsychUIButton = new PsychUIButton(10 + i * 110, 12, name, () -> selectTool(i), 104);
			toolButtons.push(button);
			group.add(button);
		}
		toolTip = new FlxText(10, 38, RIGHT_WIDTH - 20, '');
		group.add(toolTip);

		group.add(new FlxText(10, 72, 200, 'Bone (or click one on the model):'));
		for (i => name in ['Lean forward:', 'Turn left:', 'Lean right:'])
		{
			group.add(new FlxText(10, 124 + i * 24, 100, name)).color = AXES[i];
			var stepper:PsychUINumericStepper = new PsychUINumericStepper(110, 122 + i * 24, 5, 0, -180, 180, 1, 60);
			stepper.onValueChange = function()
			{
				if (selectedBone < 0 || !canEdit()) return;
				pause();
				tool.rememberFeet();
				setBone(actor.animator.rig.keyOf(selectedBone), [for (other in turnSteppers) other.value]);
				if (keepFeetCheckBox.checked && actor.animator.rig.keyOf(selectedBone) == 'hips') tool.returnFeet();
				commit();
			};
			turnSteppers.push(stepper);
			group.add(stepper);
		}
		group.add(new PsychUIButton(230, 122, 'Reset Bone', function()
		{
			if (selectedBone >= 0) removeFromEdit('bones', actor.animator.rig.keyOf(selectedBone) == 'hips' ? ['hips', PoseEdit3D.MOVE] : [actor.animator.rig.keyOf(selectedBone)]);
		}, 100));
		group.add(new FlxText(230, 148, 105, 'Goes back to the original movement, on every key.'));

		group.add(new FlxText(10, 206, 200, 'Entire body:'));
		for (i => name in ['Move left:', 'Move up:', 'Move forward:'])
		{
			group.add(new FlxText(10, 226 + i * 24, 100, name)).color = AXES[i];
			var stepper:PsychUINumericStepper = new PsychUINumericStepper(110, 224 + i * 24, 0.02, 0, -5, 5, 3, 60);
			stepper.onValueChange = function()
			{
				if (!canEdit()) return;
				pause();
				tool.rememberFeet();
				tool.moveBody([for (other in moveSteppers) other.value]);
				commit();
			};
			moveSteppers.push(stepper);
			group.add(stepper);
		}
		keepFeetCheckBox = new PsychUICheckBox(230, 224, 'Keep the feet in place', 95, () -> if (tool != null) tool.keepFeet = keepFeetCheckBox.checked);
		keepFeetCheckBox.checked = true;
		group.add(keepFeetCheckBox);
		limitsCheckBox = new PsychUICheckBox(230, 262, 'Limit how far joints bend', 95, () -> if (tool != null) tool.useLimits = limitsCheckBox.checked);
		limitsCheckBox.checked = true;
		group.add(limitsCheckBox);

		group.add(new FlxText(10, 308, 300, 'Close hands (0 is like the animation, 1 is a fist):'));
		for (i => name in ['Left:', 'Right:'])
		{
			group.add(new FlxText(10 + i * 160, 328, 50, name));
			var stepper:PsychUINumericStepper = new PsychUINumericStepper(50 + i * 160, 326, 0.1, 0, -1, 1.3, 2, 50);
			stepper.onValueChange = function()
			{
				if (!canEdit()) return;
				pause();
				setBone(i == 0 ? PoseEdit3D.FIST_L : PoseEdit3D.FIST_R, [stepper.value]);
				commit();
			};
			fistSteppers.push(stepper);
			group.add(stepper);
		}

		group.add(new PsychUIButton(10, 362, 'Mirror Pose', mirrorPose, 100));
		group.add(new PsychUIButton(120, 362, 'Reset Animation', function()
		{
			if (getEdit() == null) return;
			Reflect.deleteField(data.edits, animation().anim);
			commit();
		}, 110));

		showBonesCheckBox = new PsychUICheckBox(10, 400, 'Show bones', 120);
		showBonesCheckBox.checked = true;
		allBonesCheckBox = new PsychUICheckBox(10, 424, 'Also fingers, hair, tail, etc.', 160);
		allBonesCheckBox.text.color = OPTIONAL_COLOR;
		originalCheckBox = new PsychUICheckBox(10, 448, 'Compare with the original (or hold O)', 260);
		group.add(showBonesCheckBox);
		group.add(allBonesCheckBox);
		group.add(originalCheckBox);
		group.add(new FlxText(10, 480, RIGHT_WIDTH - 20,
			'Every change is saved as a key on the current frame. With one key the change stays during the entire animation. With more, it moves between them.'));

		boneDropDown = new PsychUIDropDownMenu(10, 88, ['-'], function(index:Int, _)
		{
			selectedBone = index > 0 ? boneNodes[index - 1] : -1;
			updatePoseTab();
		}, 230);
		group.add(boneDropDown);
		selectTool(0);
	}

	function selectTool(index:Int)
	{
		curTool = index;
		for (i => button in toolButtons)
		{
			button.normalStyle.bgColor = i == index ? 0xFFFFE060 : 0xFFAAAAAA;
			button.forceCheckNext = true;
		}
		toolTip.text = TOOL_TIPS[index];
	}

	function reloadBoneList()
	{
		var rig:Rig3D = actor.animator.rig;
		var meshes:Array<String> = [for (chunk in actor.model.chunks) chunk.mesh];
		boneNodes = [for (part in CharacterEditorState.BODY_PARTS) if (rig.parts.exists(part[0])) rig.parts.get(part[0])];
		for (node in rig.spine) boneNodes.push(node);
		for (i => name in rig.names) if (name.length > 0 && !meshes.contains(name) && !boneNodes.contains(i)) boneNodes.push(i);
		boneDropDown.list = ['(None)'].concat([for (node in boneNodes) boneTitle(node)]);
		selectBoneOnList();
	}

	function selectBoneOnList()
		boneDropDown.selectedIndex = boneNodes.indexOf(selectedBone) + 1;

	function updatePoseTab()
	{
		if (!canEdit()) return;
		var values:Array<Float> = selectedBone >= 0 ? boneValue(actor.animator.rig.keyOf(selectedBone)) : null;
		var move:Array<Float> = boneValue(PoseEdit3D.MOVE);
		for (i in 0...3)
		{
			show(turnSteppers[i], values != null ? values[i] : 0);
			show(moveSteppers[i], move != null ? move[i] : 0);
		}
		for (i => stepper in fistSteppers)
		{
			var fist:Array<Float> = boneValue(i == 0 ? PoseEdit3D.FIST_L : PoseEdit3D.FIST_R);
			show(stepper, fist != null ? fist[0] : 0);
		}
	}

	/** Without changing it while someone types there **/
	static function show(stepper:PsychUINumericStepper, value:Float)
	{
		value = FlxMath.roundDecimal(value, stepper.decimals);
		if (PsychUIInputText.focusOn != stepper && stepper.value != value) stepper.value = value;
	}

	// Face

	var faceList:ModelFaceList;
	var soloCheckBox:PsychUICheckBox;
	var alwaysCheckBox:PsychUICheckBox;
	var blinkCheckBox:PsychUICheckBox;

	function makeFaceTab()
	{
		var group = tabs.getTab('Face').menu;
		group.add(new FlxText(10, 13, 50, 'Search:'));
		var searchInput:PsychUIInputText = new PsychUIInputText(55, 11, 130, '');
		searchInput.onChange = (_, text:String) -> faceList.search = text;
		group.add(searchInput);
		var usedCheckBox:PsychUICheckBox = new PsychUICheckBox(196, 11, 'Only the ones in use', 130);
		usedCheckBox.onClick = () -> faceList.onlyUsed = usedCheckBox.checked;
		group.add(usedCheckBox);
		group.add(new FlxText(10, 34, 110, 'Blendshape'));
		group.add(new FlxText(132, 34, 90, 'Entire animation'));
		group.add(new FlxText(222, 34, 110, 'Right now (drag it)'));

		faceList = new ModelFaceList(10, 50, 19);
		faceList.isEdited = shape -> canEdit() && actor.animator.current.edit != null && actor.animator.current.edit.hasShape(shape);
		faceList.onChange = function(shape:Int, weight:Float, finished:Bool)
		{
			if (!canEdit()) return;
			pause();
			setFace(actor.model.morphs[shape], weight);
			if (finished) commit();
			else refresh();
		};
		faceList.onReset = shape -> removeFromEdit('face', [actor.model.morphs[shape]]);
		faceList.onSelect = _ -> updatePreview();
		group.add(faceList);

		soloCheckBox = new PsychUICheckBox(10, 476, 'Show only the selected one, at 100%', 210, updatePreview);
		alwaysCheckBox = new PsychUICheckBox(10, 500, 'Keep the selected one on during every animation', 270, function()
		{
			if (faceList.selected < 0 || actor == null)
			{
				alwaysCheckBox.checked = false;
				return;
			}
			var name:String = actor.model.morphs[faceList.selected];
			if (data.shapes == null) data.shapes = {};
			if (alwaysCheckBox.checked) Reflect.setField(data.shapes, name, 1);
			else
			{
				Reflect.deleteField(data.shapes, name);
				actor.animator.fixedMorphs.remove(faceList.selected);
			}
			if (alwaysCheckBox.checked) actor.animator.fixedMorphs.set(faceList.selected, 1);
			if (Reflect.fields(data.shapes).length < 1) Reflect.deleteField(data, 'shapes');
			commit();
		});
		blinkCheckBox = new PsychUICheckBox(10, 524, 'Blink', 60, updatePreview);
		group.add(soloCheckBox);
		group.add(alwaysCheckBox);
		group.add(blinkCheckBox);
		group.add(new PsychUIButton(240, 474, 'Look at Face', lookAtFace, 94));
		group.add(new FlxText(90, 526, 250, 'Blue: animation. Orange: edited, right click resets it.'));
	}

	/** Things that are only for the editor **/
	function updatePreview()
	{
		if (actor == null) return;
		actor.animator.autoBlink = blinkCheckBox.checked;
		actor.animator.previewShapes = soloCheckBox.checked && faceList.selected >= 0 ? [faceList.selected] : null;
		var name:String = faceList.selected >= 0 ? actor.model.morphs[faceList.selected] : null;
		alwaysCheckBox.checked = name != null && data.shapes != null && Reflect.field(data.shapes, name) != null;
	}

	// Animation

	static final USUAL_NAMES:Array<String> = [
		'idle', 'danceLeft', 'danceRight', 'singLEFT', 'singDOWN', 'singUP', 'singRIGHT', 'singLEFTmiss', 'singDOWNmiss', 'singUPmiss', 'singRIGHTmiss',
		'hey', 'cheer', 'sad', 'scared', 'hurt', 'dodge', 'attack', 'firstDeath', 'deathLoop', 'deathConfirm', 'idle-alt', 'singLEFT-alt', 'singDOWN-alt', 'singUP-alt', 'singRIGHT-alt'
	];

	var nameInput:PsychUIInputText;
	var sourceDropDown:PsychUIDropDownMenu;
	var sourceInput:PsychUIInputText;
	var fpsStepper:PsychUINumericStepper;
	var lengthStepper:PsychUINumericStepper;
	var loopCheckBox:PsychUICheckBox;

	function makeAnimationTab()
	{
		var group = tabs.getTab('Animation').menu;
		group.add(new FlxText(10, 12, 150, 'Name:'));
		nameInput = new PsychUIInputText(10, 28, 150, '');
		nameInput.unfocus = () -> renameAnimation(nameInput.text.trim());
		group.add(nameInput);
		group.add(new FlxText(178, 12, 150, 'Or one that the game uses:'));

		group.add(new FlxText(10, 66, 320, 'Movement that it starts from:'));
		group.add(new FlxText(10, 112, 320, 'Or type one, like "dance.fbx" for a file next to the model:'));
		sourceInput = new PsychUIInputText(10, 128, 310, '');
		sourceInput.unfocus = () -> changeSource(sourceInput.text.trim());
		group.add(sourceInput);

		group.add(new FlxText(10, 166, 90, 'Speed (24 = 1x):'));
		fpsStepper = new PsychUINumericStepper(110, 164, 1, 24, 1, 240, 0, 50);
		fpsStepper.onValueChange = function()
		{
			if (animation() == null) return;
			animation().fps = Std.int(fpsStepper.value);
			commit();
		};
		group.add(fpsStepper);
		loopCheckBox = new PsychUICheckBox(220, 164, 'Loops', 90, function()
		{
			if (animation() == null) return;
			animation().loop = loopCheckBox.checked;
			commit();
		});
		group.add(loopCheckBox);

		group.add(new FlxText(10, 196, 100, 'Length (frames):'));
		lengthStepper = new PsychUINumericStepper(110, 194, 1, 0, 0, 2400, 0, 50);
		lengthStepper.onValueChange = function()
		{
			if (!canEdit()) return;
			var edit:PoseEditData = getEdit(true);
			if (lengthStepper.value < 1) Reflect.deleteField(edit, 'length');
			else edit.length = FlxMath.roundDecimal(lengthStepper.value * FRAME, 4);
			if (edit.length == null && edit.keys.length < 1) Reflect.deleteField(data.edits, animation().anim);
			commit();
		};
		group.add(lengthStepper);
		group.add(new FlxText(220, 190, 115, '0 uses the one of the original movement.'));

		group.add(new FlxText(10, 236, RIGHT_WIDTH - 20,
			'To make an animation from zero, press "New": it starts just standing. Move the red line on the timeline, pose the bones, and repeat it on another frame.'
			+ '\n\nTo change one that already exists, select it and move what you want. The original movement stays below your changes.'
			+ '\n\nThe names that the game uses play by themselves. The others can be used with the "Play Animation" event.'));

		sourceDropDown = new PsychUIDropDownMenu(10, 82, ['-'], (_, name:String) -> changeSource(name), 290);
		group.add(sourceDropDown);
		group.add(new PsychUIDropDownMenu(178, 26, [''].concat(USUAL_NAMES), (_, name:String) -> if (name != null && name.length > 0) renameAnimation(name), 130));
	}

	function reloadSourceList()
	{
		var list:Array<String> = [Animator3D.STANDING];
		var set = actor.animator.set;
		for (names in [actor.model.clips.map(clip -> clip.substr(clip.lastIndexOf('|') + 1)), actor.animator.setClips(), set != null ? set.names : []])
			for (name in names) if (!list.contains(name)) list.push(name);
		for (anim in anims) if (!list.contains(anim.name)) list.push(anim.name);
		if (sourceDropDown.list.join('\n') != list.join('\n')) sourceDropDown.list = list;
	}

	function updateAnimationTab()
	{
		var anim:AnimArray = animation();
		if (anim == null) return;
		nameInput.text = anim.anim;
		sourceInput.text = anim.name;
		sourceDropDown.selectedLabel = anim.name;
		fpsStepper.value = anim.fps;
		loopCheckBox.checked = anim.loop;
		var edit:PoseEditData = getEdit();
		lengthStepper.value = edit != null && edit.length != null ? Math.round(edit.length / FRAME) : 0;
	}

	function renameAnimation(name:String)
	{
		var anim:AnimArray = animation();
		if (anim == null || name.length < 1 || name == anim.anim)
		{
			updateAnimationTab();
			return;
		}
		if (Lambda.exists(anims, other -> other.anim == name))
		{
			say('There\'s already an animation called "$name".', FlxColor.RED);
			updateAnimationTab();
			return;
		}
		var edit:PoseEditData = getEdit();
		if (edit != null)
		{
			Reflect.deleteField(data.edits, anim.anim);
			Reflect.setField(data.edits, name, edit);
		}
		anim.anim = name;
		prepareAnimations();
		selectAnimation(curAnim);
		commit();
	}

	function changeSource(name:String)
	{
		var anim:AnimArray = animation();
		if (anim == null || actor == null || name == null || name.length < 1 || name == anim.name)
		{
			updateAnimationTab();
			return;
		}
		anim.name = name;
		prepareAnimations();
		selectAnimation(curAnim);
		commit();
	}

	// Model

	/** Field, name, step, default, minimum, maximum, decimals, and if the model has to be loaded again **/
	static final OPTIONS:Array<Array<Dynamic>> = [
		['height', 'Size (pixels):', 10, 700, 50, 3000, 0, false],
		['angle', 'Looks to the side:', 5, 35, -180, 180, 0, false],
		['rotation', 'Extra Rotation:', 5, 0, -180, 180, 0, false],
		['look_at_camera', 'Looks at Camera:', 0.1, 0, 0, 1, 2, false],
		['wings_down', 'Lower Wings:', 5, 0, -90, 120, 0, false],
		['blend_time', 'Transition Time:', 0.01, 0.07, 0, 5, 2, false],
		['camera_pitch', 'Camera Pitch:', 1, 4, -45, 45, 0, false],
		['camera_distance', 'Camera Distance:', 0.5, 4.5, 1.5, 30, 1, true],
		['brightness', 'Brightness:', 0.05, 1, 0, 4, 2, false],
		['ambient', 'Ambient Light:', 0.05, 0.62, 0, 3, 2, false],
		['light', 'Front Light:', 0.05, 0.55, 0, 3, 2, false],
		['rim', 'Border Light:', 0.05, 0.35, 0, 3, 2, false],
		['seat_height', 'Seat Height:', 0.05, 0.45, 0.05, 2, 2, true]
	];

	var optionSteppers:Map<String, PsychUINumericStepper> = [];
	var pathInputs:Map<String, PsychUIInputText> = [];
	var meshDropDown:PsychUIDropDownMenu;
	var hideCheckBox:PsychUICheckBox;
	var glowCheckBox:PsychUICheckBox;

	function makeModelTab()
	{
		var group = tabs.getTab('Model').menu;
		for (i => path in [['file', 'Model:'], ['seat', 'Sits on:'], ['animation_set', 'Animation Set:']])
		{
			group.add(new FlxText(10, 14 + i * 24, 90, path[1]));
			var input:PsychUIInputText = new PsychUIInputText(100, 12 + i * 24, 230, '');
			input.unfocus = function()
			{
				var value:String = input.text.trim();
				var last:String = Reflect.field(data, path[0]);
				if (value == (last != null ? last : '')) return;
				if (value.length < 1) Reflect.deleteField(data, path[0]);
				else Reflect.setField(data, path[0], value);
				if (path[0] == 'file' && value.length < 1) data.file = '';
				reloadModel();
				resetView();
				commit();
			};
			pathInputs.set(path[0], input);
			group.add(input);
		}

		for (i => option in OPTIONS)
		{
			var x:Float = i % 2 == 0 ? 10 : 178;
			var y:Float = 92 + Std.int(i / 2) * 40;
			group.add(new FlxText(x, y, 160, option[1]));
			var stepper:PsychUINumericStepper = new PsychUINumericStepper(x, y + 14, option[2], option[3], option[4], option[5], option[6], 60);
			stepper.onValueChange = () -> changeOption(option, stepper.value);
			optionSteppers.set(option[0], stepper);
			group.add(stepper);
		}

		group.add(new FlxText(10, 386, 300, 'Part of the model:'));
		hideCheckBox = new PsychUICheckBox(10, 428, 'Hidden', 80, () -> toggleMesh('hide', hideCheckBox.checked));
		glowCheckBox = new PsychUICheckBox(110, 428, 'Glows on dark stages', 140, () -> toggleMesh('glow', glowCheckBox.checked));
		group.add(hideCheckBox);
		group.add(glowCheckBox);

		otherCheckBox = new PsychUICheckBox(10, 458, 'Show someone else too:', 150, reloadOther);
		group.add(otherCheckBox);
		group.add(new FlxText(178, 460, 160, 'This character is the:'));
		roleDropDown = new PsychUIDropDownMenu(178, 476, ROLES, (_, _) -> reloadOther(), 130);
		otherDropDown = new PsychUIDropDownMenu(10, 476, findOthers(), function(_, _)
		{
			otherCheckBox.checked = true;
			reloadOther();
		}, 140);

		group.add(new FlxText(10, 504, RIGHT_WIDTH - 20, 'Physics, icons, note colors, and linking bones or expressions are on the normal editor:'));
		group.add(new PsychUIButton(10, 530, 'Open Character Editor', function()
		{
			function open() LoadingState.loadAndSwitchState(new CharacterEditorState(charName, false));
			if (unsaved) openSubState(new Prompt('Your changes that weren\'t saved\nwill be lost.', open, 'Continue'));
			else open();
		}, 150));

		meshDropDown = new PsychUIDropDownMenu(10, 402, ['-'], (_, _) -> updateMeshOptions(), 290);
		group.add(otherDropDown);
		group.add(roleDropDown);
		group.add(meshDropDown);
	}

	/** Every character, starting with the usual ones **/
	static function findOthers():Array<String>
	{
		var list:Array<String> = ['bf', 'dad', 'gf'];
		var all:Array<String> = [];
		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'characters/'))
			for (file in NativeFileSystem.readDirectory(folder))
				if (file.toLowerCase().endsWith('.json')) all.push(file.substr(0, file.length - 5));
		all.sort(Reflect.compare);
		for (name in all) if (!list.contains(name)) list.push(name);
		return list;
	}

	function changeOption(option:Array<Dynamic>, value:Float)
	{
		if (data == null) return;
		if (value == option[3]) Reflect.deleteField(data, option[0]);
		else Reflect.setField(data, option[0], value);
		if (actor != null)
		{
			switch (option[0])
			{
				case 'look_at_camera': actor.animator.rig.lookAmount = value;
				case 'wings_down': actor.animator.rig.wingsDown = value;
				case 'blend_time': actor.animator.blendTime = value;
				case 'brightness': actor.view.brightness = value;
				case 'ambient': actor.view.ambient = value;
				case 'light': actor.view.light = value;
				case 'rim': actor.view.rim = value;
				case 'angle', 'rotation': yaw = gameYaw();
				case 'camera_pitch': pitch = value;
				default:
			}
			if (option[7]) reloadModel();
		}
		commit();
	}

	function updateModelTab()
	{
		for (field => input in pathInputs)
		{
			var value:String = Reflect.field(data, field);
			input.text = value != null ? value : '';
		}
		for (option in OPTIONS)
		{
			var value:Null<Float> = Reflect.field(data, option[0]);
			optionSteppers.get(option[0]).value = value != null ? value : option[3];
		}
		updateMeshOptions();
	}

	function reloadMeshList()
	{
		var list:Array<String> = [];
		for (chunk in actor.model.chunks)
			for (name in [chunk.mesh, chunk.material]) if (name != null && name.length > 0 && !list.contains(name)) list.push(name);
		meshDropDown.list = list.length > 0 ? list : ['-'];
		meshDropDown.selectedIndex = 0;
		updateMeshOptions();
	}

	function updateMeshOptions()
	{
		var name:String = meshDropDown.selectedLabel;
		hideCheckBox.checked = data != null && data.hide != null && data.hide.contains(name);
		glowCheckBox.checked = false;
		if (actor == null) return;
		for (chunk in actor.model.chunks)
			if ((chunk.mesh == name || chunk.material == name) && actor.view.isGlowing(chunk)) glowCheckBox.checked = true;
	}

	function toggleMesh(field:String, enabled:Bool)
	{
		var name:String = meshDropDown.selectedLabel;
		if (actor == null || name == null) return;

		var list:Array<String> = Reflect.field(data, field);
		if (list == null)
		{
			list = [];
			// Until now they were found automatically
			if (field == 'glow')
				for (chunk in actor.model.chunks) if (actor.view.isGlowing(chunk) && !list.contains(chunk.material)) list.push(chunk.material);
		}
		if (enabled && !list.contains(name)) list.push(name);
		if (!enabled)
		{
			list.remove(name);
			if (field == 'glow') // It could be there because of its material
				for (chunk in actor.model.chunks) if (chunk.mesh == name) list.remove(chunk.material);
		}
		if (field == 'hide' && list.length < 1) Reflect.deleteField(data, field);
		else Reflect.setField(data, field, list);
		actor.view.hidden = data.hide != null ? data.hide : [];
		actor.view.glowing = data.glow;
		commit();
		updateMeshOptions();
	}

	// ------------------------------------------------------------------ Others

	static final HELP:String = 'POSES\n'
		+ 'Drag a dot on the model to pose that bone. Hands and feet bring the arm or leg with them, and moving the hips bends the legs.\n'
		+ 'The selected one has arrows to move it straight, or rings to turn it. Joints stop where a body would, unless that is turned off.\n'
		+ 'Hold Shift to turn a bone instead of moving it, or Alt to roll it. 1, 2 and 3 choose what dragging does.\n'
		+ 'Every change goes on a key (the diamonds of the timeline), on the current frame. Drag the diamonds to move them.\n\n'
		+ 'FACE\n'
		+ 'The graphs show what each blendshape does during the entire animation. Drag a bar to change it, right click to reset it.\n\n'
		+ 'KEYS\n'
		+ 'Space - Play / Pause\n'
		+ 'Left / Right (or A / D) - Previous / next frame\n'
		+ 'Up / Down (or W / S) - Previous / next animation\n'
		+ 'K / Delete - Add / delete a key on this frame\n'
		+ 'Ctrl + C / Ctrl + V - Copy / paste the pose. Ctrl + Shift + V pastes it mirrored\n'
		+ 'Ctrl + Z / Ctrl + Y - Undo / redo\n'
		+ 'Ctrl + S - Save\n'
		+ 'O (hold) - See the original animation\n'
		+ 'F - Look at the face,  R - Reset the view\n\n'
		+ 'CAMERA\n'
		+ 'Drag the background to look around, use the wheel to zoom, and drag with the middle button to move.';

	function makeHelp()
	{
		help = new FlxSpriteGroup();
		var back:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		back.scale.set(FlxG.width, FlxG.height);
		back.updateHitbox();
		back.alpha = 0.85;
		help.add(back);
		var text:FlxText = new FlxText(140, 0, FlxG.width - 280, HELP, 16);
		text.y = (FlxG.height - text.height) / 2;
		help.add(text);
		help.visible = false;
		put(help);
	}

	function exit()
	{
		if (unsaved)
		{
			openSubState(new ExitConfirmationPrompt());
			return;
		}
		FlxG.mouse.visible = false;
		MusicBeatState.switchState(new MasterEditorMenu());
		FlxG.sound.playMusic(Paths.music('freakyMenu'));
	}

	public function UIEvent(id:String, sender:Dynamic) {}

	/** What gets saved. Without the keys that don't do anything. **/
	function toJson():String
	{
		if (data.edits != null)
		{
			for (name in Reflect.fields(data.edits))
			{
				var edit:PoseEditData = Reflect.field(data.edits, name);
				var keys:Array<PoseEditKey> = edit.keys != null ? edit.keys.filter(key -> key.bones != null || key.face != null) : [];
				if ((keys.length < 1 && edit.length == null) || !Lambda.exists(anims, anim -> anim.anim == name)) Reflect.deleteField(data.edits, name);
			}
			if (Reflect.fields(data.edits).length < 1) Reflect.deleteField(data, 'edits');
		}
		json.model3D = data;
		// Characters without their own list use every animation of the set
		json.animations = Json.stringify(anims) == defaultList ? [] : anims;

		var lists:Array<String> = ['offsets', 'position', 'healthbar_colors', 'camera_position', 'indices', 'left', 'down', 'up', 'right', 'hide', 'glow',
			PoseEdit3D.MOVE, PoseEdit3D.FIST_L, PoseEdit3D.FIST_R];
		for (part in CharacterEditorState.BODY_PARTS) lists.push(part[0]);
		if (actor != null) lists = lists.concat(actor.animator.rig.names);
		return PsychJsonPrinter.print(json, lists);
	}

	var file:FileReference;

	function save()
	{
		if (file != null || data == null) return;
		file = new FileReference();
		file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSave);
		file.addEventListener(Event.CANCEL, onSaveEnd);
		file.addEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		file.save(toJson(), '$charName.json');
	}

	function onSave(_)
	{
		unsaved = false;
		say('Saved!');
		onSaveEnd(_);
	}

	function onSaveError(_)
	{
		say('The file could not be saved!', FlxColor.RED);
		onSaveEnd(_);
	}

	function onSaveEnd(_)
	{
		if (file == null) return;
		file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSave);
		file.removeEventListener(Event.CANCEL, onSaveEnd);
		file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		file = null;
	}

	override function destroy()
	{
		super.destroy();
		if (actor != null) actor.dispose();
		actor = null;
	}
}
#end
