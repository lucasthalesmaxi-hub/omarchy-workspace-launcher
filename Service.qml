import QtQuick
import Quickshell
import Quickshell.Io
import "ServiceLink.js" as ServiceLink

// Shared background status service: one instance per shell, independent of
// how many monitors/bar widgets show Workspace Launcher.
//
// It polls `bin/launch-setup --status` in the background and keeps the
// sanitized per-app statuses, warnings and counters in memory, so the widget
// and icon can reflect reality without running Python + hyprctl from scratch
// on every click or popup open. Widgets push their resolved arguments
// (config path, active profile, manifest setting overrides) via configure();
// every widget reading this state re-renders automatically when it changes.
//
// If the service is unavailable (minimal shell/replacement bar), BarWidget.qml
// keeps its original on-demand status process as fallback.
Item {
  id: root
  visible: false
  width: 0
  height: 0

  // Injected by the shell's service loader.
  property var shell: null
  property var manifest: null
  property var pluginRegistry: null
  property var barWidgetRegistry: null
  property string omarchyPath: ""

  readonly property string pluginId: "ltm.workspace-launcher"
  readonly property string pluginDir: {
    var url = String(Qt.resolvedUrl("."))
    var path = url.indexOf("file://") === 0 ? decodeURIComponent(url.slice(7)) : url
    return path.replace(/\/+$/, "")
  }
  readonly property string launcherScript: root.pluginDir + "/bin/launch-setup"
  readonly property string homeDir: Quickshell.env("HOME") || ""
  readonly property string configHome: {
    var xdg = String(Quickshell.env("XDG_CONFIG_HOME") || "").trim()
    if (xdg !== "" && xdg.charAt(0) === "/") return xdg.replace(/\/+$/, "")
    return root.homeDir + "/.config"
  }
  readonly property string rulesPath: root.configHome + "/hypr/workspace-launcher.lua"
  readonly property int refreshIntervalMs: 10000
  readonly property int maxStatusBytes: 262144
  readonly property int maxStatusEntries: 64
  readonly property int maxSettingArgs: 64
  readonly property int maxSettingBytes: 131072

  // Pushed by the bar widgets through configure(args): argv entries after
  // `launch-setup --status` (config path, active profile, setting overrides).
  property var statusArgs: []
  property string configSignature: ""
  property bool configured: false

  // Sanitized live state shared by every widget.
  property var statuses: ({})
  property var warnings: ({})
  property var items: []
  property bool refreshing: false
  property bool refreshPending: false
  property string lastError: ""
  property bool hasLoaded: false
  property real lastUpdatedAt: 0
  property bool statusStarted: false
  property bool rulesPresent: false
  // Incremented by requestWizard() (panel/IPC) so the focused bar widget opens
  // its existing setup wizard in the bar popup.
  property int wizardRequestSerial: 0
  // Daily reminder settings pushed by the bar widget (manifest settings).
  property string reminderMode: "Off"
  property int reminderAfterHour: 9
  property int reminderRepeatMinutes: 60
  property bool reminderConfigured: false
  property bool reminderRunning: false
  property string reminderLastError: ""

  readonly property int totalCount: root.items.length
  readonly property int openCount: root.countStatus("open")
  readonly property int launchingCount: root.countStatus("launching")
  readonly property int missingCount: root.countStatus("missing")
  readonly property int warningItemCount: root.countWarnings()
  readonly property int missingExecutableCount: root.countWarningCode("missing_executable")
  readonly property int unknownClassCount: root.countWarningCode("unknown_class")
  readonly property bool hasWarnings: root.warningItemCount > 0
  readonly property bool rulesAlert: !root.rulesPresent && root.hasLoaded && root.totalCount > 0
  readonly property bool hasProblems: root.lastError !== "" || root.hasWarnings || root.rulesAlert

  function countStatus(status) {
    var count = 0
    for (var i = 0; i < root.items.length; i++) {
      if (root.items[i] && root.items[i].status === status) count++
    }
    return count
  }

  function countWarnings() {
    var count = 0
    for (var i = 0; i < root.items.length; i++) {
      var item = root.items[i]
      if (item && Array.isArray(item.warnings) && item.warnings.length > 0) count++
    }
    return count
  }

  function countWarningCode(code) {
    var count = 0
    for (var i = 0; i < root.items.length; i++) {
      var item = root.items[i]
      if (item && Array.isArray(item.warnings) && item.warnings.indexOf(code) !== -1) count++
    }
    return count
  }

  function resetStatus() {
    root.statuses = ({})
    root.warnings = ({})
    root.items = []
    root.lastError = ""
    root.hasLoaded = false
    root.lastUpdatedAt = 0
    root.refreshPending = false
  }

  function failStatus(message) {
    root.statuses = ({})
    root.warnings = ({})
    root.items = []
    root.lastError = String(message || "status_failed").slice(0, 200)
    root.hasLoaded = false
    root.lastUpdatedAt = Date.now()
  }

  function configure(args) {
    if (!Array.isArray(args) || args.length > root.maxSettingArgs) return false
    var clean = []
    var total = 0
    for (var i = 0; i < args.length; i++) {
      if (typeof args[i] !== "string") return false
      total += args[i].length
      if (total > root.maxSettingBytes) return false
      clean.push(args[i])
    }
    var signature = JSON.stringify(clean)
    if (signature === root.configSignature) return false
    root.configSignature = signature
    root.statusArgs = clean
    root.configured = true
    root.resetStatus()
    if (statusProcess.running) {
      root.refreshPending = true
    } else {
      root.refresh()
    }
    return true
  }

  function statusCommand() {
    var cmd = [root.launcherScript, "--status"]
    for (var i = 0; i < root.statusArgs.length; i++) cmd.push(root.statusArgs[i])
    return cmd
  }

  function refresh() {
    if (!root.configured) return
    if (statusProcess.running) {
      root.refreshPending = true
      return
    }
    root.refreshPending = false
    root.refreshing = true
    statusProcess.command = root.statusCommand()
    statusProcess.running = true
  }

  function refreshIfStale(maxAgeMs) {
    if (!root.configured || root.refreshing || statusProcess.running) return
    var maxAge = Number(maxAgeMs)
    if (!isFinite(maxAge) || maxAge < 0) maxAge = 0
    var age = Date.now() - root.lastUpdatedAt
    if (root.hasLoaded && root.lastError === "" && root.lastUpdatedAt > 0 && age >= 0 && age < maxAge) return
    root.refresh()
  }

  function applyStatus(raw) {
    var text = String(raw || "")
    if (text.length > root.maxStatusBytes) {
      root.failStatus("invalid_status")
      return
    }
    var parsed
    try {
      parsed = JSON.parse(text)
    } catch (e) {
      root.failStatus("invalid_status")
      return
    }
    var list = null
    if (Array.isArray(parsed)) {
      list = parsed
    } else if (parsed && typeof parsed === "object") {
      if (Array.isArray(parsed.apps)) {
        list = parsed.apps
      } else if (typeof parsed.error === "string") {
        root.failStatus(parsed.error)
        return
      }
    }
    if (!Array.isArray(list)) {
      root.failStatus("invalid_status")
      return
    }
    var map = {}
    var warningMap = {}
    var entries = []
    var allowed = ["open", "launching", "missing", "unknown", "closed"]
    for (var i = 0; i < list.length && i < root.maxStatusEntries; i++) {
      var item = list[i]
      if (!item || typeof item !== "object" || Array.isArray(item)) continue
      var name = typeof item.name === "string" ? item.name : ""
      var status = typeof item.status === "string" ? item.status : ""
      if (!name || name.length > 80 || allowed.indexOf(status) === -1) continue
      map[name] = status
      var listWarnings = []
      if (Array.isArray(item.warnings)) {
        for (var j = 0; j < item.warnings.length; j++) {
          if (item.warnings[j] === "missing_executable" || item.warnings[j] === "unknown_class") {
            if (listWarnings.indexOf(item.warnings[j]) === -1) listWarnings.push(item.warnings[j])
          }
        }
      }
      warningMap[name] = listWarnings
      entries.push({
        name: name,
        status: status,
        workspace: typeof item.workspace === "string" ? item.workspace.slice(0, 64) : "",
        warnings: listWarnings
      })
    }
    root.statuses = map
    root.warnings = warningMap
    root.items = entries
    root.lastError = ""
    root.hasLoaded = true
    root.lastUpdatedAt = Date.now()
    rulesFile.reload()
  }

  function requestWizard() {
    root.wizardRequestSerial += 1
  }

  function configureReminder(options) {
    if (!options || typeof options !== "object") return
    var mode = String(options.mode || "Off")
    if (["Off", "Once", "Repeat"].indexOf(mode) === -1) mode = "Off"
    var hour = Number(options.afterHour)
    if (!isFinite(hour) || Math.floor(hour) !== hour || hour < 0 || hour > 23) hour = 9
    var repeat = Number(options.repeatMinutes)
    if (!isFinite(repeat) || Math.floor(repeat) !== repeat || repeat < 5 || repeat > 720) repeat = 60
    var changed = mode !== root.reminderMode || hour !== root.reminderAfterHour || repeat !== root.reminderRepeatMinutes
    root.reminderMode = mode
    root.reminderAfterHour = hour
    root.reminderRepeatMinutes = repeat
    root.reminderConfigured = true
    if (changed && mode !== "Off") reminderCheckTimer.restart()
  }

  function runReminderCheck() {
    if (root.reminderMode === "Off" || reminderProcess.running) return
    var now = new Date()
    if (now.getHours() < root.reminderAfterHour) return
    var args = [
      root.launcherScript,
      "--reminder-check",
      "--reminder-mode", root.reminderMode.toLowerCase(),
      "--reminder-after-hour", String(root.reminderAfterHour),
      "--reminder-repeat-minutes", String(root.reminderRepeatMinutes)
    ]
    for (var i = 0; i < root.statusArgs.length; i++) args.push(root.statusArgs[i])
    root.reminderRunning = true
    reminderProcess.command = args
    reminderProcess.running = true
  }

  function silenceReminder() {
    if (silenceProcess.running) return
    silenceProcess.command = [root.launcherScript, "--reminder-silence"]
    silenceProcess.running = true
  }

  function summonPanel(payloadJson) {
    if (root.shell && typeof root.shell.summon === "function") {
      return root.shell.summon(root.pluginId, String(payloadJson || "{}")) === true
    }
    return false
  }

  function hidePanel() {
    if (root.shell && typeof root.shell.hide === "function") {
      root.shell.hide(root.pluginId)
    }
  }

  function panelOpen() {
    return !!(root.shell && typeof root.shell.isPluginOpen === "function" && root.shell.isPluginOpen(root.pluginId))
  }

  Component.onCompleted: ServiceLink.register(root)
  Component.onDestruction: ServiceLink.unregister(root)

  IpcHandler {
    target: "ltm.workspace-launcher"

    function show(): void { root.summonPanel("{}") }
    function open(): void { root.summonPanel("{}") }
    function settings(): void { root.summonPanel('{"page":"settings"}') }
    function wizard(): void { root.requestWizard() }
    function hide(): void { root.hidePanel() }
    function close(): void { root.hidePanel() }
    function toggle(): void {
      if (root.panelOpen()) root.hidePanel()
      else root.summonPanel("{}")
    }
    function refresh(): void { root.refresh() }
    function silence(): void { root.silenceReminder() }
    function remind(): void { root.runReminderCheck() }
  }

  FileView {
    id: rulesFile
    path: root.rulesPath
    watchChanges: true
    printErrors: false
    onLoaded: root.rulesPresent = true
    onLoadFailed: root.rulesPresent = false
    onFileChanged: reload()
  }

  Process {
    id: statusProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyStatus(text)
    }
    onStarted: root.statusStarted = true
    onExited: function(code) {
      root.statusStarted = false
      root.refreshing = false
      if (code !== 0 && root.lastError === "") root.failStatus("status_failed")
      if (root.refreshPending) {
        root.refreshPending = false
        root.refresh()
      }
    }
    onRunningChanged: {
      if (!running && root.refreshing && !root.statusStarted) {
        root.refreshing = false
        root.failStatus("status_failed")
        if (root.refreshPending) {
          root.refreshPending = false
          root.refresh()
        }
      }
    }
  }

  Process {
    id: reminderProcess
    onExited: function(code) {
      root.reminderRunning = false
      root.reminderLastError = code === 0 ? "" : "reminder_failed"
    }
    onRunningChanged: {
      if (!running && root.reminderRunning) {
        root.reminderRunning = false
      }
    }
  }

  Process {
    id: silenceProcess
  }

  Timer {
    id: reminderCheckTimer
    interval: 60000
    repeat: true
    running: root.reminderConfigured && root.reminderMode !== "Off"
    triggeredOnStart: true
    onTriggered: root.runReminderCheck()
  }

  Timer {
    id: pollTimer
    interval: root.refreshIntervalMs
    repeat: true
    running: root.configured
    onTriggered: root.refresh()
  }
}
