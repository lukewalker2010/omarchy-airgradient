import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "lgw.airgradient"
  ipcTarget: "lgw.airgradient"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null

  function open() {
    root.controller.show()
    root.refresh()
  }

  function close() {
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.hostWidget || root, direction)
    return false
  }

  // ---- Settings (injected from the widget's shell.json entry)
  readonly property string apiToken: String(setting("apiToken", "") || "").replace(/^\s+|\s+$/g, "")
  readonly property string locationId: String(setting("locationId", "") || "").replace(/^\s+|\s+$/g, "")
  readonly property int refreshIntervalSec: Math.max(10, parseInt(setting("refreshIntervalSec", 60), 10) || 60)

  readonly property bool configured: apiToken !== "" && locationId !== ""

  // ---- Location picker -------------------------------------------------
  property var locationOptions: []
  property string locationError: ""

  // A change of location means the pill must stop showing the previous
  // location's reading until its own fetch lands.
  onLocationIdChanged: {
    root.reading = null
    Qt.callLater(root.refresh)
  }

  // ---- State
  property var reading: null
  property string lastError: ""
  property string lastUpdatedAt: ""
  property int failures: 0

  // ---- Derived display values
  readonly property string overallColor: reading ? Model.overallColor(reading, root.barForeground) : ""
  readonly property string overallCategory: reading ? Model.overallCategory(reading) : ""
  readonly property string locationName: reading ? Model.locationName(reading) : ""
  readonly property string deviceText: reading ? Model.deviceText(reading) : ""
  readonly property var barSegments: reading ? Model.barSegments(reading, root.barForeground) : []

  // Always visible once the widget is on the bar, so a freshly enabled plugin
  // is never invisible. The pill reads "—" until credentials are configured
  // and the first reading arrives; the tooltip and panel explain the setup.
  readonly property bool showPill: true

  readonly property string heroMeta: {
    if (!configured) return "Set your API token and location ID in plugin settings"
    if (lastError !== "") return "Data unavailable · " + lastError
    if (!reading) return "Waiting for the first reading…"
    return (locationName !== "" ? locationName + " · " : "") + (overallCategory !== "" ? overallCategory : "Good")
  }

  readonly property string tooltipText: {
    if (!configured) return "AirGradient — configure an API token and location ID in plugin settings"
    if (lastError !== "") return "AirGradient — " + lastError
    if (!reading) return "AirGradient — waiting for data…"
    var parts = [
      ["PM2.5", "pm02"],
      ["CO₂", "rco2"],
      ["Temp", "atmp"],
      ["Humidity", "rhum"]
    ]
    var joined = []
    for (var i = 0; i < parts.length; i++) {
      var text = Model.fullText(reading, parts[i][1])
      if (text !== "") joined.push(parts[i][0] + " " + text)
    }
    return "AirGradient · " + joined.join(" · ") + (overallCategory !== "" ? " · " + overallCategory : "")
  }

  readonly property string updatedText: lastUpdatedAt !== ""
    ? "Updated " + lastUpdatedAt
    : "Not updated yet"

  // 3-column metric grid; the 20px accounts for the two inter-column gaps.
  readonly property real cellWidth: Math.floor((panel.width - Style.space(20)) / 3)

  readonly property string readingTimeText: {
    if (!reading || reading.timestamp === "") return ""
    var d = new Date(reading.timestamp)
    return isNaN(d.getTime()) ? reading.timestamp : Qt.formatDateTime(d, "ddd d MMM, HH:mm")
  }

  function refresh() {
    if (!configured) {
      lastError = "Set the API token and location ID in the plugin settings."
      return
    }
    root.fetchLocations()
    if (fetchProc.running) return
    fetchProc.command = [
      "bash", "-c",
      "read URL; curl -fsS --max-time 8 -K <(echo \"url = $URL\")"
    ]
    fetchProc.url =
      "https://api.airgradient.com/public/api/v1/locations/"
      + encodeURIComponent(locationId)
      + "/measures/current?token=" + encodeURIComponent(apiToken)
    fetchProc.running = true
  }

  // Pull the account's location list so the panel can offer a dropdown. The
  // bulk endpoint needs no location ID, only the API token.
  function fetchLocations() {
    if (apiToken === "" || locationsProc.running) return
    locationsProc.command = [
      "bash", "-c",
      "read URL; curl -fsS --max-time 8 -K <(echo \"url = $URL\")"
    ]
    locationsProc.url =
      "https://api.airgradient.com/public/api/v1/locations/measures/current?token="
      + encodeURIComponent(apiToken)
    locationsProc.running = true
  }

  function openDashboard() {
    Quickshell.execDetached(["omarchy-launch-browser", "https://app.airgradient.com/"])
    root.close()
  }

  // Poll on a schedule so the bar pill stays fresh even when the panel is
  // closed. The interval is read from settings and takes effect on change.
  Timer {
    id: refreshTimer
    interval: root.refreshIntervalSec * 1000
    running: root.configured
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Process {
    id: locationsProc
    property string url: ""
    stdinEnabled: true
    onStarted: { write(url + "\n"); url = "" }

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var raw = String(text || "").trim()
        if (!raw) return
        var parsed = Model.parseLocations(raw)
        if (!parsed) {
          root.locationError = "Could not read the location list."
          return
        }
        root.locationError = ""
        root.locationOptions = parsed
      }
    }

    stderr: StdioCollector {
      id: locationsErr
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode === 0) return
      root.locationError = "Location list unavailable."
    }
  }

  Process {
    id: fetchProc
    property string url: ""
    stdinEnabled: true
    onStarted: { write(url + "\n"); url = "" }

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var raw = String(text || "").trim()
        if (!raw) return
        var parsed = Model.parseReading(raw)
        if (!parsed) {
          root.lastError = "Unrecognized AirGradient response."
          root.failures++
          return
        }
        root.reading = parsed
        root.lastError = ""
        root.failures = 0
        root.lastUpdatedAt = Qt.formatDateTime(new Date(), "HH:mm:ss")
      }
    }

    stderr: StdioCollector {
      id: fetchErr
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode === 0) return
      var detail = String(fetchErr.text || "").replace(/\s+/g, " ").replace(/^\s+|\s+$/g, "")
      root.lastError = detail !== "" ? detail : "Request failed (" + exitCode + ")"
      root.failures++
    }
  }

  IpcHandler {
    target: root.ipcTarget

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.hostWidget || root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(440))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
          id: column
          width: panel.width
          spacing: Style.space(14)

          PanelHero {
            title: "AirGradient"
            meta: root.heroMeta
            foreground: root.barForeground
            fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
            iconComponent: Component {
              Text {
                text: "\uf0d43" // nf-md-air_filter
                color: root.overallColor !== "" ? root.overallColor : root.barForeground
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.display
              }
            }
          }

          Text {
            visible: root.lastError !== ""
            width: parent.width
            text: root.lastError
            color: root.barForeground
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }

          Grid {
            width: parent.width
            columns: 3
            columnSpacing: Style.space(10)
            rowSpacing: Style.space(10)

            Repeater {
              model: Model.metricList()

              delegate: BorderSurface {
                required property string modelData
                readonly property string metric: modelData
                readonly property string cardValue: Model.valueText(root.reading, metric)
                readonly property string cardUnit: Model.metricUnit(metric)
                readonly property string cardColor: Model.aqiColor(root.reading, metric, root.barForeground)
                readonly property string cardCategory: Model.category(root.reading, metric)

                width: root.cellWidth
                height: Style.space(64)
                color: "transparent"
                borderSpec: Border.controlSpec("normal", root.barForeground, Color.accent)
                radius: Style.cornerRadius

                Column {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.leftMargin: Style.space(10)
                  anchors.rightMargin: Style.space(10)
                  spacing: Style.space(2)

                  Text {
                    width: parent.width
                    text: Model.metricLabel(metric).toUpperCase()
                    color: Qt.darker(root.barForeground, 1.5)
                    font.family: root.bar ? root.bar.fontFamily : Style.font.family
                    font.pixelSize: Style.font.caption
                    font.bold: true
                    elide: Text.ElideRight
                  }

                  Row {
                    height: valueText.implicitHeight
                    spacing: Style.space(4)

                    Rectangle {
                      width: Math.max(5, Style.spaceReal(6))
                      height: width
                      radius: width / 2
                      anchors.verticalCenter: parent.verticalCenter
                      color: cardColor
                      visible: cardColor !== ""
                    }

                    Text {
                      id: valueText
                      text: cardValue !== "" ? cardValue : "—"
                      color: root.barForeground
                      font.family: root.bar ? root.bar.fontFamily : Style.font.family
                      font.pixelSize: Style.font.title
                      font.bold: true
                    }

                    Text {
                      visible: cardUnit !== ""
                      text: cardUnit
                      color: Qt.darker(root.barForeground, 1.5)
                      font.family: root.bar ? root.bar.fontFamily : Style.font.family
                      font.pixelSize: Style.font.caption
                      anchors.baseline: valueText.baseline
                    }
                  }

                  Text {
                    width: parent.width
                    visible: cardCategory !== ""
                    text: cardCategory
                    color: cardColor !== "" ? cardColor : Qt.darker(root.barForeground, 1.5)
                    font.family: root.bar ? root.bar.fontFamily : Style.font.family
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideRight
                  }
                }
              }
            }
          }

          Row {
            width: parent.width
            visible: root.configured

            Dropdown {
              width: parent.width
              label: "LOCATION"
              value: root.locationId
              options: root.locationOptions
              foreground: root.barForeground
              accent: Color.accent
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
              onChanged: function(v) {
                if (v === root.locationId) return
                Quickshell.execDetached([
                  "omarchy-shell", "shell", "setBarWidget",
                  "lgw.airgradient", "locationId", JSON.stringify(v), "{}"
                ])
              }
            }
          }

          PanelSeparator {
            foreground: root.barForeground
          }

          Row {
            width: parent.width
            spacing: Style.space(12)

            Column {
              width: parent.width - actionsRow.width - Style.space(12)
              spacing: Style.space(2)

              Text {
                width: parent.width
                text: root.updatedText + (root.readingTimeText !== "" ? " · sensor " + root.readingTimeText : "")
                color: Qt.darker(root.barForeground, 1.5)
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.caption
                wrapMode: Text.Wrap
              }

              Text {
                width: parent.width
                visible: root.deviceText !== ""
                text: root.deviceText
                color: Qt.darker(root.barForeground, 1.7)
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
              }
            }

            Row {
              id: actionsRow
              spacing: Style.space(6)

              Button {
                text: "\uf021" // nf-fa-refresh
                tooltipText: "Refresh now"
                bordered: true
                foreground: root.barForeground
                fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
                fontSize: Style.font.caption
                onClicked: root.refresh()
              }

              Button {
                text: "Open dashboard"
                tooltipText: "Open app.airgradient.com"
                bordered: true
                foreground: root.barForeground
                fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
                fontSize: Style.font.caption
                onClicked: root.openDashboard()
              }
            }
          }
        }
      }
    }
  }
}