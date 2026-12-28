pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ServiceLink.js" as ServiceLink

// Dedicated settings panel (`kind: panel`) summoned by the shell/menu/IPC:
//   omarchy-shell shell summon ltm.workspace-launcher
//   omarchy-shell ltm.workspace-launcher settings
// It edits workspace-launcher.json through the same validated CLI paths as the
// bar popup (--update-app / --remove-app) plus --update-config for root fields,
// with timestamped backups and atomic writes done by generate-hypr-rules.
Item {
  id: root

  property var shell: null
  property var manifest: null
  property var service: null
  property bool opened: false

  readonly property string pluginId: "ltm.workspace-launcher"
  readonly property string pluginDir: {
    var url = String(Qt.resolvedUrl("."))
    var path = url.indexOf("file://") === 0 ? decodeURIComponent(url.slice(7)) : url
    return path.replace(/\/+$/, "")
  }
  readonly property string generatorScript: root.pluginDir + "/bin/generate-hypr-rules"
  readonly property string launcherScript: root.pluginDir + "/bin/launch-setup"
  readonly property string homeDir: Quickshell.env("HOME") || ""
  readonly property string configHome: {
    var xdg = String(Quickshell.env("XDG_CONFIG_HOME") || "").trim()
    if (xdg !== "" && xdg.charAt(0) === "/") return xdg.replace(/\/+$/, "")
    return root.homeDir + "/.config"
  }
  readonly property string defaultConfigPath: root.configHome + "/omarchy/workspace-launcher.json"
  readonly property var widgetEntry: root.findWidgetEntry()
  readonly property string configuredPath: root.expandPath(
    root.widgetEntry && typeof root.widgetEntry.configPath === "string" ? root.widgetEntry.configPath : "")
  readonly property string configPath: root.configuredPath !== "" ? root.configuredPath : root.defaultConfigPath
  readonly property bool hasWidgetOverrides: {
    var entry = root.widgetEntry
    if (!entry || typeof entry !== "object") return false
    var keys = ["configPath", "notify", "launchGraceSeconds", "keybind", "defaultProfile", "apps"]
    for (var i = 0; i < keys.length; i++) {
      if (entry[keys[i]] !== undefined && entry[keys[i]] !== null) return true
    }
    return false
  }

  property var configData: null
  property bool configLoaded: false
  property string configError: ""
  property string selectedProfile: ""
  property string notice: ""
  property string mutationError: ""
  property int editingIndex: 0
  property string editName: ""
  property string editWorkspace: ""
  property string editClass: ""
  property string editMatchTitle: ""
  property string editIcon: ""
  property string editMonitor: ""
  property string editSize: ""
  property string editMove: ""
  property bool editFloating: false
  property int editFullscreen: 0
  property string snapshotProfileName: ""
  property string portableImportPath: ""
  property string portableImportName: ""
  property bool overwritePortableProfile: false
  property int captureCountdown: 0
  property var doctorReport: null
  property string operationMode: ""
  property string operationStdout: ""
  property string operationStderr: ""
  property int operationExit: -1
  property bool operationStdoutDone: false
  property bool operationStderrDone: false
  property int removeConfirmIndex: 0
  property string generalIcon: ""
  property bool generalNotify: true
  property string generalGrace: "20"
  property string generalKeybind: ""
  property string generalDefaultProfile: ""

  property var workspaceFacts: ({})
  property string workspaceFactsJson: ""
  property bool workspaceFactsLoaded: false
  property string workspaceFactsError: ""
  property int selectedWorkspace: 1
  property bool workspaceFactsStarted: false
  property int workspaceFactsExit: -1
  property string workspaceFactsStdout: ""
  property string workspaceFactsStderr: ""
  property bool workspaceFactsStdoutDone: false
  property bool workspaceFactsStderrDone: false
  property bool workspaceFactsHandled: false
  property bool workspaceLayoutSaving: false
  property bool workspaceLayoutStarted: false
  property int workspaceLayoutExit: -1
  property string workspaceLayoutStdout: ""
  property string workspaceLayoutStderr: ""
  property bool workspaceLayoutStdoutDone: false
  property bool workspaceLayoutStderrDone: false
  property string workspaceLayoutError: ""

  property bool mutationSaving: false
  property string mutationMode: ""
  property int mutationIndex: 0
  property string mutationPayload: ""
  property string mutationStdout: ""
  property string mutationStderr: ""
  property int mutationExit: -1
  property bool mutationStdoutDone: false
  property bool mutationStderrDone: false
  property bool mutationStarted: false

  readonly property var rawProfiles: {
    var data = root.configData
    return data && Array.isArray(data.profiles) ? data.profiles : []
  }
  readonly property var profileNames: {
    var out = []
    for (var i = 0; i < root.rawProfiles.length && out.length < 16; i++) {
      var profile = root.rawProfiles[i]
      if (!profile || typeof profile !== "object" || Array.isArray(profile)) continue
      var name = typeof profile.name === "string" ? profile.name.trim() : ""
      if (name === "" || name.length > 40 || out.indexOf(name) !== -1) continue
      out.push(name)
    }
    return out
  }
  readonly property var activeRawApps: {
    var data = root.configData
    if (!data || typeof data !== "object" || Array.isArray(data)) return []
    if (root.rawProfiles.length > 0) {
      for (var i = 0; i < root.rawProfiles.length; i++) {
        var profile = root.rawProfiles[i]
        if (profile && typeof profile === "object" && String(profile.name || "").trim() === root.selectedProfile
            && Array.isArray(profile.apps)) {
          return profile.apps
        }
      }
      return []
    }
    return Array.isArray(data.apps) ? data.apps : []
  }
  readonly property bool activeRequireAC: {
    if (root.rawProfiles.length > 0) {
      for (var i = 0; i < root.rawProfiles.length; i++) {
        var profile = root.rawProfiles[i]
        if (profile && String(profile.name || "").trim() === root.selectedProfile) return profile.requireAC === true
      }
      return false
    }
    return !!(root.configData && root.configData.requireAC === true)
  }
  readonly property var appRows: {
    var raw = root.activeRawApps
    var out = []
    for (var i = 0; i < raw.length && out.length < 32; i++) {
      var entry = raw[i]
      if (!entry || typeof entry !== "object" || Array.isArray(entry)) continue
      out.push({
        index: i + 1,
        name: typeof entry.name === "string" ? entry.name : "",
        workspace: entry.workspace !== undefined && entry.workspace !== null ? String(entry.workspace) : "",
        winClass: typeof entry["class"] === "string" ? entry["class"] : "",
        matchTitle: typeof entry.matchTitle === "string" ? entry.matchTitle : "",
        icon: typeof entry.icon === "string" ? entry.icon : root.iconForName(entry.name),
        monitor: typeof entry.monitor === "string" ? entry.monitor : "",
        floating: entry.floating === true,
        size: Array.isArray(entry.size) ? entry.size.join(", ") : "",
        move: Array.isArray(entry.move) ? entry.move.join(", ") : "",
        fullscreen: entry.fullscreen === true ? 2 : (typeof entry.fullscreen === "number" ? entry.fullscreen : 0)
      })
    }
    return out
  }
  readonly property var workspaceInfo: {
    var facts = root.workspaceFacts || {}
    var map = facts.workspaces && typeof facts.workspaces === "object" ? facts.workspaces : {}
    var info = map[String(root.selectedWorkspace)]
    return info && typeof info === "object" ? info : ({})
  }
  readonly property string selectedWorkspaceLayout: {
    var mode = String(root.workspaceInfo.mode || "")
    if (["dwindle", "master", "scrolling", "floating"].indexOf(mode) !== -1) return mode
    var fallback = root.workspaceFacts && typeof root.workspaceFacts.defaultMode === "string" ? root.workspaceFacts.defaultMode : ""
    return ["dwindle", "master", "scrolling", "floating"].indexOf(fallback) !== -1 ? fallback : "dwindle"
  }
  readonly property var workspaceMetrics: {
    var facts = root.workspaceFacts || {}
    return {
      gapsIn: typeof facts.gapsIn === "number" ? facts.gapsIn : 5,
      gapsOut: typeof facts.gapsOut === "number" ? facts.gapsOut : 10,
      borderSize: typeof facts.borderSize === "number" ? facts.borderSize : 2,
      rounding: typeof facts.rounding === "number" ? facts.rounding : 0,
      mfact: typeof facts.mfact === "number" ? facts.mfact : 0.55,
      columnWidth: typeof facts.columnWidth === "number" ? facts.columnWidth : 0.49
    }
  }
  readonly property var workspaceMonitor: {
    var facts = root.workspaceFacts || {}
    var monitor = facts.monitor && typeof facts.monitor === "object" ? facts.monitor : {}
    return {
      name: typeof monitor.name === "string" ? monitor.name : "",
      width: typeof monitor.width === "number" ? monitor.width : 1920,
      height: typeof monitor.height === "number" ? monitor.height : 1080,
      scale: typeof monitor.scale === "number" ? monitor.scale : 1,
      reserved: Array.isArray(monitor.reserved) ? monitor.reserved : [0, 0, 0, 0]
    }
  }
  readonly property var selectedWorkspaceApps: {
    var out = []
    for (var i = 0; i < root.appRows.length; i++) {
      var row = root.appRows[i]
      if (root.workspaceNumber(row.workspace) !== root.selectedWorkspace) continue
      out.push({
        name: row.name,
        icon: root.iconSource(row.icon),
        winClass: row.winClass,
        floating: row.floating === true
      })
    }
    return out
  }
  readonly property var selectedWorkspaceWindows: {
    var facts = root.workspaceFacts || {}
    var clients = Array.isArray(facts.clients) ? facts.clients : []
    var out = []
    for (var i = 0; i < clients.length && out.length < 32; i++) {
      var client = clients[i]
      if (!client || typeof client !== "object") continue
      if (Number(client.workspace) !== root.selectedWorkspace) continue
      var title = typeof client.title === "string" ? client.title.trim() : ""
      var winClass = typeof client.class === "string" ? client.class.trim() : ""
      out.push({
        name: title !== "" ? title : (winClass !== "" ? winClass : strings.t("settings.workspaceWindowFallback")),
        icon: root.liveWindowIcon(client),
        winClass: winClass,
        floating: client.floating === true
      })
    }
    return out
  }

  function workspaceNumber(value) {
    var raw = String(value === undefined || value === null ? "" : value).trim()
    var match = raw.match(/^(\d+)(?:\s|$)/)
    if (!match) return 0
    var number = Number(match[1])
    return isFinite(number) && number > 0 ? number : 0
  }

  function workspaceModeLabel(mode) {
    var key = String(mode || "")
    if (key === "dwindle") return strings.t("settings.workspaceLayoutDwindle")
    if (key === "floating") return strings.t("settings.workspaceLayoutFloating")
    if (key === "scrolling") return strings.t("settings.workspaceLayoutScrolling")
    if (key === "master") return strings.t("settings.workspaceLayoutMaster")
    return key
  }

  function liveWindowIcon(client) {
    var classes = []
    var rawClass = typeof client.class === "string" ? client.class.trim() : ""
    var rawInitial = typeof client.initialClass === "string" ? client.initialClass.trim() : ""
    if (rawClass !== "") classes.push(rawClass.toLowerCase())
    if (rawInitial !== "" && classes.indexOf(rawInitial.toLowerCase()) === -1) classes.push(rawInitial.toLowerCase())
    for (var i = 0; i < root.appRows.length; i++) {
      var row = root.appRows[i]
      var rowClass = String(row.winClass || "").trim().toLowerCase()
      if (rowClass !== "" && classes.indexOf(rowClass) !== -1) return root.iconSource(row.icon)
    }
    if (rawClass !== "") {
      var byClass = root.iconSource(rawClass)
      if (byClass !== "") return byClass
    }
    return root.iconSource("application-x-executable")
  }

  function resetWorkspaceFactsState() {
    root.workspaceFactsStarted = false
    root.workspaceFactsExit = -1
    root.workspaceFactsStdout = ""
    root.workspaceFactsStderr = ""
    root.workspaceFactsStdoutDone = false
    root.workspaceFactsStderrDone = false
    root.workspaceFactsHandled = false
  }

  function refreshWorkspaceFacts() {
    if (workspaceFactsProcess.running) return
    root.resetWorkspaceFactsState()
    workspaceFactsProcess.command = [root.launcherScript, "--workspace-facts"]
    workspaceFactsProcess.running = true
    workspaceFactsWatchdog.restart()
  }

  function finishWorkspaceFacts() {
    if (root.workspaceFactsHandled) return
    if (root.workspaceFactsExit < 0 || !root.workspaceFactsStdoutDone || !root.workspaceFactsStderrDone) return
    var code = root.workspaceFactsExit
    var stdout = root.workspaceFactsStdout
    var stderr = root.workspaceFactsStderr
    root.workspaceFactsHandled = true
    workspaceFactsWatchdog.stop()
    if (code !== 0) {
      var detail = strings.t("settings.workspaceFactsError")
      var trimmed = String(stderr || "").replace(/\s+/g, " ").trim()
      root.workspaceFactsError = detail + (trimmed !== "" ? ": " + trimmed.slice(0, 120) : "")
      return
    }
    try {
      var data = JSON.parse(stdout)
      if (!data || typeof data !== "object" || Array.isArray(data)) throw new Error("invalid facts")
      var firstLoad = !root.workspaceFactsLoaded
      if (firstLoad || stdout !== root.workspaceFactsJson) {
        root.workspaceFactsJson = stdout
        root.workspaceFacts = data
      }
      root.workspaceFactsLoaded = true
      root.workspaceFactsError = ""
      if (firstLoad) {
        var active = Number(data.activeWorkspace)
        if (root.selectedWorkspace === 1 && isFinite(active) && active >= 1 && active <= 10) {
          root.selectedWorkspace = Math.round(active)
        }
      }
    } catch (e) {
      root.workspaceFactsError = strings.t("settings.workspaceFactsError")
    }
  }

  function resetWorkspaceLayoutState() {
    root.workspaceLayoutStarted = false
    root.workspaceLayoutExit = -1
    root.workspaceLayoutStdout = ""
    root.workspaceLayoutStderr = ""
    root.workspaceLayoutStdoutDone = false
    root.workspaceLayoutStderrDone = false
  }

  function setWorkspaceLayout(mode) {
    var targetMode = String(mode || "")
    if (["dwindle", "floating", "scrolling"].indexOf(targetMode) === -1) return
    if (root.workspaceLayoutSaving || workspaceLayoutProcess.running) return
    root.resetWorkspaceLayoutState()
    root.workspaceLayoutSaving = true
    root.workspaceLayoutError = ""
    workspaceLayoutProcess.command = [
      root.launcherScript,
      "--set-workspace-layout",
      String(root.selectedWorkspace),
      targetMode
    ]
    workspaceLayoutProcess.running = true
    workspaceLayoutWatchdog.restart()
  }

  function finishWorkspaceLayout() {
    if (root.workspaceLayoutExit < 0 || !root.workspaceLayoutStdoutDone || !root.workspaceLayoutStderrDone) return
    var code = root.workspaceLayoutExit
    var stdout = root.workspaceLayoutStdout
    var stderr = root.workspaceLayoutStderr
    root.resetWorkspaceLayoutState()
    root.workspaceLayoutSaving = false
    workspaceLayoutWatchdog.stop()
    var data = null
    try { data = JSON.parse(stdout) } catch (e) { data = null }
    if (code !== 0) {
      var detail = String(stderr || "").replace(/\s+/g, " ").trim()
      if (detail === "" && data && typeof data.error === "string") detail = data.error
      root.workspaceLayoutError = strings.t("settings.workspaceLayoutError")
        + (detail !== "" ? ": " + detail.slice(0, 120) : "")
      return
    }
    if (!data || typeof data !== "object" || Array.isArray(data)) {
      root.workspaceLayoutError = strings.t("settings.workspaceLayoutError")
      return
    }
    var workspaceId = Number(data.workspace) || root.selectedWorkspace
    var workspaceText = Commons.I18n.formatNumber(workspaceId)
    var modeText = root.workspaceModeLabel(String(data.mode || ""))
    root.workspaceLayoutError = ""
    root.notice = data.changed === true
      ? strings.t("settings.workspaceLayoutSet").arg(workspaceText).arg(modeText)
      : strings.t("settings.workspaceLayoutUnchanged").arg(workspaceText).arg(modeText)
    noticeTimer.restart()
    root.refreshWorkspaceFacts()
  }

  function expandPath(value) {
    var path = String(value || "").trim()
    if (path === "~") return root.homeDir
    if (path.indexOf("~/") === 0) return root.homeDir + path.slice(1)
    return path
  }

  function findWidgetEntry() {
    var cfg = root.shell && root.shell.barConfig ? root.shell.barConfig : null
    if (!cfg || !cfg.layout || typeof cfg.layout !== "object") return ({})
    var sections = ["left", "centerBegin", "center", "centerEnd", "tray", "right"]
    for (var s = 0; s < sections.length; s++) {
      var list = cfg.layout[sections[s]]
      if (!Array.isArray(list)) continue
      for (var i = 0; i < list.length; i++) {
        var entry = list[i]
        if (entry && typeof entry === "object" && String(entry.id || "") === root.pluginId) return entry
      }
    }
    return ({})
  }

  function workspaceLabel(value) {
    var raw = String(value || "").trim()
    var match = raw.match(/^(\d+)(?:\s|$)/)
    if (match) return Commons.I18n.formatNumber(Number(match[1]))
    return raw
  }

  function parseConfig(raw) {
    try {
      var text = String(raw || "")
      if (text.length > 1048576) throw new Error("config is too large")
      var data = JSON.parse(text)
      if (!data || typeof data !== "object" || Array.isArray(data)) throw new Error("top level must be an object")
      root.configData = data
      root.configLoaded = true
      root.configError = ""
      root.loadGeneralFields(data)
      root.syncSelectedProfile(data)
    } catch (e) {
      root.configData = null
      root.configLoaded = false
      root.configError = strings.t("settings.errorConfig").arg(String(e && e.message ? e.message : e).slice(0, 160))
    }
  }

  function onConfigLoadFailed() {
    root.configData = null
    root.configLoaded = false
    root.configError = strings.t("settings.errorConfig").arg(root.configPath)
  }

  function loadGeneralFields(data) {
    root.generalIcon = typeof data.icon === "string" ? data.icon : ""
    root.generalNotify = data.notify !== false
    root.generalGrace = data.launchGraceSeconds !== undefined && data.launchGraceSeconds !== null
      ? String(data.launchGraceSeconds) : "20"
    root.generalKeybind = typeof data.keybind === "string" ? data.keybind : ""
    root.generalDefaultProfile = typeof data.defaultProfile === "string" ? data.defaultProfile : ""
  }

  function syncSelectedProfile(data) {
    var names = root.profileNames
    if (names.length === 0) {
      root.selectedProfile = ""
      return
    }
    if (root.selectedProfile !== "" && names.indexOf(root.selectedProfile) !== -1) return
    var preferred = data && typeof data.defaultProfile === "string" ? data.defaultProfile.trim() : ""
    root.selectedProfile = names.indexOf(preferred) !== -1 ? preferred : names[0]
  }

  function selectProfile(name) {
    var key = String(name || "")
    if (key === "" || key === root.selectedProfile) return
    root.selectedProfile = key
    root.closeEditApp()
    root.cancelRemoveApp()
    root.mutationError = ""
  }

  function appByIndex(index) {
    var key = Number(index) || 0
    var rows = root.appRows
    for (var i = 0; i < rows.length; i++) {
      if (rows[i].index === key) return rows[i]
    }
    return null
  }

  function appNameByIndex(index) {
    var app = root.appByIndex(index)
    return app ? app.name : ""
  }

  function iconForName(name) {
    var items = root.service && Array.isArray(root.service.items) ? root.service.items : []
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i].name === name && typeof items[i].icon === "string") return items[i].icon
    }
    return ""
  }

  function iconSource(icon) {
    var value = String(icon || "").trim()
    if (!value) return ""
    if (value.indexOf("file://") === 0) return value
    if (value.charAt(0) === "/") return "file://" + encodeURI(value)
    return Quickshell.iconPath(value, true)
  }

  function startEditApp(index) {
    if (root.mutationSaving) return
    var app = root.appByIndex(index)
    if (!app) return
    root.removeConfirmIndex = 0
    root.editingIndex = app.index
    root.editName = app.name
    root.editWorkspace = app.workspace
    root.editClass = app.winClass
    root.editMatchTitle = app.matchTitle
    root.editIcon = app.icon
    root.editMonitor = app.monitor
    root.editFloating = app.floating
    root.editSize = app.size
    root.editMove = app.move
    root.editFullscreen = app.fullscreen
    root.mutationError = ""
    var workspace = root.workspaceNumber(app.workspace)
    if (workspace >= 1 && workspace <= 10) root.selectedWorkspace = workspace
  }

  function closeEditApp() {
    root.editingIndex = 0
    root.editName = ""
    root.editWorkspace = ""
    root.editClass = ""
    root.editMatchTitle = ""
    root.editIcon = ""
    root.editMonitor = ""
    root.editFloating = false
    root.editSize = ""
    root.editMove = ""
    root.editFullscreen = 0
  }

  function requestRemoveApp(index) {
    if (root.mutationSaving) return
    var app = root.appByIndex(index)
    if (!app) return
    root.closeEditApp()
    root.removeConfirmIndex = app.index
    root.mutationError = ""
  }

  function cancelRemoveApp() {
    root.removeConfirmIndex = 0
  }

  function resetMutationState() {
    root.mutationStdout = ""
    root.mutationStderr = ""
    root.mutationExit = -1
    root.mutationStdoutDone = false
    root.mutationStderrDone = false
    root.mutationStarted = false
  }

  function startMutation(mode, index, payload) {
    if (root.mutationSaving || mutationProcess.running) return
    root.resetMutationState()
    root.mutationSaving = true
    root.mutationMode = mode
    root.mutationIndex = index
    root.mutationPayload = payload || ""
    root.mutationError = ""
    root.notice = ""
    var args = [root.generatorScript, "--config", root.configPath]
    if (mode === "update") {
      if (root.rawProfiles.length > 0 && root.selectedProfile !== "") {
        args.push("--profile")
        args.push(root.selectedProfile)
      }
      args.push("--update-app")
      args.push(String(index))
    } else if (mode === "remove") {
      if (root.rawProfiles.length > 0 && root.selectedProfile !== "") {
        args.push("--profile")
        args.push(root.selectedProfile)
      }
      args.push("--remove-app")
      args.push(String(index))
    } else if (mode === "profile") {
      args.push("--update-profile", root.selectedProfile)
    } else {
      args.push("--update-config")
    }
    mutationProcess.stdinEnabled = root.mutationPayload !== ""
    mutationProcess.command = args
    mutationProcess.running = true
  }

  function startUpdateApp() {
    if (root.mutationSaving) return
    var app = root.appByIndex(root.editingIndex)
    if (!app) return
    var name = String(root.editName || "").trim()
    if (name === "") {
      root.mutationError = strings.t("popup.errorName")
      return
    }
    var wsRaw = String(root.editWorkspace || "").trim()
    if (wsRaw === "") {
      root.mutationError = strings.t("popup.errorWorkspace")
      return
    }
    var wsVal = /^\d+$/.test(wsRaw) ? Number(wsRaw) : wsRaw
    var matchTitle = String(root.editMatchTitle || "").trim()
    var patch = {
      name: name,
      workspace: wsVal,
      "class": String(root.editClass || "").trim()
    }
    if (String(root.editIcon || "").trim() !== "" || app.icon !== "") patch.icon = String(root.editIcon || "").trim()
    if (matchTitle !== "" || app.matchTitle !== "") patch.matchTitle = matchTitle
    patch.monitor = String(root.editMonitor || "").trim()
    patch.floating = root.editFloating
    if (root.editSize.trim() !== "") patch.size = root.editSize.split(/[\s,]+/).filter(function(value) { return value !== "" }).map(Number)
    if (root.editMove.trim() !== "") patch.move = root.editMove.split(/[\s,]+/).filter(function(value) { return value !== "" }).map(Number)
    patch.fullscreen = root.editFullscreen
    root.startMutation("update", root.editingIndex, JSON.stringify(patch) + "\n")
  }

  function confirmRemoveApp() {
    if (root.mutationSaving || root.removeConfirmIndex <= 0) return
    root.startMutation("remove", root.removeConfirmIndex, "")
  }

  function saveGeneral() {
    if (root.mutationSaving || !root.configLoaded) return
    var raw = String(root.generalGrace || "").trim()
    var grace = Number(raw)
    if (raw === "" || !isFinite(grace) || grace < 0 || grace > 300) {
      root.mutationError = strings.t("settings.errorGrace")
      return
    }
    var patch = {
      icon: String(root.generalIcon || "").trim(),
      notify: root.generalNotify === true,
      launchGraceSeconds: grace,
      keybind: String(root.generalKeybind || "").trim(),
      defaultProfile: String(root.generalDefaultProfile || "").trim()
    }
    root.startMutation("config", 0, JSON.stringify(patch) + "\n")
  }

  function finishMutation() {
    if (root.mutationExit === -1 || !root.mutationStdoutDone || !root.mutationStderrDone) return
    var code = root.mutationExit
    var stderr = root.mutationStderr
    var mode = root.mutationMode
    root.resetMutationState()
    root.mutationSaving = false
    if (code !== 0) {
      var detail = String(stderr || "").replace(/\s+/g, " ").trim().slice(0, 220)
      var prefix = mode === "update" ? strings.t("popup.editError")
        : (mode === "remove" ? strings.t("popup.removeError") : strings.t("settings.errorSave"))
      root.mutationError = prefix + (detail !== "" ? ": " + detail : "")
      return
    }
    root.editingIndex = 0
    root.removeConfirmIndex = 0
    root.editName = ""
    root.editWorkspace = ""
    root.editClass = ""
    root.editMatchTitle = ""
    root.mutationError = ""
    root.notice = mode === "update" ? strings.t("popup.updated")
      : (mode === "remove" ? strings.t("popup.removed") : strings.t("settings.saved"))
    noticeTimer.restart()
    configFile.reload()
    if (root.service && typeof root.service.refresh === "function") root.service.refresh()
  }

  function reloadConfig() {
    root.mutationError = ""
    configFile.reload()
    if (root.service && typeof root.service.refresh === "function") root.service.refresh()
  }

  function runOperation(mode, extraArgs, useLauncher) {
    if (operationProcess.running) return
    root.operationMode = mode
    root.operationStdout = ""
    root.operationStderr = ""
    root.operationExit = -1
    root.operationStdoutDone = false
    root.operationStderrDone = false
    var command = [useLauncher ? root.launcherScript : root.generatorScript, "--config", root.configPath]
    if (["exportProfile", "importProfile"].indexOf(mode) === -1 && root.rawProfiles.length > 0 && root.selectedProfile !== "") command.push("--profile", root.selectedProfile)
    for (var i = 0; i < extraArgs.length; i++) command.push(extraArgs[i])
    operationProcess.command = command
    operationProcess.running = true
  }

  function beginCapture() {
    if (root.editingIndex < 1 || root.mutationSaving) return
    root.captureCountdown = 3
    captureTimer.restart()
  }

  function startSnapshotProfile() {
    var name = String(root.snapshotProfileName || "").trim()
    if (name === "") return
    root.runOperation("snapshot", ["--snapshot-profile", name], false)
  }

  function toggleRequireAC() {
    if (root.rawProfiles.length > 0) {
      if (root.selectedProfile === "") return
      root.startMutation("profile", 0, JSON.stringify({ requireAC: !root.activeRequireAC }) + "\n")
    } else {
      root.startMutation("config", 0, JSON.stringify({ requireAC: !root.activeRequireAC }) + "\n")
    }
  }

  function exportSelectedProfile() {
    var name = root.rawProfiles.length > 0 ? root.selectedProfile : "Default"
    if (name === "") return
    var slug = name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "")
    if (slug === "") slug = "profile"
    var path = root.configHome + "/omarchy/profiles/" + slug + ".json"
    root.runOperation("exportProfile", ["--export-profile", name, "--output", path], false)
  }

  function importPortableProfile() {
    var path = String(root.portableImportPath || "").trim()
    if (path === "") return
    var args = ["--import-profile", root.expandPath(path)]
    var name = String(root.portableImportName || "").trim()
    if (name !== "") args.push("--profile-name", name)
    if (root.overwritePortableProfile) args.push("--force")
    root.runOperation("importProfile", args, false)
  }

  function mergeTemplate(name) {
    root.runOperation("template", ["--merge-template", name], false)
  }

  function runDoctor(fix) {
    root.runOperation("doctor", ["--doctor", "--json"].concat(fix ? ["--fix"] : []), true)
  }

  function moveApp(index, direction) {
    root.runOperation("move", ["--move-app", String(index), "--direction", direction], false)
  }

  function doctorNeedsFix() {
    var checks = root.doctorReport && Array.isArray(root.doctorReport.checks) ? root.doctorReport.checks : []
    for (var i = 0; i < checks.length; i++) {
      if (checks[i] && checks[i].status === "warning" && (checks[i].name === "rules:file" || checks[i].name === "rules:loaded")) return true
    }
    return false
  }

  function finishOperation() {
    if (root.operationExit < 0 || !root.operationStdoutDone || !root.operationStderrDone) return
    var mode = root.operationMode
    if (root.operationExit !== 0) {
      root.mutationError = root.operationStderr.trim().slice(0, 240) || strings.t("settings.operationError")
      return
    }
    if (mode === "capture") {
      try {
        var captured = JSON.parse(root.operationStdout)
        root.editName = String(captured.name || "")
        root.editClass = String(captured.class || "")
        root.editMatchTitle = String(captured.matchTitle || "")
        root.editWorkspace = String(captured.workspace || "")
        root.editIcon = String(captured.icon || "")
        root.editMonitor = String(captured.monitor || "")
        root.editFloating = captured.floating === true
        root.editSize = Array.isArray(captured.size) ? captured.size.join(", ") : ""
        root.editMove = Array.isArray(captured.move) ? captured.move.join(", ") : ""
        root.editFullscreen = captured.fullscreen === true ? 2 : (typeof captured.fullscreen === "number" ? captured.fullscreen : 0)
      } catch (e) { root.mutationError = strings.t("settings.captureError") }
    } else if (mode === "doctor") {
      try { root.doctorReport = JSON.parse(root.operationStdout) }
      catch (e) { root.doctorReport = null }
    } else if (mode === "snapshot") {
      root.notice = strings.t("settings.snapshotSaved")
    } else {
      root.notice = mode === "template" ? strings.t("settings.templateMerged")
        : (mode === "exportProfile" ? root.operationStdout.trim() : strings.t("settings.saved"))
    }
    if (mode !== "doctor" && mode !== "capture") {
      configFile.reload()
      if (root.service && typeof root.service.refresh === "function") root.service.refresh()
      noticeTimer.restart()
    }
  }

  function requestWizard() {
    if (root.service && typeof root.service.requestWizard === "function") {
      root.service.requestWizard()
      root.dismiss()
    } else {
      root.mutationError = strings.t("settings.wizardUnavailable")
    }
  }

  function silenceReminder() {
    if (root.service && typeof root.service.silenceReminder === "function") {
      root.service.silenceReminder()
      root.notice = strings.t("settings.reminderSilenced")
      noticeTimer.restart()
    }
  }

  function open(payloadJson) {
    var payload = {}
    try { payload = JSON.parse(String(payloadJson || "{}")) || {} } catch (e) { payload = {} }
    root.opened = true
    root.notice = ""
    root.mutationError = ""
    root.workspaceFactsError = ""
    root.workspaceLayoutError = ""
    root.closeEditApp()
    root.cancelRemoveApp()
    if (payload && typeof payload.profile === "string" && payload.profile.trim() !== "") {
      root.selectedProfile = payload.profile.trim()
    }
    configFile.reload()
    if (root.service && typeof root.service.refresh === "function") root.service.refresh()
    root.refreshWorkspaceFacts()
    Qt.callLater(function() {
      if (root.opened) keyCatcher.forceActiveFocus()
    })
  }

  function close() {
    root.opened = false
    root.notice = ""
    root.mutationError = ""
    root.workspaceLayoutError = ""
    root.closeEditApp()
    root.cancelRemoveApp()
  }

  function dismiss() {
    if (root.shell && typeof root.shell.hide === "function") root.shell.hide(root.pluginId)
    else root.close()
  }

  function show() { root.open("{}") }
  function hide() { root.close() }

  Component.onCompleted: {
    if (!root.service) root.service = ServiceLink.current()
  }

  implicitWidth: 0
  implicitHeight: 0

  Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  FileView {
    id: configFile
    path: root.configPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.parseConfig(text())
    onLoadFailed: root.onConfigLoadFailed()
  }

  Process {
    id: operationProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.operationStdout = text
        root.operationStdoutDone = true
        root.finishOperation()
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.operationStderr = text
        root.operationStderrDone = true
        root.finishOperation()
      }
    }
    onExited: function(code) {
      root.operationExit = code
      root.finishOperation()
    }
  }

  Timer {
    id: captureTimer
    interval: 1000
    repeat: true
    onTriggered: {
      root.captureCountdown -= 1
      if (root.captureCountdown <= 0) {
        captureTimer.stop()
        root.captureCountdown = 0
        root.runOperation("capture", ["--capture-window"], false)
      }
    }
  }

  Process {
    id: mutationProcess
    stdinEnabled: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.mutationStdout = text
        root.mutationStdoutDone = true
        root.finishMutation()
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.mutationStderr = text
        root.mutationStderrDone = true
        root.finishMutation()
      }
    }
    onStarted: {
      root.mutationStarted = true
      var payload = root.mutationPayload
      root.mutationPayload = ""
      if (payload !== "") write(payload)
      stdinEnabled = false
    }
    onExited: function(code) {
      root.mutationExit = code
      root.finishMutation()
    }
    onRunningChanged: {
      if (!running && !root.mutationStarted && root.mutationSaving && root.mutationExit === -1) {
        stdinEnabled = false
        root.mutationExit = 1
        root.mutationStdout = ""
        root.mutationStderr = ""
        root.mutationStdoutDone = true
        root.mutationStderrDone = true
        root.finishMutation()
      }
    }
  }

  Timer {
    id: noticeTimer
    interval: 5000
    repeat: false
    onTriggered: root.notice = ""
  }

  Timer {
    id: workspaceFactsTimer
    interval: 2000
    repeat: true
    running: root.opened
    triggeredOnStart: true
    onTriggered: root.refreshWorkspaceFacts()
  }

  Timer {
    id: workspaceFactsWatchdog
    interval: 12000
    repeat: false
    onTriggered: {
      if (workspaceFactsProcess.running) workspaceFactsProcess.running = false
    }
  }

  Process {
    id: workspaceFactsProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.workspaceFactsStdout = text
        root.workspaceFactsStdoutDone = true
        root.finishWorkspaceFacts()
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.workspaceFactsStderr = text
        root.workspaceFactsStderrDone = true
        root.finishWorkspaceFacts()
      }
    }
    onStarted: root.workspaceFactsStarted = true
    onExited: function(code) {
      root.workspaceFactsExit = code
      root.finishWorkspaceFacts()
    }
    onRunningChanged: {
      if (!running && !root.workspaceFactsStarted && root.workspaceFactsExit === -1 && !root.workspaceFactsHandled) {
        root.workspaceFactsExit = 1
        root.workspaceFactsStdoutDone = true
        root.workspaceFactsStderrDone = true
        root.finishWorkspaceFacts()
      }
    }
  }

  Timer {
    id: workspaceLayoutWatchdog
    interval: 8000
    repeat: false
    onTriggered: {
      if (workspaceLayoutProcess.running) workspaceLayoutProcess.running = false
      if (root.workspaceLayoutSaving) {
        root.resetWorkspaceLayoutState()
        root.workspaceLayoutSaving = false
        root.workspaceLayoutError = strings.t("settings.workspaceLayoutError")
      }
    }
  }

  Process {
    id: workspaceLayoutProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.workspaceLayoutStdout = text
        root.workspaceLayoutStdoutDone = true
        root.finishWorkspaceLayout()
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.workspaceLayoutStderr = text
        root.workspaceLayoutStderrDone = true
        root.finishWorkspaceLayout()
      }
    }
    onStarted: root.workspaceLayoutStarted = true
    onExited: function(code) {
      root.workspaceLayoutExit = code
      root.finishWorkspaceLayout()
    }
    onRunningChanged: {
      if (!running && root.workspaceLayoutSaving && !root.workspaceLayoutStarted && root.workspaceLayoutExit === -1) {
        root.workspaceLayoutExit = 1
        root.workspaceLayoutStdoutDone = true
        root.workspaceLayoutStderrDone = true
        root.finishWorkspaceLayout()
      }
    }
  }

  OverlayWindow {
    id: overlay
    shown: root.opened
    WlrLayershell.namespace: "omarchy-workspace-launcher-settings"

    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0, 0, 0, 0.62)

      MouseArea {
        anchors.fill: parent
        onClicked: root.dismiss()
      }
    }

    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: true
      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          if (root.editingIndex > 0 && !root.mutationSaving) root.closeEditApp()
          else if (root.removeConfirmIndex > 0 && !root.mutationSaving) root.cancelRemoveApp()
          else root.dismiss()
          event.accepted = true
        }
      }

      BorderSurface {
        id: card
        anchors.centerIn: parent
        width: Math.min(parent.width - Style.space(48), Style.space(720))
        height: Math.min(parent.height - Style.space(48), Style.space(620))
        color: Commons.Color.popups.background
        borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2)))
        padding: Style.spacing.popupPadding
        radius: Style.cornerRadius

        MouseArea { anchors.fill: parent; onClicked: {} }

        Item {
          anchors.fill: parent
          anchors.topMargin: card.contentTopInset
          anchors.bottomMargin: card.contentBottomInset
          anchors.leftMargin: card.contentLeftInset
          anchors.rightMargin: card.contentRightInset

          ColumnLayout {
            id: layout
            anchors.fill: parent
            spacing: Style.space(10)

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(8)

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(2)

                Text {
                  Layout.fillWidth: true
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  text: strings.t("settings.title")
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.subtitle
                  font.bold: true
                }

                Text {
                  Layout.fillWidth: true
                  textFormat: Text.PlainText
                  elide: Text.ElideMiddle
                  text: strings.t("settings.subtitle").arg(root.configPath)
                  color: Commons.Color.popups.text
                  opacity: 0.62
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
              }

              Button {
                Accessible.role: Accessible.Button
                Accessible.name: text
                tooltipText: text
                text: strings.t("settings.close")
                focusable: true
                foreground: Commons.Color.popups.text
                accent: Commons.Color.accent
                fontSize: Style.font.bodySmall
                onClicked: root.dismiss()
              }
            }

            Rectangle {
              visible: root.notice !== ""
              Layout.fillWidth: true
              implicitHeight: noticeLabel.implicitHeight + Style.space(12)
              radius: Style.space(5)
              color: Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent)

              Text {
                id: noticeLabel
                anchors.centerIn: parent
                width: parent.width - Style.space(16)
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: root.notice
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }
            }

            Text {
              visible: root.mutationError !== ""
              Layout.fillWidth: true
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: root.mutationError
              color: Commons.Color.urgent
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              visible: root.configError !== ""
              Layout.fillWidth: true
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: root.configError
              color: Commons.Color.urgent
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }

            Flickable {
              id: scroll
              Layout.fillWidth: true
              Layout.fillHeight: true
              clip: true
              contentWidth: width
              contentHeight: contentColumn.implicitHeight
              boundsBehavior: Flickable.StopAtBounds
              flickableDirection: Flickable.VerticalFlick
              QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }

              ColumnLayout {
                id: contentColumn
                width: scroll.width
                spacing: Style.space(12)

                ColumnLayout {
                  visible: root.profileNames.length >= 2
                  Layout.fillWidth: true
                  spacing: Style.space(6)

                  Text {
                    textFormat: Text.PlainText
                    text: strings.t("settings.profiles")
                    color: Commons.Color.popups.text
                    opacity: 0.65
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }

                  Flow {
                    Layout.fillWidth: true
                    spacing: Style.space(6)

                    Repeater {
                      model: root.profileNames

                      Rectangle {
                        id: profileChip
                        required property var modelData
                        readonly property bool active: String(profileChip.modelData) === root.selectedProfile
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: strings.t("settings.selectProfile").arg(String(profileChip.modelData))
                        Accessible.description: strings.t("settings.selectProfile").arg(String(profileChip.modelData))
                        border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
                        border.color: Commons.Color.accent
                        Keys.onPressed: function(event) {
                          if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                            root.selectProfile(String(profileChip.modelData))
                            event.accepted = true
                          }
                        }
                        width: profileChipText.implicitWidth + Style.space(16)
                        height: Style.space(26)
                        radius: Style.space(5)
                        color: profileChip.active
                          ? Commons.Color.accent
                          : (profileChipArea.containsMouse
                            ? Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
                            : "transparent")

                        Text {
                          id: profileChipText
                          anchors.centerIn: parent
                          textFormat: Text.PlainText
                          text: String(profileChip.modelData)
                          color: profileChip.active ? Commons.Color.background : Commons.Color.popups.text
                          font.family: Style.font.family
                          font.pixelSize: Style.font.bodySmall
                          font.bold: profileChip.active
                        }

                        MouseArea {
                          id: profileChipArea
                          anchors.fill: parent
                          hoverEnabled: true
                          cursorShape: Qt.PointingHandCursor
                          onPressed: profileChip.forceActiveFocus()
                          onClicked: root.selectProfile(String(profileChip.modelData))
                        }

                        PanelToolTip {
                          visible: profileChipArea.containsMouse
                          text: strings.t("settings.selectProfile").arg(String(profileChip.modelData))
                        }
                      }
                    }
                  }
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(6)

                  Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: strings.t("settings.workspacePreview")
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(10)

                    Item {
                      id: previewSlot
                      Layout.fillWidth: true
                      Layout.minimumWidth: Style.space(220)
                      Layout.alignment: Qt.AlignTop
                      Layout.preferredHeight: Math.max(Style.space(120), Math.round(width * preview.screenAspect))

                      WorkspacePreview {
                        id: preview
                        anchors.fill: parent
                        workspace: root.selectedWorkspace
                        layoutMode: root.selectedWorkspaceLayout
                        metrics: root.workspaceMetrics
                        monitorInfo: root.workspaceMonitor
                        configuredApps: root.selectedWorkspaceApps
                        liveWindows: root.selectedWorkspaceWindows
                      }
                    }

                    ColumnLayout {
                      Layout.preferredWidth: Style.space(228)
                      Layout.alignment: Qt.AlignTop
                      spacing: Style.space(5)

                      Text {
                        textFormat: Text.PlainText
                        text: strings.t("settings.workspaceSelectorLabel")
                        color: Commons.Color.popups.text
                        opacity: 0.65
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                        font.bold: true
                      }

                      Flow {
                        Layout.fillWidth: true
                        spacing: Style.space(4)

                        Repeater {
                          model: 10

                          Rectangle {
                            id: workspaceChip
                            required property int index
                            readonly property int ws: index + 1
                            readonly property bool active: workspaceChip.ws === root.selectedWorkspace
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: strings.t("settings.workspaceSelect").arg(Commons.I18n.formatNumber(workspaceChip.ws))
                            Accessible.description: Accessible.name
                            border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
                            border.color: Commons.Color.accent
                            Keys.onPressed: function(event) {
                              if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                                root.selectedWorkspace = workspaceChip.ws
                                event.accepted = true
                              }
                            }
                            width: workspaceChipText.implicitWidth + Style.space(14)
                            height: Style.space(24)
                            radius: Style.space(5)
                            color: workspaceChip.active
                              ? Commons.Color.accent
                              : (workspaceChipArea.containsMouse
                                ? Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
                                : "transparent")

                            Text {
                              id: workspaceChipText
                              anchors.centerIn: parent
                              textFormat: Text.PlainText
                              text: Commons.I18n.formatNumber(workspaceChip.ws)
                              color: workspaceChip.active ? Commons.Color.background : Commons.Color.popups.text
                              font.family: Style.font.family
                              font.pixelSize: Style.font.bodySmall
                              font.bold: workspaceChip.active
                            }

                            MouseArea {
                              id: workspaceChipArea
                              anchors.fill: parent
                              hoverEnabled: true
                              cursorShape: Qt.PointingHandCursor
                              onPressed: workspaceChip.forceActiveFocus()
                              onClicked: root.selectedWorkspace = workspaceChip.ws
                            }

                            PanelToolTip {
                              visible: workspaceChipArea.containsMouse
                              text: strings.t("settings.workspaceSelect").arg(Commons.I18n.formatNumber(workspaceChip.ws))
                            }
                          }
                        }
                      }

                      Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        text: strings.t("settings.workspaceModeInfo")
                          .arg(Commons.I18n.formatNumber(root.selectedWorkspace))
                          .arg(root.workspaceModeLabel(root.selectedWorkspaceLayout))
                        color: Commons.Color.popups.text
                        font.family: Style.font.family
                        font.pixelSize: Style.font.bodySmall
                        font.bold: true
                      }

                      Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: strings.t("settings.workspaceCounts")
                          .arg(Commons.I18n.formatNumber(root.selectedWorkspaceApps.length))
                          .arg(Commons.I18n.formatNumber(root.selectedWorkspaceWindows.length))
                        color: Commons.Color.popups.text
                        opacity: 0.62
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                      }

                      Flow {
                        Layout.fillWidth: true
                        spacing: Style.space(4)

                        Repeater {
                          model: [
                            { mode: "dwindle", labelKey: "settings.workspaceLayoutDwindle" },
                            { mode: "floating", labelKey: "settings.workspaceLayoutFloating" },
                            { mode: "scrolling", labelKey: "settings.workspaceLayoutScrolling" }
                          ]

                          Button {
                            id: layoutButton
                            required property var modelData
                            readonly property bool activeMode: root.selectedWorkspaceLayout === modelData.mode
                            readonly property string layoutLabel: strings.t(layoutButton.modelData.labelKey)
                            text: layoutButton.layoutLabel + (layoutButton.activeMode ? " ✓" : "")
                            Accessible.role: Accessible.Button
                            Accessible.name: strings.t("settings.workspaceSetLayout")
                              .arg(layoutButton.layoutLabel)
                              .arg(Commons.I18n.formatNumber(root.selectedWorkspace))
                            Accessible.description: Accessible.name
                            tooltipText: Accessible.name
                            enabled: !root.workspaceLayoutSaving
                              && root.workspaceFactsLoaded
                              && (!root.workspaceFacts || root.workspaceFacts.available !== false)
                            selected: layoutButton.activeMode
                            focusable: true
                            foreground: layoutButton.activeMode ? Commons.Color.accent : Commons.Color.popups.text
                            accent: Commons.Color.accent
                            fontSize: Style.font.caption
                            onClicked: root.setWorkspaceLayout(layoutButton.modelData.mode)
                          }
                        }
                      }

                      Text {
                        visible: root.selectedWorkspaceWindows.length > 0
                        textFormat: Text.PlainText
                        text: strings.t("settings.workspaceLiveWindows")
                        color: Commons.Color.popups.text
                        opacity: 0.65
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                        font.bold: true
                      }

                      Flow {
                        visible: root.selectedWorkspaceWindows.length > 0
                        Layout.fillWidth: true
                        spacing: Style.space(4)

                        Repeater {
                          model: root.selectedWorkspaceWindows

                          Rectangle {
                            id: liveWindowChip
                            required property var modelData
                            width: Math.min(Style.space(220), liveWindowRow.implicitWidth + Style.space(12))
                            height: Style.space(22)
                            radius: Style.space(4)
                            color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.16)
                            border.width: 1
                            border.color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.35)
                            Accessible.role: Accessible.StaticText
                            Accessible.name: liveWindowChip.modelData.name
                            Accessible.description: liveWindowChip.modelData.floating
                              ? strings.t("settings.workspaceTileFloating")
                              : strings.t("settings.workspaceLiveWindow")

                            RowLayout {
                              id: liveWindowRow
                              anchors.centerIn: parent
                              spacing: Style.space(4)

                              Image {
                                source: String(liveWindowChip.modelData.icon || "")
                                visible: source !== "" && status !== Image.Error
                                Layout.preferredWidth: Style.space(12)
                                Layout.preferredHeight: Style.space(12)
                                sourceSize.width: Style.space(24)
                                sourceSize.height: Style.space(24)
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                cache: true
                              }

                              Text {
                                Layout.maximumWidth: Style.space(150)
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                text: liveWindowChip.modelData.name
                                color: Commons.Color.popups.text
                                font.family: Style.font.family
                                font.pixelSize: Style.font.caption
                              }
                            }
                          }
                        }
                      }

                      Text {
                        visible: root.workspaceLayoutSaving
                        textFormat: Text.PlainText
                        text: strings.t("popup.saving")
                        color: Commons.Color.popups.text
                        opacity: 0.7
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                      }

                      Text {
                        visible: root.workspaceLayoutError !== ""
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                        text: root.workspaceLayoutError
                        color: Commons.Color.urgent
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                      }

                      Text {
                        visible: root.workspaceFactsError !== ""
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                        text: root.workspaceFactsError
                        color: Commons.Color.urgent
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                      }

                      Text {
                        visible: root.workspaceFactsLoaded && root.workspaceFacts
                          && root.workspaceFacts.available === false
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                        text: strings.t("settings.workspaceUnavailable")
                        color: Commons.Color.popups.text
                        opacity: 0.65
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                      }
                    }
                  }

                  Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: strings.t("settings.workspaceLayoutHint")
                    color: Commons.Color.popups.text
                    opacity: 0.58
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                  }
                }

                RowLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(6)

                  Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: strings.t("settings.appsCount").arg(Commons.I18n.formatNumber(root.appRows.length))
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }

                  Button {
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                    tooltipText: text
                    text: strings.t("settings.wizard")
                    focusable: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.bodySmall
                    onClicked: root.requestWizard()
                  }

                  Button {
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                    tooltipText: text
                    text: strings.t("settings.refresh")
                    focusable: true
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    fontSize: Style.font.bodySmall
                    onClicked: root.reloadConfig()
                  }
                }

                Text {
                  Layout.fillWidth: true
                  wrapMode: Text.WordWrap
                  textFormat: Text.PlainText
                  text: strings.t("settings.wizardHint")
                  color: Commons.Color.popups.text
                  opacity: 0.58
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }

                Text {
                  visible: root.configLoaded && root.appRows.length === 0
                  Layout.fillWidth: true
                  wrapMode: Text.WordWrap
                  textFormat: Text.PlainText
                  text: strings.t("settings.noApps")
                  color: Commons.Color.popups.text
                  opacity: 0.7
                  font.family: Style.font.family
                  font.pixelSize: Style.font.bodySmall
                }

                ColumnLayout {
                  visible: root.appRows.length > 0
                  Layout.fillWidth: true
                  spacing: Style.space(4)

                  Repeater {
                    model: root.appRows

                    Rectangle {
                      id: appRow
                      required property var modelData
                      Layout.fillWidth: true
                      implicitHeight: appRowContent.implicitHeight + Style.space(10)
                      radius: Style.space(5)
                      color: Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)

                      RowLayout {
                        id: appRowContent
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Style.space(8)
                        anchors.rightMargin: Style.space(4)
                        spacing: Style.space(6)

                        Image {
                          id: settingsAppIcon
                          source: root.iconSource(appRow.modelData.icon)
                          sourceSize.width: Style.space(18)
                          sourceSize.height: Style.space(18)
                          Layout.preferredWidth: Style.space(18)
                          Layout.preferredHeight: Style.space(18)
                          fillMode: Image.PreserveAspectFit
                          asynchronous: true
                        }

                        Text {
                          visible: settingsAppIcon.status !== Image.Ready
                          Layout.preferredWidth: Style.space(18)
                          horizontalAlignment: Text.AlignHCenter
                          textFormat: Text.PlainText
                          text: "󰀻"
                          color: Commons.Color.popups.text
                          opacity: 0.6
                          font.family: Style.font.family
                          font.pixelSize: Style.font.body
                        }

                        Text {
                          Layout.fillWidth: true
                          textFormat: Text.PlainText
                          elide: Text.ElideRight
                          text: appRow.modelData.name
                          color: Commons.Color.popups.text
                          font.family: Style.font.family
                          font.pixelSize: Style.font.body
                        }

                        Text {
                          visible: appRow.modelData.workspace !== ""
                          textFormat: Text.PlainText
                          text: strings.t("popup.workspace").arg(root.workspaceLabel(appRow.modelData.workspace))
                          color: Commons.Color.accent
                          font.family: Style.font.family
                          font.pixelSize: Style.font.bodySmall
                          font.bold: true
                        }

                        Text {
                          visible: appRow.modelData.winClass !== ""
                          Layout.maximumWidth: Style.space(150)
                          textFormat: Text.PlainText
                          elide: Text.ElideRight
                          text: appRow.modelData.winClass
                          color: Commons.Color.popups.text
                          opacity: 0.58
                          font.family: Style.font.family
                          font.pixelSize: Style.font.caption
                        }

                        PanelActionButton {
                          iconText: "↑"
                          size: Style.space(22)
                          enabled: !root.mutationSaving && appRow.modelData.index > 1
                          focusable: enabled
                          foreground: Commons.Color.popups.text
                          hoverColor: Commons.Color.accent
                          tooltipText: strings.t("settings.moveUp")
                          Accessible.role: Accessible.Button
                          Accessible.name: strings.t("settings.moveUp")
                          onClicked: root.moveApp(appRow.modelData.index, "up")
                        }

                        PanelActionButton {
                          iconText: "↓"
                          size: Style.space(22)
                          enabled: !root.mutationSaving && appRow.modelData.index < root.appRows.length
                          focusable: enabled
                          foreground: Commons.Color.popups.text
                          hoverColor: Commons.Color.accent
                          tooltipText: strings.t("settings.moveDown")
                          Accessible.role: Accessible.Button
                          Accessible.name: strings.t("settings.moveDown")
                          onClicked: root.moveApp(appRow.modelData.index, "down")
                        }

                        PanelActionButton {
                          iconText: "✎"
                          size: Style.space(24)
                          focusable: true
                          foreground: Commons.Color.popups.text
                          hoverColor: Commons.Color.accent
                          tooltipText: strings.t("popup.action.edit")
                          Accessible.role: Accessible.Button
                          Accessible.name: strings.t("popup.action.edit")
                          Accessible.description: strings.t("popup.action.edit")
                          onClicked: root.startEditApp(appRow.modelData.index)
                        }

                        PanelActionButton {
                          iconText: "✕"
                          size: Style.space(24)
                          focusable: true
                          foreground: Commons.Color.popups.text
                          hoverColor: Commons.Color.urgent
                          tooltipText: strings.t("popup.action.remove")
                          Accessible.role: Accessible.Button
                          Accessible.name: strings.t("popup.action.remove")
                          Accessible.description: strings.t("popup.action.remove")
                          onClicked: root.requestRemoveApp(appRow.modelData.index)
                        }
                      }
                    }
                  }
                }

                Rectangle {
                  visible: root.editingIndex > 0 && !root.mutationSaving
                  Layout.fillWidth: true
                  implicitHeight: editColumn.implicitHeight + Style.space(16)
                  radius: Style.space(5)
                  color: Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent)

                  ColumnLayout {
                    id: editColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Style.space(8)
                    spacing: Style.space(6)

                    Text {
                      textFormat: Text.PlainText
                      text: strings.t("popup.editTitle")
                      color: Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }

                    TextField {
                      Accessible.name: strings.t("popup.editName")
                      Layout.fillWidth: true
                      placeholderText: strings.t("popup.editName")
                      text: root.editName
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      verticalPadding: Style.space(4)
                      onTextChanged: if (text !== root.editName) root.editName = text
                    }

                    TextField {
                      Accessible.name: strings.t("popup.editWorkspace")
                      Layout.fillWidth: true
                      placeholderText: strings.t("popup.editWorkspace")
                      text: root.editWorkspace
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      verticalPadding: Style.space(4)
                      onTextChanged: if (text !== root.editWorkspace) root.editWorkspace = text
                    }

                    TextField {
                      Accessible.name: strings.t("popup.editClass")
                      Layout.fillWidth: true
                      placeholderText: strings.t("popup.editClass")
                      text: root.editClass
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      verticalPadding: Style.space(4)
                      onTextChanged: if (text !== root.editClass) root.editClass = text
                    }

                    TextField {
                      Accessible.name: strings.t("settings.matchTitle")
                      Layout.fillWidth: true
                      placeholderText: strings.t("settings.matchTitle")
                      text: root.editMatchTitle
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      verticalPadding: Style.space(4)
                      onTextChanged: if (text !== root.editMatchTitle) root.editMatchTitle = text
                    }

                    TextField {
                      Accessible.name: strings.t("settings.appIcon")
                      Layout.fillWidth: true
                      placeholderText: strings.t("settings.appIcon")
                      text: root.editIcon
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      verticalPadding: Style.space(4)
                      onTextChanged: if (text !== root.editIcon) root.editIcon = text
                    }

                    TextField {
                      Accessible.name: strings.t("settings.windowMonitor")
                      Layout.fillWidth: true
                      placeholderText: strings.t("settings.windowMonitor")
                      text: root.editMonitor
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      onTextChanged: if (text !== root.editMonitor) root.editMonitor = text
                    }
                    TextField {
                      Accessible.name: strings.t("settings.windowSize")
                      Layout.fillWidth: true
                      placeholderText: strings.t("settings.windowSize")
                      text: root.editSize
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      onTextChanged: if (text !== root.editSize) root.editSize = text
                    }
                    TextField {
                      Accessible.name: strings.t("settings.windowMove")
                      Layout.fillWidth: true
                      placeholderText: strings.t("settings.windowMove")
                      text: root.editMove
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      onTextChanged: if (text !== root.editMove) root.editMove = text
                    }
                    RowLayout {
                      Layout.fillWidth: true
                      Button {
                        Layout.fillWidth: true
                        text: strings.t("settings.windowFloating") + (root.editFloating ? " ✓" : "")
                        Accessible.name: strings.t("settings.windowFloating")
                        tooltipText: Accessible.name
                        focusable: true
                        foreground: Commons.Color.popups.text
                        accent: Commons.Color.accent
                        fontSize: Style.font.caption
                        onClicked: root.editFloating = !root.editFloating
                      }
                      Button {
                        Layout.fillWidth: true
                        text: strings.t("settings.windowFullscreen") + " " + root.editFullscreen
                        Accessible.name: strings.t("settings.windowFullscreen")
                        tooltipText: Accessible.name
                        focusable: true
                        foreground: Commons.Color.popups.text
                        accent: Commons.Color.accent
                        fontSize: Style.font.caption
                        onClicked: root.editFullscreen = (root.editFullscreen + 1) % 4
                      }
                    }

                    Button {
                      Accessible.role: Accessible.Button
                      Accessible.name: root.captureCountdown > 0
                        ? strings.t("settings.captureCountdown").arg(root.captureCountdown)
                        : strings.t("settings.captureWindow")
                      text: Accessible.name
                      tooltipText: text
                      enabled: root.captureCountdown === 0 && !operationProcess.running
                      focusable: true
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.bodySmall
                      onClicked: root.beginCapture()
                    }

                    RowLayout {
                      spacing: Style.space(6)

                      Button {
                        Accessible.role: Accessible.Button
                        Accessible.name: text
                        tooltipText: text
                        text: strings.t("popup.cancel")
                        focusable: true
                        foreground: Commons.Color.popups.text
                        accent: Commons.Color.accent
                        fontSize: Style.font.bodySmall
                        onClicked: root.closeEditApp()
                      }

                      Button {
                        Accessible.role: Accessible.Button
                        Accessible.name: text
                        tooltipText: text
                        text: root.mutationSaving ? strings.t("popup.saving") : strings.t("popup.save")
                        enabled: !root.mutationSaving
                        focusable: true
                        foreground: Commons.Color.popups.text
                        accent: Commons.Color.accent
                        fontSize: Style.font.bodySmall
                        onClicked: root.startUpdateApp()
                      }
                    }
                  }
                }

                Rectangle {
                  visible: root.removeConfirmIndex > 0 && !root.mutationSaving
                  Layout.fillWidth: true
                  implicitHeight: confirmColumn.implicitHeight + Style.space(16)
                  radius: Style.space(5)
                  color: Style.normalFillFor(Commons.Color.popups.text, Commons.Color.urgent)

                  ColumnLayout {
                    id: confirmColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Style.space(8)
                    spacing: Style.space(6)

                    Text {
                      Layout.fillWidth: true
                      wrapMode: Text.WordWrap
                      textFormat: Text.PlainText
                      text: strings.t("popup.removeConfirm").arg(root.appNameByIndex(root.removeConfirmIndex))
                      color: Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    RowLayout {
                      spacing: Style.space(6)

                      Button {
                        Accessible.role: Accessible.Button
                        Accessible.name: text
                        tooltipText: text
                        text: strings.t("popup.cancel")
                        focusable: true
                        foreground: Commons.Color.popups.text
                        accent: Commons.Color.accent
                        fontSize: Style.font.bodySmall
                        onClicked: root.cancelRemoveApp()
                      }

                      Button {
                        Accessible.role: Accessible.Button
                        Accessible.name: text
                        tooltipText: text
                        text: root.mutationSaving ? strings.t("popup.saving") : strings.t("popup.removeConfirmAction")
                        enabled: !root.mutationSaving
                        focusable: true
                        foreground: Commons.Color.popups.text
                        accent: Commons.Color.urgent
                        fontSize: Style.font.bodySmall
                        onClicked: root.confirmRemoveApp()
                      }
                    }
                  }
                }

                Text {
                  visible: root.mutationSaving
                  textFormat: Text.PlainText
                  text: strings.t("popup.saving")
                  color: Commons.Color.popups.text
                  opacity: 0.7
                  font.family: Style.font.family
                  font.pixelSize: Style.font.bodySmall
                }

                Rectangle {
                  Layout.fillWidth: true
                  implicitHeight: 1
                  color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.14)
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(6)

                  Text {
                    textFormat: Text.PlainText
                    text: strings.t("settings.tools")
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    TextField {
                      Layout.fillWidth: true
                      Accessible.name: strings.t("settings.snapshotProfile")
                      placeholderText: strings.t("settings.snapshotProfile")
                      text: root.snapshotProfileName
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      onTextChanged: root.snapshotProfileName = text
                    }
                    Button {
                      text: strings.t("settings.snapshotProfile")
                      Accessible.name: text
                      tooltipText: text
                      enabled: root.snapshotProfileName.trim() !== "" && !operationProcess.running
                      focusable: true
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.bodySmall
                      onClicked: root.startSnapshotProfile()
                    }
                  }

                  Flow {
                    Layout.fillWidth: true
                    spacing: Style.space(5)
                    Button {
                      text: strings.t("settings.requireAC") + (root.activeRequireAC ? " ✓" : "")
                      Accessible.name: strings.t("settings.requireAC")
                      tooltipText: Accessible.name
                      enabled: !root.mutationSaving && !mutationProcess.running
                      focusable: true
                      foreground: root.activeRequireAC ? Commons.Color.accent : Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.caption
                      onClicked: root.toggleRequireAC()
                    }
                    Button {
                      text: strings.t("settings.exportProfile")
                      Accessible.name: text
                      tooltipText: text
                      enabled: !operationProcess.running && (root.rawProfiles.length === 0 || root.selectedProfile !== "")
                      focusable: true
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.caption
                      onClicked: root.exportSelectedProfile()
                    }
                  }

                  TextField {
                    Layout.fillWidth: true
                    Accessible.name: strings.t("settings.importPath")
                    placeholderText: strings.t("settings.importPath")
                    text: root.portableImportPath
                    foreground: Commons.Color.popups.text
                    accent: Commons.Color.accent
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    onTextChanged: root.portableImportPath = text
                  }
                  RowLayout {
                    Layout.fillWidth: true
                    TextField {
                      Layout.fillWidth: true
                      Accessible.name: strings.t("settings.importName")
                      placeholderText: strings.t("settings.importName")
                      text: root.portableImportName
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      onTextChanged: root.portableImportName = text
                    }
                    Button {
                      text: strings.t("settings.overwriteProfile") + (root.overwritePortableProfile ? " ✓" : "")
                      Accessible.name: strings.t("settings.overwriteProfile")
                      tooltipText: Accessible.name
                      focusable: true
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.caption
                      onClicked: root.overwritePortableProfile = !root.overwritePortableProfile
                    }
                    Button {
                      text: strings.t("settings.importProfile")
                      Accessible.name: text
                      tooltipText: text
                      enabled: root.portableImportPath.trim() !== "" && !operationProcess.running
                      focusable: true
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.caption
                      onClicked: root.importPortableProfile()
                    }
                  }

                  Flow {
                    Layout.fillWidth: true
                    spacing: Style.space(4)
                    Button {
                      text: strings.t("settings.mergeTemplate").arg("gaming")
                      Accessible.name: text
                      tooltipText: text
                      enabled: !operationProcess.running
                      focusable: true
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.caption
                      onClicked: root.mergeTemplate("gaming")
                    }
                    Button {
                      text: strings.t("settings.mergeTemplate").arg("work")
                      Accessible.name: text
                      tooltipText: text
                      enabled: !operationProcess.running
                      focusable: true
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.caption
                      onClicked: root.mergeTemplate("work")
                    }
                    Button {
                      text: strings.t("settings.mergeTemplate").arg("minimal")
                      Accessible.name: text
                      tooltipText: text
                      enabled: !operationProcess.running
                      focusable: true
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.caption
                      onClicked: root.mergeTemplate("minimal")
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    Button {
                      text: strings.t("settings.runDoctor")
                      Accessible.name: text
                      tooltipText: text
                      enabled: !operationProcess.running
                      focusable: true
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.bodySmall
                      onClicked: root.runDoctor(false)
                    }
                    Button {
                      visible: root.doctorNeedsFix()
                      text: strings.t("settings.fixNow")
                      Accessible.name: text
                      tooltipText: text
                      enabled: !operationProcess.running
                      focusable: true
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.urgent
                      fontSize: Style.font.bodySmall
                      onClicked: root.runDoctor(true)
                    }
                  }

                  Repeater {
                    model: root.doctorReport && Array.isArray(root.doctorReport.checks) ? root.doctorReport.checks : []
                    Text {
                      required property var modelData
                      Layout.fillWidth: true
                      wrapMode: Text.WordWrap
                      textFormat: Text.PlainText
                      text: (modelData.status === "error" ? "● " : modelData.status === "warning" ? "● " : "✓ ") + modelData.name + ": " + modelData.message
                      color: modelData.status === "error" ? Commons.Color.urgent : modelData.status === "warning" ? Commons.Color.accent : Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                    }
                  }
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(8)

                  Text {
                    textFormat: Text.PlainText
                    text: strings.t("settings.general")
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }

                  Text {
                    visible: root.hasWidgetOverrides
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: strings.t("settings.widgetOverrideNote")
                    color: Commons.Color.popups.text
                    opacity: 0.6
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(8)

                    Text {
                      Layout.preferredWidth: Style.space(135)
                      textFormat: Text.PlainText
                      wrapMode: Text.WordWrap
                      text: strings.t("settings.icon")
                      color: Commons.Color.popups.text
                      opacity: 0.75
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                    }

                    TextField {
                      Accessible.name: strings.t("settings.icon")
                      Layout.fillWidth: true
                      text: root.generalIcon
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      verticalPadding: Style.space(4)
                      onTextChanged: if (text !== root.generalIcon) root.generalIcon = text
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(8)

                    Text {
                      Layout.preferredWidth: Style.space(135)
                      Layout.fillWidth: false
                      textFormat: Text.PlainText
                      wrapMode: Text.WordWrap
                      text: strings.t("settings.notify")
                      color: Commons.Color.popups.text
                      opacity: 0.75
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                    }

                    Button {
                      Accessible.role: Accessible.Button
                      Accessible.name: text
                      tooltipText: text
                      text: root.generalNotify ? strings.t("settings.notifyOn") : strings.t("settings.notifyOff")
                      focusable: true
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      fontSize: Style.font.bodySmall
                      onClicked: root.generalNotify = !root.generalNotify
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(8)

                    Text {
                      Layout.preferredWidth: Style.space(135)
                      textFormat: Text.PlainText
                      wrapMode: Text.WordWrap
                      text: strings.t("settings.launchGrace")
                      color: Commons.Color.popups.text
                      opacity: 0.75
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                    }

                    TextField {
                      Accessible.name: strings.t("settings.launchGrace")
                      Layout.fillWidth: true
                      text: root.generalGrace
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      verticalPadding: Style.space(4)
                      onTextChanged: if (text !== root.generalGrace) root.generalGrace = text
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(8)

                    Text {
                      Layout.preferredWidth: Style.space(135)
                      textFormat: Text.PlainText
                      wrapMode: Text.WordWrap
                      text: strings.t("settings.keybind")
                      color: Commons.Color.popups.text
                      opacity: 0.75
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                    }

                    TextField {
                      Accessible.name: strings.t("settings.keybind")
                      Layout.fillWidth: true
                      placeholderText: "SUPER + SHIFT + W"
                      text: root.generalKeybind
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      verticalPadding: Style.space(4)
                      onTextChanged: if (text !== root.generalKeybind) root.generalKeybind = text
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(8)

                    Text {
                      Layout.preferredWidth: Style.space(135)
                      textFormat: Text.PlainText
                      wrapMode: Text.WordWrap
                      text: strings.t("settings.defaultProfile")
                      color: Commons.Color.popups.text
                      opacity: 0.75
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                    }

                    TextField {
                      Accessible.name: strings.t("settings.defaultProfile")
                      Layout.fillWidth: true
                      text: root.generalDefaultProfile
                      foreground: Commons.Color.popups.text
                      accent: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      verticalPadding: Style.space(4)
                      onTextChanged: if (text !== root.generalDefaultProfile) root.generalDefaultProfile = text
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(8)

                    RowLayout {
                      Layout.fillWidth: true
                      spacing: Style.space(8)

                      Button {
                        Accessible.role: Accessible.Button
                        Accessible.name: text
                        tooltipText: text
                        text: root.mutationSaving ? strings.t("popup.saving") : strings.t("settings.saveGeneral")
                        enabled: root.configLoaded && !root.mutationSaving
                        focusable: true
                        foreground: Commons.Color.popups.text
                        accent: Commons.Color.accent
                        fontSize: Style.font.bodySmall
                        onClicked: root.saveGeneral()
                      }

                      Button {
                        Accessible.role: Accessible.Button
                        Accessible.name: text
                        tooltipText: text
                        text: strings.t("settings.silenceReminder")
                        enabled: root.service !== null
                        focusable: true
                        foreground: Commons.Color.popups.text
                        accent: Commons.Color.accent
                        fontSize: Style.font.bodySmall
                        onClicked: root.silenceReminder()
                      }
                    }
                  }
                }
              }
            }

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              elide: Text.ElideMiddle
              text: strings.t("settings.commandHint").arg(root.pluginId)
              color: Commons.Color.popups.text
              opacity: 0.5
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }
          }
        }
      }
    }
  }
}
