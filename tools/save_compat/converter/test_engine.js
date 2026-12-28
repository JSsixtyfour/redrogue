// Regression tests for the save converter. Run through `make save_converter` (WSL, Node 18+):
//   RR_SAVE_PACKAGE=<built save-convert-*.js> node --test tools/save_compat/converter/test_engine.js
// RR_SAVE_FIXTURES=<dir of real .sav files from saves.py make, untagged baseline> adds real-save cases
// and writes each converted save to <dir>/converted/ for the emulator gate (saves.py continue).
"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const PKG_PATH = process.env.RR_SAVE_PACKAGE;
if (!PKG_PATH) throw new Error("set RR_SAVE_PACKAGE to a built save-convert-*.js");
const api = require(path.resolve(PKG_PATH));
const PKG = api.PACKAGE;
const { sum8, writeHeader, recomputeChecksums, wramOffset, offsetOf } = api._internal;
const TARGET = String(PKG.target.schema);
const BASELINE = "baseline_74f82c1b";
const BASELINE_ROM = PKG.sources.find((s) => s.id === BASELINE).rom_sha256[0];

// A minimal valid save in `schemaKey`'s layout: a named player, empty party and box, good checksums.
function syntheticSave(schemaKey, { tag = true } = {}) {
  const schema = PKG.schemas[schemaKey];
  const save = new Uint8Array(api.SRAM_SIZE).fill(0xff);
  // Zero the main block, then fill in what a real save always has.
  const main = schema.checksums.find((c) => c.name === "main");
  save.fill(0, offsetOf(main.bank, main.start), offsetOf(main.bank, main.start) + main.length);
  const name = wramOffset(schema, "wPlayerName");
  save.set([0x91, 0x84, 0x83, 0x50], name); // "RED@"
  save[wramOffset(schema, "wPartyCount")] = 0;
  save[wramOffset(schema, "wPartySpecies")] = 0xff;
  save[wramOffset(schema, "wBoxCount")] = 0;
  save[wramOffset(schema, "wCurrentBoxNum")] = 0;
  recomputeChecksums(save, schema);
  if (tag && /^\d+$/.test(schemaKey)) writeHeader(save, Number(schemaKey));
  return save;
}

test("a tagged save of the target format is a no-op conversion", () => {
  const save = syntheticSave(TARGET);
  const id = api.identify(save, PKG);
  assert.equal(id.ok, true);
  assert.equal(id.tagged, true);
  assert.equal(id.source, TARGET);
  const out = api.convert(save, PKG, { mode: "continue" });
  assert.equal(out.ok, true);
  assert.deepEqual(Array.from(out.bytes), Array.from(save));
});

test("an untagged save needs the old ROM, and only a known ROM identifies it", () => {
  const save = syntheticSave(BASELINE, { tag: false });
  const id = api.identify(save, PKG);
  assert.equal(id.ok, true);
  assert.equal(id.needsRom, true);
  assert.equal(api.convert(save, PKG, {}).code, "needs_rom");
  assert.equal(api.sourceFromRom("00".repeat(32), PKG), null);
  assert.equal(api.sourceFromRom(BASELINE_ROM.toUpperCase(), PKG).id, BASELINE);
});

// PKG with its target moved back to schema `id`, keeping only the migrations that lead there.
function packageTargeting(id) {
  const pkg = JSON.parse(JSON.stringify(PKG));
  pkg.target = { schema: Number(id) };
  pkg.migrations = pkg.migrations.filter((m) => m.from === BASELINE || /^\d+$/.test(m.from) && Number(m.to) <= Number(id));
  return pkg;
}

test("baseline to schema 1: tagged, every other byte identical, input untouched", () => {
  const pkg = packageTargeting("1");
  const save = syntheticSave(BASELINE, { tag: false });
  const before = Array.from(save);
  const out = api.convert(save, pkg, { source: BASELINE, mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  assert.deepEqual(Array.from(save), before, "the original must not change");
  const header = api.readHeader(out.bytes);
  assert.deepEqual(header, { present: true, valid: true, schemaId: 1 });
  const h = offsetOf(1, "a040");
  for (let i = 0; i < api.SRAM_SIZE; i++) {
    if (i >= h && i < h + 8) continue;
    if (out.bytes[i] !== save[i]) assert.fail(`byte ${i.toString(16)} changed`);
  }
  assert.equal(out.report.checksums.main, true);
  assert.equal(api.identify(out.bytes, pkg).source, "1");
});

test("a skipped release still arrives through a chain of migrations", () => {
  // A package with an extra format between schema 2 and schema 3. It ends at schema 3, not the
  // build's target: legacyInventoriesRemoved checks bank 1 label by label, and schema 6 deleted a
  // bank-1 label (sProcFacilityRoomBuf), so only schema 3 is a valid end for that step.
  const chained = JSON.parse(JSON.stringify(PKG));
  chained.target = { schema: 3 };
  chained.schemas.mid = chained.schemas["2"];
  chained.migrations = [
    { from: BASELINE, to: "1", steps: ["tag"] },
    { from: "1", to: "mid", steps: ["itemCountSlots"] },
    { from: "mid", to: "3", steps: ["legacyInventoriesRemoved"] },
  ];
  const out = api.convert(syntheticSave(BASELINE, { tag: false }), chained, { source: BASELINE, mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  assert.equal(out.report.steps.length, 4);
  const looped = JSON.parse(JSON.stringify(chained));
  looped.migrations = [{ from: BASELINE, to: "mid", steps: ["tag"] }, { from: "mid", to: BASELINE, steps: ["tag"] }];
  assert.equal(api.convert(syntheticSave(BASELINE, { tag: false }), looped, { source: BASELINE }).code, "no_migration");
});

// One migration, checked byte for byte against the FULL schemas (the package trims them to
// the fields the engine names). Noise over everything from the main block's first saved field
// to the end of bank 1, then the structure a real save needs, then checksums, so a byte that
// lands in the wrong place cannot match by accident. Every saved field common to both
// layouts must keep its bytes (over the size both layouts give it: the schema sizes a label by
// the distance to the next one, so labels inside unions can change size), except `allowDiffer`;
// every bank-1 SRAM label past the main block's start must too. Returns what the caller checks
// further.
// clearedSram: bank-1 SRAM labels the step clears on purpose (checked by the caller instead).
function checkMigration(fromId, toId, allowDiffer, clearedSram = []) {
  const full = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "..", "save_schemas", `schema_${id}.json`), "utf8"));
  const from = full(fromId), to = full(toId);
  const pkg = packageTargeting(toId);
  const save = syntheticSave(String(fromId));
  const start = wramOffset(from, "wRecoveryItemCounts");
  const end = Math.max(...from.sram.filter((f) => f.bank === 1).map((f) => offsetOf(f.bank, f.address) + f.size));
  let x = 0x2468ace ^ fromId;
  for (let i = start; i < end; i++) { x = (Math.imul(x, 1103515245) + 12345) >>> 0; save[i] = x >>> 24; }
  save[wramOffset(from, "wPartyCount")] = 0;
  save[wramOffset(from, "wPartySpecies")] = 0xff;
  save[wramOffset(from, "wBoxCount")] = 0;
  save[wramOffset(from, "wCurrentBoxNum")] = 0;
  // Twice: final_team_header's range covers the record checksums written after it.
  recomputeChecksums(save, from);
  recomputeChecksums(save, from);
  for (const [name, good] of Object.entries(api.checksumStatus(save, from))) assert.equal(good, true, `input ${name}`);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  const b = out.bytes;
  assert.deepEqual(api.readHeader(b), { present: true, valid: true, schemaId: Number(toId) });
  for (const name of Object.keys(api.checksumStatus(save, from)))
    assert.equal(api.checksumStatus(b, to)[name], true, `checksum ${name}`);
  const field = (schema, label) => schema.saved_wram.find((f) => f.label === label);
  const differ = [];
  for (const f of from.saved_wram) {
    const t = field(to, f.label);
    if (!t) continue; // deleted by this migration
    const o = wramOffset(from, f.label), n = wramOffset(to, f.label);
    const size = Math.min(f.size, t.size);
    for (let i = 0; i < size; i++) if (b[n + i] !== save[o + i]) { differ.push(f.label); break; }
  }
  assert.deepEqual(differ.sort(), allowDiffer.slice().sort());
  // The main checksum byte (sMainDataCheckSum, and sGameDataEnd on the same address) is
  // recomputed by design and verified above; 1 -> 2 only kept it by luck (zeros added to an
  // 8-bit sum change nothing).
  const mainSum = from.checksums.find((c) => c.name === "main");
  const mainAt = offsetOf(mainSum.at_bank, mainSum.at);
  for (const f of from.sram) {
    const o = offsetOf(f.bank, f.address);
    if (f.bank !== 1 || o < start || f.label === "sMainData" || o === mainAt || clearedSram.includes(f.label)) continue;
    const t = to.sram.find((s) => s.label === f.label);
    const n = offsetOf(t.bank, t.address);
    for (let i = 0; i < f.size; i++) if (b[n + i] !== save[o + i]) assert.fail(`${f.label}+${i} changed`);
  }
  return { save, b, from, to, field };
}

test("schema 11 to 12: direct-loss record initializes invalid, existing profile stays intact", () => {
  const { b, to } = checkMigration(11, 12, []);
  for (const label of ["sLossRecovery1", "sLossRecovery2", "sLossRecovery3", "sLossRecoveryCRC", "sLossRecoveryValid"]) {
    const f = to.sram.find((s) => s.label === label);
    const at = offsetOf(f.bank, f.address);
    for (let i = 0; i < f.size; i++) assert.equal(b[at + i], 0, `${label}+${i}`);
  }
});

test("schema 13 to 14: Endless state initializes inactive without moving existing fields", () => {
  const from = PKG.schemas["13"], to = PKG.schemas["14"];
  const save = syntheticSave("13"), pkg = packageTargeting("14");
  const labels = ["wEndlessDepth", "wEndlessFlags"];
  const cleared = new Set();
  for (const label of labels) {
    const at = wramOffset(to, label);
    save[at] = 0xa5; // the old pad byte, filled with noise
    cleared.add(at);
  }
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  for (const label of labels) assert.equal(out.bytes[wramOffset(to, label)], 0, label);
  for (const f of from.saved_wram) {
    const t = to.saved_wram.find((t) => t.label === f.label);
    if (t) assert.equal(wramOffset(to, f.label), wramOffset(from, f.label), f.label);
  }
  for (const f of from.sram) {
    const t = to.sram.find((t) => t.label === f.label);
    assert.equal(t.address, f.address, f.label);
    assert.equal(t.size, f.size, f.label);
  }
  const mainSum = to.checksums.find((c) => c.name === "main");
  cleared.add(offsetOf(mainSum.at_bank, mainSum.at));
  for (let i = 0; i < 8; i++) cleared.add(0x2040 + i);
  for (let i = 0; i < save.length; i++)
    if (!cleared.has(i)) assert.equal(out.bytes[i], save[i], `unrelated byte ${i}`);
  assert.equal(api.checksumStatus(out.bytes, to).main, true);
});

test("schema 16 to 17: optional encounter padding initializes inactive, all other bytes survive", () => {
  const from = PKG.schemas["16"], to = PKG.schemas["17"];
  const save = syntheticSave("16"), pkg = packageTargeting("17");
  const names = ["wOptionalEncounterSpecies", "wOptionalEncounterPackage", "wOptionalEncounterLevel",
    "wOptionalEncounterState", "wOptionalEncounterMap", "wOptionalEncounterScript", "wOptionalEncounterBattle"];
  const changed = new Set();
  for (const name of names) {
    const at = wramOffset(to, name);
    save[at] = 0xa5;
    changed.add(at);
  }
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  for (const name of names) assert.equal(out.bytes[wramOffset(to, name)], 0, name);
  for (const f of from.saved_wram)
    assert.equal(wramOffset(to, f.label), wramOffset(from, f.label), f.label);
  const sum = to.checksums.find(c => c.name === "main");
  for (const f of to.sram.filter(f => /^sLossRecovery/.test(f.label))) {
    const start = offsetOf(f.bank, f.address);
    for (let i = 0; i < f.size; i++) {
      changed.add(start + i);
      assert.equal(out.bytes[start+i],0,`${f.label}+${i}`);
    }
  }
  changed.add(offsetOf(sum.at_bank, sum.at));
  for (let i = 0; i < 8; i++) changed.add(0x2040 + i);
  for (let i = 0; i < save.length; i++)
    if (!changed.has(i)) assert.equal(out.bytes[i], save[i], `unrelated byte ${i}`);
  assert.equal(api.checksumStatus(out.bytes, to).main, true);
});

test("schema 18 to 19: records padding initializes empty, all other bytes survive", () => {
  const from = PKG.schemas["18"], to = PKG.schemas["19"];
  const save = syntheticSave("18"), pkg = packageTargeting("19");
  const fields = [["wFurthestRunsFirst", 8], ["wFurthestRunsLast", 2], ["wSpecialCollected", 2]];
  const changed = new Set();
  for (const [name, size] of fields) {
    const at = wramOffset(to, name);
    for (let i = 0; i < size; i++) { save[at + i] = 0xa5; changed.add(at + i); } // old pad noise
  }
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  for (const [name, size] of fields)
    for (let i = 0; i < size; i++) assert.equal(out.bytes[wramOffset(to, name) + i], 0, `${name}+${i}`);
  for (const f of from.saved_wram)
    assert.equal(wramOffset(to, f.label), wramOffset(from, f.label), f.label);
  for (const f of to.sram.filter((f) => /^sLossRecovery/.test(f.label))) {
    const start = offsetOf(f.bank, f.address);
    for (let i = 0; i < f.size; i++) { changed.add(start + i); assert.equal(out.bytes[start + i], 0, `${f.label}+${i}`); }
  }
  const sum = to.checksums.find((c) => c.name === "main");
  changed.add(offsetOf(sum.at_bank, sum.at));
  for (let i = 0; i < 8; i++) changed.add(0x2040 + i);
  for (let i = 0; i < save.length; i++)
    if (!changed.has(i)) assert.equal(out.bytes[i], save[i], `unrelated byte ${i}`);
  assert.equal(api.checksumStatus(out.bytes, to).main, true);
});

test("schema 19 to 20: events keep their meaning by name, only the heal latch bit is cleared", () => {
  const full = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "..", "save_schemas", `schema_${id}.json`), "utf8"));
  const from = full(19), to = full(20);
  const save = syntheticSave("19"), pkg = packageTargeting("20");
  const flags = wramOffset(from, "wStatusFlags4"), ev = wramOffset(from, "wEventFlags");
  save[flags] = 0xff;
  save[flags + 1] = 0x5a; // the pad after it must not change
  let x = 0x13579bdf;
  for (let i = 0; i < 64; i++) { x = (Math.imul(x, 1103515245) + 12345) >>> 0; save[ev + i] = x >>> 24; }
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  const b = out.bytes;
  assert.equal(wramOffset(to, "wStatusFlags4"), flags);
  assert.equal(b[flags], 0xfd, "only BIT_LOBBY_HEAL_HANDLED (bit 1) is cleared");
  assert.equal(b[flags + 1], 0x5a);
  const bit = (bytes, i) => (bytes[ev + (i >> 3)] >> (i & 7)) & 1;
  const n = to.constants.NUM_EVENTS;
  const names = Object.keys(to.constants).filter((k) => k.startsWith("EVENT_") && to.constants[k] >= 0 && to.constants[k] < n);
  let moved = 0;
  for (const k of names) {
    const nb = to.constants[k];
    const olds = names.filter((j) => to.constants[j] === nb && j in from.constants).map((j) => from.constants[j]);
    assert.ok(olds.length, `${k}: no name existed at schema 19`);
    assert.equal(bit(b, nb), olds.some((o) => bit(save, o)) ? 1 : 0, `${k} (bit ${nb})`);
    if (!olds.includes(nb)) moved++;
  }
  assert.ok(moved > 0, "expected renumbered events");
  // Route 17's live bits went to the graveyard; Route 24's trainers took them (measured diff).
  assert.equal(from.constants.EVENT_BEAT_ROUTE_17_TRAINER_0, 345);
  assert.equal(to.constants.EVENT_BEAT_ROUTE_24_TRAINER_0, 346);
  assert.equal(bit(b, 346), bit(save, from.constants.EVENT_BEAT_ROUTE_24_TRAINER_0));
  const changed = new Set([flags]);
  for (let i = 0; i < 64; i++) changed.add(ev + i);
  const sum = to.checksums.find((c) => c.name === "main");
  changed.add(offsetOf(sum.at_bank, sum.at));
  for (let i = 0; i < 8; i++) changed.add(0x2040 + i);
  for (let i = 0; i < save.length; i++)
    if (!changed.has(i)) assert.equal(b[i], save[i], `unrelated byte ${i}`);
  assert.equal(api.checksumStatus(b, to).main, true);
});

test("schema 20 to 21: run challenge padding initializes, broken badges marked, all other bytes survive", () => {
  const from = PKG.schemas["20"], to = PKG.schemas["21"];
  const save = syntheticSave("20"), pkg = packageTargeting("21");
  const fields = [["wBestHeat", 1, 0], ["wChallengeBadges", 1, 0], ["wChallengeBadgesHi", 1, 0],
    ["wChallengeBadges2", 1, 0], ["wRunChallengeBroken", 1, 3], ["wRunChallenges", 2, 0]];
  const changed = new Set();
  for (const [name, size] of fields) {
    const at = wramOffset(to, name);
    for (let i = 0; i < size; i++) { save[at + i] = 0xa5; changed.add(at + i); } // old pad noise
  }
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  for (const [name, size, want] of fields)
    for (let i = 0; i < size; i++) assert.equal(out.bytes[wramOffset(to, name) + i], want, `${name}+${i}`);
  for (const f of from.saved_wram)
    assert.equal(wramOffset(to, f.label), wramOffset(from, f.label), f.label);
  for (const f of to.sram.filter((f) => /^sLossRecovery/.test(f.label))) {
    const start = offsetOf(f.bank, f.address);
    for (let i = 0; i < f.size; i++) { changed.add(start + i); assert.equal(out.bytes[start + i], 0, `${f.label}+${i}`); }
  }
  const sum = to.checksums.find((c) => c.name === "main");
  changed.add(offsetOf(sum.at_bank, sum.at));
  for (let i = 0; i < 8; i++) changed.add(0x2040 + i);
  for (let i = 0; i < save.length; i++)
    if (!changed.has(i)) assert.equal(out.bytes[i], save[i], `unrelated byte ${i}`);
  assert.equal(api.checksumStatus(out.bytes, to).main, true);
});

test("schema 21 to 22: only the old predict-badges bit (deep floor now) is cleared", () => {
  const from = PKG.schemas["21"], to = PKG.schemas["22"];
  const save = syntheticSave("21"), pkg = packageTargeting("22");
  const at = wramOffset(from, "wRogueFlagsBitfield2");
  assert.equal(wramOffset(to, "wRogueFlagsBitfield2"), at);
  save[at] = 0xff;
  save[at + 1] = 0x5a; // the byte after it must not change
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  assert.equal(out.bytes[at], 0x7f, "only BIT_ROGUE_DEEP_FLOOR (bit 7) is cleared");
  assert.equal(out.bytes[at + 1], 0x5a);
  for (const f of from.saved_wram)
    assert.equal(wramOffset(to, f.label), wramOffset(from, f.label), f.label);
  const changed = new Set([at]);
  const sum = to.checksums.find((c) => c.name === "main");
  changed.add(offsetOf(sum.at_bank, sum.at));
  for (let i = 0; i < 8; i++) changed.add(0x2040 + i);
  for (let i = 0; i < save.length; i++)
    if (!changed.has(i)) assert.equal(out.bytes[i], save[i], `unrelated byte ${i}`);
  assert.equal(api.checksumStatus(out.bytes, to).main, true);
});

test("schema 23 to 24: events keep their meaning by name, the Forest trainer starts absent", () => {
  const full = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "..", "save_schemas", `schema_${id}.json`), "utf8"));
  const from = full(23), to = full(24);
  const save = syntheticSave("23"), pkg = packageTargeting("24");
  const ev = wramOffset(from, "wEventFlags");
  assert.equal(wramOffset(to, "wEventFlags"), ev);
  let x = 0x2468ace1;
  for (let i = 0; i < 64; i++) { x = (Math.imul(x, 1103515245) + 12345) >>> 0; save[ev + i] = x >>> 24; }
  const sram = (s, label) => { const f = s.sram.find((g) => g.label === label); return f ? offsetOf(f.bank, f.address) : -1; };
  const row = sram(to, "sForestGenericRow"), cell = sram(to, "sForestGenericCell");
  assert.ok(row >= 0 && cell === row + 1);
  assert.equal(sram(from, "sForestGenericRow"), -1);
  save[row] = 0x33; // stale bytes from before the fields existed
  save[cell] = 0x55;
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  const b = out.bytes;
  assert.equal(b[row], 0, "no row: he is absent");
  assert.equal(b[cell], 0xfe, "no cell");
  const bit = (bytes, i) => (bytes[ev + (i >> 3)] >> (i & 7)) & 1;
  const n = to.constants.NUM_EVENTS;
  assert.equal(n, from.constants.NUM_EVENTS);
  const names = Object.keys(to.constants).filter((k) => k.startsWith("EVENT_") && to.constants[k] >= 0 && to.constants[k] < n);
  let moved = 0;
  for (const k of names) {
    const nb = to.constants[k];
    const olds = names.filter((j) => to.constants[j] === nb && j in from.constants).map((j) => from.constants[j]);
    if (!olds.length) { assert.equal(bit(b, nb), 0, `${k}: new at schema 24, so clear`); continue; }
    assert.equal(bit(b, nb), olds.some((o) => bit(save, o)) ? 1 : 0, `${k} (bit ${nb})`);
    if (!olds.includes(nb)) moved++;
  }
  assert.ok(moved > 0, "expected renumbered events");
  assert.equal(bit(b, to.constants.EVENT_BEAT_FOREST_GENERIC_TRAINER), 0);
  for (const f of from.saved_wram)
    assert.equal(wramOffset(to, f.label), wramOffset(from, f.label), f.label);
  const changed = new Set([row, cell]);
  for (let i = 0; i < 64; i++) changed.add(ev + i);
  const sum = to.checksums.find((c) => c.name === "main");
  changed.add(offsetOf(sum.at_bank, sum.at));
  for (let i = 0; i < 8; i++) changed.add(0x2040 + i);
  for (let i = 0; i < save.length; i++)
    if (!changed.has(i)) assert.equal(b[i], save[i], `unrelated byte ${i}`);
  assert.equal(api.checksumStatus(b, to).main, true);
});

test("schema 24 to 25: events keep their meaning by name, every wild area's trainer starts absent", () => {
  const full = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "..", "save_schemas", `schema_${id}.json`), "utf8"));
  const from = full(24), to = full(25);
  const save = syntheticSave("24"), pkg = packageTargeting("25");
  const ev = wramOffset(from, "wEventFlags");
  assert.equal(wramOffset(to, "wEventFlags"), ev);
  let x = 0x13579bdf;
  for (let i = 0; i < 64; i++) { x = (Math.imul(x, 1103515245) + 12345) >>> 0; save[ev + i] = x >>> 24; }
  const sram = (s, label) => { const f = s.sram.find((g) => g.label === label); return f ? offsetOf(f.bank, f.address) : -1; };
  const row = sram(to, "sWildGenericRow"), cell = sram(to, "sWildGenericCell"), floor = sram(to, "sWildGenericFloor");
  assert.equal(row, sram(from, "sForestGenericRow"), "renamed in place");
  assert.equal(cell, sram(from, "sForestGenericCell"), "renamed in place");
  assert.equal(floor, cell + 1);
  const beaten = wramOffset(to, "wWildGenericBeaten");
  assert.ok(beaten >= 0);
  save[row] = 0x24;                       // an old Forest's trainer, rolled
  save[cell] = 0x35;
  save[floor] = 0x77;                     // stale free space
  save[beaten] = 0x99;                    // stale pad
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  const b = out.bytes;
  assert.equal(b[row], 0, "no row: he is absent");
  assert.equal(b[cell], 0xfe, "no cell");
  assert.equal(b[floor], 0, "floor 1");
  assert.equal(b[beaten], 0, "unbeaten");
  const bit = (bytes, i) => (bytes[ev + (i >> 3)] >> (i & 7)) & 1;
  const n = to.constants.NUM_EVENTS;
  assert.equal(n, from.constants.NUM_EVENTS);
  assert.equal(to.constants.EVENT_BEAT_FOREST_GENERIC_TRAINER, undefined, "retired");
  const names = Object.keys(to.constants).filter((k) => k.startsWith("EVENT_") && to.constants[k] >= 0 && to.constants[k] < n);
  let moved = 0;
  for (const k of names) {
    const nb = to.constants[k];
    const olds = names.filter((j) => to.constants[j] === nb && j in from.constants).map((j) => from.constants[j]);
    if (!olds.length) { assert.equal(bit(b, nb), 0, `${k}: new at schema 25, so clear`); continue; }
    assert.equal(bit(b, nb), olds.some((o) => bit(save, o)) ? 1 : 0, `${k} (bit ${nb})`);
    if (!olds.includes(nb)) moved++;
  }
  assert.ok(moved > 0, "expected renumbered events");
  for (const f of from.saved_wram)
    if (f.label !== "wOptionalEncounterBattle")   // its pad shrank to make wWildGenericBeaten
      assert.equal(wramOffset(to, f.label), wramOffset(from, f.label), f.label);
  const changed = new Set([row, cell, floor, beaten]);
  for (let i = 0; i < 64; i++) changed.add(ev + i);
  const sum = to.checksums.find((c) => c.name === "main");
  changed.add(offsetOf(sum.at_bank, sum.at));
  for (let i = 0; i < 8; i++) changed.add(0x2040 + i);
  for (let i = 0; i < save.length; i++)
    if (!changed.has(i)) assert.equal(b[i], save[i], `unrelated byte ${i}`);
  assert.equal(api.checksumStatus(b, to).main, true);
});

// Full schema (with constants), for checks the trimmed package cannot make.
const fullSchema =(id) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "..", "save_schemas", `schema_${id}.json`), "utf8"));

test("schema 18 to 19: held specials are credited; excluded species and flags are not", () => {
  const from = PKG.schemas["18"], to = PKG.schemas["19"], pkg = packageTargeting("19");
  const c = fullSchema(19).constants;
  const save = syntheticSave("18");
  const put = (base, slot, stride, cap, species, flags) => {
    const mon = base + cap + 2 + slot * stride;
    save[base + 1 + slot] = species;
    save[mon] = species;
    save[mon + c.MON_CATCH_RATE] = flags;
  };
  const SPECIAL = 8, GHOST = 1, FUSION = 2;
  const party = wramOffset(from, "wPartyCount");
  save[party] = 6;
  put(party, 0, c.PARTYMON_STRUCT_LENGTH, 6, c.MAROWAK, SPECIAL);          // Thick Club, evolved
  put(party, 1, c.PARTYMON_STRUCT_LENGTH, 6, c.MEWTWO, 1 << 5);            // Armored Mewtwo
  put(party, 2, c.PARTYMON_STRUCT_LENGTH, 6, c.EKANS, SPECIAL);            // a move-tutor gift: no identity
  put(party, 3, c.PARTYMON_STRUCT_LENGTH, 6, c.PIKACHU, GHOST | FUSION);   // no bit 3: not Light Ball
  put(party, 4, c.PARTYMON_STRUCT_LENGTH, 6, c.MEOWTH, 1 << 5);            // a Dex form, not a special
  put(party, 5, c.PARTYMON_STRUCT_LENGTH, 6, c.AERODACTYL, 0);             // base form
  save[party + 7] = 0xff;
  const box = wramOffset(from, "wBoxCount");
  save[box] = 1;
  put(box, 0, c.BOXMON_STRUCT_LENGTH, c.MONS_PER_BOX, c.CHARIZARD, SPECIAL | 4); // Dragon, evolved
  save[box + 2] = 0xff;
  save[wramOffset(from, "wCurrentBoxNum")] = 0;
  const careUse = wramOffset(from, "wDayCareInUse"), careMon = wramOffset(from, "wDayCareMon");
  save[careUse] = 1; save[careMon] = c.BUTTERFREE; save[careMon + c.MON_CATCH_RATE] = SPECIAL; // Pink
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  const at = wramOffset(to, "wSpecialCollected");
  const got = [];
  for (let id = 0; id < 16; id++) if ((out.bytes[at + (id >> 3)] >> (id & 7)) & 1) got.push(id);
  assert.deepEqual(got, [c.SPECIAL_ARMORED_MEWTWO, c.SPECIAL_THICK_CLUB, c.SPECIAL_PINK, c.SPECIAL_DRAGON].sort((x, y) => x - y));
  assert.equal(api.checksumStatus(out.bytes, to).main, true);
});

test("creditHeldSpecials' tables match custom_functions/special_collection.asm", () => {
  const c = fullSchema(19).constants;
  const asm = fs.readFileSync(path.join(__dirname, "..", "..", "..", "custom_functions", "special_collection.asm"), "utf8");
  const to = PKG.schemas["19"];
  const at = wramOffset(to, "wSpecialCollected");
  const check = (species, flags, id) => {
    const bytes = new Uint8Array(api.SRAM_SIZE);
    const party = wramOffset(to, "wPartyCount");
    bytes[party] = 1; bytes[party + 8] = species; bytes[party + 8 + 7] = flags;
    assert.equal(api._internal.STEPS.creditHeldSpecials(bytes, to), null);
    const word = bytes[at] | bytes[at + 1] << 8;
    assert.equal(word, 1 << id, `species ${species} flags ${flags}`);
  };
  const packages = [...asm.matchAll(/^\s*special_package\s+(\w+),\s*(SPECIAL_\w+)/gm)];
  assert.ok(packages.length >= 16);
  for (const [, species, id] of packages) check(c[species], 8, c[id]);
  const forms = [...asm.matchAll(/^\s*db\s+(\w+),\s*(\w+_FORM),\s*(SPECIAL_\w+)/gm)];
  assert.equal(forms.length, 1);
  for (const [, species, form, id] of forms) check(c[species], c[form] << 5, c[id]);
});

test("schema 17 to 18: form Pokedex flags inserted, dead pads removed, every field keeps its bytes", () => {
  // wPokedexSeenEnd is the empty label at the insertion point (its old "size" ran over the item
  // counts); wToggleableObjectFlagsEnd's old size was the 7-byte pad that is gone.
  const loss = ["sLossRecovery1", "sLossRecovery2", "sLossRecovery3", "sLossRecoveryCRC", "sLossRecoveryValid"];
  const { b, to } = checkMigration(17, 18, ["wPokedexSeenEnd", "wToggleableObjectFlagsEnd"], loss);
  // The synthetic save holds no form (empty party/box, boxes never switched), so no credit,
  // unless the noise made a daycare slot "in use" with a cataloged form.
  const owned = wramOffset(to, "wPokedexFormOwned");
  const care = ["wDayCareInUse", "wDayCareInUse2"].some((l) => b[wramOffset(to, l)] === 1);
  if (!care) for (let i = 0; i < 14; i++) assert.equal(b[owned + i], 0, `form flags +${i}`);
});

test("schema 17 to 18: held forms are credited exactly; base flags and excluded forms are not", () => {
  const from = PKG.schemas["17"], to = PKG.schemas["18"], pkg = packageTargeting("18");
  const save = syntheticSave("17");
  const c = fullSchema(18).constants;
  const put = (base, slot, stride, cap, species, form) => {
    const mon = base + cap + 2 + slot * stride;
    save[base + 1 + slot] = species;
    save[mon] = species;
    save[mon + c.MON_CATCH_RATE] = (form << 5) | 0x01; // a non-form flag bit rides along
  };
  const party = wramOffset(from, "wPartyCount");
  save[party] = 2;
  put(party, 0, c.PARTYMON_STRUCT_LENGTH, 6, c.MEOWTH, 1);     // Alolan Meowth
  put(party, 1, c.PARTYMON_STRUCT_LENGTH, 6, c.MEWTWO, 1);     // Armored Mewtwo: not an identity
  save[party + 3] = 0xff;
  const box = wramOffset(from, "wBoxCount");
  save[box] = 1;
  put(box, 0, c.BOXMON_STRUCT_LENGTH, c.MONS_PER_BOX, c.DUGTRIO, 2); // Wugtrio
  save[box + 2] = 0xff;
  save[wramOffset(from, "wCurrentBoxNum")] = 0x80; // box 1 current, boxes have been switched
  const sbox = (n) => { const f = from.sram.find((s) => s.label === `sBox${n}`); return offsetOf(f.bank, f.address); };
  save[sbox(1)] = 1; put(sbox(1), 0, c.BOXMON_STRUCT_LENGTH, c.MONS_PER_BOX, c.TAUROS, 3); // stale copy: ignored
  save[sbox(2)] = 1; put(sbox(2), 0, c.BOXMON_STRUCT_LENGTH, c.MONS_PER_BOX, c.JOLTEON, 1); // Espeon
  for (let n = 3; n <= 12; n++) save[sbox(n)] = 0xff; // never initialised
  const careUse = wramOffset(from, "wDayCareInUse"), careMon = wramOffset(from, "wDayCareMon");
  save[careUse] = 1; save[careMon] = c.QUAGSIRE; save[careMon + c.MON_CATCH_RATE] = 1 << 5; // Clodsire
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  const bit = (label, id) => (out.bytes[wramOffset(to, label) + (id >> 3)] >> (id & 7)) & 1;
  const credited = [];
  for (let id = 0; id < c.NUM_DEX_FORM_SLOTS; id++) if (bit("wPokedexFormOwned", id)) credited.push(id);
  assert.deepEqual(credited, [c.DEX_FORM_A_MEOWTH, c.DEX_FORM_WUGTRIO, c.DEX_FORM_ESPEON, c.DEX_FORM_CLODSIRE].sort((x, y) => x - y));
  for (const id of credited) assert.equal(bit("wPokedexFormSeen", id), 1, `seen ${id}`);
  for (let i = 0; i < 64; i++) assert.equal(out.bytes[wramOffset(to, "wPokedexOwned") + i], 0, "base flags untouched");
  assert.equal(api.checksumStatus(out.bytes, to).main, true);
});

test("dexFormsAdded's catalog matches data/pokemon/dex_forms.asm and the schema's constants", () => {
  const c = fullSchema(18).constants;
  const asm = fs.readFileSync(path.join(__dirname, "..", "..", "..", "data", "pokemon", "dex_forms.asm"), "utf8");
  const rows = [...asm.matchAll(/^\s*dex_form\s+(DEX_FORM_\w+),\s*(\w+),\s*(\d)/gm)];
  const current = fullSchema(Number(TARGET)).constants;
  assert.equal(rows.length, current.NUM_DEX_FORMS);
  assert.ok(rows.length >= c.NUM_DEX_FORMS);
  assert.ok(current.NUM_DEX_FORMS <= current.NUM_DEX_FORM_SLOTS);
  rows.forEach(([_, id], index) => assert.equal(current[id], index, `${id} current order`));
  assert.ok(c.NUM_DEX_FORMS <= c.NUM_DEX_FORM_SLOTS);
  assert.equal(c.MON_CATCH_RATE, 7); assert.equal(c.FORM_MASK, 0x60);
  assert.equal(c.PARTYMON_STRUCT_LENGTH, 44); assert.equal(c.BOXMON_STRUCT_LENGTH, 33); assert.equal(c.MONS_PER_BOX, 20);
  const to = PKG.schemas["18"];
  // Historical schemas retain their original catalog; new identities append
  // into reserved slots without renumbering any historical identity.
  for (const [, id, species, form] of rows.slice(0, c.NUM_DEX_FORMS)) {
    assert.equal(c[id], rows.findIndex((r) => r[1] === id), `${id} order`);
    const bytes = new Uint8Array(api.SRAM_SIZE);
    const party = wramOffset(to, "wPartyCount");
    bytes[party] = 1; bytes[party + 8] = c[species]; bytes[party + 8 + 7] = Number(form) << 5;
    assert.equal(api._internal.STEPS.creditHeldForms(bytes, to), null);
    const at = wramOffset(to, "wPokedexFormOwned");
    assert.equal((bytes[at + (c[id] >> 3)] >> (c[id] & 7)) & 1, 1, `${id} (${species} form ${form})`);
  }
});

test("schema 12 to 13: run records initialize empty without moving existing fields", () => {
  const from = PKG.schemas["12"], to = PKG.schemas["13"];
  const save = syntheticSave("12"), pkg = packageTargeting("13");
  const labels = ["wRunRecordCount", "wRunRecordsFirst", "wRunRecordsLast",
                  "wRunTimerState", "wRunTimerHours", "wRunTimerMinutes", "wRunTimerSeconds", "wRunTimerFrames"];
  const cleared = new Set();
  for (const label of labels) {
    const f = to.saved_wram.find((f) => f.label === label), at = wramOffset(to, label);
    for (let i = 0; i < f.size; i++) { save[at + i] = 0xa5; cleared.add(at + i); }
  }
  for (const f of to.sram.filter((f) => /^sLossRecovery/.test(f.label)))
    for (let i = 0; i < f.size; i++) cleared.add(offsetOf(f.bank, f.address) + i);
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  for (const label of labels) {
    const f = to.saved_wram.find((f) => f.label === label), at = wramOffset(to, label);
    for (let i = 0; i < f.size; i++) assert.equal(out.bytes[at + i], 0, label);
  }
  for (const f of from.sram) {
    const t = to.sram.find((t) => t.label === f.label);
    assert.equal(t.address, f.address, f.label);
    assert.equal(t.size, f.size, f.label);
  }
  const mainSum = to.checksums.find((c) => c.name === "main");
  cleared.add(offsetOf(mainSum.at_bank, mainSum.at));
  for (let i = 0; i < 8; i++) cleared.add(0x2040 + i);
  for (let i = 0; i < save.length; i++)
    if (!cleared.has(i)) assert.equal(out.bytes[i], save[i], `unrelated byte ${i}`);
  assert.equal(api.checksumStatus(out.bytes, to).main, true);
});

test("schema 14 to 15: the follower pad hole is gone, everything else moves unchanged", () => {
  // wFollowerLedgeLatch's size includes the pad after it (110 -> 10), so only its first 10
  // bytes are compared, and those must survive; the shifted run is checked label by label.
  const loss = PKG.schemas["15"].sram.filter((f) => /^sLossRecovery/.test(f.label));
  const { b, to } = checkMigration(14, 15, [], loss.map((f) => f.label));
  for (const f of to.sram.filter((f) => /^sLossRecovery/.test(f.label)))
    for (let i = 0; i < f.size; i++) assert.equal(b[offsetOf(f.bank, f.address) + i], 0, `${f.label}+${i}`);
});

test("schema 22 to 23: Bridge records 3-4 inserted empty, everything after moves up 4 unchanged", () => {
  const loss = PKG.schemas["23"].sram.filter((f) => /^sLossRecovery/.test(f.label));
  const { save, b, from, to } = checkMigration(22, 23, [], loss.map((f) => f.label));
  for (const label of ["wBridgeSelectedEffectOwner1", "wBridgeSelectedEffect1",
                       "wBridgeSelectedEffectOwner2", "wBridgeSelectedEffect2"])
    assert.equal(b[wramOffset(to, label)], save[wramOffset(from, label)], `${label} kept`);
  for (const label of ["wBridgeSelectedEffectOwner3", "wBridgeSelectedEffect3",
                       "wBridgeSelectedEffectOwner4", "wBridgeSelectedEffect4"])
    assert.equal(b[wramOffset(to, label)], 0, `${label} starts empty`);
  for (const f of to.sram.filter((f) => /^sLossRecovery/.test(f.label)))
    for (let i = 0; i < f.size; i++) assert.equal(b[offsetOf(f.bank, f.address) + i], 0, `${f.label}+${i}`);
});

test("schema 1 to 2: item counts keep their indices, spare slots are 0, the rest moves unchanged", () => {
  // The only fields allowed to differ are the arrays (checked below) and two labels in the
  // bag-display union member: it grew (wStatPocketBuf 32 -> 38), so they moved further than
  // the shift. That member is scratch, rebuilt on every bag open, and the bytes under it belong
  // to the enemy party, which did shift correctly (wEnemyMon*OT are checked).
  const { save, b, from, to, field } = checkMigration(1, 2, ["wCreditItemList", "wValuablePocketBuf"]);
  for (const label of ["wRecoveryItemCounts", "wStatItemCounts", "wValuableItemCounts"]) {
    const oldSize = field(from, label).size, newSize = field(to, label).size;
    const o = wramOffset(from, label), n = wramOffset(to, label);
    for (let i = 0; i < newSize; i++)
      assert.equal(b[n + i], i < oldSize ? save[o + i] : 0, `${label}[${i}]`);
  }
});

test("schema 2 to 3: the legacy bag and PC item box are gone, everything else moves unchanged", () => {
  // wItemCountsEnd is a zero-size end label: it sat on wNumBagItems and now sits on
  // wBagPocketsFlags, so its 'contents' are a different field's by design.
  const { to } = checkMigration(2, 3, ["wItemCountsEnd"]);
  for (const gone of ["wNumBagItems", "wBagItems", "wNumBagKeyItems", "wNumBoxItems", "wBoxItems"])
    assert.equal(to.saved_wram.find((f) => f.label === gone), undefined, gone);
});

test("schema 3 to 4: reward offer DVs are added zeroed, nothing else changes", () => {
  // syntheticSave leaves everything outside the main block $ff, so the new region starts
  // non-zero and must come out zero.
  const { b, to } = checkMigration(3, 4, []);
  const dvs = to.sram.find((s) => s.label === "sRogueOfferDVs");
  const start = offsetOf(dvs.bank, dvs.address);
  for (let i = 0; i < 9; i++) assert.equal(b[start + i], 0, `reward offer DV byte ${i}`);
});

test("schema 4 to 5: the starter form is added zeroed, nothing else changes", () => {
  // checkMigration fills the old pad byte with noise, so a step that skipped the zeroing fails.
  const { save, b, from, to } = checkMigration(4, 5, []);
  const pad = wramOffset(from, "wFossilMon") + 1;
  assert.notEqual(save[pad], 0, "the noise should have made the old pad byte non-zero");
  assert.equal(wramOffset(to, "wPlayerStarterForm"), pad);
  assert.equal(b[pad], 0, "wPlayerStarterForm");
});

test("schema 6 to 7: the gym choice is added zeroed, nothing else changes", () => {
  // checkMigration fills the old pad byte with noise, so a step that skipped the zeroing fails.
  const { save, b, from, to } = checkMigration(6, 7, []);
  const pad = wramOffset(from, "wCreditsEarnedThisRun") + 1;
  assert.notEqual(save[pad], 0, "the noise should have made the old pad byte non-zero");
  assert.equal(wramOffset(to, "wGymChoice"), pad);
  assert.equal(b[pad], 0, "wGymChoice");
});

test("schema 7 to 8: both daycare deposit counts are added as the save's battle count", () => {
  // checkMigration fills the old pad with noise, so a step that skipped either write fails.
  const { save, b, from, to } = checkMigration(7, 8, []);
  const pad = wramOffset(from, "wCurMapScript") + 1;
  const battles = save[wramOffset(from, "wBattleCount")];
  assert.notEqual(save[pad], battles, "the noise should differ from wBattleCount");
  assert.equal(wramOffset(to, "wDayCareDepositBattleCount"), pad);
  assert.equal(wramOffset(to, "wDayCareDepositBattleCount2"), pad + 1);
  assert.equal(b[pad], battles, "wDayCareDepositBattleCount");
  assert.equal(b[pad + 1], battles, "wDayCareDepositBattleCount2");
});

test("schema 8 to 9: theft holder joins the save transaction and shifted data survives", () => {
  const { save, b, from, to } = checkMigration(8, 9, []);
  const holder = from.sram.find((f) => f.label === "sStolenRecord");
  const raw = offsetOf(holder.bank, holder.address);
  const snapshot = wramOffset(to, "wStolenSaveSnapshot");
  assert.deepEqual(Array.from(b.slice(snapshot, snapshot + 57)), Array.from(save.slice(raw, raw + 57)));
  for (const kind of [0, 1, 2, 255]) {
    const input = syntheticSave("8");
    const payload = Uint8Array.from({ length: 57 }, (_, i) => i ? (i * 19 + 7) & 255 : kind);
    input.set(payload, raw);
    const converted = api.convert(input, packageTargeting(9), { mode: "continue" });
    assert.equal(converted.ok, true, converted.reason);
    assert.deepEqual(converted.bytes.slice(snapshot, snapshot + 57), payload);
    assert.deepEqual(converted.bytes.slice(raw, raw + 57), payload, "raw holder also preserved");
    assert.equal(api.checksumStatus(converted.bytes, to).main, true);
  }
});

test("schema 10 to 11: every event and toggle keeps its meaning by name", () => {
  // checkMigration fills both flag arrays with noise, so every named bit starts at a random value.
  const { save, b, from, to } = checkMigration(10, 11, ["wEventFlags", "wToggleableObjectFlags"]);
  const off = new Set(fs.readFileSync(path.join(__dirname, "..", "..", "..", "data", "maps", "toggleable_objects.asm"), "utf8")
    .split("\n").map((l) => /^\s*toggle_object_state\s+(\w+)\s*,\s*OFF\b/.exec(l)).filter(Boolean).map((m) => "TOGGLE_" + m[1]));
  for (const [prefix, count, label] of [["EVENT_", "NUM_EVENTS", "wEventFlags"],
                                        ["TOGGLE_", "NUM_TOGGLEABLE_OBJECTS", "wToggleableObjectFlags"]]) {
    const n = to.constants[count];
    const bit = (bytes, base, i) => (bytes[base + (i >> 3)] >> (i & 7)) & 1;
    const a = wramOffset(from, label), z = wramOffset(to, label);
    const names = (c) => Object.keys(c).filter((k) => k.startsWith(prefix) && c[k] >= 0 && c[k] < n);
    let moved = 0, fresh = 0;
    for (const k of names(to.constants)) {
      const nb = to.constants[k];
      // A bit's value is the OR over every name now on it (aliases share a bit).
      const sharing = names(to.constants).filter((j) => to.constants[j] === nb);
      const olds = sharing.filter((j) => j in from.constants && from.constants[j] < n).map((j) => from.constants[j]);
      const want = olds.length ? olds.some((o) => bit(save, a, o)) : (prefix === "TOGGLE_" && sharing.some((j) => off.has(j)));
      assert.equal(bit(b, z, nb), want ? 1 : 0, `${k} (bit ${nb})`);
      if (olds.length && olds[0] !== nb) moved++;
      if (!olds.length) fresh++;
    }
    assert.ok(moved > 0, `${label}: expected some renumbered names`);
    assert.ok(fresh > 0, `${label}: expected some new names`);
  }
  // Spot checks against the measured diff: a moved event, a new event, a reused toggle slot.
  const ev = (s, k) => s.constants[k];
  assert.equal(ev(from, "EVENT_PC_BOSS_OFFERED"), 0x115);
  assert.equal(ev(to, "EVENT_PC_BOSS_OFFERED"), 0x11c);
  assert.equal(bit(b, wramOffset(to, "wToggleableObjectFlags"), ev(to, "TOGGLE_PFRESTHOUSE_TRADER")), 1,
    "a new rest-house resident starts hidden, whatever the retired Safari toggle in its slot held");
  function bit(bytes, base, i) { return (bytes[base + (i >> 3)] >> (i & 7)) & 1; }
});

test("schema 9 to 10: no legacy rental, every previous saved field survives", () => {
  const { b, to } = checkMigration(9, 10, []);
  const start = wramOffset(to, "wRentalRecord");
  assert.deepEqual(Array.from(b.slice(start, start + 16)), Array(16).fill(0));
});

test("schema 10 to 11: the trade form is added zeroed, nothing else changes", () => {
  // checkMigration fills the old pad byte with noise, so a step that skipped the zeroing fails.
  const { save, b, from, to } = checkMigration(10, 11, ["wEventFlags", "wToggleableObjectFlags"]);
  const pad = wramOffset(from, "wOptions3") + 1;
  assert.notEqual(save[pad], 0, "the noise should have made the old pad byte non-zero");
  assert.equal(wramOffset(to, "wroguenpctradeform"), pad);
  assert.equal(b[pad], 0, "wroguenpctradeform");
});

// Schema 5 -> 6 moves bank-0 and bank-2 fields, which checkMigration's bank-1 noise never reaches,
// so this builds its own save: noise over all of bank 0, the bank-2 fallen log + offer DVs, and
// bank 1 from the item counts on (as checkMigration does).
function x7Save(fallenCount) {
  const full = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "..", "save_schemas", `schema_${id}.json`), "utf8"));
  const from = full(5), to = full(6);
  const save = syntheticSave("5");
  let x = 0x5eed0b0e;
  const noise = (a, b) => { for (let i = a; i < b; i++) { x = (Math.imul(x, 1103515245) + 12345) >>> 0; save[i] = x >>> 24; } };
  noise(offsetOf(0, "a000"), offsetOf(0, "c000"));
  noise(offsetOf(2, "ba53"), offsetOf(2, "bd74"));
  const bank1End = Math.max(...from.sram.filter((f) => f.bank === 1).map((f) => offsetOf(f.bank, f.address) + f.size));
  noise(wramOffset(from, "wRecoveryItemCounts"), bank1End);
  save[wramOffset(from, "wPartyCount")] = 0;
  save[wramOffset(from, "wPartySpecies")] = 0xff;
  save[wramOffset(from, "wBoxCount")] = 0;
  save[wramOffset(from, "wCurrentBoxNum")] = 0;
  save[wramOffset(from, "wFallenCount")] = fallenCount;
  recomputeChecksums(save, from);
  recomputeChecksums(save, from);
  return { save, from, to };
}

test("schema 5 to 6: X7 page vacated, fields moved by label, forest map repacked, fallen log trimmed", () => {
  const { save, from, to } = x7Save(12);
  const out = api.convert(save, packageTargeting(6), { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  const b = out.bytes;
  assert.deepEqual(api.readHeader(b), { present: true, valid: true, schemaId: 6 });
  for (const [name, good] of Object.entries(api.checksumStatus(b, to))) assert.equal(good, true, `checksum ${name}`);
  const mainSum = from.checksums.find((c) => c.name === "main");
  const mainAt = offsetOf(mainSum.at_bank, mainSum.at);
  // Every SRAM field that survives keeps its bytes at its new address (the reshaped two below).
  for (const t of to.sram) {
    if (["sProcForestStagingBuffer", "sFallenLog", "sFallenLogEnd", "sMainData"].includes(t.label)) continue;
    if (t.label.startsWith("sSaveHeader")) continue; // rewritten as schema 6 by design
    const f = from.sram.find((s) => s.label === t.label);
    const o = offsetOf(f.bank, f.address), n = offsetOf(t.bank, t.address);
    if (n === mainAt) continue; // recomputed by design
    for (let i = 0; i < t.size; i++) if (b[n + i] !== save[o + i]) assert.fail(`${t.label}+${i} changed`);
    const a = parseInt(t.address, 16);
    assert.ok(!t.size || a + t.size <= 0xbd00 || a >= 0xbe00, `${t.label} lies in the X7 page`);
  }
  // Forest map: old stride copy (base 81, stride 26) -> compact 20x20.
  const oldMap = from.sram.find((s) => s.label === "sProcForestStagingBuffer");
  const newMap = to.sram.find((s) => s.label === "sProcForestStagingBuffer");
  const mo = offsetOf(oldMap.bank, oldMap.address), md = offsetOf(newMap.bank, newMap.address);
  for (let r = 0; r < 20; r++)
    for (let c = 0; c < 20; c++)
      assert.equal(b[md + r * 20 + c], save[mo + 81 + r * 26 + c], `forest map row ${r} col ${c}`);
  // Fallen log: first 10 entries kept in place, count clamped 12 -> 10.
  const log = to.sram.find((s) => s.label === "sFallenLog");
  const lo = offsetOf(log.bank, log.address);
  for (let i = 0; i < log.size; i++) assert.equal(b[lo + i], save[lo + i], `fallen log byte ${i}`);
  assert.equal(b[wramOffset(to, "wFallenCount")], 10);
  // Every other saved WRAM field is untouched.
  for (const f of from.saved_wram) {
    if (f.label === "wFallenCount") continue;
    const t = to.saved_wram.find((s) => s.label === f.label);
    const o = wramOffset(from, f.label), n = wramOffset(to, f.label);
    for (let i = 0; i < Math.min(f.size, t.size); i++) if (b[n + i] !== save[o + i]) assert.fail(`${f.label}+${i} changed`);
  }
});

test("schema 5 to 6: a fallen count within the new capacity is kept", () => {
  const { save, to } = x7Save(3);
  const out = api.convert(save, packageTargeting(6), { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  assert.equal(out.bytes[wramOffset(to, "wFallenCount")], 3);
});

test("schema 30 to 31: every placed doll keeps its spot under its new number", () => {
  const loss = ["sLossRecovery1", "sLossRecovery2", "sLossRecovery3", "sLossRecoveryCRC", "sLossRecoveryValid"];
  // by name: schema 30's list in order, against the tree's own table
  const before = [
    "CHARMANDER", "SQUIRTLE", "OMANYTE_DECO", "VOLTORB_DECO", "GENGAR", "CHANSEY", "SNORLAX_DECO",
    "PIKACHU", "POKEDEX", "OLD_AMBER", "EEVEE", "DODUO", "PSYDUCK", "NIDORINO", "KABUTO", "SPEAROW",
    "CUBONE", "ARTICUNO", "ZAPDOS", "MOLTRES", "MEWTWO", "FEAROW", "KANGASKHAN", "LAPRAS", "MACHOP",
    "MEW", "NIDORAN_F", "PIDGEY", "SLOWPOKE", "VAPOREON", "BULBASAUR", "CLEFAIRY", "JIGGLYPUFF",
    "MACHOKE", "MEOWTH", "MR_MIME", "NIDORAN_M", "ODDISH", "PIDGEOT", "POLIWRATH", "SANDSHREW", "SEEL2",
    "JOLTEON", "FLAREON", "WIGGLYTUFF", "PORYGON", "DRAGONITE"];
  const src = fs.readFileSync(path.join(__dirname, "..", "..", "..", "custom_functions", "room_decor.asm"), "utf8");
  const table = src.slice(src.indexOf("DecorationSpriteTable:"), src.indexOf("DEF NUM_ROOM_DECORATIONS"));
  const after = [...table.matchAll(/^\s*db SPRITE_(\w+)/gm)].map((m) => m[1]);
  assert.equal(before.length, 47);
  const { from, to } = checkMigration(30, 31, [], [...loss, "sRoomDecorSlots"]);
  const pkg = packageTargeting("31");
  const field = (label) => { const f = to.sram.find((s) => s.label === label); return [offsetOf(f.bank, f.address), f.size]; };
  const [slots] = field("sRoomDecorSlots"), cleared = loss.map(field);
  for (let base = 0; base < 256; base += 8) {
    const save = syntheticSave("30");
    for (let i = 0; i < 8; i++) save[slots + i] = base + i;
    const out = api.convert(save, pkg, { mode: "continue" });
    assert.equal(out.ok, true, out.reason);
    for (let i = 0; i < 8; i++) {
      const id = base + i, got = out.bytes[slots + i];
      if (id >= 1 && id <= 47) assert.equal(after[got - 1], before[id - 1], `doll ${id}`);
      else assert.equal(got, 0, `value ${id} is no doll`);
    }
    for (let i = 0; i < save.length; i++) {
      if ((i >= slots && i < slots + 8) || (i >= 0x2040 && i < 0x2048)) continue;
      if (cleared.some(([o, n]) => i >= o && i < o + n)) { assert.equal(out.bytes[i], 0, `loss record byte ${i}`); continue; }
      if (out.bytes[i] !== save[i]) assert.equal(out.bytes[i], save[i], `unrelated byte ${i}`);
    }
    assert.equal(api.checksumStatus(out.bytes, to).main, true);
  }
});

test("schema 29 to 30: Pokedex flags follow their species to the new numbers", () => {
  const loss = ["sLossRecovery1", "sLossRecovery2", "sLossRecovery3", "sLossRecoveryCRC", "sLossRecoveryValid"];
  const { from, to } = checkMigration(29, 30, [], loss); // everything but the Pokedex, which it leaves blank
  const pkg = packageTargeting("30"), main = to.checksums.find((c) => c.name === "main");
  const sum = offsetOf(main.at_bank, main.at);
  const bit = (bytes, at, dex) => (bytes[at + ((dex - 1) >> 3)] >> ((dex - 1) & 7)) & 1;
  // by name, from the two schemas' own constants: every species keeps its own flag
  const names = Object.keys(to.constants).filter((k) => /^DEX_/.test(k) && !/^DEX_(FORM|REG|ROW)_/.test(k)
    && !["DEX_ESPEON", "DEX_UMBREON"].includes(k));
  assert.equal(names.length, 252);
  assert.equal(new Set(names.map((k) => to.constants[k])).size, 252);
  assert.deepEqual(["DEX_QUAGSIRE", "DEX_ESPEON", "DEX_UMBREON", "DEX_MURKROW", "DEX_CELEBI", "DEX_MISMAGIUS",
                    "DEX_ANNIHILAPE"].map((k) => to.constants[k]), [192, 193, 194, 195, 240, 241, 254]);
  const owned = wramOffset(from, "wPokedexOwned"), seen = wramOffset(from, "wPokedexSeen");
  assert.equal(seen, owned + 32);
  const cleared = loss.map((label) => {
    const f = to.sram.find((s) => s.label === label), o = offsetOf(f.bank, f.address);
    return [o, o + f.size];
  });
  let x = 0x1234567;
  for (let round = 0; round < 8; round++) {
    const save = syntheticSave("29");
    for (let i = 0; i < 64; i++) { x = (Math.imul(x, 1103515245) + 12345) >>> 0; save[owned + i] = x >>> 24; }
    recomputeChecksums(save, from);
    const out = api.convert(save, pkg, { mode: "continue" });
    assert.equal(out.ok, true, out.reason);
    const b = out.bytes;
    for (const at of [owned, seen]) {
      for (const k of names) assert.equal(bit(b, at, to.constants[k]), bit(save, at, from.constants[k]), k);
      for (const dex of [193, 194]) assert.equal(bit(b, at, dex), 0, `reserved ${dex}`);
    }
    for (let i = 0; i < save.length; i++) {
      if ((i >= owned && i < owned + 64) || i === sum || (i >= 0x2040 && i < 0x2048)) continue;
      if (cleared.some(([lo, hi]) => i >= lo && i < hi)) { assert.equal(b[i], 0, `loss record byte ${i}`); continue; }
      if (b[i] !== save[i]) assert.equal(b[i], save[i], `unrelated byte ${i}`);
    }
    assert.equal(api.checksumStatus(b, to).main, true);
  }
});

test("schema 28 to 29: a Gambler-era stage event of type 6 is cleared, every other event carries over", () => {
  const full = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "..", "save_schemas", `schema_${id}.json`), "utf8"));
  const from = full(28), to = full(29), pkg = packageTargeting("29");
  const at = wramOffset(to, "wStageEvent");
  assert.equal(at, wramOffset(from, "wStageEvent"));
  const main = to.checksums.find((c) => c.name === "main");
  const sum = offsetOf(main.at_bank, main.at);
  // type 6 in any phase, with or without the stole-item bit, becomes none; types 0-5 are untouched
  for (const [stored, want] of [[0x00, 0x00], [0x04, 0x04], [0x0d, 0x0d], [0x25, 0x25],
                                [0x06, 0x00], [0x0e, 0x00], [0x26, 0x00], [0x07, 0x07]]) {
    const save = syntheticSave("28");
    save[at] = stored; save[at - 1] = 0x5a; save[at + 1] = 0xa5;
    recomputeChecksums(save, from);
    const out = api.convert(save, pkg, { mode: "continue" });
    assert.equal(out.ok, true, out.reason);
    const b = out.bytes;
    assert.equal(b[at], want, `stage event ${stored}`);
    for (let i = 0; i < save.length; i++) {
      if (i === at || i === sum || (i >= 0x2040 && i < 0x2048)) continue; // field, checksum, header
      if (b[i] !== save[i]) assert.equal(b[i], save[i], `unrelated byte ${i}`);
    }
    assert.equal(api.checksumStatus(b, to).main, true);
  }
});

test("schema 27 to 28: the mini-boss count survives as a count, with nobody recorded as beaten", () => {
  const full = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "..", "save_schemas", `schema_${id}.json`), "utf8"));
  const from = full(27), to = full(28), pkg = packageTargeting("28");
  const at = wramOffset(to, "wMiniBossCount"), flags = wramOffset(to, "wRogueFlagsBitfield");
  assert.equal(at, wramOffset(from, "wMiniBossCount"));
  assert.equal(flags, wramOffset(from, "wRogueFlagsBitfield"));
  const main = to.checksums.find((c) => c.name === "main");
  const sum = offsetOf(main.at_bank, main.at);
  for (const [count, want] of [[0, 0], [1, 1], [2, 2], [0xff, 2]]) {
    const save = syntheticSave("27");
    save[at] = count; save[at - 1] = 0x5a; save[at + 1] = 0xa5;
    save[flags] = 0xf1;                   // Koichi offered behind door 2, and active
    recomputeChecksums(save, from);
    const out = api.convert(save, pkg, { mode: "continue" });
    assert.equal(out.ok, true, out.reason);
    const b = out.bytes;
    assert.equal(b[at], want, `count ${count}`);
    assert.equal(b[flags], 0xf1, "the pending offer is untouched");
    for (let i = 0; i < save.length; i++) {
      if (i === at || i === sum || (i >= 0x2040 && i < 0x2048)) continue; // field, checksum, header
      if (b[i] !== save[i]) assert.equal(b[i], save[i], `unrelated byte ${i}`);
    }
    assert.equal(api.checksumStatus(b, to).main, true);
  }
});

test("schema 26 to 27: the JOEY challenge starts off and unearned, nothing else changes", () => {
  const full = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "..", "save_schemas", `schema_${id}.json`), "utf8"));
  const from = full(26), to = full(27);
  const save = syntheticSave("26"), pkg = packageTargeting("27");
  const ext = wramOffset(to, "wRunChallengesExt"), badges2 = wramOffset(to, "wChallengeBadges2");
  assert.equal(wramOffset(from, "wRunChallengesExt"), -1);
  assert.equal(ext, wramOffset(from, "wWildGenericBeaten") + 1, "the pad after wWildGenericBeaten");
  assert.equal(badges2, wramOffset(from, "wChallengeBadges2"));
  // Neighbours and the kept badges carry noise; the pad and the new badge bit hold stale bits.
  save[ext - 1] = 0x5a;                   // wWildGenericBeaten
  save[ext] = 0xff;                       // stale pad
  save[ext + 1] = 0xa5;
  save[badges2] = 0xff;                   // every extra earned, plus a stale bit 5
  save.set([0x12, 0x34], wramOffset(to, "wRunChallenges"));
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  const b = out.bytes;
  assert.equal(b[ext], 0, "no challenge 16-23 on");
  assert.equal(b[badges2], 0xdf, "bit 5 (JOEY) cleared, the other extras kept");
  assert.deepEqual([b[ext - 1], b[ext + 1]], [0x5a, 0xa5]);
  assert.deepEqual(Array.from(b.slice(wramOffset(to, "wRunChallenges"), wramOffset(to, "wRunChallenges") + 2)), [0x12, 0x34]);
  const main = to.checksums.find((c) => c.name === "main");
  const sum = offsetOf(main.at_bank, main.at);
  for (let i = 0; i < save.length; i++) {
    if (i === ext || i === badges2 || i === sum || (i >= 0x2040 && i < 0x2048)) continue; // fields, checksum, header
    if (b[i] !== save[i]) assert.equal(b[i], save[i], `unrelated byte ${i}`);
  }
  assert.equal(api.checksumStatus(b, to).main, true);
});

test("schema 25 to 26: shiny rolls start never shiny, the ELEMENT BOY's data and events survive the rename", () => {
  const full = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "..", "save_schemas", `schema_${id}.json`), "utf8"));
  const from = full(25), to = full(26);
  const save = syntheticSave("25"), pkg = packageTargeting("26");
  const sram = (s, label) => { const f = s.sram.find((g) => g.label === label); return f ? offsetOf(f.bank, f.address) : -1; };
  // Noise in every event bit, the two renamed fields, the offers' DVs and tags, and the new bytes.
  const ev = wramOffset(from, "wEventFlags");
  let x = 0x2468ace1;
  const noise = (at, n) => { for (let i = 0; i < n; i++) { x = (Math.imul(x, 1103515245) + 12345) >>> 0; save[at + i] = x >>> 24; } };
  noise(ev, 64);
  const type = sram(from, "sElementPrismType"), carts = sram(from, "sPrismCartridges");
  save[type] = 0x14; save[carts] = 0x55; save[carts + 1] = 0x2a;
  noise(sram(from, "sRogueOfferDVs"), 9);
  const shiny = sram(to, "sRogueOfferShiny");
  assert.equal(shiny, sram(from, "sRogueOfferDVTag") + 3);
  save.set([0, 0, 0], shiny);             // stale free space that would read as shiny
  recomputeChecksums(save, from);
  const out = api.convert(save, pkg, { mode: "continue" });
  assert.equal(out.ok, true, out.reason);
  const b = out.bytes;
  assert.deepEqual(Array.from(b.slice(shiny, shiny + 3)), [0xff, 0xff, 0xff]);
  // Renamed in place: old name and new name, same address, same bytes.
  assert.equal(sram(to, "sElementBoyType"), type);
  assert.equal(sram(to, "sElementBoyCartridges"), carts);
  assert.equal(sram(to, "sElementPrismType"), -1);
  assert.deepEqual([b[type], b[carts], b[carts + 1]], [0x14, 0x55, 0x2a]);
  // Every constant a save can store, by name, through the rename.
  const oldName = (k) => k.replace("ELEMENT_BOY", k.startsWith("EVENT_") ? "PRISM" : "ELEMENT_PRISM");
  let renamed = 0;
  for (const [k, v] of Object.entries(to.constants)) {
    if (k === "SAVE_SCHEMA_ID" || !k.includes("ELEMENT_BOY")) continue;
    assert.equal(from.constants[oldName(k)], v, `${k} changed value`);
    renamed++;
  }
  assert.ok(renamed >= 20, `only ${renamed} renamed constants`);
  for (const [k, v] of Object.entries(from.constants))
    if (k.startsWith("EVENT_") && !k.includes("PRISM")) assert.equal(to.constants[k], v, `${k} changed value`);
  assert.equal(wramOffset(to, "wEventFlags"), ev);
  const bit = (bytes, k, c) => (bytes[ev + (c[k] >> 3)] >> (c[k] & 7)) & 1;
  for (const k of Object.keys(to.constants).filter((n) => n.startsWith("EVENT_ELEMENT_BOY_")))
    assert.equal(bit(b, k, to.constants), bit(save, oldName(k), from.constants), `${k} lost its flag`);
  // Nothing else changes but the header.
  for (let i = 0; i < save.length; i++)
    if (!(i >= shiny && i < shiny + 3) && !(i >= 0x2040 && i < 0x2048)) assert.equal(b[i], save[i], `unrelated byte ${i}`);
  assert.equal(api.checksumStatus(b, to).main, true);
});

test("damaged, foreign or wrapped files are refused with a reason", () => {
  const good = syntheticSave(TARGET);
  const cases = [
    [good.slice(0, 1000), "size"],
    [new Uint8Array(api.SRAM_SIZE + 16), "wrapped"],
    [new Uint8Array(84410), "state"],
  ];
  const badSum = new Uint8Array(good);
  badSum[wramOffset(PKG.schemas[TARGET], "wPlayerName") + 5] ^= 1;
  cases.push([badSum, "checksum"]);
  const badHeader = new Uint8Array(good);
  badHeader[offsetOf(1, "a040") + 6] ^= 0xff;
  cases.push([badHeader, "header"]);
  const future = new Uint8Array(good);
  writeHeader(future, 99);
  cases.push([future, "unknown_schema"]);
  const party = new Uint8Array(good);
  party[wramOffset(PKG.schemas[TARGET], "wPartyCount")] = 7;
  recomputeChecksums(party, PKG.schemas[TARGET], ["main"]);
  cases.push([party, "bounds"]);
  for (const [bytes, code] of cases) {
    const r = api.convert(bytes, PKG, { mode: "continue" });
    assert.equal(r.ok, false);
    assert.equal(r.code, code, `${code}: got ${r.code} (${r.reason})`);
    assert.ok(r.reason.length > 10);
  }
});

test("a baseline save with a bad checksum is refused even with the right ROM", () => {
  const save = syntheticSave(BASELINE, { tag: false });
  save[wramOffset(PKG.schemas[BASELINE], "wPlayerName") + 6] ^= 1;
  assert.equal(api.convert(save, PKG, { source: BASELINE }).code, "checksum");
});

test("a package with an unknown step is refused, not half-applied", () => {
  const broken = JSON.parse(JSON.stringify(PKG));
  broken.migrations = [{ from: BASELINE, to: TARGET, steps: ["teleport"] }];
  assert.equal(api.convert(syntheticSave(BASELINE, { tag: false }), broken, { source: BASELINE }).code, "bad_package");
});

test("recovery copies only the listed permanent fields into the template", () => {
  const schema = PKG.schemas[TARGET];
  const template = syntheticSave(TARGET);
  const source = syntheticSave(TARGET);
  const keyItems = schema.sram.find((f) => f.label === "sKeyItemTiers");
  const tm = schema.sram.find((f) => f.label === "sTMBitfield");
  source.set([1, 2, 3, 4], offsetOf(keyItems.bank, keyItems.address));
  source.set([9, 9, 9, 9, 9, 9, 9], offsetOf(tm.bank, tm.address));
  source.set([0x81, 0x50], wramOffset(schema, "wPlayerName"));
  recomputeChecksums(source, schema, ["main"]);
  const pkg = JSON.parse(JSON.stringify(PKG));
  pkg.recovery = { template: Buffer.from(template).toString("base64"), keep_sram: ["sKeyItemTiers"],
    keep_wram: ["wPlayerName"], keep_event_bytes: [], recompute_checksums: ["main"], always_lost: ["party"] };
  const out = api.convert(source, pkg, { mode: "recovery" });
  assert.equal(out.ok, true, out.reason);
  const o = offsetOf(keyItems.bank, keyItems.address);
  assert.deepEqual(Array.from(out.bytes.slice(o, o + 4)), [1, 2, 3, 4]);
  const t = offsetOf(tm.bank, tm.address);
  assert.deepEqual(Array.from(out.bytes.slice(t, t + 7)), Array.from(template.slice(t, t + 7)), "TMs are run state");
  assert.equal(out.bytes[wramOffset(schema, "wPlayerName")], 0x81);
  assert.deepEqual(out.report.kept, ["sKeyItemTiers", "wPlayerName"]);
  assert.ok(out.report.lost.includes("party"));
  assert.equal(api.checksumStatus(out.bytes, schema).main, true);
  assert.equal(api.convert(source, PKG, { mode: "recovery" }).code, PKG.recovery ? undefined : "no_recovery");
});

const FIXTURES = process.env.RR_SAVE_FIXTURES;
test("real baseline saves convert", { skip: !FIXTURES && "RR_SAVE_FIXTURES not set" }, () => {
  const outDir = path.join(FIXTURES, "converted");
  fs.mkdirSync(outDir, { recursive: true });
  const files = fs.readdirSync(FIXTURES).filter((f) => f.endsWith(".sav"));
  assert.ok(files.length > 0);
  for (const file of files) {
    const save = new Uint8Array(fs.readFileSync(path.join(FIXTURES, file)));
    const id = api.identify(save, PKG);
    assert.equal(id.needsRom, true, file);
    const out = api.convert(save, PKG, { source: BASELINE, mode: "continue" });
    assert.equal(out.ok, true, `${file}: ${out.reason}`);
    fs.writeFileSync(path.join(outDir, file), out.bytes);
    const meta = path.join(FIXTURES, file.replace(/\.sav$/, ".json"));
    if (fs.existsSync(meta)) fs.copyFileSync(meta, path.join(outDir, path.basename(meta)));
  }
});
