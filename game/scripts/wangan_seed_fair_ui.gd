extends RefCounted

const World := preload("res://scripts/world.gd")
const Fair := World.WANGAN_SEED_FAIR
const Art := preload("res://scripts/inventory_item_art.gd")
const Portraits := preload("res://scripts/life_ui_theme.gd")
const CharacterArt := preload("res://scripts/character_sprite_art.gd")
const LanyangArt := preload("res://scripts/lanyang_life_art.gd")
const TeaArt := preload("res://scripts/tea_resident_art.gd")
const Shell := preload("res://scripts/life_ui_shell.gd")
const CANOPY := preload("res://assets/life-art/festival-scenes/wangan-seed-fair-stall.png")
const ClosingStage := preload("res://scripts/wangan_seed_fair_closing_stage.gd")
const CLOSING_TITLE := "交換桌收市"
const CLOSING_BEATS := [
	["小栗把各桌的籃子一隻隻傳回來，手與手之間只剩輕輕的道謝。","籃子和種子包在交換桌上放好，小栗一籃一籃點過。","暮色落下來，小栗掛起小燈：「謝謝你們，明年雨後再見。」"],
	["小栗請大家把籃子往中間遞，誰經過就順手接一段。","苗牌與籃子排整齊，小栗用鉛筆在紙上畫下最後一筆。","燈亮了，小栗揮揮手：「路上小心，天黑前回家吧。」"],
]
const LAYOUT := "wangan_seed_fair"
const NAMES := {"aru":"阿榆","milu":"米露","xinghe":"星禾","mianmian":"棉棉","diandian":"點點","chacha":"茶茶"}

static func open(app,role:="desk") -> void:
	var content:VBoxContainer=app._open_modal(Fair.TITLE,false,true)
	var body:=VBoxContainer.new()
	body.name="SeedFairBody"
	content.add_child(body)
	app.modal.set_meta("life_modal_layout",LAYOUT)
	app.modal.set_meta("seed_fair_role",role)
	body.add_theme_constant_override("separation",8)
	refresh(app)

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","")==LAYOUT

static func layout(app,bounds:Vector2) -> void:
	var modal:Control=app.modal
	var outer:=modal.find_child("ModalScroll",true,false) as Control
	var body:=modal.find_child("SeedFairBody",true,false) as Control
	var height:=460.0
	if outer!=null and body!=null:
		height=modal.get_combined_minimum_size().y-outer.get_combined_minimum_size().y+body.get_combined_minimum_size().y+24.0
	modal.size=Vector2(minf(638.0,bounds.x-24.0),minf(bounds.y-20.0,height))
	modal.position=((bounds-modal.size)*0.5).floor()

static func _label(app,parent:Node,copy:String,font:int) -> Label:
	var line:Label=app.label(copy,font)
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(line)
	return line

static func _flow(parent:Node) -> HFlowContainer:
	var flow:=HFlowContainer.new()
	flow.add_theme_constant_override("h_separation",5)
	flow.add_theme_constant_override("v_separation",5)
	parent.add_child(flow)
	return flow

static func _button(app,parent:Node,id:String,title:String,callback:Callable,item:="") -> Button:
	var button:Button=app.button(title,callback)
	button.name=id
	button.focus_mode=Control.FOCUS_ALL
	if not item.is_empty():
		button.icon=Art.icon(item)
		button.add_theme_constant_override("icon_max_width",25)
	parent.add_child(button)
	return button

static func refresh(app) -> void:
	if not is_open(app):return
	var view:Dictionary=app.session.snapshot.get(Fair.VIEW_KEY,{})
	var role:=str(app.modal.get_meta("seed_fair_role"))
	var person:Dictionary=app.session.snapshot.get("players",{}).get(app.session.own_id,{})
	var pos:=Vector2(float(person.get("x",INF)),float(person.get("y",INF)))
	var target:Vector2i=view.get("sites",{}).get(role,Vector2i(-1,-1))
	var near:=target.x>=0 and pos.distance_to(Vector2(target)+Vector2(0.5,0.5))<=Fair.REACH
	if bool(app.modal.get_meta("seed_fair_closing",false)):return
	var finale:=Fair.finale(float(app.session.snapshot.get("time",0.0)))
	var signature:=hash([view,near,app.modal.has_meta("seed_fair_pending"),finale])
	if app.modal.get_meta("seed_fair_hash",-1)==signature:return
	app.modal.set_meta("seed_fair_hash",signature)
	var body:=app.modal.find_child("SeedFairBody",true,false) as VBoxContainer
	if body==null:return
	var focused:Control=app.get_viewport().gui_get_focus_owner()
	if focused!=null and body.is_ancestor_of(focused):
		app.modal.set_meta("seed_fair_focus",str(focused.name))
	var previous:=str(app.modal.get_meta("seed_fair_focus",""))
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var year:=int(view.get("year",1))
	var programme:=Fair.program(year)
	var head:=HBoxContainer.new()
	head.add_theme_constant_override("separation",12)
	body.add_child(head)
	var picture:Texture2D=CANOPY if role=="desk" else _portrait(str(programme.hosts[role]))
	head.add_child(Shell.picture(picture if picture!=null else CANOPY,76))
	var content:=VBoxContainer.new()
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	head.add_child(content)
	_label(app,content,"第 %d 年・%s"%[year,programme.title],19)
	if view.get("phase")!="open":
		_label(app,content,"春 11 日 09:00–18:00，雨停後在渡口開市。",15)
	elif not near:
		_label(app,content,"走到棚下就能換種子或領苗牌。",15)
		_button(app,body,"SeedFairGoDesk","標記換苗棚",_map.bind(app,target,role))
	else:
		var record:Dictionary=view.record
		var pending:bool=app.modal.has_meta("seed_fair_pending")
		if role=="desk":
			_label(app,content,"小栗把交換籃搬到棚下。帶一份自己收成過的作物，或幫忙把苗牌送回三張桌。",15)
			_exchange(app,body,view,programme,pending)
		else:
			_label(app,content,"%s・%s"%[NAMES[programme.hosts[role]],Fair.ROLES_TITLE[role]],16)
			_label(app,content,str(programme.talk[role]),15)
			var clue:=HBoxContainer.new()
			clue.add_theme_constant_override("separation",6)
			body.add_child(clue)
			clue.add_child(Shell.picture(Art.icon(Fair.SIGNS[role].item),31))
			_label(app,clue,"看看桌上的苗，挑一張圖案相符的苗牌。",15)
			_sign_options(app,body,record,role,pending)
		_navigation(app,body,view,role)
	if view.get("phase")=="open" and finale:
		_button(app,body,"SeedFairWatchClosing","看交換桌收市",_show_closing.bind(app))
	if not previous.is_empty():
		var next:=body.find_child(previous,true,false) as Button
		if next==null and not app.modal.has_meta("seed_fair_pending"):
			for control:Button in body.find_children("*","Button",true,false):
				if not control.disabled:
					next=control
					break
		if next!=null and not next.disabled:next.grab_focus.call_deferred()
	app._layout_preview.call_deferred()

static func closing_caption(year:int,beat:int) -> String:
	return CLOSING_BEATS[0 if year%2!=0 else 1][clampi(beat,0,2)]

static func _show_closing(app) -> void:
	if not is_open(app):return
	var body:=app.modal.find_child("SeedFairBody",true,false) as VBoxContainer
	if body==null:return
	app.modal.set_meta("seed_fair_closing",true)
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var view:Dictionary=app.session.snapshot.get(Fair.VIEW_KEY,{})
	var year:=int(view.get("year",1))
	_label(app,body,"第 %d 年・%s"%[year,CLOSING_TITLE],19).name="SeedFairClosingTitle"
	var stage:=ClosingStage.new()
	stage.name="SeedFairClosingStage"
	stage.year=year
	stage.reduced_motion=bool(app.sound.reduced_motion)
	body.add_child(stage)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	body.add_child(row)
	row.add_child(Shell.picture(Portraits.icon("xiaoli"),44))
	var caption:=_label(app,row,closing_caption(year,0),15)
	caption.name="SeedFairClosingCaption"
	caption.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var actions:=_flow(body)
	var play:=_button(app,actions,"SeedFairClosingPlay","看靜態結尾" if stage.reduced_motion else "播放收市",stage.start)
	var skip:=_button(app,actions,"SeedFairClosingSkip","略過",stage.skip)
	skip.hide()
	_button(app,actions,"SeedFairClosingBack","返回換苗市",_leave_closing.bind(app))
	stage.beat_changed.connect(func(beat:int):
		caption.text=closing_caption(year,beat)
		var held:Control=app.get_viewport().gui_get_focus_owner()
		play.disabled=stage.is_playing()
		skip.visible=stage.is_playing()
		if stage.is_playing() and (app.controller_navigation or held==play):skip.grab_focus()
		elif not stage.is_playing() and held==skip:play.grab_focus()
		app._layout_preview.call_deferred()
	)
	stage.finished.connect(func():
		var held:Control=app.get_viewport().gui_get_focus_owner()
		play.disabled=false
		play.text="重看靜態結尾" if stage.reduced_motion else "重播收市"
		skip.hide()
		if app.controller_navigation or held==skip:play.grab_focus()
		app._layout_preview.call_deferred()
	)
	if app.controller_navigation:play.grab_focus.call_deferred()
	app._layout_preview.call_deferred()

static func _leave_closing(app) -> void:
	if not is_open(app):return
	app.modal.remove_meta("seed_fair_closing")
	app.modal.set_meta("seed_fair_hash",-1)
	app.get_viewport().gui_release_focus()
	app.modal.set_meta("seed_fair_focus","SeedFairWatchClosing")
	refresh(app)

static func _portrait(id:String) -> Texture2D:
	match id:
		"xinghe":return LanyangArt.portrait()
		"chacha":return TeaArt.portrait("host")
	if CharacterArt.RESIDENT_ATLASES.has(id):
		var crop:=AtlasTexture.new()
		crop.atlas=CharacterArt.RESIDENT_ATLASES[id]
		crop.region=Rect2(6,2,36,32)
		crop.filter_clip=true
		return crop
	return Portraits.icon(id)

static func _exchange(app,body:VBoxContainer,view:Dictionary,programme:Dictionary,pending:bool) -> void:
	var record:Dictionary=view.record
	var wanted:=PackedStringArray()
	for crop:String in programme.wanted:wanted.append(World.NAMES[crop])
	_label(app,body,"今年交換 %s ×%d"%[World.NAMES[programme.seed],Fair.SEED_COUNT],16)
	if record.exchanged:
		_label(app,body,"✓ 今年已換過種子。",15)
	else:
		var crops:=_flow(body)
		for crop:String in programme.wanted:
			var button:=_button(app,crops,"SeedFairTrade_"+crop,"交%s ×1"%World.NAMES[crop],_send.bind(app,"desk","trade:"+crop),crop)
			button.disabled=pending or crop not in view.held
		if view.held.is_empty():
			_label(app,body,"可帶%s。先收成至少一次，並留一份在背包。"% "、".join(wanted),14)
	var status:="幫忙送回三張苗牌，可收%s。"%World.NAMES[programme.helper_seed]
	var done:=int(record.returned)
	if done==Fair.ALL:status="✓ 三張苗牌都送回去了。"
	elif record.taken:
		var remaining:=PackedStringArray()
		for sign:String in Fair.SIGNS:
			if (done&Fair.bit(sign))==0:remaining.append(Fair.SIGNS[sign].title)
		status="待送回　"+"、".join(remaining)
	_label(app,body,status,15)
	if not record.taken:
		_button(app,body,"SeedFairTake","幫小栗拿苗牌",_send.bind(app,"desk","take")).disabled=pending

static func _sign_options(app,body:VBoxContainer,record:Dictionary,role:String,pending:bool) -> void:
	if (int(record.returned)&Fair.bit(role))!=0:
		_label(app,body,"✓ 這張苗牌已掛好了。",15)
	elif not record.taken:
		_label(app,body,"可以先去棚下找小栗拿苗牌。",15)
	else:
		var choices:=_flow(body)
		for sign:String in Fair.SIGNS:
			if (int(record.returned)&Fair.bit(sign))!=0:continue
			var extra:="return:%s:%s"%[role,sign]
			_button(app,choices,"SeedFairSign_"+sign,Fair.SIGNS[sign].title,_send.bind(app,role,extra),Fair.SIGNS[sign].item).disabled=pending

static func _navigation(app,body:VBoxContainer,view:Dictionary,role:String) -> void:
	var links:=_flow(body)
	for other:String in Fair.ROLES:
		if other==role:continue
		var site:Vector2i=view.sites[other]
		if site==view.sites[role]:
			_button(app,links,"SeedFairVisit_"+other,Fair.ROLES_TITLE[other],open.bind(app,other))
		else:
			_button(app,links,"SeedFairVisit_"+other,"標記"+Fair.ROLES_TITLE[other],_map.bind(app,site,role))

static func _send(app,role:String,extra:String) -> void:
	if not is_open(app) or app.modal.has_meta("seed_fair_pending"):return
	var view:Dictionary=app.session.snapshot.get(Fair.VIEW_KEY,{})
	var sites:Dictionary=view.get("sites",{})
	if not sites.has(role):return
	var sequence:int=app.session.counter+1
	app.modal.set_meta("seed_fair_pending",sequence)
	refresh(app)
	if app.session.perform(Fair.ACTION,sites[role],extra)==0:
		result(app,sequence,Fair.ACTION,{"message":"連線中斷，請再試一次。"})
		return
	app.get_tree().create_timer(8.0).timeout.connect(func():
		if is_instance_valid(app):result(app,sequence,Fair.ACTION,{"message":"尚未收到回覆，請再試一次。"}))

static func result(app,sequence:int,action:String,response:Dictionary) -> void:
	if action!=Fair.ACTION or not is_open(app) or int(app.modal.get_meta("seed_fair_pending",0))!=sequence:return
	app.modal.remove_meta("seed_fair_pending")
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text=str(response.get("message","請再試一次。"))
	refresh(app)

static func _map(app,site:Vector2i,role:String) -> void:
	app._map_menu(open.bind(app,role),"返回換苗市")
	if is_instance_valid(app.map_view):app.map_view.highlight_festival(site)
