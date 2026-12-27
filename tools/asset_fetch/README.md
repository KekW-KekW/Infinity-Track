# asset_fetch

Pulls free assets/sounds into a staging folder (default `D:\Anti Project\Asset Packs\<source>\`) and records license + source URL in `manifest.json` there. Python 3 stdlib only. Nothing is copied into the game; import files into Godot yourself.

    python tools/asset_fetch/asset_fetch.py sources
    python tools/asset_fetch/asset_fetch.py search polyhaven rusty metal --type texture
    python tools/asset_fetch/asset_fetch.py get polyhaven rusty_metal_02 --res 2k
    python tools/asset_fetch/asset_fetch.py search ambientcg train --type model
    python tools/asset_fetch/asset_fetch.py get ambientcg Metal064
    python tools/asset_fetch/asset_fetch.py search sketchfab locomotive --cc0-only
    python tools/asset_fetch/asset_fetch.py get sketchfab <uid>          # needs SKETCHFAB_TOKEN
    python tools/asset_fetch/asset_fetch.py search freesound steam hiss  # needs FREESOUND_API_KEY, CC0 only
    python tools/asset_fetch/asset_fetch.py url quaternius <zip-link> --license CC0
    python tools/asset_fetch/asset_fetch.py manifest

| Source | Access | License |
|---|---|---|
| polyhaven, ambientcg | API, no key | CC0 |
| sketchfab | search free; download needs your API token | per model (CC0 filter with --cc0-only; CC-BY needs credit) |
| freesound | free API key (https://freesound.org/apiv2/apply); HQ mp3 previews | CC0 filter |
| kenney, opengameart | scraped, best effort | CC0 / per page |
| quaternius, sonniss, pixabay, incompetech | `url` mode with a link you copy | CC0 / Pixabay license / Sonniss royalty-free / CC-BY (credit needed) |

Keys: environment variables or `tools/asset_fetch/keys.json` (git-ignored), e.g. `{"FREESOUND_API_KEY": "...", "SKETCHFAB_TOKEN": "..."}`. Never store passwords. Entries needing credit get `attribution_required: true` in the manifest. Override the staging folder with `ASSET_ROOT`.
