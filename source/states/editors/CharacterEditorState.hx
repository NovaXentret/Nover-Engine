package states.editors;

import openfl.display.BitmapData;
import flixel.graphics.FlxGraphic;
import flixel.util.FlxDestroyUtil;
import openfl.net.FileReference;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.utils.Assets;
import objects.Character;
import objects.Character3D;
import objects.HealthIcon;
import objects.Note;
import objects.Bar;
import states.editors.content.Prompt;
import states.editors.content.PsychJsonPrinter;

@:bitmap("assets/embed/images/ui/cursorCross.png")
class GraphicCursorCross extends BitmapData
{
}

class CharacterEditorState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	var character:Character;
	var ghost:FlxSprite;
	var animateGhost:FlxAnimate;
	var animateGhostImage:String;
	var cameraFollowPointer:FlxSprite;
	var isAnimateSprite:Bool = false;

	var silhouettes:FlxSpriteGroup;
	var dadPosition = FlxPoint.weak();
	var bfPosition = FlxPoint.weak();

	var helpBg:FlxSprite;
	var helpTexts:FlxSpriteGroup;
	var cameraZoomText:FlxText;
	var frameAdvanceText:FlxText;

	var healthBar:Bar;
	var healthIcon:HealthIcon;

	var copiedOffset:Array<Float> = [0, 0];
	var _char:String = null;
	var _goToPlayState:Bool = true;

	var anims = null;
	var animsTxt:FlxText;
	var curAnim = 0;

	private var camEditor:FlxCamera;
	private var camHUD:FlxCamera;

	var UI_box:PsychUIBox;
	var UI_characterbox:PsychUIBox;

	var unsavedProgress:Bool = false;

	var selectedFormat:FlxTextFormat = new FlxTextFormat(FlxColor.LIME);

	public function new(char:String = null, goToPlayState:Bool = true)
	{
		this._char = char;
		this._goToPlayState = goToPlayState;
		if (this._char == null)
			this._char = Character.DEFAULT_CHARACTER;

		super();
	}

	override function create()
	{
		CacheSystem.clearStoredMemory();
		CacheSystem.clearUnusedMemory();

		FlxG.sound.music.stop();
		camEditor = initPsychCamera();

		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		FlxG.cameras.add(camHUD, false);

		loadBG();

		silhouettes = new FlxSpriteGroup();
		add(silhouettes);

		var dad:FlxSprite = new FlxSprite(dadPosition.x, dadPosition.y).loadGraphic(Paths.image('editors/silhouetteDad'));
		dad.antialiasing = ClientPrefs.data.antialiasing;
		dad.active = false;
		dad.offset.set(-4, 1);
		silhouettes.add(dad);

		var boyfriend:FlxSprite = new FlxSprite(bfPosition.x, bfPosition.y + 350).loadGraphic(Paths.image('editors/silhouetteBF'));
		boyfriend.antialiasing = ClientPrefs.data.antialiasing;
		boyfriend.active = false;
		boyfriend.offset.set(-6, 2);
		silhouettes.add(boyfriend);

		silhouettes.alpha = 0.25;

		ghost = new FlxSprite();
		ghost.visible = false;
		ghost.alpha = ghostAlpha;
		add(ghost);
		animsTxt = new FlxText(10, 32, 400, '');
		animsTxt.setFormat(null, 16, FlxColor.WHITE, LEFT, OUTLINE_FAST, FlxColor.BLACK);
		animsTxt.scrollFactor.set();
		animsTxt.borderSize = 1;
		animsTxt.cameras = [camHUD];

		addCharacter();

		cameraFollowPointer = new FlxSprite().loadGraphic(FlxGraphic.fromClass(GraphicCursorCross));
		cameraFollowPointer.setGraphicSize(40, 40);
		cameraFollowPointer.updateHitbox();

		healthBar = new Bar(30, FlxG.height - 75);
		healthBar.scrollFactor.set();
		healthBar.cameras = [camHUD];

		healthIcon = new HealthIcon(character.healthIcon, false, false);
		healthIcon.y = FlxG.height - 150;
		healthIcon.cameras = [camHUD];

		add(cameraFollowPointer);
		add(healthBar);
		add(healthIcon);
		add(animsTxt);

		var tipText:FlxText = new FlxText(FlxG.width - 300, FlxG.height - 24, 300, 'Press ${(controls.mobileC) ? 'F' : 'F1'} for Help', 20);
		tipText.cameras = [camHUD];
		tipText.setFormat(null, 16, FlxColor.WHITE, RIGHT, OUTLINE_FAST, FlxColor.BLACK);
		tipText.borderColor = FlxColor.BLACK;
		tipText.scrollFactor.set();
		tipText.borderSize = 1;
		tipText.active = false;
		add(tipText);

		cameraZoomText = new FlxText(0, 50, 200, 'Zoom: 1x');
		cameraZoomText.setFormat(null, 16, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
		cameraZoomText.scrollFactor.set();
		cameraZoomText.borderSize = 1;
		cameraZoomText.screenCenter(X);
		cameraZoomText.cameras = [camHUD];
		add(cameraZoomText);

		frameAdvanceText = new FlxText(0, 75, 350, '');
		frameAdvanceText.setFormat(null, 16, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
		frameAdvanceText.scrollFactor.set();
		frameAdvanceText.borderSize = 1;
		frameAdvanceText.screenCenter(X);
		frameAdvanceText.cameras = [camHUD];
		add(frameAdvanceText);

		addHelpScreen();
		FlxG.mouse.visible = true;
		FlxG.camera.zoom = 1;

		makeUIMenu();

		updatePointerPos();
		updateHealthBar();
		character.finishAnimation();

		#if TOUCH_CONTROLS_ALLOWED
		addTouchPad('LEFT_FULL', 'CHARACTER_EDITOR');
		addTouchPadCamera(false);
		#end

		if (ClientPrefs.data.cacheOnGPU)
			CacheSystem.clearUnusedMemory();

		super.create();
	}

	function addHelpScreen()
	{
		var str:Array<String> = controls.mobileC ? [
			"CAMERA",
			"X/Y - Camera Zoom In/Out",
			"G + Arrow Buttons - Move Camera",
			"Z - Reset Camera Zoom",
			"",
			"CHARACTER",
			"A - Reset Current Offset",
			"V/D - Previous/Next Animation",
			"Arrow Buttons - Move Offset",
			"",
			"OTHER",
			"S - Toggle Silhouettes",
			"Hold C - Move Offsets 10x faster and Camera 4x faster"
		] : [
			"CAMERA",
			"E/Q - Camera Zoom In/Out",
			"J/K/L/I - Move Camera",
			"R - Reset Camera Zoom",
			"",
			"CHARACTER",
			"Ctrl + R - Reset Current Offset",
			"Ctrl + C - Copy Current Offset",
			"Ctrl + V - Paste Copied Offset on Current Animation",
			"Ctrl + Z - Undo Last Paste or Reset",
			"W/S - Previous/Next Animation",
			"Space - Replay Animation",
			"Arrow Keys/Mouse & Right Click - Move Offset",
			"A/D - Frame Advance (Back/Forward)",
			"",
			"OTHER",
			"F12 - Toggle Silhouettes",
			"Hold Shift - Move Offsets 10x faster and Camera 4x faster",
			"Hold Control - Move camera 4x slower"
			];

		helpBg = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		helpBg.scale.set(FlxG.width, FlxG.height);
		helpBg.updateHitbox();
		helpBg.alpha = 0.6;
		helpBg.cameras = [camHUD];
		helpBg.active = helpBg.visible = false;
		add(helpBg);

		helpTexts = new FlxSpriteGroup();
		helpTexts.cameras = [camHUD];
		for (i => txt in str)
		{
			if (txt.length < 1)
				continue;

			var helpText:FlxText = new FlxText(0, 0, 600, txt, 16);
			helpText.setFormat(null, 16, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
			helpText.borderColor = FlxColor.BLACK;
			helpText.scrollFactor.set();
			helpText.borderSize = 1;
			helpText.screenCenter();
			add(helpText);
			helpText.y += ((i - str.length / 2) * 32) + 16;
			helpText.active = false;
			helpTexts.add(helpText);
		}
		helpTexts.active = helpTexts.visible = false;
		add(helpTexts);
	}

	function addCharacter(reload:Bool = false)
	{
		var pos:Int = -1;
		if (character != null)
		{
			pos = members.indexOf(character);
			remove(character);
			character.destroy();
		}

		var isPlayer = (reload ? character.isPlayer : !predictCharacterIsNotPlayer(_char));
		character = Character3D.create(0, 0, _char, isPlayer);
		if (!reload && character.editorIsPlayer != null && isPlayer != character.editorIsPlayer)
		{
			character.isPlayer = !character.isPlayer;
			character.flipX = (character.originalFlipX != character.isPlayer);
			if (check_player != null)
				check_player.checked = character.isPlayer;
		}
		character.debugMode = true;
		character.missingCharacter = false;

		if (pos > -1)
			insert(pos, character);
		else
			add(character);
		updateCharacterPositions();
		reloadAnimList();
		if (healthBar != null && healthIcon != null)
			updateHealthBar();
	}

	function makeUIMenu()
	{
		UI_box = new PsychUIBox(FlxG.width - 275, 25, 250, 120, ['Ghost', 'Settings']);
		UI_box.scrollFactor.set();
		UI_box.cameras = [camHUD];

		UI_characterbox = new PsychUIBox(UI_box.x - 230, UI_box.y + UI_box.height + 10, 480, 325, ['Animations', 'Character', 'Note Colors', 'Note Textures', '3D Model', '3D Physics']);
		UI_characterbox.scrollFactor.set();
		UI_characterbox.cameras = [camHUD];
		add(UI_characterbox);
		add(UI_box);

		addGhostUI();
		addSettingsUI();
		addAnimationsUI();
		addCharacterUI();
		addNoteTexturesUI();
		addNoteColorsUI();
		addPhysicsUI();
		addModelUI();

		UI_box.selectedName = 'Settings';
		UI_characterbox.selectedName = 'Character';
	}

	var ghostAlpha:Float = 0.6;

	function addGhostUI()
	{
		var tab_group = UI_box.getTab('Ghost').menu;

		// var hideGhostButton:PsychUIButton = null;
		var makeGhostButton:PsychUIButton = new PsychUIButton(25, 15, "Make Ghost", function()
		{
			var anim = anims[curAnim];
			if (isModel()) // Its image always shows the current pose
			{
				FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
				return;
			}
			if (!character.isAnimationNull())
			{
				var myAnim = anims[curAnim];
				if (!character.isAnimateAtlas)
				{
					ghost.loadGraphic(character.graphic);
					ghost.frames.frames = character.frames.frames;
					ghost.animation.copyFrom(character.animation);
					ghost.animation.play(character.animation.curAnim.name, true, false, character.animation.curAnim.curFrame);
					ghost.animation.pause();
				}
				else
					if (myAnim != null) // This is VERY unoptimized and bad, I hope to find a better replacement that loads only a specific frame as bitmap in the future.
				{
					if (animateGhost == null) // If I created the animateGhost on create() and you didn't load an atlas, it would crash the game on destroy, so we create it here
					{
						animateGhost = new FlxAnimate(ghost.x, ghost.y);
						animateGhost.showPivot = false;
						insert(members.indexOf(ghost), animateGhost);
						animateGhost.active = false;
					}

					if (animateGhost == null || animateGhostImage != character.imageFile)
						Paths.loadAnimateAtlas(animateGhost, character.imageFile);

					if (myAnim.indices != null && myAnim.indices.length > 0)
						animateGhost.anim.addBySymbolIndices('anim', myAnim.name, myAnim.indices, 0, false);
					else
						animateGhost.anim.addBySymbol('anim', myAnim.name, 0, false);

					animateGhost.anim.play('anim', true, false, character.atlas.anim.curFrame);
					animateGhost.anim.pause();

					animateGhostImage = character.imageFile;
				}

				var spr:FlxSprite = !character.isAnimateAtlas ? ghost : animateGhost;
				if (spr != null)
				{
					spr.setPosition(character.x, character.y);
					spr.antialiasing = character.antialiasing;
					spr.flipX = character.flipX;
					spr.alpha = ghostAlpha;

					spr.scale.set(character.scale.x, character.scale.y);
					spr.updateHitbox();

					spr.offset.set(character.offset.x, character.offset.y);
					spr.visible = true;

					var otherSpr:FlxSprite = (spr == animateGhost) ? ghost : animateGhost;
					if (otherSpr != null)
						otherSpr.visible = false;
				}
				/*hideGhostButton.active = true;
					hideGhostButton.alpha = 1; */
				trace('created ghost image');
			}
		});

		/*hideGhostButton = new PsychUIButton(20 + makeGhostButton.width, makeGhostButton.y, "Hide Ghost", function() {
				ghost.visible = false;
				hideGhostButton.active = false;
				hideGhostButton.alpha = 0.6;
			});
			hideGhostButton.active = false;
			hideGhostButton.alpha = 0.6; */

		var highlightGhost:PsychUICheckBox = new PsychUICheckBox(20 + makeGhostButton.x + makeGhostButton.width, makeGhostButton.y, "Highlight Ghost", 100);
		highlightGhost.onClick = function()
		{
			var value = highlightGhost.checked ? 125 : 0;
			ghost.colorTransform.redOffset = value;
			ghost.colorTransform.greenOffset = value;
			ghost.colorTransform.blueOffset = value;
			if (animateGhost != null)
			{
				animateGhost.colorTransform.redOffset = value;
				animateGhost.colorTransform.greenOffset = value;
				animateGhost.colorTransform.blueOffset = value;
			}
		};

		var ghostAlphaSlider:PsychUISlider = new PsychUISlider(15, makeGhostButton.y + 25, function(v:Float)
		{
			ghostAlpha = v;
			ghost.alpha = ghostAlpha;
			if (animateGhost != null)
				animateGhost.alpha = ghostAlpha;
		}, ghostAlpha, 0, 1);
		ghostAlphaSlider.label = 'Opacity:';

		tab_group.add(makeGhostButton);
		// tab_group.add(hideGhostButton);
		tab_group.add(highlightGhost);
		tab_group.add(ghostAlphaSlider);
	}

	var check_player:PsychUICheckBox;
	var charDropDown:PsychUIDropDownMenu;

	function addSettingsUI()
	{
		var tab_group = UI_box.getTab('Settings').menu;

		check_player = new PsychUICheckBox(10, 60, "Playable Character", 100);
		check_player.checked = character.isPlayer;
		check_player.onClick = function()
		{
			character.isPlayer = !character.isPlayer;
			character.flipX = !character.flipX;
			updateCharacterPositions();
			updatePointerPos(false);
		};

		var reloadCharacter:PsychUIButton = new PsychUIButton(140, 20, "Reload Char", function()
		{
			addCharacter(true);
			updatePointerPos();
			reloadCharacterOptions();
			reloadCharacterDropDown();
		});

		var templateCharacter:PsychUIButton = new PsychUIButton(140, 50, "Load Template", function()
		{
			final _template:CharacterFile = {
				animations: [
					newAnim('idle', 'BF idle dance'),
					newAnim('singLEFT', 'BF NOTE LEFT0'),
					newAnim('singDOWN', 'BF NOTE DOWN0'),
					newAnim('singUP', 'BF NOTE UP0'),
					newAnim('singRIGHT', 'BF NOTE RIGHT0')
				],
				no_antialiasing: false,
				flip_x: false,
				healthicon: 'face',
				image: 'characters/BOYFRIEND',
				sing_duration: 4,
				scale: 1,
				healthbar_colors: [161, 161, 161],
				camera_position: [0, 0],
				position: [0, 0],
				vocals_file: null
			};

			character.loadCharacterFile(_template);
			character.missingCharacter = false;
			character.color = FlxColor.WHITE;
			character.alpha = 1;
			reloadAnimList();
			reloadCharacterOptions();
			updateCharacterPositions();
			updatePointerPos();
			reloadCharacterDropDown();
			updateHealthBar();
		});
		templateCharacter.normalStyle.bgColor = FlxColor.RED;
		templateCharacter.normalStyle.textColor = FlxColor.WHITE;

		charDropDown = new PsychUIDropDownMenu(10, 30, [''], function(index:Int, intended:String)
		{
			if (intended == null || intended.length < 1)
				return;

			var characterPath:String = 'characters/$intended.json';
			var path:String = Paths.getPath(characterPath, TEXT, null, true);
			if (NativeFileSystem.exists(path))
			{
				_char = intended;
				check_player.checked = character.isPlayer;
				addCharacter();
				reloadCharacterOptions();
				reloadCharacterDropDown();
				updatePointerPos();
			}
		else
		{
			reloadCharacterDropDown();
			FlxG.sound.play(Paths.sound('cancelMenu'));
		}
		});
		reloadCharacterDropDown();
		charDropDown.selectedLabel = _char;

		tab_group.add(new FlxText(charDropDown.x, charDropDown.y - 18, 80, 'Character:'));
		tab_group.add(check_player);
		tab_group.add(reloadCharacter);
		tab_group.add(templateCharacter);
		tab_group.add(charDropDown);
	}

	var animationDropDown:PsychUIDropDownMenu;
	var animationInputText:PsychUIInputText;
	var animationNameInputText:PsychUIInputText;
	var animationIndicesInputText:PsychUIInputText;
	var animationFramerate:PsychUINumericStepper;
	var animationLoopCheckBox:PsychUICheckBox;

	function addAnimationsUI()
	{
		var tab_group = UI_characterbox.getTab('Animations').menu;

		animationInputText = new PsychUIInputText(15, 85, 80, '', 8);
		animationNameInputText = new PsychUIInputText(animationInputText.x, animationInputText.y + 35, 150, '', 8);
		animationIndicesInputText = new PsychUIInputText(animationNameInputText.x, animationNameInputText.y + 40, 250, '', 8);
		animationFramerate = new PsychUINumericStepper(animationInputText.x + 170, animationInputText.y, 1, 24, 0, 240, 0);
		animationLoopCheckBox = new PsychUICheckBox(animationNameInputText.x + 170, animationNameInputText.y - 1, "Should it Loop?", 100);

		animationDropDown = new PsychUIDropDownMenu(15, animationInputText.y - 55, [''], function(selectedAnimation:Int, pressed:String)
		{
			var anim:AnimArray = character.animationsArray[selectedAnimation];
			animationInputText.text = anim.anim;
			animationNameInputText.text = anim.name;
			animationLoopCheckBox.checked = anim.loop;
			animationFramerate.value = anim.fps;

			var indicesStr:String = anim.indices?.toString() ?? "";
			animationIndicesInputText.text = indicesStr.substr(1, indicesStr.length - 2);
		});

		var addUpdateButton:PsychUIButton = new PsychUIButton(70, animationIndicesInputText.y + 60, "Add/Update", function()
		{
			var indicesText:String = animationIndicesInputText.text.trim();
			var indices:Array<Int> = [];
			if (indicesText.length > 0)
			{
				var indicesStr:Array<String> = animationIndicesInputText.text.trim().split(',');
				if (indicesStr.length > 0)
				{
					for (ind in indicesStr)
					{
						if (ind.contains('-'))
						{
							var splitIndices:Array<String> = ind.split('-');
							var indexStart:Int = Std.parseInt(splitIndices[0]);
							if (Math.isNaN(indexStart) || indexStart < 0)
								indexStart = 0;

							var indexEnd:Int = Std.parseInt(splitIndices[1]);
							if (Math.isNaN(indexEnd) || indexEnd < indexStart)
								indexEnd = indexStart;

							for (index in indexStart...indexEnd + 1)
								indices.push(index);
						}
						else
						{
							var index:Int = Std.parseInt(ind);
							if (!Math.isNaN(index) && index > -1)
								indices.push(index);
						}
					}
				}
			}

			var lastAnim:String = (character.animationsArray[curAnim] != null) ? character.animationsArray[curAnim].anim : '';
			var lastOffsets:Array<Int> = [0, 0];
			for (anim in character.animationsArray)
				if (animationInputText.text == anim.anim)
				{
					lastOffsets = anim.offsets;
					if (character.hasAnimation(animationInputText.text))
					{
						if (!character.isAnimateAtlas)
							character.animation.remove(animationInputText.text);
						else
							@:privateAccess character.atlas.anim.animsMap.remove(animationInputText.text);
					}
					character.animationsArray.remove(anim);
				}

			var addedAnim:AnimArray = newAnim(animationInputText.text, animationNameInputText.text);
			addedAnim.fps = Math.round(animationFramerate.value);
			addedAnim.loop = animationLoopCheckBox.checked;
			addedAnim.indices = indices;
			addedAnim.offsets = lastOffsets;
			addAnimation(addedAnim.anim, addedAnim.name, addedAnim.fps, addedAnim.loop, addedAnim.indices);
			character.animationsArray.push(addedAnim);

			reloadAnimList();
			@:arrayAccess curAnim = Std.int(Math.max(0, character.animationsArray.indexOf(addedAnim)));
			character.playAnim(addedAnim.anim, true);
			trace('Added/Updated animation: ' + animationInputText.text);
		});

		var removeButton:PsychUIButton = new PsychUIButton(180, animationIndicesInputText.y + 60, "Remove", function()
		{
			for (anim in character.animationsArray)
				if (animationInputText.text == anim.anim)
				{
					var resetAnim:Bool = false;
					if (anim.anim == character.getAnimationName())
						resetAnim = true;
					if (character.hasAnimation(anim.anim))
					{
						if (!character.isAnimateAtlas)
							character.animation.remove(anim.anim);
						else
							@:privateAccess character.atlas.anim.animsMap.remove(anim.anim);
						character.animOffsets.remove(anim.anim);
						character.animationsArray.remove(anim);
					}

					if (resetAnim && character.animationsArray.length > 0)
					{
						curAnim = FlxMath.wrap(curAnim, 0, anims.length - 1);
						character.playAnim(anims[curAnim].anim, true);
					}
					reloadAnimList();
					trace('Removed animation: ' + animationInputText.text);
					break;
				}
		});
		reloadAnimList();
		animationDropDown.selectedLabel = anims[0] != null ? anims[0].anim : '';

		tab_group.add(new FlxText(animationDropDown.x, animationDropDown.y - 18, 100, 'Animations:'));
		tab_group.add(new FlxText(animationInputText.x, animationInputText.y - 18, 100, 'Animation name:'));
		tab_group.add(new FlxText(animationFramerate.x, animationFramerate.y - 18, 100, 'Framerate:'));
		tab_group.add(new FlxText(animationNameInputText.x, animationNameInputText.y - 18, 150, 'Animation Symbol Name/Tag:'));
		tab_group.add(new FlxText(animationIndicesInputText.x, animationIndicesInputText.y - 18, 170, 'ADVANCED - Animation Indices:'));

		tab_group.add(animationInputText);
		tab_group.add(animationNameInputText);
		tab_group.add(animationIndicesInputText);
		tab_group.add(animationFramerate);
		tab_group.add(animationLoopCheckBox);
		tab_group.add(addUpdateButton);
		tab_group.add(removeButton);
		tab_group.add(animationDropDown);
	}

	var imageInputText:PsychUIInputText;
	var healthIconInputText:PsychUIInputText;
	var vocalsInputText:PsychUIInputText;

	var singDurationStepper:PsychUINumericStepper;
	var scaleStepper:PsychUINumericStepper;
	var positionXStepper:PsychUINumericStepper;
	var positionYStepper:PsychUINumericStepper;
	var positionCameraXStepper:PsychUINumericStepper;
	var positionCameraYStepper:PsychUINumericStepper;

	var flipXCheckBox:PsychUICheckBox;
	var noAntialiasingCheckBox:PsychUICheckBox;

	var healthColorStepperR:PsychUINumericStepper;
	var healthColorStepperG:PsychUINumericStepper;
	var healthColorStepperB:PsychUINumericStepper;

	function addCharacterUI()
	{
		var tab_group = UI_characterbox.getTab('Character').menu;

		imageInputText = new PsychUIInputText(15, 30, 200, character.imageFile, 8);
		var reloadImage:PsychUIButton = new PsychUIButton(imageInputText.x + 210, imageInputText.y - 3, "Reload Image", function()
		{
			var lastAnim = character.getAnimationName();
			character.imageFile = imageInputText.text;
			reloadCharacterImage();
			if (!character.isAnimationNull())
			{
				character.playAnim(lastAnim, true);
			}
		});

		var decideIconColor:PsychUIButton = new PsychUIButton(reloadImage.x, reloadImage.y + 30, "Get Icon Color", function()
		{
			var coolColor:FlxColor = FlxColor.fromInt(CoolUtil.dominantColor(healthIcon));
			character.healthColorArray[0] = coolColor.red;
			character.healthColorArray[1] = coolColor.green;
			character.healthColorArray[2] = coolColor.blue;
			updateHealthBar();
		});

		healthIconInputText = new PsychUIInputText(15, imageInputText.y + 35, 75, healthIcon.getCharacter(), 8);

		vocalsInputText = new PsychUIInputText(15, healthIconInputText.y + 35, 75, character.vocalsFile != null ? character.vocalsFile : '', 8);

		singDurationStepper = new PsychUINumericStepper(15, vocalsInputText.y + 45, 0.1, 4, 0, 999, 1);

		scaleStepper = new PsychUINumericStepper(15, singDurationStepper.y + 40, 0.1, 1, 0.05, 10, 2);

		flipXCheckBox = new PsychUICheckBox(singDurationStepper.x + 80, singDurationStepper.y, "Flip X", 50);
		flipXCheckBox.checked = character.flipX;
		if (character.isPlayer)
			flipXCheckBox.checked = !flipXCheckBox.checked;
		flipXCheckBox.onClick = function()
		{
			character.originalFlipX = !character.originalFlipX;
			character.flipX = (character.originalFlipX != character.isPlayer);
		};

		noAntialiasingCheckBox = new PsychUICheckBox(flipXCheckBox.x, flipXCheckBox.y + 40, "No Antialiasing", 80);
		noAntialiasingCheckBox.checked = character.noAntialiasing;
		noAntialiasingCheckBox.onClick = function()
		{
			character.antialiasing = false;
			if (!noAntialiasingCheckBox.checked && ClientPrefs.data.antialiasing)
			{
				character.antialiasing = true;
			}
			character.noAntialiasing = noAntialiasingCheckBox.checked;
		};

		positionXStepper = new PsychUINumericStepper(flipXCheckBox.x + 110, flipXCheckBox.y, 10, character.positionArray[0], -9000, 9000, 0);
		positionYStepper = new PsychUINumericStepper(positionXStepper.x + 70, positionXStepper.y, 10, character.positionArray[1], -9000, 9000, 0);

		positionCameraXStepper = new PsychUINumericStepper(positionXStepper.x, positionXStepper.y + 40, 10, character.cameraPosition[0], -9000, 9000, 0);
		positionCameraYStepper = new PsychUINumericStepper(positionYStepper.x, positionYStepper.y + 40, 10, character.cameraPosition[1], -9000, 9000, 0);

		var saveCharacterButton:PsychUIButton = new PsychUIButton(reloadImage.x, noAntialiasingCheckBox.y + 40, "Save Character", function()
		{
			saveCharacter();
		});

		healthColorStepperR = new PsychUINumericStepper(singDurationStepper.x, saveCharacterButton.y, 20, character.healthColorArray[0], 0, 255, 0);
		healthColorStepperG = new PsychUINumericStepper(singDurationStepper.x + 65, saveCharacterButton.y, 20, character.healthColorArray[1], 0, 255, 0);
		healthColorStepperB = new PsychUINumericStepper(singDurationStepper.x + 130, saveCharacterButton.y, 20, character.healthColorArray[2], 0, 255, 0);

		tab_group.add(new FlxText(15, imageInputText.y - 18, 100, 'Image file name:'));
		tab_group.add(new FlxText(15, healthIconInputText.y - 18, 100, 'Health icon name:'));
		tab_group.add(new FlxText(15, vocalsInputText.y - 18, 100, 'Vocals File Postfix:'));
		tab_group.add(new FlxText(15, singDurationStepper.y - 18, 120, 'Sing Animation length:'));
		tab_group.add(new FlxText(15, scaleStepper.y - 18, 100, 'Scale:'));
		tab_group.add(new FlxText(positionXStepper.x, positionXStepper.y - 18, 100, 'Character X/Y:'));
		tab_group.add(new FlxText(positionCameraXStepper.x, positionCameraXStepper.y - 18, 100, 'Camera X/Y:'));
		tab_group.add(new FlxText(healthColorStepperR.x, healthColorStepperR.y - 18, 100, 'Health Bar R/G/B:'));
		tab_group.add(imageInputText);
		tab_group.add(reloadImage);
		tab_group.add(decideIconColor);
		tab_group.add(healthIconInputText);
		tab_group.add(vocalsInputText);
		tab_group.add(singDurationStepper);
		tab_group.add(scaleStepper);
		tab_group.add(flipXCheckBox);
		tab_group.add(noAntialiasingCheckBox);
		tab_group.add(positionXStepper);
		tab_group.add(positionYStepper);
		tab_group.add(positionCameraXStepper);
		tab_group.add(positionCameraYStepper);
		tab_group.add(healthColorStepperR);
		tab_group.add(healthColorStepperG);
		tab_group.add(healthColorStepperB);
		tab_group.add(saveCharacterButton);
	}

	var colorNotes:Array<Note> = [];
	var colorSteppers:Array<Array<PsychUINumericStepper>> = []; // [inner, middle, outer][r, g, b]
	var colorSwatches:Array<FlxSprite> = [];
	var hexInputs:Array<PsychUIInputText> = [];
	var customColorsCheckBox:PsychUICheckBox;
	var noNoteRGBCheckBox:PsychUICheckBox;
	var hasAltColorsCheckBox:PsychUICheckBox;
	var editAltColorsCheckBox:PsychUICheckBox;

	var selectedColorNote:Int = 0;
	var disabledNoteColors:NoteColors = null; // Lets you untick "Custom Note Colors" without losing them

	// These are static so you can paste them on another character
	static var copiedNoteColors:Array<FlxColor> = null;
	static var copiedAllNoteColors:NoteColors = null;

	var pixelPreviewCheckBox:PsychUICheckBox;
	var previewDropDown:PsychUIDropDownMenu;
	static final PREVIEW_OWN:String = "Character's Notes";

	function addNoteColorsUI()
	{
		var tab_group = UI_characterbox.getTab('Note Colors').menu;

		customColorsCheckBox = new PsychUICheckBox(10, 8, "Custom Note Colors", 130, function()
		{
			if (customColorsCheckBox.checked)
				character.noteColors = disabledNoteColors != null ? disabledNoteColors : shownDefaultColors();
			else
			{
				disabledNoteColors = character.noteColors;
				character.noteColors = null;
			}
			updateNoteColorsUI();
		});
		noNoteRGBCheckBox = new PsychUICheckBox(180, 8, "Disable Note RGB", 130, function()
		{
			character.disableNoteRGB = noNoteRGBCheckBox.checked;
			updateNoteTexturesUI();
			updateNoteColorsUI();
		});
		hasAltColorsCheckBox = new PsychUICheckBox(10, 30, "Has Alt Note Colors", 130, function()
		{
			character.hasAltColors = hasAltColorsCheckBox.checked;
			if (character.hasAltColors && character.altNoteColors == null)
				character.altNoteColors = shownDefaultColors();
			editAltColorsCheckBox.checked = character.hasAltColors;
			updateNoteColorsUI();
		});
		editAltColorsCheckBox = new PsychUICheckBox(180, 30, "Edit Alt Colors", 130, function()
		{
			if (!character.hasAltColors)
				editAltColorsCheckBox.checked = false;
			else if (character.altNoteColors == null)
				character.altNoteColors = shownDefaultColors();
			updateNoteColorsUI();
		});

		for (i => name in ['Left', 'Down', 'Up', 'Right'])
		{
			var note:Note = new Note(0, i, null, false, true);
			note.active = false;
			note.setPosition(30 + i * 80, 56);
			colorNotes.push(note);
			tab_group.add(note);

			tab_group.add(new PsychUIButton(17 + i * 80, 106, name, function()
			{
				selectedColorNote = i;
				updateNoteColorsUI();
			}, 70));
		}

		for (i => name in ['Inner:', 'Middle:', 'Outer:'])
		{
			var rowY:Float = 146 + i * 26;
			tab_group.add(new FlxText(10, rowY, 60, name));

			var row:Array<PsychUINumericStepper> = [];
			for (j in 0...3)
			{
				var stepper:PsychUINumericStepper = new PsychUINumericStepper(70 + j * 65, rowY, 20, 0, 0, 255, 0);
				stepper.onValueChange = function() onNoteColorEdited(i);
				row.push(stepper);
				tab_group.add(stepper);
			}
			colorSteppers.push(row);

			var swatch:FlxSprite = new FlxSprite(275, rowY).makeGraphic(1, 1, FlxColor.WHITE);
			swatch.scale.set(55, 16);
			swatch.updateHitbox();
			colorSwatches.push(swatch);
			tab_group.add(swatch);

			var hexInput:PsychUIInputText = new PsychUIInputText(345, rowY, 60, '');
			hexInput.onChange = function(_, typed:String)
			{
				var color:Null<FlxColor> = readHexCode(typed);
				if (color != null) setNoteColor(i, color);
			};
			hexInput.unfocus = updateNoteColorsUI; // Goes back to the current color if it wasn't a valid code
			hexInputs.push(hexInput);
			tab_group.add(hexInput);
		}

		tab_group.add(new FlxText(345, 132, 90, 'Hex Code:'));

		tab_group.add(new PsychUIButton(10, 226, "Reset", function()
		{
			if (getEditedNoteColors() != null)
				setNoteColors(selectedColorNote, Character.directionColors(shownDefaultColors(), selectedColorNote));
		}, 62));
		tab_group.add(new PsychUIButton(76, 226, "Copy", function()
		{
			copiedNoteColors = Character.directionColors(getShownNoteColors(), selectedColorNote).copy();
		}, 62));
		tab_group.add(new PsychUIButton(142, 226, "Paste", function()
		{
			if (copiedNoteColors != null)
				setNoteColors(selectedColorNote, copiedNoteColors);
		}, 62));
		tab_group.add(new PsychUIButton(208, 226, "Copy All", function()
		{
			var colors:NoteColors = getShownNoteColors();
			copiedAllNoteColors = {left: colors.left.copy(), down: colors.down.copy(), up: colors.up.copy(), right: colors.right.copy()};
		}, 62));
		tab_group.add(new PsychUIButton(274, 226, "Paste All", function()
		{
			if (copiedAllNoteColors != null)
				for (i in 0...4)
					setNoteColors(i, Character.directionColors(copiedAllNoteColors, i));
		}, 62));

		pixelPreviewCheckBox = new PsychUICheckBox(10, 254, "Pixel Preview", 80, function()
		{
			reloadNotePreview();
			updateNoteColorsUI();
		});
		pixelPreviewCheckBox.broadcastCheckBoxEvent = false; // Doesn't change the character
		tab_group.add(pixelPreviewCheckBox);
		tab_group.add(new FlxText(104, 256, 90, "Preview Texture:"));

		tab_group.add(customColorsCheckBox);
		tab_group.add(noNoteRGBCheckBox);
		tab_group.add(hasAltColorsCheckBox);
		tab_group.add(editAltColorsCheckBox);

		previewDropDown = new PsychUIDropDownMenu(195, 252, [PREVIEW_OWN], function(index:Int, label:String)
		{
			reloadNotePreview();
			updateNoteColorsUI();
		}, 120);
		tab_group.add(previewDropDown);

		reloadTextureLists();
		reloadNoteColorsUI();
	}

	/** Runs a function as if we were on a pixel stage or not, ignoring what the last played song used **/
	function withPreviewStage(func:Void->Void)
	{
		var lastUI:String = PlayState.stageUI;
		PlayState.stageUI = pixelPreviewCheckBox.checked ? 'pixel' : 'normal';
		func();
		PlayState.stageUI = lastUI;
	}

	function getPreviewSkin():String
		return previewDropDown.selectedIndex > 0 ? TEXTURE_FOLDERS[0] + previewDropDown.selectedLabel : character.noteSkin;

	function reloadNotePreview()
	{
		withPreviewStage(function()
		{
			for (note in colorNotes)
			{
				note.setCharacterSkin(getPreviewSkin(), true);
				// The last texture might not have had this animation
				var anim:String = Note.colArray[note.noteData] + 'Scroll';
				if (note.animation.exists(anim))
					note.animation.play(anim, true);
				note.antialiasing = ClientPrefs.data.antialiasing && !pixelPreviewCheckBox.checked;
				note.setGraphicSize(45);
				note.updateHitbox();
			}
		});
	}

	function shownDefaultColors():NoteColors
		return Character.defaultNoteColors(pixelPreviewCheckBox.checked);

	function getShownNoteColors():NoteColors
	{
		var colors:NoteColors = getEditedNoteColors();
		return colors != null ? colors : shownDefaultColors();
	}

	function setNoteColors(direction:Int, newColors:Array<FlxColor>)
	{
		// Editing the default colors makes them custom
		if (getEditedNoteColors() == null)
			character.noteColors = shownDefaultColors();

		var colors:Array<FlxColor> = Character.directionColors(getEditedNoteColors(), direction);
		for (i in 0...3)
			colors[i] = newColors[i];
		unsavedProgress = true;
		updateNoteColorsUI();
	}

	function getEditedNoteColors():NoteColors
		return editAltColorsCheckBox.checked ? character.altNoteColors : character.noteColors;

	function onNoteColorEdited(part:Int)
	{
		var row:Array<PsychUINumericStepper> = colorSteppers[part];
		setNoteColor(part, FlxColor.fromRGB(Std.int(row[0].value), Std.int(row[1].value), Std.int(row[2].value)));
	}

	function setNoteColor(part:Int, color:FlxColor)
	{
		var colors:Array<FlxColor> = Character.directionColors(getShownNoteColors(), selectedColorNote).copy();
		colors[part] = color;
		setNoteColors(selectedColorNote, colors);
	}

	/** Like "FF00FF", "#FF00FF" or "0xFFFF00FF". Returns `null` if it isn't complete. **/
	static function readHexCode(code:String):Null<FlxColor>
	{
		var format:EReg = ~/^(#|0x)?([0-9a-f]{2})?([0-9a-f]{6})$/i;
		if (!format.match(code.trim())) return null;
		return FlxColor.fromInt(0xFF000000 | Std.parseInt('0x' + format.matched(3)));
	}

	/** Call this when the character was replaced **/
	function reloadNoteColorsUI()
	{
		disabledNoteColors = null;
		editAltColorsCheckBox.checked = false;
		previewDropDown.selectedIndex = 0;
		reloadNotePreview();
		updateNoteTexturesUI();
		updateNoteColorsUI();
	}

	function updateNoteColorsUI()
	{
		customColorsCheckBox.checked = (character.noteColors != null);
		noNoteRGBCheckBox.checked = character.disableNoteRGB;
		hasAltColorsCheckBox.checked = character.hasAltColors;

		var colors:NoteColors = getShownNoteColors();
		var isRaw:Bool = character.disableNoteRGB;
		withPreviewStage(function()
		{
			// Without a texture for this kind of stage, the regular notes are used
			var skin:String = getPreviewSkin();
			if (skin.length > 0 && !Note.noteSkinExists(skin))
				isRaw = false;
		});

		for (i => note in colorNotes)
		{
			var arr:Array<FlxColor> = Character.directionColors(colors, i);
			note.rgbShader.r = arr[0];
			note.rgbShader.g = arr[1];
			note.rgbShader.b = arr[2];
			note.rgbShader.enabled = !isRaw;
			note.alpha = (i == selectedColorNote) ? 1 : 0.5;
		}

		for (i => color in Character.directionColors(colors, selectedColorNote))
		{
			colorSteppers[i][0].value = color.red;
			colorSteppers[i][1].value = color.green;
			colorSteppers[i][2].value = color.blue;
			colorSwatches[i].color = color;
			// Not while typing on it
			if (PsychUIInputText.focusOn != hexInputs[i]) hexInputs[i].text = '#' + color.toHexString(false, false);
		}
	}

	static final TEXTURE_FOLDERS:Array<String> = ['noteSkins/', 'holdCovers/', 'noteSplashes/'];
	static final TEXTURE_DEFAULT:String = "Player's Choice";
	static final TEXTURE_CUSTOM:String = 'Custom Path';

	var textureDropDowns:Array<PsychUIDropDownMenu> = [];
	var textureInputs:Array<PsychUIInputText> = [];
	var textureStatus:Array<FlxText> = [];
	var rawTexturesCheckBox:PsychUICheckBox;

	function addNoteTexturesUI()
	{
		var tab_group = UI_characterbox.getTab('Note Textures').menu;

		// Same setting as "Disable Note RGB" on the other tab
		rawTexturesCheckBox = new PsychUICheckBox(10, 8, "Already colored (Disable Note RGB)", 230, function()
		{
			character.disableNoteRGB = rawTexturesCheckBox.checked;
			updateNoteTexturesUI();
			updateNoteColorsUI();
		});
		tab_group.add(rawTexturesCheckBox);

		tab_group.add(new PsychUIButton(10, 232, "Refresh Files", function()
		{
			Note.clearCheckedTextures();
			reloadTextureLists();
			reloadNotePreview();
			updateNoteTexturesUI();
			updateNoteColorsUI();
		}));
		tab_group.add(new FlxText(100, 230, 240, 'Paths start from the "images" folder, on either assets/shared or mods. Example: custom_notes/bidu'));

		for (i => name in ['Notes:', 'Strum Covers:', 'Splashes:'])
		{
			var rowY:Float = 38 + i * 64;
			tab_group.add(new FlxText(10, rowY, 90, name));

			var status:FlxText = new FlxText(100, rowY, 240, '');
			textureStatus.push(status);
			tab_group.add(status);

			var input:PsychUIInputText = new PsychUIInputText(186, rowY + 18, 150, '', 8);
			input.onChange = function(old:String, cur:String) setCharacterTexture(i, cur);
			input.unfocus = function() input.text = getCharacterTexture(i); // Shows the cleaned up path
			textureInputs.push(input);
			tab_group.add(input);
		}

		for (i in 0...TEXTURE_FOLDERS.length)
		{
			textureDropDowns.push(new PsychUIDropDownMenu(10, 38 + i * 64 + 16, [TEXTURE_DEFAULT, TEXTURE_CUSTOM], function(index:Int, label:String)
			{
				if (index == 0)
					setCharacterTexture(i, '');
				else if (label != TEXTURE_CUSTOM)
					setCharacterTexture(i, TEXTURE_FOLDERS[i] + label);
				textureInputs[i].text = getCharacterTexture(i);
			}, 150));
		}

		// The ones at the top have to open over the others
		var i:Int = textureDropDowns.length;
		while (--i >= 0)
			tab_group.add(textureDropDowns[i]);
	}

	function getCharacterTexture(type:Int):String
	{
		return switch (type)
		{
			case 0: character.noteSkin;
			case 1: character.strumSkin;
			default: character.splashSkin;
		}
	}

	function setCharacterTexture(type:Int, path:String)
	{
		path = Character.cleanTexturePath(path);
		switch (type)
		{
			case 0: character.noteSkin = path;
			case 1: character.strumSkin = path;
			default: character.splashSkin = path;
		}
		unsavedProgress = true;
		if (type == 0)
			reloadNotePreview();
		updateNoteTexturesUI();
		updateNoteColorsUI();
	}

	/** Looks for textures on the game's files and the mods folder **/
	function reloadTextureLists()
	{
		for (i => folder in TEXTURE_FOLDERS)
		{
			var found:Array<String> = [];
			for (directory in Mods.directoriesWithFile(Paths.getSharedPath(), 'images/$folder'))
				for (file in NativeFileSystem.readDirectory(directory))
				{
					var name:String = file.substr(0, file.length - 4);
					if (file.toLowerCase().endsWith('.png') && !found.contains(name) && Note.textureExists(folder + name))
						found.push(name);
				}
			found.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));

			textureDropDowns[i].list = [TEXTURE_DEFAULT, TEXTURE_CUSTOM].concat(found);
			if (i == 0)
			{
				previewDropDown.list = [PREVIEW_OWN].concat(found);
				previewDropDown.selectedIndex = 0;
			}
		}
	}

	function updateNoteTexturesUI()
	{
		rawTexturesCheckBox.checked = character.disableNoteRGB;
		for (i => dropDown in textureDropDowns)
		{
			var path:String = getCharacterTexture(i);
			var label:String = path.startsWith(TEXTURE_FOLDERS[i]) ? path.substr(TEXTURE_FOLDERS[i].length) : null;
			if (path.length < 1)
				dropDown.selectedIndex = 0;
			else
				dropDown.selectedIndex = Std.int(Math.max(1, dropDown.list.indexOf(label)));

			if (PsychUIInputText.focusOn != textureInputs[i])
				textureInputs[i].text = path;

			var status:FlxText = textureStatus[i];
			status.color = FlxColor.WHITE;
			if (path.length < 1)
				status.text = '';
			else if (Note.textureExists(path))
			{
				status.text = 'Found!';
				if (i == 0)
					status.text += Note.textureExists('pixelUI/$path', false) ? ' (Has pixel notes)' : ' (No pixel notes)';
				status.color = FlxColor.LIME;
			}
			else
			{
				status.text = Note.textureExists(path, false) ? 'Missing the .xml file!' : 'File not found!';
				status.color = FlxColor.RED;
			}
		}
	}

	static inline final MODEL_AUTO:String = '(Automatic)';
	static inline final MODEL_NONE:String = '(None)';

	/** The generic skeleton that the animations use. Each one gets linked to a bone of the model. **/
	public static final BODY_PARTS:Array<Array<String>> = [
		['hips', 'Hips'], ['neck', 'Neck'], ['head', 'Head'],
		['shoulderL', 'Left Shoulder'], ['armL', 'Left Upper Arm'], ['forearmL', 'Left Forearm'], ['handL', 'Left Hand'],
		['shoulderR', 'Right Shoulder'], ['armR', 'Right Upper Arm'], ['forearmR', 'Right Forearm'], ['handR', 'Right Hand'],
		['thighL', 'Left Thigh'], ['shinL', 'Left Shin'], ['footL', 'Left Foot'],
		['thighR', 'Right Thigh'], ['shinR', 'Right Shin'], ['footR', 'Right Foot']
	];
	static final EXPRESSIONS:Array<Array<String>> = [
		['aa', 'Mouth: Ah'], ['ee', 'Mouth: Eh'], ['ih', 'Mouth: Ee'], ['oh', 'Mouth: Oh'], ['ou', 'Mouth: Oo'],
		['blink', 'Blink'], ['winkL', 'Wink Left'], ['winkR', 'Wink Right'],
		['smile', 'Smile'], ['happy', 'Happy'], ['angry', 'Angry'], ['sad', 'Sad'], ['surprised', 'Surprised'], ['frown', 'Frown']
	];

	var modelStatus:FlxText;
	var partDropDown:PsychUIDropDownMenu;
	var boneDropDown:PsychUIDropDownMenu;
	var expressionDropDown:PsychUIDropDownMenu;
	var shapeDropDown:PsychUIDropDownMenu;
	var shapeInput:PsychUIInputText;
	var wiggleCheckBox:PsychUICheckBox;
	var expressionCheckBox:PsychUICheckBox;
	var blendStepper:PsychUINumericStepper;
	var pixelReadyCheckBox:PsychUICheckBox;
	var pixelModelCheckBox:PsychUICheckBox;
	var pixelSizeStepper:PsychUINumericStepper;

	function addModelUI()
	{
		var tab_group = UI_characterbox.getTab('3D Model').menu;

		modelStatus = new FlxText(10, 6, 400, '');
		tab_group.add(modelStatus);

		partDropDown = new PsychUIDropDownMenu(10, 62, ['-'], function(index:Int, label:String) updateModelUI(), 170);
		boneDropDown = new PsychUIDropDownMenu(225, 62, ['-'], function(index:Int, label:String) linkModel('bones', label), 170);
		expressionDropDown = new PsychUIDropDownMenu(10, 142, ['-'], function(index:Int, label:String) updateModelUI(), 170);
		shapeDropDown = new PsychUIDropDownMenu(225, 142, ['-'], function(index:Int, label:String) linkModel('face', label), 170);

		wiggleCheckBox = new PsychUICheckBox(10, 88, 'Wiggle this body part', 180, updateModelPreview);
		expressionCheckBox = new PsychUICheckBox(10, 168, 'Show this expression', 180, updateModelPreview);
		shapeInput = new PsychUIInputText(225, 184, 188, '', 8);
		shapeInput.unfocus = function() // Not while typing, the model has to be loaded again
		{
			var link:String = getModelLink('face');
			if (shapeInput.text.trim() != (link != null ? link : '')) linkModel('face', shapeInput.text.trim());
		};

		tab_group.add(new FlxText(10, 46, 190, 'Body Part:'));
		tab_group.add(new FlxText(225, 46, 190, 'Bone of this model:'));
		tab_group.add(new FlxText(10, 126, 190, 'Expression:'));
		tab_group.add(new FlxText(225, 126, 190, 'Blendshape of this model:'));
		tab_group.add(new FlxText(225, 168, 190, 'Or type it (A+B uses both):'));
		blendStepper = new PsychUINumericStepper(130, 202, 0.01, 0.07, 0, 5, 2, 60);
		blendStepper.onValueChange = function()
		{
			#if cpp
			if (!isModel()) return;
			var actor = cast(character, Character3D).actor;
			var data = cast(character, Character3D).modelData;
			if (blendStepper.value == backend.model3d.Animator3D.DEFAULT_BLEND_TIME) Reflect.deleteField(data, 'blend_time');
			else data.blend_time = blendStepper.value;
			if (actor != null) actor.animator.blendTime = blendStepper.value;
			unsavedProgress = true;
			#end
		};
		tab_group.add(new FlxText(10, 203, 120, 'Transition Time:'));
		tab_group.add(new FlxText(235, 203, 240, 'Seconds between animations, 0.07 is normal.'));
		tab_group.add(blendStepper);

		pixelReadyCheckBox = new PsychUICheckBox(10, 280, 'Already fits pixel stages', 170, function()
		{
			#if cpp
			if (!isModel()) return;
			var data = cast(character, Character3D).modelData;
			if (pixelReadyCheckBox.checked) data.pixel_ready = true;
			else Reflect.deleteField(data, 'pixel_ready');
			#end
		});
		pixelModelCheckBox = new PsychUICheckBox(165, 280, 'Preview on a pixel stage', 140, updateModelPreview);
		tab_group.add(pixelReadyCheckBox);
		tab_group.add(pixelModelCheckBox);
		#if cpp
		pixelSizeStepper = new PsychUINumericStepper(395, 280, 0.5, backend.model3d.ModelActor.PIXEL_SIZE, 1.5, 20, 1, 60);
		pixelSizeStepper.onValueChange = function()
		{
			if (!isModel()) return;
			var data = cast(character, Character3D).modelData;
			if (pixelSizeStepper.value == backend.model3d.ModelActor.PIXEL_SIZE) Reflect.deleteField(data, 'pixel_size');
			else data.pixel_size = pixelSizeStepper.value;
			unsavedProgress = true;
		};
		tab_group.add(new FlxText(328, 281, 70, 'Pixel Size:'));
		tab_group.add(pixelSizeStepper);
		#end

		tab_group.add(new PsychUIButton(10, 230, 'Reset All', function()
		{
			#if cpp
			if (!isModel()) return;
			var data = cast(character, Character3D).modelData;
			Reflect.deleteField(data, 'bones');
			Reflect.deleteField(data, 'face');
			unsavedProgress = true;
			reloadCharacterImage();
			#end
		}));
		tab_group.add(new FlxText(100, 226, 370, 'The names are found automatically when possible, only change the ones that are wrong or missing. Then save the character.'));

		tab_group.add(new PsychUIButton(10, 256, 'Make Icon', makeModelIcon));
		tab_group.add(new FlxText(100, 258, 220, 'Makes a health icon with the head.'));
		#if cpp
		tab_group.add(new PsychUIButton(320, 254, 'Open 3D Editor', function()
		{
			if (!isModel()) return;
			function open() LoadingState.loadAndSwitchState(new ModelEditorState(_char));
			if (unsavedProgress) openSubState(new Prompt('Your changes that weren\'t saved\nwill be lost.', open, 'Continue'));
			else open();
		}, 135));
		#end

		tab_group.add(expressionCheckBox);
		tab_group.add(wiggleCheckBox);
		tab_group.add(shapeInput);
		// The ones at the top have to open over the others
		tab_group.add(shapeDropDown);
		tab_group.add(expressionDropDown);
		tab_group.add(boneDropDown);
		tab_group.add(partDropDown);
		reloadModelLists();
	}

	static final PHYSICS_GROUPS:Array<Array<String>> = [
		['tail', 'Tail'], ['hair', 'Back Hair'], ['front_hair', 'Front Hair'], ['ears', 'Ears'], ['wings', 'Wings'],
		['ribbons', 'Ribbons'], ['clothes', 'Clothes'], ['chest', 'Chest']
	];
	/** Field, name, description, step, minimum, maximum and decimals **/
	static final PHYSICS_OPTIONS:Array<Array<Dynamic>> = [
		['movement', 'Movement:', 'How much the body moves it. 1 is realistic, more exaggerates it.', 0.25, 0, 10, 2],
		['pull', 'Pull:', 'How strongly it goes back. Lower is looser.', 0.05, 0, 1, 2],
		['spring', 'Spring:', 'How much it keeps bouncing.', 0.05, 0, 1, 2],
		['gravity', 'Gravity:', '1 hangs down, -1 floats up.', 0.05, -1, 1, 2],
		['max_angle', 'Max Angle:', 'Degrees that each bone can bend.', 1, 0, 180, 0],
		['sway', 'Sway:', 'How much it moves by itself, with the music.', 0.25, 0, 10, 2],
		['wind', 'Wind:', 'How much the wind of the stage moves it.', 0.1, 0, 10, 2]
	];

	var physicsStatus:FlxText;
	var physicsDropDown:PsychUIDropDownMenu;
	var physicsCheckBox:PsychUICheckBox;
	var shakeCheckBox:PsychUICheckBox;
	var windCheckBox:PsychUICheckBox;
	var physicsSteppers:Map<String, PsychUINumericStepper> = [];
	/** Group or bone of each option of the drop down **/
	var physicsKeys:Array<String> = [];

	function addPhysicsUI()
	{
		var tab_group = UI_characterbox.getTab('3D Physics').menu;

		physicsStatus = new FlxText(10, 6, 460, '');
		tab_group.add(physicsStatus);

		physicsDropDown = new PsychUIDropDownMenu(10, 52, ['-'], function(index:Int, label:String) updatePhysicsUI(), 200);
		physicsCheckBox = new PsychUICheckBox(250, 54, 'Has physics', 180, function() setPhysics('enabled', physicsCheckBox.checked));
		tab_group.add(new FlxText(10, 36, 220, 'What to change:'));

		for (i => option in PHYSICS_OPTIONS)
		{
			var field:String = option[0];
			var x:Float = i % 2 == 0 ? 10 : 250;
			var y:Float = 78 + Std.int(i / 2) * 44;
			var stepper:PsychUINumericStepper = new PsychUINumericStepper(x + 80, y, option[3], 0, option[4], option[5], option[6], 60);
			stepper.onValueChange = function() setPhysics(field, stepper.value);
			physicsSteppers.set(field, stepper);
			tab_group.add(new FlxText(x, y + 1, 80, option[1]));
			tab_group.add(new FlxText(x, y + 18, 215, option[2]));
			tab_group.add(stepper);
		}

		windCheckBox = new PsychUICheckBox(250, 212, 'Test it with wind', 200, updatePhysicsUI);
		tab_group.add(windCheckBox);
		shakeCheckBox = new PsychUICheckBox(10, 254, 'Shake the character, to test it', 200, updatePhysicsUI);
		tab_group.add(shakeCheckBox);
		tab_group.add(new PsychUIButton(250, 252, 'Reset This', function() resetPhysics(selectedPhysics())));
		tab_group.add(new PsychUIButton(350, 252, 'Reset All', function() resetPhysics(null)));
		tab_group.add(physicsCheckBox);
		tab_group.add(physicsDropDown);
	}

	function selectedPhysics():String
	{
		var index:Int = physicsDropDown.selectedIndex;
		return index >= 0 && index < physicsKeys.length ? physicsKeys[index] : null;
	}

	/** What a group or bone would use, if `key` didn't have its own settings **/
	function normalPhysics(key:String, field:String):Dynamic
	{
		#if cpp
		var rig = cast(character, Character3D).actor.animator.rig;
		var node:Int = rig.names.indexOf(key);
		if (backend.model3d.PhysBones.GROUPS.contains(key)) node = -1;
		var group:String = node < 0 ? key : (rig.isLoose(node) ? rig.physics.groupOf(node) : null);
		if (node >= 0 && group != null)
		{
			var value:Dynamic = ownPhysics(group, field);
			if (value != null) return value;
		}
		return field == 'enabled' ? true : Reflect.field(backend.model3d.PhysBones.defaults(group), field);
		#else
		return null;
		#end
	}

	function ownPhysics(key:String, field:String):Dynamic
	{
		#if cpp
		var all:Dynamic = cast(character, Character3D).modelData.physics;
		var data:Dynamic = all != null ? Reflect.field(all, key) : null;
		return data != null ? Reflect.field(data, field) : null;
		#else
		return null;
		#end
	}

	function setPhysics(field:String, value:Dynamic)
	{
		#if cpp
		var key:String = selectedPhysics();
		if (key == null || !isModel() || cast(character, Character3D).actor == null) return;

		var modelData = cast(character, Character3D).modelData;
		var all:Dynamic = modelData.physics != null ? modelData.physics : {};
		var data:Dynamic = Reflect.field(all, key);
		if (data == null) data = {};
		// Only the ones that are different get saved
		if (value == normalPhysics(key, field)) Reflect.deleteField(data, field);
		else Reflect.setField(data, field, value);

		if (Reflect.fields(data).length > 0) Reflect.setField(all, key, data);
		else Reflect.deleteField(all, key);
		if (Reflect.fields(all).length > 0) modelData.physics = all;
		else Reflect.deleteField(modelData, 'physics');
		applyPhysics();
		#end
	}

	/** `null` resets all of them **/
	function resetPhysics(key:String)
	{
		#if cpp
		if (!isModel() || cast(character, Character3D).actor == null) return;
		var modelData = cast(character, Character3D).modelData;
		if (key != null && modelData.physics != null) Reflect.deleteField(modelData.physics, key);
		if (key == null || (modelData.physics != null && Reflect.fields(modelData.physics).length < 1)) Reflect.deleteField(modelData, 'physics');
		applyPhysics();
		#end
	}

	function applyPhysics()
	{
		#if cpp
		cast(character, Character3D).actor.animator.rig.physics.setup(cast(character, Character3D).modelData.physics);
		unsavedProgress = true;
		updatePhysicsUI();
		#end
	}

	function updatePhysicsUI()
	{
		if (physicsDropDown == null) return;

		var labels:Array<String> = [];
		var lastKey:String = selectedPhysics();
		physicsKeys = [];
		physicsStatus.color = FlxColor.WHITE;
		physicsStatus.text = 'This character isn\'t 3D, so there\'s nothing to change here.';
		#if cpp
		if (isModel() && cast(character, Character3D).actor != null)
		{
			var rig = cast(character, Character3D).actor.animator.rig;
			var all:Dynamic = cast(character, Character3D).modelData.physics;
			rig.physics.shake = shakeCheckBox.checked;
			backend.model3d.Wind.load(windCheckBox.checked ? {x: 1, y: 0.15} : null); // Same as the limo
			function addOption(key:String, label:String)
			{
				physicsKeys.push(key);
				labels.push(all != null && Reflect.field(all, key) != null ? '$label (changed)' : label);
			}
			for (group in PHYSICS_GROUPS)
				if (rig.physics.groups.contains(group[0])) addOption(group[0], group[1]);
			physicsStatus.text = rig.physics.groups.length > 0 ? 'Choose a group, or type the name of a bone to only change that one and the ones attached to it.'
				: 'Nothing loose was found automatically, but you can type the name of a bone to add physics to it.';

			var bodyParts:Array<Int> = [for (node in rig.parts) node];
			var meshes:Array<String> = [for (chunk in cast(character, Character3D).actor.model.chunks) chunk.mesh];
			for (i => name in rig.names)
				if (name.length > 0 && !meshes.contains(name) && !bodyParts.contains(i) && !physicsKeys.contains(name)) addOption(name, 'Bone: $name');
		}
		#end

		if (labels.length < 1) labels = ['-'];
		var index:Int = Std.int(Math.max(0, physicsKeys.indexOf(lastKey)));
		if (physicsDropDown.list.join('\n') != labels.join('\n')) physicsDropDown.list = labels;
		physicsDropDown.selectedIndex = index;

		var key:String = selectedPhysics();
		if (key == null) return;
		function get(field:String):Dynamic
		{
			var value:Dynamic = ownPhysics(key, field);
			return value != null ? value : normalPhysics(key, field);
		}
		physicsCheckBox.checked = get('enabled') != false;
		for (field => stepper in physicsSteppers) stepper.value = get(field);
	}

	function makeModelIcon()
	{
		#if cpp
		if (!isModel()) return;

		var name:String = _char;
		var folder:String = Paths.mods((Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0 ? Mods.currentModDirectory + '/' : '') + 'images/icons');
		var path:String = '$folder/icon-$name.png';
		function save()
		{
			var bitmap:BitmapData = backend.model3d.ModelIcon.make(cast(character, Character3D).modelData);
			if (bitmap == null)
			{
				FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
				return;
			}
			try
			{
				if (!sys.FileSystem.exists(folder)) sys.FileSystem.createDirectory(folder);
				sys.io.File.saveBytes(path, bitmap.encode(bitmap.rect, new openfl.display.PNGEncoderOptions()));
			}
			catch (e:Dynamic)
			{
				modelStatus.text = 'Could not save "$path": $e';
				modelStatus.color = FlxColor.RED;
				return;
			}
			bitmap.dispose();

			// Loads the new one, even if it was already using that name
			healthIcon.changeIcon('face', false);
			var key:String = 'images/icons/icon-$name.png';
			var lastGraphic:FlxGraphic = backend.CacheSystem.currentTrackedAssets.get(key);
			backend.CacheSystem.currentTrackedAssets.remove(key);
			if (lastGraphic != null) FlxG.bitmap.remove(lastGraphic);
			character.healthIcon = name;
			healthIconInputText.text = name;
			updateHealthBar();
			unsavedProgress = true;
			modelStatus.text = 'Icon saved to "$path"';
			modelStatus.color = FlxColor.LIME;
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.4);
		}

		if (sys.FileSystem.exists(path)) openSubState(new Prompt('This character already has an icon.\nReplace it?', save, 'Replace'));
		else save();
		#end
	}

	/** Name that was chosen for the selected body part ("bones") or expression ("face"). `null` if it's automatic. **/
	function getModelLink(field:String):String
	{
		#if cpp
		if (!isModel()) return null;
		var links:Dynamic = Reflect.field(cast(character, Character3D).modelData, field);
		return links != null ? Reflect.field(links, selectedModelKey(field)) : null;
		#else
		return null;
		#end
	}

	function selectedModelKey(field:String):String
	{
		return field == 'bones' ? BODY_PARTS[Std.int(Math.max(0, partDropDown.selectedIndex))][0]
			: EXPRESSIONS[Std.int(Math.max(0, expressionDropDown.selectedIndex))][0];
	}

	function linkModel(field:String, name:String)
	{
		#if cpp
		if (!isModel()) return;

		var data = cast(character, Character3D).modelData;
		var links:Dynamic = Reflect.field(data, field);
		if (links == null) links = {};
		if (name == null || name == MODEL_AUTO || name.length < 1) Reflect.deleteField(links, selectedModelKey(field));
		else Reflect.setField(links, selectedModelKey(field), name == MODEL_NONE ? '' : name);

		if (Reflect.fields(links).length > 0) Reflect.setField(data, field, links);
		else Reflect.deleteField(data, field);
		unsavedProgress = true;
		reloadCharacterImage();
		#end
	}

	/** Call it when the model changes **/
	function reloadModelLists()
	{
		if (partDropDown == null) return;

		var bones:Array<String> = [];
		var shapes:Array<String> = [];
		#if cpp
		if (isModel() && cast(character, Character3D).actor != null)
		{
			var model = cast(character, Character3D).actor.model;
			for (name in model.nodes)
				if (name.length > 0 && !bones.contains(name)) bones.push(name);
			// Meshes can be used too, but they usually aren't what you're looking for
			var meshes:Array<String> = [for (chunk in model.chunks) chunk.mesh];
			bones = bones.filter(name -> !meshes.contains(name)).concat(bones.filter(name -> meshes.contains(name)));
			for (name in model.morphs) // Some models use "-----FACE-----" as separators
				if (name.length > 0 && !name.startsWith('---') && !shapes.contains(name)) shapes.push(name);
		}
		#end
		bones = [MODEL_AUTO, MODEL_NONE].concat(bones);
		shapes = [MODEL_AUTO, MODEL_NONE].concat(shapes);
		if (boneDropDown.list.join('\n') != bones.join('\n')) boneDropDown.list = bones;
		if (shapeDropDown.list.join('\n') != shapes.join('\n')) shapeDropDown.list = shapes;
		updateModelUI();
	}

	function updateModelUI()
	{
		if (partDropDown == null) return;

		var parts:Array<String> = ['-'];
		var expressions:Array<String> = ['-'];
		modelStatus.color = FlxColor.WHITE;
		modelStatus.text = 'This character isn\'t 3D, so there\'s nothing to change here.';
		#if cpp
		if (isModel())
		{
			var actor = cast(character, Character3D).actor;
			var blendTime:Null<Float> = cast(character, Character3D).modelData.blend_time;
			pixelReadyCheckBox.checked = cast(character, Character3D).modelData.pixel_ready == true;
			var pixelSize:Null<Float> = cast(character, Character3D).modelData.pixel_size;
			pixelSizeStepper.value = pixelSize != null ? pixelSize : backend.model3d.ModelActor.PIXEL_SIZE;
			blendStepper.value = blendTime != null ? blendTime : backend.model3d.Animator3D.DEFAULT_BLEND_TIME;
			if (actor == null)
			{
				modelStatus.text = 'The model could not be loaded! Check its file on the "Character" tab.';
				modelStatus.color = FlxColor.RED;
			}
			else
			{
				var rig = actor.animator.rig;
				var missing:Array<String> = [for (part in BODY_PARTS) if (!rig.parts.exists(part[0])) part[1]];
				parts = [for (part in BODY_PARTS) part[1] + ' > ' + (rig.parts.exists(part[0]) ? rig.names[rig.parts.get(part[0])] : 'NOT FOUND')];
				expressions = [
					for (expression in EXPRESSIONS)
					{
						var ids:Array<Int> = actor.animator.face.get(expression[0]);
						expression[1] + ' > ' + (ids.length > 0 ? [for (id in ids) actor.model.morphs[id]].join('+') : 'NOT FOUND');
					}
				];

				if (!rig.isHumanoid)
				{
					modelStatus.text = 'Hips and both Upper Arms are needed to use the poses! Without them, the entire model just leans and bounces.';
					modelStatus.color = FlxColor.RED;
				}
				else if (missing.length > 0)
				{
					modelStatus.text = 'Works, but these were not found: ' + missing.join(', ');
					modelStatus.color = FlxColor.YELLOW;
				}
				else
				{
					modelStatus.text = 'Every body part was found!';
					modelStatus.color = FlxColor.LIME;
				}
			}
		}
		#end

		for (dropDown => list in [partDropDown => parts, expressionDropDown => expressions])
		{
			var index:Int = Std.int(Math.max(0, Math.min(list.length - 1, dropDown.selectedIndex)));
			if (dropDown.list.join('\n') != list.join('\n')) dropDown.list = list;
			dropDown.selectedIndex = index;
		}
		selectModelLink(boneDropDown, getModelLink('bones'));
		selectModelLink(shapeDropDown, getModelLink('face'));
		var shape:String = getModelLink('face');
		shapeInput.text = shape != null ? shape : '';
		updateModelPreview();
		updatePhysicsUI();
	}

	function selectModelLink(dropDown:PsychUIDropDownMenu, name:String)
		dropDown.selectedLabel = name == null ? MODEL_AUTO : (name == '' ? MODEL_NONE : name);

	function updateModelPreview()
	{
		#if cpp
		if (!isModel()) return;
		cast(character, Character3D).pixelPreview = pixelModelCheckBox.checked;
		if (cast(character, Character3D).actor == null) return;

		var animator = cast(character, Character3D).actor.animator;
		var part:String = selectedModelKey('bones');
		animator.wiggleBone = wiggleCheckBox.checked && animator.rig.parts.exists(part) ? animator.rig.parts.get(part) : -1;
		animator.previewShapes = expressionCheckBox.checked ? animator.face.get(selectedModelKey('face')) : null;
		#end
	}

	public function UIEvent(id:String, sender:Dynamic)
	{
		// trace(id, sender);
		if (id == PsychUICheckBox.CLICK_EVENT)
			unsavedProgress = true;

		if (id == PsychUIInputText.CHANGE_EVENT)
		{
			if (sender == healthIconInputText)
			{
				var lastIcon = healthIcon.getCharacter();
				healthIcon.changeIcon(healthIconInputText.text, false);
				character.healthIcon = healthIconInputText.text;
				if (lastIcon != healthIcon.getCharacter())
					updatePresence();
				unsavedProgress = true;
			}
			else if (sender == vocalsInputText)
			{
				character.vocalsFile = vocalsInputText.text;
				unsavedProgress = true;
			}
			else if (sender == imageInputText)
			{
				character.imageFile = imageInputText.text;
				unsavedProgress = true;
			}
		}
		else if (id == PsychUINumericStepper.CHANGE_EVENT)
		{
			if (sender == scaleStepper)
			{
				reloadCharacterImage();
				character.jsonScale = sender.value;
				character.scale.set(character.jsonScale, character.jsonScale);
				character.updateHitbox();
				updatePointerPos(false);
				unsavedProgress = true;
			}
			else if (sender == positionXStepper)
			{
				character.positionArray[0] = positionXStepper.value;
				updateCharacterPositions();
				unsavedProgress = true;
			}
			else if (sender == positionYStepper)
			{
				character.positionArray[1] = positionYStepper.value;
				updateCharacterPositions();
				unsavedProgress = true;
			}
			else if (sender == singDurationStepper)
			{
				character.singDuration = singDurationStepper.value;
				unsavedProgress = true;
			}
			else if (sender == positionCameraXStepper)
			{
				character.cameraPosition[0] = positionCameraXStepper.value;
				updatePointerPos();
				unsavedProgress = true;
			}
			else if (sender == positionCameraYStepper)
			{
				character.cameraPosition[1] = positionCameraYStepper.value;
				updatePointerPos();
				unsavedProgress = true;
			}
			else if (sender == healthColorStepperR)
			{
				character.healthColorArray[0] = Math.round(healthColorStepperR.value);
				updateHealthBar();
				unsavedProgress = true;
			}
			else if (sender == healthColorStepperG)
			{
				character.healthColorArray[1] = Math.round(healthColorStepperG.value);
				updateHealthBar();
				unsavedProgress = true;
			}
			else if (sender == healthColorStepperB)
			{
				character.healthColorArray[2] = Math.round(healthColorStepperB.value);
				updateHealthBar();
				unsavedProgress = true;
			}
		}
	}

	function reloadCharacterImage()
	{
		var lastAnim:String = character.getAnimationName();
		var anims:Array<AnimArray> = character.animationsArray.copy();

		#if cpp
		if (isModel())
		{
			cast(character, Character3D).reloadModel();
			if (lastAnim != null && lastAnim != '')
				character.playAnim(lastAnim, true);
			reloadModelLists();
			return;
		}
		#end

		character.atlas = FlxDestroyUtil.destroy(character.atlas);
		character.isAnimateAtlas = false;
		character.color = FlxColor.WHITE;
		character.alpha = 1;

		if (Paths.fileExists('images/' + character.imageFile + '/Animation.json', TEXT))
		{
			character.atlas = new FlxAnimate();
			character.atlas.showPivot = false;
			try
			{
				Paths.loadAnimateAtlas(character.atlas, character.imageFile);
			}
			catch (e:Dynamic)
			{
				FlxG.log.warn('Could not load atlas ${character.imageFile}: $e');
			}
			character.isAnimateAtlas = true;
		}
		else
		{
			character.frames = Paths.getMultiAtlas(character.imageFile.split(','));
		}

		for (anim in anims)
		{
			var animAnim:String = '' + anim.anim;
			var animName:String = '' + anim.name;
			var animFps:Int = anim.fps;
			var animLoop:Bool = !!anim.loop; // Bruh
			var animIndices:Array<Int> = anim.indices;
			addAnimation(animAnim, animName, animFps, animLoop, animIndices);
		}

		if (anims.length > 0)
		{
			if (lastAnim != '')
				character.playAnim(lastAnim, true);
			else
				character.dance();
		}
	}

	function reloadCharacterOptions()
	{
		if (UI_characterbox == null)
			return;

		check_player.checked = character.isPlayer;
		imageInputText.text = character.imageFile;
		healthIconInputText.text = character.healthIcon;
		vocalsInputText.text = character.vocalsFile != null ? character.vocalsFile : '';
		singDurationStepper.value = character.singDuration;
		scaleStepper.value = character.jsonScale;
		flipXCheckBox.checked = character.originalFlipX;
		noAntialiasingCheckBox.checked = character.noAntialiasing;
		positionXStepper.value = character.positionArray[0];
		positionYStepper.value = character.positionArray[1];
		positionCameraXStepper.value = character.cameraPosition[0];
		positionCameraYStepper.value = character.cameraPosition[1];
		reloadAnimationDropDown();
		updateHealthBar();
		reloadNoteColorsUI();
		reloadModelLists();
	}

	var holdingArrowsTime:Float = 0;
	var holdingArrowsElapsed:Float = 0;
	var holdingFrameTime:Float = 0;
	var holdingFrameElapsed:Float = 0;
	var undoOffsets:Array<Float> = null;

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		// ? pulling key presses

		var pressed_I = FlxG.keys.pressed.I;
		var pressed_J = FlxG.keys.pressed.J;
		var pressed_K = FlxG.keys.pressed.K;
		var pressed_L = FlxG.keys.pressed.L;

		var pressed_E = FlxG.keys.pressed.E;
		var pressed_Q = FlxG.keys.pressed.Q;

		var justPressed_F12 = FlxG.keys.justPressed.F12;
		var justPressed_F1 = FlxG.keys.justPressed.F1;
		var justPressed_ESC = FlxG.keys.justPressed.ESCAPE;

		var justPressed_RESET = FlxG.keys.justPressed.R && !FlxG.keys.pressed.CONTROL;

		var pressed_SHIFT = FlxG.keys.pressed.SHIFT;
		#if TOUCH_CONTROLS_ALLOWED
		pressed_I = pressed_I || touchPad.buttonG.pressed && touchPad.buttonUp.pressed;
		pressed_J = pressed_J || touchPad.buttonG.pressed && touchPad.buttonLeft.pressed;
		pressed_K = pressed_K || touchPad.buttonG.pressed && touchPad.buttonDown.pressed;
		pressed_L = pressed_L || touchPad.buttonG.pressed && touchPad.buttonRight.pressed;

		pressed_E = pressed_E || touchPad.buttonX.pressed;
		pressed_Q = pressed_Q || touchPad.buttonY.pressed;

		justPressed_F12 = justPressed_F12 || touchPad.buttonS.justPressed;
		justPressed_F1 = justPressed_F1 || touchPad.buttonF.justPressed;
		justPressed_ESC = justPressed_ESC || touchPad.buttonB.justPressed;

		justPressed_RESET = justPressed_RESET || touchPad.buttonZ.justPressed;

		pressed_SHIFT = pressed_SHIFT || touchPad.buttonC.pressed;
		#end

		if (PsychUIInputText.focusOn != null)
		{
			ClientPrefs.toggleVolumeKeys(false);
			return;
		}
		ClientPrefs.toggleVolumeKeys(true);

		var shiftMult:Float = 1;
		var ctrlMult:Float = 1;
		var shiftMultBig:Float = 1;
		if (pressed_SHIFT)
		{
			shiftMult = 4;
			shiftMultBig = 10;
		}
		if (FlxG.keys.pressed.CONTROL)
			ctrlMult = 0.25;

		// CAMERA CONTROLS
		if (pressed_J)
			FlxG.camera.scroll.x -= elapsed * 500 * shiftMult * ctrlMult;
		if (pressed_K)
			FlxG.camera.scroll.y += elapsed * 500 * shiftMult * ctrlMult;
		if (pressed_L)
			FlxG.camera.scroll.x += elapsed * 500 * shiftMult * ctrlMult;
		if (pressed_I)
			FlxG.camera.scroll.y -= elapsed * 500 * shiftMult * ctrlMult;

		var lastZoom = FlxG.camera.zoom;
		if (justPressed_RESET)
			FlxG.camera.zoom = 1;
		else if (pressed_E && FlxG.camera.zoom < 3)
		{
			FlxG.camera.zoom += elapsed * FlxG.camera.zoom * shiftMult * ctrlMult;
			if (FlxG.camera.zoom > 3)
				FlxG.camera.zoom = 3;
		}
		else if (pressed_Q && FlxG.camera.zoom > 0.1)
		{
			FlxG.camera.zoom -= elapsed * FlxG.camera.zoom * shiftMult * ctrlMult;
			if (FlxG.camera.zoom < 0.1)
				FlxG.camera.zoom = 0.1;
		}
		else if(FlxG.mouse.wheel != 0)
			FlxG.camera.zoom = FlxMath.bound(FlxG.camera.zoom - elapsed * FlxG.camera.zoom * shiftMult * ctrlMult * -(FlxG.mouse.wheel*1.3),0.1,3);

		if (lastZoom != FlxG.camera.zoom)
			cameraZoomText.text = 'Zoom: ' + FlxMath.roundDecimal(FlxG.camera.zoom, 2) + 'x';

		// CHARACTER CONTROLS
		var changedAnim:Bool = false;
		if (anims.length > 1)
		{
			#if TOUCH_CONTROLS_ALLOWED
			if ((FlxG.keys.justPressed.W || touchPad.buttonV.justPressed) && !touchPad.buttonG.pressed && (changedAnim = true))
				curAnim--;
			else if ((FlxG.keys.justPressed.S || touchPad.buttonD.justPressed) && !touchPad.buttonG.pressed && (changedAnim = true))
				curAnim++;
			#else
			if ((FlxG.keys.justPressed.W) && (changedAnim = true))
				curAnim--;
			else if ((FlxG.keys.justPressed.S) && (changedAnim = true))
				curAnim++;
			#end

			if (changedAnim)
			{
				undoOffsets = null;
				curAnim = FlxMath.wrap(curAnim, 0, anims.length - 1);
				character.playAnim(anims[curAnim].anim, true);
				updateText();
			}
		}

		var changedOffset = false;

		var not_G_pressed = true;
		var moveKeysP = [
			FlxG.keys.justPressed.LEFT,
			FlxG.keys.justPressed.RIGHT,
			FlxG.keys.justPressed.UP,
			FlxG.keys.justPressed.DOWN
		];
		var moveKeys = [
			FlxG.keys.pressed.LEFT,
			FlxG.keys.pressed.RIGHT,
			FlxG.keys.pressed.UP,
			FlxG.keys.pressed.DOWN
		];
		#if TOUCH_CONTROLS_ALLOWED
		if (controls.mobileC)
		{
			moveKeysP = [
				touchPad.buttonLeft.justPressed,
				touchPad.buttonRight.justPressed,
				touchPad.buttonUp.justPressed,
				touchPad.buttonDown.justPressed
			];
			moveKeys = [
				touchPad.buttonLeft.pressed,
				touchPad.buttonRight.pressed,
				touchPad.buttonUp.pressed,
				touchPad.buttonDown.pressed
			];
			not_G_pressed = !touchPad.buttonG.pressed;
		}
		#end
		if (moveKeysP.contains(true) && not_G_pressed)
		{
			character.offset.x += ((moveKeysP[0] ? 1 : 0) - (moveKeysP[1] ? 1 : 0)) * shiftMultBig;
			character.offset.y += ((moveKeysP[2] ? 1 : 0) - (moveKeysP[3] ? 1 : 0)) * shiftMultBig;
			changedOffset = true;
		}

		if (moveKeys.contains(true) && not_G_pressed)
		{
			holdingArrowsTime += elapsed;
			if (holdingArrowsTime > 0.6)
			{
				holdingArrowsElapsed += elapsed;
				while (holdingArrowsElapsed > (1 / 60))
				{
					character.offset.x += ((moveKeys[0] ? 1 : 0) - (moveKeys[1] ? 1 : 0)) * shiftMultBig;
					character.offset.y += ((moveKeys[2] ? 1 : 0) - (moveKeys[3] ? 1 : 0)) * shiftMultBig;
					holdingArrowsElapsed -= (1 / 60);
					changedOffset = true;
				}
			}
		}
		else
			holdingArrowsTime = 0;

		if (FlxG.mouse.pressedRight && (FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0))
		{
			character.offset.x -= FlxG.mouse.deltaScreenX;
			character.offset.y -= FlxG.mouse.deltaScreenY;
			changedOffset = true;
		}

		if (FlxG.keys.pressed.CONTROL)
		{
			if (FlxG.keys.justPressed.C)
			{
				copiedOffset[0] = character.offset.x;
				copiedOffset[1] = character.offset.y;
				changedOffset = true;
			}
			else if (FlxG.keys.justPressed.V)
			{
				undoOffsets = [character.offset.x, character.offset.y];
				character.offset.x = copiedOffset[0];
				character.offset.y = copiedOffset[1];
				changedOffset = true;
			}
			else if (FlxG.keys.justPressed.R)
			{
				undoOffsets = [character.offset.x, character.offset.y];
				character.offset.set(0, 0);
				changedOffset = true;
			}
			else if (FlxG.keys.justPressed.Z && undoOffsets != null)
			{
				character.offset.x = undoOffsets[0];
				character.offset.y = undoOffsets[1];
				changedOffset = true;
			}
		}
		#if TOUCH_CONTROLS_ALLOWED
		if (touchPad.buttonA.justPressed)
		{
			undoOffsets = [character.offset.x, character.offset.y];
			character.offset.x = copiedOffset[0];
			character.offset.y = copiedOffset[1];
			changedOffset = true;
		}
		#end

		var anim = anims[curAnim];
		if (changedOffset && anim != null && anim.offsets != null)
		{
			anim.offsets[0] = Std.int(character.offset.x);
			anim.offsets[1] = Std.int(character.offset.y);

			character.addOffset(anim.anim, character.offset.x, character.offset.y);
			updateText();
		}

		var txt = 'ERROR: No Animation Found';
		var clr = FlxColor.RED;
		if (!character.isAnimationNull())
		{
			if (FlxG.keys.pressed.A || FlxG.keys.pressed.D)
			{
				holdingFrameTime += elapsed;
				if (holdingFrameTime > 0.5)
					holdingFrameElapsed += elapsed;
			}
			else
				holdingFrameTime = 0;

			if (FlxG.keys.justPressed.SPACE)
				character.playAnim(character.getAnimationName(), true);

			var frames:Int = -1;
			var length:Int = -1;
			if (!character.isAnimateAtlas && character.animation.curAnim != null)
			{
				frames = character.animation.curAnim.curFrame;
				length = character.animation.curAnim.numFrames;
			}
			else if (character.isAnimateAtlas && character.atlas.anim != null)
			{
				frames = character.atlas.anim.curFrame;
				length = character.atlas.anim.length;
			}

			if (length >= 0)
			{
				if (FlxG.keys.justPressed.A || FlxG.keys.justPressed.D || holdingFrameTime > 0.5)
				{
					var isLeft = false;
					if ((holdingFrameTime > 0.5 && FlxG.keys.pressed.A) || FlxG.keys.justPressed.A)
						isLeft = true;
					character.animPaused = true;

					if (holdingFrameTime <= 0.5 || holdingFrameElapsed > 0.1)
					{
						frames = FlxMath.wrap(frames + Std.int(isLeft ? -shiftMult : shiftMult), 0, length - 1);
						if (!character.isAnimateAtlas)
							character.animation.curAnim.curFrame = frames;
						else
							character.atlas.anim.curFrame = frames;
						holdingFrameElapsed -= 0.1;
					}
				}

				txt = 'Frames: ( $frames / ${length - 1} )';
				// if(character.animation.curAnim.paused) txt += ' - PAUSED';
				clr = FlxColor.WHITE;
			}
		}
		if (txt != frameAdvanceText.text)
			frameAdvanceText.text = txt;
		frameAdvanceText.color = clr;

		// OTHER CONTROLS
		if (justPressed_F12)
			silhouettes.visible = !silhouettes.visible;

		if (justPressed_F1 || (helpBg.visible && FlxG.keys.justPressed.ESCAPE))
		{
			#if TOUCH_CONTROLS_ALLOWED
			if (controls.mobileC)
			{
				touchPad.forEachAlive(function(button:TouchButton)
				{
					if (button.tag != 'F')
						button.visible = !button.visible;
				});
			}
			#end

			helpBg.visible = !helpBg.visible;
			helpTexts.visible = helpBg.visible;
		}
		else if (justPressed_ESC)
		{
			if (!_goToPlayState)
			{
				if (!unsavedProgress)
				{
					MusicBeatState.switchState(new states.editors.MasterEditorMenu());
					FlxG.sound.playMusic(Paths.music('freakyMenu'));
				}
				else
					openSubState(new ExitConfirmationPrompt());
			}
			else
			{
				FlxG.mouse.visible = false;
				MusicBeatState.switchState(new PlayState());
			}
			return;
		}
	}

	final assetFolder = 'week1'; // load from assets/week1/

	inline function loadBG()
	{
		var lastLoaded = Paths.currentLevel;
		Paths.currentLevel = assetFolder;

		/////////////
		// bg data //
		/////////////
		#if !js
		#if BASE_GAME_FILES
		var bg:BGSprite = new BGSprite('stageback', -600, -200, 0.9, 0.9);
			add(bg);

			var stageFront:BGSprite = new BGSprite('stagefront', -650, 600, 0.9, 0.9);
			stageFront.setGraphicSize(Std.int(stageFront.width * 1.1));
			stageFront.updateHitbox();
			add(stageFront);
		#else
		if (Paths.fileExists(assetFolder, BINARY))
		{
			var bg:BGSprite = new BGSprite('stageback', -600, -200, 0.9, 0.9);
			add(bg);

			var stageFront:BGSprite = new BGSprite('stagefront', -650, 600, 0.9, 0.9);
			stageFront.setGraphicSize(Std.int(stageFront.width * 1.1));
			stageFront.updateHitbox();
			add(stageFront);
		}
		else
			camEditor.bgColor = 0xFF3e3040;
		#end
		#else
		camEditor.bgColor = 0xFF3e3040;
		#end

		dadPosition.set(100, 100);
		bfPosition.set(770, 100);
		/////////////

		Paths.currentLevel = lastLoaded;
	}

	inline function updatePointerPos(?snap:Bool = true)
	{
		if (character == null || cameraFollowPointer == null)
			return;

		var offX:Float = 0;
		var offY:Float = 0;
		if (!character.isPlayer)
		{
			offX = character.getMidpoint().x + 150 + character.cameraPosition[0];
			offY = character.getMidpoint().y - 100 + character.cameraPosition[1];
		}
		else
		{
			offX = character.getMidpoint().x - 100 - character.cameraPosition[0];
			offY = character.getMidpoint().y - 100 + character.cameraPosition[1];
		}
		cameraFollowPointer.setPosition(offX, offY);

		if (snap)
		{
			FlxG.camera.scroll.x = cameraFollowPointer.getMidpoint().x - FlxG.width / 2;
			FlxG.camera.scroll.y = cameraFollowPointer.getMidpoint().y - FlxG.height / 2;
		}
	}

	inline function updateHealthBar()
	{
		healthColorStepperR.value = character.healthColorArray[0];
		healthColorStepperG.value = character.healthColorArray[1];
		healthColorStepperB.value = character.healthColorArray[2];
		healthBar.leftBar.color = healthBar.rightBar.color = FlxColor.fromRGB(character.healthColorArray[0], character.healthColorArray[1],
			character.healthColorArray[2]);
		healthIcon.changeIcon(character.healthIcon, false);
		updatePresence();
	}

	inline function updatePresence()
	{
		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("Character Editor", "Character: " + _char, healthIcon.getCharacter());
		#end
	}

	inline function reloadAnimList()
	{
		anims = character.animationsArray;
		if (anims.length > 0)
			character.playAnim(anims[0].anim, true);
		curAnim = 0;

		updateText();
		if (animationDropDown != null)
			reloadAnimationDropDown();
	}

	inline function updateText()
	{
		animsTxt.removeFormat(selectedFormat);

		var intendText:String = '';
		for (num => anim in anims)
		{
			if (num > 0)
				intendText += '\n';

			if (num == curAnim)
			{
				var n:Int = intendText.length;
				intendText += anim.anim + ": " + anim.offsets;
				animsTxt.addFormat(selectedFormat, n, intendText.length);
			}
			else
				intendText += anim.anim + ": " + anim.offsets;
		}
		animsTxt.text = intendText;
	}

	inline function updateCharacterPositions()
	{
		if ((character != null && !character.isPlayer) || (character == null && predictCharacterIsNotPlayer(_char)))
			character.setPosition(dadPosition.x, dadPosition.y);
		else
			character.setPosition(bfPosition.x, bfPosition.y);

		character.x += character.positionArray[0];
		character.y += character.positionArray[1];
		updatePointerPos(false);
	}

	inline function predictCharacterIsNotPlayer(name:String)
	{
		return (name != 'bf' && !name.startsWith('bf-') && !name.endsWith('-player') && !name.endsWith('-playable') && !name.endsWith('-dead'))
			|| name.endsWith('-opponent')
			|| name.startsWith('gf-')
			|| name.endsWith('-gf')
			|| name == 'gf';
	}

	/** 3D characters don't have an image **/
	function isModel():Bool
	{
		#if cpp
		return Std.isOfType(character, Character3D) && cast(character, Character3D).modelData != null;
		#else
		return false;
		#end
	}

	function addAnimation(anim:String, name:String, fps:Float, loop:Bool, indices:Array<Int>)
	{
		if (isModel())
			character.addCharacterAnimation(anim, name, fps, loop, indices);
		else if (!character.isAnimateAtlas)
		{
			if (indices != null && indices.length > 0)
				character.animation.addByIndices(anim, name, indices, "", fps, loop);
			else
				character.animation.addByPrefix(anim, name, fps, loop);
		}
		else
		{
			if (indices != null && indices.length > 0)
				character.atlas.anim.addBySymbolIndices(anim, name, indices, fps, loop);
			else
				character.atlas.anim.addBySymbol(anim, name, fps, loop);
		}

		if (!character.hasAnimation(anim))
			character.addOffset(anim, 0, 0);
	}

	inline function newAnim(anim:String, name:String):AnimArray
	{
		return {
			offsets: [0, 0],
			loop: false,
			fps: 24,
			anim: anim,
			indices: [],
			name: name
		};
	}

	var characterList:Array<String> = [];

	function reloadCharacterDropDown()
	{
		characterList = Mods.mergeAllTextsNamed('data/characterList.txt');
		var foldersToCheck:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), 'characters/');
		for (folder in foldersToCheck)
			for (file in NativeFileSystem.readDirectory(folder))
				if (file.toLowerCase().endsWith('.json'))
				{
					var charToCheck:String = file.substr(0, file.length - 5);
					if (!characterList.contains(charToCheck))
						characterList.push(charToCheck);
				}

		if (characterList.length < 1)
			characterList.push('');
		charDropDown.list = characterList;
		charDropDown.selectedLabel = _char;
	}

	function reloadAnimationDropDown()
	{
		var animList:Array<String> = [];
		for (anim in anims)
			animList.push(anim.anim);
		if (animList.length < 1)
			animList.push('NO ANIMATIONS'); // Prevents crash

		animationDropDown.list = animList;
	}

	// save
	var _file:FileReference;

	function onSaveComplete(_):Void
	{
		if (_file == null)
			return;
		_file.removeEventListener(Event.COMPLETE, onSaveComplete);
		_file.removeEventListener(Event.CANCEL, onSaveCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		_file = null;
		FlxG.log.notice("Successfully saved file.");
	}

	/**
	 * Called when the save file dialog is cancelled.
	 */
	function onSaveCancel(_):Void
	{
		if (_file == null)
			return;
		_file.removeEventListener(Event.COMPLETE, onSaveComplete);
		_file.removeEventListener(Event.CANCEL, onSaveCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		_file = null;
	}

	/**
	 * Called if there is an error while saving the gameplay recording.
	 */
	function onSaveError(_):Void
	{
		if (_file == null)
			return;
		_file.removeEventListener(Event.COMPLETE, onSaveComplete);
		_file.removeEventListener(Event.CANCEL, onSaveCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		_file = null;
		FlxG.log.error("Problem saving file");
	}

	function saveCharacter()
	{
		if (_file != null)
			return;

		var json:Dynamic = {
			"animations": character.animationsArray,
			"image": character.imageFile,
			"scale": character.jsonScale,
			"sing_duration": character.singDuration,
			"healthicon": character.healthIcon,

			"position": character.positionArray,
			"camera_position": character.cameraPosition,

			"flip_x": character.originalFlipX,
			"no_antialiasing": character.noAntialiasing,
			"healthbar_colors": character.healthColorArray,
			"vocals_file": character.vocalsFile,
			"_editor_isPlayer": character.isPlayer
		};

		#if cpp
		if (isModel())
		{
			Reflect.deleteField(json, 'image');
			var modelData = cast(character, Character3D).modelData;
			modelData.file = character.imageFile;
			json.model3D = modelData;
		}
		#end

		for (field in Reflect.fields(character.healthBarData))
			Reflect.setField(json, field, Reflect.field(character.healthBarData, field));

		// Only saved when used, so other characters keep following the player's settings
		if (character.noteColors != null)
			json.noteColors = character.noteColors;
		if (character.altNoteColors != null)
		{
			json.altNoteColors = character.altNoteColors;
			json.hasAltColors = character.hasAltColors;
		}
		if (character.disableNoteRGB)
			json.disableNoteRGB = true;
		if (character.noteSkin.length > 0)
		{
			json.noteSkin = character.noteSkin;
			json.useNoteSkin = true;
		}
		if (character.strumSkin.length > 0)
		{
			json.strumSkin = character.strumSkin;
			json.useStrumSkin = true;
		}
		if (character.splashSkin.length > 0)
		{
			json.splashSkin = character.splashSkin;
			json.useSplashSkin = true;
		}

		var data:String = PsychJsonPrinter.print(json, [
			'offsets', 'position', 'healthbar_colors', 'camera_position', 'indices',
			'left', 'down', 'up', 'right'
		]);

		if (data.length > 0)
		{
			#if mobile
			unsavedProgress = false;
			StorageUtil.saveContent('$_char.json', data);
			#else
			_file = new FileReference();
			_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
			_file.addEventListener(Event.CANCEL, onSaveCancel);
			_file.addEventListener(IOErrorEvent.IO_ERROR, onSaveError);
			_file.save(data, '$_char.json');
			#end
		}
	}
}
