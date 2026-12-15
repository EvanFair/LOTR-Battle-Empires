# Handoff: where the project stands (15 Dec 2026)

Read this first if you are a new developer or agent picking up LOTR Battle Empires.

## What the game is
- A Godot **4.3** (GDScript) Lord of the Rings MOBA + RTS hybrid.
- **3v3.** Each team is one faction (Gondor, Rohan, Mordor or Isengard) and shares one city. Each player controls one of the faction's 3 heroes.
- **One shared currency, "Supplies".** Villagers gather automatically. Heroes earn most of the income: last hits, monster lairs, forgotten towers.
- **Armies** are squads ("hordes", in the Battle for Middle-earth style) that you select and command.
- **Win** by destroying the enemy Town Center.
- **Design docs:** `docs/DESIGN_v3.txt` (the current game), `docs/BUILD_PLAN_v4.txt` (the plan being built now), `docs/CONTROLS.md`, `docs/DEV_NOTES.md` (commands, conventions, key files).
- **Owner decisions** for v4:
  - hero max level 13, ultimate at levels 6 and 11
  - city buildings on fixed plots (walls stay free-placed)
  - a team spellbook
  - 6 item slots
  - the selection panel replaces the centre of the hero panel while armies are selected
  - personal use only, so Battle for Middle-earth assets may be used
  - no "army cards"

## Repository
- GitHub: `EvanFair/LOTR-Battle-Empires` (public). Default branch `main`.
- **Every push to `main` publishes a Windows exe release** (`.github/workflows/build.yml`). Only merge tested work into `main`.
- `.github/workflows/tests.yml` runs on every push to every branch.

| Branch | State |
|---|---|
| `main` (1805314) | Last released, tested build: v3 game, plus tests rewritten for 3v3 (M0). CI green. |
| `dev` (7e16df3) | Integration branch. `main` + M5 armies + the unfinished M1/M3 work from the WIP branch. CI green. |
| `agent/hud` (cb13dfa) | `dev` + small tooltip fixes for the HUD. CI **red** (HUD unfinished). |
| `wip/m1-m3-hud-engine` (4f58735) | Old snapshot of the unfinished M1/M3 work; already contained in `dev`. Can be deleted. |

## Milestones (from docs/BUILD_PLAN_v4.txt, Part H)
| # | Milestone | Status |
|---|---|---|
| M0 | CI green for 3v3 (RulesTest, LanTest, second bot match) | **Done** (on `main`) |
| M1 | Combat engine: Stats, Status, BuffManager, damage pipeline, crowd-control rules | **Partly done.** Code in `source/lotr/combat/` and `tests/auto/CombatTest.gd`; existing units only partly migrated. |
| M2 | Spells and missiles: Spell base class, dodgeable skillshots and telegraphs, attack windup and kiting | Not started |
| M3 | HUD part 1: League-style champion panel, over-head bars, tooltips, cursors, theme and fonts | **Partly done.** Code in `source/lotr/hud/widgets/`, `LotrHud.gd` refactor mid-way, art in `assets/art/ui`, fonts in `assets/fonts`. |
| M4 | HUD part 2: minimap bottom right, team frames, scoreboard + Tab, kill feed | Not started |
| M5 | Armies the BFME way: hordes, banners, formations, stances, ranks, reinforce, selection panel, control groups | **Done** (on `dev`). Agent-reported tests: ArmyTest 45/45, RulesTest 76/76, CombatTest 94/94, BotMatch and LAN pass; CI green on `dev`. |
| M6 | The 12 hero kits from plan Part D (passives, recasts, leadership auras, combo hordes) | Done: leadership auras, 12 passives, all Q/W/E/R kit abilities, summon extras, combo hordes. Small extras left: Uglúk's pillar, Faramir's sword cleave, charge-only Rohirrim, Éomer's cavalry following his charge |
| M7 | Items (6 slots, build trees) and the shop window | Done (dev). Items live: ItemData replaces the v3 items; components credited and consumed; Undo; recommended build first in the shop; bots follow builds. Not done: shop only at the Town Center (ItemData.SHOP_WHERE; shop still works anywhere), LAN clients do not see Palantir wards in their fog (host only). |
| M8 | Objectives (lair buffs, troll pits, boss chain), match flow numbers, build plots, Kingdom panel | Done (dev): match flow numbers, lair buffs, troll team buff, boss chain, city tower order, fixed build plots, forgotten-tower outposts, Kingdom panel with plot ring menu. Not done: outposts on lairs. |
| M9 | Team powers spellbook | Not started |
| M10 | Battle for Middle-earth asset import (.big, INI, W3D to glTF, portraits, audio) | **Blocked:** the owner has not uploaded the BFME mod files yet. |
| M11 | Bots learn everything, LAN pass, balance | Not started |

The data tables are done: `source/lotr/data/HeroKits.gd`, `ItemData.gd`, `PowerData.gd` and `ObjectiveData.gd` (plan Parts C5, C7, D and E; numbers from omoba-bevy). M6-M9 wire them in.

## Suggested next steps
1. Check out `dev`. Finish M1: migrate every unit to Stats / Status / BuffManager, give heroes `buff_list()`, and replicate buffs. Keep CombatTest and RulesTest green.
2. Finish M3 from `agent/hud`: merge `dev` into it, make `LotrHud.gd` parse and run, then check screenshots. `tests/auto/HudShot.tscn` and `V3Shot.tscn` render with xvfb.
3. M2, then M4, then M6-M9, then M11.
4. Merge into `main` only when all CI jobs are green and the screenshots look right.

## Setting up a machine
```bash
git clone https://github.com/EvanFair/LOTR-Battle-Empires.git && cd LOTR-Battle-Empires
git checkout dev
# Godot 4.3 (CI uses the same build)
curl -sSL -o godot.zip https://github.com/godotengine/godot/releases/download/4.3-stable/Godot_v4.3-stable_linux.x86_64.zip
unzip -q godot.zip && G=$PWD/Godot_v4.3-stable_linux.x86_64
$G --headless --path . --import || true; $G --headless --path . --import
# tests (run the .tscn, not the .gd, so autoloads load)
timeout 900 $G --headless --fixed-fps 60 --path . res://tests/auto/RulesTest.tscn
timeout 600 $G --headless --fixed-fps 60 --path . res://tests/auto/CombatTest.tscn
timeout 600 $G --headless --fixed-fps 60 --path . res://tests/auto/ArmyTest.tscn
timeout 600 $G --headless --fixed-fps 60 --path . res://tests/auto/BotMatchTest.tscn -- --minutes=6
# screenshots (needs xvfb)
xvfb-run -a $G --rendering-driver opengl3 --resolution 1600x900 --path . res://tests/auto/V3Shot.tscn -- --out=/tmp/v3
```
- `docs/DEV_NOTES.md` has the full command list and the noise to ignore. Godot is wrapped for CI in `.github/workflows/tests.yml`.
- Do not use `pkill -f` to stop Godot in agent shells; it kills the shell itself.
- On Windows, any Godot 4.3 editor opens the project.

## Reference material used for v4 (not in the repo)
- League-of-Jinx (Godot League of Legends port, no licence): https://github.com/DaughterOfZaun/League-of-Jinx (commit 4943358). Patterns for stats, buffs, spells, missiles and HUD widgets in `engine/`.
- omoba-bevy (MOBA, art CC-BY/CC0, code AGPL/MPL): https://github.com/o-moba/omoba-bevy. Hero kits, numbers and items in `shared/assets/catalog/*.json`.
- OpenSAGE (BFME engine data tables and INI parser): https://github.com/OpenSAGE/OpenSAGE. Blender W3D importer: https://github.com/OpenSAGE/OpenSAGE.BlenderPlugin.
- Art source zips are GitHub releases on this repo: `assets` (media.zip, Nano Banana art), `People-assets` (People.zip), `world-assets` (Low.Polly.Stuff.zip).
  - `tools/art/import_media.py` and `tools/art/import_ui.py` turn media.zip into `assets/art`.
  - Download with `gh api -H "Accept: application/octet-stream" repos/EvanFair/LOTR-Battle-Empires/releases/assets/<id>`.
