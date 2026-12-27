pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: dashboard

    required property var usage
    readonly property bool compact: width < 800
    width: 1220
    height: 816
    minimumWidth: 620
    minimumHeight: 480
    visible: usage.startDashboard
    title: "UsagEnlightening"
    color: "transparent"
    background: GlassWaves {
        theme: colors
        surfaceOpacity: dashboard.usage.glassOpacity
        cornerRadius: 22
        motionActive: dashboard.visible && dashboard.visibility !== Window.Minimized
    }

    palette.window: colors.background
    palette.base: colors.recessed
    palette.button: colors.panel
    palette.text: colors.text
    palette.windowText: colors.text
    palette.buttonText: colors.text
    palette.highlight: colors.accent
    palette.highlightedText: colors.ink
    palette.placeholderText: colors.muted

    function showOverviewPage() {
        pages.currentIndex = 0
    }

    function showHistoryPage() {
        pages.currentIndex = 1
    }

    function showPreferencesPage() {
        pages.currentIndex = 2
    }

    function openCapsuleIsland() {
        usage.toggleIsland(capsule)
    }

    onClosing: function(event) {
        quickIsland.hide()
        if (usage.trayAvailable) {
            event.accepted = false
            hide()
        } else {
            usage.quit()
        }
    }

    Theme {
        id: colors
        accent: dashboard.usage.accent
        reducedMotion: dashboard.usage.reducedMotion
    }

    Connections {
        target: dashboard.usage

        function onDashboardRequested() {
            quickIsland.hide()
            if (!dashboard.visible || dashboard.visibility === Window.Minimized)
                dashboard.showNormal()
            dashboard.usage.activateWindow(dashboard)
        }

        function onIslandRequested(anchor) {
            if (quickIsland.visible) {
                quickIsland.hide()
            } else {
                dashboard.usage.positionIsland(quickIsland, anchor)
                quickIsland.show()
                dashboard.usage.activateWindow(quickIsland)
            }
        }
    }

    Shortcut {
        sequences: [StandardKey.Refresh]
        enabled: !dashboard.usage.busy
        onActivated: dashboard.usage.refresh()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: dashboard.compact ? 18 : 34
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 11

            UsageMark {
                theme: colors
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
            }

            Text {
                text: "UsagEnlightening"
                color: colors.text
                font.pixelSize: dashboard.compact ? 15 : 18
                font.weight: Font.Bold
            }

            Item { Layout.fillWidth: true }

            RowLayout {
                spacing: 4

                Repeater {
                    model: ["Overview", "History", "Settings"]

                    ActionButton {
                        required property string modelData
                        required property int index

                        theme: colors
                        quiet: pages.currentIndex !== index
                        emphasized: pages.currentIndex === index
                        text: modelData
                        onClicked: pages.currentIndex = index
                    }
                }
            }

            Item { Layout.fillWidth: true }

            ActionButton {
                theme: colors
                quiet: true
                text: dashboard.compact ? "⌁" : dashboard.usage.capsuleVisible ? "Hide capsule" : "Show capsule"
                Accessible.name: dashboard.usage.capsuleVisible ? "Hide capsule" : "Show capsule"
                ToolTip.visible: dashboard.compact && hovered
                ToolTip.delay: 320
                ToolTip.text: Accessible.name
                onClicked: dashboard.usage.capsuleVisible = !dashboard.usage.capsuleVisible
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: colors.border
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                implicitWidth: 6
                implicitHeight: 6
                radius: 3
                color: dashboard.usage.error ? colors.alert
                                            : dashboard.usage.busy ? colors.output : colors.accent
            }

            Text {
                Layout.fillWidth: true
                text: dashboard.usage.error || (dashboard.usage.busy ? "Reading local usage…"
                      : dashboard.usage.lastRefresh ? "Last refreshed " + dashboard.usage.lastRefresh
                      : "Local usage")
                color: dashboard.usage.error ? colors.alert : colors.muted
                font.pixelSize: 12
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                Accessible.role: Accessible.StaticText
            }

            PeriodSelector {
                visible: pages.currentIndex < 2
                theme: colors
                usage: dashboard.usage
            }

            ActionButton {
                theme: colors
                enabled: !dashboard.usage.busy
                text: dashboard.compact ? "↻" : "↻  Refresh"
                Accessible.name: "Refresh local usage"
                ToolTip.visible: dashboard.compact && hovered
                ToolTip.delay: 320
                ToolTip.text: "Refresh local usage"
                onClicked: dashboard.usage.refresh()
            }
        }

        StackLayout {
            id: pages
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: 0

            Overview {
                theme: colors
                usage: dashboard.usage
            }

            History {
                theme: colors
                usage: dashboard.usage
            }

            Preferences {
                theme: colors
                usage: dashboard.usage
            }
        }
    }

    Capsule {
        id: capsule
        theme: colors
        usage: dashboard.usage
    }

    Island {
        id: quickIsland
        theme: colors
        usage: dashboard.usage
    }
}
