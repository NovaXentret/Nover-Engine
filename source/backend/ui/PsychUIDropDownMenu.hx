package backend.ui;

import backend.ui.PsychUIBox.UIStyleData;
import flixel.input.keyboard.FlxKey;

class PsychUIDropDownMenu extends PsychUIInputText
{
	public static final CLICK_EVENT = "dropdown_click";

	public var list(default, set):Array<String> = [];
	public var button:FlxSprite;
	public var onSelect:Int->String->Void;

	public var selectedIndex(default, set):Int = -1;
	public var selectedLabel(default, set):String = null;

	/** Shown while nothing was typed on the search bar **/
	public var searchHint:FlxText;

	var _isOpen:Bool = false;
	var _closeKey:FlxKey = NONE;
	var _itemWidth:Float = 0;
	public function new(x:Float, y:Float, list:Array<String>, callback:Int->String->Void, ?width:Float = 100)
	{
		super(x, y);
		if(list == null) list = [];

		_itemWidth = width - 2;
		setGraphicSize(width, 20);
		updateHitbox();
		textObj.y += 2;
		fieldWidth = Std.int(width); // Long names were getting cut off

		button = new FlxSprite(behindText.width + 1, 0).loadGraphic(Paths.image('psych-ui/dropdown_button', 'embed'), true, 20, 20);
		button.animation.add('normal', [0], false);
		button.animation.add('pressed', [1], false);
		button.animation.play('normal', true);
		add(button);

		searchHint = new FlxText(0, 0, width - 4, 'Search...', 8);
		searchHint.color = 0xFF888888;
		add(searchHint);

		onSelect = callback;

		broadcastInputTextEvent = false; // Searching doesn't change anything
		onChange = function(old:String, cur:String)
		{
			if(old != cur && _closeKey == NONE) showDropDown(true);
		}
		onPressEnter = function(e)
		{
			if(_closeKey != NONE) return;
			_closeKey = ENTER;
			FlxG.stage.window.textInputEnabled = false;

			var found:Array<PsychUIDropDownItem> = searchItems();
			if(_isOpen && text.trim().length > 0 && found.length > 0) found[curScroll].onClick();
			else showDropDown(false);
		}
		unfocus = function()
		{
			showDropDownClickFix();
			showDropDown(false);
		}

		for (option in list)
			addOption(option);

		selectedIndex = 0;
		showDropDown(false);
	}

	function set_selectedIndex(v:Int)
	{
		selectedIndex = v;
		if(selectedIndex < 0 || selectedIndex >= list.length) selectedIndex = -1;

		@:bypassAccessor selectedLabel = list[selectedIndex];
		text = (selectedLabel != null) ? selectedLabel : '';
		return selectedIndex;
	}

	function set_selectedLabel(v:String)
	{
		var id:Int = list.indexOf(v);
		if(id >= 0)
		{
			@:bypassAccessor selectedIndex = id;
			selectedLabel = v;
			text = selectedLabel;
		}
		else
		{
			@:bypassAccessor selectedIndex = -1;
			selectedLabel = null;
			text = '';
		}
		return selectedLabel;
	}

	var _items:Array<PsychUIDropDownItem> = [];
	public var curScroll:Int = 0;
	override function update(elapsed:Float)
	{
		var lastFocus = PsychUIInputText.focusOn;
		super.update(elapsed);
		if(FlxG.mouse.justPressed)
		{
			if(FlxG.mouse.overlaps(button, camera))
			{
				button.animation.play('pressed', true);
				if(lastFocus != this)
					PsychUIInputText.focusOn = this;
				else if(PsychUIInputText.focusOn == this)
					PsychUIInputText.focusOn = null;
			}
		}
		else if(FlxG.mouse.released && button.animation.curAnim != null && button.animation.curAnim.name != 'normal') button.animation.play('normal', true);

		if(lastFocus != PsychUIInputText.focusOn)
		{
			showDropDown(PsychUIInputText.focusOn == this);
		}
		else if(PsychUIInputText.focusOn == this)
		{
			var wheel:Int = FlxG.mouse.wheel;
			if(FlxG.keys.justPressed.UP) wheel++;
			if(FlxG.keys.justPressed.DOWN) wheel--;
			/*#if FLX_TOUCH
			for (touch in FlxG.touches.list)
			{
				var moveY:Int = 0;
				var addition:Int = 0;
				var curY:Int = 0;
				var prevY:Int = 0;

				if (touch.pressed)
				{
					curY = touch.y;

					// these might need to be swaped idk i can't test
					if (curY > prevY)
						addition++;
					else
						addition--;

					// change the option every 10 pixels you move
					if (addition >= 10 || addition <= 10)
					{
						// these here might also need to be swapped
						if (addition >= 10)
							moveY++
						else
							moveY--;

						addition = 0;
					}

					prevY = curY;
				}

				wheel += moveY;

				if (touch.justReleased)
					moveY = addition = curY = prevY = 0;
			}
			#end*/
			if(FlxG.keys.justPressed.ESCAPE) _closeKey = ESCAPE;
			if(_closeKey != NONE)
			{
				// Stays focused until the key is released, so it doesn't do something else on the editor too
				if(!FlxG.keys.anyPressed([_closeKey])) PsychUIInputText.focusOn = null;
			}
			else if(wheel != 0) showDropDown(true, curScroll - wheel);
		}
		if(PsychUIInputText.focusOn != this) _closeKey = NONE;
	}

	private function showDropDownClickFix()
	{
		if(FlxG.mouse.justPressed)
		{
			for (item in _items) //extra update to fix a little bug where it wouldnt click on any option if another input text was behind the drop down
				if(item != null && item.active && item.visible)
					item.update(0);
		}
	}

	/** Opening it turns the text field into a search bar, right above the list **/
	public function showDropDown(vis:Bool = true, scroll:Int = 0)
	{
		searchHint.visible = false;
		textObj.color = FlxColor.BLACK;
		for (item in _items)
			item.active = item.visible = item.marked = false;

		if(!vis)
		{
			_isOpen = false;
			curScroll = 0;
			text = selectedLabel;
			bg.scale.y = 20;
			bg.updateHitbox();
			return;
		}

		if(!_isOpen)
		{
			_isOpen = true;
			caretIndex = 0;
			text = '';
		}

		var searching:Bool = text.trim().length > 0;
		var found:Array<PsychUIDropDownItem> = searchItems();
		curScroll = Std.int(Math.max(0, Math.min(found.length - 1, scroll)));
		searchHint.visible = text.length < 1;
		searchHint.setPosition(textObj.x + 2, textObj.y);
		if(found.length < 1) textObj.color = FlxColor.RED;

		var txtY:Float = behindText.y + behindText.height + 1;
		for (num => item in found)
		{
			if(num < curScroll) continue;
			// ENTER picks the first result, otherwise it shows what's selected now
			item.marked = searching ? (num == curScroll) : (selectedIndex >= 0 && item == _items[selectedIndex]);
			item.active = item.visible = true;
			item.x = behindText.x;
			item.y = txtY;
			txtY += item.height;
			item.forceNextUpdate = true;
		}
		bg.scale.y = txtY - behindText.y + 2;
		bg.updateHitbox();
	}

	/** Has to contain every word that was typed, on any order. The ones that start with it go first. **/
	function searchItems():Array<PsychUIDropDownItem>
	{
		var search:String = text.trim().toLowerCase();
		if(search.length < 1) return _items;

		var words:Array<String> = search.split(' ').filter(function(word:String) return word.length > 0);
		var first:Array<PsychUIDropDownItem> = [];
		var others:Array<PsychUIDropDownItem> = [];
		for (item in _items)
		{
			var label:String = item.label != null ? item.label.toLowerCase() : '';
			if(label.startsWith(search)) first.push(item);
			else if(!Lambda.exists(words, function(word:String) return !label.contains(word))) others.push(item);
		}
		return first.concat(others);
	}

	public var broadcastDropDownEvent:Bool = true;
	function clickedOn(num:Int, label:String)
	{
		selectedIndex = num;
		showDropDown(false);
		if(onSelect != null) onSelect(num, label);
		if(broadcastDropDownEvent) PsychUIEventHandler.event(CLICK_EVENT, this);
	}

	function addOption(option:String)
	{
		@:bypassAccessor list.push(option);
		var curID:Int = list.length - 1;
		var item:PsychUIDropDownItem = cast recycle(PsychUIDropDownItem, () -> new PsychUIDropDownItem(1, 1, this._itemWidth), true);
		item.cameras = cameras;
		item.label = option;
		item.visible = item.active = false;
		item.onClick = function() clickedOn(curID, option);
		item.forceNextUpdate = true;
		_items.push(item);
		insert(1, item);
	}

	function set_list(v:Array<String>)
	{
		var selected:String = selectedLabel;
		showDropDown(false);

		for (item in _items)
			item.kill();

		_items = [];
		list = [];
		for (option in v)
			addOption(option);

		if(selectedLabel != null) selectedLabel = selected;
		return v;
	}
}

class PsychUIDropDownItem extends FlxSpriteGroup
{
	public var hoverStyle:UIStyleData = {
		bgColor: 0xFF0066FF,
		textColor: FlxColor.WHITE,
		bgAlpha: 1
	};
	public var normalStyle:UIStyleData = {
		bgColor: FlxColor.WHITE,
		textColor: FlxColor.BLACK,
		bgAlpha: 1
	};
	public var markedStyle:UIStyleData = {
		bgColor: 0xFFBBD6FF,
		textColor: FlxColor.BLACK,
		bgAlpha: 1
	};
	public var marked:Bool = false;

	public var bg:FlxSprite;
	public var text:FlxText;
	public function new(x:Float = 0, y:Float = 0, width:Float = 100)
	{
		super(x, y);

		bg = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		bg.setGraphicSize(width, 20);
		bg.updateHitbox();
		add(bg);

		text = new FlxText(0, 0, width, 8);
		text.color = FlxColor.BLACK;
		add(text);
	}

	public var onClick:Void->Void;
	public var forceNextUpdate:Bool = false;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(FlxG.mouse.justMoved || FlxG.mouse.justPressed || forceNextUpdate)
		{
			var overlapped:Bool = (FlxG.mouse.overlaps(bg, camera));

			var style = overlapped ? hoverStyle : (marked ? markedStyle : normalStyle);
			bg.color = style.bgColor;
			text.color = style.textColor;
			bg.alpha = style.bgAlpha;
			forceNextUpdate = false;

			if(overlapped && FlxG.mouse.justPressed)
				onClick();
		}
		
		text.x = bg.x;
		text.y = bg.y + bg.height/2 - text.height/2;
	}

	public var label(default, set):String;
	function set_label(v:String)
	{
		label = v;
		text.text = v;
		bg.scale.y = text.height + 6;
		bg.updateHitbox();
		return v;
	}
}