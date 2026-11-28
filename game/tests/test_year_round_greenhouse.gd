extends SceneTree
## Synthetic layouts isolate enclosure membership. Real construction and crop growth are tested in the Windows scene.

const World=preload("res://scripts/world.gd")
const Project=World.YEAR_GREENHOUSE
const Glass=World.GREENHOUSE_GLASS
const FIRST:=Vector2i(30,40)
const SECOND:=Vector2i(45,40)
const BED:=[Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]
var world:=World.new()
var checks:=0
var failures:=0

func _initialize()->void:
	run.call_deferred()

func expect(good:bool,message:String)->void:
	checks+=1
	if not good:
		failures+=1
		push_error(message)

func room(origin:Vector2i)->void:
	for tile:Vector2i in BED:
		world.state.roofs[World.key(origin+tile)]={"type":Glass.XINGHE_ROOF,"owner":"gardener"}
	for tile:Vector2i in [Vector2i(-1,0),Vector2i(-1,1),Vector2i(2,0),Vector2i(2,1),Vector2i(0,-1),Vector2i(1,-1),Vector2i(0,2),Vector2i(1,2)]:
		world.state.objects[World.key(origin+tile)]={"type":"wall","owner":"gardener"}

func plant(tile:Vector2i,kind:String,ripe:=true)->void:
	world.state.crops[World.key(tile)]={"kind":kind,"growth":World.CROPS[kind].time if ripe else 0.0,"owner":"gardener"}

func run()->void:
	expect(not world.year_greenhouse_view().ready,"Locked while the picnic and bridge have not been reached")
	world.state.board=true
	world.state.picnic=true
	expect(world.year_greenhouse_view().ready,"The board and picnic unlock the view on an earlier save")
	room(FIRST)
	room(SECOND)
	var kinds:Array=Project.CROP_FOR.values()
	for i in kinds.size():
		plant(FIRST+BED[i] if i<2 else SECOND+BED[i],kinds[i])
	var split:=world.year_greenhouse_view()
	expect(not split.complete and split.grown.size()==2,"Two separate greenhouses cannot combine their lists")
	for i in range(2,kinds.size()):plant(FIRST+BED[i],kinds[i],i!=3)
	var growing:=world.year_greenhouse_view()
	expect(not growing.complete and growing.planted.size()==4 and growing.grown.size()==3,"A real fourth seedling only counts as planted")
	plant(FIRST+BED[3],kinds[3])
	var complete:=world.year_greenhouse_view()
	expect(complete.complete and complete.grown==World.WEATHER.SEASONS and not complete.marker.is_empty(),"Four mature kinds in one connected sealed greenhouse earn the marker")
	expect(World.cell(complete.marker) in [FIRST,FIRST+Vector2i.RIGHT,FIRST+Vector2i.DOWN,FIRST+Vector2i.ONE],"The marker belongs to the winning room")
	var state:=JSON.stringify(world.state)
	complete.grown.clear()
	expect(world.year_greenhouse_view().grown.size()==4 and JSON.stringify(world.state)==state,"Mutating a projection does not mutate the world")
	world.state.ground[World.key(FIRST)]={"type":"floor","owner":"gardener","owner_visit":true}
	var private_room:=world.year_greenhouse_view()
	expect(not private_room.complete and private_room.marker=="","A visitor-restricted room is not announced publicly")
	world.state.ground.erase(World.key(FIRST))
	for tile:Vector2i in BED:world.state.roofs[World.key(FIRST+tile)].type=Glass.LEGACY_ROOF
	expect(not world.year_greenhouse_view().complete,"Loose old greenhouse tiles do not grant a modern display")
	for tile:Vector2i in BED:world.state.roofs[World.key(FIRST+tile)].type=Glass.XINGHE_ROOF
	world.state.objects.erase(World.key(FIRST+Vector2i.UP))
	expect(not world.year_greenhouse_view().complete,"A missing wall opens the room and withdraws the display")
	print("YEAR_GREENHOUSE_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
