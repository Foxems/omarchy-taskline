import QtQuick
import QtQuick.Controls as Controls
import qs.Commons

// A scrolling area that keeps the keyboard-focused control in view.
Flickable {
  id: pane
  property bool arrows: true
  readonly property Item focused: Window.activeFocusItem
  contentWidth: width
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  Controls.ScrollBar.vertical: Controls.ScrollBar { width: Style.space(6) }
  onFocusedChanged: Qt.callLater(reveal)
  function scroll(delta) {
    contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY + delta))
  }
  function reveal() {
    let item = focused
    while (item && item !== contentItem) item = item.parent
    if (!item) return
    const top = focused.mapToItem(contentItem, 0, 0).y
    const bottom = top + focused.height
    // Taller items are containers, and lining one up would only cause a jump.
    if (focused.height > height) return
    if (top < contentY) scroll(top - contentY)
    else if (bottom > contentY + height) scroll(bottom - contentY - height)
  }
  Keys.enabled: arrows
  Keys.onDownPressed: scroll(Style.space(48))
  Keys.onUpPressed: scroll(-Style.space(48))
  Keys.onPressed: event => {
    if (event.key === Qt.Key_PageDown) scroll(height * 0.9)
    else if (event.key === Qt.Key_PageUp) scroll(-height * 0.9)
    else return
    event.accepted = true
  }
}
