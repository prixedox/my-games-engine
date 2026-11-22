extends GutTest


## Pitch in Hz from the zero crossings of `samples` (two per cycle).
func _pitch(samples: PackedFloat32Array) -> float:
	var crossings := 0
	for i in range(1, samples.size()):
		if (samples[i - 1] < 0.0) != (samples[i] < 0.0):
			crossings += 1
	return crossings / 2.0 / (samples.size() / float(Synth.RATE))


func test_same_seed_same_samples() -> void:
	for name in SoundGen.NAMES:
		assert_eq(SoundGen.make(name, 5), SoundGen.make(name, 5), "sound %s" % name)


func test_different_seed_differs() -> void:
	assert_ne(SoundGen.make(&"shot_pistol", 1), SoundGen.make(&"shot_pistol", 2))
	assert_ne(SoundGen.make(&"step_asphalt", 1), SoundGen.make(&"step_asphalt", 2))


func test_every_sound_is_audible_and_never_clips() -> void:
	for name in SoundGen.NAMES:
		var s := SoundGen.make(name, SoundBank.SEED)
		assert_gt(s.size(), Synth.frames(0.04), "sound %s has length" % name)
		var peak := 0.0
		for v in s:
			peak = maxf(peak, absf(v))
		assert_between(peak, 0.2, 0.96, "sound %s peak" % name)


func test_unknown_sound_is_an_error() -> void:
	assert_eq(SoundGen.make(&"kazoo", 1).size(), 0)
	assert_push_error("unknown sound 'kazoo'")


func test_siren_alternates_low_and_high() -> void:
	assert_eq(SoundGen.siren_hz(0.25), SoundGen.SIREN_LOW_HZ)
	assert_eq(SoundGen.siren_hz(0.75), SoundGen.SIREN_HIGH_HZ)
	var s := SoundGen.make(&"siren", 0)
	var half := s.size() / 2
	# Away from the glides, where the zero crossings count one tone each.
	var low := _pitch(s.slice(Synth.frames(0.05), half - Synth.frames(0.05)))
	var high := _pitch(s.slice(half + Synth.frames(0.05), s.size() - Synth.frames(0.05)))
	assert_almost_eq(low, SoundGen.SIREN_LOW_HZ, 15.0, "first half is the low tone")
	assert_almost_eq(high, SoundGen.SIREN_HIGH_HZ, 15.0, "second half is the high tone")


func test_loops_are_marked_and_one_shots_are_not() -> void:
	assert_eq(Synth.to_stream(SoundGen.make(&"siren", 0), true).loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_eq(SoundBank.stream(&"engine_two").loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_eq(SoundBank.stream(&"shot_vosa").loop_mode, AudioStreamWAV.LOOP_DISABLED)


func test_engine_loop_is_a_whole_number_of_pulses() -> void:
	assert_eq(SoundGen.make(&"engine_four", 0).size() % int(Synth.RATE / SoundGen.FOUR_FIRE_HZ), 0)
	assert_eq(SoundGen.make(&"engine_two", 0).size() % int(Synth.RATE / SoundGen.TWO_FIRE_HZ), 0)


func _peak(samples: PackedFloat32Array) -> float:
	var top := 0.0
	# Past the filter's settling time.
	for i in range(samples.size() / 2, samples.size()):
		top = maxf(top, absf(samples[i]))
	return top


func test_filters_pass_and_stop_the_right_band() -> void:
	var low := Synth.sine(Synth.steady(0.5, 50.0))
	var high := Synth.sine(Synth.steady(0.5, 5000.0))
	assert_gt(_peak(Synth.lowpass(low, 300.0)), 0.9, "lowpass keeps the bass")
	assert_lt(_peak(Synth.lowpass(high, 300.0)), 0.1, "lowpass stops the treble")
	assert_lt(_peak(Synth.highpass(low, 2000.0)), 0.1, "highpass stops the bass")
	assert_gt(_peak(Synth.highpass(high, 300.0)), 0.9, "highpass keeps the treble")


func test_stream_holds_the_samples_as_16_bit() -> void:
	var s := PackedFloat32Array([0.0, 0.5, -1.0, 2.0])
	var wav := Synth.to_stream(s, false)
	assert_eq(wav.format, AudioStreamWAV.FORMAT_16_BITS)
	assert_eq(wav.mix_rate, Synth.RATE)
	assert_eq(wav.data.decode_s16(2), 16383)
	assert_eq(wav.data.decode_s16(4), -32767)
	assert_eq(wav.data.decode_s16(6), 32767, "out-of-range samples are clamped, not wrapped")
