class_name TexGen
extends RefCounted
## Procedural surface textures. Every texture in the game comes from here:
## the repo holds no image files. Output is deterministic per (kind, seed).

const KINDS: Array[StringName] = [
	&"panel_facade", &"panel_side", &"asphalt", &"pavement", &"concrete", &"grass",
	&"brick", &"garage_door", &"tracksuit", &"bark", &"leaves", &"shop_sign", &"car_paint", &"car_paint_modern", &"coat", &"denim", &"police_paint", &"uniform", &"panel_facade_lit",
	&"number_plate",
	&"grass_tuft", &"ground_decals", &"litter", &"worn_path", &"light_pool", &"posters", &"graffiti",
	&"cobbles", &"gravel", &"rail_bed",
	&"town_facade", &"town_facade_lit", &"town_plinth", &"roof_tiles", &"roof_tiles_pale", &"town_signs",
	&"corrugated", &"chain_link",
	&"modern_facade", &"modern_signs", &"door_numbers",
	&"corrugated_wall", &"render_grime", &"block_wall", &"road_paint",
]
## Old-town facade tile: 2 bays x 2 floors of TOWN_CELL px, one tall window per cell.
## Seeds pick the style: 0 baroque, 1 Art Nouveau, 2 plain classicist.
const TOWN_STYLES := 3
const TOWN_CELL := 128
const TOWN_WINDOW_RECT := Rect2i(38, 24, 52, 76)
## Lettering on old-town buildings, one per 32 px row of the town_signs atlas, top down.
const TOWN_SIGNS: Array[String] = [
	"HLAVNI NADRAZI", "BUFET", "ELDORADO", "PROSPERITA IPF", "POLICIE", "BANKA SMENARNA", "AUTOBAZAR", "POTRAVINY",
]
## Rows of TOWN_SIGNS drawn as neon: bright tubes on black, for emission at night.
const NEON_SIGNS: Array[String] = ["ELDORADO"]
## Graffiti atlas: GRAFFITI_COLUMNS x GRAFFITI_ROWS tags, each twice as wide as tall.
const GRAFFITI_COLUMNS := 2
const GRAFFITI_ROWS := 4
const SPRAY: Array[Color] = [
	Color("d83a2a"), Color("2a6ad8"), Color("e8c020"), Color("3ab04a"), Color("c040c0"), Color("f0f0f0"), Color("f08a20"),
]
## Bills pasted on poster columns: concerts, the cinema, a dance, the lottery.
const POSTER_WORDS: Array[String] = ["KONCERT", "KINO", "TANEC", "PIVO", "LOTERIE", "AKCE"]
const SIGN_TEXTS: Array[String] = ["VEČERKA", "TRAFIKA", "NONSTOP", "HERNA"]

## Facade tile: 256 px = 2 floors x 2 window bays, so each cell is 128 px.
const FACADE_SIZE := 256
const FACADE_CELL := 128
## Window inside the top-left cell; the other three cells repeat it.
const FACADE_WINDOW_RECT := Rect2i(20, 34, 88, 58)

const CURTAINS: Array[Color] = [
	Color("6b4a3a"), Color("8a7a52"), Color("4f5f6a"), Color("7a3e3e"),
	Color("5c6b47"), Color("9a8f7a"), Color("3d3a4a"),
]
## Period car colours: beige, light blue, red, white, ochre, mint.
const PAINT_COLORS: Array[Color] = [
	Color("c9b48a"), Color("8fb0c8"), Color("a8322a"), Color("e0ddd2"), Color("c08a2a"), Color("9cc4a4"),
]
## Today's car colours: greys, silver, black, white, dark blue, a deep red; clean, no rust.
const MODERN_PAINTS: Array[Color] = [
	Color("8c9094"), Color("c4c8cc"), Color("1c1d20"), Color("eceeee"), Color("1f2d4a"), Color("4a4f56"), Color("6a1820"),
]
const COATS: Array[Color] = [Color("3a3a44"), Color("4a3a2e"), Color("3c4636"), Color("5a5a5a"), Color("6b5440")]
const TRACKSUITS: Array[Color] = [
	Color("2b3f8c"), Color("6a1f5c"), Color("1f6b5a"), Color("8c2b2b"),
	Color("262626"), Color("3a5c8c"),
]

## 5x7 glyphs, rows top to bottom, bit 4 is the leftmost column.
const GLYPHS := {
	"A": [14, 17, 17, 31, 17, 17, 17], "C": [14, 17, 16, 16, 16, 17, 14],
	"E": [31, 16, 16, 30, 16, 16, 31], "F": [31, 16, 16, 30, 16, 16, 16],
	"H": [17, 17, 17, 31, 17, 17, 17], "I": [14, 4, 4, 4, 4, 4, 14],
	"K": [17, 18, 20, 24, 20, 18, 17], "L": [16, 16, 16, 16, 16, 16, 31], "N": [17, 25, 21, 19, 17, 17, 17],
	"O": [14, 17, 17, 17, 17, 17, 14], "P": [30, 17, 17, 30, 16, 16, 16],
	"R": [30, 17, 17, 30, 20, 18, 17], "S": [15, 16, 16, 14, 1, 1, 30],
	"T": [31, 4, 4, 4, 4, 4, 4], "V": [17, 17, 17, 17, 17, 10, 4],
	"B": [30, 17, 17, 30, 17, 17, 30], "D": [28, 18, 17, 17, 17, 18, 28],
	"M": [17, 27, 21, 21, 17, 17, 17], "U": [17, 17, 17, 17, 17, 17, 14],
	"Z": [31, 1, 2, 4, 8, 16, 31], "Y": [17, 17, 10, 4, 4, 4, 4],
}


static func make(kind: StringName, seed: int) -> Image:
	if not kind in KINDS:
		push_error("TexGen.make: unknown kind '%s', expected one of %s" % [kind, KINDS])
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([kind, seed])
	var img: Image
	match kind:
		&"panel_facade": img = _panel_facade(rng)
		&"panel_side": img = _panel_side(rng)
		&"asphalt": img = _speckle(rng, 128, Color("3b3b3d"), 0.08, 0.03)
		&"pavement": img = _tiles(rng, 128, 4, Color("8d877c"), Color("5e5a53"))
		&"concrete": img = _speckle(rng, 128, Color("8f8c86"), 0.07, 0.05)
		&"grass": img = _speckle(rng, 128, Color("4e6b32"), 0.12, 0.0)
		&"brick": img = _brick(rng)
		&"garage_door": img = _garage_door(rng)
		&"tracksuit": img = _tracksuit(rng)
		&"bark": img = _stripes_vertical(rng, 64, Color("4a3b2c"), 0.15)
		&"leaves": img = _leaves(rng)
		&"shop_sign": img = _shop_sign(rng, SIGN_TEXTS[seed % SIGN_TEXTS.size()])
		&"car_paint": img = _car_paint(rng, PAINT_COLORS[seed % PAINT_COLORS.size()])
		&"car_paint_modern": img = _speckle(rng, 128, MODERN_PAINTS[seed % MODERN_PAINTS.size()], 0.012, 0.01)
		&"coat": img = _coat(rng, COATS[seed % COATS.size()])
		&"denim": img = _denim(rng)
		&"police_paint": img = _police_paint(rng)
		&"panel_facade_lit": img = _panel_facade_lit(rng)
		&"uniform": img = _speckle(rng, 64, Color("5c6650"), 0.03, 0.03)
		&"number_plate": img = _number_plate(rng)
		&"grass_tuft": img = _grass_tuft(rng)
		&"ground_decals": img = _ground_decals(rng)
		&"litter": img = _litter(rng)
		&"worn_path": img = _worn_path(rng)
		&"light_pool": img = _light_pool()
		&"posters": img = _posters(rng)
		&"graffiti": img = _graffiti(rng)
		&"cobbles": img = _cobbles(rng)
		&"gravel": img = _gravel(rng)
		&"rail_bed": img = _rail_bed(rng, seed % 2 == 1)
		&"town_facade": img = _town_facade(rng, seed % TOWN_STYLES)
		&"town_facade_lit": img = _town_facade_lit(rng)
		&"town_plinth": img = _town_plinth(rng)
		&"roof_tiles": img = _roof_tiles(rng)
		&"roof_tiles_pale": img = _pale(_roof_tiles(rng))
		&"town_signs": img = _town_signs()
		&"corrugated": img = _corrugated(rng, 128)
		&"corrugated_wall": img = _corrugated(rng, WALL_TEX_HEIGHT)
		&"render_grime": img = _render_grime(rng)
		&"block_wall": img = _block_wall(rng)
		&"road_paint": img = _road_paint(rng)
		&"chain_link": img = _chain_link()
		&"modern_facade": img = _modern_facade(rng)
		&"modern_signs": img = _modern_signs()
		&"door_numbers": img = _door_numbers()
	img.generate_mipmaps()
	return img


## Smooth 2D value noise in [0, 1], tileable with period `cells`.
static func _value_noise(rng: RandomNumberGenerator, size: int, cells: int) -> PackedFloat32Array:
	var grid := PackedFloat32Array()
	grid.resize(cells * cells)
	for i in grid.size():
		grid[i] = rng.randf()
	var out := PackedFloat32Array()
	out.resize(size * size)
	var step := float(size) / float(cells)
	for y in size:
		for x in size:
			var fx := x / step
			var fy := y / step
			var x0 := int(fx) % cells
			var y0 := int(fy) % cells
			var x1 := (x0 + 1) % cells
			var y1 := (y0 + 1) % cells
			var tx := smoothstep(0.0, 1.0, fx - floorf(fx))
			var ty := smoothstep(0.0, 1.0, fy - floorf(fy))
			var top := lerpf(grid[y0 * cells + x0], grid[y0 * cells + x1], tx)
			var bottom := lerpf(grid[y1 * cells + x0], grid[y1 * cells + x1], tx)
			out[y * size + x] = lerpf(top, bottom, ty)
	return out


## Base colour with large blotches (`blotch`) and per-pixel grain (`grain`).
static func _speckle(rng: RandomNumberGenerator, size: int, base: Color, grain: float, blotch: float) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := _value_noise(rng, size, 8)
	for y in size:
		for x in size:
			var v := (noise[y * size + x] - 0.5) * 2.0 * blotch + rng.randf_range(-grain, grain)
			img.set_pixel(x, y, Color(base.r + v, base.g + v, base.b + v))
	return img


static func _panel_facade(rng: RandomNumberGenerator) -> Image:
	var img := _speckle(rng, FACADE_SIZE, Color("b3aea3"), 0.04, 0.05)
	var joint := Color("7d796f")
	for cy in 2:
		for cx in 2:
			var origin := Vector2i(cx * FACADE_CELL, cy * FACADE_CELL)
			# Slab joints along the cell edges.
			img.fill_rect(Rect2i(origin, Vector2i(FACADE_CELL, 2)), joint)
			img.fill_rect(Rect2i(origin, Vector2i(2, FACADE_CELL)), joint)
			var win := Rect2i(FACADE_WINDOW_RECT.position + origin, FACADE_WINDOW_RECT.size)
			img.fill_rect(win.grow(3), Color("d8d4ca"))
			img.fill_rect(win, Color("1d2228"))
			# Curtains cover part of the glass; some flats have none.
			if rng.randf() < 0.75:
				var curtain := CURTAINS[rng.randi() % CURTAINS.size()].darkened(0.45)
				var w := int(win.size.x * rng.randf_range(0.25, 0.5))
				img.fill_rect(Rect2i(win.position, Vector2i(w, win.size.y)), curtain)
				img.fill_rect(Rect2i(win.end.x - w, win.position.y, w, win.size.y), curtain)
			# Window cross frame.
			img.fill_rect(Rect2i(win.position.x + win.size.x / 2 - 1, win.position.y, 3, win.size.y), Color("cfcac0"))
			img.fill_rect(Rect2i(win.position.x, win.position.y + 18, win.size.x, 3), Color("cfcac0"))
			# Rust and water streak under the sill.
			var streak_x := win.position.x + rng.randi_range(4, win.size.x - 8)
			var streak_len := rng.randi_range(8, 30)
			for s in streak_len:
				var px := Vector2i(streak_x, win.end.y + 4 + s)
				if px.y < origin.y + FACADE_CELL:
					img.set_pixelv(px, img.get_pixelv(px).darkened(0.25 * (1.0 - float(s) / streak_len)))
	return img


static func _panel_side(rng: RandomNumberGenerator) -> Image:
	var img := _speckle(rng, 128, Color("aaa59a"), 0.04, 0.06)
	var joint := Color("7d796f")
	for i in range(0, 128, 64):
		img.fill_rect(Rect2i(0, i, 128, 2), joint)
		img.fill_rect(Rect2i(i, 0, 2, 128), joint)
	return img


static func _tiles(rng: RandomNumberGenerator, size: int, count: int, base: Color, gap: Color) -> Image:
	var img := _speckle(rng, size, base, 0.05, 0.04)
	var step := size / count
	for i in count:
		img.fill_rect(Rect2i(0, i * step, size, 2), gap)
		img.fill_rect(Rect2i(i * step, 0, 2, size), gap)
	return img


static func _brick(rng: RandomNumberGenerator) -> Image:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	img.fill(Color("8f8a80"))
	var rows := 16
	var h := 128 / rows
	for r in rows:
		var offset := 8 if r % 2 == 1 else 0
		for c in range(-1, 8):
			var tone := Color("8a4a32").lightened(rng.randf_range(-0.1, 0.12))
			img.fill_rect(Rect2i(c * 16 + offset + 1, r * h + 1, 14, h - 2), tone)
	return img


static func _garage_door(rng: RandomNumberGenerator) -> Image:
	var paint: Color = [Color("4f6b4a"), Color("6b5a3a"), Color("4a5a6b"), Color("7a7a72")][rng.randi() % 4]
	var img := _speckle(rng, 128, paint, 0.03, 0.04)
	for y in range(0, 128, 8):
		img.fill_rect(Rect2i(0, y, 128, 2), paint.darkened(0.3))
	# Rust creeping up from the bottom edge.
	for x in 128:
		var height := rng.randi_range(0, 18)
		for y in range(128 - height, 128):
			img.set_pixel(x, y, Color("7a4a2a").lightened(rng.randf_range(-0.1, 0.1)))
	return img


static func _tracksuit(rng: RandomNumberGenerator) -> Image:
	var base := TRACKSUITS[rng.randi() % TRACKSUITS.size()]
	var img := _speckle(rng, 64, base, 0.03, 0.03)
	var stripe := Color("e8e8e8") if rng.randf() < 0.7 else Color("d8b830")
	# Two stripes of unequal width: three equal stripes is a real trademark.
	img.fill_rect(Rect2i(6, 0, 4, 64), stripe)
	img.fill_rect(Rect2i(13, 0, 1, 64), stripe)
	return img


static func _stripes_vertical(rng: RandomNumberGenerator, size: int, base: Color, amount: float) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for x in size:
		var v := rng.randf_range(-amount, amount)
		for y in size:
			var g := v + rng.randf_range(-0.04, 0.04)
			img.set_pixel(x, y, Color(base.r + g, base.g + g, base.b + g))
	return img


## A leaf cluster for crossed tree cards: opaque leaves on a clear background,
## densest in the middle so the card's edge never shows as a straight line.
static func _leaves(rng: RandomNumberGenerator) -> Image:
	var size := 128
	var base := Color("4b6c2e").lightened(rng.randf_range(-0.08, 0.08))
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	# Clear pixels keep the leaf colour so mipmaps don't fringe the edges dark.
	img.fill(Color(base, 0.0))
	for i in 900:
		var r := sqrt(rng.randf()) * size * 0.46
		var at := Vector2(size, size) / 2.0 + Vector2.from_angle(rng.randf() * TAU) * r
		var along := Vector2.from_angle(rng.randf() * TAU)
		# Lit leaves on top of the cluster, shaded ones below and towards the rim.
		var tone := base.lightened(0.25 * (1.0 - at.y / size)).darkened(0.35 * r / (size * 0.46) + rng.randf_range(0.0, 0.15))
		for t in range(-4, 5):
			for w in range(-1, 2):
				var px := Vector2i((at + along * t + along.orthogonal() * w * (1.0 - absf(t) / 5.0)).round())
				if px.x >= 0 and px.y >= 0 and px.x < size and px.y < size:
					img.set_pixelv(px, tone)
	return img


static func _shop_sign(rng: RandomNumberGenerator, text: String) -> Image:
	var bg: Color = [Color("1f3a6b"), Color("6b1f1f"), Color("2a2a2a"), Color("1f5a3a")][rng.randi() % 4]
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	img.fill(bg)
	var letters := text.replace("Č", "C")
	var scale := 4
	var advance := 6 * scale
	var x := (256 - letters.length() * advance) / 2
	var y := 128 - 7 * scale / 2
	for i in letters.length():
		var rows: Array = GLYPHS[letters[i]]
		for r in 7:
			for c in 5:
				if rows[r] & (16 >> c):
					img.fill_rect(Rect2i(x + c * scale, y + r * scale, scale, scale), Color("f2ead8"))
		# The hacek over the C in VEČERKA.
		if text[i] == "Č":
			img.fill_rect(Rect2i(x + scale, y - 3 * scale, scale, scale), Color("f2ead8"))
			img.fill_rect(Rect2i(x + 2 * scale, y - 2 * scale, scale, scale), Color("f2ead8"))
			img.fill_rect(Rect2i(x + 3 * scale, y - 3 * scale, scale, scale), Color("f2ead8"))
		x += advance
	return img


static func _car_paint(rng: RandomNumberGenerator, base: Color) -> Image:
	var img := _speckle(rng, 128, base, 0.025, 0.03)
	# Rust and road dirt along the sills.
	for x in 128:
		for y in range(116, 128):
			if rng.randf() < float(y - 112) / 16.0:
				img.set_pixel(x, y, Color("6e4a2e").lightened(rng.randf_range(-0.1, 0.1)))
	return img


static func _coat(rng: RandomNumberGenerator, base: Color) -> Image:
	var img := _speckle(rng, 64, base, 0.04, 0.03)
	# Front opening with buttons.
	img.fill_rect(Rect2i(31, 0, 2, 64), base.darkened(0.35))
	for y in range(6, 64, 14):
		img.fill_rect(Rect2i(34, y, 3, 3), Color("2a2622"))
	return img


static func _denim(rng: RandomNumberGenerator) -> Image:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	var base := Color("3e5a80")
	for y in 64:
		for x in 64:
			# Diagonal twill weave.
			var v := 0.05 if (x + y) % 4 < 2 else -0.04
			v += rng.randf_range(-0.03, 0.03)
			img.set_pixel(x, y, Color(base.r + v, base.g + v, base.b + v))
	return img


## Off-white with a green band and the word POLICIE across it.
static func _police_paint(rng: RandomNumberGenerator) -> Image:
	var img := _speckle(rng, 256, Color("e4e2d8"), 0.02, 0.02)
	var green := Color("2f6b3a")
	var band_y := int(256 * 0.55) - 14
	img.fill_rect(Rect2i(0, band_y, 256, 28), green)
	var scale := 3
	var text := "POLICIE"
	var x := (256 - text.length() * 6 * scale) / 2
	for ch in text:
		var rows: Array = GLYPHS[ch]
		for r in 7:
			for c in 5:
				if rows[r] & (16 >> c):
					img.fill_rect(Rect2i(x + c * scale, band_y + 3 + r * scale, scale, scale), Color("e4e2d8"))
		x += 6 * scale
	return img


## Emission mask for facades: LIT_CELLS x LIT_CELLS windows, about a third of them
## glowing at night. It spans more windows than the 2 x 2 facade tile (the facade maps
## it through UV2), so the lit pattern neither repeats every second bay nor lights most windows.
const LIT_WINDOW_SHARE := 0.35
const LIT_CELLS := 8


## Window (cx, cy) of the lit mask, in pixels.
static func lit_window(cx: int, cy: int) -> Rect2i:
	var cell := FACADE_SIZE / LIT_CELLS
	var origin := Vector2i(cx * cell, cy * cell)
	return Rect2i(origin + FACADE_WINDOW_RECT.position * cell / FACADE_CELL, FACADE_WINDOW_RECT.size * cell / FACADE_CELL)


static func _panel_facade_lit(rng: RandomNumberGenerator) -> Image:
	var img := Image.create(FACADE_SIZE, FACADE_SIZE, false, Image.FORMAT_RGB8)
	img.fill(Color.BLACK)
	for cy in LIT_CELLS:
		for cx in LIT_CELLS:
			if rng.randf() < LIT_WINDOW_SHARE:
				img.fill_rect(lit_window(cx, cy), Color("ffd27a").darkened(rng.randf_range(0.0, 0.35)))
	return img


## 5x7 digits and the dash for number plates, in the GLYPHS format.
const PLATE_GLYPHS := {
	"0": [14, 17, 19, 21, 25, 17, 14], "1": [4, 12, 4, 4, 4, 4, 14], "2": [14, 17, 1, 2, 4, 8, 31],
	"3": [31, 2, 4, 2, 1, 17, 14], "4": [2, 6, 10, 18, 31, 2, 2], "5": [31, 16, 30, 1, 1, 17, 14],
	"6": [6, 8, 16, 30, 17, 17, 14], "7": [31, 1, 2, 4, 8, 8, 8], "8": [14, 17, 17, 14, 17, 17, 14],
	"9": [14, 17, 17, 15, 1, 2, 12], "-": [0, 0, 0, 31, 0, 0, 0],
}
const PLATE_SIZE := Vector2i(128, 32)


## A period plate, 4:1: white "ABC 12-34" on black inside a thin white border.
static func _number_plate(rng: RandomNumberGenerator) -> Image:
	var ink := Color("e8e6dc")
	var img := Image.create(PLATE_SIZE.x, PLATE_SIZE.y, false, Image.FORMAT_RGB8)
	img.fill(ink)
	img.fill_rect(Rect2i(2, 2, PLATE_SIZE.x - 4, PLATE_SIZE.y - 4), Color("181818"))
	var letters: Array = GLYPHS.keys()
	var text := ""
	for i in 3:
		text += letters[rng.randi() % letters.size()]
	text += " %02d-%02d" % [rng.randi_range(10, 99), rng.randi_range(0, 99)]
	var scale := 2
	var advance := 6 * scale
	var x := (PLATE_SIZE.x - text.length() * advance + scale) / 2
	var y := (PLATE_SIZE.y - 7 * scale) / 2
	for ch in text:
		if ch == " ":
			x += advance
			continue
		var rows: Array = GLYPHS[ch] if GLYPHS.has(ch) else PLATE_GLYPHS[ch]
		for r in 7:
			for c in 5:
				if rows[r] & (16 >> c):
					img.fill_rect(Rect2i(x + c * scale, y + r * scale, scale, scale), ink)
		x += advance
	return img


## A tuft of blades rising from the bottom edge on a clear background, for crossed grass cards.
static func _grass_tuft(rng: RandomNumberGenerator) -> Image:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(Color("4e6b32"), 0.0))
	for i in 70:
		var root := Vector2(rng.randf_range(24, 104), size - 1)
		var height := rng.randf_range(0.45, 0.95) * size
		var lean := rng.randf_range(-0.45, 0.45) * height
		var base := Color("3f5a28").lerp(Color("6d7f3a"), rng.randf())
		var steps := int(height)
		for k in steps:
			var t := float(k) / steps
			# Blades bend more towards the tip, and dry out to straw there.
			var at := root + Vector2(lean * t * t, -height * t)
			var tone := base.darkened(0.35 * (1.0 - t)).lerp(Color("a89a5a"), 0.35 * t * t)
			var half := 1.6 * (1.0 - t)
			for w in range(-ceili(half), ceili(half) + 1):
				var px := Vector2i(roundi(at.x + w), roundi(at.y))
				if px.x >= 0 and px.y >= 0 and px.x < size and px.y < size:
					img.set_pixelv(px, tone)
	return img


## Atlas of flat ground stains in 128 px quadrants: puddle (top left), oil (top right),
## asphalt cracks (bottom left) and a tarred asphalt patch (bottom right).
## Clear pixels keep their quadrant's colour so mipmaps don't fringe the edges.
static func _ground_decals(rng: RandomNumberGenerator) -> Image:
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var edge := _value_noise(rng, 128, 8)
	var puddle := Color("23272b")
	var oil := Color("15120f")
	for y in 128:
		for x in 128:
			var r := Vector2(x - 63.5, y - 63.5).length() / 60.0 + (edge[y * 128 + x] - 0.5) * 0.55
			img.set_pixel(x, y, Color(puddle, clampf((1.0 - r) * 5.0, 0.0, 1.0)))
			var o := Vector2(x - 63.5, (y - 63.5) * 1.3).length() / 56.0 + (edge[x * 128 + y] - 0.5) * 0.7
			img.set_pixel(128 + x, y, Color(oil, clampf((1.0 - o) * 3.0, 0.0, 0.92)))
	var crack := Color("16161a")
	img.fill_rect(Rect2i(0, 128, 128, 128), Color(crack, 0.0))
	for branch in 9:
		var at := Vector2(64, 192) + Vector2(rng.randf_range(-24, 24), rng.randf_range(-24, 24))
		var dir := Vector2.from_angle(rng.randf() * TAU)
		var width := 3 if branch < 3 else 2
		for step in 150:
			dir = dir.rotated(rng.randf_range(-0.45, 0.45)).normalized()
			at += dir
			if at.x < 3 or at.y < 131 or at.x > 124 or at.y > 252:
				break
			img.fill_rect(Rect2i(Vector2i(at), Vector2i(width, width)), Color(crack, 0.75))
	var patch := Color("2c2c2e")
	var seam := Color("141416")
	for y in 128:
		for x in 128:
			# Squarish with a ragged edge, as patches are cut and filled by hand.
			var d := maxf(absf(x - 63.5), absf(y - 63.5)) / 58.0 + (edge[y * 128 + (x + 64) % 128] - 0.5) * 0.12
			var tone := patch.lightened(rng.randf_range(-0.04, 0.04))
			if d > 0.92:
				tone = seam
			img.set_pixel(128 + x, 128 + y, Color(tone, 1.0 if d <= 1.0 else 0.0))
	return img


## Litter atlas: 4 x 4 cells of 32 px, each one item on a clear background:
## crumpled paper, cigarette packs, drink cans and torn newspaper.
static func _litter(rng: RandomNumberGenerator) -> Image:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(Color("8a8478"), 0.0))
	for cell in 16:
		var origin := Vector2i(cell % 4, cell / 4) * 32
		match cell % 4:
			0:
				var paper := Color("dcd8cc").darkened(rng.randf_range(0.0, 0.25))
				for i in 40:
					var p := Vector2(16, 16) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0, 8)
					img.fill_rect(Rect2i(origin + Vector2i(p), Vector2i(3, 3)), paper.darkened(rng.randf_range(0.0, 0.2)))
			1:
				var pack: Color = [Color("b8342a"), Color("2f5fa8"), Color("e0ddd2")][rng.randi() % 3]
				img.fill_rect(Rect2i(origin + Vector2i(9, 6), Vector2i(14, 20)), pack)
				img.fill_rect(Rect2i(origin + Vector2i(9, 6), Vector2i(14, 6)), Color("e8e4da"))
			2:
				var can: Color = [Color("b0b4b8"), Color("a8322a"), Color("3f7a4a")][rng.randi() % 3]
				img.fill_rect(Rect2i(origin + Vector2i(8, 11), Vector2i(17, 9)), can)
				img.fill_rect(Rect2i(origin + Vector2i(8, 11), Vector2i(2, 9)), Color("c8ccd0"))
				img.fill_rect(Rect2i(origin + Vector2i(10, 13), Vector2i(13, 2)), can.lightened(0.3))
			3:
				var sheet := Color("b8b4a8")
				img.fill_rect(Rect2i(origin + Vector2i(4, 7), Vector2i(24, 18)), sheet)
				for row in range(10, 24, 3):
					img.fill_rect(Rect2i(origin + Vector2i(6, row), Vector2i(rng.randi_range(10, 20), 1)), Color("6a665e"))
	return img


## A path worn into a lawn, tiling along V: bare earth in the middle, grass
## creeping in from ragged edges at U = 0 and 1.
static func _worn_path(rng: RandomNumberGenerator) -> Image:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := _value_noise(rng, size, 8)
	var earth := Color("6a5a42")
	for y in size:
		for x in size:
			var across := absf(x - 63.5) / 63.5 + (noise[y * size + x] - 0.5) * 0.6
			var tone := earth.lightened(rng.randf_range(-0.08, 0.08)).lerp(Color("4e6b32"), clampf(across - 0.4, 0.0, 1.0))
			img.set_pixel(x, y, Color(tone, clampf((1.0 - across) * 2.5, 0.0, 0.95)))
	return img


## White at the centre fading smoothly to black at the rim, with a broad core so the
## pool reads as lit ground rather than a hot spot: added under street lamps at night.
static func _light_pool() -> Image:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var r := clampf(Vector2(x - 63.5, y - 63.5).length() / 63.5, 0.0, 1.0)
			var v := (1.0 - r * r) * (1.0 - r * r)
			img.set_pixel(x, y, Color(v, v, v))
	return img


## Overlapping bills on a poster column: paper in faded colours, each with a word in
## big letters, a few lines of small print and a torn-off corner showing older paper.
static func _posters(rng: RandomNumberGenerator) -> Image:
	var img := _speckle(rng, 256, Color("bdb6a2"), 0.04, 0.05)
	var papers: Array[Color] = [Color("e8e0c8"), Color("d8a72a"), Color("c8483a"), Color("6a8ab8"), Color("f0ece0"), Color("8ab070")]
	for i in 9:
		var size := Vector2i(rng.randi_range(70, 120), rng.randi_range(80, 130))
		var at := Vector2i(rng.randi_range(-20, 236), rng.randi_range(-10, 256 - size.y + 10))
		var paper := papers[rng.randi() % papers.size()]
		var ink := Color("1a1a1a") if paper.get_luminance() > 0.5 else Color("f2ead8")
		# Wrap around horizontally: the column's texture meets itself at the back.
		for dx: int in [0, -256, 256]:
			img.fill_rect(Rect2i(at + Vector2i(dx, 0), size), paper)
			var word := POSTER_WORDS[rng.randi() % POSTER_WORDS.size()]
			var scale := clampi((size.x - 8) / (word.length() * 6), 1, 3)
			_text(img, word, at + Vector2i(dx + 5, 8), scale, ink)
			for line in 4:
				img.fill_rect(Rect2i(at + Vector2i(dx + 6, 20 + 7 * scale + line * 7), Vector2i(size.x - 14 - (line % 2) * 20, 2)), ink.lerp(paper, 0.4))
		var tear := Vector2i(rng.randi_range(8, 24), rng.randi_range(8, 24))
		img.fill_rect(Rect2i(Vector2i(posmod(at.x + size.x - tear.x, 256), at.y + size.y - tear.y), tear), Color("cfc8b2"))
	return img


## `text` in the 5x7 glyphs at `scale` px per dot, top left at `at`, clipped to the image.
static func _text(img: Image, text: String, at: Vector2i, scale: int, ink: Color) -> void:
	var x := at.x
	for ch in text:
		var rows: Array = GLYPHS[ch]
		for r in 7:
			for c in 5:
				if rows[r] & (16 >> c):
					var dot := Rect2i(x + c * scale, at.y + r * scale, scale, scale).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
					if dot.has_area():
						img.fill_rect(dot, ink)
		x += 6 * scale


## Spray-painted tags on a clear background, one per atlas cell: slanted bubbly letters
## filled in one colour with an outline, a dropped shadow, and paint dripping off them.
static func _graffiti(rng: RandomNumberGenerator) -> Image:
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.1, 0.1, 0.1, 0.0))
	var cell := Vector2i(256 / GRAFFITI_COLUMNS, 256 / GRAFFITI_ROWS)
	var letters := GLYPHS.keys()
	for i in GRAFFITI_COLUMNS * GRAFFITI_ROWS:
		var origin := Vector2i(i % GRAFFITI_COLUMNS, i / GRAFFITI_COLUMNS) * cell
		var count := rng.randi_range(3, 4)
		var dot := float(cell.x - 26) / (count * 6)
		var slant := rng.randf_range(0.1, 0.35)
		var fill := SPRAY[rng.randi() % SPRAY.size()]
		var outline := Color("141414") if fill.get_luminance() > 0.3 else Color("f0f0f0")
		var dots: Array[Vector2] = []
		for l in count:
			var rows: Array = GLYPHS[letters[rng.randi() % letters.size()]]
			var lift := rng.randf_range(-3, 3)
			for r in 7:
				for c in 5:
					if rows[r] & (16 >> c):
						var y := 6 + lift + r * dot * 0.75
						dots.append(Vector2(8 + (l * 6 + c) * dot + (7 - r) * dot * slant * 0.75, y))
		# A dropped shadow, the outline, then the fill: a disc per letter dot each time.
		var shadow := fill.darkened(0.6)
		for pass_i in 3:
			var radius: float = [dot * 0.95, dot * 0.95, dot * 0.7][pass_i]
			var colour: Color = [shadow, outline, fill][pass_i]
			var shift := Vector2.ONE * dot * 0.45 if pass_i == 0 else Vector2.ZERO
			for d in dots:
				_disc(img, Rect2i(origin, cell), Vector2(origin) + d + shift, radius, colour)
		for drip in rng.randi_range(2, 5):
			var d: Vector2 = dots[rng.randi() % dots.size()]
			var length := rng.randi_range(4, 18)
			for k in length:
				_disc(img, Rect2i(origin, cell), Vector2(origin) + d + Vector2(0, dot * 0.6 + k), 1.0, fill)
	return img


## A filled disc of `radius` px at `centre`, clipped to `clip`.
static func _disc(img: Image, clip: Rect2i, centre: Vector2, radius: float, colour: Color) -> void:
	var box := Rect2i(Vector2i((centre - Vector2.ONE * radius).floor()), Vector2i(ceili(radius * 2.0) + 1, ceili(radius * 2.0) + 1)).intersection(clip)
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			if Vector2(x + 0.5, y + 0.5).distance_to(centre) <= radius:
				img.set_pixel(x, y, colour)


## Granite setts in staggered rows, each stone its own shade, worn rounder at the edges,
## with dark sand in the joints. 128 px holds 8 x 8 stones.
static func _cobbles(rng: RandomNumberGenerator) -> Image:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	img.fill(Color("2e2b28"))
	var stone := 16
	for row in size / stone:
		var shift := stone / 2 if row % 2 == 1 else 0
		for col in range(-1, size / stone):
			var tone := Color("5e5952").lightened(rng.randf_range(-0.12, 0.08))
			var x0 := col * stone + shift
			var y0 := row * stone
			for y in range(1, stone - 1):
				for x in range(1, stone - 1):
					# Rounded: the corners fall away and darken.
					var dx := absf(x - stone / 2.0 + 0.5) / (stone / 2.0)
					var dy := absf(y - stone / 2.0 + 0.5) / (stone / 2.0)
					var r := dx * dx + dy * dy
					if r > 1.45:
						continue
					var px := posmod(x0 + x, size)
					img.set_pixel(px, y0 + y, tone.darkened(0.15 * r + rng.randf_range(0.0, 0.05)))
	return img


## Loose grey-brown gravel: a speckled base strewn with lighter and darker pebbles.
static func _gravel(rng: RandomNumberGenerator) -> Image:
	var img := _speckle(rng, 128, Color("6e675c"), 0.1, 0.06)
	for i in 600:
		var at := Vector2(rng.randf() * 128, rng.randf() * 128)
		_disc(img, Rect2i(0, 0, 128, 128), at, rng.randf_range(0.8, 2.0), Color("8a8478").lightened(rng.randf_range(-0.3, 0.2)))
	return img


## A railway bed seen from above with the track along U (along V when `turned`): ballast
## with a wooden sleeper every quarter of the tile, right across.
static func _rail_bed(rng: RandomNumberGenerator, turned: bool) -> Image:
	var img := _speckle(rng, 128, Color("5e5850"), 0.12, 0.05)
	for k in 4:
		var x := k * 32 + 10
		var wood := Color("4a3a2c").lightened(rng.randf_range(-0.08, 0.08))
		img.fill_rect(Rect2i(x, 8, 12, 112), wood)
		img.fill_rect(Rect2i(x, 8, 12, 2), wood.darkened(0.3))
	if turned:
		img.rotate_90(CLOCKWISE)
	return img


## Pale plaster (buildings tint it with their paint through vertex colour) with one
## framed window per cell, dressed in the house's style, weathered below the sills.
static func _town_facade(rng: RandomNumberGenerator, style: int) -> Image:
	var size := TOWN_CELL * 2
	var img := _speckle(rng, size, Color("e6e0d2"), 0.025, 0.04)
	img.convert(Image.FORMAT_RGBA8)
	var trim := Color("f6f2ea")
	var shade := Color("c8c0b0")
	for cy in 2:
		for cx in 2:
			var o := Vector2i(cx * TOWN_CELL, cy * TOWN_CELL)
			var win := Rect2i(o + TOWN_WINDOW_RECT.position, TOWN_WINDOW_RECT.size)
			match style:
				0:
					# Baroque: a moulded surround with ears, a segmental cap and an apron.
					img.fill_rect(win.grow(6), trim)
					img.fill_rect(Rect2i(win.position.x - 10, win.position.y - 6, win.size.x + 20, 6), trim)
					for k in 8:
						img.fill_rect(Rect2i(win.position.x - 8 + k * 2, win.position.y - 14 + k, win.size.x + 16 - k * 4, 1), trim.darkened(0.04 * (k % 2)))
					img.fill_rect(Rect2i(win.position.x - 2, win.end.y + 8, win.size.x + 4, 14), shade)
					img.fill_rect(Rect2i(win.position.x + 2, win.end.y + 11, win.size.x - 4, 8), trim)
				1:
					# Art Nouveau: a round-headed window with a keystone and a flower panel.
					img.fill_rect(win.grow(5), trim)
					for x in range(win.position.x - 5, win.end.x + 5):
						var dx := (x - win.get_center().x) / (win.size.x / 2.0 + 5.0)
						var lift := int(sqrt(maxf(0.0, 1.0 - dx * dx)) * 14.0)
						img.fill_rect(Rect2i(x, win.position.y - 5 - lift, 1, lift), trim)
					img.fill_rect(Rect2i(win.get_center().x - 4, win.position.y - 22, 8, 10), shade)
					for petal in 5:
						var at := Vector2(win.get_center().x, win.end.y + 16) + Vector2.from_angle(TAU * petal / 5.0) * 5.0
						_disc(img, Rect2i(o, Vector2i(TOWN_CELL, TOWN_CELL)), at, 3.0, Color("b8a890"))
				_:
					# Classicist: a plain flat surround under a straight cornice.
					img.fill_rect(win.grow(4), trim)
					img.fill_rect(Rect2i(win.position.x - 8, win.position.y - 10, win.size.x + 16, 5), trim)
					img.fill_rect(Rect2i(win.position.x - 8, win.position.y - 5, win.size.x + 16, 1), shade)
			img.fill_rect(Rect2i(win.position.x - 4, win.end.y + 1, win.size.x + 8, 4), shade)
			img.fill_rect(win, Color("1c2228"))
			if rng.randf() < 0.7:
				var curtain := CURTAINS[rng.randi() % CURTAINS.size()].darkened(0.35)
				var w := int(win.size.x * rng.randf_range(0.2, 0.45))
				img.fill_rect(Rect2i(win.position, Vector2i(w, win.size.y)), curtain)
				img.fill_rect(Rect2i(win.end.x - w, win.position.y, w, win.size.y), curtain)
			# Two casements and a fanlight, in white-painted wood.
			var frame := Color("e8e4dc")
			img.fill_rect(Rect2i(win.position.x, win.position.y, win.size.x, 3), frame)
			img.fill_rect(Rect2i(win.get_center().x - 1, win.position.y, 3, win.size.y), frame)
			img.fill_rect(Rect2i(win.position.x, win.position.y + win.size.y / 3, win.size.x, 3), frame)
			if style == 1:
				# Fill the round head's corners back with plaster so the window reads arched.
				for x in range(win.position.x, win.end.x):
					var dx := (x - win.get_center().x) / (win.size.x / 2.0)
					var cut := int((1.0 - sqrt(maxf(0.0, 1.0 - dx * dx))) * 12.0)
					img.fill_rect(Rect2i(x, win.position.y, 1, cut), trim)
			# Rain has washed grime down from each sill.
			for s in 6:
				var sx := win.position.x + rng.randi_range(0, win.size.x)
				for k in rng.randi_range(6, 24):
					var px := Vector2i(sx, win.end.y + 22 + k)
					if px.y < o.y + TOWN_CELL:
						img.set_pixelv(px, img.get_pixelv(px).darkened(0.08))
	return img


## Lit mask for town facades: LIT_CELLS x LIT_CELLS windows, mapped through UV2 as the
## panel blocks' is, so neighbouring bays never light up in step.
static func _town_facade_lit(rng: RandomNumberGenerator) -> Image:
	var size := TOWN_CELL * 2
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	img.fill(Color.BLACK)
	var cell := size / LIT_CELLS
	for cy in LIT_CELLS:
		for cx in LIT_CELLS:
			if rng.randf() < LIT_WINDOW_SHARE:
				var win := Rect2i(Vector2i(cx, cy) * cell + TOWN_WINDOW_RECT.position * cell / TOWN_CELL, TOWN_WINDOW_RECT.size * cell / TOWN_CELL)
				img.fill_rect(win, Color("ffcf80").darkened(rng.randf_range(0.0, 0.4)))
	return img


## Rusticated ground-floor plaster: courses of smooth blocks with sunk joints.
static func _town_plinth(rng: RandomNumberGenerator) -> Image:
	var img := _speckle(rng, 128, Color("ddd6c6"), 0.025, 0.05)
	for row in 8:
		img.fill_rect(Rect2i(0, row * 16, 128, 3), Color("a8a090"))
		var shift := 16 if row % 2 == 1 else 0
		for k in 4:
			img.fill_rect(Rect2i(posmod(k * 32 + shift, 128), row * 16, 2, 16), Color("b4ac9c"))
	return img


## Clay roof tiles in overlapping courses, along U, falling along V; some darker
## with soot and moss.
static func _roof_tiles(rng: RandomNumberGenerator) -> Image:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	img.fill(Color("5a2e22"))
	for row in 8:
		var shift := 8 if row % 2 == 1 else 0
		for col in range(-1, 8):
			var tone := Color("9a4a30").lightened(rng.randf_range(-0.15, 0.1))
			if rng.randf() < 0.12:
				tone = tone.lerp(Color("4a5a30"), 0.4)
			for y in 14:
				for x in 14:
					# Each tile is round at its lower edge and shaded towards it.
					var dx := (x - 6.5) / 7.0
					if y > 9 and dx * dx + (y - 9) * (y - 9) / 25.0 > 1.0:
						continue
					var px := posmod(col * 16 + shift + x + 1, 128)
					img.set_pixel(px, row * 16 + y, tone.darkened(y * 0.025))
	return img


## `img` in greys around white, keeping its light and shade, so a vertex colour paints it.
static func _pale(img: Image) -> Image:
	var total := 0.0
	for y in img.get_height():
		for x in img.get_width():
			total += img.get_pixel(x, y).get_luminance()
	var mean := total / (img.get_width() * img.get_height())
	for y in img.get_height():
		for x in img.get_width():
			var v := minf(img.get_pixel(x, y).get_luminance() / mean * 0.9, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	return img


## One building name per 32 px row, in TOWN_SIGNS order: cream letters on painted boards,
## or for NEON_SIGNS, pink tubes on black so the letters alone can glow.
static func _town_signs() -> Image:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var boards: Array[Color] = [Color("2a3a5a"), Color("5a1f1f"), Color("1f1f24"), Color("2f4a3a")]
	for row in TOWN_SIGNS.size():
		var text := TOWN_SIGNS[row]
		var neon := text in NEON_SIGNS
		var band := Rect2i(0, row * 32, 256, 32)
		img.fill_rect(band, Color("0a0a0c") if neon else boards[row % boards.size()])
		var ink := Color("ff4fb0") if neon else Color("f2ead8")
		var scale := 3
		var x := (256 - text.length() * 6 * scale) / 2
		for ch in text:
			if ch != " ":
				var rows: Array = GLYPHS[ch]
				for r in 7:
					for c in 5:
						if rows[r] & (16 >> c):
							img.fill_rect(Rect2i(x + c * scale, band.position.y + 5 + r * scale, scale, scale), ink)
			x += 6 * scale
		if not neon:
			img.fill_rect(Rect2i(0, band.position.y, 256, 2), Color("c8b070"))
			img.fill_rect(Rect2i(0, band.end.y - 2, 256, 2), Color("c8b070"))
	return img


## Corrugated sheet steel with ribs along V, pale so buildings tint it, streaked with
## rust running down from the fixings and dirt splashed up from the ground.
static func _corrugated(rng: RandomNumberGenerator, height: int) -> Image:
	var size := 128
	var img := Image.create(size, height, false, Image.FORMAT_RGB8)
	var noise := _value_noise(rng, size, 8)
	for y in height:
		for x in size:
			var rib := 0.5 + 0.5 * sin(TAU * x / 8.0)
			var v := 0.62 + 0.22 * rib + (noise[(y % size) * size + x] - 0.5) * 0.12
			img.set_pixel(x, y, Color(v, v, v))
	for streak in 14:
		var sx := rng.randi_range(0, size - 1)
		var start := rng.randi_range(0, height / 2)
		var length := rng.randi_range(20, 90)
		for k in length:
			var y := posmod(start + k, height)
			var fade := 1.0 - float(k) / length
			for w in 2:
				var px := Vector2i(posmod(sx + w, size), y)
				img.set_pixelv(px, img.get_pixelv(px).lerp(Color("7a4024"), 0.45 * fade))
	for x in size:
		for y in range(height - rng.randi_range(4, 14), height):
			img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.25))
	return img


## Off-white road paint, 2 m along a line per tile: the alpha wears through in patches and pits
## (an alpha-scissor cut), and tyres have greyed it.
static func _road_paint(rng: RandomNumberGenerator) -> Image:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := _value_noise(rng, size, 6)
	for y in size:
		for x in size:
			var n := noise[y * size + x]
			var v := 0.82 + (n - 0.5) * 0.12 + rng.randf_range(-0.04, 0.04)
			var worn := n < 0.12 or rng.randf() < 0.02
			img.set_pixel(x, y, Color(v, v, v * 0.97, 0.0 if worn else 1.0))
	return img


## Wall textures that meet the ground (TownBuilder.grounded_box) are this tall, 8 m at its UVs, so a
## wall's ground grime never comes round again up a building of two storeys.
const WALL_TEX_HEIGHT := 256

## Light painted render, 4 m wide when tiled at quarter-metre UVs (white: the vertex colour paints
## it): blotchy, rain streaks running down from the top, grime splashed up the bottom.
static func _render_grime(rng: RandomNumberGenerator) -> Image:
	var size := 128
	var height := WALL_TEX_HEIGHT
	var img := Image.create(size, height, false, Image.FORMAT_RGB8)
	var noise := _value_noise(rng, size, 6)
	for y in height:
		for x in size:
			var v := 0.86 + (noise[(y % size) * size + x] - 0.5) * 0.14 + rng.randf_range(-0.03, 0.03)
			img.set_pixel(x, y, Color(v, v, v))
	for streak in 22:
		var sx := rng.randi_range(0, size - 1)
		var length := rng.randi_range(12, 70)
		var width := rng.randi_range(1, 3)
		for k in length:
			var fade := (1.0 - float(k) / length) * 0.22
			for w in width:
				var px := Vector2i(posmod(sx + w, size), k)
				img.set_pixelv(px, img.get_pixelv(px).darkened(fade))
	# The bottom 0.6 m: splashed dirt, thickest at the ground.
	var band := 20
	for x in size:
		var reach := band + rng.randi_range(-5, 5)
		for k in reach:
			var y := height - 1 - k
			var amount := pow(1.0 - float(k) / reach, 1.5) * 0.45 + rng.randf_range(-0.04, 0.04)
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(Color("4a4238"), clampf(amount, 0.0, 1.0)))
	return img


## Bare concrete blocks, 0.4 by 0.2 m with recessed mortar joints, stains near the bottom.
static func _block_wall(rng: RandomNumberGenerator) -> Image:
	var size := 128
	var height := WALL_TEX_HEIGHT
	var img := Image.create(size, height, false, Image.FORMAT_RGB8)
	var noise := _value_noise(rng, size, 8)
	var bw := 12.8
	var bh := 6.4
	for y in height:
		var row := floori(y / bh)
		var shift := bw / 2.0 if row % 2 == 1 else 0.0
		for x in size:
			var v := 0.74 + (noise[(y % size) * size + x] - 0.5) * 0.12 + rng.randf_range(-0.05, 0.05)
			var in_x := fposmod(x + shift, bw)
			var in_y := fposmod(y, bh)
			if in_x < 1.0 or in_y < 1.0:
				v = 0.5
			img.set_pixel(x, y, Color(v, v, v * 0.98))
	for x in size:
		for k in rng.randi_range(6, 16):
			var y := height - 1 - k
			img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.2 * (1.0 - k / 16.0)))
	return img


## One diamond of chain-link wire on a clear background, tiled across a fence panel.
static func _chain_link() -> Image:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(Color("8a8e88"), 0.0))
	for i in size:
		for w in 3:
			img.set_pixel(posmod(i + w - 1, size), i, Color("9a9e98"))
			img.set_pixel(posmod(size - 1 - i + w - 1, size), i, Color("8a8e88"))
	return img


## Today's facade tile, like town_facade 2 bays x 2 floors of TOWN_CELL px: smooth pale render
## (buildings tint it through vertex colour) with one wide window per cell in a dark frame.
## Its windows cover the town lit mask's, so town_facade_lit lights them at night.
const MODERN_WINDOW_RECT := Rect2i(14, 20, 100, 84)
## Lettering on today's shops and businesses, one per 32 px row of the modern_signs atlas, top down.
const MODERN_SIGNS: Array[String] = [
	"CAFE", "PIZZA", "MARKET", "BAKERY", "KEBAB", "PHARMACY", "BARBER", "FLOWERS",
	"BOOKS", "STUDIO", "MOTEL", "VACANCY", "CAR WASH", "AUTO REPAIR", "SCRAP METAL", "CAR SALES",
	"BUS STOP",
]
## Rows of MODERN_SIGNS that are shop fronts, for a block to pick from.
const MODERN_SHOP_SIGNS := 10
## Letters the period GLYPHS lack. Kept apart: graffiti draws from GLYPHS, and a new letter there
## would change every tag already painted.
const MODERN_GLYPHS := {"W": [17, 17, 17, 21, 21, 21, 10], "G": [14, 17, 16, 23, 17, 17, 15]}
## Door numbers 1 to DOOR_NUMBERS, DOOR_NUMBER_COLUMNS to a row of the door_numbers atlas.
const DOOR_NUMBERS := 32
const DOOR_NUMBER_COLUMNS := 8


static func _modern_facade(rng: RandomNumberGenerator) -> Image:
	var size := TOWN_CELL * 2
	var img := _speckle(rng, size, Color("eeebe4"), 0.012, 0.02)
	img.convert(Image.FORMAT_RGBA8)
	var frame := Color("3a3d40")
	for cy in 2:
		for cx in 2:
			var o := Vector2i(cx * TOWN_CELL, cy * TOWN_CELL)
			var win := Rect2i(o + MODERN_WINDOW_RECT.position, MODERN_WINDOW_RECT.size)
			# A slim render reveal round the opening, then glass with the sky caught in its top.
			img.fill_rect(win.grow(3), Color("d8d4cc"))
			img.fill_rect(win, Color("26303a"))
			img.fill_rect(Rect2i(win.position, Vector2i(win.size.x, win.size.y / 3)), Color("3e5060"))
			if rng.randf() < 0.5:
				var blind := int(win.size.y * rng.randf_range(0.1, 0.5))
				img.fill_rect(Rect2i(win.position, Vector2i(win.size.x, blind)), Color("b8b2a6").darkened(rng.randf_range(0.0, 0.25)))
			img.fill_rect(Rect2i(win.position, Vector2i(win.size.x, 4)), frame)
			img.fill_rect(Rect2i(win.position.x, win.end.y - 4, win.size.x, 4), frame)
			img.fill_rect(Rect2i(win.position.x, win.position.y, 4, win.size.y), frame)
			img.fill_rect(Rect2i(win.end.x - 4, win.position.y, 4, win.size.y), frame)
			img.fill_rect(Rect2i(win.get_center().x - 2, win.position.y, 4, win.size.y), frame)
			# A metal sill, and a faint floor joint across the cell's foot.
			img.fill_rect(Rect2i(win.position.x - 4, win.end.y, win.size.x + 8, 3), Color("9aa0a4"))
			img.fill_rect(Rect2i(o.x, o.y + TOWN_CELL - 2, TOWN_CELL, 1), Color("d4d0c8"))
	return img


static func _modern_signs() -> Image:
	var img := Image.create(256, MODERN_SIGNS.size() * 32, false, Image.FORMAT_RGB8)
	var boards: Array[Color] = [Color("1e2a3a"), Color("6a1e22"), Color("1c1c1e"), Color("1f4a3c"), Color("f0ece4")]
	var glyphs := GLYPHS.merged(MODERN_GLYPHS)
	for row in MODERN_SIGNS.size():
		var text := MODERN_SIGNS[row]
		var board := boards[row % boards.size()]
		var band := Rect2i(0, row * 32, 256, 32)
		img.fill_rect(band, board)
		var ink := Color("1c1c1e") if board.get_luminance() > 0.5 else Color("f4f2ec")
		var scale := mini(3, 250 / (text.length() * 6))
		var x := (256 - text.length() * 6 * scale) / 2
		for ch in text:
			if ch != " ":
				var rows: Array = glyphs[ch]
				for r in 7:
					for c in 5:
						if rows[r] & (16 >> c):
							img.fill_rect(Rect2i(x + c * scale, band.position.y + 16 - 7 * scale / 2 + r * scale, scale, scale), ink)
			x += 6 * scale
	return img


static func _door_numbers() -> Image:
	var cell := 32
	var rows := DOOR_NUMBERS / DOOR_NUMBER_COLUMNS
	var img := Image.create(cell * DOOR_NUMBER_COLUMNS, cell * rows, false, Image.FORMAT_RGB8)
	img.fill(Color("e8e2d0"))
	for n in DOOR_NUMBERS:
		var o := Vector2i(n % DOOR_NUMBER_COLUMNS, n / DOOR_NUMBER_COLUMNS) * cell
		img.fill_rect(Rect2i(o, Vector2i(cell, 2)), Color("6a5a40"))
		img.fill_rect(Rect2i(o, Vector2i(2, cell)), Color("6a5a40"))
		var text := str(n + 1)
		var x := o.x + (cell - text.length() * 6 * 2 + 2) / 2
		for ch in text:
			var glyph: Array = PLATE_GLYPHS[ch]
			for r in 7:
				for c in 5:
					if glyph[r] & (16 >> c):
						img.fill_rect(Rect2i(x + c * 2, o.y + 9 + r * 2, 2, 2), Color("1c1a18"))
			x += 12
	return img
