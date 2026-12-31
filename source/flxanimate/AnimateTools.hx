package flxanimate;

import flxanimate.PsychFlxAnimate;

/**
 * Helpers that combine several animations of an atlas sprite.
 */
class AnimateTools
{
	/**
	 * Plays animations one after another. Each one has to end (use "play once" animations: a looping one never finishes).
	 *
	 * @param onComplete  Called after the last animation finishes.
	 */
	public static function playSequence(sprite:PsychFlxAnimate, names:Array<String>, ?onComplete:Void->Void):Void
	{
		if(sprite == null || names == null || names.length == 0)
		{
			if(onComplete != null) onComplete();
			return;
		}

		var index:Int = 0;
		function playNext()
		{
			if(index >= names.length)
			{
				if(onComplete != null) onComplete();
				return;
			}

			var name:String = names[index++];
			if(!sprite.animExists(name))
			{
				playNext(); // skip names that do not exist instead of stalling the sequence
				return;
			}

			sprite.anim.play(name, true);
			sprite.whenComplete(playNext);
		}
		playNext();
	}

	/** Plays one random animation of the list and returns its name (or null if none exists). */
	public static function playRandom(sprite:PsychFlxAnimate, names:Array<String>, force:Bool = true):Null<String>
	{
		var valid:Array<String> = (sprite == null || names == null) ? [] : names.filter(sprite.animExists);
		if(valid.length == 0) return null;

		var chosen:String = valid[FlxG.random.int(0, valid.length - 1)];
		sprite.anim.play(chosen, force);
		return chosen;
	}

	/** Makes "follower" show the same frame as "leader" every time this is called (call it from update). */
	public static function syncFrame(leader:PsychFlxAnimate, follower:PsychFlxAnimate):Void
	{
		if(leader == null || follower == null || follower.anim.curSymbol == null) return;
		follower.freezeOnFrame(leader.getCurrentFrame());
	}
}
