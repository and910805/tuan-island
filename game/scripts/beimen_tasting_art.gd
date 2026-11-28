@static_unload
extends RefCounted

const HAILAN := preload("res://assets/salt/hailan-market.png")
static var _map: AtlasTexture
static var _portrait: AtlasTexture

static func map_sprite() -> Texture2D:
	if _map == null:
		_map = AtlasTexture.new()
		_map.atlas = HAILAN
		_map.region = Rect2(38, 51, 924, 1386)
		_map.filter_clip = true
	return _map

static func portrait() -> Texture2D:
	if _portrait == null:
		_portrait = AtlasTexture.new()
		_portrait.atlas = HAILAN
		_portrait.region = Rect2(151, 58, 660, 660)
		_portrait.filter_clip = true
	return _portrait
