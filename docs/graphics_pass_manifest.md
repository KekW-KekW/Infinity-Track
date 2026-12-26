# Graphics Pass manifest

Order: regular, then shop/mystery, then boss. Two cars per thread (pair number = thread). Tick a box when that addition is done for the car; add notes (tier, limits, skipped + why) after the line.
Additions: [N]oise displacement, [P]rocedural modeling, [F]oliage/scatter, [M]PBR, [S]hadows+SSAO, [W]ater, [V]olumetric light, [E]missive, [A]mbient particles, [G]low+grade, [X]enemies/NPCs.
Already done earlier (skip): horse_car_1, kart_car_1 (surface_detail_kit.gd).

Shared files (do NOT edit in parallel threads, only additive functions in the kit): scripts/graphics_kit/graphics_kit.gd, scripts/surface_detail_kit.gd, docs/graphics_pass_manifest.md (edit only your own two lines).

## Regular cars

- [ ] **jungle_car_1** (pair 1) - Biodome Forest (Earth), Forest Monster miniboss | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **ocean_car_1** (pair 1) - Flooded ocean car, techno sharks/eels | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **mirror_car_1** (pair 2) - Mirror car | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **treasure_car_1** (pair 2) - Treasure car | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **casino_car_1** (pair 3) - Casino | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **ikea_car_1** (pair 3) - IKEA store | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **asylum_car_1** (pair 4) - Undead Asylum arena (first visit) | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **mario_car_1** (pair 4) - Warp Pipe side-scroller | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **hivemind_car_1** (pair 5) - Hivemind | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **cat_car_1** (pair 5) - Cat car | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **blocky_car_1** (pair 6) - Blocky / voxel car | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **lava_car_1** (pair 6) - Lava | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **cryo_car_1** (pair 7) - Cryo | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **gravity_car_1** (pair 7) - Gravity | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **backrooms_car_1** (pair 8) - Backrooms | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **doom_car_1** (pair 8) - Doom-style shooter | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **red_light_car_1** (pair 9) - Red Light | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **western_car_1** (pair 9) - Deadwood Terminal saloon | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **wildgrass_car_1** (pair 10) - Wildgrass creature gauntlet | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **woods_car_1** (pair 10) - Woods hunting car | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X

## Shop / mystery cars

- [ ] **shop_car_1** (pair 11) - Station Shop / General Store | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **armory_car_1** (pair 11) - Armory shop | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **magic_shop_car_1** (pair 12) - Magic Shop | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **ritual_car_1** (pair 12) - Ritual Room (Mystery) | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X

## Boss cars

- [x] **reactor_car_1** (pair 13) - Reactor / Surge | [-]N [-]P [-]F [x]M [x]S [-]W [x]V [x]E [x]A [x]G [x]X  (tier 2; hall already had dense procedural detail, so N/P/F skipped, no water; added PBR dress_meshes, PSSM soft shadows+SSAO, volumetric fog + god rays, teal/amber grade, bloom cap 6, core fake glow, dust+ember motes, boss armor PBR+rim+sparks; compile-checked only, not rendered)
- [x] **island_car_1** (pair 13) - Pirate Captain | [-]N [-]P [-]F [x]M [x]S [-]W [-]V [-]E [x]A [x]G [x]X  (tier 2; car already has its own sea shader, terrain, flora, props: kept; added grade, shadows+SSAO via apply_world, PBR dress_meshes, sun motes + sea spray, crew/crab/serpent/captain PBR+rim; no volumetric fog on open sea; compile-checked only, not rendered)
- [ ] **frost_car_1** (pair 14) - Lord of Snow | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **conductor_car_1** (pair 14) - Conductor / Cindermaw | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **knight_car_1** (pair 15) - Black Knight Hall | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **lost_city_car_1** (pair 15) - Lost City / Mutant | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **fishing_car_1** (pair 16) - Techno-Angler | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **kaiju_car_1** (pair 16) - Kaiju IKAZURON | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **asylum_return_car_1** (pair 17) - Undead Demon | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **broken_car_1** (pair 17) - Abominable Snowman | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
- [ ] **you_boss_car_1** (pair 18) - You (mirror boss) | [ ]N [ ]P [ ]F [ ]M [ ]S [ ]W [ ]V [ ]E [ ]A [ ]G [ ]X
