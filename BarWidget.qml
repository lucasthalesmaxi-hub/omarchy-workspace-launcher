import QtQuick
import QtQuick.Controls as QQC
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ServiceLink.js" as ServiceLink

BarWidget {
  id: root
  moduleName: "ltm.workspace-launcher"

  readonly property int maxApps: 32
  readonly property int maxProfiles: 16
  readonly property int maxNameLength: 80
  readonly property int maxProfileNameLength: 40
  readonly property color barForeground: root.bar ? root.bar.barForeground : Commons.Color.foreground
  readonly property string homeDir: Quickshell.env("HOME") || ""
  readonly property string configHome: {
    var xdg = String(Quickshell.env("XDG_CONFIG_HOME") || "").trim()
    if (xdg !== "" && xdg.charAt(0) === "/") return xdg.replace(/\/+$/, "")
    return root.homeDir + "/.config"
  }
  readonly property string stateHome: {
    var xdg = String(Quickshell.env("XDG_STATE_HOME") || "").trim()
    if (xdg !== "" && xdg.charAt(0) === "/") return xdg.replace(/\/+$/, "")
    return root.homeDir + "/.local/state"
  }
  readonly property string stateDir: root.stateHome + "/omarchy-workspace-launcher"
  readonly property string activeProfilePath: root.stateDir + "/active-profile"
  readonly property string defaultConfigPath: root.configHome + "/omarchy/workspace-launcher.json"
  readonly property string configuredPath: root.expandPath(root.setting("configPath", "") || "")
  readonly property string configPath: root.configuredPath !== "" ? root.configuredPath : root.defaultConfigPath
  readonly property string launcherScript: {
    var url = String(Qt.resolvedUrl("bin/launch-setup"))
    return url.indexOf("file://") === 0 ? decodeURIComponent(url.slice(7)) : url
  }
  readonly property string generatorScript: {
    var url = String(Qt.resolvedUrl("bin/generate-hypr-rules"))
    return url.indexOf("file://") === 0 ? decodeURIComponent(url.slice(7)) : url
  }
  readonly property string exampleConfigPath: {
    var url = String(Qt.resolvedUrl("examples/workspace-launcher.json"))
    return url.indexOf("file://") === 0 ? decodeURIComponent(url.slice(7)) : url
  }
  readonly property var notifySettingRaw: root.setting("notify", undefined)
  readonly property bool notifyOverrideActive: typeof root.notifySettingRaw === "boolean"
  readonly property var launchGraceSettingRaw: root.setting("launchGraceSeconds", undefined)
  readonly property bool launchGraceOverrideActive: typeof root.launchGraceSettingRaw === "number"
    && isFinite(root.launchGraceSettingRaw)
    && Math.floor(root.launchGraceSettingRaw) === root.launchGraceSettingRaw
    && root.launchGraceSettingRaw >= 0
    && root.launchGraceSettingRaw <= 300
  readonly property bool hasKeybindSetting: {
    var value = root.settings ? root.settings["keybind"] : undefined
    return typeof value === "string"
  }
  readonly property string keybindSettingText: {
    var raw = root.setting("keybind", "")
    return typeof raw === "string" ? raw.trim() : ""
  }
  readonly property bool keybindSettingValid: root.keybindSettingText === ""
    || (root.keybindSettingText.length <= 64 && !/[\u0000-\u001f\u007f"']/.test(root.keybindSettingText))
  readonly property bool keybindOverrideActive: root.hasKeybindSetting && root.keybindSettingValid
  readonly property string defaultProfileSetting: {
    var raw = root.setting("defaultProfile", "")
    if (typeof raw !== "string") return ""
    var name = raw.trim()
    if (name === "" || name.length > root.maxProfileNameLength || /[\u0000-\u001f\u007f]/.test(name)) return ""
    return name
  }
  readonly property string appsSettingRaw: {
    var raw = root.setting("apps", "")
    return typeof raw === "string" ? raw.trim() : ""
  }
  readonly property string appsSettingJson: {
    if (root.appsSettingRaw === "" || root.appsSettingRaw.length > 65536) return ""
    try {
      var data = JSON.parse(root.appsSettingRaw)
      if (!Array.isArray(data) || data.length === 0) return ""
      return JSON.stringify(data)
    } catch (e) {
      return ""
    }
  }
  readonly property bool appsOverrideActive: root.profiles.length === 0 && root.appsSettingJson !== ""
  readonly property var appsOverrideList: {
    if (root.appsSettingJson === "") return []
    try {
      return root.parseApps(JSON.parse(root.appsSettingJson))
    } catch (e) {
      return []
    }
  }
  readonly property string badgeMode: {
    var raw = root.setting("badge", "Progress")
    if (typeof raw !== "string") return "Progress"
    var clean = raw.trim().toLowerCase()
    if (clean === "progress") return "Progress"
    if (clean === "count") return "Count"
    if (clean === "dot") return "Dot"
    if (clean === "highlight") return "Highlight"
    if (clean === "none") return "None"
    return "Progress"
  }
  readonly property bool alertHighlightEnabled: {
    var raw = root.setting("alertHighlight", true)
    if (typeof raw === "boolean") return raw
    if (typeof raw === "string") return !/^(false|0|no|off)$/i.test(raw.trim())
    return true
  }
  readonly property string rulesPath: root.configHome + "/hypr/workspace-launcher.lua"
  readonly property string reminderMode: {
    var raw = root.setting("reminder", "Off")
    if (typeof raw !== "string") return "Off"
    var clean = raw.trim().toLowerCase()
    if (clean === "once") return "Once"
    if (clean === "repeat") return "Repeat"
    return "Off"
  }
  readonly property int reminderAfterHour: {
    var raw = root.setting("reminderAfterHour", 9)
    if (typeof raw !== "number" || !isFinite(raw) || Math.floor(raw) !== raw || raw < 0 || raw > 23) return 9
    return raw
  }
  readonly property int reminderRepeatMinutes: {
    var raw = root.setting("reminderRepeatMinutes", 60)
    if (typeof raw !== "number" || !isFinite(raw) || Math.floor(raw) !== raw || raw < 5 || raw > 720) return 60
    return raw
  }
  readonly property var reminderConfig: ({
    mode: root.reminderMode,
    afterHour: root.reminderAfterHour,
    repeatMinutes: root.reminderRepeatMinutes
  })
  readonly property bool edgeGestureEnabled: {
    var raw = root.setting("edgeGesture", false)
    if (typeof raw === "boolean") return raw
    if (typeof raw === "string") return !/^(false|0|no|off|)$/i.test(raw.trim())
    return false
  }
  onReminderConfigChanged: {
    if (root.svc && typeof root.svc.configureReminder === "function") root.svc.configureReminder(root.reminderConfig)
  }

  property var rootApps: []
  property var profiles: []
  property var scenes: []
  property string defaultProfileName: ""
  property string selectedProfileName: ""
  property string profileStateName: ""
  property string pendingProfileWrite: ""
  property var appStatuses: ({})
  property var appIcons: ({})
  property bool localBatteryBlocked: false
  property string configIcon: ""
  property bool popupOpen: false
  property bool statusRefreshPending: false
  property bool wizardOpen: false
  property string wizardStage: "select"
  property bool wizardDiscovering: false
  property bool wizardSaving: false
  property string wizardQuery: ""
  property string wizardError: ""
  property string wizardNotice: ""
  property string popupQuery: ""
  property int popupSelectedIndex: 0
  property int lastWizardRequest: 0
  property int popupDraggingIndex: 0
  property int popupPressedIndex: 0
  property int popupDragTarget: 0
  property string popupDragLabel: ""
  property var popupDragPoint: Qt.point(0, 0)
  property point popupDragStart: Qt.point(0, 0)
  property bool popupPeeking: false
  property int pendingWheelDelta: 0
  property real lastWheelHandlerAt: 0
  property var wizardCatalog: []
  property var wizardSelection: []
  property bool wizardDiscoverPending: false
  property string wizardDiscoverStdout: ""
  property string wizardDiscoverStderr: ""
  property int wizardDiscoverExit: -1
  property bool wizardDiscoverStdoutDone: false
  property bool wizardDiscoverStderrDone: false
  property bool wizardDiscoverStarted: false
  property string wizardSavePayload: ""
  property string wizardSaveStdout: ""
  property string wizardSaveStderr: ""
  property int wizardSaveExit: -1
  property bool wizardSaveStdoutDone: false
  property bool wizardSaveStderrDone: false
  property bool wizardSaveStarted: false

  property var svc: null
  property int serviceResolveTries: 0
  property var serviceListener: null
  property var serviceActionListener: null
  property bool statusRefreshing: false
  property bool localStatusLoaded: false
  property string statusError: ""
  property bool localRulesPresent: false
  readonly property bool statusBusy: root.svc ? root.svc.refreshing === true : root.statusRefreshing
  readonly property string statusErrorCode: root.svc ? String(root.svc.lastError || "") : root.statusError
  readonly property bool configAlert: root.statusErrorCode !== "" && root.statusErrorCode !== "no_config" && root.statusErrorCode !== "empty_config"
  readonly property bool missingAlert: root.svc ? root.svc.missingExecutableCount > 0 : root.localWarningCount("missing_executable") > 0
  readonly property bool rulesAlert: root.svc
    ? root.svc.rulesAlert === true
    : (!root.localRulesPresent && root.localStatusLoaded && root.localTotalCount > 0)
  readonly property bool alertActive: root.alertHighlightEnabled && (root.configAlert || root.missingAlert || root.rulesAlert)
  readonly property int badgeTotal: root.svc ? root.svc.totalCount : (root.localStatusLoaded ? root.localTotalCount : 0)
  readonly property int badgeOpen: root.svc ? root.svc.openCount : (root.localStatusLoaded ? root.localOpenCount : 0)
  readonly property int badgeLaunching: root.svc ? root.svc.launchingCount : (root.localStatusLoaded ? root.localStatusCount("launching") : 0)
  readonly property int badgeProgressCount: Math.min(root.badgeTotal, root.badgeOpen + root.badgeLaunching)
  readonly property int badgeMissingCount: Math.max(0, root.badgeTotal - root.badgeProgressCount)
  readonly property bool badgeIncomplete: root.badgeTotal > 0 && root.badgeMissingCount > 0
  // Count shows only what is still missing: the actionable number. It goes
  // away once every configured app is open (or starting), so the resting bar
  // stays quiet; the tooltip keeps the full "open/total" summary.
  readonly property string badgeCountText: root.badgeMode === "Count" && !root.vertical && root.badgeMissingCount > 0
    ? Commons.I18n.formatNumber(root.badgeMissingCount)
    : ""
  // Progress mode: a thin capsule beside the icon filled by apps actually
  // open (so it grows as windows map) and visible while something is still
  // missing or starting; once everything is open it disappears with the accent.
  readonly property real badgeOpenRatio: root.badgeTotal > 0
    ? Math.max(0, Math.min(1, root.badgeOpen / root.badgeTotal))
    : 0
  readonly property bool badgeWorking: root.badgeTotal > 0 && (root.badgeMissingCount > 0 || root.badgeLaunching > 0)
  readonly property bool badgeProgressActive: root.badgeMode === "Progress" && root.badgeWorking
  readonly property bool badgeProgressVisible: root.badgeProgressActive && !root.vertical
  readonly property string badgeProgressLabel: root.badgeLaunching > 0
    ? strings.t("popup.setupStarting").arg(Commons.I18n.formatNumber(root.badgeProgressCount)).arg(Commons.I18n.formatNumber(root.badgeTotal))
    : strings.t("tooltip.pendingCount").arg(Commons.I18n.formatNumber(root.badgeMissingCount))
  readonly property bool badgeHighlightActive: root.badgeMode === "Highlight" && root.badgeIncomplete
  readonly property bool badgeDotVisible: root.badgeMode === "Dot" && (root.badgeIncomplete || root.alertActive)
  readonly property int localOpenCount: root.localStatusCount("open")
  readonly property int setupTotalCount: root.badgeTotal > 0 ? root.badgeTotal : root.parsedApps.length
  readonly property int setupMissingCount: Math.max(0, root.setupTotalCount - root.badgeProgressCount)
  readonly property int localTotalCount: root.localStatusLoaded ? Object.keys(root.appStatuses || {}).length : 0
  readonly property color urgentColor: root.bar ? root.bar.urgent : Commons.Color.urgent
  readonly property real badgeGap: Style.space(4)
  readonly property real badgeIconPad: (Style.bar.iconSlot - Style.bar.iconCanvas) / 2
  readonly property var statusArgsList: {
    var args = []
    if (root.configuredPath !== "") {
      args.push("--config")
      args.push(root.configuredPath)
    }
    if (root.profiles.length > 0 && root.activeProfileName !== "") {
      args.push("--profile")
      args.push(root.activeProfileName)
    }
    var overrides = root.settingOverrideArgs()
    for (var i = 0; i < overrides.length; i++) args.push(overrides[i])
    return args
  }
  onStatusArgsListChanged: root.pushServiceConfig()
  property var appWarnings: ({})
  property int editingAppIndex: 0
  property string editAppName: ""
  property string editAppWorkspace: ""
  property string editAppClass: ""
  property string actionError: ""
  property int removeConfirmIndex: 0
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

  readonly property string activeProfileName: {
    if (root.profiles.length === 0) return ""
    var candidates = [root.selectedProfileName, root.profileStateName, root.defaultProfileSetting, root.defaultProfileName, root.profiles[0].name]
    for (var i = 0; i < candidates.length; i++) {
      var name = String(candidates[i] || "")
      if (name !== "" && root.profileExists(name)) return name
    }
    return String(root.profiles[0].name || "")
  }

  readonly property var activeProfile: root.profileByName(root.activeProfileName)

  readonly property string activeProfileIcon: {
    var profile = root.activeProfile
    return profile && typeof profile.icon === "string" ? profile.icon : ""
  }

  readonly property var parsedApps: {
    if (root.profiles.length > 0) {
      var profile = root.activeProfile
      return profile && profile.apps ? profile.apps : []
    }
    if (root.appsOverrideActive) return root.appsOverrideList
    return root.rootApps
  }

  readonly property var wizardFilteredApps: {
    var apps = root.wizardCatalog
    if (!Array.isArray(apps)) return []
    var query = String(root.wizardQuery || "").trim().toLowerCase()
    var terms = query !== "" ? query.split(/\s+/) : []
    var out = []
    for (var i = 0; i < apps.length && out.length < 200; i++) {
      var app = apps[i]
      if (!app) continue
      if (terms.length > 0) {
        var haystack = (app.name + " " + app.desktopId + " " + app.winClass).toLowerCase()
        var matches = true
        for (var t = 0; t < terms.length; t++) {
          if (haystack.indexOf(terms[t]) === -1) {
            matches = false
            break
          }
        }
        if (!matches) continue
      }
      out.push(app)
    }
    return out
  }

  readonly property var popupFilteredApps: {
    var apps = root.parsedApps
    if (!Array.isArray(apps)) return []
    var query = String(root.popupQuery || "").trim().toLowerCase()
    var terms = query !== "" ? query.split(/\s+/) : []
    var out = []
    for (var i = 0; i < apps.length; i++) {
      var app = apps[i]
      if (!app) continue
      if (terms.length > 0) {
        var haystack = (String(app.name || "") + " " + String(app.workspace || "") + " " + String(app["class"] || "")).toLowerCase()
        var matches = true
        for (var t = 0; t < terms.length; t++) {
          if (haystack.indexOf(terms[t]) === -1) {
            matches = false
            break
          }
        }
        if (!matches) continue
      }
      out.push(app)
    }
    return out
  }
  onPopupFilteredAppsChanged: root.clampPopupSelection()
  onPopupQueryChanged: root.popupSelectedIndex = root.popupFilteredApps.length > 0 ? 0 : -1

  readonly property string iconGlyph: {
    var overrideIcon = root.sanitizeIcon(root.setting("icon", "") || "")
    if (overrideIcon !== "") return overrideIcon
    if (root.profiles.length > 0 && root.activeProfileIcon !== "") return root.activeProfileIcon
    return root.configIcon !== "" ? root.configIcon : "󰕰"
  }

  readonly property string computedTooltip: {
    var overrideTooltip = String(root.setting("tooltip", "") || "").trim()
    if (overrideTooltip !== "") return root.neutralizeMarkup(overrideTooltip)
    if (root.parsedApps.length === 0) return strings.t("tooltip.unconfigured")
    var names = []
    for (var i = 0; i < root.parsedApps.length; i++) {
      names.push(root.neutralizeMarkup(root.parsedApps[i].name))
    }
    var base = root.profiles.length > 0
      ? strings.t("tooltip.profileWithApps").arg(root.neutralizeMarkup(root.activeProfileName)).arg(names.join(", "))
      : strings.t("tooltip.withApps").arg(names.join(", "))
    if (root.badgeTotal > 0) {
      base += " · " + strings.t("tooltip.liveCount")
        .arg(Commons.I18n.formatNumber(root.badgeProgressCount))
        .arg(Commons.I18n.formatNumber(root.badgeTotal))
    }
    if (root.configAlert) base += " · " + strings.t("tooltip.alertConfig")
    if (root.missingAlert) base += " · " + strings.t("tooltip.alertMissing")
    if (root.rulesAlert) base += " · " + strings.t("tooltip.alertRules")
    return base
  }

  function expandPath(value) {
    var path = String(value || "").trim()
    if (path === "~") return root.homeDir
    if (path.indexOf("~/") === 0) return root.homeDir + path.slice(1)
    return path
  }

  function validCommand(cmd) {
    if (!Array.isArray(cmd) || cmd.length < 1 || cmd.length > 32) return false
    for (var i = 0; i < cmd.length; i++) {
      if (typeof cmd[i] !== "string" || cmd[i].length === 0 || cmd[i].length > 512) return false
    }
    return true
  }

  function workspaceLabel(value) {
    var raw = String(value || "").trim()
    var match = raw.match(/^(\d+)(?:\s|$)/)
    if (match) return Commons.I18n.formatNumber(Number(match[1]))
    return raw
  }

  function sanitizeIcon(value) {
    var clean = String(value || "").replace(/[<>&\u0000-\u001f\u007f]/g, "").trim()
    var out = ""
    var count = 0
    for (var i = 0; i < clean.length && count < 4; i++) {
      var code = clean.charCodeAt(i)
      if (code >= 0xD800 && code <= 0xDBFF && i + 1 < clean.length) {
        var next = clean.charCodeAt(i + 1)
        if (next >= 0xDC00 && next <= 0xDFFF) {
          out += clean.charAt(i) + clean.charAt(i + 1)
          i++
          count++
          continue
        }
      }
      if (code >= 0xDC00 && code <= 0xDFFF) continue
      out += clean.charAt(i)
      count++
    }
    return out
  }

  function neutralizeMarkup(value) {
    return String(value || "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/[\r\n\t]+/g, " ")
      .trim()
  }

  function parseApps(list) {
    var clean = []
    if (!Array.isArray(list)) return clean
    for (var i = 0; i < list.length && clean.length < root.maxApps; i++) {
      var entry = list[i]
      if (!entry || typeof entry !== "object" || Array.isArray(entry)) continue
      var name = typeof entry.name === "string"
        ? entry.name.trim().slice(0, root.maxNameLength) : ""
      if (!name || !root.validCommand(entry.command)) continue
      var ws = entry.workspace
      var wsLabel = ""
      if (typeof ws === "number" && Math.floor(ws) === ws && ws >= 1) {
        wsLabel = String(ws)
      } else if (typeof ws === "string" && ws.trim() !== "") {
        wsLabel = ws.trim().slice(0, 64)
      }
      var winClass = typeof entry["class"] === "string"
        ? entry["class"].trim().slice(0, 120) : ""
      clean.push({ index: i + 1, name: name, workspace: wsLabel, "class": winClass })
    }
    return clean
  }

  function validProfileName(value) {
    if (typeof value !== "string") return ""
    var name = value.trim()
    if (name === "" || name.length > root.maxProfileNameLength) return ""
    if (/[\u0000-\u001f\u007f]/.test(name)) return ""
    return name
  }

  function profileExists(name) {
    var key = String(name || "")
    if (key === "") return false
    for (var i = 0; i < root.profiles.length; i++) {
      if (root.profiles[i].name === key) return true
    }
    return false
  }

  function profileByName(name) {
    var key = String(name || "")
    if (key === "") return null
    for (var i = 0; i < root.profiles.length; i++) {
      if (root.profiles[i].name === key) return root.profiles[i]
    }
    return null
  }

  function parseConfig(raw) {
    try {
      var text = String(raw || "")
      if (text.length > 65536) {
        root.clearConfig()
        return
      }
      var data = JSON.parse(text || "{}")
      if (!data || typeof data !== "object" || Array.isArray(data)) {
        root.clearConfig()
        return
      }
      var icon = typeof data.icon === "string" ? root.sanitizeIcon(data.icon) : ""
      var clean = root.parseApps(Array.isArray(data.apps) ? data.apps : [])
      var cleanProfiles = []
      var rawProfiles = Array.isArray(data.profiles) ? data.profiles : []
      var seen = {}
      for (var p = 0; p < rawProfiles.length && cleanProfiles.length < root.maxProfiles; p++) {
        var profile = rawProfiles[p]
        if (!profile || typeof profile !== "object" || Array.isArray(profile)) continue
        var profileName = root.validProfileName(profile.name)
        if (profileName === "" || seen[profileName] === true) continue
        if (!Array.isArray(profile.apps)) continue
        var profileIcon = typeof profile.icon === "string" ? root.sanitizeIcon(profile.icon) : ""
        seen[profileName] = true
        cleanProfiles.push({
          name: profileName,
          icon: profileIcon,
          apps: root.parseApps(profile.apps)
        })
      }
      var cleanScenes = []
      var rawScenes = Array.isArray(data.scenes) ? data.scenes : []
      var sceneSeen = {}
      for (var s = 0; s < rawScenes.length && cleanScenes.length < 16; s++) {
        var scene = rawScenes[s]
        if (!scene || typeof scene !== "object" || Array.isArray(scene)) continue
        var sceneName = root.validProfileName(scene.name)
        if (sceneName === "" || sceneSeen[sceneName] === true) continue
        if (!Array.isArray(scene.apps)) continue
        var sceneIcon = typeof scene.icon === "string" ? root.sanitizeIcon(scene.icon) : ""
        sceneSeen[sceneName] = true
        cleanScenes.push({
          name: sceneName,
          icon: sceneIcon,
          apps: root.parseApps(scene.apps)
        })
      }
      var defaultProfile = typeof data.defaultProfile === "string" ? data.defaultProfile.trim() : ""
      if (defaultProfile.length > root.maxProfileNameLength || /[\u0000-\u001f\u007f]/.test(defaultProfile)) {
        defaultProfile = ""
      }
      root.configIcon = icon
      root.rootApps = clean
      root.profiles = cleanProfiles
      root.scenes = cleanScenes
      root.defaultProfileName = defaultProfile
    } catch (e) {
      root.clearConfig()
    }
  }

  function clearConfig() {
    root.configIcon = ""
    root.rootApps = []
    root.profiles = []
    root.scenes = []
    root.defaultProfileName = ""
    root.appStatuses = ({})
    root.appWarnings = ({})
    root.localStatusLoaded = false
    root.statusError = ""
  }

  function writeActiveProfile(name) {
    if (!root.bar) return
    root.pendingProfileWrite = name
    if (!mkdirProcess.running) {
      mkdirProcess.command = ["mkdir", "-p", root.stateDir]
      mkdirProcess.running = true
    }
  }

  function applyProfile(name) {
    var profile = root.profileByName(name)
    if (!profile) return
    if (root.activeProfileName === profile.name && root.selectedProfileName === profile.name) return
    root.selectedProfileName = profile.name
    root.profileStateName = profile.name
    root.appStatuses = ({})
    root.appWarnings = ({})
    root.localStatusLoaded = false
    root.statusError = ""
    root.closeEditApp()
    root.cancelRemoveApp()
    root.writeActiveProfile(profile.name)
    root.refreshStatus()
  }

  function selectProfile(name) {
    root.applyProfile(name)
  }

  function cycleProfile(step) {
    if (root.profiles.length < 2) return
    var current = root.activeProfileName
    var index = 0
    for (var i = 0; i < root.profiles.length; i++) {
      if (root.profiles[i].name === current) {
        index = i
        break
      }
    }
    var count = root.profiles.length
    var next = ((index + Number(step || 0)) % count + count) % count
    root.applyProfile(root.profiles[next].name)
  }

  function settingOverrideArgs() {
    var args = []
    if (root.notifyOverrideActive) args.push(root.notifySettingRaw === true ? "--notify" : "--no-notify")
    if (root.launchGraceOverrideActive) {
      args.push("--launch-grace")
      args.push(String(root.launchGraceSettingRaw))
    }
    if (root.keybindOverrideActive) {
      args.push("--bind")
      args.push(root.keybindSettingText)
    }
    if (root.appsOverrideActive) {
      args.push("--apps-json")
      args.push(root.appsSettingJson)
    }
    return args
  }

  function launcherCommand(extraArgs, includeProfile) {
    var cmd = Commons.Util.shellQuote(root.launcherScript)
    if (root.configuredPath !== "") {
      cmd += " --config " + Commons.Util.shellQuote(root.configuredPath)
    }
    if (includeProfile !== false && root.profiles.length > 0 && root.activeProfileName !== "") {
      cmd += " --profile " + Commons.Util.shellQuote(root.activeProfileName)
    }
    var overrides = root.settingOverrideArgs()
    for (var j = 0; j < overrides.length; j++) {
      cmd += " " + Commons.Util.shellQuote(overrides[j])
    }
    for (var i = 0; i < extraArgs.length; i++) {
      cmd += " " + Commons.Util.shellQuote(extraArgs[i])
    }
    return cmd
  }

  function clampPopupSelection() {
    var count = root.popupFilteredApps.length
    if (count === 0) {
      root.popupSelectedIndex = -1
    } else if (root.popupSelectedIndex < 0 || root.popupSelectedIndex >= count) {
      root.popupSelectedIndex = 0
    }
  }

  function movePopupSelection(delta) {
    var count = root.popupFilteredApps.length
    if (count === 0) {
      root.popupSelectedIndex = -1
      return
    }
    var current = root.popupSelectedIndex
    if (current < 0 || current >= count) current = 0
    else current = ((current + Number(delta || 0)) % count + count) % count
    root.popupSelectedIndex = current
  }

  function launchSelectedPopupApp() {
    var apps = root.popupFilteredApps
    if (apps.length === 0) return
    var idx = root.popupSelectedIndex
    if (idx < 0 || idx >= apps.length) idx = 0
    var app = apps[idx]
    if (!app) return
    root.activatePopupApp(app)
  }

  function launchPopupShortcut(position) {
    var apps = root.popupFilteredApps
    var idx = Number(position) - 1
    if (idx < 0 || idx >= apps.length) return
    var app = apps[idx]
    if (!app) return
    root.activatePopupApp(app)
  }

  function activatePopupApp(app) {
    if (!app) return
    root.popupOpen = false
    if (root.bar) root.bar.run(root.launcherCommand(["--app", String(app.name || ""), "--focus"]))
  }

  function appIconSource(icon) {
    var value = String(icon || "").trim()
    if (!value) return ""
    if (value.indexOf("file://") === 0) return value
    if (value.charAt(0) === "/") return "file://" + encodeURI(value)
    return Quickshell.iconPath(value, true)
  }

  function appIconFor(name) {
    if (root.appIcons[String(name || "")]) return root.appIcons[String(name || "")]
    var items = root.svc && Array.isArray(root.svc.items) ? root.svc.items : []
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i].name === name && typeof items[i].icon === "string") return items[i].icon
    }
    return ""
  }

  function focusPopupSearch() {
    if (typeof popupSearchField !== "undefined" && popupSearchField && popupSearchField.visible) {
      popupSearchField.forceActiveFocus()
    } else if (typeof popupKeys !== "undefined" && popupKeys) {
      popupKeys.forceActiveFocus()
    }
  }

  function widgetIsFocusedScreen() {
    var win = root.QsWindow.window
    var screen = win ? win.screen : null
    var monitor = Hyprland.focusedMonitor
    if (!screen || !monitor) return true
    return String(screen.name) === String(monitor.name)
  }

  function openWizardFromRequest() {
    if (!root.bar || !root.widgetIsFocusedScreen()) return
    root.popupOpen = true
    root.openWizard()
  }

  function openSettingsPanel() {
    root.popupOpen = false
    if (root.bar && root.bar.shell && typeof root.bar.shell.summon === "function") {
      if (root.bar.shell.summon(root.moduleName, "{}")) return
    }
    Quickshell.execDetached(["omarchy-shell", "shell", "summon", root.moduleName, "{}"])
  }

  function resolveService() {
    if (!root.svc && root.bar && root.bar.shell && typeof root.bar.shell.serviceFor === "function") {
      var found = root.bar.shell.serviceFor(root.moduleName)
      if (found) root.svc = found
    }
    if (!root.svc) {
      var linked = ServiceLink.current()
      if (linked) root.svc = linked
    }
  }

  function applyLinkedService(service) {
    if (service) root.svc = service
    else if (root.svc) root.svc = null
  }

  function pushServiceConfig() {
    if (!root.svc || typeof root.svc.configure !== "function") return
    root.svc.configure(root.statusArgsList)
  }

  onSvcChanged: {
    if (root.svc) {
      root.lastWizardRequest = Number(root.svc.wizardRequestSerial) || 0
      root.pushServiceConfig()
      if (typeof root.svc.configureReminder === "function") root.svc.configureReminder(root.reminderConfig)
      if (typeof root.svc.refreshIfStale === "function") root.svc.refreshIfStale(1500)
    } else {
      root.statusRefreshing = false
      root.statusRefreshPending = false
    }
  }

  Connections {
    target: root.svc
    function onWizardRequestSerialChanged() {
      if (!root.svc) return
      var serial = Number(root.svc.wizardRequestSerial) || 0
      if (serial === root.lastWizardRequest) return
      root.lastWizardRequest = serial
      root.openWizardFromRequest()
    }
  }

  onBarChanged: {
    root.resolveService()
    root.pushServiceConfig()
  }

  Component.onCompleted: {
    root.resolveService()
    root.serviceListener = function(service) { root.applyLinkedService(service) }
    ServiceLink.subscribe(root.serviceListener)
    root.serviceActionListener = function(action, payload) {
      if (action === "togglePopup") root.popupOpen = !root.popupOpen
      else if (action === "launch") root.launchSetup(true)
      else if (action === "teardown" && root.bar) root.bar.run(root.launcherCommand(["--teardown"]))
      else if (action === "switchProfile" && payload && typeof payload.name === "string") root.applyProfile(payload.name)
      else if (action === "refreshStatus") root.refreshStatus()
    }
    ServiceLink.subscribeActions(root.serviceActionListener)
    root.resolveService()
    root.pushServiceConfig()
  }

  Component.onDestruction: {
    if (root.serviceListener) ServiceLink.unsubscribe(root.serviceListener)
    if (root.serviceActionListener) ServiceLink.unsubscribeActions(root.serviceActionListener)
  }

  function launchSetup(fromPopup, forceBattery) {
    if (!root.bar) return
    root.bar.run(root.launcherCommand(forceBattery ? ["--force-battery"] : []))
    if (fromPopup) statusRefreshTimer.restart()
  }

  function launchApp(name) {
    if (!root.bar) return
    root.bar.run(root.launcherCommand(["--app", String(name || "")]))
    statusRefreshTimer.restart()
  }

  function launchFromPopup() {
    root.popupOpen = false
    if (root.batteryBlocked) root.launchSetup(true, true)
    else root.launchSetup(true)
  }

  readonly property bool batteryBlocked: root.svc ? root.svc.batteryBlocked : root.localBatteryBlocked

  function teardownSetup() {
    if (!root.bar || root.badgeOpen < 1) return
    root.popupOpen = false
    root.bar.run(root.launcherCommand(["--teardown"]))
    statusRefreshTimer.restart()
  }

  function relaunchApp(name) {
    if (!root.bar) return
    root.bar.run(root.launcherCommand(["--app", String(name || ""), "--force"]))
    statusRefreshTimer.restart()
  }

  function launchScene(name) {
    if (!root.bar) return
    var key = String(name || "")
    if (key === "") return
    root.popupOpen = false
    root.bar.run(root.launcherCommand(["--scene", key], false))
    statusRefreshTimer.restart()
  }

  function refreshStatusManual() {
    if (!root.bar) return
    root.refreshStatus()
  }

  function appByConfigIndex(index) {
    var key = Number(index) || 0
    var apps = root.parsedApps
    for (var i = 0; i < apps.length; i++) {
      if (apps[i].index === key) return apps[i]
    }
    return null
  }

  function openEditApp(index) {
    if (root.mutationSaving || root.appsOverrideActive) return
    var app = root.appByConfigIndex(index)
    if (!app) return
    root.removeConfirmIndex = 0
    root.editingAppIndex = app.index
    root.editAppName = app.name
    root.editAppWorkspace = app.workspace
    root.editAppClass = app["class"]
    root.actionError = ""
  }

  function closeEditApp() {
    root.editingAppIndex = 0
    root.editAppName = ""
    root.editAppWorkspace = ""
    root.editAppClass = ""
    root.actionError = ""
  }

  function requestRemoveApp(index) {
    if (root.mutationSaving || root.appsOverrideActive) return
    var app = root.appByConfigIndex(index)
    if (!app) return
    root.editingAppIndex = 0
    root.removeConfirmIndex = app.index
    root.actionError = ""
  }

  function cancelRemoveApp() {
    root.removeConfirmIndex = 0
    root.actionError = ""
  }

  function localWarningCount(code) {
    var map = root.appWarnings || {}
    var count = 0
    for (var key in map) {
      var list = map[key]
      if (Array.isArray(list) && list.indexOf(code) !== -1) count++
    }
    return count
  }

  function localStatusCount(status) {
    var map = root.appStatuses || {}
    var count = 0
    for (var key in map) {
      if (String(map[key]) === status) count++
    }
    return count
  }

  function handleBarPress(mouseButton) {
    if (mouseButton === Qt.RightButton) {
      root.popupOpen = !root.popupOpen
    } else if (mouseButton === Qt.MiddleButton) {
      root.cycleProfile(1)
    } else if (mouseButton === Qt.LeftButton) {
      root.popupOpen = false
      root.launchSetup(false)
    }
  }

  function handleBarWheel(delta, modifiers) {
    if (!delta) return
    var shift = (Number(modifiers || 0) & Qt.ShiftModifier) !== 0
    if (shift) {
      root.switchWorkspace(delta < 0 ? 1 : -1)
      return
    }
    if (root.profiles.length >= 2) root.cycleProfile(delta < 0 ? 1 : -1)
  }

  function switchWorkspace(step) {
    if (!step) return
    var target = step > 0 ? "m+1" : "m-1"
    Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + target + "\" })")
  }

  function queueBarWheel(delta) {
    if (!delta || Date.now() - root.lastWheelHandlerAt < 60) return
    root.pendingWheelDelta = delta
    wheelFallbackTimer.restart()
  }

  function cancelPopupDrag() {
    root.popupDraggingIndex = 0
    root.popupPressedIndex = 0
    root.popupDragTarget = 0
    root.popupDragLabel = ""
  }

  function updatePopupDragTarget(px, py) {
    if (!workspaceDropRow.visible || workspaceDropRow.width <= 0) {
      root.popupDragTarget = 0
      return
    }
    var local = workspaceDropRow.mapFromItem(popupKeys, px, py)
    if (local.x < 0 || local.x > workspaceDropRow.width || local.y < 0 || local.y > workspaceDropRow.height) {
      root.popupDragTarget = 0
      return
    }
    var count = 10
    var gap = workspaceDropRow.spacing
    var slot = (workspaceDropRow.width - gap * (count - 1)) / count
    var target = Math.floor(local.x / (slot + gap)) + 1
    root.popupDragTarget = Math.max(1, Math.min(count, target))
  }

  function moveAppToWorkspace(index, workspace) {
    if (root.mutationSaving || mutationProcess.running || root.appsOverrideActive) return
    var app = root.appByConfigIndex(index)
    if (!app) return
    var ws = Number(workspace)
    if (!isFinite(ws) || Math.floor(ws) !== ws || ws < 1 || ws > 99) return
    var payload = JSON.stringify({ workspace: ws }) + "\n"
    root.mutationSaving = true
    root.mutationMode = "update"
    root.mutationIndex = index
    root.actionError = ""
    root.resetMutationState()
    root.mutationPayload = payload
    mutationProcess.stdinEnabled = true
    mutationProcess.command = root.mutationArgs()
    mutationProcess.running = true
  }

  function warningsFor(name) {
    var key = String(name || "")
    var map = root.svc ? root.svc.warnings : root.appWarnings
    if (map && map[key] !== undefined) return map[key]
    return []
  }

  function warningLabelFor(name) {
    var warnings = root.warningsFor(name)
    if (!Array.isArray(warnings) || warnings.length === 0) return ""
    var labels = []
    for (var i = 0; i < warnings.length; i++) {
      if (warnings[i] === "missing_executable") labels.push(strings.t("popup.warning.missingExecutable"))
      else if (warnings[i] === "unknown_class") labels.push(strings.t("popup.warning.unknownClass"))
    }
    return labels.length > 0 ? "⚠ " + labels.join(" · ") : ""
  }

  function resetMutationState() {
    root.mutationPayload = ""
    root.mutationStdout = ""
    root.mutationStderr = ""
    root.mutationExit = -1
    root.mutationStdoutDone = false
    root.mutationStderrDone = false
    root.mutationStarted = false
  }

  function mutationArgs() {
    var args = [root.generatorScript, "--config", root.configPath]
    if (root.profiles.length > 0 && root.activeProfileName !== "") {
      args.push("--profile")
      args.push(root.activeProfileName)
    }
    if (root.mutationMode === "update") {
      args.push("--update-app")
      args.push(String(root.mutationIndex))
    } else if (root.mutationMode === "remove") {
      args.push("--remove-app")
      args.push(String(root.mutationIndex))
    }
    return args
  }

  function startUpdateApp() {
    if (root.mutationSaving) return
    if (mutationProcess.running) return
    var name = String(root.editAppName || "").trim()
    if (name === "") {
      root.actionError = strings.t("popup.errorName")
      return
    }
    var wsRaw = String(root.editAppWorkspace || "").trim()
    if (wsRaw === "") {
      root.actionError = strings.t("popup.errorWorkspace")
      return
    }
    var wsVal = /^\d+$/.test(wsRaw) ? Number(wsRaw) : wsRaw
    var patch = { name: name, workspace: wsVal, "class": String(root.editAppClass || "").trim() }
    var payload = JSON.stringify(patch) + "\n"
    if (payload.length > 1048576) {
      root.actionError = strings.t("popup.editError")
      return
    }
    root.mutationSaving = true
    root.mutationMode = "update"
    root.mutationIndex = root.editingAppIndex
    root.actionError = ""
    root.resetMutationState()
    root.mutationPayload = payload
    mutationProcess.stdinEnabled = true
    mutationProcess.command = root.mutationArgs()
    mutationProcess.running = true
  }

  function confirmRemoveApp() {
    if (root.mutationSaving) return
    if (mutationProcess.running) return
    root.mutationSaving = true
    root.mutationMode = "remove"
    root.mutationIndex = root.removeConfirmIndex
    root.actionError = ""
    root.resetMutationState()
    mutationProcess.stdinEnabled = false
    mutationProcess.command = root.mutationArgs()
    mutationProcess.running = true
  }

  function finishMutation() {
    if (root.mutationExit === -1 || !root.mutationStdoutDone || !root.mutationStderrDone) return
    var code = root.mutationExit
    var stderr = root.mutationStderr
    var mode = root.mutationMode
    root.resetMutationState()
    root.mutationSaving = false
    if (code !== 0) {
      var detail = String(stderr || "").replace(/\s+/g, " ").trim().slice(0, 200)
      root.actionError = strings.t(mode === "update" ? "popup.editError" : "popup.removeError")
        + (detail !== "" ? ": " + detail : "")
      return
    }
    root.editingAppIndex = 0
    root.removeConfirmIndex = 0
    root.editAppName = ""
    root.editAppWorkspace = ""
    root.editAppClass = ""
    root.actionError = ""
    root.appStatuses = ({})
    root.appWarnings = ({})
    root.localStatusLoaded = false
    root.statusError = ""
    configFile.reload()
    configReloadTimer.restart()
    statusRefreshTimer.restart()
    if (root.popupOpen) {
      root.wizardNotice = strings.t(mode === "update" ? "popup.updated" : "popup.removed")
      noticeTimer.restart()
    }
  }

  function createDefaultConfig() {
    if (!root.bar) return
    var dest = root.configPath
    var slash = dest.lastIndexOf("/")
    var parent = slash > 0 ? dest.slice(0, slash) : dest
    var cmd = "mkdir -p " + Commons.Util.shellQuote(parent)
    cmd += " && { [ -e " + Commons.Util.shellQuote(dest) + " ] || cp "
      + Commons.Util.shellQuote(root.exampleConfigPath) + " "
      + Commons.Util.shellQuote(dest) + "; }"
    root.bar.run(cmd)
    configFile.reload()
    configReloadTimer.restart()
  }

  function createDiscoveredConfig() {
    if (!root.bar) return
    var cmd = Commons.Util.shellQuote(root.generatorScript)
      + " --init " + Commons.Util.shellQuote(root.configPath)
    root.bar.run(cmd)
    configFile.reload()
    configReloadTimer.restart()
  }

  function parseDiscoveredApps(raw) {
    var data
    try {
      data = JSON.parse(String(raw || "[]"))
    } catch (e) {
      return null
    }
    if (!Array.isArray(data)) return null
    var clean = []
    for (var i = 0; i < data.length && clean.length < 2048; i++) {
      var item = data[i]
      if (!item || typeof item !== "object" || Array.isArray(item)) continue
      var desktopId = typeof item.desktopId === "string" ? item.desktopId.trim() : ""
      var name = typeof item.name === "string" ? item.name.trim().slice(0, root.maxNameLength) : ""
      var winClass = typeof item["class"] === "string" ? item["class"].trim().slice(0, 120) : ""
      if (desktopId === "" || name === "" || winClass === "" || !root.validCommand(item.command)) continue
      if (/[\u0000-\u001f\u007f]/.test(desktopId) || /[\u0000-\u001f\u007f]/.test(name) || /[\u0000-\u001f\u007f]/.test(winClass)) continue
      clean.push({
        desktopId: desktopId.slice(0, 200),
        name: name,
        winClass: winClass,
        command: item.command.slice()
      })
    }
    return clean
  }

  function resetWizardDiscoveryState() {
    root.wizardDiscoverStdout = ""
    root.wizardDiscoverStderr = ""
    root.wizardDiscoverExit = -1
    root.wizardDiscoverStdoutDone = false
    root.wizardDiscoverStderrDone = false
    root.wizardDiscoverStarted = false
  }

  function startWizardDiscovery() {
    if (!root.generatorScript) return
    if (wizardDiscoverProcess.running) {
      root.wizardDiscoverPending = true
      return
    }
    root.wizardDiscovering = true
    root.wizardError = ""
    root.wizardCatalog = []
    root.wizardSelection = []
    root.wizardQuery = ""
    if (typeof wizardSearchField !== "undefined" && wizardSearchField) wizardSearchField.text = ""
    root.resetWizardDiscoveryState()
    wizardDiscoverProcess.command = [root.generatorScript, "--discover"]
    wizardDiscoverProcess.running = true
  }

  function finishWizardDiscovery() {
    if (root.wizardDiscoverExit === -1 || !root.wizardDiscoverStdoutDone || !root.wizardDiscoverStderrDone) return
    var code = root.wizardDiscoverExit
    var stdout = root.wizardDiscoverStdout
    var stderr = root.wizardDiscoverStderr
    root.resetWizardDiscoveryState()
    root.wizardDiscovering = false
    if (root.wizardDiscoverPending) {
      root.wizardDiscoverPending = false
      root.startWizardDiscovery()
      return
    }
    if (!root.wizardOpen) return
    if (code !== 0) {
      var detail = String(stderr || "").replace(/\s+/g, " ").trim().slice(0, 180)
      root.wizardError = strings.t("wizard.errorDiscovery") + (detail !== "" ? " (" + detail + ")" : "")
      return
    }
    var parsed = root.parseDiscoveredApps(stdout)
    if (parsed === null) {
      root.wizardError = strings.t("wizard.errorDiscovery")
      return
    }
    root.wizardCatalog = parsed
    Qt.callLater(function() {
      if (root.wizardOpen && root.wizardStage === "select" && typeof wizardSearchField !== "undefined" && wizardSearchField && wizardSearchField.visible) {
        wizardSearchField.forceActiveFocus()
      }
    })
  }

  function openWizard() {
    if (!root.bar) return
    root.wizardOpen = true
    root.wizardStage = "select"
    root.wizardError = ""
    root.wizardNotice = ""
    root.startWizardDiscovery()
  }

  function closeWizard() {
    root.wizardOpen = false
    root.wizardStage = "select"
    root.wizardError = ""
    root.wizardQuery = ""
    if (typeof wizardSearchField !== "undefined" && wizardSearchField) wizardSearchField.text = ""
  }

  function wizardSelectedEntry(desktopId) {
    var key = String(desktopId || "")
    for (var i = 0; i < root.wizardSelection.length; i++) {
      if (root.wizardSelection[i].desktopId === key) return root.wizardSelection[i]
    }
    return null
  }

  function wizardAppById(desktopId) {
    var key = String(desktopId || "")
    for (var i = 0; i < root.wizardCatalog.length; i++) {
      if (root.wizardCatalog[i].desktopId === key) return root.wizardCatalog[i]
    }
    return null
  }

  function wizardToggleApp(desktopId) {
    if (root.wizardSaving) return
    var key = String(desktopId || "")
    if (key === "") return
    var next = []
    var removed = false
    var maxWorkspace = 0
    for (var i = 0; i < root.wizardSelection.length; i++) {
      var entry = root.wizardSelection[i]
      if (entry.desktopId === key) {
        removed = true
        continue
      }
      var ws = Number(entry.workspace) || 1
      if (ws > maxWorkspace) maxWorkspace = ws
      next.push({ desktopId: entry.desktopId, workspace: ws })
    }
    if (!removed) {
      if (next.length >= root.maxApps) return
      next.push({ desktopId: key, workspace: Math.min(9999, maxWorkspace + 1) })
    }
    root.wizardSelection = next
    root.wizardError = ""
  }

  function wizardAdjustWorkspace(desktopId, delta) {
    if (root.wizardSaving) return
    var key = String(desktopId || "")
    var next = []
    for (var i = 0; i < root.wizardSelection.length; i++) {
      var entry = root.wizardSelection[i]
      if (entry.desktopId === key) {
        var ws = Math.max(1, Math.min(9999, (Number(entry.workspace) || 1) + Number(delta || 0)))
        next.push({ desktopId: entry.desktopId, workspace: ws })
      } else {
        next.push({ desktopId: entry.desktopId, workspace: entry.workspace })
      }
    }
    root.wizardSelection = next
  }

  function wizardMoveSelected(desktopId, delta) {
    if (root.wizardSaving) return
    var key = String(desktopId || "")
    var next = root.wizardSelection.slice()
    var index = -1
    for (var i = 0; i < next.length; i++) {
      if (next[i].desktopId === key) {
        index = i
        break
      }
    }
    var target = index + Number(delta || 0)
    if (index === -1 || target < 0 || target >= next.length) return
    var item = next[index]
    next[index] = next[target]
    next[target] = item
    root.wizardSelection = next
  }

  function wizardGoOrder() {
    if (root.wizardSelection.length === 0) {
      root.wizardError = strings.t("wizard.errorEmpty")
      return
    }
    root.wizardError = ""
    root.wizardStage = "order"
  }

  function wizardBackToSelect() {
    root.wizardError = ""
    root.wizardStage = "select"
  }

  function wizardBuildConfig() {
    if (root.wizardSelection.length === 0) {
      root.wizardError = strings.t("wizard.errorEmpty")
      return null
    }
    var apps = []
    for (var i = 0; i < root.wizardSelection.length; i++) {
      var entry = root.wizardSelection[i]
      var app = root.wizardAppById(entry.desktopId)
      if (!app) {
        root.wizardError = strings.t("wizard.errorDiscovery")
        return null
      }
      var ws = Number(entry.workspace)
      if (!isFinite(ws) || Math.floor(ws) !== ws || ws < 1 || ws > 9999) {
        root.wizardError = strings.t("wizard.errorWorkspace")
        return null
      }
      apps.push({
        name: app.name,
        command: app.command.slice(),
        "class": app.winClass,
        workspace: ws
      })
    }
    return {
      icon: "󰕰",
      notify: true,
      launchGraceSeconds: 20,
      apps: apps
    }
  }

  function resetWizardSaveState() {
    root.wizardSavePayload = ""
    root.wizardSaveStdout = ""
    root.wizardSaveStderr = ""
    root.wizardSaveExit = -1
    root.wizardSaveStdoutDone = false
    root.wizardSaveStderrDone = false
    root.wizardSaveStarted = false
  }

  function startWizardSave() {
    if (root.wizardSaving) return
    var config = root.wizardBuildConfig()
    if (!config) return
    var payload = JSON.stringify(config, null, 2) + "\n"
    if (payload.length > 1048576) {
      root.wizardError = strings.t("wizard.errorSave")
      return
    }
    if (wizardSaveProcess.running) return
    root.wizardSaving = true
    root.wizardError = ""
    root.resetWizardSaveState()
    root.wizardSavePayload = payload
    wizardSaveProcess.stdinEnabled = true
    wizardSaveProcess.command = [root.generatorScript, "--init", root.configPath, "--from-json", "--force"]
    wizardSaveProcess.running = true
  }

  function finishWizardSave() {
    if (root.wizardSaveExit === -1 || !root.wizardSaveStdoutDone || !root.wizardSaveStderrDone) return
    var code = root.wizardSaveExit
    var stderr = root.wizardSaveStderr
    root.resetWizardSaveState()
    root.wizardSaving = false
    if (code !== 0) {
      var detail = String(stderr || "").replace(/\s+/g, " ").trim().slice(0, 240)
      root.wizardError = strings.t("wizard.errorSave") + (detail !== "" ? ": " + detail : "")
      return
    }
    root.wizardOpen = false
    root.wizardStage = "select"
    root.wizardError = ""
    root.wizardQuery = ""
    if (typeof wizardSearchField !== "undefined" && wizardSearchField) wizardSearchField.text = ""
    configFile.reload()
    configReloadTimer.restart()
    statusRefreshTimer.restart()
    if (root.popupOpen) {
      root.wizardNotice = strings.t("wizard.saved")
      noticeTimer.restart()
    }
  }

  function refreshStatus() {
    if (root.svc && typeof root.svc.refresh === "function") {
      root.pushServiceConfig()
      if (!root.svc.refreshing) root.svc.refresh()
      return
    }
    if (!root.launcherScript) return
    if (statusProcess.running) {
      root.statusRefreshPending = true
      return
    }
    root.statusRefreshing = true
    var cmd = [root.launcherScript, "--status"]
    for (var k = 0; k < root.statusArgsList.length; k++) cmd.push(root.statusArgsList[k])
    statusProcess.command = cmd
    statusProcess.running = true
  }

  function refreshStatusIfStale(maxAgeMs) {
    if (root.svc && typeof root.svc.refreshIfStale === "function") {
      root.pushServiceConfig()
      root.svc.refreshIfStale(maxAgeMs)
      return
    }
    root.refreshStatus()
  }

  function applyStatus(raw) {
    var map = {}
    var warnings = {}
    var icons = {}
    var batteryBlocked = false
    var text = String(raw || "[]")
    if (text.length > 262144) {
      root.appStatuses = map
      root.appWarnings = warnings
      root.localStatusLoaded = false
      root.statusError = "invalid_status"
      root.localBatteryBlocked = false
      return
    }
    var parsed
    try {
      parsed = JSON.parse(text)
    } catch (e) {
      root.appStatuses = map
      root.appWarnings = warnings
      root.localStatusLoaded = false
      root.statusError = "invalid_status"
      root.localBatteryBlocked = false
      return
    }
    if (parsed && typeof parsed === "object" && !Array.isArray(parsed) && typeof parsed.error === "string") {
      root.appStatuses = map
      root.appWarnings = warnings
      root.localStatusLoaded = false
      root.statusError = parsed.error.slice(0, 200)
      root.localBatteryBlocked = false
      return
    }
    var list = null
    if (Array.isArray(parsed)) list = parsed
    else if (parsed && typeof parsed === "object" && Array.isArray(parsed.apps)) list = parsed.apps
    if (!Array.isArray(list)) {
      root.appStatuses = map
      root.appWarnings = warnings
      root.localStatusLoaded = false
      root.statusError = "invalid_status"
      root.localBatteryBlocked = false
      return
    }
    var allowed = ["open", "launching", "missing", "unknown", "closed"]
    batteryBlocked = list.length > 0 && list[0].batteryBlocked === true
    for (var i = 0; i < list.length && i < 64; i++) {
      var item = list[i]
      if (!item || typeof item !== "object" || Array.isArray(item)) continue
      var name = typeof item.name === "string" ? item.name : ""
      var status = typeof item.status === "string" ? item.status : ""
      if (!name || allowed.indexOf(status) === -1) continue
      map[name] = status
      if (typeof item.icon === "string" && item.icon !== "") icons[name] = item.icon
      var w = []
      if (Array.isArray(item.warnings)) {
        for (var j = 0; j < item.warnings.length; j++) {
          if (item.warnings[j] === "missing_executable" || item.warnings[j] === "unknown_class") {
            if (w.indexOf(item.warnings[j]) === -1) w.push(item.warnings[j])
          }
        }
      }
      if (w.length > 0) warnings[name] = w
    }
    root.appStatuses = map
    root.appWarnings = warnings
    root.appIcons = icons
    root.localBatteryBlocked = batteryBlocked
    root.localStatusLoaded = true
    root.statusError = ""
    rulesFile.reload()
  }

  function statusFor(name) {
    var key = String(name || "")
    var map = root.svc ? root.svc.statuses : root.appStatuses
    if (map && map[key] !== undefined) {
      return String(map[key])
    }
    return ""
  }

  function statusLabel(status) {
    if (status === "open") return strings.t("popup.status.open")
    if (status === "launching") return strings.t("popup.status.launching")
    if (status === "missing") return strings.t("popup.status.missing")
    if (status === "unknown") return strings.t("popup.status.unknown")
    if (status === "closed") return strings.t("popup.status.closed")
    return ""
  }

  function statusColor(status) {
    if (status === "open") return "#4ADE80"
    if (status === "launching") return "#FBBF24"
    if (status === "missing" || status === "unknown") return "#F87171"
    return Commons.Color.popups.text
  }

  function close() {
    root.popupOpen = false
    root.popupPeeking = false
    root.cancelPopupDrag()
  }

  onPopupOpenChanged: {
    if (root.popupOpen) {
      root.popupQuery = ""
      root.popupSelectedIndex = root.parsedApps.length > 0 ? 0 : -1
      root.refreshStatusIfStale(2000)
      Qt.callLater(function() {
        if (!root.popupOpen) return
        if (!root.wizardOpen) root.focusPopupSearch()
        else if (popupKeys) popupKeys.forceActiveFocus()
      })
    } else {
      statusRefreshTimer.stop()
      root.statusRefreshing = false
      root.wizardOpen = false
      root.wizardStage = "select"
      root.wizardError = ""
      root.wizardNotice = ""
      root.popupQuery = ""
      root.popupSelectedIndex = 0
      root.popupPeeking = false
      root.cancelPopupDrag()
      root.closeEditApp()
      root.cancelRemoveApp()
    }
  }

  implicitWidth: root.vertical ? root.barSize
    : (root.badgeCountText !== ""
      ? badgeCountButton.x + badgeCountButton.width
      : (root.badgeProgressVisible
        ? badgeProgressButton.x + badgeProgressButton.width
        : Math.max(button.implicitWidth, Style.space(26))))
  implicitHeight: root.vertical ? Math.max(button.implicitHeight, Style.space(26)) : root.barSize

  TextMetrics {
    id: badgeCountMetrics
    font.family: root.bar ? root.bar.fontFamily : Style.font.family
    font.pixelSize: Style.bar.iconFont
    text: root.badgeCountText
  }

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
    onLoadFailed: root.clearConfig()
  }

  FileView {
    id: activeProfileFile
    path: root.activeProfilePath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      var value = String(text() || "").trim().slice(0, root.maxProfileNameLength + 1)
      root.profileStateName = value
    }
    onLoadFailed: root.profileStateName = ""
    onFileChanged: reload()
  }

  FileView {
    id: rulesFile
    path: root.rulesPath
    watchChanges: true
    printErrors: false
    onLoaded: root.localRulesPresent = true
    onLoadFailed: root.localRulesPresent = false
    onFileChanged: reload()
  }

  Process {
    id: statusProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyStatus(text)
    }
    onExited: function(code) {
      root.statusRefreshing = false
      if (root.statusRefreshPending) {
        root.statusRefreshPending = false
        root.refreshStatus()
      }
    }
  }

  Process {
    id: wizardDiscoverProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.wizardDiscoverStdout = text
        root.wizardDiscoverStdoutDone = true
        root.finishWizardDiscovery()
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.wizardDiscoverStderr = text
        root.wizardDiscoverStderrDone = true
        root.finishWizardDiscovery()
      }
    }
    onStarted: {
      root.wizardDiscoverStarted = true
    }
    onExited: function(code) {
      root.wizardDiscoverExit = code
      root.finishWizardDiscovery()
    }
    onRunningChanged: {
      if (!running && !root.wizardDiscoverStarted && root.wizardDiscovering && root.wizardDiscoverExit === -1) {
        root.wizardDiscoverExit = 1
        root.wizardDiscoverStdout = ""
        root.wizardDiscoverStderr = ""
        root.wizardDiscoverStdoutDone = true
        root.wizardDiscoverStderrDone = true
        root.finishWizardDiscovery()
      }
    }
  }

  Process {
    id: wizardSaveProcess
    stdinEnabled: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.wizardSaveStdout = text
        root.wizardSaveStdoutDone = true
        root.finishWizardSave()
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.wizardSaveStderr = text
        root.wizardSaveStderrDone = true
        root.finishWizardSave()
      }
    }
    onStarted: {
      root.wizardSaveStarted = true
      var payload = root.wizardSavePayload
      root.wizardSavePayload = ""
      write(payload)
      stdinEnabled = false
    }
    onExited: function(code) {
      root.wizardSaveExit = code
      root.finishWizardSave()
    }
    onRunningChanged: {
      if (!running && !root.wizardSaveStarted && root.wizardSaving && root.wizardSaveExit === -1) {
        stdinEnabled = false
        root.wizardSaveExit = 1
        root.wizardSaveStdout = ""
        root.wizardSaveStderr = ""
        root.wizardSaveStdoutDone = true
        root.wizardSaveStderrDone = true
        root.finishWizardSave()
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
      if (payload !== "") {
        write(payload)
      }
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

  Process {
    id: mkdirProcess
    onExited: function(code) {
      if (root.pendingProfileWrite !== "") {
        activeProfileFile.setText(root.pendingProfileWrite + "\n")
        root.pendingProfileWrite = ""
      }
    }
  }

  Timer {
    id: noticeTimer
    interval: 5000
    repeat: false
    onTriggered: root.wizardNotice = ""
  }

  Timer {
    id: statusRefreshTimer
    interval: 500
    repeat: false
    onTriggered: root.refreshStatus()
  }

  Timer {
    id: serviceResolveTimer
    interval: 250
    repeat: true
    running: root.svc === null && root.serviceResolveTries < 20
    onTriggered: {
      root.resolveService()
      if (!root.svc) root.serviceResolveTries += 1
    }
  }

  Timer {
    id: configReloadTimer
    interval: 250
    repeat: false
    onTriggered: configFile.reload()
  }

  BarIconButton {
    id: button
    bar: root.bar
    foreground: root.barForeground
    fontSize: Style.font.body
    slotSize: Style.bar.iconSlot
    text: root.iconGlyph
    active: root.popupOpen || root.alertActive || root.badgeHighlightActive || root.badgeProgressActive
    activeColor: (root.alertActive || root.popupOpen) ? root.urgentColor : Commons.Color.accent
    tooltipText: root.computedTooltip
    Accessible.role: Accessible.Button
    Accessible.name: strings.t("popup.title")
    Accessible.description: root.computedTooltip

    x: 0
    y: root.vertical
      ? (root.fixedEdge === "start" ? 0
        : (root.fixedEdge === "end" ? root.height - height : (root.height - height) / 2))
      : 0
    width: root.vertical ? root.barSize : implicitWidth
    height: root.vertical ? implicitHeight : root.barSize

    onPressed: function(mouseButton) {
      root.handleBarPress(mouseButton)
    }
    onWheelMoved: function(delta) {
      root.queueBarWheel(delta)
    }
  }

  WidgetButton {
    id: badgeCountButton
    x: Style.bar.iconCanvas + root.badgeGap
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    visible: root.badgeCountText !== ""
    bar: root.bar
    text: root.badgeCountText
    fontSize: Style.bar.iconFont
    foreground: root.barForeground
    fixedWidth: badgeCountMetrics.advanceWidth + root.badgeIconPad * 2
    active: root.badgeIncomplete || root.alertActive
    activeColor: root.alertActive ? root.urgentColor : Commons.Color.accent
    tooltipText: root.computedTooltip
    Accessible.role: Accessible.Button
    Accessible.name: strings.t("tooltip.pendingCount").arg(Commons.I18n.formatNumber(root.badgeMissingCount))
    Accessible.description: root.computedTooltip
    onPressed: function(mouseButton) {
      root.handleBarPress(mouseButton)
    }
    onWheelMoved: function(delta) {
      root.queueBarWheel(delta)
    }
  }

  Item {
    id: badgeProgressButton
    x: Style.bar.iconCanvas + root.badgeGap
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    visible: root.badgeProgressVisible
    width: Style.space(16) + root.badgeIconPad * 2
    Accessible.role: Accessible.Button
    Accessible.name: root.badgeProgressLabel
    Accessible.description: root.computedTooltip

    Rectangle {
      id: badgeProgressTrack
      anchors.centerIn: parent
      width: Style.space(16)
      height: Math.max(Style.space(3), 3)
      radius: height / 2
      color: Commons.Util.alpha(root.alertActive ? root.urgentColor : Commons.Color.accent, 0.28)

      Rectangle {
        id: badgeProgressFill
        visible: width > 0
        width: root.badgeOpenRatio > 0
          ? Math.max(badgeProgressTrack.height, badgeProgressTrack.width * root.badgeOpenRatio)
          : 0
        height: parent.height
        radius: height / 2
        color: root.alertActive ? root.urgentColor : Commons.Color.accent
        Behavior on width {
          NumberAnimation {
            duration: Style.duration(220)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: if (root.bar) root.bar.showTooltip(badgeProgressButton, root.computedTooltip)
      onExited: if (root.bar) root.bar.hideTooltip(badgeProgressButton)
      onClicked: function(mouse) {
        root.handleBarPress(mouse.button)
      }
      onWheel: function(wheel) {
        if (wheel.angleDelta.y === 0) return
        root.queueBarWheel(wheel.angleDelta.y)
        wheel.accepted = true
      }
    }
  }

  Rectangle {
    id: liveDot
    visible: root.badgeDotVisible
    anchors.right: button.right
    anchors.rightMargin: Style.space(3)
    anchors.top: button.top
    anchors.topMargin: Style.space(5)
    width: Style.space(6)
    height: width
    radius: width / 2
    color: root.alertActive ? root.urgentColor : Commons.Color.accent
  }

  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: function(event) {
      if (event.angleDelta.y === 0) return
      root.lastWheelHandlerAt = Date.now()
      wheelFallbackTimer.stop()
      root.pendingWheelDelta = 0
      root.handleBarWheel(event.angleDelta.y, event.modifiers)
      event.accepted = true
    }
  }

  Timer {
    id: wheelFallbackTimer
    interval: 0
    repeat: false
    onTriggered: {
      if (root.pendingWheelDelta !== 0) {
        var delta = root.pendingWheelDelta
        root.pendingWheelDelta = 0
        root.handleBarWheel(delta, 0)
      }
    }
  }

  Edge {
    id: edgeDetector
    readonly property var barWindow: button.QsWindow.window
    statusText: root.badgeTotal === 0
      ? ""
      : (root.badgeMissingCount > 0
        ? Commons.I18n.formatNumber(root.badgeMissingCount)
        : (root.badgeLaunching > 0 ? "…" : "󰄬"))
    statusColor: (root.badgeIncomplete || root.badgeLaunching > 0) ? Commons.Color.accent : "#4ADE80"
    screen: barWindow ? barWindow.screen : null
    visible: root.edgeGestureEnabled && barWindow !== null && root.bar !== null && root.bar.position !== "right"
    onReached: if (!root.popupOpen && root.edgeGestureEnabled) {
      root.popupPeeking = true
      root.popupOpen = true
    }
  }

  Timer {
    id: edgeLeaveTimer
    interval: 350
    running: root.popupPeeking && root.popupOpen && !edgeDetector.hovered && !popupHover.hovered
    onTriggered: root.close()
  }

  KeyboardPanel {
    id: popup
    objectName: "workspaceLauncherPopup"
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    focusTarget: (root.wizardOpen || root.editingAppIndex > 0 || root.removeConfirmIndex > 0
      || root.mutationSaving || !popupSearchField.visible) ? popupKeys : popupSearchField
    contentWidth: popup.fittedContentWidth(root.wizardOpen ? Style.space(340) : Style.space(440))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Item {
      id: popupKeys
      objectName: "workspaceLauncherPopupContent"
      anchors.fill: parent
      focus: true
      Keys.priority: Keys.BeforeItem
      HoverHandler { id: popupHover }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape && root.popupDraggingIndex > 0) {
          root.cancelPopupDrag()
          event.accepted = true
          return
        }
        if (event.key === Qt.Key_Escape) {
          if (root.wizardOpen) root.closeWizard()
          else if (root.editingAppIndex > 0 && !root.mutationSaving) root.closeEditApp()
          else if (root.removeConfirmIndex > 0 && !root.mutationSaving) root.cancelRemoveApp()
          else root.close()
          event.accepted = true
          return
        }
        if (root.wizardOpen || root.editingAppIndex > 0 || root.removeConfirmIndex > 0 || root.mutationSaving) return
        var searchFocused = popupSearchField && popupSearchField.activeFocus
        var keysFocused = popupKeys.activeFocus
        if (!searchFocused && !keysFocused) return
        if (event.key === Qt.Key_Down) {
          root.movePopupSelection(1)
          event.accepted = true
          return
        }
        if (event.key === Qt.Key_Up) {
          root.movePopupSelection(-1)
          event.accepted = true
          return
        }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.launchSelectedPopupApp()
          event.accepted = true
          return
        }
        if (event.text && /^[1-9]$/.test(event.text)
            && !(event.modifiers & Qt.ControlModifier)
            && !(event.modifiers & Qt.AltModifier)
            && !(event.modifiers & Qt.MetaModifier)) {
          root.launchPopupShortcut(parseInt(event.text, 10))
          event.accepted = true
          return
        }
        if (event.text === "/" && !(popupSearchField && popupSearchField.activeFocus)) {
          root.focusPopupSearch()
          event.accepted = true
          return
        }
      }

      Column {
        id: column
        width: parent.width
        spacing: Style.space(8)

      Row {
        width: parent.width
        spacing: Style.space(6)

        Text {
          width: Math.max(0, parent.width - refreshHeaderButton.width - settingsHeaderButton.width - parent.spacing * 2)
          textFormat: Text.PlainText
          text: strings.t("popup.title")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.heading
          font.bold: true
          anchors.verticalCenter: parent.verticalCenter
          Accessible.name: strings.t("popup.title")
        }

        PanelActionButton {
          id: refreshHeaderButton
          iconText: "󰑐"
          size: Style.space(24)
          focusable: true
          activeFocusOnTab: true
          enabled: !root.statusBusy
          foreground: Commons.Color.popups.text
          hoverColor: Commons.Color.accent
          tooltipText: strings.t("popup.refresh")
          Accessible.role: Accessible.Button
          Accessible.name: strings.t("popup.refresh")
          Accessible.description: strings.t("popup.refresh")
          onClicked: root.refreshStatusManual()
        }

        PanelActionButton {
          id: settingsHeaderButton
          iconText: "󰒓"
          size: Style.space(24)
          focusable: true
          activeFocusOnTab: true
          foreground: Commons.Color.popups.text
          hoverColor: Commons.Color.accent
          tooltipText: strings.t("popup.settings")
          Accessible.role: Accessible.Button
          Accessible.name: strings.t("popup.settings")
          Accessible.description: strings.t("popup.settings")
          onClicked: root.openSettingsPanel()
        }
      }

      Rectangle {
        visible: root.wizardNotice !== ""
        width: parent.width
        height: noticeText.implicitHeight + Style.space(10)
        radius: Style.space(5)
        color: Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent)

        Text {
          id: noticeText
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.space(8)
          anchors.rightMargin: Style.space(8)
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: root.wizardNotice
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
      }

      Column {
        id: normalContent
        visible: !root.wizardOpen
        width: parent.width
        spacing: Style.space(8)

        Flow {
          visible: root.profiles.length >= 2
          width: parent.width
          spacing: Style.space(4)

          Repeater {
            model: root.profiles

            Rectangle {
              id: profileChip
              required property var modelData
              readonly property bool isActive: profileChip.modelData.name === root.activeProfileName
              activeFocusOnTab: true
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("popup.profileTooltip").arg(profileChip.modelData.name)
              Accessible.description: strings.t("popup.profileTooltip").arg(profileChip.modelData.name)
              border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
              border.color: Commons.Color.accent
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  root.selectProfile(profileChip.modelData.name)
                  event.accepted = true
                }
              }
              width: profileChipText.implicitWidth + Style.space(14)
              height: Style.space(24)
              radius: Style.space(5)
              color: profileChip.isActive
                ? Commons.Color.accent
                : (profileChipArea.containsMouse
                  ? Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
                  : "transparent")

              Behavior on color {
                ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
              }

              Text {
                id: profileChipText
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: profileChip.modelData.name
                color: profileChip.isActive ? Commons.Color.background : Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: profileChip.isActive
              }

              MouseArea {
                id: profileChipArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: profileChip.forceActiveFocus()
                onClicked: root.selectProfile(profileChip.modelData.name)
              }

              PanelToolTip {
                visible: profileChipArea.containsMouse
                text: strings.t("popup.profileTooltip").arg(profileChip.modelData.name)
              }
            }
          }
        }

        Text {
          visible: root.scenes.length > 0
          width: parent.width
          textFormat: Text.PlainText
          text: strings.t("popup.scenes")
          color: Commons.Color.popups.text
          opacity: 0.65
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Flow {
          visible: root.scenes.length > 0
          width: parent.width
          spacing: Style.space(4)

          Repeater {
            model: root.scenes

            Rectangle {
              id: sceneChip
              required property var modelData
              readonly property string label: (sceneChip.modelData.icon !== ""
                ? sceneChip.modelData.icon + " " : "") + sceneChip.modelData.name
              activeFocusOnTab: true
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("popup.sceneTooltip").arg(sceneChip.modelData.name)
              Accessible.description: strings.t("popup.sceneTooltip").arg(sceneChip.modelData.name)
              border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
              border.color: Commons.Color.accent
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  root.launchScene(sceneChip.modelData.name)
                  event.accepted = true
                }
              }
              width: sceneChipText.implicitWidth + Style.space(14)
              height: Style.space(24)
              radius: Style.space(5)
              color: sceneChipArea.containsMouse
                ? Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
                : "transparent"

              Text {
                id: sceneChipText
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: sceneChip.label
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              MouseArea {
                id: sceneChipArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: sceneChip.forceActiveFocus()
                onClicked: root.launchScene(sceneChip.modelData.name)
              }

              PanelToolTip {
                visible: sceneChipArea.containsMouse
                text: strings.t("popup.sceneTooltip").arg(sceneChip.modelData.name)
              }
            }
          }
        }

        TextField {
          id: popupSearchField
          visible: root.parsedApps.length > 0 && root.editingAppIndex === 0 && root.removeConfirmIndex === 0
          width: parent.width
          enabled: !root.mutationSaving && !root.wizardOpen
          Accessible.name: strings.t("popup.searchPlaceholder")
          placeholderText: strings.t("popup.searchPlaceholder")
          text: root.popupQuery
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          verticalPadding: Style.space(4)
          onTextChanged: {
            if (text !== root.popupQuery) root.popupQuery = text
          }
        }

        Text {
          visible: root.parsedApps.length > 0 && root.popupFilteredApps.length > 0
          width: parent.width
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: strings.t("popup.keyboardHint")
          color: Commons.Color.popups.text
          opacity: 0.55
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          visible: root.batteryBlocked && root.parsedApps.length > 0
          width: parent.width
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: strings.t("popup.batteryBlocked")
          color: "#FBBF24"
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          width: parent.width
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          visible: root.parsedApps.length === 0
          text: strings.t("popup.emptyTitle")
          color: Commons.Color.popups.text
          opacity: 0.8
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        Text {
          visible: root.parsedApps.length > 0 && root.popupFilteredApps.length === 0
          width: parent.width
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: strings.t("popup.noMatches")
          color: Commons.Color.popups.text
          opacity: 0.7
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Column {
          visible: root.popupDraggingIndex > 0
          width: parent.width
          spacing: Style.space(4)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("popup.moveToWorkspace")
            color: Commons.Color.popups.text
            opacity: 0.75
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
          }

          Row {
            id: workspaceDropRow
            width: parent.width
            spacing: Style.space(2)

            Repeater {
              model: 10

              Rectangle {
                id: workspaceDropChip
                required property int index
                readonly property int ws: workspaceDropChip.index + 1
                readonly property bool targeted: root.popupDragTarget === ws
                width: (workspaceDropRow.width - workspaceDropRow.spacing * 9) / 10
                height: Style.space(24)
                radius: Style.space(4)
                color: workspaceDropChip.targeted
                  ? Commons.Color.accent
                  : Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
                border.width: workspaceDropChip.targeted ? Math.max(1, Style.space(1)) : 0
                border.color: Commons.Color.background

                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: Commons.I18n.formatNumber(workspaceDropChip.ws)
                  color: workspaceDropChip.targeted ? Commons.Color.background : Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
              }
            }
          }
        }

        Text {
          visible: root.parsedApps.length === 0
          width: parent.width
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: strings.t("popup.emptyBody").arg(root.configPath)
          color: Commons.Color.popups.text
          opacity: 0.7
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Column {
          visible: root.editingAppIndex > 0 && !root.mutationSaving
          width: parent.width
          spacing: Style.space(6)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("popup.editTitle")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
          }

          TextField {
            id: editNameField
            width: parent.width
            enabled: !root.mutationSaving
            Accessible.name: strings.t("popup.editName")
            placeholderText: strings.t("popup.editName")
            text: root.editAppName
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            verticalPadding: Style.space(4)
            onTextChanged: {
              if (text !== root.editAppName) root.editAppName = text
            }
          }

          TextField {
            id: editWorkspaceField
            width: parent.width
            enabled: !root.mutationSaving
            Accessible.name: strings.t("popup.editWorkspace")
            placeholderText: strings.t("popup.editWorkspace")
            text: root.editAppWorkspace
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            verticalPadding: Style.space(4)
            onTextChanged: {
              if (text !== root.editAppWorkspace) root.editAppWorkspace = text
            }
          }

          TextField {
            id: editClassField
            width: parent.width
            enabled: !root.mutationSaving
            Accessible.name: strings.t("popup.editClass")
            placeholderText: strings.t("popup.editClass")
            text: root.editAppClass
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            verticalPadding: Style.space(4)
            onTextChanged: {
              if (text !== root.editAppClass) root.editAppClass = text
            }
          }

          Text {
            visible: root.actionError !== ""
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: root.actionError
            color: Commons.Color.urgent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          Row {
            width: parent.width
            spacing: Style.space(6)

            Rectangle {
              activeFocusOnTab: true
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("popup.cancel")
              Accessible.description: strings.t("popup.cancel")
              border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
              border.color: Commons.Color.accent
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  root.closeEditApp()
                  event.accepted = true
                }
              }
              width: (parent.width - parent.spacing) / 2
              height: Style.space(28)
              radius: Style.space(5)
              color: editCancelArea.containsMouse ? Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent) : "transparent"

              Behavior on color {
                ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
              }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: strings.t("popup.cancel")
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: editCancelArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeEditApp()
              }
            }

            Rectangle {
              activeFocusOnTab: true
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("popup.save")
              Accessible.description: strings.t("popup.save")
              border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
              border.color: Commons.Color.accent
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  root.startUpdateApp()
                  event.accepted = true
                }
              }
              width: (parent.width - parent.spacing) / 2
              height: Style.space(28)
              radius: Style.space(5)
              color: editSaveArea.containsMouse ? Commons.Color.accent : Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)

              Behavior on color {
                ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
              }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: strings.t("popup.save")
                color: editSaveArea.containsMouse ? Commons.Color.background : Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              MouseArea {
                id: editSaveArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.startUpdateApp()
              }
            }
          }
        }

        Column {
          visible: root.removeConfirmIndex > 0 && !root.mutationSaving
          width: parent.width
          spacing: Style.space(6)

          Text {
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: strings.t("popup.removeConfirm").arg(root.appByConfigIndex(root.removeConfirmIndex) ? root.appByConfigIndex(root.removeConfirmIndex).name : "")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          Text {
            visible: root.actionError !== ""
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: root.actionError
            color: Commons.Color.urgent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          Row {
            width: parent.width
            spacing: Style.space(6)

            Rectangle {
              activeFocusOnTab: true
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("popup.cancel")
              Accessible.description: strings.t("popup.cancel")
              border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
              border.color: Commons.Color.accent
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  root.cancelRemoveApp()
                  event.accepted = true
                }
              }
              width: (parent.width - parent.spacing) / 2
              height: Style.space(28)
              radius: Style.space(5)
              color: removeCancelArea.containsMouse ? Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent) : "transparent"

              Behavior on color {
                ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
              }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: strings.t("popup.cancel")
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: removeCancelArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.cancelRemoveApp()
              }
            }

            Rectangle {
              activeFocusOnTab: true
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("popup.removeConfirmAction")
              Accessible.description: strings.t("popup.removeConfirmAction")
              border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
              border.color: Commons.Color.accent
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  root.confirmRemoveApp()
                  event.accepted = true
                }
              }
              width: (parent.width - parent.spacing) / 2
              height: Style.space(28)
              radius: Style.space(5)
              color: removeConfirmArea.containsMouse ? Commons.Color.urgent : Style.normalFillFor(Commons.Color.popups.text, Commons.Color.urgent)

              Behavior on color {
                ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
              }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: strings.t("popup.removeConfirmAction")
                color: removeConfirmArea.containsMouse ? Commons.Color.background : Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              MouseArea {
                id: removeConfirmArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.confirmRemoveApp()
              }
            }
          }
        }

        Text {
          visible: root.mutationSaving
          width: parent.width
          textFormat: Text.PlainText
          text: strings.t("popup.saving")
          color: Commons.Color.popups.text
          opacity: 0.7
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Repeater {
          model: root.popupFilteredApps

          Rectangle {
            id: appRow
            required property var modelData
            required property int index
            readonly property bool selected: appRow.index === root.popupSelectedIndex
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: appRow.modelData.name
            Accessible.description: root.statusLabel(root.statusFor(appRow.modelData.name))
            border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
            border.color: Commons.Color.accent
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                root.popupSelectedIndex = appRow.index
                root.activatePopupApp(appRow.modelData)
                event.accepted = true
              }
            }
            width: normalContent.width
            height: appRowColumn.implicitHeight + Style.space(8)
            radius: Style.space(5)
            color: appRow.selected
              ? Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent)
              : (appRowArea.containsMouse ? Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent) : "transparent")

            Behavior on color {
              ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
            }

            MouseArea {
              id: appRowArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: root.popupDraggingIndex === appRow.index ? Qt.ClosedHandCursor : Qt.PointingHandCursor
              onPressed: function(mouse) {
                root.cancelPopupDrag()
                root.popupSelectedIndex = appRow.index
                root.popupPressedIndex = appRow.index
                root.popupDragStart = Qt.point(mouse.x, mouse.y)
              }
              onPositionChanged: function(mouse) {
                if (!pressed || root.appsOverrideActive || root.mutationSaving) return
                if (root.popupDraggingIndex === 0) {
                  if (root.popupPressedIndex !== appRow.index) return
                  var dx = mouse.x - root.popupDragStart.x
                  var dy = mouse.y - root.popupDragStart.y
                  if (Math.sqrt(dx * dx + dy * dy) < Style.space(8)) return
                  root.popupDraggingIndex = appRow.index
                  root.popupDragLabel = appRow.modelData.name
                  root.popupDragTarget = 0
                }
                if (root.popupDraggingIndex === appRow.index) {
                  var point = popupKeys.mapFromItem(appRowArea, mouse.x, mouse.y)
                  root.popupDragPoint = Qt.point(point.x, point.y)
                  root.updatePopupDragTarget(point.x, point.y)
                }
              }
              onReleased: function(mouse) {
                var wasDragging = root.popupDraggingIndex === appRow.index
                var wasPressed = root.popupPressedIndex === appRow.index
                var target = root.popupDragTarget
                root.cancelPopupDrag()
                if (wasDragging) {
                  if (target > 0) root.moveAppToWorkspace(appRow.index, target)
                } else if (wasPressed) {
                  root.activatePopupApp(appRow.modelData)
                }
              }
              onCanceled: root.cancelPopupDrag()
            }

            Column {
              id: appRowColumn
              z: 1
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(4)
              anchors.rightMargin: Style.space(4)
              spacing: Style.space(2)

              Row {
                id: rowContent
                width: parent.width
                spacing: Style.space(6)

                Text {
                  width: Style.space(18)
                  textFormat: Text.PlainText
                  text: appRow.index < 9 ? Commons.I18n.formatNumber(appRow.index + 1) : ""
                  color: Commons.Color.popups.text
                  opacity: 0.45
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignHCenter
                }

                Image {
                  id: appRowIcon
                  source: root.appIconSource(appRow.modelData.icon || root.appIconFor(appRow.modelData.name))
                  sourceSize.width: Style.space(18)
                  sourceSize.height: Style.space(18)
                  width: Style.space(18)
                  height: Style.space(18)
                  fillMode: Image.PreserveAspectFit
                  asynchronous: true
                  visible: status === Image.Ready
                }

                Text {
                  visible: appRowIcon.status !== Image.Ready
                  width: Style.space(18)
                  textFormat: Text.PlainText
                  text: "󰀻"
                  color: Commons.Color.popups.text
                  opacity: 0.6
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  horizontalAlignment: Text.AlignHCenter
                }

                Text {
                  width: Math.max(0, parent.width - Style.space(36) - Style.space(46) - Style.space(76) - appActions.width - parent.spacing * 5)
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: appRow.modelData.name
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Text {
                  id: wsBadge
                  width: Style.space(46)
                  textFormat: Text.PlainText
                  text: appRow.modelData.workspace !== "" ? strings.t("popup.workspace").arg(root.workspaceLabel(appRow.modelData.workspace)) : ""
                  color: Commons.Color.accent
                  font.family: Style.font.family
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                  horizontalAlignment: Text.AlignRight
                }

                Row {
                  id: statusItem
                  width: Style.space(76)
                  spacing: Style.space(3)
                  Text {
                    width: Style.space(8)
                    textFormat: Text.PlainText
                    text: "●"
                    color: root.statusColor(root.statusFor(appRow.modelData.name))
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                  }
                  Text {
                    width: Style.space(65)
                    textFormat: Text.PlainText
                    text: root.statusLabel(root.statusFor(appRow.modelData.name))
                    color: Commons.Color.popups.text
                    opacity: root.statusFor(appRow.modelData.name) === "closed" ? 0.45 : 0.85
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    elide: Text.ElideRight
                  }
                }

                Row {
                  id: appActions
                  readonly property bool revealed: appRowArea.containsMouse || appRow.selected
                  width: Style.space(68)
                  spacing: Style.space(1)
                  opacity: revealed ? 1 : 0
                  Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }
                  PanelActionButton {
                    iconText: "󰏫"
                    size: Style.space(22)
                    enabled: !root.appsOverrideActive && appActions.revealed
                    focusable: true
                    activeFocusOnTab: enabled
                    foreground: Commons.Color.popups.text
                    hoverColor: Commons.Color.accent
                    tooltipText: strings.t("popup.action.edit")
                    Accessible.role: Accessible.Button
                    Accessible.name: strings.t("popup.action.edit")
                    Accessible.description: strings.t("popup.action.edit")
                    onClicked: root.openEditApp(appRow.modelData.index)
                  }
                  PanelActionButton {
                    iconText: "󰑓"
                    size: Style.space(22)
                    enabled: appActions.revealed
                    focusable: true
                    activeFocusOnTab: enabled
                    foreground: Commons.Color.popups.text
                    hoverColor: Commons.Color.accent
                    tooltipText: strings.t("popup.action.relaunch")
                    Accessible.role: Accessible.Button
                    Accessible.name: strings.t("popup.action.relaunch")
                    Accessible.description: strings.t("popup.action.relaunch")
                    onClicked: root.relaunchApp(appRow.modelData.name)
                  }
                  PanelActionButton {
                    iconText: "󰆴"
                    size: Style.space(22)
                    enabled: !root.appsOverrideActive && appActions.revealed
                    focusable: true
                    activeFocusOnTab: enabled
                    foreground: Commons.Color.urgent
                    hoverColor: "#F87171"
                    tooltipText: strings.t("popup.action.remove")
                    Accessible.role: Accessible.Button
                    Accessible.name: strings.t("popup.action.remove")
                    Accessible.description: strings.t("popup.action.remove")
                    onClicked: root.requestRemoveApp(appRow.modelData.index)
                  }
                }
              }

              Text {
                visible: root.warningLabelFor(appRow.modelData.name) !== ""
                width: parent.width
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: root.warningLabelFor(appRow.modelData.name)
                color: Commons.Color.urgent
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }
            }
          }
        }

        Rectangle {
          visible: root.parsedApps.length === 0
          activeFocusOnTab: visible
          Accessible.role: Accessible.Button
          Accessible.name: strings.t("popup.createConfig")
          Accessible.description: strings.t("popup.createConfig")
          border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
          border.color: Commons.Color.accent
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
              root.createDefaultConfig()
              event.accepted = true
            }
          }
          width: parent.width
          height: Style.space(30)
          radius: Style.space(6)
          color: setupArea.containsMouse ? Commons.Color.accent : Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)

          Behavior on color {
            ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
          }

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("popup.createConfig")
            color: setupArea.containsMouse ? Commons.Color.background : Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
          }

          MouseArea {
            id: setupArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.createDefaultConfig()
          }
        }

        Rectangle {
          visible: root.parsedApps.length === 0
          activeFocusOnTab: visible
          Accessible.role: Accessible.Button
          Accessible.name: strings.t("popup.initConfig")
          Accessible.description: strings.t("popup.initConfig")
          border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
          border.color: Commons.Color.accent
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
              root.createDiscoveredConfig()
              event.accepted = true
            }
          }
          width: parent.width
          height: Style.space(30)
          radius: Style.space(6)
          color: initArea.containsMouse ? Commons.Color.accent : Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)

          Behavior on color {
            ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
          }

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("popup.initConfig")
            color: initArea.containsMouse ? Commons.Color.background : Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
          }

          MouseArea {
            id: initArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.createDiscoveredConfig()
          }
        }

        Rectangle {
          visible: root.parsedApps.length === 0
          activeFocusOnTab: visible
          Accessible.role: Accessible.Button
          Accessible.name: strings.t("popup.wizard")
          Accessible.description: strings.t("popup.wizard")
          border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
          border.color: Commons.Color.accent
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
              root.openWizard()
              event.accepted = true
            }
          }
          width: parent.width
          height: Style.space(30)
          radius: Style.space(6)
          color: wizardArea.containsMouse ? Commons.Color.accent : Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)

          Behavior on color {
            ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
          }

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("popup.wizard")
            color: wizardArea.containsMouse ? Commons.Color.background : Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
          }

          MouseArea {
            id: wizardArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openWizard()
          }
        }

        Rectangle {
          visible: root.parsedApps.length > 0 && root.badgeOpen > 0
          width: parent.width
          height: Style.space(28)
          radius: Style.space(5)
          color: teardownArea.containsMouse
            ? Style.hoverFillFor(Commons.Color.urgent, Commons.Color.urgent)
            : "transparent"
          Behavior on color { ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
          activeFocusOnTab: visible
          Accessible.role: Accessible.Button
          Accessible.name: strings.t("popup.teardown")
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
              root.teardownSetup()
              event.accepted = true
            }
          }
          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("popup.teardown")
            color: Commons.Color.urgent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }
          MouseArea {
            id: teardownArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.teardownSetup()
          }
        }

        Rectangle {
          visible: root.parsedApps.length > 0
          width: parent.width
          height: Style.space(32)
          radius: Style.space(6)
          activeFocusOnTab: true
          Accessible.role: Accessible.Button
          Accessible.name: root.setupMissingCount > 0
            ? (root.batteryBlocked ? strings.t("popup.launchOnBattery") : strings.t("popup.launchCount").arg(root.setupMissingCount))
            : (root.badgeLaunching > 0
              ? strings.t("popup.setupStarting").arg(root.badgeProgressCount).arg(root.setupTotalCount)
              : strings.t("popup.setupComplete"))
          Accessible.description: Accessible.name
          color: root.setupMissingCount > 0
            ? (launchArea.containsMouse ? Commons.Color.accent : Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent))
            : "transparent"
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
              root.launchFromPopup()
              event.accepted = true
            }
          }
          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.setupMissingCount > 0
              ? (root.batteryBlocked ? strings.t("popup.launchOnBattery") : strings.t("popup.launchCount").arg(root.setupMissingCount))
              : (root.badgeLaunching > 0
                ? strings.t("popup.setupStarting").arg(root.badgeProgressCount).arg(root.setupTotalCount)
                : "󰄬 " + strings.t("popup.setupComplete"))
            color: root.setupMissingCount > 0 ? Commons.Color.popups.text : Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
          }
          MouseArea {
            id: launchArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.setupMissingCount > 0 || root.batteryBlocked
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.launchFromPopup()
          }
        }
      }

      Column {
        id: wizardContent
        visible: root.wizardOpen
        width: parent.width
        spacing: Style.space(8)

        Text {
          width: parent.width
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: root.wizardStage === "select" ? strings.t("wizard.selectTitle") : strings.t("wizard.orderTitle")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.bold: true
        }

        Text {
          visible: root.wizardError !== ""
          width: parent.width
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: root.wizardError
          color: Commons.Color.urgent
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Column {
          visible: root.wizardStage === "select"
          width: parent.width
          spacing: Style.space(6)

          TextField {
            id: wizardSearchField
            visible: !root.wizardDiscovering && root.wizardCatalog.length > 0
            width: parent.width
            enabled: !root.wizardSaving
            Accessible.name: strings.t("wizard.searchPlaceholder")
            placeholderText: strings.t("wizard.searchPlaceholder")
            text: root.wizardQuery
            Keys.onEscapePressed: function(event) {
              root.closeWizard()
              event.accepted = true
            }
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            verticalPadding: Style.space(4)
            onTextChanged: {
              if (text !== root.wizardQuery) root.wizardQuery = text
            }
          }

          Text {
            visible: !root.wizardDiscovering && root.wizardCatalog.length > 0
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("wizard.selectedCount").arg(root.wizardSelection.length)
            color: Commons.Color.popups.text
            opacity: 0.7
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          Text {
            visible: root.wizardDiscovering
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("wizard.loading")
            color: Commons.Color.popups.text
            opacity: 0.8
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          Flickable {
            id: wizardAppList
            visible: !root.wizardDiscovering && root.wizardCatalog.length > 0
            width: parent.width
            height: Math.min(Style.space(240), Math.max(Style.space(52), wizardAppColumn.implicitHeight))
            clip: true
            contentWidth: width
            contentHeight: wizardAppColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            interactive: contentHeight > height

            QQC.ScrollBar.vertical: QQC.ScrollBar {
              policy: QQC.ScrollBar.AsNeeded
            }

            WheelScroll {
              flickable: wizardAppList
              stepHeight: Style.space(30)
            }

            Column {
              id: wizardAppColumn
              width: wizardAppList.width - Style.space(8)
              spacing: Style.space(2)

              Repeater {
                model: root.wizardFilteredApps

                Rectangle {
                  id: wizardAppRow
                  required property var modelData
                  readonly property bool selected: root.wizardSelectedEntry(wizardAppRow.modelData.desktopId) !== null
                  activeFocusOnTab: !root.wizardSaving
                  Accessible.role: Accessible.Button
                  Accessible.name: wizardAppRow.modelData.name
                  Accessible.description: wizardAppRow.selected ? "selected" : ""
                  border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
                  border.color: Commons.Color.accent
                  Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                      root.wizardToggleApp(wizardAppRow.modelData.desktopId)
                      event.accepted = true
                    }
                  }
                  width: wizardAppColumn.width
                  height: Style.space(30)
                  radius: Style.space(4)
                  color: wizardAppRow.selected
                    ? Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent)
                    : (wizardAppArea.containsMouse
                      ? Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
                      : "transparent")

                  Behavior on color {
                    ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
                  }

                  Row {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(4)
                    anchors.rightMargin: Style.space(4)
                    spacing: Style.space(6)

                    Text {
                      width: Style.space(14)
                      height: parent.height
                      verticalAlignment: Text.AlignVCenter
                      textFormat: Text.PlainText
                      text: wizardAppRow.selected ? "☑" : "☐"
                      color: wizardAppRow.selected ? Commons.Color.accent : Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    Text {
                      width: Math.max(0, parent.width - Style.space(14) - Style.space(6))
                      height: parent.height
                      verticalAlignment: Text.AlignVCenter
                      elide: Text.ElideRight
                      textFormat: Text.PlainText
                      text: wizardAppRow.modelData.name
                      color: Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                    }
                  }

                  MouseArea {
                    id: wizardAppArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.wizardToggleApp(wizardAppRow.modelData.desktopId)
                  }
                }
              }
            }
          }

          Text {
            visible: !root.wizardDiscovering && root.wizardCatalog.length === 0 && root.wizardError === ""
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: strings.t("wizard.noResults")
            color: Commons.Color.popups.text
            opacity: 0.7
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          Text {
            visible: !root.wizardDiscovering && root.wizardCatalog.length > 0 && root.wizardFilteredApps.length === 0
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: strings.t("wizard.noMatches")
            color: Commons.Color.popups.text
            opacity: 0.7
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          Item {
            width: parent.width
            height: Style.space(28)

            Rectangle {
              activeFocusOnTab: true
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("wizard.cancel")
              Accessible.description: strings.t("wizard.cancel")
              border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
              border.color: Commons.Color.accent
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  if (!enabled) return
                  root.closeWizard()
                  event.accepted = true
                }
              }
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: wizardCancelText.implicitWidth + Style.space(16)
              height: Style.space(26)
              radius: Style.space(5)
              color: wizardCancelArea.containsMouse
                ? Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
                : "transparent"

              Behavior on color {
                ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
              }

              Text {
                id: wizardCancelText
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: strings.t("wizard.cancel")
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: wizardCancelArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeWizard()
              }
            }

            Rectangle {
              activeFocusOnTab: true
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("wizard.retry")
              Accessible.description: strings.t("wizard.retry")
              border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
              border.color: Commons.Color.accent
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  if (!enabled) return
                  root.startWizardDiscovery()
                  event.accepted = true
                }
              }
              visible: root.wizardError !== "" && root.wizardCatalog.length === 0 && !root.wizardDiscovering
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              width: wizardRetryText.implicitWidth + Style.space(16)
              height: Style.space(26)
              radius: Style.space(5)
              color: wizardRetryArea.containsMouse
                ? Commons.Color.accent
                : Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)

              Behavior on color {
                ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
              }

              Text {
                id: wizardRetryText
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: strings.t("wizard.retry")
                color: wizardRetryArea.containsMouse ? Commons.Color.background : Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              MouseArea {
                id: wizardRetryArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.startWizardDiscovery()
              }
            }

            Rectangle {
              activeFocusOnTab: true
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("wizard.next")
              Accessible.description: strings.t("wizard.next")
              border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
              border.color: Commons.Color.accent
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  if (!enabled) return
                  root.wizardGoOrder()
                  event.accepted = true
                }
              }
              visible: !(root.wizardError !== "" && root.wizardCatalog.length === 0 && !root.wizardDiscovering)
              enabled: root.wizardSelection.length > 0 && !root.wizardDiscovering && !root.wizardSaving
              opacity: enabled ? 1 : 0.45
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              width: wizardNextText.implicitWidth + Style.space(16)
              height: Style.space(26)
              radius: Style.space(5)
              color: wizardNextArea.containsMouse
                ? Commons.Color.accent
                : Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)

              Behavior on color {
                ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
              }

              Text {
                id: wizardNextText
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: strings.t("wizard.next")
                color: wizardNextArea.containsMouse ? Commons.Color.background : Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              MouseArea {
                id: wizardNextArea
                anchors.fill: parent
                enabled: parent.enabled
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.wizardGoOrder()
              }
            }
          }
        }

        Column {
          visible: root.wizardStage === "order"
          width: parent.width
          spacing: Style.space(6)

          Flickable {
            id: wizardSelectedList
            visible: root.wizardSelection.length > 0
            width: parent.width
            height: Math.min(Style.space(260), Math.max(Style.space(52), wizardSelectedColumn.implicitHeight))
            clip: true
            contentWidth: width
            contentHeight: wizardSelectedColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            interactive: contentHeight > height

            QQC.ScrollBar.vertical: QQC.ScrollBar {
              policy: QQC.ScrollBar.AsNeeded
            }

            WheelScroll {
              flickable: wizardSelectedList
              stepHeight: Style.space(32)
            }

            Column {
              id: wizardSelectedColumn
              width: wizardSelectedList.width - Style.space(8)
              spacing: Style.space(2)

              Repeater {
                model: root.wizardSelection

                Rectangle {
                  id: wizardSelectedRow
                  required property var modelData
                  required property int index
                  readonly property var appInfo: root.wizardAppById(wizardSelectedRow.modelData.desktopId)
                  width: wizardSelectedColumn.width
                  height: Style.space(32)
                  radius: Style.space(4)
                  color: "transparent"

                  Row {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: Style.space(2)
                    anchors.rightMargin: Style.space(2)
                    anchors.verticalCenter: parent.verticalCenter
                    height: Style.space(22)
                    spacing: Style.space(4)

                    PanelActionButton {
                      iconText: "↑"
                      size: Style.space(22)
                      focusable: true
                      tooltipText: strings.t("wizard.moveUp")
                      Accessible.role: Accessible.Button
                      Accessible.name: strings.t("wizard.moveUp")
                      Accessible.description: strings.t("wizard.moveUp")
                      enabled: wizardSelectedRow.index > 0
                      foreground: Commons.Color.popups.text
                      hoverColor: Commons.Color.accent
                      onClicked: root.wizardMoveSelected(wizardSelectedRow.modelData.desktopId, -1)
                    }

                    PanelActionButton {
                      iconText: "↓"
                      size: Style.space(22)
                      focusable: true
                      tooltipText: strings.t("wizard.moveDown")
                      Accessible.role: Accessible.Button
                      Accessible.name: strings.t("wizard.moveDown")
                      Accessible.description: strings.t("wizard.moveDown")
                      enabled: wizardSelectedRow.index < root.wizardSelection.length - 1
                      foreground: Commons.Color.popups.text
                      hoverColor: Commons.Color.accent
                      onClicked: root.wizardMoveSelected(wizardSelectedRow.modelData.desktopId, 1)
                    }

                    Text {
                      width: Math.max(Style.space(20), parent.width - Style.space(22) * 4 - Style.space(4) * 5 - wizardWsText.implicitWidth)
                      height: parent.height
                      verticalAlignment: Text.AlignVCenter
                      elide: Text.ElideRight
                      textFormat: Text.PlainText
                      text: wizardSelectedRow.appInfo ? wizardSelectedRow.appInfo.name : wizardSelectedRow.modelData.desktopId
                      color: Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                    }

                    PanelActionButton {
                      iconText: "-"
                      size: Style.space(22)
                      focusable: true
                      tooltipText: strings.t("wizard.workspaceDecrease")
                      Accessible.role: Accessible.Button
                      Accessible.name: strings.t("wizard.workspaceDecrease")
                      Accessible.description: strings.t("wizard.workspaceDecrease")
                      foreground: Commons.Color.popups.text
                      hoverColor: Commons.Color.accent
                      onClicked: root.wizardAdjustWorkspace(wizardSelectedRow.modelData.desktopId, -1)
                    }

                    Text {
                      id: wizardWsText
                      height: parent.height
                      verticalAlignment: Text.AlignVCenter
                      textFormat: Text.PlainText
                      text: strings.t("wizard.workspaceValue").arg(Number(wizardSelectedRow.modelData.workspace) || 1)
                      color: Commons.Color.accent
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                    }

                    PanelActionButton {
                      iconText: "+"
                      size: Style.space(22)
                      focusable: true
                      tooltipText: strings.t("wizard.workspaceIncrease")
                      Accessible.role: Accessible.Button
                      Accessible.name: strings.t("wizard.workspaceIncrease")
                      Accessible.description: strings.t("wizard.workspaceIncrease")
                      foreground: Commons.Color.popups.text
                      hoverColor: Commons.Color.accent
                      onClicked: root.wizardAdjustWorkspace(wizardSelectedRow.modelData.desktopId, 1)
                    }
                  }
                }
              }
            }
          }

          Item {
            width: parent.width
            height: Style.space(28)

            Rectangle {
              activeFocusOnTab: true
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("wizard.back")
              Accessible.description: strings.t("wizard.back")
              border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
              border.color: Commons.Color.accent
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  if (!enabled) return
                  root.wizardBackToSelect()
                  event.accepted = true
                }
              }
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: wizardBackText.implicitWidth + Style.space(16)
              height: Style.space(26)
              radius: Style.space(5)
              color: wizardBackArea.containsMouse
                ? Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
                : "transparent"

              Behavior on color {
                ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
              }

              Text {
                id: wizardBackText
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: strings.t("wizard.back")
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: wizardBackArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.wizardBackToSelect()
              }
            }

            Rectangle {
              activeFocusOnTab: true
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("wizard.save")
              Accessible.description: strings.t("wizard.save")
              border.width: activeFocus ? Math.max(1, Style.space(1)) : 0
              border.color: Commons.Color.accent
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  if (!enabled) return
                  root.startWizardSave()
                  event.accepted = true
                }
              }
              enabled: root.wizardSelection.length > 0 && !root.wizardSaving
              opacity: enabled ? 1 : 0.45
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              width: wizardSaveText.implicitWidth + Style.space(16)
              height: Style.space(26)
              radius: Style.space(5)
              color: wizardSaveArea.containsMouse
                ? Commons.Color.accent
                : Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)

              Behavior on color {
                ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
              }

              Text {
                id: wizardSaveText
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: root.wizardSaving ? strings.t("wizard.saving") : strings.t("wizard.save")
                color: wizardSaveArea.containsMouse ? Commons.Color.background : Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              MouseArea {
                id: wizardSaveArea
                anchors.fill: parent
                enabled: parent.enabled
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.startWizardSave()
              }
            }
          }
        }
      }

      Rectangle {
        id: popupDragGhost
        visible: root.popupDraggingIndex > 0
        x: Math.max(0, Math.min(popupKeys.width - width, root.popupDragPoint.x + Style.space(10)))
        y: Math.max(0, Math.min(popupKeys.height - height, root.popupDragPoint.y - Style.space(12)))
        width: popupDragGhostText.implicitWidth + Style.space(16)
        height: Style.space(24)
        radius: Style.space(5)
        color: Commons.Color.accent
        opacity: 0.92
        z: 1000

        Text {
          id: popupDragGhostText
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: root.popupDragLabel
          color: Commons.Color.background
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
      }
      }
    }
  }
}
