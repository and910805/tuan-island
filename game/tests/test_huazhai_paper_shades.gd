extends SceneTree
## Chapter 19 Huazhai paper shades: pure rules (res://scripts/huazhai_paper_shades.gd) plus the real
## World.act path. Contract: work/claude-agents/huazhai-shades-rules/prompt.txt.
##   ACTION "huazhai_fit_shade", KEY "huazhai_shades", extra "<stop>:<style>", STYLES home/harvest/friends,
##   record {year:int, installed:{"1".."3":style}} or {} (absent/nil on legacy saves).
##   Fitting is allowed only in the Festival "preparation" phase, at the exact STATION_CELLS[stop] within REACH,
##   with picnic done and in the home region; the same shade twice is refused; changing is allowed until open.
##   A shade never costs coins or items and never touches existing objects or crops.
## Assumptions (source not integrated when written): the pure snapshot is {region_id, picnic, time, objects, crops};
## World-level occupancy is exercised through state.objects / state.crops at the stop cell.
const World=preload("res://scripts/world.gd")
const Shades=preload("res://scripts/huazhai_paper_shades.gd")
const Fest=preload("res://scripts/huazhai_lantern_festival.gd")
const EdgeGrid=preload("res://scripts/edge_grid.gd")
const DAY:=1440.0
const EARLY:=7.0*1440.0          # spring 8: still "upcoming"
const PREP_START:=8.0*1440.0     # spring 9
const DURING:=9.0*1440.0+600.0   # spring 10 morning
const LATE:=9.0*1440.0+1079.0    # one minute before 18:00
const OPEN1:=9.0*1440.0+1080.0
const CLOSE1:=9.0*1440.0+1380.0
const REPLAY:=10.0*1440.0
const YEAR:=56.0*1440.0
const ALPHA:="shade-alpha-7f3q"
const BETA:="shade-beta-9k2m"
var checks:=0
var failures:=0
var rid:=0
var save_path:="user://huazhai-shades-%d.json"%OS.get_process_id()
var w:World

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func finish()->void:
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(save_path+suffix):DirAccess.remove_absolute(save_path+suffix)
	print("HUAZHAI_SHADES checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

func _init()->void:
	section_contract()
	section_pure_valid_view()
	section_pure_apply()
	section_world_phases()
	section_world_gates()
	section_world_change_and_stops()
	section_world_occupied()
	section_world_year_reload()
	section_legacy()
	finish()

# ------------------------------------------------------------------ helpers
func snap(time:float,picnic:bool=true,region:String="home")->Dictionary:
	return {"region_id":region,"picnic":picnic,"time":time,"objects":{},"crops":{}}

func cell(stop:int)->Vector2i:
	return Fest.STATION_CELLS[stop]

func center(stop:int)->Vector2:
	return Vector2(cell(stop))+Vector2(0.5,0.5)

func okay(r:Variant)->bool:
	return r is Dictionary and (r as Dictionary).get("ok",null)==true

func bytes(v:Variant)->PackedByteArray:
	return var_to_bytes(v)

func new_world()->World:
	var world:=World.new()
	world.save_path=save_path
	world.state.picnic=true
	world.state.time=PREP_START+60.0
	for token in [ALPHA,BETA]:
		world.add_player(token,"花宅客")
		world.state.players[token].coins=500
		world.state.players[token].inventory["wood"]=3
	return world

func stand(token:String,at:Vector2)->void:
	var person:Dictionary=w.state.players[token]
	person.x=at.x
	person.y=at.y

func act(token:String,stop:int,style:String,at_stop:int=-1,at_pos:Variant=null)->Dictionary:
	var target:int=stop if at_stop==-1 else at_stop
	stand(token,center(target) if at_pos==null else at_pos)
	rid+=1
	return w.act(token,"shade-%d"%rid,Shades.ACTION,cell(target),"%d:%s"%[stop,style])

func raw_act(token:String,at:Vector2i,extra:String)->Dictionary:
	stand(token,Vector2(at)+Vector2(0.5,0.5))
	rid+=1
	return w.act(token,"shade-%d"%rid,Shades.ACTION,at,extra)

func footprint()->String:
	var people:Dictionary={}
	for t:String in w.state.players:
		var p:Dictionary=w.state.players[t]
		people[t]={"coins":p.get("coins"),"inventory":p.get("inventory")}
	var layers:Dictionary={}
	for layer:String in ["objects","crops","roofs","forest","edges","ground"]:
		layers[layer]=w.state.get(layer,{})
	return JSON.stringify({"people":people,"layers":layers},"",true)

func record()->Variant:
	return w.state.get(Shades.KEY,null)

func installed()->Dictionary:
	var rec:Variant=record()
	if rec is Dictionary and (rec as Dictionary).get("installed",null) is Dictionary:
		return (rec as Dictionary)["installed"]
	return {}

func refused(label:String,r:Dictionary,state_before:String,rec_before:Variant)->void:
	expect(not okay(r) and str(r.get("message",""))!="",label+" refused with a message")
	expect(footprint()==state_before,label+" leaves coins/inventory/objects/crops unchanged")
	expect(var_to_str(record())==var_to_str(rec_before),label+" leaves the record unchanged")

func reload()->World:
	expect(w.save(),"save world")
	var loaded:=World.new()
	expect(loaded.load_world(save_path),"reload saved world")
	return loaded

# ------------------------------------------------------------------ pure rules
func section_contract()->void:
	expect(Shades.ACTION=="huazhai_fit_shade","ACTION constant")
	expect(Shades.KEY=="huazhai_shades","KEY constant")
	expect(Shades.STYLES==["home","harvest","friends"],"STYLES constant")
	expect(Shades.NAMES is Dictionary,"NAMES is a dictionary")
	for style:String in Shades.STYLES:
		expect(Shades.NAMES.get(style,null) is String and str(Shades.NAMES[style])!="","localized name for "+style)
	expect(Shades.ACTION!=Fest.ACTION and Shades.KEY!=Fest.KEY,"independent from the festival action and save root")

func section_pure_valid_view()->void:
	expect(Shades.valid({}),"empty record valid")
	expect(Shades.valid({"year":2,"installed":{"1":"home","3":"friends"}}),"partial installed valid")
	expect(Shades.valid({"year":1.0,"installed":{"2":"harvest"}}),"JSON float year valid")
	for bad:Variant in [null,{"year":1,"installed":{}},[],"x",1,{"year":1},{"installed":{}},{"year":0,"installed":{}},{"year":-1,"installed":{}},
			{"year":1.5,"installed":{}},{"year":"1","installed":{}},{"year":1,"installed":[]},{"year":1,"installed":{"0":"home"}},
			{"year":1,"installed":{"4":"home"}},{"year":1,"installed":{"1":"bogus"}},{"year":1,"installed":{"1":1}},
			{"year":1,"installed":{1:"home"}},{"year":1,"installed":{},"x":1},{"year":1,"installed":{"1":""}}]:
		expect(not Shades.valid(bad),"malformed rejected: "+var_to_str(bad))
	var probe:Dictionary={"year":1.0,"installed":{"1":"home"}}
	var before:=bytes(probe)
	Shades.valid(probe)
	Shades.view(probe,PREP_START)
	expect(bytes(probe)==before,"valid/view do not mutate")
	expect(Shades.view({},PREP_START)=={},"view of empty is empty")
	expect(Shades.view({"year":1,"installed":{"2":"harvest","1":"home"}},DURING)=={"1":"home","2":"harvest"},"view maps stop string to style")
	expect(Shades.view({"year":1,"installed":{"2":"harvest"}},YEAR+PREP_START)=={},"view hides a previous year")
	expect(Shades.view({"year":2,"installed":{"2":"harvest"}},DURING)=={},"view hides a future-year record")
	expect(Shades.view({"year":1,"installed":{"2":"bogus"}},DURING)=={},"view of malformed is empty")
	expect(Shades.view(null,DURING)=={},"view of nil is empty")
	var v:Dictionary=Shades.view({"year":1,"installed":{"1":"home"}},DURING)
	v["1"]="friends"
	expect(Shades.view({"year":1,"installed":{"1":"home"}},DURING)["1"]=="home","view result is a copy")

func section_pure_apply()->void:
	var rec:Dictionary={}
	var pos:=center(1)
	var r:Dictionary=Shades.apply(rec,snap(DURING),cell(1),pos,"1:home")
	expect(okay(r) and str(r.get("message",""))!="" and r.get("record",null) is Dictionary,"pure apply fits a shade")
	expect(rec.is_empty() and r.get("record")=={"year":1,"installed":{"1":"home"}},"pure apply returns the new record without mutating its input")
	rec=r.get("record",{})
	var after:=bytes(rec)
	for case:Array in [
			["duplicate",snap(DURING),cell(1),pos,"1:home"],
			["early",snap(EARLY),cell(1),pos,"1:harvest"],
			["open night",snap(OPEN1),cell(1),pos,"1:harvest"],
			["after close",snap(CLOSE1),cell(1),pos,"1:harvest"],
			["replay day",snap(REPLAY),cell(1),pos,"1:harvest"],
			["no picnic",snap(DURING,false),cell(1),pos,"1:harvest"],
			["wrong region",snap(DURING,true,"lanyang"),cell(1),pos,"1:harvest"],
			["wrong tile",snap(DURING),cell(2),pos,"1:harvest"],
			["off by one tile",snap(DURING),cell(1)+Vector2i(1,0),pos,"1:harvest"],
			["far away",snap(DURING),cell(1),pos+Vector2(Fest.REACH+1.0,0.0),"1:harvest"],
			["nan position",snap(DURING),cell(1),Vector2(NAN,NAN),"1:harvest"],
			["empty extra",snap(DURING),cell(1),pos,""],
			["no style",snap(DURING),cell(1),pos,"1:"],
			["no stop",snap(DURING),cell(1),pos,":home"],
			["bad stop",snap(DURING),cell(1),pos,"4:home"],
			["zero stop",snap(DURING),cell(1),pos,"0:home"],
			["bad style",snap(DURING),cell(1),pos,"1:neon"],
			["three parts",snap(DURING),cell(1),pos,"1:home:x"],
			["padded",snap(DURING),cell(1),pos," 1:harvest"],
			["word stop",snap(DURING),cell(1),pos,"one:harvest"]]:
		var res:Dictionary=Shades.apply(rec,case[1],case[2],case[3],case[4])
		expect(res.get("ok",null)==false and str(res.get("message",""))!="","pure apply refuses: "+str(case[0]))
		expect(bytes(rec)==after,"pure apply leaves record unchanged: "+str(case[0]))
	var bad:Dictionary={"year":1,"installed":{"1":"bogus"}}
	var bad_before:=bytes(bad)
	expect(not okay(Shades.apply(bad,snap(DURING),cell(1),pos,"1:home")) and bytes(bad)==bad_before,"pure apply rejects a malformed record untouched")
	var changed:=Shades.apply(rec,snap(LATE),cell(1),pos,"1:harvest")
	expect(okay(changed) and Shades.view(changed.get("record",{}),LATE).get("1")=="harvest" and bytes(rec)==after,"pure apply changes the shade without mutating its input")
	expect(Shades.can_fit(snap(DURING),1) and Shades.can_fit(snap(PREP_START),3),"can_fit true for a free stop in preparation")
	expect(not Shades.can_fit(snap(EARLY),1) and not Shades.can_fit(snap(OPEN1),1),"can_fit false outside preparation")
	expect(not Shades.can_fit(snap(DURING),0) and not Shades.can_fit(snap(DURING),4),"can_fit false for a non-existent stop")
	expect(Shades.can_fit({"picnic":true,"time":DURING,"objects":{},"crops":{}},1),"missing region_id is allowed on the server")

# ------------------------------------------------------------------ World.act
func section_world_phases()->void:
	w=new_world()
	for t:float in [EARLY,PREP_START-1.0]:
		w.state.time=t
		var before:=footprint()
		refused("early %.0f"%t,act(ALPHA,1,"home"),before,null)
		expect(not w.state.has(Shades.KEY),"early attempt does not create the save root")
	var style_index:=0
	for t:float in [PREP_START,DURING,LATE]:
		w.state.time=t
		var style:String=Shades.STYLES[style_index]
		style_index+=1
		var before_money:=int(w.state.players[ALPHA].coins)
		var r:=act(ALPHA,2,style)
		expect(okay(r),"fit at %.0f (%s)"%[t,style])
		expect(installed().get("2","")==style,"stop 2 holds %s after fitting at %.0f"%[style,t])
		expect(int(w.state.players[ALPHA].coins)==before_money,"fitting at %.0f costs nothing"%t)
	w.state.time=OPEN1
	var before_open:=footprint()
	refused("open night",act(ALPHA,3,"home"),before_open,record())
	w.state.time=CLOSE1
	refused("after close",act(ALPHA,3,"home"),footprint(),record())
	w.state.time=REPLAY
	refused("replay day",act(ALPHA,3,"home"),footprint(),record())
	expect(Shades.view(record() as Dictionary,OPEN1).size()==1,"fitted shade stays visible after the opening")

func section_world_gates()->void:
	w=new_world()
	var rec_before:Variant=record()
	refused("no picnic",(func()->Dictionary:
		w.state.picnic=false
		return act(ALPHA,1,"home")).call(),footprint(),rec_before)
	w.state.picnic=true
	# Wrong tile: stop 1 extra from stop 2's tile, a neighbour tile, and an arbitrary tile.
	var before:=footprint()
	refused("wrong stop tile",act(ALPHA,1,"home",2),before,null)
	refused("neighbour tile",raw_act(ALPHA,cell(1)+Vector2i(1,0),"1:home"),before,null)
	refused("far tile",raw_act(ALPHA,Vector2i(5,5),"1:home"),before,null)
	# Range: just outside REACH refused, just inside accepted.
	refused("out of range",act(ALPHA,1,"home",-1,center(1)+Vector2(Fest.REACH+0.5,0.0)),before,null)
	refused("out of range vertical",act(ALPHA,3,"home",-1,center(3)+Vector2(0.0,-Fest.REACH-0.5)),before,null)
	expect(okay(act(ALPHA,1,"home",-1,center(1)+Vector2(Fest.REACH-0.5,0.0))),"within reach accepted")
	# Malformed extras.
	for extra:String in ["","1","1:","1:neon","4:home","0:home","-1:home",":home","one:home","1:home:x"," 1:home","1: home","1:HOME","2:harvest\n"]:
		var snapshot:=footprint()
		var rec:Variant=record()
		refused("malformed extra '%s'"%extra.replace("\n","\\n"),raw_act(ALPHA,cell(1),extra),snapshot,rec)
	# Wrong region.
	var snap_ok:=footprint()
	var rec_ok:Variant=record()
	var person:Dictionary=w.state.players[ALPHA]
	var home_region:String=w.player_region(ALPHA)
	person.region=World.REGIONS.LANYANG
	var away:=act(ALPHA,2,"home")
	w.state.players[ALPHA].region=home_region
	refused("outside home region",away,snap_ok,rec_ok)

func section_world_change_and_stops()->void:
	w=new_world()
	var coins:=int(w.state.players[ALPHA].coins)
	var inv_before:=JSON.stringify(w.state.players[ALPHA].inventory)
	expect(okay(act(ALPHA,1,"home")),"first shade at stop 1")
	var one:Variant=record()
	var snapshot:=footprint()
	refused("identical shade",act(ALPHA,1,"home"),snapshot,one)
	refused("identical shade from another player",act(BETA,1,"home"),snapshot,one)
	expect(okay(act(BETA,1,"harvest")) and installed().get("1","")=="harvest","another player can change the shade (shared, live)")
	expect(okay(act(ALPHA,1,"friends")) and installed().get("1","")=="friends","change shade again")
	expect(okay(act(ALPHA,1,"home")) and installed().get("1","")=="home","change back")
	expect(okay(act(ALPHA,2,"friends")) and okay(act(ALPHA,3,"harvest")),"fit stops 2 and 3")
	expect(installed()=={"1":"home","2":"friends","3":"harvest"},"all three stops hold their own shade")
	expect(Shades.valid(record()),"record valid after three stops")
	expect(Shades.view(record() as Dictionary,float(w.state.time))=={"1":"home","2":"friends","3":"harvest"},"view shows the three stops")
	expect(int((record() as Dictionary).get("year",0))==1,"record stores the festival year")
	expect((record() as Dictionary).keys().size()==2,"record has exactly year and installed")
	expect(int(w.state.players[ALPHA].coins)==coins and JSON.stringify(w.state.players[ALPHA].inventory)==inv_before,"no coin or inventory impact across fits and changes")
	expect(int(w.state.players[BETA].coins)==coins,"other player's coins untouched")
	# Own view of the world snapshot never leaks identities.
	expect(JSON.stringify(record()).find(ALPHA)==-1 and JSON.stringify(record()).find(BETA)==-1,"record holds no identity")

func section_world_occupied()->void:
	w=new_world()
	for stop:int in [1,2,3]:
		var k:String=World.key(cell(stop))
		var probes:Array=[["object",func()->void:w.state.objects[k]={"type":"flower_pot","owner":BETA}, func()->void:w.state.objects.erase(k)],
				["crop",func()->void:w.state.crops[k]={"type":"turnip","stage":1}, func()->void:w.state.crops.erase(k)]]
		for probe:Array in probes:
			(probe[1] as Callable).call()
			var snapshot:=footprint()
			var rec:Variant=record()
			refused("%s on stop %d"%[probe[0],stop],act(ALPHA,stop,"harvest"),snapshot,rec)
			(probe[2] as Callable).call()
			expect(okay(act(ALPHA,stop,"harvest")) and installed().get(str(stop),"")=="harvest","stop %d fits once the %s is gone"%[stop,probe[0]])
			w.state.erase(Shades.KEY)
	# Other layers: roofs, forest, edges (walls/fences) and indoor floors block; a walkable path does not.
	for layer:String in ["roofs","forest"]:
		w.state[layer]=w.state.get(layer,{})
		var lk:String=World.key(cell(1))
		w.state[layer][lk]={"type":"x"}
		refused(layer+" on stop 1",act(ALPHA,1,"home"),footprint(),record())
		w.state[layer].erase(lk)
	w.state["edges"]=w.state.get("edges",{})
	var edge:String=EdgeGrid.edges_of_cell(cell(2))[0]
	w.state.edges[edge]={"type":"fence"}
	refused("fence edge at stop 2",act(ALPHA,2,"home"),footprint(),record())
	w.state.edges.erase(edge)
	w.state["ground"]=w.state.get("ground",{})
	var gk:String=World.key(cell(3))
	w.state.ground[gk]={"type":"floor"}
	refused("indoor floor at stop 3",act(ALPHA,3,"home"),footprint(),record())
	w.state.ground[gk]={"type":"path"}
	expect(okay(act(ALPHA,3,"home")) and w.state.ground[gk]=={"type":"path"},"walkable path ground allowed and untouched")
	w.state.ground.erase(gk)
	w.state.erase(Shades.KEY)
	# Occupying one stop leaves the others fitable and nothing is overwritten.
	var k1:String=World.key(cell(1))
	var pot:Dictionary={"type":"flower_pot","owner":BETA}
	w.state.objects[k1]=pot.duplicate(true)
	expect(okay(act(ALPHA,2,"home")),"neighbouring stop fits while stop 1 is occupied")
	expect(var_to_str(w.state.objects[k1])==var_to_str(pot) and not installed().has("1"),"occupied stop untouched")

func section_world_year_reload()->void:
	w=new_world()
	w.state.time=PREP_START+10.0
	expect(okay(act(ALPHA,1,"home")) and okay(act(ALPHA,2,"harvest")),"year 1 fits")
	var saved:=var_to_str(record())
	w=reload()
	expect(var_to_str(record())==saved and Shades.valid(record()),"saved record reloads exactly")
	expect(installed()=={"1":"home","2":"harvest"},"reloaded shades intact")
	expect(Shades.view(record() as Dictionary,PREP_START+10.0)=={"1":"home","2":"harvest"},"reloaded view intact")
	expect(not installed().has("3"),"no stop invented by reload")
	# Next festival year: last year's shades are not shown and refitting starts a fresh year record.
	w.state.time=YEAR+PREP_START+10.0
	expect(Shades.view(record() as Dictionary,float(w.state.time))=={},"year 2 view starts empty")
	expect(okay(act(ALPHA,2,"harvest")),"year 2 may fit the same style (old year does not count as a duplicate)")
	expect(int((record() as Dictionary).get("year",0))==2 and installed()=={"2":"harvest"},"year 2 record replaces the old year exactly")
	expect(Shades.valid(record()),"year 2 record valid")
	w=reload()
	expect(int((record() as Dictionary).get("year",0))==2 and installed()=={"2":"harvest"},"year 2 survives reload")
	# Exact stop-year boundary: still year 1 on its last second (after phase), year 2 prep starts exactly on day 57+8.
	w.state.time=YEAR-0.01
	var snapshot:=footprint()
	refused("last second of year 1",act(ALPHA,1,"home"),snapshot,record())
	# Reloading mid-preparation preserves ability to change.
	w.state.time=YEAR+LATE
	expect(okay(act(BETA,2,"friends")) and installed()["2"]=="friends","change after reload in late preparation")
	expect(Shades.view(record() as Dictionary,YEAR+OPEN1)=={"2":"friends"},"fitted shade shown on opening night")

func section_legacy()->void:
	w=new_world()
	expect(not w.state.has(Shades.KEY),"fresh world has no shade root")
	expect(w.save(),"save legacy world without the key")
	var old:=World.new()
	expect(old.load_world(save_path) and not old.state.has(Shades.KEY),"legacy save without the key loads")
	expect(Shades.view(old.state.get(Shades.KEY,null),DURING)=={},"nil record views as empty")
	old.state.time=PREP_START+5.0
	w=old
	expect(Shades.valid({}) and Shades.fresh()=={},"empty record is the accepted legacy shape")
	expect(okay(act(ALPHA,3,"friends")) and installed()=={"3":"friends"},"legacy world accepts the first shade")
	# Malformed roots are refused on load or never trusted.
	var broken:=World.new()
	broken.save_path=save_path
	broken.state.picnic=true
	broken.state[Shades.KEY]={"year":1,"installed":{"1":"bogus"}}
	if broken.save():
		var loaded:=World.new()
		var opened:=loaded.load_world(save_path)
		expect(not opened or (loaded.recovered_from_backup and loaded.state.get(Shades.KEY)==record()),"malformed primary save is rejected and only the last valid backup may load")
	else:
		expect(true,"malformed shade root refused at save")
