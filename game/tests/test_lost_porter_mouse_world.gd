extends SceneTree

const World=preload("res://scripts/world.gd")
const Porter=World.PORTER
const ALPHA:="porter-test-alpha"
const BETA:="porter-test-beta"
var checks:=0
var failures:=0
var world:World

func _initialize()->void:
	var path:="user://porter-world-%d.json"%Time.get_ticks_usec()
	world=World.new()
	world.save_path=path
	world.add_player(ALPHA,"山城島民")
	world.add_player(BETA,"同行島民")
	outcome(ALPHA,"locked",0,false,"Other floors cannot start the escort")
	world.state.picnic=true
	world.state.board=true
	world.state.mine_depths.unlocked=6
	world.state.mine_depths.pumped=24
	place(ALPHA,Porter.DELIVERY)
	place(BETA,Porter.START)
	world.switch_region(Porter.REGION)
	var crate_key:=World.key(Porter.CRATE)
	world.state.objects[crate_key]={"type":"chest","owner":ALPHA,"items":{}}
	world.switch_region(World.REGIONS.HOME)
	expect(world.save(),"Legacy world with an occupied route saves")
	var reloaded:=World.new()
	expect(reloaded.load_world(path) and not reloaded.recovered_from_backup,"Legacy world without Porter progress loads from primary")
	world=reloaded
	outcome(BETA,"occupied",0,false,"Existing furniture keeps the encounter hidden")
	expect(world.act(ALPHA,"old-chest","remove",Porter.CRATE).ok,"Old furniture can still be removed")
	expect(not world.act(ALPHA,"new-chest","build",Porter.CRATE,"chest").ok,"New furniture cannot occupy the escort route")
	world.switch_region(Porter.REGION)
	var crate_center:=Vector2(Porter.CRATE)+Vector2(0.5,0.5)
	expect(not world.can_stand(crate_center) and world.can_stand(Porter.DELIVERY),"The supply crate is solid and its access is open")
	place(ALPHA,crate_center)
	world.move_player(ALPHA,Vector2.LEFT,0.05)
	var walker:Dictionary=world.state.players[ALPHA]
	expect(Vector2(walker.x,walker.y).distance_to(crate_center)>0.8,"A legacy player saved on the crate can step out")

	place(ALPHA,Porter.START)
	var start:=outcome(ALPHA,"begin",0,true,"Start at the mouse")
	expect(outcome(ALPHA,"begin",0,true,"Replaying a stored request is safe")==start,"Replay returns the same reply")
	outcome(ALPHA,"wrong-order",2,false,"Cannot skip the bend")
	expect(progress(BETA)==Porter.Stage.WAITING,"The second player's progress is independent")
	place(ALPHA,Porter.MIDDLE)
	outcome(ALPHA,"wait",1,true,"Wait at the bend")

	reloaded=World.new()
	expect(reloaded.load_world(path) and not reloaded.recovered_from_backup,"Mid-route main file loads")
	world=reloaded
	expect(progress(ALPHA)==Porter.Stage.TO_CRATE,"Escort resumes from the confirmed waypoint")
	place(ALPHA,Porter.DELIVERY)
	outcome(ALPHA,"deliver",2,true,"Drop the cargo at the crate")
	expect(int(inventory(ALPHA).get(Porter.REWARD_ITEM,0))==0,"Delivering does not pay before claiming")
	inventory(ALPHA)[Porter.REWARD_ITEM]=World.ITEM_CATALOG.saved_count_limit(Porter.REWARD_ITEM)
	outcome(ALPHA,"full",3,false,"A full bag leaves the gift pending")
	expect(progress(ALPHA)==Porter.Stage.DELIVERED,"Failed claim preserves the completed delivery")
	inventory(ALPHA).erase(Porter.REWARD_ITEM)
	outcome(ALPHA,"claim",3,true,"Claim the two ore")
	outcome(ALPHA,"claim",3,true,"Replay the same claim")
	outcome(ALPHA,"claim-again",3,false,"A fresh claim cannot pay twice")
	expect(int(inventory(ALPHA).get(Porter.REWARD_ITEM,0))==Porter.REWARD_COUNT,"Exactly one gift credited")
	expect(inventory(BETA).get(Porter.REWARD_ITEM,0)==0,"No other bag receives the gift")
	reloaded=World.new()
	expect(reloaded.load_world(path) and reloaded.state.players[ALPHA].get(Porter.FIELD)==Porter.Stage.REWARDED,"Claim status survives cold load")
	check_adventure(path+".adventure")
	for suffix:String in ["",".bak",".writer-lock"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("LOST_PORTER_MOUSE_WORLD checks=%d failures=%d"%[checks,failures])
	quit(1 if failures else 0)

func check_adventure(path:String) -> void:
	world=World.new()
	world.save_path=path
	world.add_player(ALPHA,"護送島民")
	world.add_player(BETA,"守望島民")
	world.state.world_mode="adventure"
	world.state.picnic=true
	world.state.board=true
	world.state.mine_depths.unlocked=6
	world.state.mine_depths.pumped=24
	place(ALPHA,Porter.START)
	outcome(ALPHA,"adventure-escort",Porter.Stage.WAITING,true,"The adventure escort starts normally")
	place(ALPHA,Porter.MIDDLE)
	var before:=inventory(ALPHA).duplicate(true)
	world.save_path=path.path_join("invalid.json")
	outcome(ALPHA,"unsaved-warning",Porter.Stage.TO_MIDDLE,false,"A failed save leaves the warning unarmed")
	expect(world.porter_rock_view(ALPHA).is_empty(),"A rejected checkpoint cannot create a transient threat")
	world.save_path=path
	outcome(ALPHA,"first-warning",Porter.Stage.TO_MIDDLE,true,"A solo checkpoint starts the warning")
	var rock:=world.porter_rock_view(ALPHA)
	expect(rock.get("phase",-1)==Porter.RockPhase.WARNING and rock.get("center")==Porter.MIDDLE,"Rock targets the actual player position")
	expect(is_equal_approx(float(rock.get("strike_at",0))-float(world.state.time),Porter.ROCK_WARNING_SECONDS),"The server grants the entire warning interval")
	outcome(ALPHA,"first-warning",Porter.Stage.TO_MIDDLE,true,"A repeated request returns its receipt")
	expect(world.porter_rock_view(ALPHA)==rock and world.porter_rock_view(BETA).is_empty(),"Repeat leaves the original warning and only its owner sees it")
	outcome(ALPHA,"blocked-early",Porter.Stage.TO_MIDDLE,false,"Advancing during the warning is rejected")
	expect(world.step(Porter.ROCK_WARNING_SECONDS+0.05,true),"The server resolves the first rock")
	expect(world.porter_rock_view(ALPHA).get("phase",-1)==Porter.RockPhase.RETREAT,"Standing in the circle requires retreat")
	expect(progress(ALPHA)==Porter.Stage.TO_MIDDLE and inventory(ALPHA)==before,"A failed dodge preserves inventory and confirmed progress")
	outcome(ALPHA,"blocked-retreat",Porter.Stage.TO_MIDDLE,false,"The checkpoint stays blocked until a retreat")
	place(ALPHA,Porter.START)
	expect(world.step(0.05,true) and world.porter_rock_view(ALPHA).is_empty(),"Returning to the start resets that segment")
	place(ALPHA,Porter.MIDDLE)
	outcome(ALPHA,"retry-warning",Porter.Stage.TO_MIDDLE,true,"The segment can be attempted again")
	for frame in 24:world.move_player(ALPHA,Vector2.UP,1.0/60.0)
	var moved:Dictionary=world.state.players[ALPHA]
	expect(Vector2(moved.x,moved.y).distance_to(Porter.MIDDLE)>Porter.ROCK_RADIUS,"Actual movement leaves the circle")
	expect(world.step(Porter.ROCK_WARNING_SECONDS+0.05,true),"The server resolves the second attempt")
	expect(world.porter_rock_view(ALPHA).get("phase",-1)==Porter.RockPhase.CLEAR,"A successful dodge clears the checkpoint")
	place(ALPHA,Porter.MIDDLE)
	outcome(ALPHA,"confirm-cleared",Porter.Stage.TO_MIDDLE,true,"The cleared checkpoint advances the escort")
	expect(progress(ALPHA)==Porter.Stage.TO_CRATE and world.porter_rock_view(ALPHA).is_empty(),"The next segment starts with its own warning state")
	place(ALPHA,Porter.DELIVERY)
	outcome(ALPHA,"second-warning",Porter.Stage.TO_CRATE,true,"The solo delivery checkpoint has a second warning")
	var cold:=World.new()
	expect(cold.load_world(path) and cold.porter_rock_view(ALPHA).is_empty(),"Transient warnings are not restored from disk")
	expect(world.load_world(path) and world.porter_rock_view(ALPHA).is_empty() and progress(ALPHA)==Porter.Stage.TO_CRATE,
		"Reloading in the existing process also clears warnings and retains the confirmed checkpoint")
	outcome(ALPHA,"second-warning-after-reload",Porter.Stage.TO_CRATE,true,"The second checkpoint is playable after a reload")
	place(BETA,Porter.WATCH_POINTS[1])
	expect(world.step(0.05,true) and world.porter_rock_view(ALPHA).get("phase",-1)==Porter.RockPhase.CLEAR,"A teammate at the guard marker prevents the rock")
	outcome(ALPHA,"guarded-delivery",Porter.Stage.TO_CRATE,true,"The watcher enables safe delivery")
	expect(progress(ALPHA)==Porter.Stage.DELIVERED and progress(BETA)==Porter.Stage.DELIVERED,"Escort and guard each earn their original claim")
	outcome(ALPHA,"adventure-claim",Porter.Stage.DELIVERED,true,"Escort takes the gift")
	outcome(BETA,"guard-claim",Porter.Stage.DELIVERED,true,"Guard takes a separate gift")
	outcome(BETA,"guard-replay",Porter.Stage.DELIVERED,false,"Guard cannot take the gift twice")
	expect(inventory(ALPHA).get(Porter.REWARD_ITEM)==2 and inventory(BETA).get(Porter.REWARD_ITEM)==2,"Both rewards remain two iron ore")
	for suffix:String in ["",".bak",".writer-lock"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)

func place(token:String,position:Vector2)->void:
	var player:Dictionary=world.state.players[token]
	player.region=Porter.REGION
	player.x=position.x
	player.y=position.y

func outcome(token:String,id:String,stage:int,expected:bool,message:String)->Dictionary:
	var step:=Porter.next_step(stage)
	var result:=world.act(token,id,step.action,step.cell)
	expect(result.ok==expected,message+" · "+str(result.message))
	return result

func progress(token:String)->int:
	return int(world.state.players[token].get(Porter.FIELD,Porter.Stage.WAITING))

func inventory(token:String)->Dictionary:
	return world.state.players[token].inventory

func expect(ok:bool,message:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
