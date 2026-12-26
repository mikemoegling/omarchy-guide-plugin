import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The compass on the bar, and the panel it opens.
BarWidget {
  id: root
  moduleName: "mikemoegling.omarchy-guide"
  // Fills the bar's thickness, and is as long as the icon along it.
  implicitWidth: vertical ? barSize : button.implicitWidth
  implicitHeight: vertical ? button.implicitHeight : barSize

  property bool opened: false
  property bool popoutSwitchClosing: false

  function open() {
    guideData.refresh()
    opened = true
  }
  function close() { opened = false }
  function togglePanel() { opened ? close() : open() }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { root.popoutSwitchClosing = false })
  }

  Commons.Translations { id: catalogStrings; directory: Qt.resolvedUrl("i18n") }

  Guide { id: guideData }

  ShellIpc {
    target: "mikemoegling.omarchy-guide"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.togglePanel() }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰆌"
    tooltipText: catalogStrings.t(guideData.hasNews ? "tooltipNew" : "tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) root.togglePanel()
    }

    Rectangle {
      visible: guideData.hasNews
      width: Style.space(5)
      height: width
      radius: width / 2
      color: Commons.Color.accent
      x: parent.width / 2 + Style.space(4)
      y: parent.height / 2 - Style.space(8)
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent ? panel.loadedContent.searchField : null
    contentWidth: panel.fittedContentWidth(Style.space(guideData.view === "cards" ? 1180 : 880))
    contentHeight: panel.cappedContentHeight(Style.space(guideData.view === "cards" ? 780 : 580))

    content: GuidePanel {
      anchors.fill: parent
      guide: guideData
      strings: catalogStrings
      opened: root.opened
      onCloseRequested: root.close()
      onSwitchRequested: function(direction) {
        if (root.bar && typeof root.bar.switchPanelFrom === "function") root.bar.switchPanelFrom(root, direction)
      }
    }
  }
}
