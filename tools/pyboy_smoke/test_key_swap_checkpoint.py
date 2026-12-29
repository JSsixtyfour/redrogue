"""Checkpoint eligibility, dynamic visibility and arrival announcement seams."""
import io
from source_constants import parse_map_constants, parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT
from test_move_tutor_prices import return_from_call

MAPS = parse_map_constants(REPO_ROOT / 'constants/map_constants.asm')
EVENTS = parse_rgbds_constants(REPO_ROOT / 'constants/event_constants.asm')

class KeySwapCheckpointTest(HarnessTestCase):
    def test_reward_room_door_records_real_source_and_opens_checkpoint(self):
        h = self.harness
        h.boot_to_lobby(battle_count=21)
        h.write8('wObtainedBadges', 7)
        h.write8('wBattleCount', 25)
        h.write8('wGymChoice', 0x80 | 5 << 3 | 5)
        h.write8('wRogueFlagsBitfield', 0)
        h.enter_stage_door1(MAPS['REWARD_ROOM'], description='pair reward room')
        for _ in range(8):
            h.tap('b',4);h.tick(30)
        self.assertEqual(h.read8('wBattleCount'),29)
        self.assertEqual(h.read8('wYCoord'),6)
        # Walk under the room's live north exit. Between gyms the room keeps one
        # centre exit (RewardRoom_UpdateExitLayout rewrites the authored pair at
        # load), so read it from the armed warp table rather than a fixed column.
        # A floor tile in the warp table alone does not invoke the door path.
        north=[w for w in h.warp_entries() if w[0]==0]
        self.assertEqual(len(north),1,f'one north exit between gyms: {h.warp_entries()}')
        door_x=north[0][1]
        # The middle reward ball stands right under the centre exit, so go up
        # the free column beside it to row 1, then step across under the door.
        def step_to(axis,target,less,more):
            for _ in range(10):
                v=h.read8(axis)
                if v==target:
                    return
                h.tap(less if v>target else more,4)
                h.tick(24)
            self.assertEqual(h.read8(axis),target,f'{axis} stuck at {v}')
        step_to('wXCoord',door_x+1,'left','right')
        step_to('wYCoord',1,'up','down')
        step_to('wXCoord',door_x,'left','right')
        opened=h.hook_flag('LobbyKeySwapOpen.open')
        h.pyboy.button_press('up')
        for _ in range(20):
            h.tick(20)
            if h.read8('hCurMap')==MAPS['INDIGO_PLATEAU_LOBBY']:
                break
        h.pyboy.button_release('up')
        h.wait_until(lambda: opened['count']>0,'actual pair checkpoint arrival',1200)
        self.assertEqual(h.read8('hCurMap'),MAPS['INDIGO_PLATEAU_LOBBY'])
        self.assertEqual(h.read8('wWarpedFromWhichMap'),MAPS['REWARD_ROOM'])
        self.assertEqual(h.read8('wBattleCount'),29)

    def boot(self):
        h = self.harness
        h.boot_fight2(seed=17)
        self.baseline = io.BytesIO()
        h.save_state(self.baseline)
        return h

    def fixture(self, source='REWARD_ROOM', badges=7, count=29, cleared=False, current='INDIGO_PLATEAU_LOBBY'):
        h = self.harness
        self.baseline.seek(0)
        h.load_state(self.baseline)
        h.write8('hCurMap',MAPS[current])
        h.write8('wWarpedFromWhichMap',MAPS[source])
        h.write8('wObtainedBadges',badges)
        h.write8('wBattleCount',count)
        bit = EVENTS['EVENT_VICTORY_ROAD_CLEARED']
        addr = h.address('wEventFlags') + bit//8
        h.pyboy.memory[addr] = (h.pyboy.memory[addr] & ~(1 << (bit%8))) | (int(cleared) << (bit%8))
        return h

    def test_only_three_arrival_windows_open(self):
        self.boot()
        cases = [({},True),({'badges':0x85},True),({'badges':63,'count':53},True),
                 ({'badges':0x7e,'count':53},True),
                 ({'source':'VICTORY_ROAD_1F','badges':255,'count':69,'cleared':True},True),
                 ({'badges':0},False),({'badges':15},False),({'count':28},False),
                 ({'count':30},False),({'badges':63,'count':54},False),
                 ({'source':'SAFFRON_GYM'},False),({'source':'LORELEIS_ROOM','badges':255,'count':69,'cleared':True},False),
                 ({'source':'VICTORY_ROAD_1F','badges':255,'count':69},False),
                 ({'source':'VICTORY_ROAD_1F','badges':255,'count':70,'cleared':True},False),
                 ({'current':'SAFFRON_GYM'},False)]
        for params,expected in cases:
            with self.subTest(params=params):
                h=self.fixture(**params)
                h.call_routine('LobbyKeySwapOpen')
                self.assertEqual(h.last_call_registers['A'],int(expected))

    def test_attendant_visibility_uses_same_gate_without_saved_toggle(self):
        self.boot()
        for source,hidden in [('REWARD_ROOM',0),('SAFFRON_GYM',1)]:
            h=self.fixture(source=source)
            h.write8('hCurrentSpriteOffset',13*16)
            flags=h.read_bytes('wToggleableObjectFlags',32)
            h.call_routine('IsObjectHidden')
            self.assertEqual(h.read8('hIsToggleableObjectOff'),hidden)
            self.assertEqual(h.read_bytes('wToggleableObjectFlags',32),flags)

    def test_access_survives_save_state_and_rejects_stage_return(self):
        self.boot()
        h=self.fixture()
        saved=io.BytesIO();h.save_state(saved);saved.seek(0);h.load_state(saved)
        h.call_routine('PlayerPCAllowed')
        self.assertEqual(h.last_call_registers['A'],1)
        for current,source,allowed in [('SAFFRON_GYM','INDIGO_PLATEAU_LOBBY',0),
                                       ('INDIGO_PLATEAU_LOBBY','SAFFRON_GYM',0),
                                       ('SILPH_CO_DORM','SAFFRON_GYM',1)]:
            h=self.fixture(current=current,source=source)
            h.call_routine('PlayerPCAllowed')
            self.assertEqual(h.last_call_registers['A'],allowed)

    def test_announcement_updates_sprites_before_text_and_skips_closed_window(self):
        h=self.boot();calls=[]
        for name in ('UpdateSprites','DisplayTextID'):
            def callback(_,name=name):
                calls.append(name)
                return_from_call(h)
            h.pyboy.hook_register(*h.symbols.get(name),callback,None)
        self.fixture()
        # e = the witch prize just granted: 0, so only the key swap is announced.
        h.pyboy.register_file.E=0
        # Snapshot at the return: the parked battle loop calls UpdateSprites too.
        seen=h.call_routine('LobbyKeySwapAnnounce',capture=lambda h:(list(calls),h.read8('hTextID')))
        self.assertEqual(seen,(['UpdateSprites','DisplayTextID'],16))
        calls.clear();self.fixture(source='SAFFRON_GYM')
        h.pyboy.register_file.E=0
        seen=h.call_routine('LobbyKeySwapAnnounce',capture=lambda _:list(calls))
        self.assertEqual(seen,[])

    def test_logging_off_closes_the_box_without_another_press(self):
        """Backing out of the attendant's PC once sat on an empty text box until a
        button was pressed: ExitPlayerPC clears hNoWaitAfterText."""
        import autoplay
        h=self.harness
        h.boot_to_lobby(battle_count=29)
        for _ in range(6):
            h.tap('b',4);h.tick(20)
        h.write8('wObtainedBadges',7)
        h.write8('wBattleCount',29)
        h.write8('wWarpedFromWhichMap',MAPS['REWARD_ROOM'])
        h.tick(60)
        agent=autoplay.AutoplayAgent(h,seed=7)
        npc=next(n for n,s in enumerate(h.sprite_positions(15),1) if tuple(s)==(8,14))
        face=None
        for _ in range(80):
            goal=agent.talk_goal(agent.read_grid(),{npc:agent.sprites()[npc]},'special')
            if agent.position() in goal.spots:
                face=goal.spots[agent.position()][0]
                break
            path=autoplay.world.find_path(agent.read_grid(),agent.position(),set(goal.spots),agent.obstacles())
            self.assertTrue(path,'no route to the attendant')
            agent.walk(path[0])
        self.assertIsNotNone(face,'did not reach the attendant')
        h.tap(face,3);h.tick(20)
        menu=h.hook_flag('PlayerPCMenu')
        left=h.hook_flag('ExitPlayerPC')
        for _ in range(20):
            h.tap('a',4);h.tick(30)
            if menu['count']:
                break
        self.assertTrue(menu['count'],'the attendant did not open the PC menu')
        h.tick(120)
        self.assertEqual(left['count'],0)
        h.tap('b',4)
        h.wait_until(lambda: left['count']>0,'logging off',300)
        h.tick(240)                     # hands off
        self.assertEqual(h.read8('hWY'),0x90,'an empty text box is waiting for a button')
        # The flag must not outlive this talk, or the next NPC's text would not wait.
        self.assertEqual(h.read8('hNoWaitAfterText'),0)
