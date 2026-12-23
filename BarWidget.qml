import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "ltm.workspace-launcher"

  readonly property int maxApps: 32
  readonly property int maxNameLength: 80
  readonly property color barForeground: root.bar ? root.bar.barForeground : Commons.Color.foreground
  readonly property string homeDir: Quickshell.env("HOME") || ""
  readonly property string configHome: {
    var xdg = String(Quickshell.env("XDG_CONFIG_HOME") || "").trim()
    if (xdg !== "" && xdg.charAt(0) === "/") return xdg.replace(/\/+$/, "")
    return root.homeDir + "/.config"
  }
  readonly property string defaultConfigPath: root.configHome + "/omarchy/workspace-launcher.json"
  readonly property string configuredPath: root.expandPath(root.setting("configPath", "") || "")
  readonly property string configPath: root.configuredPath !== "" ? root.configuredPath : root.defaultConfigPath
  readonly property string launcherScript: {
    var url = String(Qt.resolvedUrl("bin/launch-setup"))
    return url.indexOf("file://") === 0 ? decodeURIComponent(url.slice(7)) : url
  }

  property var parsedApps: []
  property string configIcon: ""
  property bool popupOpen: false

  readonly property string iconGlyph: {
    var overrideIcon = root.sanitizeIcon(root.setting("icon", "") || "")
    if (overrideIcon !== "") return overrideIcon
    return root.configIcon !== "" ? root.configIcon : "󰊗"
  }

  readonly property string computedTooltip: {
    var overrideTooltip = String(root.setting("tooltip", "") || "").trim()
    if (overrideTooltip !== "") return root.neutralizeMarkup(overrideTooltip)
    if (root.parsedApps.length === 0) return strings.t("tooltip.unconfigured")
    var names = []
    for (var i = 0; i < root.parsedApps.length; i++) {
      names.push(root.neutralizeMarkup(root.parsedApps[i].name))
    }
    return strings.t("tooltip.withApps").arg(names.join(", "))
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
      var list = Array.isArray(data.apps) ? data.apps : []
      var clean = []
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
        clean.push({ name: name, workspace: wsLabel })
      }
      root.configIcon = icon
      root.parsedApps = clean
    } catch (e) {
      root.clearConfig()
    }
  }

  function clearConfig() {
    root.configIcon = ""
    root.parsedApps = []
  }

  function launchSetup() {
    if (!root.bar) return
    var cmd = Commons.Util.shellQuote(root.launcherScript)
    if (root.configuredPath !== "") {
      cmd += " --config " + Commons.Util.shellQuote(root.configuredPath)
    }
    root.bar.run(cmd)
  }

  function close() {
    root.popupOpen = false
  }

  implicitWidth: root.vertical ? root.barSize : Math.max(button.implicitWidth, Style.space(26))
  implicitHeight: root.vertical ? Math.max(button.implicitHeight, Style.space(26)) : root.barSize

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

  BarIconButton {
    id: button
    bar: root.bar
    foreground: root.barForeground
    fontSize: Style.font.body
    slotSize: Style.bar.iconSlot
    text: root.iconGlyph
    active: root.popupOpen
    tooltipText: root.computedTooltip

    x: root.vertical ? 0
      : (root.fixedEdge === "start" ? 0
        : (root.fixedEdge === "end" ? root.width - width : (root.width - width) / 2))
    y: root.vertical
      ? (root.fixedEdge === "start" ? 0
        : (root.fixedEdge === "end" ? root.height - height : (root.height - height) / 2))
      : 0
    width: root.vertical ? root.barSize : implicitWidth
    height: root.vertical ? implicitHeight : root.barSize

    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.popupOpen = !root.popupOpen
      } else if (mouseButton === Qt.LeftButton) {
        root.popupOpen = false
        root.launchSetup()
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(280))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: strings.t("popup.title")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }

      Text {
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: root.parsedApps.length > 0 ? strings.t("popup.subtitle") : strings.t("popup.emptyTitle")
        color: Commons.Color.popups.text
        opacity: 0.8
        font.family: Style.font.family
        font.pixelSize: Style.font.body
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

      Repeater {
        model: root.parsedApps

        Row {
          required property var modelData
          width: column.width
          spacing: Style.space(8)

          Text {
            width: Math.max(0, parent.width - wsBadge.implicitWidth - Style.space(8))
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: modelData.name
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          Text {
            id: wsBadge
            visible: modelData.workspace !== ""
            textFormat: Text.PlainText
            text: {
              return strings.t("popup.workspace").arg(root.workspaceLabel(modelData.workspace))
            }
            color: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }
        }
      }

      Rectangle {
        visible: root.parsedApps.length > 0
        width: parent.width
        height: Style.space(30)
        radius: Style.space(6)
        color: launchArea.containsMouse ? Commons.Color.accent : Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)

        Behavior on color {
          ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
        }

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: strings.t("popup.launch")
          color: launchArea.containsMouse ? Commons.Color.background : Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.bold: true
        }

        MouseArea {
          id: launchArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.popupOpen = false
            root.launchSetup()
          }
        }
      }
    }
  }
}
