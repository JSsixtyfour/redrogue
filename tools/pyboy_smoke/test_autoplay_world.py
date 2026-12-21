"""Pure unit tests for the autoplay agent's overworld model (autoplay_world.py).

No ROM: synthetic grids, plus the block-to-step decoding on hand-built
wOverworldMap and blockset bytes.
"""
import unittest
from types import SimpleNamespace

import autoplay_world as world


class BagErrandRecoveryTest(unittest.TestCase):
    def test_battle_takes_control_from_bag_errand_but_keeps_battle_errand(self):
        import autoplay
        for kind in ("bag", "battle"):
            with self.subTest(kind=kind):
                agent = object.__new__(autoplay.AutoplayAgent)
                agent.h = SimpleNamespace(pyboy=SimpleNamespace(frame_count=100),
                    read8=lambda name: {"hIsInBattle": 1, "wIsTrainerBattle": 1,
                                        "wCurOpponent": 42}[name])
                agent.in_battle = False
                agent.errand = {"kind": kind, "presses": 123, "start": 0}
                agent.trainer_names = {42: "TEST_TRAINER"}
                agent.ai_telemetry = None
                events = []
                agent.event = lambda *args, **kwargs: events.append((args, kwargs))
                agent.track_battles()
                self.assertTrue(agent.in_battle)
                if kind == "bag":
                    self.assertIsNone(agent.errand)
                    self.assertEqual(events[0][1]["why"], "battle started")
                else:
                    self.assertEqual(agent.errand["kind"], "battle")

    def test_exhausted_bag_errand_keeps_cancelling_until_overworld(self):
        import autoplay
        agent = object.__new__(autoplay.AutoplayAgent)
        agent.errand = {"kind": "bag", "presses": autoplay.ERRAND_GIVE_UP, "opened": True}
        original = agent.errand
        buttons, events = [], []
        agent.press = buttons.append
        agent.event = lambda *args, **kwargs: events.append((args, kwargs))
        # Several nested menus may each require B. Returning control to the
        # default A policy between them would re-enter the selected item.
        for _ in range(4):
            agent.errand_step()
            self.assertIs(agent.errand, original)
        self.assertEqual(buttons, ["b"] * 4)
        self.assertEqual(len(events), 1)
        self.assertEqual(events[0][0], ("errand_recovery",))

    def test_learning_cancel_goal_waits_for_the_new_confirmation(self):
        import autoplay
        agent = object.__new__(autoplay.AutoplayAgent)
        agent.h = SimpleNamespace(pyboy=SimpleNamespace(frame_count=100), read8=lambda _: 1)
        agent.errand = {"kind": "bag", "presses": autoplay.ERRAND_GIVE_UP}
        agent.menu_frame = 99
        agent.last_menu_caller = "DisplayTwoOptionMenu.notNoYesMenu"
        agent._on_abandon_learning(None)
        self.assertFalse(agent.menu_goal.waiting())
        agent.menu_frame = 101
        self.assertTrue(agent.menu_goal.waiting())
        self.assertEqual(agent.menu_goal.next_button(), "up")
        self.assertEqual(agent.menu_goal.button, "a")
        agent.errand = {"kind": "battle", "presses": 999}
        agent.menu_goal = None
        agent._on_abandon_learning(None)
        self.assertIsNone(agent.menu_goal)

    def test_refused_tm_party_menu_keeps_bag_recovery_cancel(self):
        import autoplay
        for presses in (autoplay.ERRAND_PRESSES + 1, autoplay.ERRAND_GIVE_UP + 1):
            agent = object.__new__(autoplay.AutoplayAgent)
            agent.h = SimpleNamespace(read8=lambda _: 0)
            agent.errand = {"kind": "bag", "presses": presses}
            goals = []
            agent.party_menu_goal = lambda target, button: goals.append((target, button))
            agent._on_party_menu(None)
            self.assertEqual(goals, [(0, "b")])


class SpinnerCacheLifecycleTest(unittest.TestCase):
    def test_warp_retires_layout_and_same_map_id_accepts_new_table(self):
        import autoplay
        agent = object.__new__(autoplay.AutoplayAgent)
        agent.h = SimpleNamespace(
            read8=lambda name: {"hCurMap": 243, "hLoadedROMBank": 47}[name],
            pyboy=SimpleNamespace(register_file=SimpleNamespace(HL=0x7bec, B=3, C=4)))
        agent.position = lambda: (30, 29)
        agent.warps_taken = set()
        agent.arrow_table = (243, 47, 0x7000, 2, 2)
        agent._arrows = (agent.arrow_table, {(30, 28): (33, 28)})
        agent._on_warp(None)
        self.assertIsNone(agent.arrow_table)
        self.assertEqual(agent._arrows, (None, {}))
        self.assertIn((243, 30, 29), agent.warps_taken)
        agent._on_arrow_table(None)
        self.assertEqual(agent.arrow_table, (243, 47, 0x7bec, 26, 26))
        # Recursive decoder hooks must still retain the first complete table.
        agent.h.pyboy.register_file.HL += 6
        agent._on_arrow_table(None)
        self.assertEqual(agent.arrow_table[2], 0x7bec)

WALL, FLOOR, LEDGE, STAND, COUNTER = 0x01, 0x02, 0x37, 0x2C, 0x03


class RevisitedExitTest(unittest.TestCase):
    def test_one_exit_subroom_explores_before_returning_to_arrival_pad(self):
        import autoplay
        agent = object.__new__(autoplay.AutoplayAgent)
        agent.h = SimpleNamespace(read8=lambda _: 224, pyboy=SimpleNamespace(frame_count=100))
        sprites = {1:{'x':12, 'y':9}}
        agent.sprites = lambda: sprites
        agent.lobby_map, agent.credit_exchange = 174, 200
        agent.profile = None
        agent.hub_route = {}
        agent.unbeaten_trainers = lambda: []
        agent.special_trainers = lambda: []
        agent.item_ball_slots = lambda _sprites: []
        agent.bridge_rooms = set()
        agent.talked = set()
        agent.last_progress_frame = 100
        arrival = autoplay.Goal({(9,9):(None,'warp_back')}, warp=True)
        interaction = autoplay.Goal({(11,9):('right','special:1')})
        agent.exit_goals = lambda: [arrival]
        agent.near_arrival = lambda step: step == (9,9)
        agent.talk_goal = lambda *args: interaction
        self.assertEqual(agent.goal_groups(None), [interaction, arrival])
        used_ladder = autoplay.Goal({(7, 37): (None, "warp_back")}, warp=True)
        onward = autoplay.Goal({(1, 3): (None, "warp_exit")}, warp=True)
        agent.exit_goals = lambda: [onward, used_ladder, arrival]
        self.assertEqual(agent.goal_groups(None), [onward, interaction, used_ladder, arrival])
        agent.talked = {1}
        self.assertEqual(agent.goal_groups(None), [onward, used_ladder, arrival])
        agent.exit_goals = lambda: [arrival]
        self.assertEqual(agent.goal_groups(None), [arrival])

    def test_revisited_forward_exit_precedes_arrival_but_backtracking_remains(self):
        import autoplay
        agent = object.__new__(autoplay.AutoplayAgent)
        agent.h = SimpleNamespace(read8=lambda _: 106,
            warp_entries=lambda: [(9, 18, 1, 105), (9, 3, 0, 107)])
        agent.map_size = lambda: (22, 18)
        agent.lobby_map = 174
        agent.cave_map = 241
        agent.facility_map = 243
        agent.arrival = (18, 9)
        agent.warps_taken = {(106, 18, 9), (106, 3, 9)}
        groups = agent.exit_goals()
        self.assertEqual([set(g.spots) for g in groups], [{(3, 9)}, {(18, 9)}])
        agent.h.warp_entries = lambda: [(9, 18, 1, 105)]
        self.assertEqual([set(g.spots) for g in agent.exit_goals()], [{(18, 9)}])

    def test_cave_ladders_only_route_up_from_deep_floor(self):
        import autoplay
        agent = object.__new__(autoplay.AutoplayAgent)
        agent.cave_map, agent.lobby_map, agent.deep_floor_mask = 241, 174, 128
        agent.facility_map = 243
        agent.map_size = lambda: (40, 40)
        agent.arrival = (1, 7)
        agent.warps_taken = set()
        agent.h = SimpleNamespace(read8=lambda key: 241 if key == "hCurMap" else flags,
            warp_entries=lambda: [(255, 18, 0, 255), (7, 1, 3, 241), (39, 19, 2, 241)])
        flags = 0
        agent.sprites = lambda: {}
        agent.blocked_steps, agent.script_steps = {}, {}
        self.assertEqual(agent.warp_pads(), {})
        self.assertTrue({(1, 7), (19, 39)} <= agent.obstacles())
        self.assertEqual(agent.exit_goals(), [])
        flags = 128
        self.assertEqual([set(g.spots) for g in agent.exit_goals()], [{(19, 39)}, {(1, 7)}])

    def test_facility_return_pad_is_a_floor_link_but_paired_pads_are_shortcuts(self):
        import autoplay
        agent = object.__new__(autoplay.AutoplayAgent)
        agent.cave_map, agent.facility_map = 241, 243
        agent.lobby_map, agent.deep_floor_mask = 174, 128
        agent.map_size = lambda: (40, 40)
        agent.sprites = lambda: {}
        agent.arrival = (7, 36)
        agent.warps_taken = set()
        agent.blocked_steps, agent.script_steps = {}, {}
        agent.h = SimpleNamespace(read8=lambda key: 243 if key == "hCurMap" else flags,
            warp_entries=lambda: [(25, 31, 1, 243), (33, 21, 0, 243), (35, 21, 2, 243)])
        for flags in (0, 128):
            self.assertEqual(agent.warp_pads(), {(31, 25): (21, 33), (21, 33): (31, 25)})
            self.assertEqual(agent.obstacles(), {(21, 35)})
            self.assertEqual([set(g.spots) for g in agent.exit_goals()], [{(21, 35)}] if flags else [])

    def test_busy_map_patch_cannot_refresh_progress_watchdog(self):
        import autoplay
        agent = object.__new__(autoplay.AutoplayAgent)
        agent.game_world_reads_ready = lambda: True
        agent.mode = lambda: 'busy'
        agent.last_progress_frame = 100
        agent.progress_marker = ('accepted',)
        agent.note_progress()
        self.assertEqual(agent.last_progress_frame, 100)
        self.assertEqual(agent.progress_marker, ('accepted',))


def grid_from_rows(rows, **kwargs):
    """'#' wall, '.' floor, 'v' ledge, 's' floor that can jump the ledge
    below, 'c' counter."""
    tiles = {"#": WALL, ".": FLOOR, "v": LEDGE, "s": STAND, "c": COUNTER}
    return world.WalkGrid(
        width=len(rows[0]),
        height=len(rows),
        tiles=[[tiles[ch] for ch in row] for row in rows],
        passable=frozenset({FLOOR, STAND}),
        **kwargs,
    )


def walk(grid, start, path):
    position = start
    for direction in path:
        position = dict(grid.moves(*position))[direction]
    return position


class ItemBallTest(unittest.TestCase):
    def test_only_balls_that_give_an_item_are_collected(self):
        # A stage's door item and a fixed item are picked up; its reward balls
        # (a mon, the reward menu's offers) and the facility's fake balls (a
        # Voltorb battle) are not, nor an NPC whatever its text.
        import autoplay
        agent = object.__new__(autoplay.AutoplayAgent)
        agent.sprite_poke_ball = 0x3D
        routines = {1: "RandomPickUpItemText", 2: "Route1_Rogue_Reward_Script_PokeballText_1",
                    3: "ProceduralFacilityFakeBall1Text", 4: "PickUpItemText+$2", 5: "RandomPickUpItemText"}
        agent.text_routine = routines.get
        sprites = {slot: {"x": slot, "y": 0, "picture": 0x3D} for slot in range(1, 5)}
        sprites[5] = {"x": 5, "y": 0, "picture": 0x01}
        self.assertEqual(agent.item_ball_slots(sprites), [1, 4])


class GridFromBlocksTest(unittest.TestCase):
    def test_each_step_stands_on_the_lower_left_tile_of_its_square(self):
        # One 1x1-block map inside the 3-block border: 7x7 blocks, block 1 in
        # the middle. Its 4x4 tiles are numbered row-major 0..15, so the four
        # steps stand on tiles 4 (row 1, col 0), 6, 12 and 14.
        overworld = [0] * 49
        overworld[3 * 7 + 3] = 1
        blockset = [0xFF] * 16 + list(range(16))
        grid = world.grid_from_blocks(1, 1, overworld, blockset, {4, 14})
        self.assertEqual(grid.tiles, [[4, 6], [12, 14]])
        self.assertTrue(grid.walkable(0, 0))
        self.assertFalse(grid.walkable(1, 0))
        self.assertTrue(grid.walkable(1, 1))
        self.assertFalse(grid.walkable(2, 1))  # out of bounds


class MovesTest(unittest.TestCase):
    def test_walls_and_bounds(self):
        grid = grid_from_rows(["..#", "..."])
        self.assertEqual(dict(grid.moves(1, 0)), {"down": (1, 1), "left": (0, 0)})

    def test_ledge_jumps_two_steps_one_way_only(self):
        grid = grid_from_rows(["s", "v", "."], ledges=(world.Ledge(world.FACING["down"], STAND, LEDGE),))
        self.assertEqual(dict(grid.moves(0, 0)), {"down": (0, 2)})
        self.assertEqual(dict(grid.moves(0, 2)), {})  # no climbing back up

    def test_ledge_needs_the_listed_standing_tile(self):
        grid = grid_from_rows([".", "v", "."], ledges=(world.Ledge(world.FACING["down"], STAND, LEDGE),))
        self.assertEqual(dict(grid.moves(0, 0)), {})

    def test_tile_pair_collision_blocks_both_directions_on_its_tileset(self):
        pairs = frozenset({(7, FLOOR, STAND)})
        same = grid_from_rows([".s"], tileset=7, pair_collisions=pairs)
        other = grid_from_rows([".s"], tileset=8, pair_collisions=pairs)
        self.assertEqual(dict(same.moves(0, 0)), {})
        self.assertEqual(dict(same.moves(1, 0)), {})
        self.assertEqual(dict(other.moves(0, 0)), {"right": (1, 0)})

    def test_teleport_lands_on_its_destination(self):
        grid = grid_from_rows(["....", "...."], teleports={(1, 0): (3, 1)})
        self.assertEqual(dict(grid.moves(0, 0))["right"], (3, 1))


class FindPathTest(unittest.TestCase):
    def test_shortest_path_around_a_wall(self):
        grid = grid_from_rows([
            "....",
            ".##.",
            "....",
        ])
        path = world.find_path(grid, (0, 1), {(3, 1)})
        self.assertEqual(len(path), 5)
        self.assertEqual(walk(grid, (0, 1), path), (3, 1))

    def test_already_there_and_unreachable(self):
        grid = grid_from_rows([".#."])
        self.assertEqual(world.find_path(grid, (0, 0), {(0, 0)}), [])
        self.assertIsNone(world.find_path(grid, (0, 0), {(2, 0)}))

    def test_blocked_steps_are_avoided_but_a_goal_is_not_blocked(self):
        grid = grid_from_rows(["...", "..."])
        path = world.find_path(grid, (0, 0), {(2, 0)}, blocked={(1, 0), (2, 0)})
        self.assertEqual(path, ["down", "right", "right", "up"])

    def test_impassable_goal_only_when_asked(self):
        # A warp drawn on a wall tile: reachable only by walking into it.
        grid = grid_from_rows(["..#"])
        self.assertIsNone(world.find_path(grid, (0, 0), {(2, 0)}))
        self.assertEqual(
            world.find_path(grid, (0, 0), {(2, 0)}, enter_impassable_goals=True),
            ["right", "right"],
        )

    def test_path_through_an_arrow_tile(self):
        # The only way to the right room is the arrow at (1, 0), which carries
        # the player to (3, 0).
        grid = grid_from_rows(["..#.."], teleports={(1, 0): (3, 0)})
        self.assertEqual(world.find_path(grid, (0, 0), {(4, 0)}), ["right", "right"])


class HelpersTest(unittest.TestCase):
    def test_arrow_destination_sums_its_movement_list(self):
        down, right = 0x80, 0x10
        self.assertEqual(world.arrow_destination((5, 5), [(down, 3), (right, 2)]), (7, 8))

    def test_adjacent_facing_includes_talking_across_a_counter(self):
        grid = grid_from_rows([
            "...",
            ".c.",
            "...",
        ])
        spots = world.adjacent_facing((1, 0), {COUNTER}, grid)
        self.assertEqual(spots[(1, 1)], "up")
        self.assertEqual(spots[(1, 2)], "up")  # across the counter
        self.assertEqual(spots[(0, 0)], "right")
        self.assertNotIn((0, 1), spots)

    def test_render_marks(self):
        grid = grid_from_rows([".#"])
        self.assertEqual(world.render(grid, {(0, 0): "@"}), "@#")


if __name__ == "__main__":
    unittest.main()


class StageDoorHistoryTest(unittest.TestCase):
    def setUp(self):
        import autoplay
        agent = object.__new__(autoplay.AutoplayAgent)
        agent.lobby_map, agent.reward_room = 1, 2
        agent.credit_exchange, agent.oaks_lab = 3, 4
        agent.hall_of_fame, agent.champions_room, agent.dorm = 5, 6, 7
        agent.plan = agent.errand = agent.directed = agent.profile = None
        agent.directed_kinds = set()
        agent.pending_loss = agent.loss_cause = None
        agent.battle_losses = 0
        agent.last_opponent = agent.lost_to = None
        agent.silph_b1f = 8
        agent.arrival_map = None
        agent.event = lambda *a, **k: None
        agent.map_name = str
        agent.checks = SimpleNamespace(on_map_change=lambda: None)
        for name in ('blocked_steps', 'script_steps', 'hidden', 'choice_showings', 'ball_tries'):
            setattr(agent, name, {})
        agent.talked = set()
        agent.report = SimpleNamespace(stages_cleared=0, blackouts=0, battles_won=0, runs=[])
        self.agent = agent

    def test_new_stage_forgets_doors_but_room_transitions_keep_them(self):
        agent = self.agent
        # The same ship appears in successive runs, both bypassing the lobby.
        for _ in range(3):
            agent.current_map = agent.reward_room
            agent.warps_taken = {(98, 19, 3), (104, 2, 15)}
            agent.on_map_change(98)
            self.assertEqual(agent.warps_taken, set())
            agent.warps_taken.add((98, 19, 3))
            agent.on_map_change(104)
            agent.on_map_change(98)
            self.assertEqual(agent.warps_taken, {(98, 19, 3)})

    def test_seed_713849_poison_after_sabrina(self):
        # Reproduce the hook order without spending 629k frames in every smoke run.
        agent = self.agent
        agent.current_map = agent.lobby_map
        agent.h = SimpleNamespace(read8=lambda label: 0, read_bytes=lambda label, n: bytes(n),
                                  pyboy=SimpleNamespace(frame_count=629285))
        agent.run_start = dict(frame=394742, stages=14, battles_won=45)
        agent.report.stages_cleared, agent.report.battles_won = 24, 80
        agent.specials = {}
        agent.last_stage = None
        agent.last_opponent = "SABRINA"
        agent.capture_active_save = False
        agent.warps_taken = set()
        agent._on_poison_loss(None)
        agent._on_blackout(None)
        self.assertFalse(agent.report.runs)
        agent.on_map_change(agent.dorm)
        self.assertEqual(agent.report.blackouts, 1)
        run, = agent.report.runs
        self.assertEqual(run["lost_to"], "overworld poison")
        self.assertEqual((run["frames"], run["stages_cleared"], run["battles_won"]), (234543, 10, 35))
        self.assertIsNone(agent.pending_loss)

    def test_lab_loss_and_hub_visit_do_not_end_run(self):
        agent = self.agent
        agent.current_map = agent.oaks_lab
        agent._on_battle_loss(None)
        agent.on_map_change(agent.silph_b1f)
        agent.on_map_change(agent.dorm)
        self.assertEqual(agent.battle_losses, 1)
        self.assertEqual(agent.report.blackouts, 0)
        self.assertIsNone(agent.loss_cause)
        self.assertFalse(agent.report.runs)

    def test_forfeit_survives_battle_loss_hook(self):
        agent = self.agent
        agent.h = SimpleNamespace(read8=lambda label: 0)
        agent._on_forfeit(None)
        agent._on_battle_loss(None)
        agent._on_blackout(None)
        self.assertEqual(agent.pending_loss, "forfeit")
        self.assertEqual(agent.report.blackouts, 1)

    def test_the_killer_is_the_one_fought_not_the_battle_flags_echo(self):
        # After a loss hIsInBattle lingers with the trainer flag cleared, which reads as a
        # battle with the trainer's last Pokemon as a wild one (604 bulk games, 2026-12-17).
        agent = self.agent
        agent.last_opponent = "RED_MINIBOSS"
        agent._on_battle_loss(None)
        agent.last_opponent = "wild PIKACHU"
        self.assertEqual(agent.lost_to, "RED_MINIBOSS")


class RefusedMovesTest(unittest.TestCase):
    """The move menu's pick when the game would refuse some of the moves."""

    def pick(self, pp, disabled_slot, armored):
        import autoplay
        import benchmark_policies
        from unittest import mock
        moves = (127, 55, 108, 43)  # Waterfall, Water Gun, Smokescreen, Leer
        agent = object.__new__(autoplay.AutoplayAgent)
        agent.h = SimpleNamespace(read8=lambda label: (disabled_slot + 1) << 4 | 5
                                  if label == "wPlayerDisabledMove" else 0)
        agent.has_body_armor = lambda: armored
        agent.body_armor_allowed = set()
        agent.rules = SimpleNamespace(moves={m: SimpleNamespace(power=80 if m in (127, 55) else 0, effect=0)
                                             for m in moves})
        agent.battle_policy, agent.menu_input = "first_slot", "real"
        picked = []
        agent.set_menu_goal = lambda kind, callers, target, *a, **k: picked.append(target)
        mon = benchmark_policies.Mon(**{name: (moves if name == "moves" else pp if name == "pp" else 1)
                                        for name in benchmark_policies.Mon.__dataclass_fields__})
        with mock.patch.object(benchmark_policies, "read_state", lambda _h: SimpleNamespace(player=mon)):
            agent._on_move_menu(None)
        return picked

    def test_disabled_move_is_never_the_pick(self):
        # Seed 825028 CGB (2026-12-17): Body Armor refused the two status moves, and the
        # bot then chose the Disabled Water Gun forever. A refused status move Struggles.
        self.assertEqual(self.pick((0, 25, 20, 30), 1, True), [2])
        self.assertEqual(self.pick((0, 25, 20, 30), 1, False), [2])
        self.assertEqual(self.pick((5, 25, 20, 30), 1, True), [0])
        self.assertEqual(self.pick((0, 25, 20, 30), 0, True), [1])
