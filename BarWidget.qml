pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui
import "." as Taskline

BarWidget {
  id: root
  moduleName: "foxems.taskline"
  implicitWidth: vertical ? barSize : button.implicitWidth
  implicitHeight: vertical ? button.implicitHeight : barSize
  property bool opened: false
  property bool full: false
  property string page: "processes"
  property bool popoutSwitchClosing: false
  readonly property bool locked: !!bar?.sessionLocked
  onLockedChanged: if (locked) close()

  function open() { show("processes") }
  function show(section) {
    if (locked) return
    page = section
    full = opened = true
  }
  function close() { opened = false }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(() => popoutSwitchClosing = false)
  }
  function togglePanel() { opened ? close() : open() }
  function showView(expanded) {
    if (locked) return
    if (opened && full === expanded) close()
    else { page = "processes"; full = expanded; opened = true }
  }

  Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }
  ShellIpc {
    target: "foxems.taskline"
    function embeddedVersion(): int { return 1 }
    function open(): void { root.bar.shell.summon(root.moduleName, "{}") }
  }
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰐰"
    fontSize: Style.font.heading
    tooltipText: catalog.t("tooltip")
    onPressed: mouseButton => root.showView(mouseButton === Qt.RightButton)
  }
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: loadedContent
    contentWidth: fittedContentWidth(Style.space(root.full ? 1060 : 370))
    contentHeight: fittedContentHeight(loadedContentHeight)
    onVisibleChanged: if (!visible && !open) contentRequested = false
    content: root.full ? manager : quick
  }
  Component {
    id: quick
    Taskline.QuickView {
      strings: catalog
      onExpand: section => root.show(section)
      onDismiss: root.close()
    }
  }
  Component {
    id: manager
    Taskline.Dashboard {
      startPage: root.page
      onDismiss: root.close()
    }
  }
}
