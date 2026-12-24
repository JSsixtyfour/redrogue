"""Type-immune attacks receive the same saturation penalty as redundant moves."""
import unittest
import test_ai_heuristic_gaps as gaps


class TypeImmunityTest(gaps._MoveLayerGapsBase):
    def scores(self, types, moves, full=False, tier=2):
        self.prime_clean()
        h = self.h
        h.write8("wAITier", tier + 1)
        for i, name in enumerate(types):
            h.write8("wBattleMonType", self.types[name], offset=i)
        for i in range(4):
            h.write8("wEnemyMonMoves", self.moves[moves[i]] if i < len(moves) else 0, offset=i)
            h.write8("wEnemyMonPP", 10, offset=i)
            h.write8("wBuffer", self.ai["AI_SCORE_BASE"], offset=i)
        h.call_routine("AIEnemyTrainerChooseMoves" if full else "AIMoveChoiceModification3", limit=1800)
        return list(h.read_bytes("wBuffer", 4))

    def test_immunity_in_either_type_slot_and_other_immunities(self):
        for types, move in [(('GHOST', 'FIGHTING'), 'HYPER_BEAM'),
                            (('FIGHTING', 'GHOST'), 'HYPER_BEAM'),
                            (('FIRE', 'GHOST'), 'HYPER_BEAM'),
                            (('FIRE', 'GHOST'), 'SUBMISSION'),
                            (('NORMAL', 'FLYING'), 'EARTHQUAKE'),
                            (('WATER', 'GROUND'), 'THUNDERBOLT')]:
            with self.subTest(types=types, move=move):
                self.assertEqual(self.scores(types, [move])[0], self.ai['AI_SCORE_MAX'])

    def test_fixed_damage_called_moves_and_self_setup_are_not_blocked(self):
        for move in ('SEISMIC_TOSS', 'NIGHT_SHADE', 'SUPER_FANG', 'METRONOME',
                     'MIRROR_MOVE', 'SWORDS_DANCE', 'COUNTER'):
            with self.subTest(move=move):
                self.assertEqual(self.scores(('FIRE', 'GHOST'), [move])[0], self.ai['AI_SCORE_BASE'])

    def test_counter_damage_is_not_scored_off_the_type_chart(self):
        # Counter skips AdjustDamageForMoveType: neither GHOST immunity nor a
        # NORMAL weakness changes what it does.
        for types in (('NORMAL', 'NORMAL'), ('GHOST', 'POISON')):
            with self.subTest(types=types):
                self.assertEqual(self.scores(types, ['COUNTER', 'SURF'])[0],
                                 self.ai['AI_SCORE_BASE'])

    def test_resistance_keeps_existing_small_penalty(self):
        self.assertEqual(self.scores(('ROCK', 'ROCK'), ['HYPER_BEAM', 'SURF'])[0],
                         self.ai['AI_SCORE_BASE'] + self.ai['AI_NUDGE'])

    def test_full_selection_prefers_working_attack(self):
        result = self.scores(('FIRE', 'GHOST'), ['HYPER_BEAM', 'SURF'], full=True)
        self.assertEqual(result[0], 0)
        self.assertEqual(result[1], self.moves['SURF'])

    def test_all_immune_still_has_a_legal_fallback(self):
        result = self.scores(('FIGHTING', 'GHOST'), ['HYPER_BEAM', 'SUBMISSION'], full=True)
        self.assertTrue(any(result))

    def test_novice_avoids_immunity_but_does_not_rank_resistances(self):
        result = self.scores(('FIRE', 'GHOST'), ['HYPER_BEAM', 'SURF'], full=True, tier=0)
        self.assertEqual(result[0], 0)
        self.assertEqual(result[1], self.moves['SURF'])
        self.assertEqual(self.scores(('ROCK', 'ROCK'), ['HYPER_BEAM', 'SURF'], tier=0)[:2],
                         [self.ai['AI_SCORE_BASE']] * 2)

    # Every attack is resisted or does nothing: (types, moves, T1 scores, T2/T3 scores),
    # as offsets from AI_SCORE_BASE. None = immune, saturated to AI_SCORE_MAX.
    NO_BETTER_ATTACK = [
        (('ROCK', 'FLYING'), ['EMBER', 'TACKLE', 'SMOKESCREEN'], [0, 0, 0], [1, 1, 0]),
        (('ROCK', 'FLYING'), ['EMBER', 'EARTHQUAKE', 'GROWL'], [0, None, 0], [1, None, 0]),
        (('ROCK', 'ELECTRIC'), ['FLY', 'GROWL'], [0, 0], [1, 0]),
        (('ROCK', 'ELECTRIC'), ['HYPER_BEAM', 'FLY', 'GROWL'], [0, 0, 0], [1, 1, 0]),
    ]

    def expected(self, offsets):
        return [self.ai['AI_SCORE_MAX'] if o is None else self.ai['AI_SCORE_BASE'] + o * self.ai['AI_NUDGE']
                for o in offsets]

    def test_competent_ties_resisted_attacks_with_status(self):
        for types, moves, competent, _ in self.NO_BETTER_ATTACK:
            with self.subTest(types=types, moves=moves):
                self.assertEqual(self.scores(types, moves, tier=1)[:len(moves)], self.expected(competent))

    def test_competent_still_marks_down_when_a_better_attack_exists(self):
        for moves, offsets in [(['HYPER_BEAM', 'PSYCHIC_M', 'GROWL'], [1, 0, 0]),
                               (['HYPER_BEAM', 'SURF', 'GROWL'], [1, -1, 0]),
                               (['HYPER_BEAM', 'SEISMIC_TOSS', 'GROWL'], [1, 0, 0])]:
            with self.subTest(moves=moves):
                self.assertEqual(self.scores(('ROCK', 'ROCK'), moves, tier=1)[:3], self.expected(offsets))

    def test_other_tiers_keep_their_resistance_rule(self):
        for types, moves, _, skilled in self.NO_BETTER_ATTACK:
            for tier in (0, 2, 3):
                offsets = [None if o is None else 0 for o in skilled] if tier == 0 else skilled
                with self.subTest(types=types, moves=moves, tier=tier):
                    self.assertEqual(self.scores(types, moves, tier=tier)[:len(moves)], self.expected(offsets))

    def test_competent_full_selection_keeps_resisted_attacks(self):
        names = ['EMBER', 'TACKLE', 'SMOKESCREEN']
        result = self.scores(('ROCK', 'FLYING'), names, full=True, tier=1)
        self.assertEqual(result[:3], [self.moves[name] for name in names])


if __name__ == '__main__':
    unittest.main()
