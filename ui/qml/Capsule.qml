pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Window {
    id: capsule

    required property Theme theme
    required property var usage
    readonly property var daily: usage.daily
    width: 290
    height: 62
    minimumWidth: 290
    maximumWidth: 290
    minimumHeight: 62
    maximumHeight: 62
    visible: usage.capsuleVisible
    transientParent: null
    color: "transparent"
    title: "UsagEnlightening capsule"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    objectName: "capsuleWindow"

    onClosing: function(event) {
        event.accepted = false
        usage.capsuleVisible = false
    }

    Button {
        id: open

        anchors.fill: parent
        anchors.margins: 2
        padding: 10
        hoverEnabled: true
        Accessible.name: capsule.daily.isoDate
                         ? "Open quick usage. " + capsule.daily.date + ". " + capsule.daily.total + " reported tokens."
                         : "Open quick usage"
        onClicked: capsule.usage.toggleIsland(capsule)

        background: GlassWaves {
            theme: capsule.theme
            surfaceOpacity: capsule.usage.glassOpacity
            cornerRadius: height / 2
            intensity: open.hovered ? 1.25 : 1.0
            motionActive: capsule.visible

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: "transparent"
                border.width: open.visualFocus ? 2 : 1
                border.color: capsule.theme.tint(capsule.theme.accent, open.visualFocus || open.hovered ? 0.90 : 0.46)
            }
        }

        contentItem: RowLayout {
            spacing: 9

            UsageMark {
                theme: capsule.theme
                Layout.preferredWidth: 33
                Layout.preferredHeight: 33
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: capsule.daily.isoDate ? capsule.daily.total + " tokens" : "Local usage"
                    color: capsule.theme.text
                    elide: Text.ElideRight
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }

                Text {
                    Layout.fillWidth: true
                    text: capsule.daily.isoDate ? capsule.daily.date + " · UTC"
                          : capsule.usage.busy ? "Reading local usage…" : "No daily activity loaded"
                    color: capsule.theme.muted
                    elide: Text.ElideRight
                    font.pixelSize: 10
                }
            }

            Column {
                visible: !!capsule.daily.isoDate
                Layout.preferredWidth: 52
                spacing: -1

                TubeBar {
                    width: parent.width
                    thickness: 4
                    theme: capsule.theme
                    inputRatio: capsule.daily.capsuleInput
                }

                TubeBar {
                    width: parent.width
                    thickness: 4
                    theme: capsule.theme
                    outputRatio: capsule.daily.capsuleOutput
                }
            }

            Text {
                text: "⌄"
                color: capsule.theme.accent
                font.pixelSize: 21
            }
        }
    }

    DragHandler {
        target: null
        onActiveChanged: {
            if (active)
                capsule.usage.moveCapsule(capsule)
        }
    }

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }
}
