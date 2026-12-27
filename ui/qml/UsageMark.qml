pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: mark

    required property Theme theme
    implicitWidth: 34
    implicitHeight: implicitWidth
    radius: width * 0.27
    color: theme.tint(theme.accent, 0.13)
    border.width: 1
    border.color: theme.tint(theme.accent, 0.22)

    Row {
        anchors.centerIn: parent
        spacing: mark.width * 0.065

        Repeater {
            model: [0.24, 0.38, 0.30, 0.54]

            Rectangle {
                required property real modelData
                width: mark.width * 0.078
                height: mark.height * modelData
                y: mark.height * 0.27 - height / 2
                radius: width / 2
                color: mark.theme.accent
            }
        }
    }
}
