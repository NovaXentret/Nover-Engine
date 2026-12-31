package novasthings.utils;

import flixel.util.typeLimit.OneOfTwo;
import lime.app.Application;
import lime.ui.Window;

/** Changes the window of the game: its title, and on Windows also its colors and transparency. Scripts can use it as `WindowUtils`. **/
class WindowUtils
{
	public static final DEFAULT_TITLE:String = "Friday Night Funkin': Nover Engine";
	public static var baseTitle:String = DEFAULT_TITLE;

	public static var gameWindow(get, never):Window;
	static function get_gameWindow():Window
		return Application.current.window;

	public static var isDarkMode(default, null):Bool = false;
	/** Red, green and blue, or empty if they weren't changed **/
	public static var windowHeaderColor(default, null):Array<Int> = [];
	public static var windowBorderColor(default, null):Array<Int> = [];
	public static var windowTitleColor(default, null):Array<Int> = [];

	/** How the window looks when the game starts **/
	public static function setDefaults()
	{
		setDarkMode();
		setWindowBorderColor([0, 0, 0]);
		setWindowTitleColor([255, 255, 255]);
	}

	public static function setWindowColorMode(isDark:Bool = true)
	{
		#if (cpp && windows)
		WindowsBackend.setColorMode(isDark);
		isDarkMode = isDark;
		#end
	}

	public static function setDarkMode()
		setWindowColorMode(true);

	/** The black of `setDefaults` is on top of this, change it with `setWindowBorderColor` as well **/
	public static function setLightMode()
		setWindowColorMode(false);

	public static function setWindowBorderColor(color:Array<Int>, setHeader:Bool = true, setBorder:Bool = true)
	{
		#if (cpp && windows)
		if (color == null) color = [255, 255, 255];
		WindowsBackend.setBorderColor(color, setHeader, setBorder);
		if (setHeader) windowHeaderColor = color;
		if (setBorder) windowBorderColor = color;
		#end
	}

	public static function setWindowTitleColor(color:Array<Int>)
	{
		#if (cpp && windows)
		if (color == null) color = [255, 255, 255];
		WindowsBackend.setTitleColor(color);
		windowTitleColor = color;
		#end
	}

	// Transparency has to be enabled first, with `disableTransparency(false)`
	public static var transparencyDisabled(default, null):Bool = true;

	public static function disableTransparency(disable:Bool = true)
	{
		#if (cpp && windows)
		if (disable) WindowsBackend.disableWindowTransparency();
		transparencyDisabled = disable;
		#end
	}

	/** Everything with this color becomes see-through. It can be a FlxColor, or an array with red, green, blue and alpha. **/
	public static function bgColorAsTransparency(color:OneOfTwo<FlxColor, Array<Int>>)
	{
		#if (cpp && windows)
		if (transparencyDisabled)
		{
			trace('Transparency is disabled! Use disableTransparency(false) first.');
			return;
		}
		if (Std.isOfType(color, Array))
		{
			var values:Array<Int> = cast color;
			WindowsBackend.setWindowTransparencyColor(values[0], values[1], values[2], values.length > 3 ? values[3] : 255);
		}
		else
		{
			var values:FlxColor = cast color;
			WindowsBackend.setWindowTransparencyColor(values.red, values.green, values.blue, values.alpha);
		}
		#end
	}

	public static function redrawWindowHeader()
	{
		gameWindow.borderless = true;
		gameWindow.borderless = false;
	}

	public static function changeTitle(title:String)
		gameWindow.title = title;

	public static function changeDefaultTitle(title:String, changeNow:Bool = false)
	{
		baseTitle = title;
		if (changeNow) changeTitle(title);
	}

	public static function getCurrentTitle():String
		return gameWindow.title;
}
