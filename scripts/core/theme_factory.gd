class_name ThemeFactory
extends RefCounted
## Construye el tema visual "Estilo 2 — Cómic Oscuro / Grabado" (estética tinta y pergamino).
## Placas y marcos grabados con trazo carbón nítido, sombras sólidas sin difuminado,
## esquinas biseladas sobrias y alto contraste en reportes, alertas, comercio y foro.

const INK_HARD := Color("#0B0807")
const INK_EDGE := Color("#3E342B")       # Filo interior tenue de hierro/pergamino apagado
const INK_SHADOW := Color(0.02, 0.015, 0.015, 0.94)
const PANEL_BG := Color("#1E1916")       # Pizarra tinta principal
const CARD_BG := Color("#28211C")        # Placa grabada elevada
const CARD_HOVER := Color("#342B24")     # Realce sobrio sin brillo
const INSET_BG := Color("#161310")       # Hoja de informe / pergamino oscuro de lectura
const PARCHMENT_TEXT := Color("#ECE2CE") # Pergamino claro de alto contraste


static func create_engraved_theme(compact_mobile: bool = false) -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 14 if compact_mobile else 16

	var pad_x := 8 if compact_mobile else 11
	var pad_y := 7 if compact_mobile else 9

	# Panel base: placa grabada en tinta pesada con peso inferior/derecho y sombra sólida
	var panel_sb := make_card_style(PANEL_BG, INK_HARD, 2, 2, 4, pad_x, pad_y)
	theme.set_stylebox("panel", "PanelContainer", panel_sb)
	theme.set_stylebox("panel", "Panel", panel_sb)

	# Botones estilo placa metálica/pergamino sellado a tinta
	var btn_pad_x := 10 if compact_mobile else 13
	var btn_pad_y := 8 if compact_mobile else 9
	var btn_normal := make_button_style(CARD_BG, INK_HARD, 2, 3, btn_pad_x, btn_pad_y)
	var btn_hover := make_button_style(CARD_HOVER, GameData.COLOR_AMBER.darkened(0.08), 2, 3, btn_pad_x, btn_pad_y)
	var btn_pressed := make_button_style(INSET_BG, GameData.COLOR_AMBER, 2, 1, btn_pad_x, btn_pad_y)
	var btn_disabled := make_button_style(Color("#191513"), Color("#2B241F"), 2, 0, btn_pad_x, btn_pad_y)

	theme.set_stylebox("normal", "Button", btn_normal)
	theme.set_stylebox("hover", "Button", btn_hover)
	theme.set_stylebox("pressed", "Button", btn_pressed)
	theme.set_stylebox("disabled", "Button", btn_disabled)
	theme.set_stylebox("focus", "Button", btn_hover)

	theme.set_color("font_color", "Button", PARCHMENT_TEXT)
	theme.set_color("font_hover_color", "Button", PARCHMENT_TEXT)
	theme.set_color("font_pressed_color", "Button", GameData.COLOR_AMBER)
	theme.set_color("font_disabled_color", "Button", Color("#6B6156"))

	# Textos: contraste alto y constante sobre fondos oscuros limpios
	theme.set_color("font_color", "Label", PARCHMENT_TEXT)
	theme.set_color("default_color", "RichTextLabel", PARCHMENT_TEXT)
	theme.set_constant("line_spacing", "Label", 3)

	# TextEdit y LineEdit: hojas de informe / foro táctico sin ruido visual
	var input_sb := make_parchment_inset_style(GameData.COLOR_STONE)
	var input_focus := make_parchment_inset_style(GameData.COLOR_AMBER)
	theme.set_stylebox("normal", "TextEdit", input_sb)
	theme.set_stylebox("read_only", "TextEdit", input_sb)
	theme.set_stylebox("focus", "TextEdit", input_focus)
	theme.set_color("font_color", "TextEdit", PARCHMENT_TEXT)
	theme.set_color("font_readonly_color", "TextEdit", PARCHMENT_TEXT)
	theme.set_color("font_placeholder_color", "TextEdit", Color("#8A7E6D"))

	theme.set_stylebox("normal", "LineEdit", input_sb)
	theme.set_stylebox("focus", "LineEdit", input_focus)
	theme.set_color("font_color", "LineEdit", PARCHMENT_TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", Color("#8A7E6D"))

	# TabContainer (pestañas grabadas con filete superior ámbar en la activa)
	var tab_panel := make_card_style(PANEL_BG, INK_HARD, 2, 2, 4, 10, 10)
	var tab_sel := make_card_style(CARD_BG, INK_HARD, 2, 2, 0, 14, 9)
	tab_sel.border_color = GameData.COLOR_AMBER.darkened(0.05)
	tab_sel.border_width_top = 3
	tab_sel.border_width_bottom = 0
	tab_sel.border_width_left = 2
	tab_sel.border_width_right = 2

	var tab_unsel := make_card_style(INSET_BG, INK_HARD, 2, 2, 0, 13, 8)
	tab_unsel.border_width_bottom = 2
	var tab_hov := make_card_style(CARD_HOVER, GameData.COLOR_AMBER.darkened(0.25), 2, 2, 0, 13, 8)

	theme.set_stylebox("panel", "TabContainer", tab_panel)
	theme.set_stylebox("tab_selected", "TabContainer", tab_sel)
	theme.set_stylebox("tab_unselected", "TabContainer", tab_unsel)
	theme.set_stylebox("tab_hovered", "TabContainer", tab_hov)
	theme.set_color("font_selected_color", "TabContainer", GameData.COLOR_AMBER)
	theme.set_color("font_unselected_color", "TabContainer", GameData.COLOR_MUTED)
	theme.set_color("font_hovered_color", "TabContainer", PARCHMENT_TEXT)
	theme.set_font_size("font_size", "TabContainer", 14 if compact_mobile else 15)

	# OptionButton y PopupMenu
	theme.set_stylebox("normal", "OptionButton", btn_normal)
	theme.set_stylebox("hover", "OptionButton", btn_hover)
	theme.set_stylebox("pressed", "OptionButton", btn_pressed)
	theme.set_stylebox("disabled", "OptionButton", btn_disabled)
	theme.set_color("font_color", "OptionButton", PARCHMENT_TEXT)

	var popup_sb := make_card_style(PANEL_BG, GameData.COLOR_AMBER.darkened(0.22), 2, 2, 4, 6, 6)
	var popup_hover := make_card_style(CARD_HOVER, GameData.COLOR_AMBER, 1, 2, 0, 8, 5)
	theme.set_stylebox("panel", "PopupMenu", popup_sb)
	theme.set_stylebox("hover", "PopupMenu", popup_hover)
	theme.set_color("font_color", "PopupMenu", PARCHMENT_TEXT)
	theme.set_color("font_hover_color", "PopupMenu", GameData.COLOR_AMBER)
	theme.set_constant("v_separation", "PopupMenu", 6)

	# Barras de desplazamiento grabadas (nítidas, sin brillo)
	var scroll_track := StyleBoxFlat.new()
	scroll_track.bg_color = INSET_BG
	scroll_track.border_color = INK_HARD
	scroll_track.set_border_width_all(1)
	scroll_track.set_corner_radius_all(2)
	scroll_track.content_margin_left = 4
	scroll_track.content_margin_right = 4
	scroll_track.content_margin_top = 4
	scroll_track.content_margin_bottom = 4

	var grabber := StyleBoxFlat.new()
	grabber.bg_color = Color("#54473B")
	grabber.border_color = INK_HARD
	grabber.set_border_width_all(1)
	grabber.set_corner_radius_all(2)

	var grabber_hl := StyleBoxFlat.new()
	grabber_hl.bg_color = GameData.COLOR_AMBER.darkened(0.18)
	grabber_hl.border_color = INK_HARD
	grabber_hl.set_border_width_all(1)
	grabber_hl.set_corner_radius_all(2)

	var grabber_pr := StyleBoxFlat.new()
	grabber_pr.bg_color = GameData.COLOR_AMBER
	grabber_pr.border_color = INK_HARD
	grabber_pr.set_border_width_all(1)
	grabber_pr.set_corner_radius_all(2)

	for sb_type in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", sb_type, scroll_track)
		theme.set_stylebox("grabber", sb_type, grabber)
		theme.set_stylebox("grabber_highlight", sb_type, grabber_hl)
		theme.set_stylebox("grabber_pressed", sb_type, grabber_pr)

	# Separadores grabados en tinta y pergamino apagado
	var sep_sb := StyleBoxFlat.new()
	sep_sb.bg_color = INK_EDGE
	sep_sb.content_margin_top = 1
	sep_sb.content_margin_bottom = 1
	theme.set_stylebox("separator", "HSeparator", sep_sb)
	theme.set_stylebox("separator", "VSeparator", sep_sb)

	return theme


static func make_card_style(
	bg_color: Color,
	border_color: Color,
	border_px: int = 2,
	radius: int = 2,
	shadow_px: int = 3,
	margin_x: int = 10,
	margin_y: int = 8
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	# Bordes asimétricos de tinta pesada (más gruesos en base/derecha como placa estampada)
	sb.border_width_left = border_px
	sb.border_width_top = border_px
	sb.border_width_right = border_px + (1 if shadow_px > 0 else 0)
	sb.border_width_bottom = border_px + (1 if shadow_px > 0 else 0)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin_x
	sb.content_margin_right = margin_x
	sb.content_margin_top = margin_y
	sb.content_margin_bottom = margin_y
	if shadow_px > 0:
		# Sombra sólida nítida (shadow_size = 0) sin halo ni difuminado
		sb.shadow_color = INK_SHADOW
		sb.shadow_size = 0
		sb.shadow_offset = Vector2(shadow_px, shadow_px)
	return sb


static func make_parchment_inset_style(accent_border: Color = GameData.COLOR_STONE) -> StyleBoxFlat:
	## Hoja hundida de pergamino oscuro con filete lateral de acento sobrio para informes, alertas y foro.
	var sb := StyleBoxFlat.new()
	sb.bg_color = INSET_BG
	sb.border_color = accent_border.darkened(0.20)
	sb.border_width_left = 4
	sb.border_width_top = 1
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func make_pill_style(accent_border: Color = INK_HARD) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = INSET_BG
	sb.border_color = accent_border
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


static func make_button_style(
	bg_color: Color,
	border_color: Color,
	border_px: int = 2,
	shadow_px: int = 3,
	margin_x: int = 12,
	margin_y: int = 8
) -> StyleBoxFlat:
	return make_card_style(bg_color, border_color, border_px, 2, shadow_px, margin_x, margin_y)


static func style_accent_button(btn: Button, accent_bg: Color, border_color: Color = INK_HARD) -> void:
	btn.add_theme_stylebox_override("normal", make_button_style(accent_bg, border_color, 2, 3))
	btn.add_theme_stylebox_override("hover", make_button_style(accent_bg.lightened(0.11), GameData.COLOR_PARCHMENT, 2, 3))
	btn.add_theme_stylebox_override("pressed", make_button_style(accent_bg.darkened(0.22), GameData.COLOR_AMBER, 2, 1))
	btn.add_theme_stylebox_override("disabled", make_button_style(Color("#191513"), Color("#2B241F"), 2, 0))
	btn.add_theme_color_override("font_color", PARCHMENT_TEXT)
	btn.add_theme_color_override("font_disabled_color", Color("#6B6156"))
