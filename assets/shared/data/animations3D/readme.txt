ANIMATIONS FOR 3D CHARACTERS

Every set has an FBX (how the body moves) and a JSON with the same name (expressions, loops, etc.):
  default  - Standing: idle, singing, misses, hey and game over
  speaker  - Sitting on a speaker: danceLeft, danceRight, singing, cheer, sad and scared
  fluid    - Standing, with softer and more expressive movement. Same animations as default
  rockstar - Standing: barely moves, with a hand on his hip. The alt notes make him shout
  cheerful - Standing: bends the knees with the music, jumps, etc. The alt notes have bigger poses
             Both only use an FBX for the game over, the rest are poses on the JSON that can be changed with a text editor
  spooky   - A secret idle
  fight    - Punches, blocks, dodges, etc. for Blazin' and the "Fight Mode" event. It's only a JSON, without an FBX.
             knockout, knockoutLoop and knockoutConfirm are the game over on Blazin'
             The ones that end with "-mirrored" are for the player, so both characters are open to the camera
A character uses "default", unless its "model3D" has something like "animation_set": "speaker".

Animations can come from another set too, by using "set:animation" as their name, like "default:firstDeath".

The FBX only has the skeleton of the engine, without a mesh. The game copies its movement to any humanoid,
even if its bones have other names or sizes.

EDITING THEM ON BLENDER
1. Import the FBX. Each animation is an Action, like "EngineDefaults|idle".
2. Change them or add more. The name after the | is the name of the animation in the game.
3. Keep "T-Pose"! The game uses it to know how the skeleton is without any animation.
4. Export as FBX with "Baked Animation" and "All Actions" on, and "Add Leaf Bones" off.
To make your own set, save it on "mods/YourMod/data/animations3D" with another name, along with a JSON:
  {"file": "name.fbx", "animations": {"idle": {"bounce": 1, "face": {"smile": 0.4}}}}

CHANGING THEM WITHOUT BLENDER
Use the 3D Character Editor, on the editors menu (7). Pose the bones and the face on any frame of an animation, and it will be saved
as "edits" on the character. The animations of the set stay the same, so other characters won't change.
"New" makes an animation from zero, that starts from a model that's just standing.

OPTIONS OF EACH ANIMATION ON THE JSON
  face    Expressions, like "smile", "aa", "sad" or "blink"
  bounce  How much it moves with the music on top of the animation, 0 disables it
  loop    true or false
  length  Seconds, only for animations that aren't on the FBX. The others use the length of the FBX.
  beats   Makes the animation last exactly this many beats of the song, so it's always on time. Good for idles
  linear  true moves at the same speed between keys, instead of slowing down on each one. Good for spins
  pop     How much it goes past the pose when it starts, like the first frames of the 2D characters. 0.3 is normal
          Only for animations that aren't on the FBX
  pose    "fists": [left, right] closes the hands, from 0 to 1. "point": [left, right] keeps the index finger open
Names that end with "-alt", like "singLEFT-alt", are for the alt notes. Sets don't need to have them.

SETS WITH A FRONT AND A BACK
"mirror_player": true, next to "file", is for sets that were made for the opponent. Characters that look to the left do everything
mirrored: when they sing left, they do what the opponent does when singing right. So "singLEFT" is always the one that goes backwards.
"singLEFT" and "singRIGHT" should have the same length.

OPTIONS OF "model3D" ON THE CHARACTER
  animation_set   The name of the set
  blend_time      Seconds that it takes to go from an animation to another, 0.07 if it's not there
  look_at_camera  From 0 to 1, how much the head follows the camera. 0 if it's not there. The "Look At Camera"
                  event can change it during a song
  wings_down      Degrees to lower the wings, if it has any
  glow            What glows on dark stages, like ["Eyes"]. They are names of meshes or materials. Eyes are found by
                  themselves if "eye" is on their name, so this is only for models that use another one

TWO MODELS ON ONE CHARACTER
  "partner": {"character": "nova", "position": [290, 0], "in_front": false}
Loads another character next to this one, that does the "-alt" animations. The alt notes on the charts make it sing.
Check example_mods/characters/ignis-nova.json, it uses "altNoteColors" for the notes of the partner as well.

PHYSICS
Tails, hair (in front and behind the head), ears, wings, ribbons, clothes, etc. are found by the names of their bones, and move by themselves.
Change them on the "3D Physics" tab of the Character Editor, or on "model3D":
  "physics": {"tail": {"pull": 0.3, "movement": 2}, "NameOfABone": {"gravity": 0.5}}
  movement   How much the body moves it. 1 is realistic, more exaggerates it, 0 ignores it
  pull       From 0 to 1, how strongly it goes back to its place
  spring     From 0 to 1, how much it keeps bouncing
  gravity    1 hangs down, -1 floats up
  max_angle  Degrees that each bone can bend
  sway       How much it moves by itself with the music
  wind       How much the wind of the stage moves it
  collide    false makes it go through the other characters, instead of being pushed by them
  enabled    false makes it stiff

WIND
Stages can have wind, it only moves the physics of 3D characters. Change it on the Stage Editor, or on the JSON of the stage:
  "wind": {"x": 1, "y": 0.15, "flutter": 1}
X blows to the right, Y blows up, and flutter is how much it ripples. The limo uses those values.
Lua scripts can change it with setWind(x, y, flutter, seconds).
