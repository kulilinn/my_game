extends RefCounted
class_name ArtLibrary

## Runtime access to the checked-in pixel art pack.
##
## The Meadowkeep starter pack is kept under art/vendor/meadowkeep together
## with its license.  The procedural drawings remain the fallback for assets
## that are not present in the free sampler (boar, orc, buildings and FX).

const ROOT := "res://art/vendor/meadowkeep/"
const GRASS_SHEET := ROOT + "grass-kit/free_grass_kit_16.png"
const WARRIOR_SHEET := "res://art/frontier/warrior_unarmed.png"
const SKELETON_SHEET := ROOT + "sprites/sheets/skeleton_16.png"
const SLIME_SHEET := ROOT + "sprites/sheets/slime_16.png"
const ICON_ROOT := ROOT + "icons/png/16/"
const TINY_ROOT := "res://art/vendor/tiny-swords/selected/"

const EQUIPMENT_SHEET := "res://art/frontier/equipment.png"
const EQUIPMENT := {
	"wood_club": 0, "stone_axe": 1, "stone_pickaxe": 2, "hoe": 3, "fishing_rod": 4,
	"short_sword": 5, "heal_potion": 6, "cooked_fish": 7, "bread": 8,
}

const ICONS := {
	"cooked_meat": "coin.png",
	"meat": "coin.png",
	"essence": "star.png",
	"wheat": "star.png",
	"herb_seed": "coin.png",
}

const RESOURCE_ICONS := {
	"wood": "res://art/frontier/stump.png",
	"stone": "res://art/frontier/boulder.png",
	"ore": "res://art/frontier/vein.png",
	"herb": "res://art/frontier/herbs.png",
	"pelt": "res://art/frontier/pelt.png",
	"fish": "res://art/frontier/river_fish.png",
	"wheat_seed": "res://art/frontier/wheat_seed.png",
}

static var _texture_cache: Dictionary = {}
static var _atlas_cache: Dictionary = {}

static func external_art_enabled() -> bool:
	return bool(ProjectSettings.get_setting("art/use_external_assets", true))

static func texture(path: String) -> Texture2D:
	if _texture_cache.has(path):
		return _texture_cache[path] as Texture2D
	var loaded := load(path) as Texture2D
	if loaded != null:
		_texture_cache[path] = loaded
	return loaded

## Load selected Tiny Swords PNGs. The checked-in .import sidecars let the
## editor/export pipeline treat them as normal textures; the Image fallback
## keeps a fresh headless checkout resilient before its first import pass.
static func runtime_texture(path: String) -> Texture2D:
	if _texture_cache.has(path):
		return _texture_cache[path] as Texture2D
	# Exported textures live inside the game pack under their res:// paths.
	if ResourceLoader.exists(path, "Texture2D"):
		return texture(path)
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image == null or image.is_empty():
		return null
	var result := ImageTexture.create_from_image(image)
	_texture_cache[path] = result
	return result

static func tiny_texture(filename: String) -> Texture2D:
	return runtime_texture(TINY_ROOT + filename)

static func tiny_atlas(filename: String, frame_size: Vector2i, frame_index: int) -> Texture2D:
	var key := "tiny:%s:%d:%d:%d" % [filename, frame_size.x, frame_size.y, frame_index]
	if _atlas_cache.has(key):
		return _atlas_cache[key] as Texture2D
	var atlas := tiny_texture(filename)
	if atlas == null:
		return null
	var tile := AtlasTexture.new()
	tile.atlas = atlas
	tile.region = Rect2(Vector2(frame_index * frame_size.x, 0), Vector2(frame_size))
	_atlas_cache[key] = tile
	return tile

static func icon_texture(item_id: String) -> Texture2D:
	if RESOURCE_ICONS.has(item_id):
		return runtime_texture(String(RESOURCE_ICONS[item_id]))
	if EQUIPMENT.has(item_id):
		if not _atlas_cache.has(item_id):
			var tile := AtlasTexture.new()
			tile.atlas = texture(EQUIPMENT_SHEET)
			tile.region = Rect2(int(EQUIPMENT[item_id]) * 32, 0, 32, 32)
			_atlas_cache[item_id] = tile
		return _atlas_cache[item_id]
	var filename: String = str(ICONS.get(item_id, ""))
	if filename.is_empty():
		return null
	if filename == "rock_0" or filename == "flowers_0":
		return grass_tile(59 if filename == "rock_0" else 66)
	return texture(ICON_ROOT + filename)

static func cast_rod_texture() -> Texture2D:
	if not _atlas_cache.has("cast_rod"):
		var tile := AtlasTexture.new()
		tile.atlas = texture(EQUIPMENT_SHEET)
		tile.region = Rect2(9 * 32, 0, 32, 32)
		_atlas_cache["cast_rod"] = tile
	return _atlas_cache["cast_rod"]

static func farm_soil_texture() -> Texture2D:
	return texture("res://art/frontier/farm_soil.png")

static func entity_sheet(kind: String) -> Texture2D:
	match kind:
		"skeleton":
			return texture(SKELETON_SHEET)
		"slime":
			return texture(SLIME_SHEET)
		_:
			return texture(WARRIOR_SHEET)

static func grass_tile(index: int, region_size: Vector2i = Vector2i(16, 16)) -> Texture2D:
	var key := "%d:%d:%d" % [index, region_size.x, region_size.y]
	if _atlas_cache.has(key):
		return _atlas_cache[key] as Texture2D
	var atlas := texture(GRASS_SHEET)
	if atlas == null:
		return null
	var tile := AtlasTexture.new()
	tile.atlas = atlas
	tile.region = Rect2(Vector2(index % 16, index / 16) * 16.0, Vector2(region_size))
	_atlas_cache[key] = tile
	return tile

static func make_sprite(parent: Node, texture_value: Texture2D, position := Vector2.ZERO, scale := Vector2.ONE) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture_value
	sprite.position = position
	sprite.scale = scale
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(sprite)
	return sprite
