extends RefCounted
## 望安秋收展：在地居民桌（純展示，無狀態寫入）。
## 固定點位 harvest_resident:0 / harvest_resident:1，場地位置與碰撞由世界配置。
## 正場開放（秋 5 日 08:00–20:00）且野餐旗標已立時傳回兩列，其餘傳回空陣列。
## 奇數年：島上第一籃 — 渡口居民 小栗、米露。
## 偶數年：風土一桌 — 外地來賓 茶茶（貓空）、阿蕾（田尾）。

const Show := preload("res://scripts/wangan_harvest_show.gd")

const _ROWS_ODD: Array[Dictionary] = [
	{
		"id": "harvest_resident:0",
		"name": "小栗",
		"title": "種子攤的第一籃",
		"line": "每年的第一條蘿蔔我都自己留著。今年把它和其他幾樣一起帶來，算是攤子的開帳第一頁。",
		"items": ["radish", "wheat", "lettuce"],
	},
	{
		"id": "harvest_resident:1",
		"name": "米露",
		"title": "還沒想好名字的湯",
		"line": "胡蘿蔔先煨到軟，再添一點烤地瓜。小時候每次聞到這個味道，我就知道秋天到了。",
		"items": ["sweet_potato", "carrot_soup", "bread"],
	},
]

const _ROWS_EVEN: Array[Dictionary] = [
	{
		"id": "harvest_resident:0",
		"name": "茶茶",
		"guest_id": "chacha",
		"title": "貓空的秋日茶桌",
		"line": "我帶了貓空的深焙茶。昨天留了一撮茶葉做布丁，甜一點，茶香照樣留著。",
		"items": ["tea_leaf", "tea_deep", "tea_pudding"],
	},
	{
		"id": "harvest_resident:1",
		"name": "阿蕾",
		"guest_id": "alei",
		"title": "田尾的花香茶點",
		"line": "蜜橙花留給你看顏色。餅乾裡放的是風鈴香草，我早上搭車前才烤好。",
		"items": ["orange_blossom", "chime_herb", "garden_cookie"],
	},
]

static func rows(snapshot: Dictionary) -> Array[Dictionary]:
	if snapshot.get("region_id", "home") != "home" or not snapshot.get("picnic", false):
		return []
	var time := float(snapshot.get("time", 0.0))
	var cal := Show.calendar(time)
	if cal.get("phase", "") != "open":
		return []
	var year := int(cal.get("year", 1))
	var source := _ROWS_ODD if year % 2 == 1 else _ROWS_EVEN
	return source.duplicate(true)
