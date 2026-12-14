function percent(n, value) {
  if (value == null) return "—"
  if (value > 0 && value < 0.01) return "<" + n(0.01, 2) + "%"
  return n(value, value > 0 && value < 1 ? 2 : 1) + "%"
}

function size(n, value) {
  if (value == null) return "—"
  const units = ["B", "KiB", "MiB", "GiB", "TiB"]
  let unit = 0
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024
    unit++
  }
  return n(value, unit && value < 100 ? 1 : 0) + " " + units[unit]
}

function rate(n, value) {
  return value == null ? "—" : size(n, value) + "/s"
}

function temperature(n, value, suffix = "") {
  return value == null ? "" : n(value, 0) + " °C" + suffix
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
