pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ScrollView {
    id: preferences

    required property Theme theme
    required property var usage
    readonly property var intervals: [
        { label: "Manual only", value: 0 },
        { label: "Every 30 seconds", value: 30 },
        { label: "Every minute", value: 60 },
        { label: "Every 2 minutes", value: 120 },
        { label: "Every 5 minutes", value: 300 },
        { label: "Every 15 minutes", value: 900 }
    ]

    clip: true
    contentWidth: availableWidth
    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

    ColumnLayout {
        width: preferences.availableWidth
        spacing: 14

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: collection.implicitHeight + 36
            radius: 12
            color: preferences.theme.panel
            border.color: preferences.theme.border

            ColumnLayout {
                id: collection
                anchors.fill: parent
                anchors.margins: 18
                spacing: 10

                Text {
                    text: "Local collection"
                    color: preferences.theme.text
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    Accessible.role: Accessible.Heading
                }

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        Layout.fillWidth: true
                        text: "Automatic refresh"
                        color: preferences.theme.text
                        font.pixelSize: 13
                    }

                    ComboBox {
                        id: interval
                        implicitWidth: 177
                        Accessible.name: "Automatic refresh interval"
                        palette.window: preferences.theme.background
                        palette.base: preferences.theme.recessed
                        palette.button: preferences.theme.recessed
                        palette.buttonText: preferences.theme.text
                        palette.text: preferences.theme.text
                        palette.highlight: preferences.theme.accent
                        palette.highlightedText: preferences.theme.ink
                        model: preferences.intervals
                        textRole: "label"
                        valueRole: "value"
                        currentIndex: preferences.intervals.findIndex(item => item.value === preferences.usage.refreshInterval)
                        onActivated: preferences.usage.refreshInterval = currentValue
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: capsuleOptions.implicitHeight + 36
            radius: 12
            color: preferences.theme.panel
            border.color: preferences.theme.border

            ColumnLayout {
                id: capsuleOptions
                anchors.fill: parent
                anchors.margins: 18
                spacing: 10

                Text {
                    text: "Floating capsule"
                    color: preferences.theme.text
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    Accessible.role: Accessible.Heading
                }

                Switch {
                    text: "Show floating capsule"
                    checked: preferences.usage.capsuleVisible
                    palette.windowText: preferences.theme.text
                    palette.buttonText: preferences.theme.text
                    palette.highlight: preferences.theme.accent
                    onToggled: preferences.usage.capsuleVisible = checked
                }

            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: appearance.implicitHeight + 36
            radius: 12
            color: preferences.theme.panel
            border.color: preferences.theme.border

            ColumnLayout {
                id: appearance
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                Text {
                    text: "Appearance"
                    color: preferences.theme.text
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    Accessible.role: Accessible.Heading
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 9

                    Repeater {
                        model: [
                            { name: "Violet", color: "#bb8dff" },
                            { name: "Orchid", color: "#ee8dff" },
                            { name: "Coral", color: "#ff98a8" },
                            { name: "Gold", color: "#ffcd8a" }
                        ]

                        Button {
                            id: swatch

                            required property var modelData
                            readonly property bool selected: Qt.colorEqual(Qt.color(modelData.color), preferences.usage.accent)
                            implicitWidth: 101
                            implicitHeight: 40
                            hoverEnabled: true
                            Accessible.name: modelData.name + " accent"
                            Accessible.checkable: true
                            Accessible.checked: selected
                            onClicked: preferences.usage.accent = modelData.color

                            background: Rectangle {
                                radius: 8
                                color: swatch.hovered ? preferences.theme.hover : preferences.theme.recessed
                                border.width: swatch.selected || swatch.visualFocus ? 2 : 1
                                border.color: swatch.selected || swatch.visualFocus
                                              ? swatch.modelData.color : preferences.theme.border
                            }

                            contentItem: Row {
                                leftPadding: 6
                                spacing: 6

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: swatch.modelData.color
                                    width: 13
                                    height: 13
                                    radius: 7
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: swatch.modelData.name
                                    color: preferences.theme.text
                                    font.pixelSize: 13
                                }
                            }
                        }
                    }
                }

                Switch {
                    text: "Reduce motion"
                    checked: preferences.usage.reducedMotion
                    palette.windowText: preferences.theme.text
                    palette.buttonText: preferences.theme.text
                    palette.highlight: preferences.theme.accent
                    onToggled: preferences.usage.reducedMotion = checked
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        text: "Glass opacity"
                        color: preferences.theme.text
                        font.pixelSize: 13
                    }

                    Slider {
                        id: opacitySlider
                        Layout.fillWidth: true
                        Layout.maximumWidth: 280
                        from: 0.45
                        to: 1
                        stepSize: 0.01
                        value: preferences.usage.glassOpacity
                        Accessible.name: "Glass surface opacity"
                        onMoved: preferences.usage.glassOpacity = value

                        background: Rectangle {
                            x: opacitySlider.leftPadding
                            y: opacitySlider.topPadding + opacitySlider.availableHeight / 2 - height / 2
                            width: opacitySlider.availableWidth
                            height: 4
                            radius: 2
                            color: preferences.theme.border

                            Rectangle {
                                width: parent.width * opacitySlider.visualPosition
                                height: 4
                                radius: 2
                                color: preferences.theme.accent
                            }
                        }

                        handle: Rectangle {
                            x: opacitySlider.leftPadding + opacitySlider.visualPosition * (opacitySlider.availableWidth - width)
                            y: opacitySlider.topPadding + opacitySlider.availableHeight / 2 - height / 2
                            width: 16
                            height: 16
                            radius: 8
                            color: preferences.theme.accent
                            border.width: opacitySlider.visualFocus ? 2 : 0
                            border.color: preferences.theme.text
                        }
                    }

                    Text {
                        text: Math.round(preferences.usage.glassOpacity * 100) + "%"
                        color: preferences.theme.muted
                        font.pixelSize: 13
                    }
                }
            }
        }
    }
}
