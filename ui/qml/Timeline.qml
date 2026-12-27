pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: card

    required property Theme theme
    required property var entries
    required property string groupLabel

    implicitHeight: 308
    radius: 12
    color: "transparent"

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 11
        spacing: 10

        RowLayout {
            Layout.fillWidth: true

            Text {
                Layout.fillWidth: true
                text: "Usage over time"
                color: card.theme.text
                font.pixelSize: 17
                font.weight: Font.DemiBold
                Accessible.role: Accessible.Heading
            }

            Repeater {
                model: [
                    { label: "Input", color: card.theme.accent },
                    { label: "Output", color: card.theme.output }
                ]

                Row {
                    id: legend

                    required property var modelData

                    spacing: 5

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7
                        height: 7
                        radius: 4
                        color: legend.modelData.color
                    }

                    Text {
                        text: legend.modelData.label
                        color: card.theme.muted
                        font.pixelSize: 11
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: card.theme.recessed
            radius: 14

            Item {
                id: chart

                anchors.fill: parent
                anchors.margins: 10
                visible: card.entries.length > 0
                readonly property int plotHeight: height - 22

                Repeater {
                    model: 5

                    Rectangle {
                        required property int index
                        y: index * chart.plotHeight / 4
                        width: chart.width
                        height: 1
                        color: card.theme.border
                        opacity: index === 4 ? 0.8 : 0.38
                    }
                }

                Row {
                    width: parent.width
                    height: parent.height

                    Repeater {
                        model: card.entries

                        Item {
                            id: bucket

                            required property var modelData
                            required property int index
                            width: chart.width / Math.max(1, card.entries.length)
                            height: chart.height
                            readonly property string details: !modelData.present
                                ? modelData.date + " · No row reported"
                                : modelData.date + " · Input " + modelData.input + " · Output " + modelData.output

                            Accessible.role: Accessible.StaticText
                            Accessible.name: details

                            Rectangle {
                                x: (bucket.width - width) / 2
                                y: chart.plotHeight - height
                                width: Math.max(2, bucket.width * 0.57)
                                height: chart.plotHeight * bucket.modelData.inputRatio
                                radius: 3
                                opacity: bucket.modelData.partial ? 0.67 : 1

                                gradient: Gradient {
                                    GradientStop { position: 0; color: card.theme.accent }
                                    GradientStop { position: 1; color: "#6630cc" }
                                }
                            }

                            Rectangle {
                                x: (bucket.width - width) / 2
                                y: chart.plotHeight - height - chart.plotHeight * bucket.modelData.inputRatio
                                width: Math.max(2, bucket.width * 0.57)
                                height: chart.plotHeight * bucket.modelData.outputRatio
                                radius: 3
                                opacity: bucket.modelData.partial ? 0.67 : 1

                                gradient: Gradient {
                                    GradientStop { position: 0; color: Qt.lighter(card.theme.output, 1.25) }
                                    GradientStop { position: 1; color: "#ec3a64" }
                                }
                            }

                            Rectangle {
                                visible: !bucket.modelData.present || bucket.modelData.partial
                                x: (bucket.width - width) / 2
                                y: chart.plotHeight - height
                                width: 3
                                height: 3
                                radius: 2
                                color: bucket.modelData.present ? card.theme.output : card.theme.border
                            }

                            Text {
                                visible: bucket.index % 3 === (card.entries.length - 1) % 3
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: chart.plotHeight + 8
                                text: bucket.modelData.label
                                color: card.theme.muted
                                font.pixelSize: 10
                            }

                            HoverHandler {
                                id: hover
                            }

                            ToolTip.visible: hover.hovered
                            ToolTip.delay: 180
                            ToolTip.text: details
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: card.entries.length === 0
                text: "No usage to plot"
                color: card.theme.muted
                font.pixelSize: 13
            }
        }

        Text {
            Layout.fillWidth: true
            text: "UTC " + card.groupLabel + " buckets · Faded bars include partial counts"
            color: card.theme.muted
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }
    }
}
