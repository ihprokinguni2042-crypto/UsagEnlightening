// SPDX-License-Identifier: GPL-3.0-only
// Render the production panel components against the desktop test fixture.
import QtQuick
import QtQuick.Controls
import "../package/contents/ui"
import "../package/contents/ui/Usage.js" as Usage

ApplicationWindow {
    id: preview
    width: 490; height: 590; visible: true
    color: "transparent"
    flags: Qt.FramelessWindowHint
    property var rows: []
    property string grouping: "harness"
    readonly property var sample: Usage.summarize(rows, grouping)
    Component.onCompleted: {
        const reader = new XMLHttpRequest()
        reader.onreadystatechange = function() {
            if (reader.readyState === XMLHttpRequest.DONE)
                preview.rows = JSON.parse(reader.responseText).rows
        }
        reader.open("GET", Qt.resolvedUrl("../../ui/tests/smoke.json"))
        reader.send()
    }
    MeterPopup {
        id: details
        anchors.horizontalCenter: parent.horizontalCenter
        y: 12
        stats: preview.sample
        group: preview.grouping
        onChangeGroup: name => preview.grouping = name
    }
    Island {
        id: button
        anchors.horizontalCenter: parent.horizontalCenter
        y: 506
        stats: preview.sample
        onClicked: details.visible = !details.visible
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        color: "#dc1d1027"
        width: caption.implicitWidth + 24; height: 26; radius: 13
        Text {
            id: caption
            anchors.centerIn: parent
            text: "PLASMA 6    /    PANEL PREVIEW    ·    TEST DATA"
            color: "#eacdf4"; font.pixelSize: 10; font.letterSpacing: 1
        }
    }
}
