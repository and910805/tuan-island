@static_unload
extends RefCounted

const DragonBankArt=preload("res://scripts/dragon_boat_riverbank_art.gd")
const NanoKiteArt=preload("res://scripts/nanliao_kite_art.gd")
const Tide=preload("res://scripts/nanliao_tide_fair.gd")
const TideLamp=preload(Tide.LAMP_PATH)
const PingxiWish=preload("res://scripts/pingxi_wish_night.gd")
const PingxiArt=preload("res://scripts/pingxi_wish_art.gd")
const Huazhai=preload("res://scripts/huazhai_lantern_festival.gd")
const HUAZHAI_LANTERNS:={
	Huazhai.PLUM_LANTERN:preload("res://assets/life-art/festival-scenes/huazhai-plum-lantern.png"),
	Huazhai.WAVE_LANTERN:preload("res://assets/life-art/festival-scenes/huazhai-wave-lantern.png"),
}
## 渡口市集擺設：與背包圖示同一張 PNG（32px），世界圖與預覽共用。
const MARKET_FURNITURE:={
	"market_flower_box":preload("res://assets/life-art/market/market_flower_box.png"),
	"market_woven_mat":preload("res://assets/life-art/market/market_woven_mat.png"),
}
const PATH:="res://assets/ui-life/furniture.png"
const Bobo=preload("res://scripts/bobo_art.gd")
const KINDS:=["chest","bench","bed","lamp","door","window","table","chair","stove","private_chest","sign","sofa"]
static var atlas:Texture2D

static func clear_cache()->void:
	atlas=null

static func draw_placement(canvas:CanvasItem,at:Vector2,kind:String,tint:Color) -> void:
	if kind in [PingxiWish.LAMP,NanoKiteArt.CHARM,Tide.REWARD]:
		draw_sprite(canvas,at,kind,Color(tint,0.58))
		return
	if kind in KINDS or HUAZHAI_LANTERNS.has(kind) or MARKET_FURNITURE.has(kind) or kind in ["river_sachet","river_woven_sachet"] or kind in ["flower_pot","huazhai_keepsake_lantern","dragon_boat_model","pomelo_platter","solstice_pattern_bowl","salt_mirror_tray","rail_desk_lamp","two_tone_tea_cup","flower_cart_mini","weir_scene_tray","dongshi_shell_pendant"]:
		draw_sprite(canvas,at,kind,Color(tint,0.58))

## C08 fallback for the two-cell 木工台 while its dedicated worktop texture is missing: the existing
## 32x48 bench sprite stretched across the whole footprint. False when the atlas is unavailable.
static func draw_bench_enlarged(canvas:CanvasItem,at:Vector2,vertical:bool,tint:=Color.WHITE) -> bool:
	if atlas==null:
		if not ResourceLoader.exists(PATH):return false
		atlas=load(PATH) as Texture2D
		if atlas==null:return false
	var index:=KINDS.find("bench")
	var region:=Rect2((index%4)*32,(index/4)*48,32,48)
	var size:=Vector2(32,80) if vertical else Vector2(64,48)
	canvas.draw_texture_rect_region(atlas,Rect2(at+Vector2(0,-16),size),region,tint)
	return true

static func draw_sprite(canvas:CanvasItem,at:Vector2,kind:String,tint:=Color.WHITE) -> bool:
	if kind==Tide.REWARD:
		canvas.draw_texture(TideLamp,at+Vector2(0,-4),tint)
		return true
	if kind==NanoKiteArt.CHARM:
		NanoKiteArt.draw_charm(canvas,at,0.0,tint)
		return true
	if kind == PingxiWish.LAMP:
		canvas.draw_texture(PingxiArt.icon("lamp"),at,tint)
		return true
	if HUAZHAI_LANTERNS.has(kind):
		canvas.draw_rect(Rect2(at+Vector2(9,29),Vector2(14,3)),Color(0.15,0.10,0.07,0.22*tint.a))
		canvas.draw_texture(HUAZHAI_LANTERNS[kind],at,tint)
		return true
	if MARKET_FURNITURE.has(kind):
		canvas.draw_texture(MARKET_FURNITURE[kind],at,tint)
		return true
	if kind in ["river_sachet","river_woven_sachet"]:
		canvas.draw_texture(DragonBankArt.icon(kind),at,tint)
		return true
	if kind=="ore_display":return Bobo.draw(canvas,at+Vector2(-8,-16),kind)
	if kind=="flower_pot":
		canvas.draw_texture(preload("res://assets/ui-inventory/flower-pot.png"),at,tint)
		return true
	if kind=="mill":return preload("res://scripts/bakery_art.gd").draw_mill(canvas,at)
	if kind=="huazhai_keepsake_lantern":return preload("res://scripts/souvenir_art.gd").draw(canvas,at,"lantern_post",tint) # 第 19 章花宅小燈：沿用紙燈籠柱的琥珀色燈籠圖
	if kind=="pomelo_platter":
		canvas.draw_texture(preload("res://assets/life-art/festival-scenes/pomelo-platter.png"),at,tint)
		return true
	if kind=="salt_mirror_tray":
		canvas.draw_texture(preload("res://assets/life-art/festival-scenes/salt-mirror-tray.png"),at,tint)
		return true
	if kind=="weir_scene_tray":
		canvas.draw_texture(preload("res://assets/life-art/festival-scenes/jibei-weir-scene-tray.png"),at,tint)
		return true
	if kind=="dongshi_shell_pendant": # static pose (placement ghost, other callers); world_view adds the sway
		preload("res://scripts/dongshi_harbor_art.gd").draw_pendant(canvas,at,tint)
		return true
	if kind=="flower_cart_mini":
		canvas.draw_texture(preload("res://assets/life-art/festival-scenes/tianwei-flower-mini.png"),at,tint)
		return true
	if kind=="two_tone_tea_cup":
		canvas.draw_texture(preload("res://assets/life-art/festival-scenes/tea-travel-cup.png"),at,tint)
		return true
	if kind=="rail_desk_lamp":
		canvas.draw_texture(preload("res://assets/life-art/festival-scenes/rail-desk-lamp.png"),at,tint)
		return true
	if kind=="solstice_pattern_bowl":
		canvas.draw_texture(preload("res://assets/life-art/festival-scenes/solstice-bowl.png"),at,tint)
		return true
	if kind=="dragon_boat_model":
		# 第 19 章端午木船模型：既有 yilan-dragon-boat.png 等比縮到一格 32px 寬，貼齊格子底部。
		var boat:Texture2D=preload("res://assets/life-art/festival-scenes/yilan-dragon-boat.png")
		var bs:=Vector2(boat.get_size())
		var scaled:=Vector2(32.0,32.0*bs.y/maxf(bs.x,1.0))
		canvas.draw_texture_rect(boat,Rect2(at+Vector2(0.0,32.0-scaled.y),scaled),false,tint)
		return true
	if preload("res://scripts/souvenir_art.gd").has_kind(kind):return preload("res://scripts/souvenir_art.gd").draw(canvas,at,kind,tint) # T071 紀念票兌換裝飾（souvenir_art.gd 程式繪製的 32px 圖）
	if preload("res://scripts/resident_keepsake_art.gd").has_kind(kind):return preload("res://scripts/resident_keepsake_art.gd").draw(canvas,at,kind,tint) # T066 居民紀念小物（程式繪製的 32px 圖）
	var index:=KINDS.find(kind)
	if index<0:return false
	if atlas==null:
		if not ResourceLoader.exists(PATH):return false
		atlas=load(PATH) as Texture2D
		if atlas==null:return false
	var region:=Rect2((index%4)*32,(index/4)*48,32,48)
	canvas.draw_texture_rect_region(atlas,Rect2(at+Vector2(0,-16),Vector2(32,48)),region,tint)
	return true
