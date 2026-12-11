extends SceneTree
const ROOT = "res://output/imagegen/abyss-assets/"
func img(p: String) -> Image:
 var im=Image.load_from_file(ProjectSettings.globalize_path(p))
 assert(im != null, p)
 im.convert(Image.FORMAT_RGBA8)
 return im
func save(im: Image,p: String):
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(p.get_base_dir()))
 assert(im.save_png(ProjectSettings.globalize_path(p))==OK)
func fit(im: Image,n: int) -> Image:
 var out=Image.create(n,n,false,Image.FORMAT_RGBA8)
 var k=float(n)*.875/maxi(im.get_width(),im.get_height())
 var resized=im.duplicate()
 resized.resize(maxi(1,roundi(im.get_width()*k)),maxi(1,roundi(im.get_height()*k)),Image.INTERPOLATE_NEAREST)
 out.blit_rect(resized,Rect2i(Vector2i.ZERO,resized.get_size()),(Vector2i(n,n)-resized.get_size())/2)
 return out
func _init():
 var data=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"manifest.json"))
 var sheet=Image.create(7*176,5*176,false,Image.FORMAT_RGBA8)
 var crowns=Image.create(3*300,300,false,Image.FORMAT_RGBA8)
 var count=0
 var crown_count=0
 var exports=[]
 for a in data.assets:
  var im=img("res://"+a.original)
  # Remove stray very-low-alpha fringe before tight cropping.
  for y in im.get_height():
   for x in im.get_width():
    if im.get_pixel(x,y).a<.1: im.set_pixel(x,y,Color(0,0,0,0))
  assert(im.detect_alpha()!=Image.ALPHA_NONE, a.id+" must have transparency")
  im=im.get_region(im.get_used_rect())
  var n=256
  if a.kind in ["vows","cosmetics","crowns"]: n=128
  elif a.kind=="tiles": n=384
  elif a.kind=="currency": n=64
  var kind="cosmetics" if a.kind=="crowns" else String(a.kind)
  var p="res://assets/icons/"+kind+"/"+a.id+".png"
  var icon=fit(im,n)
  save(icon,p)
  exports.append({"id":a.id,"path":p,"width":n,"height":n})
  var preview=fit(im,160)
  sheet.blit_rect(preview,Rect2i(0,0,160,160),Vector2i(count%7*176+8,count/7*176+8))
  count+=1
  if a.kind=="crowns":
   var overlay=Image.create(280,280,false,Image.FORMAT_RGBA8)
   var fitted=im.duplicate()
   fitted.resize(192,149,Image.INTERPOLATE_NEAREST)
   overlay.blit_rect(fitted,Rect2i(0,0,192,149),Vector2i(43,0))
   var op="res://assets/scene/crowns/"+a.id+".png"
   save(overlay,op)
   exports.append({"id":a.id,"path":op,"width":280,"height":280})
   var head=img("res://assets/scene/hades_head.png")
   head.blend_rect(overlay,Rect2i(0,0,280,280),Vector2i.ZERO)
   crowns.blit_rect(head,Rect2i(0,0,280,280),Vector2i(crown_count*300+10,10))
   crown_count+=1
 save(sheet,ROOT+"overview.png")
 save(crowns,ROOT+"crown-fit-preview.png")
 var f=FileAccess.open(ROOT+"exports.json",FileAccess.WRITE)
 f.store_string(JSON.stringify(exports,"  "))
 print("Exported ",exports.size()," PNGs; ",crown_count," crown overlays")
 quit()
