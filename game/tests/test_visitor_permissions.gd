extends SceneTree

const Session=preload("res://scripts/session.gd")
const World=preload("res://scripts/world.gd")
var checks:=0
var failures:=0

func expect(ok:bool,message:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func _initialize()->void:
	for action:String in ["hoe","seed","water","harvest","pick","build","remove","deposit","withdraw","trade_open","night_rest","news_note","future_action"]:
		expect(not Session.visitor_action_allowed(action,""),"Visit-only access rejects "+action)
	for action:String in ["rescue","travel","transit","island_chat","emote","map_signal"]:
		expect(Session.visitor_action_allowed(action,""),"Visit-only access allows "+action)
	expect(Session.visitor_action_allowed(World.DRAGON_BOAT.ACTION,"tour_start"),"Visitors can use the approved scenic boat")
	expect(not Session.visitor_action_allowed(World.DRAGON_BOAT.ACTION,"claim"),"Visitors cannot claim the competition reward")
	expect(Session.visitor_action_allowed(World.Collections.VIEW_ACTION,"wangan_star_chart"),"Visitors may inspect public collectibles")
	expect(not Session.visitor_action_allowed("collection_donate","wangan_star_chart"),"Visitors cannot change shelf registration")
	var world:=World.new()
	world.add_player("visitor","訪客")
	world.add_player("member","島民")
	for token:String in ["visitor","member"]:
		world.state.players[token].x=39.5
		world.state.players[token].y=33.5
	world.active_tokens={"visitor":true}
	world.visiting_characters["visitor"]=true
	expect(world._drop_gather_items("member","39,33",{"wood":4}),"Prepare a public ground drop")
	var before:=int(world.state.players.visitor.inventory.get("wood",0))
	var expired:=float(world.state.time)+World.GATHER_DROP_DELAY+World.GATHER_RESERVATION_SECONDS+1.0
	expect(not world._collect_gather_drops(expired) and int(world.state.players.visitor.inventory.get("wood",0))==before,"Visitor walking over an unreserved drop cannot collect it")
	expect(not world._trade_near("member","visitor"),"A member cannot open trade with a visiting character")
	world.visiting_characters.erase("visitor")
	expect(world._collect_gather_drops(expired) and int(world.state.players.visitor.inventory.wood)==before+4,"Same character can collect after becoming a formal member")
	expect(world._trade_near("member","visitor"),"Nearby formal members can trade as before")
	var server:=Session.new()
	var roster:=Session.Membership.new()
	var path:=OS.get_environment("TEMP").path_join("visitor-permissions-%s.json"%Session.Membership.new_character())
	expect(roster.initialize(path,"訪客測試","member","島民","member"),"Build roster for live role gates")
	var invite:=roster.rotate("member",3600,true)
	expect(roster.admit("visitor","訪客",invite.code),"Admit an actual visitor role")
	server.world=world
	server.membership=roster
	server.peers={1:"member",2:"visitor"}
	server.identities={1:{"account_id":"member","expires":Time.get_unix_time_from_system()+30},
		2:{"account_id":"visitor","expires":Time.get_unix_time_from_system()+30}}
	expect(server.night_vote_view(1).total==1 and server.night_vote_view(2).is_empty(),"A visitor neither votes nor prevents members from resting")
	expect(server._blueprint_caller_refusal(1).is_empty() and not server._blueprint_caller_refusal(2).is_empty(),"Separate blueprint RPC checks the same visitor role")
	server.free()
	DirAccess.remove_absolute(path)
	print("VISITOR_PERMISSIONS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
