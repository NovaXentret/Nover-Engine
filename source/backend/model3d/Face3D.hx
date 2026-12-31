package backend.model3d;

/** Finds the blendshapes of a model that match an expression, since every program names them differently **/
class Face3D
{
	/** From the most to the least specific. Upper/lower case, spaces and symbols are ignored. **/
	static final KNOWN:Map<String, Array<String>> = [
		'aa' => ['vrc.v_aa', 'v_aa', 'aa', 'viseme_aa', 'Fcl_MTH_A', 'mouth_a', 'A', 'あ', 'jawOpen', 'mouthOpen', 'open'],
		'ee' => ['vrc.v_ee', 'v_ee', 'v_e', 'ee', 'viseme_E', 'Fcl_MTH_E', 'mouth_e', 'E', 'え'],
		'ih' => ['vrc.v_ih', 'v_ih', 'ih', 'viseme_I', 'Fcl_MTH_I', 'mouth_i', 'I', 'い'],
		'oh' => ['vrc.v_oh', 'v_oh', 'oh', 'viseme_O', 'Fcl_MTH_O', 'mouth_o', 'O', 'お'],
		'ou' => ['vrc.v_ou', 'v_ou', 'ou', 'viseme_U', 'Fcl_MTH_U', 'mouth_u', 'U', 'う', 'mouthPucker'],
		'blink' => ['blink', 'vrc.blink', 'eyesClosed', 'eyeClosed', 'Fcl_EYE_Close', 'まばたき', 'eyeBlinkLeft+eyeBlinkRight', 'eyeBlink_L+eyeBlink_R', 'blink_l+blink_r'],
		'winkL' => ['winkLeft', 'wink_l', 'blinkLeft', 'blink_l', 'eyeBlinkLeft', 'eyeBlink_L', 'eyeClosedLeft', 'Fcl_EYE_Close_L', 'ウィンク'],
		'winkR' => ['winkRight', 'wink_r', 'blinkRight', 'blink_r', 'eyeBlinkRight', 'eyeBlink_R', 'eyeClosedRight', 'Fcl_EYE_Close_R', 'ウィンク右'],
		'smile' => ['smile', 'mouthSmile', 'grin', 'Fcl_MTH_Fun', 'mouthSmileLeft+mouthSmileRight', 'mouthSmile_L+mouthSmile_R', 'にこり', 'にっこり'],
		'happy' => ['happy', 'joy', 'Fcl_ALL_Joy', '笑い'],
		'angry' => ['angry', 'anger', 'mad', 'Fcl_ALL_Angry', 'browDown', 'browDownLeft+browDownRight', 'browDown_L+browDown_R', '怒り'],
		'sad' => ['sad', 'sorrow', 'Fcl_ALL_Sorrow', 'browInnerUp', '困る'],
		'surprised' => ['surprised', 'surprise', 'Fcl_ALL_Surprised', 'eyeWide', 'eyeWideLeft+eyeWideRight', 'eyeWide_L+eyeWide_R', 'びっくり'],
		'frown' => ['mouthFrown', 'frown', 'mouthFrownLeft+mouthFrownRight', 'mouthFrown_L+mouthFrown_R']
	];

	/** Used if the model doesn't have a shape for something **/
	static final FALLBACKS:Map<String, String> = ['ee' => 'aa', 'ih' => 'ee', 'oh' => 'aa', 'ou' => 'oh', 'happy' => 'smile'];

	static final MOUTHS:Array<String> = ['aa', 'ee', 'ih', 'oh', 'ou'];

	var ids:Map<String, Int> = [];
	var found:Map<String, Array<Int>> = [];
	var custom:Map<String, String>;

	public function new(morphs:Array<String>, ?custom:Map<String, String>)
	{
		this.custom = custom != null ? custom : [];
		var i:Int = morphs.length;
		while (--i >= 0) // The first one wins if there are more with the same name
		{
			ids.set(simplify(morphs[i]), i);
			var dot:Int = morphs[i].lastIndexOf('.');
			if (dot > 0 && !ids.exists(simplify(morphs[i].substr(dot + 1)))) ids.set(simplify(morphs[i].substr(dot + 1)), i); // "Head.Smile"
		}
		for (j => name in morphs) ids.set(simplify(name), j);
	}

	static function simplify(name:String):String
		return ~/[\s_\-.]/g.replace(name, '').toLowerCase();

	/** Every blendshape that makes this expression. It can also be the name of a blendshape. **/
	public function get(name:String):Array<Int>
	{
		if (found.exists(name)) return found.get(name);

		var list:Array<Int> = [];
		found.set(name, list);
		if (custom.get(name) == '') return list; // Disabled
		var options:Array<String> = custom.exists(name) ? [custom.get(name)] : (KNOWN.exists(name) ? KNOWN.get(name) : []);
		for (option in options.concat([name]))
		{
			var all:Array<Null<Int>> = [for (shape in option.split('+')) ids.get(simplify(shape))];
			if (all.contains(null)) continue;
			for (id in all) list.push(id);
			break;
		}
		if (list.length < 1 && FALLBACKS.exists(name)) list = get(FALLBACKS.get(name));
		found.set(name, list);
		return list;
	}

	public static function isMouth(name:String):Bool
		return MOUTHS.contains(name);
}
