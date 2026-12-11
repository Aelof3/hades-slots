extends SceneTree
const ROOT = "res://output/imagegen/machines-and-handles/"
func read_img(p: String) -> Image:
	var im = Image.load_from_file(ProjectSettings.globalize_path(p))
	im.convert(Image.FORMAT_RGBA8)
	return im
func save(im: Image, p: String):
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(p.get_base_dir()))
	assert(im.save_png(ProjectSettings.globalize_path(p)) == OK)
func clean(im: Image):
	for y in im.get_height():
		for x in im.get_width():
			if im.get_pixel(x,y).a < .45: im.set_pixel(x,y,Color(0,0,0,0))
func anchor(im: Image) -> Vector2i:
	var u = im.get_used_rect()
	var p = Rect2i()
	var first = true
	for y in range(u.position.y,u.end.y):
		for x in range(u.end.x-30,u.end.x):
			if im.get_pixel(x,y).a > .5:
				p = Rect2i(x,y,1,1) if first else p.expand(Vector2i(x,y))
				first = false
	return Vector2i(p.end.x,p.get_center().y)
func _init():
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(ROOT+"manifest.json"))
	var ref = read_img("res://assets/source/slot-machine-nolever.png")
	var sheet = read_img("res://assets/source/lever/lever-pull-forward.png")
	var defaults = []
	var anchors = []
	var union = Rect2i()
	for i in 6:
		var c = sheet.get_region(Rect2i(i%3*512,i/3*512,512,512))
		clean(c)
		defaults.append(c)
		anchors.append(anchor(c))
		var u = c.get_used_rect()
		var shifted = Rect2i(u.position-anchors[i]+anchors[0],u.size)
		union = shifted if i==0 else union.merge(shifted)
	var baked = read_img("res://assets/scene/lever/lever_0.png")
	var report = {"cabinet_alpha_mismatches":0,"cabinet_count":0,"lever_count":0,"icon_count":0,"portrait_count":0,"lever_frame_size":[baked.get_width(),baked.get_height()]}
	var overview = Image.create(5*224,4*224,false,Image.FORMAT_RGBA8)
	for a in manifest.assets:
		var im = read_img(ROOT+"originals/"+a.kind+"-"+a.id+".png")
		if a.kind == "cabinet":
			im.resize(1254,1254,Image.INTERPOLATE_NEAREST)
			var src = im.duplicate()
			for y in 1254:
				for x in 1254:
					var mask = ref.get_pixel(x,y).a
					var c = src.get_pixel(x,y)
					if mask > 0 and c.a < .5:
						var found = false
						for r in [2,4,8,16,32,64,128]:
							for d in [Vector2i(-r,0),Vector2i(r,0),Vector2i(0,-r),Vector2i(0,r)]:
								var q = Vector2i(x,y)+d
								if q.x>=0 and q.y>=0 and q.x<1254 and q.y<1254 and src.get_pixelv(q).a>.5:
									c=src.get_pixelv(q); found=true; break
							if found: break
						if not found: c=Color("30213f")
					c.a=mask
					im.set_pixel(x,y,c)
			# This 30-pixel strip is the runtime's horizontally stretched beam sample.
			for y in range(478,549):
				var c=im.get_pixel(419,y)
				for x in range(404,434):
					c.a=ref.get_pixel(x,y).a
					im.set_pixel(x,y,c)
			for y in 1254:
				for x in 1254:
					if im.get_pixel(x,y).a != ref.get_pixel(x,y).a: report.cabinet_alpha_mismatches+=1
			save(im,"res://assets/source/machines/"+a.id+".png")
			var portrait=Image.create(1254,1254,false,Image.FORMAT_RGBA8)
			for j in 3:
				var x=[297,541,786][j]
				portrait.fill_rect(Rect2i(x,549,181,328),Color("100b1c"))
				var tile=read_img("res://assets/icons/tiles/"+(["elysium","asphodel","elysium"][j])+".png")
				tile.resize(145,145,Image.INTERPOLATE_NEAREST)
				portrait.blend_rect(tile,Rect2i(0,0,145,145),Vector2i(x+18,640))
			portrait.blend_rect(im,Rect2i(0,0,1254,1254),Vector2i.ZERO)
			portrait=portrait.get_region(ref.get_used_rect())
			portrait.resize(180,195,Image.INTERPOLATE_NEAREST)
			var card=Image.create(194,203,false,Image.FORMAT_RGBA8)
			card.blit_rect(portrait,Rect2i(0,0,180,195),Vector2i(7,4))
			save(card,"res://assets/ui/screens/setup/"+a.id+"_engine.png")
			var n=int(report.cabinet_count)
			overview.blit_rect(card,Rect2i(0,0,194,203),Vector2i(n%5*224+15,n/5*224+10))
			report.cabinet_count+=1; report.portrait_count+=1
		elif a.kind == "lever":
			im.resize(1536,1024,Image.INTERPOLATE_NEAREST)
			var aligned=Image.create(1536,1024,false,Image.FORMAT_RGBA8)
			for i in 6:
				var c=im.get_region(Rect2i(i%3*512,i/3*512,512,512))
				clean(c)
				var u=c.get_used_rect()
				var target=defaults[i].get_used_rect()
				# Match each pose's footprint, then restore the original fixed mounting plate.
				c=c.get_region(u)
				c.resize(target.size.x,target.size.y,Image.INTERPOLATE_NEAREST)
				var registered=Image.create(512,512,false,Image.FORMAT_RGBA8)
				registered.blit_rect(c,Rect2i(Vector2i.ZERO,c.get_size()),target.position)
				var plate=Rect2i(anchors[i].x-45,0,45,512)
				registered.blit_rect(defaults[i],plate,plate.position)
				aligned.blit_rect(registered,Rect2i(0,0,512,512),Vector2i(i%3*512,i/3*512))
				var frame=Image.create(union.size.x,union.size.y,false,Image.FORMAT_RGBA8)
				frame.blit_rect(registered,target,target.position-anchors[i]+anchors[0]-union.position)
				frame.resize(baked.get_width(),baked.get_height(),Image.INTERPOLATE_LANCZOS)
				save(frame,"res://assets/scene/lever/"+a.id+"/lever_%d.png"%i)
			var f=FileAccess.open("res://assets/scene/lever/"+a.id+"/lever.json",FileAccess.WRITE)
			f.store_string(FileAccess.get_file_as_string("res://assets/scene/lever/lever.json"))
			save(aligned,"res://assets/source/lever/"+a.id+"-pull-forward.png")
			report.lever_count+=1
		elif a.kind == "icons":
			var cw=im.get_width()/5
			var ch=im.get_height()/2
			for i in 10:
				var icon=im.get_region(Rect2i(i%5*cw,i/5*ch,cw,ch))
				clean(icon)
				icon=icon.get_region(icon.get_used_rect())
				var k=224.0/maxi(icon.get_width(),icon.get_height())
				icon.resize(roundi(icon.get_width()*k),roundi(icon.get_height()*k),Image.INTERPOLATE_NEAREST)
				var out=Image.create(256,256,false,Image.FORMAT_RGBA8)
				out.blit_rect(icon,Rect2i(Vector2i.ZERO,icon.get_size()),(Vector2i(256,256)-icon.get_size())/2)
				save(out,"res://assets/icons/handles/"+a.ids[i]+".png")
				report.icon_count+=1
	save(overview,ROOT+"machine-overview.png")
	var f=FileAccess.open(ROOT+"validation.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"  "))
	print(report)
	quit()
