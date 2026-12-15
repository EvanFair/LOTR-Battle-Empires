# Developer notes (for contributors and coding agents)

## Project
- **What:** LOTR Battle Empires, a Godot **4.3** (GDScript only) LOTR MOBA+RTS hybrid: 3v3, one shared city per team, one "Supplies" currency, heroes with QWER abilities, squads, villagers.
- **Repo:** your current working directory is a git worktree of the repo on its own branch. Work ONLY there (relative paths). Commit to your branch as you go (`git add -A && git commit`); never push, never switch branch, never touch other worktrees. The overseer merges branches into `dev`, then `main`.
- **First step in a fresh worktree:** `$G --headless --path . --import` twice (the `.godot` cache is not in git; the first pass prints errors).
- **Docs:** docs/BUILD_PLAN_v4.txt (the current plan, milestones M0–M11), docs/DESIGN_v3.txt, docs/CONTROLS.md.
- **Base project:** lampe-games/godot-open-rts under source/match (navigation, fog of war, minimap, camera). Our code is in source/lotr.

## Key files
| Path | Holds |
|---|---|
| `source/lotr/GameData.gd` | All data: factions, heroes (abilities with ranks), buildings, units, items, creatures, ages, costs. Autoload `GameData`; `GameData.now()` is the game clock. |
| `source/lotr/data/` | v4 data tables, data only until their milestone wires them in: `HeroKits.gd` (12 kits from plan Part D: passives, Q/W/E/R, leadership auras, summons, combo hordes; M6), `ItemData.gd` (18 tiered items with recipes and component credit, 6 slots; M7), `ObjectiveData.gd` (lairs, troll, boss chain, respawn / kill-gold numbers; M8), `PowerData.gd` (10 team powers per faction in 3 tiers; M9). Numbers start from omoba-bevy, scaled to our pools. Checked by `_test_data_tables` in CombatTest. |
| `source/lotr/combat/Leadership.gd`, `Passives.gd` | M6. Leadership: every 0.5 s each living hero gives friendly troops within 12 m its `HeroKits` aura (buff `lead_<hero>`, best_* mods so two leaders of one stat do not stack). Passives: one permanent buff (key `passive`) per hero built from `HeroKits.KITS[hero].passive`, attached in `Hero._ready` and on respawn; Gothmog's souls are fed from `LotrUnit._handle_unit_death`. |
| `source/lotr/combat/spells/KitSpell.gd` | M6. Every v4 kit ability kind (lunge, parry, cone, charge, hook, seal, traps, fields...). `Hero.abilities()` now builds Q/W/E/R from `HeroKits.KITS` (adds `key`, `aim`, `spell_script`; summons get `unit_class`/`summon_name` from `HeroKits.SUMMONS`). Hits are worked out at cast time; zones are `KitSpell.Zone` nodes under the match. Tests that borrow a kit set `hero_key` (Hero.spell() rebuilds spells when it changes) and must reset `SpatialGrid._built_frame` after moving units in one frame. |
| `source/lotr/combat/ItemEffects.gd`, Hero items | M7. `GameData.ITEMS/ITEM_SLOTS/SHOP_ORDER` now alias `ItemData` (6 slots; v3 items are gone, Lembas and Athelas kept as tier-0 consumables). `Hero.buy_item` charges `ItemData.price_for` (owned components credited) and removes the parts; `undo_buy` (command `undo_buy`, 20 s, nothing changed since) refunds and returns parts. `_contribute_stats`: `*_mult` add their percent, `armor_add` is a reduction fraction (cap 60%), `ability_haste_mult` becomes haste points, item move speed capped at +30%. `ItemEffects.sync` keeps a hidden `item_on_hit` buff (Morgul Fang grievous); actives `reveal` (Phial: strips stealth, fears Shelob) and `far_sight` (Palantir: a `VisionWard` node in groups revealed_units + vision_wards, which UnitVisibilityHandler counts as a revealer). `use_item` takes an optional pos (HeroController sends the cursor). Bots: `BotBrain._shop` follows `ItemData.recommended`, buying parts first. |
| `source/lotr/combat/ObjectiveBuffs.gd`, boss chain | M8 part 1. Match flow from `ObjectiveData`: `GameData.hero_respawn_time()` is by match minute (5 s, +1.5 s/min after 2, cap 35); recall 7 s; hero kills pay in `Combat._reward_hero_kill` (300 minus 60 per victim death streak, min 150, +150 shutdown, 100 split among assisters; `Score` records the streaks in `victim.last_credit` before resetting them; `score.dstreak` counts deaths without a kill). Lairs: the hero who kills a lair's last creature gets Venom (spiders) or Frost (wargs) as an on-hit `LairBuff`; last hits on creatures heal 20%; leash 13 m. Troll pit fills at minute 1, respawns every 180 s, gives the team +15% damage for 90 s. Boss chain (`LotrMatch.boss`, `_boss_tick`): Fell Beast at 4:00 in `MapGen.boss_site()`, then Mûmak, then the Balrog (repeats), each 75 s after the last died; team buffs last 180 s; the Balrog also gives a free 5-troop horde at the winners' city. Boss health is the plan's number x2.9 (the troll's 2600 vs 900 kept for balance). Boss models are placeholders until M10. Tower order (part 2): `ObjectiveBuffs.guard_city` puts a hidden `tower_order` buff on each inner tower (guarded by its road's outer tower) and on the Town Center (guarded by the three inner towers; one down opens it); damage is cancelled while guarded and `Combat.closest_enemy` skips protected buildings (`Combat.is_protected`). Build plots (part 3): `MapGen.city_plots` gives two rings of fixed plots around each city, clear of the three roads and the starting house; `LotrMatch.city_plots` drops plots a starting resource sits on (cached). The seven city buildings in `MapGen.PLOT_BUILDINGS` must go on a free plot: `_cmd_build` snaps a click within 7 m (`PLOT_SNAP`) to the nearest free plot and otherwise refuses. Walls, towers and other buildings stay free-placed. The build ghost snaps to plots and gold discs show the free ones; bots pick a random free plot. Outposts (part 4): each forgotten tower has one outpost plot (`MapGen.outpost_plot`, 7 m off, clear of the roads); while a team holds the tower (`LotrMatch.outpost_plots`) its players can build one of the three `"outpost": true` buildings there: Forward Barracks (trains infantry), Healing Well (`_wells_tick`: 14 hp/s to allied heroes and troops within 9 m) or Supply Camp (+2 supplies per 2 s tick). All-bot cities build one on a free outpost plot (`BotBrain._outposts`). Lairs have no outpost plots yet. Outpost models are procedural placeholders. |
| `source/lotr/combat/SummonTraits.gd`, `Squadron.combine()` | M6. Summoned hordes get their `HeroKits.SUMMONS` extras (hp/speed mults, Army of the Dead fears troops it hits, rangers hide while still) in `HeroAbilities._summon` when the ability has `horde`. Combo hordes: command `squad_combo` {squads: [a, b]} merges two of your hordes of a `HeroKits.COMBOS` pair standing within 12 m (`Squadron.combo_check`); the selection panel shows Combine for two such hordes and bots merge them on their own. |
| `source/lotr/LotrMatch.gd` | Host match logic: players and team banks, spawning, commands (`CommandBus.register("type", _cmd_x)`), camps, forgotten towers, win check, income. |
| `source/lotr/LotrPlayer.gd` | Per player. `treasury()` is the team bank. `supplies`, `has_resources`, `subtract_resources`, `log_spend`; `age` and `upgrades` are shared through the bank. |
| `source/lotr/Combat.gd` | `deal_damage(src, target, amount, type, source_kind, tags)` pipeline, `heal`, `shield`, assist credit (`assists_for`), kill rewards, target priority (`pick_target`). |
| `source/lotr/combat/` | v4 plan A1-A5. `Stats.gd` (layers, armour maths), `Status.gd` (flags), `Buff.gd` + `BuffSlot.gd` + `BuffManager.gd` (add types, crowd-control rules, shields), `DamageCtx.gd`, and one script per reusable buff in `buffs/`. Every unit has `unit.stats`, `unit.status`, `unit.bm`. Apply a buff: `target.bm.add(StunBuff.new(1.2), source)`; read a stat: `unit.stats.armour`; check state: `unit.status.can_cast`. The old fields (`armor`, `speed_mult`, `damage_mult`, `stunned_until`, `rooted_until`, `buffs`, `apply_buff`, `is_stunned`, `is_rooted`) are gone; data-table buffs go through `StatModBuff.from_data(stat, mult, duration)`. `hp_max`, `attack_damage` (before multipliers) and `attack_range` are still mirrored from Stats for the base RTS code. Tests: `tests/auto/CombatTest.tscn`. |
| `source/lotr/HeroAbilities.gd` | Generic ability effects (strike, nova, skillshot, ...), called by the Spell kind classes. |
| `source/lotr/combat/Spell.gd` + `combat/spells/` | A6 Spell base class (windup, channel, recasts, charges, toggles) and one class per ability kind. Hero scripts go in `spells/<hero_key>/<KEY>.gd` (M6). |
| `source/lotr/units/` | `LotrUnit.gd` (base: hp, buffs, attacks, stun/root), `Hero.gd`, `Troop.gd`, `Villager.gd`, `Creature.gd`, `Building.gd`, `UnitFactory.gd` (builds nodes/models). |
| `source/lotr/Squadron.gd` | Squads (hordes): orders, follow, march, formation slots around a banner anchor, stance, XP/rank, reinforce. `source/lotr/Formations.gd` holds the horde rules (tables in `GameData.FORMATIONS/STANCES/RANK_*`); `Formations.contribute` is the single place that turns formation/stance/rank into Stats. Commands: `squad_formation`, `squad_stance`, `squad_reinforce`. Test: `tests/auto/ArmyTest.tscn`. |
| `source/lotr/HeroController.gd` | Local input: keys, selection box, casting, placement. |
| `source/lotr/hud/widgets/SelectionPanel.gd` | Selection panel (horde / several hordes / building) + `HordeBubbles.gd`; self-driving, attached by one hook block in LotrHud. |
| `source/lotr/hud/LotrHud.gd` | The whole in-match HUD (code-built Controls). `Indicators.gd` holds ground rings and aim shapes. |
| `source/lotr/net/Replicator.gd` | LAN: host-authoritative snapshots. The fast packet is a PackedByteArray of 12 bytes per unit; the slow state is a dict at 2 Hz. |
| `source/lotr/BotBrain.gd` | Bots plus the team Steward. |
| `source/lotr/art/Art.gd` | Models. Soldiers use the low-poly Quaternius mannequin (`Art.mannequin`); heroes are still KayKit. |
| `source/lotr/art/Icons.gd` | Icons: `Icons.art(group, key)` reads `assets/art/<group>/<key>.png` and returns null if missing. `Icons.ability(dict)` and `Icons.item(key)` are the specific lookups. |
| `assets/art/` | Nano Banana art: portraits, abilities, items, resources, buildings, emblems, keyart. |

## Commands
- **Godot binary:** `/home/user/tools/Godot_v4.3-stable_linux.x86_64` (written `$G` below).
- **Import new assets:** `$G --headless --path . --import`
- **Parse-check one script:** `$G --headless --path . --check-only -s path.gd`. "Identifier not found: GameData" and similar autoload errors are expected there; only real parse errors matter.
- **Tests:** run the .tscn, not the .gd, so autoloads load.
  - `timeout 600 $G --headless --fixed-fps 60 --path . res://tests/auto/BotMatchTest.tscn -- --minutes=6` (3v3 bots; RESULT: PASS/FAIL)
  - `res://tests/auto/RulesTest.tscn` (rules)
  - `res://tests/auto/CombatTest.tscn` (stats, buffs, damage pipeline, crowd control; RESULT: PASS/FAIL)
  - `res://tests/auto/LanTest.tscn -- --role=host|client --seconds=30` (run both at once; see `.github/workflows/tests.yml`)
- **Screenshots** need xvfb and GL: `xvfb-run -a $G --rendering-driver opengl3 --resolution 1600x900 --path . res://tests/auto/V3Shot.tscn -- --out=/some/dir`
- **Noise to ignore:** headless runs print shader errors "Unknown character #35" (pre-existing fog shaders), "Parameter m is null" and RID leak messages at exit.
- **Killing a stuck Godot:** never use `pkill -f` (it kills your own shell). Use `for p in /proc/[0-9]*; do c=$(cat $p/comm 2>/dev/null); case "$c" in Godot*) kill ${p#/proc/};; esac; done`
- **CI:** `.github/workflows/tests.yml` runs BotMatch (two seeds, 3v3), Rules, then LAN.

## Conventions
- GDScript, tabs, no static typing required; match the surrounding style and comment density.
- Godot **4.3** only:
  - no typed dictionaries `Dictionary[K,V]`
  - no `@export_tool_button`
  - no `.uid` files
  - multi-line lambdas inside a call's parentheses don't parse, so use a helper func
- The host is authoritative: gameplay changes happen on the host, and clients get state through Replicator. Check `is_host()` / `puppet` where the surrounding code does.
- Keep gameplay data in GameData tables, not hard-coded in logic.
- **Reference repos** (read-only, for copying patterns or code) are under `/tmp/claude-0/-home-user/11830cd4-db11-509f-ba13-bf47ce1014e3/scratchpad/refs/`:
  - `loj/`: League-of-Jinx, Godot 4.4 LoL port. Remove typed dicts when copying.
  - `omoba/`: omoba-bevy, Rust; hero and item design numbers.
  - `os/`: OpenSAGE parts.
  - `bp/`: the OpenSAGE Blender W3D plugin.
