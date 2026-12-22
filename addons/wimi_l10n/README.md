# wimi_l10n

Texts ready to translate. The English is the key: the code says `tr("Loading map")`, a scan
writes the template (`.pot`) from it, and a translator fills in a `.po` for each language.
The same scan lists the strings that skip `tr()`, so a test can keep that list empty.

## Setting it up

1. A config for the game, `res://tools/l10n_config.gd`:

   ```gdscript
   extends WimiL10nConfig

   func _init() -> void:
       template_path = "res://locale/mygame.pot"
       skip_files["res://signs/shop_names.gd"] = "shop names stay as they are"
       key_functions["Net.message"] = [0]     # translates, or only marks, its first argument
       text_functions["_label"] = [0]         # shows its first argument
       hidden_functions.append("watch")       # shows a player nothing
   ```

2. Write the template, and again whenever a text changes:

   ```
   godot --headless --path . --script res://addons/wimi_l10n/extract.gd -- [--check] [--update]
   ```

   `--check` writes nothing and exits 1 when something is to put right. `--update` also
   brings the `.po` files in line with the template: what was translated stays, texts the game
   no longer has go.
3. A test of the game's:

   ```gdscript
   var config: WimiL10nConfig = (load("res://tools/l10n_config.gd") as GDScript).new()
   var scan := WimiL10nScan.new(config)
   scan.scan_all()
   check_eq(scan.untranslated, PackedStringArray())
   var template := WimiL10nCatalog.parse(FileAccess.get_file_as_string(config.template_path))
   check_eq(WimiL10nCatalog.template_changes(template, scan.entries)["added"], PackedStringArray())
   ```

## Marking a script

`tr()` isn't there in a static function (`TranslationServer.translate()` is) or a `const`. A
text that is translated where it is shown is marked where it is written:

| Comment | On |
|---|---|
| `# l10n` | this line's strings are texts |
| `# l10n-begin` ... `# l10n-end` | so are those of these lines |
| `# l10n: a note`, `# l10n-begin: a note` | the same, and the note goes to the translators, above the text in the template and each `.po` (`#. a note`). On a line with a `tr()` it is just the note |
| `# l10n-skip: why` | none of this line's strings is one to translate |
| `# l10n-skip-begin: why` ... `# l10n-skip-end` | nor of these lines' |

A field or a constant that always holds such texts can be named in the config instead, and
then its strings need no comment: `key_fields.append("title")` for `{"title": "The Hall"}`,
`key_variables.append("LINES")` for `const LINES := [...]`.

`scan.skipped` lists the exceptions with their reasons.

## What counts as a text

- Script: a literal in a key function; `tr_n()`'s two are one entry with its plural;
  `tr(text, context)` keeps the context. Parts joined with `+`, and both sides of an `if`,
  are read.
- `tr("%d left" % n)` is listed as untranslated too: it looks "3 left" up. `tr("%d left") % n`.
- Left untranslated: any letter in a literal given to a text property (`text`, `tooltip_text`,
  `placeholder_text`...) or a text function, and any other string that reads as words.
  Dictionary keys, comparisons, paths, ids and the arguments of calls that show nothing
  are not.
- Scene: text, tooltip, placeholder, tab names and items of the nodes that translate
  themselves. A node with Auto Translate off has its text set by a script, and is not read.

A literal that reads as one plain word in lower case (`"ready"`) can't be told from an id: it
is caught only where it is shown directly. With `lone_words = false` so is a capitalised one
(`"Sit"`), for a game whose poses, bones or materials are named that way.

## WimiPseudoTranslation

A made-up language for a test of the real screens: `⟦every text⟧` comes back marked.

```gdscript
var pseudo := WimiPseudoTranslation.turn_on()
add_node(menu)
check_eq(WimiPseudoTranslation.problems(menu, ["Ana"]), PackedStringArray())
pseudo.turn_off()
```

It finds what the scan can't: a text nothing translates, one translated twice (by `tr()` and
again by its node: set `auto_translate_mode` to disabled on a node whose text a script sets),
and a player's name that goes through the translation.

`turn_on(true)` also finds a value nothing translated inside a text that was: `tr("Winner: %s") % name`
shows `⟦Winner: ⟧Ana`. Every name that lands in a text then has to be in `problems()`'s list.

## WimiMsg

A message for another machine, translated where it is shown: a host with Portuguese on its
screen tells a guest with Japanese on theirs.

```gdscript
show_toast.rpc(WimiMsg.make("Only %s can pick up: %s", [player_name, WimiMsg.make("Carrot")]))

@rpc("authority", "call_local", "reliable")
func show_toast(msg: Array) -> void:
    if WimiMsg.is_valid(msg):
        toast.text = WimiMsg.text(msg)
```

- It is an Array, `[key, values...]`. A value that is an Array is a message too, translated;
  any other (a name, a number) goes in as it is, and a player called `%s` or `{1}` breaks
  nothing.
- Values go in by `%s`, `%d`…, or by `{0}`, `{1}`…, which each language may put in its own
  order. `text(msg, names)` fills any other `{name}` from the game (a button's label).
- `is_valid()` is for what arrives: only texts, numbers and messages, with a limit to each.
- The scan takes the first argument of `WimiMsg.make()` for a text by itself.

## Not in it

Texts kept outside scripts and scenes (JSON, `.tres`), and files to send to a translator in
another format than `.po`.
