// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtTest
import "../package/contents/ui"
import "../package/contents/ui/Usage.js" as Usage

TestCase {
    name: "PanelMeter"
    width: 440; height: 540
    when: windowShown
    visible: true
    property var rows: [
        {period:"2026-02-01",harness:"codex",model:"alpha",input:60,output:40,cached:10},
        {period:"2026-02-02",harness:"gemini",model:"beta",input:10,output:10},
        {period:"2026-02-02",harness:"codex",model:"beta",input:80,output:null}
    ]
    property string group: "harness"
    property var summary: Usage.summarize(rows, group)
    MeterPopup {
        id: popup
        stats: parent.summary
        group: parent.group
        onChangeGroup: name => parent.group = name
    }
    Island {
        id: island
        y: 480; stats: parent.summary
        onClicked: popup.visible = !popup.visible
    }
    function test_counterSemantics() {
        compare(summary.total, "≥100")
        compare(summary.input, "90")
        compare(summary.output, "≥10")
        compare(summary.items[0].name, "codex")
        compare(summary.items[0].share, 0.8)
        compare(Usage.summarize([], "harness").total, "—")
        compare(Usage.summarize(rows, "model").items.length, 1)
        const invalid = rows.slice()
        invalid.push({period:"2026-02-02", input:-1})
        let caught = false
        try { Usage.summarize(invalid, "model") } catch (e) { caught = true }
        verify(caught)
    }
    function test_clickAndGroup() {
        verify(popup.visible)
        mouseClick(island)
        verify(!popup.visible)
        mouseClick(island)
        verify(popup.visible)
        popup.changeGroup("model")
        compare(popup.stats.items.length, 1)
        group = "harness"
        waitForRendering(popup)
        verify(grabImage(popup).width >= 400)
    }
}
