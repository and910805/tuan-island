extends SceneTree

const World=preload("res://scripts/world.gd")
const Street=World.SHOP_STREET
const Market=World.MARKET
const A:="north-shop"
const B:="south-shop"

var world:World
var serial:=0
var checks:=0
var failures:=0
var path:="user://shop-street-%d.json"%OS.get_process_id()

func _initialize()->void:
	run.call_deferred()

func expect(ok:bool,message:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
	return ok

func act(actor:String,verb:String,tile:Vector2i,arg:="")->bool:
	serial+=1
	var pos:=Vector2(tile)+Vector2(0.5,1.5)
	world.state.players[actor].x=pos.x
	world.state.players[actor].y=pos.y
	var r:=world.act(actor,"shop-street-check-"+str(serial),verb,tile,arg)
	return expect(r.ok,"%s %s: %s"%[verb,arg,r.get("message","")])

func run()->void:
	world=World.new()
	world.save_path=path
	world.add_player(A,"花攤")
	world.add_player(B,"餐攤")
	expect(not world.shop_street_view().ready,"A fresh island starts with the construction project locked")
	world.state.board=true
	world.state.picnic=true
	world.state.time=3600
	for who in [A,B]:
		world.state.players[who].inventory.merge({"wood":80,"stone":80,"clay":40,"market_flower_box":1,"radish":1,"soup":1,"market_bouquet":1},true)
	world.state.players[A].stories.milu=2
	expect(world.shop_street_view().ready,"The picnic and old-save bridge fixture unlock the project")
	var slots:=Street.paving_cells()
	expect(slots.size()==7,"The whole plan has seven marked paving cells")
	for i in slots.size():
		if not act(A if i%2==0 else B,"build",slots[i],"path" if i%2==0 else "spring_pebble_path"):finish();return
	var before:=world.shop_street_view()
	expect(before.paved==slots.size() and not before.complete,"Mixed public paving counts, still needs the three shop fronts")
	for category:String in Street.STOPS:
		var stop:Dictionary=Street.STOPS[category]
		if not act(B if category=="dish" else A,"build",stop.cell,stop.kind):finish();return
	var vendor:=Market.active_cell(world.state)
	expect(world.shop_street_view().complete and not world.shop_street_view().open,"The completed shops wait for their first trading day")
	if not act(A,"market_stock",vendor,"radish:1") or not act(A,"market_open",vendor):finish();return
	expect(not world.shop_street_view().open,"One category is not a full shopping street")
	if not act(B,"market_stock",vendor,"soup:1") or not act(B,"market_stock",vendor,"market_bouquet:1"):finish();return
	expect(not world.shop_street_view().open,"A seller's unopened stock does not count")
	if not act(B,"market_open",vendor):finish();return
	var busy:=world.shop_street_view()
	expect(busy.open and busy.stocked.size()==3,"Two ordinary sellers' live stock opens the three stalls")
	expect(not JSON.stringify(busy).contains(A) and not JSON.stringify(busy).contains(B),"View omits player identities and private records")
	if not act(B,"market_take",vendor,"market_bouquet:1"):finish();return
	expect(not world.shop_street_view().open,"Taking the last flower off an open stall withdraws the street gathering")
	if not act(B,"market_stock",vendor,"market_bouquet:1"):finish();return
	expect(world.shop_street_view()==busy,"Putting back the flower opens the gathering again")
	expect(world.save(),"Persist the ordinary construction and market records")
	var next:=World.new()
	if expect(next.load_world(path),"The finished, open shopping street reloads using the old save schema"):
		world=next
		expect(world.shop_street_view()==busy,"The public view is identical after reload")
		expect(not world.state.has(Street.VIEW_KEY),"No redundant project records are stored")
	var removed:Vector2i=slots[2]
	if not act(A,"remove",removed):finish();return
	var broken:=world.shop_street_view()
	expect(not broken.complete and not broken.open and broken.paved==6,"The street closes if its access path is broken")
	if not act(A,"build",removed,"path"):finish();return
	var seam:=str(World.EDGE_GRID.SIDE_E)
	if not act(A,"build_edge",removed,"edge_wall|"+seam):finish();return
	var walled:=world.shop_street_view()
	expect(walled.paved==7 and not walled.connected and not walled.open,"A single fenced seam splits the fully paved street")
	if not act(A,"remove_edge",removed,seam):finish();return
	expect(world.shop_street_view().open,"Taking out the fence reconnects the street")
	var approach:Vector2i=Street.STOPS.flower.cell+Vector2i.DOWN
	var north:=str(World.EDGE_GRID.SIDE_N)
	if not act(A,"build_edge",approach,"edge_wall|"+north):finish();return
	expect(not world.shop_street_view().open,"A fence between a storefront and its walkway closes the event")
	if not act(A,"remove_edge",approach,north):finish();return
	expect(world.shop_street_view().open,"The open storefront seam restores access")
	world.state.time=4325.0
	Market.step(world.state)
	expect(world.shop_street_view().complete and not world.shop_street_view().open,"At settlement the road and signs remain and the market gathering closes")
	finish()

func finish()->void:
	for suffix:String in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("SHOP_STREET_PROJECT checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
