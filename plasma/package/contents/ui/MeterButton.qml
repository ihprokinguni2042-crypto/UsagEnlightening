// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as C
C.AbstractButton {
    id: control
    property bool selected: false
    implicitHeight: 30
    implicitWidth: caption.implicitWidth + 22
    hoverEnabled: true
    contentItem: Text {
        id: caption
        text: control.text
        textFormat: Text.PlainText
        font.pixelSize: 12
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: control.selected ? "#221129" : "#fff3ff"
    }
    background: Rectangle {
        radius: 13
        color: control.selected ? "#dab6ff" : control.hovered ? "#6faa6cae" : "#24d8afff"
        border.color: control.visualFocus ? "white" : "#26ffe3ff"
    }
}
