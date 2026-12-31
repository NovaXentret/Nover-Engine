package mikolka.stages.erect;

import mikolka.stages.scripts.PicoCapableStage;
import mikolka.compatibility.VsliceOptions;
import shaders.RainShader;
#if !LEGACY_PSYCH
import objects.Note;
import objects.Character;
import objects.Character3D;
import novasthings.objects.effects.SpookyDance;
#else
using mikolka.compatibility.stages.misc.CharUtills;
#end
class SpookyMansionErect extends BaseStage
{
	var halloweenBG:BGSprite;
	var halloweenBGLight:BGSprite;

	var shader:RainShader;
	var halloweenWindow:BGSprite;

	var stairsDark:BGSprite;
	var stairsLight:BGSprite;

	var boyfriendGhost:Character;
	var gfGhost:Character;
	var dadGhost:Character;

	/** 3D characters don't need a dark version or a ghost, they get dark by themselves **/
	var darkness:Float = 1;
	var dance:SpookyDance;

	public function new() {
		super();
	}
	override function create()
	{
		var bg:FlxSprite = FunkinTools.makeSolidColor(new FlxSprite(-300,-500), 2400, 2000, 0xFF242336);
		add(bg);

		halloweenBG = new BGSprite('erect/bgDark', -560, -220);
		halloweenBGLight = new BGSprite('erect/bgLight', -560, -220);
		halloweenBGLight.alpha = 0;

		stairsDark = new BGSprite('erect/stairsDark', 966, -225);
		stairsLight = new BGSprite('erect/stairsLight', 966, -225);
		stairsLight.alpha = 0;

		halloweenWindow = new BGSprite('erect/bgtrees', 200, 50, 0.8, 0.8, ["bgtrees0"],true);
		halloweenWindow.animation.curAnim.frameRate = 5;

		add(halloweenWindow);
		add(halloweenBG);
		add(halloweenBGLight);

		// PRECACHE SOUNDS
		Paths.sound('thunder_1');
		Paths.sound('thunder_2');
	}

	override function createPost()
	{
		super.createPost();
		if(VsliceOptions.SHADERS){
			shader = new shaders.RainShader();
			shader.scale = FlxG.height / 200 * 2;
			shader.intensity = 0.4;
			shader.spriteMode = true;
			halloweenWindow.shader = shader;
		}


		halloweenWindow.animation.play("bgtrees0");
        if (!VsliceOptions.LOW_QUALITY) makeChars();
		add(stairsDark);
		add(stairsLight);
		dance = new SpookyDance();
		updateDarkness();
	}

	function updateDarkness()
	{
		for (char in [boyfriend, dad, gf])
			if (char != null && Character3D.is3D(char)) cast(char, Character3D).darkness = darkness;
	}

	override function update(elapsed:Float) {
		if(VsliceOptions.SHADERS){
		shader?.updateFrameInfo(halloweenWindow.frame);
		shader?.update(elapsed);
		}
		super.update(elapsed);
		updateDarkness();
	}
	var lightningStrikeBeat:Int = 0;
	var lightningOffset:Int = 8;

	override function beatHit()
	{
		super.beatHit();
		dance.beatHit(curBeat);
		if(VsliceOptions.LOW_QUALITY) return;
		if(curBeat == 4 && songName == "spookeez-erect") lightningStrikeShit(false); 
		if (FlxG.random.bool(10) && curBeat > lightningStrikeBeat + lightningOffset)
		{
			lightningStrikeShit(); 
		}

		danceGhost(boyfriendGhost, boyfriend);
		danceGhost(dadGhost, dad);
		danceGhost(gfGhost, gf);
	}

	function danceGhost(ghost:Character, char:Character)
	{
		if (ghost != null && char != null && curBeat % char.danceEveryNumBeats == 0 && !char.getAnimationName().startsWith('sing') && !char.stunned)
			ghost.dance();
	}
    override function goodNoteHit(note:Note) {
        var anims = [ "singLEFT","singDOWN","singUP","singRIGHT"];
	    boyfriendGhost?.playAnim(anims[note.noteData],true);
		super.goodNoteHit(note);
    }
    override function noteMiss(note:Note) {
        var anims = [ "singLEFT","singDOWN","singUP","singRIGHT"];
	    boyfriendGhost?.playAnim(anims[note.noteData]+"miss",true);
		super.noteMiss(note);
    }
    override function opponentNoteHit(note:Note) {
        var anims = [ "singLEFT","singDOWN","singUP","singRIGHT"];
	    dadGhost?.playAnim(anims[note.noteData],true);
    }
	override function eventCalled(eventName:String, value1:String, value2:String, flValue1:Null<Float>, flValue2:Null<Float>, strumTime:Float) {		
		switch (eventName){
			case "Play Animation":{
				var char:Character = dadGhost;
				switch(value2.toLowerCase().trim()) {
					case 'bf' | 'boyfriend':
						char = boyfriendGhost;
					case 'gf' | 'girlfriend':
						char = gfGhost;
					default:
						if(flValue2 == null) flValue2 = 0;
						switch(Math.round(flValue2)) {
							case 1: char = boyfriend;
							case 2: char = gf;
						}
				}

				if (char != null)
				{
					char.playAnim(value1, true);
					char.specialAnim = true;
				}
			}
		}
	}
	function lightningStrikeShit(playSound:Bool = true):Void
	{
		if(playSound) FlxG.sound.play(Paths.soundRandom('thunder_', 1, 2));
			FlxTimer.wait(0.06, () ->
			{
				halloweenBGLight.alpha = 0;
				stairsLight.alpha = 0;
				darkness = 1;
				for (pair in pairs())
				{
					pair.char.alpha = 1;
					pair.ghost.alpha = 0;
				}
			});
			FlxTimer.wait(0.12, () ->
			{
				if (boyfriend.hasAnimation('scared'))
					boyfriend.playAnim('scared', true);

				if (dad.hasAnimation('scared'))
					dad.playAnim('scared', true);

				if (gf != null && gf.hasAnimation('scared'))
					gf.playAnim('scared', true);
				if (VsliceOptions.FLASHBANG)
				{
					PicoCapableStage.instance?.ABot_plink();
					halloweenBGLight.alpha = 1;
					stairsLight.alpha = 1;
					darkness = 0;
					FlxTween.tween(this, {darkness: 1}, 1.5);

					for (pair in pairs())
					{
						pair.char.alpha = 0;
						pair.ghost.alpha = 1;
						FlxTween.tween(pair.ghost, {alpha: 0}, 1.5);
						FlxTween.tween(pair.char, {alpha: 1}, 1.5);
					}

					FlxTween.tween(halloweenBGLight, {alpha: 0}, 1.5);
					FlxTween.tween(stairsLight, {alpha: 0}, 1.5);
				}
			});

		lightningStrikeBeat = curBeat;
		lightningOffset = FlxG.random.int(8, 24);

		if (VsliceOptions.CAM_ZOOMING)
		{
			FlxG.camera.zoom += 0.015;
			camHUD.zoom += 0.03;

			if (!game.camZooming)
			{ // Just a way for preventing it to be permanently zoomed until Skid & Pump hits a note
				FlxTween.tween(FlxG.camera, {zoom: defaultCamZoom}, 0.5);
				FlxTween.tween(camHUD, {zoom: 1}, 0.5);
			}
		}
	}

	/** The characters that have a ghost, with it **/
	function pairs():Array<{char:Character, ghost:Character}>
		return [
			for (pair in [{char: boyfriend, ghost: boyfriendGhost}, {char: gf, ghost: gfGhost}, {char: dad, ghost: dadGhost}])
				if (pair.char != null && pair.ghost != null) pair
		];

	function makeChars()
	{
		var bfName = boyfriend.curCharacter.split("-")[0];
		if(bfName == "pico") bfName = "pico-playable";

		if (gf != null) gfGhost = makeGhost(gf, gf.curCharacter.split("-")[0], false);
		boyfriendGhost = makeGhost(boyfriend, bfName, true);
		dadGhost = makeGhost(dad, dad.curCharacter.split("-")[0], true);
		if (dadGhost != null) dadGhost.flipX = false;
	}

	function makeGhost(char:Character, name:String, isPlayer:Bool):Character
	{
		if (Character3D.is3D(char)) return null;

		var ghost:Character = new Character(char.x, char.y, name, isPlayer);
		game.add(ghost);
		ghost.dance();
		ghost.alpha = 0;
		return ghost;
	}
}
