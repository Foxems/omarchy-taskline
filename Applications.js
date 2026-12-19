function compareWorkspaces(a, b) {
  const numericA = /^-?\d+$/.test(a), numericB = /^-?\d+$/.test(b)
  if (numericA && numericB) return Number(a) - Number(b)
  if (numericA !== numericB) return numericA ? -1 : 1
  return a === b ? 0 : a < b ? -1 : 1
}

function workspaceNames(windows) {
  return Array.from(new Set(windows.map(w => w.workspace).filter(Boolean)))
    .sort(compareWorkspaces).join(", ")
}

function compareLists(left, right) {
  const a = left.split(", "), b = right.split(", ")
  for (let i = 0; i < Math.min(a.length, b.length); i++) {
    const delta = compareWorkspaces(a[i], b[i])
    if (delta) return delta
  }
  return a.length - b.length
}

// Index once per desktop catalog change, not once per visible row and sample.
function iconIndex(entries) {
  const icons = new Map()
  for (const entry of entries) {
    if (!entry.icon) continue
    const id = String(entry.id || "").toLowerCase()
    const command = String(entry.command?.[0] || "").split("/").pop()
    for (const name of [entry.id, entry.startupClass, command]) {
      if (!name || /^(env|flatpak|sh|bash|python3?|xdg-open|electron)$/i.test(name)) continue
      const key = name.toLowerCase()
      if (!icons.has(key) || key === id) icons.set(key,entry.icon)
    }
  }
  return icons
}

const aliases = new Map([["brave","brave-browser"],["steamwebhelper","steam"],
  ["firefox-bin","firefox"],["chrome","google-chrome"],["code","visual-studio-code"]])

function iconFor(icons, name) {
  const key = name.toLowerCase()
  return icons.get(key) || icons.get(aliases.get(key)) || ""
}

function group(rows, windows, expanded, matches, compare) {
  const byPid = new Map(rows.map(r => [r.pid, r]))
  const groups = new Map()
  for (const row of rows) {
    let owner = row
    // Stop at the nearest window, never cross users or a recycled parent PID.
    for (let depth = 0; owner && depth < 64 && !windows.has(owner.pid); depth++) {
      const parent = byPid.get(owner.parent)
      if (!parent || parent.uid !== owner.uid || parent.start > owner.start) {
        owner = null
        break
      }
      owner = parent
    }
    if (!owner || !windows.has(owner.pid)) continue
    const app = windows.get(owner.pid)[0]
    const key = owner.uid + ":" + (app.id || owner.pid)
    if (!groups.has(key)) groups.set(key, Object.assign({},owner,{
      group: key, allowed: false, members: [], windows: [],
      name: app.name || owner.name, icon: app.icon, threads: 0
    }))
    const group = groups.get(key)
    group.members.push(row)
    group.threads += row.threads
    if (row === owner) group.windows.push(...windows.get(row.pid))
  }
  const result = []
  for (const g of groups.values()) {
    if (!matches(g) && !g.members.some(matches)) continue
    for (const field of ["cpu", "rss", "io", "gpu", "vram", "rx", "tx"]) {
      let total = null
      for (const r of g.members)
        if (r[field] != null) total = (total || 0) + r[field]
      g[field] = total
    }
    g.workspace = workspaceNames(g.windows)
    result.push(g)
  }
  const flat = []
  for (const g of result.sort(compare)) {
    flat.push(g)
    if (expanded.includes(g.group))
      for (const member of g.members.sort(compare)) flat.push(Object.assign({},member,{child:true}))
  }
  return flat
}
