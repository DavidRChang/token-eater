extends RefCounted
## Used through preload, like WinPassthrough (no class_name).
## What takes the mouse, as outlines in window coordinates: a pet, her nest and her blanket by the shape of their pictures
## (of), everything else as a box (box). The empty part of a picture lets the mouse through to the app below.
## Every picture is traced once and then only moved along with the sprite, so the shape follows her head, her size and
## every squash. Player-made pets need nothing extra: the shape comes from the transparency of their pictures.

const SHRINK := 2        # traced on a copy this many times smaller: 50 ms -> 4 ms for a 256 px picture
const OPAQUE := 0.1      # average alpha of such a block from here on is the pet: also a see-through one, or a line 1 px wide
const MARGIN := 2.0      # picture px around the shape; with the rounding of the trace about 3 px on the desktop at 100 %

static var _traced := {}   # [texture, its region] -> Array[PackedVector2Array], picture px from the region's corner


static func box(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## The outlines of a sprite where it is now; none while it is hidden.
static func of(s: Sprite2D) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if s == null or s.texture == null or not s.is_visible_in_tree():
		return out
	var r := s.get_rect()
	var to_window := s.get_global_transform() * Transform2D(0.0, r.position)
	if s.flip_h:
		to_window *= Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(r.size.x, 0))
	if s.flip_v:
		to_window *= Transform2D(Vector2(1, 0), Vector2(0, -1), Vector2(0, r.size.y))
	var region := s.region_rect if s.region_enabled else Rect2(Vector2.ZERO, r.size)
	if not s.region_enabled and (s.hframes > 1 or s.vframes > 1):
		var col := s.frame % maxi(s.hframes, 1)
		var row := s.frame / maxi(s.hframes, 1)
		region = Rect2(Vector2(col * r.size.x, row * r.size.y), r.size)
	for line in _trace(s.texture, region):
		out.append(to_window * line)
	return out


static func hit(areas: Array[PackedVector2Array], p: Vector2) -> bool:
	return areas.any(func(a: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(p, a))


static func _trace(tex: Texture2D, region: Rect2) -> Array:
	var key := [tex.get_instance_id(), region]
	if _traced.has(key):
		return _traced[key]
	var lines := []
	var img := tex.get_image()
	if img != null and img.is_compressed() and img.decompress() != OK:
		img = null
	if img != null:
		img = img.get_region(Rect2i(region))
		var small := (img.get_size() / SHRINK).max(Vector2i.ONE)
		var k := Vector2(img.get_size()) / Vector2(small)
		img.resize(small.x, small.y, Image.INTERPOLATE_LANCZOS)
		var bits := BitMap.new()
		bits.create_from_image_alpha(img, OPAQUE)
		for piece in bits.opaque_to_polygons(Rect2i(Vector2i.ZERO, small), 1.5):
			lines.append_array(Geometry2D.offset_polygon(Transform2D(0.0, k, 0.0, Vector2.ZERO) * piece, MARGIN))
	else:   # no pixels to look at: the whole picture
		lines.append(box(Rect2(Vector2.ZERO, region.size)))
	_traced[key] = lines
	return lines
