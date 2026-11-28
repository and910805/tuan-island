extends SceneTree
## Isolated save, real World actions. The test seeds grown flowers and a workbench.
const World=preload("res://scripts/world.gd")
const Goods=preload("res://scripts/market_merchandise.gd")
const Market=preload("res://scripts/market_stall.gd")
const ACTOR:="merchandise-builder"
const TYPES:=["market_bouquet","market_flower_box","market_woven_mat"]
const BENCH:=Vector2i(41,35)
const BOX:=Vector2i(47,27)
const MAT:=Vector2i(48,27)
const HALF:=Vector2(0.5,0.5)
const FLOWER_DAY:=2
const EXACT_PRICES:={"market_bouquet":84,"market_flower_box":97,"market_woven_mat":31}
var world:World
var checked:=0
var failed:=0
var serial:=0
var path:="user://market-merch-%d.json"%OS.get_process_id()

func _initialize()->void:
	run.call_deferred()

func expect(good:bool,description:String)->bool:
	checked+=1
	if good:return true
	failed+=1
	push_error(description)
	return false

func person()->Dictionary:
	return world.state.players[ACTOR]

func bag(item:String)->int:
	return int(person().inventory.get(item,0))

func stand(cell:Vector2i)->void:
	var tile:=Vector2(cell)+HALF
	person().x=tile.x
	person().y=tile.y

func perform(verb:String,cell:Vector2i,arg:="")->Dictionary:
	serial+=1
	return world.act(ACTOR,"merchandise-%d"%serial,verb,cell,arg)

func do(verb:String,cell:Vector2i,arg:="")->bool:
	var result:=perform(verb,cell,arg)
	return expect(result.get("ok",false),"%s %s. %s"%[verb,arg,str(result.get("message",""))])

func run()->void:
	world=World.new()
	world.save_path=path
	world.state.picnic=true
	world.state.board=true
	world.state.time=FLOWER_DAY*1440.0+720.0
	world.add_player(ACTOR,"攤主")
	var materials:={"bluebell":2,"orange_blossom":2,"plank":4,"fiber":4}
	person().inventory.merge(materials,true)
	for item:String in ["wood","stone"]:person().inventory[item]=World.BUILD.bench[item]
	stand(BENCH+Vector2i.DOWN)
	if not do("build",BENCH,"bench"):finish();return
	if not expect(world.save() and World.new().load_world(path),"The standard workbench fixture reloads before adding merchandise"):finish();return
	var shipping:=World.SHIPPING.prices(World.CROPS,World.FISH,World.OTHER_SALES,true)
	for kind:String in TYPES:
		expect(not shipping.has(kind),"The merchandise %s is absent from shipping prices"%kind)
		expect(Market.sellable(kind,shipping),"The market can sell %s with an explicit shipping table"%kind)
		expect(World.ITEM_CATALOG.is_known(kind),"Item catalog recognizes "+kind)
		if not do("craft",BENCH,kind):finish();return
		expect(bag(kind)==1,"The workbench produces one "+kind)
	for material:String in materials:
		expect(bag(material)==0,"Crafting consumed the stated amount of "+material)
	expect(not perform("craft",BENCH,TYPES[0]).get("ok",false) and bag(TYPES[0])==1,"Insufficient materials do not create a second bouquet")
	for placement:Array in [[BOX,TYPES[1],true],[MAT,TYPES[2],false]]:
		var tile:Vector2i=placement[0]
		var kind:String=placement[1]
		stand(tile+Vector2i(0,2))
		if not do("build",tile,kind):finish();return
		expect(world.state.objects.get(World.key(tile),{}).get("type","")==kind and bag(kind)==0,"Placing exchanges the crafted item for a real decoration")
		expect(world.can_stand(Vector2(tile)+HALF)!=bool(placement[2]),"The box is solid and the mat is passable")
		expect(world.save(),"Save a displayed "+kind)
		var reloaded:=World.new()
		expect(reloaded.load_world(path) and reloaded.state.objects.get(World.key(tile),{}).get("type","")==kind,"The placed piece survives reloading")
		if not do("remove",tile):finish();return
		expect(not world.state.objects.has(World.key(tile)) and bag(kind)==1,"Taking down returns exactly one crafted piece")
	var stall:=Market.active_cell(world.state)
	stand(stall+Vector2i.DOWN)
	for kind:String in TYPES:
		if not do("market_stock",stall,kind+":1"):finish();return
		expect(bag(kind)==0,"Stocking takes one item out of the bag")
	expect(not perform("market_stock",stall,"weather_vane:1").get("ok",false),"Unlisted furnishings cannot be stocked")
	if not do("market_take",stall,TYPES[1]+":1") or not do("market_stock",stall,TYPES[1]+":1"):finish();return
	var view:=Market.view(world.state,ACTOR,shipping)
	for kind:String in TYPES:
		expect(int(view.prices.get(kind,{}).get("price",0))==int(EXACT_PRICES[kind]),"Exact public price on the flower day: "+kind)
	if not do("market_open",stall):finish();return
	expect(world.save(),"Save while the shop is trading")
	var next:=World.new()
	if not expect(next.load_world(path),"The active merchandise stall passes save validation"):finish();return
	world=next
	world.state.time=(FLOWER_DAY+1)*1440.0+5.0
	expect(Market.step(world.state,shipping),"Normal settlement processes the closed day")
	var report:=Market.record(person()).report as Dictionary
	expect(report.get("sold",{})=={TYPES[0]:1,TYPES[1]:1,TYPES[2]:1},"All three kinds sell in the normal visitor loop")
	var total:=0
	for value:int in EXACT_PRICES.values():total+=value
	expect(int(report.get("coins",0))==total,"The actual settlement matches the displayed amounts")
	var before:=int(person().coins)
	if not do("market_collect",stall):finish();return
	expect(int(person().coins)==before+total,"Collect raises the owner's balance once")
	expect(not perform("market_collect",stall).get("ok",false),"Cannot collect the same till twice")
	expect(world.save() and World.new().load_world(path),"Reopen the settled report with the three goods")
	finish()

func finish()->void:
	for suffix:String in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("MARKET_MERCHANDISE checks=%d failures=%d"%[checked,failed])
	quit(int(failed>0 or checked==0))
