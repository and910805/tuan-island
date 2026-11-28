extends SceneTree
## Standalone test for the stone-shelled crab drawing helpers. Preloads only the pure Crab
## module and the art script (no World/Session). Draw calls run inside a real CanvasItem draw
## pass. Headless has no pixels to read back, so pixel assertions run only with a real renderer
## (drop --headless); headless still proves every draw path executes to completion.
## With a real renderer, `-- --save-shots` also writes a contact sheet to
## work/stone-crab-client/art/ for eyeballing.

const Crab=preload("res://scripts/stone_shelled_crab.gd")
const Art=preload("res://scripts/stone_shelled_crab_art.gd")
const FOOT:=Vector2(48,70)
const VIEW:=Vector2i(96,96)
const WATCHDOG_SECONDS:=90.0
var checks:=0
var failures:=0
var job:=Callable()
var completed:=0
var viewport:SubViewport
var canvas:Node2D
var waited:=0.0
var finished:=false
var sheet:Array[Image]=[]

func expect(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

## Watchdog: a runtime error inside the awaited flow must not leave the process hanging.
func _process(delta:float) -> bool:
	waited+=delta
	if not finished and waited>WATCHDOG_SECONDS:
		finished=true
		print("STONE_SHELLED_CRAB_ART_TESTS watchdog timeout checks=%d failures=%d"%[checks,failures+1])
		quit(1)
	return false

func _initialize() -> void:
	check_rects()
	check_pips()
	check_ring_radius()
	check_cue_rect()
	check_texture()
	viewport=SubViewport.new()
	viewport.size=VIEW
	viewport.transparent_bg=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new()
	canvas.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	viewport.add_child(canvas)
	canvas.draw.connect(_on_draw)
	await check_draw_matrix()
	await check_pixels()
	Art.force_fallback=false
	Art.reset_cache()
	finished=true
	print("STONE_SHELLED_CRAB_ART_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

func _on_draw() -> void:
	if job.is_valid():
		job.call()
		completed+=1

## Runs `work` inside the canvas draw pass; returns the rendered image (null when headless).
func render(work:Callable) -> Image:
	var before:=completed
	job=work
	canvas.queue_redraw()
	await process_frame
	await process_frame
	expect(completed>before,"The draw pass ran the job to completion")
	var image:Image=null
	if pixels_available():
		await RenderingServer.frame_post_draw
		image=viewport.get_texture().get_image()
	job=Callable()
	return image

func pixels_available() -> bool:
	return DisplayServer.get_name()!="headless"

func check_rects() -> void:
	expect(Art.sprite_rect(Vector2(116,230))==Rect2(100,192,32,40),"Sprite rect puts the foot point on the given pixel")
	expect(Art.sprite_rect(Vector2(116.4,229.6))==Rect2(100,192,32,40),"Sprite rect snaps to whole pixels")
	# world_view convention: tile top-left `at`, foot at at+(16,30) -> 8px above the tile, bottom flush.
	var at:=Vector2(320,160)
	expect(Art.sprite_rect(at+Vector2(16,30))==Rect2(at+Vector2(0,-8),Vector2(32,40)),"Foot convention matches the 32px tile")
	expect(Art.cart_rect(Vector2(124,238))==Rect2(100,200,48,40),"Cart rect puts the foot point on the given pixel")
	expect(Art.cart_rect(Vector2(124.4,237.6))==Rect2(100,200,48,40),"Cart rect snaps to whole pixels")
	for index in 4:
		expect(Rect2i(Vector2i.ZERO,Crab.ATLAS_SIZE).encloses(Crab.frame_rect(index)),"Frame %d stays inside the atlas"%index)
	for index in 2:
		expect(Rect2i(Vector2i.ZERO,Crab.CART_ATLAS_SIZE).encloses(Crab.cart_rect(index)),"Cart frame %d stays inside the atlas"%index)
	expect(Art.SHELL_SPLIT>0 and Art.SHELL_SPLIT<Crab.FRAME_SIZE.y,"Shell split row is inside the frame")
	expect(Art.lift_pixels(0.0)==0 and Art.lift_pixels(1.0)==Art.LIFT_PIXELS and Art.lift_pixels(7.0)==Art.LIFT_PIXELS,"Lift maps 0..1 to 0..LIFT_PIXELS")
	expect(Art.lift_pixels(-1.0)==0 and Art.lift_pixels(NAN)==0 and Art.lift_pixels(0.5)==2,"Lift is clamped, finite and whole-pixel")

func check_pips() -> void:
	expect(Art.PIPS==int(Crab.SHELL_WINDUP),"One pip per world-second of the wind-up")
	expect(Art.PIP_ANGLES.size()==Art.PIPS and Art.TICK_ANGLES.size()==Art.TICKS,"Angle tables match the counts")
	var cases:=[[-1.0,0],[0.0,0],[0.1,0],[0.333,0],[0.334,1],[0.5,1],[0.666,1],[0.667,2],[0.99,2],[1.0,3],[7.0,3],[NAN,0],[INF,0]]
	for case in cases:
		expect(Art.windup_pips(case[0])==case[1],"windup_pips(%s) is %d"%[case[0],case[1]])
	# Driven the way the host will: seconds since the wait began over SHELL_WINDUP.
	for second in 4:
		expect(Art.windup_pips(float(second)/Crab.SHELL_WINDUP)==second,"%d pips after %d seconds"%[second,second])
	expect(is_equal_approx(Crab.SHELL_WINDOW/Art.TICKS,0.5),"One tick per half world-second of the window")
	var ticks:=[[-1.0,5],[0.0,5],[0.19,5],[0.2,4],[0.5,3],[0.79,2],[0.8,1],[0.99,1],[1.0,0],[4.0,0],[NAN,0]]
	for case in ticks:
		expect(Art.window_ticks(case[0])==case[1],"window_ticks(%s) is %d"%[case[0],case[1]])

func check_ring_radius() -> void:
	expect(Art.ring_radius("windup",0.0,false)==Art.RING_OUTER,"Ring starts on the track")
	expect(Art.ring_radius("windup",1.0,false)==Art.RING_INNER,"Ring ends closed around the crab")
	expect(Art.ring_radius("open",0.3,false)==Art.RING_INNER and Art.ring_radius("open",0.3,true)==Art.RING_INNER,"Open ring is the closed ring")
	expect(Art.ring_radius("",0.5,false)==Vector2.ZERO and Art.ring_radius("idle",0.5,true)==Vector2.ZERO,"Unknown phases have no ring")
	expect(Art.ring_radius("windup",NAN,false)==Art.RING_OUTER and Art.ring_radius("windup",-3.0,false)==Art.RING_OUTER,"Bad progress reads as the start")
	expect(Art.ring_radius("windup",9.0,false)==Art.RING_INNER,"Progress is clamped")
	var last:Vector2=Art.ring_radius("windup",0.0,false)
	var closing:=true
	var whole:=true
	var constant:=true
	for step in range(1,61):
		var progress:=float(step)/60.0
		var now:Vector2=Art.ring_radius("windup",progress,false)
		if now.x>last.x or now.y>last.y:closing=false
		if now!=now.round():whole=false
		if Art.ring_radius("windup",progress,true)!=Art.RING_OUTER:constant=false
		last=now
	expect(closing,"Ring radius never grows while winding up")
	expect(whole,"Ring radii are whole pixels")
	expect(constant,"Reduced motion keeps the wind-up ring at the outer radius")
	expect(Art.ring_radius("windup",0.5,false).x<Art.RING_OUTER.x and Art.ring_radius("windup",0.5,false).x>Art.RING_INNER.x,"Half way is between the two radii")
	expect(Art.RING_INNER.x>=16.0,"Closed ring still shows around the 32px sprite")

func check_cue_rect() -> void:
	var cue:=Art.cue_rect(FOOT)
	expect(Art.cue_rect(FOOT+Vector2(0.4,-0.4))==cue,"Cue rect snaps to whole pixels")
	var centre:=FOOT+Art.CUE_OFFSET
	# Track and wind-up ring: 4px INK stroke -> 2px beyond the radius.
	var track:=Art.RING_OUTER+Vector2(2,2)
	expect(cue.encloses(Rect2(centre-track,track*2.0)),"Cue rect covers the track and the widest ring")
	for step in 11:
		var radii:Vector2=Art.ring_radius("windup",float(step)/10.0,false)+Vector2(2,2)
		expect(cue.encloses(Rect2(centre-radii,radii*2.0)),"Cue rect covers the closing ring at step %d"%step)
	var closed:Vector2=Art.ring_radius("open",0.0,false)+Vector2(3,3)
	expect(cue.encloses(Rect2(centre-closed,closed*2.0)),"Cue rect covers the thick closed ring")
	for pip in Art.PIPS:
		var at:Vector2=Art._on_ellipse(centre,Art.RING_OUTER,float(Art.PIP_ANGLES[pip]))
		expect(cue.encloses(Rect2(at-Vector2(4,4),Vector2(8,8))),"Cue rect covers pip %d"%pip)
	for tick in Art.TICKS:
		var at:Vector2=Art._on_ellipse(centre,Art.TICK_RADIUS,float(Art.TICK_ANGLES[tick]))
		expect(cue.encloses(Rect2(at-Vector2(3,3),Vector2(6,6))),"Cue rect covers tick %d"%tick)
		expect(at.y>centre.y,"Tick %d is on the front of the ring, not hidden behind the crab"%tick)
	var spark:=Art.MARKER_RADIUS+2.0
	expect(cue.encloses(Rect2(FOOT+Art.MARKER_OFFSET-Vector2(spark,spark+1.0),Vector2(spark*2.0,spark*2.0+1.0))),"Cue rect covers the bobbing marker")
	var sprite:=Art.sprite_rect(FOOT)
	expect(cue.encloses(sprite),"Cue rect covers the sprite")
	expect(cue.encloses(Rect2(sprite.position+Vector2(0,-Art.LIFT_PIXELS-1),sprite.size)),"Cue rect covers the lifted shell")
	expect(cue.size.x<=68.0 and cue.size.y<=72.0,"Cue rect stays tight")

func check_texture() -> void:
	Art.force_fallback=false
	Art.reset_cache()
	var atlas:=Art.texture()
	expect(atlas!=null,"Crab atlas ships with the project and loads")
	expect(atlas!=null and Vector2i(atlas.get_width(),atlas.get_height())==Vector2i(64,80),"Crab atlas is 64x80")
	var cart:=Art.cart_texture()
	expect(cart!=null,"Cart atlas ships with the project and loads")
	expect(cart!=null and Vector2i(cart.get_width(),cart.get_height())==Vector2i(96,40),"Cart atlas is 96x40")
	expect(Art.texture()==atlas and Art.cart_texture()==cart,"Textures are cached")
	expect(Art._cache.has(Crab.ATLAS_PATH) and Art._cache.has(Crab.CART_ATLAS_PATH),"Lookups are remembered, hit or miss")
	Art.force_fallback=true
	expect(Art.texture()==null and Art.cart_texture()==null,"force_fallback hides both atlases")
	Art.force_fallback=false
	expect(Art.texture()==atlas and Art.cart_texture()==cart,"Leaving force_fallback restores the cached atlases")
	Art.reset_cache()
	expect(Art._cache.is_empty(),"reset_cache forgets everything")

func draw_everything() -> void:
	for reduced:bool in [false,true]:
		for frame in range(-1,6):
			for lift:float in [0.0,0.5,1.0,-2.0,9.0,NAN]:
				Art.draw_crab(canvas,FOOT+Vector2(0.4,0.6),frame,1.37,reduced,lift)
		for frame in range(-1,4):
			Art.draw_cart(canvas,FOOT+Vector2(0.4,0.6),frame)
		for phase:String in ["windup","open","","idle"]:
			for progress:float in [-1.0,0.0,0.01,0.34,0.67,0.99,1.0,3.0,NAN]:
				Art.draw_ground_cue(canvas,FOOT,phase,progress,reduced)
				Art.draw_ground_cue(canvas,FOOT,phase,progress,reduced,2.11)
			Art.draw_marker(canvas,FOOT,phase,reduced)
			Art.draw_marker(canvas,FOOT,phase,reduced,2.11)
	Art.draw_crab(canvas,FOOT,0)

func check_draw_matrix() -> void:
	for fallback:bool in [false,true]:
		Art.force_fallback=fallback
		Art.reset_cache()
		var before:=completed
		await render(draw_everything)
		expect(completed==before+1,"Every draw call returns (%s path)"%("fallback" if fallback else "atlas"))

func ink(image:Image) -> int:
	var count:=0
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x,y).a>0.5:count+=1
	return count

func same(a:Image,b:Image) -> bool:
	return a.get_data()==b.get_data()

func crab_shot(frame:int,elapsed:float,reduced:bool,lift:float) -> Image:
	return await render(func():Art.draw_crab(canvas,FOOT,frame,elapsed,reduced,lift))

func cue_shot(phase:String,progress:float,reduced:bool,elapsed:float=0.0) -> Image:
	return await render(func():Art.draw_ground_cue(canvas,FOOT,phase,progress,reduced,elapsed))

func marker_shot(phase:String,reduced:bool,elapsed:float=0.0) -> Image:
	return await render(func():Art.draw_marker(canvas,FOOT,phase,reduced,elapsed))

func scene_shot(frame:int,phase:String,progress:float,lift:float) -> Image:
	return await render(func():
		Art.draw_ground_cue(canvas,FOOT,phase,progress,true,0.0)
		Art.draw_crab(canvas,FOOT,frame,0.0,true,lift)
		Art.draw_marker(canvas,FOOT,phase,true,0.0))

## Pixel checks need a real renderer; the headless display server has no framebuffer to read.
func check_pixels() -> void:
	if not pixels_available():
		print("STONE_SHELLED_CRAB_ART pixel checks skipped (headless renderer)")
		return
	var cue:=Rect2i(Art.cue_rect(FOOT))
	for fallback:bool in [false,true]:
		Art.force_fallback=fallback
		Art.reset_cache()
		var path:="fallback" if fallback else "atlas"
		var frames:Array[Image]=[]
		for frame in 4:
			var shot:Image=await crab_shot(frame,0.0,true,0.0)
			var later:Image=await crab_shot(frame,0.5,true,0.0)
			var moving:Image=await crab_shot(frame,0.5,false,0.0)
			var soft:Image=await crab_shot(frame,0.0,true,1.0)
			var soft_moving:Image=await crab_shot(frame,0.5,false,1.0)
			expect(ink(shot)>120,"Crab frame %d is visible (%s)"%[frame,path])
			expect(shot.get_used_rect().size.x>0 and Rect2i(Art.sprite_rect(FOOT)).encloses(shot.get_used_rect()),"Crab frame %d stays inside its sprite rect (%s)"%[frame,path])
			expect(same(shot,later),"Reduced motion keeps frame %d still (%s)"%[frame,path])
			if frame==Crab.FRAME_SIDESTEP:
				expect(same(shot,moving),"The sidestep frame does not breathe (%s)"%path)
			else:
				expect(not same(shot,moving),"Frame %d breathes when motion is allowed (%s)"%[frame,path])
			expect(not same(shot,soft),"Soft shell differs from the closed shell, frame %d (%s)"%[frame,path])
			expect(same(soft,soft_moving),"The lifted shell holds still, frame %d (%s)"%[frame,path])
			expect(soft.get_used_rect().position.y<shot.get_used_rect().position.y,"The stone shell rises, frame %d (%s)"%[frame,path])
			# The code-drawn stone sits lower when tucked (base -5) and is raised to the band's
			# top edge (base -11) while lifting, so the fallback may rise up to 6px more.
			var rise:int=Art.LIFT_PIXELS+(6 if fallback else 0)
			expect(soft.get_used_rect().position.y>=shot.get_used_rect().position.y-rise,"The shell rises at most %d px, frame %d (%s)"%[rise,frame,path])
			expect(soft.get_used_rect().position.y>=int(Art.sprite_rect(FOOT).position.y)-Art.LIFT_PIXELS,"The lifted shell stays within LIFT_PIXELS of the sprite rect, frame %d (%s)"%[frame,path])
			expect(soft.get_used_rect().end.y==shot.get_used_rect().end.y,"The legs stay on the ground, frame %d (%s)"%[frame,path])
			expect(cue.encloses(soft.get_used_rect()),"Lifted crab stays inside cue_rect, frame %d (%s)"%[frame,path])
			# Not colour-only: a pale band with dark eye dots sits in the gap.
			var band:Color=soft.get_pixel(int(FOOT.x),int(FOOT.y)-12)
			var eye:Color=soft.get_pixel(int(FOOT.x)-5,int(FOOT.y)-13)
			expect(band.a>0.5 and band.get_luminance()>0.75,"Soft band is pale, frame %d (%s)"%[frame,path])
			expect(eye.a>0.5 and eye.get_luminance()<0.3,"Soft band has an eye dot, frame %d (%s)"%[frame,path])
			frames.append(shot)
			if frame==Crab.FRAME_ALERT:
				sheet.append(shot)
				sheet.append(soft)
		for a in 4:
			for b in range(a+1,4):
				expect(not same(frames[a],frames[b]),"Frames %d and %d look different (%s)"%[a,b,path])
		var broken:Image=await render(func():Art.draw_cart(canvas,FOOT,Crab.CART_BROKEN))
		var mended:Image=await render(func():Art.draw_cart(canvas,FOOT,Crab.CART_MENDED))
		expect(ink(broken)>300 and ink(mended)>300,"Both cart frames are visible (%s)"%path)
		expect(not same(broken,mended),"Broken and mended carts look different (%s)"%path)
		expect(Rect2i(Art.cart_rect(FOOT)).encloses(broken.get_used_rect()) and Rect2i(Art.cart_rect(FOOT)).encloses(mended.get_used_rect()),"Cart stays inside its rect (%s)"%path)
		sheet.append(broken)
		sheet.append(mended)
	Art.force_fallback=false
	Art.reset_cache()
	# Ground cue.
	var nothing:Image=await cue_shot("idle",0.5,false)
	expect(ink(nothing)==0,"No cue outside the two phases")
	for reduced:bool in [false,true]:
		var mode:="reduced" if reduced else "motion"
		var start:Image=await cue_shot("windup",0.1,reduced)
		var same_second:Image=await cue_shot("windup",0.2,reduced)
		var second:Image=await cue_shot("windup",0.4,reduced)
		var third:Image=await cue_shot("windup",0.9,reduced)
		var open:Image=await cue_shot("open",0.0,reduced)
		var open_same:Image=await cue_shot("open",0.1,reduced)
		var open_late:Image=await cue_shot("open",0.9,reduced)
		expect(ink(start)>150,"Wind-up cue is visible (%s)"%mode)
		for shot:Image in [start,second,third,open,open_late]:
			expect(cue.encloses(shot.get_used_rect()),"Cue stays inside cue_rect (%s)"%mode)
		expect(same(start,same_second)==reduced,"Within one second only motion mode moves the ring (%s)"%mode)
		expect(not same(start,second) and not same(second,third),"Each second changes the cue (%s)"%mode)
		expect(not same(third,open),"Open differs from the end of the wind-up (%s)"%mode)
		expect(same(open,open_same),"Open cue only steps with its ticks (%s)"%mode)
		expect(not same(open,open_late) and ink(open)>ink(open_late),"Ticks shrink as the window runs out (%s)"%mode)
		# Pips: filled is pale and larger, empty is dark. Left pip = first second.
		var centre:=FOOT+Art.CUE_OFFSET
		var first:=Vector2i(Art._on_ellipse(centre,Art.RING_OUTER,150.0))
		var last:=Vector2i(Art._on_ellipse(centre,Art.RING_OUTER,30.0))
		expect(second.get_pixel(first.x,first.y).get_luminance()>0.8,"First pip is filled at 0.4 (%s)"%mode)
		expect(second.get_pixel(last.x+2,last.y+2).get_luminance()<0.5 or reduced,"Last pip is empty at 0.4 (%s)"%mode)
		expect(second.get_pixel(first.x-4,first.y+3).a>0.5 and second.get_pixel(last.x+3,last.y+3).a<0.5,"Filled pips are larger than empty ones (%s)"%mode)
		sheet.append(start)
		sheet.append(third)
		sheet.append(open)
		sheet.append(open_late)
	var a:Image=await cue_shot("windup",0.5,false,0.0)
	var b:Image=await cue_shot("windup",0.5,false,0.26)
	expect(same(a,b),"The cue is deterministic for a given progress (no clock)")
	# Marker.
	var none:Image=await marker_shot("windup",false)
	expect(ink(none)==0,"No marker during the wind-up")
	var still_a:Image=await marker_shot("open",true,0.0)
	var still_b:Image=await marker_shot("open",true,0.26)
	var bob:Image=await marker_shot("open",false,0.26)
	var point:=Vector2i(FOOT+Art.MARKER_OFFSET)
	expect(still_a.get_pixel(point.x,point.y).a>0.5 and still_a.get_pixel(point.x,point.y).get_luminance()>0.8,"Marker is drawn while open")
	expect(same(still_a,still_b),"Reduced motion keeps the marker still")
	expect(not same(still_a,bob),"Marker bobs when motion is allowed")
	expect(cue.encloses(still_a.get_used_rect()) and cue.encloses(bob.get_used_rect()),"Marker stays inside cue_rect")
	expect(absi(bob.get_used_rect().position.y-still_a.get_used_rect().position.y)<=1,"Marker bob is at most 1px")
	# Whole scene: an open frame is not the same picture as a closed one.
	var closed_scene:Image=await scene_shot(Crab.FRAME_ALERT,"windup",0.99,0.0)
	var open_scene:Image=await scene_shot(Crab.FRAME_ALERT,"open",0.0,1.0)
	expect(not same(closed_scene,open_scene),"Open scene differs from the wound-up scene")
	expect(cue.encloses(open_scene.get_used_rect()),"Whole open scene stays inside cue_rect")
	sheet.append(closed_scene)
	sheet.append(open_scene)
	save_sheet()

func save_sheet() -> void:
	if not OS.get_cmdline_user_args().has("--save-shots") or sheet.is_empty():return
	var columns:=6
	var rows:=int(ceil(float(sheet.size())/columns))
	var out:=Image.create(VIEW.x*columns,VIEW.y*rows,false,Image.FORMAT_RGBA8)
	out.fill(Color("2a2630"))
	for index in sheet.size():
		var shot:Image=sheet[index]
		shot.convert(Image.FORMAT_RGBA8)
		out.blend_rect(shot,Rect2i(Vector2i.ZERO,VIEW),Vector2i(index%columns,index/columns)*VIEW)
	out.resize(out.get_width()*4,out.get_height()*4,Image.INTERPOLATE_NEAREST)
	var folder:=ProjectSettings.globalize_path("res://").path_join("../work/stone-crab-client/art").simplify_path()
	var error:=out.save_png(folder.path_join("contact-sheet-4x.png"))
	print("STONE_SHELLED_CRAB_ART contact sheet save=%d %s"%[error,folder])
