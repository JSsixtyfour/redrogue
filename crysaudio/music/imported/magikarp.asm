; Converted from magikarp.mid by the Red Rogue music test kit (pokemid v0.9, Crystal engine).
; kit-engine: crysaudio pokered-crysaudio 9753183a
Music_Magikarp::
	channel_count 3
	channel 1, Music_Magikarp_Ch1
	channel 2, Music_Magikarp_Ch2
	channel 3, Music_Magikarp_Ch3

Music_Magikarp_Ch1::
	tempo 114
	vibrato 0, 0, 0
	duty_cycle 3
	note_type 12, 12, 0
	octave 4
	note E_, 8
	note F#, 4
	note G#, 4
	note A_, 2
	octave 3
	note C_, 2
	rest 2
	note C_, 2
	rest 2
	note C_, 2
	rest 2
	note C_, 2
.loop:
	note_type 12, 0, 0
	rest 2
	note_type 12, 13, 0
	sound_call .loop_sub_0
	note_type 12, 12, 0
	sound_call .loop_sub_1
	rest 2
	sound_call .loop_sub_0
	sound_call .loop_sub_1
	sound_loop 0, .loop
.loop_sub_0:
	octave 2
	note B_, 2
	rest 2
	note B_, 2
	rest 2
	note B_, 2
	rest 2
	note B_, 2
	rest 2
	sound_ret
.loop_sub_1:
	octave 3
	note C_, 2
	rest 2
	note C_, 2
	rest 2
	note C_, 2
	rest 2
	note C_, 2
	sound_ret

Music_Magikarp_Ch2::
	vibrato 0, 0, 0
	duty_cycle 2
	note_type 12, 12, 0
	octave 3
	note E_, 8
	note D_, 4
	octave 2
	note B_, 4
	octave 4
	note E_, 1
	note D#, 1
	note D_, 1
	note C#, 1
	note C_, 1
	octave 3
	note B_, 1
	note A#, 1
	note A_, 1
	note A_, 1
	octave 4
	note C_, 1
	note E_, 1
	note A_, 1
	note G_, 1
	note F#, 1
	note F_, 1
	note F#, 1
.loop:
	note G_, 1
	note F#, 1
	note F_, 1
	note F#, 1
	note F_, 1
	note E_, 1
	note D#, 1
	note D_, 1
	note D_, 1
	note D#, 1
	note D_, 1
	note C#, 1
	note D_, 1
	note C#, 1
	note C_, 1
	octave 3
	note B_, 1
	note A_, 1
	note B_, 1
	octave 4
	note C_, 1
	octave 3
	note A_, 1
	note B_, 1
	octave 4
	note C_, 1
	note D_, 1
	note C_, 1
	note D_, 1
	note E_, 1
	note F#, 1
	note G_, 1
	note A_, 1
	note G_, 1
	note F#, 1
	note A_, 1
	note B_, 1
	note A#, 1
	note A_, 1
	note B_, 1
	note A#, 1
	note A_, 1
	note B_, 1
	note A#, 1
	note B_, 1
	note A#, 1
	note A_, 1
	note G#, 1
	note G_, 1
	note F#, 1
	note E_, 1
	note D_, 1
	note E_, 1
	note D#, 1
	note D_, 1
	note C#, 1
	note C_, 1
	octave 3
	note B_, 1
	note A#, 1
	note A_, 1
	note A_, 1
	octave 4
	note C_, 1
	note E_, 1
	note A_, 1
	note G_, 1
	note F#, 1
	note F_, 1
	note F#, 1
	sound_loop 0, .loop

Music_Magikarp_Ch3::
	vibrato 0, 0, 0
	note_type 12, 1, 6
	octave 3
	note E_, 4
	note D_, 4
	note C_, 4
	octave 2
	note B_, 4
	note A_, 2
	octave 4
	note E_, 2
	octave 3
	note C_, 2
	octave 4
	note E_, 2
	octave 3
	note E_, 2
	octave 4
	note E_, 2
	octave 3
	note D#, 2
	octave 4
	note E_, 2
.loop:
	octave 3
	note D_, 2
	octave 4
	note D_, 2
	octave 3
	note A_, 2
	octave 4
	note D_, 2
	octave 3
	note G_, 2
	octave 4
	note D_, 2
	octave 3
	note F#, 2
	octave 4
	note D_, 2
	octave 3
	note E_, 2
	octave 4
	note E_, 2
	octave 3
	note D_, 2
	sound_call .loop_sub_0
	note D_, 2
	octave 4
	note D_, 2
	octave 2
	note F#, 2
	octave 4
	note D_, 2
	octave 2
	note G_, 2
	octave 4
	note D_, 2
	octave 2
	note G#, 2
	octave 4
	note D_, 2
	octave 2
	note A_, 2
	sound_call .loop_sub_0
	note D#, 2
	octave 4
	note E_, 2
	sound_loop 0, .loop
.loop_sub_0:
	octave 4
	note E_, 2
	octave 3
	note C_, 2
	octave 4
	note E_, 2
	octave 3
	note E_, 2
	octave 4
	note E_, 2
	octave 3
	sound_ret
