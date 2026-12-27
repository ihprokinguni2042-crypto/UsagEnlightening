// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Support
import "Usage.js" as Usage

PlasmoidItem {
    id: root
    property string period: "day"
    property string grouping: "harness"
    property string pending: ""
    property string problem: ""
    property var samples: []
    readonly property var summary: Usage.summarize(samples, grouping)
    readonly property string launcher: '"$HOME/.local/libexec/usagenlightening/UsagEnlightening"'
    readonly property string backend: '"$HOME/.local/libexec/usagenlightening/usagenlightening"'
    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: Plasmoid.formFactor === PlasmaCore.Types.Planar ? fullRepresentation : compactRepresentation
    toolTipMainText: "UsagEnlightening"
    toolTipSubText: problem || qsTr("Latest %1 · %2 tokens · %3 UTC").arg(period).arg(summary.total).arg(summary.date || "—")
    function refresh(bucket) {
        if (pending || !["day", "week", "month"].includes(bucket)) return
        pending = bucket
        runner.connectSource(backend + " refresh " + bucket)
    }
    Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            if (sourceName === root.launcher) {
                if (data["exit code"] !== 0) root.problem = qsTr("Cannot open dashboard")
                return
            }
            const selection = root.pending
            root.pending = ""
            try {
                if (data["exit code"] !== 0) throw Error("CLI failed")
                const rows = JSON.parse(data.stdout).rows
                Usage.summarize(rows, root.grouping)
                root.samples = rows
                root.period = selection
                root.problem = ""
            } catch (error) {
                root.problem = qsTr("Refresh failed. Check the CLI and SQLite.")
            }
        }
    }
    Timer { interval: 300000; running: true; repeat: true; onTriggered: root.refresh(root.period) }
    Component.onCompleted: refresh("day")
    compactRepresentation: Island {
        Layout.preferredWidth: root.vertical ? 36 : 166
        Layout.minimumWidth: root.vertical ? 24 : 112
        Layout.preferredHeight: 36
        Layout.minimumHeight: 24
        stats: root.summary; busy: root.pending !== ""; failed: root.problem !== ""
        onClicked: root.expanded = !root.expanded
    }
    fullRepresentation: MeterPopup {
        Layout.preferredWidth: 418
        Layout.preferredHeight: 472
        Layout.minimumWidth: 340
        Layout.minimumHeight: 380
        stats: root.summary
        group: root.grouping
        period: root.period
        problem: root.problem
        busy: root.pending !== ""
        onRequested: bucket => root.refresh(bucket)
        onChangeGroup: name => root.grouping = name
        onDashboard: runner.connectSource(root.launcher)
    }
}
