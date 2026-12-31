package novasthings.objects;

import flixel.graphics.FlxGraphic;
import flixel.math.FlxRect;
import flixel.system.FlxAssets.FlxShader;
import haxe.Json;
import objects.Bar;
import objects.Character;
import openfl.utils.AssetType;

/**
 * A health bar that's made out of images, with an optional overlay (which doesn't get colored) and animations.
 * The skins are in "images/healthbars", check the readme that's in there.
 *
 * It's still a `Bar`, so scripts can use it like the normal one.
 */
class ImageBar extends Bar
{
	public static inline final CHAR_BASED:String = 'Char Based';

	public var leftBarOverlay:FlxSprite;
	public var rightBarOverlay:FlxSprite;
	public var barData:BarSettings = null;

	/** Makes the bar move slowly to its value **/
	public var healthLerp:Bool = false;
	var shownPercent:Float = 50;

	public function new(x:Float, y:Float, barSettings:BarSettings, enemyColor:FlxColor = 0xFFFF0000, playerColor:FlxColor = 0xFF00FF0D, valueFunction:Void->Float = null, minVal:Float = 0, maxVal:Float = 2)
	{
		super(x, y, '', valueFunction != null ? valueFunction : function() return 1, minVal, maxVal);
		barData = barSettings != null ? barSettings : defaultSettings('Default');

		var empty = barData.emptyBar;
		var emptyLibrary = barData.emptyBarLibrary;
		var full = barData.fullBar;
		var fullLibrary = barData.fullBarLibrary;

		bg = makePart(empty, emptyLibrary, barData.emptyBarAnimated, barData.emptyBarAnimationName);
		bg.visible = false; // Only there for its position and size
		leftBar = makePart(empty, emptyLibrary, barData.emptyBarAnimated, barData.emptyBarAnimationName);
		rightBar = makePart(full, fullLibrary, barData.fullBarAnimated, barData.fullBarAnimationName);
		leftBarOverlay = makePart(barData.emptyBarOverlay, emptyLibrary, barData.emptyBarOverlayAnimated, barData.emptyBarOverlayAnimationName);
		rightBarOverlay = makePart(barData.fullBarOverlay, fullLibrary, barData.fullBarOverlayAnimated, barData.fullBarOverlayAnimationName);
		for (part in [bg, leftBar, rightBar, leftBarOverlay, rightBarOverlay])
			if (part != null) add(part);

		setColors(enemyColor, playerColor);
		barOffset.set(0, 0);
		@:bypassAccessor barWidth = Std.int(bg.width);
		barHeight = Std.int(bg.height);
	}

	static function makePart(image:String, library:String, animated:Null<Bool>, animation:String):FlxSprite
	{
		if (image == null || image == '') return null;

		// "shared" is already where everything gets loaded from, and asking for it would ignore the mods
		if (library == 'shared' || library == '') library = null;
		var key:String = 'healthbars/$image';
		var sprite:FlxSprite = new FlxSprite();
		if (animated == true)
		{
			sprite.frames = Paths.getSparrowAtlas(key, library);
			sprite.animation.addByPrefix('idle', animation != null ? animation : '', 24, true);
			sprite.animation.play('idle');
		}
		else
		{
			var graphic:FlxGraphic = Paths.image(key, library);
			if (graphic != null) sprite.loadGraphic(graphic);
			else sprite.makeGraphic(600, 60, FlxColor.WHITE);
		}
		sprite.antialiasing = ClientPrefs.data.antialiasing && !image.contains('pixel');
		return sprite;
	}

	var lastShader:FlxShader;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (healthLerp && shownPercent != percent)
		{
			shownPercent = FlxMath.lerp(percent, shownPercent, Math.exp(-elapsed * 9.75));
			if (Math.abs(shownPercent - percent) < 0.01) shownPercent = percent;
			updateBar();
		}
		if (shader != lastShader)
		{
			lastShader = shader;
			for (part in members) part.shader = shader;
		}
	}

	public function changeDirection()
	{
		var color:FlxColor = rightBar.color;
		rightBar.color = leftBar.color;
		leftBar.color = color;
		leftToRight = !leftToRight;
	}

	override public function updateBar()
	{
		if (bg == null || leftBar == null || rightBar == null) return;
		if (!healthLerp) shownPercent = percent;

		var leftSize:Float = barWidth * (leftToRight ? shownPercent : 100 - shownPercent) / 100;
		clip(leftBar, 0, leftSize);
		clip(leftBarOverlay, 0, leftSize);
		clip(rightBar, leftSize, barWidth - leftSize);
		clip(rightBarOverlay, leftSize, barWidth - leftSize);
		barCenter = bg.x + leftSize + barOffset.x;
	}

	function clip(part:FlxSprite, from:Float, size:Float)
	{
		if (part == null) return;
		part.setPosition(bg.x, bg.y);
		var rect:FlxRect = part.clipRect != null ? part.clipRect : new FlxRect();
		part.clipRect = rect.set(barOffset.x + from, barOffset.y, size, barHeight);
	}

	override public function regenerateClips()
	{
		if (bg == null) return;
		for (part in [leftBar, rightBar, leftBarOverlay, rightBarOverlay])
		{
			if (part == null) continue;
			part.setGraphicSize(Std.int(bg.width), Std.int(bg.height));
			part.updateHitbox();
		}
		updateBar();
	}

	// ---- Choosing the skin

	/** The names for the options menu **/
	public static function skinList():Array<String>
	{
		var list:Array<String> = ['Default'];
		for (skin in Mods.mergeAllTextsNamed('images/healthbars/list.txt'))
			if (skin.length > 0 && !list.contains(skin)) list.push(skin);
		list.push(CHAR_BASED);
		return list;
	}

	/** Returns `null` if the normal health bar should be used **/
	public static function findSettings(skin:String, ?dad:Character, ?boyfriend:Character):BarSettings
	{
		if (skin == null || skin == 'Default') return null;
		if (skin != CHAR_BASED) return loadSkin(skin, dad != null ? dad.curCharacter : '');

		var enemy:BarSettings = characterSettings(dad);
		var player:BarSettings = characterSettings(boyfriend);
		if (enemy == null && player == null) return null;
		if (enemy == null) enemy = defaultSettings('Default');
		if (player == null) player = defaultSettings('Default');
		for (field in Reflect.fields(player))
			if (field.startsWith('full')) Reflect.setField(enemy, field, Reflect.field(player, field));
		return enemy;
	}

	/** Characters can choose a skin with "healthBar" on their JSON, or change everything about it with the other fields **/
	static function characterSettings(char:Character):BarSettings
	{
		var data:Dynamic = char != null ? char.healthBarData : null;
		if (data == null || data.healthBar == null || data.healthBar == '') return null;

		var settings:BarSettings = loadSkin(data.healthBar, char.curCharacter);
		if (settings == null) settings = defaultSettings(data.healthBar);
		for (side in ['empty', 'full'])
		{
			function change(field:String, value:Dynamic)
				if (value != null && value != '') Reflect.setField(settings, '${side}Bar$field', value);
			change('Library', data.healthBarLibrary);
			change('Overlay', data.healthBarOverlay);
			change('Animated', data.animatedHealthBar);
			change('AnimationName', data.healthBarAnimation);
			change('OverlayAnimated', data.animatedHealthBarOverlay);
			change('OverlayAnimationName', data.healthBarOverlayAnimation);
		}
		return settings;
	}

	/** Pixel stages use "Name-pixel" if there is one, and "Name-pixel-glitch" against Spirit **/
	public static function loadSkin(name:String, enemy:String = ''):BarSettings
	{
		var names:Array<String> = [name];
		if (PlayState.isPixelStage)
		{
			names.unshift('$name-pixel');
			if (enemy == 'spirit') names.unshift('$name-pixel-glitch');
		}
		for (file in names)
		{
			var path:String = 'images/healthbars/$file';
			if (Paths.fileExists('$path.json', AssetType.TEXT))
			{
				try
				{
					var settings:BarSettings = Json.parse(Paths.getTextFromFile('$path.json'));
					if (settings != null && settings.emptyBar != null && settings.fullBar != null) return settings;
				}
				catch (e:Dynamic) trace('The health bar "$file" has an error: $e');
			}
			// Bars that are only an image don't need a JSON
			if (Paths.fileExists('$path.png', AssetType.IMAGE)) return defaultSettings(file);
		}
		return null;
	}

	static function defaultSettings(image:String):BarSettings
	{
		return {
			emptyBar: image,
			emptyBarLibrary: 'shared',
			emptyBarAnimated: false,
			fullBar: image,
			fullBarLibrary: 'shared',
			fullBarAnimated: false
		};
	}
}

/** "empty" is the side of the opponent, and "full" the one of the player **/
typedef BarSettings = {
	var emptyBar:String;
	var emptyBarLibrary:String;
	@:optional var emptyBarOverlay:String;
	@:optional var emptyBarOverlayAnimated:Bool;
	@:optional var emptyBarOverlayAnimationName:String;
	var emptyBarAnimated:Bool;
	@:optional var emptyBarAnimationName:String;
	var fullBar:String;
	var fullBarLibrary:String;
	@:optional var fullBarOverlay:String;
	@:optional var fullBarOverlayAnimated:Bool;
	@:optional var fullBarOverlayAnimationName:String;
	var fullBarAnimated:Bool;
	@:optional var fullBarAnimationName:String;
}
