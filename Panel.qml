import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "LanguageModel.js" as LanguageModel

Panel {
  id: root
  moduleName: "blackcodesh.bclanguage"
  ipcTarget: "blackcodesh.bclanguage"
  manageIpc: true

  // ---- Settings (this widget's entry in shell.json; see the manifest's schema) ----
  //   omarchy bar set blackcodesh.bclanguage <key> "<value>"
  readonly property string labelStyle: String(setting("label", "Icon and code"))
  readonly property string nextLanguageKey: String(setting("nextLanguageKey", "SUPER + SHIFT + K")).trim()
  readonly property string panelKey: String(setting("panelKey", "SUPER + CTRL + ALT + K")).trim()
  readonly property var labelOptions: ["Icon and code", "Code only", "Icon only"]

  readonly property string ctl: decodeURIComponent(String(Qt.resolvedUrl("languagectl")).replace(/^file:\/\//, ""))
  // Every color comes from the current Omarchy theme and follows a theme change live.
  readonly property color fg: root.bar ? root.bar.foreground : Commons.Color.foreground
  // Secondary text: the theme's foreground faded, so it reads as dimmed on light themes too.
  function dim(amount) { return Util.alpha(root.fg, amount) }
  readonly property string fontFamily: root.bar ? root.bar.fontFamily : ""

  // ---- Live state, read from Hyprland by `languagectl state` ----
  property bool stateLoaded: false
  property var layouts: []
  property var variants: []
  property int activeIndex: 0
  property string activeKeymap: ""
  property bool keysSaved: false
  property string wantNext: ""
  property string wantPanel: ""
  property bool replacedBuiltin: false
  property var nextKeyStatus: ({ combo: "", status: "off", conflict: "" })
  property var panelKeyStatus: ({ combo: "", status: "off", conflict: "" })
  property string errorText: ""
  property string noticeText: ""

  property var catalog: []
  readonly property var active: LanguageModel.activeEntries(layouts, variants, catalog)
  readonly property var current: active.length > activeIndex ? active[activeIndex] : null
  readonly property string currentCode: current ? current.code : ""

  // ---- The bar (read from shell.json; changed only with Omarchy's own commands) ----
  property var barLayout: ({})
  readonly property var knownSections: ["left", "centerBegin", "center", "centerEnd", "right", "tray"]

  function entryId(entry) {
    return typeof entry === "string" ? entry : (entry && entry.id ? String(entry.id) : "")
  }

  function find(id) {
    for (let i = 0; i < knownSections.length; i++) {
      const list = root.barLayout[knownSections[i]]
      const ids = (Array.isArray(list) ? list : []).map(root.entryId)
      const at = ids.indexOf(id)
      if (at !== -1) return { section: knownSections[i], index: at, ids: ids }
    }
    return { section: "", index: -1, ids: [] }
  }

  readonly property var placement: find(root.moduleName)
  readonly property bool builtinOnBar: find("omarchy.keyboard-layout").index !== -1
  readonly property bool clockInSection: placement.ids.indexOf("omarchy.clock") !== -1
  readonly property string order: {
    const p = placement
    if (p.index === -1) return ""
    if (p.index > 0 && p.ids[p.index - 1] === "omarchy.clock") return "Next to clock"
    if (p.index === 0) return "Start"
    if (p.index === p.ids.length - 1) return "End"
    return ""
  }

  function moveTo(section, where) {
    if (!root.bar || root.knownSections.indexOf(section) === -1) return
    const list = root.barLayout[section]
    const others = (Array.isArray(list) ? list : []).map(root.entryId).filter(function(id) { return id !== root.moduleName })
    let place = "--section " + Util.shellQuote(section) + " --index " + (where === "Start" ? 0 : others.length)
    if (where === "Next to clock" && others.indexOf("omarchy.clock") !== -1) place = "--after omarchy.clock"
    root.close()
    root.bar.run("omarchy bar move " + root.moduleName + " " + place)
  }

  FileView {
    id: shellConfig
    path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/shell.json"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try { root.barLayout = (JSON.parse(text()).bar || {}).layout || {} }
      catch (e) { root.barLayout = ({}) }
    }
  }

  // ---- Search ----
  property string query: ""
  property int resultIndex: 0
  readonly property var results: {
    const taken = {}
    root.active.forEach(function(e) { taken[e.key] = true })
    return LanguageModel.search(root.catalog, root.query, 80).filter(function(e) { return !taken[e.key] })
  }
  onResultsChanged: resultIndex = 0

  // ---- Actions ----
  // One change at a time. While one is saving, the rows ignore clicks, so every change
  // starts from the list Hyprland really has.
  readonly property bool busy: runProc.running

  function run(args, notice) {
    if (runProc.running) return
    root.errorText = ""
    root.noticeText = notice || ""
    runProc.args = args.join("|")
    runProc.command = [root.ctl].concat(args)
    runProc.running = true
  }

  function refresh() {
    if (stateProc.running) { refreshTimer.restart(); return }
    stateProc.command = root.opened ? [root.ctl, "state", "--keys"] : [root.ctl, "state"]
    stateProc.running = true
  }

  function switchTo(target) {
    if (root.bar) root.bar.run(Util.shellQuote(root.ctl) + " switch " + Util.shellQuote(String(target)))
  }

  function saveLanguages(entries) {
    if (root.busy) return
    const a = LanguageModel.toArgs(LanguageModel.normalize(entries))
    run(["languages", a.layouts, a.variants], "Saving with Omarchy's keyboard setup…")
  }

  function addEntry(entry) {
    if (!entry || root.busy) return
    if (root.active.length >= 8) { root.errorText = "Eight languages at most."; return }
    saveLanguages(root.active.concat([{ layout: entry.layout, variant: entry.variant, key: entry.key }]))
    searchField.text = ""
  }

  function removeAt(i) {
    if (root.active.length <= 1 || root.busy) return
    const next = root.active.slice()
    next.splice(i, 1)
    saveLanguages(next)
  }

  function moveUp(i) {
    if (i <= 0 || root.busy) return
    const next = root.active.slice()
    const item = next.splice(i, 1)[0]
    if (i - 1 === 0 && !LanguageModel.isLatin(item.layout, item.variant)) {
      root.errorText = "A Latin layout stays first so Omarchy's shortcuts keep working."
      return
    }
    next.splice(i - 1, 0, item)
    saveLanguages(next)
  }

  function setSetting(key, value) {
    if (root.bar) root.bar.run("omarchy bar set " + root.moduleName + " " + key + " " + Util.shellQuote(String(value)))
  }

  // A shortcut the user typed into shell.json: same rule languagectl applies.
  function validCombo(combo) {
    if (combo === "") return true
    if (!/^[A-Za-z0-9_ +]+$/.test(combo)) return false
    let keys = 0
    const parts = combo.split("+")
    for (let i = 0; i < parts.length; i++) {
      const part = parts[i].trim().toUpperCase()
      if (part === "") return false
      if (["SHIFT", "CTRL", "CONTROL", "ALT", "SUPER", "WIN", "LOGO", "MOD4"].indexOf(part) === -1) keys++
    }
    return keys === 1
  }

  // Bring the saved shortcuts in line with the settings. A change that failed is not
  // retried until the settings change again.
  property string failedKeys: ""
  readonly property string wantedKeys: root.nextLanguageKey + "|" + root.panelKey
  function syncKeys() {
    if (!root.stateLoaded || root.busy || !root.keysSaved) return
    if (root.wantedKeys === root.wantNext + "|" + root.wantPanel || root.wantedKeys === root.failedKeys) return
    if (!validCombo(root.nextLanguageKey) || !validCombo(root.panelKey)) {
      root.failedKeys = root.wantedKeys
      root.errorText = "A shortcut setting is not a key combination like SUPER + SHIFT + K."
      return
    }
    run(["keys", root.nextLanguageKey, root.panelKey])
  }
  onWantedKeysChanged: keysTimer.restart()

  function keyText(status) {
    if (!status || status.status === "off" || !status.combo) return "Off"
    return status.combo
  }

  function ensureCatalog() {
    if (root.catalog.length === 0 && !catalogProc.running) catalogProc.running = true
  }

  // Zero setup: put the Hyprland loader in place and, the first time, save the default
  // shortcuts (any key already in use is left off). Every monitor's widget may run it:
  // languagectl takes a lock, and a second run changes nothing.
  Component.onCompleted: startProc.running = true

  // Unloaded: if that was Omarchy disabling the plugin, `languagectl stop` reloads Hyprland
  // so hyprland.lua binds nothing and Omarchy's own shortcuts are back at once. A shell
  // restart leaves the plugin enabled, and then it changes nothing. Detached, as this
  // object is going away.
  Component.onDestruction: Quickshell.execDetached([root.ctl, "stop"])

  Process {
    id: startProc
    command: [root.ctl, "start", root.nextLanguageKey, root.panelKey]
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("BCLanguage: " + text.trim()) }
    onExited: root.refresh()
  }

  onOpenedChanged: {
    if (opened) {
      refresh()
      ensureCatalog()
      root.errorText = ""
      root.noticeText = ""
      searchField.text = ""
    } else {
      // A closed panel must not keep an editable, focused text field: a clipboard offer
      // reaching the shell could stall it.
      searchField.text = ""
      searchField.focus = false
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event || !event.name) return
      const name = String(event.name)
      if (name.indexOf("activelayout") !== -1) refreshTimer.restart()
      // After any reload (an Omarchy update, an edit to bindings.lua, a new language),
      // give up a shortcut something else now owns, and read the languages again.
      if (name === "configreloaded") { checkTimer.restart(); refreshTimer.restart() }
    }
  }

  Timer {
    id: refreshTimer
    interval: 150
    onTriggered: root.refresh()
  }

  Timer {
    id: keysTimer
    interval: 500
    onTriggered: root.syncKeys()
  }

  Timer {
    id: checkTimer
    interval: 800
    onTriggered: if (!checkProc.running && !runProc.running) checkProc.running = true
  }

  Process {
    id: stateProc
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (text.trim() !== "") root.errorText = text.trim()
    }
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        let s
        try { s = JSON.parse(text) } catch (e) { return }
        root.layouts = s.layouts || []
        root.variants = s.variants || []
        root.activeIndex = s.active || 0
        root.activeKeymap = s.activeKeymap || ""
        root.keysSaved = s.keysSaved === true
        root.wantNext = s.wantNext || ""
        root.wantPanel = s.wantPanel || ""
        root.replacedBuiltin = s.replacedBuiltin === true
        if (s.keys && s.keys.next) root.nextKeyStatus = s.keys.next
        if (s.keys && s.keys.panel) root.panelKeyStatus = s.keys.panel
        root.stateLoaded = true
        keysTimer.restart()
      }
    }
  }

  Process {
    id: runProc
    property string args: ""
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (text.trim() !== "") root.noticeText = text.trim()
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (text.trim() !== "") root.errorText = text.trim()
    }
    onExited: function(code) {
      if (code !== 0 && runProc.args.indexOf("keys|") === 0) root.failedKeys = root.wantedKeys
      if (code === 0 && root.errorText === "") root.noticeText = ""
      refreshTimer.restart()
    }
  }

  Process {
    id: checkProc
    command: [root.ctl, "check"]
    onExited: refreshTimer.restart()
  }

  // The full list of xkb layouts, read when the panel first opens.
  Process {
    id: catalogProc
    command: ["xkbcli", "list", "--load-exotic"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.catalog = LanguageModel.parseCatalog(text)
    }
    onExited: function(code) {
      if (code !== 0) root.errorText = "Could not list keyboard layouts (xkbcli exited with " + code + ")"
    }
  }

  // ---- Small building blocks for the Settings section ----
  component SettingLabel: Text {
    textFormat: Text.PlainText
    color: root.dim(0.75)
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }

  component Chip: CursorSurface {
    id: chip
    property string label: ""
    property bool selected: false
    // A button rather than a choice: clickable while selected too.
    property bool action: false
    signal picked()

    width: chipText.implicitWidth + Style.space(18)
    height: chipText.implicitHeight + Style.space(10)
    current: selected
    outline: !selected
    hasCursor: chipMouse.containsMouse
    foreground: root.fg
    accent: Commons.Color.accent

    Text {
      id: chipText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: chip.label
      color: chip.selected ? Commons.Color.accent : root.fg
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: chip.selected
    }

    MouseArea {
      id: chipMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: if (!chip.selected || chip.action) chip.picked()
    }
  }

  // ---- Bar button ----
  implicitWidth: barButton.implicitWidth
  implicitHeight: barButton.implicitHeight

  // The bar draws BCLanguage the way Omarchy draws its own status icons (battery,
  // network, audio): a monochrome Nerd Font glyph in the bar's foreground color,
  // with the language code beside it as the icon's label.
  readonly property string barGlyph: "\u{F030C}" // md-keyboard
  readonly property bool codeOnly: labelStyle === "Code only" && currentCode !== ""
  readonly property Item barButton: codeOnly ? codeButton : button
  readonly property string barTooltip: (root.activeKeymap || "Keyboard language") + (root.active.length > 1 ? "\nRight-click or scroll to switch" : "")

  function barPressed(b) {
    if (b === Qt.RightButton || b === Qt.MiddleButton) root.switchTo("next")
    else root.toggle()
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    visible: !root.codeOnly
    bar: root.bar
    text: root.barGlyph
    labelText: root.currentCode !== "" && root.labelStyle !== "Icon only" && !vertical ? root.currentCode : ""
    tooltipText: root.barTooltip
    onPressed: function(b) { root.barPressed(b) }
    onWheelMoved: function(delta) { root.switchTo(delta < 0 ? "next" : "prev") }
  }

  // "Code only": plain text, like Omarchy's built-in keyboard label.
  WidgetButton {
    id: codeButton
    anchors.fill: parent
    visible: root.codeOnly
    bar: root.bar
    text: root.currentCode
    fontSize: Style.font.caption
    horizontalMargin: 6
    tooltipText: root.barTooltip
    onPressed: function(b) { root.barPressed(b) }
    onWheelMoved: function(delta) { root.switchTo(delta < 0 ? "next" : "prev") }
  }

  // ---- Popup ----
  KeyboardPanel {
    id: panel
    anchorItem: root.barButton
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: searchField
    contentWidth: panel.fittedContentWidth(Style.space(460))
    contentHeight: panel.fittedContentHeight(panelColumn.implicitHeight, Style.space(1100))

    Column {
      id: panelColumn
      anchors.fill: parent
      spacing: Style.space(10)

      // Header
      Item {
        width: parent.width
        implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight)

        Text {
          id: heroIcon
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.barGlyph
          color: root.fg
          font.family: root.fontFamily
          font.pixelSize: Math.round(Style.font.display * 1.25)
        }

        Column {
          id: heroLabels
          anchors.left: heroIcon.right
          anchors.leftMargin: Style.space(14)
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          Text {
            textFormat: Text.PlainText
            text: "BCLanguage"
            color: root.fg
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
            width: parent.width
            elide: Text.ElideRight
          }

          Text {
            textFormat: Text.PlainText
            text: root.activeKeymap.toUpperCase()
            visible: text !== ""
            color: root.dim(0.68)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 1.2
            width: parent.width
            elide: Text.ElideRight
          }
        }
      }

      PanelSeparator { foreground: root.fg }

      // Active languages
      PanelSectionHeader {
        text: "ACTIVE"
        foreground: root.fg
        fontFamily: root.fontFamily
      }

      Column {
        width: parent.width
        spacing: Style.space(2)

        Repeater {
          model: root.active

          CursorSurface {
            id: row
            required property var modelData
            required property int index
            readonly property bool isCurrent: index === root.activeIndex

            width: parent.width
            height: rowLabel.implicitHeight + Style.space(14)
            current: isCurrent
            hasCursor: rowMouse.containsMouse
            foreground: root.fg
            accent: Commons.Color.accent

            MouseArea {
              id: rowMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.switchTo(row.index)
            }

            Text {
              id: rowCode
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.leftMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(34)
              text: row.modelData.code
              color: row.isCurrent ? Commons.Color.accent : root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }

            Text {
              id: rowLabel
              textFormat: Text.PlainText
              anchors.left: rowCode.right
              anchors.right: rowActions.left
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              text: row.modelData.description + (row.index === 0 ? "  · shortcuts" : "")
              color: root.fg
              elide: Text.ElideRight
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }

            Row {
              id: rowActions
              anchors.right: parent.right
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(10)

              Text {
                textFormat: Text.PlainText
                // Never offer to put a non-Latin layout first: Hyprland reads
                // keybindings from the first layout.
                visible: row.index > 1 || (row.index === 1 && LanguageModel.isLatin(row.modelData.layout))
                text: "󰁝"
                color: upMouse.containsMouse ? Commons.Color.accent : root.dim(0.6)
                font.family: root.fontFamily
                font.pixelSize: Style.font.icon
                MouseArea {
                  id: upMouse
                  anchors.fill: parent
                  anchors.margins: -4
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.moveUp(row.index)
                }
              }

              Text {
                textFormat: Text.PlainText
                visible: root.active.length > 1
                text: "󰅖"
                color: delMouse.containsMouse ? Commons.Color.urgent : root.dim(0.6)
                font.family: root.fontFamily
                font.pixelSize: Style.font.icon
                MouseArea {
                  id: delMouse
                  anchors.fill: parent
                  anchors.margins: -4
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.removeAt(row.index)
                }
              }
            }
          }
        }
      }

      // Settings
      PanelSectionHeader {
        text: "SETTINGS"
        foreground: root.fg
        fontFamily: root.fontFamily
      }

      SettingLabel { text: "Position on top bar" }
      Flow {
        width: parent.width
        spacing: Style.space(6)
        Repeater {
          model: {
            const chips = [{ label: "Left", value: "left" }, { label: "Center left", value: "centerBegin" }, { label: "Center", value: "center" },
              { label: "Center right", value: "centerEnd" }, { label: "Right", value: "right" }]
            const here = root.placement.section
            if (here !== "" && !chips.some(function(c) { return c.value === here }))
              chips.push({ label: here, value: here })
            return chips
          }
          Chip {
            required property var modelData
            label: modelData.label
            selected: root.placement.section === modelData.value
            onPicked: root.moveTo(modelData.value, modelData.value === "center" ? "Next to clock" : "End")
          }
        }
      }
      Flow {
        width: parent.width
        spacing: Style.space(6)
        visible: root.placement.section !== ""
        Repeater {
          model: root.clockInSection ? ["Start", "Next to clock", "End"] : ["Start", "End"]
          Chip {
            required property var modelData
            label: modelData
            selected: root.order === modelData
            onPicked: root.moveTo(root.placement.section, modelData)
          }
        }
      }

      SettingLabel { text: "Bar label" }
      Flow {
        width: parent.width
        spacing: Style.space(6)
        Repeater {
          model: root.labelOptions
          Chip {
            required property var modelData
            label: modelData
            selected: root.labelStyle === modelData
            onPicked: root.setSetting("label", modelData)
          }
        }
      }

      SettingLabel { text: "Keybindings" }
      Repeater {
        model: [
          { title: "Switch to next language", key: "nextLanguageKey", value: root.nextLanguageKey, status: root.nextKeyStatus, fallback: "SUPER + SHIFT + K",
            command: "languagectl switch next" },
          { title: "Open keyboard languages panel", key: "panelKey", value: root.panelKey, status: root.panelKeyStatus, fallback: "SUPER + CTRL + ALT + K",
            command: "omarchy-shell -q blackcodesh.bclanguage toggle" }
        ]

        Item {
          id: keyRow
          required property var modelData
          readonly property bool enabledKey: modelData.value.trim() !== ""
          readonly property bool conflict: modelData.status && modelData.status.status === "conflict"

          width: parent.width
          implicitHeight: keyColumn.implicitHeight + Style.space(6)

          Column {
            id: keyColumn
            anchors.left: parent.left
            anchors.right: keyToggle.left
            anchors.rightMargin: Style.space(8)
            spacing: Style.space(3)

            Text {
              textFormat: Text.PlainText
              width: parent.width
              wrapMode: Text.Wrap
              text: keyRow.modelData.title
              color: keyRow.conflict ? Commons.Color.urgent : root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              wrapMode: Text.Wrap
              text: keyRow.enabledKey ? keyRow.modelData.value.toUpperCase() : "Off"
              color: keyRow.conflict ? Commons.Color.urgent : root.dim(0.75)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              visible: keyRow.conflict
              wrapMode: Text.Wrap
              text: "Already used by \"" + (keyRow.modelData.status ? keyRow.modelData.status.conflict : "") + "\" · left off"
              color: Commons.Color.urgent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              wrapMode: Text.WrapAnywhere
              text: "Runs: " + keyRow.modelData.command
              color: root.dim(0.55)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          Chip {
            id: keyToggle
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            action: true
            label: keyRow.enabledKey ? "On" : "Off"
            selected: keyRow.enabledKey && !keyRow.conflict
            onPicked: root.setSetting(keyRow.modelData.key, keyRow.enabledKey ? "" : keyRow.modelData.fallback)
          }
        }
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WrapAnywhere
        text: "Change a key:\n  omarchy bar set " + root.moduleName + " nextLanguageKey \"SUPER + ALT + L\"\n  omarchy bar set " + root.moduleName + " panelKey \"SUPER + CTRL + ALT + J\""
        color: root.dim(0.55)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }

      SettingLabel { text: "Omarchy's keyboard label" }
      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: root.builtinOnBar
          ? "Omarchy's own keyboard label is on the bar too, so the language shows twice."
          : (root.replacedBuiltin ? "BCLanguage has taken its place on the bar." : "Not on the bar.")
        color: root.dim(0.75)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
      Flow {
        width: parent.width
        spacing: Style.space(6)
        visible: (root.builtinOnBar && root.placement.index !== -1) || root.replacedBuiltin
        Chip {
          action: true
          label: root.builtinOnBar ? "Replace it with BCLanguage" : "Put Omarchy's label back"
          onPicked: root.run([root.builtinOnBar ? "replace-builtin" : "restore-builtin"])
        }
      }

      SettingLabel { text: "Remove" }
      Flow {
        width: parent.width
        spacing: Style.space(6)
        Chip {
          id: removeChip
          property bool armed: false
          action: true
          label: armed ? "Click again to remove BCLanguage" : "Remove BCLanguage"
          selected: armed
          onPicked: {
            if (!armed) { armed = true; disarm.restart(); return }
            armed = false
            root.close()
            if (root.bar) root.bar.run(Util.shellQuote(root.ctl) + " uninstall && omarchy plugin remove " + root.moduleName + " --yes")
          }
          Timer { id: disarm; interval: 4000; onTriggered: removeChip.armed = false }
        }
      }
      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: "Takes off its shortcuts, puts Omarchy's label back if it replaced it, and removes the plugin. Your languages stay (Setup > Keyboard)."
        color: root.dim(0.55)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }

      PanelSeparator { foreground: root.fg }

      // Add language
      PanelSectionHeader {
        text: "ADD LANGUAGE  ·  " + root.catalog.length + " LAYOUTS"
        foreground: root.fg
        fontFamily: root.fontFamily
      }

      TextField {
        id: searchField
        width: parent.width
        enabled: root.opened
        readOnly: !root.opened
        foreground: root.fg
        placeholderText: "Search: Arabic, عربي, French, 日本語…"
        onTextChanged: root.query = text

        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) {
            if (text !== "") text = ""
            else root.close()
            event.accepted = true
          } else if (event.key === Qt.Key_Down) {
            root.resultIndex = Math.min(root.results.length - 1, root.resultIndex + 1)
            resultList.positionViewAtIndex(root.resultIndex, ListView.Contain)
            event.accepted = true
          } else if (event.key === Qt.Key_Up) {
            root.resultIndex = Math.max(0, root.resultIndex - 1)
            resultList.positionViewAtIndex(root.resultIndex, ListView.Contain)
            event.accepted = true
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (root.query !== "") root.addEntry(root.results[root.resultIndex])
            event.accepted = true
          } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            root.switchPanel(event.key === Qt.Key_Backtab ? -1 : 1)
            event.accepted = true
          }
        }
      }

      ListView {
        id: resultList
        width: parent.width
        height: Style.space(150)
        clip: true
        model: root.results
        boundsBehavior: Flickable.StopAtBounds

        delegate: CursorSurface {
          id: result
          required property var modelData
          required property int index

          width: ListView.view.width
          height: resultLabel.implicitHeight + Style.space(12)
          hasCursor: resultMouse.containsMouse || (root.query !== "" && root.resultIndex === index)
          foreground: root.fg
          accent: Commons.Color.accent

          Text {
            id: resultCode
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.leftMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(34)
            text: result.modelData.code
            color: root.dim(0.75)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
          }

          Text {
            id: resultLabel
            textFormat: Text.PlainText
            anchors.left: resultCode.right
            anchors.right: resultAdd.left
            anchors.rightMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            text: result.modelData.description + (result.modelData.native && !result.modelData.variant ? "  " + result.modelData.native.split(" ")[0] : "")
            color: root.fg
            elide: Text.ElideRight
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }

          Text {
            id: resultAdd
            textFormat: Text.PlainText
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            text: "󰐕"
            color: result.hasCursor ? Commons.Color.accent : root.dim(0.55)
            font.family: root.fontFamily
            font.pixelSize: Style.font.icon
          }

          MouseArea {
            id: resultMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.addEntry(result.modelData)
          }
        }
      }

      Text {
        width: parent.width
        visible: root.noticeText !== "" && root.errorText === ""
        textFormat: Text.PlainText
        text: root.noticeText
        color: root.dim(0.75)
        wrapMode: Text.Wrap
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }

      Text {
        width: parent.width
        visible: root.errorText !== ""
        textFormat: Text.PlainText
        text: root.errorText
        color: Commons.Color.urgent
        wrapMode: Text.Wrap
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }
}
