# Board themes

One folder per theme, each with a `BoardTheme` resource (`<theme>_board_theme.tres`).
`Board3D` loads `default/default_board_theme.tres` unless `board_theme` is set.

The whole board is 3D: tiles, units, piles, player plates and the action strip buttons.
Only the panels (Spells/Log, Inspector/Builder, Hand/Other) and the pile drawers are 2D.
There are two views (corner button or V): top-down (default) and side.

## Adding a model

1. Export the piece from Blender as `.glb` into the theme folder (one piece per file,
   modelled at the origin, origin at the bottom centre, scale applied).
2. Open the theme `.tres` in the Inspector and set the piece's path.
3. Run the game. If the path is empty, the file is missing, or it doesn't load as a 3D
   scene, that piece falls back to a generated placeholder (box, or a capsule for summon
   figures), and a warning names the file.

Clicks don't use the model's mesh: every clickable piece has a click box set in code
(`BoardPieces.pickable`), so models can be as detailed as you like.

## Sizes (layout units = Blender units)

| Piece | Width x depth | Thickness / height |
| --- | --- | --- |
| table | 60 x 40 (bleed, the side view sees far) | 0.1 |
| board_base | 14.6 x 12.6 | 0.1 |
| zone_tile | 2.6 x 2.6 | 0.03 |
| action_strip | 14.2 x 1.2 | 0.03 |
| action_button | 2.4 x 0.8 | 0.08 |
| pile (slot) | 2.0 x 2.6 | 0.08 |
| card (one card of a pile stack) | 1.8 x 2.52 | 0.01 (stretched up to 0.3 for big piles) |
| hand_tray | 14.6 x 2.6 | 0.05 |
| player_plate | 2.0 x 2.4 | 0.06 |
| unit_token / object_token (top-down) | 1 x 1, stretched to its share of the tile (up to 2.36 x 2.36) | 0.06 |
| summon_figure (side view) | real size: 1 unit = 4/2.6 m (a 1.8 m human = 1.17 units) | scaled down if taller than 8 m |
| object_figure (side view) | about 0.7 x 0.5 | about 0.35 |

Texts on the board (names, stats, counts, button labels) are drawn by the game, not the
models; their colors, sizes and font are in the theme `.tres` ("Text on the board").

The full layout is in the "Glyphcast board layout spec" doc and in
`scripts/board3d/board_layout.gd`. Placeholder colors and highlight colors are also
set in the theme `.tres`.
