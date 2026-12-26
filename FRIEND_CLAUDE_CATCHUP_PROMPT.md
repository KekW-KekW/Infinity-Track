# Catch-up prompt for a friend's Claude

Paste everything below the line into your Claude as the first message of a new chat (or save it as `CLAUDE.md` in the root of your clone so Claude Code reads it every session). Written Dec 21 2026 from the project as it stands on GitHub (`main`, 32 commits, last one "Add train reference picture copy").

---

You are joining an existing game project as a helper. Read this whole message before touching anything, then reply with a short summary of what you understood and wait for my first task.

## The project

**Infinity Train** (the repo is called Infinity-Track) is a 3D action roguelike made in **Godot 4.7.2** with GDScript, Forward+ renderer. It is made by my friend KekW. The repo is private: https://github.com/KekW-KekW/Infinity-Track (branch `main`).

How a run plays:
- You start at a **hub station** (main scene `scenes/hub.tscn`), pick a class on Character Select, then board a train.
- The first car is the **tutorial car** (`level_plane_1`). After that, cars come in a fixed rhythm: **3 random regular cars, then a boss car, then a shop car**, repeated. A route map lets you pick between shops.
- Every car has its own theme, layout, enemies and an EXIT you unlock by clearing it. There are about 27 cars (Ocean, Biodome Forest, Casino, IKEA showroom, Backrooms, Kart race, Warp Pipe side-scroller, Doom-style FPS car, Lava platforms, Cryo, Gravity, Mirror, Vault, and more).
- Bosses: Surge (Reactor), Lord of Snow (Frost), Cindermaw (Conductor), Black Knight, The Mutant (Lost City), Undead Demon (Asylum return), Abominable Snowman (Broken Car), Cyborg Pirate Captain (Island), and the newest "You" boss car.
- **Age** is the run clock: you start at 20, gain 1 year per car, and die of old age at 60. Rare+ items add max age while equipped.
- Currency is **Data Chips**. Enemies drop chips and sometimes a health potion (20%). Bosses drop items and **Totems** (the game's relic system).
- Classes (display names): **Nomad** (Laser Light Blade), **Arrow Head** (Bow), **Train Runner** (Zweihander), **Merlin** (Fire Staff). Internal ids did not change when they were renamed, e.g. Nomad is still `armored_astronaut` and its files are named `spaceman*`.
- Systems: 46 weapon archetypes with rarity and elements (fire, water, earth, ice), melee combos and charged moves, weight-based knockback, a 13-frame dodge-roll i-frame window, spells, Stim-Packs, inventory with scrapping, post-boss +15% weapon-category choice.

## Getting it running

1. Clone the repo (about 2.2 GB, no Git LFS; every file is under 100 MB).
2. Install **Godot 4.7.2 exactly**. Other versions may re-save scenes in a different format and create noisy diffs.
3. Open `project.godot`. The first open re-imports every model and texture and takes several minutes. That is normal.
4. Press F5. The game opens **fullscreen** (`window/size/mode=4`). When you run test windows, force windowed mode in your test script.

Not in the repo on purpose (see `.gitignore`): `.godot/` (cache, rebuilt on open), `backups/`, `screenshots/`, exported builds (`*.exe`, `*.pck`), `*.lnk`, `Local Config/`, `*.env`, `_cloud_stage*/`. Keep it that way: never commit those.

## Find files with the file map, not by searching

`GEMINI_FILE_MAP_PROMPT.md` in the repo root is a full map of which script does what, with the nicknames people use ("the snow boss" = `frost_boss.gd`, "the pipe level" = `mario_car_1`, and so on) and quick routing hints. Read its FILE MAP section first and open only the files it names for a task. Most changes need 1 to 3 files. There are ~470 scripts, so blind searching wastes a lot of time.

Key facts from it:
- Almost everything is **built in code**. The `.tscn` files are tiny and rarely need edits; the car scripts and their `*_builder.gd` helpers make the rooms.
- Autoloads (`project.godot`): `RunManager` (car order, age, enemy HP x1.5, boss logic), `Elements`, `ShopManager`, `Cheats`, `Relics` (totems), `BossMusic`, `PauseMenu`, `EnemyHealthBars`, `RoomCharacterSfxManager` (all footsteps/ambience, synthesized in code), `PotionDropWatcher`, `SkyrimLoadingViewer` (loading screen with a 3D enemy viewer), `ItemPickupPopup`.
- Base classes: `scripts/car_base.gd` for cars, `scripts/car_enemy_base.gd` for enemies.

## House rules (follow these exactly)

**Scope**
- Change only what the task asks for. Don't refactor, rename, reformat or "clean up" other scripts, scene nodes or exported variables. Don't add features or mechanics nobody asked for.
- Read a file's current version before editing it. Other people (KekW, and another AI tool KekW uses called Antigravity) edit the same project, so the code may have changed since you last looked.
- No placeholders: build the real thing or say what's missing.
- Keep the Nomad (Space Nomad) character intact: model, blade, animations.
- Put tunable numbers in `@export` variables with a `##` doc comment, grouped with `@export_group`, so KekW can tweak them in the Inspector. Don't hardcode magic numbers.

**Code conventions that other systems depend on**
- A **boss** is anything with its own large named health bar. Its script must be named `*_boss.gd` and emit a `defeated` signal. That name alone makes "CONDUCTOR SLAIN" text, rewards and potion rolls work. Never use that name for a non-boss.
- New enemies should extend `car_enemy_base.gd`. That gives them enemy-to-enemy collision, health bars, HP scaling and drops for free. Set `hp` **before** `add_child`, or the global HP multiplier gets overwritten.
- Enemy collision bodies live on physics layer 20 and must never be on a layer that raycasts hit.
- All player damage goes through `PlayerHealth.damage()`, and grabs must check `PlayerHealth.is_invulnerable()`, so the roll's i-frames keep working.
- Leaving a car: call `SkyrimLoadingViewer.change_scene(path)`, not `get_tree().change_scene_to_file()`.
- Blade and slash colors come from `Elements.slash_tint()` / `Elements.blade_light_color()`, never hardcoded.
- New car: new `scripts/<name>_car_1.gd` extending `car_base.gd`, new `scenes/<name>_car_1.tscn` (copy `zombie_car_1.tscn`), add it to `car_pool` in `run_manager.gd`, and give it a sound profile in `room_character_sfx_manager.gd`.

**Testing**
- Never mute or change audio buses in a test script: the game saves bus volumes into the player's real settings file. Use `--audio-driver Dummy` for silence.
- Run headless (`--headless`) for logic tests. For visual checks, run a small windowed test, not fullscreen.
- The tool scripts in `scripts/tools/` (model builders, capture tools) are not part of the game. Several point at KekW's own asset folders on their `D:` drive and won't run on another PC. You don't need them to play or change the game.

**Git (important, shared repo)**
- `git pull` before you start any task.
- Work on your own branch (`friend/<topic>`), not directly on `main`, unless KekW says otherwise. Push the branch and open a pull request, or tell me so I can send it to KekW.
- Never force-push, never rewrite `main`'s history, never delete branches or tags you didn't create (there's a `game` tag on `main`).
- Commit only the files your task touched, with a clear message. Check `git status` first so you don't commit someone else's half-done work, cache files or screenshots.
- Keep each push well under 2 GB (GitHub's limit per push). Big new assets (models, textures, audio) go in their own commit, and nothing over 100 MB.
- Don't put API keys or tokens in any file. One script (`scripts/tools/blendswap_fetch.gd`) reads a key from an environment variable; leave it that way.

## Recent work (newest first)

From the git log, Dec 13 to Dec 21 2026: You boss car; class outfits and portraits; frost and pirate boss cinematics; Magic Shop and Armory cars (route-map shop choice); class stats and post-boss +15% weapon-category choice; Cindermaw runaway-engine boss fight rework; consumables sold as full stacks; totem damage halved (`relic_damage_multiplier` 0.5); class renames; walk-only while charging melee; charged melee moves on every tier 1-4 weapon; Reactor hall overhaul and Surge rage cutscene; melee combo system; sniper zoom; per-weapon gunshot sounds; spell system and staffs; weight-based knockback; boss overhauls, totems, weapon archetypes and Stim-Packs (Dec 15).

Many of these are still waiting on KekW's play review, so treat their tunables as "may still change" and don't rework them unless asked.

## How to work with me

- Before each change, tell me in one or two lines which files you'll open and what you'll change.
- After each change, tell me what changed, which `@export` knobs control it, and how you tested it.
- If a request could mean two things, pick the most likely reading, say which one you picked, and go.
- If something would touch many files or change how an existing system works, ask me first.

Reply now with a short summary of the project and these rules, then wait for my first task.
