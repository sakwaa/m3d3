# Pixel-art surface tools (pixel-art branch)

Offline helpers for the textureless pixel-art look (surface prototype:
`addons/n64_runtime/shaders/pixel_surface.gdshader`, `tests/pixel/surface_proto.gd`).

- `export_textures.gd` - writes N64 library textures (`.res`) as PNGs:
  `OUT=/abs/dir TEX=res://textures/brick/brick_2.res,... godot --headless --path . -s tools/pixel/export_textures.gd`
- `convert_textures.py src_dir out_dir` - the pixel conversion: organic textures (grass,
  moss, sand, gravel...) median + blur into soft patches; structured ones keep their dark
  joints crisp, smooth everything between them, and bevel each block (lit under a joint,
  shaded over one); wood smoothed along its grain; tints (TINT table) recolour by luminance.
- `make_palette.py out.png render1.png [...]` - a 32-colour palette from renders: 3
  backdrop, up to 4 reds, the rest surfaces balanced across material groups, vivid outliers
  dropped, near-neutrals warmed. Rebuild it after any lighting change.
- `native_grid.py` - measures a screenshot's game-pixel block size and phase.

Run the Python tools with `tools/anim_ref/.venv-pose/bin/python -I` (numpy + Pillow).
- `install_library.py converted_dir` - copies the converted images into the pixel library
  (`game/pixel/textures/<folder>/<name>.png`; `PixelSurface.image` = "folder/name").
