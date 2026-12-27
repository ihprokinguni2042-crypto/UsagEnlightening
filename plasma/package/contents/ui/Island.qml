// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts

C.AbstractButton {
    id: island
    required property var stats
    property bool busy: false
    property bool failed: false
    implicitWidth: 166
    implicitHeight: 36
    Accessible.name: qsTr("Open usage summary. Reported tokens: %1").arg(stats.total)
    hoverEnabled: true
    padding: 0
    background: Item {
        Rectangle {
            anchors.centerIn: parent
            width: parent.width
            height: Math.min(parent.height, 36)
            radius: height / 2
            color: island.hovered ? "#e337194b" : "#ba1b0c26"
            border.color: island.visualFocus ? "white" : "#78d4a1ff"
        }
    }
    contentItem: RowLayout {
        spacing: 6
        Item { Layout.preferredWidth: 4 }
        Row {
            spacing: 2
            Layout.alignment: Qt.AlignVCenter
            Repeater {
                model: [7, 16, 11, 6]
                Rectangle {
                    required property int index
                    required property int modelData
                    y: (16 - height) / 2
                    width: 3; height: modelData; radius: 1.5
                    color: index < 2 ? "#c297ff" : "#ff779d"
                }
            }
        }
        ColumnLayout {
            visible: island.width > 85
            Layout.fillWidth: true
            spacing: 4
            Tube { Layout.fillWidth: true; implicitHeight: 5; fraction: island.stats.share }
            Tube {
                Layout.fillWidth: true; implicitHeight: 5; fraction: island.stats.outputShare
                startColor: "#f05b99"; endColor: "#ff886a"
            }
        }
        Text {
            visible: island.width > 112
            text: island.failed ? "!" : (!island.stats.date && island.busy ? "…" : island.stats.compact)
            font.pixelSize: 12; font.weight: Font.DemiBold
            color: "#fff6ff"
            Layout.maximumWidth: 62; elide: Text.ElideRight
        }
        Item { Layout.preferredWidth: 4 }
    }
}
