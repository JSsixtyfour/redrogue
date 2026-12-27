"""The stat-exp tracker follows the ROM's rule and leaves the model's runs alone."""
import unittest

import model
import parse
import stat_exp as se


class StatExpTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = parse.load_all()

    def test_current_rule_is_the_roms(self):
        self.assertEqual(se.rom_rule(), (se.CURRENT.share_16ths, se.CURRENT.join_multiplier),
                         "the ROM's stat exp rule changed: append a row to stat_exp.RULES")

    def test_formulas(self):
        self.assertEqual([[se.share_cut(v, n) for v in (1, 101, 255)] for n in (11, 13, 16)],
                         [[1, 69, 174], [1, 83, 209], [1, 101, 255]])
        self.assertEqual([se.join_stat_exp(se.CURRENT, lv) for lv in (8, 35, 147, 148, 235)],
                         [192, 3675, 64827, 65535, 65535])
        self.assertEqual(se.join_stat_exp(se.RULES[0], 50), 0)
        self.assertEqual([se.enemy_stat_exp(50, t) for t in (None, 0, 1, 2, 3)], [0, 0, 3200, 6400, 12800])
        self.assertEqual([se.bonus(v) for v in (0, 9, 16, 63001, 63002, 65535)], [0, 0, 1, 62, 63, 63])

    def test_one_ko_and_a_late_joiner(self):
        sim = se.StatExpSimulator(self.g, model.Config(), 5)
        pidgey = se.load_base_stats()["PIDGEY"]
        old, new = se.RULES[0].name, se.CURRENT.name
        sim.fight(model.Battle("route", 1, [("PIDGEY", 5)], True))
        sim.members.append(model.Member(20, 1))
        sim.fight(model.Battle("route", 2, [("PIDGEY", 5)], True))
        starter, late = sim.members
        before, now = ([se.share_cut(v, r.share_16ths) for v in pidgey] for r in (se.RULES[0], se.CURRENT))
        self.assertEqual(starter.stat_exp[old], [2 * v for v in before])
        self.assertEqual(starter.stat_exp[new], [2 * v for v in now])
        self.assertEqual(late.stat_exp[old], before)
        self.assertEqual(late.stat_exp[new], [1200 + v for v in now])

    def test_share_off_pays_only_the_fighter_in_full(self):
        sim = se.StatExpSimulator(self.g, model.Config(exp_all="off"), 5)
        sim.members.append(model.Member(20, 0))
        sim.fight(model.Battle("route", 1, [("PIDGEY", 5)], True))
        pidgey = list(se.load_base_stats()["PIDGEY"])
        for rule in se.RULES:
            self.assertEqual(sim.members[0].stat_exp[rule.name], pidgey)
            self.assertEqual(sim.members[1].stat_exp[rule.name], [se.join_stat_exp(rule, 20)] * 5)

    def test_tracking_does_not_change_the_run(self):
        plain = model.Simulator(self.g, model.Config(), 77).simulate()
        tracked = se.StatExpSimulator(self.g, model.Config(), 77).simulate()
        self.assertEqual([b.mons for b in plain.battles], [b.mons for b in tracked.battles])
        self.assertEqual([c.levels for c in plain.checkpoints], [c.levels for c in tracked.checkpoints])
        self.assertEqual(plain.total_money, tracked.total_money)


if __name__ == "__main__":
    unittest.main()
