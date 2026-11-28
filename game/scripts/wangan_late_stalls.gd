extends RefCounted
## 原創「望安晚班小攤」：冬 9–10 日傍晚 16:30–21:00，渡口擺出點心攤、修物攤、舊物攤。
## 純權威模型：不做 IO、不用隨機、不讀系統時鐘；不發放背包物品或鈴幣，只留下「手帳印章」。
## 紀錄 raw（由世界儲存）：{} 或 {"actors":{token:{"year":int,"stage":0..3,"stamps":[年份…，新到舊]}}}。
## 進度只對該 token 本年有效；第 3 階段完成即蓋本年印章，同年不能重做。離開或重啟都保留。

const Weather := preload("res://scripts/weather.gd")
const KEY := "wangan_late_stalls"
const ACTION := KEY
const VIEW_KEY := "own_wangan_late_stalls"
const SITES_KEY := "wangan_late_stalls_sites"
const POINT := "wangan_late_stalls:"
const TITLE := "望安晚班小攤"
const OPEN_FIRST := 50
const OPEN_LAST := 51
const INVITE_DAY := 49
const OPEN_MINUTE := 990
const CLOSE_MINUTE := 1260
const REACH := 2.4
const STATIONS := ["snack", "repair", "curios"]
const LABELS := {"snack": "點心攤", "repair": "修物攤", "curios": "舊物攤"}
const MAX_STAGE := 3
const MAX_STAMPS := 8
const MAX_ACTORS := 4096
const MAX_ACTOR_LEN := 128
const MAX_YEAR := 65536
const ENTRY_KEYS := ["year", "stage", "stamps"]
const CANDIDATES := {
	"snack": [Vector2i(41, 33), Vector2i(42, 33), Vector2i(41, 34)],
	"repair": [Vector2i(37, 30), Vector2i(37, 31), Vector2i(35, 30)],
	"curios": [Vector2i(45, 31), Vector2i(45, 33), Vector2i(46, 33)],
}
const STAGES := [
	["擦亮燈罩", "扣緊燈罩的小扣", "試亮提燈"],
	["擦亮銅鈴", "校正鬆掉的鈴舌", "輕搖聽聲音"],
	["刷掉籃縫的碎屑", "綁緊鬆開的提把", "提起來試試看"],
]
const STORIES := [
	{"item": "舊提燈", "owner": "阿榆", "story": "這盞提燈跟著漁船出過好多次海，燈罩上的刮痕都是浪的記號。"},
	{"item": "小銅鈴", "owner": "米露", "story": "鈴舌換過兩次，但聲音還是和小時候在渡口聽到的一樣。"},
	{"item": "藤編提籃", "owner": "小栗", "story": "提把磨得發亮，是一代一代的人提著它去趕晚市的緣故。"},
]
const SNACK_LINES := ["薑茶的熱氣在冬天傍晚繞著燈打轉。", "花生糖切得小小塊，剛好讓每個路過的人都嚐得到。", "烤地瓜的香味，從攤子一路飄到棧橋。"]
const CURIOS_LINES := ["攤上的舊物都貼著小紙籤，寫著它們從哪一戶人家來。", "貝殼、舊鈕扣和半截鉛筆，各有各的故事。", "老闆說東西不賣，翻一翻、聽一聽就好。"]

static func _day(time:float) -> int:
	return int(Weather.day_index(time))

static func calendar(time:float) -> Dictionary:
	var length:=Weather.DAYS_PER_SEASON*4
	var day:=_day(time)
	var doy:=day%length
	var minute:=fposmod(Weather.safe_time(time),Weather.DAY_SECONDS)
	var phase:="closed"
	if doy<INVITE_DAY:phase="upcoming"
	elif doy==INVITE_DAY or (doy==OPEN_FIRST and minute<OPEN_MINUTE):phase="invite"
	elif doy>=OPEN_FIRST and doy<=OPEN_LAST and minute>=OPEN_MINUTE and minute<CLOSE_MINUTE:phase="open"
	return {"year":floori(float(day)/float(length))+1,"doy":doy,"minute":minute,"phase":phase,
		"reopens":(doy==OPEN_FIRST and minute>=CLOSE_MINUTE) or (doy==OPEN_LAST and minute<OPEN_MINUTE)}

static func _whole(value:Variant,lo:int,hi:int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and floorf(float(value))==float(value) and float(value)>=lo and float(value)<=hi

static func _entry_ok(entry:Variant) -> bool:
	if not entry is Dictionary or entry.size()!=ENTRY_KEYS.size():return false
	for key:String in ENTRY_KEYS:
		if not entry.has(key):return false
	if not _whole(entry.year,1,MAX_YEAR) or not _whole(entry.stage,0,MAX_STAGE):return false
	var stamps:Variant=entry.stamps
	if not stamps is Array or stamps.size()>MAX_STAMPS:return false
	var previous:=MAX_YEAR+1
	for stamp:Variant in stamps:
		if not _whole(stamp,1,int(entry.year)) or int(stamp)>=previous:return false
		previous=int(stamp)
	var stamped:bool=stamps.size()>0 and int(stamps[0])==int(entry.year)
	return stamped==(int(entry.stage)==MAX_STAGE)

static func _token_ok(token:Variant) -> bool:
	return token is String and token.length()>0 and token.length()<=MAX_ACTOR_LEN

static func valid(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	if raw.is_empty():return true
	if raw.size()!=1 or not raw.has("actors") or not raw.actors is Dictionary or raw.actors.size()>MAX_ACTORS:return false
	for token:Variant in raw.actors:
		if not _token_ok(token) or not _entry_ok(raw.actors[token]):return false
	return true

static func _entry(raw:Variant,token:String) -> Dictionary:
	if raw is Dictionary and raw.get("actors") is Dictionary and _entry_ok(raw.actors.get(token)):
		var found:Dictionary=raw.actors[token]
		return {"year":int(found.year),"stage":int(found.stage),"stamps":(found.stamps as Array).map(func(v):return int(v))}
	return {"year":0,"stage":0,"stamps":[]}

static func view(raw:Variant,token:String,time:float) -> Dictionary:
	var schedule:=calendar(time)
	var year:int=schedule.year
	var entry:=_entry(raw,token) if _token_ok(token) else {"year":0,"stage":0,"stamps":[]}
	var stage:int=int(entry.stage) if int(entry.year)==year else 0
	var variant:=posmod(year-1,STORIES.size())
	var story:=story_for(year)
	return {"year":year,"phase":schedule.phase,"stage":stage,"stamps":entry.stamps,
		"item":story.item,"owner":story.owner,"story":story.story,"stages":STAGES[variant].duplicate(),
		"reopens":schedule.reopens,"snack":SNACK_LINES[variant],"curios":CURIOS_LINES[variant]}

static func story_for(year:int) -> Dictionary:
	return STORIES[posmod(year-1,STORIES.size())].duplicate()

static func _fail(message:String) -> Dictionary:
	return {"ok":false,"message":message}

static func apply(raw:Variant,token:String,time:float,arg:String) -> Dictionary:
	if not is_finite(time):return _fail("時間不正確。")
	if not valid(raw):return _fail("手帳紀錄無法讀取。")
	if not _token_ok(token):return _fail("身分不正確。")
	if arg not in ["0","1","2"]:return _fail("沒有這個步驟。")
	var schedule:=calendar(time)
	if schedule.phase!="open":return _fail("晚班小攤只在冬 9–10 日 16:30–21:00 營業。")
	var year:int=schedule.year
	var entry:=_entry(raw,token)
	if int(entry.year)>year:return _fail("手帳已經記到之後的年份。")
	var stage:int=int(entry.stage) if int(entry.year)==year else 0
	if stage>=MAX_STAGE:return _fail("今年的晚班印章已經蓋好了。")
	if int(arg)!=stage:return _fail("先完成上一道修物步驟。" if int(arg)>stage else "這一步已經完成了。")
	var actors:Dictionary={}
	if raw is Dictionary and raw.has("actors"):actors=(raw.actors as Dictionary).duplicate(true)
	if not actors.has(token) and actors.size()>=MAX_ACTORS:return _fail("今晚的人太多，請稍後再來。")
	var stamps:Array=entry.stamps
	stage+=1
	if stage==MAX_STAGE:
		stamps.push_front(year)
		stamps=stamps.slice(0,MAX_STAMPS)
	actors[token]={"year":year,"stage":stage,"stamps":stamps}
	var done:=stage==MAX_STAGE
	return {"ok":true,"message":"修好了，晚班手帳蓋上今年的印章。" if done else "%s完成。"%STAGES[posmod(year-1,STAGES.size())][stage-1],"record":{"actors":actors}}

static func _clear(snapshot:Dictionary,cell:Vector2i) -> bool:
	var key:="%d,%d"%[cell.x,cell.y]
	for layer:String in ["objects","crops","forest","roofs","ground"]:
		var data:Variant=snapshot.get(layer,{})
		if data is Dictionary and data.has(key):return false
	return true

## 僅伺服器選址，依各站優先順序尋找空地，跳過玩家物件或既有碰撞。
static func sites(snapshot:Dictionary, blocked:=Callable()) -> Dictionary:
	var found:Dictionary={}
	if str(snapshot.get("region_id","home"))!="home" or snapshot.get("picnic",false)!=true:return found
	var time:Variant=snapshot.get("time",0.0)
	if not (time is int or time is float) or calendar(float(time)).phase!="open":return found
	for station:String in STATIONS:
		for cell:Vector2i in CANDIDATES[station]:
			if _clear(snapshot,cell) and (not blocked.is_valid() or not blocked.call(cell)) and not found.values().has(cell):
				found[station]=cell
				break
	return found
