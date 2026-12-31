package backend.model3d;

/** "model3D" on the JSON of a stage. Having it makes it a 3D stage, and everything on it is optional. **/
typedef Stage3DData =
{
	/** Path of the model inside of the "models" folder. Without it, only the characters are in 3D. **/
	@:optional var file:String;
	/** Pixels that make a meter **/
	@:optional var scale:Null<Float>;
	/** Where the center of the model and the floor are in the game **/
	@:optional var position:Array<Float>;
	/** Meters between the bottom of the model file and the floor **/
	@:optional var floor:Null<Float>;
	/** Where the characters are on the model, in meters. Positive is closer to the camera. **/
	@:optional var depth:Null<Float>;
	/** The same, but for how far GF is from the others **/
	@:optional var gf_depth:Null<Float>;
	/** Meters from the camera to the characters, lower values exaggerate the perspective **/
	@:optional var distance:Null<Float>;
	/** Meters that the camera is raised, to see more of the floor **/
	@:optional var camera_height:Null<Float>;

	@:optional var brightness:Null<Float>;
	/** For models with the lights on their textures, use 1 on ambient and 0 on light **/
	@:optional var ambient:Null<Float>;
	@:optional var light:Null<Float>;
	/** Shadows below the characters, from 0 to 1 **/
	@:optional var shadows:Null<Float>;
	/** 2D characters turn with the stage like if they were flat models. If it's false, they always look at the camera. True by default. **/
	@:optional var turn_2d:Null<Bool>;
	/** Meshes or materials that shouldn't be visible **/
	@:optional var hide:Array<String>;
}
