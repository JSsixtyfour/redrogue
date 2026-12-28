/*
 * Red Rogue save converter engine. No dependencies; runs in a browser (window.RRSaveConvert)
 * and in Node (module.exports) so the patch page and the regression tests run the same code.
 *
 * A "package" (built by tools/save_compat/build_package.py) carries everything for one target
 * build: its schema, the schemas of every source it accepts, how to recognise those sources,
 * the migrations between them, and (when recovery is offered) a verified post-reset template.
 *
 *   identify(save, pkg)                       -> what the save is, or why it can't be read
 *   sourceFromRom(romSha256, pkg)             -> the untagged source a player's old ROM identifies
 *   convert(save, pkg, {source, mode})        -> {ok, bytes, report} or {ok: false, reason}
 *
 * Saves are raw 32 KiB MBC3 SRAM (.sav / .srm). Every function takes and returns Uint8Arrays and
 * never modifies its input.
 */
(function (root) {
  "use strict";

  var SRAM_SIZE = 0x8000;
  var BANK_SIZE = 0x2000;
  var MAGIC = [0x52, 0x52, 0x53, 0x47]; // "RRSG"

  function fail(code, message) {
    return { ok: false, code: code, reason: message };
  }

  function offsetOf(bank, address) {
    return bank * BANK_SIZE + (parseInt(address, 16) - 0xa000);
  }

  function sum8(bytes, start, length) {
    var d = 0;
    for (var i = 0; i < length; i++) d = (d + bytes[start + i]) & 0xff;
    return (~d) & 0xff;
  }

  function sramField(schema, label) {
    for (var i = 0; i < schema.sram.length; i++) if (schema.sram[i].label === label) return schema.sram[i];
    return null;
  }

  function wramField(schema, label) {
    for (var i = 0; i < schema.saved_wram.length; i++) if (schema.saved_wram[i].label === label) return schema.saved_wram[i];
    return null;
  }

  // Byte offset in the .sav of a saved-WRAM field (it lives inside one of the main save blocks).
  function wramOffset(schema, label) {
    var f = wramField(schema, label);
    if (!f) return -1;
    var block = sramField(schema, f.block);
    return offsetOf(block.bank, block.address) + f.offset;
  }

  function readHeader(save) {
    var o = offsetOf(1, "a040");
    var bytes = Array.prototype.slice.call(save, o, o + 8);
    var magic = bytes[0] === MAGIC[0] && bytes[1] === MAGIC[1] && bytes[2] === MAGIC[2] && bytes[3] === MAGIC[3];
    if (!magic) return { present: false };
    var id = bytes[4] | (bytes[5] << 8);
    var inverse = bytes[6] | (bytes[7] << 8);
    return { present: true, valid: ((~id) & 0xffff) === inverse, schemaId: id };
  }

  function writeHeader(save, schemaId) {
    var o = offsetOf(1, "a040");
    var inverse = (~schemaId) & 0xffff;
    var bytes = MAGIC.concat([schemaId & 0xff, schemaId >> 8, inverse & 0xff, inverse >> 8]);
    for (var i = 0; i < 8; i++) save[o + i] = bytes[i];
  }

  function checksumStatus(save, schema) {
    var out = {};
    schema.checksums.forEach(function (c) {
      var start = offsetOf(c.bank, c.start);
      var at = offsetOf(c.at_bank, c.at);
      out[c.name] = sum8(save, start, c.length) === save[at];
    });
    return out;
  }

  function recomputeChecksums(save, schema, names) {
    schema.checksums.forEach(function (c) {
      if (names && names.indexOf(c.name) < 0) return;
      save[offsetOf(c.at_bank, c.at)] = sum8(save, offsetOf(c.bank, c.start), c.length);
    });
  }

  // Structural checks a real save from this schema always passes. A failure means corrupt data,
  // or a save from some other layout that happens to share a checksum.
  function boundsProblems(save, schema) {
    var problems = [];
    function byte(label) {
      var o = wramOffset(schema, label);
      return o < 0 ? null : save[o];
    }
    var name = wramOffset(schema, "wPlayerName");
    var terminated = false;
    for (var i = 0; i < 11; i++) if (save[name + i] === 0x50) terminated = true;
    if (!terminated || save[name] === 0x50) problems.push("the player name is missing or unterminated");
    var party = byte("wPartyCount");
    if (party === null || party > 6) problems.push("party count " + party + " is more than 6");
    else {
      var species = wramOffset(schema, "wPartySpecies");
      if (save[species + party] !== 0xff) problems.push("the party list isn't terminated after " + party + " Pokemon");
    }
    var box = byte("wBoxCount");
    if (box === null || box > 20) problems.push("current box count " + box + " is more than 20");
    var boxNum = byte("wCurrentBoxNum");
    if (boxNum !== null && (boxNum & 0x7f) >= 12) problems.push("current box number " + (boxNum & 0x7f) + " is past box 12");
    return problems;
  }

  // What a save is, according to this package. Never trusts a header alone: the main checksum
  // and the structure must agree with the schema it names.
  function identify(save, pkg) {
    if (!(save instanceof Uint8Array)) return fail("type", "expected the save's bytes");
    if (save.length !== SRAM_SIZE) {
      if (save.length > SRAM_SIZE && save.length <= SRAM_SIZE + 64)
        return fail("wrapped", "This file is " + save.length + " bytes: an emulator added extra data after the save. " +
          "Export a raw 32 KB .sav (in mGBA: File > Export save; most emulators have a 'raw' or '.sav' option).");
      if (save.length > 0x10000)
        return fail("state", "This looks like an emulator save state, not a battery save. Use the game's own save " +
          "file (.sav or .srm), not a state (.ss1, .sn1, .state, ...).");
      return fail("size", "A Red Rogue save is exactly 32768 bytes; this file is " + save.length + ".");
    }
    var header = readHeader(save);
    if (header.present) {
      if (!header.valid) return fail("header", "The save's header is damaged, so its layout can't be trusted.");
      var schema = pkg.schemas[String(header.schemaId)];
      if (!schema) return fail("unknown_schema", "This save uses save format " + header.schemaId +
        ", which this build's converter doesn't know. Pick a newer build on this page, or ask the developers.");
      return checkAgainst(save, schema, { tagged: true, source: String(header.schemaId) });
    }
    return { ok: true, tagged: false, needsRom: true,
      reason: "This save has no format tag, so it comes from an older build. Pick the patched ROM you played it with " +
        "so the converter can tell which build that was." };
  }

  function checkAgainst(save, schema, result) {
    var sums = checksumStatus(save, schema);
    if (!sums.main) return fail("checksum", "The save's main checksum doesn't match: the file is damaged, or it isn't " +
      "from the build you picked.");
    var problems = boundsProblems(save, schema);
    if (problems.length) return fail("bounds", "The save doesn't look like a Red Rogue save from that build: " + problems.join("; ") + ".");
    result.ok = true;
    result.checksums = sums;
    return result;
  }

  function sourceFromRom(romSha256, pkg) {
    var hash = String(romSha256).toLowerCase();
    for (var i = 0; i < pkg.sources.length; i++) {
      var s = pkg.sources[i];
      if (s.rom_sha256.indexOf(hash) >= 0) return s;
    }
    return null;
  }

  function findMigration(pkg, from) {
    for (var i = 0; i < pkg.migrations.length; i++) if (pkg.migrations[i].from === from) return pkg.migrations[i];
    return null;
  }

  // Migration steps, by name. Each takes (bytes, fromSchema, toSchema) and edits the copy in place,
  // or returns a refusal string. They are explicit on purpose: a matching label name never proves
  // two fields mean the same thing.
  // SRAM labels renamed in place, new name -> old name (schema 26: ELEMENT PRISM -> ELEMENT BOY).
  var RENAMED_SRAM = { sElementBoyType: "sElementPrismType", sElementBoyCartridges: "sPrismCartridges" };

  var STEPS = {
    // Same layout and meaning (tools/save_schema.py diff --ignore-header said identical): only the
    // header is new, and it sits in padding no checksum covers.
    tag: function () { return null; },

    // Schema 1 -> 2 (2026-10-03): the three item count arrays grew to their slot sizes
    // (wRecoveryItemCounts 21 -> 24, wStatItemCounts 15 -> 24, wValuableItemCounts 4 -> 8).
    // Every byte from the field after them (wNumBagItems) to the end of the bank-1 save
    // sections (rest of the main block, sprite/party/box data, the main checksum, the Final
    // Team Archive and the Procedural Facility state) moved up by the total growth unchanged,
    // so it is shifted as one run; the archive's own checksums travel with their data.
    // Each count array keeps its old entries at the same indices, and the new spare slots are
    // 0, as a new game leaves them. Old saves counted PP UP / M.GENE / M.TOME in the
    // Pearl / Big Pearl / Nugget bytes (the array was one table too short); those bytes can't
    // be split, so they stay Valuable counts.
    itemCountSlots: function (bytes, from, to) {
      var src = new Uint8Array(bytes);
      var arrays = ["wRecoveryItemCounts", "wStatItemCounts", "wValuableItemCounts"];
      var growth = 0;
      for (var i = 0; i < arrays.length; i++) {
        var a = wramField(from, arrays[i]), b = wramField(to, arrays[i]);
        if (!a || !b || b.size < a.size) return "item count layout not recognised (" + arrays[i] + ")";
        growth += b.size - a.size;
      }
      var mainFrom = sramField(from, "sMainData"), mainTo = sramField(to, "sMainData");
      if (mainTo.size - mainFrom.size !== growth) return "main save block grew by an unexpected amount";
      var start = wramOffset(from, "wNumBagItems");
      if (wramOffset(to, "wNumBagItems") - start !== growth) return "wNumBagItems did not move by the item count growth";
      // The shifted run ends at the last bank-1 label at or after it; each of those labels must
      // have moved by exactly the growth, and nothing in the old save may sit where the run lands.
      var end = start;
      for (var j = 0; j < from.sram.length; j++) {
        var f = from.sram[j];
        var o = offsetOf(f.bank, f.address);
        if (f.bank !== 1 || o < start) continue;
        var t = sramField(to, f.label);
        if (!t || offsetOf(t.bank, t.address) - o !== growth || t.size !== f.size)
          return "save field " + f.label + " did not move by the item count growth";
        end = Math.max(end, o + f.size);
      }
      for (var k = 0; k < from.sram.length; k++) {
        var g = from.sram[k], go = offsetOf(g.bank, g.address);
        if (go >= end && go < end + growth) return "the shifted save data would overwrite " + g.label;
      }
      for (var n = end - 1; n >= start; n--) bytes[n + growth] = src[n];
      for (var m = 0; m < arrays.length; m++) {
        var oldF = wramField(from, arrays[m]), newF = wramField(to, arrays[m]);
        var so = wramOffset(from, arrays[m]), d = wramOffset(to, arrays[m]);
        for (var p = 0; p < newF.size; p++) bytes[d + p] = p < oldF.size ? src[so + p] : 0;
      }
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 2 -> 3 (2026-10-03): the two vanilla list inventories were deleted from the main
    // block: the legacy bag (wNumBagItems .. before wBagPocketsFlags, 8 bytes) and the PC item
    // box (wNumBoxItems .. before wCurrentBoxNum, 102 bytes). Neither held anything Red Rogue
    // uses: items in no pocket have no use, and nothing deposited into the PC box. Every byte
    // after each hole, to the end of the bank-1 save sections, moves down by the bytes removed
    // before it, unchanged; the archive's own checksums travel with their data.
    legacyInventoriesRemoved: function (bytes, from, to) {
      var src = new Uint8Array(bytes);
      var holes = [["wNumBagItems", "wBagPocketsFlags", 8], ["wNumBoxItems", "wCurrentBoxNum", 102]];
      var spans = [], removed = 0;
      for (var i = 0; i < holes.length; i++) {
        var s = wramOffset(from, holes[i][0]), e = wramOffset(from, holes[i][1]);
        if (s < 0 || e < 0 || e - s !== holes[i][2]) return "save field " + holes[i][0] + " not recognised";
        removed += e - s;
        if (wramOffset(to, holes[i][1]) !== e - removed) return "save field " + holes[i][1] + " did not move as expected";
        spans.push([s, e]);
      }
      var mainFrom = sramField(from, "sMainData"), mainTo = sramField(to, "sMainData");
      if (mainFrom.size - mainTo.size !== removed) return "main save block shrank by an unexpected amount";
      function removedBefore(o) {
        var n = 0;
        for (var k = 0; k < spans.length; k++) if (spans[k][1] <= o) n += spans[k][1] - spans[k][0];
        return n;
      }
      var start = spans[0][0], end = start;
      for (var j = 0; j < from.sram.length; j++) {
        var f = from.sram[j], o = offsetOf(f.bank, f.address);
        if (f.bank !== 1 || o < start) continue;
        var t = sramField(to, f.label);
        if (!t || o - offsetOf(t.bank, t.address) !== removedBefore(o) || t.size !== f.size)
          return "save field " + f.label + " did not move as expected";
        end = Math.max(end, o + f.size);
      }
      var dst = start;
      for (var n = start; n < end; n++) {
        var inHole = false;
        for (var h = 0; h < spans.length; h++) if (n >= spans[h][0] && n < spans[h][1]) inHole = true;
        if (!inHole) bytes[dst++] = src[n];
      }
      for (; dst < end; dst++) bytes[dst] = 0; // past the new end of the bank-1 data: unused
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 3 -> 4 (2026-10-06): a new SRAM bank 2 section, "Reward Offer DVs SRAM"
    // (sRogueOfferDVs 6 bytes + sRogueOfferDVTag 3 bytes), right after the fallen log. Nothing
    // moved and no checksum covers it. Zeroed, as a new game leaves it (RogueOfferDVsClear): a
    // zero tag matches no offer, so each offer rolls its DVs the first time it is looked at.
    rogueOfferDVsAdded: function (bytes, from, to) {
      for (var i = 0; i < from.sram.length; i++) {
        var f = from.sram[i], t = sramField(to, f.label);
        if (!t || t.bank !== f.bank || t.address !== f.address || t.size !== f.size)
          return "save field " + f.label + " moved, which this step does not expect";
      }
      if (sramField(from, "sRogueOfferDVs")) return "this save already has reward offer DVs";
      var dvs = sramField(to, "sRogueOfferDVs"), tags = sramField(to, "sRogueOfferDVTag");
      if (!dvs || !tags || dvs.size !== 6 || tags.size !== 3 || dvs.bank !== tags.bank ||
          offsetOf(tags.bank, tags.address) !== offsetOf(dvs.bank, dvs.address) + dvs.size)
        return "reward offer DV layout not recognised";
      var start = offsetOf(dvs.bank, dvs.address), end = start + dvs.size + tags.size;
      for (var j = 0; j < from.sram.length; j++) {
        var g = from.sram[j], go = offsetOf(g.bank, g.address);
        if (g.size && go < end && go + g.size > start) return "the reward offer DVs would overwrite " + g.label;
      }
      for (var n = start; n < end; n++) bytes[n] = 0;
      return null;
    },

    // Schema 4 -> 5 (2026-10-07): wPlayerStarterForm, one byte carved from the pad after
    // wFossilMon in the main block, so nothing moved. Zeroed (the base form), as a new game
    // leaves it, and the main checksum recomputed since the block covers it.
    playerStarterFormAdded: function (bytes, from, to) {
      for (var i = 0; i < from.sram.length; i++) {
        var f = from.sram[i], t = sramField(to, f.label);
        if (!t || t.bank !== f.bank || t.address !== f.address || t.size !== f.size)
          return "save field " + f.label + " moved, which this step does not expect";
      }
      if (wramField(from, "wPlayerStarterForm")) return "this save already has a starter form";
      var fossil = wramOffset(from, "wFossilMon"), form = wramOffset(to, "wPlayerStarterForm");
      if (fossil < 0 || wramOffset(to, "wFossilMon") !== fossil || form !== fossil + 1)
        return "starter form layout not recognised";
      bytes[form] = 0;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 5 -> 6 (2026-10-08): SRAM $BD00-$BDFF is reserved in every bank, because the EverDrive
    // X7's in-game menu covers that page until power-off (measured on hardware; end of
    // ram/sram.asm, PFOREST_X7_INVESTIGATION.md). Everything that lived in the page moved out:
    //   - sProcForestStagingBuffer left bank 0's "Sprite Buffers" for its own section at $BE00 and
    //     became COMPACT: 20 rows x 20 blocks (400 bytes) instead of the old copy of wOverworldMap's
    //     stride (600 bytes: base 81, stride 26; the other 200 bytes were never written). So the
    //     bank-0 fields after it (forest/stage-event state) moved down 600 bytes.
    //   - sProcFacilityRoomBuf (bank 1) was deleted: dead, never referenced.
    //   - sFallenLog (bank 2) shrank 12 -> 10 entries; the reward offer DVs moved down after it.
    // Every other field keeps its address. Each surviving field is copied by label from a snapshot
    // of the source (same bank, same meaning), the forest map is repacked row by row, the log keeps
    // its first 10 entries, and wFallenCount is clamped to the new capacity (main checksum redone).
    // The diff also shows FORM_REC_SIZE $28 -> $29 and MINIBOSS_RANDOM_FILL removed: both are ROM
    // data (form-record stride, a marker in ROM team tables) that no save can hold.
    // Schema 6 -> 7 (2026-10-09): wGymChoice, the gym-next lobby's latched pair of gyms (player
    // feedback #1), took the saved pad byte after wCreditsEarnedThisRun (wExpAllLevel's old slot,
    // retired 2026-09-28; an old save may still hold 0-3 there). Nothing moved. Zeroed: nothing
    // latched, so the next gym-next lobby rolls a fresh pair, as after a badge.
    gymChoiceAdded: function (bytes, from, to) {
      for (var i = 0; i < from.sram.length; i++) {
        var f = from.sram[i], t = sramField(to, f.label);
        if (!t || t.bank !== f.bank || t.address !== f.address || t.size !== f.size)
          return "save field " + f.label + " moved, which this step does not expect";
      }
      if (wramField(from, "wGymChoice")) return "this save already has a gym choice";
      var credits = wramOffset(from, "wCreditsEarnedThisRun"), choice = wramOffset(to, "wGymChoice");
      if (credits < 0 || wramOffset(to, "wCreditsEarnedThisRun") !== credits || choice !== credits + 1)
        return "gym choice layout not recognised";
      bytes[choice] = 0;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 7 -> 8 (2026-10-11): wDayCareDepositBattleCount / ...2 (the wBattleCount snapshot taken
    // when a mon goes into daycare slot 1 / 2) left unsaved union scratch, where they were ONE shared
    // byte, for the two pad bytes after wCurMapScript. Nothing moved. An old save never stored a
    // count, so both are set to the save's wBattleCount: a mon already in daycare counts as deposited
    // now (grows after the next battle, free until then) instead of charging for every battle of
    // the run.
    dayCareDepositCountsSaved: function (bytes, from, to) {
      for (var i = 0; i < from.sram.length; i++) {
        var f = from.sram[i], t = sramField(to, f.label);
        if (!t || t.bank !== f.bank || t.address !== f.address || t.size !== f.size)
          return "save field " + f.label + " moved, which this step does not expect";
      }
      if (wramField(from, "wDayCareDepositBattleCount")) return "this save already has daycare deposit counts";
      var script = wramOffset(from, "wCurMapScript"), one = wramOffset(to, "wDayCareDepositBattleCount");
      var two = wramOffset(to, "wDayCareDepositBattleCount2"), battles = wramOffset(from, "wBattleCount");
      if (script < 0 || battles < 0 || wramOffset(to, "wCurMapScript") !== script ||
          wramOffset(to, "wBattleCount") !== battles || one !== script + 1 || two !== script + 2)
        return "daycare deposit count layout not recognised";
      bytes[one] = bytes[battles];
      bytes[two] = bytes[battles];
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 8 -> 9: append the raw theft holder to Main Data's transaction.
    stolenSaveSnapshotAdded: function (bytes, from, to) {
      var src = new Uint8Array(bytes);
      var oldMain = sramField(from, "sMainData"), newMain = sramField(to, "sMainData");
      var holder = sramField(from, "sStolenRecord");
      var snapshot = wramField(to, "wStolenSaveSnapshot");
      if (!oldMain || !newMain || !holder || !snapshot || snapshot.size !== 57 ||
          newMain.size !== oldMain.size + 57 ||
          wramOffset(to, "wStolenSaveSnapshot") !== offsetOf(oldMain.bank, oldMain.address) + oldMain.size)
        return "theft snapshot layout not recognised";
      // Snapshot source bytes before shifting overlapping bank-1 save blocks.
      for (var i = 0; i < from.sram.length; i++) {
        var f = from.sram[i], t = sramField(to, f.label);
        if (!t || f.bank !== t.bank || (f.label !== "sMainData" && f.size !== t.size))
          return "save field " + f.label + " changed unexpectedly";
        var oldOffset = offsetOf(f.bank, f.address), newOffset = offsetOf(t.bank, t.address);
        var expected = f.bank === oldMain.bank && oldOffset >= offsetOf(oldMain.bank, oldMain.address) + oldMain.size ? 57 : 0;
        if (newOffset - oldOffset !== expected)
          return "save field " + f.label + " moved unexpectedly";
        var size = f.label === "sMainData" ? oldMain.size : f.size;
        bytes.set(src.subarray(offsetOf(f.bank, f.address), offsetOf(f.bank, f.address) + size),
                  offsetOf(t.bank, t.address));
      }
      var raw = offsetOf(holder.bank, holder.address);
      bytes.set(src.subarray(raw, raw + 57), wramOffset(to, "wStolenSaveSnapshot"));
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 9 -> 10: dedicated rental state, all zero for a legacy save.
    // Schema 10 -> 11 (2026-10-13): wroguenpctradeform, the form of the random trade's offered
    // mon, took the first byte of the saved pad after wOptions3. Nothing moved. Zeroed: form 0,
    // the plain species, which is what an offer rolled before this change delivered anyway.
    // Schema 11 -> 12: immutable loss record uses only previously free bytes.
    // Converting a main save never imports an active source transaction.
    runRecordsAdded: function (bytes, from, to) {
      var names = ["wRunRecordCount", "wRunRecordsFirst", "wRunRecordsLast",
                   "wRunTimerState", "wRunTimerHours", "wRunTimerMinutes", "wRunTimerSeconds", "wRunTimerFrames"];
      var sizes = [1, 9, 6, 1, 1, 1, 1, 1];
      for (var i = 0; i < names.length; i++) {
        var f = wramField(to, names[i]), at = wramOffset(to, names[i]);
        if (!f || f.size !== sizes[i] || at < 0) return "run records layout not recognised";
        bytes.fill(0, at, at + sizes[i]);
      }
      // A source loss journal names its exact schema. Never carry it across conversion.
      var error = STEPS.lossRecoveryAdded(bytes, from, to);
      if (error) return error;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 16 -> 17: seven unused saved follower bytes become independent
    // encounter state. Nothing moves; old runs receive no optional encounter.
    optionalEncounterAdded: function (bytes, from, to) {
      var names = ["wOptionalEncounterSpecies", "wOptionalEncounterPackage", "wOptionalEncounterLevel",
        "wOptionalEncounterState", "wOptionalEncounterMap", "wOptionalEncounterScript", "wOptionalEncounterBattle"];
      var start = wramOffset(to, names[0]), pad = wramOffset(from, "wFollowerLedgeLatch");
      if (pad < 0 || start !== pad + 1 || wramOffset(to, "wFollowerDataEnd") !== wramOffset(from, "wFollowerDataEnd"))
        return "optional encounter padding layout not recognised";
      for (var i = 0; i < names.length; i++) {
        if (wramField(from, names[i]) || wramOffset(to, names[i]) !== start + i)
          return "optional encounter fields not recognised";
        bytes[start + i] = 0;
      }
      // The immutable direct-loss record includes its schema in the CRC'd
      // header. Invalidate the old snapshot, as with the prior state additions.
      var error = STEPS.lossRecoveryAdded(bytes, from, to);
      if (error) return error;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 17 -> 18 (2026-11-03, Pokedex forms): wPokedexFormOwned/Seen (7 bytes each) are
    // inserted right after wPokedexSeen, and five dead vanilla pads later in the main block are
    // removed (2 after wObjectDataPointerTemp, 4 after wGrassTile, 1 after wCurrentBoxNum, 7 after
    // wToggleableObjectFlags, 1 after wToggleableObjectList): +14 - 15, so the main block shrinks
    // by 1 and everything after it in bank 1 moves down 1. The main block is rebuilt byte by byte
    // (insert, skip the holes); the rest of bank 1 moves as one run, as in followerPadTrimmed.
    // The new arrays credit only forms the save provably holds right now (party, current box,
    // every stored box when boxes have been switched, both daycare slots); an old save cannot say
    // which forms were caught and released. The base flags keep their old meaning, which may
    // include credit earned by a form (documented overcredit). The loss record is cleared.
    dexFormsAdded: function (bytes, from, to) {
      var INSERT = 14, PADS = [["wObjectDataPointerTemp", 2, 2], ["wGrassTile", 1, 4],
        ["wCurrentBoxNum", 1, 1], ["wToggleableObjectFlagsEnd", 0, 7], ["wToggleableObjectList", 33, 1]];
      if (wramField(from, "wPokedexFormOwned")) return "this save already has form Pokedex flags";
      var seen = wramOffset(from, "wPokedexSeen"), owned = wramOffset(to, "wPokedexFormOwned");
      var mainFrom = sramField(from, "sMainData"), mainTo = sramField(to, "sMainData");
      var mainStart = offsetOf(mainFrom.bank, mainFrom.address);
      if (seen < 0 || wramOffset(to, "wPokedexSeen") !== seen || owned !== seen + 32 ||
          wramOffset(to, "wPokedexFormSeen") !== owned + 7 || mainTo.address !== mainFrom.address)
        return "form Pokedex layout not recognised";
      var holes = [], removed = 0;
      for (var i = 0; i < PADS.length; i++) {
        var at = wramOffset(from, PADS[i][0]);
        if (at < 0) return "save field " + PADS[i][0] + " not recognised";
        holes.push([at + PADS[i][1], at + PADS[i][1] + PADS[i][2]]);
        removed += PADS[i][2];
      }
      var delta = INSERT - removed; // -1
      if (mainTo.size - mainFrom.size !== delta) return "main save block changed by an unexpected amount";
      function shiftOf(o) { // old main-block offset -> how far its byte moves
        if (o < owned) return 0;
        var s = INSERT;
        for (var h = 0; h < holes.length; h++) if (holes[h][1] <= o) s -= holes[h][1] - holes[h][0];
        return s;
      }
      // Every main-block field must land where the rebuild puts it (wPokedexSeenEnd, the empty
      // label at the insertion point, legitimately stays put).
      for (var j = 0; j < from.saved_wram.length; j++) {
        var f = from.saved_wram[j];
        if (f.block !== "sMainData" || f.label === "wPokedexSeenEnd") continue;
        var t = wramField(to, f.label);
        if (!t) return "save field " + f.label + " was removed, which this step does not expect";
        var fo = wramOffset(from, f.label);
        if (wramOffset(to, f.label) - fo !== shiftOf(fo)) return "save field " + f.label + " did not move as expected";
      }
      var src = new Uint8Array(bytes);
      var oldEnd = mainStart + mainFrom.size, newEnd = mainStart + mainTo.size;
      // Bank-1 labels after the main block move by delta (floating) or stay (fixed-org).
      var last = oldEnd, fixed = [];
      for (var k = 0; k < from.sram.length; k++) {
        var g = from.sram[k], go = offsetOf(g.bank, g.address);
        if (g.bank !== 1 || go < oldEnd) continue;
        var gt = sramField(to, g.label), d = gt ? offsetOf(gt.bank, gt.address) - go : null;
        if (!gt || (d !== delta && d !== 0) || gt.size !== g.size) return "save field " + g.label + " did not move as expected";
        if (d === delta) last = Math.max(last, go + g.size);
        else fixed.push([g.label, go]);
      }
      for (var q = 0; q < fixed.length; q++)
        if (fixed[q][1] < last) return "save field " + fixed[q][0] + " sits inside the shifted data";
      // Rebuild: the run after the main block, then the main block itself.
      for (var n = oldEnd; n < last; n++) bytes[n + delta] = src[n];
      for (var z = last + delta; z < last; z++) bytes[z] = 0; // vacated by the shift
      for (var m = mainStart; m < oldEnd; m++) {
        var inHole = false;
        for (var hh = 0; hh < holes.length; hh++) if (m >= holes[hh][0] && m < holes[hh][1]) inHole = true;
        if (!inHole) bytes[m + shiftOf(m)] = src[m];
      }
      bytes.fill(0, owned, owned + INSERT);
      if (newEnd !== mainStart + mainFrom.size + delta) return "main save block end not recognised";
      var heldError = STEPS.creditHeldForms(bytes, to);
      if (heldError) return heldError;
      var error = STEPS.lossRecoveryAdded(bytes, from, to);
      if (error) return error;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Sets wPokedexFormOwned/Seen for every cataloged form held in `bytes` (already in `to`'s
    // layout). DEX_FORMS is data/pokemon/dex_forms.asm resolved to internal species ids;
    // test_engine.js checks it against the schema's constants. Not a step on its own.
    creditHeldForms: function (bytes, to) {
      var DEX_FORMS = [[165,1],[166,1],[85,1],[96,1],[97,1],[82,1],[83,1],[100,1],[59,1],[59,2],
        [118,1],[118,2],[77,1],[77,2],[144,1],[144,2],[33,1],[20,1],[24,1],[155,1],[169,1],[39,1],
        [49,1],[163,1],[164,1],[37,1],[8,1],[54,1],[64,1],[13,1],[136,1],[6,1],[141,1],[10,1],
        [145,1],[143,1],[42,1],[60,1],[60,2],[60,3],[105,1],[105,2],[104,1],[104,2],[103,1],[74,1],
        [75,1],[73,1],[195,1],[196,1],[198,1]];
      var FORM_MASK = 0x60;
      var ownedAt = wramOffset(to, "wPokedexFormOwned"), seenAt = wramOffset(to, "wPokedexFormSeen");
      if (ownedAt < 0 || seenAt < 0) return "form Pokedex fields not recognised";
      STEPS.forEachHeldMon(bytes, to, function (species, catchRate) {
        var form = (catchRate & FORM_MASK) >> 5;
        if (!form) return;
        for (var i = 0; i < DEX_FORMS.length; i++) {
          if (DEX_FORMS[i][0] !== species || DEX_FORMS[i][1] !== form) continue;
          bytes[ownedAt + (i >> 3)] |= 1 << (i & 7);
          bytes[seenAt + (i >> 3)] |= 1 << (i & 7);
          return;
        }
      });
      return null;
    },

    // Sets wSpecialCollected for every special form held in `bytes` (`to`'s layout). The tables are
    // custom_functions/special_collection.asm resolved to internal species ids; test_engine.js
    // checks them against it. An old save cannot say what was released. Not a step on its own.
    creditHeldSpecials: function (bytes, to) {
      var PACKAGES = [[17,1],[145,1],[84,2],[106,3],[41,3],[126,3],[43,4],[44,5],[64,6],[15,7],[168,7],[16,7],
        [33,8],[20,8],[125,9],[76,10],[34,11],[132,12],[176,13],[178,13],[180,13],[47,14],[128,14]];
      var FORMS = [[131,1,0]];
      var BIT_SPECIAL_FORM = 0x08, FORM_MASK = 0x60;
      var at = wramOffset(to, "wSpecialCollected");
      if (at < 0) return "special collection field not recognised";
      function set(id) { bytes[at + (id >> 3)] |= 1 << (id & 7); }
      STEPS.forEachHeldMon(bytes, to, function (species, catchRate) {
        var i;
        if (catchRate & BIT_SPECIAL_FORM) {
          for (i = 0; i < PACKAGES.length; i++) if (PACKAGES[i][0] === species) { set(PACKAGES[i][1]); return; }
          return;
        }
        var form = (catchRate & FORM_MASK) >> 5;
        for (i = 0; i < FORMS.length; i++) if (FORMS[i][0] === species && FORMS[i][1] === form) { set(FORMS[i][2]); return; }
      });
      return null;
    },

    // visit(species, catchRate) for every mon a save provably holds: party, current box, every
    // stored box once boxes have been switched, both daycare slots. Not a step on its own.
    forEachHeldMon: function (bytes, to, visit) {
      var CATCH_RATE = 7, PARTY_STRIDE = 44, BOX_STRIDE = 33, PER_BOX = 20;
      // count byte, species list (cap + 1), then the structs
      function scan(base, cap, stride) {
        var count = bytes[base];
        if (count > cap) return; // never initialised ($FF) or not a list
        for (var s = 0; s < count; s++) {
          var mon = base + cap + 2 + s * stride;
          visit(bytes[mon], bytes[mon + CATCH_RATE]);
        }
      }
      scan(wramOffset(to, "wPartyCount"), 6, PARTY_STRIDE);
      scan(wramOffset(to, "wBoxCount"), PER_BOX, BOX_STRIDE);
      var boxNum = bytes[wramOffset(to, "wCurrentBoxNum")];
      if (boxNum & 0x80) { // stored boxes are only initialised once the player has switched boxes
        for (var b = 1; b <= 12; b++) {
          if (b - 1 === (boxNum & 0x7f)) continue; // the current box's stored copy is stale
          var box = sramField(to, "sBox" + b);
          if (box) scan(offsetOf(box.bank, box.address), PER_BOX, BOX_STRIDE);
        }
      }
      var cares = [["wDayCareInUse", "wDayCareMon"], ["wDayCareInUse2", "wDayCareMon2"]];
      for (var c = 0; c < cares.length; c++) {
        var use = wramOffset(to, cares[c][0]), mon = wramOffset(to, cares[c][1]);
        if (use >= 0 && mon >= 0 && bytes[use] === 1) visit(bytes[mon], bytes[mon + CATCH_RATE]);
      }
    },

    // Schema 18 -> 19 (2026-11-04, PC Records): the furthest-run table and the special collection
    // flags take three saved pads, nothing moves. An old save has no record of how far past runs
    // got, so the table starts empty. The loss record names its schema, so it is cleared.
    recordsAdded: function (bytes, from, to) {
      var carved = [["wFurthestRunsFirst", "wWhichDungeonWarp", 1, 8], ["wFurthestRunsLast", "wCompletedInGameTradeFlags", 2, 2],
        ["wSpecialCollected", "wWarpedFromWhichMap", 1, 2]];
      for (var i = 0; i < carved.length; i++) {
        var at = wramOffset(to, carved[i][0]), before = wramOffset(from, carved[i][1]);
        if (wramField(from, carved[i][0]) || before < 0 || at !== before + carved[i][2])
          return "records padding layout not recognised";
        bytes.fill(0, at, at + carved[i][3]);
      }
      var error = STEPS.creditHeldSpecials(bytes, to) || STEPS.lossRecoveryAdded(bytes, from, to);
      if (error) return error;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 20 -> 21 (2026-11-14, run challenges): seven saved pads gain meaning, nothing moves.
    // An old save has chosen no run challenges and earned no badges or heat. Its run in progress
    // began before the run-start check existed, so every badge condition counts as broken
    // (wRunChallengeBroken = IRONMAN | SET STYLE | NO GIFTS); the next run start clears it. The loss
    // record names its schema, so it is cleared.
    runChallengesAdded: function (bytes, from, to) {
      var carved = [["wBestHeat", "wPlayerStarterForm", 1, 1], ["wChallengeBadges", "wStatusFlags1", 1, 1],
        ["wChallengeBadgesHi", "wStatusFlags4", 1, 1], ["wChallengeBadges2", "wStatusFlags5", 1, 1],
        ["wRunChallengeBroken", "wElite4Flags", 1, 1], ["wRunChallenges", "wCardKeyDoorX", 1, 2]];
      for (var i = 0; i < carved.length; i++) {
        var at = wramOffset(to, carved[i][0]), before = wramOffset(from, carved[i][1]);
        if (wramField(from, carved[i][0]) || before < 0 || at !== before + carved[i][2])
          return "run challenge padding layout not recognised";
        bytes.fill(0, at, at + carved[i][3]);
      }
      bytes[wramOffset(to, "wRunChallengeBroken")] = 0x03; // IRONMAN, SET STYLE broken
      var error = STEPS.lossRecoveryAdded(bytes, from, to);
      if (error) return error;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 21 -> 22: wRogueFlagsBitfield2 bit 7 was BIT_ROGUE_PREDICT_BADGES (the trainer card's
    // badge-slot reveal). Nothing has set it since 2026-10-09, but nothing cleared it either, so a
    // save from a run started before then may still hold it. It is now BIT_ROGUE_DEEP_FLOOR (the
    // player is on the procedural cave's floor 2); left set, a save made inside the cave would load
    // as floor 2 over floor 1's map state. Bits 0-6 (slot pulls, Shin Red VRAM/DMA flags) survive.
    deepFloorBitCleared: function (bytes, from, to) {
      var at = wramOffset(to, "wRogueFlagsBitfield2");
      if (at < 0 || wramOffset(from, "wRogueFlagsBitfield2") !== at)
        return "rogue flags layout not recognised";
      bytes[at] &= 0x7f;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 19 -> 20: wStatusFlags4 bit 1 was vanilla's write-only BIT_UNKNOWN_4_1, set by every
    // trainer battle and never cleared, so nearly every old save holds it. It is now
    // BIT_LOBBY_HEAL_HANDLED, the lobby's once-per-visit heal-warning latch (cleared on each fresh
    // lobby entry). Left set, a save made in the lobby would skip the warning for that visit.
    // Cleared, the warning can still only fire for a hurt party, so a save made after a nurse heal
    // is not warned spuriously.
    lobbyHealLatchCleared: function (bytes, from, to) {
      var at = wramOffset(to, "wStatusFlags4");
      if (at < 0 || wramOffset(from, "wStatusFlags4") !== at)
        return "status flags layout not recognised";
      bytes[at] &= ~(1 << 1) & 0xff;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 13 -> 14: Endless depth/flags take the final two saved pad bytes.
    // Zero initializes an ordinary run, with no continuation pending.
    endlessAdded: function (bytes, from, to) {
      if (wramField(from, "wEndlessDepth")) return "this save already has Endless state";
      var form = wramOffset(from, "wroguenpctradeform");
      if (form < 0 || wramOffset(to, "wroguenpctradeform") !== form ||
          wramOffset(to, "wEndlessDepth") !== form + 1 || wramOffset(to, "wEndlessFlags") !== form + 2)
        return "Endless layout not recognised";
      bytes[form + 1] = 0;
      bytes[form + 2] = 0;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 14 -> 15 (2026-10-28, Crystal audio port): the follower's 128-byte reservation in the
    // main block (wFollowerDataStart .. wFollowerDataEnd) shrank to 28 bytes. The follower uses
    // its first 19; the 100 bytes removed are the end of the unused pad after wFollowerLedgeLatch,
    // never written. Every byte after the hole, to the end of the bank-1 save sections (rest of
    // the main block, sprite/party/box data, the main checksum, the Final Team Archive and the
    // Procedural Facility state), moves down 100 unchanged, as in legacyInventoriesRemoved; the
    // archive's own checksums travel with their data. The loss-recovery record changed layout
    // too (its body follows Main Data) and names its schema, so it is cleared, as at 12 -> 13.
    followerPadTrimmed: function (bytes, from, to) {
      var latch = wramOffset(from, "wFollowerLedgeLatch"), end = wramOffset(from, "wFollowerDataEnd");
      var was = wramField(from, "wFollowerLedgeLatch"), now = wramField(to, "wFollowerLedgeLatch");
      if (latch < 0 || end < 0 || !was || !now || was.size - now.size !== 100 || end !== latch + was.size ||
          wramOffset(to, "wFollowerLedgeLatch") !== latch || wramOffset(to, "wFollowerDataEnd") !== end - 100)
        return "follower pad layout not recognised";
      var start = end - 100;
      var mainFrom = sramField(from, "sMainData"), mainTo = sramField(to, "sMainData");
      if (mainFrom.size - mainTo.size !== 100) return "main save block shrank by an unexpected amount";
      // Labels after the hole either moved down 100 (the floating bank-1 sections) or kept their
      // address (fixed-org sections such as the loss-recovery spans), which must lie past the run.
      var src = new Uint8Array(bytes), last = start, fixed = [];
      for (var j = 0; j < from.sram.length; j++) {
        var f = from.sram[j], o = offsetOf(f.bank, f.address);
        if (f.bank !== 1 || o < start) continue;
        var t = sramField(to, f.label), d = t ? o - offsetOf(t.bank, t.address) : -1;
        if (!t || (d !== 100 && d !== 0) || t.size !== f.size)
          return "save field " + f.label + " did not move as expected";
        if (d === 100) last = Math.max(last, o + f.size);
        else fixed.push([f.label, o]);
      }
      for (var q = 0; q < fixed.length; q++)
        if (fixed[q][1] < last) return "save field " + fixed[q][0] + " sits inside the shifted data";
      for (var n = end; n < last; n++) bytes[n - 100] = src[n];
      for (var z = last - 100; z < last; z++) bytes[z] = 0; // past the new end of the bank-1 data: unused
      var error = STEPS.lossRecoveryAdded(bytes, from, to);
      if (error) return error;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 22 -> 23 (2026-11-19, Bridge records): wBridgeSelectedEffects grew from two
    // [owner, effect] records to four. Records 3-4 were inserted after record 2, so the array
    // stays contiguous; every byte after them, to the end of the bank-1 save sections (rest of the
    // main block, sprite/party/box data, the main checksum, the Final Team Archive and the
    // Procedural Facility state), moves UP 4 unchanged: followerPadTrimmed in the other direction.
    // The new records start empty (owner 0), as a new game has them. The loss-recovery record
    // names its schema, so it is cleared.
    bridgeRecordsAdded: function (bytes, from, to) {
      var GROW = 4;
      var end = wramOffset(from, "wBridgeSelectedEffectsEnd");
      var two = wramOffset(from, "wBridgeSelectedEffect2");
      if (end < 0 || two < 0 || end !== two + 1 || wramField(from, "wBridgeSelectedEffectOwner3") ||
          wramOffset(to, "wBridgeSelectedEffectOwner3") !== end ||
          wramOffset(to, "wBridgeSelectedEffectsEnd") !== end + GROW)
        return "bridge record layout not recognised";
      var mainFrom = sramField(from, "sMainData"), mainTo = sramField(to, "sMainData");
      if (mainTo.size - mainFrom.size !== GROW) return "main save block grew by an unexpected amount";
      // Labels after the insertion either moved up 4 (the floating bank-1 sections) or kept their
      // address (fixed-org sections such as the loss-recovery spans), which must lie past the
      // shifted run AND its 4-byte growth.
      var src = new Uint8Array(bytes), last = end, fixed = [];
      for (var j = 0; j < from.sram.length; j++) {
        var f = from.sram[j], o = offsetOf(f.bank, f.address);
        if (f.bank !== 1 || o < end) continue;
        var t = sramField(to, f.label), d = t ? offsetOf(t.bank, t.address) - o : -1;
        if (!t || (d !== GROW && d !== 0) || t.size !== f.size)
          return "save field " + f.label + " did not move as expected";
        if (d === GROW) last = Math.max(last, o + f.size);
        else fixed.push([f.label, o]);
      }
      for (var q = 0; q < fixed.length; q++)
        if (fixed[q][1] < last + GROW) return "save field " + fixed[q][0] + " sits inside the shifted data";
      for (var n = end; n < last; n++) bytes[n + GROW] = src[n];
      for (var z = end; z < end + GROW; z++) bytes[z] = 0; // records 3-4: empty
      var error = STEPS.lossRecoveryAdded(bytes, from, to);
      if (error) return error;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 23 -> 24 (2026-11-19, the Forest's generic route trainer): two new bank-0 SRAM bytes,
    // sForestGenericRow and sForestGenericCell, taken from free space, so no other field moves. (The
    // new event EVENT_BEAT_FOREST_GENERIC_TRAINER renumbered the events after it; flagsRenumbered,
    // listed before this step, translates those and leaves the new flag clear.) An old save made
    // inside a Forest rolled no trainer: row 0 ("none") and cell $fe ("no cell") keep him absent
    // until the next Forest's preload rolls one, as ForestGenericPatch/Place read them.
    forestGenericAdded: function (bytes, from, to) {
      if (sramField(from, "sForestGenericRow")) return "this save already has the Forest trainer";
      var row = sramField(to, "sForestGenericRow"), cell = sramField(to, "sForestGenericCell");
      if (!row || !cell || row.size !== 1 || cell.size !== 1) return "Forest trainer layout not recognised";
      for (var i = 0; i < from.sram.length; i++) {
        var f = from.sram[i], t = sramField(to, f.label);
        if (!t || t.bank !== f.bank || t.address !== f.address || t.size !== f.size)
          return "save field " + f.label + " moved, which this step does not expect";
      }
      bytes[offsetOf(row.bank, row.address)] = 0;
      bytes[offsetOf(cell.bank, cell.address)] = 0xfe;
      return null;
    },

    // Schema 24 -> 25 (2026-11-20, the generic route trainer in every wild area): the two SRAM
    // bytes were renamed sWildGenericRow/Cell at the same addresses, and sWildGenericFloor was
    // added from free space after them; nothing moved. The defeat flags left the event table for
    // wWildGenericBeaten, a main-data pad byte (no main-data field moved); flagsRenumbered, listed
    // before this step, translates the renumbered events by name and drops the retired
    // EVENT_BEAT_FOREST_GENERIC_TRAINER. An old save made inside a wild area keeps no trainer:
    // row 0, cell $fe, floor 0 and an unbeaten byte, until the next area's preload rolls one (an
    // old Forest's row would otherwise name a pool row in whatever area the save is in).
    wildGenericAdded: function (bytes, from, to) {
      if (wramField(from, "wWildGenericBeaten")) return "this save already has the wild generic trainer";
      var renamed = { sForestGenericRow: "sWildGenericRow", sForestGenericCell: "sWildGenericCell" };
      for (var i = 0; i < from.sram.length; i++) {
        var f = from.sram[i], t = sramField(to, renamed[f.label] || f.label);
        if (!t || t.bank !== f.bank || t.address !== f.address || t.size !== f.size)
          return "save field " + f.label + " moved, which this step does not expect";
      }
      var row = sramField(to, "sWildGenericRow"), cell = sramField(to, "sWildGenericCell");
      var floor = sramField(to, "sWildGenericFloor");
      if (!row || !cell || !floor) return "wild generic trainer layout not recognised";
      var beaten = wramOffset(to, "wWildGenericBeaten");
      if (beaten < 0) return "wWildGenericBeaten is not saved";
      if (wramOffset(to, "wNumSigns") !== wramOffset(from, "wNumSigns")
          || wramOffset(to, "wOptionalEncounterBattle") !== wramOffset(from, "wOptionalEncounterBattle"))
        return "the main data moved, which this step does not expect";
      bytes[offsetOf(row.bank, row.address)] = 0;
      bytes[offsetOf(cell.bank, cell.address)] = 0xfe;
      bytes[offsetOf(floor.bank, floor.address)] = 0;
      bytes[beaten] = 0;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 25 -> 26 (2026-11-25, reward offers' shiny rolls): sRogueOfferShiny, three bytes
    // appended to the reward offer section of SRAM bank 2, so only that section's end label moves.
    // $ff never beats the shiny odds, so an offer rolled before this stays as it was shown. The
    // ELEMENT PRISM identifiers became ELEMENT BOY (FOLLOWUPS #108): two SRAM labels renamed at
    // the same addresses, and the EVENT_PRISM_* events renamed at the same bits, which is why this
    // migration must NOT use flagsRenumbered (by name, they would look removed and cleared).
    rogueOfferShinyAdded: function (bytes, from, to) {
      if (sramField(from, "sRogueOfferShiny")) return "this save already has reward offer shiny rolls";
      var renamed = {};
      for (var name in RENAMED_SRAM) renamed[RENAMED_SRAM[name]] = name;
      var shiny = sramField(to, "sRogueOfferShiny"), tags = sramField(to, "sRogueOfferDVTag");
      if (!shiny || !tags || shiny.size !== 3 || shiny.bank !== tags.bank ||
          offsetOf(shiny.bank, shiny.address) !== offsetOf(tags.bank, tags.address) + tags.size)
        return "reward offer shiny layout not recognised";
      var start = offsetOf(shiny.bank, shiny.address), end = start + shiny.size;
      for (var i = 0; i < from.sram.length; i++) {
        var f = from.sram[i], t = sramField(to, renamed[f.label] || f.label);
        if (f.label === "sRogueOfferDVsEnd") continue; // the end label itself
        if (!t || t.bank !== f.bank || t.address !== f.address || t.size !== f.size)
          return "save field " + f.label + " moved, which this step does not expect";
        var o = offsetOf(f.bank, f.address);
        if (f.size && o < end && o + f.size > start) return "the shiny rolls would overwrite " + f.label;
      }
      for (var n = start; n < end; n++) bytes[n] = 0xff;
      return null;
    },

    // Schema 26 -> 27 (2026-11-27, the JOEY run challenge): wRunChallengesExt, run challenges
    // 16-23, takes the follower reservation's last spare saved byte right after
    // wWildGenericBeaten, so nothing moves. wChallengeBadges2 bit 5 (BIT_CHBADGE_JOEY) was never
    // set before. Both start as a new game has them: no challenge on, no badge.
    joeyChallengeAdded: function (bytes, from, to) {
      if (wramField(from, "wRunChallengesExt")) return "this save already has the JOEY challenge";
      var ext = wramOffset(to, "wRunChallengesExt"), beaten = wramOffset(from, "wWildGenericBeaten");
      if (ext < 0 || beaten < 0 || ext !== beaten + 1 || wramOffset(to, "wWildGenericBeaten") !== beaten)
        return "run challenge padding layout not recognised";
      if (wramOffset(to, "wNumSigns") !== wramOffset(from, "wNumSigns")
          || wramOffset(to, "wChallengeBadges2") !== wramOffset(from, "wChallengeBadges2"))
        return "the main data moved, which this step does not expect";
      bytes[ext] = 0;
      bytes[wramOffset(to, "wChallengeBadges2")] &= 0xdf;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 27 -> 28 (2026-12-15, Red and Green mini-bosses): wMiniBossCount was a plain count
    // (0-2) and is now count in bits 0-1, beaten bosses in bits 2-6, offer extension in bit 7.
    // The count and any pending offer (wRogueFlagsBitfield, codes 1-3 unchanged) carry over. Who was
    // beaten was never stored, so it starts empty: that boss can be offered once more this circuit.
    miniBossHistoryAdded: function (bytes, from, to) {
      var at = wramOffset(to, "wMiniBossCount");
      if (at < 0 || wramOffset(from, "wMiniBossCount") !== at) return "mini-boss count layout not recognised";
      bytes[at] = Math.min(bytes[at], 2);
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 28 -> 29 (2026-12-20, Cynthia): stage-event type 6 is STAGE_EVENT_CYNTHIA and two
    // trainer classes are appended; nothing moves and no stored value changes meaning for a save
    // made on schema 28, which never rolled type 6. The 2026-10-13 Money Match Gambler build did
    // store type 6, and such a save may have come through every migration since, so a saved
    // wStageEvent of type 6 (bits 0-2) is cleared to STAGE_EVENT_NONE, as an area without an event.
    cynthiaAdded: function (bytes, from, to) {
      var at = wramOffset(to, "wStageEvent");
      if (at < 0 || wramOffset(from, "wStageEvent") !== at) return "stage event layout not recognised";
      if ((bytes[at] & 0x07) === 6) {
        bytes[at] = 0;
        recomputeChecksums(bytes, to, ["main"]);
      }
      return null;
    },

    // Schema 29 -> 30 (2026-12-24, Pokedex order): new 155-192 = old 158-195, new 195-240 = old
    // 196-241, and the 14 later evolutions are 241-254 in National Dex order. 193-194 are reserved
    // for Espeon and Umbreon, whose flags are form flags, so their base bits are clear. The base
    // owned/seen flags are indexed by Pokedex number - 1; the form flags have ids of their own.
    // The loss record holds a copy of the old flags, so it is cleared.
    dexOrderChanged: function (bytes, from, to) {
      var labels = ["wPokedexOwned", "wPokedexSeen"], src = new Uint8Array(bytes);
      // Mismagius, Weavile, Magnezone, Lickilicky, Rhyperior, Tangrowth, Electivire, Magmortar,
      // Mamoswine, Porygon-Z, Sirfetch'd, Mr. Rime, Kleavor, Annihilape: their old numbers.
      var late = [157, 155, 245, 243, 247, 246, 250, 251, 156, 252, 244, 249, 248, 242];
      for (var i = 0; i < labels.length; i++) {
        var f = wramField(from, labels[i]), at = wramOffset(from, labels[i]);
        if (!f || f.size !== 32 || at < 0 || wramOffset(to, labels[i]) !== at)
          return "Pokedex layout not recognised";
        for (var dex = 155; dex <= 254; dex++) {
          var old = dex <= 192 ? dex + 3 : dex <= 194 ? 0 : dex <= 240 ? dex + 1 : late[dex - 241];
          var on = old && src[at + ((old - 1) >> 3)] & (1 << ((old - 1) & 7));
          var mask = 1 << ((dex - 1) & 7), n = at + ((dex - 1) >> 3);
          bytes[n] = on ? bytes[n] | mask : bytes[n] & ~mask & 0xff;
        }
      }
      recomputeChecksums(bytes, to, ["main"]);
      return STEPS.lossRecoveryAdded(bytes, from, to);
    },

    // Schema 30 -> 31 (2026-12-28, dolls in Pokedex order): the decoration ids in sRoomDecorSlots
    // were renumbered. moved[old id - 1] = new id. 0 is an empty spot; anything past 47 never named
    // a doll, so it becomes empty too. The owned bits did not move, and no checksum covers these
    // bytes. The loss record names its schema, so it is cleared.
    decorationsReordered: function (bytes, from, to) {
      var moved = [2, 3, 37, 26, 25, 28, 39, 8, 46, 47, 32, 23, 18, 12, 38, 6,
                   27, 40, 41, 42, 44, 7, 29, 31, 20, 45, 10, 4, 22, 33, 1, 13,
                   14, 21, 17, 30, 11, 16, 5, 19, 9, 24, 34, 35, 15, 36, 43];
      var f = sramField(from, "sRoomDecorSlots"), t = sramField(to, "sRoomDecorSlots");
      if (!f || !t || f.size !== 8 || t.size !== 8 || f.bank !== t.bank || f.address !== t.address)
        return "room decoration layout not recognised";
      var at = offsetOf(t.bank, t.address);
      for (var i = 0; i < 8; i++) bytes[at + i] = moved[bytes[at + i] - 1] || 0;
      return STEPS.lossRecoveryAdded(bytes, from, to);
    },

    lossRecoveryAdded: function (bytes, from, to) {
      var names = ["sLossRecovery1", "sLossRecovery2", "sLossRecovery3", "sLossRecoveryCRC", "sLossRecoveryValid"];
      for (var i = 0; i < names.length; i++) {
        var f = sramField(to, names[i]);
        if (!f) return "missing loss recovery field " + names[i];
        bytes.fill(0, offsetOf(f.bank, f.address), offsetOf(f.bank, f.address) + f.size);
      }
      return null;
    },

    tradeFormAdded: function (bytes, from, to) {
      for (var i = 0; i < from.sram.length; i++) {
        var f = from.sram[i], t = sramField(to, f.label);
        if (!t || t.bank !== f.bank || t.address !== f.address || t.size !== f.size)
          return "save field " + f.label + " moved, which this step does not expect";
      }
      if (wramField(from, "wroguenpctradeform")) return "this save already has a trade form";
      var options = wramOffset(from, "wOptions3"), form = wramOffset(to, "wroguenpctradeform");
      if (options < 0 || wramOffset(to, "wOptions3") !== options || form !== options + 1)
        return "trade form layout not recognised";
      bytes[form] = 0;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    // Schema 10 -> 11 (2026-10-14): event flags and toggles renumbered without their own schema bump
    // (Money Match / legendary trade / forest rest house work): 27 EVENT_* moved, 3 new; the 7
    // retired Safari item toggles and TOGGLE_PC_DOOR2_SIGN gave their slots to the rest-house
    // residents and TOGGLE_PC_RENTAL_OFFICIAL. Translated BY NAME: build_package.py computes the
    // table from the two schemas' constants and attaches it to the target schema
    // (flag_translation[from]), listing only bits whose meaning changed, as
    // [newBit, oldBits | null, default]: a bit takes the OR of its old bits, or its default
    // (events clear; a new toggle its new-game state; a bit that lost every name, clear).
    flagsRenumbered: function (bytes, from, to) {
      var table = to.flag_translation && to.flag_translation[String(from.schema_id)];
      if (!table) return "this package has no flag translation for save format " + from.schema_id;
      var src = new Uint8Array(bytes);
      for (var label in table) {
        var a = wramOffset(from, label), b = wramOffset(to, label), t = table[label];
        if (a < 0 || b < 0) return label + " is missing from the save format";
        if (wramField(to, label).size < t.bytes) return label + " is smaller than its flag count";
        for (var i = 0; i < t.bits.length; i++) {
          var nb = t.bits[i][0], olds = t.bits[i][1], on = !!t.bits[i][2];
          if (olds) {
            on = false;
            for (var j = 0; j < olds.length; j++) if (src[a + (olds[j] >> 3)] & (1 << (olds[j] & 7))) on = true;
          }
          if (on) bytes[b + (nb >> 3)] |= 1 << (nb & 7);
          else bytes[b + (nb >> 3)] &= ~(1 << (nb & 7)) & 0xff;
        }
      }
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    rentalRecordAdded: function (bytes, from, to) {
      var src = new Uint8Array(bytes);
      var oldMain = sramField(from, "sMainData"), newMain = sramField(to, "sMainData");
      var record = wramField(to, "wRentalRecord");
      var start = offsetOf(oldMain.bank, oldMain.address) + oldMain.size;
      if (!record || record.size !== 1 || newMain.size !== oldMain.size + 16 ||
          wramOffset(to, "wRentalRecord") !== start)
        return "rental record layout not recognised";
      for (var i = 0; i < from.sram.length; i++) {
        var f = from.sram[i], t = sramField(to, f.label);
        if (!t || f.bank !== t.bank || (f.label !== "sMainData" && f.size !== t.size))
          return "save field " + f.label + " changed unexpectedly";
        var oldOffset = offsetOf(f.bank, f.address), newOffset = offsetOf(t.bank, t.address);
        var expected = f.bank === oldMain.bank && oldOffset >= start ? 16 : 0;
        if (newOffset - oldOffset !== expected)
          return "save field " + f.label + " moved unexpectedly";
        var size = f.label === "sMainData" ? oldMain.size : f.size;
        bytes.set(src.subarray(oldOffset, oldOffset + size), newOffset);
      }
      bytes.fill(0, start, start + 16);
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    },

    x7MenuPageReserved: function (bytes, from, to) {
      var src = new Uint8Array(bytes);
      var PAGE_LO = 0xbd00, PAGE_HI = 0xbe00;
      var PF_SIZE = 20, PF_BASE = 81, PF_STRIDE = 26;
      var oldMap = sramField(from, "sProcForestStagingBuffer"), newMap = sramField(to, "sProcForestStagingBuffer");
      if (!oldMap || !newMap || oldMap.size !== 600 || newMap.size !== PF_SIZE * PF_SIZE ||
          oldMap.bank !== 0 || newMap.bank !== 0)
        return "forest map layout not recognised";
      var oldLog = sramField(from, "sFallenLog"), newLog = sramField(to, "sFallenLog");
      if (!oldLog || !newLog || oldLog.bank !== newLog.bank || oldLog.address !== newLog.address ||
          newLog.size > oldLog.size)
        return "fallen log layout not recognised";
      // The package trims schema constants, so the capacity comes from the log's size: an entry
      // is the party struct (44) + OT name (11) + nickname (11) = FALLEN_ENTRY_SIZE.
      var ENTRY = 66;
      if (oldLog.size % ENTRY || newLog.size % ENTRY) return "fallen log entry size not recognised";
      var capacity = newLog.size / ENTRY;
      if (sramField(to, "sProcFacilityRoomBuf")) return "this save format still has the facility room buffer";
      for (var i = 0; i < to.sram.length; i++) {
        var t = to.sram[i], f = sramField(from, t.label);
        if (!f) return "save field " + t.label + " is new, which this step does not expect";
        if (f.bank !== t.bank) return "save field " + t.label + " changed bank, which this step does not expect";
        var a = parseInt(t.address, 16);
        if (t.size && a < PAGE_HI && a + t.size > PAGE_LO)
          return "save field " + t.label + " lies in the reserved X7 page";
        if (t.label === "sProcForestStagingBuffer" || t.label === "sFallenLog") continue;
        if (t.size !== f.size && t.label !== "sFallenLogEnd")
          return "save field " + t.label + " changed size, which this step does not expect";
        var so = offsetOf(f.bank, f.address), d = offsetOf(t.bank, t.address);
        for (var n = 0; n < Math.min(f.size, t.size); n++) bytes[d + n] = src[so + n];
      }
      var mo = offsetOf(oldMap.bank, oldMap.address), md = offsetOf(newMap.bank, newMap.address);
      for (var r = 0; r < PF_SIZE; r++)
        for (var c = 0; c < PF_SIZE; c++)
          bytes[md + r * PF_SIZE + c] = src[mo + PF_BASE + r * PF_STRIDE + c];
      // The log stays in place; entries past the new capacity are dropped with the count.
      var count = wramOffset(from, "wFallenCount");
      if (count < 0 || wramOffset(to, "wFallenCount") !== count) return "wFallenCount not recognised";
      if (bytes[count] > capacity) bytes[count] = capacity;
      recomputeChecksums(bytes, to, ["main"]);
      return null;
    }
  };

  function convert(save, pkg, options) {
    options = options || {};
    var mode = options.mode || "continue";
    var target = pkg.target;
    var targetSchema = pkg.schemas[String(target.schema)];
    var from;
    var id = identify(save, pkg);
    if (!id.ok) return id;
    if (id.tagged) from = id.source;
    else {
      if (!options.source) return fail("needs_rom", id.reason);
      from = options.source;
      var sourceSchema = pkg.schemas[from];
      if (!sourceSchema) return fail("unknown_source", "This converter can't read saves from " + from + ".");
      var check = checkAgainst(save, sourceSchema, { tagged: false, source: from });
      if (!check.ok) return check;
    }
    var out = new Uint8Array(save);
    var report = { from: from, to: String(target.schema), mode: mode, steps: [] };

    if (mode === "continue") {
      if (from === String(target.schema)) {
        report.steps.push("already in this build's save format; nothing to change");
      } else {
        // Follow migrations one schema at a time, so a save that skipped releases still arrives.
        var at = from, seen = {};
        while (at !== String(target.schema)) {
          var migration = findMigration(pkg, at);
          if (!migration || seen[at])
            return fail("no_migration", "There's no way to carry this save into this build" +
              (pkg.recovery ? ". A recovery (keeping permanent progress) may be possible." : "."));
          seen[at] = true;
          for (var i = 0; i < migration.steps.length; i++) {
            var step = STEPS[migration.steps[i]];
            if (!step) return fail("bad_package", "Unknown migration step " + migration.steps[i] + ".");
            var refusal = step(out, pkg.schemas[at], pkg.schemas[migration.to]);
            if (refusal) return fail("refused", refusal);
            report.steps.push(at + " -> " + migration.to + ": " + migration.steps[i]);
          }
          at = migration.to;
        }
        writeHeader(out, target.schema);
        report.steps.push("wrote save format " + target.schema);
      }
    } else if (mode === "recovery") {
      var made = recover(save, pkg, from, report);
      if (!made.ok) return made;
      out = made.bytes;
    } else {
      return fail("mode", "Unknown conversion mode " + mode + ".");
    }

    var verify = identify(out, pkg);
    if (!verify.ok || !verify.tagged || verify.source !== String(target.schema))
      return fail("verify", "The converted save failed its own check (" + (verify.reason || "wrong format") + "). Nothing was changed.");
    report.checksums = verify.checksums;
    return { ok: true, bytes: out, report: report };
  }

  // Recovery: the target's verified post-reset Dorm save, with the source's permanent progress
  // copied in. Only fields listed in pkg.recovery.keep are carried, each by label, and only when
  // source and target agree on its size.
  function recover(save, pkg, from, report) {
    var r = pkg.recovery;
    if (!r || !r.template) return fail("no_recovery", "Recovery isn't offered for this build yet.");
    var sourceSchema = pkg.schemas[from];
    var targetSchema = pkg.schemas[String(pkg.target.schema)];
    var out = base64Bytes(r.template);
    if (out.length !== SRAM_SIZE) return fail("bad_package", "The recovery template is damaged.");
    var kept = [], lost = [];
    function copy(srcOff, dstOff, size) { for (var i = 0; i < size; i++) out[dstOff + i] = save[srcOff + i]; }
    r.keep_sram.forEach(function (label) {
      var a = sramField(sourceSchema, label) || (RENAMED_SRAM[label] && sramField(sourceSchema, RENAMED_SRAM[label]));
      var b = sramField(targetSchema, label);
      if (!a || !b || a.size !== b.size) { lost.push(label); return; }
      copy(offsetOf(a.bank, a.address), offsetOf(b.bank, b.address), a.size);
      kept.push(label);
    });
    r.keep_wram.forEach(function (label) {
      var a = wramField(sourceSchema, label), b = wramField(targetSchema, label);
      if (!a || !b || a.size !== b.size) { lost.push(label); return; }
      copy(wramOffset(sourceSchema, label), wramOffset(targetSchema, label), a.size);
      kept.push(label);
    });
    (r.keep_event_bytes || []).forEach(function (range) {
      var a = wramOffset(sourceSchema, "wEventFlags"), b = wramOffset(targetSchema, "wEventFlags");
      copy(a + range[0], b + range[0], range[1] - range[0]);
    });
    recomputeChecksums(out, targetSchema, r.recompute_checksums);
    writeHeader(out, pkg.target.schema);
    report.kept = kept;
    report.lost = lost.concat(r.always_lost || []);
    report.steps.push("started from the post-reset Dorm template", "copied " + kept.length + " permanent fields");
    return { ok: true, bytes: out };
  }

  function base64Bytes(text) {
    if (typeof atob === "function") {
      var bin = atob(text), out = new Uint8Array(bin.length);
      for (var i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
      return out;
    }
    return new Uint8Array(Buffer.from(text, "base64"));
  }

  var api = {
    SRAM_SIZE: SRAM_SIZE,
    identify: identify,
    sourceFromRom: sourceFromRom,
    convert: convert,
    readHeader: readHeader,
    checksumStatus: checksumStatus,
    _internal: { sum8: sum8, writeHeader: writeHeader, recomputeChecksums: recomputeChecksums, wramOffset: wramOffset,
      offsetOf: offsetOf, boundsProblems: boundsProblems, STEPS: STEPS }
  };
  if (typeof module === "object" && module.exports) module.exports = api;
  else root.RRSaveConvert = api;
})(typeof self !== "undefined" ? self : this);
