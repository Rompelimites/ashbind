class_name ClanBannerPreview
extends Control
## Vista previa en vivo del estandarte personalizado de Clan (Estilo 2 grabado).
## Dibuja la forma/fondo (color primario), borde grabado (color secundario) y símbolo central.

var banner_config: Dictionary = GameData.normalize_banner_config({})
var _tex_cache: Dictionary = {}


func _ready() -> void:
	custom_minimum_size = Vector2(56, 56)


func set_banner_config(cfg: Dictionary) -> void:
	banner_config = GameData.normalize_banner_config(cfg)
	queue_redraw()


func _load_symbol_tex(sym_id: String) -> Texture2D:
	var bd := GameData.get_clan_banner(sym_id)
	var path := str(bd.get("icon_path", ""))
	if path == "":
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var t: Texture2D = load(path)
		_tex_cache[path] = t
		return t
	return null


func _build_shape_polygon(shape: String, rect: Rect2) -> PackedVector2Array:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var w := rect.size.x
	var h := rect.size.y
	var cx := x0 + w * 0.5
	var cy := y0 + h * 0.5
	match shape:
		"pennant":
			return PackedVector2Array([
				Vector2(x0 + w * 0.14, y0 + h * 0.06),
				Vector2(x0 + w * 0.86, y0 + h * 0.06),
				Vector2(x0 + w * 0.86, y0 + h * 0.94),
				Vector2(cx, y0 + h * 0.76),
				Vector2(x0 + w * 0.14, y0 + h * 0.94),
			])
		"diamond":
			return PackedVector2Array([
				Vector2(cx, y0 + h * 0.04),
				Vector2(x0 + w * 0.94, cy),
				Vector2(cx, y0 + h * 0.96),
				Vector2(x0 + w * 0.06, cy),
			])
		"crest":
			return PackedVector2Array([
				Vector2(x0 + w * 0.12, y0 + h * 0.10),
				Vector2(cx, y0 + h * 0.04),
				Vector2(x0 + w * 0.88, y0 + h * 0.10),
				Vector2(x0 + w * 0.92, y0 + h * 0.52),
				Vector2(x0 + w * 0.74, y0 + h * 0.82),
				Vector2(cx, y0 + h * 0.96),
				Vector2(x0 + w * 0.26, y0 + h * 0.82),
				Vector2(x0 + w * 0.08, y0 + h * 0.52),
			])
		"hexagon":
			return PackedVector2Array([
				Vector2(cx, y0 + h * 0.05),
				Vector2(x0 + w * 0.90, y0 + h * 0.27),
				Vector2(x0 + w * 0.90, y0 + h * 0.73),
				Vector2(cx, y0 + h * 0.95),
				Vector2(x0 + w * 0.10, y0 + h * 0.73),
				Vector2(x0 + w * 0.10, y0 + h * 0.27),
			])
		_:
			# "shield" (Escudo Clásico)
			return PackedVector2Array([
				Vector2(x0 + w * 0.10, y0 + h * 0.08),
				Vector2(x0 + w * 0.90, y0 + h * 0.08),
				Vector2(x0 + w * 0.88, y0 + h * 0.58),
				Vector2(cx, y0 + h * 0.95),
				Vector2(x0 + w * 0.12, y0 + h * 0.58),
			])


func _draw() -> void:
	var sz := size
	if sz.x < 8.0 or sz.y < 8.0:
		return
	var pad := 3.0
	var rect := Rect2(Vector2(pad, pad), sz - Vector2(pad * 2.0, pad * 2.0))
	var shape := str(banner_config.get("banner_shape", "shield"))
	var p_col := Color.html(str(banner_config.get("primary_color", "#234C52")))
	var s_col := Color.html(str(banner_config.get("secondary_color", "#C99A3B")))

	var poly := _build_shape_polygon(shape, rect)
	var shadow_poly := PackedVector2Array()
	for pt in poly:
		shadow_poly.append(pt + Vector2(2.0, 2.5))

	# Sombra sólida de tinta (Estilo 2)
	draw_colored_polygon(shadow_poly, Color(0.04, 0.03, 0.03, 0.85))
	# Relleno primario
	draw_colored_polygon(poly, p_col)

	# Doble trazo de borde: tinta exterior + borde grabado en color secundario
	var closed := poly.duplicate()
	closed.append(poly[0])
	draw_polyline(closed, Color("#0C0908"), 3.2, true)
	draw_polyline(closed, s_col, 1.8, true)

	# Símbolo central
	var tex := _load_symbol_tex(str(banner_config.get("banner_symbol", "banner_nexus")))
	if tex != null:
		var icon_w := minf(rect.size.x, rect.size.y) * 0.54
		var icon_pos := rect.position + (rect.size - Vector2(icon_w, icon_w)) * 0.5 - Vector2(0.0, rect.size.y * 0.04)
		var is_svg := str(GameData.get_clan_banner(str(banner_config.get("banner_symbol", "banner_nexus"))).get("icon_path", "")).ends_with(".svg")
		var tint := s_col.lightened(0.18) if is_svg else Color(1, 1, 1, 0.96)
		draw_texture_rect(tex, Rect2(icon_pos, Vector2(icon_w, icon_w)), false, tint)
