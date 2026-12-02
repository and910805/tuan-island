extends "res://tests/test_manual_harvest_capacity_session.gd"
## T087 sampling of notices and authoritative snapshots for shared chest and crop operations.
## Positions, permitted season, building wood and maturity are test fixtures.
## Four real local WebSocket peers receive snapshots in one Godot process.

const SAMPLES_PER_ACTION:=50
const REQUEST_INTERVAL_US:=160000
const OBSERVER_TOKENS:=["interaction-latency-observer-one","interaction-latency-observer-two"]
class TimedServer extends "res://scripts/session.gd":
	var trace:Dictionary={}
	var tracing:=false
	var compare_unshared:=false
	var fixed_periodic_clock:=false
	var immediate_action_broadcasts:=false
	var track_batches:=false
	var action_batches:=0
	var observer_batches:=0
	var periodic_batches:=0
	var near_periodic_batches:=0
	var last_action_batch_usec:=-1

	func _action(id:int,sequence:int,action:String,p:Vector2i,extra:String)->void:
		tracing=trace.get("peer",-1)==id and trace.get("sequence",-1)==sequence
		if tracing:trace.server_in=Time.get_ticks_usec()
		super._action(id,sequence,action,p,extra)
		if tracing:trace.server_done=Time.get_ticks_usec()
		tracing=false

	func _send_snapshot(id:int)->void:
		if tracing and not trace.has("first_peer"):trace.first_peer=id
		super._send_snapshot(id)
		if tracing and trace.peer==id:trace.server_out=Time.get_ticks_usec()

	func _publish_action_snapshot(id:int)->void:
		if compare_unshared or fixed_periodic_clock or immediate_action_broadcasts:
			_broadcast_snapshots(id)
			return
		if tracing:trace.actor_sent_first=true
		super._publish_action_snapshot(id)

	func _broadcast_snapshots(requester:=0,defer_solo:=false,already_current:=0)->void:
		var saved_clock:=broadcast_clock
		if compare_unshared and requester!=0:
			# Reproduce the previous action path within the same test workload.
			for peer_id in peers:_send_snapshot(peer_id)
		else:
			super._broadcast_snapshots(requester,defer_solo,already_current)
		if fixed_periodic_clock and requester!=0:broadcast_clock=saved_clock
		if tracing and requester==trace.peer:trace.broadcast_clock_after=broadcast_clock
		if not track_batches:return
		if requester!=0 or already_current!=0:
			action_batches+=1
			if already_current!=0:observer_batches+=1
			last_action_batch_usec=Time.get_ticks_usec()
		else:_count_periodic_batch()

	func _send_periodic_snapshot_group(recipients:Array) -> void:
		super._send_periodic_snapshot_group(recipients)
		if track_batches:_count_periodic_batch()

	func _count_periodic_batch() -> void:
		periodic_batches+=1
		if last_action_batch_usec>=0 and Time.get_ticks_usec()-last_action_batch_usec<50000:
			near_periodic_batches+=1

var observers:Array[Client]=[]
var timings:Dictionary={}
var phases:Dictionary={}
var server_action_times:Dictionary={}
var last_request_us:Dictionary={}
var soak_seconds:=0.0
var compare_unshared:=false
var fixed_periodic_clock:=false
var immediate_action_broadcasts:=false

func _initialize()->void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--soak-seconds="):soak_seconds=maxf(0.0,float(argument.get_slice("=",1)))
		elif argument=="--unshared-action-snapshots":compare_unshared=true
		elif argument=="--fixed-periodic-clock":fixed_periodic_clock=true
		elif argument in ["--immediate-action-broadcasts","--immediate-farm-broadcasts"]:immediate_action_broadcasts=true
	create_timer(150.0+soak_seconds,true,false,true).timeout.connect(_watchdog)
	run.call_deferred()

func run()->void:
	var completed:=await scenario()
	expect(completed,"latency scenario completed")
	if is_instance_valid(server):
		print("INTERACTION_BATCHES action=%d periodic=%d periodic_within_50ms_of_action=%d observers=%d"%[
			server.action_batches,server.periodic_batches,server.near_periodic_batches,server.observer_batches])
		server.track_batches=false
	for observer in observers:
		await leave(observer)
	await teardown()
	if failures==0:expect(remove_folder(),"temp fixture removed")
	for action in timings:
		var samples:Array=timings[action]
		samples.sort()
		print("INTERACTION_TIMING action=%s count=%d p50_ms=%d p95_ms=%d max_ms=%d samples=%s"%[
			action,samples.size(),percentile(samples,0.5),percentile(samples,0.95),int(samples.back()),JSON.stringify(samples)])
	for action in phases:
		print("INTERACTION_PHASE action=%s samples_us=%s"%[action,JSON.stringify(phases[action])])
		print("INTERACTION_SERVER_ACTION action=%s samples_us=%s"%[action,JSON.stringify(server_action_times[action])])
	finished=true
	print("INTERACTION_LATENCY checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))

static func percentile(samples:Array,fraction:float)->int:
	return int(samples[ceili(samples.size()*fraction)-1])

func start_server()->int:
	server_branch=new_branch("Server")
	server=TimedServer.new()
	server.compare_unshared=compare_unshared
	server.fixed_periodic_clock=fixed_periodic_clock
	server.immediate_action_broadcasts=immediate_action_broadcasts
	server_branch.add_child(server)
	for attempt in 8:
		var port:=randi_range(31000,58000)
		if server.host(port,"",save_path,KEY,"127.0.0.1",true,"websocket")==OK:return port
	return 0

func scenario()->bool:
	folder=OS.get_environment("TEMP").path_join("interaction-latency-%s"%Crypto.new().generate_random_bytes(8).hex_encode())
	if not expect(DirAccess.make_dir_recursive_absolute(folder)==OK,"temp world directory created"):return false
	save_path=folder.path_join("world.json")
	if not expect(find_layout(),"shared interaction cell found"):return false
	var w:=fresh_probe()
	w.state.time=T_SUMMER1
	w.state.players[ALPHA].x=a_spot.x
	w.state.players[ALPHA].y=a_spot.y
	w.state.players[BETA].x=b_spot.x
	w.state.players[BETA].y=b_spot.y
	w.state.players[ALPHA].inventory.wood+=20
	for token in OBSERVER_TOKENS:
		w.add_player(token,"observer")
		w.state.players[token].x=b_spot.x
		w.state.players[token].y=b_spot.y
	w.save_path=save_path
	if not expect(w.save() and disk_valid(read_disk()),"test fixture saved and validated"):return false
	var port:=start_server()
	if not expect(port>0,"WebSocket server listening"):return false
	alpha=await join("alpha",ALPHA,port)
	beta=await join("beta",BETA,port)
	for index in OBSERVER_TOKENS.size():
		observers.append(await join("observer%d"%index,OBSERVER_TOKENS[index],port))
	if not expect(joined(alpha) and joined(beta) and observers.all(joined),"four WebSocket clients joined"):return false
	server.track_batches=true
	if not await measure(alpha,"build","chest",false):return false
	if not await measure(alpha,"deposit","wood",false):return false
	for index in SAMPLES_PER_ACTION:
		var client:=alpha if index%2==0 else beta
		if not await measure(client,"withdraw","wood",true):return false
		# Return the very same item through the production action.
		if not await measure(client,"deposit","wood",false):return false
	if not await measure(alpha,"withdraw","wood",false):return false
	if not await measure(alpha,"remove","",false):return false
	if not await measure(alpha,"hoe","",false):return false
	if not await measure(alpha,"seed","wheat",false):return false
	var ripe:=srv_crop(k1)
	ripe.merge({"growth":float(World.CROPS.wheat.time),"harvest_access":"island"},true)
	for index in SAMPLES_PER_ACTION:
		server.world.state.crops[k1]=ripe.duplicate(true)
		var client:=alpha if index%2==0 else beta
		if not await measure(client,"harvest","",true):return false
	expect(srv_wheat(ALPHA)==50 and srv_wheat(BETA)==50,"the fifty measured harvests each pay two wheat")
	expect(srv_crop(k1).kind=="","last plot consumed exactly once")
	expect(await wait_until(func():
		return wheat(alpha)==50 and wheat(beta)==50 and observers.all(func(c):return c.crop(k1).get("kind","missing")=="")
	,5.0),"balances and last harvested plot visible to clients")
	if soak_seconds>0.0:return await soak(port,ripe)
	return true

func soak(port:int,ripe:Dictionary)->bool:
	var nearby:=soak_build_sites()
	if not expect(nearby.size()>=2,"two buildable sites in reach of both islander positions"):return false
	var chest:Vector2i=nearby[0]
	var floor_tile:Vector2i=nearby[1]
	var chest_key:=World.key(chest)
	var floor_key:=World.key(floor_tile)
	for build in [[chest,"chest"],[floor_tile,"floor"]]:
		# Seed the phase's construction stock once. Transfers and construction use normal RPCs.
		for item in World.BUILD[build[1]]:
			if item!="name":World.give(srv_player(ALPHA).inventory,item,int(World.BUILD[build[1]][item]))
		if not await measure(alpha,"build",build[1],false,build[0]):return false
	if not await measure(alpha,"deposit","wood",false,chest):return false
	var people:Array[Client]=[alpha,beta]
	people.append_array(observers)
	var expected_wheat:Array[int]=[]
	var expected_wood:Array[int]=[]
	for client in people:
		expected_wheat.append(int(srv_player(client.token).inventory.get("wheat",0)))
		expected_wood.append(int(srv_player(client.token).inventory.get("wood",0)))
	var started:=Time.get_ticks_msec()
	var cycles:=0
	var next_report:=0
	var starting_changes:=people.map(func(client):return client.changes)
	while float(Time.get_ticks_msec()-started)<soak_seconds*1000.0:
		var index:=cycles%people.size()
		var actor:=people[index]
		if not await measure(actor,"withdraw","wood",false,chest):return false
		if not await measure(actor,"deposit","wood",false,chest):return false
		server.world.state.crops[k1]=ripe.duplicate(true)
		if not await measure(actor,"harvest","",false):return false
		expected_wheat[index]+=2
		if not await measure(alpha,"remove","",false,floor_tile):return false
		if not await measure(alpha,"build","floor",false,floor_tile):return false
		if not expect(int(server.world.state.objects[chest_key].items.wood)==1 and server.world.state.ground[floor_key].type=="floor","shared chest and floor consistent after cycle %d"%cycles):return false
		for player_index in people.size():
			var inv:Dictionary=srv_player(people[player_index].token).inventory
			if not expect(int(inv.get("wood",0))==expected_wood[player_index] and int(inv.get("wheat",0))==expected_wheat[player_index],"exact wood and wheat for player %d after cycle %d"%[player_index,cycles]):return false
		cycles+=1
		var elapsed:=int((Time.get_ticks_msec()-started)/1000.0)
		if elapsed>=next_report:
			print("INTERACTION_SOAK_PROGRESS elapsed=%d cycles=%d clients=%d"%[elapsed,cycles,people.size()])
			next_report=elapsed+60
		await pause(4.0)
	if not expect(await wait_until(func():
		for index in people.size():
			var client:=people[index]
			if client.session.own_id.is_empty() or client.changes<=starting_changes[index]:return false
			if not soak_snapshot(client,chest_key,floor_key,expected_wheat[index],expected_wood[index]):return false
		return true
	,8.0),"four clients see the same final boxes and buildings with correct bags"):return false
	var elapsed_ms:=Time.get_ticks_msec()-started
	await leave(observers.back())
	observers[-1]=await join("returned",OBSERVER_TOKENS.back(),port)
	if not expect(joined(observers.back()) and await wait_until(func():
		return soak_snapshot(observers.back(),chest_key,floor_key,expected_wheat.back(),expected_wood.back())
	,8.0),"fourth client rejoins with the same inventory and structures"):return false
	var disk:Variant=read_disk()
	if not expect(disk_valid(disk) and disk.objects[chest_key].items.wood==1 and disk.ground[floor_key].type=="floor","saved chest and floor validate"):return false
	for index in people.size():
		var inv:Dictionary=disk.players[people[index].token].inventory
		expect(int(inv.get("wood",0))==expected_wood[index] and int(inv.get("wheat",0))==expected_wheat[index],"saved totals match player %d"%index)
	print("INTERACTION_SOAK_COMPLETE elapsed_ms=%d cycles=%d clients=4"%[elapsed_ms,cycles])
	return true

func soak_snapshot(client:Client,chest_key:String,floor_key:String,wheat_held:int,wood_held:int)->bool:
	var snapshot:Dictionary=client.session.snapshot
	return (int(client.bag().get("wheat",0))==wheat_held and int(client.bag().get("wood",0))==wood_held
		and int(snapshot.get("objects",{}).get(chest_key,{}).get("items",{}).get("wood",0))==1
		and snapshot.get("ground",{}).get(floor_key,{}).get("type","")=="floor")

func soak_build_sites()->Array[Vector2i]:
	var w:World=server.world
	var candidates:Array[Vector2i]=[]
	for y in range(plot.y-2,plot.y+2):
		for x in range(plot.x-2,plot.x+2):
			var tile:=Vector2i(x,y)
			var at:=centre(tile)
			var key:=World.key(tile)
			var distance_a:=at.distance_to(a_spot)
			var distance_b:=at.distance_to(b_spot)
			if minf(distance_a,distance_b)<0.8 or maxf(distance_a,distance_b)>3.0:continue
			if not w.is_land(tile) or w.water(tile) or w.protected(tile) or w.resource(tile)!="":continue
			if w.state.crops.has(key) or w.state.objects.has(key) or w.state.ground.has(key):continue
			candidates.append(tile)
	return candidates

func measure(client:Client,action:String,extra:String,record:bool,target:=Vector2i(-1,-1))->bool:
	# A fast control run should stay below the production rate limit. Pace
	# submissions before the clock starts, as in the delayed run.
	var ready_at:=int(last_request_us.get(client.token,0))+REQUEST_INTERVAL_US
	while Time.get_ticks_usec()<ready_at:await process_frame
	var mark:=client.notices.size()
	var cell:=plot if target.x<0 else target
	var snapshot_at:=[-1]
	var confirmed:Callable
	var observer_times:Dictionary={}
	var observer_callbacks:Dictionary={}
	if record:
		var key:=World.key(cell)
		var item:="wood" if action=="withdraw" else "wheat"
		var gain:=1 if action=="withdraw" else int(World.CROPS.wheat.yield)
		var amount:=int(srv_player(client.token).inventory.get(item,0))+gain
		confirmed=func(data:Dictionary,id:String):
			if snapshot_at[0]>=0:return
			var held:int=int(data.get("players",{}).get(id,{}).get("inventory",{}).get(item,0))
			var target_updated:bool
			if action=="withdraw":
				target_updated=int(data.get("objects",{}).get(key,{}).get("items",{}).get(item,0))==0
			else:
				target_updated=data.get("crops",{}).get(key,{}).get("kind","missing")==""
			if held==amount and target_updated:snapshot_at[0]=Time.get_ticks_usec()
		client.session.changed.connect(confirmed)
		var old_event:int=server.tool_action_counter
		var actor:String=client.session.own_id
		for observer:Client in observers:
			var callback:=func(data:Dictionary,_id:String):
				if observer_times.has(observer):return
				if action=="withdraw":
					var container:Dictionary=data.get("objects",{}).get(key,{})
					var player:Dictionary=data.get("players",{}).get(actor,{})
					if container.has("items") and int(container.items.get(item,0))==0 and not player.is_empty() and not player.has("inventory"):
						observer_times[observer]=Time.get_ticks_usec()
					return
				if data.get("crops",{}).get(key,{}).get("kind","missing")!="":return
				for event:Dictionary in data.get("tool_actions",{}).get("events",[]):
					if event.n>old_event and event.actor==actor and event.tool=="harvest" and Vector2i(event.x,event.y)==cell:
						observer_times[observer]=Time.get_ticks_usec()
						break
			observer_callbacks[observer]=callback
			observer.session.changed.connect(callback)
		server.trace={"peer":client.session.multiplayer.get_unique_id(),"sequence":client.session.counter+1}
	var started:=Time.get_ticks_usec()
	last_request_us[client.token]=started
	client.session.perform(action,cell,extra)
	var received:=await wait_until(func():return client.notices.size()>mark,5.0)
	var elapsed:=roundi(float(Time.get_ticks_usec()-started)/1000.0)
	var accepted:=received and bool(client.notices[mark][1])
	var snapshot_received:=true
	if record:
		snapshot_received=accepted and await wait_until(func():return snapshot_at[0]>=started,5.0)
		client.session.changed.disconnect(confirmed)
	var observers_received:=true
	if not observer_callbacks.is_empty():
		observers_received=accepted and await wait_until(func():return observer_times.size()==observers.size(),5.0)
		for observer:Client in observer_callbacks:
			observer.session.changed.disconnect(observer_callbacks[observer])
	if not expect(received,action+" receives a server notice"):return false
	if not expect(bool(client.notices[mark][1]),action+" accepted: "+str(client.notices[mark][0])):return false
	if record:
		if not expect(snapshot_received,action+" receives matching inventory and world state"):return false
		if not expect(observers_received,action+" reaches both observers with current world data and privacy intact"):return false
		var server_in:=int(server.trace.get("server_in",-1))
		var server_out:=int(server.trace.get("server_out",-1))
		var server_done:=int(server.trace.get("server_done",-1))
		var client_in:=int(snapshot_at[0])
		if not expect(started<=server_in and server_in<=server_out and server_out<=client_in,action+" reports ordered client and server timing points"):return false
		if not expect(server_done>=server_out and (compare_unshared or server.trace.get("first_peer",-1)==server.trace.peer),action+" server finishes and queues the requester first"):return false
		if not (compare_unshared or fixed_periodic_clock or immediate_action_broadcasts):
			if not expect(server.trace.get("actor_sent_first",false),action+" sends the actor before coalescing observers"):return false
		if not expect(compare_unshared or fixed_periodic_clock or server.trace.get("actor_sent_first",false) or server.trace.get("broadcast_clock_after")==0.0,action+" resets the periodic clock after a full broadcast"):return false
		if not phases.has(action):phases[action]=[]
		phases[action].append([server_in-started,server_out-server_in,client_in-server_out])
		if not server_action_times.has(action):server_action_times[action]=[]
		server_action_times[action].append(server_done-server_in)
		server.trace.clear()
		record_timing(action,elapsed)
		record_timing(action+"_snapshot",roundi(float(snapshot_at[0]-started)/1000.0))
		var latest:int=observer_times.values().max()
		record_timing(action+"_observers",roundi(float(latest-started)/1000.0))
	return true

func record_timing(action:String,elapsed:int)->void:
	if not timings.has(action):timings[action]=[]
	timings[action].append(elapsed)
