pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Window {
    id: island

    required property Theme theme
    required property var usage
    readonly property var report: usage.overview
    readonly property string period: ({ day: "day", week: "week", month: "month" })[usage.group]
    property bool hadFocus: false

    width: 420
    height: 460
    minimumWidth: 420
    maximumWidth: 420
    minimumHeight: 460
    maximumHeight: 460
    visible: false
    transientParent: null
    color: "transparent"
    title: "UsagEnlightening usage"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    objectName: "usageIslandWindow"

    onVisibleChanged: {
        if (!visible)
            hadFocus = false
    }

    onActiveChanged: {
        if (active)
            hadFocus = true
        else if (hadFocus)
            hide()
    }

    Shortcut {
        sequence: "Escape"
        onActivated: island.hide()
    }

    GlassWaves {
        anchors.fill: parent
        anchors.margins: 2
        theme: island.theme
        cornerRadius: 28
        surfaceOpacity: island.usage.glassOpacity
        intensity: 1.04
        motionActive: island.visible
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 21
        spacing: 9

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            UsageMark {
                theme: island.theme
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
            }

            Text {
                Layout.fillWidth: true
                text: "Local usage"
                color: island.theme.text
                font.pixelSize: 16
                font.weight: Font.Bold
                Accessible.role: Accessible.Heading
            }

            Text {
                text: island.report.isoDate ? island.report.date + " · UTC" : ""
                color: island.theme.muted
                font.pixelSize: 11
            }

            ActionButton {
                theme: island.theme
                quiet: true
                text: "×"
                font.pixelSize: 19
                Accessible.name: "Close quick usage"
                onClicked: island.hide()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    text: island.report.total
                    color: island.theme.text
                    font.pixelSize: 30
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                }

                Text {
                    text: "Tokens in latest " + island.period
                    color: island.theme.muted
                    font.pixelSize: 11
                }
            }

            PeriodSelector {
                theme: island.theme
                usage: island.usage
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: island.theme.border
        }

        ListView {
            id: harnessList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 7
            model: island.report.pairs
            ScrollBar.vertical: ScrollBar {}

            delegate: ColumnLayout {
                id: row

                required property var modelData
                width: harnessList.width - 8
                spacing: 1
                Accessible.role: Accessible.StaticText
                Accessible.name: modelData.harness + ", " + modelData.model
                                 + ", input " + modelData.input + ", output " + modelData.output

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: row.modelData.harness
                        textFormat: Text.PlainText
                        maximumLineCount: 1
                        elide: Text.ElideRight
                        Layout.maximumWidth: 126
                        color: island.theme.text
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.model
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: island.theme.muted
                        font.pixelSize: 11
                    }

                    Text {
                        text: row.modelData.count
                        color: island.theme.text
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                }

                TubeBar {
                    Layout.fillWidth: true
                    theme: island.theme
                    inputRatio: row.modelData.inputRatio
                    outputRatio: row.modelData.outputRatio
                }
            }

            Text {
                anchors.centerIn: parent
                visible: harnessList.count === 0
                text: island.usage.busy ? "Reading local usage…"
                                        : island.usage.ready ? "No activity found" : "Usage report unavailable"
                color: island.theme.muted
                font.pixelSize: 13
            }
        }

        Text {
            Layout.fillWidth: true
            text: island.usage.error || (island.usage.busy ? "Reading local usage…" : "")
            textFormat: Text.PlainText
            visible: text.length > 0
            color: island.usage.error ? island.theme.alert : island.theme.muted
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                implicitWidth: 6
                implicitHeight: 6
                radius: 3
                color: island.theme.accent
            }

            Text {
                text: "Input"
                color: island.theme.muted
                font.pixelSize: 11
            }

            Rectangle {
                implicitWidth: 6
                implicitHeight: 6
                radius: 3
                color: island.theme.output
            }

            Text {
                text: "Output"
                color: island.theme.muted
                font.pixelSize: 11
            }

            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ActionButton {
                Layout.fillWidth: true
                theme: island.theme
                enabled: !island.usage.busy
                text: "↻  Refresh"
                onClicked: island.usage.refresh()
            }

            ActionButton {
                Layout.fillWidth: true
                theme: island.theme
                emphasized: true
                text: "Open dashboard"
                onClicked: island.usage.showDashboard()
            }
        }
    }
}
