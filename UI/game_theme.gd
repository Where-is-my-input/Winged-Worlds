class_name GameTheme
## The look of the menus made in code: white on black, like the two worlds.


static func build() -> Theme:
	var palette := WimiUiPalette.new()
	palette.background = Color.BLACK
	palette.panel = Color(0.07, 0.07, 0.08)
	palette.row = Color(0.16, 0.16, 0.18)
	palette.row_hover = Color(0.26, 0.26, 0.29)
	palette.border = Color.WHITE
	palette.accent = Color.WHITE
	palette.accent_text = Color.BLACK
	return WimiThemeBuilder.build(palette)
