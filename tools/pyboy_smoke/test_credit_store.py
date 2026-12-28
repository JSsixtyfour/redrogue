"""Credit list prices, benefits and cursor restoration in the built ROM."""
import re
import json
import hashlib
from pathlib import Path
import unittest
import autoplay
import autoplay_world as world
from harness import RedRogueHarness
from source_constants import parse_map_constants
from test_key_item_equipment import bits
from test_eevee_form_gate import CHAR_TO_BYTE
from purchase_scenario import act, evidence, snapshot
from source_constants import parse_rgbds_constants
from test_item_descriptions import ItemDescriptionRuntimeBase
from test_smoke import REPO_ROOT

ITEMS = parse_rgbds_constants(REPO_ROOT / "constants/item_constants.asm")
RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
MENUS = parse_rgbds_constants(REPO_ROOT / "constants/list_constants.asm")
SOURCE = (REPO_ROOT / "engine/events/credit_mart.asm").read_text()
UPGRADES = re.findall(r"^\s*db (\w+),\s+KEY_ITEM_BIT_\w+_OWNED / 2,\s+\$([0-9a-fA-F]+),\s+\$([0-9a-fA-F]+)", SOURCE, re.M)


APPROVED_PURCHASES = {'SHINY_CHARM': 11, 'AMULET_COIN': 8, 'TURN_REWIND': 10, 'RARE_SCOPE': 10, 'RARE_LENS': 10, 'DV_BOOSTER': 14, 'STAT_BOOSTER': 11, 'DOOR_DICE': 6, 'MON_DICE': 6, 'ITEM_DICE': 6}
APPROVED_UPGRADES = {'LEFTOVERS': (6, 12), 'PP_TONIC': (6, 12), 'KO_DEFIANCE': (12, 24), 'SHINY_CHARM': (18, 36), 'AMULET_COIN': (9, 18), 'TURN_REWIND': (15, 30), 'RARE_SCOPE': (12, 24), 'RARE_LENS': (12, 24), 'DV_BOOSTER': (15, 30), 'STAT_BOOSTER': (12, 24), 'DOOR_DICE': (9, 18), 'MON_DICE': (9, 18), 'ITEM_DICE': (9, 18), 'ELEMENT_BOY': (12, 24)}


def credit_contract(before, after, *, bought, upgrade, flags, tiers,
                    evidence_origin="actual_ROM_fixture"):
    """Independent expected result for the existing exact-funds fixtures.

    Flags/tiers are predicted from declared fixture ownership, not ROM output.
    These fixtures spend all credits on success and preserve them on refusal.
    """
    for observation in (before, after):
        for field, size in (("coins", 2), ("money", 3), ("flags", 4), ("tiers", 4),
                            ("party", None), ("items", None)):
            value = observation[field]
            if (not isinstance(value, list) or not value or (size is not None and len(value) != size)
                    or any(type(byte) is not int or not 0 <= byte <= 255 for byte in value)):
                raise ValueError(f"invalid credit observation: {field}")
    for field in ("paid_calls", "grant_calls", "tier_calls"):
        if type(after[field]) is not int or after[field] < 0:
            raise ValueError(f"invalid credit observation: {field}")
    expected = {field: before[field] for field in ("coins", "money", "flags", "tiers", "party", "items")}
    expected.update({"coins": [0, 0] if bought else before["coins"],
                "flags": flags, "tiers": tiers, "paid_calls": int(bought),
                "grant_calls": int(bought and not upgrade),
                "tier_calls": int(bought and upgrade)})
    return [{"check": "credit_transaction", "version": 1, "field": field,
             "expected": value, "observed": after[field],
             "signature": f"credit_transaction/v1/{field}",
             "classification": "contract_violation", "severity": "correctness",
             "evidence_origin": evidence_origin}
            for field, value in expected.items() if after[field] != value]


def credit_fixture(case):
    """Declared ownership and exact-funds expectations shared by worker/auditor."""
    upgrade = case.startswith("upgrade_")
    tier = 2 if case == "upgrade_max" else int(case == "upgrade_final")
    owned = (("LEFTOVERS", "PP_TONIC", "KO_DEFIANCE") if case == "full_active" else
             ("SHINY_CHARM",) if upgrade else ())
    active = () if case == "upgrade_pc" else owned
    flags = bits(owned, active)
    tiers = [0] * 4
    index = RAM["KEY_ITEM_BIT_SHINY_CHARM_OWNED"] // 2
    tiers[index // 4] = tier << (2 * (index % 4))
    funds = ({"upgrade_exact":18, "upgrade_final":36, "upgrade_decline":18,
              "upgrade_insufficient":17, "upgrade_pc":18, "upgrade_max":99}[case]
             if upgrade else 10 if case == "insufficient" else 11)
    bought = case in ("exact", "full_active", "upgrade_exact", "upgrade_final", "upgrade_pc")
    after_tiers = list(tiers)
    if bought and upgrade:
        after_tiers[index // 4] = (tier + 1) << (2 * (index % 4))
    after_flags = (flags if upgrade or not bought else
                   bits((*owned, "SHINY_CHARM"), owned if owned else ("SHINY_CHARM",)))
    return dict(upgrade=upgrade, tier=tier, flags=flags, tiers=tiers, funds=funds,
                expected=dict(bought=bought, upgrade=upgrade, flags=after_flags, tiers=after_tiers))


class CreditContractSensitivityTest(unittest.TestCase):
    def fixture(self, bought=True, upgrade=False):
        before = {"coins": [0, 0x18 if upgrade else 0x11], "money": [0, 0x50, 0],
                  "flags": [1, 0, 0, 0], "tiers": [0] * 4,
                  "party": [1, 2], "items": [3, 4]}
        flags = [1, 0, 0, 0] if upgrade or not bought else [5, 0, 0, 0]
        tiers = [4, 0, 0, 0] if upgrade and bought else [0] * 4
        expected = dict(bought=bought, upgrade=upgrade, flags=flags, tiers=tiers)
        after = {**before, "coins": [0, 0] if bought else before["coins"],
                 "flags": flags, "tiers": tiers, "paid_calls": int(bought),
                 "grant_calls": int(bought and not upgrade), "tier_calls": int(bought and upgrade)}
        return before, after, expected

    def test_purchase_upgrade_and_refusal_known_good(self):
        for bought, upgrade in ((True, False), (True, True), (False, False), (False, True)):
            before, after, expected = self.fixture(bought, upgrade)
            self.assertEqual(credit_contract(before, after, **expected), [])

    def test_each_accounting_identity_and_call_field_has_an_exact_signature(self):
        import copy
        for bought, upgrade in ((True, False), (True, True), (False, False)):
            before, after, expected = self.fixture(bought, upgrade)
            for field, value in after.items():
                changed = copy.deepcopy(after)
                if isinstance(value, list):
                    changed[field][0] ^= 1
                else:
                    changed[field] += 1
                findings = credit_contract(before, changed, **expected,
                                           evidence_origin="controlled_detector_input")
                self.assertEqual(len(findings), 1, findings)
                self.assertEqual(findings[0]["signature"], f"credit_transaction/v1/{field}")
                self.assertEqual(findings[0]["evidence_origin"], "controlled_detector_input")

    def test_missing_observation_cannot_be_clean(self):
        before, after, expected = self.fixture()
        del after["coins"]
        with self.assertRaises(KeyError):
            credit_contract(before, after, **expected)

    def test_malformed_observations_cannot_agree_their_way_to_clean(self):
        for field, value in (("party", None), ("coins", []), ("money", [False, 0, 0])):
            before, after, expected = self.fixture()
            before[field] = after[field] = value
            with self.assertRaises(ValueError):
                credit_contract(before, after, **expected)
        before, after, expected = self.fixture()
        after['paid_calls'] = True
        with self.assertRaises(ValueError):
            credit_contract(before, after, **expected)
        before, after, expected = self.fixture()
        del before["money"]
        with self.assertRaises(KeyError):
            credit_contract(before, after, **expected)


class CreditStoreRuntimeTest(ItemDescriptionRuntimeBase):
    def tier(self, item, tier):
        index = RAM[f"KEY_ITEM_BIT_{item}_OWNED"] // 2
        packed = [0] * 4
        packed[index // 4] = tier << (2 * (index % 4))
        self.h.write_sram_bytes("sKeyItemTiers", packed)

    def credit_menu(self, item, tier=0):
        h = self.h
        self.open_mart([ITEMS[item]], cursor=0)
        h.write8("wListMenuID", MENUS["CREDITLISTMENU"])
        h.write8("wWhichPrizeWindow", 1)
        h.write8("wCurItem", ITEMS[item])
        self.tier(item, tier)

    def test_each_upgrade_uses_current_tier_price_through_home_dispatch(self):
        self.assertEqual({item: (int(first), int(second)) for item, first, second in UPGRADES}, APPROVED_UPGRADES)
        for item, first, second in UPGRADES:
            for tier, price in enumerate((first, second)):
                with self.subTest(item=item, tier=tier):
                    self.credit_menu(item, tier)
                    self.run_routine("GetListEntryPrice")
                    self.assertEqual([self.h.read8("hItemPrice", offset=i) for i in range(3)], [0, 0, int(price, 16)])

    def test_purchase_list_keeps_its_prices_and_renders_upgrade_price(self):
        h = self.h
        for item, price in APPROVED_PURCHASES.items():
            expected = int(f"{price:02d}", 16)
            self.credit_menu(item)
            h.write8("wWhichPrizeWindow", 0)
            self.run_routine("PointListAtCreditStock")
            h.write8("wCurItem", ITEMS[item])
            self.run_routine("GetListEntryPrice")
            self.assertEqual(h.read8("hItemPrice", offset=2), expected)
        self.credit_menu("SHINY_CHARM", 1)
        self.run_routine("BuildCreditVendorList")
        self.run_routine("PointListAtCreditStock")
        # Seed a list containing only the owned charm, without changing ownership.
        base = h.address("wCreditItemList")
        h.pyboy.memory[base:base+3] = [1, ITEMS["SHINY_CHARM"], 0xff]
        self.run_routine("PrintListMenuEntries")
        self.assertIn("36", self.tile_row(11, 5, 8))

    def test_every_upgrade_previews_both_real_benefits_and_clears_cancel(self):
        for item, _, _ in UPGRADES:
            for tier in (0, 1):
                with self.subTest(item=item, tier=tier):
                    self.credit_menu(item, tier)
                    self.run_routine("PrintBagInfoText")
                    self.assertTrue(self.tile_row(1, 14, 17).startswith(f"T{tier+2} "))
                    self.assertIn(">", self.tile_row(1, 14, 17))
                    self.assertTrue(self.tile_row(1, 16, 17))
                    self.h.write8("hCurrentMenuItem", 1)
                    self.run_routine("PrintBagInfoText")
                    self.assertEqual(self.tile_row(1, 14, 18), "")
                    self.assertEqual(self.tile_row(1, 16, 18), "")

    def test_scroll_and_row_survive_and_last_removed_item_clamps(self):
        for count in range(1, 15):
            for scroll in range(count):
                for row in range(min(2, count - 1 - scroll) + 1):
                    for removed in (False, True):
                        if removed and count == 1:
                            continue  # the shop exits without restoring an empty list
                        with self.subTest(count=count, scroll=scroll, row=row, removed=removed):
                            new_count = count - int(removed)
                            self.h.write8("wCreditItemList", new_count)
                            self.h.pyboy.register_file.B = row
                            self.h.pyboy.register_file.C = scroll
                            self.run_routine("RestoreCreditListPosition")
                            expected = min(scroll + row, new_count - 1)
                            self.assertEqual(self.h.read8("hCurrentMenuItem") + self.h.read8("wListScrollOffset"), expected)
                            if scroll + row < new_count:
                                self.assertEqual(self.h.read8("hCurrentMenuItem"), row)
                                self.assertEqual(self.h.read8("wListScrollOffset"), scroll)


class CreditStoreLiveTest(unittest.TestCase):
    """Constructed arrival/ownership fixture; genuine vendor inputs and return."""

    def approach_counter(self, target, art, cgb=False, harness=None, initialize=True):
        art.mkdir(parents=True, exist_ok=True)
        maps = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")
        # Reuse the entrance-warp fixture pattern. This does not claim natural
        # hub progression: only the destination of the arrival warp is changed.
        if harness is None:
            h = RedRogueHarness(REPO_ROOT, art, cgb_mode=cgb)
            self.addCleanup(h.close)
            h.boot_to_lobby()
            h.tick(180)
            h.write8("wWarpEntries", 0, offset=2)
            h.write8("wWarpEntries", maps["CREDIT_EXCHANGE"], offset=3)
            h.move_tile("up")
            h.pyboy.button_press("down")
            try:
                h.wait_until(lambda: h.read8("hCurMap") == maps["CREDIT_EXCHANGE"], "credit entry", 600)
            finally:
                h.pyboy.button_release("down")
            h.tick(180)
        else:
            h = harness
            self.assertFalse(initialize, 'continuation must not reset its fixture state')
            self.assertEqual(h.hardware_mode, 'CGB' if cgb else 'DMG')
            self.assertEqual(h.read8('hCurMap'), maps['CREDIT_EXCHANGE'])
        agent = autoplay.AutoplayAgent(h, seed=7)
        for _ in range(50):
            if agent.position() == target:
                break
            path = world.find_path(agent.read_grid(), agent.position(), {target}, agent.obstacles())
            self.assertTrue(path, f"credit counter unreachable from {agent.position()}")
            agent.walk(path[0])
        self.assertEqual(agent.position(), target)
        agent.press("up", 2, 20)
        return h, agent, maps

    def check_choice(self, h, choice):
        tiles = h.read_bytes("wTileMap", 360)
        self.assertEqual(h.read8("hCurrentMenuItem"), choice)
        for y, label in ((8, "YES"), (10, "NO")):
            start = y * 20 + 16
            self.assertEqual(tiles[start:start + len(label)], [CHAR_TO_BYTE[c] for c in label])
        self.assertEqual(tiles[8 * 20 + 15:11 * 20 + 15:20],
                         [0x7F, 0x7F, 0xED] if choice else [0xED, 0x7F, 0x7F])
        for row in (14, 16):
            self.assertEqual(tiles[row * 20 + 19], 0x7C, "prompt overwrote the border")

    def test_room_vendor_confirmations(self):
        art = Path(__file__).parent / "artifacts" / "credit_live_rooms"
        h, agent, _ = self.approach_counter((6, 3), art)
        h.write_sram_bytes("sRoomOwned", [0] * 4)
        h.write8("wPlayerCoins", 0)
        h.write8("wPlayerCoins", 0x99, 1)

        def press(key):
            agent.press(key, 3, 50)

        press("a")
        for category in range(5):
            with self.subTest(category=category):
                if category:
                    press("down")
                self.assertEqual(h.read8("hCurrentMenuItem"), category)
                press("a")
                if category == 4:
                    press("down")
                    press("down")  # SQUIRTLE
                press("a")
                self.check_choice(h, 0)
                press("down")
                self.check_choice(h, 1)
                press("a")
                self.assertEqual(h.read_bytes("wPlayerCoins", 2), [0, 0x99])
                self.assertEqual(h.read_sram_bytes("sRoomOwned", 4), [0] * 4)
                press("b")
                self.assertEqual(h.read_bytes("wTileMap", 1, (2 + 2 * category) * 20 + 1), [0xED])

        # Reopen PALS, return from NO to YES and buy SQUIRTLE (piece 15).
        for key in ("a", "down", "down", "a", "down", "up"):
            press(key)
        self.check_choice(h, 0)
        self.assertEqual(h.read_bytes("wTileMap", 11, 16 * 20 + 1),
                         [CHAR_TO_BYTE[c] for c in "15 CREDITS?"])
        press("a")
        h.tick(120)
        self.assertEqual(h.read_bytes("wPlayerCoins", 2), [0, 0x84])
        self.assertEqual(h.read_sram_bytes("sRoomOwned", 4), [0, 0x80, 0, 0])

    def live(self, case, *, cgb=False, output=None, assert_contract=True,
             harness=None, initialize=True, funds_override=None, check_cursor=False):
        fixture = credit_fixture(case)
        upgrade, tier = fixture["upgrade"], fixture["tier"]
        target = (4, 3) if upgrade else (2, 3)
        art = Path(output) if output is not None else Path(__file__).parent / "artifacts" / f"credit_live_{case}_{'cgb' if cgb else 'dmg'}"
        # CGB scenarios also call live() with a separate unittest class.
        h, agent, maps = CreditStoreLiveTest.approach_counter(self, target, art, cgb, harness, initialize)
        before_flags = fixture["flags"]
        tiers = fixture["tiers"]
        funds = fixture["funds"] if funds_override is None else funds_override
        coins = [0, int(f"{funds:02d}", 16)]
        if initialize:
            h.write_sram_bytes("sKeyItemsBitfield", before_flags)
            h.write_sram_bytes("sKeyItemTiers", tiers)
            for offset, value in enumerate(coins): h.write8('wPlayerCoins', value, offset)
        else:
            self.assertEqual(h.read_sram_bytes('sKeyItemsBitfield', 4), before_flags)
            self.assertEqual(h.read_sram_bytes('sKeyItemTiers', 4), tiers)
            self.assertEqual(h.read_bytes('wPlayerCoins', 2), coins)
        party = h.read_bytes("wPartyDataStart", h.address("wPartyDataEnd") - h.address("wPartyDataStart"))
        counts = h.read_bytes("wRecoveryItemCounts", h.address("wItemCountsEnd") - h.address("wRecoveryItemCounts"))
        before_contract = {"coins": h.read_bytes("wPlayerCoins", 2),
            "money": h.read_bytes("wPlayerMoney", 3), "flags": list(before_flags),
            "tiers": list(tiers), "party": party, "items": counts}
        visits = h.hook_flag("DisplayListMenuID")
        confirm = h.hook_flag("YesNoChoice")
        paid = h.hook_flag("SubtractCredits")
        grant = h.hook_flag("GiveItem")
        changed_tier = h.hook_flag("SetKeyItemTier")
        exited = h.hook_flag("CreditVendorMenu.exit")
        wait = {"frame": -100}
        h.register_hook("JoypadLowSensitivity", lambda _: wait.update(frame=h.pyboy.frame_count))
        initial = art / "initial.state"
        with initial.open("wb") as out:
            h.save_state(out)
        started = h.pyboy.frame_count
        inputs = []
        agent.press = lambda button, hold=2, after=6: act(h, inputs, button, hold, after)
        agent.press("a")
        captured_list = False
        for _ in range(500):
            if exited["count"] and not h.read8("wFontLoaded") & 1:
                break
            if h.pyboy.frame_count - wait["frame"] > 2:
                h.tick(2)
                continue
            if visits["count"] == 1 and not captured_list:
                evidence(h, art, "list")
                captured_list = True
            if confirm["count"] and visits["count"] == 1:
                if check_cursor:
                    self.check_choice(h, 0)
                    agent.press("down", 3, 20)
                    self.check_choice(h, 1)
                    check_cursor = False
                agent.press("b" if case in ("decline", "upgrade_decline") else "a")
            elif visits["count"] >= 2:
                agent.press("b")
            else:
                agent.press("a")
        bought = fixture["expected"]["bought"]
        self.assertEqual(exited["count"], 1)
        self.assertEqual(visits["count"], 0 if case == "upgrade_max" else 1 if case == "upgrade_final" else 2)
        self.assertFalse(h.read8("wFontLoaded") & 1, "vendor did not return to overworld")
        self.assertEqual(confirm["count"], int(case not in ("insufficient", "upgrade_insufficient", "upgrade_max")))
        stock = h.read_bytes("wCreditItemList", h.read8("wCreditItemList") + 1)[1:]
        self.assertEqual(ITEMS["SHINY_CHARM"] in stock, tier + int(bought) < 2 if upgrade else not bought,
                         "vendor shelf did not reflect ownership after the transaction")
        expected_flags = fixture["expected"]["flags"]
        tiers = fixture["expected"]["tiers"]
        after_contract = {"coins": h.read_bytes("wPlayerCoins", 2),
            "money": h.read_bytes("wPlayerMoney", 3),
            "flags": h.read_sram_bytes("sKeyItemsBitfield", 4),
            "tiers": h.read_sram_bytes("sKeyItemTiers", 4),
            "party": h.read_bytes("wPartyDataStart", len(party)),
            "items": h.read_bytes("wRecoveryItemCounts", len(counts)),
            "paid_calls": paid["count"], "grant_calls": grant["count"],
            "tier_calls": changed_tier["count"]}
        findings = credit_contract(before_contract, after_contract, bought=bought, upgrade=upgrade,
                                   flags=expected_flags, tiers=tiers)
        (art / "contract.json").write_text(json.dumps({"before": before_contract,
            "after": after_contract, "expected": {"bought": bought, "upgrade": upgrade,
                "flags": expected_flags, "tiers": tiers}, "findings": findings,
            "scope": "configured exact-funds credit fixture; not a general price oracle"}, indent=2))
        if assert_contract:
            self.assertEqual(findings, [])
        self.assertEqual(h.read8("hJoyIgnore"), 0)
        agent.press("down", 20, 20)
        self.assertEqual(h.read8("hCurMap"), maps["CREDIT_EXCHANGE"])
        self.assertNotEqual(agent.position(), target, "legal movement did not recover")
        evidence(h, art, "after")
        (art / "result.json").write_text(json.dumps({"case": case, "cgb": cgb,
            "fixture": ("retargeted arrival warp, explicit tiers, ownership and funds" if initialize else
                        "continued existing state; ownership, tiers and funds asserted without injection"),
            "rom_sha256": h.rom_sha256, "sym_sha256": h.sym_sha256,
            "initial_state_sha256": hashlib.sha256(initial.read_bytes()).hexdigest(),
            "started_frame": started, "final_frame": h.pyboy.frame_count,
            "inputs": inputs, "paid": paid["count"], "grant": grant["count"],
            "changed_tier": changed_tier["count"],
            "after": snapshot(h), "coins": h.read_bytes("wPlayerCoins", 2),
            "flags": h.read_sram_bytes("sKeyItemsBitfield", 4),
            "tiers": h.read_sram_bytes("sKeyItemTiers", 4),
            "position": agent.position()}, indent=2))
        h.credit_test_agent = agent
        return h

    def test_live_exact_funds(self):
        self.live("exact")

    def test_live_decline(self):
        self.live("decline", check_cursor=True)

    def test_live_insufficient(self):
        self.live("insufficient")

    def test_live_full_active_sends_owned_item_to_pc(self):
        self.live("full_active")

    def test_live_upgrade_exact_funds(self):
        self.live("upgrade_exact")

    def test_live_upgrade_final_tier_empties_shelf(self):
        self.live("upgrade_final")

    def test_live_upgrade_decline(self):
        self.live("upgrade_decline", check_cursor=True)

    def test_live_upgrade_insufficient(self):
        self.live("upgrade_insufficient")

    def test_live_upgrade_pc_owned_item_stays_inactive(self):
        self.live("upgrade_pc")

    def test_live_upgrade_max_tier_has_no_stock(self):
        self.live("upgrade_max")

