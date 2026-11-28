extends RefCounted
## 池上稻浪共餐面板。規則在 chishang_rice_feast.gd；這裡只讀快照 own_chishang_rice_feast，
## 動作一律走 app.session.perform(Rules.ACTION, Valley.SITES[site], verb)：
##   thresh（打穀棚）、cook:free / cook:egg / cook:sweet_potato（田邊灶）、watch / claim（共餐長桌）。
## 本面板兩個畫面，各自固定尺寸（layout() 不看內容高度，只換 meta 裡的畫面）：
##   "feast"   ：四站一頁——準備階段與收尾提示、背包數量、主人與風味、各站按鈕（永遠都在，只灰掉／改字）。
##   "journal" ：open(app,"journal")，離開池上也能開；列今年卡片與 view.history（陣列）。
## 結構只建一次（日誌除外，內容變了才重建它自己那一小塊）；refresh_open 原地改字。沒有 HFlowContainer，
## 所以內容變多寡也不會觸發重新排版而改變面板尺寸（先前的動態 HFlow 版本會崩）。
## 送出：按鈕→call_deferred 才真的送；pending 期間所有動作鈕灰掉，結果（handle_result）或 6 秒逾時才解除。
## 本機 session 可能在 perform() 裡直接回呼 handle_result，所以 pending 一定先設再送，送完不再碰節點。
## 開蓋秀被接受後開 app.ChishangShow.open(app,view)；已看過的人用 ChishangReplay 重播，不再送任何交易。
const Rules=preload("res://scripts/chishang_rice_feast.gd")
const Valley=preload("res://scripts/chishang_valley.gd")
const Pixel=preload("res://scripts/inventory_pixel_theme.gd")
const Items=preload("res://scripts/inventory_item_art.gd")

const LAYOUT:="chishang_feast"
const TITLE:="池上稻浪共餐"
const VIEW_META:="chishang_view"
const SITE_META:="chishang_site"
const PENDING:="chishang_pending"
const PENDING_AT:="chishang_pending_at"
const PAYLOAD:="chishang_payload"
const SIG:="chishang_sig"
const PENDING_TIMEOUT_MS:=6000
const SIZES:={"feast":Vector2(760,570),"journal":Vector2(640,480)}
const MAX_HISTORY:=24
const INK:=Color("3d422d")
const MUTED:=Color("7a6f58")
const WARN:=Color("9c4b32")
const GOOD:=Color("3e664b")
const GOLD:=Color("c98a1c")
const DEFAULT_FAIL:="這一步沒有完成，請再試一次。"

const ICONS:={"thresh":"rice_seed","free":"rice","egg":"egg","sweet_potato":"sweet_potato","watch":"star_rice_ball","claim":Rules.REWARD}
const CUES:={"thresh":"farm_pass","cook":"stove_start","watch":"meal_serve","claim":"reward"}
const COOK_ORDER:=["free","egg","sweet_potato"]
const COOK_TITLES:={"free":"免費白飯","egg":"加一顆蛋","sweet_potato":"加一份地瓜"}
const HOST_FLAVOR:={
	"granary_uncle":"穀倉伯用老柴燒灶：火要壓小，鍋蓋不掀，米香才悶得出來。",
	"paddy_aunt":"田埂嬸一把一把手打稻穗，說比小型碾米機慢，但米粒完整、甜味留得住。",
}
const HOST_FALLBACK:="今年的主人把稻穗和柴火都準備好了。"

# ------------------------------------------------------------ pure helpers --

static func _dict(v:Variant) -> Dictionary:
	return v if v is Dictionary else {}

static func view_of(app) -> Dictionary:
	return _dict(_dict(app.session.snapshot).get(Rules.VIEW_KEY,{}))

static func _flag(v:Dictionary,key:String) -> bool:
	var x:Variant=v.get(key,false)
	return x is bool and x

static func inventory(app) -> Dictionary:
	var person:=_dict(_dict(_dict(app.session.snapshot).get("players",{})).get(app.session.own_id,{}))
	return _dict(person.get("inventory",{}))

static func _count(inv:Dictionary,id:String) -> int:
	var n:Variant=inv.get(id,0)
	return int(n) if n is int or n is float else 0

static func _hm(minute:int) -> String:
	return "%02d:%02d"%[floori(float(minute)/60.0),minute%60]

static func _icon(id:String) -> Texture2D:
	return Items.icon(str(ICONS.get(id,id)))

static func _phase(v:Dictionary) -> String:
	return str(v.get("phase","upcoming"))

static func _live(v:Dictionary) -> bool:
	return _phase(v) in ["open","makeup"]

## 準備階段：thresh → cook → watch → claim → done。
static func stage_of(v:Dictionary) -> String:
	if _flag(v,"can_watch") and not _flag(v,"threshed"):return "visit"
	if _flag(v,"can_claim"):return "claim"
	if not _flag(v,"threshed"):return "thresh"
	if str(v.get("dish",""))=="":return "cook"
	if not _flag(v,"attended"):return "watch"
	return "done"

## 一行下一步提示與顏色：[文字,Color]。
static func guidance(v:Dictionary) -> Array:
	if v.is_empty():return ["池上稻浪共餐還沒有消息。",MUTED]
	var phase:=_phase(v)
	if _flag(v,"claimed") and not _live(v):
		return ["稻米籃已經收好了。明年換另一位主人，再來看新的共餐。",GOOD]
	match phase:
		"upcoming":return ["稻浪共餐在秋 12 日邀請，秋 13 日開席，先去田邊走走。",MUTED]
		"invite":return ["明天（秋 13 日）9:00 開席，到時候先去打穀棚。",INK]
		"waiting":return ["今天 9:00 開席，再等一下。",MUTED]
		"closed":return ["今年的共餐收席了。補辦只在秋 14 日 9:00–18:00。",MUTED]
	match stage_of(v):
		"thresh":return ["第一步：到打穀棚把新稻打好。",INK]
		"visit":return ["可到長桌看開蓋，或先到打穀棚體驗。",INK]
		"cook":return ["第二步：到田邊灶煮飯，白飯免費，也可以加一顆蛋或一份地瓜。",INK]
		"watch":
			if _flag(v,"show_open"):return ["第三步：到共餐長桌看開蓋秀。",GOOD]
			return ["飯煮好了，%s 開蓋秀，到時再來長桌。"%_hm(int(v.get("show_minute",Rules.SHOW_MINUTE))),INK]
		"claim":return ["看完開蓋秀了，到共餐長桌領稻米籃。",GOOD]
	return ["今年的共餐都完成了。",GOOD]

static func flavor(v:Dictionary) -> String:
	return str(HOST_FLAVOR.get(str(v.get("host","")),HOST_FALLBACK))

static func _dish_note(arg:String,inv:Dictionary) -> String:
	if arg=="free":return "不扣物品"
	return "背包 %d"%_count(inv,arg)

## 這一個動作現在能不能送（含背包數量）。
static func allowed(v:Dictionary,inv:Dictionary,verb:String,arg:String="") -> bool:
	match verb:
		"thresh":return _flag(v,"can_thresh")
		"cook":
			if not _flag(v,"can_cook") or not (arg in Rules.COOK_ARGS):return false
			return arg=="free" or _count(inv,arg)>=1
		"watch":return _flag(v,"can_watch")
		"claim":return _flag(v,"can_claim")
	return false

static func request(verb:String,arg:String="") -> String:
	return "%s:%s"%[verb,arg] if arg!="" else verb

## 這個動作該在哪一站做；站點座標一律取 Valley.SITES。
static func site_for(verb:String) -> String:
	return str(Rules.SITES_BY_VERB.get(verb,"table"))

static func at_station(app,verb:String) -> bool:
	var site:=site_for(verb)
	if app.modal.get_meta(SITE_META,"")!=site:return false
	var snapshot:Dictionary=app.session.snapshot
	if snapshot.get("region_id")!=Valley.REGION:return false
	var player:Dictionary=snapshot.get("players",{}).get(app.session.own_id,{})
	if player.is_empty():return false
	var center:=Vector2(Valley.SITES[site])+Vector2(0.5,0.5)
	return Vector2(float(player.x),float(player.y)).distance_to(center)<=Rules.REACH

static func _reason(v:Dictionary,inv:Dictionary,verb:String,arg:String) -> String:
	if allowed(v,inv,verb,arg):return ""
	if verb=="claim" and _flag(v,"claimed"):return Rules.ALREADY_CLAIMED
	if verb=="claim":return Rules.NOT_QUALIFIED
	if not _live(v):return Rules.NOT_OPEN
	match verb:
		"thresh":return Rules.ALREADY_THRESHED
		"cook":
			if not _flag(v,"threshed"):return Rules.NEED_THRESH
			if str(v.get("dish",""))!="":return Rules.ALREADY_COOKED
			return "背包裡沒有這份配料。"
		"watch":
			if _flag(v,"attended"):return Rules.ALREADY_WATCHED
			return Rules.NO_SHOW
	return ""

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","")==LAYOUT

static func _mode(app) -> String:
	return str(app.modal.get_meta(VIEW_META,"feast")) if is_open(app) else "feast"

static func _node(app,id:String) -> Control:
	return app.modal.find_child(id,true,false) as Control if is_open(app) else null

static func _name(node:Control,text:String) -> void:
	node.tooltip_text=text
	if "accessibility_name" in node:node.set("accessibility_name",text)

static func _wrapped(app,parent:Node,id:String,size:int,color:Color=INK,min_h:=0.0) -> Label:
	var l:Label=app.label("",size)
	l.name=id
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color",color)
	l.custom_minimum_size.y=min_h
	parent.add_child(l)
	return l

static func _paper(parent:Node,id:String,separation:=4) -> VBoxContainer:
	var card:=PanelContainer.new()
	card.name=id
	card.add_theme_stylebox_override("panel",Pixel.paper_style())
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",separation)
	card.add_child(col)
	return col

static func _icon_rect(size:int,id:String="Icon") -> TextureRect:
	var r:=TextureRect.new()
	r.name=id
	r.custom_minimum_size=Vector2(size,size)
	r.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return r

static func _button(app,parent:Node,id:String,caption:String,callback:Callable,height:=40.0) -> Button:
	var b:Button=app.button(caption,callback)
	b.name=id
	b.focus_mode=Control.FOCUS_ALL
	b.custom_minimum_size=Vector2(0,height)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size",15)
	b.expand_icon=true
	b.add_theme_constant_override("icon_max_width",28)
	parent.add_child(b)
	return b

static func open(app,site:String) -> void:
	var journal:=site=="journal"
	if not journal and not Valley.SITES.has(site):return
	var body:VBoxContainer=app._open_modal(TITLE,false,true)
	app.modal.name="ChishangFeastPanel"
	app.modal.set_meta("life_modal_layout",LAYOUT)
	app.modal.set_meta(VIEW_META,"journal" if journal else "feast")
	app.modal.set_meta(SITE_META,site)
	app.modal.set_meta(SIG,"")
	body.add_theme_constant_override("separation",8)
	if journal:_build_journal(app,body)
	else:_build_feast(app,body,site)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus_start.call_deferred(app)

static func _build_feast(app,body:VBoxContainer,site:String) -> void:
	var head:=_paper(body,"ChishangHead")
	_wrapped(app,head,"ChishangStatus",16,INK,24)
	_wrapped(app,head,"ChishangGuide",15,GOOD,40)
	_wrapped(app,head,"ChishangFlavor",14,MUTED,40)
	_wrapped(app,head,"ChishangStock",14,MUTED,22)
	# 打穀棚
	var thresh:=_station(app,body,"ChishangThreshRow","打穀棚")
	thresh.get_parent().visible=site=="thresh"
	_wrapped(app,thresh,"ChishangThreshNote",14,MUTED,40)
	_button(app,thresh,"ChishangThresh","打穀",_press.bind(app,"thresh","")).icon=_icon("thresh")
	# 田邊灶
	var cook:=_station(app,body,"ChishangCookRow","田邊灶")
	cook.get_parent().visible=site=="kitchen"
	_wrapped(app,cook,"ChishangCookNote",14,MUTED,40)
	var picks:=HBoxContainer.new()
	picks.name="ChishangCookPicks"
	picks.add_theme_constant_override("separation",8)
	cook.add_child(picks)
	for arg:String in COOK_ORDER:
		var b:=_button(app,picks,"ChishangCook_%s"%arg,"",_press.bind(app,"cook",arg),58)
		b.icon=_icon(arg)
		b.add_theme_font_size_override("font_size",14)
	# 共餐長桌
	var table:=_station(app,body,"ChishangTableRow","共餐長桌")
	table.get_parent().visible=site=="table"
	_wrapped(app,table,"ChishangTableNote",14,MUTED,40)
	var acts:=HBoxContainer.new()
	acts.name="ChishangTableActions"
	acts.add_theme_constant_override("separation",8)
	table.add_child(acts)
	_button(app,acts,"ChishangWatch","看開蓋秀",_press.bind(app,"watch","")).icon=_icon("watch")
	var replay:=_button(app,acts,"ChishangReplay","重看開蓋秀",_replay.bind(app))
	replay.icon=_icon("watch")
	_button(app,acts,"ChishangClaim","領稻米籃",_press.bind(app,"claim","")).icon=_icon("claim")
	# 底部
	var foot:=HBoxContainer.new()
	foot.name="ChishangFooter"
	foot.add_theme_constant_override("separation",8)
	body.add_child(foot)
	_button(app,foot,"ChishangFeastJournalLink","共餐手帳",func():open(app,"journal"),36)
	_button(app,foot,"ChishangClose","離開",func():app._close_modal(),36)
	app.modal.set_meta("chishang_focus_site",site)

static func _station(app,body:VBoxContainer,id:String,title:String) -> VBoxContainer:
	var col:=_paper(body,id,4)
	var t:Label=app.heading_label(title,18)
	t.name=id+"Title"
	col.add_child(t)
	return col

static func _build_journal(app,body:VBoxContainer) -> void:
	var box:=VBoxContainer.new()
	box.name="ChishangFeastJournal"
	box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation",8)
	body.add_child(box)
	_wrapped(app,box,"ChishangJournalSummary",15,INK,24)
	var list:=VBoxContainer.new()
	list.name="ChishangJournalList"
	list.add_theme_constant_override("separation",6)
	box.add_child(list)
	var row:=HBoxContainer.new()
	row.name="ChishangJournalButtons"
	row.add_theme_constant_override("separation",8)
	body.add_child(row)
	_button(app,row,"ChishangFeastJournalBack","回居民手帳",func():app._journal(),36)
	_button(app,row,"ChishangClose","關閉",func():app._close_modal(),36)

## main._layout_preview：固定尺寸，不跟內容高度走；放不下時內文區自己捲動。
static func layout(app,bounds:Vector2) -> void:
	var modal:Control=app.modal
	var want:Vector2=SIZES.get(_mode(app),SIZES["feast"])
	var extent:=Vector2(minf(want.x,bounds.x-24.0),minf(want.y,bounds.y-16.0))
	modal.size=extent
	modal.position=((bounds-extent)*0.5).floor()

# ------------------------------------------------------------------ actions --

static func _clear_pending(app) -> void:
	for key in [PENDING,PENDING_AT,PAYLOAD]:
		if app.modal.has_meta(key):app.modal.remove_meta(key)

static func _pending(app) -> bool:
	if not app.modal.has_meta(PENDING):return false
	if Time.get_ticks_msec()-int(app.modal.get_meta(PENDING_AT,0))>PENDING_TIMEOUT_MS:
		_clear_pending(app)
		return false
	return true

## 按鈕訊號先到這裡，真正的送出延後到下一個 idle，避免在按鈕處理中重排或重入。
static func _press(app,verb:String,arg:String) -> void:
	if not is_open(app) or _pending(app):return
	_send.call_deferred(app,verb,arg)

static func _send(app,verb:String,arg:String) -> void:
	if not is_open(app) or _mode(app)!="feast" or _pending(app):return
	var v:=view_of(app)
	if not at_station(app,verb) or not allowed(v,inventory(app),verb,arg):
		refresh(app)
		return
	var extra:=request(verb,arg)
	app.modal.set_meta(PENDING,app.session.counter+1)
	app.modal.set_meta(PENDING_AT,Time.get_ticks_msec())
	app.modal.set_meta(PAYLOAD,extra)
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text=""
	refresh(app)
	var cell:Vector2i=Valley.SITES[site_for(verb)]
	# 本機 session 可能在這一行裡就回呼 handle_result；之後不要再碰面板。
	app.session.perform(Rules.ACTION,cell,extra)

static func handle_result(app,sequence:int,action:String,result:Dictionary) -> void:
	if action!=Rules.ACTION or not is_open(app) or int(app.modal.get_meta(PENDING,0))!=sequence:return
	var payload:String=str(app.modal.get_meta(PAYLOAD,""))
	_clear_pending(app)
	var ok:bool=bool(result.get("ok",false))
	var message:=str(result.get("message",""))
	if not ok and message.is_empty():message=DEFAULT_FAIL
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text=message
	if ok and app.sound:app.sound.play_cue(CUES.get(payload.get_slice(":",0),"action"))
	if ok and payload=="watch" and _show_available(app):
		_open_show.call_deferred(app)
		return
	refresh(app)
	_focus_start.call_deferred(app)

static func refresh_open(app) -> void:
	if is_open(app):refresh(app)

# -------------------------------------------------------------------- show --

static func _show_script(app) -> Variant:
	var script:Variant=app.get_script()
	if script==null:return null
	var map:Dictionary=script.get_script_constant_map()
	return map.get("ChishangShow",null)

static func _show_available(app) -> bool:
	var s:Variant=_show_script(app)
	return s is Script

static func _open_show(app) -> void:
	var s:Variant=_show_script(app)
	if s is Script:s.open(app,view_of(app))

## 重播只用已收到的 view，不送任何交易。
static func _replay(app) -> void:
	if not is_open(app) or _pending(app) or not _flag(view_of(app),"attended"):return
	if _show_available(app):_open_show.call_deferred(app)

# ------------------------------------------------------------------ updates --

static func _set_text(node:Control,text:String) -> void:
	if node!=null and node.get("text")!=text:node.set("text",text)

static func _set_color(node:Control,color:Color) -> void:
	if node!=null:node.add_theme_color_override("font_color",color)

static func _set_enabled(node:Control,enabled:bool) -> void:
	if node is Button and (node as Button).disabled==enabled:(node as Button).disabled=not enabled

static func _set_visible(node:Control,shown:bool) -> void:
	if node!=null and node.visible!=shown:node.visible=shown

static func refresh(app) -> void:
	if not is_open(app):return
	if _mode(app)=="journal":
		_refresh_journal(app)
		return
	var v:=view_of(app)
	var inv:=inventory(app)
	var busy:=_pending(app)
	var line:=guidance(v)
	var host_name:=str(v.get("host_name","池上農友"))
	var approach:=str(v.get("approach_name",""))
	var status:="主人：%s"%host_name
	if approach!="":status+="・%s"%approach
	if not v.is_empty():status+="・%s"%_phase_name(_phase(v))
	_set_text(_node(app,"ChishangStatus") as Label,status)
	_set_text(_node(app,"ChishangGuide") as Label,str(line[0]))
	_set_color(_node(app,"ChishangGuide"),line[1])
	_set_text(_node(app,"ChishangFlavor") as Label,flavor(v))
	_set_text(_node(app,"ChishangStock") as Label,"背包：地瓜 %d・雞蛋 %d"%[_count(inv,"sweet_potato"),_count(inv,"egg")])
	# 打穀棚
	_set_text(_node(app,"ChishangThreshNote") as Label,"今年的稻穗已打好，可以去煮飯了。" if _flag(v,"threshed") else "把收來的稻穗打成穀粒。")
	var thresh:=_node(app,"ChishangThresh") as Button
	_set_text(thresh,"已打好稻穀" if _flag(v,"threshed") else "打穀")
	_set_enabled(thresh,not busy and at_station(app,"thresh") and allowed(v,inv,"thresh"))
	_name(thresh,_reason(v,inv,"thresh","") if thresh.disabled and not busy else "在打穀棚打穀")
	# 田邊灶
	var dish_name:=str(v.get("dish_name",""))
	_set_text(_node(app,"ChishangCookNote") as Label,"今年煮的是：%s。"%dish_name if dish_name!="" else "三種飯各只選一種，加料只收一份。")
	for arg:String in COOK_ORDER:
		var b:=_node(app,"ChishangCook_%s"%arg) as Button
		var dish:String=Rules.DISHES[Rules.DISH_BY_ARG[arg]]
		_set_text(b,"%s\n%s・%s"%[dish,COOK_TITLES[arg],_dish_note(arg,inv)])
		_set_enabled(b,not busy and at_station(app,"cook") and allowed(v,inv,"cook",arg))
		_name(b,"煮%s"%dish if not b.disabled else (_reason(v,inv,"cook",arg) if not busy else "處理中"))
	# 長桌
	_set_text(_node(app,"ChishangTableNote") as Label,_table_note(v))
	var watch:=_node(app,"ChishangWatch") as Button
	_set_enabled(watch,not busy and at_station(app,"watch") and allowed(v,inv,"watch"))
	_name(watch,_reason(v,inv,"watch","") if watch.disabled and not busy else "看 %s 的開蓋秀"%_hm(int(v.get("show_minute",Rules.SHOW_MINUTE))))
	var replay:=_node(app,"ChishangReplay") as Button
	var attended:=_flag(v,"attended")
	_set_visible(replay,attended)
	_set_enabled(replay,not busy and attended and _show_available(app))
	var claim:=_node(app,"ChishangClaim") as Button
	_set_text(claim,"稻米籃已領" if _flag(v,"claimed") else "領稻米籃")
	_set_enabled(claim,not busy and at_station(app,"claim") and allowed(v,inv,"claim"))
	_name(claim,_reason(v,inv,"claim","") if claim.disabled and not busy else "領一個%s（終身一次）"%Rules.REWARD_NAME)
	# 看完的人不再需要看秀按鈕；watch 與 replay 共用同一格，所以尺寸不變。
	_set_visible(watch,not attended)
	_focus(app)

static func _phase_name(phase:String) -> String:
	match phase:
		"upcoming":return "尚未開席"
		"invite":return "邀請中"
		"waiting":return "等待開席"
		"open":return "共餐中"
		"makeup":return "補辦中"
	return "已收席"

static func _table_note(v:Dictionary) -> String:
	if _flag(v,"claimed"):return "稻米籃已經領了。"
	if _flag(v,"attended"):return "開蓋秀看完了。煮過飯又看完秀，就能領稻米籃。"
	if _flag(v,"show_open"):return "開蓋秀開始了，看完才能領稻米籃。"
	return "%s 開蓋秀；看秀不必參與煮飯，但領稻米籃要親手煮過。"%_hm(int(v.get("show_minute",Rules.SHOW_MINUTE)))

# ------------------------------------------------------------------ journal --

static func _year_label(year:Variant) -> String:
	return "第 %d 年"%(int(year)+1) if year is int or year is float else "某一年"

## 一張卡的一行字；缺的欄位用規則表補，不認得的資料就略過那一欄。
static func card_text(card:Dictionary) -> String:
	var host_name:=str(card.get("host_name",""))
	if host_name=="":
		for h:Dictionary in Rules.HOSTS:
			if h["id"]==card.get("host",""):host_name=h["name"]
	var dish_name:=str(card.get("dish_name",""))
	if dish_name=="":dish_name=str(Rules.DISHES.get(str(card.get("dish","")),""))
	var parts:Array=[_year_label(card.get("year",null))]
	if host_name!="":parts.append("主人 %s"%host_name)
	parts.append("煮了 %s"%dish_name if dish_name!="" else ("打好稻穀" if bool(card.get("threshed",false)) else "沒煮飯"))
	parts.append("看了開蓋秀" if bool(card.get("attended",false)) else "沒看開蓋秀")
	return "・".join(parts)

static func _replay_card(app,card:Dictionary) -> void:
	var playback:=card.duplicate(true)
	playback.host_name=Rules.host_for_year(int(card.year)).name
	playback.done=open.bind(app,"journal")
	playback.return_label="回到手帳"
	app.ChishangShow.open(app,playback)

static func journal_cards(v:Dictionary) -> Array:
	var out:Array=[]
	var hist:Variant=v.get("history",[])
	if hist is Array:
		for c in hist:
			if c is Dictionary and out.size()<MAX_HISTORY:out.append(c)
	return out

static func _refresh_journal(app) -> void:
	var v:=view_of(app)
	var cards:=journal_cards(v)
	var sig:=str([v.get("year"),v.get("threshed"),v.get("dish"),v.get("attended"),v.get("claimed"),cards])
	if str(app.modal.get_meta(SIG,""))==sig:return
	app.modal.set_meta(SIG,sig)
	var summary:=_node(app,"ChishangJournalSummary") as Label
	var current:=not _flag(v,"attended") and (_flag(v,"threshed") or str(v.get("dish",""))!="")
	_set_text(summary,"稻米籃：%s"%("已領" if _flag(v,"claimed") else "還沒領")+"・紀錄 %d 筆"%(cards.size()+(1 if current else 0)))
	var list:=_node(app,"ChishangJournalList")
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var rows:Array=cards.duplicate()
	if current:rows.push_front(v)
	if rows.is_empty():
		var empty:=_wrapped(app,list,"ChishangJournalEmpty",15,MUTED)
		empty.text="還沒有共餐紀錄。秋 13 日到池上，打穀、煮飯、看開蓋秀。"
	for i in rows.size():
		var card:Dictionary=rows[i]
		var col:=_paper(list,"ChishangJournalCard%d"%i,2)
		var row:=HBoxContainer.new()
		row.add_theme_constant_override("separation",10)
		col.add_child(row)
		var icon:=_icon_rect(34)
		icon.texture=Items.icon(Rules.REWARD if not str(card.get("dish","")).is_empty() else "rice")
		row.add_child(icon)
		var l:=_wrapped(app,row,"Line",14)
		l.text=card_text(card)
		if card.get("attended",false):
			_button(app,row,"ChishangJournalReplay%d"%i,"重看",_replay_card.bind(app,card),34)

# -------------------------------------------------------------------- focus --

static func _usable(c:Control) -> bool:
	return c!=null and c.is_visible_in_tree() and c.focus_mode==Control.FOCUS_ALL and not (c is BaseButton and (c as BaseButton).disabled)

static func _next_control(app) -> Control:
	var order:Array=[]
	if _mode(app)=="journal":
		order=["ChishangFeastJournalBack","ChishangClose"]
	else:
		var v:=view_of(app)
		match stage_of(v):
			"thresh":order=["ChishangThresh"]
			"cook":order=["ChishangCook_free","ChishangCook_egg","ChishangCook_sweet_potato"]
			"watch":order=["ChishangWatch","ChishangReplay"]
			"claim":order=["ChishangClaim","ChishangReplay"]
		order.append_array(["ChishangFeastJournalLink","ChishangClose"])
	for id in order:
		var c:=_node(app,str(id))
		if _usable(c):return c
	return null

static func _focus(app) -> void:
	if not is_open(app):return
	var owner:Control=(app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner!=null and app.modal.is_ancestor_of(owner) and _usable(owner):return
	_focus_start(app)

static func _focus_start(app) -> void:
	if not is_open(app):return
	var c:=_next_control(app)
	if c!=null and c.is_visible_in_tree():c.grab_focus()
