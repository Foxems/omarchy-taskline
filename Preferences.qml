import QtQuick
import QtCore
import qs.Commons

QtObject {
  id: prefs
  property bool icons: true
  property bool apps: false
  property bool mine: false
  property string sort: "cpu"
  property bool descending: true
  property int seconds: 60
  property int interval: 2
  property string order: defaults
  property string sizes: "{}"
  property bool ready: false
  readonly property Settings storage: Settings {
    id: stored
    location: StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/foxems.taskline.ini"
  }
  readonly property string defaults: "cpu,rss,workspace,pid,io"
  readonly property var fields: ["cpu","rss","workspace","pid","io","user","command","parent","nice","state","threads","age","gpu","vram","rx","tx"]
  readonly property var labels: ({rss:"memory",io:"diskIO",pid:"PID",vram:"VRAM",rx:"receive",tx:"send"})
  readonly property var columns: order.split(",").filter((k,i,a) => fields.includes(k) && a.indexOf(k) === i)
  readonly property var widths: {
    try { return JSON.parse(sizes) || {} } catch (_) { return {} }
  }
  function save(key, value) {
    if (ready) stored.setValue(key, value)
  }
  function flag(key, fallback) {
    const value = stored.value(key, fallback)
    if (typeof value === "boolean") return value
    if (typeof value === "string") {
      const normalized = value.trim().toLowerCase()
      if (normalized === "true" || normalized === "1") return true
      if (normalized === "false" || normalized === "0") return false
    }
    return fallback
  }
  function whole(key, fallback) {
    const value = stored.value(key, fallback)
    if (typeof value === "number" && Number.isFinite(value)) return Math.trunc(value)
    if (typeof value === "string" && value.trim() !== "") {
      const parsed = Number(value)
      if (Number.isFinite(parsed)) return Math.trunc(parsed)
    }
    return fallback
  }
  function text(key, fallback) {
    const value = stored.value(key, fallback)
    return value === undefined || value === null ? fallback : String(value)
  }
  function resetKey(key, value) {
    if (prefs[key] === value) save(key, value)
    else prefs[key] = value
  }
  onIconsChanged: save("icons", icons)
  onAppsChanged: save("apps", apps)
  onMineChanged: save("mine", mine)
  onSortChanged: save("sort", sort)
  onDescendingChanged: save("descending", descending)
  onSecondsChanged: save("seconds", seconds)
  onIntervalChanged: save("interval", interval)
  onOrderChanged: save("order", order)
  onSizesChanged: save("sizes", sizes)
  Component.onCompleted: {
    icons = flag("icons", icons)
    apps = flag("apps", apps)
    mine = flag("mine", mine)
    sort = text("sort", sort)
    descending = flag("descending", descending)
    seconds = whole("seconds", seconds)
    interval = whole("interval", interval)
    order = text("order", order)
    sizes = text("sizes", sizes)
    ready = true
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
    resetKey("order", defaults)
    resetKey("sizes", "{}")
    resetKey("sort", "cpu")
    resetKey("descending", true)
  }
  function reset() {
    resetColumns()
    resetKey("icons", true)
    resetKey("apps", false)
    resetKey("mine", false)
    resetKey("seconds", 60)
    resetKey("interval", 2)
  }
}
