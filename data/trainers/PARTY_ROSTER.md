# Party roster

The source of truth for every banded trainer team: which species each boss-type trainer can field,
band by band. `tools/gen_party_roster.py` turns this file into `data/trainers/band_pools.asm`, and
`make audit` fails if the two disagree. **Edit this file, never the asm**, then run:

```
python3 tools/gen_party_roster.py
```

Started 2026-10-07 from the shipping gym pools, which matched the old `LEADER_REVIEW.md` sheet
(v2, 2026-09-28) entry for entry. Team sizes, levels and moveset rows are not set here: they are
the per-round knobs in `constants/balance_constants.asm` (`GYM_R<n>_*` for gym leaders) and the
mix rows in `data/trainers/party_specs.asm`.

## How to edit

- **Bands.** Each band covers two rounds: band 1 is rounds 1-2 (gyms 1-2), band 2 rounds 3-4,
  band 3 rounds 5-6, band 4 rounds 7-8.
- **Aces:** one is rolled at random for the last slot of every team. Used **exactly as written**,
  never evolved, so write the form you want at that band's levels. List one twice to double its
  odds. **Optional:** a band with no `- Aces:` line has no ace, and every slot is fodder.
- **Aces (round N):** gym leaders only, optional. Replaces the band's Aces for that one round,
  so gym 1 (ace L13) and gym 2 (ace L20) need not share a list. The band's other round keeps
  the plain `- Aces:` line. Same rules as Aces: as written, and at least one untagged entry.
- **Fodder:** fills the other slots, **evolved by level** by the trainer engine, so list base
  forms (`Geodude`, not `Golem`). A pick that matches the ace species is rerolled.
- **Off-type:** fills **one** slot, and is the fallback when every on-type fodder species is
  already on the team. Also evolved by level. **Optional**, like Aces: gym leaders have none in
  band 1. Fodder is the only list every band must have.
- **(johto)** entries only appear when Johto is on, **(warp)** entries only when Time Warp is on.
  Untagged entries are always available, so every Aces list needs at least one untagged entry
  (Johto-only gym leaders excepted). An ace list with nothing eligible does not skip the ace: it
  fields the list's first entry whatever its run.
- **Names** are species names (`Nidoran M`, `Mr Mime`, `Porygon2`) or form names (`Hisuian
  Growlithe`, `Galarian Meowth`, `Espeon`, `Aqua Tauros`, `Sandy Shocks`); a form name is spelled
  as its file in `data/pokemon/forms/` reads. An unknown name is an error.
- **Order matters only for the asm:** within a list, the generator keeps your order per run.
  Identical lists within one character become a zero-byte alias automatically.
- **Sets (optional, any character):** a `#### Sets: <tiers>` heading inside a character's block,
  followed by a `| Species | Move, Move, Move, Move | Notes |` table, adds curated movesets to
  the corpus (`tools/gen_movesets.py`, run from Windows). The heading's tiers decide who can
  draw them: a corpus grade (`TIER_HARD`, ...) puts them in the shared pool, a character's own
  bit (`TIER_GAMBLER`, `TIER_LEGENDARY_BOSS`, `TIER_CUP_LASS`) keeps them for a mix that asks for
  it. A character with a Sets table needs a row for every species it can field, evolutions
  included, or `make audit` fails. Today only the Gambler has one.
- Anything that is not a `### Name` header, a `**Band n...**` line, one of the three list
  bullets or a Sets table is free prose and is ignored.

The gym leaders' team sizes and levels, straight from `constants/balance_constants.asm`:

<!-- BEGIN GENERATED: gym curve -->
<!-- Rewritten by tools/gen_party_roster.py from GYM_R<n>_MONS/BASE/STEP in constants/balance_constants.asm. Do not edit by hand. -->

| Band | Rounds | Team size | Slot 0 L | Ace L |
|---|---|---|---|---|
| 1 | 1-2 | 2-2 | 13-19 | 15-21 |
| 2 | 3-4 | 3-3 | 22-27 | 28-31 |
| 3 | 5-6 | 4-4 | 31-39 | 37-45 |
| 4 | 7-8 | 5-6 | 41-47 | 49-57 |

<!-- END GENERATED: gym curve -->

## Gym leaders

**Brock edits applied (2026-09-28):**
Aerodactyl out of the gym 1-2 aces; Sudowoodo added to gym 5-8 fodder; Steelix is ace-only: the
engine evolves Onix at L43, so from gyms 7-8 (fodder L44+) Steelix is an ace and Onix leaves the
fodder.

### Brock (ROCK)

**Band 1: rounds 1-2**
- Aces: Onix, Sudowoodo (johto)
- Fodder: Geodude, Kabuto, Omanyte, Rhyhorn, Shuckle (johto), Corsola (johto), Larvitar (johto)

**Band 2: rounds 3-4**
- Aces: Golem, Aerodactyl, Rhydon, Sudowoodo (johto)
- Fodder: Geodude, Kabuto, Omanyte, Rhyhorn, Onix, Corsola (johto), Shuckle (johto), Larvitar (johto), Hisuian Growlithe (warp), Galarian Meowth (warp)
- Off-type: Zubat, Pinsir, Lickitung

**Band 3: rounds 5-6**
- Aces: Golem, Rhydon, Kabutops, Omastar, Tyranitar (johto), Steelix (johto), Kleavor (warp)
- Fodder: Geodude, Kabuto, Omanyte, Rhyhorn, Onix, Aerodactyl, Sudowoodo (johto), Corsola (johto), Shuckle (johto), Skarmory (johto), Slugma (johto), Hisuian Growlithe (warp), Galarian Meowth (warp)
- Off-type: Zubat, Pinsir, Lickitung, Vulpix, Mankey, Chansey, Sandshrew

**Band 4: rounds 7-8**
- Aces: Golem, Rhydon, Kabutops, Omastar, Tyranitar (johto), Steelix (johto), Kleavor (warp), Rhyperior (warp)
- Fodder: Geodude, Kabuto, Omanyte, Rhyhorn, Aerodactyl, Sudowoodo (johto), Corsola (johto), Shuckle (johto), Skarmory (johto), Slugma (johto), Hisuian Growlithe (warp), Galarian Meowth (warp)
- Off-type: Zubat, Pinsir, Lickitung, Vulpix, Mankey, Chansey, Sandshrew, Diglett, Slowpoke

### Misty (WATER)

**Band 1: rounds 1-2**
- Aces (round 1): Wartortle, Poliwhirl, Seaking
- Aces: Starmie, Tentacruel, Vaporeon
- Fodder: Seel, Psyduck, Krabby, Kabuto, Shellder, Omanyte, Poliwag, Tentacool, Horsea, Goldeen, Magikarp, Eevee, Slowpoke, Squirtle, Remoraid (johto), Wooper (johto), Marill (johto), Totodile (johto), Corsola (johto), Wiglett (warp)

**Band 2: rounds 3-4**
- Aces: Starmie, Gyarados, Slowbro, Blastoise, Vaporeon
- Fodder: Kabuto, Omanyte, Krabby, Shellder, Psyduck, Poliwag, Tentacool, Horsea, Goldeen, Magikarp, Eevee, Slowpoke, Squirtle, Seel, Remoraid (johto), Wooper (johto), Marill (johto), Totodile (johto), Corsola (johto), Wiglett (warp)
- Off-type: Dratini, Nidoran F, Jigglypuff, Diglett, Ponyta, Hisuian Qwilfish (warp)

**Band 3: rounds 5-6**
- Aces: Starmie, Lapras, Slowbro, Kingdra (johto), Aqua Tauros (warp)
- Fodder: Seel, Kabuto, Omanyte, Staryu, Shellder, Krabby, Psyduck, Poliwag, Tentacool, Horsea, Goldeen, Magikarp, Lapras, Eevee, Slowpoke, Squirtle, Chinchou (johto), Qwilfish (johto), Remoraid (johto), Mantine (johto), Wooper (johto), Marill (johto), Totodile (johto), Corsola (johto), Wiglett (warp)
- Off-type: Nidoran F, Dratini, Jigglypuff, Diglett, Ponyta, Hisuian Qwilfish (warp)

**Band 4: rounds 7-8**
- Aces: Starmie, Lapras, Slowbro, Kingdra (johto), Suicune (johto)
- Fodder: Seel, Kabuto, Omanyte, Krabby, Staryu, Shellder, Psyduck, Poliwag, Tentacool, Horsea, Goldeen, Magikarp, Lapras, Eevee, Slowpoke, Squirtle, Chinchou (johto), Qwilfish (johto), Remoraid (johto), Mantine (johto), Wooper (johto), Marill (johto), Totodile (johto), Corsola (johto), Wiglett (warp), Aqua Tauros (warp)
- Off-type: Nidoran F, Dratini, Jigglypuff, Diglett, Ponyta, Exeggcute, Hisuian Qwilfish (warp)

### LtSurge (ELECTRIC)

**Band 1: rounds 1-2**
- Aces: Raichu, Magneton, Electabuzz, Lanturn (johto)
- Fodder: Pikachu, Voltorb, Magnemite, Mareep (johto), Chinchou (johto), Alolan Geodude (warp)

**Band 2: rounds 3-4**
- Aces: Raichu, Electabuzz, Magneton, Electrode, Ampharos (johto), Alolan Golem (warp)
- Fodder: Pikachu, Voltorb, Magnemite, Mareep (johto), Chinchou (johto), Alolan Geodude (warp), Sandy Shocks (warp)
- Off-type: Spearow, Porygon, Lickitung, Doduo, Rattata, Tangela, Magikarp

**Band 3: rounds 5-6**
- Aces: Jolteon, Electivire (warp), Magnezone (warp), Alolan Golem (warp)
- Fodder: Pikachu, Voltorb, Magnemite, Electabuzz, Mareep (johto), Chinchou (johto), Alolan Geodude (warp), Sandy Shocks (warp)
- Off-type: Spearow, Porygon, Lickitung, Seel, Doduo, Bellsprout, Poliwag, Rattata, Tangela, Magikarp, Quagsire (johto)

**Band 4: rounds 7-8**
- Aces: Jolteon, Zapdos, Raikou (johto), Electivire (warp)
- Fodder: Pikachu, Voltorb, Magnemite, Electabuzz, Mareep (johto), Chinchou (johto), Alolan Geodude (warp), Sandy Shocks (warp)
- Off-type: Spearow, Porygon, Lickitung, Seel, Doduo, Bellsprout, Poliwag, Rattata, Tangela, Magikarp, Quagsire (johto)

### Erika (GRASS)

**Band 1: rounds 1-2**
- Aces: Gloom, Weepinbell, Tangela
- Fodder: Bulbasaur, Oddish, Bellsprout, Tangela, Paras, Chikorita (johto), Hoppip (johto), Sunkern (johto)

**Band 2: rounds 3-4**
- Aces: Vileplume, Victreebel, Venusaur, Meganium (johto), Bellossom (johto), Leafeon (warp), Tangrowth (warp)
- Fodder: Bulbasaur, Oddish, Bellsprout, Tangela, Paras, Exeggcute, Chikorita (johto), Hoppip (johto), Sunkern (johto), Toedscool (warp), Hisuian Voltorb (warp)
- Off-type: Dratini, Cubone, Clefairy, Vulpix, Seel

**Band 3: rounds 5-6**
- Aces: Vileplume, Victreebel, Venusaur, Exeggutor, Meganium (johto), Bellossom (johto), Tangrowth (warp)
- Fodder: Bulbasaur, Oddish, Bellsprout, Exeggcute, Tangela, Paras, Chikorita (johto), Hoppip (johto), Sunkern (johto), Toedscool (warp), Hisuian Voltorb (warp)
- Off-type: Chansey, Dratini, Cubone, Clefairy, Vulpix, Seel, Eevee

**Band 4: rounds 7-8**
- Aces: Exeggutor, Victreebel, Venusaur, Meganium (johto), Tangrowth (warp)
- Fodder: Bulbasaur, Oddish, Bellsprout, Exeggcute, Tangela, Paras, Chikorita (johto), Hoppip (johto), Sunkern (johto), Leafeon (warp), Toedscool (warp), Hisuian Voltorb (warp)
- Off-type: Chansey, Dratini, Cubone, Clefairy, Vulpix, Seel, Eevee

### Koga (POISON)

Janine shares this pool (2026-10-23): her `PartySpecPointers` row points at `KogaSpecs`, so she
has no block of her own. Edit Koga's lists for both of them.

**Band 1: rounds 1-2**
- Aces: Golbat, Venomoth, Arbok, Ariados (johto)
- Fodder: Gastly, Ekans, Nidoran M, Nidoran F, Zubat, Grimer, Koffing, Venonat, Bulbasaur, Oddish, Bellsprout, Weedle, Tentacool, Spinarak (johto), Qwilfish (johto), Galarian Slowpoke (warp), Alolan Grimer (warp), Paldean Wooper (warp), Hisuian Qwilfish (warp)

**Band 2: rounds 3-4**
- Aces: Weezing, Muk, Venomoth, Crobat (johto), Galarian Weezing (warp), Alolan Muk (warp)
- Fodder: Gastly, Ekans, Nidoran M, Nidoran F, Zubat, Grimer, Koffing, Venonat, Bulbasaur, Oddish, Bellsprout, Weedle, Tentacool, Spinarak (johto), Qwilfish (johto), Galarian Slowpoke (warp), Paldean Wooper (warp), Hisuian Qwilfish (warp)
- Off-type: Paras, Tangela, Drowzee, Voltorb, Magmar, Lapras, Scyther, Rhyhorn, Vulpix, Chansey, Ditto, Pidgey, Eevee, Porygon, Pineco (johto), Stantler (johto), Chinchou (johto), Girafarig (johto), Chikorita (johto), Shuckle (johto), Gligar (johto), Sneasel (johto), Alolan Grimer (warp)

**Band 3: rounds 5-6**
- Aces: Weezing, Muk, Nidoking, Nidoqueen, Gengar, Crobat (johto), Galarian Weezing (warp), Alolan Muk (warp), Galarian Slowking (warp), Galarian Slowbro (warp), Overqwil (warp)
- Fodder: Gastly, Ekans, Nidoran M, Nidoran F, Zubat, Grimer, Koffing, Venonat, Bulbasaur, Oddish, Bellsprout, Weedle, Tentacool, Qwilfish (johto), Galarian Slowpoke (warp), Galarian Weezing (warp), Hisuian Qwilfish (warp)
- Off-type: Paras, Tangela, Drowzee, Voltorb, Magmar, Lapras, Scyther, Rhyhorn, Vulpix, Chansey, Ditto, Pidgey, Eevee, Porygon, Tauros, Pineco (johto), Stantler (johto), Chinchou (johto), Girafarig (johto), Chikorita (johto), Shuckle (johto), Gligar (johto), Sneasel (johto), Alolan Grimer (warp)

**Band 4: rounds 7-8**
- Aces: Nidoking, Nidoqueen, Gengar, Crobat (johto)
- Fodder: Ekans, Nidoran M, Nidoran F, Zubat, Grimer, Koffing, Venonat, Gastly, Bulbasaur, Oddish, Bellsprout, Tentacool, Galarian Slowpoke (warp), Galarian Weezing (warp), Hisuian Qwilfish (warp)
- Off-type: Paras, Tangela, Drowzee, Voltorb, Magmar, Lapras, Scyther, Rhyhorn, Vulpix, Chansey, Ditto, Pidgey, Eevee, Porygon, Tauros, Pineco (johto), Stantler (johto), Chinchou (johto), Girafarig (johto), Chikorita (johto), Shuckle (johto), Gligar (johto), Sneasel (johto), Alolan Grimer (warp)

### Blaine (FIRE)

**Band 1: rounds 1-2**
- Aces (round 1): Charmeleon, Magmar
- Aces: Magmar, Charmeleon, Flareon
- Fodder: Vulpix, Growlithe, Ponyta, Charmander, Cyndaquil (johto), Slugma (johto), Houndour (johto)

**Band 2: rounds 3-4**
- Aces: Arcanine, Rapidash, Charizard, Ninetales, Houndoom (johto), Alolan Marowak (warp), Magmortar (warp)
- Fodder: Vulpix, Growlithe, Ponyta, Charmander, Magmar, Cyndaquil (johto), Slugma (johto), Houndour (johto)
- Off-type: Clefairy, Doduo, Tangela, Koffing, Geodude, Voltorb, Mankey, Kabuto, Oddish, Grimer, Meowth, Paras, Octillery (johto)

**Band 3: rounds 5-6**
- Aces: Arcanine, Rapidash, Charizard, Ninetales, Houndoom (johto), Alolan Marowak (warp), Magmortar (warp), Blaze Tauros (warp)
- Fodder: Vulpix, Growlithe, Ponyta, Charmander, Magmar, Flareon, Cyndaquil (johto), Slugma (johto), Houndour (johto)
- Off-type: Clefairy, Doduo, Tangela, Koffing, Geodude, Voltorb, Mankey, Kabuto, Oddish, Grimer, Kangaskhan, Chansey, Mr Mime, Meowth, Paras, Tauros, Octillery (johto)

**Band 4: rounds 7-8**
- Aces: Moltres, Arcanine, Charizard, Entei (johto), Galarian Moltres (warp), Alolan Marowak (warp)
- Fodder: Vulpix, Growlithe, Ponyta, Charmander, Magmar, Moltres, Flareon, Cyndaquil (johto), Slugma (johto), Houndour (johto), Blaze Tauros (warp)
- Off-type: Clefairy, Doduo, Tangela, Koffing, Geodude, Voltorb, Mankey, Kabuto, Oddish, Grimer, Kangaskhan, Chansey, Mr Mime, Meowth, Paras, Articuno, Tauros, Octillery (johto)

### Sabrina (PSYCHIC)

**Band 1: rounds 1-2**
- Aces: Mr Mime, Venomoth, Hypno
- Fodder: Abra, Drowzee, Slowpoke, Exeggcute, Natu (johto), Girafarig (johto), Galarian Ponyta (warp)

**Band 2: rounds 3-4**
- Aces: Kadabra, Hypno, Mr Mime, Jynx, Starmie
- Fodder: Abra, Drowzee, Slowpoke, Exeggcute, Mr Mime, Jynx, Natu (johto), Girafarig (johto), Galarian Ponyta (warp)
- Off-type: Gastly, Venonat, Eevee, Jigglypuff, Psyduck, Sandshrew, Porygon, Sentret (johto), Cyndaquil (johto)

**Band 3: rounds 5-6**
- Aces: Alakazam, Exeggutor, Slowbro, Starmie, Slowking (johto), Espeon (johto), Mr Rime (warp)
- Fodder: Abra, Drowzee, Mr Mime, Jynx, Slowpoke, Exeggcute, Staryu, Espeon (johto), Natu (johto), Girafarig (johto), Alolan Raichu (warp), Galarian Ponyta (warp)
- Off-type: Gastly, Venonat, Eevee, Jigglypuff, Psyduck, Sandshrew, Scyther, Hitmonlee, Porygon, Lapras, Sentret (johto), Cyndaquil (johto)

**Band 4: rounds 7-8**
- Aces: Alakazam, Exeggutor, Slowbro, Starmie, Slowking (johto), Espeon (johto), Mr Rime (warp), Galarian Articuno (warp)
- Fodder: Abra, Drowzee, Mr Mime, Jynx, Slowpoke, Exeggcute, Staryu, Espeon (johto), Natu (johto), Girafarig (johto), Alolan Raichu (warp), Galarian Ponyta (warp)
- Off-type: Gastly, Venonat, Eevee, Jigglypuff, Psyduck, Sandshrew, Scyther, Hitmonlee, Moltres, Snorlax, Porygon, Lapras, Sentret (johto), Cyndaquil (johto)

### Giovanni (GROUND)

Gym 1 has its own aces (2026-10-25): at L13 Marowak and Dugtrio already carry Bone Club and
Dig, Ground STAB a gym 1 team cannot answer. They wait for gym 2.

**Band 1: rounds 1-2**
- Aces (round 1): Onix, Sandslash, Nidorino, Nidorina
- Aces: Onix, Sandslash, Dugtrio, Marowak
- Fodder: Nidoran M, Nidoran F, Diglett, Sandshrew, Geodude, Cubone, Rhyhorn, Phanpy (johto), Wooper (johto), Larvitar (johto), Swinub (johto), Paldean Wooper (warp), Toedscool (warp)

**Band 2: rounds 3-4**
- Aces: Nidoking, Rhydon, Persian, Nidoqueen, Golem
- Fodder: Nidoran M, Nidoran F, Rhyhorn, Onix, Diglett, Sandshrew, Geodude, Cubone, Phanpy (johto), Wooper (johto), Larvitar (johto), Swinub (johto), Gligar (johto), Paldean Wooper (warp), Toedscool (warp)
- Off-type: Meowth, Kangaskhan, Magikarp, Machop, Charmander, Growlithe, Snubbull (johto), Murkrow (johto), Houndour (johto)

**Band 3: rounds 5-6**
- Aces: Nidoking, Rhydon, Persian, Nidoqueen, Golem, Ursaluna (warp)
- Fodder: Nidoran M, Nidoran F, Rhyhorn, Onix, Diglett, Sandshrew, Geodude, Cubone, Phanpy (johto), Wooper (johto), Larvitar (johto), Swinub (johto), Gligar (johto), Paldean Wooper (warp), Toedscool (warp), Sandy Shocks (warp)
- Off-type: Meowth, Kangaskhan, Magikarp, Pinsir, Exeggcute, Hitmonchan, Hitmonlee, Koffing, Machop, Electabuzz, Tauros, Charmander, Growlithe, Snubbull (johto), Murkrow (johto), Houndour (johto)

**Band 4: rounds 7-8**
- Aces: Nidoking, Rhydon, Persian, Nidoqueen, Golem, Ursaluna (warp)
- Fodder: Nidoran M, Nidoran F, Rhyhorn, Onix, Diglett, Sandshrew, Geodude, Cubone, Phanpy (johto), Wooper (johto), Larvitar (johto), Swinub (johto), Gligar (johto), Paldean Wooper (warp), Toedscool (warp), Sandy Shocks (warp), Ursaluna (warp)
- Off-type: Meowth, Kangaskhan, Magikarp, Pinsir, Exeggcute, Hitmonchan, Hitmonlee, Koffing, Machop, Electabuzz, Tauros, Charmander, Growlithe, Moltres, Snubbull (johto), Murkrow (johto), Houndour (johto)

### Falkner (FLYING) 

**Band 1: rounds 1-2**
- Aces: Pidgeotto, Fearow, Noctowl (johto), Togetic (johto)
- Fodder: Pidgey, Spearow, Doduo, Farfetchd, Zubat, Hoothoot (johto), Natu (johto), Hoppip (johto), Ledyba (johto), Butterfree

**Band 2: rounds 3-4**
- Aces: Pidgeot, Dodrio, Fearow, Noctowl (johto), Xatu (johto), Skarmory (johto), Gyarados, Mantine (johto), Scyther, Honchkrow (warp)
- Fodder: Pidgey, Spearow, Doduo, Farfetchd, Zubat, Hoothoot (johto), Natu (johto), Hoppip (johto), Ledyba (johto), Gligar (johto), Mantine (johto), Scyther, Murkrow (johto), Yanma (johto)
- Off-type: Diglett, Growlithe, Poliwag, Sentret (johto)

**Band 3: rounds 5-6**
- Aces: Dodrio, Aerodactyl, Skarmory (johto), Xatu (johto), Gyarados, Mantine (johto), Charizard, Honchkrow (warp)
- Fodder: Pidgey, Spearow, Doduo, Farfetchd, Zubat, Aerodactyl, Hoothoot (johto), Natu (johto), Hoppip (johto), Ledyba (johto), Murkrow (johto), Yanma (johto), Gligar (johto), Skarmory (johto), Gyarados, Mantine (johto), Scyther
- Off-type: Diglett, Growlithe, Poliwag, Sandshrew, Magnemite, Machop, Sentret (johto)

**Band 4: rounds 7-8**
- Aces: Galarian Moltres (warp), Articuno, Moltres, Zapdos, Galarian Articuno (warp), Galarian Zapdos (warp), Dragonite
- Fodder: Pidgey, Spearow, Doduo, Farfetchd, Zubat, Aerodactyl, Hoothoot (johto), Natu (johto), Hoppip (johto), Ledyba (johto), Murkrow (johto), Yanma (johto), Gligar (johto), Skarmory (johto), Gyarados, Mantine (johto), Scyther, Charizard
- Off-type: Diglett, Growlithe, Poliwag, Sandshrew, Magnemite, Machop, Snorlax, Lapras, Sentret (johto)

### Bugsy (BUG) 

**Band 1: rounds 1-2**
- Aces: Butterfree, Beedrill, Scyther, Venomoth, Parasect, Ariados (johto)
- Fodder: Caterpie, Weedle, Paras, Venonat, Ledyba (johto), Spinarak (johto), Pineco (johto)

**Band 2: rounds 3-4**
- Aces: Scyther, Pinsir, Venomoth, Heracross (johto)
- Fodder: Caterpie, Weedle, Paras, Venonat, Ledyba (johto), Spinarak (johto), Pineco (johto), Shuckle (johto)
- Off-type: Oddish, Poliwag, Geodude, Sentret (johto)

**Band 3: rounds 5-6**
- Aces: Pinsir, Scyther, Venomoth, Scizor (johto), Heracross (johto), Kleavor (warp)
- Fodder: Caterpie, Weedle, Paras, Venonat, Scyther, Pinsir, Ledyba (johto), Spinarak (johto), Yanma (johto), Pineco (johto), Heracross (johto), Shuckle (johto)
- Off-type: Oddish, Poliwag, Geodude, Onix, Sandshrew, Tangela, Sentret (johto)

**Band 4: rounds 7-8**
- Aces: Pinsir, Scizor (johto), Heracross (johto), Kleavor (warp)
- Fodder: Caterpie, Weedle, Paras, Venonat, Scyther, Pinsir, Ledyba (johto), Spinarak (johto), Yanma (johto), Pineco (johto), Heracross (johto), Shuckle (johto)
- Off-type: Oddish, Poliwag, Geodude, Onix, Sandshrew, Tangela, Chansey, Snorlax, Sentret (johto)

### Whitney (NORMAL) 

**Band 1: rounds 1-2**
- Aces (round 1): Raticate, Furret (johto), Lickitung, Porygon
- Aces: Clefable, Wigglytuff, Raticate, Lickitung, Furret (johto), Togetic (johto), Stantler (johto), Alolan Raticate (warp), Porygon, Noctowl (johto), Granbull (johto)
- Fodder: Rattata, Clefairy, Jigglypuff, Meowth, Lickitung, Eevee, Sentret (johto), Snubbull (johto), Aipom (johto), Teddiursa (johto), Togepi (johto), Dunsparce (johto), Pidgey, Spearow, Farfetch'd, Doduo, Hoothoot (johto), Houndour (johto), Alolan Rattata (warp), Alolan Meowth (warp), Ditto, Hisuian Qwilfish (warp)

**Band 2: rounds 3-4**
- Aces: Clefable, Wigglytuff, Miltank (johto), Ursaring (johto), Girafarig (johto), Persian, Kangaskhan, Lickilicky (warp), Alolan Persian (warp), Stantler (johto)
- Fodder: Rattata, Clefairy, Jigglypuff, Meowth, Lickitung, Eevee, Sentret (johto), Snubbull (johto), Aipom (johto), Teddiursa (johto), Togepi (johto), Dunsparce (johto), Girafarig (johto), Sneasel (johto), Alolan Rattata (warp), Alolan Meowth (warp), Houndour (johto), Ditto, Porygon, Stantler (johto), Pidgey, Spearow, Farfetch'd, Doduo, Hoothoot (johto), Hisuian Qwilfish (warp)
- Off-type: Drowzee, Marill (johto), Hoppip (johto), Natu (johto)

**Band 3: rounds 5-6**
- Aces: Clefable, Kangaskhan, Tauros, Snorlax, Miltank (johto), Porygon2 (johto), Persian, Lickilicky (warp), Ursaluna (warp)
- Fodder: Rattata, Clefairy, Jigglypuff, Meowth, Lickitung, Chansey, Kangaskhan, Tauros, Ditto, Eevee, Snorlax, Porygon, Sentret (johto), Togepi (johto), Stantler (johto), Dunsparce (johto), Snubbull (johto), Aipom (johto), Teddiursa (johto), Girafarig (johto), Alolan Rattata (warp), Alolan Meowth (warp), Houndour (johto), Pidgey, Spearow, Farfetch'd, Doduo, Hoothoot (johto), Sneasel (johto), Hisuian Qwilfish (warp)
- Off-type: Drowzee, Pikachu, Slowpoke, Gastly, Marill (johto), Hoppip (johto), Natu (johto)

**Band 4: rounds 7-8**
- Aces: Snorlax, Miltank (johto), Porygon Z (warp), Persian, Tauros, Galarian Moltres (warp), Scream Tail (warp), Ursaluna (warp)
- Fodder: Clefairy, Jigglypuff, Meowth, Lickitung, Chansey, Kangaskhan, Tauros, Ditto, Eevee, Snorlax, Porygon, Sentret (johto), Togepi (johto), Stantler (johto), Dunsparce (johto), Snubbull (johto), Aipom (johto), Teddiursa (johto), Girafarig (johto), Sylveon (warp), Alolan Rattata (warp), Alolan Meowth (warp), Houndour (johto), Pidgey, Spearow, Farfetch'd, Doduo, Hoothoot (johto), Sneasel (johto), Hisuian Qwilfish (warp)
- Off-type: Drowzee, Pikachu, Slowpoke, Gastly, Exeggcute, Lapras, Marill (johto), Hoppip (johto), Natu (johto)

### Morty (GHOST)

Agatha-style: Ghosts plus "spooky" Poisons and Dark (Normal here) mons in fodder, since only 2
Ghost lines exist without Time Warp.

**Band 1: rounds 1-2**
- Aces: Haunter, Misdreavus (johto)
- Fodder: Gastly, Cubone, Misdreavus (johto), Spinarak (johto), Murkrow (johto), Houndour (johto), Hoothoot (johto), Vulpix, Alolan Vulpix (warp)

**Band 2: rounds 3-4**
- Aces: Mismagius (warp), Gengar, Alolan Marowak (warp), Annihilape (warp)
- Fodder: Gastly, Cubone, Misdreavus (johto), Murkrow (johto), Houndour (johto), Hoothoot (johto), Girafarig (johto), Vulpix, Alolan Vulpix (warp)
- Off-type: Drowzee, Jynx, Exeggcute, Sneasel (johto), Spinarak (johto), Snubbull (johto), Mankey, Sudowoodo (johto)

**Band 3: rounds 5-6**
- Aces: Gengar, Mismagius (warp), Alolan Marowak (warp), Annihilape (warp)
- Fodder: Gastly, Cubone, Misdreavus (johto), Murkrow (johto), Houndour (johto), Hoothoot (johto), Girafarig (johto), Alolan Marowak (warp), Annihilape (warp), Vulpix, Alolan Vulpix (warp)
- Off-type: Drowzee, Jynx, Exeggcute, Slowpoke, Sneasel (johto), Umbreon (johto), Lapras, Snubbull (johto), Mankey, Sudowoodo (johto), Mantine (johto)

**Band 4: rounds 7-8**
- Aces: Gengar, Mismagius (warp), Alolan Marowak (warp), Annihilape (warp)
- Fodder: Gastly, Cubone, Misdreavus (johto), Houndour (johto), Hoothoot (johto), Alolan Marowak (warp), Annihilape (warp), Vulpix, Alolan Vulpix (warp)
- Off-type: Drowzee, Jynx, Exeggcute, Slowpoke, Sneasel (johto), Umbreon (johto), Lapras, Sudowoodo (johto), Mantine (johto)

### Chuck (FIGHTING)

**Band 1: rounds 1-2**
- Aces (round 1): Primeape, Hitmonchan, Machop
- Aces: Primeape, Poliwrath, Machoke, Hitmonchan
- Fodder: Mankey, Machop, Poliwag, Galarian Farfetchd (warp)

**Band 2: rounds 3-4**
- Aces: Poliwrath, Machamp, Hitmonlee, Hitmontop (johto), Heracross (johto), Sirfetchd (warp), Hitmonchan
- Fodder: Mankey, Machop, Poliwag, Hitmonlee, Hitmonchan, Hitmontop (johto), Galarian Farfetchd (warp)
- Off-type: Rhyhorn, Snubbull (johto), Sandshrew, Teddiursa (johto), Mareep (johto), Drowzee, Phanpy (johto)

**Band 3: rounds 5-6**
- Aces: Machamp, Poliwrath, Annihilape (warp), Heracross (johto), Hitmontop (johto), Combat Tauros (warp), Blaze Tauros (warp), Aqua Tauros (warp)
- Fodder: Mankey, Machop, Poliwag, Hitmonlee, Hitmonchan, Hitmontop (johto), Heracross (johto), Galarian Farfetchd (warp), Combat Tauros (warp)
- Off-type: Rhyhorn, Tauros, Snubbull (johto), Sandshrew, Teddiursa (johto), Mareep (johto), Drowzee, Scyther, Phanpy (johto)

**Band 4: rounds 7-8**
- Aces: Machamp, Heracross (johto), Annihilape (warp), Galarian Zapdos (warp)
- Fodder: Mankey, Machop, Poliwag, Hitmonlee, Hitmonchan, Hitmontop (johto), Heracross (johto), Galarian Farfetchd (warp), Combat Tauros (warp), Blaze Tauros (warp), Aqua Tauros (warp)
- Off-type: Rhyhorn, Tauros, Sandshrew, Teddiursa (johto), Mareep (johto), Drowzee, Scyther, Phanpy (johto)

### Jasmine (STEEL)

The game has no Steel type, so her "on-type" set is the modern Steel species: Magnemite line,
Onix/Steelix, Skarmory, Scyther/Scizor, Pineco/Forretress, and the Steel forms (Alolan
Diglett/Sandshrew, Galarian Meowth/Perrserker). Ampharos is her lighthouse Amphy, so it is an
off-type ace the way Persian is for Giovanni.

**Band 1: rounds 1-2**
- Aces: Magneton, Onix, Forretress (johto)
- Fodder: Magnemite, Onix, Pineco (johto), Alolan Diglett (warp), Alolan Sandshrew (warp), Galarian Meowth (warp)

**Band 2: rounds 3-4**
- Aces: Magneton, Steelix (johto), Skarmory (johto), Scizor (johto)
- Fodder: Magnemite, Onix, Pineco (johto), Alolan Diglett (warp), Alolan Sandshrew (warp), Galarian Meowth (warp), Alolan Geodude (warp)
- Off-type: Geodude, Mareep (johto), Corsola (johto), Mantine (johto), Stantler (johto), Squirtle, Ponyta, Galarian Ponyta (warp), Slowpoke, Galarian Slowpoke (warp), Togepi (Johto), Pikachu, Electabuzz, Eevee

**Band 3: rounds 5-6**
- Aces: Steelix (johto), Scizor (johto), Skarmory (johto), Forretress (johto), Ampharos (johto), Magnezone (warp), Perrserker (warp), Alolan Golem (warp)
- Fodder: Magnemite, Onix, Scyther, Pineco (johto), Skarmory (johto), Alolan Diglett (warp), Alolan Sandshrew (warp), Galarian Meowth (warp), Alolan Geodude (warp)
- Off-type: Geodude, Rhyhorn, Mareep (johto), Corsola (johto), Chinchou (johto), Mantine (johto), Stantler (johto), Squirtle, Eevee, Pikachu, Electabuzz, Togepi (Johto), Ponyta, Galarian Ponyta (warp), Slowpoke, Galarian Slowpoke (warp)

**Band 4: rounds 7-8**
- Aces: Steelix (johto), Scizor (johto), Skarmory (johto), Ampharos (johto), Magnezone (warp), Alolan Golem (warp), Sandy Shocks (warp)
- Fodder: Magnemite, Scyther, Pineco (johto), Skarmory (johto), Alolan Diglett (warp), Alolan Sandshrew (warp), Galarian Meowth (warp), Alolan Geodude (warp)
- Off-type: Geodude, Rhyhorn, Mareep (johto), Chinchou (johto), Sandy Shocks (warp), Mantine (johto), Stantler (johto), Squirtle, Eevee, Pikachu, Electabuzz, Togepi (Johto), Ponyta, Galarian Ponyta (warp), Slowpoke, Galarian Slowpoke (warp)

### Pryce (ICE)

**Band 1: rounds 1-2**
- Aces (round 1): Piloswine (johto), Sneasel (johto), Alolan Sandslash (warp)
- Aces: Dewgong, Piloswine (johto), Sneasel (johto), Alolan Sandslash (warp)
- Fodder: Seel, Shellder, Swinub (johto), Sneasel (johto), Alolan Vulpix (warp), Alolan Sandshrew (warp)

**Band 2: rounds 3-4**
- Aces: Cloyster, Jynx, Lapras, Piloswine (johto), Alolan Ninetales (warp), Alolan Sandslash (warp), Glaceon (warp), Dewgong
- Fodder: Seel, Shellder, Jynx, Swinub (johto), Sneasel (johto), Alolan Vulpix (warp), Alolan Sandshrew (warp)
- Off-type: Psyduck, Poliwag, Slowpoke, Tentacool, Krabby, Wooper (johto), Marill (johto), Galarian Slowpoke (warp), Teddiursa (johto), Phanpy (johto), Hitmontop (johto), Girafarig (johto)

**Band 3: rounds 5-6**
- Aces: Lapras, Cloyster, Jynx, Piloswine (johto), Mamoswine (warp), Weavile (warp), Glaceon (warp), Mr Rime (warp)
- Fodder: Seel, Shellder, Jynx, Lapras, Swinub (johto), Sneasel (johto), Alolan Vulpix (warp), Alolan Sandshrew (warp), Mr Rime (warp), Galarian Mr Mime (warp)
- Off-type: Psyduck, Poliwag, Slowpoke, Tentacool, Krabby, Wooper (johto), Marill (johto), Galarian Slowpoke (warp), Teddiursa (johto), Phanpy (johto), Hitmontop (johto), Girafarig (johto)

**Band 4: rounds 7-8**
- Aces: Lapras, Cloyster, Articuno, Mamoswine (warp), Jynx
- Fodder: Seel, Shellder, Jynx, Lapras, Swinub (johto), Sneasel (johto), Alolan Vulpix (warp), Alolan Sandshrew (warp), Mr Rime (warp), Galarian Mr Mime (warp)
- Off-type: Psyduck, Poliwag, Slowpoke, Tentacool, Krabby, Snorlax, Wooper (johto), Marill (johto), Quagsire (johto), Galarian Slowpoke (warp), Teddiursa (johto), Phanpy (johto), Hitmontop (johto), Girafarig (johto)

### Clair (DRAGON)

Only 2 Dragon lines exist without Time Warp (Dratini, Horsea/Kingdra), so like Morty her
fodder includes "dragon-like" non-Dragons (Gyarados, Charizard, Aerodactyl, Lapras), the way
Lance's pool does.

**Band 1: rounds 1-2**
- Aces: Dragonair, Seadra, Charmeleon
- Fodder: Dratini, Horsea, Charmander, Mareep (johto), Larvitar (johto)

**Band 2: rounds 3-4**
- Aces: Dragonair, Gyarados, Charizard, Aerodactyl, Kingdra (johto), Alolan Exeggutor (warp)
- Fodder: Dratini, Horsea, Magikarp, Charmander, Exeggcute, Aerodactyl, Larvitar (johto)
- Off-type: Mareep (johto), Poliwag, Growlithe, Rhyhorn, Nidoran M, Squirtle

**Band 3: rounds 5-6**
- Aces: Dragonite, Gyarados, Charizard, Kingdra (johto), Alolan Exeggutor (warp), Tyranitar (johto)
- Fodder: Dratini, Horsea, Magikarp, Charmander, Aerodactyl, Lapras, Alolan Exeggutor (warp), Larvitar (Johto)
- Off-type: Mareep (johto), Poliwag, Mantine (johto)

**Band 4: rounds 7-8**
- Aces: Dragonite, Gyarados, Charizard, Kingdra (johto), Alolan Exeggutor (warp), Tyranitar (johto)
- Fodder: Dratini, Horsea, Magikarp, Charmander, Aerodactyl, Lapras, Alolan Exeggutor (warp), Larvitar (johto)
- Off-type: Mareep (johto), Growlithe, Rhyhorn, Nidoran M, Politoed (johto), Squirtle, Mantine (johto)

## Mini-bosses

The Rival, Giovanni and the Karate Master, fought in place of a route's final trainer (or on the
Dojo stage). One team per round (1-9), on the same bands as the wild-area trainers: **band 4
covers rounds 7-9**, and round 9 is the Victory Road rival. Round 1 is never reached (mini-bosses
start at round 2). Team size is that round's largest route team (2/3/4/4/5/5/6/6/6), levels are
`MINIBOSS_R<n>_BASE` + `MINIBOSS_R<n>_STEP` per slot, and the moveset row is the gym leader's row
for the band. The round comes from the battle count, not from the trainer's set number, so the
same team scales wherever the mini-boss is met.

Seeded 2026-10-07 from the matching gym leader (Giovanni from Giovanni, the Karate Master from
Chuck) plus each mini-boss's old curated signature species; edit freely.

### RivalMiniBoss (Rival)

His ace is always his own starter, evolved to the ace's level, exactly as the Champion rival's is:
it is pinned in `party_specs.asm`, so this block has no `- Aces:` line. The fodder is drawn from
his teams in the original games, base forms only, and his starter's own line is never drawn twice.
Magikarp waits for band 2, when the fodder levels are high enough to field a Gyarados.

**Band 1: rounds 1-2**
- Fodder: Pidgey, Rattata, Spearow, Abra, Growlithe, Exeggcute, Rhyhorn, Gastly, Magnemite, Eevee, charmander, squirtle, bulbasaur, sneasel (johto), sandshrew, vulpix, shellder, slowpoke, machop, larvitar (johto), cubone, clefairy, Electabuzz, Pinsir, houndour (johto), swinub (johto), horsea, krabby, Nidoran M, Nidoran F, magmar, geodude

**Band 2: rounds 3-4**
- Fodder: Pidgey, Rattata, Spearow, Abra, Growlithe, Exeggcute, Rhyhorn, Gastly, Magnemite, Eevee, charmander, squirtle, bulbasaur, Sneasel (johto), Shellder, Vulpix, slowpoke, Miltank (johto), Aerodactyl, machop, Heracross (johto), Skarmory (Johto), larvitar (johto), cubone, clefairy, Electabuzz, Pinsir, houndour (johto), swinub (johto), horsea, krabby, Nidoran M, Nidoran F, magmar, geodude

**Band 3: rounds 5-6**
- Fodder: Pidgey, Abra, Growlithe, Exeggcute, Rhyhorn, Magikarp, Gastly, Magnemite, Eevee, charmander, squirtle, bulbasaur, Sneasel (johto), tauros, Shellder, Vulpix, slowpoke, Miltank (johto), Aerodactyl, machop, Heracross (johto), Skarmory (Johto), larvitar (johto), clefairy, Electabuzz, Pinsir, houndour (johto), swinub (johto), horsea, krabby, Nidoran M, Nidoran F, magmar, geodude

**Band 4: rounds 7-9**
- Fodder: Pidgey, Abra, Growlithe, Exeggcute, Rhyhorn, Magikarp, Gastly, Magnemite, Eevee, charmander, squirtle, bulbasaur, Sneasel (johto), tauros, Shellder, Vulpix, slowpoke, Miltank (johto), Aerodactyl, machop, Heracross (johto), Skarmory (Johto), larvitar (johto), clefairy, Electabuzz, Pinsir, houndour (johto), dratini, Nidoran M, Nidoran F, geodude

### GiovanniMiniBoss (Giovanni)

The Rocket boss on the road. Fodder and off-type are his gym's; the aces are his old mini-boss
signatures (Rhydon, Dugtrio, Nidoking, Nidoqueen, Sandslash, Marowak) plus Persian and Kangaskhan.

**Band 1: rounds 1-2**
- Aces: Onix, Sandslash, Dugtrio, Marowak
- Fodder: Nidoran M, Nidoran F, Diglett, Sandshrew, Geodude, Cubone, Rhyhorn, Phanpy (johto), Wooper (johto), Larvitar (johto), Swinub (johto), Paldean Wooper (warp), Toedscool (warp)

**Band 2: rounds 3-4**
- Aces: Nidoking, Nidoqueen, Rhydon, Dugtrio, Marowak, Sandslash, Persian, Kangaskhan
- Fodder: Nidoran M, Nidoran F, Rhyhorn, Onix, Diglett, Sandshrew, Geodude, Cubone, Phanpy (johto), Wooper (johto), Larvitar (johto), Swinub (johto), Gligar (johto), Paldean Wooper (warp), Toedscool (warp)
- Off-type: Meowth, Kangaskhan, Machop, Charmander, Growlithe, Snubbull (johto), Murkrow (johto), Houndour (johto)

**Band 3: rounds 5-6**
- Aces: Nidoking, Nidoqueen, Rhydon, Dugtrio, Marowak, Sandslash, Persian, Kangaskhan, Ursaluna (warp)
- Fodder: Nidoran M, Nidoran F, Rhyhorn, Onix, Diglett, Sandshrew, Geodude, Cubone, Phanpy (johto), Wooper (johto), Larvitar (johto), Swinub (johto), Gligar (johto), Paldean Wooper (warp), Toedscool (warp), Sandy Shocks (warp)
- Off-type: Meowth, Kangaskhan, Magikarp, Pinsir, Exeggcute, Hitmonchan, Hitmonlee, Koffing, Machop, Electabuzz, Tauros, Charmander, Growlithe, Snubbull (johto), Murkrow (johto), Houndour (johto)

**Band 4: rounds 7-9**
- Aces: Nidoking, Nidoqueen, Rhydon, Dugtrio, Marowak, Sandslash, Persian, Kangaskhan, Ursaluna (warp)
- Fodder: Nidoran M, Nidoran F, Rhyhorn, Onix, Diglett, Sandshrew, Geodude, Cubone, Phanpy (johto), Wooper (johto), Larvitar (johto), Swinub (johto), Gligar (johto), Paldean Wooper (warp), Toedscool (warp), Sandy Shocks (warp), Ursaluna (warp)
- Off-type: Meowth, Kangaskhan, Magikarp, Pinsir, Exeggcute, Hitmonchan, Hitmonlee, Koffing, Machop, Electabuzz, Tauros, Charmander, Growlithe, Snubbull (johto), Murkrow (johto), Houndour (johto)

### KarateMiniBoss (Karate Master)

The Fighting Dojo's master. Fodder and off-type are Chuck's; the aces are Chuck's plus the old
mini-boss signatures (Hitmonlee, Hitmonchan, Machamp, Primeape, Poliwrath), so the Dojo's reward
Pokemon still headline his team.

**Band 1: rounds 1-2**
- Aces: Primeape, Poliwrath, Machoke, Hitmonchan, Hitmonlee
- Fodder: Mankey, Machop, Poliwag, Hitmonlee, Hitmonchan, Hitmontop (johto), Galarian Farfetchd (warp)

**Band 2: rounds 3-4**
- Aces: Primeape, Poliwrath, Machamp, Hitmonlee, Hitmonchan, Hitmontop (johto), Heracross (johto)
- Fodder: Mankey, Machop, Poliwag, Hitmonlee, Hitmonchan, Hitmontop (johto), Galarian Farfetchd (warp)
- Off-type: Geodude, Onix, Rhyhorn, Magnemite

**Band 3: rounds 5-6**
- Aces: Machamp, Poliwrath, Primeape, Hitmonlee, Hitmonchan, Heracross (johto), Hitmontop (johto), Combat Tauros (warp), Sirfetchd (warp)
- Fodder: Mankey, Machop, Poliwag, Hitmonlee, Hitmonchan, Hitmontop (johto), Heracross (johto), Galarian Farfetchd (warp), Combat Tauros (warp)
- Off-type: Geodude, Onix, Rhyhorn, Magnemite, Kangaskhan, Tauros, Teddiursa (johto)

**Band 4: rounds 7-9**
- Aces: Machamp, Poliwrath, Primeape, Hitmonlee, Hitmonchan, Heracross (johto), Hitmontop (johto), Annihilape (warp), Galarian Zapdos (warp)
- Fodder: Mankey, Machop, Poliwag, Hitmonlee, Hitmonchan, Hitmontop (johto), Heracross (johto), Galarian Farfetchd (warp), Combat Tauros (warp)
- Off-type: Geodude, Onix, Rhyhorn, Magnemite, Kangaskhan, Tauros, Snorlax, Lapras, Teddiursa (johto)

## Wild-area trainers

The optional ambush battles in the Wild Area. One team per round (1-9), on the same bands as the
gym leaders except that **band 4 covers rounds 7-9**. Team size is that round's largest route team
(2/3/4/4/5/5/6/6/6), levels are `STAGE_EVENT_R<n>_BASE` + 1 per slot, and the moveset row is the
route row for the round (tiers 1-2 early, 3-4 mid, 5-6 late, 7-9 final).

**Rarity ramps by band** (2026-10-27 rebalance, MOVESET_DIFFICULTY_ANALYSIS_2026-10-27.md R5.3): band 1 is Poke and
Great Ball species only, Ultra Ball species join from band 2, Master Ball species only in band 4. Each Kanto
run is kept 9+ deep where the team is 5-6 mons.

**Aces are optional** here, per band: a band with an `- Aces:` line puts a rolled ace in the last
slot; a band without one is all fodder, as these trainers always were. A band that HAS aces needs
an untagged one, as for gym leaders: an ace pool with nothing eligible does not skip the ace, it
fields the list's first entry regardless of run, so a Johto-only ace list would leak into a
Kanto-only run.

### JessieJames (Jessie & James)

The paired villain. "Line" families expanded to every member; the single-species entries
(Lickitung, Shellder, Chansey, Scyther, Growlithe, Mr Mime, Pinsir, Porygon, Hitmonlee) are not
expanded, because several evolutions are Warp-group and arrive by evolving once that group
unlocks. Band 1 has no ace (a 2-3 mon ambush); bands 2-4 roll Arbok or Weezing, the team's
signature pair (seeded 2026-10-07, edit freely).

**Band 1: rounds 1-2**
- Fodder: Ekans, Koffing, Growlithe, Bellsprout, Pidgey, Grimer, Krabby, Zubat, Mankey, Meowth, Lickitung, Shellder, Clefairy, Magikarp, Porygon, Machop, Hoppip (johto), Yanma (johto), Sneasel (johto)

**Band 2: rounds 3-4**
- Aces: Arbok, Weezing
- Fodder: Ekans, Koffing, Growlithe, Bellsprout, Pidgey, Grimer, Krabby, Zubat, Mankey, Meowth, Lickitung, Shellder, Clefairy, Magikarp, Porygon, Machop, Hoppip (johto), Yanma (johto), Sneasel (johto), Rhyhorn, Hitmonlee

**Band 3: rounds 5-6**
- Aces: Arbok, Weezing
- Fodder: Ekans, Koffing, Growlithe, Grimer, Mankey, Meowth, Lickitung, Shellder, Clefairy, Magikarp, Porygon, Machop, Hoppip (johto), Yanma (johto), Sneasel (johto), Rhyhorn, Hitmonlee, Scyther, Pinsir, Mr Mime, Chansey, Stantler (johto)

**Band 4: rounds 7-9**
- Aces: Arbok, Weezing
- Fodder: Ekans, Koffing, Growlithe, Grimer, Mankey, Meowth, Lickitung, Shellder, Clefairy, Magikarp, Porygon, Machop, Hoppip (johto), Yanma (johto), Sneasel (johto), Rhyhorn, Hitmonlee, Scyther, Pinsir, Mr Mime, Chansey, Stantler (johto)

### Psychic (The Psychic)

Themed on the type, the same brief Sabrina's pool follows. Band 1 has no ace; bands 2-4 roll Alakazam or Hypno (seeded 2026-10-07, edit freely).

**Band 1: rounds 1-2**
- Fodder: Psyduck, Poliwag, Slowpoke, Drowzee, Venonat, Clefairy, Porygon, Natu (johto), Girafarig (johto), Misdreavus (johto), Galarian Slowpoke (warp)

**Band 2: rounds 3-4**
- Aces: Kadabra, Hypno
- Fodder: Psyduck, Poliwag, Slowpoke, Drowzee, Venonat, Clefairy, Porygon, Natu (johto), Girafarig (johto), Misdreavus (johto), Galarian Slowpoke (warp), Abra, Mr Mime, Jynx, Galarian Mr Mime (warp)

**Band 3: rounds 5-6**
- Aces: Alakazam, Hypno
- Fodder: Psyduck, Slowpoke, Drowzee, Venonat, Clefairy, Porygon, Natu (johto), Girafarig (johto), Misdreavus (johto), Galarian Slowpoke (warp), Abra, Mr Mime, Jynx, Galarian Mr Mime (warp)

**Band 4: rounds 7-9**
- Aces: Alakazam, Slowbro
- Fodder: Psyduck, Slowpoke, Drowzee, Venonat, Clefairy, Porygon, Natu (johto), Girafarig (johto), Misdreavus (johto), Galarian Slowpoke (warp), Abra, Mr Mime, Jynx, Galarian Mr Mime (warp), Exeggcute, Staryu

### Burglar (The Burglar)

Sneaky, venomous, urban-pest flavour rather than a type theme (Gen 1 has no Dark type to draw on). Band 1 has no ace; bands 2-4 roll Muk or Persian (seeded 2026-10-07, edit freely).

**Band 1: rounds 1-2**
- Fodder: Rattata, Ekans, Grimer, Koffing, Zubat, Meowth, Sandshrew, Mankey, Diglett, Murkrow (johto), Sneasel (johto)

**Band 2: rounds 3-4**
- Aces: Muk, Persian, Sneasel (johto)
- Fodder: Rattata, Ekans, Grimer, Koffing, Zubat, Meowth, Sandshrew, Gastly, Mankey, Diglett, Murkrow (johto), Sneasel (johto)

**Band 3: rounds 5-6**
- Aces: Muk, Persian, Sneasel (johto)
- Fodder: Rattata, Ekans, Grimer, Koffing, Zubat, Meowth, Sandshrew, Gastly, Mankey, Diglett, Murkrow (johto), Sneasel (johto)

**Band 4: rounds 7-9**
- Aces: Muk, Persian, Sneasel (johto)
- Fodder: Rattata, Ekans, Grimer, Koffing, Zubat, Meowth, Sandshrew, Gastly, Mankey, Diglett, Murkrow (johto), Sneasel (johto)

### NurseJoy (Nurse Joy)

"Healing and cute", seeded from the donor species in `reference/yellow_legacy/joy_jenny/options.asm`, taken as a pool rather than pasted as the donor's flat level-65 team. Sylveon is VAPOREON form 2 and the one deliberate non-base entry: it is Time Warp content, so it carries `(warp)`, which is the only thing that stops a Kanto-only run fielding one (a pinned form index is passed through ungated). Eevee cannot guarantee it, because Eevee picks its evolution at random. Consequence: a round-1 Time Warp run can field a level-5 Sylveon, accepted as the price of having it. Band 1 has no ace; bands 2-4 roll Chansey or Snorlax (seeded 2026-10-07, edit freely).

**Band 1: rounds 1-2**
- Fodder: Jigglypuff, Magnemite, Clefairy, Pikachu, Porygon, Squirtle, Ponyta, Marill (johto), Swinub (johto), Sunkern (johto), Togepi (johto), Chikorita (johto), Sylveon (warp)

**Band 2: rounds 3-4**
- Aces: Chansey, Clefable, Wigglytuff, Miltank (johto)
- Fodder: Jigglypuff, Magnemite, Clefairy, Pikachu, Porygon, Squirtle, Ponyta, Marill (johto), Swinub (johto), Sunkern (johto), Togepi (johto), Chikorita (johto), Sylveon (warp)

**Band 3: rounds 5-6**
- Aces: Chansey, Clefable, Wigglytuff
- Fodder: Jigglypuff, Magnemite, Clefairy, Pikachu, Porygon, Squirtle, Ponyta, Marill (johto), Swinub (johto), Sunkern (johto), Togepi (johto), Chikorita (johto), Sylveon (warp), Chansey, Kangaskhan, Miltank (johto)

**Band 4: rounds 7-9**
- Aces: Chansey, Snorlax
- Fodder: Jigglypuff, Magnemite, Clefairy, Pikachu, Porygon, Squirtle, Ponyta, Marill (johto), Swinub (johto), Sunkern (johto), Togepi (johto), Chikorita (johto), Sylveon (warp), Chansey, Kangaskhan, Miltank (johto), Snorlax, Staryu, Exeggcute

### OfficerJenny (Officer Jenny)

Police-dog and patrol flavour, same donor source as Nurse Joy. Every entry is at its BASE form (Growlithe not Arcanine, Pidgey not Pidgeot, and so on): the trainer evolution engine promotes each one at a high enough level, so listing the base fixes the round-1 case without weakening round 9. Hitmonchan has no evolution in either direction here, so it is its own base. The Kanto run is deliberately 9 deep: the retry cap is 8, so a tighter pool repeats a species outright. Band 1 has no ace; bands 2-4 roll Arcanine (seeded 2026-10-07, edit freely).

**Band 1: rounds 1-2**
- Fodder: Pidgey, Paras, Growlithe, Squirtle, Tangela, Machop, Ponyta, Hitmonchan, Doduo, Spinarak (johto), Hoppip (johto), Marill (johto), Snubbull (johto), Remoraid (johto), Chikorita (johto), Totodile (johto)

**Band 2: rounds 3-4**
- Aces: Arcanine
- Fodder: Pidgey, Paras, Growlithe, Squirtle, Tangela, Machop, Ponyta, Hitmonchan, Doduo, Spinarak (johto), Hoppip (johto), Marill (johto), Snubbull (johto), Remoraid (johto), Chikorita (johto), Totodile (johto), Gastly

**Band 3: rounds 5-6**
- Aces: Arcanine
- Fodder: Pidgey, Paras, Growlithe, Squirtle, Tangela, Machop, Ponyta, Hitmonchan, Doduo, Spinarak (johto), Hoppip (johto), Marill (johto), Snubbull (johto), Remoraid (johto), Chikorita (johto), Totodile (johto), Gastly

**Band 4: rounds 7-9**
- Aces: Arcanine
- Fodder: Pidgey, Paras, Growlithe, Squirtle, Tangela, Machop, Ponyta, Hitmonchan, Doduo, Spinarak (johto), Hoppip (johto), Marill (johto), Snubbull (johto), Remoraid (johto), Chikorita (johto), Totodile (johto), Gastly

## Wild-area residents

Rare residents who take another resident's place in a wild area. They fight as a route trainer
of the current round (the Money Match path: team size and levels from the route table; the Cup
Lass at the route's final-trainer step, like the PokeManiac), so only the species and the moves
come from here.

### CupLass (Cup Lass)

A Lass who fields first- and middle-stage Pokemon with movesets other trainers never show
(CUP_LASS_PLAN.md, 2026-12-13). She takes the Super Nerd's place in the Cave subroom and the
Facility, the Gambler's in the Forest rest house and the Channeler's in the Cemetery, only in rounds 3, 5 and 6 (rounds 4 and 7 have no wild area) and only on
Normal or harder. **Her pool is never evolved** (`NO_EVOLVE`
in `tools/gen_party_roster.py`): list the stage you want her to field. Every entry must be able to
evolve. **Her pools are not band pools:** `tools/gen_party_roster.py` writes them to
`data/trainers/cup_lass_pools.asm` (bank $39, where band pools live, has no room), so only Fodder
lists, untagged Kanto species only, bands 2-3. Band 2 is drawn in round 3, band 3 in rounds 5
and 6.

**Under-evolved only:** a mon of hers must be one another trainer would already have evolved at
its level (her draw is redrawn otherwise, in the game). Trainers evolve by level, and stone or
trade evolutions at 35 or their level if higher: an Omanyte at 25 does not count (40), a
Charmander at 20 does (16), Pikachu only from 35, Kadabra and Haunter only from 42 (never in
her rounds). An entry that can never count in its band at Hard's levels is a lint warning (Normal
lowers her levels).

**The lists** (2026-12-13): every Kanto species with a Pika Cup or Petit Cup set that can count as
under-evolved somewhere in the band at Hard, except Magikarp and Weedle, and in band 2 Abra and Squirtle (too strong in round 3).
Some count only at the top of a band's levels; she redraws when one does not.

**Her sets are not a table here.** `tools/gen_movesets.py` tags `TIER_CUP_LASS` onto every Pika Cup
and Petit Cup set of her pool species and onto every set other trainers can never draw (none of its
windows starts before that species' trainer evolution level), and emits the ones the TM gate cut
entirely, with their own grade and the level the gate opens them at (`lvl_max` 0 keeps every other
trainer off them). Retired and excluded catalog rows are not hers. Each keeps its own source label.

**She reaches up only when she must** (2026-12-15, `CupLassPickSet`): first a set the mon is old
enough for, then the grades of that round's gym leader and any below (NORMAL in round 3, NORMAL and
HARD in rounds 5 and 6), then the next grade up; when every set is above its level, the nearest one.
Ties are drawn evenly. In round 6 each mon has `CUP_LASS_ELITE_ODDS` (1 in 5) to look for an ELITE set
first, then HARD.

**Band 2: rounds 3-4**
- Fodder: Bellsprout, Bulbasaur, Charmander, Diglett, Drowzee, Ekans, Gastly, Geodude, Nidoran F, Nidoran M, Oddish, Paras, Pidgey, Poliwag, Rattata, Sandshrew, Spearow, Zubat

**Band 3: rounds 5-6**
- Fodder: Abra, Bellsprout, Bulbasaur, Charmander, Charmeleon, Clefairy, Cubone, Diglett, Dratini, Drowzee, Eevee, Ekans, Exeggcute, Gastly, Geodude, Goldeen, Growlithe, Horsea, Ivysaur, Jigglypuff, Kabuto, Koffing, Krabby, Machop, Magnemite, Mankey, Meowth, Nidoran F, Nidoran M, Nidorina, Nidorino, Oddish, Omanyte, Paras, Pidgeotto, Pidgey, Pikachu, Poliwag, Poliwhirl, Ponyta, Psyduck, Rattata, Sandshrew, Seel, Shellder, Slowpoke, Spearow, Squirtle, Staryu, Tentacool, Venonat, Voltorb, Vulpix, Wartortle, Zubat

## Champions

The final battle: the Champion rival, or Champion Lance (when he missed the Elite Four draw), or
Prof. Oak (Kanto Time Warp). One team each, so each has a single band. Six mons at
`CHAMPION_R1_BASE` + `CHAMPION_R1_STEP` per slot (`CHAMPION_BASE_LEVEL` / `CHAMPION_LEVEL_STEP`
in `constants/balance_constants.asm`), every slot a curated set (`MIX_E4_SETS`).

### Rival3 (Champion rival)

His ace is always his own starter, evolved, pinned in `party_specs.asm`, so this block has no
`- Aces:` line. Fodder entries are BASE forms, and that is load-bearing: NO_RIVAL_STARTER rejects
a draw equal to his starter, which is always a base species, so a base-form pool blocks the whole
line of whatever he picked (list Charmander, never Charmeleon; Seadra is entered as Horsea, and
the engine evolves it to Kingdra at these levels anyway). The accepted exceptions are the
eeveelutions and Scizor/Electivire: only an Eevee / Scyther / Electabuzz starter can double up
with those. Moved from `RivalThreePool` (party roster Phase 5, 2026-10-07), entry for entry.

**Band 1: the Champion**
- Fodder: Growlithe, Charmander, Nidoran M, Electivire (time warp), Slowpoke, Bulbasaur, Squirtle, Rhyhorn, Nidoran F, Scyther, Geodude, Doduo, Eevee, Abra, Kingdra (Johto), Magikarp, Exeggcute, Shellder, Tauros, Clefairy, Gastly, Dratini, Zapdos, Larvitar (johto), Houndour (johto), Skarmory (johto), Heracross (johto), Miltank (johto), Mamoswine (timewarp), Nidoran M, Nidoran F

### ChampionLance (Champion Lance)

Lance on the Champion's throne. Until now he fielded the Elite Four Lance's tier-4 records; he
now has his own team at Champion levels. Seeded from the Elite Four Lance's pool (fodder at base
forms) with his signature dragons as aces; edit freely.

**Band 1: the Champion**
- Aces: Dragonite, Gyarados, Aerodactyl, Charizard, Kingdra (johto), Tyranitar (johto)
- Fodder: Dragonite, Magikarp, Aerodactyl, Charmander, Horsea, Lapras, Exeggcute, Kangaskhan, Growlithe, Snorlax, Electabuzz, Totodile (johto), Mareep (johto), Alolan Exeggutor (warp), Tyranitar (johto), Steelix (johto)

### ProfOak (Prof. Oak)

The Time Warp Champion, the professor who handed out the Kanto starters. His ace is always one
of their final forms. The fodder carries his old authored team (Tauros, Exeggutor, Arcanine,
Gyarados) at base forms, so at Champion levels they arrive evolved. Around them are classic Kanto
partners, the Johto starters, and the regional forms of his own team: the three Paldean Tauros,
Alolan Exeggutor and Hisuian Arcanine, plus Rhyperior. He only appears with Time Warp on, so the
(warp) entries are always live. Mew is no longer in his pool (2026-10-23). His spec still sets
ALLOW_UBER, which does nothing without an uber to let through; put `Mew` back in Aces to restore it.

**Band 1: the Champion**
- Aces: Blastoise, Venusaur, Charizard
- Fodder: Tauros, Exeggcute, Growlithe, Magikarp, Bulbasaur, Charmander, Squirtle, Kangaskhan, Lapras, Chikorita (johto), Cyndaquil (johto), Totodile (johto), Eevee, Nidoking, Alolan Exeggutor (warp), Combat Tauros (warp), Aqua Tauros (warp), Blaze Tauros (warp), Hisuian Arcanine (warp), Rhyperior (warp)

## Gamblers

Gambler's Paradise (witch challenge 13) sends the next stage to the Game Corner, whose trainers
are Gamblers fielding themed teams with forced movesets, mostly one-hit KOs and trapping moves. Team sizes and levels are the route
trainer's (the roster path). Only the species and the moves come from here (party roster Phase 6,
2026-10-07; until then both were `data/trainers/gambler_movesets.asm`).

### Gambler (Gambler's Paradise)

**Arcanine was removed from the pool on 2026-10-27** (moveset revision): its Fire Spin comes only from a
move tutor, and tutor-dependent sets are excluded from the game. Rapidash, Ninetales, Moltres and
Flareon remain as the fire trappers.

**The pool** is one Fodder list, used in every round. Entries are **evolved by level** like any
fodder (Dragonair becomes Dragonite at 55, Onix becomes Steelix at 38), and the moves are looked
up on the species actually fielded. Duplicates are allowed, as they always were for gamblers.
No pinned forms: the roster rolls its own forms, and a set cannot name one.

**Band 1: every round**
- Fodder: Dugtrio, Rhydon, Marowak, Golem, Tauros, Nidoking, Dragonite, Dragonair, Rapidash, Arbok, Lickitung, Onix, Pinsir, Omastar, Kingler, Cloyster, Tentacruel, Moltres, Ninetales, Flareon, Tangela

#### Sets: TIER_GAMBLER | TIER_HARD

One row per set, four moves. `tools/gen_movesets.py` copies them into the curated corpus
(`data/trainers/movesets.asm`) with the tiers the heading names, and `MIX_GAMBLER` gives every
gambler slot one through `TIER_GAMBLER`. `TIER_HARD` also puts them in the shared pool: any
trainer whose moveset row draws hard sets (gym leaders and mini-bosses from gym 5 on, and the
gyms 7-8 gym trainers) can roll one for a species listed here, from the level an ordinary curated
set with those moves would start at. Gamblers ignore that level and use their sets at any level.
Drop `TIER_HARD` from the heading to make them gambler-only again. **Every species the pool can field needs a row**, its evolutions included:
`gen_party_roster.py --check` (part of `make audit`) fails otherwise, and also fails when
`movesets.asm` is out of step with this table. A species may have more than one row; one is
picked at random.

Design rules (carried over from the old table): one OHKO move at most, and a trap may pair with
it; slow OHKO users carry a paralysis move (Body Slam, Thunder Wave, Glare) so the AI can flip
Gen 1's slower-misses rule before firing; fast ones skip setup and carry a nuke; every setup move
is backed by a real attack. Level timing is ignored: a move is fair if the species learns it at
any level or by TM/tutor. Notes cite this repo's data (`e:NNNN` = a line of
`data/pokemon/evos_moves.asm`, TM = its base stats tmhm list, tut = the tutor block).

| Species | Moves | Notes |
|---|---|---|
| Dugtrio | Fissure, Earthquake, Rock Slide, Slash | spd120 fast: FISSURE TM, EQ TM, ROCK_SLIDE TM, SLASH e:2357 |
| Rhydon | Fissure, Body Slam, Earthquake, Rock Slide | spd40 slow: FISSURE TM, BODY_SLAM TM(para), EQ e:231, ROCK_SLIDE e:230 |
| Marowak | Fissure, Body Slam, Earthquake, Fire Blast | spd45 slow: all TM |
| Golem | Fissure, Body Slam, Earthquake, Metronome | spd45 slow: all TM; METRONOME = gambler chaos |
| Tauros | Horn Drill, Body Slam, Earthquake, Fire Blast | spd110 fast: all TM |
| Nidoking | Horn Drill, Earthquake, Thunderbolt, Body Slam | spd85: all TM |
| Dragonite | Horn Drill, Wrap, Thunder Wave, Blizzard | HORN_DRILL TM, WRAP lv1, T-WAVE lv1(para), BLIZZARD TM |
| Dragonair | Horn Drill, Wrap, Thunder Wave, Thunderbolt | HORN_DRILL TM, WRAP lv1, T-WAVE lv1(para), TBOLT TM |
| Rapidash | Horn Drill, Fire Spin, Fire Blast, Body Slam | spd105 fast: HORN_DRILL TM, FIRE_SPIN e:3032, FIRE_BLAST e:3034, BODY_SLAM TM |
| Arbok | Wrap, Fissure, Glare, Earthquake | WRAP lv1, FISSURE TM, GLARE e:1139(para), EQ TM |
| Lickitung | Wrap, Fissure, Body Slam, Thunderbolt | spd30 slow: WRAP lv1, FISSURE TM, BODY_SLAM e:463(para), TBOLT TM |
| Onix | Fissure, Bind, Body Slam, Earthquake | FISSURE TM, BIND e:921, BODY_SLAM TM(para), EQ TM |
| Pinsir | Guillotine, Bind, Slash, Seismic Toss | GUILLOTINE e:846, BIND e:847, SLASH e:845, SEISMIC_TOSS e:842 |
| Omastar | Clamp, Horn Drill, Hydro Pump, Spike Cannon | CLAMP e:2005, HORN_DRILL TM, HYDRO_PUMP e:2006, SPIKE_CANNON e:2002 |
| Kingler | Guillotine, Crabhammer, Body Slam, Bubblebeam | GUILLOTINE e:2639, CRABHAMMER e:2637, BODY_SLAM TM(para), BUBBLEBEAM e:2634 |
| Cloyster | Clamp, Blizzard, Ice Beam, Spike Cannon | CLAMP lv1, BLIZZARD TM, ICE_BEAM TM, SPIKE_CANNON e:2658 |
| Tentacruel | Wrap, Hydro Pump, Bubblebeam, Constrict | WRAP e:2920, HYDRO_PUMP e:2921, BUBBLEBEAM e:2915, CONSTRICT e:2916(spd drop) |
| Moltres | Fire Spin, Fire Blast, Sky Attack, Agility | FIRE_SPIN e:1594, FIRE_BLAST e:1592, SKY_ATTACK e:1593, AGILITY e:1590 |
| Ninetales | Fire Spin, Fire Blast, Flamethrower, Confuse Ray | FIRE_SPIN e:1718, FIRE_BLAST TM, FLAMETHROWER e:1716, CONFUSE_RAY e:1714 |
| Flareon | Fire Spin, Fire Blast, Body Slam, Quick Attack | FIRE_SPIN e:2095, FIRE_BLAST e:2096, BODY_SLAM TM, QUICK_ATTACK e:2089 |
| Tangela | Bind, Sleep Powder, Mega Drain, Stun Spore | BIND e:869, SLEEP_POWDER e:865, MEGA_DRAIN e:866, STUN_SPORE e:864 |
| Rhyperior | Horn Drill, Body Slam, Earthquake, Rock Slide | Rhydon evolves at L40 (trade rule). spd40 slow: HORN_DRILL e:4765/TM, BODY_SLAM TM(para), EQ e:4767/TM, ROCK_SLIDE e:4764/TM. Horn Drill, not Rhydon's Fissure, for variety |
| Lickilicky | Fissure, Body Slam, Thunderbolt, Ice Beam | Lickitung evolves at L32. spd50 slow: FISSURE TM, BODY_SLAM TM(para), TBOLT TM, ICE_BEAM TM. No trap: Wrap is not in its own learnset |
| Steelix | Fissure, Bind, Body Slam, Earthquake | Onix evolves at L38. Onix's set, all legal here: FISSURE TM, BIND e:4148, BODY_SLAM TM(para), EQ TM |
| Tangrowth | Bind, Sleep Powder, Mega Drain, Stun Spore | Tangela evolves at L44. Tangela's set, all legal here: BIND e:4747, SLEEP_POWDER e:4752, MEGA_DRAIN TM, STUN_SPORE e:4751 |

## Elite Four

Seven members, four of them per run (Will, Karen and Koga only with Johto on). One team per
member per tier, four tiers, all on one band: six mons at `E4_BASE_LEVEL` + tier + 2 per slot,
every slot a curated set (`MIX_E4_SETS`). Moved here from flat pools and pinned aces in party
roster Phase 7a (2026-10-07): until then one fight in three had no ace at all (the old variant
B); now every fight draws one from Aces. List an ace twice to double its odds.

### Lorelei (ICE)

The member's original team plus every species of the type, expanded with `tools/list_pool_candidates.py` (Trainer Revamp, TRAINER_REVAMP_FIXES_PLAN.md steps 4 and 7). Uber-tier species (Mew, Mewtwo, Celebi, Lugia, Ho-Oh) are left out: an Elite Four spec does not allow them.

Aces: the two signature aces the old records pinned (variant A and C), now one is drawn for every fight. Fodder: the old pool, entry for entry.

**Band 1: every tier**
- Aces: Lapras, Cloyster
- Fodder: Dewgong, Cloyster, Slowbro, Jynx, Lapras, Articuno, Exeggutor, Wigglytuff, Starmie, Omastar, Poliwrath, Swinub (johto), Piloswine (johto), Sneasel (johto), Slowking (johto), Mamoswine (warp), Mr Rime (warp), Weavile (warp), Galarian Mr Mime (warp), Alolan Ninetales (warp), Alolan Sandshrew (warp), Alolan Sandslash (warp), Glaceon (warp), Alolan Vulpix (warp)

### Bruno (FIGHTING)

The member's original team plus every species of the type, expanded with `tools/list_pool_candidates.py` (Trainer Revamp, TRAINER_REVAMP_FIXES_PLAN.md steps 4 and 7). Uber-tier species (Mew, Mewtwo, Celebi, Lugia, Ho-Oh) are left out: an Elite Four spec does not allow them.

Aces: the two signature aces the old records pinned (variant A and C), now one is drawn for every fight. Fodder: the old pool, entry for entry.

**Band 1: every tier**
- Aces: Machamp, Hitmontop (johto)
- Fodder: Hitmonchan, Hitmonlee, Machamp, Machoke, Machop, Mankey, Poliwrath, Primeape, Clefable, Muk, Slowbro, Rhydon, Golem, Onix, Kangaskhan, Blastoise, Exeggutor, Cloyster, Heracross (johto), Hitmontop (johto), Steelix (johto), Granbull (johto), Ursaring (johto), Annihilape (warp), Sirfetchd (warp), Galarian Farfetchd (warp), Combat Tauros (warp), Blaze Tauros (warp), Aqua Tauros (warp), Galarian Zapdos (warp), Alolan Golem (warp)

### Agatha (GHOST)

The member's original team plus every species of the type, expanded with `tools/list_pool_candidates.py` (Trainer Revamp, TRAINER_REVAMP_FIXES_PLAN.md steps 4 and 7). Uber-tier species (Mew, Mewtwo, Celebi, Lugia, Ho-Oh) are left out: an Elite Four spec does not allow them.

Aces: the two signature aces the old records pinned (variant A and C), now one is drawn for every fight. Fodder: the old pool, entry for entry.

**Band 1: every tier**
- Aces: Gengar, Alolan Marowak (warp)
- Fodder: Gastly, Haunter, Gengar, Arbok, Bulbasaur, Golbat, Grimer, Ivysaur, Koffing, Muk, Venusaur, Weezing, Zubat, Marowak, Ninetales, Jynx, Alakazam, Gyarados, Misdreavus (johto), Crobat (johto), Annihilape (warp), Mismagius (warp), Alolan Marowak (warp), Alolan Grimer (warp), Alolan Muk (warp), Galarian Slowbro (warp), Galarian Slowking (warp), Galarian Weezing (warp)

### Lance (DRAGON)

The member's original team plus every species of the type, expanded with `tools/list_pool_candidates.py` (Trainer Revamp, TRAINER_REVAMP_FIXES_PLAN.md steps 4 and 7). Uber-tier species (Mew, Mewtwo, Celebi, Lugia, Ho-Oh) are left out: an Elite Four spec does not allow them.

Aces: the two signature aces the old records pinned (variant A and C), now one is drawn for every fight. Fodder: the old pool, entry for entry.

**Band 1: every tier**
- Aces: Dragonite, Kingdra (johto), Tyranitar (johto)
- Fodder: Dragonite, Gyarados, Aerodactyl, Charizard, Horsea, Lapras, Exeggutor, Kangaskhan, Arcanine, Snorlax, Electabuzz, Kingdra (johto), Tyranitar (johto), Steelix (johto), Feraligatr (johto), Ampharos (johto), Alolan Exeggutor (warp), Electivire (warp)

### KogaE4 (POISON)

The Elite Four Koga's own pool, split from the gym KogaPool because the two roles now differ: Articuno is Elite Four only (and Beedrill gym only).

Aces: the two signature aces the old records pinned (variant A and C), now one is drawn for every fight. Fodder: the old pool, entry for entry.

**Band 1: every tier**
- Aces: Crobat (johto), Galarian Weezing (warp)
- Fodder: Ekans, Arbok, Nidoran M, Nidorino, Nidoking, Nidoran F, Nidorina, Nidoqueen, Zubat, Golbat, Grimer, Muk, Weezing, Koffing, Venonat, Venomoth, Gastly, Haunter, Gengar, Bulbasaur, Ivysaur, Venusaur, Oddish, Gloom, Vileplume, Bellsprout, Weepinbell, Victreebel, Weedle, Kakuna, Tentacool, Tentacruel, Parasect, Tangela, Hypno, Electrode, Magmar, Lapras, Scyther, Rhydon, Ninetales, Chansey, Ditto, Pidgey, Pidgeotto, Pidgeot, Vaporeon, Articuno, Crobat (johto), Qwilfish (johto), Ariados (johto), Spinarak (johto), Forretress (johto), Stantler (johto), Lanturn (johto), Scizor (johto), Girafarig (johto), Meganium (johto), Shuckle (johto), Alolan Grimer (warp), Alolan Muk (warp), Galarian Slowbro (warp), Galarian Slowking (warp), Galarian Weezing (warp), Paldean Wooper (warp)

### Will (PSYCHIC)

Will - Elite Four, Psychic. Named additions (CLEFABLE/ ELECTABUZZ/MANTINE/FLAREON/CHANSEY/HYPNO) plus every PSYCHIC_TYPE species and form (tools/list_pool_candidates.py PSYCHIC_TYPE). ESPEON is this tree's JOLTEON form 1 (there is no ESPEON species - see [[project_forms_are_not_species]]), sitting in the Warp run with every other pinned form so it stays gated on a Kanto-only run. NATU is added alongside the brief's own XATU as its pre-evolution.

Aces: the two signature aces the old records pinned (variant A and C), now one is drawn for every fight. Fodder: the old pool, entry for entry.

**Band 1: every tier**
- Aces: Xatu (johto), Espeon (johto)
- Fodder: Exeggutor, Slowbro, Jynx, Alakazam, Clefable, Electabuzz, Flareon, Chansey, Hypno, Abra, Kadabra, Drowzee, Mr Mime, Slowpoke, Starmie, Natu (johto), Xatu (johto), Slowking (johto), Girafarig (johto), Mantine (johto), Espeon (warp), Mr Rime (warp), Galarian Articuno (warp), Scream Tail (warp), Galarian Mr Mime (warp), Galarian Ponyta (warp), Alolan Raichu (warp), Galarian Rapidash (warp), Galarian Slowbro (warp), Galarian Slowking (warp), Galarian Slowpoke (warp)

### Karen (DARK)

Karen - Elite Four, Dark. UMBREON is JOLTEON form 2 in this tree, pinned for the same reason WillPool pins Espeon.  Dark did not exist as a type until Generation 2, so no Gen 1 species in this dex was ever Dark-typed, and this tree has no DARK type to sweep with tools/list_pool_candidates.py - the Warp pins below are the real-world Dark-types named by hand (Alolan Persian/Meowth/Rattata/Raticate/ Muk/Grimer, Galarian Moltres).  An empty Kanto run is a real fault, not just thin content: with Johto locked every run of the pool would be ineligible, PartyGenRollFromPool takes its .giveUp branch, and that branch falls back to the pool's FIRST entry UNFILTERED - yielding a team of six identical Murkrow rather than a crash, which is exactly the kind of fault that survives a clean build. The Kanto run below (her own Gen 2 roster's Kanto half plus other Kanto-side additions) keeps that from ever happening, even though Karen is only expected to be drawn with Johto enabled.

Aces: the two signature aces the old records pinned (variant A and C), now one is drawn for every fight. Fodder: the old pool, entry for entry.

**Band 1: every tier**
- Aces: Houndoom (johto), Umbreon (johto), Honchkrow (warp)
- Fodder: Gengar, Vileplume, Arbok, Persian, Golbat, Magmar, Slowbro, Electrode, Rapidash, Flareon, Murkrow (johto), Houndour (johto), Houndoom (johto), Sneasel (johto), Tyranitar (johto), Larvitar (johto), Pupitar (johto), Misdreavus (johto), Ursaring (johto), Umbreon (warp), Alolan Persian (warp), Alolan Meowth (warp), Alolan Rattata (warp), Alolan Raticate (warp), Alolan Muk (warp), Alolan Grimer (warp), Galarian Moltres (warp), Hisuian Qwilfish (warp)

## Legendary bosses

Witch challenge 11 (Legendary Boss) swaps a gym leader's ace for a legendary rolled from
`LegendaryBossTable` (`custom_functions/endless.asm`): Erika, Sabrina, Blaine,
Giovanni, Falkner, Morty and Pryce. The species come from that table, not from here, so this
block has no bands or lists. Challenge 11 keeps the normal slot's moveset source and
difficulty rules, and its trade gives the original generated moves with full PP.
Its pool excludes owned species and species disabled for the run. Either gym may
qualify; accepting closes any nonlegendary door. Receiving the legendary uses the
run's single pre-Endless legendary trade allowance. Endless permits further trades.

### LegendaryBoss (Challenge 11 ace)

#### Sets: TIER_LEGENDARY_BOSS

The heading retains the historical generated origin label. The Endless Uber ace
draws one of these rows first. Challenge 11 does not force these rows.
A species with no row here (Mew and Mewtwo today)
takes the shared corpus's `TIER_ELITE | TIER_HARD` sets instead, and only then its mix's fallback.
A row is used at every level. After editing a row, run `py tools/gen_movesets.py` from Windows
(never hand-edit `movesets.asm`; the next regen overwrites it).

| Species | Moves | Notes |
|---|---|---|
| Lugia | Psychic, Blizzard, Recover, Thunder Wave | |
| Ho-Oh | Fire Blast, Hyper Beam, Recover, Earthquake | |
| Celebi | Psychic, Mega Drain, Recover, Leech Seed | |
