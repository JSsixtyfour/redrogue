# Battle Changes in Red Rogue

Every way battles differ from Pokémon Red and Blue, with exact numbers. Anything not listed here
should play like the original games ("vanilla" below).

Many of the fixes come from [other ROM hacks](#where-these-changes-come-from). If you know Shin
Pokémon Red, check [what Red Rogue did not take from it](#not-taken-from-shin-pokémon-red).

| Tag | Meaning |
|---|---|
| **FIX** | An original-game bug now does what it was clearly meant to do |
| **RULE** | A deliberate rule change |
| **RUN** | Only happens if you earn or choose it during a run |

**Contents:** [What to know first](#what-to-know-first) · [Damage](#damage-and-type-chart) ·
[Crits](#critical-hits) · [Accuracy](#accuracy-and-evasion) · [Stats](#stats-stages-and-badges) ·
[Status](#status) · [Substitute](#substitute) · [Moves](#move-by-move) · [Turn order](#turn-order-and-switching) ·
[Enemies](#enemy-pokémon-and-ai) · [EXP](#exp-and-levelling) · [Items and escape](#items-catching-and-escape) ·
[Run effects](#run-effects) · [Still vanilla](#still-vanilla-do-not-get-caught) · [Known issues](#known-issues) ·
[Sources](#where-these-changes-come-from) · [Change log](#change-log)

---

## What to know first

1. **Ghost hits Psychic for 2x.** Vanilla had it doing nothing.
2. **100% accurate moves never miss.** The 1/256 miss is gone.
3. **Focus Energy works:** 4x crit rate, where vanilla cut it to a quarter.
4. **Badges give no stat boosts.**
5. **Sleep Clause is enforced on both sides.**
6. **Enemies spend PP and have real DVs.** On higher AI tiers they also have stat experience.
7. **Enemy stat-lowering moves lost their hidden 25% miss chance.** Their Growl and Screech land more often.
8. **Substitute blocks sleep, Thunder Wave, Leech Seed and secondary confusion.**
9. **Trainers never use items.** They switch, and a switch goes before every move.
10. **Only key items and the POKé FLUTE in battle,** and no running from trainers or from wild-area battles.

All 151 original Pokémon keep their vanilla base stats, types and EXP growth rates, but many learnsets
and starting moves are different. You can see them on a Pokémon's status screen or Pokédex entry.

**Pokémon that evolve by stone keep learning moves.** In vanilla, Clefable, Wigglytuff, Ninetales, Arcanine,
Raichu and Starmie learn nothing by level after evolving, and seven others learn only one to three moves.
Here all of them have a full list. Moves they share with their pre-evolution generally come at the same level,
except in the Eevee family, Kleavor and some regional forms.

**Mareep** uses yellow shading on its front and back battle sprites.
**Voltorb and Electrode** use red shading on their front and back battle sprites.

In the AI Lair, your opponent stays visible on the stool as the battle begins.

---

## Damage and type chart

| Change | Vanilla | Red Rogue | Tag |
|---|---|---|---|
| Ghost attacking Psychic | 0x | **2x** | FIX |
| All other matchups | | Unchanged (Bug and Poison still hit each other for 2x, and so on) | |
| Dual types | One multiply per matching type, so a 2x and 0.5x pair could lose 1 damage | Both types combined, applied once | FIX |
| "Super effective" text and sound | Could report only the last matching type | Reports the true combined result | FIX |
| Multi-hit moves | Effectiveness text on every hit | Once, on the first hit | FIX |
| Reflect / Light Screen on a huge stat | Wrapped around and made the defender *weaker* | Doubled stat capped at 999 | FIX |
| Very low Defense or Special after scaling | Could divide by zero and freeze the game | Treated as at least 1 | FIX |
| Psywave (enemy) | Could deal 0 | Always at least 1, same range as yours | FIX |

Fixed-damage moves still ignore type immunity: see [Still vanilla](#still-vanilla-do-not-get-caught).

In the FIGHT menu, the multiplier beside TYPE combines both defending types. Fixed-damage moves
and Counter show a dash. One-hit KO moves show x0 against an immune target and a dash otherwise.
Multi-hit moves that normally strike 2 to 5 times show 4 to 5 hits after you earn Multistrike.

## Critical hits

| Change | Vanilla | Red Rogue | Tag |
|---|---|---|---|
| Focus Energy | 1/4 of normal crit rate | **4x** normal crit rate, capped at 255/256 | FIX |
| Crit while Transformed | Used the user's own original stats | Uses the copied stats | FIX |
| Crit above level 127 | Doubled level wrapped around, so crits did *less* damage | Full crit damage (Endless mode) | FIX |
| Base Speed of a regional or alternate form | | The form's own base Speed sets its crit rate | RULE |

Crit rate still comes from base Speed, the high-crit move list is unchanged, and crits still ignore all
stat stages, screens, burn and paralysis drops, good and bad.

## Accuracy and evasion

| Change | Vanilla | Red Rogue | Tag |
|---|---|---|---|
| Hit roll | Must be *below* the threshold | *At or below*, so every move gains 1/256 (0.39 points) | FIX |
| Enemy stat-lowering status moves | Extra 25% miss chance against you | Removed | RULE |
| Rage, Thrash, Petal Dance | Lost accuracy on every repeated turn under an accuracy drop | Reset to 100% each turn | FIX |

| Listed | Vanilla | Red Rogue |
|---:|---:|---:|
| 100% | 99.61% | **100%** |
| 95% | 94.53% | 94.92% |
| 90% | 89.45% | 89.84% |
| 85% | 84.38% | 84.77% |
| 80% | 79.69% | 80.08% |
| 75% | 74.61% | 75.00% |
| 70% | 69.53% | 69.92% |
| 55% | 54.69% | 55.08% |
| 30% | 29.69% | 30.08% |

Neutral accuracy and evasion. Base accuracy values are the same as vanilla for every move.

Direct sleep, poison, paralysis, confusion and stat-lowering moves, plus Mimic and Disable, say the attack missed when they miss. The “used” line stays up for at least half a second before a miss or failure message. A stat drop blocked by Mist still says “But, it failed!”

An attack that lands but is resisted down to 0 damage says “didn't leave a scratch!” instead of claiming it
missed. As in vanilla, this happens when a hit worth 2 or 3 damage is cut to a quarter (0.25x), and it does nothing.

## Stats, stages and badges

| Change | Vanilla | Red Rogue | Tag |
|---|---|---|---|
| Badge stat boosts | x1.125 from four badges | **None.** The same x1.125 is earned through [run effects](#run-effects) | RULE |
| Boost stacking | Any stat change re-boosted all four stats, again and again | Only the stat that changed is recalculated | FIX |
| Stat-raising move while burned or paralyzed | Re-applied the penalty to the **opponent** | Re-applies your own, on that stat only | FIX |
| Stat-lowering move on a burned or paralyzed target | Halved Attack / quartered Speed again every time | Penalty re-applied only to the stat that was lowered | FIX |
| Haze and earned boosts | Wiped until you switched | Put back after Haze | FIX |
| Screech at 1 Defense | Could lower the hidden Defense stage even when nothing happened | Leaves the stage unchanged | FIX |
| Vitamins (HP Up, Protein, Iron, Carbos, Calcium) | No effect past 25,600 stat experience, about +40 to the stat at level 100 | Work up to the 65,535 maximum, +2,560 per dose. 25 doses of one vitamin from zero give the full +63 at level 100 | RULE |

Example: Leer on a burned target no longer halves its Attack again, and Agility on a paralyzed user
no longer cuts the opponent's Speed.

## Status

**Sleep Clause (RULE).** A side cannot put a second opposing Pokémon to sleep while one *it already put
to sleep* is still asleep.
- It is checked after the hit roll, and the move fails.
- It applies to both sides, in every battle, wild ones included.
- Your own Rest never counts and is never blocked.
- It ends when that Pokémon wakes, is cured or faints. Sleep from an earlier battle does not count.
- The move menu warns you the first time in a battle. You can pick the move again anyway.

| Change | Vanilla | Red Rogue | Tag |
|---|---|---|---|
| Sleep move on a recharging target | Never missed and overwrote other statuses | Normal accuracy and status checks | FIX |
| Frozen Pokémon | Skipped move selection | Picks a move, so if a Fire move thaws it first, it acts that turn | FIX |
| Your Fire move thawing a frozen wild Pokémon | Could change unrelated memory | Only thaws the wild Pokémon | FIX |
| Freezing a Pokémon that is charging a move, recharging, or using Thrash, Petal Dance or Rage | It stayed locked in, so you got no battle menu while yours was frozen | The move ends, on both sides. You can switch or use an item, and if it thaws you pick a new move | FIX |
| Freezing a Pokémon during Fly/Dig (only possible through No Guard) | Could not happen | It reappears and the move ends | FIX |
| Full paralysis or confusion during Fly/Dig | Left the Pokémon invulnerable | Invulnerability ends | FIX |
| Rest | Kept burn/paralysis stat drops and the Toxic counter | Clears both | FIX |
| A trainer's burned or paralyzed Pokémon sent back in | Full Attack or Speed again | Keeps its drop (half Attack, quarter Speed), as yours does | FIX |
| Haze | Cured the target only | Cures **both** sides and resets both Toxic counters | FIX |
| Haze on a Pokémon locked into Bide, Thrash, Rage or a recharge | Could leave it unable to act | It keeps going | FIX |
| Disable | 0 to 7 blocked turns on a slower target | 1 to 8, always at least one | FIX |
| Disable against enemies | Could pick a move with no PP | Only moves with PP | FIX |
| Struggle with Disable and PP Ups | Could leave you with no legal move | Struggles | FIX |

A Pokémon that Haze wakes or thaws still loses that turn, as in vanilla.

## Substitute

| Change | Vanilla | Red Rogue | Tag |
|---|---|---|---|
| Sleep moves | Went through | **Blocked** | FIX |
| Thunder Wave and other paralysis moves | Went through | **Blocked** | FIX |
| Leech Seed | Went through | **Blocked** | RULE |
| Secondary confusion (Psybeam, Confusion) | Went through | **Blocked** | FIX |
| Absorb, Mega Drain, Leech Life on a Substitute | Damaged it and healed | Damage it, **no healing** | RULE |
| Dream Eater on a Substitute | Worked | Misses | FIX |
| Damage exactly equal to its HP | Left it up with 0 HP | Breaks it | FIX |
| Making one when it costs all your HP | Left you at 0 HP | Fails | FIX |
| Multi-hit move breaks it | Remaining hits stopped | Remaining hits land on the Pokémon | FIX |
| Explosion / Selfdestruct breaks it | User survived | User faints | FIX |
| Recoil move breaks it | No recoil | Recoil applies | FIX |
| Confusion self-hit, Jump Kick crash | Hit the *opponent's* Substitute | Hit the user's own HP | FIX |

Hyper Beam still skips its recharge when it breaks a Substitute.

## Move by move

| Move | Vanilla | Red Rogue | Tag |
|---|---|---|---|
| **Bide** | Added "last damage dealt" once per turn, whoever it was dealt to, so one hit could count twice | Adds each hit it takes, as it lands. Multi-hit moves count every hit | FIX |
| **Counter** | Could reflect an earlier round's damage onto a Pokémon that just switched in, or reflect damage the target did to itself | Only damage from this round's attack. Confusion self-hits, crashes and switch-ins are safe | FIX |
| **Struggle** | Normal type, could not hit Ghosts | Typeless: hits everything for neutral damage, no STAB for Normal types. Counter can reflect it | RULE |
| **Wrap, Bind, Clamp, Fire Spin** | Trapped a target even if it was immune | Do not trap a target their type cannot affect | FIX |
| A trainer switches out of *your* trapping move | It carried on against the next Pokémon, and its PP could wrap from 0 to 63 | It ends, and you lose that turn | FIX |
| Same moves vs a recharging target | Cleared its recharge even on a miss | Only when they hit | FIX |
| **Recover, Softboiled, Rest** | Failed when missing exactly 255 or 511 HP | Work | FIX |
| **Transform** | Two Transform users could loop forever | Fails if either Pokémon is already transformed. Clears the user's Disable. Super Transform too | RULE |
| Transform against Fly or Dig | Worked on a target in the air or underground | Fails, like other moves. Super Transform too | FIX |
| Reordering moves with SELECT while transformed | Reordered your real moves too, and could leave a Pokémon with no usable move | Only reorders the copied moves | FIX |
| Levelling up while transformed | Replaced the copied moves and stats with your own | Keeps them. You gain the level and the HP | FIX |
| Transform, special forms | | The user keeps its own variant flags | RULE |
| **Metronome** | Any move | Cannot pick Whirlwind, Teleport or Super Transform | RULE |
| Metronome / Mirror Move while transformed | Could corrupt stored PP | Fixed | FIX |
| A wild Pokémon's Metronome or Mirror Move | Could change unrelated memory, or crash the game | Only its own PP is refunded | FIX |
| **Roar** | | Replaced by the gift-only **Super Transform**: Transform that also copies max HP, current HP and full PP | RUN |
| **Whirlwind, Teleport** | | Unobtainable, no effect | RULE |
| **Pay Day** | Wrong above level 127 | Fixed | FIX |

No other move had its power, type, accuracy or base PP changed.

### Trapping moves and Counter

A trapping move rolls its damage once and deals the same amount on every continuation turn, so the game
has to remember that number between rounds. Every other move's damage is forgotten when the round ends.
The number is also dropped when you switch, so Counter cannot hit your replacement with it.

## Turn order and switching

| Change | Vanilla | Red Rogue | Tag |
|---|---|---|---|
| Trainer switching | Happened at that Pokémon's place in the speed order | **Before every move** (Gen 2 style) | RULE |
| Trainer switching while locked in | Possible | Not while recharging, or during Rage, Bide, Thrash, Petal Dance, Fly, Dig, a charging move or its own trapping move | FIX |
| When the enemy decides | After you picked | **Before your menu opens.** It cannot react to your switch or item | RULE |
| Next enemy Pokémon | First healthy one in party order | Chosen for the matchup | RULE |
| Witch recoil and Life Orb | | Applied before the enemy faint check, so a knockout still costs you, as vanilla recoil does | RUN |
| Turns you are locked into an attack | | Count as attacks for run effects: every turn of Thrash, Petal Dance, Wrap, Bind, Clamp and Fire Spin, and the turn Bide lets go. See [Run effects](#run-effects) | RUN |

Quick Attack first, Counter last, then Speed, with a 50/50 tie: unchanged. The one exception to the
enemy deciding first is a single postgame boss, which does read your choice.

## Enemy Pokémon and AI

**Mini-boss walk-up music.** Red uses the standard boy trainer theme, and Green uses the
standard girl trainer theme.

**Mini-boss battle music.** The Rival, Koichi, Red and Green play the Frontier Brain battle theme from
Pokémon Diamond, Pearl and Platinum. That includes the Rival on Victory Road. Giovanni keeps his Team
Rocket theme. A Mewtwo or Ho-Oh on the team still plays its own theme instead.

**EVERYTHING cheat.** Choose EVERYTHING under CHEAT in the in-game options to enable
Johto and Time Warp and unlock Endless after a normal Hall of Fame clear. From the next
Champion draw, you can face your rival, Oak or Lance even before your first win against
Oak or Lance. Lance can only be Champion if he missed the Elite Four. Changing the cheat
leaves your earned wins intact.

**Trainer teams.** Randomly generated trainer teams get one Pokémon per evolution family.
Dratini and Dragonair share a family, as do Jolteon and Vaporeon. A trainer's reserved ace
also counts when the game picks the rest of the team.

**PP.** Enemies spend PP, trainers' Pokémon keep it after switching, and they Struggle when they run
out. Vanilla enemies had infinite PP, so endless Wrap is no longer possible.

**Items.** Trainers use none.

**Wild Pokémon** pick their moves at random, as in vanilla. **A wild area's boss** thinks like a trainer later
in the run, by the same tiers as trainers (below), but never switches out. It still has a wild Pokémon's DVs and
no stat experience. A boss always has an attack: if its last four level-up moves are all status moves, the last
attack it learned replaces the oldest of them. If it joins you, it has the moves you fought.

| Difficulty | R2 | R3 | R5 | R6 | R8 |
|---|---|---|---|---|---|
| Very Easy | random | random | random | random | random |
| Easy | random | random | 0 | 0 | 0 |
| Normal | random | random | 0 | 0 | 1 |
| Hard | random | 0 | 1 | 1 | 2 |
| Very Hard | random | 0 | 1 | 2 | 3 |

From round 5 a wild area's boss also starts the battle with raised stats, and says it is "radiating power".
"Best" means its Attack or its Special, whichever is higher, one stage up (x1.5); Speed is one stage up too
where shown. Its level is unchanged.

| Difficulty | R2 | R3 | R5 | R6 | R8 |
|---|---|---|---|---|---|
| Very Easy, Easy | - | - | - | - | - |
| Normal | - | - | best | best | best |
| Hard, Very Hard | - | - | best + Speed | best + Speed | best |

**Trainer moves.** A trainer's Pokémon either uses a hand-picked set or rolls its moves. Hand-picked sets come from
Pokémon Stadium rentals, Smogon guides, sets posted by named players, and Red Rogue's own. A move learned only from a TM
waits for a level that depends on how strong the move is: 15, 22, 30 or 36 for the four strongest groups (Body Slam,
Earthquake, Thunderbolt and Psychic are in the strongest). Hand-picked sets get status moves at half that level. Rolled
moves wait 3, 6 or 10 levels longer on Normal, Easy and Very Easy. A Stadium, Smogon or player set whose levels all sit
below that point appears from that level instead, over the same spread of levels. A Pokémon due a hand-picked set
rolls its moves if it has none for its level and that trainer's strength. The Gamblers in Gambler's Paradise are the
exception: they use their own sets, one-hit KO moves included, at any level. Other trainers can use those sets too, but
only from the level their moves are allowed.

Hisuian Growlithe's first hand-picked trainer set starts at level 12, when it learns Bite.

Route trainers can roll Selfdestruct and Explosion as soon as their Pokémon learn them by level.
Before the last trainer on a route, TM-only rolls start in round 5 on Hard and Very Hard.
Easier settings give those trainers no TM-only rolls. Selfdestruct needs level 30 and Explosion
needs level 36 for those TM rolls. If a trainer rolls Dream Eater
without a move that puts the target to sleep, the game looks for another attack for that slot.
The same search replaces Sharpen, Meditate or Swords Dance when none of the Pokémon's moves
use its Attack stat. If no other attack is available, it keeps the boost.

From level 30, rolled moves stop including the weakest moves: Tackle, Scratch, Pound, Poison Sting, Bubble,
Constrict, Doubleslap, Pay Day, Cut, Vicegrip, Razor Wind and Psywave, and the status moves Tail Whip, Growl, Leer,
Sand Attack, String Shot, Harden, Withdraw, Defense Curl, Smokescreen, Kinesis, Flash, Supersonic, Disable, Mist and
Bide. A Pokémon with few other moves can still get one. This starts 3, 6 or 10
levels later on Normal, Easy and Very Easy. Hand-picked sets, and Pokémon that keep their four most recent level-up moves, are unchanged.

**AI tier** depends on difficulty and on the round (R). A round is usually **8 battles: a route
(4 trainers), then a gym (3 trainers and the leader).** Rounds 4 and 7 skip the route: those gyms follow
straight on from the one before.

Route and gym trainers:

| Difficulty | R1 | R2 | R3 | R4 | R5 | R6 | R7 | R8 | Victory Road, Elite Four | Highest |
|---|---|---|---|---|---|---|---|---|---|---|
| Very Easy | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Easy | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 1 | 1 | 1 |
| Normal | 0 | 0 | 0 | 1 | 1 | 1 | 2 | 2 | 2 | 2 |
| Hard | 0 | 0 | 1 | 1 | 2 | 2 | 2 | 3 | 3 | 3 |
| Very Hard | 1 | 1 | 1 | 2 | 2 | 2 | 3 | 3 | 3 | 3 |

Mini-bosses, the last trainer of a route and the last trainer before a gym leader are one tier higher,
up to the "Highest" column.

Gym leaders (their own round's tier, plus one, up to the "Highest" column):

| Difficulty | R1 | R2 | R3 | R4 | R5 | R6 | R7 | R8 |
|---|---|---|---|---|---|---|---|---|
| Very Easy | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Easy | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 |
| Normal | 1 | 1 | 1 | 2 | 2 | 2 | 2 | 2 |
| Hard | 1 | 1 | 2 | 2 | 3 | 3 | 3 | 3 |
| Very Hard | 2 | 2 | 2 | 3 | 3 | 3 | 3 | 3 |

Difficulty also changes enemy levels: -30%, -20%, -10%, 0%, +10% in the order above, but never by more than
6, 4, 2, 0 and 4 levels. The percentage decides below level 20 (level 40 on Very Hard) and the limit decides
from there on, so each difficulty stays about the same distance from Hard for the whole run. A level 50 enemy
is level 44, 46, 48, 50 or 54.

Trainers pay extra prize money on every setting: +77%, +53%, +31%, +13% and +4% in the same order. Over a
whole run that adds up to about 30%, 20% and 10% more money than Hard on Very Easy, Easy and Normal, and the
same as Hard on Very Hard (its higher-level enemies already pay more).

The game adds the Amulet Coin bonus (10%, 15% or 20%) to the difficulty bonus before rounding.
It multiplies the last Pokémon's level by that combined percentage, rounds down to whole levels
and adds those levels to the payout calculation. In Endless, the bonus counts in full even when
the total exceeds 255. For Red as a mini-boss, the game uses the usual mini-boss level for that
round in place of Pikachu's higher level.

| Tier | Plays like | DVs | Stat experience, every stat |
|---|---|---|---|
| 0 Novice | Avoids useless moves and immunities | Fixed: Attack 9, Defense, Speed and Special 8, HP 8, as vanilla trainers | 0 |
| 1 Competent | Knows matchups. A setup or status move is as likely as an ordinary attack | Random, each 10 to 15. HP 8 to 15 | Level x 64 |
| 2 Skilled | Estimates damage, plans knockouts, switches out when it expects to be knocked out or cannot fight back | Random, each 12 to 15. HP 8 to 15 | Level x 128 |
| 3 Expert | Also leaves bad type matchups, weighs your threats, multi-turn plans, calculated risks | Random, each 14 to 15. HP 8 to 15 | Level x 256 |

**Choosing a move.** Trainers score each move and use the best one. They pick at random only between moves with
exactly the same score. From tier 1 they prefer super effective attacks, and avoid a resisted attack if they have
a better one. At tier 1, a resisted or useless attack does not count as better, so a Pokémon with only resisted
attacks still uses them about as often as its status moves. At tiers 2 and 3:

- An attack scores by whether it knocks you out, takes at least half of your remaining HP, or at least a quarter.
- Two-stage boosts (such as Swords Dance or Agility), Double Team, Minimize and Transform score extra on a
  Pokémon's first turn out. One-stage boosts, moves that lower your stats (such as Growl or Screech), Haze,
  Conversion, Swift, Pay Day and healing moves do not.
- Boosts that would do nothing get no extra score. Swords Dance, Sharpen and Meditate need a usable physical attack.
  Amnesia and Growth need a usable special attack, or a special attack it expects from your Pokémon.
- When you are about to knock its Pokémon out, it no longer favors Attack, Special or Speed boosts, lowering your
  Speed, Conversion or Transform. It prefers a hit this turn over Swords Dance, Sharpen, Meditate, Focus Energy,
  Solar Beam, Razor Wind, Skull Bash or Sky Attack. These preferences do not apply behind a Substitute.
  Dig and Fly can dodge an attack while charging, so they keep their usual scores.
- Thunder Wave, Stun Spore and Glare score above an attack that takes half of your HP when the paralysis would
  make its Pokémon the faster one. An attack that might knock you out scores about the same, and a sure knockout
  higher.

**Explosion and Selfdestruct.** At tier 1 a trainer uses them at half HP or less. At tiers 2 and 3 it waits until it
is below a quarter, you are about to knock it out, or the blast is sure to win the battle. A trainer's last Pokémon
uses them only at tiers 2 and 3, when they are sure to knock out your last one, or when it has no other move left.
A wild area's boss follows the same rule as a trainer's last Pokémon.
Tier 0 has none of these limits.

**Switching.** Tiers 2 and 3 switch for a reason. At tiers 0 and 1 only Jugglers, female Cooltrainers,
Agatha, Morty and Karen switch, at random.

With at least two turns of sleep left, a tier 2 or 3 trainer only switches out the sleeper for a better
matchup it expects to survive the incoming hit. If its first choice would faint, it checks alternatives.

At tiers 2 and 3 each switch makes the next one less likely: half as likely after one, a quarter after two, and
none after three. Two turns spent in battle make up for one switch, and replacing a fainted Pokémon starts the
count again. They never choose to switch to a Pokémon that is asleep or frozen, and look at their next best one instead. A Pokémon that replaces a fainted
one leaves right away if your second attack would knock it out and it cannot win first, provided a better one is
waiting. A Pokémon that is faster and can knock you out with Dig or Fly stays in to do it, unless you have shown a
Swift that would knock it out, or it expects to be knocked out and either Pokémon has No Guard. Both can hit it while it hides,
so neither counts on a turn when your Pokémon is asleep, frozen or recharging.

While your Pokémon is locked into an attack (the second turn of Dig, Fly, Solar Beam and other charging moves, Thrash,
Petal Dance or Rage), tiers 2 and 3 count that attack as the only one you can use, both for "could you knock it out?" and
for choosing who comes in. So a trainer can answer Dig with a Flying type, even one your other moves would beat. On such a
turn a Swift or Quick Attack you have shown no longer stops them from using a knockout they can land first.

At tiers 2 and 3 a Pokémon also switches out when none of its attacks would take at least 1/8 of your current HP, provided a
reserve can survive your hit and hit back. Moves that hit several times count all their hits. It stays if it has a super
effective attack, has raised a stat, has just chosen a status move that can still work on you, or while you are losing HP to
poison, a burn or Leech Seed.

While your Pokémon is asleep, frozen or recharging after Hyper Beam, tiers 2 and 3 know it cannot knock anything out that
turn, so they no longer blow themselves up or give up on setting up moves because of an attack it cannot use. If it is asleep
or recharging they may still use that free turn to switch: when your next hit would knock their Pokémon out, it cannot
knock yours out first (with this hit, or with this one and the next if it is faster), and a better one would survive.

While your Pokémon is frozen, tiers 2 and 3 avoid the Fire moves that would thaw it (Ember, Fire Punch, Flamethrower and Fire
Blast). They still use one if it is a sure knockout, or if none of their other attacks would take at least 1/8 of your current
HP. Counter does not count as such an attack. A Substitute stops the thaw, so they do not hold back then. Tiers 0 and 1 do not think of this.

**Counter.** Tiers 2 and 3 only use Counter when it could work, unless their other moves are close to useless. It could work if you have shown, or they
guess you have, a Normal, Fighting or typeless attack you can use this turn. If you are locked into Thrash, Razor Wind or Skull Bash and move
first, they use Counter when they can survive the hit, have no sure knockout, have no Substitute up, and no other attack of theirs would take
more. The themed Gambler ignores these rules.

At tier 3 a Pokémon whose type is weak to yours also leaves three times out of four when a better one is
waiting, unless it has a super effective attack, has raised a stat, or yours is asleep, frozen or recharging. Status moves, Counter, one-hit KO moves (such as
Fissure) and moves that always do a set amount of damage (such as Seismic Toss) do not count as super effective
attacks. Dream Eater counts only while you are asleep.

**Wearing you down.** A tier 3 Pokémon that has a healing move and either a poison or a paralysis move tries to land the
status first. Once you are poisoned or burned (or paralyzed), it leans toward healing when it is below half HP and you are not about
to knock it out.

When tiers 2 and 3 pick a Pokémon to send in, they prefer one that survives and can hit back. Two-turn
moves do not count as hitting back. A Pokémon that cannot hurt yours at all (Normal and Fighting moves into
a Ghost, for example) switches out if a reserve can take your attacks for more than one turn and still hit
back. For that switch only, a reserve whose only working attack is Dig or Fly counts it, at half its damage
(two turns for one hit) and never as a sure knockout. It does not count if your Pokémon has used Swift or
has No Guard (either side), since those hit it while it charges. Solar Beam, Skull Bash, Razor Wind and Sky
Attack never count.

**What it knows.** Types, HP, status and stat stages, as you can see on screen. It knows a move of yours
only after you use it, and otherwise guesses the strongest attack of its own types that your Pokémon could
have by now, from its level and its TMs. From 3 badges that includes the rarest TMs, such as Earthquake and
Psychic. While your Pokémon is transformed it knows your moves, since they are copied from its own. Only the
final boss knows everything.

**Player-side effects in enemy hands.** Enemy teams can field forms, variants and special forms. Their
Ghost variants have Ghost as their second type. A Cemetery's ghost boss gets its Ghost move in an empty slot, or
else in place of its last move. If that last move is its only attack, it gives up its third move instead.

**Traded or high-level Pokémon never disobey you** (RULE).

**Levels.** On Hard, each gym leader's best Pokémon is level 15, 21, 28, 31, 37, 45, 49 and 57 for your
1st to 8th gym, whichever leader you face. They bring 2, 3, 3, 4, 4, 4, 5 and 6 Pokémon. Trainers on the
way to the 1st gym are level 5 or 6 on Hard (the last one 7 or 8). The Elite Four's best Pokémon start at level 60 and the
Champion's at 65. Other settings move these by the percentage above.

**Gym teams.** From the 5th gym onward, Falkner and Whitney stop bringing regular Farfetch'd.
Chuck can still draw Galarian Farfetch'd with Time Warp on.

**Wild areas.** A visit sends at most 12 wild Pokémon at you, plus 1 for every 4 battles you have won this
run, up to 23. Each step has a 1 in 32 chance of a wild battle in a Cave or Cemetery, about 1 in 43 in a
Facility, and about 1 in 17 in a Forest, where only grass counts. Every trainer standing in the area lowers that limit, whether you fight them or not: by 1
with one badge, 2 with two to five, and 3 with six or more. Every wild area holds at least two trainers (a
route trainer and the area's resident: the Channeler, the Gambler, the Super Nerd, the PokéManiac or the
Cup Lass), plus
the area's stage event. Beating trainers in a wild area does not move the run forward, so their EXP comes on
top of the area's wild battles. On Hard, the wild-area boss is level 21, 27, 36, 44 and 55 in rounds 2, 3,
5, 6 and 8. Your starter usually trails the wild boss by more levels than it trails the gym leader’s
ace later in the same round. A wild-area boss is a common (Poké Ball class) Pokémon 27% of the time in
round 2, falling to 8% by round 8.

**The Cup Lass.** On Normal, Hard and Very Hard, in the wild areas on the way to the 3rd, 5th and 6th
gyms, a Lass sometimes stands where the area's usual resident would: the Super Nerd or PokéManiac (1
Facility in 5 and about 1 cave in 8), the Gambler in the Forest rest house (1 Forest in 5) or the possessed
Channeler (1 Cemetery in 5). When she has the Channeler's place, beating her gives her prize and does not
heal your party. She never appears on Easy or Very Easy. She fights at the levels of a route's last trainer (on
Hard, 20 to 24 on the way to the 3rd gym and 37 to 40 on the way to the 6th), one AI tier above that
round's other route trainers. Her Pokémon are never fully evolved, and each is one another trainer would
already have evolved at its level: a Charmander at level 20 counts, an Omanyte at 25 does not. Evolutions
by stone or trade count from level 35, or from the level they need if that is higher. She draws from 55
species: 18 on the way to the 3rd gym (no Abra or Squirtle), all 55 for the 5th and 6th (no Magikarp or Weedle). Every one of her
Pokémon uses a hand-picked set: a Pika Cup or Petit Cup set from Pokémon Stadium, or a set no other trainer
can use because their copy of that Pokémon has evolved before the set's levels. She only reaches above her
station when she has to. She looks first for a set the Pokémon is old enough for, of a grade that round's
gym leader uses or lower: ordinary sets on the way to the 3rd gym, ordinary and hard ones for the 5th and
6th. With none of those she takes the next grade up. On the way to the 6th gym, each of her Pokémon also has
a 1 in 5 chance to look for an elite set first, then a hard one. Only when every set is above its level does
she take the one closest to it (a level 20 Bulbasaur uses a level 22 set, such as Leech Seed, Toxic, Mega
Drain and Tackle). On Hard that is about 4 Pokémon in 10 on the way to the 3rd gym, 1 in 6 for the 5th and
none for the 6th.
There is no bet and her prize money is normal; beating her also gives one HP Up, Protein, Iron, Carbos,
Calcium or PP Up.
Her battle plays the Pokémon Stadium Kids Club Medley, the same theme as the Gambler's Money Match.

**Red and Green.** Both can now be a route's mini-boss, next to the Rival, Giovanni and Koichi, on 20 of the
22 routes (not Route 24 or the S.S. Anne). You never meet the one you play as. When every boss is available,
the chance for each is 3 in 11 for the Rival and for Giovanni, 2 in 11 for Red and for Green, and 1 in 11
for Koichi. They bring 3 Pokémon on the way to the 2nd gym, 4 for the 3rd and 4th, 5 for the 5th and 6th,
and 6 for the 7th and 8th, at the levels of the other mini-bosses, and pay the same prize.

- **Red** draws from a list of his own that grows during the run: the starters and a few classics first,
  then Scyther and Aerodactyl, Snorlax, Lapras, Tauros and Gyarados, and near the end the legendary birds
  (and beasts with Johto). His last Pokémon is always a Pikachu, about 20% higher in level than another
  boss's best: 18 on the way to the 2nd gym and 61 for the 8th, on Hard. For the 3rd gym it is only 2 levels
  higher, at 25.
- **Green** has no list. The team follows the same rarity as the last trainer of the route, with one
  Pokémon a step rarer. On the way to the 2nd and 3rd gyms it builds up instead: a common opener 3 levels
  below the usual, then uncommon Pokémon, then a rare last one. On Hard that is levels 10, 14 and 15, then
  17, 21, 22 and 23.
- Both avoid repeating a Pokémon's first type. Legendaries are exempt.

**Red and Green as Champion.** Once you have beaten the AI, both can also be the Champion, again never the
one you play as. Every Champion available in a run is equally likely: the Rival always, Lance with Johto if
he is not in that run's Elite Four, Prof. Oak and Cynthia with Kanto Time Warp, and these two. A first win you still
owe Lance or Prof. Oak comes before the draw, and beating Red or Green as a mini-boss does not rule out the
rematch. On Hard their teams are level 60 to 65 like the other Champions', except Red's Pikachu at 75.

**Cynthia.** With Kanto Time Warp on, Cynthia can be a wild area's stage event, like Nurse Joy and Officer
Jenny: 1 wild area in 4 on the way to the 2nd gym, and 1 in 6 after that. Like them she waits at the
hideout without stopping you, the fight is up to you, and winning does not move the run forward. Unlike them
she never walks up to you: talk to her and she asks whether you want to battle, and if you say no she stays
where she is and asks again the next time you talk to her. She fights
like a mini-boss: one AI tier above Joy and Jenny (the same as a mini-boss), mini-boss movesets, and a
mini-boss's prize. She brings as many Pokémon as Joy and Jenny, at their levels: on Hard, 3 at levels 15 to
17 on the way to the 2nd gym, 4 at 20 to 23 for the 3rd, 4 at 24 to 27 for the 4th, 5 at 29 to 33 for the
5th, 5 at 36 to 40 for the 6th, 6 at 36 to 41 for the 7th and 6 at 46 to 51 for the 8th. Her team follows
the rarity of the route's last trainer with one Pokémon a step rarer, and she prefers Time Warp Pokémon:
about half her team comes from them, about 2.5 times the usual share. Like Red and Green, she avoids
repeating a Pokémon's first type, legendaries exempt. She plays her own battle theme, the one the AI
fight uses.

**Cynthia as Champion.** With Kanto Time Warp on, Cynthia joins the Champion draw too, with the same odds as
every other Champion available. Unlike Red and Green she does not wait for the AI, and a first win you still
owe Lance or Prof. Oak comes first. Her team is 6 Pokémon at levels 60 to 65 on Hard, like the other
Champions', with 4 uncommon and 2 rare Pokémon, and the same Time Warp preference as in the wild areas. She
pays the Champion's prize and plays her own battle theme.

**Animations in the Champion fight.** Your animation setting is kept. Vanilla turns battle animations on for
this fight and leaves them on.

## EXP and levelling

| Change | Vanilla | Red Rogue | Tag |
|---|---|---|---|
| Several Pokémon fought | EXP split between them | Each gets the **full** amount | RULE |
| EXP All | Key item | EXP Share option: every living party Pokémon gets 68.75% of the EXP and 81.25% of the stat experience | RULE |
| Traded Pokémon | x1.5 EXP | No bonus | RULE |
| Pokémon you are given | No stat experience | Rewards, gifts, beaten bosses and trades start with level x level x 3 in every stat, up to 65,535. Your starter starts at 0 | RULE |
| Wild battles | x1 | x1.3125 (trainer battles x1.5) | RULE |
| Gaining several levels at once | Skipped moves in between | Learns every move along the way | FIX |
| Two moves at the same level | Only the first was offered | All are offered | FIX |
| HM moves | Could not be forgotten | Can be forgotten like any other move | RULE |
| Evolution | After battle | Can happen mid-battle | RULE |
| Level cap | 100 | 235 (Endless mode) | RULE |

## Items, catching and escape

- **Limited bag in battle.** The ITEM list shows your active key items and the POKé FLUTE. Some key items can
  be used in battle, as can the rare POKé FLUTE. (RULE)
- **Wild Pokémon cannot be caught.** The Safari Zone cannot be reached. (RULE)
- **END replaces RUN** and gives up the run, after a confirmation. (RULE)
- **No running** from trainers or wild-area battles. (RULE)
- **Ironman (optional):** a Pokémon that faints is released after the battle. REVIVE and MAX REVIVE are
  never offered with Ironman on: not in item balls, as rewards, or at the healing clerk. Their share goes
  to the other items of the same rarity (MAX ETHER and HYPER POTION; FULL RESTORE, MAX POTION and MAX
  ELIXER).

### Items that change battles (RUN)

| Item | Effect |
|---|---|
| KO Defiance | When your **last** Pokémon faints, it returns at 60% of max HP (rounded down, minimum 1 HP). Anything hurting it ends: status, Toxic's growing damage, Leech Seed, confusion, Disable and lowered stats. Raised stats and other helpful effects stay. Limited charges. Not in the first rival fight. Revived from sleep, it does not act that turn |
| Turn Rewind | Restores only *your* active Pokémon's HP, PP, status and stages from the start of last turn. The enemy keeps its state. One rewind per turn: a second one before your next move, or a rewind across a switch, a transformation or a level-up, is refused without spending a charge. Moves you reordered since keep their own PP |
| Element Boy | +10 / 15 / 20% damage for one chosen type |
| Stat Booster | 2x to 4x stat experience by tier |
| DV Booster | Pokémon you receive have every DV at least 6 / 10 / 13 by tier, HP included. This covers gifts sent straight to the box and rentals |
| M.Gene (a gift, used up) | Rerolls one Pokémon's DVs. All five stay at least as high as before and reach at least 13. A Pokémon with all five at 15 keeps the item |
| Leftovers, PP Tonic | HP / PP recovery after a battle you win |

The HP DV is not rolled on its own. It comes from the other four: an odd Attack DV adds 8, Defense 4, Speed 2 and
Special 1. After applying the minimum to the four rolled DVs, DV Booster and M.Gene can raise each by 1 to reach the HP minimum.
M.Gene keeps the higher of each old and rolled Attack, Defense, Speed and Special DV. It also preserves the old HP
DV if it was above 13. A roll can leave all five unchanged. Only a Pokémon with perfect DVs gets the item back.

## Run effects

If you lose a battle on a spinner in the Facility, you return to your room without sliding.

### Gifts (whole party unless marked "one Pokémon")

| Gift | Effect |
|---|---|
| Crit Mastery | Crits deal +20% |
| Crit Training (one Pokémon) | +25 points of crit chance |
| Cute Boost | Moves below 60 power deal +50% |
| STAB Mastery | STAB moves deal a further +10% |
| Type Expert | Super-effective moves deal +20% (both types counted) |
| Repeat! | Using the same move again with the same Pokémon deals +15% |
| Target Practice | +26/256 hit chance (about 10 points) |
| Wild Strength / Defense Training / Coffee Boost | x1.125 Attack / Defense / Speed |
| Spiked Drink | Your secondary status chances are x1.2 |
| Deadly Venom | Your poison moves badly poison |
| Dulled Senses | No move recoil. Struggle, crashes and Life Orb still hurt |
| Nurturing Care / Big Root | +10% healing / +30% draining (they multiply) |
| Shadow Step | Everyone enters at +1 evasion |
| Staggering Blows (one Pokémon) | Damaging moves with no flinch chance get a 20% one; moves that already flinch get +20 points (Bite 10% to 30%, Stomp 30% to 50%). Multi-hit moves roll once, after the last hit; a Substitute break still blocks it, and a move taken second cannot flinch retroactively |
| Life Orb (one Pokémon) | +30% damage, costs 1/10 max HP per damaging hit |
| Body Armor (one Pokémon) | x1.5 Defense, cannot use 0-power moves (Struggles if it has no others) |
| Growth Ray (one Pokémon) | x1.125 max HP and Attack, x0.875 Speed |
| Shrink Ray (one Pokémon) | x1.125 Speed, x0.875 Attack, enters at +1 evasion |
| Poison Ward / Immunity (one Pokémon) | Cannot be poisoned / cannot get any major status, which also blocks its own Rest |

Fixed-damage moves, one-hit KOs and Counter are not boosted. Repeat! covers the later turns of Thrash and Petal
Dance, but not of trapping moves, whose damage is rolled once.

### Special forms (either side can have them)

| Pokémon | Trait |
|---|---|
| Cubone, Marowak (Thick Club) | 2x Attack for physical damage |
| Pikachu (Light Ball) | 2x on physical and special, cannot evolve |
| Machop line (No Guard) | Its moves and moves against it never miss, even through Fly/Dig. Mist, Substitute and Dream Eater's rules still apply |
| Farfetch'd | Always crits |
| Nidoran F line | 25% chance to move first (player only), after Quick Attack and Counter rules |
| Growlithe, Arcanine | Lowers enemy Attack one stage on entry (player only). Substitute and Mist block it |
| Hitmonlee (Limber) | Cannot be paralyzed |
| Hitmonchan (Mystic) | Attack and Special swapped |
| Butterfree (pink) | About 1.3x accuracy |

Doubled stats are capped at 1023.

**Fused Pokémon** know the first Pokémon's first two moves and the other's first two, without repeats. Any
slot left goes to the first Pokémon's other moves. They can learn every TM that either Pokémon can. Each
stat uses the better of the two Pokémon's base stats, counting either one's form.

### Witch prizes (permanent for the run)

+10% EXP · crit threshold x1.25 · +26/256 hit chance · x1.125 Special · super-effective damage you take
x0.75 · your 2 to 5 hit moves always hit 4 or 5 times · +10% prize money · rarity and shop bonuses.

### Witch and Dorm PC challenges that affect battle

| Challenge | Effect on you |
|---|---|
| Slowed | Speed halved |
| Double PP | Your moves cost 2 PP |
| Same-move penalty | Lose 1/8 max HP for repeating a move, including each later turn of Thrash, Petal Dance or a trapping move |
| Recoil (all / physical / special) | Lose 1/4 of the damage you deal, on every turn you deal it. The message shows who took recoil and why in the same box. |
| Turn limit | After 6 + round turns, lose 1/16 max HP every turn |
| No healing | No medicine outside battle |
| Higher levels / rarer foes | Enemy levels about +10% / one rarity class higher |
| Joey (Dorm PC only) | All three starters are RATTATA, with 15 in every DV. With the Time Warp group on, one of the three is Alolan RATTATA. MON DICE cannot reroll these starters. Blue keeps the form he picks. After your fourth badge, he switches to the Charmander, Squirtle, or Bulbasaur line according to which ball he took. RATTATA offered later in the run roll their DVs as usual. You also look like a Youngster outside Silph Co |
| Blind (Dorm PC only) | Starters and reward Pokémon are named ?????????? until you take one, and their INFO page is gone. This covers every reward ball and reward menu, including the Reward Room, Game Corner, Fighting Dojo and Victory Road. The Karate Master skips his list, so you pick one of his two balls instead. After you take a Pokémon it shows its real name as usual. The lobby salesman, trades and gift rooms still show what they offer |

## Still vanilla: do not get caught

- **Frozen Pokémon never thaw on their own.** Damaging Fire moves other than Fire Spin, items and Haze only.
- **Sleep lasts 1 to 7 turns, and the turn you wake up is lost.**
- **Trapping moves stop the target from acting.**
- **Hyper Beam has no recharge** if it knocks out the target, breaks a Substitute or misses.
- **Toxic and Leech Seed share a counter,** so together they ramp each other.
- **One-hit KOs fail against a faster target.** Level does not matter.
- **Seismic Toss, Night Shade, Sonic Boom, Dragon Rage, Psywave and Super Fang ignore immunities.**
- **Counter ignores the type chart** and only answers Normal, Fighting and typeless moves.
- **One Special stat.** Screens last until you switch. Crits ignore stages and screens.
- **Jump Kick and Hi Jump Kick lose only 1 HP when they miss.**
- **Rage does not stop** until the user faints.
- **A multi-hit move rolls damage and crit once,** and every hit deals the same.
- **With EXP Share off, a trainer's switch resets who gets EXP:** only Pokémon that were out since the
  current enemy came in.
- **Poison still hurts outside battle,** 1 HP every four steps.

## Known issues

- **A battle can go on forever when an enemy using Rage faces your last Pokémon and it is a frozen Ghost type.** Rage never
  stops and cannot hit a Ghost, and a frozen Pokémon never thaws on its own.

---

## Where these changes come from

| Source | Battle changes |
|---|---|
| [Shin Pokémon Red](https://github.com/jojobear13/shinpokered) (jojobear13) | Most of the **FIX** rows: accuracy, Substitute, Haze, Rest, Disable, Transform, healing moves, trapping moves, Counter, Bide, the stat cap, crits above level 127, badge and burn/paralysis stat handling, typeless Struggle, dual-type effectiveness, frozen Pokémon picking a move |
| Xillicis | Removing the enemy's 25% stat-move miss |
| [Yellow Legacy](https://github.com/cRz-Shadows/Pokemon_Yellow_Legacy) (cRz-Shadows) and [pureRGB](https://github.com/Vortyne/pureRGB) (Vortyne) | Learning every move when several levels are gained at once |
| [Extreme Yellow](https://github.com/RainbowMetalPigeon/ExtremeYellow) (RainbowMetalPigeon) | Mid-battle evolution, the idea of difficulty modes |
| pureRGB, [pokecrystal](https://github.com/pret/pokecrystal), [Pokémon Yume](https://github.com/PokefanMarcel/yumepokered) (PokefanMarcel) | Parts of the trainer AI |
| Pokémon Yume | Transform failing against Fly and Dig, vitamins working up to the stat experience maximum |
| Smogon | The Sleep Clause rule |
| Red Rogue | The rest: trainer AI, enemy turn planning, enemy stats, forms, gifts, items and challenges |

### Not taken from Shin Pokémon Red

- Acting on the turn you wake up, and 3-turn Rest
- Rage ending after 2 to 3 turns
- Hyper Beam recharging after a knockout
- Fixed-damage moves respecting immunities
- Leech Seed and Toxic no longer ramping each other
- Full Jump Kick crash damage
- The reworked crit formula, and separate damage rolls for each hit of a multi-hit move
- Psywave rerolls
- Absorb and Mega Drain missing a Substitute (here they damage it without healing)

---

## Change log

Newest first. Maintainers: every battle change adds a row here and updates its section above. Use `-` for
the commit until there is one.

| Date | Commit | Change |
|---|---|---|
| 2027-01-02 | - | **Trainers on AI tiers 1 to 3 now have an HP DV of at least 8,** down from 10, 12 and 14. Tier 0 trainers always have an HP DV of 8. The higher minimum, added on 2026-12-31, made late runs harder than intended: on Hard, our test bot became Champion in 42% of 192 runs with it, 52% with a minimum of 8 and 55% with no minimum. The HP DV now averages about 9, 9 and 8 at tiers 1, 2 and 3, so a tier 3 Pokémon has about 6 less HP at level 50. The other four DVs keep their minimums of 10, 12 and 14, but fewer of them get the extra point that reaching the higher HP minimum needed. Tier 0 trainers, wild Pokémon, DV Booster and M.Gene are unchanged. |
| 2027-01-01 | 5e7c9b9e7 | **Turn Rewind is refused, at no charge, if your Pokémon has leveled up since the last turn.** Rewinding after such a knockout left newly learned moves with 0 PP and lowered your battle stats to the old level's. |
| 2027-01-01 | 5e7c9b9e7 | **Turn Rewind gives every move its own PP back after a reorder.** If you used a move, swapped two moves with SELECT and then rewound, the two moves traded PP and PP Ups, for good, and a Disable could move to the wrong move. |
| 2027-01-01 | 5e7c9b9e7 | **Super Transform clears the user's Disable,** as Transform already did. The Disable used to stay on its slot and block the move copied into it. |
| 2027-01-01 | 5e7c9b9e7 | **The Facility's fake item balls fight at the right level in Endless.** Above level 127 they lost 128 levels: in one fifth-circuit Facility, a level 142 Voltorb fought at level 14. They also counted only the current circuit, so from the second circuit on they were weaker than the wild Pokémon around them and could be Voltorb again instead of Electrode. They now match the area's wild Pokémon. |
| 2027-01-01 | b7eaed668 | **Reordering moves with SELECT while transformed no longer touches your Pokémon's real moves.** A Pokémon with fewer than four moves, such as a Ditto that only knows Transform, could swap a real move into an empty slot. From the next time it was sent out it could not pick any move, for good. The copied moves can still be reordered. |
| 2027-01-01 | ff85e31a2 | **Fixed a drop in trainer prize money in Endless.** When the level used for the payout reached 257 after bonuses, the game paid for just one level. For example, on Easy with a tier 3 Amulet Coin, beating Brock with a level 165 Pokémon in his last slot now pays 61,275 instead of 6,235. |
| 2026-12-31 | 18972e474 | **M.Gene can no longer lower any DV, including HP.** All five reach at least 13. If all five are already 15, you keep the item. Otherwise the reroll uses it even if the DVs stay the same. |
| 2026-12-31 | 8bfd91c42 | **A second Turn Rewind in the same turn is refused and costs nothing.** Using Turn Rewind does not use up your turn, so you can pick it again from the item list. A second use before your next move used to spend another charge and change nothing, because it restored the same start of turn again. It now says "Can't rewind right now!" and keeps the charge, the same as a rewind after a switch. The next turn can be rewound as usual |
| 2026-12-31 | 8bfd91c42 | **Trainers on AI tiers 1 to 3 now have the HP DV their tier promises.** Their Attack, Defense, Speed and Special DVs were raised to the tier's minimum, but HP was left wherever it fell, and it fell lower the higher the tier: on average 3 at tier 1, 2 at tier 2 and under 1 at tier 3, below tier 0's fixed 8. HP is now at least 10, 12 or 14, the same minimum as the other four, so these trainers' Pokémon have more HP (at level 50, about 8, 10 and 13 more). To reach it, one or more of the other four DVs can be 1 higher. Tier 0 trainers and wild Pokémon are unchanged. |
| 2026-12-31 | 8bfd91c42 | **DV Booster and M.Gene now raise the HP DV too.** They raised Attack, Defense, Speed and Special but left HP wherever it fell, so HP was under the promised minimum for about 62% of Pokémon at DV Booster's first tier, 94% at the second, 12% at the third and 12% from M.Gene. HP now reaches the same minimum, with one or more of the other four DVs 1 higher where needed. M.Gene also keeps current HP from exceeding the new maximum after a reroll. Rental Pokémon get the DV Booster floor too. A gift sent straight to the box because your party was full got no DV Booster at all, unless it was a reward you picked; it now does. |
| 2026-12-30 | 081bc7440 | **A Pokémon frozen during Fly or Dig no longer stays invisible.** Only No Guard (the special Machop line) can hit a Pokémon that is in the air or underground. If that hit froze it, its picture stayed hidden until it was switched out or next acted. Now it reappears when it is frozen. |
| 2026-12-30 | [`7caf10273`](https://github.com/JSsixtyfour/redrogue/commit/7caf10273) | **A frozen Pokémon is no longer stuck in the move it was using.** If yours was frozen while charging a move such as Skull Bash or Sky Attack, or while using Thrash, Petal Dance or Rage, you got no battle menu until it thawed or fainted. Freezing now ends the move, for either side. After a thaw you pick a new move, and the old charge is lost. |
| 2026-12-29 | [`248fbff9b`](https://github.com/JSsixtyfour/redrogue/commit/248fbff9b) | Fixed the AI Lair opponent disappearing from the stool as the battle began. |
| 2026-12-29 | [`bff41612d`](https://github.com/JSsixtyfour/redrogue/commit/bff41612d) | **The recoil challenge message stays together.** The name of the Pokémon taking damage used to scroll away before you could read "by recoil!" Damage is unchanged. |
| 2026-12-28 | [`48f56c08`](https://github.com/JSsixtyfour/redrogue/commit/48f56c08) | When Defense is already 1 and Screech fails, it no longer costs the target an extra Defense boost to recover. |
| 2026-12-28 | [`48f56c08`](https://github.com/JSsixtyfour/redrogue/commit/48f56c08) | **Tier 2 and 3 trainers stop favoring boosts that do nothing:** Swords Dance, Sharpen and Meditate without a usable physical attack, and Amnesia and Growth without a usable special attack when they do not expect one from your Pokémon either. A Porygon whose only attack was Psybeam could use Sharpen, and a Snorlax with only Normal attacks could use Amnesia against a Pokémon that uses Rock Slide. |
| 2026-12-28 | [`48f56c08`](https://github.com/JSsixtyfour/redrogue/commit/48f56c08) | Trainers who roll Sharpen, Meditate or Swords Dance without a move that uses Attack now get another attack when one is available. Hand-picked movesets are unchanged. |
| 2026-12-28 | [`e8158e6a`](https://github.com/JSsixtyfour/redrogue/commit/e8158e6a) | Falkner and Whitney no longer bring regular Farfetch'd in gyms 5 through 8. |
| 2026-12-27 | [`ff24f051`](https://github.com/JSsixtyfour/redrogue/commit/ff24f051) | **Tier 2 and 3 trainers use Counter more sensibly.** They used to pick it against attacks it cannot answer, such as Rock Slide and Earthquake. Now they avoid it unless you may have a Normal, Fighting or typeless attack, or their other moves are close to useless. A slower Pokémon that can survive also uses it against your Thrash, Razor Wind or Skull Bash when it has nothing stronger. In test battles where that came up, trainers did better by about 3% of a team's HP. |
| 2026-12-27 | [`017bdbd1`](https://github.com/JSsixtyfour/redrogue/commit/017bdbd1) | **A special wandering Pokémon no longer takes over other fights on its floor.** Until you beat it, a wild area's boss, and in the Facility the fake item balls, fought as that special Pokémon. The boss still joined you as itself. It could happen in the Facility and on the second floor of the Cave and Forest. |
| 2026-12-27 | [`017bdbd1`](https://github.com/JSsixtyfour/redrogue/commit/017bdbd1) | **Tier 2 and 3 trainers check whether a replacement can survive before switching out a sleeping Pokémon.** When they expect a knockout, they also prefer hitting back right away over raising Attack, using Focus Energy or spending a turn charging in the open. |
| 2026-12-27 | [`9533c1f8`](https://github.com/JSsixtyfour/redrogue/commit/9533c1f8) | **Rewards, gifts, beaten bosses and trades now start with level x level x 3 stat experience** in each stat, down from level x level x 4. That gives 3,675 at level 35 and 8,748 at level 54. A gift sent straight to the PC now arrives at full HP. |
| 2026-12-27 | [`9533c1f8`](https://github.com/JSsixtyfour/redrogue/commit/9533c1f8) | **EXP Share gives 81.25% of the stat experience,** down from the full amount it gave for a short time. It is still more than the 68.75% it gave before. Normal EXP is still 68.75%. In simulated Hard runs, a starter reaches the Champion with about 17,000 stat experience in each stat. |
| 2026-12-27 | [`d7f3571d`](https://github.com/JSsixtyfour/redrogue/commit/d7f3571d) | **The 1st gym's leader has a more even team:** levels 14 and 15 on Hard, instead of 13 and 16. In 400 Hard fights against each team, the same computer player lost 77% to the new one and 78% to the old, so the fight is about as hard as before. Later gyms are unchanged. Other difficulties scale the levels as usual. |
| 2026-12-27 | [`d7f3571d`](https://github.com/JSsixtyfour/redrogue/commit/d7f3571d) | **Pokémon you are given during a run start with stat experience.** Rewards, gifts, beaten bosses and Pokémon you trade for start with level x level x 4 in every stat: 4,900 at level 35, 11,664 at level 54. They used to start at 0. It is less than a Pokémon you raised to that level has. Your starter still starts at 0. |
| 2026-12-27 | [`d7f3571d`](https://github.com/JSsixtyfour/redrogue/commit/d7f3571d) | **EXP Share now gives full stat experience.** It used to cut stat experience to 68.75% along with normal EXP. Normal EXP is still 68.75%, so levels are unchanged. In simulated Hard runs, a starter reaches the Champion with about 20,500 stat experience in each stat, up from about 14,000: roughly 4 more points per stat at level 61. |
| 2026-12-26 | [`dbf6f2e6`](https://github.com/JSsixtyfour/redrogue/commit/dbf6f2e6) | **Trainers who roll Dream Eater without a sleep move now get the best attack that Pokémon has learned in its place.** They used to get the newest one, which could be a very weak move at a high level: a level 48 Gengar could get Psywave, and now gets Night Shade. Hand-picked movesets are unchanged. |
| 2026-12-26 | [`35819018`](https://github.com/JSsixtyfour/redrogue/commit/35819018) | **Battle music: a theme for mini-bosses.** The Rival, Koichi, Red and Green now play the Frontier Brain battle theme from Pokémon Diamond, Pearl and Platinum when you fight them as mini-bosses, and so does the Rival on Victory Road. They used to play the ordinary trainer theme for that point in the run. Giovanni keeps his Team Rocket theme. |
| 2026-12-26 | [`35819018`](https://github.com/JSsixtyfour/redrogue/commit/35819018) | **Tier 2 and 3 trainers no longer pick Counter just to avoid thawing your frozen Pokémon.** A Magmar with Fire Blast and Counter used Counter on a frozen Snorlax at 16 HP that only had Rest, and it failed. Now it uses Fire Blast when Counter is its only other attack. |
| 2026-12-26 | [`35819018`](https://github.com/JSsixtyfour/redrogue/commit/35819018) | **Trainers know you cannot use Swift or Quick Attack while you are locked into another attack** (the second turn of Dig, Fly, Solar Beam and other charging moves, Thrash, Petal Dance or Rage). A tier 2 or 3 trainer that could knock you out first used to switch out if you had shown one of them. |
| 2026-12-25 | `2a318391` | **Mimic counts as a weaker move when trainers' movesets are rolled.** It drops one grade, from C to D. Stronger trainers pick it less often, weaker ones more often, and it can turn up as a TM move at lower levels than before. Trainers' preset movesets are unchanged. |
| 2026-12-25 | `2a318391` | **Stone evolutions no longer learn moves late.** Arcanine gets Flamethrower at 35 and Agility at 36 (were 45 and 46). Raichu learns eight moves 2 to 4 levels sooner, such as Thunderbolt at 26 (was 28) and Thunder at 41 (was 45). Slowking gets Water Gun at 28, Amnesia at 40 and Psychic at 45 (were 33, 44 and 50). Cloyster gets Ice Beam at 35 (was 40) and Bellossom gets Poison Powder at 5 (was 15). Exeggutor's Absorb and Slowking's Bubble come one level sooner, at 8. **Starmie** now learns Confusion at 10, Swift at 15 and BubbleBeam at 24, like Staryu. **Nidoking** now learns Bite at 21, like Nidorino, and **Cloyster** learns Explosion at 52, like Shellder. |
| 2026-12-25 | `2a318391` | **Wild areas are less busy and stay active for longer.** Wild Pokémon appear about 30% less often per step: 1 step in 32 in a Cave or Cemetery (was 1 in 23), about 1 in 43 in a Facility (was 1 in 28), and about 1 in 17 on Forest grass (was 1 in 12). A visit can also send 2 more before the area calms: at most 12 plus 1 for every 4 battles won, up to 23 (was 10 and 21). EXP per wild battle has not changed. |
| 2026-12-25 | [`c0ccafb2`](https://github.com/JSsixtyfour/redrogue/commit/c0ccafb2) | **A wild area's boss always has an attack.** A few had only status moves and could not hurt you: on Hard, up to 1.65% of bosses in a round, such as a level 44 Chansey with Sing, Growl, Minimize and Defense Curl. That boss now has the last attack it learned, here DoubleSlap, in place of its oldest move. If it joins you, it keeps those moves. |
| 2026-12-25 | [`708d801c`](https://github.com/JSsixtyfour/redrogue/commit/708d801c) | **Tier 2 and 3 trainers know your Swift cannot catch a Dig or Fly on a turn you cannot act** (asleep, frozen or recharging after Hyper Beam). They used to doubt a sure Dig or Fly knockout even then. It comes up very rarely. |
| 2026-12-25 | [`a49d40c9`](https://github.com/JSsixtyfour/redrogue/commit/a49d40c9) | **Tier 2 and 3 trainers no longer thaw your frozen Pokémon with a Fire move** when they have another useful attack. Frozen Pokémon never thaw on their own, so a Flamethrower often set yours free for a little extra damage. They still use it for a sure knockout, or when nothing else would take 1/8 of your current HP. In test battles built around this, trainers did better by about 14% of a team's HP at tier 2 and 16% at tier 3, against a player who never switched the frozen Pokémon out. |
| 2026-12-25 | [`33c9fc6a`](https://github.com/JSsixtyfour/redrogue/commit/33c9fc6a) | **Tier 2 and 3 trainers no longer fear a Pokémon that cannot act: asleep, frozen or recharging after Hyper Beam.** They used to expect a knockout from attacks it could not use. A Champion's Nidoking at full HP switched out of a frozen Alakazam that its Earthquake would have knocked out. Against a sleeping or recharging Pokémon they can still take the free switch, but only when your next hit would knock theirs out, it cannot win first (with one hit, or two if it is faster), and a better one would survive. In test battles they were not clearly stronger or weaker overall. |
| 2026-12-24 | [`f3ad23d3`](https://github.com/JSsixtyfour/redrogue/commit/f3ad23d3) | **Tier 2 and 3 trainers no longer leave a Pokémon in that can barely hurt yours.** If none of its attacks would take at least 1/8 of your current HP, it now switches to a reserve that survives your hit and can hit back. Before, any damage at all was enough to stay: a Koffing used Acid on Geodude for 1, 2 and 2 damage and fainted while Horsea waited. The usual limit on repeated switches applies. In test battles built around this, trainers did better by about 10% of a team's HP at tier 2 and 5% at tier 3, but won hardly any more often. |
| 2026-12-24 | [`8cd65756`](https://github.com/JSsixtyfour/redrogue/commit/8cd65756) | **Tier 2 and 3 trainers answer the move you are locked into.** During the second turn of Dig, Fly, Solar Beam and other charging moves, and during Thrash, Petal Dance and Rage, they used to weigh every move they thought you had. Lt. Surge kept a healthy Magnemite in against Geodude's Dig with Fearow, which Dig cannot hit, waiting, because Geodude's Rock Throw would have hurt Fearow. Now only the locked move counts. Trainers of every tier also use it when they choose who comes in after a faint. Bide and Wrap-type moves are not included. |
| 2026-12-24 | [`9e9ee676`](https://github.com/JSsixtyfour/redrogue/commit/9e9ee676) | **Battle music: a theme for the last trainer before a milestone.** The last trainer on each route (Victory Road included) and the last gym trainer before the leader now play a gym theme from Pokémon Diamond, Pearl and Platinum, in Kanto and Johto gyms alike. The rare PokéManiac in wild areas plays it too. They used to play the ordinary trainer theme for that point in the run. Rocket Grunts keep their own theme, and so does any team with a Mewtwo or Ho-Oh. The last Trading Card Game duel theme, unused since 2026-12-03, was removed. |
| 2026-12-24 | [`26153834`](https://github.com/JSsixtyfour/redrogue/commit/26153834) | **Tier 1 trainers no longer favor status moves just because all their attacks are resisted.** A Pokémon with two or more types of attack, all of them resisted, used to pick a status move such as Growl every turn while one still worked. It now attacks about as often. A resisted Fly or Dig is no longer avoided when there is nothing better. In 1,625 test fights this made no measurable difference to how strong tier 1 is. |
| 2026-12-24 | [`85c8bf09`](https://github.com/JSsixtyfour/redrogue/commit/85c8bf09) | **Being locked into a move no longer skips run effects.** After the first turn, Thrash, Petal Dance, Wrap, Bind, Clamp and Fire Spin were treated as if you had not attacked, and so was the turn Bide lets go. Those turns now pay the recoil challenge (1/4 of the damage) and Life Orb (1/10 max HP). Later turns of all but Bide also pay the same-move penalty (1/8 max HP), and Repeat! now gives its +15% to the later turns of Thrash and Petal Dance. |
| 2026-12-24 | [`85c8bf09`](https://github.com/JSsixtyfour/redrogue/commit/85c8bf09) | **A Cemetery's ghost boss keeps its only attack.** Its Ghost move replaced its last move even when that was the only one that dealt damage. One Mr. Mime was left with Barrier, Light Screen, Reflect and Confuse Ray. It now gives up its third move in that case. |
| 2026-12-24 | [`85c8bf09`](https://github.com/JSsixtyfour/redrogue/commit/85c8bf09) | **“Didn't leave a scratch!”** An attack that landed but was resisted down to 0 damage used to say it missed. The damage has not changed. |
| 2026-12-23 | [`3a1681e6`](https://github.com/JSsixtyfour/redrogue/commit/3a1681e6) | **A wild area's boss no longer blows itself up for nothing.** It uses Explosion or Selfdestruct only when that is sure to knock out your last Pokémon, or when it has no other move left. Before, it acted as if it had teammates left, and could blow up once its HP was low. |
| 2026-12-23 | [`3a1681e6`](https://github.com/JSsixtyfour/redrogue/commit/3a1681e6) | **Tier 2 and 3 trainers look past a sleeping Pokémon when they switch.** If their first choice was asleep or frozen they used to stay in. Now they consider their next best one. |
| 2026-12-23 | [`3a1681e6`](https://github.com/JSsixtyfour/redrogue/commit/3a1681e6) | **Tier 3 trainers no longer stay in for a one-hit KO move, or for Dream Eater while you are awake.** Both used to count as a super effective attack. |
| 2026-12-23 | [`3a1681e6`](https://github.com/JSsixtyfour/redrogue/commit/3a1681e6) | **Tier 2 and 3 trainers know what can hit them during Dig and Fly.** They no longer stay in to use one when you have shown a Swift that would knock them out, or when they expect to be knocked out and either Pokémon has No Guard. |
| 2026-12-23 | [`ffd13048`](https://github.com/JSsixtyfour/redrogue/commit/ffd13048) | **Tier 3 trainers no longer stay in because of a “super effective” status move.** Snorlax with Rest used to stay in against Machamp because Rest is a Psychic move, and so did a Pokémon with Thunder Wave against a Water type. Only attacks count now, and not Counter, Seismic Toss or Night Shade, whose damage ignores type. In 150 test positions of that kind, the first switch came on turn 1 in 63% of battles, up from 27%. |
| 2026-12-23 | [`ffd13048`](https://github.com/JSsixtyfour/redrogue/commit/ffd13048) | **Tier 3 trainers favor Substitute plans on the faster Pokémon.** The bonus for being faster went to the slower one by mistake. A faster Pokémon has its Substitute up before your attack lands. |
| 2026-12-23 | [`ffd13048`](https://github.com/JSsixtyfour/redrogue/commit/ffd13048) | **Tier 3 trainers that poison or paralyze you now keep healing to outlast you.** They used to drop that plan as soon as the status landed. Now, below half HP, a Pokémon with Recover, Softboiled or Rest leans toward healing while you are poisoned, burned or paralyzed, unless you are about to knock it out. In 160 test positions it healed 0.44 times a battle, up from 0.14, and battles lasted 8.8 turns, up from 8.4. |
| 2026-12-23 | [`c5c0bab4`](https://github.com/JSsixtyfour/redrogue/commit/c5c0bab4) | **Trainers switch with more sense (tiers 2 and 3).** Each switch makes the next less likely: half, then a quarter, then none after three. Two turns in battle make up for one switch. This replaces the old rule that a Pokémon always stayed for its first turn, so one that has to leave now goes at once instead of taking a hit first. In a test fight where a Jynx came in against a Magmar, it left at once 64 times out of 64. Trainers no longer choose to switch to a Pokémon that is asleep or frozen, and a faster Pokémon that can knock you out with Dig or Fly stays in to do it. |
| 2026-12-23 | [`c5c0bab4`](https://github.com/JSsixtyfour/redrogue/commit/c5c0bab4) | **Tier 2 and 3 trainers pick weaker moves less often.** They used to choose at random between their best move and one scored a point lower; now only between exact ties. Swift, Pay Day, healing moves, Haze, Conversion and moves that lower your stats (such as Growl or Screech) no longer count as setup on a Pokémon's first turn out. In a test of one of Blaine's openings, Swift went from 24% (tier 2) and 34% (tier 3) of first moves to none. They also stop favoring slow setup, such as Swords Dance or Agility, when you are about to knock them out. The same opening now comes up more often in a repeated fight. |
| 2026-12-23 | [`c5c0bab4`](https://github.com/JSsixtyfour/redrogue/commit/c5c0bab4) | **Tier 2 and 3 trainers favor paralysis more when it lets them move first.** This covers Thunder Wave, Stun Spore and Glare. In 118 test positions of that kind, tier 2 used one 41% of the time, up from 27%. |
| 2026-12-23 | [`c5c0bab4`](https://github.com/JSsixtyfour/redrogue/commit/c5c0bab4) | **Tier 1 trainers no longer favor setup and status moves on a Pokémon's first turn out.** They are now as likely as an ordinary attack. In 64 test fights at the 1st gym, Mr. Mime used to open with Barrier every time; now it does so in about half and attacks in the rest. |
| 2026-12-23 | [`c5c0bab4`](https://github.com/JSsixtyfour/redrogue/commit/c5c0bab4) | **A trainer's last Pokémon no longer blows itself up for nothing.** From tier 1 up it uses Explosion or Selfdestruct only when it has no other move left. At tiers 2 and 3 it also does when that is sure to knock out your last Pokémon. |
| 2026-12-23 | [`c5c0bab4`](https://github.com/JSsixtyfour/redrogue/commit/c5c0bab4) | **Better guesses about moves you have not shown.** Trainers now count TM moves your Pokémon could already have below the level it learns them, such as Water Gun on a level 10 Squirtle. They expect the rarest TMs from 3 badges, down from 5. |
| 2026-12-23 | [`f98494fb`](https://github.com/JSsixtyfour/redrogue/commit/f98494fb) | **Battle music: the Cup Lass plays the Pokémon Stadium Kids Club Medley,** the theme the Gambler's Money Match uses. She used to play the ordinary trainer theme for that point in the run. Lasses on routes and in gyms keep their usual music. |
| 2026-12-22 | [`196e3367`](https://github.com/JSsixtyfour/redrogue/commit/196e3367) | **Wild-area bosses from round 5 start with raised stats.** On Hard and Very Hard, the round 5 and 6 bosses start one stage up in Speed and in their higher attacking stat (Attack or Special), and the round 8 boss in its higher attacking stat. On Normal every boss from round 5 gets the attacking stat only. Easy and Very Easy are unchanged. Levels are unchanged. In 200 Hard fights each with the same teams, a computer player lost 13%, 12% and 24% to the round 5, 6 and 8 bosses (was 4%, 6% and 11%). **Bosses are also rarer:** a common (Poké Ball class) boss is now 27% in round 2 and 8% in round 8 (was 37% and 18%). The chance of a Master Ball class boss is unchanged. |
| 2026-12-22 | [`196e3367`](https://github.com/JSsixtyfour/redrogue/commit/196e3367) | **The 4th gym's leader has a fourth Pokémon:** levels 25, 27, 29 and 31 on Hard, up from three at 27, 29 and 31. The best one is still level 31. **The 1st gym's leader's best Pokémon is level 16**, up from 15 (levels 13 and 16). In 200 Hard fights against each team, the same computer player lost 63% to the new 4th gym leader (was 46%) and 80% to the new 1st (was 73%). Lower difficulties scale the levels down as usual. |
| 2026-12-22 | [`196e3367`](https://github.com/JSsixtyfour/redrogue/commit/196e3367) | **Trainers on the way to the 1st gym are level 5 or 6 on Hard**, up from 4 to 6 (the last one 7 or 8, up from 6 to 8). The top level is unchanged; only the lowest goes. |
| 2026-12-22 | [`196e3367`](https://github.com/JSsixtyfour/redrogue/commit/196e3367) | **Wild battles give 12.5% less EXP, and a wild area sends more of them before it calms:** at most 10 wild Pokémon a visit plus 1 for every 4 battles won, up to 21 (was 9 and 19). A wild battle now gives 1.3125 times the vanilla EXP (trainer battles stay at 1.5). Clearing an area gives about the same EXP as before, over more battles. A wild-area boss's EXP is cut the same way. |
| 2026-12-21 | [`19aedf32`](https://github.com/JSsixtyfour/redrogue/commit/19aedf32) | Hisuian Growlithe can use its first hand-picked set from level 12 instead of level 10 to match when it learns Bite. |
| 2026-12-21 | [`697a2741`](https://github.com/JSsixtyfour/redrogue/commit/697a2741) | **Trainers stop rolling the weakest moves from level 30.** A trainer's Pokémon whose moves are rolled no longer picks moves like Tackle, Scratch, Tail Whip or Leer from level 30 (33 on Normal, 36 on Easy, 40 on Very Easy), unless it has nothing else for that slot. Hand-picked sets, and Pokémon that keep their four most recent level-up moves, are unchanged. |
| 2026-12-20 | [`9f90964e`](https://github.com/JSsixtyfour/redrogue/commit/9f90964e) | **Cynthia asks before she battles in wild areas.** She no longer walks up when you stand next to her: talk to her and she asks whether you want to battle. Say no and she stays to ask again. |
| 2026-12-20 | [`352028e9`](https://github.com/JSsixtyfour/redrogue/commit/352028e9) | **Cynthia can be the Champion** when Kanto Time Warp is on, with the same odds as every other Champion available. |
| 2026-12-20 | [`19b10f69`](https://github.com/JSsixtyfour/redrogue/commit/19b10f69) | **Cynthia appears in wild areas** when Kanto Time Warp is on, as a stage event you can choose to fight (1 wild area in 6, 1 in 4 on the way to the 2nd gym). She fights at mini-boss strength, prefers Time Warp Pokémon and plays her own theme. |
| 2026-12-19 | [`5c38d625`](https://github.com/JSsixtyfour/redrogue/commit/5c38d625) | Red and Green now walk up to the standard boy and girl trainer themes, respectively. |
| 2026-12-19 | [`bb343d7b`](https://github.com/JSsixtyfour/redrogue/commit/bb343d7b) | **Battle music: AI has its own theme.** The battle against AI, who fields one of your past Champion-winning teams, now plays a new Cynthia battle theme. It used to play the same theme as the Champion. A Mewtwo or Ho-Oh on AI's team does not change the song, the same as in the Champion battle. One of the two Trading Card Game duel themes that went unused on 2026-12-03 was removed to make room for it. |
| 2026-12-18 | [`09c7f723`](https://github.com/JSsixtyfour/redrogue/commit/09c7f723) | Fixed a crash when losing to a wandering Pokémon on a Facility spinner. The slide could continue in your room after you blacked out. |
| 2026-12-17 | [`9d86e3b5`](https://github.com/JSsixtyfour/redrogue/commit/9d86e3b5) | **Green and Red are closer to the other mini-bosses.** Before the 2nd and 3rd gyms, Green's team was all one rarity and the easiest of any mini-boss before the 2nd. It now runs from a common opener, 3 levels lower, to a rare last Pokémon. Red's Pikachu before the 3rd gym is level 25 on Hard, down from 28, with Thunder instead of Thunderbolt. In 200 Hard fights each with the same teams, a computer player lost 31% to Green before the 2nd gym (was 14%) and 50% before the 3rd (was 38%), and 50% to Red before the 3rd (was 80%). The Rival beat it 22% and 44% of the time, Giovanni 34% and 49%. These count fights KO Defiance saved. Prize money is unchanged. |
| 2026-12-17 | [`0d12097a`](https://github.com/JSsixtyfour/redrogue/commit/0d12097a) | **Form Pokémon keep their own stats when fused or given a ray.** Fusing a Pokémon that is a form, such as Sylveon or Galarian Meowth, gave it the ordinary version's stats. A level 50 Sylveon fused with Magikarp had 190 HP and 115 Special instead of 125 and 135. Growth Ray, Shrink Ray and Body Armor could do the same. A Pokémon fused before this fix is corrected the next time its stats are worked out, such as at a level-up. |
| 2026-12-17 | [`84c7b374`](https://github.com/JSsixtyfour/redrogue/commit/84c7b374) | **KO Defiance clears what hurts your Pokémon and keeps what helps it.** It used to cure the status but leave its effects: Toxic's damage kept growing on any later poison, burn or Leech Seed, a burned Pokémon kept half Attack and a paralyzed one a quarter of its Speed. These now end, along with Leech Seed, confusion, Disable and lowered stats. Raised stats, such as from Swords Dance, stay and now count in full. |
| 2026-12-17 | [`d65e2d35`](https://github.com/JSsixtyfour/redrogue/commit/d65e2d35) | **The Champion fight no longer turns battle animations back on.** If you turned them off, or use the Sensitivity setting, they stay off. Vanilla switches them on for this fight and leaves them on. |
| 2026-12-17 | [`d65e2d35`](https://github.com/JSsixtyfour/redrogue/commit/d65e2d35) | **Fusing two Pokémon no longer leaves a gap or repeats a move.** With short or overlapping move lists, a fused Pokémon could have an empty slot before its last move, or the same move twice. It now gets its own first two moves, then the other Pokémon's first two, then its own remaining moves in any slot left. Fusions that came out right before are unchanged. Its TM page also lists every TM that either Pokémon can learn; some were missing. |
| 2026-12-17 | [`d65e2d35`](https://github.com/JSsixtyfour/redrogue/commit/d65e2d35) | **A wild Pokémon that transforms keeps its own DVs** in the game's records. This changes nothing in play: wild Pokémon cannot be caught, and a beaten wild-area boss that joins you is made fresh, so its transformation never carries over. |
| 2026-12-17 | [`d65e2d35`](https://github.com/JSsixtyfour/redrogue/commit/d65e2d35) | **Trainers now notice Leech Seed when they consider a trapping move.** They looked for confusion by mistake. |
| 2026-12-16 | [`e9da6784`](https://github.com/JSsixtyfour/redrogue/commit/e9da6784) | Voltorb and Electrode's battle sprites now use red shading. |
| 2026-12-16 | [`e9da6784`](https://github.com/JSsixtyfour/redrogue/commit/e9da6784) | Mareep's battle sprites now use yellow shading. |
| 2026-12-15 | [`cd72927a`](https://github.com/JSsixtyfour/redrogue/commit/cd72927a) | **The 2nd gym's leader has a third Pokémon:** levels 17, 19 and 21 on Hard, up from two at 19 and 21. The best one is still level 21. Since the AI tier fix on December 13, this leader had been easier than the 1st and 3rd gyms' leaders. In 300 simulated Hard fights against each team, the same computer player lost 64% to the new one and 53% to the old. Later gyms barely change: the extra EXP takes about 0.1 levels off the 3rd gym leader's lead, and no more than that later. Lower difficulties scale the levels down as usual |
| 2026-12-15 | [`cd72927a`](https://github.com/JSsixtyfour/redrogue/commit/cd72927a) | **25 new hand-picked trainer sets for levels 18 to 35.** The other sets of these 22 Pokémon mostly wait for moves trainers cannot use before level 36, so they often rolled their moves instead: Persian, Jynx, Scyther, Haunter, Starmie, Muk, Venomoth, Nidoking, Weezing, Magneton, Rapidash, Charizard, Heracross, Skarmory, Mantine, Stantler, Miltank, Gligar, Sudowoodo, Houndoom, Girafarig and Galarian Mr. Mime. Two to watch for: from level 30, Haunter and Sudowoodo can have Selfdestruct. In simulated Hard runs, where a trainer can use sets of middling strength, a Pokémon due a hand-picked set gets one about 91% of the time in rounds 3 and 4 with Kanto Pokémon (was 59%), and 62% with every group on (was 35%). |
| 2026-12-15 | [`de67bd9a`](https://github.com/JSsixtyfour/redrogue/commit/de67bd9a) | **Other trainers no longer use the Gambler's sets too early.** A 5th-gym leader's Onix could have Fissure and Earthquake at level 31. Outside Gambler's Paradise these 25 sets now start between levels 25 and 50: Onix, Rhydon, Nidoking and 12 others at 36. The Gamblers themselves are unchanged. |
| 2026-12-15 | [`de67bd9a`](https://github.com/JSsixtyfour/redrogue/commit/de67bd9a) | **Trapping moves are learned at new levels,** all after the 1st gym. Bind: Onix and Steelix at 17 (was 48), Pinsir at 21 (was 48). Wrap: Tentacool at 24 (was 47), Bellsprout and Victreebel at 24 (was 43). **Weepinbell no longer starts with Wrap:** it learns it at 24 too, not at level 1. Clamp: Shellder at 23 (was 43). Wild and trainer Pokémon use the same levels. |
| 2026-12-15 | [`de67bd9a`](https://github.com/JSsixtyfour/redrogue/commit/de67bd9a) | **41 more Prime Cup sets can appear.** Trainers can use 8 more, from levels 25 to 39: Eevee, Vulpix, Charmeleon, Wartortle, Pidgeotto, Jigglypuff, Ponyta and Kabuto. The Cup Lass can use 33 that stay hers alone, from levels 25 to 40, such as Ekans and Meowth from 36. They all started at level 75 before, too high for her Pokémon. No moves changed. |
| 2026-12-15 | [`fe379f40`](https://github.com/JSsixtyfour/redrogue/commit/fe379f40) | **Trainers now use Pokémon Stadium's Prime Cup sets.** 84 of them started at level 75, which trainers only reached in Endless. They now start between levels 25 and 53, depending on the set's strength and moves: Magmar's Fire Punch, Mega Punch, Confuse Ray and Psychic from level 36, for example. In simulated Hard runs with Kanto Pokémon, trainers use about 2 of these sets per run. No moves changed. |
| 2026-12-15 | [`fe379f40`](https://github.com/JSsixtyfour/redrogue/commit/fe379f40) | **Trainers find a hand-picked set more often in rounds 3 to 6.** 16 sets now work at levels where their Pokémon often had nothing suitable and rolled its moves instead: 15 start earlier (Aerodactyl's Double-Edge, Fly, Bide and Reflect from level 25, not 40) and one of Rhyhorn's lasts to level 41, not 20. In simulated Hard runs with Kanto Pokémon, a Pokémon due a hand-picked set gets one about 61% of the time in rounds 3 and 4 (was 47%) and 94% in rounds 5 and 6 (was 86%). No moves changed. One Nidorina set is no longer the Cup Lass's, because other trainers can now use it. |
| 2026-12-15 | [`95a7740c`](https://github.com/JSsixtyfour/redrogue/commit/95a7740c) | **Red and Green can be the Champion** once the AI is beaten, with the same odds as every other Champion available. |
| 2026-12-15 | [`8fb0607e`](https://github.com/JSsixtyfour/redrogue/commit/8fb0607e) | **Red and Green can be mini-bosses**, on 20 routes, with their own teams. You never meet the one you play as. |
| 2026-12-15 | [`8fb0607e`](https://github.com/JSsixtyfour/redrogue/commit/8fb0607e) | **The Cup Lass no longer uses any of her sets at any level.** Each of her Pokémon takes a set it is old enough for, of the grades that round's gym leader uses or lower (ordinary for the 3rd gym, ordinary and hard for the 5th and 6th), and a higher grade only if it has none. On the way to the 6th gym each also has a 1 in 5 chance to look for an elite set first. Only if every set is above its level does it take the closest one. Before, every set was equally likely at any level. Seven retired sets she could still use are gone (Ekans 3, Cubone 2, Growlithe 1, Shellder 1). |
| 2026-12-15 | [`5fad3eda`](https://github.com/JSsixtyfour/redrogue/commit/5fad3eda) | **Every mini-boss pays the same prize.** The Rival, Giovanni and Koichi now all pay 150 times the level of their last Pokémon, plus the usual bonuses. The Rival paid 100, Giovanni 200 and Koichi 150. This includes the Rival on Victory Road |
| 2026-12-15 | [`5fad3eda`](https://github.com/JSsixtyfour/redrogue/commit/5fad3eda) | The EVERYTHING cheat opens the full Champion draw, both expansions and Endless mode. |
| 2026-12-15 | [`5fad3eda`](https://github.com/JSsixtyfour/redrogue/commit/5fad3eda) | **You can read which move was used before it misses or fails.** When a confusion, poison or paralysis move missed, “attack missed!” replaced “used Confuse Ray!” at once, so with instant text the move's name was never seen. Mist, Conversion and Transform did the same before “But, it failed!” The name now stays up for 30 frames (half a second) first, as it does for a missed attack, for both sides. Other status moves that waited 50 frames at this point, including Mimic, Leech Seed, Rest and Substitute, now wait 30 too. Hit chances are unchanged. |
| 2026-12-15 | [`2bb2fdb7`](https://github.com/JSsixtyfour/redrogue/commit/2bb2fdb7) | **KO Defiance** now revives your last Pokémon at 60% of max HP, up from 50%. |
| 2026-12-15 | [`2bbba561`](https://github.com/JSsixtyfour/redrogue/commit/2bbba561) | Generated trainer teams now limit each evolution family to one slot, including split evolutions and regional forms. |
| 2026-12-15 | [`2bbba561`](https://github.com/JSsixtyfour/redrogue/commit/2bbba561) | **The Cup Lass also appears in Forests and Cemeteries.** On the way to the 3rd, 5th and 6th gyms, on Normal, Hard and Very Hard, she takes the Gambler's place in 1 Forest rest house in 5 and the possessed Channeler's in 1 Cemetery in 5. She fights and pays as she does elsewhere: no bet, and one HP Up, Protein, Iron, Carbos, Calcium or PP Up. She does not heal your party the way the Channeler does. **Her teams for the 3rd gym are a little easier:** they no longer include Abra or Squirtle, which still appear for the 5th and 6th |
| 2026-12-13 | [`e23f4fcf`](https://github.com/JSsixtyfour/redrogue/commit/e23f4fcf) | **Wild-area bosses think like trainers later in the run.** They used to pick a random move every turn. Now they pick their moves with the trainer AI: on Hard, tier 0 from round 3, tier 1 in rounds 5 and 6, and tier 2 in round 8. Normal reaches tier 1 at round 8, Easy uses tier 0 from round 5, Very Hard reaches tier 3 at round 8, and Very Easy stays random. Round 2's boss is random on every setting. See the table under "Wild Pokémon". A boss never switches out, and its DVs and stat experience are unchanged. Against a test bot in our measurements, a boss using tier 0 played like a random-move boss 3 to 4 levels higher, tier 1 like one about 5 higher, and tier 2 like one 7 or more higher. |
| 2026-12-13 | [`6649d3f4`](https://github.com/JSsixtyfour/redrogue/commit/6649d3f4) | Route trainers can now roll Selfdestruct and Explosion under the usual level and TM rules. Trainers who roll Dream Eater without a sleep move now try to replace it with another attack. Hand-picked movesets are unchanged. |
| 2026-12-13 | [`ba779c21`](https://github.com/JSsixtyfour/redrogue/commit/ba779c21) | **New wild-area trainer: the Cup Lass.** On Normal, Hard and Very Hard, in the wild areas on the way to the 3rd, 5th and 6th gyms, she takes the place of the Super Nerd or PokéManiac in 1 Facility in 5 and about 1 cave in 8. Her Pokémon are never fully evolved, each is one another trainer would already have evolved at its level, and each uses a Pika Cup or Petit Cup set from Pokémon Stadium or a hand-picked set no other trainer can use (514 sets over 55 species). She fights at a route's last-trainer levels (on Hard, 20 to 24 for the 3rd gym up to 37 to 40 for the 6th), one AI tier above that round's other route trainers, and gives an HP Up, Protein, Iron, Carbos, Calcium or PP Up when beaten. See Wild areas above |
| 2026-12-13 | [`80a382e4`](https://github.com/JSsixtyfour/redrogue/commit/80a382e4) | **More hand-picked trainer sets.** 154 sets from Pokémon Stadium rentals, Smogon guides and named players were left out because a TM move in them comes later than the levels they were meant for. They now appear from that move's level instead, over the same spread of levels: a Pika Cup rental meant for levels 15-20 that uses Body Slam now appears at 36-41. 21 of Red Rogue's own sets left out the same way had one move changed and are back at their own levels. Body Slam became Rage (Bulbasaur), Mega Punch (Squirtle, Psyduck), Stomp (Lickitung), Aurora Beam (Seel), Double Kick (Eevee) or Take Down (Ivysaur, Arcanine). Blizzard became Aurora Beam (Horsea) or Ice Beam (Tentacruel, Jynx, Wigglytuff). Psychic became Confusion (Drowzee) or Psybeam (Slowpoke). Explosion became Selfdestruct (Electrode, Magcargo). Earthquake became Dig (Machoke, Quagsire, Alolan Diglett). Swift became Quick Attack (Pidgey) |
| 2026-12-13 | [`80a382e4`](https://github.com/JSsixtyfour/redrogue/commit/80a382e4) | **Gym leaders play exactly one AI tier above the trainers of their own round.** Some leaders were reading the next round's tier and ended up two tiers above their own round's trainers: on Hard the 2nd gym's leader was tier 2 (now 1) and the 4th gym's tier 3 (now 2); on Normal the 3rd gym's leader was tier 2 (now 1); on Very Hard the 3rd gym's leader was tier 3 (now 2). The tier also sets the leader's DVs and stat experience (see the tier table), so those leaders' Pokémon are a little weaker too. Every other leader, and every trainer, is unchanged. Easy and Very Easy are unchanged |
| 2026-12-13 | [`80a382e4`](https://github.com/JSsixtyfour/redrogue/commit/80a382e4) | **The Champion is one level higher:** their team is level 60 to 65 on Hard, up from 59 to 64. Our balance model (2,000 simulated runs on Hard) had the Champion's best Pokémon about 2.6 levels above a typical starter, less than the 8th gym leader's 3.3. It is now about 3.6, the biggest lead of any gym leader, Elite Four member or Champion. The Elite Four are unchanged at about 2.2. Other difficulty settings put the Champion's best Pokémon at level 59 on Very Easy, 61 on Easy, 63 on Normal and 69 on Very Hard |
| 2026-12-13 | [`80a382e4`](https://github.com/JSsixtyfour/redrogue/commit/80a382e4) | The AI now considers Fire Punch possible from level 21 for the Charmander family, up from level 19, following the learnset change. |
| 2026-12-13 | [`1e314ac0`](https://github.com/JSsixtyfour/redrogue/commit/1e314ac0) | **The 8th round's wild-area boss is one level higher: level 55,** up from 54. Our balance model (2,000 simulated runs on Hard) had it only level with the 8th gym leader's best Pokémon, both about 3.3 levels above a typical starter; it is now about 4.3 above, while the leader stays at 3.3. The Elite Four and Champion are unchanged. Other difficulty settings adjust its level to 49 on Very Easy, 53 on Normal, 59 on Very Hard |
| 2026-12-13 | [`90a1f3f5`](https://github.com/JSsixtyfour/redrogue/commit/90a1f3f5) | **One more wild Pokémon per wild-area visit:** the limit starts at 9 (was 8) and tops out at 19 (was 18), before the trainers in the area take their share. The Cemetery also rolls for wild Pokémon less often (11 in 256 per step, was 13) |
| 2026-12-12 | [`0fd7a97f`](https://github.com/JSsixtyfour/redrogue/commit/0fd7a97f) | **Levels re-balanced across the run; trainers in wild areas now cost wild encounters.** Our balance model now counts the trainers inside wild areas (the route trainer, the Channeler, the Gambler, the Super Nerd or PokéManiac), which it had missed: their EXP made every gym from the 3rd on play softer than intended. **Gyms 1 and 2 are tougher:** Gym 1's team is level 13 and 15 (was 12 and 14), Gym 2's is 19 and 21 (was 17 and 20). **Later enemies are 1 to 3 levels higher:** gym leaders' best Pokémon go from 27, 30, 36, 43, 47, 54 to 28, 31, 37, 45, 49, 57 for gyms 3 to 8, and the Elite Four and Champion each start 2 levels higher. Wild-area bosses and stage-event trainers rise 1 to 4 levels. The leader is the toughest trainer by average level gap, and the wild boss has the largest gap overall. **Each trainer in a wild area lowers its wild encounter limit** by 1 to 3 (see Wild areas above). **Prize bonuses drop** (Very Easy +86% to +77%, Easy +60% to +53%, Normal +37% to +31%, Hard +18% to +13%, Very Hard +9% to +4%) so a full run's money stays where it was. On Hard, our model (2,000 simulated runs, a player who walks about 1.5 times the shortest path through wild areas) puts each leader's best Pokémon above a typical starter at: Gym 1 +3.1 (was +2.1), Gym 2 +3.1 (was +2.1), Gym 5 +2.4 (was +1.8), Gym 8 +3.3 (was +1.1), Champion +2.6 (was +1.5). A slow-growing starter such as Dratini still reaches level 52 on Victory Road |
| 2026-12-11 | [`1d60b2da`](https://github.com/JSsixtyfour/redrogue/commit/1d60b2da) | **Butterfree and Clefairy learnsets.** Butterfree learns Confusion again at level 17. A Butterfree at level 18 to 23 used to know only Poison Powder, Stun Spore, Sleep Powder and Supersonic, with no damaging move, because its level 12 to 15 moves pushed out the Confusion it learned at level 10. Wild, trainer and gift Butterfree now keep Confusion from level 17, and yours is offered it again at 17 if it forgot it. **Clefairy learns DoubleSlap again at level 32.** Learning Sing at 32 pushed out its DoubleSlap, so a Clefairy at level 32 to 34 had no attack except Metronome. It now relearns DoubleSlap right after Sing, and keeps it until Body Slam at 35 and beyond. **Clefairy's move tutor** no longer lists Headbutt twice, and now offers Agility, as Clefable's does |
| 2026-12-10 | [`ab82d6eb`](https://github.com/JSsixtyfour/redrogue/commit/ab82d6eb) | **Battle music: a theme for gyms 7-8.** Trainers on the routes and in the gyms before the 7th and 8th badges now play Poke Cup Battles 1-3 (from Pokémon Stadium) instead of the ordinary trainer theme. Each stretch of the run now has its own trainer theme: the ordinary one for gyms 1-2, Pika Cup for gyms 3-4, Petit Cup for gyms 5-6, Poke Cup for gyms 7-8, and Prime Cup for Victory Road and the Elite Four. In Endless, a trainer battle now rolls each of those five themes with a 1 in 5 chance (the ordinary trainer theme was 2 in 5 before) |
| 2026-12-10 | [`a69e399c`](https://github.com/JSsixtyfour/redrogue/commit/a69e399c) | **Type matchups: faster lookup.** No change to any matchup or to damage. |
| 2026-12-08 | [`1ea9aea6`](https://github.com/JSsixtyfour/redrogue/commit/1ea9aea6) | **Battle music: the Gambler has his own theme.** When you take the Gambler's Money Match bet, the battle plays a new Magikarp theme. Fights that don't involve a bet (the Facility Super Nerd and the cemetery Channeler) keep the ordinary trainer music. A Mewtwo or Ho-Oh in his party still plays its own theme, as in any other trainer battle |
| 2026-12-06 | [`1b80c3d4`](https://github.com/JSsixtyfour/redrogue/commit/1b80c3d4) | **Battle music: a new theme for the end of the run.** Trainers on Victory Road and the first three Elite Four members you face now play Prime Cup Battles 1-3 (from Pokémon Stadium). It follows the Pika Cup theme (gyms 3-4) and the Petit Cup theme (gyms 5-6); trainers for gyms 7-8 still play the ordinary trainer theme. The Elite Four come in a random order, so the fourth member you face plays the gym leader theme, whoever it is (the Johto gym leader theme for Will and Karen). Before this, Lance always played the gym leader theme and Will and Karen the Johto gym leader theme, whichever seat they had. Lance as the Champion still plays the Champion theme. In Endless, Prime Cup joins the themes a trainer battle can roll |
| 2026-12-05 | [`28940ba6`](https://github.com/JSsixtyfour/redrogue/commit/28940ba6) | **Prize money re-balanced per difficulty.** Higher enemy levels on the easier settings (the level limit above) also raised their prize money, since trainers pay by level. Their prize bonuses drop to bring a full run's money back to plan: Very Easy +115% to +86%, Easy +74% to +60%, Normal +41% to +37%. Very Hard drops from +18% to +9%, so it no longer ends a run about 8% richer than Hard. Our balance model (2,000 simulated runs) puts money at the Champion, compared with Hard, at: Very Easy x1.30 (was x1.50), Easy x1.20 (was x1.30), Normal x1.10 (was x1.13), Very Hard x1.00 (was x1.08). Hard is unchanged. |
| 2026-12-05 | [`46a7e03b`](https://github.com/JSsixtyfour/redrogue/commit/46a7e03b) | **Very Hard can raise enemy levels by up to 4, not 2.** With the 2-level limit, Very Hard ended less than 1 level above Hard, so it barely felt different. It still adds 10%, now up to 4 levels, which it reaches at level 40. Our balance model (2,000 simulated runs) puts each leader's best Pokémon above a typical team at: Gym 8 +5.4 (Hard +3.2, before this change +3.9), Elite Four +4.8 (Hard +2.7), Champion +5.2 (Hard +3.1, before this change +3.8, before any limit +7.0). Normal, Easy and Very Easy are unchanged. |
| 2026-12-05 | [`849ceec9`](https://github.com/JSsixtyfour/redrogue/commit/849ceec9) | **Easier and harder difficulties change enemy levels by at most 2 levels per 10%:** Normal -2, Easy -4, Very Easy -6, Very Hard +2. They used to take a straight percentage, which grew with level: by the Champion, Normal's enemies were 6 levels under Hard's and a typical team out-levelled them by about one. Below level 20 nothing changes. Measured in the balance model over 2,000 runs, the Champion's ace now sits about 2.3 levels above a typical starter on Normal (was 0.8 below), 1.6 on Easy (was 4.1 below), 0.9 on Very Easy (was 7.2 below) and 3.9 on Very Hard (was 7.0 above). Hard is unchanged at 3.1 |
| 2026-12-05 | [`b8658da7`](https://github.com/JSsixtyfour/redrogue/commit/b8658da7) | **Turn Rewind no longer undoes a Transform or Super Transform.** Rewinding to the turn before your Pokémon transformed used to give back its old HP while it kept the copied Pokémon's maximum, so it could stand above its maximum HP (161/51 in one test). That rewind is now refused with "Can't rewind right now!" and costs no charge. Rewinds that do not cross a transformation work as before |
| 2026-12-04 | [`d93438de`](https://github.com/JSsixtyfour/redrogue/commit/d93438de) | **Running no longer avoids wild Pokémon.** Holding B to run used to skip the wild encounter check on every running step. Only the first step after each turn (a walking step) could start a wild battle, so running through grass or caves met about a tenth as many wild Pokémon. Running steps now roll for encounters at the same rate as walking |
| 2026-12-04 | [`d93438de`](https://github.com/JSsixtyfour/redrogue/commit/d93438de) | **The first gym leader is one level higher: levels 12 and 14,** up from 11 and 13. The ace now sits about two levels above a typical starter at that point instead of one. Levels are at Hard; lower difficulties scale them down as usual |
| 2026-12-04 | [`0faf65de`](https://github.com/JSsixtyfour/redrogue/commit/0faf65de) | **Vitamins work up to the stat experience maximum.** HP Up, Protein, Iron, Carbos and Calcium used to stop at 25,600 stat experience (about +40 to the stat at level 100). They now keep adding 2,560 per dose up to 65,535. 25 doses of one vitamin from zero give the full +63; a 26th fills the last bit with no further gain, after which the vitamin has no effect |
| 2026-12-04 | [`f6efd929`](https://github.com/JSsixtyfour/redrogue/commit/f6efd929) | **The second round's wild-area boss is one level higher: level 25,** up from 24, so it stays above the third gym leader's team. Levels are at Hard; lower difficulties scale them down as usual |
| 2026-12-04 | [`f6efd929`](https://github.com/JSsixtyfour/redrogue/commit/f6efd929) | **Transform and Super Transform fail against a Pokémon in the air or underground** (mid Fly or Dig), for you and for the enemy. They used to work, because the check looked at the wrong Pokémon |
| 2026-12-03 | [`3aef52ed`](https://github.com/JSsixtyfour/redrogue/commit/3aef52ed) | **Battle music:** a round's last route trainer and last gym trainer no longer play the two Trading Card Game duel themes. They now play the same theme as any other trainer at that point in the run (the Johto trainer theme in a Johto gym) |
| 2026-11-30 | [`11b3ae5f`](https://github.com/JSsixtyfour/redrogue/commit/11b3ae5f) | **New Dorm PC challenge, BLIND** (heat 2): starters and reward Pokémon are named ?????????? until you take one, with no INFO page. The lobby salesman, trades and gift rooms are unchanged. Clearing a run with it on earns a BLIND badge |
| 2026-11-29 | [`73dd1987`](https://github.com/JSsixtyfour/redrogue/commit/73dd1987) | **Trainer AI can switch to a Dig or Fly user when stuck** (tiers 2 and 3). When its active Pokémon cannot hurt yours at all, a reserve whose only working attack is Dig or Fly now counts as one that can hit back, unless your Pokémon has used Swift or either side has No Guard. A trainer whose active Pokémon could not touch a Ghost used to keep it in, even with a Dugtrio in reserve that could Dig. Other send-outs and switches are unchanged |
| 2026-11-29 | [`292c67d9`](https://github.com/JSsixtyfour/redrogue/commit/292c67d9) | **Staggering Blows** now works on every damaging move, as its description says. Moves without a flinch chance get a 20% one; moves that already flinch still get +20 points. Substitute breaks are excluded, forced-hit paths are recognized, and moves taken second cannot flinch retroactively |
| 2026-11-27 | [`2297f2c4`](https://github.com/JSsixtyfour/redrogue/commit/2297f2c4) | **New Dorm PC challenge, JOEY** (heat 1): all three starters are RATTATA with 15 in every DV, and one is Alolan RATTATA if the Time Warp group is on. Clearing a run with it on earns a JOEY badge |
| 2026-11-26 | 94841676 | **Ironman: no REVIVE or MAX REVIVE.** With Ironman on, item balls, rewards and the healing clerk no longer offer them. The other healing items in their tiers become a little more common |
| 2026-11-25 | afb4e92b | **Shiny Pokémon:** wild ones can now appear shiny, at the same odds as ones you receive, and stay shiny if caught or if they join you. A reward's INFO screen shows whether it is shiny, and Pokémon sent to the PC box can be shiny too. With a full party, Bill's DUPLICATE and the PokéManiac's prize now put the exact Pokémon in the box, where most of it used to be rolled again |
| 2026-11-25 | [`2d0797d9`](https://github.com/JSsixtyfour/redrogue/commit/2d0797d9) | **Flora's Spore gift** now gives the Pokémon it names. Where it could be Vileplume or Bellossom, the list, the description and the Pokémon you received were each picked separately |
| 2026-11-25 | [`f88ae9b8`](https://github.com/JSsixtyfour/redrogue/commit/f88ae9b8) | **Wild Metronome and Mirror Move** no longer change unrelated memory. After a Pokémon was sent to the PC box, it could crash the game at the end of a battle. Thawing a wild Pokémon with a Fire move had the same fault |
| 2026-11-24 | [`9ba706d6`](https://github.com/JSsixtyfour/redrogue/commit/9ba706d6) | **Trapping moves:** yours now check their own type against the target. They no longer hold a target they cannot damage (Wrap on a Ghost), and no longer fail because of the target's own move |
| 2026-11-24 | [`9ba706d6`](https://github.com/JSsixtyfour/redrogue/commit/9ba706d6) | **A trainer's burned or paralyzed Pokémon** keeps its Attack or Speed drop when sent back in. Rest on one no longer leaves it at 2x Attack or 4x Speed |
| 2026-11-24 | [`9ba706d6`](https://github.com/JSsixtyfour/redrogue/commit/9ba706d6) | **Transform:** the enemy AI knows a transformed Pokémon's copied moves, and using one no longer reveals one of its real moves |
| 2026-11-24 | [`464fa595`](https://github.com/JSsixtyfour/redrogue/commit/464fa595) | **KO Defiance** on a sleeping Pokémon no longer lets it use a move it never chose (a fainted teammate's, or a crash on turn 1) |
| 2026-11-24 | [`06ef9bbc`](https://github.com/JSsixtyfour/redrogue/commit/06ef9bbc) | **Bide:** with 5 or 6 Pokémon, opening the party menu while an enemy stored energy made Bide unleash about 41,000 damage (present since 2026-05-11). Fixed |
| 2026-11-24 | [`06ef9bbc`](https://github.com/JSsixtyfour/redrogue/commit/06ef9bbc) | **Bide** counts each hit as it lands. **Counter** no longer reaches back to an earlier round, a switch-in, a confusion self-hit, a Jump Kick crash, or a Wrap you switched out of |
| 2026-11-20 | [`e4e644c6`](https://github.com/JSsixtyfour/redrogue/commit/e4e644c6) | Sleep Clause warning in the move menu |
| 2026-11-05 | [`e24a9056`](https://github.com/JSsixtyfour/redrogue/commit/e24a9056) | Frozen Pokémon pick a move, fixes a crash |
| 2026-10-22 | [`fc49fb9a`](https://github.com/JSsixtyfour/redrogue/commit/fc49fb9a) | Enemy decides before your menu, switches go before moves |
| 2026-10-20 | [`185d71e9`](https://github.com/JSsixtyfour/redrogue/commit/185d71e9), [`8e4c90dd`](https://github.com/JSsixtyfour/redrogue/commit/8e4c90dd) | Enemies spend PP. Transform fails on a transformed Pokémon |
| 2026-10-19 | [`7bd2ea4b`](https://github.com/JSsixtyfour/redrogue/commit/7bd2ea4b) | Substitute: self-damage, exact damage, drain healing, No Guard rules |
| 2026-10-16 | [`7d6f8ed6`](https://github.com/JSsixtyfour/redrogue/commit/7d6f8ed6) | Struggle, Rest, Rage/Thrash accuracy, Disable, Haze, Explosion and recoil through Substitute |
| 2026-10-15 | [`fdd77b7c`](https://github.com/JSsixtyfour/redrogue/commit/fdd77b7c) | Sleep Clause |
| 2026-10-09 | [`3f1d22e3`](https://github.com/JSsixtyfour/redrogue/commit/3f1d22e3) | Trainers no longer use items |
| 2026-09-28 | [`1e94adf8`](https://github.com/JSsixtyfour/redrogue/commit/1e94adf8), [`3ab01ff1`](https://github.com/JSsixtyfour/redrogue/commit/3ab01ff1) | Ghost beats Psychic. Dual-type effectiveness combined |
| 2026-09-27 | [`b63f0277`](https://github.com/JSsixtyfour/redrogue/commit/b63f0277) | Multi-hit moves continue through a broken Substitute |
| 2026-09-02 | [`f8d93201`](https://github.com/JSsixtyfour/redrogue/commit/f8d93201) | Badge boosts replaced by earned boosts |
| 2026-09-01 | [`cd105f64`](https://github.com/JSsixtyfour/redrogue/commit/cd105f64) | Stat-lowering moves no longer stack burn/paralysis penalties |
| 2026-08-25 | [`52ce8b22`](https://github.com/JSsixtyfour/redrogue/commit/52ce8b22) | Substitute blocks Thunder Wave |
| 2026-08-20 | [`8f5fb4dd`](https://github.com/JSsixtyfour/redrogue/commit/8f5fb4dd) | Focus Energy, badge boost stacking, enemy 25% stat-move miss removed |
| 2026-08-18 | [`b5b98483`](https://github.com/JSsixtyfour/redrogue/commit/b5b98483), [`12ac6627`](https://github.com/JSsixtyfour/redrogue/commit/12ac6627), [`230e5a24`](https://github.com/JSsixtyfour/redrogue/commit/230e5a24) | Accuracy, Struggle typeless, healing moves, Substitute vs sleep/Leech Seed/confusion, 999 cap, trapping immunity, and other Shin Pokémon Red fixes |
