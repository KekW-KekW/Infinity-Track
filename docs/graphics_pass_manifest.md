# Graphics Pass manifest

Order: regular, then shop/mystery, then boss. Two cars per thread (pair number = thread). Tick a box when that addition is done for the car; add notes (tier, limits, skipped + why) after the line.
Additions: [N]oise displacement, [P]rocedural modeling, [F]oliage/scatter, [M]PBR, [S]hadows+SSAO, [W]ater, [V]olumetric light, [E]missive, [A]mbient particles, [G]low+grade, [X]enemies/NPCs.
Already done earlier (skip): horse_car_1, kart_car_1 (surface_detail_kit.gd).

Shared files (do NOT edit in parallel threads, only additive functions in the kit): scripts/graphics_kit/graphics_kit.gd, scripts/surface_detail_kit.gd, docs/graphics_pass_manifest.md (edit only your own two lines).

## Regular cars

- [x] **jungle_car_1** (pair 1) - Biodome Forest (Earth), Forest Monster miniboss | [ ]N [x]P [x]F [x]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X  (tier 2; N skipped: ground must match collision; W skipped: stream keeps its existing water shader; F = short sway grass + rocks via MultiMesh; exposure/glow/emission exports tuned down to tame the glow cluster; plant enemies get PBR/rim/spores)
- [x] **ocean_car_1** (pair 1) - Flooded ocean car, techno sharks/eels | [ ]N [x]P [x]F [x]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X  (tier 2; N skipped: seabed must match collision; W skipped: no surface water; F = seabed grass/kelp/pebbles; exposure 1.55, emission 1.7, glow 0.95, sun comp 1.45 retuned to match the before still; sharks/eels get PBR/rim/bubbles)
- [ ] **mirror_car_1** (pair 2) - Mirror car | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **treasure_car_1** (pair 2) - Treasure car | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [x] **casino_car_1** (pair 3) - Casino | [ ]N [x]P [x]F [x]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X  (tier 2; N skipped: plush carpet/wood floor is flat and collision-matched; W skipped: no water; F = scattered dropped chips/cards; X = NPC/dealer PBR+rim via apply_enemy_look; fake_glow not added, neon already has its own lights)
- [x] **ikea_car_1** (pair 3) - IKEA store | [ ]N [x]P [x]F [x]M [x]S [ ]W [x]V [ ]E [x]A [x]G [x]X  (tier 2; N skipped: polished concrete floor must match collision; W skipped: no water, slush decals only; E skipped: lamps/signs already emissive; F = slush + cardboard scrap scatter; bump kept gentle via normal_bump_strength 0.3; mannequins get enemy_cloth look)
- [x] **asylum_car_1** (pair 4) - Undead Asylum arena (first visit) | [x]N [x]P [x]F [x]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X
  - tier 2; ash drifts (noise displaced), weeds/moss/rock MultiMesh, volumetric haze + god rays, ACES grade, dust+ember motes, torch embers, enemy PBR/rim; first-visit arena only, return-visit boss car not touched; water skipped (dry)
- [x] **mario_car_1** (pair 4) - Warp Pipe side-scroller | [ ]N [ ]P [ ]F [x]M [ ]S [ ]W [x]V [x]E [x]A [x]G [x]X
  - tier 2; flat unshaded pixel art kept (linear tonemap, no ACES/SSAO/PBR/displacement on tiles by design); bloom on over-bright neon + gate fields, synthwave LUT grade, coloured fake lights on 3D models, additive lamp halos + shaft cards, data motes/sparks, flytrap PBR/rim; Rail Crawlers are pixel sprites, unchanged; noise/procedural/foliage/water skipped (flat pixel art)
- [ ] **hivemind_car_1** (pair 5) - Hivemind | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **cat_car_1** (pair 5) - Cat car | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [x] **blocky_car_1** (pair 6) - Blocky / voxel car | [ ]N [ ]P [x]F [ ]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X  -- tier 2. Skipped N/P/M on purpose: voxel pixel textures stay crisp (normal maps/displacement would blur the blocky look). W: stream untouched. Added: amber/teal grade, Forward+ lantern light shafts (volumetric fog 0.012), dust motes, forge sparks, grass tufts on earth banks (MultiMesh, raycast to floor), shadowed lights capped to 4, rim/PBR/accents on every mob. Cloud-rendered only (Vulkan lavapipe).
- [x] **lava_car_1** (pair 6) - Lava | [ ]N [x]P [x]F [ ]M [x]S [x]W [x]V [x]E [x]A [x]G [x]X  -- tier 2. Lava/rock/steel already had custom shaders (lava is the water-shader equivalent, kept; no N/M duplicate). Added: ember grade with bloom cap, soot ash + heat motes, obsidian shards + glowing clinker on platform tops (MultiMesh, no collision), shadowed lights capped, rim/PBR/ember accents on frogs, brutes, fiends. Cloud-rendered only.
- [ ] **cryo_car_1** (pair 7) - Cryo | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **gravity_car_1** (pair 7) - Gravity | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **backrooms_car_1** (pair 8) - Backrooms | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **doom_car_1** (pair 8) - Doom-style shooter | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [x] **red_light_car_1** (pair 9) - Red Light | [ ]N [x]P [x]F [x]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X -- tier 2: haze + sun/skylight god-rays, per-car grade, PBR by class, pebble + dry-tuft MultiMesh scatter, dust motes, enemy/NPC look via apply_enemy_look (red light also doll fake glow). Skipped: N and W (no water; floors are collision planes, no displacement). Known: far-end haze in western, check telegraph readability at range.
- [x] **western_car_1** (pair 9) - Deadwood Terminal saloon | [ ]N [x]P [x]F [x]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X -- tier 2: haze + sun/skylight god-rays, per-car grade, PBR by class, pebble + dry-tuft MultiMesh scatter, dust motes, enemy/NPC look via apply_enemy_look (red light also doll fake glow). Skipped: N and W (no water; floors are collision planes, no displacement). Known: far-end haze in western, check telegraph readability at range.
- [ ] **wildgrass_car_1** (pair 10) - Wildgrass creature gauntlet | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **woods_car_1** (pair 10) - Woods hunting car | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X

## Shop / mystery cars

- [ ] **shop_car_1** (pair 11) - Station Shop / General Store | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **armory_car_1** (pair 11) - Armory shop | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [x] **magic_shop_car_1** (pair 12) - Magic Shop | [ ]N [x]P [x]F [ ]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X | skipped: N water W (no suitable surface); pass tier 2, Forward+ only for haze/SSAO/SSS
- [x] **ritual_car_1** (pair 12) - Ritual Room (Mystery) | [ ]N [x]P [x]F [ ]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X | skipped: N water W (no suitable surface); pass tier 2, Forward+ only for haze/SSAO/SSS

## Boss cars

- [x] **reactor_car_1** (pair 13) - Reactor / Surge | [-]N [-]P [-]F [x]M [x]S [-]W [x]V [x]E [x]A [x]G [x]X  (tier 2; hall already had dense procedural detail, so N/P/F skipped, no water; added PBR dress_meshes, PSSM soft shadows+SSAO, volumetric fog + god rays, teal/amber grade, bloom cap 6, core fake glow, dust+ember motes, boss armor PBR+rim+sparks; compile-checked only, not rendered)
- [x] **island_car_1** (pair 13) - Pirate Captain | [-]N [-]P [-]F [x]M [x]S [-]W [-]V [-]E [x]A [x]G [x]X  (tier 2; car already has its own sea shader, terrain, flora, props: kept; added grade, shadows+SSAO via apply_world, PBR dress_meshes, sun motes + sea spray, crew/crab/serpent/captain PBR+rim; no volumetric fog on open sea; compile-checked only, not rendered)
- [x] **frost_car_1** (pair 14) - Lord of Snow | [ ]N [ ]P [x]F [ ]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X  -- tier 2. Added in frost_car_1.gd (_graphics_pass): ice-crystal MultiMesh scatter (clear of rune circle, dais, pillars, exit), thin volumetric fog + moon shafts, cold-teal grade + ACES/SSAO/PSSM via kit, frost motes, fake glow lights on rune circle and throne, enemy_flesh/enemy_armor looks with cyan rim on guard + boss. Skipped: N (floor is a collision-matched rune shader), P (hall already built from the mesh kit), M (hall uses custom frost shaders), W (no water). Cloud-rendered only; boss/guard models not present in the cloud test.
- [x] **conductor_car_1** (pair 14) - Conductor / Cindermaw | [ ]N [x]P [x]F [x]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X  -- tier 2. Added in conductor_car_1.gd (_graphics_pass): PBR upgrade of up to 60 shed materials, slag/rubble MultiMesh (off the rails, boss lanes and exit), warm amber grade + ACES/SSAO/PSSM via kit, ash flakes, light-shaft boost, shadowed-light cap, enemy_armor look with ember rim + sparse embers on Cindermaw. Skipped: N (floor collision), W (no water). Cloud-rendered only (cutscene off for stills).
- [ ] **knight_car_1** (pair 15) - Black Knight Hall | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **lost_city_car_1** (pair 15) - Lost City / Mutant | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [x] **fishing_car_1** (pair 16) - Techno-Angler | [ ]N [x]P [x]F [x]M [x]S [x]W [x]V [x]E [x]A [x]G [x]X  -- tier 2, scripts/fishing_graphics.gd. N: existing water shader already has chop, ground is boulder meshes (skipped). W: existing hangar_water shader kept (no refraction added). Cloud-rendered only; volumetric needs Forward+.
- [x] **kaiju_car_1** (pair 16) - Kaiju IKAZURON | [ ]N [x]P [x]F [x]M [x]S [ ]W [x]V [x]E [x]A [x]G [x]X  -- tier 2, scripts/kaiju_graphics.gd. City + kaiju are custom shaders already (M = street grit/bags + shaded hide shadows only). N/W skipped (flat asphalt must match collision; puddles already in street shader). Cloud-rendered only.
- [ ] **asylum_return_car_1** (pair 17) - Undead Demon | [x]N [x]P [x]F [x]M [x]S [x]W [x]V [x]E [x]A [x]G [x]X
  - Tier 2 (compile-checked only, not rendered). Return-visit hook in asylum_car_1._post_build; helper scripts/graphics_pass/asylum_return_graphics.gd: ACES/SSAO/PSSM, warm ash grade, thin volumetric haze + god rays (Forward+), PBR on hall + vault, ash/ember particles, Undead Demon PBR/rim/embers look. Skipped: noise displacement, procedural rubble/foliage scatter, water (floor collapses to cells, so props on it would float; no water in car).
- [ ] **broken_car_1** (pair 17) - Abominable Snowman | [x]N [x]P [x]F [x]M [x]S [x]W [x]V [x]E [x]A [x]G [x]X
  - Tier 2 (compile-checked only, not rendered). Hook in broken_car_1._post_build; helper scripts/graphics_pass/broken_car_graphics.gd: ACES/SSAO/PSSM, cold storm grade, existing frost haze tuned + god rays, PBR on hull meshes, instanced ice clumps (MultiMesh), ice glint particles, drones/zombies/Snowman PBR+rim+accents. Skipped: water (none), displacement (floor is collision-matched).
- [ ] **you_boss_car_1** (pair 18) - You (mirror boss) | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
