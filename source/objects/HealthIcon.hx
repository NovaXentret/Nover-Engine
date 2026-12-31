package objects;

class HealthIcon extends FlxSprite
{
	/** Health needed for each icon, from 0 to 100 **/
	public static final LOSING_HEALTH:Float = 20;
	public static final WINNING_HEALTH:Float = 85;

	public var sprTracker:FlxSprite;
	private var isPlayer:Bool = false;
	private var char:String = '';

	public function new(char:String = 'face', isPlayer:Bool = false, ?allowGPU:Bool = true)
	{
		super();
		this.isPlayer = isPlayer;
		changeIcon(char, allowGPU);
		scrollFactor.set();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (sprTracker != null)
			setPosition(sprTracker.x + sprTracker.width + 12, sprTracker.y - 30);
	}

	private var iconOffsets:Array<Float> = [0, 0];
	public function changeIcon(char:String, ?allowGPU:Bool = true) {
		if(this.char != char) {
			var name:String = 'icons/' + char;
			if(!Paths.fileExists('images/' + name + '.png', IMAGE)) name = 'icons/icon-' + char; //Older versions of psych engine's support
			if(!Paths.fileExists('images/' + name + '.png', IMAGE)) name = 'icons/icon-face'; //Prevents crash from missing icon
			
			var graphic = Paths.image(name, allowGPU);
			var iSize:Float = Math.round(graphic.width / graphic.height);
			loadGraphic(graphic, true, Math.floor(graphic.width / iSize), Math.floor(graphic.height));
			var divisor:Float = Math.min(iSize, 2); // A winning icon shouldn't move the other ones
			iconOffsets[0] = (width - 150) / divisor;
			iconOffsets[1] = (height - 150) / divisor;
			updateHitbox();

			animation.add(char, [for(i in 0...frames.frames.length) i], 0, false, isPlayer);
			animation.play(char);
			this.char = char;
			setHealth(lastHealth);

			if(char.endsWith('-pixel'))
				antialiasing = false;
			else
				antialiasing = ClientPrefs.data.antialiasing;
		}
	}

	private var lastHealth:Float = 50;
	/**
	 * Chooses the normal, losing or winning icon (in that order on the image).
	 * The ones that aren't on the image use the normal one.
	 * @param health How well this character is doing, from 0 to 100
	 */
	public function setHealth(health:Float)
	{
		lastHealth = health;
		if (animation.curAnim == null) return;
		var frame:Int = health < LOSING_HEALTH ? 1 : (health > WINNING_HEALTH ? 2 : 0);
		animation.curAnim.curFrame = frame < animation.curAnim.numFrames ? frame : 0;
	}

	public var autoAdjustOffset:Bool = true;
	override function updateHitbox()
	{
		super.updateHitbox();
		if(autoAdjustOffset)
		{
			offset.x = iconOffsets[0];
			offset.y = iconOffsets[1];
		}
	}

	public function getCharacter():String {
		return char;
	}
}
