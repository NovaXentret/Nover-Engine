To keep things consistent, I would prefer you make the bars 600x60 just so they all have the same width and height in the image.

To add your own (this works in mods too, in "images/healthbars"):
1. Put the image here, like "MyBar.png". The white parts get the colors of the characters.
2. Add its name to a list.txt here, one name per line. That makes it show up in the Visuals settings.

That's enough for a simple one. To use an overlay (which keeps its own colors) or animations, copy one of the .json files here, name it the same as your bar, and change it.
"emptyBar" is the opponent's side, and "fullBar" is the player's.
Animated bars need the .xml next to the image, and the name of the animation in "emptyBarAnimationName" or "fullBarAnimationName". ("Reanimated-pixel-glitch" is an example)

Pixel stages use "MyBar-pixel" if there's one, and "MyBar-pixel-glitch" when the opponent is Spirit.

With the "Char Based" setting, each side uses the bar of its character. Add this to the character's .json:
"healthBar": "MyBar"

Stages can choose one too, in create():
game.healthBarSkin = "MyBar";
or in Lua, in onCreate():
setProperty('healthBarSkin', 'MyBar')

Also, I was given permission to include the Reanimated healthbar as I was the one who made it for them.
