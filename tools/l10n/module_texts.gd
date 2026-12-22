extends RefCounted
## The texts of the shared modules (addons/wimi_*) that a player of this game can see.
## The modules translate them; they stand here so that the scan puts them in the
## template. `tests/language_test.gd` opens the menus and says which one is missing.

const SETTINGS_MENU: Array[String] = [ # l10n-begin
	"General", "Audio", "Display", "Controls", "Language", "System language",
	"Window mode", "Windowed", "Borderless fullscreen", "Exclusive fullscreen",
	"Vertical sync", "Frame rate limit", "Unlimited",
	"Action", "Keyboard / mouse", "Controller", "Reset controls to defaults",
	"No controller detected.", "Controller: %s", "Controllers: %d connected",
	"Select to rebind; right-click or Delete to clear",
	"Select a binding, then press the new input.",
	"Press a key or mouse button for %s. Esc or a controller button cancels.",
	"Press a controller button, trigger or stick for %s. Esc or a mouse click cancels.",
	"%s: %s, swapped with %s.", "%s cleared.", "Controls reset to defaults.",
] # l10n-end

## What is not printed as it is on the device: letters, LB, L3, Start and the like stay.
const INPUTS: Array[String] = [ # l10n-begin
	"D-pad up", "D-pad down", "D-pad left", "D-pad right",
	"Left stick up", "Left stick down", "Left stick left", "Left stick right",
	"Right stick up", "Right stick down", "Right stick left", "Right stick right",
	"Cross", "Circle", "Square", "Triangle", "Touchpad",
	"Paddle 1", "Paddle 2", "Paddle 3", "Paddle 4", "Button %d", "Axis %d %s",
	"Left mouse", "Right mouse", "Middle mouse", "Wheel up", "Wheel down", "Wheel left", "Wheel right",
	"Mouse %d", "Mouse 4", "Mouse 5",
] # l10n-end
