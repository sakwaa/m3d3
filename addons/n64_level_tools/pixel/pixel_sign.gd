@tool
class_name PixelSign
extends Resource
## A sign / plaque / decal in a pixel-art room (LevelData.pixel_signs): a small hand-pixelled
## image (alpha cut-out) on a flat card, one image pixel per pattern texel (texel_size), lit by
## the room's light. Placed by transform (level space): the card faces +Z, its bottom-centre
## at the origin.

@export var image: Texture2D:
	set(v):
		image = v
		emit_changed()
@export var transform := Transform3D.IDENTITY:
	set(v):
		transform = v
		emit_changed()
## Metres per image pixel (1/24 m: one game pixel at the 15 m view).
@export_range(0.01, 0.2, 0.001, "suffix:m") var texel_size := 1.0 / 24.0:
	set(v):
		texel_size = v
		emit_changed()
