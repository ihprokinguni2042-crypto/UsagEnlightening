// SPDX-License-Identifier: GPL-3.0-only
.pragma library

function metric() {
    return { value: 0, known: false, partial: false }
}

function add(counter, value) {
    if (value === null || value === undefined) {
        counter.partial = true
        return
    }
    if (!Number.isSafeInteger(value) || value < 0 || !Number.isSafeInteger(counter.value + value))
        throw Error("Invalid count")
    counter.value += value
    counter.known = true
}

function display(counter, compact) {
    if (!counter.known) return "—"
    const n = counter.value
    const text = compact && n >= 1e6 ? (n / 1e6).toFixed(1) + "M"
               : compact && n >= 1e3 ? (n / 1e3).toFixed(1) + "k"
               : String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ",")
    return (counter.partial ? "≥" : "") + text
}

function summarize(rows, group) {
    if (!Array.isArray(rows)) throw Error("Invalid report")
    let latest = ""
    for (const row of rows) {
        if (typeof row.period !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(row.period))
            throw Error("Invalid date")
        if (row.period > latest) latest = row.period
    }
    const total = metric(), input = metric(), output = metric()
    const groups = new Map()
    for (const row of rows) {
        if (row.period !== latest) continue
        const name = String(row[group] || "Unknown")
        if (!groups.has(name)) groups.set(name, metric())
        add(input, row.input)
        add(output, row.output)
        for (const value of [row.input, row.output]) {
            add(total, value)
            add(groups.get(name), value)
        }
    }
    const items = []
    groups.forEach((count, name) => items.push({
        name: name, label: display(count, false),
        share: total.value > 0 ? count.value / total.value : 0
    }))
    items.sort((a, b) => b.share - a.share || a.name.localeCompare(b.name))
    return { date: latest, total: display(total, false), compact: display(total, true),
             input: display(input, false), output: display(output, false),
             share: total.value > 0 ? input.value / total.value : 0,
             outputShare: total.value > 0 ? output.value / total.value : 0,
             items: items }
}
