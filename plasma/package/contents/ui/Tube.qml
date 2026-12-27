// SPDX-License-Identifier: GPL-3.0-only
import QtQuick

Rectangle {
    id: rail
    property real fraction: 0
    property color startColor: "#9e67ff"
    property color endColor: "#fc6ebf"
    implicitHeight: 10
    radius: height / 2
    color: "#32c9a1e0"
    border.color: "#30f7dcff"
    Rectangle {
        width: Math.max(0, Math.min(1, rail.fraction)) * parent.width
        height: parent.height
        radius: rail.radius
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: rail.startColor }
            GradientStop { position: 1; color: rail.endColor }
        }
        Rectangle {
            visible: parent.width > 8
            x: 3
            y: 1
            width: Math.max(0, parent.width - 6)
            height: 1
            color: "#60ffffff"
        }
    }
}
