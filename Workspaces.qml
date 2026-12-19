import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "omarchy.workspaces"

  // Every monitor has workspaces 1-10 of its own, which Hyprland numbers in a
  // block of ten per monitor: 1-10, 11-20, and so on (see
  // default/hypr/monitor-workspaces.lua). Each bar shows its own monitor's block,
  // numbered 1-10, and the one that monitor shows, whichever monitor has focus.
  readonly property int slots: 10

  readonly property var monitor: {
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    return screen ? Hyprland.monitorFor(screen) : Hyprland.focusedMonitor
  }
  readonly property string monitorName: root.monitor ? root.monitor.name : ""

  // Connector -> block, from the file Hyprland keeps them in.
  property var blocks: ({})

  function readBlocks(text) {
    var next = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    root.blocks = next
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitors/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readBlocks(text())
    onLoadFailed: root.readBlocks("")
  }

  function blockOf(id) {
    return Math.floor((id - 1) / root.slots)
  }

  function slotOf(id) {
    return (id - 1) % root.slots + 1
  }

  function activeWorkspaceId() {
    return root.monitor && root.monitor.activeWorkspace ? root.monitor.activeWorkspace.id : -1
  }

  // Until Hyprland has written the file, the workspace a monitor shows is in
  // its own block.
  readonly property int block: {
    var block = root.blocks[root.monitorName]
    if (block !== undefined) return block
    var active = root.activeWorkspaceId()
    return active > 0 ? root.blockOf(active) : 0
  }

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }

    return null
  }

  // The first five of the monitor's own, and any of the rest that exist. After
  // them come workspaces that are only visiting: those of a monitor that is
  // unplugged, which had no room to join this one's.
  function workspaceIds() {
    var base = root.block * root.slots
    var ids = [base + 1, base + 2, base + 3, base + 4, base + 5]
    var guests = []
    var values = Hyprland.workspaces.values

    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id <= 0) continue
      if (root.blockOf(id) === root.block) {
        if (ids.indexOf(id) === -1) ids.push(id)
      } else if (values[i].monitor && values[i].monitor.name === root.monitorName) {
        guests.push(id)
      }
    }

    ids.sort(function(left, right) { return left - right })
    guests.sort(function(left, right) { return left - right })
    return ids.concat(guests)
  }

  // Optional names, from this widget's entry in shell.json: "name1".."name10"
  // apply on every monitor, and "name1@DP-3" on that monitor only.
  function nameOf(id) {
    if (root.blockOf(id) !== root.block) return ""
    var key = "name" + root.slotOf(id)
    var name = root.setting(key + "@" + root.monitorName, root.setting(key, ""))
    return String(name).replace(/\s+/g, " ").trim().slice(0, 24)
  }

  // Right-clicking a workspace opens a box to name it, on this monitor only.
  property int renameId: -1
  property Item renameAnchor: null
  property bool renameOpen: false
  function close() { root.renameOpen = false }

  function openRename(id, anchor) {
    if (root.blockOf(id) !== root.block) return
    root.renameId = id
    root.renameAnchor = anchor
    renameField.text = root.nameOf(id)
    root.renameOpen = true
    renameField.selectAll()
  }

  function saveName(text) {
    var key = "name" + root.slotOf(root.renameId) + "@" + root.monitorName
    var name = String(text).replace(/\s+/g, " ").trim()
    root.close()
    if (name !== root.nameOf(root.renameId) && root.bar)
      root.bar.run("omarchy-bar set patrick.workspaces " + Util.shellQuote(key) + " " + Util.shellQuote(name))
  }

  // For a hotkey: names the workspace in front of the user.
  function renameFocused() {
    if (root.renameOpen) root.close()
    else if (root.monitor && root.monitor.focused) root.openRename(root.activeWorkspaceId(), null)
  }

  // A plain PopupCard never gets the keyboard; this one takes it as it opens.
  KeyboardPanel {
    id: renamePopup
    focusTarget: renameField
    anchorItem: root.renameAnchor || root
    bar: root.bar
    owner: root
    open: root.renameOpen
    contentWidth: renamePopup.fittedContentWidth(Style.space(240))
    contentHeight: renamePopup.fittedContentHeight(renameColumn.implicitHeight)

    Column {
      id: renameColumn
      width: parent.width
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: "Name workspace " + (root.renameId > 0 ? root.slotOf(root.renameId) : "")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }

      TextField {
        id: renameField
        width: parent.width
        maximumLength: 24
        foreground: Commons.Color.popups.text
        placeholderText: "Empty for no name"
        onAccepted: root.saveName(text)
        Keys.onEscapePressed: root.close()
      }
    }
  }

  // Omarchy's dock rules, for the windows no desktop entry names as its class:
  // terminal apps and web apps.
  readonly property var claimingEntries: {
    var values = DesktopEntries.applications.values
    var out = { terminal: [], web: [] }
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      var exec = String(entry.execString || "")
      if (entry.runInTerminal || exec.indexOf("--app-id=") >= 0) out.terminal.push(entry)
      if (String(entry.startupClass || "").indexOf("chrome-") === 0) out.web.push(entry)
    }
    return out
  }

  function entryForAppId(appId) {
    var entry = DesktopEntries.heuristicLookup(appId)
    if (entry) return entry
    var i
    for (i = 0; i < root.claimingEntries.terminal.length; i++) {
      entry = root.claimingEntries.terminal[i]
      if (String(entry.execString || "").split(/\s+/).indexOf("--app-id=" + appId) >= 0) return entry
      var program = String((entry.command || [])[0] || "").split("/").pop()
      if (program && entry.runInTerminal && appId === "org.omarchy." + program) return entry
    }
    var end = appId.indexOf("__")
    if (appId.indexOf("chrome-") === 0 && end > 7) {
      for (i = 0; i < root.claimingEntries.web.length; i++) {
        entry = root.claimingEntries.web[i]
        if (String(entry.startupClass).indexOf(appId.slice(0, end + 2)) === 0) return entry
      }
    }
    return null
  }

  // An app id is whatever the window says it is, so only one that looks like
  // an icon name is looked up as one.
  function iconFor(entry, appId) {
    var icon = String((entry && entry.icon) || "")
    if (icon.charAt(0) === "/") return Util.fileUrl(icon)
    var names = icon ? [icon] : []
    if (/^[A-Za-z0-9][A-Za-z0-9._+-]*$/.test(appId)) {
      names.push(appId)
      if (appId.indexOf("org.omarchy.") === 0) names.push(appId.slice(12), "omarchy")
    }
    for (var i = 0; i < names.length; i++) {
      var path = Quickshell.iconPath(names[i], true)
      if (path) return path
    }
    return Quickshell.iconPath("application-x-executable", true)
  }

  // One entry per app open on a workspace, with all of its windows.
  function appsOn(workspace) {
    var apps = []
    var windows = workspace ? workspace.toplevels.values : []
    for (var i = 0; i < windows.length; i++) {
      var window = windows[i].wayland
      var appId = String((window && window.appId) || "")
      if (!appId) continue
      var entry = root.entryForAppId(appId)
      var key = entry ? entry.id : appId
      var app = null
      for (var j = 0; j < apps.length; j++) if (apps[j].key === key) app = apps[j]
      if (!app) {
        app = { key: key, name: entry ? entry.name : appId, icon: root.iconFor(entry, appId), windows: [] }
        apps.push(app)
      }
      app.windows.push(window)
    }
    return apps
  }

  function tooltipFor(app) {
    return app.windows.slice(0, 10).map(function(window) {
      var title = String(window.title || app.name)
      return title.length > 80 ? title.slice(0, 79) + "…" : title
    }).join("\n")
  }

  // Goes to the app's window, or on to its next one when it is already focused.
  function activateApp(app) {
    var next = 0
    for (var i = 0; i < app.windows.length; i++)
      if (app.windows[i].activated) next = (i + 1) % app.windows.length
    if (app.windows[next]) app.windows[next].activate()
  }

  function dispatch(expression) {
    Hyprland.dispatch(expression)
  }

  function focusWorkspace(id) {
    if (root.blockOf(id) === root.block) {
      root.dispatch("o.workspaces.focus(" + root.slotOf(id) + ", \"" + root.monitorName + "\")")
    } else {
      root.dispatch("hl.dsp.focus({ workspace = \"" + id + "\" })")
    }
  }

  // A wheel notch moves one entry along the row, and a touchpad adds up its
  // smaller deltas until they make a notch's worth.
  property real wheelAccumulator: 0

  function scrollWorkspaces(delta) {
    var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
    root.wheelAccumulator = wheel.remainder
    if (wheel.steps === 0) return

    // Holds at either end rather than wrapping, so a touchpad swipe that runs
    // long stops on the last workspace.
    var ids = root.workspaceIds()
    var index = ids.indexOf(root.activeWorkspaceId())
    if (index === -1) return
    var target = ids[Util.clamp(index - wheel.steps, 0, ids.length - 1)]
    if (target !== ids[index]) root.focusWorkspace(target)
  }

  // The workspace each monitor shows carries its layout: a square tiles, a
  // circle scrolls, and a triangle floats. Clicking it cycles to the next one,
  // as Super + L does.
  property string activeMode: "dwindle"
  property bool modeStale: false

  function modeGlyph(mode) {
    if (mode === "scrolling") return "󰝥"
    if (mode === "floating") return "󰔶"
    return "󱓻"
  }

  // A layout only changes through the layout commands, which ask for a refresh,
  // or a config reload, so each workspace's mode is read once and cached rather
  // than running the script on every workspace switch.
  property var modeCache: ({})
  property int modeGeneration: 0
  property int modeProcWorkspace: -1
  property int modeProcGeneration: 0

  function showActiveMode() {
    var mode = root.modeCache[root.activeWorkspaceId()]
    if (mode !== undefined) root.activeMode = mode
    else readMode()
  }

  function readMode() {
    if (modeProc.running) {
      root.modeStale = true
      return
    }
    var id = root.activeWorkspaceId()
    if (id === -1) return
    root.modeProcWorkspace = id
    root.modeProcGeneration = root.modeGeneration
    modeProc.command = ["omarchy-hyprland-workspace-layout-current", String(id)]
    modeProc.running = true
  }

  function refresh() {
    root.modeCache = ({})
    root.modeGeneration++
    readMode()
  }

  // The layout commands act on the focused workspace, so a click on another
  // monitor's bar focuses that monitor first.
  function cycleLayout() {
    if (!root.bar) return
    var command = "omarchy-hyprland-workspace-layout-toggle"
    if (root.monitor && !root.monitor.focused) {
      command = "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + root.monitorName + "\" })") + " >/dev/null && " + command
    }
    root.bar.run(command)
  }

  Component.onCompleted: refresh()
  onMonitorChanged: root.showActiveMode()

  Connections {
    target: root.monitor
    function onActiveWorkspaceChanged() { root.showActiveMode() }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") root.refresh()
      // Quickshell credits every workspace switch to the focused monitor, as
      // the event doesn't say which one switched, and misses the workspace a
      // monitor falls back to when its own is moved away. Moving workspaces
      // between monitors switches the others, so ask Hyprland for the truth.
      // A workspace that changes number is only learned by asking too. Every
      // bar shares what Hyprland answers, so one asks after a plain switch.
      var switched = name === "workspacev2" && root.monitor !== null && root.monitor.focused
      if (switched || name === "moveworkspacev2" || name === "changeworkspaceid") {
        Hyprland.refreshMonitors()
        Hyprland.refreshWorkspaces()
      }
    }
  }

  Process {
    id: modeProc
    stdout: StdioCollector {
      onStreamFinished: {
        var mode = text.trim()
        // A read that started before a refresh may predate the change.
        if (!mode || root.modeProcGeneration !== root.modeGeneration) return
        root.modeCache[root.modeProcWorkspace] = mode
        if (root.modeProcWorkspace === root.activeWorkspaceId()) root.activeMode = mode
      }
    }
    onExited: {
      if (!root.modeStale) return
      root.modeStale = false
      // Deferred: the process still reports running while it signals exit.
      Qt.callLater(root.showActiveMode)
    }
  }

  // Super + L and the default layout change the mode without a focus change,
  // so they ask every bar to read it again.
  ShellIpc {
    target: "omarchy.workspaces"

    function refresh(): void { root.broadcast("refresh") }
    function rename(): void { root.broadcast("renameFocused") }
  }

  readonly property real trailingGap: root.vertical ? 0 : Style.spaceReal(1.5)

  implicitWidth: grid.implicitWidth + trailingGap
  implicitHeight: grid.implicitHeight

  GridLayout {
    id: grid
    anchors.fill: parent
    anchors.rightMargin: root.trailingGap
    columns: root.vertical ? 1 : root.workspaceIds().length
    columnSpacing: root.vertical ? 0 : Style.space(1)
    rowSpacing: root.vertical ? Style.space(2) : 0

    Repeater {
      model: root.workspaceIds()

      GridLayout {
        id: cell
        required property int modelData
        required property int index

        readonly property var workspace: root.workspaceById(modelData)
        readonly property var apps: root.appsOn(workspace)
        readonly property string name: root.nameOf(modelData)
        readonly property bool occupied: workspace !== null && workspace.toplevels.values.length > 0
        readonly property bool shown: root.monitor !== null && root.monitor.activeWorkspace !== null && root.monitor.activeWorkspace.id === modelData
        readonly property int slot: root.slotOf(modelData)
        readonly property bool firstGuest: root.blockOf(modelData) !== root.block && index > 0 && root.blockOf(root.workspaceIds()[index - 1]) === root.block

        // A gap sets visiting workspaces apart from the monitor's own.
        Layout.leftMargin: firstGuest && !root.vertical ? Style.space(6) : 0
        Layout.topMargin: firstGuest && root.vertical ? Style.space(6) : 0
        // Room after the icons, so they read as belonging to the number before them.
        Layout.rightMargin: !root.vertical && (apps.length > 0 || name !== "") ? Style.space(6) : 0

        columns: root.vertical ? 1 : -1
        columnSpacing: 0
        rowSpacing: 0

        WidgetButton {
          bar: root.bar
          id: numberButton
          readonly property string number: cell.slot === root.slots ? "0" : String(cell.slot)
          text: number
          labelVisible: !cell.shown
          // A vertical bar has no room for the name, so it goes in the tooltip.
          tooltipText: root.vertical ? cell.name : ""
          opacity: cell.occupied || cell.shown ? 1 : 0.5
          horizontalMargin: 6
          verticalPadding: 6
          fixedWidth: root.vertical ? root.barSize : Style.space(20)
          fixedHeight: root.barSize
          onPressed: function(button) {
            if (button === Qt.RightButton) root.openRename(cell.modelData, numberButton)
            else if (cell.shown) root.cycleLayout()
            else root.focusWorkspace(cell.modelData)
          }
          onWheelMoved: function(delta) { root.scrollWorkspaces(delta) }

          // The layout's shape, with the number cut out of it in the bar's color.
          OpticalGlyph {
            id: shape
            visible: cell.shown
            anchors.centerIn: parent
            width: Style.space(18)
            height: width
            text: root.modeGlyph(root.activeMode)
            fontFamily: numberButton.fontFamily
            paintedSize: root.activeMode === "floating" ? width : Style.space(16)
            color: numberButton.foreground
            scale: numberButton.pressScale

            // Measured large, since the bounds come back in whole pixels.
            TextMetrics {
              id: digitMetrics
              font.family: digit.font.family
              font.bold: true
              font.pixelSize: digit.font.pixelSize * 100
              text: digit.text
            }

            Text {
              id: digit
              textFormat: Text.PlainText
              // Placed between pixels, so it can sit dead center.
              renderType: Text.QtRendering
              anchors.verticalCenter: parent.verticalCenter
              // Centers the digit itself, not the cell the font gives it.
              x: parent.width / 2 - (digitMetrics.tightBoundingRect.x + digitMetrics.tightBoundingRect.width / 2) / 100
              // A triangle's room is in its lower half.
              anchors.verticalCenterOffset: root.activeMode === "floating" ? Style.space(2) : 0
              text: numberButton.number
              color: Qt.rgba(Commons.Color.bar.background.r, Commons.Color.bar.background.g, Commons.Color.bar.background.b, 1)
              font.family: numberButton.fontFamily
              font.pixelSize: root.activeMode === "floating" ? Style.space(9) : Style.space(11)
              font.bold: true
            }
          }
        }

        WidgetButton {
          id: nameButton
          visible: !root.vertical && cell.name !== ""
          bar: root.bar
          text: cell.name
          opacity: cell.occupied || cell.shown ? 1 : 0.5
          horizontalMargin: 2
          fixedHeight: root.barSize
          onPressed: function(button) {
            if (button === Qt.RightButton) root.openRename(cell.modelData, nameButton)
            else root.focusWorkspace(cell.modelData)
          }
          onWheelMoved: function(delta) { root.scrollWorkspaces(delta) }
        }

        Repeater {
          model: cell.apps

          WidgetButton {
            id: appButton
            required property var modelData

            bar: root.bar
            labelVisible: false
            hasVisualContent: true
            tooltipText: root.tooltipFor(modelData)
            fixedWidth: root.vertical ? root.barSize : Style.space(18)
            fixedHeight: root.vertical ? Style.space(18) : root.barSize
            onPressed: function() { root.activateApp(modelData) }
            onWheelMoved: function(delta) { root.scrollWorkspaces(delta) }

            Image {
              anchors.centerIn: parent
              width: Style.space(14)
              height: width
              source: appButton.modelData.icon
              sourceSize: Qt.size(width * 2, height * 2)
              fillMode: Image.PreserveAspectFit
              asynchronous: true
              scale: appButton.pressScale
            }
          }
        }
      }
    }
  }
}
