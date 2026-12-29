; Converted from magikarp.mid by the Red Rogue music test kit (pokemid v0.9, Crystal engine).
; kit-engine: crysaudio pokered-crysaudio 9753183a
; Size-optimized by tools/music_kit/song_optimize.py: same notes, lengths and
; channel state as the converted song.
Music_Magikarp::
	channel_count 3
	channel 1, Music_Magikarp_Ch1
	channel 2, Music_Magikarp_Ch2
	channel 3, Music_Magikarp_Ch3

Music_Magikarp_Ch1::
	tempo 114
	vibrato 0, 0, 0
	duty_cycle 3
	note_type 6, 12, 0
	octave 4
	note E_, 16
	note F#, 8
	note G#, 8
.mainloop:
	note_type 12, 12, 0
	octave 4
	note A_, 2
	sound_call Music_Magikarp_Sub2
	volume_envelope 11, 0
	note B_, 2
	rest 2
	volume_envelope 12, 0
.loop0:
	sound_call Music_Magikarp_Sub2
	note B_, 2
	rest 2
	sound_loop 2, .loop0
	sound_call Music_Magikarp_Sub2
	note B_, 2
	rest 16
	rest 12
	octave 3
	note F#, 2
	note A_, 2
	octave 4
	note D_, 1
	note C#, 1
	note D_, 4
	octave 3
	note A_, 1
	note G#, 1
	note A_, 4
	note F#, 1
	note F_, 1
	note F#, 6
	note F#, 4
	note A_, 4
	octave 4
	note D_, 4
	note E_, 1
	note D#, 1
	note E_, 4
	octave 3
	note B_, 1
	note A_, 1
	note B_, 4
	note G_, 1
	note F#, 1
	note G_, 2
	octave 4
	note C#, 2
	octave 3
	note B_, 2
	note A_, 2
	note G_, 2
	note F#, 2
	note E_, 2
	note D_, 2
	note E_, 2
	note D_, 2
	note F#, 2
	rest 2
	note F#, 2
	note D_, 2
	note E_, 2
	rest 2
	note F#, 2
	note D_, 2
	note F#, 2
	rest 2
	note F#, 2
	note G_, 2
	note F#, 2
	rest 2
	note F#, 2
	rest 2
	note E_, 2
	rest 2
	note E_, 2
	rest 2
	octave 2
	note B_, 2
	rest 2
	octave 3
	note D_, 1
	note E_, 1
	note F#, 2
	note E_, 2
	note D_, 2
	note E_, 4
	note E_, 2
	note D_, 2
	note E_, 2
	note F#, 2
	note A_, 2
	rest 2
	note A_, 1
	note G_, 1
	note A_, 2
	note D_, 2
	rest 2
	note D_, 2
	note G_, 2
	note B_, 2
	note F#, 2
	note G_, 2
	rest 2
	note F#, 2
	octave 2
	note B_, 2
	rest 8
	octave 3
	note A_, 1
	note G_, 1
	note A_, 2
	note G_, 4
	note G_, 1
	note F#, 1
	note G_, 2
	note F#, 4
	note F#, 1
	note E_, 1
	note F#, 2
	note E_, 2
	octave 4
	note C#, 1
	note C_, 1
	octave 3
	note B_, 1
	note A#, 1
	note A_, 4
	rest 12
	volume_envelope 5, 0
	octave 4
	note E_, 8
	volume_envelope 9, 0
	note D_, 4
	volume_envelope 7, 0
	octave 3
	note B_, 4
	sound_loop 0, .mainloop

Music_Magikarp_Ch2::
	vibrato 0, 0, 0
	duty_cycle 2
	note_type 6, 12, 0
	octave 3
	note E_, 16
	note D_, 8
	octave 2
	note B_, 8
.mainloop:
	note_type 12, 12, 0
	octave 4
	sound_call Music_Magikarp_Sub0
	sound_call Music_Magikarp_Sub0
	note A_, 2
	duty_cycle 1
	octave 3
.loop1:
	note C_, 2
	rest 2
	sound_loop 4, .loop1
	note C#, 2
	rest 2
	note C#, 2
	rest 2
	note A_, 2
	octave 4
	note D_, 2
	note E_, 2
	volume_envelope 10, 0
	note F#, 1
	note F_, 1
	note F#, 14
	rest 4
	note D_, 4
	note F#, 4
	note A_, 4
	note B_, 16
	note G_, 4
	note F#, 4
	note E_, 4
	note D_, 4
	octave 3
	note A_, 6
	octave 4
	note D_, 2
	octave 3
	note A_, 6
	octave 4
	note D_, 2
	note F#, 6
	note A_, 2
	note F#, 6
	note A_, 2
	octave 3
	note B_, 4
	note G_, 4
	note B_, 4
	octave 4
	note C#, 4
	note D_, 2
	note C#, 2
	octave 3
	note B_, 2
	octave 4
	note C#, 4
	note C#, 2
	octave 3
	note B_, 2
	note A_, 2
	octave 4
	note D_, 2
.loop2:
	note F#, 2
	rest 2
	sound_loop 4, .loop2
	note G_, 2
	rest 2
	note G_, 2
	note F#, 1
	note F#, 1
	note G_, 6
	note A_, 1
	note G#, 1
	note A_, 14
	note A_, 12
	note A_, 1
	note G#, 1
	note G_, 1
	note F#, 1
	note D_, 4
	rest 12
	duty_cycle 2
	note E_, 8
	note F#, 4
	note G#, 4
	sound_loop 0, .mainloop

Music_Magikarp_Ch3::
	vibrato 0, 0, 0
	note_type 3, 1, 6
	octave 3
	note E_, 16
	note D_, 16
	note C_, 16
	octave 2
	note B_, 16
.mainloop:
	note_type 2, 1, 6
	sound_call Music_Magikarp_Sub1
	sound_call Music_Magikarp_Sub1
.loop3:
	sound_call Music_Magikarp_Sub4
	sound_loop 4, .loop3
	octave 3
	sound_call Music_Magikarp_Sub3
	note D_, 12
	note A_, 12
	volume_envelope 2, 6
	note D_, 12
	volume_envelope 1, 6
	note A_, 12
	note D_, 12
	note A_, 12
	note D_, 12
	note A_, 12
	sound_call Music_Magikarp_Sub6
	sound_call Music_Magikarp_Sub6
	sound_call Music_Magikarp_Sub3
	sound_call Music_Magikarp_Sub3
	sound_call Music_Magikarp_Sub6
	note E_, 12
	note A_, 12
	note E_, 12
	note A_, 12
	note E_, 12
	note A_, 12
	note E_, 12
	octave 4
	note C#, 12
	octave 3
	sound_call Music_Magikarp_Sub3
.loop4:
	note E_, 12
	note B_, 12
	sound_loop 4, .loop4
.loop5:
	sound_call Music_Magikarp_Sub5
	sound_loop 4, .loop5
	sound_call Music_Magikarp_Sub3
	note E_, 12
	octave 4
	note E_, 12
	octave 3
	note D_, 12
	octave 4
	note D_, 12
	octave 3
	note C_, 12
	octave 4
	note C_, 12
	octave 2
	note B_, 12
	octave 3
	note B_, 12
	sound_loop 0, .mainloop

Music_Magikarp_Sub0:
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
	sound_ret

Music_Magikarp_Sub1:
	octave 2
	note A_, 12
	octave 4
	note E_, 12
	octave 3
	note C_, 12
	octave 4
	note E_, 12
	octave 3
	note E_, 12
	octave 4
	note E_, 12
	octave 3
	note D#, 12
	octave 4
	note E_, 12
	octave 3
	note D_, 12
	octave 4
	note D_, 12
	octave 3
	note A_, 12
	octave 4
	note D_, 12
	octave 3
	note G_, 12
	octave 4
	note D_, 12
	octave 3
	note F#, 12
	octave 4
	note D_, 12
	octave 3
	note E_, 12
	octave 4
	note E_, 12
	octave 3
	note D_, 12
	octave 4
	note E_, 12
	octave 3
	note C_, 12
	octave 4
	note E_, 12
	octave 3
	note E_, 12
	octave 4
	note E_, 12
	octave 3
	note D_, 12
	octave 4
	note D_, 12
	octave 2
	note F#, 12
	octave 4
	note D_, 12
	octave 2
	note G_, 12
	octave 4
	note D_, 12
	octave 2
	note G#, 12
	octave 4
	note D_, 12
	sound_ret

Music_Magikarp_Sub2:
	octave 3
	note C_, 2
	rest 2
	note C_, 2
	rest 2
	note C_, 2
	rest 2
	note C_, 2
	rest 2
	octave 2
	note B_, 2
	rest 2
	note B_, 2
	rest 2
	note B_, 2
	rest 2
	sound_ret

Music_Magikarp_Sub3:
	note D_, 12
	note A_, 12
	note D_, 12
	note A_, 12
	note D_, 12
	note A_, 12
	note D_, 12
	note A_, 12
	sound_ret

Music_Magikarp_Sub4:
	octave 3
	note A_, 12
	octave 4
	note E_, 12
	octave 3
	note A_, 12
	octave 4
	note E_, 12
	sound_ret

Music_Magikarp_Sub5:
	note A_, 12
	octave 4
	note C#, 12
	octave 3
	note A_, 12
	octave 4
	note C#, 12
	octave 3
	sound_ret

Music_Magikarp_Sub6:
	note E_, 12
	note G_, 12
	note E_, 12
	note G_, 12
	note E_, 12
	note G_, 12
	note E_, 12
	note G_, 12
	sound_ret
