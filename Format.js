// Daybook's category colors, with stronger contrast on light popup surfaces.
function metric(key, background, accent) {
  const light = background.r * .299 + background.g * .587 + background.b * .114 > .55
  const colors = light
    ? {cpu:"#255dac", memory:"#24704d", gpu:"#7644ad", disk:"#a34512", network:"#00717a", battery:"#79600f"}
    : {cpu:"#75aaff", memory:"#69c893", gpu:"#bd9bf3", disk:"#f2995b", network:"#60c5d2", battery:"#e5bc5e"}
  return colors[key] || accent
}

function percent(n, value) {
  if (!Number.isFinite(value)) return "—"
  if (value > 0 && value < 0.01) return "<" + n(0.01, 2) + "%"
  return n(value, value > 0 && value < 0.995 ? 2 : 1) + "%"
}

function size(n, value) {
  if (value == null) return "—"
  const units = ["B", "KiB", "MiB", "GiB", "TiB"]
  let unit = 0
  // Step up before rounding would print 1024 of the smaller unit.
  while (value >= (unit ? 1023.5 : 1024) && unit < units.length - 1) {
    value /= 1024
    unit++
  }
  return n(value, unit && value < 99.95 ? 1 : 0) + " " + units[unit]
}

function rate(n, value) {
  return value == null ? "—" : size(n, value) + "/s"
}

function temperature(n, value, suffix = "") {
  return value == null ? "" : n(value, 0) + " °C" + suffix
}

function span(n, seconds) {
  const total = Math.round(seconds)
  const minutes = Math.floor(total / 60), rest = total % 60
  if (!minutes) return n(total) + " s"
  return n(minutes) + " min" + (rest ? " " + n(rest) + " s" : "")
}

function duration(n, seconds) {
  if (seconds == null) return "—"
  const days = Math.floor(seconds / 86400)
  const hours = Math.floor(seconds / 3600) % 24
  const minutes = Math.floor(seconds / 60) % 60
  if (days) return n(days) + "d " + n(hours) + "h"
  if (hours) return n(hours) + "h " + n(minutes) + "m"
  return n(minutes) + "m " + n(seconds % 60) + "s"
}
