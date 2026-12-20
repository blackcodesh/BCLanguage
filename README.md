# BCLanguage: keyboard languages for Omarchy

![BCLanguage](preview.png)

A keyboard-language switcher for the Omarchy bar, by [blackcodesh](https://github.com/blackcodesh).
It shows a keyboard icon in Omarchy's own bar-icon style and the current language code
(`EN`, `AR`, ...). Click it to open a panel where you can:

- **Switch** language by clicking it in the *Active* list
- **Add** any xkb layout or variant that `xkbcli list --load-exotic` reports (the panel shows
  the count). Search works in English or in the language itself (`Arabic`, `عربي`,
  `Français`, `日本語`)
- **Remove** a language (the **×** button) or **reorder** it (the **↑** button)
- **Settings**: bar position, bar label, shortcuts

On the bar itself: **left-click** opens the panel, **right-click** or **middle-click**
switches to the next language, and **scroll** switches to the next or previous one.

**Compatibility:** Omarchy 4.6 (checked on 4.6.1 with Hyprland 0.57: manifest validation,
the bar and panel on a live desktop, and the plugin's own tests).

## Features

- **Zero setup.** Install it and it works. There is nothing to configure and no file of
  yours to edit.
- **Omarchy's shortcuts work in every language.** Omarchy's Super + C / V / X / A (copy,
  paste, cut, select all) send Ctrl + that letter to the app, and Hyprland looks the letter
  up in the active layout. Arabic, Russian, Greek, Hebrew and other non-Latin layouts have no
  "C", so nothing is sent. While such a layout is active, BCLanguage sends these shortcuts by
  key code instead, so copy and paste keep working in terminals, browsers and every other
  app, and so does Omarchy's clipboard-manager paste. In Latin layouts (English, French
  AZERTY, German, ...) Omarchy's own behavior is unchanged.
- **Built on Omarchy, not around it.** Languages are saved with Omarchy's own keyboard setup
  (the same one as **Setup > Keyboard**), so Omarchy, Fcitx 5 and BCLanguage always agree.
  Omarchy's Left Alt + Right Alt switch keeps working.
- **Looks like Omarchy.** A monochrome keyboard glyph drawn the way Omarchy draws its own
  status icons, with the language code beside it.
- **Follows the Omarchy theme.** Every color comes from the current theme and changes live
  with `omarchy theme set`.

## How to use

1. **Install** it (see [Install](#install)). A keyboard icon with the current language code
   (`EN`) appears on the right of the bar. Nothing else to set up.
2. **Add a language.** Click the icon to open the panel, type in the search box (`Arabic`,
   `عربي`, `French`, `日本語`...) and click the result, or press Enter. It is saved with
   Omarchy's keyboard setup and ready at once.
3. **Switch language** any of these ways:
   - Press **Left Alt + Right Alt** together (Omarchy's switch), or **Super + Shift + K**
   - **Right-click** or **scroll** on the bar icon
   - Click the language in the panel's *Active* list
4. **Keep using Omarchy's shortcuts.** Super + C / V / X / A copy, paste, cut and select all
   in every language, Arabic included, in terminals and every other app.
5. **Tidy up the list.** In the panel, the **↑** button moves a language up and **×** removes it. A Latin
   layout always stays first, so Omarchy's Super shortcuts keep working.
6. **Make it yours** in the panel's Settings: where it sits on the bar, whether it shows
   icon and code, code only or icon only, and the two shortcuts. **Super + Ctrl + Alt + K**
   opens the panel from the keyboard.
7. **Two keyboard labels on the bar?** If Omarchy's own keyboard label is there too, click
   **Replace it with BCLanguage** in the panel. **Put Omarchy's label back** undoes it.

## Keybindings

| Keys                      | Action                   | From |
|---------------------------|--------------------------|------|
| Left Alt + Right Alt      | Next language            | Omarchy (with two or more languages) |
| `SUPER + SHIFT + K`       | Next language            | BCLanguage, changeable |
| `SUPER + CTRL + ALT + K`  | Open the languages panel | BCLanguage, changeable |

BCLanguage never takes a key that is already used. Before binding a shortcut it asks
Hyprland whether anything else (Omarchy, your `bindings.lua`, another plugin) uses it; if so
it leaves its own shortcut off and the panel says what has the key. After every config reload
(for example after `omarchy update`) it checks again, and lets go of a key something else now
uses. A Super + A / C / V / X you bound yourself is left alone.

## Settings

Change them in the panel, or from a terminal. They are stored on the widget's entry in
`~/.config/omarchy/shell.json`, like every Omarchy widget setting.

| Setting           | Values                                              | Default |
|-------------------|-----------------------------------------------------|---------|
| Position          | Left, Center left, Center, Center right, Right · Start, Next to clock, End | Right |
| `label`           | `Icon and code`, `Code only`, `Icon only`           | `Icon and code` |
| `nextLanguageKey` | one key with modifiers, e.g. `SUPER + ALT + L`; empty turns it off | `SUPER + SHIFT + K` |
| `panelKey`        | the same                                            | `SUPER + CTRL + ALT + K` |

```bash
omarchy bar move blackcodesh.bclanguage --after omarchy.clock
omarchy bar set blackcodesh.bclanguage label "Code only"
omarchy bar set blackcodesh.bclanguage nextLanguageKey "SUPER + ALT + L"
omarchy bar set blackcodesh.bclanguage panelKey ""
```

### Omarchy's keyboard label

Omarchy has its own small keyboard label on the bar. Installing BCLanguage does not touch it.
If both are on the bar, the panel offers **Replace it with BCLanguage**: one click puts
BCLanguage in its place (with `omarchy bar move` and `omarchy plugin disable`), and **Put
Omarchy's label back** undoes it. Removing BCLanguage puts it back too.

## What it changes on your system

Only what is listed here. Your Hyprland config files, `input.lua`, `bindings.lua` and
`hyprland.lua` are never edited.

| What | Where | When |
|------|-------|------|
| A small loader that runs the plugin's `hyprland.lua` while the plugin is installed (it does nothing once the plugin is gone, and `hyprland.lua` binds nothing while Omarchy has the plugin disabled) | `~/.local/state/omarchy/toggles/hypr/bclanguage.lua`, a folder Omarchy loads after your own config | first start |
| The shortcuts you chose | `~/.local/state/bclanguage/keys` | first start, and when you change them |
| Your languages | `~/.config/omarchy/keyboard-layouts`, written by Omarchy's own keyboard setup | when you add, remove or reorder a language |
| The bar | `~/.config/omarchy/shell.json`, through `omarchy bar` | only when you change the position, or click Replace |

Everything Hyprland runs from the plugin is wrapped in `pcall`, so an error in it can never
stop Hyprland from loading. A Latin layout always stays first, as Omarchy requires, so
Super shortcuts keep working while you type in Arabic.

## Requirements

- Omarchy 4.6 (the Quickshell-based `omarchy-shell` bar, Hyprland with Lua config)
- `hyprctl`, `jq`, `xkbcli`, `python3` and `flock`, which ship with Omarchy
- `notify-send` is optional; it is used for the "Shortcut turned off" notice

## Install

```bash
omarchy plugin add https://github.com/blackcodesh/BCLanguage.git --enable
```

Or from a local copy:

```bash
mkdir -p ~/.config/omarchy/plugins/blackcodesh.bclanguage
cp manifest.json Panel.qml LanguageModel.js languagectl hyprland.lua icon.svg LICENSE \
  ~/.config/omarchy/plugins/blackcodesh.bclanguage/
omarchy plugin enable blackcodesh.bclanguage
```

That is all.

## Disable

```bash
omarchy plugin disable blackcodesh.bclanguage
```

BCLanguage follows Omarchy's own enabled state. Once the plugin is disabled (or taken off
the bar), it binds nothing: as its widget unloads it reloads Hyprland, and Omarchy's own
Super + A / C / V / X and anything its two shortcuts covered are back at once. Your
languages, saved shortcuts and the loader stay, so `omarchy plugin enable
blackcodesh.bclanguage` brings everything back as it was.

## Remove

Open the panel and click **Remove BCLanguage** twice. Or from a terminal:

```bash
~/.config/omarchy/plugins/blackcodesh.bclanguage/languagectl uninstall
omarchy plugin remove blackcodesh.bclanguage
```

This takes off BCLanguage's shortcuts and its clipboard fix, deletes its loader and
`~/.local/state/bclanguage/`, and puts Omarchy's keyboard label back if BCLanguage took its
place. Your languages stay, as Omarchy keeps them (Setup > Keyboard).

Removed the plugin without running `uninstall` first? Nothing breaks: the loader finds no
plugin and does nothing, so the shortcuts and clipboard fix go away on the next Hyprland
reload. The two leftovers are tiny and can be deleted by hand:
`~/.local/state/omarchy/toggles/hypr/bclanguage.lua` and `~/.local/state/bclanguage/`. If
BCLanguage had replaced Omarchy's keyboard label, put it back with
`omarchy plugin enable omarchy.keyboard-layout`.

## Command line

```bash
languagectl state [--keys]              # JSON: languages, active one, shortcut status
languagectl languages "us,ara" ","      # save languages (layouts, variants)
languagectl keys "SUPER + SHIFT + K" "SUPER + CTRL + ALT + K"
languagectl switch next                 # or prev, or a layout index
languagectl check                       # let go of shortcuts something else now uses
languagectl enabled                     # "on" while Omarchy has the plugin enabled
languagectl replace-builtin             # or restore-builtin
languagectl uninstall
```

## Tests

```bash
tests/test-setup.sh     # in a throwaway HOME with stand-ins for hyprctl and omarchy
```

## License

MIT, see [LICENSE](LICENSE).
