extends RefCounted

const World := preload("res://scripts/world.gd")
const Tide := World.NANLIAO_TIDE
const Art := preload("res://scripts/inventory_item_art.gd")
const Shell := preload("res://scripts/life_ui_shell.gd")
const LAYOUT := "nanliao_tide_fair"

static func open(app) -> void:
	var body:VBoxContainer=app._open_modal(Tide.TITLE,false,true)
	app.modal.set_meta("life_modal_layout",LAYOUT)
	body.add_theme_constant_override("separation",10)
	var card:=HBoxContainer.new()
	card.add_theme_constant_override("separation",12)
	body.add_child(card)
	card.add_child(Shell.picture(preload(Tide.LAMP_PATH),64))
	var words:=VBoxContainer.new()
	words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	card.add_child(words)
	_line(app,words,"TideTarget",20)
	_line(app,words,"TideStatus",15)
	var actions:=HFlowContainer.new()
	actions.add_theme_constant_override("h_separation",8)
	body.add_child(actions)
	var join:Button=app.button("向阿潮借竿",_send.bind(app,"join"))
	join.name="TideJoin"
	actions.add_child(join)
	var route:Button=app.button("在地圖標出釣點",_map.bind(app,false))
	route.name="TideRoute"
	actions.add_child(route)
	var watch:Button=app.button("標出觀燈席",_map.bind(app,true))
	watch.name="TideWatch"
	actions.add_child(watch)
	var claim:Button=app.button("領魚燈",_send.bind(app,"claim"))
	claim.name="TideClaim"
	actions.add_child(claim)
	_line(app,body,"TideStandings",15)
	var prints:=VBoxContainer.new()
	prints.name="TidePrints"
	prints.add_theme_constant_override("separation",4)
	body.add_child(prints)
	refresh(app)
	app._layout_preview.call_deferred()
	route.grab_focus.call_deferred()

static func _line(app,parent:Node,id:String,font:int) -> Label:
	var line:Label=app.label("",font)
	line.name=id
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(line)
	return line

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","")==LAYOUT

static func layout(app,bounds:Vector2) -> void:
	var modal:Control=app.modal
	var outer:=modal.find_child("ModalScroll",true,false) as Control
	var content:=modal.find_child("ModalContent",true,false) as Control
	var height:=360.0
	var width:=minf(600.0,bounds.x-24.0)
	if outer!=null and content!=null:
		height=modal.get_combined_minimum_size().y-outer.get_combined_minimum_size().y+content.get_combined_minimum_size().y+4.0
	modal.size=Vector2(width,minf(bounds.y-20.0,height))
	modal.position=((bounds-modal.size)*0.5).floor()

static func refresh(app) -> void:
	if not is_open(app):return
	var state:Dictionary=app.session.snapshot.get(Tide.VIEW_KEY,{})
	if state.is_empty():return
	var signature:=hash(state)
	if app.modal.get_meta("tide_ui_hash",-1)==signature:return
	app.modal.set_meta("tide_ui_hash",signature)
	var joins:bool=state.phase=="open" and not state.joined
	var target:String=World.NAMES[state.target]
	var heading:=app.modal.find_child("TideTarget",true,false) as Label
	heading.text="第 %d 年・%s的%s"%[state.year,state.tide,state.zone]
	var status:=app.modal.find_child("TideStatus",true,false) as Label
	if state.casting and state.joined:
		status.text="用釣竿把線拋向%s外的水面。目標是%s，已留下 %d 尾的魚拓。"%[state.zone,target,state.score]
	elif state.phase=="open":
		status.text="今年想找%s。%s"%[target,Tide.RETURN_LATER]
		if state.joined:status.text+="借竿已登記，可以先去看看釣點。"
		else:status.text+="先向阿潮借竿。"
	else:
		status.text="秋 1 日 09:00 借竿，16:00 開釣，18:30 港邊點燈。空手也可以到棧橋旁坐坐。"
	var join:=app.modal.find_child("TideJoin",true,false) as Button
	var pending:bool=app.modal.has_meta("tide_pending")
	join.visible=joins
	join.disabled=pending
	var claim:=app.modal.find_child("TideClaim",true,false) as Button
	claim.visible=not state.claimed and not state.prints.is_empty()
	claim.disabled=pending
	var standings:=app.modal.find_child("TideStandings",true,false) as Label
	var counts:=PackedStringArray()
	for row:Dictionary in state.get("standings",[]):counts.append("%s %d 尾"%[row.name,row.score])
	standings.visible=not counts.is_empty()
	standings.text="港邊紀錄　"+"　・　".join(counts)
	var prints:=app.modal.find_child("TidePrints",true,false) as VBoxContainer
	for child in prints.get_children():
		prints.remove_child(child)
		child.queue_free()
	if not state.prints.is_empty():
		_line(app,prints,"TidePrintHead",16).text="魚拓簿"
		var first:=maxi(0,state.prints.size()-3)
		for i in range(state.prints.size()-1,first-1,-1):
			var entry:Dictionary=state.prints[i]
			var fish:String=Tide.target(int(entry.year)).fish
			var row:=HBoxContainer.new()
			row.add_theme_constant_override("separation",8)
			prints.add_child(row)
			row.add_child(Shell.picture(Art.icon(fish),28))
			_line(app,row,"TidePrint%d"%entry.year,15).text="第 %d 年・%s　%d 尾"%[entry.year,World.NAMES[fish],entry.score]
	app._layout_preview.call_deferred()

static func _send(app,verb:String) -> void:
	if not is_open(app) or app.modal.has_meta("tide_pending"):return
	var sequence:int=app.session.counter+1
	app.modal.set_meta("tide_pending",sequence)
	app.modal.remove_meta("tide_ui_hash")
	refresh(app)
	if app.session.perform(Tide.ACTION,Tide.BOARD,verb)==0:
		handle_result(app,sequence,Tide.ACTION,{"message":"連線中斷，請再試一次。"})
		return
	app.get_tree().create_timer(8.0).timeout.connect(func():
		if is_instance_valid(app):handle_result(app,sequence,Tide.ACTION,{"message":"尚未收到回覆，請再試一次。"}))

static func handle_result(app,sequence:int,action:String,result:Dictionary) -> void:
	if action!=Tide.ACTION or not is_open(app) or int(app.modal.get_meta("tide_pending",0))!=sequence:return
	app.modal.remove_meta("tide_pending")
	app.modal.remove_meta("tide_ui_hash")
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text=str(result.get("message","請再試一次。"))
	refresh(app)

static func _map(app,watch:bool) -> void:
	var state:Dictionary=app.session.snapshot.get(Tide.VIEW_KEY,{})
	if state.is_empty():return
	var spot:Vector2i=Tide.WATCH if watch else Tide.target(int(state.year)).pin
	app._map_menu(open.bind(app),"返回借竿桌")
	if is_instance_valid(app.map_view):app.map_view.highlight_festival(spot)
