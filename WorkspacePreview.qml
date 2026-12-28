pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

// Workspace tiling preview for the settings panel.
//
// Adapted from WorkspacePreview.qml in yesheytenzin/auto-workspace (MIT):
// https://github.com/yesheytenzin/auto-workspace
// Copyright (c) 2026 tenzin. See THIRD_PARTY_NOTICES.md for the license text.
//
// Geometry mirrors the real Hyprland configuration supplied by
// `launch-setup --workspace-facts`:
//   - dwindle is simulated as a binary split tree (split each leaf along its
//     longer axis, newest leaf first)
//   - master uses the real master:mfact
//   - scrolling centers the newest column at scrolling:column_width and lets
//     older columns peek at both edges
//   - floating (and apps/windows flagged floating) render as cascading cards
//   - the preview box aspect is the usable monitor area (monitor minus scale
//     and reserved bar/edges), with gaps_out as the outer margin and gaps,
//     borders and radii scaled from the real values
Rectangle {
  id: root

  property int workspace: 1
  property string layoutMode: "dwindle"
  property var metrics: ({})
  property var monitorInfo: ({})
  property var configuredApps: []
  property var liveWindows: []

  readonly property string currentLayout: {
    var mode = String(root.layoutMode || "").toLowerCase()
    return ["dwindle", "master", "scrolling", "floating"].indexOf(mode) !== -1 ? mode : "dwindle"
  }

  readonly property real gapsInValue: Math.max(0, Math.min(200, root.num(root.metrics.gapsIn, 5)))
  readonly property real gapsOutValue: Math.max(0, Math.min(200, root.num(root.metrics.gapsOut, 10)))
  readonly property real borderSizeValue: Math.max(0, Math.min(64, root.num(root.metrics.borderSize, 2)))
  readonly property real roundingValue: Math.max(0, Math.min(64, root.num(root.metrics.rounding, 0)))
  readonly property real mfactValue: Math.max(0.1, Math.min(0.9, root.num(root.metrics.mfact, 0.55)))
  readonly property real columnWidthValue: Math.max(0.1, Math.min(1.0, root.num(root.metrics.columnWidth, 0.49)))
  readonly property real monScale: Math.max(0.25, Math.min(4.0, root.num(root.monitorInfo.scale, 1.0)))
  readonly property var reserved: {
    var source = root.monitorInfo && Array.isArray(root.monitorInfo.reserved) ? root.monitorInfo.reserved : []
    var out = [0, 0, 0, 0]
    for (var i = 0; i < 4; i++) {
      out[i] = Math.max(0, Math.min(4096, root.num(source[i], 0)))
    }
    return out
  }
  readonly property real logicalWidth: Math.max(320,
    (root.num(root.monitorInfo.width, 1920) / root.monScale) - root.reserved[3] - root.reserved[1])
  readonly property real logicalHeight: Math.max(180,
    (root.num(root.monitorInfo.height, 1080) / root.monScale) - root.reserved[0] - root.reserved[2])
  readonly property real screenAspect: root.logicalHeight / root.logicalWidth
  readonly property string layoutLabel: {
    if (root.currentLayout === "dwindle") return strings.t("settings.workspaceLayoutDwindle")
    if (root.currentLayout === "floating") return strings.t("settings.workspaceLayoutFloating")
    if (root.currentLayout === "scrolling") return strings.t("settings.workspaceLayoutScrolling")
    if (root.currentLayout === "master") return strings.t("settings.workspaceLayoutMaster")
    return root.currentLayout
  }

  readonly property var effectiveApps: {
    var source = root.liveWindows && root.liveWindows.length > 0 ? root.liveWindows : root.configuredApps
    var out = []
    if (!source) return out
    for (var i = 0; i < source.length && i < 32; i++) {
      var app = source[i]
      if (app && typeof app === "object") out.push(app)
    }
    return out
  }
  readonly property var tiledApps: {
    var out = []
    if (root.currentLayout === "floating") return out
    for (var i = 0; i < root.effectiveApps.length; i++) {
      var app = root.effectiveApps[i]
      if (app && app.floating === true) continue
      out.push(app)
    }
    return out
  }
  readonly property var floatingApps: {
    var out = []
    for (var i = 0; i < root.effectiveApps.length; i++) {
      var app = root.effectiveApps[i]
      if (!app) continue
      if (root.currentLayout === "floating" || app.floating === true) out.push(app)
    }
    return out
  }

  readonly property real pxScale: {
    var width = root.width > 0 ? root.width : 320
    return root.logicalWidth > 1 ? width / root.logicalWidth : width / 1920
  }
  readonly property int gapIn: Math.max(1, Math.min(8, Math.round(root.gapsInValue * root.pxScale)))
  readonly property int gapOut: Math.max(2, Math.min(16, Math.round(root.gapsOutValue * root.pxScale)))
  readonly property int borderPx: Math.max(1, Math.min(4, Math.round(root.borderSizeValue * root.pxScale)))
  readonly property int tileRadius: Math.max(0, Math.min(8, Math.round(root.roundingValue * root.pxScale)))

  readonly property string accessibleSummary: {
    var text = strings.t("settings.workspacePreviewSummary")
      .arg(String(root.workspace))
      .arg(root.layoutLabel)
      .arg(String(root.effectiveApps.length))
    return text
  }

  function num(value, fallback) {
    var number = Number(value)
    return isFinite(number) ? number : fallback
  }

  function dwindleLeaves(total, width, height) {
    var leaves = [{ x: 0, y: 0, w: width, h: height }]
    for (var i = 1; i < total; i++) {
      var last = leaves.length - 1
      var leaf = leaves[last]
      var first
      var second
      if (leaf.w > leaf.h) {
        var halfW = Math.round(leaf.w / 2)
        first = { x: leaf.x, y: leaf.y, w: halfW, h: leaf.h }
        second = { x: leaf.x + halfW, y: leaf.y, w: leaf.w - halfW, h: leaf.h }
      } else {
        var halfH = Math.round(leaf.h / 2)
        first = { x: leaf.x, y: leaf.y, w: leaf.w, h: halfH }
        second = { x: leaf.x, y: leaf.y + halfH, w: leaf.w, h: leaf.h - halfH }
      }
      leaves.splice(last, 1, first, second)
    }
    return leaves
  }

  function masterLeaves(total, width, height) {
    if (total === 1) return [{ x: 0, y: 0, w: width, h: height }]
    var masterWidth = Math.round(width * root.mfactValue)
    var out = [{ x: 0, y: 0, w: masterWidth, h: height }]
    var stackCount = total - 1
    var stackHeight = Math.floor(height / stackCount)
    for (var i = 0; i < stackCount; i++) {
      out.push({
        x: masterWidth,
        y: i * stackHeight,
        w: width - masterWidth,
        h: (i === stackCount - 1) ? height - i * stackHeight : stackHeight
      })
    }
    return out
  }

  readonly property var tiledRects: {
    var count = root.tiledApps.length
    if (count === 0 || root.currentLayout === "scrolling" || root.currentLayout === "floating") return []
    var width = tilesContainer.width
    var height = tilesContainer.height
    if (!(width > 10) || !(height > 10)) return []
    var leaves = root.currentLayout === "master"
      ? root.masterLeaves(count, width, height)
      : root.dwindleLeaves(count, width, height)
    var inset = Math.ceil(root.gapIn / 2) + root.borderPx
    var out = []
    for (var i = 0; i < leaves.length; i++) {
      var rect = leaves[i]
      out.push({
        x: rect.x + inset,
        y: rect.y + inset,
        w: Math.max(8, rect.w - 2 * inset),
        h: Math.max(8, rect.h - 2 * inset),
        app: root.tiledApps[i]
      })
    }
    return out
  }

  readonly property var floatingRects: {
    var count = root.floatingApps.length
    if (count === 0) return []
    var width = tilesContainer.width
    var height = tilesContainer.height
    if (!(width > 10) || !(height > 10)) return []
    var floatingMode = root.currentLayout === "floating"
    var cardWidth = Math.max(24, Math.round(width * (floatingMode ? 0.58 : 0.44)))
    var cardHeight = Math.max(20, Math.round(height * (floatingMode ? 0.58 : 0.44)))
    var baseX = floatingMode ? Math.round(width * 0.08) : Math.max(0, width - cardWidth - Math.round(width * 0.05))
    var baseY = floatingMode ? Math.round(height * 0.08) : Math.round(height * 0.10)
    var stepX = Math.max(4, Math.round(width * 0.06))
    var stepY = Math.max(3, Math.round(height * 0.07))
    var out = []
    for (var i = 0; i < count && i < 32; i++) {
      var slot = i % 4
      var x = baseX + slot * stepX
      var y = baseY + slot * stepY
      if (x + cardWidth > width - 1) x = Math.max(0, width - cardWidth - 1)
      if (y + cardHeight > height - 1) y = Math.max(0, height - cardHeight - 1)
      out.push({ x: x, y: y, w: cardWidth, h: cardHeight, app: root.floatingApps[i] })
    }
    return out
  }

  color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.035)
  border.width: 1
  border.color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.12)
  radius: Style.space(6)
  clip: true
  Accessible.role: Accessible.StaticText
  Accessible.name: strings.t("settings.workspacePreview")
  Accessible.description: root.accessibleSummary

  Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Text {
    visible: root.effectiveApps.length === 0
    anchors.centerIn: parent
    width: Math.max(0, parent.width - Style.space(24))
    wrapMode: Text.WordWrap
    horizontalAlignment: Text.AlignHCenter
    textFormat: Text.PlainText
    text: strings.t("settings.workspaceEmpty")
    color: Commons.Color.popups.text
    opacity: 0.55
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
  }

  Item {
    id: tilesContainer
    anchors.fill: parent
    anchors.margins: root.gapOut
    clip: true
    visible: root.effectiveApps.length > 0

    // Scrolling: newest (focused) column centered at the real column_width;
    // older columns trail left and peek past the edges.
    Item {
      id: scrollingStrip
      visible: root.currentLayout === "scrolling" && root.tiledApps.length > 0
      anchors.fill: parent
      clip: true
      property real colW: Math.max(24, tilesContainer.width * root.columnWidthValue)
      property real gap: Math.max(2, root.gapIn)
      property real centerX: (tilesContainer.width - colW) / 2
      function colX(index) { return centerX + (index - (root.tiledApps.length - 1)) * (colW + gap) }
      function fullyVisible(index) {
        var x = colX(index)
        return x >= -1 && x + colW <= tilesContainer.width + 1
      }

      Repeater {
        model: root.currentLayout === "scrolling" ? root.tiledApps : []

        delegate: Rectangle {
          id: scrollTile
          required property var modelData
          required property int index
          x: scrollingStrip.colX(scrollTile.index)
          y: 0
          width: scrollingStrip.colW
          height: scrollingStrip.height
          radius: root.tileRadius
          color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b,
            scrollTile.modelData.live === true ? 0.22 : 0.14)
          border.width: 1
          border.color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b,
            scrollTile.modelData.live === true ? 0.65 : 0.4)
          opacity: scrollingStrip.fullyVisible(scrollTile.index) ? 1.0 : 0.55
          clip: true
          Accessible.role: Accessible.StaticText
          Accessible.name: String(scrollTile.modelData.name || "")
          Accessible.description: strings.t("settings.workspaceTileDescription").arg(root.layoutLabel)

          ColumnLayout {
            anchors.centerIn: parent
            width: Math.max(0, scrollTile.width - Style.space(8))
            spacing: Style.space(2)

            Image {
              source: String(scrollTile.modelData.icon || "")
              visible: source !== "" && scrollTile.width > Style.space(34) && scrollTile.height > Style.space(28)
              Layout.alignment: Qt.AlignHCenter
              Layout.preferredWidth: Style.space(18)
              Layout.preferredHeight: Style.space(18)
              sourceSize.width: Style.space(36)
              sourceSize.height: Style.space(36)
              fillMode: Image.PreserveAspectFit
              asynchronous: true
              cache: true
              onStatusChanged: if (status === Image.Error) source = ""
            }

            Text {
              visible: scrollTile.width > Style.space(36) && scrollTile.height > Style.space(20)
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: String(scrollTile.modelData.name || "")
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
              elide: Text.ElideRight
              maximumLineCount: 1
              horizontalAlignment: Text.AlignHCenter
            }
          }
        }
      }

      Text {
        visible: root.tiledApps.length > 0
          && scrollingStrip.colX(root.tiledApps.length - 1) + scrollingStrip.colW > tilesContainer.width + 1
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin: Style.space(2)
        textFormat: Text.PlainText
        text: "›"
        color: Commons.Color.popups.text
        opacity: 0.45
        font.pixelSize: Style.font.body
        font.bold: true
      }
    }

    // Dwindle / master tiles from the real split geometry.
    Repeater {
      model: root.tiledRects

      delegate: Rectangle {
        id: tiledTile
        required property var modelData
        x: tiledTile.modelData.x
        y: tiledTile.modelData.y
        width: tiledTile.modelData.w
        height: tiledTile.modelData.h
        radius: root.tileRadius
        color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b,
          tiledTile.modelData.app && tiledTile.modelData.app.live === true ? 0.22 : 0.14)
        border.width: 1
        border.color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b,
          tiledTile.modelData.app && tiledTile.modelData.app.live === true ? 0.65 : 0.4)
        clip: true
        Accessible.role: Accessible.StaticText
        Accessible.name: String(tiledTile.modelData.app ? (tiledTile.modelData.app.name || "") : "")
        Accessible.description: strings.t("settings.workspaceTileDescription").arg(root.layoutLabel)

        ColumnLayout {
          anchors.centerIn: parent
          width: Math.max(0, tiledTile.width - Style.space(8))
          spacing: Style.space(2)

          Image {
            source: String(tiledTile.modelData.app ? (tiledTile.modelData.app.icon || "") : "")
            visible: source !== "" && tiledTile.width > Style.space(34) && tiledTile.height > Style.space(28)
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Style.space(18)
            Layout.preferredHeight: Style.space(18)
            sourceSize.width: Style.space(36)
            sourceSize.height: Style.space(36)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: true
            onStatusChanged: if (status === Image.Error) source = ""
          }

          Text {
            visible: tiledTile.width > Style.space(36) && tiledTile.height > Style.space(20)
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: String(tiledTile.modelData.app ? (tiledTile.modelData.app.name || "") : "")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
            elide: Text.ElideRight
            maximumLineCount: 1
            horizontalAlignment: Text.AlignHCenter
          }
        }
      }
    }

    // Floating windows: all cards in floating mode, or overlays for windows
    // and apps flagged floating on tiled/scrolling workspaces.
    Repeater {
      model: root.floatingRects

      delegate: Rectangle {
        id: floatingTile
        required property var modelData
        x: floatingTile.modelData.x
        y: floatingTile.modelData.y
        width: floatingTile.modelData.w
        height: floatingTile.modelData.h
        radius: Math.max(2, root.tileRadius)
        color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.26)
        border.width: Math.max(1, root.borderPx)
        border.color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.72)
        clip: true
        z: 5
        Accessible.role: Accessible.StaticText
        Accessible.name: String(floatingTile.modelData.app ? (floatingTile.modelData.app.name || "") : "")
        Accessible.description: strings.t("settings.workspaceTileFloating")

        ColumnLayout {
          anchors.centerIn: parent
          width: Math.max(0, floatingTile.width - Style.space(8))
          spacing: Style.space(2)

          Image {
            source: String(floatingTile.modelData.app ? (floatingTile.modelData.app.icon || "") : "")
            visible: source !== "" && floatingTile.width > Style.space(34) && floatingTile.height > Style.space(28)
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Style.space(18)
            Layout.preferredHeight: Style.space(18)
            sourceSize.width: Style.space(36)
            sourceSize.height: Style.space(36)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: true
            onStatusChanged: if (status === Image.Error) source = ""
          }

          Text {
            visible: floatingTile.width > Style.space(36) && floatingTile.height > Style.space(20)
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: String(floatingTile.modelData.app ? (floatingTile.modelData.app.name || "") : "")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
            elide: Text.ElideRight
            maximumLineCount: 1
            horizontalAlignment: Text.AlignHCenter
          }
        }
      }
    }
  }
}
