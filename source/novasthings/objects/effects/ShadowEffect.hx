package novasthings.objects.effects;

import flixel.group.FlxGroup.FlxTypedGroup;
import novasthings.shaders.BlurAndFade;
import objects.Character;

/** Copies of a character that keep going up from it and fading away. It has to be added behind the character. **/
class ShadowEffect extends FlxTypedGroup<CharacterCopy>
{
	/** Used to remove it, it's best to name it after the character **/
	public var tag:String;
	public var char:Character;
	public var maxHeight:Float;
	/** Pixels per frame, at 60 FPS **/
	public var speed:Float;

	var progress:Float = 0;
	var strength:Float = 0;
	var leaving:Bool = false;
	var blur:BlurAndFade;

	public function new(char:Character, color:FlxColor = 0xFF009CB1, maxHeight:Float = 20, tag:String = '', quantity:Int = 3, speed:Float = 2)
	{
		super();
		this.char = char;
		this.tag = tag;
		this.maxHeight = Math.max(1, maxHeight);
		this.speed = speed;
		if (ClientPrefs.data.shaders && !PlayState.isPixelStage && CharacterCopy.hasFrames(char)) blur = new BlurAndFade(char, 2.5, 0.15);
		for (i in 0...quantity)
		{
			var shadow:CharacterCopy = new CharacterCopy(char);
			shadow.color = color;
			shadow.copyShader = blur;
			shadow.alpha = 0;
			add(shadow);
		}
	}

	/** Fades out, and then removes itself **/
	public function leave()
		leaving = true;

	override public function update(elapsed:Float)
	{
		super.update(elapsed);
		strength = FlxMath.bound(strength + (leaving ? -elapsed : elapsed) * 3, 0, 1);
		if (leaving && strength <= 0)
		{
			FlxG.state.remove(this, true);
			destroy();
			return;
		}

		progress = (progress + speed * 60 * elapsed / maxHeight) % 1;
		// The highest ones are at the back
		for (i => shadow in members)
		{
			var height:Float = (members.length - 1 - i + progress) / members.length;
			shadow.alpha = 0.35 * strength * Math.min(1, (1 - height) * 2.5);
			shadow.setPosition(char.x, char.y - height * maxHeight);
		}
	}

	override public function draw()
	{
		if (blur != null) blur.syncFrameUVs();
		super.draw();
	}
}
