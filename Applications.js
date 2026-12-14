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
    g.workspace = Array.from(new Set(g.windows.map(w => w.workspace))).join(", ")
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
