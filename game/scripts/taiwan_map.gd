extends Control
const Outline=preload("res://scripts/taiwan_outline.gd")
const Shell=preload("res://scripts/life_ui_shell.gd")
const TransitArt=preload("res://scripts/transit_art.gd")
var font:SystemFont
const TIANWEI_LONLAT:=Vector2(120.52,23.89) # 座標待查核
# 臺南市北門區沿海約 120.13E, 23.27N：在田尾西南方、臺灣海峽一側；投影與其他地點相同。
const BEIMEN_LONLAT:=Vector2(120.13,23.27)
const JIAOXI_LONLAT:=Vector2(121.775,24.827)
const JINGUASHI_LONLAT:=Vector2(121.86,25.11)
const MAOKONG_LONLAT:=Vector2(121.59,24.97)
const YINGGE_LONLAT:=Vector2(121.35,24.95)
# 望安用文化資產資料的島上參考點（中社村花宅）；風鈴渡口是原創地名。
const WANGAN_LONLAT:=Vector2(119.4966,23.3733)
# 北澎湖吉貝嶼一帶約 119.60E, 23.74N（與 jibei_shore.gd 的 LONLAT 同一份資料）；海岸地景為遊戲縮編。
const JIBEI_LONLAT:=preload("res://scripts/jibei_shore.gd").LONLAT
# 嘉義東石漁港：約 120.14E, 23.45N 的簡化標點（同一份資料在 dongshi_harbor.gd）。不是精確座標，漁港地景也是遊戲縮編。
const DONGSHI_LONLAT:=preload("res://scripts/dongshi_harbor.gd").LONLAT
const XINSHE_LONLAT:=preload("res://scripts/xinshe_market.gd").LONLAT
const PINGXI_LONLAT:=preload("res://scripts/pingxi_street.gd").LONLAT
const MADOU_LONLAT:=preload("res://scripts/madou_orchard.gd").LONLAT
const QIGU_LONLAT:=preload("res://scripts/qigu_wetland.gd").LONLAT
const XINGANG_LONLAT:=preload("res://scripts/xingang_pottery.gd").LONLAT
const PINGLIN_LONLAT:=preload("res://scripts/pinglin_tea_street.gd").LONLAT
const MEINONG_LONLAT:=preload("res://scripts/meinong_farm.gd").LONLAT
const NANLIAO_LONLAT:=preload("res://scripts/nanliao_harbor.gd").LONLAT
const XINPU_LONLAT:=preload("res://scripts/transit.gd").XINPU_LONLAT
const YUANLI_LONLAT:=preload("res://scripts/transit.gd").YUANLI_LONLAT
const SANYI_LONLAT:=preload("res://scripts/transit.gd").SANYI_LONLAT   # 苗栗三義一帶的簡化標點（山線公車，遊戲縮編）
# 三義標籤（10 級字）：落在苑裡標籤東側、鶯歌標籤（下緣約 y102.2）下方、新社標籤（上緣約 y115.8）上方、
# 宜蘭標籤（x212 起）西側的空隙；短引線向東接到標籤。
const SANYI_TAG_AT:=Vector2(153,112.5)
const SANYI_TAG_SIZE:=10
const FUCHENG_LONLAT:=preload("res://scripts/transit.gd").FUCHENG_LONLAT   # 臺南府城五條港一帶的近似標點（府城公車，遊戲縮編）
# 府城標籤放在美濃與東港標籤之間，保留五條港實際方位的標點。
const FUCHENG_LEADER_Y:=276.0
const FUCHENG_TAG_AT:=Vector2(84,280)
const DONGGANG_LONLAT:=preload("res://scripts/transit.gd").DONGGANG_LONLAT
const HAIKOU_LONLAT:=preload("res://scripts/transit.gd").HAIKOU_LONLAT
const CHISHANG_LONLAT:=preload("res://scripts/transit.gd").CHISHANG_LONLAT   # 臺東池上一帶的簡化標點（縱谷接駁，遊戲縮編）
const MAGONG_LONLAT:=preload("res://scripts/transit.gd").MAGONG_LONLAT   # 澎湖本島馬公一帶的簡化標點，在望安北方
const LUKANG_LONLAT:=preload("res://scripts/transit.gd").LUKANG_LONLAT   # 彰化鹿港沿海的簡化標點，在田尾西北方
const DONGSHI_NOTE:="東石位置為簡化標示（遊戲地圖）"
# 蘭陽試作田是宜蘭的原創地點；此點只標示宜蘭蘭陽平原一帶，座標待查核。
const LANYANG_LONLAT:=Vector2(121.78,24.62)
const OFFSET:=Vector2(56,8)
const NORTH_PANEL:=Rect2(5,27,120,166)
func _ready()->void:
	custom_minimum_size=Vector2(312,380)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	ensure_font()

func ensure_font()->void:
	if font!=null:return
	font=SystemFont.new()
	font.font_names=PackedStringArray(["Microsoft JhengHei","Noto Sans CJK TC","Arial"])

func _draw()->void:
	if font==null:return
	var offset:=OFFSET
	var outline:=PackedVector2Array()
	for point in Outline.POINTS:outline.append(point+offset)
	draw_colored_polygon(outline,Color("a8bc86"))
	draw_polyline(outline,Color("5b7858"),2.0)
	var region:=str(get_meta("current_region",""))
	# 宜蘭端：蘭陽試作田（原創）在宜蘭；房子圖示改畫在澎湖・望安。
	var lanyang:=project(LANYANG_LONLAT)
	var lanyang_color:=Color("ad644b") if region=="lanyang" else Color("3c573e")
	draw_circle(lanyang,3.5,lanyang_color)
	draw_line(lanyang,lanyang+Vector2(0,12),lanyang_color,1)
	var springs:=project(JIAOXI_LONLAT)
	var here:=region=="jiaoxi"
	var spring_color:=Color("ad644b") if here else Color("3c573e")
	draw_circle(springs,4,spring_color)
	draw_line(springs,springs+Vector2(9,-8),spring_color)
	var mine:=project(JINGUASHI_LONLAT)
	draw_texture_rect(Shell.icon("pick"),Rect2(mine-Vector2(12,12),Vector2(24,24)),false)
	for location:Vector2 in [MAOKONG_LONLAT,YINGGE_LONLAT]:
		var spot:=project(location)
		draw_circle(spot,3,Color("54774d"))
		var offset_y:=18 if location==MAOKONG_LONLAT else 38
		draw_line(spot,spot+Vector2(-5,offset_y-4),Color("a78764"),1)
	draw_northern_route()
	if show_dadaocheng():
		draw_circle(dadaocheng_dot(),4,Color("ad644b") if region=="dadaocheng" else Color("54774d"))
		draw_line(dadaocheng_dot(),Vector2(153,59),Color("a78764"),1)
	for place in [["中部花木",120.5,24.0],["花東縱谷",121.35,23.5]]:
		draw_circle(project(Vector2(float(place[1]),float(place[2]))),3,Color("897f68"))
	if show_flowers():
		# 田尾鄉（彰化縣）約 120.52E, 23.89N，座標待查核；投影與其他地點相同。
		var tianwei:=project(TIANWEI_LONLAT)
		draw_line(tianwei,Vector2(126,tianwei.y),Color("a78764"),1)
		draw_circle(tianwei,3.5,Color("54774d"))
	draw_salt_marker()
	draw_jibei_marker()
	draw_magong_marker()
	draw_lukang_marker()
	draw_dongshi_marker()
	var harbor := nanliao_marker()
	if not harbor.is_empty():
		draw_polyline(PackedVector2Array([harbor.position,Vector2(128,76),Vector2(128,130),Vector2(133,130)]),Color("a78764"),1.0)
		draw_circle(harbor.position,4.5,Color("fff3d0"))
		draw_circle(harbor.position,3.0,Color("ad644b") if harbor.current else Color("54774d"))
	var yard := xinpu_marker()
	if not yard.is_empty():
		draw_line(yard.position,Vector2(yard.position.x+5.0,yard.position.y),Color("a78764"),1)
		draw_circle(yard.position,4.5,Color("fff3d0"))
		draw_circle(yard.position,3.0,Color("ad644b") if yard.current else Color("54774d"))
	var rush := yuanli_marker()
	if not rush.is_empty():
		draw_line(rush.position,Vector2(rush.position.x+5.0,rush.position.y),Color("a78764"),1)
		draw_circle(rush.position,4.5,Color("fff3d0"))
		draw_circle(rush.position,3.0,Color("ad644b") if rush.current else Color("54774d"))
	var carving := sanyi_marker()
	if not carving.is_empty():
		draw_line(carving.position,Vector2(SANYI_TAG_AT.x-2.0,carving.position.y),Color("a78764"),1)
		draw_circle(carving.position,4.5,Color("fff3d0"))
		draw_circle(carving.position,3.0,Color("ad644b") if carving.current else Color("54774d"))
	var pingxi := pingxi_marker()
	if not pingxi.is_empty():
		draw_line(pingxi.position,Vector2(244,16),Color("a78764"),1)
		draw_circle(pingxi.position,4.5,Color("fff3d0"))
		draw_circle(pingxi.position,3.0,Color("ad644b") if pingxi.current else Color("54774d"))
	var xinshe:=xinshe_marker()
	if not xinshe.is_empty():
		draw_line(xinshe.position,Vector2(161,xinshe.position.y),Color("a78764"),1)
		draw_circle(xinshe.position,4.5,Color("fff3d0"))
		draw_circle(xinshe.position,3.0,Color("ad644b") if xinshe.current else Color("54774d"))
	var pottery:=xingang_marker()
	if not pottery.is_empty():
		var at:Vector2=pottery.position
		draw_polyline(PackedVector2Array([at,Vector2(at.x,pottery.leader_y),Vector2(126,pottery.leader_y)]),Color("a78764"),1)
		draw_circle(at,4.5,Color("fff3d0"))
		draw_circle(at,3.0,Color("ad644b") if pottery.current else Color("54774d"))
	var tea_street:=pinglin_marker()
	if not tea_street.is_empty():
		# 引線斜向東北，穿過十分與礁溪標籤之間的空隙，標籤落在東側海面。
		draw_line(tea_street.position,Vector2(242,38),Color("a78764"),1)
		draw_circle(tea_street.position,4.5,Color("fff3d0"))
		draw_circle(tea_street.position,3.0,Color("ad644b") if tea_street.current else Color("54774d"))
	var orchard := madou_marker()
	if not orchard.is_empty():
		draw_polyline(PackedVector2Array([orchard.position,Vector2(119,orchard.position.y),Vector2(126,orchard.position.y+9)]),Color("a78764"),1)
		draw_circle(orchard.position,4.5,Color("fff3d0"))
		draw_circle(orchard.position,3.0,Color("ad644b") if orchard.current else Color("54774d"))
	var alley := fucheng_marker()
	if not alley.is_empty():
		var spot:Vector2=alley.position
		draw_polyline(PackedVector2Array([spot,Vector2(spot.x,FUCHENG_LEADER_Y),Vector2(FUCHENG_TAG_AT.x-2.0,FUCHENG_LEADER_Y)]),Color("a78764"),1.0)
		draw_circle(spot,4.5,Color("fff3d0"))
		draw_circle(spot,3.0,Color("ad644b") if alley.current else Color("54774d"))
	var farm := meinong_marker()
	if not farm.is_empty():
		draw_line(farm.position,Vector2(130,farm.position.y),Color("a78764"),1)
		draw_circle(farm.position,4.5,Color("fff3d0"))
		draw_circle(farm.position,3.0,Color("ad644b") if farm.current else Color("54774d"))
	var dock:=donggang_marker()
	if not dock.is_empty():
		draw_line(dock.position,Vector2(dock.position.x+6.0,dock.position.y),Color("a78764"),1)
		draw_circle(dock.position,4.5,Color("fff3d0"))
		draw_circle(dock.position,3.0,Color("ad644b") if dock.current else Color("54774d"))
	var valley:=chishang_marker()
	if not valley.is_empty():
		draw_line(valley.position,Vector2(valley.position.x+6.0,valley.position.y),Color("a78764"),1)
		draw_circle(valley.position,4.5,Color("fff3d0"))
		draw_circle(valley.position,3.0,Color("ad644b") if valley.current else Color("54774d"))
	var coast:=haikou_marker()
	if not coast.is_empty():
		draw_line(coast.position,Vector2(coast.position.x+6.0,coast.position.y),Color("a78764"),1)
		draw_circle(coast.position,4.5,Color("fff3d0"))
		draw_circle(coast.position,3.0,Color("ad644b") if coast.current else Color("54774d"))
	var wetland:=qigu_marker()
	if not wetland.is_empty():
		var wetland_pin:Vector2=wetland.position
		var wetland_leader:=_qigu_leader(wetland_pin,not alley.is_empty())
		draw_polyline(wetland_leader,Color("a78764"),1)
		draw_circle(wetland.position,4.5,Color("fff3d0"))
		draw_circle(wetland.position,3,Color("ad644b") if wetland.current else Color("54774d"))
	draw_home_marker()
	for label in labels():
		draw_string(font,label.at,str(label.text),HORIZONTAL_ALIGNMENT_LEFT,-1,int(label.size),label.color)

# 地圖上所有獨立標籤（北部路線面板內的站名另計為面板）；繪製與重疊檢查共用同一份位置。
func labels()->Array:
	var region:=str(get_meta("current_region",""))
	var result:=[]
	var market:=xinshe_marker()
	if not market.is_empty():
		result.append({"id":"xinshe","text":"臺中・新社"+("・目前" if market.current else ""),"at":Vector2(164,market.position.y+4.0),"size":12,"color":Color("ad644b") if market.current else Color("3c573e")})
	var pingxi := pingxi_marker()
	if not pingxi.is_empty():
		result.append({"id":"pingxi","text":"十分"+("・目前" if pingxi.current else ""),"at":Vector2(246,20),"size":12,"color":Color("ad644b") if pingxi.current else Color("3c573e")})
	var harbor := nanliao_marker()
	if not harbor.is_empty():
		result.append({"id":"nanliao","text":"南寮"+("・目前" if harbor.current else ""),"at":Vector2(135,134),"size":12,"color":Color("ad644b") if harbor.current else Color("3c573e")})
	var yard:=xinpu_marker()
	if not yard.is_empty():
		result.append({"id":"xinpu","text":"新埔"+("・目前" if yard.current else ""),"at":Vector2(yard.position.x+7.0,yard.position.y+8.0),"size":12,"color":Color("ad644b") if yard.current else Color("3c573e")})
	var rush:=yuanli_marker()
	if not rush.is_empty():
		result.append({"id":"yuanli","text":"苑裡"+("・目前" if rush.current else ""),"at":Vector2(rush.position.x+7.0,rush.position.y+8.0),"size":12,"color":Color("ad644b") if rush.current else Color("3c573e")})
	var carving:=sanyi_marker()
	if not carving.is_empty():
		result.append({"id":"sanyi","text":"三義"+("・目前" if carving.current else ""),"at":SANYI_TAG_AT,"size":SANYI_TAG_SIZE,"color":Color("ad644b") if carving.current else Color("3c573e")})
	var pottery:=xingang_marker()
	if not pottery.is_empty():
		result.append({"id":"xingang","text":str(pottery.label),"at":Vector2(128,float(pottery.leader_y)+4.0),"size":12,"color":Color("ad644b") if pottery.current else Color("3c573e")})
	var tea_street:=pinglin_marker()
	if not tea_street.is_empty():
		result.append({"id":"pinglin","text":"坪林"+("・目前" if tea_street.current else ""),"at":Vector2(244,41),"size":12,"color":Color("ad644b") if tea_street.current else Color("3c573e")})
	var orchard := madou_marker()
	if not orchard.is_empty():
		result.append({"id":"madou","text":"臺南・麻豆"+("・目前" if orchard.current else ""),"at":Vector2(131,orchard.position.y+13),"size":12,"color":Color("ad644b") if orchard.current else Color("3c573e")})
	var alley := fucheng_marker()
	if not alley.is_empty():
		result.append({"id":"fucheng","text":"臺南・府城"+("・目前" if alley.current else ""),"at":FUCHENG_TAG_AT,"size":12,"color":Color("ad644b") if alley.current else Color("3c573e")})
	var farm := meinong_marker()
	if not farm.is_empty():
		result.append({"id":"meinong","text":"高雄・美濃"+("・目前" if farm.current else ""),"at":Vector2(134,farm.position.y+4),"size":12,"color":Color("ad644b") if farm.current else Color("3c573e")})
	var dock:=donggang_marker()
	if not dock.is_empty():
		result.append({"id":"donggang","text":"屏東・東港"+("・目前" if dock.current else ""),"at":Vector2(dock.position.x+9.0,dock.position.y+4.0),"size":12,"color":Color("ad644b") if dock.current else Color("3c573e")})
	var valley:=chishang_marker()
	if not valley.is_empty():
		result.append({"id":"chishang","text":"臺東・池上"+("・目前" if valley.current else ""),"at":Vector2(valley.position.x+9.0,valley.position.y+4.0),"size":12,"color":Color("ad644b") if valley.current else Color("3c573e")})
	var coast:=haikou_marker()
	if not coast.is_empty():
		result.append({"id":"haikou","text":"屏東・車城"+("・目前" if coast.current else ""),"at":Vector2(coast.position.x+9.0,coast.position.y+4.0),"size":12,"color":Color("ad644b") if coast.current else Color("3c573e")})
	var wetland:=qigu_marker()
	if not wetland.is_empty():
		result.append({"id":"qigu","text":"七股濕地"+("・目前" if wetland.current else ""),"at":Vector2(8,wetland.position.y+26),"size":12,"color":Color("ad644b") if wetland.current else Color("3c573e")})
	var lanyang:=project(LANYANG_LONLAT)
	result.append({"id":"lanyang","text":"宜蘭・蘭陽"+("・目前" if region=="lanyang" else ""),"at":lanyang+Vector2(-8,25),"size":12,"color":Color("ad644b") if region=="lanyang" else Color("3c573e")})
	var springs:=project(JIAOXI_LONLAT)
	var here:=region=="jiaoxi"
	result.append({"id":"jiaoxi","text":"礁溪"+("・目前" if here else ""),"at":springs+Vector2(11,-7),"size":12,"color":Color("ad644b") if here else Color("3c573e")})
	var mine:=project(Vector2(121.86,25.11))
	result.append({"id":"jinguashi","text":"金瓜石・礦區","at":mine+Vector2(-98,-10),"size":14,"color":Color("5d4837")})
	if show_dadaocheng():
		result.append({"id":"dadaocheng","text":"大稻埕"+("・目前" if region=="dadaocheng" else ""),"at":Vector2(132,72),"size":12,
			"color":Color("ad644b") if region=="dadaocheng" else Color("3c573e")})
	for point in [["貓空",121.59,24.97],["鶯歌",121.35,24.95]]:
		var spot:=project(Vector2(float(point[1]),float(point[2])))
		var offset_y:=18 if point[0]=="貓空" else 38
		result.append({"id":str(point[0]),"text":str(point[0]),"at":spot+Vector2(-10,offset_y+8),"size":12,"color":Color("3c573e")})
	var dongshi:=dongshi_marker()
	for place in [["中部花木",120.5,24.0],["花東縱谷",121.35,23.5]]:
		var at:=project(Vector2(float(place[1]),float(place[2])))
		var shift:=Vector2(-88,-4) if float(place[1])<120.8 else Vector2(8,5)
		if place[0]=="中部花木":
			shift=Vector2(10,250-at.y) if orchard.is_empty() else Vector2(196.0 if not pottery.is_empty() else 156.0,183)-at
		elif not orchard.is_empty():
			shift=Vector2(251,237)-at
		elif not dongshi.is_empty():
			shift.y=45.0
		result.append({"id":str(place[0]),"text":str(place[0]),"at":Vector2(maxf(6,at.x+shift.x),at.y+shift.y),"size":12,"color":Color("7d7968")})
	if show_flowers():
		var tianwei:=project(TIANWEI_LONLAT)
		result.append({"id":"tianwei","text":"田尾","at":Vector2(128,tianwei.y+4),"size":12,"color":Color("3c573e")})
	var marker:=salt_marker()
	var salt_color:=Color("54774d") if marker.open else Color("958877")
	result.append({"id":"beimen","text":str(marker.label),"at":Vector2(128,marker.position.y+4),"size":12,"color":salt_color})
	var jibei:=jibei_marker()
	if not jibei.is_empty():
		result.append({"id":"jibei","text":str(jibei.label),"at":Vector2(128,jibei.position.y+8),"size":12,"color":Color("ad644b") if jibei.current else Color("3c573e")})
	var magong:=magong_marker()
	if not magong.is_empty():
		result.append({"id":"magong","text":str(magong.label),"at":Vector2(128,magong.position.y+8),"size":12,"color":Color("ad644b") if magong.current else Color("3c573e")})
	var lukang:=lukang_marker()
	if not lukang.is_empty():
		result.append({"id":"lukang","text":str(lukang.label),"at":Vector2(160,lukang.position.y+4),"size":12,"color":Color("ad644b") if lukang.current else Color("3c573e")})
	if not dongshi.is_empty():
		result.append({"id":"dongshi","text":str(dongshi.label),"at":Vector2(128,float(dongshi.leader_y)+4.0),"size":12,"color":Color("ad644b") if dongshi.current else Color("3c573e")})
		result.append({"id":"dongshi_note","text":DONGSHI_NOTE,"at":Vector2(8,350),"size":10,"color":Color("686f58")})
	var home:=home_marker()
	result.append({"id":"home","text":str(home.label),"at":home.position+Vector2(13,4),"size":12,"color":Color("ad644b") if home.current else Color("3c573e")})
	var home_caption: String = "遊戲縮時" if not alley.is_empty() else str(home.caption)
	result.append({"id":"home_caption","text":home_caption,"at":Vector2(8,home.position.y+35),"size":10,"color":Color("686f58")})
	result.append({"id":"legend","text":"N ↑  灰點：後續章節","at":Vector2(8,373),"size":12,"color":Color("686f58")})
	return result

# 估計標籤外框：取字型量測與「每字一個字級寬」的較大者，寧可估大。
func label_rect(label:Dictionary)->Rect2:
	ensure_font()
	var text:=str(label.text)
	var size:=int(label.size)
	var width:=float(text.length()*size)
	if font!=null:width=maxf(width,font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x)
	var at:Vector2=label.at
	return Rect2(at.x,at.y-size,width,size*1.3)

# 供測試與排版檢查：標籤外框、北部路線面板、望安圖標與田尾／北門引線。
func layout_rects()->Dictionary:
	var result:={}
	for label in labels():result[str(label.id)]=label_rect(label)
	result["north_panel"]=NORTH_PANEL
	var home_position:Vector2=home_marker().position
	result["home_icon"]=Rect2(home_position-Vector2(10,10),Vector2(20,20))
	var marker:=salt_marker()
	var beimen:Vector2=marker.position
	result["beimen_leader"]=Rect2(beimen.x,beimen.y-1,126-beimen.x,2)
	var jibei:=jibei_marker()
	if not jibei.is_empty():
		var at:Vector2=jibei.position
		result["jibei_leader"]=Rect2(at.x,at.y-1,126-at.x,2)
	var magong:=magong_marker()
	if not magong.is_empty():
		var at_m:Vector2=magong.position
		result["magong_leader"]=Rect2(at_m.x,at_m.y-1,126-at_m.x,2)
	var lukang:=lukang_marker()
	if not lukang.is_empty():
		var at_l:Vector2=lukang.position
		result["lukang_leader"]=Rect2(at_l.x,at_l.y-1,158-at_l.x,2)
	var dongshi:=dongshi_marker()
	if not dongshi.is_empty():
		var spot:Vector2=dongshi.position
		result["dongshi_leader"]=Rect2(spot.x,float(dongshi.leader_y)-1.0,126-spot.x,2)
	var pottery:=xingang_marker()
	if not pottery.is_empty():
		var at:Vector2=pottery.position
		result["xingang_leader"]=Rect2(at.x,float(pottery.leader_y)-1.0,126-at.x,2)
	var alley:=fucheng_marker()
	if not alley.is_empty():
		var at_f:Vector2=alley.position
		result["fucheng_leader"]=Rect2(at_f.x-1,at_f.y,2,FUCHENG_LEADER_Y-at_f.y)
		result["fucheng_pin"]=Rect2(at_f-Vector2(4.5,4.5),Vector2(9,9))
		var wetland:=qigu_marker()
		if not wetland.is_empty():
			var leader:=_qigu_leader(wetland.position,true)
			result["qigu_leader"]=Rect2(leader[0],Vector2.ZERO).expand(leader[1]).expand(leader[2]).grow(0.5)
	if show_flowers():
		var tianwei:=project(TIANWEI_LONLAT)
		result["tianwei_leader"]=Rect2(tianwei.x,tianwei.y-1,126-tianwei.x,2)
	return result

# 出生島：澎湖・望安（風鈴渡口與居民為遊戲原創）。
func home_marker()->Dictionary:
	var current:=str(get_meta("current_region",""))=="home"
	return {"position":project(WANGAN_LONLAT),"current":current,"label":"澎湖・望安"+("・目前" if current else ""),"caption":"渡海轉乘・遊戲縮時"}

func draw_home_marker()->void:
	var home:=home_marker()
	var position:Vector2=home.position
	var color:=Color("ad644b") if home.current else Color("3c573e")
	draw_circle(position,7,Color("8fb3b0"))
	draw_texture_rect(Shell.icon("home"),Rect2(position-Vector2(8,8),Vector2(16,16)),false)
	if home.current:draw_arc(position,9,0.0,TAU,20,color,1.5)

# 田尾只在收到花圃來信（或已走訪）後顯示，避免提前暴露後續旅程。
func show_flowers()->bool:
	var book:Dictionary=get_meta("travel_book",{})
	return bool(get_meta("flower_open",false)) or book.get("visited",{}).get("tianwei",false)==true or str(get_meta("current_region",""))=="tianwei"

func draw_northern_route()->void:
	var active:=str(get_meta("current_region",""))
	var book:Dictionary=get_meta("travel_book",{})
	var visited:Dictionary=book.get("visited",{})
	var flowers:=show_flowers()
	var step:=16.0 if flowers else 18.0
	var stop_y:=func(index:int)->float:return 65.0+index*step
	draw_style_box(preload("res://scripts/inventory_pixel_theme.gd").paper_style(),NORTH_PANEL)
	draw_string(font,Vector2(16,47),"北部路線",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("3c573e"))
	draw_line(Vector2(21,stop_y.call(0)-1),Vector2(21,stop_y.call(3)+1),Color("a78764"),2)
	var last:float=stop_y.call(6 if flowers else 5)
	draw_polyline(PackedVector2Array([Vector2(21,stop_y.call(1)),Vector2(12,stop_y.call(1)),Vector2(12,last),Vector2(21,last)]),Color("a78764"),1)
	draw_line(Vector2(12,stop_y.call(4)),Vector2(21,stop_y.call(4)),Color("a78764"),1)
	if flowers:draw_line(Vector2(12,stop_y.call(5)),Vector2(21,stop_y.call(5)),Color("a78764"),1)
	var stops:=[["toucheng","頭城"],["ruifang","瑞芳"],["jiufen","九份"],["jinguashi","金瓜石"],["maokong","貓空"],["yingge","鶯歌"]]
	if flowers:stops.append(["tianwei","田尾"])
	for index in stops.size():
		var id:String=stops[index][0]
		var here:=id==active
		var known:=bool(visited.get(id,false))
		var y:float=stop_y.call(index)
		var color:=Color("ad644b") if here else (Color("54774d") if known else Color("958877"))
		draw_circle(Vector2(21,y),4,color)
		draw_string(font,Vector2(31,y+4),stops[index][1]+("・目前" if here else ""),HORIZONTAL_ALIGNMENT_LEFT,-1,13,color)
	draw_string(font,Vector2(14,176),"茶陶線經臺北轉乘",HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("54774d"))
	if flowers:draw_string(font,Vector2(14,188),"花圃線縱貫線南下",HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("54774d"))

func show_dadaocheng()->bool:
	var region:=str(get_meta("current_region",""))
	var book:Dictionary=get_meta("travel_book",{})
	return region in ["ruifang","dadaocheng"] or book.get("visited",{}).has("dadaocheng")

static func dadaocheng_dot()->Vector2:
	return project(Vector2(121.51,25.06))

static func project(lonlat:Vector2)->Vector2:
	return OFFSET+Vector2((lonlat.x-119.95)*90,(25.4-lonlat.y)*99)

# 北門鹽田：收到鹽田來信（或已走訪、正在北門）前只畫輪廓與「未開放」；整張地圖不接收點擊。
func salt_marker()->Dictionary:
	var book:Dictionary=get_meta("travel_book",{})
	var open:bool=bool(get_meta("salt_open",false)) or book.get("visited",{}).get("beimen",false)==true or str(get_meta("current_region",""))=="beimen"
	var here:=str(get_meta("current_region",""))=="beimen"
	return {"position":project(BEIMEN_LONLAT),"open":open,"label":"臺南北門"+("・目前" if here else ("" if open else "・未開放"))}

# 吉貝：只有開放（meta jibei_open）、已走訪或正在吉貝時才標；沒有這些資料就不畫，也不畫成「未開放」。
func jibei_marker()->Dictionary:
	var book:Dictionary=get_meta("travel_book",{})
	var region:=str(get_meta("current_region",""))
	var here:=region=="jibei"
	if not (bool(get_meta("jibei_open",false)) or book.get("visited",{}).get("jibei",false)==true or here):return {}
	return {"position":project(JIBEI_LONLAT),"current":here,"label":"澎湖・吉貝"+("・目前" if here else "")}

func draw_jibei_marker()->void:
	var marker:=jibei_marker()
	if marker.is_empty():return
	var at:Vector2=marker.position
	var color:=Color("ad644b") if marker.current else Color("54774d")
	# 投影點落在北部路線面板內：先畫淡色底圈讓點與引線壓在面板上仍看得清楚。
	draw_line(at,Vector2(126,at.y),Color("a78764"),1)
	draw_circle(at,5.0,Color("fff3d0"))
	draw_circle(at,3.5,color)

# 馬公港邊：在望安（或正在馬公／已走訪）才標；澎湖島間的簡化標點，標籤只說「縮時」，只標示遊戲內交通。
func magong_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["home","magong"] and not visited.has("magong"):return {}
	return {"position":project(MAGONG_LONLAT),"current":region=="magong","label":"澎湖・馬公"+("・目前" if region=="magong" else "")}

func draw_magong_marker()->void:
	var marker:=magong_marker()
	if marker.is_empty():return
	var at:Vector2=marker.position
	draw_line(at,Vector2(126,at.y),Color("a78764"),1)
	draw_circle(at,5.0,Color("fff3d0"))
	draw_circle(at,3.5,Color("ad644b") if marker.current else Color("54774d"))

# 鹿港：收到花圃來信（flower_open）、已走訪或正在鹿港才標；位置是彰化沿海的簡化標點（田尾西北方），不是精確座標。
func lukang_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if not (bool(get_meta("flower_open",false)) or visited.get("lukang",false)==true or region=="lukang"):return {}
	return {"position":project(LUKANG_LONLAT),"current":region=="lukang","label":"彰化・鹿港"+("・目前" if region=="lukang" else "")}

func draw_lukang_marker()->void:
	var marker:=lukang_marker()
	if marker.is_empty():return
	var at:Vector2=marker.position
	draw_line(at,Vector2(158,at.y),Color("a78764"),1)
	draw_circle(at,4.5,Color("fff3d0"))
	draw_circle(at,3.0,Color("ad644b") if marker.current else Color("54774d"))

# 東石：到過北門（或正在北門／東石）才標，避免提前暴露後續旅程。位置是簡化標點；引線先向上再向右，
# 因為點的正下方是望安的標籤。
func dongshi_marker()->Dictionary:
	var book:Dictionary=get_meta("travel_book",{})
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=book.get("visited",{})
	var here:=region=="dongshi"
	if not (here or region=="beimen" or visited.get("beimen",false)==true or visited.get("dongshi",false)==true):return {}
	var at:=project(DONGSHI_LONLAT)
	return {"position":at,"current":here,"leader_y":at.y-4.5,"label":"嘉義・東石"+("・目前" if here else "")}

# 新港：到過東石（或正在東石／新港）才標；引線先向上再向右，標籤落在東石標籤上方。
func xingang_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	var here:=region=="xingang"
	if not (here or region=="dongshi" or visited.get("dongshi",false)==true or visited.get("xingang",false)==true):return {}
	var at:=project(XINGANG_LONLAT)
	return {"position":at,"current":here,"leader_y":at.y-12.5,"label":"嘉義・新港"+("・目前" if here else "")}

func xinshe_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["tianwei","xinshe"] and not visited.has("tianwei") and not visited.has("xinshe"):return {}
	return {"position":project(XINSHE_LONLAT),"current":region=="xinshe"}

func pingxi_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["ruifang","pingxi"] and not visited.has("ruifang") and not visited.has("pingxi"):return {}
	return {"position":project(PINGXI_LONLAT),"current":region=="pingxi"}

# 坪林：在貓空（或已走訪貓空／坪林）才標，避免提前暴露；位置是簡化標點。
func pinglin_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["maokong","pinglin"] and not visited.has("maokong") and not visited.has("pinglin"):return {}
	return {"position":project(PINGLIN_LONLAT),"current":region=="pinglin"}

func madou_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["beimen","madou"] and not visited.has("beimen") and not visited.has("madou"):return {}
	return {"position":project(MADOU_LONLAT),"current":region=="madou"}

# 府城五條港：在麻豆（或已走訪麻豆／府城）才標，避免提前暴露；位置是近似標點，街區是遊戲縮編。
func fucheng_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["madou","fucheng"] and not visited.has("madou") and not visited.has("fucheng"):return {}
	return {"position":project(FUCHENG_LONLAT),"current":region=="fucheng"}

func qigu_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["beimen","qigu"] and not visited.has("beimen") and not visited.has("qigu"):return {}
	return {"position":project(QIGU_LONLAT),"current":region=="qigu"}

static func _qigu_leader(pin:Vector2,has_fucheng:bool)->PackedVector2Array:
	if has_fucheng:
		return PackedVector2Array([pin,Vector2(59,pin.y+6),Vector2(59,pin.y+13)])
	return PackedVector2Array([pin,Vector2(87,pin.y+22),Vector2(80,pin.y+22)])

func meinong_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["beimen","meinong"] and not visited.has("beimen") and not visited.has("meinong"):return {}
	return {"position":project(MEINONG_LONLAT),"current":region=="meinong"}

# 東港：在美濃（或已走訪美濃／東港）才標，避免提前暴露；位置是簡化標點。
# 車城海口：在東港（或已走訪東港／海口）才標；海線南下的簡化標點。
func haikou_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["donggang","haikou"] and not visited.has("donggang") and not visited.has("haikou"):return {}
	return {"position":project(HAIKOU_LONLAT),"current":region=="haikou"}

# 池上：在頭城（或已走訪頭城／池上）才標；花東縱谷的簡化標點，不是精確座標。
func chishang_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["toucheng","chishang"] and not visited.has("toucheng") and not visited.has("chishang"):return {}
	return {"position":project(CHISHANG_LONLAT),"current":region=="chishang"}

func donggang_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["meinong","donggang"] and not visited.has("meinong") and not visited.has("donggang"):return {}
	return {"position":project(DONGGANG_LONLAT),"current":region=="donggang"}

func nanliao_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["yingge","nanliao"] and not visited.has("yingge") and not visited.has("nanliao"):return {}
	return {"position":project(NANLIAO_LONLAT),"current":region=="nanliao"}

# 新埔：在南寮（或已走訪南寮／新埔）才標，避免提前暴露；位置是簡化標點。
func xinpu_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["nanliao","xinpu"] and not visited.has("nanliao") and not visited.has("xinpu"):return {}
	return {"position":project(XINPU_LONLAT),"current":region=="xinpu"}

# 苑裡：在南寮（或已走訪南寮／苑裡）才標；海線南下的簡化標點。
func yuanli_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region not in ["nanliao","yuanli"] and not visited.has("nanliao") and not visited.has("yuanli"):return {}
	return {"position":project(YUANLI_LONLAT),"current":region=="yuanli"}

# 三義：在南寮（或已走訪南寮／三義）才標；山線南下的簡化標點，不是精確座標。
# 人在苑裡時不標：苑裡只回南寮，而「苑裡・目前」的長標籤正好佔住三義標籤的位置。
func sanyi_marker()->Dictionary:
	var region:=str(get_meta("current_region",""))
	var visited:Dictionary=get_meta("travel_book",{}).get("visited",{})
	if region=="yuanli":return {}
	if region not in ["nanliao","sanyi"] and not visited.has("nanliao") and not visited.has("sanyi"):return {}
	return {"position":project(SANYI_LONLAT),"current":region=="sanyi"}

func draw_dongshi_marker()->void:
	var marker:=dongshi_marker()
	if marker.is_empty():return
	var at:Vector2=marker.position
	var leader_y:float=marker.leader_y
	var color:=Color("ad644b") if marker.current else Color("54774d")
	var line:=Color("a78764")
	draw_line(at,Vector2(at.x,leader_y),line,1)
	draw_line(Vector2(at.x,leader_y),Vector2(126,leader_y),line,1)
	draw_circle(at,4.5,Color("fff3d0"))
	draw_circle(at,3.0,color)

func draw_salt_marker()->void:
	var marker:=salt_marker()
	var at:Vector2=marker.position
	var open:bool=marker.open
	var color:=Color("54774d") if open else Color("958877")
	draw_line(at,Vector2(126,at.y),Color("a78764") if open else Color("b9ad98"),1)
	if open:draw_circle(at,3.5,color)
	else:draw_arc(at,3.5,0.0,TAU,16,color,1.2)
