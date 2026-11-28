extends SceneTree
## T069/T094 runtime rendering-coverage probe for the 76 build-folio collection IDs.
## NATIVE ONLY (headless uses the dummy renderer and yields no pixels): run with
##   Godot --path game --script res://tests/test_furniture_render_coverage.gd -- --village-art-preview --out=<abs dir>
## For each ID: folio icon (ItemArt.icon: null / empty / PNG path vs generated),
## the folio thumbnail (PixelBuildThumbnail) and the placed object (object_sprite
## through tests/furniture_probe_view.gd), each rendered in a SubViewport at 3x.
## Writes <out>/ids/<style>__<id>.png (icon | thumbnail | placed), per-style contact
## sheets, coverage.json and coverage.csv. Branch columns come from parsing the two
## dispatchers (thumbnail match arms, object_sprite `if kind==` chain).
## CANDIDATE EXTENSION (T069/T094 catalogue96): additionally asserts the full 96-entry plan set
## (6 styles x 12 main pieces + 24 shared C01-C24, outputs/糰糰島_內容設定集.html) is defined in
## World.BUILD/World.CRAFT, that every main piece sits in its Folio collection, and renders the 24
## shared IDs through the correct pass (ground / roof / object). A missing ID FAILS (never skipped).
## Requires the candidate furniture_probe_view.gd (pass_for knows floor / stone_floor / roof).

const World = preload("res://scripts/world.gd")
const Folio = preload("res://scripts/build_folio.gd")
const ItemArt = preload("res://scripts/inventory_item_art.gd")
const Thumb = preload("res://scripts/pixel_build_thumbnail.gd")
const Probe = preload("res://tests/furniture_probe_view.gd")
const ZOOM := 3
const CELL := Vector2i(32, 48)
const PCELL := Vector2i(128, 112)
const COLS := 3
const STYLES := {
	"log_cabin": Folio.LOG_CABIN_COLLECTION, "tea": Folio.TEA_COLLECTION,
	"coast": Folio.COAST_COLLECTION, "inn": Folio.INN_COLLECTION,
	"forest": Folio.FOREST_COLLECTION, "greenhouse": Folio.GREENHOUSE_COLLECTION,
}
## Plan main pieces (W01-12, T01-12, S01-12, H01-12, F01-12, G01-12), plan order. Literal ids on
## purpose: they must not be derived from Folio, so a Folio regression is caught. S09 (玻璃貝殼瓶)
## is one planned piece with 3 colour variants; the primary scallop id stands for it.
const PLAN_MAIN := {
	"log_cabin": ["cedar_bed", "rounded_wood_table", "chair", "master_bench", "cotton_double_sofa", "wall_tool_board",
		"grid_bookcase", "forest_wardrobe", "lamp", "braided_round_rug", "table_vase_herb", "handcarved_home_sign"],
	"tea": ["bamboo_tea_table", "bamboo_double_bench", "indigo_cushion", "bamboo_curtain", "paper_tea_lamp", "tea_display_cabinet",
		"small_ceramic_tea_set", "riverside_screen", "water_listening_chime", "bamboo_lounger", "tea_snack_shelf", "imperfect_tea_pavilion"],
	"coast": ["whitewood_register", "blue_stripe_awning", "ice_blue_fish_counter", "folding_beach_chair", "shell_round_table", "rope_rack",
		"wall_lifebuoy", "sea_breeze_postcard_rack", "shell_bottle_scallop", "coast_changing_booth", "wooden_oar_sign", "xiaoli_market_cart"],
	"inn": ["inn_quilt_bed", "inn_stone_footbath", "inn_lattice_wardrobe", "inn_fabric_screen", "inn_tea_table", "spring_stone_bench",
		"towel_rack", "ceramic_eave_chime", "warm_lamp_niche", "inn_luggage_rack", "spring_pebble_path", "inn_welcome_sign"],
	"forest": ["tree_hollow_bed", "mushroom_cap_table", "mushroom_cap_stool", "leaf_floor_mat", "spore_nightlight", "acorn_cabinet",
		"hedgehog_nap_basket", "bark_picture_frame", "forest_arch", "fallen_leaf_desk", "mushroom_door_mailbox", "quiet_birdhouse"],
	"greenhouse": ["copper_flower_rack", "glass_flower_table", "copper_garden_chair", "greenhouse_nursery_box", "hanging_flower_pot", "seed_specimen_cabinet",
		"small_aquarium", "star_garden_lamp", "garden_basin", "vine_garden_arch", "crop_observation_desk", "xinghe_greenhouse_roof"],
}
## Plan shared C01-C24: [plan id, game id, expected render pass]. Passes: ground = ground_tile,
## roof = roof_sprite, object = object_sprite (walls/doors/windows/chests/stations/sprinklers).
## None of the 24 is a tabletop item or a wall fixture (those are style pieces: W11/T07/S09; W06/W12/T04/T09/S07/F08/H08/H09).
const SHARED := [
	["C01", "floor", "ground"], ["C02", "wall", "object"], ["C03", "door", "object"], ["C04", "window", "object"],
	["C05", "roof", "roof"], ["C06", "chest", "object"], ["C07", "private_chest", "object"], ["C08", "bench", "object"],
	["C09", "stone_floor", "ground"], ["C10", "small_smelter", "object"], ["C11", "stone_workbench", "object"],
	["C12", "kitchen_stove", "object"], ["C13", "mill", "object"], ["C14", "loom", "object"], ["C15", "jam_pot", "object"],
	["C16", "clay_kiln", "object"], ["C17", "glass_furnace", "object"], ["C18", "dye_table", "object"], ["C19", "seed_maker", "object"],
	["C20", "assembly_table", "object"], ["C21", "sprinkler", "object"], ["C22", "medium_sprinkler", "object"],
	["C23", "large_sprinkler", "object"], ["C24", "animal_collector", "object"],
]

var checks := 0
var failures := 0
var out_dir := ""

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL " + msg)

func args_value(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	return fallback

## Source lines of func `name` in `path` (up to the next top-level func).
func func_lines(path: String, name: String) -> Array:
	var lines := FileAccess.get_file_as_string(path).split("\n")
	var out := []
	var inside := false
	for i in lines.size():
		var l: String = lines[i]
		if l.begins_with("func " + name):
			inside = true
			continue
		if inside and l.begins_with("func "):
			break
		if inside:
			out.append([i + 1, l])
	return out

func split_top(text: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var depth := 0
	var quote := false
	var cur := ""
	for ch in text:
		if ch == '"':
			quote = not quote
		if not quote:
			if ch in "([{":
				depth += 1
			elif ch in ")]}":
				depth -= 1
			elif ch == "," and depth == 0:
				parts.append(cur.strip_edges())
				cur = ""
				continue
		cur += ch
	parts.append(cur.strip_edges())
	return parts

func eval_expr(text: String, base: Object):
	var e := Expression.new()
	if e.parse(text) != OK:
		return null
	var v = e.execute([], base, false)
	return null if e.has_execute_failed() else v

## {"arm": "<line n: text>" or "", "png": bool} for the first dispatcher arm matching id.
func find_arm(lines: Array, id: String, base: Object, match_style: bool) -> Dictionary:
	var in_match := not match_style
	for idx in lines.size():
		var n: int = lines[idx][0]
		var l: String = lines[idx][1]
		var head := ""
		if match_style:
			if l.strip_edges() == "match kind:":
				in_match = true
				continue
			if not in_match:
				continue
			if l.begins_with("\t\t\t") and not l.begins_with("\t\t\t\t") and l.strip_edges().ends_with(":") or (l.begins_with("\t\t\t") and not l.begins_with("\t\t\t\t") and ":" in l):
				head = l.strip_edges().split(":")[0] if not l.strip_edges().begins_with('"') else l.strip_edges().substr(0, l.strip_edges().find(":", l.strip_edges().rfind('"')))
		else:
			var s := l.strip_edges()
			if l.begins_with("\tif kind==") and s.ends_with(":"):
				head = s.trim_prefix("if kind==").trim_suffix(":")
			elif l.begins_with("\tif kind==") and ":" in s:
				head = s.trim_prefix("if kind==").split(":")[0]
		if head.is_empty():
			continue
		for part in split_top(head):
			if part == "_":
				continue
			var v = eval_expr(part, base)
			if v != null and str(v) == id:
				var window := ""
				for k in range(idx, mini(idx + 6, lines.size())):
					window += lines[k][1]
				return {"arm": "L%d %s" % [n, l.strip_edges().left(110)], "png": ".png" in window or "_ART" in window or "Art" in window}
	return {"arm": "", "png": false}

func texture_source(tex: Texture2D) -> String:
	if tex == null:
		return "NULL"
	var t: Texture2D = tex
	if t is AtlasTexture and t.atlas != null:
		t = t.atlas
	if t.resource_path.is_empty():
		return "generated"
	return t.resource_path

func render(node: Node2D, size: Vector2i) -> Image:
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(vp)
	node.scale = Vector2.ONE * ZOOM
	vp.add_child(node)
	await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img

func stats(img: Image) -> Dictionary:
	var opaque := 0
	var colors := {}
	var bb := Rect2i()
	var first := true
	if img == null:
		return {"opaque": 0, "colors": 0, "bbox": ""}
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.04:
				opaque += 1
				colors[c.to_html()] = true
				bb = Rect2i(x, y, 1, 1) if first else bb.expand(Vector2i(x, y))
				first = false
	return {"opaque": opaque, "colors": colors.size(), "bbox": "" if first else "%d,%d %dx%d" % [bb.position.x, bb.position.y, bb.size.x + 1, bb.size.y + 1]}

## Pure-data assertions for the 96-entry plan (run in headless too). Missing ids FAIL.
func check_plan() -> void:
	var seen := {}
	var main_n := 0
	expect(PLAN_MAIN.size() == 6, "plan has 6 styles (got %d)" % PLAN_MAIN.size())
	for style in PLAN_MAIN:
		var ids: Array = PLAN_MAIN[style]
		expect(ids.size() == 12, "plan style %s has 12 main pieces (got %d)" % [style, ids.size()])
		expect(STYLES.has(style), "plan style %s exists in STYLES" % style)
		for id_any in ids:
			var id := str(id_any)
			main_n += 1
			seen[id] = true
			expect(STYLES.has(style) and id in STYLES[style], "plan main %s/%s is in its Folio collection" % [style, id])
			expect(World.BUILD.has(id) or World.CRAFT.has(id), "plan main %s/%s is defined in World.BUILD or World.CRAFT" % [style, id])
	expect(main_n == 72, "plan main pieces == 72 (got %d)" % main_n)
	expect(SHARED.size() == 24, "plan shared objects == 24 (got %d)" % SHARED.size())
	for entry in SHARED:
		var id := str(entry[1])
		seen[id] = true
		expect(World.BUILD.has(id), "plan shared %s/%s is defined in World.BUILD" % [entry[0], id])
		expect(Probe.pass_for(id) == str(entry[2]), "plan shared %s/%s render pass is %s (got %s)" % [entry[0], id, entry[2], Probe.pass_for(id)])
	expect(seen.size() == 96, "plan covers 96 unique ids (got %d)" % seen.size())

func run() -> void:
	out_dir = args_value("--out", "user://furniture_coverage")
	DirAccess.make_dir_recursive_absolute(out_dir + "/ids")
	check_plan()
	var probe_dummy: Node2D = Probe.new()
	var thumb_dummy: Node2D = Thumb.new()
	var thumb_lines := func_lines("res://scripts/pixel_build_thumbnail.gd", "_draw")
	var world_lines := func_lines("res://scripts/world_view.gd", "object_sprite")
	var rows := []
	var total := 0
	var headless := DisplayServer.get_name() == "headless"
	for style in STYLES:
		var sheet_ids: Array = STYLES[style]
		var sheet := Image.create((CELL.x * 2 + PCELL.x) * ZOOM * COLS, PCELL.y * ZOOM * ceili(sheet_ids.size() / float(COLS)), false, Image.FORMAT_RGBA8)
		sheet.fill(Color(0.25, 0.28, 0.25, 1))
		var col := 0
		for id_any in sheet_ids:
			var id := str(id_any)
			total += 1
			var tabletop: bool = id in Folio.TABLETOP_RECIPES
			var icon := ItemArt.icon(id)
			var icon_src := texture_source(icon)
			# The folio only uses ItemArt.icon for tabletop recipes; every other entry shows the thumbnail.
			if tabletop:
				expect(icon != null and icon.get_width() > 0, "%s/%s tabletop icon non-empty" % [style, id])
			var icon_img: Image = icon.get_image() if icon != null else null
			if icon_img != null and icon_img.is_compressed():
				icon_img.decompress()
			if headless:
				continue
			var th: Node2D = Thumb.new()
			th.kind = id
			var thumb_img := await render(th, Vector2i(CELL.x * ZOOM, CELL.y * ZOOM))
			var pl: Node2D = Probe.new()
			pl.kind = id
			var placed_img := await render(pl, PCELL * ZOOM)
			var s_icon := stats(icon_img)
			var s_thumb := stats(thumb_img)
			var s_placed := stats(placed_img)
			# Tabletop recipes (vase/tea set/shell bottles) are folio-ICON items that sit on a table:
			# they have no thumbnail or free-standing placement, so only their icon is asserted.
			if not tabletop:
				expect(s_thumb.opaque > 0, "%s/%s thumbnail has pixels" % [style, id])
				expect(s_placed.opaque > 0, "%s/%s placed has pixels (%s pass)" % [style, id, Probe.pass_for(id)])
			var t_arm := find_arm(thumb_lines, id, thumb_dummy, true)
			var p_arm := find_arm(world_lines, id, probe_dummy, false)
			var row := {
				"style": style, "id": id, "tabletop_recipe": tabletop,
				"icon_source": icon_src, "icon_is_png": icon_src.ends_with(".png"),
				"icon_opaque": s_icon.opaque, "icon_colors": s_icon.colors,
				"thumb_branch": ("dedicated arm " + t_arm.arm) if t_arm.arm != "" else "fallback object_sprite",
				"thumb_opaque": s_thumb.opaque, "thumb_colors": s_thumb.colors, "thumb_bbox": s_thumb.bbox,
				"placed_branch": ("dedicated " + p_arm.arm) if p_arm.arm != "" else "generic chain (FurnitureArt/village_art/geometry)",
				"placed_png_hint": p_arm.png, "placed_pass": Probe.pass_for(id),
				"placed_opaque": s_placed.opaque, "placed_colors": s_placed.colors, "placed_bbox": s_placed.bbox,
			}
			rows.append(row)
			var strip := Image.create((CELL.x * 2 + PCELL.x) * ZOOM, PCELL.y * ZOOM, false, Image.FORMAT_RGBA8)
			strip.fill(Color(0.25, 0.28, 0.25, 1))
			if icon_img != null:
				var big := icon_img.duplicate()
				big.convert(Image.FORMAT_RGBA8)
				big.resize(CELL.x * ZOOM, CELL.x * ZOOM, Image.INTERPOLATE_NEAREST)
				strip.blend_rect(big, Rect2i(0, 0, big.get_width(), big.get_height()), Vector2i(0, 0))
			strip.blend_rect(thumb_img, Rect2i(Vector2i.ZERO, thumb_img.get_size()), Vector2i(CELL.x * ZOOM, 0))
			strip.blend_rect(placed_img, Rect2i(Vector2i.ZERO, placed_img.get_size()), Vector2i(CELL.x * 2 * ZOOM, 0))
			strip.save_png("%s/ids/%s__%s.png" % [out_dir, style, id])
			sheet.blit_rect(strip, Rect2i(Vector2i.ZERO, strip.get_size()), Vector2i((col % COLS) * strip.get_width(), (col / COLS) * strip.get_height()))
			col += 1
		sheet.save_png("%s/sheet_%s.png" % [out_dir, style])
	# Hand-counted from build_folio.gd: 12 log + 12 tea + (9+3 SHELL_BOTTLES+2) coast + 12 inn + 12 forest + 14 greenhouse.
	# The task brief said 96; the source declares 76 (SHELL_BOTTLES is counted once, inside coast).
	expect(total == 76, "catalogue has 76 ids (got %d)" % total)
	# CANDIDATE: the 24 shared C01-C24 objects, rendered through the pass Probe.pass_for selects.
	var shared_rows := []
	var shared_total := 0
	for entry in SHARED:
		var sid := str(entry[1])
		shared_total += 1
		if headless:
			continue
		var sp: Node2D = Probe.new()
		sp.kind = sid
		var s_img := await render(sp, PCELL * ZOOM)
		var s_stats := stats(s_img)
		expect(s_stats.opaque > 0, "shared %s/%s placed has pixels (%s pass)" % [entry[0], sid, Probe.pass_for(sid)])
		shared_rows.append({"plan_id": entry[0], "id": sid, "placed_pass": Probe.pass_for(sid),
			"placed_opaque": s_stats.opaque, "placed_colors": s_stats.colors, "placed_bbox": s_stats.bbox})
		s_img.save_png("%s/ids/shared__%s.png" % [out_dir, sid])
	expect(shared_total == 24, "shared catalogue has 24 ids (got %d)" % shared_total)
	var uniq := {}
	for r in rows:
		uniq[r.id] = true
	print("unique ids=%d" % uniq.size())
	if headless:
		print("headless: structure only, no pixels. total=%d shared=%d" % [total, shared_total])
		probe_dummy.free()
		thumb_dummy.free()
		print("checks=%d failures=%d" % [checks, failures])
		quit(1 if failures > 0 or checks == 0 else 0)
		return
	var f := FileAccess.open(out_dir + "/coverage.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(rows, "\t"))
	f.close()
	var fs := FileAccess.open(out_dir + "/coverage-shared.json", FileAccess.WRITE)
	fs.store_string(JSON.stringify(shared_rows, "\t"))
	fs.close()
	var csv := FileAccess.open(out_dir + "/coverage.csv", FileAccess.WRITE)
	var keys: Array = rows[0].keys() if rows.size() > 0 else []
	csv.store_line(",".join(keys))
	for r in rows:
		var cells := []
		for k in keys:
			cells.append('"%s"' % str(r[k]).replace('"', "'"))
		csv.store_line(",".join(cells))
	csv.close()
	print("furniture coverage rows=%d shared=%d out=%s" % [rows.size(), shared_rows.size(), out_dir])
	# The never-parented dummy nodes are not freed by any tree; free them explicitly.
	probe_dummy.free()
	thumb_dummy.free()
	rows.clear()
	# Let the queued SubViewport frees run before quitting so no resources leak at exit.
	for i in 3:
		await process_frame
	print("checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 or checks == 0 else 0)
