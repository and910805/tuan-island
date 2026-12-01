extends SceneTree
## T093: fixed-site production cycles through gameplay actions. The mine floor,
## reinforced pick and standing spots are fixtures. Travel is excluded.
const World:=preload("res://scripts/world.gd")
const Mines:=World.MINES
const Gold:=World.GOLD_PANNING
const PLAYER:="mine-income"
var checks:=0
var failures:=0
var serial:=0

func expect(ok:bool,message:String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
	return ok

func action(world:World,id:String,cell:Vector2i,extra:String="") -> Dictionary:
	serial+=1
	return world.act(PLAYER,"income-%d"%serial,id,cell,extra)

func stand(world:World,region:String,cell:Vector2i) -> void:
	var person:Dictionary=world.state.players[PLAYER]
	person.region=region
	person.x=cell.x-0.5
	person.y=cell.y+0.5

func measure_mine(depth:int,prices:Dictionary) -> void:
	var world:=World.new()
	world.add_player(PLAYER,"試算礦工")
	world.state.mine_depths.unlocked=depth
	var person:Dictionary=world.state.players[PLAYER]
	person.inventory.reinforced_pick=1
	var initial:Dictionary=person.inventory.duplicate()
	var node:Vector2i=Mines.NODES[0]
	stand(world,Mines.IDS[depth-1],node)
	for i in range(3):
		if i>0:
			expect(not action(world,"mine_extract",node).ok,"A depleted node refuses immediate extraction")
			expect(world.step(Mines.COOLDOWN,true),"Wait for the same node to recover")
		if not expect(action(world,"mine_extract",node).ok,"Mine extraction succeeds at B%d"%depth):return
	var ore:String=Mines.ORES[depth-1]
	var expected:={ore:3*Mines.YIELDS[depth-1]}
	for item:String in Mines.finds(depth):expected[item]=int(expected.get(item,0))+3
	var gained:={}
	for item:String in person.inventory:
		var amount:=int(person.inventory[item])-int(initial.get(item,0))
		if amount!=0:gained[item]=amount
	expect(gained==expected,"Three strikes yield the exact primary ore and all finds at B%d"%depth)
	var energy:=100-int(person.mine_energy)
	expect(energy==3*Mines.energy_cost(depth),"Energy is charged for each strike")
	var seconds:=float(world.state.time)
	expect(is_equal_approx(seconds,2.0*Mines.COOLDOWN),"Elapsed clock is the two same-node cooldowns")

	var box:=World.SHIPPING.cell_for(world.state)
	stand(world,World.REGIONS.HOME,box)
	var coins:=int(person.coins)
	var lines:=[]
	var gross:=0
	var unpriced:=PackedStringArray()
	for item:String in gained:
		var quantity:int=gained[item]
		if prices.has(item):
			lines.append([item,quantity])
			gross+=int(prices[item])*quantity
		else:
			unpriced.append(item)
			var before:Dictionary=person.inventory.duplicate()
			var sale:=action(world,"ship",box,JSON.stringify([[[item,quantity]],0]))
			expect(not sale.ok and person.coins==coins and person.inventory==before,"Unpriced find %s stays in inventory"%item)
	if not lines.is_empty():
		var sale:=action(world,"ship",box,JSON.stringify([lines,gross]))
		expect(sale.ok and int(person.coins)-coins==gross,"Shipping box pays the measured base value")
		for line:Array in lines:
			expect(int(person.inventory.get(line[0],0))==int(initial.get(line[0],0)),"Shipping only deducts the measured %s"%line[0])
	for item:String in unpriced:
		expect(int(person.inventory.get(item,0))==int(initial.get(item,0))+int(gained[item]),"Sale keeps unpriced %s"%item)
	print("MINE_INCOME floor=B%d gains=%s energy=%d seconds=%.0f gross=%d unsold=%s"%[
		depth,JSON.stringify(gained),energy,seconds,int(person.coins)-coins,JSON.stringify(unpriced)])

func measure_panning() -> void:
	var world:=World.new()
	world.add_player(PLAYER,"淘金旅人")
	stand(world,Gold.REGION,Gold.SITE)
	for i in range(3):
		for step:String in Gold.STEPS:
			if not expect(action(world,Gold.ACTION,Gold.SITE,step).ok,"Complete panning step "+step):return
	expect(not action(world,Gold.ACTION,Gold.SITE,"scoop").ok,"Fourth pan is blocked on the same day")
	var person:Dictionary=world.state.players[PLAYER]
	expect(int(person.inventory.get("gold_ore",0))==3,"Three pans yield three gold ore")
	var box:=World.SHIPPING.cell_for(world.state)
	stand(world,World.REGIONS.HOME,box)
	var before:=int(person.coins)
	expect(not action(world,"ship",box,JSON.stringify([[["gold_ore",3]],0])).ok,"Panned gold ore has no direct shipping price")
	expect(int(person.coins)==before and int(person.inventory.gold_ore)==3,"Refused sale keeps both coins and ore unchanged")
	print("PANNING_INCOME pans=3 actions=%d gold_ore=3 gross=0"%[3*Gold.STEPS.size()])

func _initialize() -> void:
	var prices:=World.SHIPPING.prices(World.CROPS,World.FISH,World.OTHER_SALES)
	for depth in range(1,Mines.MAX_DEPTH+1):measure_mine(depth,prices)
	measure_panning()
	print("MINE_INCOME_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
