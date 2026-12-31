package flxanimate;

import flixel.util.FlxDestroyUtil;
import flixel.system.FlxAssets.FlxGraphicAsset;
import flxanimate.frames.FlxAnimateFrames;
import flxanimate.data.AnimationData;
import flxanimate.FlxAnimate as OriginalFlxAnimate;

class PsychFlxAnimate extends OriginalFlxAnimate
{
	public function loadAtlasEx(img:FlxGraphicAsset, pathOrStr:String = null, myJson:Dynamic = null)
	{
		var animJson:AnimAtlas = null;
		if(myJson is String)
		{
			var trimmed:String = pathOrStr.trim();
			trimmed = trimmed.substr(trimmed.length - 5).toLowerCase();

			if(trimmed == '.json') myJson = File.getContent(myJson); //is a path
			animJson = cast haxe.Json.parse(_removeBOM(myJson));
		}
		else animJson = cast myJson;

		var isXml:Null<Bool> = null;
		var myData:Dynamic = pathOrStr;

		var trimmed:String = pathOrStr.trim();
		trimmed = trimmed.substr(trimmed.length - 5).toLowerCase();

		if(trimmed == '.json') //Path is json
		{
			myData = File.getContent(pathOrStr);
			isXml = false;
		}
		else if (trimmed.substr(1) == '.xml') //Path is xml
		{
			myData = File.getContent(pathOrStr);
			isXml = true;
		}
		myData = _removeBOM(myData);

		// Automatic if everything else fails
		switch(isXml)
		{
			case true:
				myData = Xml.parse(myData);
			case false:
				myData = haxe.Json.parse(myData);
			case null:
				try
				{
					myData = haxe.Json.parse(myData);
					isXml = false;
					//trace('JSON parsed successfully!');
				}
				catch(e)
				{
					myData = Xml.parse(myData);
					isXml = true;
					//trace('XML parsed successfully!');
				}
		}

		anim._loadAtlas(animJson);
		if(!isXml) frames = FlxAnimateFrames.fromSpriteMap(cast myData, img);
		else frames = FlxAnimateFrames.fromSparrow(cast myData, img);
		origin = anim.curInstance.symbol.transformationPoint;
	}

	override function draw()
	{
		if(anim.curInstance == null || anim.curSymbol == null) return;
		super.draw();
	}

	override function destroy()
	{
		try
		{
			super.destroy();
		}
		catch(e:haxe.Exception)
		{
			anim.curInstance = FlxDestroyUtil.destroy(anim.curInstance);
			anim.stageInstance = FlxDestroyUtil.destroy(anim.stageInstance);
			//anim.metadata = FlxDestroyUtil.destroy(anim.metadata);
			anim.metadata.destroy();
			anim.symbolDictionary = null;
		}
	}

	function _removeBOM(str:String) //Removes BOM byte order indicator
	{
		if (str.charCodeAt(0) == 0xFEFF) str = str.substr(1); //myData = myData.substr(2);
		return str;
	}

	public function pauseAnimation()
	{
		if(anim.curInstance == null || anim.curSymbol == null) return;
		anim.pause();
	}
	public function resumeAnimation()
	{
		if(anim.curInstance == null || anim.curSymbol == null) return;
		anim.play();
	}

	// ____________________ Reanimated additions ____________________

	/** Playback speed multiplier (1 = normal, 0.5 = half speed, 2 = double). Changing it does not restart the animation. */
	public var animSpeed(get, set):Float;

	function get_animSpeed():Float
		return anim.timeScale;

	function set_animSpeed(value:Float):Float
		return anim.timeScale = Math.max(0, value);

	/** True if `name` is an animation added with `anim.addBy...`, a symbol of the atlas or the main timeline. */
	public function animExists(name:String):Bool
	{
		if(anim == null) return false;
		@:privateAccess if(anim.animsMap != null && anim.animsMap.exists(name)) return true;
		if(anim.symbolDictionary != null && anim.symbolDictionary.exists(name)) return true;
		return anim.metadata != null && anim.metadata.name == name;
	}

	/** Names of the animations added with `anim.addBy...`. */
	public function getAnimationNames():Array<String>
	{
		var names:Array<String> = [];
		@:privateAccess if(anim != null && anim.animsMap != null) for(name in anim.animsMap.keys()) names.push(name);
		names.sort(function(a:String, b:String) return (a < b) ? -1 : (a > b ? 1 : 0));
		return names;
	}

	/** Names of every symbol inside the atlas (they can be played directly by name). */
	public function getSymbolNames():Array<String>
	{
		var names:Array<String> = [];
		if(anim != null && anim.symbolDictionary != null) for(name in anim.symbolDictionary.keys()) names.push(name);
		names.sort(function(a:String, b:String) return (a < b) ? -1 : (a > b ? 1 : 0));
		return names;
	}

	/** Frame labels of the current symbol. */
	public function getLabelNames():Array<String>
	{
		var names:Array<String> = [];
		if(anim == null || anim.curSymbol == null) return names;
		for(label in anim.getFrameLabels()) if(label != null && label.name != null) names.push(label.name);
		return names;
	}

	/** Jumps to a frame label of the current symbol and keeps playing from there. */
	public function jumpToLabel(label:String):Bool
	{
		if(anim == null || anim.curSymbol == null || anim.getFrameLabel(label) == null) return false;
		anim.goToFrameLabel(label);
		return true;
	}

	/** Plays an animation backwards from its last frame. */
	public function playReversed(name:String = '', force:Bool = true):Void
	{
		if(anim == null || anim.curSymbol == null) return;
		anim.play(name, force, true);
	}

	/** True once a "play once" animation has reached its end. */
	public function animFinished():Bool
		return anim == null || anim.curSymbol == null || anim.finished;

	public function getCurrentFrame():Int
		return (anim == null || anim.curSymbol == null) ? 0 : anim.curFrame;

	public function getFrameCount():Int
		return (anim == null || anim.curSymbol == null) ? 0 : anim.length;

	/** Pauses on a specific frame (useful for poses). */
	public function freezeOnFrame(frame:Int):Void
	{
		if(anim == null || anim.curSymbol == null) return;
		anim.pause();
		anim.curFrame = Std.int(Math.max(0, Math.min(frame, anim.length - 1)));
	}

	/**
	 * Sets what happens at the end of an animation: `'loop'`, `'playonce'` or `'singleframe'`.
	 * @return `false` for an unknown mode.
	 */
	public function setLoopMode(mode:String):Bool
	{
		if(anim == null || anim.curSymbol == null) return false;
		switch(mode.toLowerCase().replace('_', '').replace(' ', ''))
		{
			case 'loop': anim.loopType = Loop;
			case 'playonce' | 'once': anim.loopType = PlayOnce;
			case 'singleframe' | 'single': anim.loopType = SingleFrame;
			default: return false;
		}
		return true;
	}

	/** Calls `callback` when the current animation completes (only the next time unless `once` is false). */
	public function whenComplete(callback:Void->Void, once:Bool = true):Void
	{
		if(anim == null) return;
		if(once) anim.onComplete.addOnce(callback);
		else anim.onComplete.add(callback);
	}
}
