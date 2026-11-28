extends RefCounted

const Supper=preload("res://scripts/moon_supper.gd")
const Weather=preload("res://scripts/weather.gd")
const SITES:={"stall":Vector2i(37,28),"oven":Vector2i(38,33)}
const TITLES:={"stall":"麻豆文旦攤","oven":"月餅烤爐"}
const PREFIX:=Supper.KEY+":"
const SUNSET:=1080.0

static func public_venue(snapshot:Dictionary)->bool:
	if snapshot.get("region_id","home")!="home" or not snapshot.get("picnic",false):return false
	return Supper.calendar(float(snapshot.get("time",0.0))).phase in ["invite","open"]

static func evening(snapshot:Dictionary)->bool:
	return Supper.calendar(float(snapshot.get("time",0.0))).phase=="open" and fposmod(float(snapshot.get("time",0.0)),Weather.DAY_SECONDS)>=SUNSET

static func site_open(snapshot:Dictionary,station:String)->bool:
	if not public_venue(snapshot) or not SITES.has(station):return false
	var cell:Vector2i=SITES[station]
	var key:="%d,%d"%[cell.x,cell.y]
	for layer:String in ["objects","crops","forest","roofs"]:
		if snapshot.get(layer,{}).has(key):return false
	return true

static func points(snapshot:Dictionary)->Dictionary:
	var result:Dictionary={}
	for station:String in SITES:
		if site_open(snapshot,station):result[PREFIX+station]=Vector2(SITES[station])+Vector2(0.5,0.5)
	return result
