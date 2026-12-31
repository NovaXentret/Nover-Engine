package states.editors.boxes;

import backend.StageData;
import states.editors.content.PreloadListSubState;
import backend.StageData.LoadFilters;

@:allow(states.editors.StageEditorState)
class StageEditorMainBox extends PsychUIBox {
    private final host:StageEditorState;

    public function new(host:StageEditorState) {
        this.host = host;
        super(FlxG.width - 225, 10, 200, 480, ['Meta', 'Data', 'Object', '3D']);
        addDataTab();
		addObjectTab();
		addMetaTab();
		add3DTab();
    }


	var directoryDropDown:PsychUIDropDownMenu;
	var uiInputText:PsychUIInputText;
	var hideGirlfriendCheckbox:PsychUICheckBox;
	var zoomStepper:PsychUINumericStepper;
	var cameraSpeedStepper:PsychUINumericStepper;
	var windStepperX:PsychUINumericStepper;
	var windStepperY:PsychUINumericStepper;
	var windFlutterStepper:PsychUINumericStepper;
	var camDadStepperX:PsychUINumericStepper;
	var camDadStepperY:PsychUINumericStepper;
	var camGfStepperX:PsychUINumericStepper;
	var camGfStepperY:PsychUINumericStepper;
	var camBfStepperX:PsychUINumericStepper;
	var camBfStepperY:PsychUINumericStepper;

	function addDataTab()
	{
		var tab_group = getTab('Data').menu;

		var objX = 10;
		var objY = 20;
		tab_group.add(new FlxText(objX, objY - 18, 150, 'Compiled Assets:'));

		var folderList:Array<String> = [''];

		for (folder in NativeFileSystem.readDirectory('assets/'))
			if (NativeFileSystem.isDirectory('assets/$folder') && folder != 'shared' && !Mods.ignoreModFolders.contains(folder))
				folderList.push(folder);

		var saveButton:PsychUIButton = new PsychUIButton(width - 90, height - 50, 'Save', function()
		{
			host.saveData();
		});
		tab_group.add(saveButton);

		directoryDropDown = new PsychUIDropDownMenu(objX, objY, folderList, function(sel:Int, selected:String)
		{
			host.stageJson.directory = selected;
			host.saveObjectsToJson();
			FlxTransitionableState.skipNextTransIn = FlxTransitionableState.skipNextTransOut = true;
			MusicBeatState.switchState(new StageEditorState(host.lastLoadedStage, host.stageJson));
		});
		directoryDropDown.selectedLabel = host.stageJson.directory;

		objY += 50;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'UI Style:'));
		uiInputText = new PsychUIInputText(objX, objY, 100, host.stageJson.stageUI != null ? host.stageJson.stageUI : '', 8);
		uiInputText.onChange = function(old:String, cur:String) host.stageJson.stageUI = uiInputText.text;

		objY += 30;
		hideGirlfriendCheckbox = new PsychUICheckBox(objX, objY, 'Hide Girlfriend?', 100);
		hideGirlfriendCheckbox.onClick = function()
		{
			host.stageJson.hide_girlfriend = hideGirlfriendCheckbox.checked;
			host.gf.visible = !hideGirlfriendCheckbox.checked;
			if (host.focusRadioGroup.checked > -1)
			{
				var point = host.focusOnTarget(host.focusRadioGroup.labels[host.focusRadioGroup.checked]);
				host.camFollow.setPosition(point.x, point.y);
			}
		};
		hideGirlfriendCheckbox.checked = !host.gf.visible;

		objY += 50;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Camera Offsets:'));

		objY += 20;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Opponent:'));

		var cx:Float = 0;
		var cy:Float = 0;
		if (host.stageJson.camera_opponent != null && host.stageJson.camera_opponent.length > 1)
		{
			cx = host.stageJson.camera_opponent[0];
			cy = host.stageJson.camera_opponent[1];
		}
		camDadStepperX = new PsychUINumericStepper(objX, objY, 50, cx, -10000, 10000, 0);
		camDadStepperY = new PsychUINumericStepper(objX + 80, objY, 50, cy, -10000, 10000, 0);
		camDadStepperX.onValueChange = camDadStepperY.onValueChange = function()
		{
			if (host.stageJson.camera_opponent == null)
				host.stageJson.camera_opponent = [0, 0];
			host.stageJson.camera_opponent[0] = camDadStepperX.value;
			host.stageJson.camera_opponent[1] = camDadStepperY.value;
			host._updateCamera();
		};

		objY += 40;
		var cx:Float = 0;
		var cy:Float = 0;
		if (host.stageJson.camera_girlfriend != null && host.stageJson.camera_girlfriend.length > 1)
		{
			cx = host.stageJson.camera_girlfriend[0];
			cy = host.stageJson.camera_girlfriend[1];
		}
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Girlfriend:'));
		camGfStepperX = new PsychUINumericStepper(objX, objY, 50, cx, -10000, 10000, 0);
		camGfStepperY = new PsychUINumericStepper(objX + 80, objY, 50, cy, -10000, 10000, 0);
		camGfStepperX.onValueChange = camGfStepperY.onValueChange = function()
		{
			if (host.stageJson.camera_girlfriend == null)
				host.stageJson.camera_girlfriend = [0, 0];
			host.stageJson.camera_girlfriend[0] = camGfStepperX.value;
			host.stageJson.camera_girlfriend[1] = camGfStepperY.value;
			host._updateCamera();
		};

		objY += 40;
		var cx:Float = 0;
		var cy:Float = 0;
		if (host.stageJson.camera_boyfriend != null && host.stageJson.camera_boyfriend.length > 1)
		{
			cx = host.stageJson.camera_boyfriend[0];
			cy = host.stageJson.camera_boyfriend[1];
		}
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Boyfriend:'));
		camBfStepperX = new PsychUINumericStepper(objX, objY, 50, cx, -10000, 10000, 0);
		camBfStepperY = new PsychUINumericStepper(objX + 80, objY, 50, cy, -10000, 10000, 0);
		camBfStepperX.onValueChange = camBfStepperY.onValueChange = function()
		{
			if (host.stageJson.camera_boyfriend == null)
				host.stageJson.camera_boyfriend = [0, 0];
			host.stageJson.camera_boyfriend[0] = camBfStepperX.value;
			host.stageJson.camera_boyfriend[1] = camBfStepperY.value;
			host._updateCamera();
		};

		objY += 50;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Camera Data:'));
		objY += 20;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Zoom:'));
		zoomStepper = new PsychUINumericStepper(objX, objY, 0.05, host.stageJson.defaultZoom, host.minZoom, host.maxZoom, 2);
		zoomStepper.onValueChange = function()
		{
			host.stageJson.defaultZoom = zoomStepper.value;
			FlxG.camera.zoom = host.stageJson.defaultZoom;
		};

		tab_group.add(new FlxText(objX + 80, objY - 18, 100, 'Speed:'));
		cameraSpeedStepper = new PsychUINumericStepper(objX + 80, objY, 0.1, host.stageJson.camera_speed != null ? host.stageJson.camera_speed : 1, 0, 10, 2);
		cameraSpeedStepper.onValueChange = function()
		{
			host.stageJson.camera_speed = cameraSpeedStepper.value;
			FlxG.camera.followLerp = 0.04 * host.stageJson.camera_speed;
		};
		FlxG.camera.followLerp = 0.04 * cameraSpeedStepper.value;

		objY += 50;
		tab_group.add(new FlxText(objX, objY - 18, 190, 'Wind (only for 3D characters):'));
		objY += 20;
		tab_group.add(new FlxText(objX, objY - 18, 80, 'Right:'));
		tab_group.add(new FlxText(objX + 95, objY - 18, 80, 'Up:'));
		windStepperX = new PsychUINumericStepper(objX, objY, 0.1, 0, -10, 10, 2);
		windStepperY = new PsychUINumericStepper(objX + 95, objY, 0.1, 0, -10, 10, 2);
		objY += 40;
		tab_group.add(new FlxText(objX, objY - 18, 80, 'Flutter:'));
		windFlutterStepper = new PsychUINumericStepper(objX, objY, 0.1, 1, 0, 5, 2);
		windStepperX.onValueChange = windStepperY.onValueChange = windFlutterStepper.onValueChange = function()
		{
			if (windStepperX.value == 0 && windStepperY.value == 0) Reflect.deleteField(host.stageJson, 'wind');
			else host.stageJson.wind = {x: windStepperX.value, y: windStepperY.value, flutter: windFlutterStepper.value};
			backend.model3d.Wind.load(host.stageJson.wind);
			host.unsavedProgress = true;
		};
		updateWindUI();
		tab_group.add(windStepperX);
		tab_group.add(windStepperY);
		tab_group.add(windFlutterStepper);

		tab_group.add(hideGirlfriendCheckbox);
		tab_group.add(camDadStepperX);
		tab_group.add(camDadStepperY);
		tab_group.add(camGfStepperX);
		tab_group.add(camGfStepperY);
		tab_group.add(camBfStepperX);
		tab_group.add(camBfStepperY);
		tab_group.add(zoomStepper);
		tab_group.add(cameraSpeedStepper);

		tab_group.add(uiInputText);
		tab_group.add(directoryDropDown);
	}



	var colorInputText:PsychUIInputText;
	var nameInputText:PsychUIInputText;
	var imgTxt:FlxText;

	var scaleStepperX:PsychUINumericStepper;
	var scaleStepperY:PsychUINumericStepper;
	var scrollStepperX:PsychUINumericStepper;
	var scrollStepperY:PsychUINumericStepper;
	var angleStepper:PsychUINumericStepper;
	var alphaStepper:PsychUINumericStepper;

	var antialiasingCheckbox:PsychUICheckBox;
	var flipXCheckBox:PsychUICheckBox;
	var flipYCheckBox:PsychUICheckBox;
	var lowQualityCheckbox:PsychUICheckBox;
	var highQualityCheckbox:PsychUICheckBox;

	function getSelected(blockReserved:Bool = true)
	{
		var selected:Int = host.spriteListRadioGroup.checked;
		if (selected >= 0)
		{
			var spr = host.stageSprites[host.spriteListRadioGroup.labels.length - selected - 1];
			if (spr != null && (!blockReserved || !StageData.reservedNames.contains(spr.type)))
				return spr;
		}
		return null;
	}

	function addObjectTab()
	{
		var tab_group = getTab('Object').menu;

		var objX = 10;
		var objY = 30;
		tab_group.add(new FlxText(objX, objY - 18, 150, 'Name (for Lua/HScript):'));
		nameInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		nameInputText.customFilterPattern = ~/[^a-zA-Z0-9_\-]*/g;
		nameInputText.onChange = function(old:String, cur:String)
		{
			// change name
			var selected = getSelected();
			if (selected != null)
			{
				var changedName:String = nameInputText.text;
				if (changedName.length < 1)
				{
					host.showOutput('Sprite name cannot be empty!', true);
					return;
				}

				if (StageData.reservedNames.contains(changedName))
				{
					host.showOutput('To avoid conflicts, this name cannot be used!', true);
					return;
				}

				for (basic in host.stageSprites)
				{
					if (selected != basic && basic.name == changedName)
					{
						host.showOutput('Name "$changedName" is already in use!', true);
						return;
					}
				}

				selected.name = changedName;
				host.spriteListRadioGroup.checkedRadio.label = selected.name;
				host.outputTime = 0;
				host.outputTxt.alpha = 0;
			}
		};
		tab_group.add(nameInputText);

		objY += 35;
		imgTxt = new FlxText(objX, objY - 15, 200, 'Image: ', 8);
		var imgButton:PsychUIButton = new PsychUIButton(objX, objY, 'Change Image', function()
		{
			trace('attempt to load image');
			host.loadImage();
		});
		tab_group.add(imgButton);
		tab_group.add(imgTxt);

		var animationsButton:PsychUIButton = new PsychUIButton(objX + 90, objY, 'Animations', function()
		{
			var selected = getSelected();
			if (selected == null)
				return;

			if (selected.type != 'animatedSprite')
			{
				host.showOutput('Only Animated Sprites can hold Animation data.', true);
				return;
			}

			host.destroySubStates = false;
			host.persistentDraw = false;
			host.animationEditor.target = selected;
			host.unsavedProgress = true;
			host.openSubState(host.animationEditor);
		});
		tab_group.add(animationsButton);

		objY += 45;
		tab_group.add(new FlxText(objX, objY - 18, 80, 'Color:'));
		colorInputText = new PsychUIInputText(objX, objY, 80, 'FFFFFF', 8);
		colorInputText.filterMode = ONLY_ALPHANUMERIC;
		colorInputText.onChange = function(old:String, cur:String)
		{
			// change color
			var selected = getSelected();
			if (selected != null)
				selected.color = colorInputText.text;
		};
		tab_group.add(colorInputText);

		function updateScale()
		{
			// scale
			var selected = getSelected();
			if (selected != null)
				selected.setScale(scaleStepperX.value, scaleStepperY.value);
		}

		objY += 45;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Scale (X/Y):'));
		scaleStepperX = new PsychUINumericStepper(objX, objY, 0.05, 1, 0.05, 10, 2);
		scaleStepperY = new PsychUINumericStepper(objX + 70, objY, 0.05, 1, 0.05, 10, 2);
		scaleStepperX.onValueChange = scaleStepperY.onValueChange = updateScale;
		tab_group.add(scaleStepperX);
		tab_group.add(scaleStepperY);

		function updateScroll()
		{
			// scroll factor
			var selected = getSelected();
			if (selected != null)
				selected.setScrollFactor(scrollStepperX.value, scrollStepperY.value);
		}

		objY += 40;
		tab_group.add(new FlxText(objX, objY - 18, 150, 'Scroll Factor (X/Y):'));
		scrollStepperX = new PsychUINumericStepper(objX, objY, 0.05, 1, 0, 10, 2);
		scrollStepperY = new PsychUINumericStepper(objX + 70, objY, 0.05, 1, 0, 10, 2);
		scrollStepperX.onValueChange = scrollStepperY.onValueChange = updateScroll;
		tab_group.add(scrollStepperX);
		tab_group.add(scrollStepperY);

		objY += 40;
		tab_group.add(new FlxText(objX, objY - 18, 80, 'Opacity:'));
		alphaStepper = new PsychUINumericStepper(objX, objY, 0.1, 1, 0, 1, 2, true);
		alphaStepper.onValueChange = function()
		{
			// alpha/opacity
			var selected = getSelected();
			if (selected != null)
				selected.alpha = alphaStepper.value;
		};
		tab_group.add(alphaStepper);

		antialiasingCheckbox = new PsychUICheckBox(objX + 90, objY, 'Anti-Aliasing', 80);
		antialiasingCheckbox.onClick = function()
		{
			// antialiasing
			var selected = getSelected();
			if (selected != null)
			{
				if (selected.type != 'square')
					selected.antialiasing = antialiasingCheckbox.checked;
				else
				{
					antialiasingCheckbox.checked = false;
					selected.antialiasing = false;
				}
			}
		};
		tab_group.add(antialiasingCheckbox);

		objY += 40;
		tab_group.add(new FlxText(objX, objY - 18, 80, 'Angle:'));
		angleStepper = new PsychUINumericStepper(objX, objY, 10, 0, 0, 360, 0);
		angleStepper.onValueChange = function()
		{
			// alpha/opacity
			var selected = getSelected();
			if (selected != null)
				selected.angle = angleStepper.value;
		};
		tab_group.add(angleStepper);

		function updateFlip()
		{
			// flip X and flip Y
			var selected = getSelected();
			if (selected != null)
			{
				if (selected.type != 'square')
				{
					selected.flipX = flipXCheckBox.checked;
					selected.flipY = flipYCheckBox.checked;
				}
				else
				{
					flipXCheckBox.checked = flipYCheckBox.checked = false;
					selected.flipX = selected.flipY = false;
				}
			}
		}

		objY += 25;
		flipXCheckBox = new PsychUICheckBox(objX, objY, 'Flip X', 60);
		flipXCheckBox.onClick = updateFlip;
		flipYCheckBox = new PsychUICheckBox(objX + 90, objY, 'Flip Y', 60);
		flipYCheckBox.onClick = updateFlip;
		tab_group.add(flipXCheckBox);
		tab_group.add(flipYCheckBox);

		objY += 45;
		function recalcFilter()
		{
			// low and/or high quality
			var selected = getSelected();
			if (selected != null)
			{
				var filt = 0;
				if (lowQualityCheckbox.checked)
					filt |= LOW_QUALITY;
				if (highQualityCheckbox.checked)
					filt |= HIGH_QUALITY;
				selected.filters = filt;
			}
		};
		tab_group.add(new FlxText(objX + 60, objY - 18, 100, 'Visible in:'));
		lowQualityCheckbox = new PsychUICheckBox(objX, objY, 'Low Quality', 70);
		highQualityCheckbox = new PsychUICheckBox(objX + 90, objY, 'High Quality', 70);
		lowQualityCheckbox.onClick = recalcFilter;
		highQualityCheckbox.onClick = recalcFilter;
		tab_group.add(lowQualityCheckbox);
		tab_group.add(highQualityCheckbox);
	}

	var oppDropdown:PsychUIDropDownMenu;
	var gfDropdown:PsychUIDropDownMenu;
	var plDropdown:PsychUIDropDownMenu;

	function addMetaTab()
	{
		var tab_group = getTab('Meta').menu;

		var characterList = Mods.mergeAllTextsNamed('data/characterList.txt');
		var foldersToCheck:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), 'characters/');
		for (folder in foldersToCheck)
			for (file in NativeFileSystem.readDirectory(folder))
				if(file.toLowerCase().endsWith('.json'))
				{
					var charToCheck:String = file.substr(0, file.length - 5);
					if (!characterList.contains(charToCheck))
						characterList.push(charToCheck);
				}

		if (characterList.length < 1)
			characterList.push(''); // Prevents crash

		var objX = 10;
		var objY = 20;

		var openPreloadButton:PsychUIButton = new PsychUIButton(objX, objY, 'Preload List', function()
		{
			var lockedList:Array<String> = [];
			var currentMap:Map<String, LoadFilters> = [];
			for (spr in host.stageSprites)
			{
				if (spr == null || StageData.reservedNames.contains(spr.type))
					continue;

				switch (spr.type)
				{
					case 'sprite', 'animatedSprite':
						if (spr.image != null && spr.image.length > 0 && !lockedList.contains(spr.image))
							lockedList.push(spr.image);
				}
			}

            var stageJson = host.stageJson;
			if (stageJson.preload != null)
			{
				for (field in Reflect.fields(stageJson.preload))
				{
					if (!currentMap.exists(field) && !lockedList.contains(field))
						currentMap.set(field, Reflect.field(stageJson.preload, field));
				}
			}

			host.destroySubStates = true;
			host.openSubState(new PreloadListSubState(function(newSave:Map<String, LoadFilters>)
			{
				var len:Int = 0;
				for (name in newSave.keys())
					len++;

				stageJson.preload = {};
				for (key => value in newSave)
				{
					Reflect.setField(stageJson.preload, key, value);
				}
				host.unsavedProgress = true;
				host.showOutput('Saved new Preload List with $len files/folders!');
			}, lockedList, currentMap));
		});

		function setMetaData(data:String, char:String)
		{
			if (host.stageJson._editorMeta == null)
				host.stageJson._editorMeta = {dad: 'dad', gf: 'gf', boyfriend: 'bf'};
			Reflect.setField(host.stageJson._editorMeta, data, char);
		}

		objY += 60;
		oppDropdown = new PsychUIDropDownMenu(objX, objY, characterList, function(sel:Int, selected:String)
		{
			if (selected == null || selected.length < 1)
				return;
			host.dad.changeCharacter(selected);
			setMetaData('dad', selected);
			host.repositionDad();
		});
		oppDropdown.selectedLabel = host.dad.curCharacter;

		objY += 60;
		gfDropdown = new PsychUIDropDownMenu(objX, objY, characterList, function(sel:Int, selected:String)
		{
			if (selected == null || selected.length < 1)
				return;
			host.gf.changeCharacter(selected);
			setMetaData('gf', selected);
			host.repositionGirlfriend();
		});
		gfDropdown.selectedLabel = host.gf.curCharacter;

		objY += 60;
		plDropdown = new PsychUIDropDownMenu(objX, objY, characterList, function(sel:Int, selected:String)
		{
			if (selected == null || selected.length < 1)
				return;
			host.boyfriend.changeCharacter(selected);
			setMetaData('boyfriend', selected);
			host.repositionBoyfriend();
		});
		plDropdown.selectedLabel = host.boyfriend.curCharacter;

		tab_group.add(openPreloadButton);
		tab_group.add(new FlxText(plDropdown.x, plDropdown.y - 18, 100, 'Player:'));
		tab_group.add(plDropdown);
		tab_group.add(new FlxText(gfDropdown.x, gfDropdown.y - 18, 100, 'Girlfriend:'));
		tab_group.add(gfDropdown);
		tab_group.add(new FlxText(oppDropdown.x, oppDropdown.y - 18, 100, 'Opponent:'));
		tab_group.add(oppDropdown);
	}

	var stage3DCheckbox:PsychUICheckBox;
	var turn2DCheckbox:PsychUICheckBox;
	var stage3DInput:PsychUIInputText;
	/** Field of the JSON, its name, step, default, minimum and maximum **/
	static final STAGE_3D_OPTIONS:Array<Array<Dynamic>> = [
		['scale', 'Pixels per Meter:', 1, 75, 1, 2000],
		['distance', 'Camera Distance:', 1, 20, 2, 500],
		['x', 'Center X:', 10, 680, -10000, 10000],
		['y', 'Floor Y:', 10, 850, -10000, 10000],
		['floor', 'Floor Height:', 0.1, 0, -500, 500],
		['camera_height', 'Camera Height:', 0.5, 3, -100, 100],
		['depth', 'Depth:', 0.5, 0, -500, 500],
		['gf_depth', 'GF Depth:', 0.5, 0, -500, 500],
		['ambient', 'Ambient Light:', 0.05, 0.62, 0, 5],
		['light', 'Light:', 0.05, 0.55, 0, 5],
		['brightness', 'Brightness:', 0.05, 1, 0, 5],
		['shadows', 'Shadows:', 0.05, 0.45, 0, 1]
	];
	var stage3DSteppers:Array<PsychUINumericStepper> = [];
	var turnStepperX:PsychUINumericStepper;
	var turnStepperY:PsychUINumericStepper;

	function add3DTab()
	{
		var tab_group = getTab('3D').menu;
		var objX = 10;
		var objY = 10;

		stage3DCheckbox = new PsychUICheckBox(objX, objY, '3D Stage', 150);
		stage3DCheckbox.onClick = function()
		{
			if (stage3DCheckbox.checked) save3DData();
			else
			{
				Reflect.deleteField(host.stageJson, 'model3D');
				host.reloadModelStage();
			}
			host.unsavedProgress = true;
		};

		objY += 42;
		tab_group.add(new FlxText(objX, objY - 16, 180, 'Model ("models" folder, optional):'));
		stage3DInput = new PsychUIInputText(objX, objY, 175, '', 8);
		stage3DInput.onChange = function(old:String, cur:String)
			if (cur.trim() == '' || NativeFileSystem.exists(backend.model3d.ModelActor.findFile(cur))) save3DData();

		objY += 38;
		for (i => option in STAGE_3D_OPTIONS)
		{
			var x:Float = objX + (i % 2) * 95;
			var y:Float = objY + Std.int(i / 2) * 38;
			tab_group.add(new FlxText(x, y - 16, 95, option[1]));
			var stepper:PsychUINumericStepper = new PsychUINumericStepper(x, y, option[2], option[3], option[4], option[5], 2);
			stepper.onValueChange = save3DData;
			stage3DSteppers.push(stepper);
			tab_group.add(stepper);
		}

		objY += 38 * 6 + 14;
		tab_group.add(new FlxText(objX, objY - 16, 190, 'Test the camera (right, up):'));
		turnStepperX = new PsychUINumericStepper(objX, objY, 5, 0, -80, 80, 0);
		turnStepperY = new PsychUINumericStepper(objX + 95, objY, 5, 0, -20, 80, 0);
		turnStepperX.onValueChange = turnStepperY.onValueChange = function() host.turnModelStage(turnStepperX.value, turnStepperY.value);

		turn2DCheckbox = new PsychUICheckBox(objX, objY + 28, '2D characters turn with it', 150);
		turn2DCheckbox.onClick = save3DData;
		tab_group.add(turn2DCheckbox);

		tab_group.add(turnStepperX);
		tab_group.add(turnStepperY);
		tab_group.add(stage3DInput);
		tab_group.add(stage3DCheckbox);
		update3DUI();
	}

	function save3DData()
	{
		if (!stage3DCheckbox.checked) return;

		var data:Dynamic = host.stageJson.model3D != null ? host.stageJson.model3D : {};
		var file:String = stage3DInput.text.trim();
		if (file.length > 0) data.file = file;
		else Reflect.deleteField(data, 'file');
		var position:Array<Float> = [0, 0];
		for (i => option in STAGE_3D_OPTIONS)
		{
			var value:Float = stage3DSteppers[i].value;
			switch (option[0])
			{
				case 'x': position[0] = value;
				case 'y': position[1] = value;
				default: Reflect.setField(data, option[0], value);
			}
		}
		data.position = position;
		if (turn2DCheckbox.checked) Reflect.deleteField(data, 'turn_2d');
		else data.turn_2d = false;
		host.stageJson.model3D = data;
		host.unsavedProgress = true;
		host.reloadModelStage();
		host.turnModelStage(turnStepperX.value, turnStepperY.value);
	}

	function update3DUI()
	{
		var data:Dynamic = host.stageJson.model3D;
		stage3DCheckbox.checked = data != null;
		stage3DInput.text = data != null && data.file != null ? data.file : '';
		for (i => option in STAGE_3D_OPTIONS)
		{
			var value:Null<Float> = null;
			if (data != null)
				value = switch (option[0])
				{
					case 'x': data.position != null ? data.position[0] : null;
					case 'y': data.position != null ? data.position[1] : null;
					default: Reflect.field(data, option[0]);
				}
			stage3DSteppers[i].value = value != null ? value : option[3];
		}
		turn2DCheckbox.checked = data == null || data.turn_2d != false;
		turnStepperX.value = turnStepperY.value = 0;
		host.reloadModelStage();
		host.turnModelStage(0, 0);
	}

	function updateWindUI()
	{
		var wind = host.stageJson.wind;
		windStepperX.value = wind != null && wind.x != null ? wind.x : 0;
		windStepperY.value = wind != null && wind.y != null ? wind.y : 0;
		windFlutterStepper.value = wind != null && wind.flutter != null ? wind.flutter : 1;
		backend.model3d.Wind.load(wind);
	}

    	public function updateStageDataUI()
	{
        var stageJson = host.stageJson;
		updateWindUI();
		update3DUI();
		// input texts
		uiInputText.text = (stageJson.stageUI != null ? stageJson.stageUI : '');
		// checkboxes
		hideGirlfriendCheckbox.checked = (stageJson.hide_girlfriend);
		host.gf.visible = !hideGirlfriendCheckbox.checked;
		// steppers
		zoomStepper.value = FlxG.camera.zoom = stageJson.defaultZoom;

		if (stageJson.camera_speed != null)
			cameraSpeedStepper.value = stageJson.camera_speed;
		else
			cameraSpeedStepper.value = 1;
		FlxG.camera.followLerp = 0.04 * cameraSpeedStepper.value;

		if (stageJson.camera_opponent != null && stageJson.camera_opponent.length > 1)
		{
			camDadStepperX.value = stageJson.camera_opponent[0];
			camDadStepperY.value = stageJson.camera_opponent[1];
		}
		else
			camDadStepperX.value = camDadStepperY.value = 0;

		if (stageJson.camera_girlfriend != null && stageJson.camera_girlfriend.length > 1)
		{
			camGfStepperX.value = stageJson.camera_girlfriend[0];
			camGfStepperY.value = stageJson.camera_girlfriend[1];
		}
		else
			camGfStepperX.value = camGfStepperY.value = 0;

		if (stageJson.camera_boyfriend != null && stageJson.camera_boyfriend.length > 1)
		{
			camBfStepperX.value = stageJson.camera_boyfriend[0];
			camBfStepperY.value = stageJson.camera_boyfriend[1];
		}
		else
			camBfStepperX.value = camBfStepperY.value = 0;

		if (host.focusRadioGroup.checked > -1)
		{
			var point = host.focusOnTarget(host.focusRadioGroup.labels[host.focusRadioGroup.checked]);
			host.camFollow.setPosition(point.x, point.y);
		}
		host.loadJsonAssetDirectory();
	}
    public function updateSelectedUI(){
        var selected = getSelected();
		if (selected == null)
			return;
        		// Texts/Input Texts
		colorInputText.text = selected.color;
		nameInputText.text = selected.name;
		imgTxt.text = 'Image: ' + selected.image;

		// Steppers
		if (selected.type != 'square')
		{
			scaleStepperX.decimals = scaleStepperY.decimals = 2;
			scaleStepperX.max = scaleStepperY.max = 10;
			scaleStepperX.min = scaleStepperY.min = 0.05;
			scaleStepperX.step = scaleStepperY.step = 0.05;
		}
		else
		{
			scaleStepperX.decimals = scaleStepperY.decimals = 0;
			scaleStepperX.max = scaleStepperY.max = 10000;
			scaleStepperX.min = scaleStepperY.min = 50;
			scaleStepperX.step = scaleStepperY.step = 50;
		}
		scaleStepperX.value = selected.scale[0];
		scaleStepperY.value = selected.scale[1];
		scrollStepperX.value = selected.scroll[0];
		scrollStepperY.value = selected.scroll[1];
		angleStepper.value = selected.angle;
		alphaStepper.value = selected.alpha;

		// Checkboxes
		antialiasingCheckbox.visible = (selected.type != 'square');
		flipXCheckBox.visible = (selected.type != 'square');
		flipYCheckBox.visible = (selected.type != 'square');

		antialiasingCheckbox.checked = selected.antialiasing;
		flipXCheckBox.checked = selected.flipX;
		flipYCheckBox.checked = selected.flipY;
		lowQualityCheckbox.checked = (selected.filters & LOW_QUALITY) == LOW_QUALITY;
		highQualityCheckbox.checked = (selected.filters & HIGH_QUALITY) == HIGH_QUALITY;
    }
}