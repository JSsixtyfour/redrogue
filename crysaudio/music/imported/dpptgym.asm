; Converted from dppt_gym.mid by the Red Rogue music test kit (pokemid v0.9, Crystal engine).
; kit-engine: crysaudio pokered-crysaudio 9753183a
; Size-optimized by tools/music_kit/song_optimize.py: same notes, lengths and
; channel state as the converted song.
Music_DpptGym::
	channel_count 3
	channel 1, Music_DpptGym_Ch1
	channel 2, Music_DpptGym_Ch2
	channel 3, Music_DpptGym_Ch3

Music_DpptGym_Ch1::
	tempo 107
	vibrato 0, 0, 0
	duty_cycle 3
	note_type 3, 9, 0
	octave 4
	note C_, 4
	octave 3
	note B_, 4
	note A#, 4
	note A_, 4
	note B_, 4
	note A#, 4
	note A_, 4
	note G#, 4
	note A#, 4
	note A_, 4
	note G#, 4
	note G_, 4
	note A_, 4
	note G#, 4
	note G_, 4
	note F#, 4
	note G#, 4
	note G_, 4
	note F#, 4
	note F_, 4
	note G_, 4
	note F#, 4
	note F_, 4
	note E_, 4
	note F#, 4
	note F_, 4
	note E_, 4
	note D#, 4
	note F_, 4
	note E_, 4
	note D#, 4
	note D_, 4
	sound_call Music_DpptGym_Sub13
	note C_, 16
	note D_, 16
	sound_call Music_DpptGym_Sub13
	octave 2
	note A#, 16
	octave 3
	note D_, 16
	octave 4
	sound_call Music_DpptGym_Sub13
	note C_, 16
	note D_, 16
	octave 3
.loop0:
	note G_, 8
	rest 16
	sound_loop 4, .loop0
	note F_, 16
	note G#, 16
.mainloop:
	note_type 12, 8, 0
	sound_call Music_DpptGym_Sub11
	note E_, 6
	volume_envelope 9, 0
	note G_, 1
	octave 4
	note C#, 1
	sound_call Music_DpptGym_Sub16
	sound_call Music_DpptGym_Sub11
	octave 4
	note C_, 10
	note_type 2, 10, 0
	note C_, 9
	volume_envelope 9, 0
	octave 3
	note A#, 3
	octave 4
	note C_, 12
	note C_, 12
	note_type 12, 9, 0
	note E_, 10
	volume_envelope 10, 0
	note C#, 3
	note C_, 3
	octave 3
	note A#, 2
	note G#, 4
	note G_, 4
	note G#, 3
	note G_, 3
	note F_, 2
	note G#, 2
	note G#, 6
	note G_, 3
	note G#, 3
	note A#, 6
	volume_envelope 9, 0
	octave 4
	note C#, 4
	note C_, 3
	note C#, 3
	note C_, 2
	note E_, 8
	volume_envelope 10, 0
	note C#, 3
	note C_, 3
	octave 3
	note A#, 2
	note_type 2, 9, 0
	note G#, 16
	octave 4
	note C_, 16
	octave 3
	note A#, 16
	note_type 6, 9, 0
	octave 4
	note C#, 11
	rest 5
	note_type 4, 9, 0
	octave 3
	note A#, 8
	octave 4
	note C_, 8
	note C#, 8
	note C_, 9
	note C#, 9
	note C_, 6
	note E_, 12
	note C#, 12
	note_type 12, 9, 0
	note C_, 8
	note C_, 8
	rest 2
	volume_envelope 8, 0
	octave 3
.loop1:
	sound_call Music_DpptGym_Sub7
	sound_loop 4, .loop1
.loop2:
	sound_call Music_DpptGym_Sub9
	rest 2
	sound_loop 3, .loop2
	sound_call Music_DpptGym_Sub9
	volume_envelope 6, 0
	note D_, 4
	rest 16
	rest 16
	rest 16
	rest 8
	volume_envelope 10, 0
	note C_, 1
	note E_, 1
	note G_, 1
	note B_, 1
	volume_envelope 9, 0
	octave 4
	sound_call Music_DpptGym_Sub18
	octave 3
	note G#, 4
	octave 4
	note C#, 4
	sound_call Music_DpptGym_Sub18
	note C#, 4
	octave 3
	note A#, 4
	octave 4
	note C_, 2
	rest 4
	volume_envelope 10, 0
	note C_, 2
	rest 4
	note C_, 2
	rest 4
	volume_envelope 9, 0
	note C_, 2
	rest 4
	note D#, 1
	note C_, 1
	octave 3
	note G#, 1
	note F_, 1
	note C_, 1
	note D#, 1
	note G#, 1
	note F_, 1
	sound_loop 0, .mainloop

Music_DpptGym_Ch2::
	vibrato 0, 0, 0
	duty_cycle 1
	note_type 3, 10, 0
.loop3:
	sound_call Music_DpptGym_Sub0
	volume_envelope 10, 0
	sound_loop 3, .loop3
	sound_call Music_DpptGym_Sub0
	octave 3
	sound_call Music_DpptGym_Sub14
	note G#, 16
	note F_, 16
	note E_, 8
	rest 16
	volume_envelope 10, 0
	note E_, 8
	rest 16
	note E_, 8
	rest 16
	note E_, 8
	rest 16
	note D_, 16
	note F_, 16
	octave 4
	sound_call Music_DpptGym_Sub14
	volume_envelope 9, 0
	note G#, 16
	note F_, 16
	sound_call Music_DpptGym_Sub14
	note D_, 16
	note F_, 16
.mainloop:
	note_type 12, 10, 0
	octave 3
	note G_, 6
	volume_envelope 9, 0
	octave 4
	note C_, 6
	octave 3
	note A#, 2
	octave 4
	note C_, 2
	volume_envelope 10, 0
	note C#, 6
	volume_envelope 9, 0
	note F_, 4
	note D#, 2
	note C#, 2
	sound_call Music_DpptGym_Sub16
	octave 3
	note C_, 6
	volume_envelope 9, 0
	octave 2
	note G_, 10
	volume_envelope 10, 0
	octave 3
	note G_, 6
	octave 4
	note C_, 6
	octave 3
	note A#, 2
	octave 4
	note C_, 2
	note C#, 6
	note F_, 4
	note D#, 2
	note C#, 2
	note F_, 2
	note E_, 6
	note G_, 10
	note G_, 12
	note G_, 4
	note G#, 3
	note G_, 3
	note F_, 2
	note C#, 16
	rest 2
	note F_, 6
	note E_, 3
	note F_, 3
	note G_, 3
	note_type 15, 10, 0
	note G_, 15
	note_type 3, 10, 0
	rest 1
	note G_, 16
	note G#, 12
	note G_, 12
	note F_, 8
	note_type 8, 10, 0
	note C#, 12
	note F_, 4
	volume_envelope 9, 0
	note D#, 4
	note C#, 4
	note_type 12, 10, 0
	note F_, 8
	note E_, 3
	note F_, 3
	note G_, 2
	note G_, 8
	volume_envelope 9, 0
	note G_, 16
.loop4:
	sound_call Music_DpptGym_Sub2
	sound_loop 4, .loop4
.loop5:
	sound_call Music_DpptGym_Sub3
	sound_loop 4, .loop5
	volume_envelope 10, 0
	octave 3
	note G_, 4
	rest 16
	rest 12
	volume_envelope 8, 0
	octave 4
	note C_, 1
	sound_call Music_DpptGym_Sub12
	volume_envelope 7, 0
.loop6:
	sound_call Music_DpptGym_Sub12
	sound_loop 3, .loop6
	volume_envelope 8, 0
	sound_call Music_DpptGym_Sub12
	volume_envelope 9, 0
	octave 3
	note G#, 1
	note G_, 1
	note D#, 1
	volume_envelope 10, 0
	octave 4
	note C_, 1
	octave 3
	note G#, 1
	note G_, 1
	note D#, 1
	volume_envelope 11, 0
	note E_, 1
	note G_, 1
	octave 4
	note C_, 1
	note D#, 1
	volume_envelope 9, 0
	sound_call Music_DpptGym_Sub15
	note C#, 4
	note F_, 4
	sound_call Music_DpptGym_Sub15
	note G#, 4
	note F_, 4
	sound_call Music_DpptGym_Sub15
	note G#, 1
	note F_, 1
	note C#, 1
	octave 3
	note A#, 1
	note F_, 1
	note G#, 1
	octave 4
	note C#, 1
	octave 3
	note A#, 1
	sound_loop 0, .mainloop

Music_DpptGym_Ch3::
	vibrato 0, 0, 0
	note_type 8, 2, 5
	octave 3
	note A#, 12
	note B_, 12
	octave 4
	note C_, 12
	note C#, 12
	octave 3
	note G_, 3
	note F_, 3
	note G_, 3
	note G#, 6
	sound_call Music_DpptGym_Sub10
	sound_call Music_DpptGym_Sub10
	note_type 3, 2, 5
	sound_call Music_DpptGym_Sub17
	note G_, 4
	note G#, 4
	note G_, 8
	note F_, 8
	note G_, 8
	note G#, 16
	sound_call Music_DpptGym_Sub17
	note G#, 8
.mainloop:
	note_type 4, 2, 5
	octave 3
	sound_call Music_DpptGym_Sub5
	note G_, 6
	sound_call Music_DpptGym_Sub5
	sound_call Music_DpptGym_Sub1
	sound_call Music_DpptGym_Sub1
	note G_, 6
.loop7:
	sound_call Music_DpptGym_Sub4
	note C#, 6
	sound_loop 3, .loop7
	sound_call Music_DpptGym_Sub4
	note C_, 6
.loop8:
	sound_call Music_DpptGym_Sub6
	sound_loop 4, .loop8
	note G_, 6
	note F_, 6
	note G_, 6
	note G#, 2
	note A#, 2
	note G#, 8
	note G_, 6
	note F_, 6
	note G#, 6
	note G_, 3
	note G_, 3
	note F_, 6
	note G_, 6
	note G#, 6
	note G_, 3
	note G_, 3
	note F_, 6
	note C#, 6
	note G#, 6
	sound_call Music_DpptGym_Sub8
	note G#, 6
	note G#, 3
	octave 4
	note C_, 3
	octave 3
	note G#, 6
	note F_, 6
	note G#, 6
	sound_call Music_DpptGym_Sub8
	note G#, 12
	note G_, 6
	note F_, 6
	note G_, 3
	note G#, 3
	sound_call Music_DpptGym_Sub8
	note G#, 12
	note G_, 6
	note F_, 6
	note G#, 6
	sound_call Music_DpptGym_Sub8
	note G#, 12
	note G_, 6
	note F_, 6
	note D_, 6
	sound_loop 0, .mainloop

Music_DpptGym_Sub0:
	octave 4
	note E_, 4
	octave 5
	note C#, 4
	note C_, 4
	volume_envelope 9, 0
	note C#, 4
	volume_envelope 10, 0
	octave 4
	note E_, 4
	octave 5
	note C#, 4
	note C_, 4
	volume_envelope 9, 0
	note C#, 4
	sound_ret

Music_DpptGym_Sub1:
	note G_, 6
	note C#, 6
	note G#, 6
	octave 4
	note C#, 6
	octave 3
	note G#, 6
	note C#, 6
	note G#, 6
	note C#, 6
	note G#, 6
	note C#, 6
	note G#, 6
	octave 4
	note C#, 6
	octave 3
	note G#, 6
	note C#, 6
	note G#, 6
	note F_, 6
	note G#, 6
	note C_, 6
	note G_, 6
	octave 4
	note C_, 6
	octave 3
	note G_, 6
	note C_, 6
	note G_, 6
	note C_, 6
	note G_, 6
	note C_, 6
	note G_, 6
	octave 4
	note C_, 6
	octave 3
	note G_, 6
	note C_, 6
	note G_, 6
	note E_, 6
	sound_ret

Music_DpptGym_Sub2:
	volume_envelope 10, 0
	octave 2
	note G_, 2
	volume_envelope 9, 0
	octave 4
	note C_, 2
	octave 2
	note G_, 2
	octave 4
	note C#, 6
	note C#, 2
	octave 3
	note A#, 2
	sound_ret

Music_DpptGym_Sub3:
	volume_envelope 10, 0
	octave 2
	note A_, 2
	volume_envelope 9, 0
	octave 4
	note D_, 2
	octave 2
	note A_, 2
	octave 4
	note D#, 6
	note D#, 2
	note C_, 2
	sound_ret

Music_DpptGym_Sub4:
	note C_, 6
	octave 4
	note C_, 6
	octave 3
	note C_, 6
	octave 4
	note C#, 6
	octave 3
	note C#, 6
	note C_, 6
	octave 2
	note A#, 6
	octave 3
	sound_ret

Music_DpptGym_Sub5:
	note C_, 6
	note G_, 6
	note C_, 6
	note G_, 6
	note C_, 6
	note G_, 6
	note C_, 6
	note G_, 6
	note C#, 6
	note G#, 6
	note C#, 6
	note G#, 6
	note C#, 6
	note G#, 6
	note C#, 6
	note G#, 6
	note C_, 6
	note G_, 6
	note C_, 6
	note G_, 6
	note C_, 6
	note G_, 6
	note C_, 6
	note G_, 6
	note C_, 6
	note G_, 6
	note C_, 6
	note G_, 6
	note C_, 6
	note G_, 6
	note C_, 6
	sound_ret

Music_DpptGym_Sub6:
	note D_, 6
	octave 4
	note D_, 6
	octave 3
	note D_, 6
	octave 4
	note D#, 6
	octave 3
	note D#, 6
	note D_, 6
	note C_, 6
	note D#, 6
	sound_ret

Music_DpptGym_Sub7:
	note G_, 2
	rest 2
	note G#, 6
	volume_envelope 9, 0
	note G#, 2
	volume_envelope 8, 0
	note F_, 2
	rest 2
	sound_ret

Music_DpptGym_Sub8:
	note G_, 6
	note F_, 6
	note G_, 6
	note G#, 12
	note G_, 6
	note F_, 6
	note G#, 6
	note G_, 6
	note F_, 6
	note G_, 6
	sound_ret

Music_DpptGym_Sub9:
	note A_, 2
	rest 2
	note A#, 6
	volume_envelope 9, 0
	note A#, 2
	volume_envelope 8, 0
	note G_, 2
	sound_ret

Music_DpptGym_Sub10:
	note G_, 3
	note F_, 3
	note G#, 3
	note G_, 3
	note F_, 3
	note G_, 3
	note G#, 6
	note G_, 3
	note F_, 3
	note G#, 3
	note G_, 3
	note F_, 3
	note G_, 3
	note G#, 1
	note A#, 1
	note G#, 4
	sound_ret

Music_DpptGym_Sub11:
	octave 3
	note C_, 6
	volume_envelope 9, 0
	note G_, 6
	note F_, 2
	note G_, 2
	volume_envelope 10, 0
	note G#, 6
	note G#, 4
	note G_, 2
	note F_, 2
	note G#, 2
	note G_, 6
	sound_ret

Music_DpptGym_Sub12:
	octave 3
	note G#, 1
	note G_, 1
	note D#, 1
	octave 4
	note C_, 1
	sound_ret

Music_DpptGym_Sub13:
	note C_, 8
	rest 16
	note C_, 8
	rest 16
	note C_, 8
	rest 16
	note C_, 8
	rest 16
	sound_ret

Music_DpptGym_Sub14:
	note E_, 8
	rest 16
	note E_, 8
	rest 16
	note E_, 8
	rest 16
	note E_, 8
	rest 16
	sound_ret

Music_DpptGym_Sub15:
	note E_, 2
	rest 4
	note E_, 2
	rest 4
	note E_, 2
	rest 4
	note E_, 2
	rest 4
	sound_ret

Music_DpptGym_Sub16:
	note F_, 2
	volume_envelope 10, 0
	note E_, 6
	volume_envelope 9, 0
	note C_, 10
	volume_envelope 10, 0
	sound_ret

Music_DpptGym_Sub17:
	note G_, 8
	note F_, 8
	note G#, 8
	note G_, 8
	note F_, 8
	note G_, 8
	note G#, 16
	note G_, 8
	note F_, 8
	sound_ret

Music_DpptGym_Sub18:
	note C_, 2
	rest 4
	note C_, 2
	rest 4
	note C_, 2
	rest 4
	note C_, 2
	rest 4
	sound_ret
