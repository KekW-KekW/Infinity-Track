# Optional real recordings for the SFX system

Every game sound made by `scripts/room_character_sfx_manager.gd` (autoload `RoomCharacterSfxManager`) has a built-in
synthesized version (`scripts/sfx_synth.gd`), so **nothing in this folder is required**. Drop a recording here and it
replaces the built-in sound the next time a room loads. Music is not handled here and is never replaced.

Formats: `.ogg`, `.wav` or `.mp3` (let the Godot editor import them once). Add `_1` ... `_6` to the name for random
variants, e.g. `footstep_metal_1.ogg`, `footstep_metal_2.ogg`.

Lookup order (first folder that has the file wins):

1. `rooms/<room key>/`  - room key = the car's scene file name, e.g. `rooms/casino_car_1/`, `rooms/jungle_car_1/`, `rooms/hub/`
2. `characters/<character id>/` - e.g. `characters/armored_astronaut/` (Space Nomad)
3. `common/`

## File names

| Name | What it replaces |
|---|---|
| `ambience` | the room's whole ambience bed (only read from `rooms/<room key>/`; loops) |
| `footstep_<surface>` | footsteps on a surface: `metal`, `wood`, `stone`, `tile`, `carpet`, `grass`, `dirt`, `snow`, `sand`, `water`, `ice`, `glass` |
| `footstep` | every footstep that has no surface-specific file |
| `jump`, `land`, `roll`, `roll_water` | movement foley |
| `swim_stroke` | ocean car swim strokes |
| `sprint_start`, `oc_empty`, `oc_ready` | Over Charge sprint start, Over Charge emptied, Over Charge usable again |
| `hurt_armored`, `hurt_light`, `shield_hit` | player hit (armored / light characters), overshield hit |
| `heartbeat` | low-health loop (keep it one beat per second; it is sped up as health drops) |
| `death` | death foley (the "Hotel You Died" song still plays as before) |
| `rail_clack` | one wheel over a rail joint (played twice per jolt) |
| `exit_unlock`, `exit_lock`, `exit_go`, `room_enter` | EXIT gate opens / seals, walking out, arriving in a car |
| `chip_gain`, `chest_open`, `item_get` | Data Chips gained, chest opened, item picked up |
| `accent_<kind>` | a room accent, kinds: `drip`, `bubble`, `chain`, `metal_creak`, `wood_creak`, `chirp`, `insect_trill`, `rustle`, `spore_puff`, `chip_click`, `card_riffle`, `pa_chime`, `cart_squeak`, `joint_click`, `distant_clank`, `latch`, `groan`, `chitter`, `squelch`, `debris`, `ice_crack`, `hiss`, `steam_burst`, `arcade_bloop`, `warp_whoosh`, `wood_knock`, `flicker_buzz`, `gangway_clank`, `distant_steps`, `stone_echo`, `coin_chime`, `glass_ting`, `torch_flare` |

The Laser Light Blade sounds stay `songs/knife slash sound.mp3` and `songs/hit marker.mp3` (BladeSfx); the hub keeps
`songs/ocean sound.mp3`.
