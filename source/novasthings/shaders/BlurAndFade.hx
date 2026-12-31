package novasthings.shaders;

import flixel.addons.display.FlxRuntimeShader;

/** Blurs a sprite and fades it on the borders of its frame. Call `syncFrameUVs` before drawing it. **/
class BlurAndFade extends FlxRuntimeShader
{
	public var parent:FlxSprite;
	public var blurAmount(default, set):Float;
	public var edgeFade(default, set):Float;

	public function new(parent:FlxSprite, blurAmount:Float = 2.5, edgeFade:Float = 0.5)
	{
		super(Paths.getTextFromFile('shaders/BlurAndFade.frag'));
		this.parent = parent;
		this.blurAmount = blurAmount;
		this.edgeFade = edgeFade;
		syncFrameUVs();
	}

	public function syncFrameUVs()
	{
		if (parent == null || parent.frame == null || parent.graphic == null) return;
		var rect = parent.frame.frame;
		var width:Float = parent.graphic.width;
		var height:Float = parent.graphic.height;
		setFloatArray('framePos', [rect.x / width, rect.y / height]);
		setFloatArray('frameSize', [rect.width / width, rect.height / height]);
	}

	function set_blurAmount(value:Float):Float
	{
		setFloat('blurAmount', value);
		return blurAmount = value;
	}

	function set_edgeFade(value:Float):Float
	{
		setFloat('edgeFade', value);
		return edgeFade = value;
	}
}
