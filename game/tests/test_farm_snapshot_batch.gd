extends SceneTree

const World=preload("res://scripts/world.gd")

class Probe extends "res://scripts/session.gd":
	var deliveries:Array[Array]=[]
	var observed_events:Dictionary={}

	func _ready() -> void:
		set_physics_process(false)

	func _send_snapshot(id:int) -> void:
		deliveries.append([id,int(world.state.time)])
		if id==4:
			for event:Dictionary in tool_action_view(world.player_region(peers[id])).events:
				observed_events[event.n]=true

var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(value:bool,description:String) -> void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+description)

func check_periodic_delivery() -> void:
	var server:=Probe.new()
	server.world=World.new()
	server.headless=true
	for id in range(2,10):server.peers[id]="player-%d"%id
	root.add_child(server)
	server._publish_periodic_snapshots(0.1)
	check(server.deliveries.map(func(row):return row[0])==[2,3,4,5],"the first half is published in the initial tick")
	server.peers.erase(6)
	server.peers[10]="late-arrival"
	server.deliveries.clear()
	server._publish_periodic_snapshots(0.04)
	check(server.deliveries.is_empty(),"the second half waits for its slot")
	server._publish_periodic_snapshots(0.01)
	check(server.deliveries.map(func(row):return row[0])==[7,8,9],"the second half skips departed recipients")
	server.deliveries.clear()
	server._publish_periodic_snapshots(0.05)
	check(server.deliveries.map(func(row):return row[0])==[2,3,4,5],"the first half keeps its 100 ms interval")
	server.deliveries.clear()
	server._publish_periodic_snapshots(0.05)
	check(server.deliveries.map(func(row):return row[0])==[7,8,9,10],"the next rotation includes new peers")
	server._publish_periodic_snapshots(0.05)
	server._broadcast_snapshots(2)
	server.deliveries.clear()
	server._publish_periodic_snapshots(0.05)
	check(server.deliveries.is_empty(),"a full action broadcast clears the unfinished periodic update")
	server.peers={2:"one",3:"two",4:"three"}
	server._publish_periodic_snapshots(0.05)
	check(server.deliveries.map(func(row):return row[0])==[2,3,4],"a small room still receives one full update every 100 ms")
	server.free()

func run() -> void:
	var server:=Probe.new()
	server.world=World.new()
	server.peers={2:"farmer-a",3:"farmer-b",4:"observer"}
	root.add_child(server)

	server.world.state.time=1.0
	server._publish_action_snapshot(2)
	check(server.deliveries==[[2,1]],"the first farmer gets the captured state immediately")
	server.world.state.time=2.0
	server._publish_action_snapshot(3)
	check(server.deliveries==[[2,1],[3,2]],"the second farmer gets the new state immediately")
	await process_frame
	check(server.deliveries==[[2,1],[3,2],[2,2],[4,2]],"older observers get one latest update and the newest farmer is skipped")
	check(server.broadcast_clock==0.0,"the observer update satisfies the periodic broadcast schedule")

	server.deliveries.clear()
	server.world.state.time=3.0
	server._publish_action_snapshot(2)
	server.world.state.time=4.0
	server._publish_action_snapshot(2)
	await process_frame
	check(server.deliveries==[[2,3],[2,4],[3,4],[4,4]],"repeated same-farmer actions preserve both of the actor's updates")

	server.deliveries.clear()
	server.world.state.time=5.0
	server._publish_action_snapshot(2)
	server.world.state.time=6.0
	server._broadcast_snapshots(3)
	await process_frame
	check(server.deliveries==[[2,5],[3,6],[2,6],[4,6]],"an ordinary full broadcast supersedes the deferred update")

	server.deliveries.clear()
	var event_count:=Probe.TOOL_ACTION_MAX+5
	for index in event_count:
		server._record_tool_action("farmer-a","build",Vector2i(index,20),"floor")
		server._publish_action_snapshot(2)
	await process_frame
	var received_ids:Array=server.observed_events.keys()
	received_ids.sort()
	check(received_ids==range(1,event_count+1),"a burst longer than the event history reaches observers without gaps")
	check(server.deliveries.filter(func(row):return row[0]==4).size()==2,"a long burst still uses only two observer snapshots")
	server.deliveries.clear()
	server.observed_events.clear()
	for index in 2:
		server._record_tool_action("farmer-a","build",Vector2i(index,21),"floor")
		server._publish_action_snapshot(2)
	await process_frame
	check(server.observed_events.has(event_count+1) and server.observed_events.has(event_count+2),"new events remain visible with a full history")
	check(server.deliveries.filter(func(row):return row[0]==4).size()==1,"discarding already published events does not force a second observer snapshot")

	server.deliveries.clear()
	server.world.state.time=7.0
	server._publish_action_snapshot(2)
	server.shutting_down=true
	await process_frame
	check(server.deliveries==[[2,7]],"shutdown prevents an outstanding observer update")
	server.free()
	check_periodic_delivery()
	print("FARM_SNAPSHOT_BATCH_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
