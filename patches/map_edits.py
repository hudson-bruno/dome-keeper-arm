"""--near-borders: the game's loops for iron, water and cobalt look at every border tile of the map for every tile they place, and skip those far away.
They get the near ones only, in the same order, so the maps stay the same. The loops skip a border tile from 28.03 tiles on at the latest (water)."""
from script_edits import Script

PATH = "res://content/map/generation/TileDataGenerator.gdc"
OURS = """var port_near: Dictionary = {}
func port_close(tile: Vector2i, cells: Array) -> Array:
	if not port_near.has(tile):
		if port_near.size() > 1500: port_near.clear()
		port_near[tile] = cells.filter(func(cell): return (Vector2i(cell) - tile).length_squared() <= 841)
	return port_near[tile]"""

def make(read):
    s = Script(read(PATH))
    for name in ("generate_iron_clusters", "generate_water", "generate_cobalt"):
        s.replace("in borderCells", "in port_close(tileCoord, borderCells)", name)
    s.before("func generate_iron_clusters", OURS)
    s.before("var original_cell_coords", "port_near.clear()", "generate_resources")
    return {PATH: s.data()}
