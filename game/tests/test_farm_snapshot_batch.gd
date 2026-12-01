extends SceneTree

const World=preload("res://scripts/world.gd")

class Probe extends "res://scripts/session.gd":
	var deliveries:Array[Array]=[]

	func _ready() -> void:
		set_physics_process(false)

	func _send_snapshot(id:int) -> void:
		deliveries.append([id,int(world.state.time)])

var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(value:bool,description:String) -> void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+description)

func run() -> void:
	var server:=Probe.new()
	server.world=World.new()
	server.peers={2:"farmer-a",3:"farmer-b",4:"observer"}
	root.add_child(server)

	server.world.state.time=1.0
	server._publish_farm_snapshot(2)
	check(server.deliveries==[[2,1]],"the first farmer gets the captured state immediately")
	server.world.state.time=2.0
	server._publish_farm_snapshot(3)
	check(server.deliveries==[[2,1],[3,2]],"the second farmer gets the new state immediately")
	await process_frame
	check(server.deliveries==[[2,1],[3,2],[2,2],[4,2]],"older observers get one latest update and the newest farmer is skipped")
	check(server.broadcast_clock==0.0,"the observer update satisfies the periodic broadcast schedule")

	server.deliveries.clear()
	server.world.state.time=3.0
	server._publish_farm_snapshot(2)
	server.world.state.time=4.0
	server._publish_farm_snapshot(2)
	await process_frame
	check(server.deliveries==[[2,3],[2,4],[3,4],[4,4]],"repeated same-farmer actions preserve both of the actor's updates")

	server.deliveries.clear()
	server.world.state.time=5.0
	server._publish_farm_snapshot(2)
	server.world.state.time=6.0
	server._broadcast_snapshots(3)
	await process_frame
	check(server.deliveries==[[2,5],[3,6],[2,6],[4,6]],"an ordinary full broadcast supersedes the deferred update")

	server.deliveries.clear()
	server.world.state.time=7.0
	server._publish_farm_snapshot(2)
	server.shutting_down=true
	await process_frame
	check(server.deliveries==[[2,7]],"shutdown prevents an outstanding observer update")
	server.free()
	print("FARM_SNAPSHOT_BATCH_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
