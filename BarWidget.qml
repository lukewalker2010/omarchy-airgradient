import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "lgw.airgradient"

  readonly property var panel: panelLoader.item

  readonly property bool opened: panel ? panel.opened === true : false
  readonly property bool popoutSwitchClosing: panel ? panel.popoutSwitchClosing === true : false

  readonly property bool hasData: panel ? panel.showPill : false
  readonly property bool hasSegments: panel ? panel.barSegments.length > 0 : false

  function open() {
    if (panel) panel.open()
  }

  function close() {
    if (panel) panel.close()
  }

  function toggle() {
    if (panel) panel.toggle()
  }

  function closeForPopoutSwitch() {
    if (panel) panel.closeForPopoutSwitch()
  }

  function refresh() {
    if (panel) panel.refresh()
  }

  function injectPanel() {
    if (!panel) return
    panel.bar = root.bar
    panel.settings = root.settings
    panel.anchorItem = button
    panel.hostWidget = root
  }

  visible: hasData
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    hasVisualContent: root.hasData
    labelVisible: false
    tooltipText: panel ? panel.tooltipText : ""

    implicitWidth: root.vertical ? root.barSize : content.implicitWidth + Style.spaceReal(20)
    implicitHeight: root.vertical ? content.implicitHeight + Style.spaceReal(12) : root.barSize

    onPressed: function(buttonCode) {
      if (!root.bar) return
      if (buttonCode === Qt.MiddleButton) root.refresh()
      else if (buttonCode === Qt.RightButton) {
        if (panel) panel.openDashboard()
      } else root.toggle()
    }

    Row {
      id: content
      anchors.centerIn: parent
      spacing: Style.spaceReal(8)
      visible: !root.vertical

      // Multi-metric readout: PM2.5, CO₂, temperature, humidity.
      Row {
        id: segmentsRow
        visible: root.hasSegments
        spacing: Style.spaceReal(9)

        Repeater {
          model: panel ? panel.barSegments : []

          delegate: Row {
            required property var modelData
            spacing: Style.spaceReal(4)

            Rectangle {
              visible: modelData.color !== ""
              width: Math.max(4, Style.spaceReal(6))
              height: width
              radius: width / 2
              anchors.verticalCenter: parent.verticalCenter
              color: modelData.color
            }

            Text {
              visible: modelData.label !== ""
              text: modelData.label
              color: root.bar ? Qt.darker(root.bar.barForeground, 1.3) : Color.foreground
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
            }

            Text {
              text: modelData.value
              color: root.bar ? root.bar.barForeground : Color.foreground
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }
        }
      }

      // Placeholder until the first reading arrives.
      Row {
        visible: root.hasData && !root.hasSegments
        spacing: Style.spaceReal(5)

        Rectangle {
          width: Math.max(5, Style.spaceReal(7))
          height: width
          radius: width / 2
          anchors.verticalCenter: parent.verticalCenter
          color: root.bar ? root.bar.barForeground : Color.foreground
        }

        Text {
          text: "—"
          color: root.bar ? root.bar.barForeground : Color.foreground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
    }

    // Compact vertical-bar form: a single status dot tinted by the worst
    // exposure metric, no text.
    Rectangle {
      visible: root.vertical && root.hasData
      width: Math.max(6, Style.spaceReal(8))
      height: width
      radius: width / 2
      anchors.centerIn: parent
      color: panel && panel.overallColor !== ""
        ? panel.overallColor
        : (root.bar ? root.bar.barForeground : Color.foreground)
    }
  }
}