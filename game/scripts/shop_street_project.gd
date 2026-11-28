extends RefCounted
## Chapter 21 late-game shopping street in Wangan. Pure derived view — no saves, no mutations.
## Three market stops front a seven-cell walkway south of the plaza.

const MARKET = preload("res://scripts/market_stall.gd")

const VIEW_KEY := "shop_street_project"
const PAVING_KINDS := ["path", "spring_pebble_path"]

## stop id → cell (exact), display name, required object kind on that cell.
const STOPS: Dictionary = {
	"produce": {"cell": Vector2i(33, 36), "name": "農產攤", "kind": "planter"},
	"dish":    {"cell": Vector2i(36, 36), "name": "料理攤", "kind": "table"},
	"flower":  {"cell": Vector2i(39, 36), "name": "花藝攤", "kind": "market_flower_box"},
}
## The only category ids exposed publicly (no owners, no counts).
const PUBLIC_CATEGORIES: Array = ["produce", "dish", "flower"]

## Paving row boundaries — contract for the integrating agent.
const PAVING_START := Vector2i(33, 37)
const PAVING_END   := Vector2i(39, 37)

static func locked_view() -> Dictionary:
	return {"ready": false}

## Public contract: returns the seven paving cells this module governs, left to right.
static func paving_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(PAVING_START.x, PAVING_END.x + 1):
		cells.append(Vector2i(x, PAVING_START.y))
	return cells

## Read-only view. `world` is the World node with HOME layers swapped in.
## "ready" guards the remaining projection fields.
static func view(world: Object) -> Dictionary:
	var state: Dictionary = world.state
	if world._region != "home" \
			or state.get("picnic", false) != true \
			or not world.STONE_WORKSHOP.bridge_open(state):
		return locked_view()

	var objects: Dictionary = state.get("objects", {})
	var ground: Dictionary  = state.get("ground", {})
	var roofs: Dictionary   = state.get("roofs", {})
	var edges: Dictionary   = state.get("edges", {})

	# --- stops ---------------------------------------------------------------
	# Each stop requires the matching infrastructure object at its exact cell,
	# no owner_visit flag, and no roof over it.
	var built: Array[String] = []
	for stop_id: String in STOPS:
		var stop: Dictionary = STOPS[stop_id]
		var cell: Vector2i   = stop.cell
		var tile: String     = "%d,%d" % [cell.x, cell.y]
		if roofs.has(tile):
			continue
		var obj: Variant = objects.get(tile)
		if not obj is Dictionary:
			continue
		if obj.get("type") != stop.kind:
			continue
		if obj.get("owner_visit", false) == true:
			continue
		built.append(stop_id)

	# --- paving --------------------------------------------------------------
	# Each cell must be paved and every seam in the street must be walkable.
	var cells         := paving_cells()
	var paving_total: int = cells.size()
	var paved: int        = 0
	for cell: Vector2i in cells:
		var tile: String   = "%d,%d" % [cell.x, cell.y]
		var piece: Variant = ground.get(tile)
		if not piece is Dictionary:
			continue
		if str(piece.get("type", "")) not in PAVING_KINDS:
			continue
		if piece.get("owner_visit", false) == true:
			continue
		if roofs.has(tile):
			continue
		if not world.is_land(cell) or not world.can_stand(Vector2(cell) + Vector2(0.5, 0.5)):
			continue
		paved += 1

	# complete is an infrastructure fact; it stays true once built even when the market
	# closes, because it reflects physical placement, not trading activity.
	var connected:=paved==paving_total and _connected(world,cells,edges)
	var complete:=built.size()==STOPS.size() and connected

	# --- market open state ---------------------------------------------------
	# open is fully live: rechecked every view() call from current plaza state.
	var now: float    = float(state.get("time", 0.0))
	var today: int    = MARKET.day(now)
	var theme: String = MARKET.theme_of(today) if complete else ""
	var stocked: Array[String] = []
	var open: bool = false

	if complete:
		# Collect which PUBLIC_CATEGORIES are stocked by active plaza traders.
		# "Active" = pending=true (opened, not yet settled) with open_day == today.
		# Plaza traders use MARKET.CANDIDATES cells; we do not expose owners or counts.
		var covered: Dictionary = {}
		var players: Variant    = state.get("players", {})
		if players is Dictionary:
			var cart_owners:Dictionary={}
			for obj:Dictionary in objects.values():
				if obj.get("type")==world.INDUSTRY.COAST_CART and obj.get("market_cart_open",false):
					cart_owners[obj.get("owner","")]=true
			for token in players:
				if cart_owners.has(token):continue
				var person: Variant = players[token]
				if not person is Dictionary:
					continue
				var market: Variant = person.get("market")
				if not market is Dictionary:
					continue
				if market.get("pending") != true:
					continue
				if int(market.get("open_day", -1)) != today:
					continue
				var stock: Variant = market.get("stock", {})
				if not stock is Dictionary:
					continue
				for item: String in stock:
					if int(stock.get(item, 0)) <= 0:
						continue
					var cat: String = MARKET.category_of(item)
					if cat in PUBLIC_CATEGORIES:
						covered[cat] = true
		for cat: String in PUBLIC_CATEGORIES:
			if covered.has(cat):
				stocked.append(cat)
		open = stocked.size() == PUBLIC_CATEGORIES.size()

	return {
		"ready":        true,
		"built":        built,
		"paved":        paved,
		"paving_total": paving_total,
		"connected": connected,
		"complete":     complete,
		"open":         open,
		"theme":        theme,
		"stocked":      stocked,
	}

static func _connected(world:Object,cells:Array[Vector2i],edges:Dictionary)->bool:
	if edges.is_empty():return true
	const HALF:=Vector2(0.5,0.5)
	for i in range(1,cells.size()):
		var before:=Vector2(cells[i-1])+HALF
		var after:=Vector2(cells[i])+HALF
		if world.EDGE_FOOT_SWEEP.blocks_axis(before,after,edges,world.SIZE,world.INDUSTRY.FOOT_BOX):return false
	for stop:Dictionary in STOPS.values():
		var frontage:=Vector2(stop.cell)+HALF
		if world.EDGE_FOOT_SWEEP.blocks_axis(frontage+Vector2.DOWN,frontage,edges,world.SIZE,world.INDUSTRY.FOOT_BOX):return false
	return true
