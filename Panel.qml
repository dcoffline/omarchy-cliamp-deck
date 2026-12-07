import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "io.github.dcoffline.cliamp-deck"
  ipcTarget: "io.github.dcoffline.cliamp-deck"

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color mutedFg: Qt.darker(foreground, 1.55)
  readonly property color accentColor: Commons.Color.accent
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property string radioPresetsSetting: String(setting("radioPresets", "Jazz, Lofi, Rock, Electronic, News") || "")
  readonly property string cliampPathSetting: String(setting("cliampPath", "") || "")
  readonly property var radioPresetsList: Model.parseRadioPresets(radioPresetsSetting, strings.t("preset.top"))

  implicitWidth: barButton.implicitWidth
  implicitHeight: barButton.implicitHeight

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Service {
    id: svc
    panelOpen: root.opened
    cliampBin: root.cliampPathSetting
  }

  readonly property string safeNowPlayingLabel: {
    if (!svc.hasTrack) return ""
    var parts = []
    if (svc.title.length > 0) parts.push(svc.title)
    if (svc.artist.length > 0 && svc.artist !== svc.title) parts.push(svc.artist)
    return Model.safeTooltip(parts.join(" — "))
  }

  readonly property string barTooltip: {
    if (!svc.hasTrack) return strings.t("tooltip.idle")
    if (svc.isPlaying) return strings.t("tooltip.playing").arg(safeNowPlayingLabel)
    return strings.t("tooltip.paused").arg(safeNowPlayingLabel)
  }

  // Compact single-icon bar button
  BarIconButton {
    id: barButton
    anchors.fill: parent
    bar: root.bar
    text: "󰎇"
    active: svc.isPlaying
    useActiveColor: false
    foreground: svc.isPlaying ? root.barForeground : Qt.darker(root.barForeground, 1.4)
    tooltipText: root.barTooltip
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) svc.togglePlayPause()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: barButton
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: searchInput
    contentWidth: panel.fittedContentWidth(Style.space(390))
    contentHeight: panel.fittedContentHeight(mainColumn.implicitHeight, Style.space(580))

    Column {
      id: mainColumn
      width: parent.width
      spacing: Style.space(10)

      // ---- Offline banner (only if cliamp-daemon is not running) ----
      BorderSurface {
        visible: !svc.daemonConnected
        width: parent.width
        implicitHeight: offlineRow.implicitHeight + Style.space(12)
        radius: Style.cornerRadius
        color: Style.controlFill(false, true, root.foreground, root.accentColor)
        borderSpec: Border.controlSpec("normal", root.foreground, root.accentColor)

        RowLayout {
          id: offlineRow
          anchors.fill: parent
          anchors.margins: Style.space(6)
          spacing: Style.space(8)

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: strings.t("status.offline")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }

          Button {
            text: strings.t("status.startDaemon")
            fontSize: Style.font.caption
            bordered: true
            onClicked: svc.startDaemon()
          }
        }
      }

      // ---- Now Playing Header ----
      Column {
        width: parent.width
        spacing: Style.space(4)

        RowLayout {
          width: parent.width
          spacing: Style.space(6)

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: svc.hasTrack ? svc.title : strings.t("nowPlaying.idle")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
            elide: Text.ElideRight
          }

          BorderSurface {
            visible: svc.hasTrack && (svc.isStream || svc.providerBadge.length > 0)
            radius: Style.cornerRadius
            color: Style.selectedFillFor(root.foreground, root.accentColor)
            borderSpec: Border.controlSpec("normal", root.foreground, root.accentColor)
            implicitWidth: badgeText.implicitWidth + Style.space(10)
            implicitHeight: badgeText.implicitHeight + Style.space(4)

            Text {
              id: badgeText
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: svc.isStream && svc.providerBadge === "Radio"
                ? strings.t("nowPlaying.live")
                : (svc.providerBadge.length > 0 ? svc.providerBadge : strings.t("nowPlaying.live"))
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }
        }

        RowLayout {
          width: parent.width
          spacing: Style.space(6)

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: svc.hasTrack
              ? (svc.artist.length > 0 ? svc.artist : svc.album)
              : strings.t("nowPlaying.idleHint")
            color: root.mutedFg
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }

          Text {
            visible: svc.hasTrack && svc.durationSec > 0 && !svc.isStream
            textFormat: Text.PlainText
            text: Model.formatTime(svc.positionSec) + " / " + Model.formatTime(svc.durationSec)
            color: root.mutedFg
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        PanelSlider {
          visible: svc.seekable
          width: parent.width
          bar: root.bar
          minimum: 0
          maximum: Math.max(1, svc.durationSec)
          step: 5
          value: svc.positionSec
          onReleased: function(val) { svc.seekAbsolute(val) }
        }
      }

      // ---- Transport Controls ----
      RowLayout {
        width: parent.width
        spacing: Style.space(4)

        Button {
          iconText: "󰒮"
          tooltipText: strings.t("action.prev")
          horizontalPadding: Style.space(8)
          verticalPadding: Style.space(5)
          onClicked: svc.prevTrack()
        }

        Button {
          iconText: svc.isPlaying ? "󰏤" : "󰐊"
          tooltipText: svc.isPlaying ? strings.t("action.pause") : strings.t("action.play")
          selected: svc.isPlaying
          bordered: true
          horizontalPadding: Style.space(12)
          verticalPadding: Style.space(5)
          onClicked: svc.togglePlayPause()
        }

        Button {
          iconText: "󰒭"
          tooltipText: strings.t("action.next")
          horizontalPadding: Style.space(8)
          verticalPadding: Style.space(5)
          onClicked: svc.nextTrack()
        }

        Button {
          iconText: "󰓛"
          tooltipText: strings.t("action.stop")
          horizontalPadding: Style.space(8)
          verticalPadding: Style.space(5)
          onClicked: svc.stopPlayback()
        }

        Item { Layout.fillWidth: true }

        Button {
          iconText: "󰒟"
          tooltipText: strings.t("action.shuffle")
          selected: svc.shuffle
          horizontalPadding: Style.space(7)
          verticalPadding: Style.space(5)
          onClicked: svc.toggleShuffle()
        }

        Button {
          iconText: svc.repeatMode === "One" ? "󰑘" : "󰑖"
          tooltipText: strings.t("action.repeat").arg(svc.repeatMode)
          selected: svc.repeatMode !== "Off"
          horizontalPadding: Style.space(7)
          verticalPadding: Style.space(5)
          onClicked: svc.cycleRepeat()
        }

        Button {
          visible: svc.hasTrack
          iconText: svc.bookmarked ? "󰋑" : "󰋕"
          tooltipText: strings.t("action.favorite")
          selected: svc.bookmarked
          horizontalPadding: Style.space(7)
          verticalPadding: Style.space(5)
          onClicked: svc.toggleCurrentFavorite()
        }
      }

      // ---- Volume Row ----
      RowLayout {
        width: parent.width
        spacing: Style.space(8)

        Text {
          textFormat: Text.PlainText
          text: svc.volumeDb <= Model.VOL_MIN_DB ? "󰖁" : "󰕾"
          color: root.mutedFg
          font.family: root.fontFamily
          font.pixelSize: Style.font.icon
        }

        PanelSlider {
          Layout.fillWidth: true
          bar: root.bar
          minimum: 0
          maximum: 1
          step: 0.05
          value: Model.dbToSlider(svc.volumeDb)
          onReleased: function(val) { svc.setVolumeDb(Model.sliderToDb(val)) }
          onRightClicked: svc.setVolumeDb(0)
        }

        Text {
          Layout.preferredWidth: Style.space(42)
          horizontalAlignment: Text.AlignRight
          textFormat: Text.PlainText
          text: Math.round(svc.volumeDb) + " dB"
          color: root.mutedFg
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }

      PanelSeparator { width: parent.width }

      // ---- Provider Switcher Tabs ----
      ButtonGroup {
        id: providerTabs
        width: parent.width
        spacing: Style.space(4)
        fontSize: Style.font.caption
        value: svc.activeTab
        options: [
          { value: "radio", label: strings.t("tab.radio"), icon: "󰐹" },
          { value: "spotify", label: strings.t("tab.spotify"), icon: "󰓇" },
          { value: "ytmusic", label: strings.t("tab.ytmusic"), icon: "󰗃" },
          { value: "queue", label: strings.t("tab.queue"), icon: "󰐑" }
        ]
        onChanged: function(val) {
          searchInput.text = ""
          svc.selectTab(val)
        }
      }

      // ---- Search Bar + Refresh ----
      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        TextField {
          id: searchInput
          Layout.fillWidth: true
          placeholderText: {
            if (svc.activeTab === "spotify") return strings.t("search.spotify")
            if (svc.activeTab === "ytmusic") return strings.t("search.ytmusic")
            if (svc.activeTab === "queue") return strings.t("search.queue")
            return strings.t("search.radio")
          }
          onAccepted: svc.runSearch(text)
          onTextChanged: {
            if (svc.activeTab === "queue") svc.runSearch(text)
          }
          Keys.onEscapePressed: root.close()
        }

        Button {
          visible: searchInput.text.length > 0 || svc.inSearchMode
          iconText: "󰅖"
          tooltipText: strings.t("action.clear")
          horizontalPadding: Style.space(7)
          verticalPadding: Style.space(5)
          onClicked: {
            searchInput.text = ""
            svc.runSearch("")
          }
        }

        Button {
          iconText: "󰑐"
          tooltipText: strings.t("action.refresh")
          horizontalPadding: Style.space(7)
          verticalPadding: Style.space(5)
          onClicked: svc.refreshActive()
        }
      }

      // ---- Quick Radio Discovery Chips ----
      Flow {
        visible: svc.activeTab === "radio" && svc.drillPlaylistId === ""
        width: parent.width
        spacing: Style.space(4)

        Repeater {
          model: root.radioPresetsList

          delegate: Button {
            required property var modelData
            text: modelData.label
            fontSize: Style.font.caption
            selected: svc.activeRadioPreset === modelData.id && (!svc.inSearchMode || svc.searchQuery.toLowerCase() === modelData.id)
            horizontalPadding: Style.space(8)
            verticalPadding: Style.space(3)
            onClicked: {
              searchInput.text = modelData.id === "all" ? "" : modelData.label
              svc.selectRadioPreset(modelData.id)
            }
          }
        }
      }

      // ---- Drill-down Header ----
      RowLayout {
        visible: svc.drillPlaylistId.length > 0
        width: parent.width
        spacing: Style.space(6)

        Button {
          iconText: "󰁍"
          text: strings.t("action.back")
          fontSize: Style.font.caption
          horizontalPadding: Style.space(7)
          verticalPadding: Style.space(4)
          onClicked: svc.goBack()
        }

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: svc.drillPlaylistName
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          elide: Text.ElideRight
        }

        Button {
          iconText: "󰐊"
          text: strings.t("action.playAll")
          fontSize: Style.font.caption
          bordered: true
          horizontalPadding: Style.space(8)
          verticalPadding: Style.space(4)
          onClicked: svc.playDrilledPlaylist()
        }
      }

      // ---- Browse / Search Results List ----
      Item {
        width: parent.width
        height: Style.space(260)

        ListView {
          id: resultsList
          anchors.fill: parent
          clip: true
          spacing: Style.space(2)
          model: svc.browseItems
          boundsBehavior: Flickable.StopAtBounds
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

          delegate: BorderSurface {
            id: rowItem
            required property var modelData
            required property int index

            readonly property bool isHovered: rowMouse.containsMouse
            readonly property bool isCurrent: modelData.active === true || (modelData.id && modelData.id === svc.trackPath)

            width: resultsList.width
            height: Style.space(38)
            radius: Style.cornerRadius
            color: isCurrent
              ? Style.selectedFillFor(root.foreground, root.accentColor)
              : (isHovered ? Style.controlFill(false, true, root.foreground, root.accentColor) : "transparent")
            borderSpec: isCurrent
              ? Border.controlSpec("selected", root.foreground, root.accentColor)
              : Border.flat("transparent", 0)

            MouseArea {
              id: rowMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (modelData.kind === "playlist") svc.openPlaylist(modelData)
                else svc.playItem(modelData)
              }
            }

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: Style.space(8)
              anchors.rightMargin: Style.space(6)
              spacing: Style.space(8)

              Text {
                textFormat: Text.PlainText
                text: {
                  if (modelData.kind === "album") return "󰀥"
                  if (modelData.kind === "radioStation") return "󰐹"
                  if (modelData.kind === "playlist") return modelData.provider === "radio" ? "󰐹" : "󰐑"
                  return isCurrent && svc.isPlaying ? "󰐊" : "󰎇"
                }
                color: isCurrent ? root.accentColor : root.mutedFg
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }

              Column {
                Layout.fillWidth: true
                spacing: Style.space(1)

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: modelData.title
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: isCurrent
                  elide: Text.ElideRight
                }

                Text {
                  width: parent.width
                  visible: subtitleText.length > 0
                  readonly property string subtitleText: {
                    if (modelData.subtitle && modelData.subtitle.length > 0) {
                      if (modelData.trackCount > 0) {
                        return modelData.subtitle + " · " + strings.tn("item.tracks", modelData.trackCount).arg(Commons.I18n.formatNumber(modelData.trackCount))
                      }
                      return modelData.subtitle
                    }
                    if (modelData.trackCount > 0) {
                      return strings.tn("item.tracks", modelData.trackCount).arg(Commons.I18n.formatNumber(modelData.trackCount))
                    }
                    if (modelData.kind === "album") return strings.t("item.album")
                    return ""
                  }
                  textFormat: Text.PlainText
                  text: subtitleText
                  color: root.mutedFg
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                }
              }

              Button {
                visible: modelData.kind === "playlist"
                iconText: "󰐊"
                tooltipText: strings.t("action.play")
                horizontalPadding: Style.space(6)
                verticalPadding: Style.space(3)
                onClicked: svc.playItem(modelData)
              }

              Button {
                visible: modelData.favoritable === true || (modelData.provider === "radio" && modelData.kind === "track")
                iconText: modelData.bookmarked ? "󰋑" : "󰋕"
                tooltipText: strings.t("action.favorite")
                selected: modelData.bookmarked === true
                horizontalPadding: Style.space(6)
                verticalPadding: Style.space(3)
                onClicked: svc.toggleItemFavorite(modelData)
              }
            }
          }
        }

        Text {
          anchors.centerIn: parent
          width: parent.width - Style.space(16)
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          visible: svc.busyLoading || svc.browseItems.length === 0
          textFormat: Text.PlainText
          text: {
            if (svc.busyLoading) return svc.inSearchMode ? strings.t("status.searching") : strings.t("status.loading")
            if (svc.activeTab === "queue") return strings.t("status.emptyQueue")
            return strings.t("status.empty")
          }
          color: root.mutedFg
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }
      }

      // ---- Error Footer ----
      Text {
        visible: svc.errorMessage.length > 0
        width: parent.width
        textFormat: Text.PlainText
        text: svc.errorMessage
        color: Commons.Color.urgent
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        wrapMode: Text.WordWrap
      }
    }
  }
}
