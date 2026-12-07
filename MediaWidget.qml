import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// One bar icon for every media server (Plex, Silo, Jellyfin). The icon is the
// logo of the server that is streaming (generic when none or several are), with
// the total stream count. Left click: panel with each server's status and
// streams. Right click: refresh. Middle click: open the streaming server.
Panel {
  id: root
  moduleName: "io.github.mattflaps.media-now-playing"
  ipcTarget: "io.github.mattflaps.media-now-playing"
  manageIpc: false

  readonly property Item panelFlick: panel.loadedContent ? panel.loadedContent.panelFlick : null
  readonly property Item rowColumn: panel.loadedContent ? panel.loadedContent.rowColumn : null

  property int rowIndex: 0
  property bool cursorActive: false

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool hideWhenIdle: setting("hideWhenIdle", false) === true
  readonly property int interval: intSetting("refreshIntervalSec", 30, 5, 3600)

  readonly property var services: [plex, silo, jellyfin]
  readonly property var enabledServices: services.filter(function(s) { return s.enabled })
  readonly property int totalCount: plex.count + silo.count + jellyfin.count
  readonly property bool anyError: enabledServices.some(function(s) { return s.errorKind !== "" })
  readonly property bool allLoaded: enabledServices.every(function(s) { return s.loaded })
  readonly property bool idle: totalCount === 0
  readonly property string barServer: Model.barServer({ plex: plex.count, silo: silo.count, jellyfin: jellyfin.count })
  readonly property color barIconColor: idle ? dim : foreground

  // Flat list for the panel: a header per enabled server, followed by its streams.
  readonly property var rows: {
    var list = []
    var streamIndex = 0
    for (var i = 0; i < enabledServices.length; i++) {
      var s = enabledServices[i]
      list.push({ header: true, service: s })
      for (var j = 0; j < s.sessions.length; j++) list.push({ header: false, service: s, stream: s.sessions[j], streamIndex: streamIndex++ })
    }
    return list
  }
  readonly property var streamRows: rows.filter(function(r) { return !r.header })

  readonly property string heroMeta: {
    if (enabledServices.length === 0) return strings.t("hero.noServers")
    if (totalCount > 0) return strings.tn("hero.streams", totalCount).arg(Commons.I18n.formatNumber(totalCount))
    if (!allLoaded) return strings.t("hero.loading")
    return strings.t("hero.idle")
  }

  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null || value === "" ? fallback : value
  }

  function intSetting(name, fallback, min, max) {
    var n = parseInt(String(setting(name, fallback)), 10)
    if (!isFinite(n)) n = fallback
    return Math.max(min, Math.min(max, n))
  }

  function urlSetting(name) {
    var v = String(setting(name, "")).trim()
    return /^https?:\/\//.test(v) ? v.replace(/\/+$/, "") : ""
  }

  function webUrl(service) {
    if (!service) return ""
    var web = urlSetting(service.kind + "WebUrl")
    if (web !== "") return web
    if (service.kind === "plex") return "https://app.plex.tv/desktop"
    if (service.kind === "jellyfin") return service.serverUrl + "/web/"
    return service.serverUrl
  }

  function serverName(service) { return service ? strings.t("server." + service.kind) : "" }

  function statusText(service) {
    switch (service.errorKind) {
      case "noToken": return strings.t("error.noToken").arg(service.tokenFile)
      case "badUrl": return strings.t("error.badUrl")
      case "unauthorized": return strings.t("error.unauthorized")
      case "unreachable": return strings.t("error.unreachable").arg(service.serverUrl)
      case "badResponse": return strings.t("error.badResponse")
    }
    if (!service.loaded) return strings.t("status.loading")
    if (service.count === 0) return strings.t("status.idle")
    return strings.tn("status.streams", service.count).arg(Commons.I18n.formatNumber(service.count))
  }

  function refreshAll() { for (var i = 0; i < services.length; i++) services[i].refresh() }

  // The server to open: the cursor row's, else the one streaming, else the first set up.
  function preferredService() {
    if (cursorActive && rowIndex < streamRows.length) return streamRows[rowIndex].service
    for (var i = 0; i < enabledServices.length; i++) if (enabledServices[i].count > 0) return enabledServices[i]
    return enabledServices.length > 0 ? enabledServices[0] : null
  }

  function openServer(service) {
    var url = webUrl(service)
    if (url === "") return
    Quickshell.execDetached(["xdg-open", url])
    root.close()
  }

  function moveCursor(dy) {
    if (streamRows.length === 0) return
    rowIndex = Math.max(0, Math.min(streamRows.length - 1, rowIndex + dy))
    scrollCursorIntoView()
  }

  function scrollCursorIntoView() {
    if (!panelFlick || !rowColumn) return
    var item = null
    for (var i = 0; i < rowColumn.children.length; i++) {
      var c = rowColumn.children[i]
      if (c && c.streamIndex === rowIndex) { item = c; break }
    }
    if (!item) return
    Qt.callLater(function() {
      if (!item || !panelFlick) return
      var margin = Style.space(6)
      var top = item.mapToItem(panelFlick.contentItem, 0, 0).y
      var bottom = top + item.height
      var maxY = Math.max(0, panelFlick.contentHeight - panelFlick.height)
      if (top < panelFlick.contentY + margin) panelFlick.contentY = Math.max(0, top - margin)
      else if (bottom > panelFlick.contentY + panelFlick.height - margin) panelFlick.contentY = Math.min(maxY, bottom + margin - panelFlick.height)
    })
  }

  visible: !(hideWhenIdle && idle && !anyError)
  implicitWidth: visible ? button.implicitWidth : 0
  implicitHeight: button.implicitHeight

  onStreamRowsChanged: if (rowIndex >= streamRows.length) rowIndex = Math.max(0, streamRows.length - 1)
  onOpenedChanged: if (opened) {
    cursorActive = false
    rowIndex = 0
    if (panelFlick) panelFlick.contentY = 0
    Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() })
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Service {
    id: plex
    kind: "plex"
    serverUrl: root.urlSetting("plexUrl")
    tokenFile: String(root.setting("plexTokenFile", "~/.config/omarchy/plex-token")).trim()
    interval: root.interval
    panelOpen: root.opened
  }
  Service {
    id: silo
    kind: "silo"
    serverUrl: root.urlSetting("siloUrl")
    tokenFile: String(root.setting("siloTokenFile", "~/.config/omarchy/silo-token")).trim()
    interval: root.interval
    panelOpen: root.opened
  }
  Service {
    id: jellyfin
    kind: "jellyfin"
    serverUrl: root.urlSetting("jellyfinUrl")
    tokenFile: String(root.setting("jellyfinTokenFile", "~/.config/omarchy/jellyfin-token")).trim()
    interval: root.interval
    panelOpen: root.opened
  }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { root.refreshAll(); return "ok" }
    function count(): string { return String(root.totalCount) }
    function status(): string {
      return root.enabledServices.map(function(s) { return s.kind + ": " + (s.errorKind !== "" ? s.errorKind : s.count) }).join(", ")
    }
  }

  Component { id: siloBarIcon; Item { SiloIcon { x: (parent.width - width) / 2; y: (parent.height - height) / 2; iconSize: button.iconSize * 1.15; color: root.barIconColor } } }
  Component { id: jellyfinBarIcon; Item { JellyfinIcon { x: (parent.width - width) / 2; y: (parent.height - height) / 2; iconSize: button.iconSize * 0.9; color: root.barIconColor } } }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barServer === "plex" ? "󰚺" : "󰐌"
    iconComponent: root.barServer === "silo" ? siloBarIcon : root.barServer === "jellyfin" ? jellyfinBarIcon : null
    labelText: root.totalCount > 0 ? Commons.I18n.formatNumber(root.totalCount) : ""
    dimmed: root.idle || root.anyError
    tooltipText: ""
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.refreshAll()
      else if (buttonCode === Qt.MiddleButton) root.openServer(root.preferredService())
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(560))

    content: PanelKeyCatcher {
      property alias panelFlick: panelFlick
      property alias rowColumn: rowColumn
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        root.moveCursor(dy)
      }
      onActivateRequested: root.openServer(root.preferredService())
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (t === "r" || t === "R") root.refreshAll()
        else if (t === "o" || t === "O") root.openServer(root.preferredService())
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(12)

          PanelHero {
            width: parent.width
            title: strings.t("title")
            meta: root.heroMeta
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconOpacity: root.idle ? 0.6 : 1.0
            iconComponent: Component {
              Text {
                textFormat: Text.PlainText
                text: "󰐌"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }
            trailingControl: Component {
              PanelActionButton {
                iconText: "󰑐"
                tooltipText: strings.t("action.refresh")
                foreground: root.foreground
                fontFamily: root.fontFamily
                onClicked: root.refreshAll()
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            visible: root.enabledServices.length === 0
            width: parent.width
            text: strings.t("noServers.help")
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.Wrap
          }

          Column {
            id: rowColumn
            visible: root.enabledServices.length > 0
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: root.rows
              Loader {
                required property var modelData
                readonly property int streamIndex: modelData.header ? -1 : modelData.streamIndex
                width: rowColumn.width
                sourceComponent: modelData.header ? headerComponent : streamComponent
                Component { id: headerComponent; ServerHeader { service: modelData.service } }
                Component { id: streamComponent; StreamRow { service: modelData.service; stream: modelData.stream; rowIndex: modelData.streamIndex } }
              }
            }
          }
        }
      }
    }
  }

  // Server logo for headers: Plex glyph, Silo mark, Jellyfin mark.
  component ServerLogo: Item {
    property string kind: ""
    implicitWidth: Style.font.icon * 1.3
    implicitHeight: Style.font.icon * 1.3
    Text {
      anchors.centerIn: parent
      visible: parent.kind === "plex"
      textFormat: Text.PlainText
      text: "󰚺"
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.icon
    }
    SiloIcon {
      anchors.centerIn: parent
      visible: parent.kind === "silo"
      iconSize: parent.height
      color: root.foreground
    }
    JellyfinIcon {
      anchors.centerIn: parent
      visible: parent.kind === "jellyfin"
      iconSize: parent.height * 0.8
      color: root.foreground
    }
  }

  component ServerHeader: Item {
    id: header
    property var service: null
    implicitHeight: headerRow.implicitHeight + Style.space(8)

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: root.openServer(header.service)
    }

    RowLayout {
      id: headerRow
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.leftMargin: Style.space(4)
      anchors.rightMargin: Style.space(4)
      spacing: Style.space(8)

      ServerLogo { kind: header.service ? header.service.kind : ""; Layout.alignment: Qt.AlignVCenter }

      Text {
        textFormat: Text.PlainText
        text: root.serverName(header.service)
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
      }

      Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        text: header.service ? root.statusText(header.service) : ""
        color: header.service && header.service.errorKind !== "" ? root.urgent : root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideRight
      }
    }
  }

  component StreamRow: CursorSurface {
    id: row
    property var service: null
    property var stream: null
    property int rowIndex: 0

    readonly property string detail: {
      if (!stream) return ""
      if (stream.kind === "episode") return strings.t("row.episode").arg(stream.season).arg(stream.episode).arg(stream.itemTitle)
      if (stream.kind === "track") return stream.album !== "" ? strings.t("row.track").arg(stream.itemTitle).arg(stream.album) : stream.itemTitle
      if (stream.itemTitle !== "" && stream.itemTitle !== stream.title) return stream.itemTitle
      if (stream.kind === "movie" && stream.year > 0) return String(stream.year)
      return ""
    }
    readonly property string who: {
      if (!stream) return ""
      var parts = []
      if (stream.user !== "") parts.push(stream.user)
      if (stream.player !== "") parts.push(stream.player)
      parts.push(strings.t("row." + stream.method))
      if (stream.remote) parts.push(strings.t("row.remote"))
      return parts.join(" · ")
    }

    hasCursor: root.cursorActive && root.rowIndex === rowIndex
    foreground: root.foreground
    implicitHeight: rowContent.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: { root.cursorActive = true; root.rowIndex = row.rowIndex }
      onClicked: root.openServer(row.service)
    }

    RowLayout {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(10)

      Text {
        textFormat: Text.PlainText
        text: row.stream ? Model.kindGlyph(row.stream.kind) : ""
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        Layout.alignment: Qt.AlignVCenter
      }

      ColumnLayout {
        id: rowContent
        Layout.fillWidth: true
        spacing: Style.space(2)

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(6)
          Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            text: row.stream ? row.stream.title : ""
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
          }
          Text {
            textFormat: Text.PlainText
            text: row.stream ? Model.stateGlyph(row.stream.state) : ""
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }

        Text {
          textFormat: Text.PlainText
          visible: text !== ""
          Layout.fillWidth: true
          text: row.detail
          color: root.foreground
          opacity: 0.8
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          text: row.who
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }

        RowLayout {
          visible: row.stream && row.stream.duration > 0
          Layout.fillWidth: true
          Layout.topMargin: Style.space(2)
          spacing: Style.space(8)

          Rectangle {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            implicitHeight: Math.max(2, Style.space(3))
            radius: height / 2
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.18)

            Rectangle {
              height: parent.height
              radius: parent.radius
              width: parent.width * (row.stream ? row.stream.progress : 0)
              color: root.foreground
              Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
            }
          }

          Text {
            textFormat: Text.PlainText
            text: row.stream ? strings.t("row.time").arg(Model.timeText(row.stream.viewOffset)).arg(Model.timeText(row.stream.duration)) : ""
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }
    }
  }
}
