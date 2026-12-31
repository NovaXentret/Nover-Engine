3D MODELS (FBX)

"file" is always the path inside of this folder, and the textures can be on a folder with the name of the model:
  models/ignis/ignis.fbx
  models/ignis/ignis/body.png

CHARACTERS
Use "model3D" on the JSON of the character, or the "3D Model" tab of the Character Editor.
The 3D Character Editor (on the editors menu) changes poses, expressions and animations.

FIGHTS
On the stage of Blazin', 3D characters fight like Pico and Darnell. nova-blazin.json and ignis-blazin.json have the right
size, position and camera for that stage, and can fight against the 2D ones too.
The "Fight Mode" event does the same on any other stage, with any 3D character.

STAGES
Use the "3D" tab of the Stage Editor, or "model3D" on the JSON of the stage (check week1Stage3D.json).
The model can be anything that looks to the front (-Y on Blender), and a unit is a meter.
  file            Optional. Without it, the camera events still work with a normal background
  scale           Pixels of the game that make a meter
  position        Where the center of the model and the floor are in the game
  floor           Meters from the bottom of the model to the floor
  depth           Where the characters are, in meters. Positive is closer to the camera
  gf_depth        How far GF is from the others, negative puts her further back
  distance        Meters from the camera to the characters, lower values exaggerate the perspective
  camera_height   Raises the camera to see more of the floor
  ambient, light  Use 1 and 0 if the lights are already on the textures (baked)
  turn_2d         2D characters turn with the stage like flat models. Use false to make them always look at the camera
  brightness, shadows, hide

Events (the Chart Editor only shows them if the song uses a 3D stage):
  Turn 3D Camera   Value 1: "degrees to the right, degrees up", Value 2: "beats, ease"
  Swing 3D Camera  The same, but it goes from side to side with the music

Scripts can use them too: triggerEvent('Turn 3D Camera', '20, 5', '4, quadInOut'), or change "stage3D.turnX".
