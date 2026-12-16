; Converted from poke_cup.mid by the Red Rogue music test kit (pokemid v0.9, Crystal engine).
; kit-engine: crysaudio pokered-crysaudio 9753183a
; Size-optimized by tools/music_kit/song_optimize.py: same notes, lengths and
; channel state as the converted song.
Music_PokeCupBattle::
	channel_count 3
	channel 1, Music_PokeCupBattle_Ch1
	channel 2, Music_PokeCupBattle_Ch2
	channel 3, Music_PokeCupBattle_Ch3

Music_PokeCupBattle_Ch1::
	tempo 110
	vibrato 0, 0, 0
	duty_cycle 2
	note_type 1, 11, 0
	octave 3
	note E_, 9
	note F_, 6
	note F#, 9
	note_type 12, 12, 0
	note A#, 14
	volume_envelope 13, 0
	note G_, 1
	note F#, 1
	note F_, 1
	note E_, 1
	note F_, 1
	note E_, 1
	note D#, 1
	note D_, 1
	note E_, 1
	note D#, 1
	note D_, 1
	note C#, 1
	note D#, 1
	note D_, 1
	note C#, 1
	note C_, 1
.mainloop:
	note_type 6, 11, 0
	octave 3
.loop0:
	sound_call Music_PokeCupBattle_Sub0
	sound_loop 5, .loop0
	note E_, 2
	note F#, 2
	note G_, 2
	note F#, 2
	note E_, 2
	note F#, 2
	note G_, 2
	volume_envelope 12, 0
	note F#, 2
	volume_envelope 10, 0
	note E_, 8
	sound_call Music_PokeCupBattle_Sub12
	note E_, 8
	note F#, 8
	note D#, 8
	note E_, 8
	volume_envelope 9, 0
	sound_call Music_PokeCupBattle_Sub12
	volume_envelope 10, 0
	note E_, 8
	note F#, 8
	note D#, 8
	duty_cycle 1
	volume_envelope 9, 0
	note E_, 8
	rest 4
	sound_call Music_PokeCupBattle_Sub15
	volume_envelope 11, 0
	note E_, 4
	octave 3
	note G_, 2
	note F#, 2
	note E_, 2
	note F#, 2
	note E_, 8
	rest 4
	volume_envelope 10, 0
	octave 2
	note E_, 4
	rest 4
	note E_, 4
	note A_, 8
	octave 3
	note B_, 8
	note A#, 8
	note G_, 8
	volume_envelope 11, 0
	note A_, 2
	note G_, 2
	note E_, 2
	note A_, 2
	note E_, 8
	rest 4
	volume_envelope 10, 0
	sound_call Music_PokeCupBattle_Sub15
	note E_, 4
	volume_envelope 11, 0
	octave 3
	note A_, 2
	note G_, 2
	note E_, 2
	note A_, 2
	note E_, 8
	rest 4
	octave 2
	note E_, 4
	rest 4
	note E_, 4
	note A_, 8
	note B_, 4
	volume_envelope 10, 0
	octave 3
	note E_, 8
	note D#, 8
	note C_, 8
	octave 2
	note B_, 8
	octave 3
	note C_, 8
	octave 2
	note B_, 8
	note G_, 8
	note F#, 4
	sound_call Music_PokeCupBattle_Sub18
	duty_cycle 2
	sound_call Music_PokeCupBattle_Sub2
	note G_, 4
	sound_call Music_PokeCupBattle_Sub2
	note G#, 4
	sound_call Music_PokeCupBattle_Sub2
	note A_, 4
	sound_call Music_PokeCupBattle_Sub2
	note D#, 4
	sound_call Music_PokeCupBattle_Sub2
	note E_, 4
	sound_call Music_PokeCupBattle_Sub10
	octave 2
	note G_, 4
	sound_call Music_PokeCupBattle_Sub10
	octave 2
	note F#, 4
	sound_call Music_PokeCupBattle_Sub10
	octave 2
	note A_, 4
	sound_call Music_PokeCupBattle_Sub18
	sound_call Music_PokeCupBattle_Sub2
	note G_, 4
	sound_call Music_PokeCupBattle_Sub2
	note G#, 4
	sound_call Music_PokeCupBattle_Sub2
	note A_, 4
	sound_call Music_PokeCupBattle_Sub2
	note A#, 4
	sound_call Music_PokeCupBattle_Sub2
	note B_, 4
	volume_envelope 14, 0
	octave 4
	note E_, 4
	volume_envelope 9, 0
	octave 3
	note C_, 4
	sound_call Music_PokeCupBattle_Sub10
	octave 3
	note D_, 4
	sound_call Music_PokeCupBattle_Sub10
	octave 3
	note D#, 4
.loop1:
	sound_call Music_PokeCupBattle_Sub7
	sound_loop 4, .loop1
	sound_loop 0, .mainloop

Music_PokeCupBattle_Ch2::
	vibrato 0, 0, 0
	duty_cycle 1
	note_type 1, 12, 0
	octave 3
	note E_, 9
	note F_, 6
	note F#, 9
	note_type 12, 12, 0
	note G_, 14
	note F#, 8
	note F_, 8
.mainloop:
	note_type 6, 12, 0
	octave 3
	sound_call Music_PokeCupBattle_Sub13
	note B_, 4
	volume_envelope 8, 0
	note B_, 4
	volume_envelope 12, 0
	note A#, 4
	volume_envelope 7, 0
	note A#, 4
	volume_envelope 12, 0
	sound_call Music_PokeCupBattle_Sub11
	volume_envelope 7, 0
	note G#, 4
	volume_envelope 12, 0
	note G_, 4
	volume_envelope 8, 0
	note G_, 4
	sound_call Music_PokeCupBattle_Sub6
	sound_call Music_PokeCupBattle_Sub13
	note D#, 4
	volume_envelope 7, 0
	note D#, 4
	volume_envelope 12, 0
	note A_, 4
	volume_envelope 8, 0
	sound_call Music_PokeCupBattle_Sub16
	sound_call Music_PokeCupBattle_Sub13
	note F#, 4
	volume_envelope 8, 0
	note F#, 4
	volume_envelope 12, 0
	note D#, 4
	volume_envelope 7, 0
	note D#, 4
	volume_envelope 12, 0
	note E_, 4
	volume_envelope 8, 0
	note E_, 4
	sound_call Music_PokeCupBattle_Sub6
	sound_call Music_PokeCupBattle_Sub11
	volume_envelope 8, 0
	note G#, 4
	volume_envelope 12, 0
	note G_, 4
	volume_envelope 7, 0
	note G_, 4
	sound_call Music_PokeCupBattle_Sub6
	sound_call Music_PokeCupBattle_Sub13
	note D#, 4
	volume_envelope 8, 0
	note D#, 4
	volume_envelope 12, 0
	note A_, 4
	volume_envelope 7, 0
	sound_call Music_PokeCupBattle_Sub16
	note E_, 4
	volume_envelope 7, 0
	note E_, 4
	volume_envelope 12, 0
	note F#, 4
	volume_envelope 7, 0
	note F#, 4
	volume_envelope 8, 0
	note D#, 4
	volume_envelope 6, 0
	note D#, 4
	volume_envelope 11, 0
	note E_, 2
	rest 2
	note E_, 2
	sound_call Music_PokeCupBattle_Sub17
	octave 4
	note D_, 2
	rest 2
	note D_, 2
	rest 2
	note C#, 2
	rest 2
	note C#, 2
	rest 2
	octave 3
	note G#, 2
	rest 2
	note G#, 2
	rest 2
	note G_, 2
	rest 2
	note G_, 2
	sound_call Music_PokeCupBattle_Sub17
	note E_, 2
	rest 2
	note E_, 2
	rest 2
	note D#, 2
	rest 2
	note D#, 2
	rest 2
	note A_, 2
	rest 2
	note A_, 2
	rest 2
	note G#, 2
	rest 2
	note G#, 2
	rest 2
	note E_, 2
	rest 2
	note E_, 2
	rest 2
	note F#, 2
	rest 2
	note F#, 2
	rest 2
	note D#, 2
	rest 2
	note D#, 2
	rest 2
	volume_envelope 10, 0
	sound_call Music_PokeCupBattle_Sub14
	note B_, 4
	octave 4
	note E_, 4
	octave 3
	note A#, 4
	octave 4
	note E_, 4
	note D_, 4
	note E_, 4
	note C#, 4
	note E_, 4
	octave 3
	note G#, 4
	octave 4
	note E_, 4
	octave 3
	note G_, 4
	octave 4
	note E_, 4
	octave 3
	note B_, 4
	octave 4
	note E_, 4
	octave 3
	note A#, 4
	sound_call Music_PokeCupBattle_Sub14
	note D#, 4
	octave 4
	note E_, 4
	octave 3
	note A_, 4
	octave 4
	note E_, 4
	octave 3
	note G#, 4
	sound_call Music_PokeCupBattle_Sub14
	note F#, 4
	octave 4
	note E_, 4
	octave 3
	note D#, 4
	duty_cycle 2
	volume_envelope 12, 0
	octave 2
.loop2:
	sound_call Music_PokeCupBattle_Sub8
	note C_, 2
	octave 2
	note B_, 2
	note F#, 4
	sound_loop 2, .loop2
	note E_, 4
	note F_, 4
	note G_, 4
	note A_, 4
	note A#, 4
	note B_, 4
	note E_, 2
	note F#, 2
	note G_, 2
	note A_, 2
	note B_, 4
	octave 3
	note E_, 8
	note D#, 8
	note C_, 8
	octave 2
	note B_, 4
.loop3:
	sound_call Music_PokeCupBattle_Sub8
	note C#, 2
	note D_, 2
	octave 2
	note A_, 4
	sound_loop 2, .loop3
	sound_call Music_PokeCupBattle_Sub8
	note C#, 2
	note D_, 2
	octave 2
	note G_, 2
	note A_, 2
	volume_envelope 13, 0
	octave 3
	note B_, 8
	volume_envelope 12, 0
	note A#, 8
	volume_envelope 11, 0
	note G_, 8
	volume_envelope 10, 0
	note F#, 8
	volume_envelope 12, 0
	note G_, 8
	volume_envelope 10, 0
	note F#, 8
	note E_, 8
	volume_envelope 9, 0
	note D#, 8
	volume_envelope 10, 0
	note E_, 16
	note F_, 16
	note F#, 16
	note G_, 16
	duty_cycle 1
	octave 2
	note G_, 2
	rest 2
	note G_, 2
	rest 2
	volume_envelope 11, 0
	note G#, 2
	rest 2
	note G#, 2
	rest 2
	note A_, 2
	rest 2
	note A_, 2
	rest 2
	volume_envelope 12, 0
	note D#, 2
	rest 2
	note D#, 2
	rest 2
	note E_, 2
	rest 2
	note E_, 2
	rest 2
	volume_envelope 13, 0
	note G_, 2
	rest 2
	note G_, 2
	rest 2
	note F#, 2
	rest 2
	note F#, 2
	rest 2
	volume_envelope 14, 0
	note A_, 2
	rest 2
	note A_, 2
	rest 2
	volume_envelope 10, 0
	octave 3
	note E_, 16
	note F_, 16
	note F#, 16
	note G_, 16
	volume_envelope 9, 0
	octave 2
	note G_, 2
	rest 2
	volume_envelope 10, 0
	note G_, 2
	rest 2
	note G#, 2
	rest 2
	note G#, 2
	rest 2
	volume_envelope 11, 0
	note A_, 2
	rest 2
	note A_, 2
	rest 2
	note A#, 2
	rest 2
	note A#, 2
	rest 2
	note B_, 2
	rest 2
	note B_, 2
	rest 2
	volume_envelope 13, 0
	octave 3
	note C_, 2
	rest 2
	note C_, 2
	rest 2
	note D_, 2
	rest 2
	note D_, 2
	rest 2
	note D#, 2
	rest 2
	note D#, 2
	rest 2
	volume_envelope 12, 0
	note E_, 16
	note F_, 16
	note F#, 16
	note G_, 16
	volume_envelope 10, 0
	sound_call Music_PokeCupBattle_Sub0
	note E_, 2
	note F#, 2
	volume_envelope 12, 0
	octave 2
	note A#, 12
	octave 3
	note E_, 16
	note F_, 16
	note F#, 16
	note G_, 16
	volume_envelope 10, 0
	sound_call Music_PokeCupBattle_Sub0
	note E_, 2
	note F#, 2
	volume_envelope 12, 0
	octave 2
	note A#, 12
	sound_loop 0, .mainloop

Music_PokeCupBattle_Ch3::
	vibrato 0, 0, 0
	note_type 1, 1, 3
	octave 3
	note E_, 9
	note F_, 6
	note F#, 9
	note_type 12, 1, 3
	note G_, 14
	note_type 3, 1, 3
	note C_, 15
	rest 1
	note C#, 15
	rest 1
	note D_, 15
	rest 1
	note D#, 15
	rest 1
.mainloop:
	note_type 3, 1, 3
	octave 3
	note E_, 15
	rest 1
	sound_call Music_PokeCupBattle_Sub1
	sound_call Music_PokeCupBattle_Sub1
	note F#, 5
	rest 3
	note F#, 5
	rest 3
	note G_, 5
	rest 3
	note G_, 5
	rest 3
	note D_, 5
	rest 3
	note D_, 5
	rest 3
	note D#, 5
	rest 3
	note D#, 5
	rest 3
	note E_, 5
	rest 3
	note E_, 5
	rest 3
	note F_, 5
	rest 3
	note F_, 5
	rest 3
	note F#, 5
	rest 3
	note F#, 5
	rest 3
	sound_call Music_PokeCupBattle_Sub4
	note B_, 6
	rest 2
	note B_, 6
	rest 2
	note F#, 6
	rest 2
	note F#, 6
	rest 2
	note G_, 6
	rest 2
	note G_, 6
	rest 2
	note D_, 6
	rest 2
	note D_, 6
	rest 2
	note D#, 6
	rest 2
	note D#, 6
	rest 2
	note E_, 6
	rest 2
	note E_, 6
	rest 2
	note F_, 6
	rest 2
	note F_, 6
	rest 2
	note F#, 6
	rest 2
	note F#, 6
	rest 2
	sound_call Music_PokeCupBattle_Sub4
	sound_call Music_PokeCupBattle_Sub19
	note E_, 8
	sound_call Music_PokeCupBattle_Sub9
	sound_call Music_PokeCupBattle_Sub19
	rest 8
	sound_call Music_PokeCupBattle_Sub9
	note E_, 16
	note D#, 16
	note C_, 16
	octave 2
	note B_, 16
	note_type 6, 1, 3
	octave 3
	sound_call Music_PokeCupBattle_Sub5
	note E_, 3
	rest 1
	note E_, 3
	rest 1
	note F#, 3
	rest 1
	note F#, 3
	rest 1
	octave 3
	note D#, 3
	rest 1
	note D#, 3
	rest 1
	sound_call Music_PokeCupBattle_Sub5
	note D#, 3
	rest 1
	note D#, 3
	rest 1
	note D_, 3
	rest 1
	note D_, 3
	rest 1
	octave 3
	note D_, 3
	rest 1
	octave 2
	note D_, 3
	rest 1
	sound_call Music_PokeCupBattle_Sub3
	octave 2
	sound_call Music_PokeCupBattle_Sub3
	sound_loop 0, .mainloop

Music_PokeCupBattle_Sub0:
	note E_, 2
	note F#, 2
	note G_, 2
	note F#, 2
	note E_, 2
	note F#, 2
	note G_, 2
	note F#, 2
	note E_, 2
	note F#, 2
	note G_, 2
	note F#, 2
	note E_, 2
	note F#, 2
	note G_, 2
	note F#, 2
	note E_, 2
	note F#, 2
	note G_, 2
	note F#, 2
	note E_, 2
	note F#, 2
	note G_, 2
	note F#, 2
	sound_ret

Music_PokeCupBattle_Sub1:
	note B_, 4
	rest 4
	note B_, 4
	rest 4
	note F#, 4
	rest 4
	note F#, 4
	rest 4
	note G_, 4
	rest 4
	note G_, 4
	rest 4
	note D_, 4
	rest 4
	note D_, 4
	rest 4
	note D#, 4
	rest 4
	note D#, 4
	rest 4
	note E_, 4
	rest 4
	note E_, 4
	rest 4
	note F_, 4
	rest 4
	note F_, 4
	rest 4
	note F#, 4
	rest 4
	note F#, 4
	rest 4
	note G_, 4
	rest 4
	note G_, 4
	rest 4
	note G#, 4
	rest 4
	note G#, 4
	rest 4
	note A_, 4
	rest 4
	note A_, 4
	rest 4
	note D#, 4
	rest 4
	note D#, 4
	rest 4
	note E_, 4
	rest 4
	note E_, 4
	rest 4
	note G_, 4
	rest 4
	note G_, 4
	rest 4
	note F#, 4
	rest 4
	note F#, 4
	rest 4
	note A_, 4
	rest 4
	note A_, 4
	rest 4
	sound_ret

Music_PokeCupBattle_Sub2:
	volume_envelope 14, 0
	octave 4
	note E_, 4
	volume_envelope 9, 0
	octave 2
	sound_ret

Music_PokeCupBattle_Sub3:
	note E_, 3
	rest 1
	note E_, 3
	note_type 10, 1, 3
	rest 15
	note_type 2, 1, 3
	note E_, 9
	rest 3
	note E_, 9
	note_type 10, 1, 3
	rest 15
	note_type 2, 1, 3
	note E_, 9
	rest 3
	note E_, 9
	note_type 10, 1, 3
	rest 15
	note_type 6, 1, 3
	note E_, 3
	rest 1
	note E_, 3
	rest 13
	octave 3
	note C_, 12
	sound_ret

Music_PokeCupBattle_Sub4:
	note G_, 6
	rest 2
	note G_, 6
	rest 2
	note G#, 6
	rest 2
	note G#, 6
	rest 2
	note A_, 6
	rest 2
	note A_, 6
	rest 2
	note D#, 6
	rest 2
	note D#, 6
	rest 2
	note E_, 6
	rest 2
	note E_, 6
	rest 2
	note G_, 6
	rest 2
	note G_, 6
	rest 2
	note F#, 6
	rest 2
	note F#, 6
	rest 2
	note A_, 6
	rest 2
	note A_, 6
	rest 2
	sound_ret

Music_PokeCupBattle_Sub5:
	note E_, 12
	octave 2
	note B_, 4
	note A#, 12
	octave 3
	note D_, 4
	note C#, 12
	octave 2
	note G#, 4
	note G_, 12
	note B_, 4
	note A#, 3
	rest 1
	note A#, 3
	rest 1
	note E_, 3
	rest 1
	note E_, 3
	rest 1
	note D#, 3
	rest 1
	note D#, 3
	rest 1
	note A_, 3
	rest 1
	note A_, 3
	rest 1
	note G#, 3
	rest 1
	note G#, 3
	rest 1
	sound_ret

Music_PokeCupBattle_Sub6:
	volume_envelope 12, 0
	note B_, 4
	volume_envelope 8, 0
	note B_, 4
	volume_envelope 12, 0
	note A#, 4
	volume_envelope 8, 0
	note A#, 4
	volume_envelope 12, 0
	sound_ret

Music_PokeCupBattle_Sub7:
	octave 1
	note B_, 8
	note B_, 8
	octave 2
	note C_, 8
	note C_, 8
	note C#, 8
	note C#, 8
	note D_, 8
	note D_, 8
	sound_ret

Music_PokeCupBattle_Sub8:
	note E_, 4
	note F_, 4
	note G_, 4
	note A_, 4
	note A#, 4
	note B_, 4
	octave 3
	sound_ret

Music_PokeCupBattle_Sub9:
	note E_, 8
	rest 8
	note E_, 8
	rest 8
	note E_, 8
	note G_, 16
	note E_, 8
	note E_, 8
	rest 8
	note E_, 8
	rest 8
	note E_, 8
	note A_, 16
	octave 3
	note G_, 16
	note F#, 16
	note E_, 16
	note D#, 16
	sound_ret

Music_PokeCupBattle_Sub10:
	volume_envelope 14, 0
	octave 4
	note E_, 4
	volume_envelope 10, 0
	sound_ret

Music_PokeCupBattle_Sub11:
	octave 4
	note D_, 4
	volume_envelope 8, 0
	note D_, 4
	volume_envelope 12, 0
	note C#, 4
	volume_envelope 8, 0
	note C#, 4
	volume_envelope 12, 0
	octave 3
	note G#, 4
	sound_ret

Music_PokeCupBattle_Sub12:
	note B_, 8
	note A#, 8
	octave 4
	note D_, 8
	note C#, 8
	octave 3
	note G#, 8
	note G_, 8
	note B_, 8
	note A#, 8
	note E_, 8
	note D#, 8
	note A_, 8
	note G#, 8
	sound_ret

Music_PokeCupBattle_Sub13:
	note E_, 4
	volume_envelope 8, 0
	note E_, 4
	volume_envelope 12, 0
	sound_ret

Music_PokeCupBattle_Sub14:
	octave 4
	note E_, 4
	octave 3
	note E_, 4
	octave 4
	note E_, 4
	octave 3
	sound_ret

Music_PokeCupBattle_Sub15:
	octave 2
	note E_, 4
	rest 4
	note E_, 4
	note F#, 8
	note E_, 4
	note E_, 4
	rest 4
	note E_, 4
	rest 4
	sound_ret

Music_PokeCupBattle_Sub16:
	note A_, 4
	volume_envelope 12, 0
	note G#, 4
	volume_envelope 8, 0
	note G#, 4
	volume_envelope 12, 0
	sound_ret

Music_PokeCupBattle_Sub17:
	rest 2
	note B_, 2
	rest 2
	note B_, 2
	rest 2
	note A#, 2
	rest 2
	note A#, 2
	rest 2
	sound_ret

Music_PokeCupBattle_Sub18:
	note B_, 12
	note F#, 4
	note G_, 12
	note D_, 4
	note D#, 12
	note E_, 4
	note F_, 12
	note F#, 4
	sound_ret

Music_PokeCupBattle_Sub19:
	octave 2
	note E_, 8
	note E_, 8
	rest 8
	note E_, 8
	rest 8
	note E_, 8
	note F#, 16
	sound_ret
