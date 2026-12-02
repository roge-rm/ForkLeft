extends RefCounted
## Time trial medals: bronze, silver and gold badges drawn once into textures.

const NONE := 0
const BRONZE := 1
const SILVER := 2
const GOLD := 3
const NAMES: Array[String] = ["No medal", "Bronze", "Silver", "Gold"]
const FACES: Array[Color] = [Color("31495A"), Color("CD8A4E"), Color("CBD6DE"), Color("F0C747")]
const RIBBON := Color("2F6E9E")
const RIBBON_SHADE := Color("1E4A6C")
const SIZE := 64
const SAMPLES := 4

static var _cache: Dictionary[int, ImageTexture] = {}


static func texture(tier: int) -> ImageTexture:
	tier = clampi(tier, NONE, GOLD)
	if not _cache.has(tier):
		_cache[tier] = ImageTexture.create_from_image(_draw(tier))
	return _cache[tier]


## A square icon showing the medal, sized for a row of text.
static func icon(tier: int, size_px := 22.0) -> TextureRect:
	var badge := TextureRect.new()
	badge.texture = texture(tier)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	badge.custom_minimum_size = Vector2(size_px, size_px)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return badge


static func _draw(tier: int) -> Image:
	var face := FACES[tier]
	var rim := face.darkened(0.32)
	var light := face.lightened(0.45)
	var ribbon := RIBBON if tier != NONE else FACES[NONE].lightened(0.15)
	var shade := RIBBON_SHADE if tier != NONE else FACES[NONE]
	# Two straps crossing behind the disc, in a 0 to 1 square.
	var left := PackedVector2Array([Vector2(0.17, 0.0), Vector2(0.39, 0.0), Vector2(0.63, 0.52), Vector2(0.41, 0.52)])
	var right := PackedVector2Array([Vector2(0.61, 0.0), Vector2(0.83, 0.0), Vector2(0.59, 0.52), Vector2(0.37, 0.52)])
	var centre := Vector2(0.5, 0.645)
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y: int in SIZE:
		for x: int in SIZE:
			var sum := Color(0, 0, 0, 0)
			for sy: int in SAMPLES:
				for sx: int in SAMPLES:
					var point := Vector2(x + (sx + 0.5) / SAMPLES, y + (sy + 0.5) / SAMPLES) / SIZE
					var colour := Color(0, 0, 0, 0)
					var reach := point.distance_to(centre)
					if reach < 0.335:
						colour = rim
						if reach < 0.27:
							colour = face
							# A raised inner ring and a soft light on the upper left.
							if reach > 0.205 and reach < 0.225:
								colour = rim.lerp(face, 0.45)
							elif point.distance_to(centre + Vector2(-0.07, -0.08)) < 0.11:
								colour = face.lerp(light, 0.55)
					elif Geometry2D.is_point_in_polygon(point, right):
						colour = shade
					elif Geometry2D.is_point_in_polygon(point, left):
						colour = ribbon
					# Premultiply so the edges blend without dark fringes.
					sum += Color(colour.r * colour.a, colour.g * colour.a, colour.b * colour.a, colour.a)
			var count := float(SAMPLES * SAMPLES)
			var alpha := sum.a / count
			if alpha > 0.0:
				image.set_pixel(x, y, Color(sum.r / count / alpha, sum.g / count / alpha, sum.b / count / alpha, alpha))
	image.generate_mipmaps()
	return image
