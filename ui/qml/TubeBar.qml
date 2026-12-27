pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: tube

    required property Theme theme
    property real inputRatio: 0
    property real outputRatio: 0
    property real thickness: 7

    implicitWidth: 100
    implicitHeight: thickness + 6

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: tube.thickness
        radius: height / 2
        color: tube.theme.tint(tube.theme.ink, 0.78)
        border.color: tube.theme.tint(tube.theme.accent, 0.27)
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width

        Repeater {
            model: [
                { ratio: tube.inputRatio, color: tube.theme.accent, shade: "#7731ed" },
                { ratio: tube.outputRatio, color: tube.theme.output, shade: "#e72a5d" }
            ]

            Item {
                id: segment

                required property var modelData

                width: tube.width * Math.min(1, Math.max(0, modelData.ratio))
                height: tube.thickness
                visible: width > 0

                Behavior on width {
                    enabled: !tube.theme.reducedMotion
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                Rectangle {
                    x: -1
                    y: -2
                    width: segment.width + 2
                    height: segment.height + 4
                    radius: height / 2
                    color: tube.theme.tint(Qt.color(segment.modelData.color), 0.23)
                }

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2

                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: segment.modelData.shade }
                        GradientStop { position: 0.75; color: segment.modelData.color }
                        GradientStop { position: 1; color: Qt.lighter(Qt.color(segment.modelData.color), 1.30) }
                    }

                    Rectangle {
                        x: Math.min(3, parent.width / 3)
                        y: 1
                        width: Math.max(0, parent.width - x * 2)
                        height: 1
                        radius: 1
                        color: Qt.rgba(1, 1, 1, 0.46)
                    }
                }
            }
        }
    }
}
