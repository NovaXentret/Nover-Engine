package backend.model3d;

#if cpp
import haxe.io.Bytes;

/** How strong the bass of the music is right now, for speakers. It's a lot lighter than a visualizer. **/
class MusicLevel
{
	/** Frames of the song that are checked, and how many of them are skipped each time **/
	static inline final WINDOW:Int = 2048;
	static inline final SKIP:Int = 4;

	static var lastTick:Int = -1;
	static var level:Float = 0;
	static var average:Float = 0;
	static var peak:Float = 0;

	/** From 0 to 1, or -1 if the music can't be read (like when there isn't any) **/
	public static function get():Float
	{
		var tick:Int = FlxG.game.ticks;
		if (tick == lastTick) return level;
		var elapsed:Float = lastTick < 0 ? 0.016 : Math.min(0.1, (tick - lastTick) / 1000);
		lastTick = tick;

		var bass:Float = readBass();
		if (bass < 0)
		{
			average = peak = 0;
			return level = -1;
		}

		// Compared to the last seconds of the song, so it works on quiet songs too
		average += (bass - average) * Math.min(1, elapsed * 0.8);
		peak = Math.max(bass, peak - peak * elapsed * 0.12);
		var target:Float = 0;
		if (peak > 0.004) target = Math.max(0, Math.min(1, (bass - average * 0.5) / (peak - average * 0.5)));

		level = Math.max(0, level);
		level += (target - level) * Math.min(1, elapsed * (target > level ? 40 : 11));
		return level;
	}

	static function readBass():Float
	{
		var music:FlxSound = FlxG.sound.music;
		if (music == null) return -1;
		if (!music.playing) return 0;

		@:privateAccess var buffer = music._channel?.__audioSource?.buffer;
		// Songs that are streamed don't have this
		if (buffer == null || buffer.data == null || buffer.bitsPerSample != 16) return -1;

		var bytes:Bytes = buffer.data.buffer;
		var size:Int = buffer.channels * 2;
		var at:Int = Std.int(music.time / 1000 * buffer.sampleRate) * size;
		if (at < 0 || at + WINDOW * size > buffer.data.byteLength) return 0;
		at += buffer.data.byteOffset;

		// Only keeps what's under 130 Hz
		var amount:Float = 1 - Math.exp(-2 * Math.PI * 130 * SKIP / buffer.sampleRate);
		var low:Float = 0;
		var lower:Float = 0;
		var sum:Float = 0;
		for (i in 0...Std.int(WINDOW / SKIP))
		{
			var value:Int = bytes.getUInt16(at);
			if (value > 32767) value -= 65536;
			low += (value / 32768 - low) * amount;
			lower += (low - lower) * amount;
			sum += lower * lower;
			at += size * SKIP;
		}
		return Math.sqrt(sum / (WINDOW / SKIP));
	}
}
#end
