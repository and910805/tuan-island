# 風鈴節開幕背景

三張 352×144 圖由 Godot 渲染《糰糰島》的望安村莊。拍照模式、減少動態開啟，畫面排除角色。取景地圖格座標依序為樹下 (41.5, 28.6)、餐桌 (39.5, 30.1) 和攤位 (43.5, 29.4)。

拍攝腳本留存在 `work/verification-current/t068-festival-scenes/capture_backdrops.gd`。以 13:36 封存的遊戲專案在 Windows 重新拍攝，三張成品逐位元一致。背景中的地表與物件沿用村莊美術。

## 望安冬至紅白圓仔日

`solstice-pot.png`（64×64）和 `solstice-bowl.png`（32×32）取自同一張內建 ImageGen 原創透明圖集。提示詞指定台灣海島主題、上仰可見黑褐色雙耳陶鍋內的薑湯、火磚底座、青花白陶碗和紅白小湯圓。裁分後採最近鄰縮放，鍋內漂浮的湯圓與蒸氣由遊戲即時繪製。

`solstice-kitchen.webp`（720×180）以內建 ImageGen 生成原創望安共餐廚房背景。提示詞指定玄武岩石牆、舊木樑、藍布、陶碗、竹篩、海島窗景、左側無雜物的廚房長桌和右側居民站位。以最近鄰縮放，保留湯鍋、分碗與居民的獨立動畫位置。

## 望安中秋柚香月宴

兩張原創圖以內建 ImageGen 產生。`moon-supper.webp` 為 768×256 的望安港邊晚宴場景，提示詞指定澎湖石牆與瓦屋、海邊木製長桌、未點亮的燈籠，以及預留中央天空給程式畫出的月亮。`pomelo-platter.png` 為 32×32 的透明像素圖，提示詞指定木盤上擺一顆黃綠梨形文旦、三瓣淡黃色果肉及一小塊柚皮。同一張果盤圖供背包與家園擺飾使用。

第二階段另用內建 ImageGen 生成一張透明的三物件像素圖集，再拆為 `moon-supper-stall.png` 與 `moon-supper-oven.png`（56×60），以及 `moon-supper-cakes.png`（32×32）。提示詞指定森林綠布篷與兩籃台灣文旦、有橘色炭火的拱形磚爐、以及有切面紅豆餡的三個金色壓花月餅。三張保留透明邊緣，供會場與互動畫面共用。

## 花宅燈路道具

米龜和手作燈攤均以內建 ImageGen 製作原創透明圖，保留透明通道並以最近鄰縮放供 Godot 使用。

- `huazhai-rice-turtle.png`，96×72。Create a single isolated game-prop sprite on a genuinely transparent alpha background. Original 2D 32-pixel-tile cozy life sim called Tuan Tuan Island, a Penghu Taiwan Lantern Festival rice-turtle display 米龜 (a crafted festival prop, not a live animal). Three-quarter top-down from south, same view as a top-down tile map town prop: tiny squat four-legged turtle silhouette with its warm reddish beaked head near bottom-left, fat cream rice sacks stacked in shallow rounded tiers forming its domed shell, tiny red cloth bands and three simple burgundy-gold accents, set on low subtly carved rhombus-like honey-brown wooden display platform. Absolute crisp hard-edged 16-bit pixel-art groups, visual grid corresponding to an approximately 94 by 70 pixel game sprite evenly enlarged, warm muted tan, amber and rust, deep bark-brown outlines with varied tone, woven sack volume recognizable at 96 by 72 and legible over grass at night. Broad large shapes, spare isolated small highlights, clear single silhouette. Full platform and figure wholly in frame, visible three-quarter top face, fill about 83% of the canvas. No text, no symbols resembling text, no surrounding illustrations, no lamps or other separate characters, no drop shadow outside the platform, no background color, no ground plane, no border. One finished sprite only.
- `huazhai-lantern-booth.png`，64×62。One single isolated transparent PNG game asset, miniature Taiwanese Lantern Festival handmade paper lantern vendor booth. Original warm 16-bit top-down cozy farming sim prop, strict crisp pixel-art gradients designed for a 60 by 58 px native sprite, enlarged with hard square pixels. View is orthographic three-quarter top-down from south, horizontal floor, see table front and awning top, match a village sprite a little taller than its player. Small woody folding stand centered, persimmon red and faded warm cream canvas awning, wooden counter with two small reddish and honey yellow paper lanterns clearly visible, rustic honey-brown posts, a third round yellow lantern hangs from the edge. No person, no path or floor patch, no grass, no words/signage/text, no scenery, no ground shadow, no room, no surrounding items, no cubes. A simple recognizable silhouette on truly transparent alpha, complete frame with margin. No realistic textures, no smooth gradients or anti-aliasing of edges. Single game prop only.

## 宜蘭端午划槳聽鼓

以內建 ImageGen 製作原創圖。龍舟保留透明通道，裁去多餘空白後以最近鄰縮放。

- `yilan-dragon-boat.png`，160×32。An isolated transparent-alpha original PNG sprite of one traditional Taiwanese wooden dragon boat for a 32px tile cozy farming game, orthographic 3/4 top-down like a town life sim viewing from south, elongated horizontal boat exactly aligned west-to-east with the dragon head at far right and tail at far left. No people. A very long slim honey-brown clinker timber hull; an expressive small red-and-amber hand-carved dragon head at the right with a short crest and whiskers, restrained jade-green and brick-red painted wave trim on the hull, six open empty dark wood thwarts clearly visible from above, an empty bronze-copper drum mount at the front, small elevated stern at left. Full silhouette centered on blank transparent background. Render like 16-bit hand-crafted pixel artwork intended for a 144 x 52 px sprite, sparse readable color clusters, committed crisp pixel edges, no blur, deep warm brown outline, warm desaturated amber, clay-red, sage-green highlights. Hull comparatively narrow and low, only the prow head reaches high. No scenery, water, waves, paddles, lettering, words, logo, shading outside sprite, no shadows on the ground, no side panel or variants. Shape remains legible at native resolution. Original design inspired by Taiwanese dragon boat craft, with no copied game asset.
- `yilan-race-river.png`，672×228。Create one extra-wide 2D pixel-art game scenery background for an original Taiwan-set cozy pixel farming sim dragon-boat race in a fictional Yilan plain. Strict orthographic 3/4 top-down tile-game view, panoramic composition around 3:1 aspect ratio. A continuous horizontal navigable broad stretch of calm turquoise-blue river occupies the lower 53% or more, completely open water from left to right, absolutely no bridge, island, plants, obstacles, characters, boats, lane markers, dock or lettering in the water. Water has low-contrast stepped pixel clusters and a few spare horizontal ripple highlights, resting colors so a foreground sprite reads well. Put a narrow warm-gray irregular embankment and small far-bank wooden rail above the water only, flat vivid-but-muted summer green rice paddy rows and sparse houses beyond, low bluish Central Mountain silhouettes softened by warm early summer air far at the top. Tiny distant wooden signs with no marks; paper festival flags on far bank only. Clear original high-quality handcrafted 16-bit pixel art, no photorealism, no interface, crisp hard pixel edges, coherent pixel grid, restrained colors matching rural Taiwanese life. Readable native downscaled background for a 672x228 content frame. No bottom foreground bank. Keep the water boundary horizontal at about 44% of frame height, water fills frame below this edge.

## 北門鹽田鏡夜

由內建 ImageGen 製作三張原創像素圖。`beimen-mirror-night.webp` 是北門鹽池、低堤與燈影的夜景，供觀景時播放。`beimen-mirror-memory.webp` 是阿曬故事中的褐色舊照插畫。`salt-mirror-tray.png` 為 32×32 透明的鏡面鹽盤，可在背包與家具中使用。[井仔腳瓦盤鹽田](https://www.swcoast-nsa.gov.tw/zh-tw/attraction/details/000369)

## 金瓜石山城礦燈夜

由內建 ImageGen 製作三張原創像素圖。`jinguashi-rail-night.webp` 是 720×240 夜間山城與輕便軌道景色。`jinguashi-rail-memory.webp` 是工班礦車與人物的褐色插畫。`rail-desk-lamp.png` 是 32×32 透明家具與背包圖示。工班照片為遊戲內道具插畫。[新北市立黃金博物館參觀動線與輕便車道](https://www.gep.ntpc.gov.tw/xmdoc/cont?sq=%E6%96%B0&xsmsid=0G246368633346658654)

配樂 `jinguashi_mine_lantern_night.ogg` 為 53.33 秒的原創合成循環，含稀疏木質敲擊、撥弦和短鐘音。作曲程式和測量記錄位於 `work/mine_lantern_music/`。

## 貓空與鶯歌茶器旅行展

由內建 ImageGen 製作三張原創像素圖。`tea-travel-evening.webp` 和 `tea-travel-studio.webp` 均為 720×240，分別用於貓空展席與鶯歌試窯。`tea-travel-cup.png` 是 32×32 透明雙色茶杯，供背包、陳列和倒茶示意使用。活動配樂 `maokong_tea_travel_exhibit.ogg` 是 50.53 秒的原創循環，合成作曲與測量記錄在 `work/tea_exhibit_music/`。[貓空茶文化](https://www.travel.taipei/zh-tw/news/details/13804/) · [新北市立鶯歌陶瓷博物館常設展](https://www.ceramics.ntpc.gov.tw/xmdoc?XsmSId=0G289657816037689043)

## 田尾花車散步日

由內建 ImageGen 製作原創像素背景 `tianwei-flower-parade.webp`（720×240）與花車。花車轉成 48×48 的 `tianwei-flower-cart.png` 和供背包、屋內擺設使用的 32×32 `tianwei-flower-mini.png`。佈置時沿用遊戲三種花的圖示疊在車上。原創合成循環配樂 `tianwei_flower_parade.ogg` 長 57.6 秒，作曲程式及波形測量在 `work/flower_parade_music/`。[彰化縣政府田尾公路花園](https://tourism.chcg.gov.tw/AttractionsContent.aspx?chk=02d9d045-486c-4325-9d3c-a22b2aea5983&id=7)

## 澎湖吉貝退潮巡滬日

使用 ImageGen 製作原創像素岸景 `jibei-weir-shore.webp` 和 `jibei-weir-high-tide.webp`（各 720×240）兩張潮位畫面，以及石滬模型 `jibei-weir-study-model.png`。地圖使用 `jibei-shore-props.png`（96×96 地景圖集）和 `jibei-live-weir.png`（沿岸石滬），`jibei-weir-scene-tray.png`（32×32）用於背包與家具。吉貝配樂 `jibei.ogg` 為 54.86 秒原創循環，作曲與測量見 `work/jibei_weir_music/`。[澎湖國家風景區・吉貝石滬文化館](https://www.penghu-nsa.gov.tw/TravelInformationSceneryDetailC001200.aspx?Cond=cac4e1dd-46dc-4f26-a14d-524661b272db&Language=1028)

## 宜蘭端午河岸攤位與訪客

使用內建 ImageGen 生成兩張透明原創像素圖集。第一張提示為上窄布棚的竹葉粽攤、掛手作香包的金布棚、竹葉粽、紅底花繡香包、金綠編織香包與河岸彩旗。第二張提示為靛青頭巾廚娘、銀髮眼鏡刺繡師傅、拿著捲紙的集合主持人，以及繫藍髮帶的河岸來客。輸出依格裁切與縮圖存為 `dragon-bank-decor.png`（192×64）、`dragon-bank-items.png`（96×32）與 `dragon-bank-visitors.png`（128×40）。桂姨、阿絮與小川是原創角色。

## 花宅手作燈攤年度花色

兩款紙燈由內建 ImageGen 分開製作，以透明像素素材匯出為 32×32。`huazhai-plum-lantern.png` 是珊瑚粉竹框梅花紙燈，`huazhai-wave-lantern.png` 是青藍圓形波紋燈。攤位、商品介紹、背包、工坊預覽與家園擺設使用同一組素材。

## 冬至桌邊故事

`solstice-tableside.webp` 為 720×240 的 ImageGen 原創像素插畫。望安桌邊有紅白圓仔、燈火、窗外夜風與陶碗。畫面左側疊加遊戲現有小栗、米露和阿榆的像素頭像，故事內容為原創。
# 望安秋收展・茂叔

圖檔 `wangan-harvest-host.png` 由內建 ImageGen 製作，人物為本遊戲原創角色。生成提示如下。

> Create one original square pixel-art portrait for 《糰糰島》, a cozy Taiwanese island farming life sim. Fictional resident 茂叔, a kind older Taiwanese farmer and autumn harvest show host in 澎湖望安. Bust portrait centered, friendly expressive brown eyes, sun-browned skin, smile creases, short salt-and-pepper hair peeking from a woven straw hat, warm cream work shirt, olive-green neck scarf and rust-colored apron. He holds a small blank unmarked wooden harvest plaque at chest level. Deliberate hard-edged 2D clusters on a consistent effective 96x96 pixel grid, strongly readable at 96 pixels, restrained warm amber/olive/cream palette, earthy dark outlines, directional soft amber evening light expressed with pixel clusters. Original character, simple composition, padding around silhouette, completely transparent outside character, no cast shadow, no typography or letters, no other objects, no frame, no UI.

望安秋收展配樂 `assets/music/home_wangan_harvest_show.ogg` 使用原創合成編曲，F 大調五聲音階、72 BPM，竹笛、撥弦及木質敲擊。53.33 秒立體聲循環。編曲來源、WAV 和 OGG 量測記錄留在 `work/wangan_harvest_music/`。

`wangan-harvest-host-map.png` 是內建 ImageGen 生成的原創全身茂叔，供渡口地圖顯示。生成提示如下。

> Create a single transparent pixel-art game sprite of original Taiwanese elderly farmer 茂叔 for 《糰糰島》, a warm Taiwanese island life simulator. Full figure from straw hat to dark worn shoes, with a big woven yellow-ocher straw hat, salt-and-pepper short hair, warm Taiwanese complexion, friendly gray mustache, moss-green neck scarf, cream rolled-sleeve shirt, medium rust-orange apron and charcoal brown trousers. High camera, 3/4 front view facing slightly RIGHT, compact large-headed cute proportions; hands relaxed free, no handheld objects. Underlying strict 24x32 pixel grid feeling with discrete aligned stair steps and large color clusters, as a crisp low-resolution 2D game sprite. Render one sprite only, use the central 75% of a square canvas vertically, centered with transparent outside the character and padding on all sides. Lighting warm from top left, subtly deep earthy outline, enough contrast to read over grass and earth. No shadow, no effects, no background, no frames, no text. This is a new original asset.

`wangan-harvest-pennants.png` 是內建 ImageGen 生成的秋收展彩旗，使用在居民展桌前緣。

> Create one original transparent 2D pixel-art sprite for a cozy Taiwanese island village harvest festival game. A single loose slightly drooping cord with five short small cloth triangular pennants in sequence burnt orange, cream, muted dark teal, copper red, honey ochre. Stretch horizontally with thin brown string and short loose knots, full width visible, high angle front view, with no poles, no other props, no background shadow. Deep crisp single pixel outline with roughly 80 by 24 underlying pixel proportions at illustration height, hard-edge aligned pixels, warm low-saturation color. Use landscape wide composition, center the entire pennant cord, transparent padding, no text, no border.
