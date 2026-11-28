extends SceneTree
## Chapter 19 大稻埕年貨籃 (scripts/dadaocheng_new_year.gd) pure rule test.
## No World, no network, no files: records are plain Dictionaries and time is a float.
const NY=preload("res://scripts/dadaocheng_new_year.gd")
const Weather=preload("res://scripts/weather.gd")
const ALPHA:="nianhuo-alpha-token-1a2b"
const BETA:="nianhuo-beta-token-3c4d"
const LATE:="nianhuo-late-token-5e6f"
const DAY:=1440.0
const YEAR_DAYS:=56

var checks:=0
var failures:=0

func expect(value:bool,message:String) -> bool:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)
	return value

## World time of (year, day-of-year, minute).
func at(year:int,day:int,minute:int=0) -> float:
	return float(year*YEAR_DAYS+day)*DAY+float(minute)

func _initialize() -> void:
	check_static()
	check_calendar()
	check_valid()
	check_closed_phases()
	check_flow()
	check_late_and_no_double()
	check_failures_keep_record()
	check_view()
	check_new_year_and_greeting()
	print("DADAOCHENG_NEW_YEAR_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

func check_static() -> void:
	expect(NY.KEY=="dadaocheng_new_year" and NY.ACTION==NY.KEY,"key/action")
	expect(NY.VIEW_KEY=="dadaocheng_new_year_view","view key")
	expect(NY.INVITE_DAY==51 and NY.OPEN_FIRST==52 and NY.OPEN_LAST==54,"days")
	expect(NY.OPEN_MINUTE==1020 and NY.CLOSE_MINUTE==1320,"minutes")
	expect(NY.SITE_CELLS=={"board":Vector2i(30,26),"stock":Vector2i(31,23),"pack":Vector2i(34,27),"deliver":Vector2i(37,23)},"cells")
	expect(NY.OPEN_FIRST==Weather.DAYS_PER_SEASON*3+10,"winter day 11 index")
	expect(NY.RECIPE_ORDER.size()==3 and NY.RECIPES.size()==3,"three recipes")
	var recipients:={}
	for id in NY.RECIPE_ORDER:
		var r:Dictionary=NY.RECIPES[id]
		expect(r.items is Array and r.items.size()==2 and r.items[0]!=r.items[1],"two distinct pieces "+id)
		for item in r.items:expect(item in ["wheat","strawberry_jam","tea_deep"],"existing id "+str(item))
		expect(str(r.name)!="" and NY.TASTE.has(id),"name/taste "+id)
		recipients[r.recipient]=true
	expect(recipients.size()==3 and recipients.has("xiaoli") and recipients.has("milu") and recipients.has("aru"),"rotating recipients")

func check_calendar() -> void:
	expect(NY.calendar(at(0,50,1100))=={"phase":"idle","year":0},"idle")
	expect(NY.calendar(at(0,51,1100)).phase=="invite","invite day")
	expect(NY.calendar(at(0,52,1019)).phase=="waiting","before open")
	expect(NY.calendar(at(0,52,1020)).phase=="open","open minute")
	expect(NY.calendar(at(0,54,1319)).phase=="open","last open minute")
	expect(NY.calendar(at(0,54,1320)).phase=="waiting","close minute")
	expect(NY.calendar(at(0,55,5)).phase=="replay" and NY.calendar(at(0,55,1400)).phase=="replay","replay any hour")
	expect(NY.calendar(at(1,0,0))=={"phase":"idle","year":1},"year rollover")
	expect(NY.calendar(at(3,52,1100)).year==int(Weather.day_index(at(3,52,1100)))/YEAR_DAYS,"derived from Weather")
	expect(NY.calendar(-5.0)=={"phase":"idle","year":0},"negative time clamps")

func check_valid() -> void:
	expect(NY.valid(NY.fresh()),"fresh valid")
	var json:Variant=JSON.parse_string(JSON.stringify(NY.fresh()))
	var before:=JSON.stringify(json)
	expect(NY.valid(json) and JSON.stringify(json)==before,"JSON round trip validates without modifying the data")
	var rec:=NY.fresh()
	NY.apply(rec,ALPHA,"select",at(0,52,1100),"jam_bread")
	var round_trip:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(NY.valid(round_trip),"selected record survives JSON floats")
	var bad:=rec.duplicate(true)
	bad.recipe="nope"
	expect(not NY.valid(bad),"unknown recipe")
	bad=rec.duplicate(true)
	bad.ingredients=["tea_deep"]
	expect(not NY.valid(bad),"ingredient outside recipe")
	bad=rec.duplicate(true)
	bad.packed=true
	expect(not NY.valid(bad),"packed without ingredients")
	bad=rec.duplicate(true)
	bad.claimed={ALPHA:true}
	expect(not NY.valid(bad),"claimed without earned")
	bad=rec.duplicate(true)
	bad.erase("earned")
	expect(not NY.valid(bad),"missing key")
	expect(not NY.valid("x") and not NY.valid({}),"non dictionary / empty")
	bad=rec.duplicate(true)
	bad.year=1.5
	expect(not NY.valid(bad),"fractional year")

func check_closed_phases() -> void:
	for t:float in [at(0,50,1100),at(0,51,1100),at(0,52,600),at(0,54,1320),at(0,56,1100)]:
		var rec:=NY.fresh()
		var r:=NY.apply(rec,ALPHA,"select",t,"jam_bread")
		expect(not r.ok and rec==NY.fresh(),"select denied outside open hours t=%s"%str(t))
	var replay:=NY.fresh()
	expect(NY.apply(replay,ALPHA,"select",at(0,55,30),"tea_jam").ok,"replay day any hour")
	expect(not NY.apply(NY.fresh(),ALPHA,"bogus",at(0,52,1100)).ok,"unknown verb")
	expect(not NY.apply(NY.fresh(),"","select",at(0,52,1100),"jam_bread").ok,"empty actor")
	expect(not NY.apply(NY.fresh(),ALPHA,"select",at(0,52,1100),"nope").ok,"unknown recipe")
	expect(not NY.apply(NY.fresh(),ALPHA,"stock",at(0,52,1100),"wheat").ok,"stock needs a basket")

func check_flow() -> void:
	var t:=at(0,52,1100)
	var rec:=NY.fresh()
	expect(NY.apply(rec,ALPHA,"select",t,"jam_bread").ok,"select")
	expect(not NY.apply(rec,BETA,"select",t,"tea_jam").ok and rec.recipe=="jam_bread","no replacement of an ongoing basket")
	expect(not NY.apply(rec,ALPHA,"stock",t,"tea_deep").ok,"item outside recipe denied")
	var stock:=NY.apply(rec,BETA,"stock",t,"wheat")
	expect(stock.ok and not stock.has("consume"),"stock is free")
	expect(not NY.apply(rec,ALPHA,"stock",t,"wheat").ok,"duplicate stock denied")
	var dup:=NY.apply(rec,ALPHA,"donate",t,"wheat")
	expect(not dup.ok and not dup.has("consume"),"duplicate donate does not consume")
	expect(not NY.apply(rec,ALPHA,"pack",t).ok and not rec.packed,"pack needs all pieces")
	expect(not NY.apply(rec,ALPHA,"deliver",t).ok,"deliver needs packed")
	var donate:=NY.apply(rec,ALPHA,"donate",t,"strawberry_jam")
	expect(donate.ok and donate.get("consume")=="strawberry_jam","donate consumes own item")
	expect(not NY.apply(rec,ALPHA,"pack",t,"x").ok,"pack takes no arg")
	expect(NY.apply(rec,BETA,"pack",t).ok and rec.packed,"pack")
	expect(not NY.apply(rec,ALPHA,"stock",t,"wheat").ok,"no stocking after pack")
	expect(not NY.apply(rec,ALPHA,"claim",t).ok,"no claim before delivery")
	expect(NY.apply(rec,ALPHA,"deliver",t).ok and rec.delivered,"deliver")
	expect(not NY.apply(rec,ALPHA,"deliver",t).ok,"deliver once")
	expect(NY.valid(rec),"record valid after flow")
	# role separation: non-contributor cannot claim; contributors claim once each.
	var late:=NY.apply(rec,LATE,"claim",t)
	expect(not late.ok and not late.has("reward"),"non-contributor cannot claim")
	var a:=NY.apply(rec,ALPHA,"claim",t)
	expect(a.ok and a.get("reward")==true,"selector claims")
	expect(not NY.apply(rec,ALPHA,"claim",t).ok,"no double claim")
	var b:=NY.apply(rec,BETA,"claim",at(0,56,5))
	expect(b.ok and b.get("reward")==true,"stocker claims even after closing")
	expect(not NY.apply(rec,BETA,"claim",at(0,56,6)).ok,"still once")
	expect(rec.claimed.size()==2 and rec.earned.size()==2,"rewards conserved: two contributors, two claims")

func check_late_and_no_double() -> void:
	var t:=at(0,53,1100)
	var rec:=NY.fresh()
	NY.apply(rec,ALPHA,"select",t,"tea_bread")
	NY.apply(rec,ALPHA,"stock",t,"wheat")
	NY.apply(rec,ALPHA,"stock",t,"tea_deep")
	NY.apply(rec,ALPHA,"pack",t)
	NY.apply(rec,ALPHA,"deliver",t)
	expect(not NY.apply(rec,ALPHA,"select",t,"jam_bread").ok,"finished contributor cannot reopen")
	expect(not NY.apply(rec,LATE,"stock",t,"wheat").ok,"sent basket takes no more pieces")
	# Late (not a member) opens the next basket; Alpha keeps the earned right but gets nothing extra.
	expect(NY.apply(rec,LATE,"select",t,"jam_bread").ok,"late player opens a new basket")
	expect(rec.recipe=="jam_bread" and not rec.delivered and rec.earned.has(ALPHA) and not rec.earned.has(LATE),"reset keeps earned")
	expect(not NY.apply(rec,BETA,"select",t,"tea_jam").ok,"new basket is also not replaceable")
	expect(NY.apply(rec,ALPHA,"claim",t).ok,"earned player still claims during the next basket")
	expect(NY.apply(rec,ALPHA,"stock",t,"wheat").ok,"alpha may still help")
	NY.apply(rec,LATE,"donate",t,"strawberry_jam")
	NY.apply(rec,LATE,"pack",t)
	NY.apply(rec,LATE,"deliver",t)
	expect(rec.earned.size()==2,"earned = alpha + late only, no duplicates")
	expect(not NY.apply(rec,ALPHA,"claim",t).ok,"alpha cannot claim twice across baskets")
	expect(NY.apply(rec,LATE,"claim",t).ok,"late claims")
	expect(rec.claimed.size()==2 and NY.valid(rec),"two rewards in total")

func check_failures_keep_record() -> void:
	var t:=at(0,52,1100)
	var rec:=NY.fresh()
	NY.apply(rec,ALPHA,"select",t,"jam_bread")
	var before:=rec.duplicate(true)
	for step in [["stock","nope"],["donate","tea_deep"],["pack",""],["deliver",""],["select","tea_jam"],["claim",""]]:
		var r:=NY.apply(rec,BETA,str(step[0]),t,str(step[1]))
		expect(not r.ok and rec==before,"failure leaves record unchanged: "+str(step))
	var broken:={"year":0}
	expect(not NY.apply(broken,ALPHA,"select",t,"jam_bread").ok and broken=={"year":0},"broken record rejected untouched")
	var future:=NY.fresh()
	future.year=5
	expect(not NY.apply(future,ALPHA,"select",t,"jam_bread").ok,"record from the future rejected")

func check_view() -> void:
	var t:=at(0,52,1100)
	var rec:=NY.fresh()
	var v:=NY.view(rec,ALPHA,t)
	for field in ["phase","year","can_select","recipe","ingredients","packed","delivered","can_claim","claimed","recipient","status","ongoing"]:
		expect(v.has(field),"view field "+field)
	expect(v.can_select and v.status=="empty" and not v.ongoing and v.phase=="open" and v.year==0,"empty open view")
	expect(not NY.view(rec,ALPHA,at(0,51,1100)).can_select,"invite day cannot select")
	NY.apply(rec,ALPHA,"select",t,"tea_jam")
	v=NY.view(rec,BETA,t)
	expect(not v.can_select and v.ongoing and v.status=="gathering" and v.recipient=="aru" and v.missing.size()==2,"gathering view")
	expect(v.can_stock and not v.can_pack and not v.contributor,"gathering abilities")
	NY.apply(rec,BETA,"stock",t,"strawberry_jam")
	NY.apply(rec,BETA,"donate",t,"tea_deep")
	expect(NY.view(rec,BETA,t).can_pack,"pack ready")
	NY.apply(rec,BETA,"pack",t)
	expect(NY.view(rec,BETA,t).can_deliver and NY.view(rec,BETA,t).status=="packed","deliver ready")
	NY.apply(rec,BETA,"deliver",t)
	v=NY.view(rec,BETA,t)
	expect(v.delivered and v.status=="delivered" and v.can_claim and not v.claimed,"delivered view")
	expect(not NY.view(rec,LATE,t).can_claim and NY.view(rec,LATE,t).can_select,"non-member sees select, not claim")
	NY.apply(rec,BETA,"claim",t)
	v=NY.view(rec,BETA,t)
	expect(v.claimed and not v.can_claim and not v.can_select,"claimed view")

func check_new_year_and_greeting() -> void:
	var t0:=at(0,52,1100)
	var rec:=NY.fresh()
	NY.apply(rec,ALPHA,"select",t0,"tea_bread")
	NY.apply(rec,ALPHA,"stock",t0,"wheat")
	NY.apply(rec,ALPHA,"stock",t0,"tea_deep")
	NY.apply(rec,ALPHA,"pack",t0)
	# Greeting only after delivery.
	var spring:=at(1,1,600)
	expect(NY.greeting(rec,ALPHA,spring,"milu")=="","no greeting before delivery")
	NY.apply(rec,ALPHA,"deliver",t0)
	var own:=NY.greeting(rec,ALPHA,spring,"milu")
	var pub:=NY.greeting(rec,LATE,spring,"milu")
	expect(own!="" and pub!="" and own.begins_with(pub) and own!=pub,"recipient greets publicly, with an own line for contributors")
	expect(NY.greeting(rec,ALPHA,spring,"xiaoli")=="" and NY.greeting(rec,ALPHA,spring,"aru")=="","other residents silent")
	expect(NY.greeting(rec,ALPHA,at(1,2,10),"milu")!="" and NY.greeting(rec,ALPHA,at(1,3,10),"milu")=="","spring days 1-3 only")
	expect(NY.greeting(rec,ALPHA,at(0,1,10),"milu")=="" and NY.greeting(rec,ALPHA,at(2,1,10),"milu")=="","only the previous year")
	# Unclaimed reward stays claimable through next spring, before the next year's basket.
	expect(NY.apply(rec,ALPHA,"claim",spring).ok,"previous year's reward claimable in spring")
	expect(not NY.apply(rec,ALPHA,"claim",spring).ok,"and only once")
	NY.apply(rec,BETA,"select",t0,"jam_bread")
	NY.apply(rec,BETA,"stock",t0,"wheat")
	NY.apply(rec,BETA,"stock",t0,"strawberry_jam")
	NY.apply(rec,BETA,"pack",t0)
	NY.apply(rec,BETA,"deliver",t0)
	expect(NY.greeting(rec,ALPHA,spring,"milu")==own,"A second basket retains the first recipient's personal thanks")
	expect(NY.greeting(rec,BETA,spring,"xiaoli").ends_with(NY.THANKS_OWN) and not NY.greeting(rec,ALPHA,spring,"xiaoli").ends_with(NY.THANKS_OWN),"Each basket personalises thanks for its own contributors")
	# Reopen: next year's first select starts a fresh annual basket with new earned/claimed.
	var t1:=at(1,53,1200)
	expect(not NY.apply(rec,ALPHA,"stock",t1,"wheat").ok and rec.year==0,"no basket carried into the new year")
	expect(NY.apply(rec,ALPHA,"select",t1,"jam_bread").ok and rec.year==1,"alpha may start again next year")
	expect(rec.earned.is_empty() and rec.claimed.is_empty() and rec.recipe=="jam_bread","new year record is clean")
	expect(NY.greeting(rec,ALPHA,at(2,1,10),"xiaoli")=="","undelivered basket gives no greeting")
	# Replay reopens the same annual basket.
	expect(not NY.apply(rec,BETA,"select",at(1,55,10),"tea_jam").ok,"replay shares the ongoing annual basket")
	expect(NY.apply(rec,BETA,"stock",at(1,55,10),"strawberry_jam").ok,"replay day lets friends help")
	expect(NY.valid(rec),"record valid at the end")
