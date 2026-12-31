package novasthings.utils;

#if (cpp && windows)
@:buildXml('
<target id="haxe">
	<lib name="dwmapi.lib" if="windows"/>
	<lib name="user32.lib" if="windows"/>
</target>
')
@:cppFileCode('
#include <windows.h>
#include <dwmapi.h>
#include <winuser.h>

static HWND novaWindow = 0;
static bool novaTransparent = false;

static BOOL CALLBACK novaFindWindow(HWND handle, LPARAM result) {
	DWORD process = 0;
	GetWindowThreadProcessId(handle, &process);
	if (process != GetCurrentProcessId() || GetWindow(handle, GW_OWNER) != (HWND)0 || !IsWindowVisible(handle)) return TRUE;
	char name[64] = {0};
	GetClassNameA(handle, name, 63);
	if (strcmp(name, "ConsoleWindowClass") == 0) return TRUE;
	*(HWND*)result = handle;
	return FALSE;
}

// GetActiveWindow does not find it when another program is focused
static HWND novaGetWindow() {
	if (novaWindow == 0 || !IsWindow(novaWindow)) {
		novaWindow = 0;
		EnumWindows(novaFindWindow, (LPARAM)&novaWindow);
	}
	return novaWindow;
}

// Windows 10 only draws the title bar again when something about it changes
static void novaRedraw(HWND window) {
	SetWindowPos(window, 0, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
	UpdateWindow(window);
}
')
/** The parts of `WindowUtils` that talk with Windows. Colors only work on Windows 11, dark mode works on 10 as well. **/
class WindowsBackend
{
	public static function setColorMode(isDarkMode:Bool):Void
	{
		untyped __cpp__('
			HWND window = novaGetWindow();
			if (window != 0) {
				BOOL isDark = {0} ? TRUE : FALSE;
				if (DwmSetWindowAttribute(window, 20, &isDark, sizeof(isDark)) != S_OK) DwmSetWindowAttribute(window, 19, &isDark, sizeof(isDark));
				novaRedraw(window);
			}
		', isDarkMode);
	}

	static function setAttribute(attribute:Int, red:Int, green:Int, blue:Int):Void
	{
		untyped __cpp__('
			HWND window = novaGetWindow();
			if (window != 0) {
				COLORREF color = RGB({1}, {2}, {3});
				DwmSetWindowAttribute(window, {0}, &color, sizeof(color));
				novaRedraw(window);
			}
		', attribute, red, green, blue);
	}

	public static function setBorderColor(color:Array<Int>, setHeader:Bool = true, setBorder:Bool = false):Void
	{
		if (setHeader) setAttribute(35, color[0], color[1], color[2]);
		if (setBorder) setAttribute(34, color[0], color[1], color[2]);
	}

	public static function setTitleColor(color:Array<Int>):Void
		setAttribute(36, color[0], color[1], color[2]);

	/** Everything with this exact color becomes see-through, and `alpha` is for the entire window **/
	public static function setWindowTransparencyColor(red:Int, green:Int, blue:Int, alpha:Int = 255):Void
	{
		alpha = Std.int(Math.max(0, Math.min(255, alpha)));
		untyped __cpp__('
			HWND window = novaGetWindow();
			if (window != 0) {
				SetWindowLong(window, GWL_EXSTYLE, GetWindowLong(window, GWL_EXSTYLE) | WS_EX_LAYERED);
				SetLayeredWindowAttributes(window, RGB({0}, {1}, {2}), {3}, LWA_COLORKEY | LWA_ALPHA);
				novaTransparent = true;
			}
		', red, green, blue, alpha);
	}

	public static function disableWindowTransparency():Void
	{
		untyped __cpp__('
			HWND window = novaGetWindow();
			if (window != 0 && novaTransparent) {
				SetLayeredWindowAttributes(window, 0, 255, LWA_ALPHA);
				SetWindowLong(window, GWL_EXSTYLE, GetWindowLong(window, GWL_EXSTYLE) & ~WS_EX_LAYERED);
				novaTransparent = false;
			}
		');
	}

	public static function updateWindow():Void
		untyped __cpp__('if (novaGetWindow() != 0) UpdateWindow(novaGetWindow())');
}
#end
