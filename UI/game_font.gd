class_name GameFont
## The pixel font of every text (Fusion Pixel). Chinese, Japanese and Korean write some
## of the same characters differently, so each has a file of its own; `current()` is one
## font that turns into the right one as the language changes.
## Its pixels are even only at multiples of 12: use SMALL, TEXT, TITLE or BIG.

const SMALL := 12
const TEXT := 24
const TITLE := 36
const BIG := 48

const FILES := {
	"": preload("res://assets/font/fusion-pixel-12px-proportional-latin.ttf"),
	"zh_CN": preload("res://assets/font/fusion-pixel-12px-proportional-zh_hans.ttf"),
	"zh_TW": preload("res://assets/font/fusion-pixel-12px-proportional-zh_tw.ttf"),
	"ja": preload("res://assets/font/fusion-pixel-12px-proportional-ja.ttf"),
	"ko": preload("res://assets/font/fusion-pixel-12px-proportional-ko.ttf"),
}

static var _font: FontVariation


static func current() -> FontVariation:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = FILES[""]
	return _font


## Turns the font into the one for the language `code`.
static func use(code: String) -> void:
	var file: Font = FILES.get(code, FILES[""])
	if current().base_font != file:
		current().base_font = file


## A button that grows with its words, rather than shrinking them to a size between.
static func keep_size(button: WimiFitButton) -> WimiFitButton:
	button.min_font_size = TEXT
	button.clip_text = false
	return button
