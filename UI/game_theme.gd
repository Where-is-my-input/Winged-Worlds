class_name GameTheme
## The look of every menu: dark stone panels with square corners, gold for
## what is chosen.


static func build() -> Theme:
	var palette := WimiUiPalette.new()
	palette.background = Color("0d0a1a")
	palette.panel = Color("1d1730")
	palette.row = Color("3a305a")
	palette.row_hover = Color("52477a")
	palette.field = Color("120e24")
	palette.border = Color("7a6aa8")
	palette.accent = Color("ffd257")
	palette.accent_text = Color("1c0f14")
	palette.text = Color("f6f2fc")
	palette.text_muted = Color("b7b2cc")
	palette.text_disabled = Color("7d77a0")
	palette.corner_radius = 0
	palette.row_border_width = 2
	return WimiThemeBuilder.build(palette)
