import QtQuick
import QtCore
import qs.Commons

QtObject {
  id: prefs
  property alias icons: stored.icons
  property alias apps: stored.apps
  property alias mine: stored.mine
  property alias sort: stored.sort
  property alias descending: stored.descending
  property alias seconds: stored.seconds
  property alias interval: stored.interval
  property alias order: stored.order
  property alias sizes: stored.sizes
  readonly property Settings storage: Settings {
    id: stored
    location: StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/foxems.taskline.ini"
    property bool icons: true
    property bool apps: false
    property bool mine: false
    property string sort: "cpu"
    property bool descending: true
    property int seconds: 60
    property int interval: 2
    property string order: prefs.defaults
    property string sizes: "{}"
  }
  readonly property string defaults: "cpu,rss,workspace,pid,io"
  readonly property var fields: ["cpu","rss","workspace","pid","io","user","command","parent","nice","state","threads","age","gpu","vram","rx","tx"]
  readonly property var labels: ({rss:"memory",io:"diskIO",pid:"PID",vram:"VRAM",rx:"receive",tx:"send"})
  readonly property var columns: order.split(",").filter((k,i,a) => fields.includes(k) && a.indexOf(k) === i)
  readonly property var widths: {
    try { return JSON.parse(sizes) || {} } catch (_) { return {} }
  }
  function title(strings, key) {
    if (key === "parent") return "PPID"
    if (key === "pid" || key === "vram") return labels[key]
    return strings.t(labels[key] || key)
  }
  function widthFor(key) {
    const normal = ({cpu:90, gpu:90, pid:80, threads:90, command:360, parent:90, nice:80})[key] || 116
    return Style.space(bounded(key, Number(widths[key]) || normal))
  }
  function bounded(key, width) {
    return Math.max(64, Math.min(key === "command" ? 1600 : 480, width))
  }
  function resize(key, delta) {
    const next = Math.round((widthFor(key) + delta) / Style.space(100) * 100)
    sizes = JSON.stringify(Object.assign({}, widths, {[key]:bounded(key, next)}))
  }
  function change(key, direction) {
    const items = columns.slice()
    const index = items.indexOf(key)
    if (index >= 0) items.splice(index,1)
    if (index < 0) items.unshift(key)
    else if (direction) items.splice(index + direction,0,key)
    order = items.join(",")
  }
  function resetColumns() {
    order = defaults
    sizes = "{}"
    sort = "cpu"
    descending = true
  }
  function reset() {
    resetColumns()
    icons = true
    apps = mine = false
    seconds = 60
    interval = 2
  }
}
