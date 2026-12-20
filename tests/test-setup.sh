#!/bin/bash

# BCLanguage tests, in a throwaway HOME with fake hyprctl, omarchy and Omarchy keyboard
# setup. Nothing outside a temporary folder is read or changed.
#
#   tests/test-setup.sh

set -uo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" XDG_STATE_HOME="$T/state" XDG_CONFIG_HOME="$T/home/.config" XDG_RUNTIME_DIR="$T/run"
export OMARCHY_PATH="$T/omarchy"
mkdir -p "$XDG_CONFIG_HOME/omarchy/plugins" "$XDG_CONFIG_HOME/hypr" "$T/bin" "$T/run" "$OMARCHY_PATH/default/input-methods"
# Installed the way Omarchy installs plugins.
cp -r "$here" "$XDG_CONFIG_HOME/omarchy/plugins/blackcodesh.bclanguage"
CTL="$XDG_CONFIG_HOME/omarchy/plugins/blackcodesh.bclanguage/languagectl"
LOADER="$XDG_STATE_HOME/omarchy/toggles/hypr/bclanguage.lua"
KEYS="$XDG_STATE_HOME/bclanguage/keys"
SJ="$XDG_CONFIG_HOME/omarchy/shell.json"

echo '{"keyboards":[{"name":"at-keyboard","main":true,"layout":"us,ara","variant":",","active_layout_index":1,"active_keymap":"Arabic"}]}' >"$T/devices.json"
echo '[]' >"$T/binds.json"
cat >"$T/bin/hyprctl" <<SH
#!/bin/bash
echo "\$*" >>"$T/hyprctl.log"
case "\$*" in
*devices*) cat "$T/devices.json" ;;
*binds*) cat "$T/binds.json" ;;
*) echo ok ;;
esac
SH
cat >"$T/bin/omarchy" <<SH
#!/bin/bash
echo "\$*" >>"$T/omarchy.log"
SH
cat >"$T/bin/notify-send" <<'SH'
#!/bin/bash
SH
chmod +x "$T/bin/"*
cat >"$OMARCHY_PATH/default/input-methods/typing_setup.py" <<PY
import json
def save_keyboard(selected):
  with open("$T/saved.json", "w") as f:
    json.dump(selected, f)
PY
export PATH="$T/bin:$PATH"

passed=0 failed=0
ok() { passed=$((passed + 1)); printf '  \e[32m✓\e[0m %s\n' "$1"; }
bad() { failed=$((failed + 1)); printf '  \e[31m✗ %s\e[0m\n' "$1"; }
eq() { if [[ $2 == "$3" ]]; then ok "$1"; else bad "$1: got [$2], want [$3]"; fi; }
has() { if [[ $2 == *"$3"* ]]; then ok "$1"; else bad "$1: [$2] lacks [$3]"; fi; }
lacks() { if [[ $2 != *"$3"* ]]; then ok "$1"; else bad "$1: [$2] has [$3]"; fi; }
yes_() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
fresh() { rm -rf "$XDG_STATE_HOME" "$T"/*.log "$T/saved.json"; echo '[]' >"$T/binds.json"; }

echo "Start: zero setup, nothing of the user's touched"
fresh
before=$(cd "$XDG_CONFIG_HOME" && find . -type f -not -path './omarchy/plugins/*' | sort | xargs -r md5sum)
"$CTL" start "SUPER + SHIFT + K" "SUPER + CTRL + ALT + K"
yes_ "writes the loader" "[[ -f '$LOADER' ]]"
has "the loader runs the plugin's file with pcall" "$(cat "$LOADER")" 'pcall(dofile, file)'
lacks "the loader carries no generated value" "$(cat "$LOADER")" "$T"
eq "saves the default shortcuts" "$(cat "$KEYS")" $'want.next=SUPER + SHIFT + K\nwant.panel=SUPER + CTRL + ALT + K\nnext=SUPER + SHIFT + K\npanel=SUPER + CTRL + ALT + K'
has "reloads Hyprland once" "$(cat "$T/hyprctl.log")" "reload config-only"
eq "no file in the user's config changed" "$(cd "$XDG_CONFIG_HOME" && find . -type f -not -path './omarchy/plugins/*' | sort | xargs -r md5sum)" "$before"
yes_ "the bar is not touched" "[[ ! -s '$T/omarchy.log' ]]"
rm -f "$T/hyprctl.log"
"$CTL" start "SUPER + SHIFT + K" "SUPER + CTRL + ALT + K"
lacks "a second start changes nothing" "$(cat "$T/hyprctl.log" 2>/dev/null)" "reload"
echo "-- changed" >>"$LOADER"
"$CTL" start "" ""
lacks "a changed loader is put back" "$(cat "$LOADER")" "-- changed"
has "shortcuts saved once are kept" "$(cat "$KEYS")" "next=SUPER + SHIFT + K"

out=$( (sleep 30 | timeout 10 "$CTL" start "SUPER + SHIFT + K" "" ) 2>&1; echo "rc=$?")
has "does not hang when stdin is a pipe left open (as the shell's is)" "$out" "rc=0"

echo "Shortcuts"
fresh
echo '[{"modmask":65,"key":"k","description":"Something of mine","dispatcher":"exec","arg":"x"},{"modmask":64,"key":null,"description":""}]' >"$T/binds.json"
err=$("$CTL" start "SUPER + SHIFT + K" "SUPER + CTRL + ALT + K" 2>&1)
has "a taken shortcut is left off and said so" "$err" 'already "Something of mine"'
has "and stays wanted" "$(cat "$KEYS")" "want.next=SUPER + SHIFT + K"
has "the free one is bound" "$(cat "$KEYS")" "panel=SUPER + CTRL + ALT + K"
eq "the taken one is not" "$(sed -n 's/^next=//p' "$KEYS")" ""
for combo in "SUPER + SHIFT + K + J" "SUPER + FOO" "SUPER + ;" "SUPER +" "SUPER + K\$(id)"; do
  if "$CTL" keys "$combo" "" 2>/dev/null; then bad "rejects \"$combo\""; else ok "rejects \"$combo\""; fi
done
if "$CTL" keys "SUPER + ALT + L" "super + alt + l" 2>/dev/null; then bad "rejects the same shortcut twice"; else ok "rejects the same shortcut twice"; fi
echo '[]' >"$T/binds.json"
"$CTL" keys "SUPER + ALT + L" "" 2>/dev/null
eq "keys saves a new one" "$(sed -n 's/^next=//p' "$KEYS")" "SUPER + ALT + L"
eq "and an empty one is off" "$(sed -n 's/^panel=//p' "$KEYS")" ""

echo "Check after a reload"
fresh
"$CTL" start "SUPER + SHIFT + K" "SUPER + CTRL + ALT + K" 2>/dev/null
echo '[{"modmask":65,"key":"K","description":"New Omarchy thing"}]' >"$T/binds.json"
"$CTL" check 2>/dev/null
eq "a shortcut Omarchy now uses is let go" "$(sed -n 's/^next=//p' "$KEYS")" ""
has "and is still wanted" "$(cat "$KEYS")" "want.next=SUPER + SHIFT + K"
echo '[]' >"$T/binds.json"
"$CTL" keys "SUPER + SHIFT + K" "SUPER + CTRL + ALT + K" 2>/dev/null
eq "it comes back once free" "$(sed -n 's/^next=//p' "$KEYS")" "SUPER + SHIFT + K"

echo "Languages go through Omarchy's keyboard setup"
fresh
"$CTL" languages "us,ara,us" ",,dvorak"
eq "passes them in order" "$(cat "$T/saved.json")" '["us", "ara", "us:dvorak"]'
for bad_args in "us;rm|," "us,ara|\$(id)," "US|" "|"; do
  IFS='|' read -r l v <<<"$bad_args"
  if "$CTL" languages "$l" "$v" 2>/dev/null; then bad "rejects layouts [$l] variants [$v]"; else ok "rejects layouts [$l] variants [$v]"; fi
done
mv "$OMARCHY_PATH/default/input-methods/typing_setup.py" "$T/ts.py"
has "says so when Omarchy's setup is missing" "$("$CTL" languages us "" 2>&1)" "Setup > Keyboard"
mv "$T/ts.py" "$OMARCHY_PATH/default/input-methods/typing_setup.py"

echo "Switching"
fresh
"$CTL" switch next
has "next from the last wraps to the first" "$(cat "$T/hyprctl.log")" "switchxkblayout all 0"
"$CTL" switch prev
has "prev goes back" "$(cat "$T/hyprctl.log")" "switchxkblayout all 0"
if "$CTL" switch 5 2>/dev/null; then bad "rejects an index past the end"; else ok "rejects an index past the end"; fi

echo "State"
fresh
st=$("$CTL" state)
eq "reads the main keyboard" "$(jq -c '[.layouts, .active, .activeKeymap]' <<<"$st")" '[["us","ara"],1,"Arabic"]'
eq "no key status unless asked" "$(jq -c .keys <<<"$st")" '{}'
"$CTL" start "SUPER + SHIFT + K" "" 2>/dev/null
eq "key status with --keys" "$("$CTL" state --keys | jq -r '.keys.next.status + " " + .keys.panel.status')" "pending off"

echo "Omarchy's keyboard label: only when asked"
fresh
echo '{"bar":{"layout":{"right":[{"id":"omarchy.tray"},"omarchy.keyboard-layout",{"id":"blackcodesh.bclanguage"}]}}}' >"$SJ"
"$CTL" replace-builtin
eq "moves next to it, then turns it off" "$(cat "$T/omarchy.log")" $'bar move blackcodesh.bclanguage --after omarchy.keyboard-layout\nplugin disable omarchy.keyboard-layout'
yes_ "remembers it did" "[[ -f '$XDG_STATE_HOME/bclanguage/replaced-builtin' ]]"
echo '{"bar":{"layout":{"right":[{"id":"omarchy.tray"},{"id":"blackcodesh.bclanguage"}]}}}' >"$SJ"
rm -f "$T/omarchy.log"
"$CTL" restore-builtin
eq "puts it back where it was" "$(cat "$T/omarchy.log")" "bar put omarchy.keyboard-layout --before blackcodesh.bclanguage"
yes_ "and forgets" "[[ ! -f '$XDG_STATE_HOME/bclanguage/replaced-builtin' ]]"
if "$CTL" replace-builtin 2>/dev/null; then bad "refuses when the label is not on the bar"; else ok "refuses when the label is not on the bar"; fi

echo "Uninstall"
fresh
echo '{"bar":{"layout":{"right":["omarchy.keyboard-layout",{"id":"blackcodesh.bclanguage"}]}}}' >"$SJ"
"$CTL" start "SUPER + SHIFT + K" "" 2>/dev/null
"$CTL" replace-builtin
echo '{"bar":{"layout":{"right":[{"id":"blackcodesh.bclanguage"}]}}}' >"$SJ"
rm -f "$T/omarchy.log"
"$CTL" uninstall >/dev/null
yes_ "removes the loader" "[[ ! -e '$LOADER' ]]"
yes_ "removes its state" "[[ ! -e '$XDG_STATE_HOME/bclanguage' ]]"
has "puts Omarchy's label back" "$(cat "$T/omarchy.log")" "bar put omarchy.keyboard-layout --before blackcodesh.bclanguage"

echo "Follows Omarchy's enabled state"
fresh
rm -f "$SJ"
eq "no shell.json: off" "$("$CTL" enabled)" "off"
echo '{"bar":{"layout":{"right":[{"id":"omarchy.tray"},{"id":"blackcodesh.bclanguage"}]}}}' >"$SJ"
eq "on the bar: on" "$("$CTL" enabled)" "on"
echo '{"bar":{"layout":{"right":["blackcodesh.bclanguage"]}}}' >"$SJ"
eq "on the bar as a plain id: on" "$("$CTL" enabled)" "on"
echo '{"bar":{"layout":{"right":[{"id":"omarchy.tray"}]}},"plugins":["blackcodesh.bclanguage"]}' >"$SJ"
eq "in plugins[]: on" "$("$CTL" enabled)" "on"
echo '{"bar":{"layout":{"right":[{"id":"blackcodesh.bclanguage"}]}},"disabledPlugins":["blackcodesh.bclanguage"]}' >"$SJ"
eq "in disabledPlugins[]: off" "$("$CTL" enabled)" "off"
echo '{"bar":{"layout":{"right":[{"id":"omarchy.tray"}]}},"plugins":[]}' >"$SJ"
eq "taken off the bar: off" "$("$CTL" enabled)" "off"

echo '{"bar":{"layout":{"right":[{"id":"blackcodesh.bclanguage"}]}}}' >"$SJ"
"$CTL" start "SUPER + SHIFT + K" "" 2>/dev/null
rm -f "$T/hyprctl.log"
"$CTL" stop
lacks "unloaded while still enabled (a shell restart): no reload" "$(cat "$T/hyprctl.log" 2>/dev/null)" "reload"
echo '{"bar":{"layout":{"right":[{"id":"omarchy.tray"}]}}}' >"$SJ"
"$CTL" stop
has "unloaded because disabled: Hyprland reloads" "$(cat "$T/hyprctl.log" 2>/dev/null)" "reload config-only"
rm -f "$T/hyprctl.log"
"$CTL" stop
lacks "a second monitor's widget does not reload again" "$(cat "$T/hyprctl.log" 2>/dev/null)" "reload"
yes_ "the loader stays (it binds nothing while disabled)" "[[ -f '$LOADER' ]]"
echo '{"bar":{"layout":{"right":[{"id":"blackcodesh.bclanguage"}]}}}' >"$SJ"
"$CTL" start "SUPER + SHIFT + K" "" 2>/dev/null
has "enabled again: Hyprland reloads at once" "$(cat "$T/hyprctl.log" 2>/dev/null)" "reload config-only"
rm -f "$T/hyprctl.log"
"$CTL" start "SUPER + SHIFT + K" "" 2>/dev/null
lacks "and only once" "$(cat "$T/hyprctl.log" 2>/dev/null)" "reload"
has "Panel runs stop when it is unloaded" "$(cat "$here/Panel.qml")" 'Component.onDestruction: Quickshell.execDetached([root.ctl, "stop"])'

echo "Hyprland part (hyprland.lua and the loader)"
if command -v luac >/dev/null && command -v lua >/dev/null; then
  yes_ "hyprland.lua is valid Lua" "luac -p '$here/hyprland.lua'"
  fresh
  "$CTL" start "SUPER + SHIFT + K" "SUPER + CTRL + ALT + K" 2>/dev/null
  yes_ "the loader is valid Lua" "luac -p '$LOADER'"
  # Run the loader with stand-ins for Hyprland's hl and Omarchy's o, then press keys.
  cat >"$T/run.lua" <<'LUA'
local layout_index, user_file = tonumber(arg[1]), arg[2]
local sent, binds = {}, {}
hl = {
  get_devices = function() return { { type = "keyboard", main = true, layout = "us,ara", variant = ",", active_layout_index = layout_index } } end,
  get_active_window = function() return { tags = { arg[3] == "terminal" and "terminal*" or "x" } } end,
  dispatch = function(d) sent[#sent + 1] = d end,
  timer = function(f) f() end,
  dsp = { send_key_state = function(t) return t.mods .. "+" .. t.key .. ":" .. t.state end },
}
o = {
  bind = function(combo, desc, cmd) binds[combo] = desc .. " => " .. tostring(cmd) end,
  rebind = function(combo, desc, action) binds[combo] = action end,
  universal_paste = function() end,
}
dofile(os.getenv("LOADER"))
local function press(combo)
  sent = {}
  if type(binds[combo]) == "function" then binds[combo]() end
  return table.concat(sent, " ")
end
print("copy=" .. press("SUPER + C"))
print("paste=" .. press("SUPER + V"))
print("all=" .. press("SUPER + A"))
print("next=" .. tostring(binds["SUPER + SHIFT + K"]))
print("panel=" .. tostring(binds["SUPER + CTRL + ALT + K"]))
print("universal=" .. tostring(o.universal_paste == binds["SUPER + V"]))
LUA
  echo '{"bar":{"layout":{"right":[{"id":"blackcodesh.bclanguage"}]}}}' >"$SJ"
  out=$(LOADER="$LOADER" lua "$T/run.lua" 0 2>&1)
  has "English: copy is Ctrl + C by letter, as Omarchy sends it" "$out" "copy=CTRL+C:down CTRL+C:up"
  out=$(LOADER="$LOADER" lua "$T/run.lua" 1 2>&1)
  has "Arabic: copy is sent by key code" "$out" "copy=CTRL+code:54:down CTRL+code:54:up"
  has "Arabic: paste too" "$out" "paste=CTRL+code:55:down"
  has "Arabic: select all too" "$out" "all=CTRL+code:38:down"
  has "scripts' paste follows it" "$out" "universal=true"
  has "the next-language shortcut is bound" "$out" "next=Next keyboard language =>"
  has "and runs the plugin's own switch" "$out" "languagectl' switch next"
  has "the panel shortcut is bound" "$out" "panel=Keyboard languages => omarchy-shell -q blackcodesh.bclanguage toggle"
  out=$(LOADER="$LOADER" lua "$T/run.lua" 1 x terminal 2>&1)
  has "terminals get Ctrl + Shift + C" "$out" "copy=CTRL SHIFT+code:54:down"
  printf 'o.bind("SUPER + C", "My own copy", "x")\n' >"$XDG_CONFIG_HOME/hypr/bindings.lua"
  out=$(LOADER="$LOADER" lua "$T/run.lua" 1 2>&1)
  eq "a Super + C of the user's own is left alone" "$(grep '^copy=' <<<"$out")" "copy="
  has "the others still are fixed" "$out" "paste=CTRL+code:55:down"
  rm -f "$XDG_CONFIG_HOME/hypr/bindings.lua"
  for disabled in '{"bar":{"layout":{"right":[{"id":"omarchy.tray"}]}}}' \
    '{"bar":{"layout":{"right":[{"id":"blackcodesh.bclanguage"}]}},"disabledPlugins":["blackcodesh.bclanguage"]}'; do
    echo "$disabled" >"$SJ"
    out=$(LOADER="$LOADER" lua "$T/run.lua" 1 2>&1)
    has "disabled ($(jq -c 'keys' "$SJ")): no shortcut of the plugin's" "$out" "next=nil"
    has "disabled: Omarchy's own copy stays (nothing rebound)" "$out" "copy="$'\n'
    has "disabled: Omarchy's own paste stays" "$out" "universal=false"
  done
  echo '{"bar":{"layout":{"right":[{"id":"blackcodesh.bclanguage"}]}}}' >"$SJ"
  out=$(LOADER="$LOADER" lua "$T/run.lua" 1 2>&1)
  has "enabled again: bound again" "$out" "copy=CTRL+code:54:down"
  mv "$XDG_CONFIG_HOME/omarchy/plugins/blackcodesh.bclanguage" "$T/removed-plugin"
  out=$(LOADER="$LOADER" lua "$T/run.lua" 1 2>&1)
  has "plugin removed: the loader does nothing" "$out" "next=nil"
  mv "$T/removed-plugin" "$XDG_CONFIG_HOME/omarchy/plugins/blackcodesh.bclanguage"
else
  echo "  (lua not installed: skipped)"
fi

echo "Language list (LanguageModel.js)"
if command -v node >/dev/null; then
  out=$(node -e '
    const m = require(process.argv[1])
    console.log([m.isLatin("us", ""), m.isLatin("us", "rus"), m.isLatin("rs", "latin"), m.isLatin("rs", "latinunicode"), m.isLatin("ara", "")].join(" "))
    console.log(JSON.stringify(m.normalize([{ layout: "ara", variant: "" }, { layout: "fr", variant: "" }]).map(e => e.layout)))
  ' "$here/LanguageModel.js")
  eq "Latin check matches Omarchy's" "$(head -1 <<<"$out")" "true false true false false"
  eq "a Latin layout is moved first" "$(tail -1 <<<"$out")" '["fr","ara"]'
else
  echo "  (node not installed: skipped)"
fi

echo "Panel.qml"
qml=$(cat "$here/Panel.qml")
has "search field is disabled while closed" "$qml" "enabled: root.opened"
has "search field is read-only while closed" "$qml" "readOnly: !root.opened"
has "closing drops focus" "$qml" "searchField.focus = false"
eq "every Text is plain text" "$(grep -c 'textFormat: Text.PlainText' "$here/Panel.qml")" "$(grep -c 'Text {$' "$here/Panel.qml" | awk '{print $1 - 0}')"
has "the bar section is quoted before it reaches a shell" "$qml" '"--section " + Util.shellQuote(section)'

echo
echo "$passed passed, $failed failed"
((failed == 0))
