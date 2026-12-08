extends Resource
class_name PlanetSurface

## A body's own painted face, in place of the rolled craters (PlanetVisual): an equirectangular
## map (x longitude, -PI at the left edge; y latitude, screen-down) and the craters drawn over it,
## whose rims catch the light. Baked by tools/bake_rook_surface.mjs.

## Most craters the surface shader takes (PlanetSurface.gdshader's array).
const MAX_CRATERS := 32

@export var map: Texture2D
## Each crater: its centre on the unit sphere (xyz) and its angular radius (w).
@export var craters: PackedVector4Array = PackedVector4Array()
