extends RefCounted
## Chapter 20 market merchandise: three bench-crafted goods that sell ONLY at the
## market stall (never via shipping box or the mixed shop price tables).
## market_flower_box / market_woven_mat are also the placed furniture ids: the item
## and the object share one id (like flower_pot), BUILD costs exactly one item and
## removal refunds exactly one. The bouquet is a plain flower good, not placeable.
const BOUQUET:="market_bouquet"
const FLOWER_BOX:="market_flower_box"
const WOVEN_MAT:="market_woven_mat"
const DECOR:=[FLOWER_BOX,WOVEN_MAT]
const BASE_PRICES:={BOUQUET:64,FLOWER_BOX:88,WOVEN_MAT:28}
const CATEGORIES:={BOUQUET:"flower",FLOWER_BOX:"decor",WOVEN_MAT:"decor"}
const NAMES:={BOUQUET:"風鈴花束",FLOWER_BOX:"渡口木花箱",WOVEN_MAT:"海風編織墊"}
const CRAFT:={
	BOUQUET:{"name":"風鈴花束","ingredients":{"bluebell":1,"orange_blossom":1,"fiber":1},"yield":1},
	FLOWER_BOX:{"name":"渡口木花箱","ingredients":{"plank":2,"bluebell":1,"orange_blossom":1},"yield":1},
	WOVEN_MAT:{"name":"海風編織墊","ingredients":{"plank":2,"fiber":3},"yield":1},
}
