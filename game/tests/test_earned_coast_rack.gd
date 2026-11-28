extends "res://tests/test_earned_coast_collection.gd"
## T069 gated style piece (A): 海風明信片架 (World.POSTCARDS.RACK), earned end to end.
## CANDIDATE: UNCOMPILED / UNEXECUTED. Written under an 8-hour soak; never loaded by Godot.
##
## PROGRAM VERIFICATION WITH AN ACCELERATED IN-PROCESS CLOCK, NOT HUMAN PACING.
## Extends the unmodified canonical test_earned_coast_collection.gd (fresh World, default kit,
## chapter_one() earned, coast style pieces earned). After that whole journey it continues the SAME
## live World and earns the rack's only gate, 洛洛's second goal (world.gd:7140 -> done(luoluo).has(2)),
## through real actions only:
##   resident_talk / resident_gift (resident_bond.gd:323-343), luoluo_address take/deliver
##   (world.gd:5320-5333), resident_goal "luoluo:1::" (resident_goals.gd:930), luoluo_postcard_clue
##   (world.gd:5334-5348), resident_goal "luoluo:2::", then build, a real ferry crossing for a card,
##   postcard_rack_put / postcard_rack_take, World.save() and a JSON-canonical reload.
## NOTHING here writes inventory, coins, flags, goals, bonds, objects, position or world time.
## Time moves only through advance() -> World.step (days_advanced counted, in the stats line).
## Gifts are whatever the player really holds (resident_bond gift_items order, liked first); if the bag
## has none, a crop is grown on an own plot from default-kit seeds (seed/water/grow/harvest).

const RBond:=World.RESIDENT_BOND
const RGoals:=World.RESIDENT_GOALS

var rack_cell:=NONE
var days_advanced:=0
var gifts_given:Array=[]
var crops_grown:=0

func finish() -> void:
	print("EARNED_COAST_RACK stats days_advanced=%d gifts=%s crops_grown=%d luoluo_points=%d luoluo_goals=%s rack_cell=%s"%[days_advanced,JSON.stringify(gifts_given),crops_grown,RBond.points(person(),"luoluo") if world.state.players.has(tok) else -1,JSON.stringify(RGoals.done(person(),"luoluo")) if world.state.players.has(tok) else "{}",str(rack_cell)])
	super()

func run() -> void:
	super()
	if failed:return
	for step in ["rack_refusals","luoluo_goal_one","luoluo_goal_two","rack_earned_build","postcard_display","bottle_swap","rack_reload"]:
		if failed:break
		print("EARNED_COAST_RACK phase %s (actions %d, world s %.0f)"%[step,actions,float(world.state.time)])
		call("phase_"+step)

# ---------------------------------------------------------------- S09 colour variants: display + persistence of conch and tide
## Overrides the coast helper: the shell table has ONE display slot, so each crafted bottle is shown in turn (scallop, tide, conch);
## scallop and tide are taken back, the conch bottle stays on the table through the inherited coast reload (persisted + record-equal).
## phase_bottle_swap then shows the tide bottle for the rack reload. All through SHELL_PUT / SHELL_TAKE; no state writes.
func put_bottles(table:Vector2i) -> void:
	for kind in ["shell_bottle_scallop","shell_bottle_tide","shell_bottle_conch"]:
		act(World.INDUSTRY.SHELL_PUT,table,kind)
		expect(world.state.objects[World.key(table)].items=={kind:1} and held(kind)==0,"%s displayed on the shell table"%kind)
		if kind!="shell_bottle_conch":
			act(World.INDUSTRY.SHELL_TAKE,table,kind)
			expect(world.state.objects[World.key(table)].items.is_empty() and held(kind)==1,"%s taken back into the backpack"%kind)

func phase_bottle_swap() -> void:
	var table:Vector2i=placed[World.INDUSTRY.SHELL_TABLE]
	act(World.INDUSTRY.SHELL_TAKE,table,"shell_bottle_conch")
	expect(world.state.objects[World.key(table)].items.is_empty() and held("shell_bottle_conch")==1,"conch bottle taken back before the tide display")
	act(World.INDUSTRY.SHELL_PUT,table,"shell_bottle_tide")
	expect(world.state.objects[World.key(table)].items=={"shell_bottle_tide":1} and held("shell_bottle_tide")==0,"tide bottle displayed on the shell table for the rack reload")

# ---------------------------------------------------------------- helpers

func bond_cell(resident:String) -> Vector2i:
	return World.bond_place(world.state,resident)[1]

## Exact-message refusal that must leave the whole state untouched (same shape as the tea candidate).
func refuse_msg(action:String,target:Vector2i,extra:String,message:String,label:String) -> void:
	if failed:return
	walk_to(target)
	if failed:return
	actions+=1
	var before:=world.state.duplicate(true)
	var result:=world.act(tok,"rack-refuse-%d"%actions,action,target,extra)
	expect(not result.ok and str(result.get("message",""))==message,"%s refused with exact message (ok=%s '%s')"%[label,str(result.ok),str(result.get("message",""))])
	expect(world.state==before,"%s refusal changed nothing"%label)

func gift_item(resident:String) -> String:
	for item:String in RBond.gift_items(resident):
		if held(item)>0:return item
	return ""

## Only used when the bag holds nothing giftable: grow a COMMON_GIFTS crop from the default-kit seeds.
func grow_common_gift() -> String:
	for kind:String in ["lettuce","wheat","radish"]:
		if held(kind+"_seed")<1:continue
		var plot:=empty_home_plot()
		if plot==NONE:continue
		if not World.crop_grows_in_season(kind,"home",plot,float(world.state.time)):continue
		act("seed",plot,kind)
		act("water",plot)
		grow([plot])
		act("harvest",plot)
		crops_grown+=1
		if held(kind)>0:return kind
	return ""

## One day's visit: talk (+1) and one gift (+1, or +3 when liked) at the resident's real standing cell.
func visit_day(resident:String) -> void:
	var cell:=bond_cell(resident)
	var before:int=RBond.points(person(),resident)
	act("resident_talk",cell,resident)
	var item:=gift_item(resident)
	if item.is_empty():item=grow_common_gift()
	if not expect(not item.is_empty(),"%s: something giftable in the bag or grown (bag %s)"%[resident,JSON.stringify(bag())]):return
	var had:=held(item)
	act("resident_gift",cell,resident+":"+item)
	gifts_given.append(resident+":"+item)
	expect(held(item)==had-1,"%s: gift %s taken exactly once"%[resident,item])
	expect(RBond.points(person(),resident)>=before+2,"%s: talk plus gift added at least 2 points (%d -> %d)"%[resident,before,RBond.points(person(),resident)])

func need_text(id:String) -> String:
	return "還不能一起做這件事：要先「%s」。"%RGoals.need_label(id,world.state,tok)

# ---------------------------------------------------------------- phases

func phase_rack_refusals() -> void:
	expect(world.player_region(tok)=="home","back on the home island after the coast journey")
	expect(RGoals.done(person(),"luoluo").is_empty(),"no 洛洛 goal done yet")
	spend_cost(World.BUILD[Cards.RACK])
	if failed:return
	rack_cell=site("postcard rack (earned)")
	if rack_cell==NONE:return
	refuse_msg("build",rack_cell,Cards.RACK,Cards.UNLOCK_MESSAGE,"rack with materials but no goal (exact message, world.gd:7140)")

func phase_luoluo_goal_one() -> void:
	var post:=bond_cell("luoluo")
	expect(World.RESIDENT_BOND.present(world.state,"luoluo"),"洛洛 is on the island (picnic earned by chapter one, resident_bond.gd:241)")
	visit_day("luoluo")
	if failed:return
	expect(RBond.stage(person(),"luoluo")>=1,"洛洛 stage reached 認識")
	refuse_msg(RGoals.ACTION,post,"luoluo:1::",need_text("address_delivered"),"goal one before the letter is delivered")
	act(RGoals.ADDRESS_ACTION,post,"take")
	expect(int(person().get(RGoals.ADDRESS_KEY,0))==RGoals.ADDRESS_CARRIED,"letter carried")
	refuse_msg(RGoals.ADDRESS_ACTION,World.Village.resident_cell(world.state,"milu"),"milu","%s說這封不是自己的，信仍由你保管。"%RBond.name_of("milu"),"wrong recipient")
	act(RGoals.ADDRESS_ACTION,World.Village.resident_cell(world.state,RGoals.ADDRESS_RECIPIENT),RGoals.ADDRESS_RECIPIENT)
	expect(int(person().get(RGoals.ADDRESS_KEY,0))==RGoals.ADDRESS_DELIVERED,"letter delivered to 阿榆")
	act(RGoals.ACTION,post,"luoluo:1::")
	expect(RGoals.done(person(),"luoluo").has(1),"洛洛 goal 1 recorded")
	# The rack gate is goal 2, not goal 1 (world.gd:7140): still refused.
	refuse_msg("build",rack_cell,Cards.RACK,Cards.UNLOCK_MESSAGE,"rack after goal 1 only")

func phase_luoluo_goal_two() -> void:
	var post:=bond_cell("luoluo")
	var guard:=0
	while RBond.stage(person(),"luoluo")<2 and guard<8 and not failed:
		guard+=1
		advance(WEATHER.DAY_SECONDS)
		days_advanced+=1
		visit_day("luoluo")
	if not expect(RBond.stage(person(),"luoluo")>=2,"洛洛 reached 熟悉 (6 points) after %d more days, points %d"%[days_advanced,RBond.points(person(),"luoluo")]):return
	for resident:String in RGoals.ADDRESS_CANDIDATES:
		if RBond.stage(person(),resident)<1:act("resident_talk",bond_cell(resident),resident)
	expect(RGoals.known_count(person(),"luoluo")>=RGoals.KNOWN_NEEDED,"three residents other than 洛洛 are known")
	refuse_msg(RGoals.ACTION,post,"luoluo:2::",need_text("postcard_clues"),"goal two before the clues")
	for resident:String in RGoals.ADDRESS_CANDIDATES:
		act(RGoals.POSTCARD_CLUE_ACTION,bond_cell(resident),resident)
	expect(RGoals.postcard_clues(person()).size()==RGoals.KNOWN_NEEDED,"three clues in the handbook")
	act(RGoals.ACTION,post,"luoluo:2::")
	expect(RGoals.done(person(),"luoluo").has(1) and RGoals.done(person(),"luoluo").has(2),"洛洛 goals 1 and 2 recorded through real actions")

func phase_rack_earned_build() -> void:
	build_piece(Cards.RACK,rack_cell,"postcard rack (earned)")
	if failed:return
	expect(world.blocked(rack_cell),"the rack is a solid one-tile piece (as test_sea_breeze_postcard_rack.gd:102)")
	expect(world.state.objects[World.key(rack_cell)].get("items",{}).is_empty(),"rack record has no items (save_schema.gd:1617)")

func phase_postcard_display() -> void:
	expect(not Cards.earned(person()).has("toucheng"),"no Toucheng card before travelling")
	travel(FERRY,"toucheng")
	if failed:return
	expect(Cards.earned(person()).has("toucheng"),"a real ferry arrival grants the Toucheng card (travel_postcards.gd:18-24)")
	travel(World.TRANSIT.STATIONS.toucheng.cell,"home")
	if failed:return
	var bag_before:=bag().duplicate(true)
	act(Cards.PUT,rack_cell,"toucheng")
	expect(world.state.objects[World.key(rack_cell)].get(Cards.SLOTS,[])==["toucheng"],"card displayed on the rack")
	expect_same(bag(),bag_before,"displaying consumes no items")
	var unearned:=""
	for id:String in Cards.CARDS:
		if not Cards.earned(person()).has(id):
			unearned=id
			break
	if not unearned.is_empty():refuse_msg(Cards.PUT,rack_cell,unearned,"先到這個地方旅行，就能收藏它的明信片。","unearned card %s"%unearned)

func phase_rack_reload() -> void:
	if failed:return
	if not expect(world.save(),"World.save() writes the checkpoint in-process"):return
	var expected_objects:={}
	for kind in placed:expected_objects[kind]=world.state.objects[World.key(placed[kind])].duplicate(true)
	var expected_inventory:=bag().duplicate(true)
	var expected_goals:Dictionary=person().bond_goals.duplicate(true)
	var expected_bonds:Dictionary=person().bonds.duplicate(true)
	var reopened:=World.new()
	if not expect(reopened.load_world(save_path) and not reopened.recovered_from_backup,"primary save loads through SaveSchema"):return
	reopened.add_player(tok,"Coast A")
	for kind in placed:
		var k:=World.key(placed[kind])
		expect(reopened.state.objects.has(k) and str(reopened.state.objects[k].type)==kind,"%s survives save/reload"%kind)
		expect_same(reopened.state.objects.get(k,{}),expected_objects[kind],"%s record equal after JSON canonicalisation"%kind)
	expect_same(reopened.state.objects[World.key(rack_cell)].get(Cards.SLOTS,[]),["toucheng"],"rack display survives")
	expect_same(reopened.state.players[tok].bond_goals,expected_goals,"bond goals survive")
	expect_same(reopened.state.players[tok].bonds,expected_bonds,"bonds survive")
	expect_same(reopened.state.players[tok].inventory,expected_inventory,"inventory preserved")
	expect(RGoals.done(reopened.state.players[tok],"luoluo").has(2),"洛洛 goal 2 still done after reload")
	expect(Cards.earned(reopened.state.players[tok]).has("toucheng"),"travel record survives")
	world=reopened
	act(Cards.TAKE,rack_cell,"toucheng")
	expect(not world.state.objects[World.key(rack_cell)].has(Cards.SLOTS) and Cards.earned(person()).has("toucheng"),"after reload: take empties the display and keeps the travel collection (world.gd:5047-5050)")
