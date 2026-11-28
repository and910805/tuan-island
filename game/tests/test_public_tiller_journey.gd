extends "res://tests/test_salt_pan_journey.gd"
## T064 public tiller: a genuinely new late-join player on a NATURALLY PROGRESSED host
## world (the unmodified earned salt-pan journey runs first: real chapter one, picnic,
## tea, garden, salt pans). PROGRAM VERIFICATION WITH AN ACCELERATED IN-PROCESS CLOCK.
##
## The newcomer (fresh World.add_player after all of that) earns everything:
##  * gathers wood/stone with axe/pick, crafts a kiln kit at the host's bench (benches
##    have no owner gate for crafting; the host's bench ownership is asserted),
##    builds their OWN charcoal kiln, makes charcoal with World.step waits;
##  * walks (World.move_player along BFS routes) to the real rack, registers;
##  * tills with the real till_area, paying exactly one of their own charcoal;
##  * never holds a tiller item; save -> plain World reload -> second pass, then no fuel.
## Nothing is seeded: no flag, inventory, position or device is written by this file.
## Constraint: runs the whole salt-pan journey first (slow, like the festival test).
## Prints PUBLIC_TILLER_JOURNEY ... before the parent's SALT_PAN_JOURNEY lines.

const PT:=World.PUBLIC_TILLER
const TILLER_LATE:="public-tiller-late-member"
const NO_FUEL:="耕田機需要木炭，這次沒有施工"

var tj_started:=false
var tj_checks_start:=0
var tj_failures_start:=0
var tj_cells:Array=[]
var tj_second:Array=[]
var tj_kiln:=Vector2i(-1,-1)

func finish() -> void:
	if tj_started:
		print("PUBLIC_TILLER_JOURNEY label=\"%s\" first_pass=%d second_pass=%d kiln=%s actions=%d slice_checks=%d passed=%s"%[LABEL,tj_cells.size(),tj_second.size(),str(tj_kiln),actions,checks-tj_checks_start,failures==tj_failures_start and not failed])
	super.finish()

func run() -> void:
	super.run()
	if failed:return
	tj_started=true
	tj_checks_start=checks
	tj_failures_start=failures
	sledger.clear()
	late_start()
	if failed:return
	earn_charcoal()
	if failed:return
	register_and_till()
	if failed:return
	reload_and_continue()

func owned_by_late(keys:Array) -> bool:
	for key:String in keys:
		if not world.state.crops.has(key) or str(world.state.crops[key].get("owner",""))!=TILLER_LATE:return false
	return not keys.is_empty()

func late_start() -> void:
	expect(bool(world.state.picnic) and World.COMMUNITY.table_cell(world.state)!=World.COMMUNITY.NO_CELL,"T064: the host world really held the picnic")
	expect(bench_cell!=Vector2i(-1,-1) and world.state.objects[World.key(bench_cell)].type=="bench" and world.state.objects[World.key(bench_cell)].owner in [TOKEN_A,TOKEN_B],"T064: a host-built bench exists as a shared station")
	world.add_player(TILLER_LATE,"Tiller Late")
	tok=TILLER_LATE
	expect(world.player_region(tok)=="home" and not PT.can_till(person()) and int(bag().get("tiller",0))==0 and int(bag().get("charcoal",0))==0,"T064: the newcomer has no tiller, no charcoal and no loan")
	for key:String in world.state.objects:expect(world.state.objects[key].get("owner","")!=TILLER_LATE,"T064: the newcomer owns no device yet")
	refuse("till_area",open_cell(),"",PT.NEED_MACHINE)

## Own charcoal: gather, craft the kiln kit at the host's bench, own kiln, real 16 s run.
func earn_charcoal() -> void:
	var proc:Dictionary=World.INDUSTRY.PROCESS.charcoal
	var kit:Dictionary=World.CRAFT.kiln_kit.ingredients
	gather({"wood":int(kit.wood)+int(proc.ingredients.wood),"stone":int(kit.stone)})
	if failed:return
	craft("kiln_kit")
	expect(int(bag().get("kiln_kit",0))==1,"T064: the host's bench crafted the newcomer's kiln kit")
	tj_kiln=open_cell()
	if not expect(tj_kiln!=Vector2i(-1,-1),"T064: a free kiln site exists"):return
	sact("build",tj_kiln,"charcoal_kiln")
	expect(world.state.objects[World.key(tj_kiln)].owner==TILLER_LATE and int(bag().get("kiln_kit",0))==0,"T064: the newcomer built and owns their kiln from the kit")
	var wood:=int(bag().get("wood",0))
	sact("start_processing",tj_kiln,"charcoal")
	expect(int(bag().get("wood",0))==wood-int(proc.ingredients.wood),"T064: the kiln burned the newcomer's own wood")
	wait(float(proc.time))
	sact("claim_processing",tj_kiln)
	expect(int(bag().get("charcoal",0))==int(proc.yield),"T064: the newcomer holds earned charcoal (%d)"%int(proc.yield))

func register_and_till() -> void:
	var loan:Vector2i=PT.loan_cell(world.state)
	if not expect(loan!=PT.NO_SITE,"T064: the loan cell exists after the picnic"):return
	var before:=bag().duplicate(true)
	walk_to(loan)
	sact(PT.ACTION,loan)
	expect(PT.borrowed(person()) and not PT.owns(person()),"T064: registering at the rack sets only the flag")
	expect_same(bag(),before,"T064: registering grants no inventory")
	refuse(PT.ACTION,loan,"",PT.ALREADY)
	var field:=open_cell()
	if not expect(field!=Vector2i(-1,-1),"T064: a legal field exists"):return
	walk_to(field)
	if failed:return
	tj_cells=World.TILLER.plan(world,tok,field).cells.duplicate()
	if not expect(tj_cells.size()>=1,"T064: the pass has legal cells"):return
	for key:String in tj_cells:expect(not world.state.crops.has(key),"T064: %s untilled before the pass"%key)
	var fuel:=int(bag().get("charcoal",0))
	sact("till_area",field)
	expect(int(bag().get("charcoal",0))==fuel-1,"T064: the pass cost exactly one of their own charcoal")
	expect(owned_by_late(tj_cells),"T064: every planned cell is a plot owned by the newcomer")
	expect(int(bag().get("tiller",0))==0 and not world.state.players[tok].inventory.has("tiller"),"T064: no tradable tiller ever entered the bag")

func reload_and_continue() -> void:
	expect(world.save(),"T064: save before reload")
	var reopened:=World.new()
	if not expect(reopened.load_world(save_path) and not reopened.recovered_from_backup,"T064: the primary save reloads"):return
	reopened.save_path=save_path
	reopened.add_player(TILLER_LATE,"Tiller Late")
	world=reopened
	expect(PT.borrowed(person()) and int(bag().get("tiller",0))==0 and int(bag().get("charcoal",0))==1,"T064: reload keeps the flag, no tiller, one charcoal left")
	expect(owned_by_late(tj_cells),"T064: reload keeps the first plots with their owner")
	refuse(PT.ACTION,PT.loan_cell(world.state),"",PT.ALREADY)
	wait(World.TILLER.COOLDOWN+0.2)
	var field:=open_cell()
	if not expect(field!=Vector2i(-1,-1),"T064: a second legal field exists"):return
	walk_to(field)
	if failed:return
	tj_second=World.TILLER.plan(world,tok,field).cells.duplicate()
	if not expect(tj_second.size()>=1,"T064: the second pass has legal cells"):return
	sact("till_area",field)
	expect(int(bag().get("charcoal",0))==0 and owned_by_late(tj_second) and owned_by_late(tj_cells),"T064: after reload the same loan tills again for the last charcoal")
	wait(World.TILLER.COOLDOWN+0.2)
	var third:=open_cell()
	if not expect(third!=Vector2i(-1,-1),"T064: a third field is available for the empty-fuel check"):return
	refuse("till_area",third,"",NO_FUEL)
	expect(int(bag().get("tiller",0))==0 and PT.borrowed(person()),"T064: out of fuel the loan stays and still no tiller exists")
