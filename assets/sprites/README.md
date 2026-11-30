# Sprite sheets

Rendered from the web game's own drawing code by `tools/sprite_export/export_sprites.js`,
so the Godot version starts out looking the same. They're yours to edit or replace.

- Each `.png` is a grid of equal cells (2 sprite pixels per game pixel). Edit freely,
  but keep the grid: cell size, columns and the anchor point are in the matching `.json`.
- The **anchor** (`anchor_x`, `anchor_y`, from each cell's top-left) is the point the sprite
  stands on, normally the centre of its map tile at water level. Draw new art so its feet,
  base or trunk sit on that point and it will line up in game.
- Each `.json` also has a `note` explaining that sheet's frame names, and some frames carry
  extra data (bite alarm light positions, a bivvy's offset from its swim).
- Re-running the exporter overwrites these files, so once you start hand-editing a sheet,
  stop re-exporting it (or export to another folder and copy across what you need).

| Sheet | What's in it |
|---|---|
| terrain | grass (4 shades × normal, dry, fresh spring, autumn leaves, frost, snow), gravel, path, water at 10 depths |
| trees | oak, birch, willow, pine, hawthorn × 8 season looks; the hut (with and without snow) |
| swims_and_anglers | swim platforms × 8 directions (and snow); carp and float anglers × 8 directions × summer/winter × 6 looks; carp rods with the angler inside a bivvy |
| bivvies | bivvies × 8 directions × day, night, snow, snow at night |
| cars | van, pickup, estate, hatchback × red, blue, white, black × facing front/back |
| lake_objects | reeds, aerator (off, and an 8-frame running animation), fence pieces for each side in every state, otter, poacher × 8 directions, CCTV, gate |
| fish_shadows | top-down shadows for all 7 species × 9 tail positions |
| wildlife_and_effects | mallard drake, hen and swan (swimming, 8 flying frames), leaping carp, happy/sad bubbles |
| effects | soft glow, bite alarm light, water ripples, drops, bird shadow and marker ring, all white and tinted in game (made by `tools/sprite_export/make_effects.gd`) |
| torch_beam | a poacher's torch beam (made by the same script) |
