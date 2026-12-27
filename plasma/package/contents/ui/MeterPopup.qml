// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as C

Rectangle {
    id: panel
    required property var stats
    property string period: "day"
    property string group: "harness"
    property bool busy: false
    property string problem: ""
    signal requested(string period)
    signal changeGroup(string group)
    signal dashboard()
    implicitWidth: 418
    implicitHeight: 472
    radius: 24
    border.color: "#70edbaff"
    gradient: Gradient {
        GradientStop { position: 0; color: "#d2421759" }
        GradientStop { position: 0.42; color: "#d020102d" }
        GradientStop { position: 1; color: "#d4241124" }
    }
    Canvas {
        anchors.fill: parent
        onPaint: {
            const c = getContext("2d")
            c.reset()
            const light = c.createRadialGradient(width * 0.77, 90, 1, width * 0.77, 90, 160)
            light.addColorStop(0, "#8d284f")
            light.addColorStop(1, "transparent")
            c.globalAlpha = 0.66
            c.fillStyle = light
            c.fillRect(4, 24, width - 8, height - 48)
            c.lineWidth = 1
            for (let i = 0; i < 16; ++i) {
                c.beginPath()
                c.strokeStyle = i < 8 ? "#ff7eb2" : "#c490ff"
                c.globalAlpha = 0.10 + (i % 7) * 0.022
                c.moveTo(1, 128 + i * 1.7)
                c.bezierCurveTo(width * 0.37, 194, width * 0.64, 28 + i * 6, width - 1, 106 + i * 2)
                c.stroke()
            }
        }
    }
    component Caption: Text {
        color: "#ebd6ee"
        textFormat: Text.PlainText
        font.pixelSize: 12
        elide: Text.ElideRight
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 19
        spacing: 9
        RowLayout {
            spacing: 5
            Caption { text: "Usage"; color: "white"; font.pixelSize: 19; font.bold: true; Layout.fillWidth: true }
            Repeater {
                model: ["day", "week", "month"]
                MeterButton {
                    required property string modelData
                    text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                    selected: panel.period === modelData
                    enabled: !panel.busy
                    onClicked: panel.requested(modelData)
                }
            }
        }
        RowLayout {
            Text {
                text: panel.stats.total; color: "#fff7ff"
                font.pixelSize: 36; font.weight: Font.DemiBold
                fontSizeMode: Text.Fit; minimumPixelSize: 18
                Layout.fillWidth: true; Layout.preferredHeight: 46
            }
            Column {
                Caption { text: qsTr("Tokens · UTC"); color: "white" }
                Caption { text: panel.stats.date || qsTr("No sample") }
            }
        }
        RowLayout {
            spacing: 20
            Repeater {
                model: [qsTr("Input"), qsTr("Output")]
                ColumnLayout {
                    required property int index
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 6
                    Caption {
                        Layout.fillWidth: true
                        text: modelData + "   " + (parent.index ? panel.stats.output : panel.stats.input)
                        font.weight: Font.DemiBold; color: "white"
                    }
                    Tube {
                        Layout.fillWidth: true
                        fraction: parent.index ? panel.stats.outputShare : panel.stats.share
                        startColor: parent.index ? "#f15186" : "#9c65ff"
                        endColor: parent.index ? "#ff976e" : "#e494ff"
                    }
                }
            }
        }
        RowLayout {
            MeterButton { text: qsTr("Harness"); selected: panel.group === "harness"; onClicked: panel.changeGroup("harness") }
            MeterButton { text: qsTr("Model"); selected: panel.group === "model"; onClicked: panel.changeGroup("model") }
            Item { Layout.fillWidth: true }
            Caption { text: qsTr("Share of tokens") }
        }
        ListView {
            id: groups
            Layout.fillHeight: true
            Layout.fillWidth: true
            clip: true
            model: panel.stats.items
            spacing: 7
            C.ScrollBar.vertical: C.ScrollBar {}
            delegate: ColumnLayout {
                required property var modelData
                required property int index
                width: groups.width - 10
                spacing: 4
                RowLayout {
                    Caption {
                        Layout.fillWidth: true
                        text: parent.parent.modelData.name
                        color: "white"; font.pixelSize: 13
                    }
                    Caption { text: parent.parent.modelData.label }
                }
                Tube {
                    Layout.fillWidth: true
                    implicitHeight: 8
                    fraction: parent.modelData.share
                    startColor: ["#9063ff","#f9498f","#5f91ff","#e46b55"][parent.index % 4]
                    endColor: ["#daa2ff","#ff927a","#97deff","#ffbd87"][parent.index % 4]
                }
            }
            Caption {
                anchors.centerIn: parent
                visible: groups.count === 0
                text: panel.busy ? qsTr("Reading local counters…") : qsTr("No recorded usage in this report")
            }
        }
        Caption {
            Layout.fillWidth: true
            text: panel.problem || qsTr("Latest recorded period  ·  ≥ partial  ·  — unavailable")
            color: panel.problem ? "#ffb69b" : "#d7c0e0"
        }
        RowLayout {
            MeterButton { text: panel.busy ? qsTr("Refreshing…") : qsTr("Refresh"); enabled: !panel.busy; onClicked: panel.requested(panel.period) }
            Item { Layout.fillWidth: true }
            MeterButton { text: qsTr("Open dashboard  ↗"); selected: true; onClicked: panel.dashboard() }
        }
    }
}
