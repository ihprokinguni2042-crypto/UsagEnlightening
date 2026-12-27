pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ScrollView {
    id: view

    required property Theme theme
    required property var usage
    property bool byModel: false
    readonly property var report: usage.overview
    readonly property string groupLabel: ({ day: "day", week: "week", month: "month" })[usage.group]

    clip: true
    contentWidth: availableWidth
    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

    ColumnLayout {
        width: view.availableWidth
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 6
            Layout.bottomMargin: 5
            spacing: 22

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: "Tokens in latest " + view.groupLabel
                    color: view.theme.muted
                    font.pixelSize: 14
                }

                Text {
                    Layout.fillWidth: true
                    text: view.report.total
                    color: view.theme.text
                    font.pixelSize: view.width < 720 ? 44 : 62
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                    Accessible.role: Accessible.Heading
                }

                Text {
                    Layout.fillWidth: true
                    text: view.report.isoDate ? (view.usage.group === "day" ? "" : "From ") + view.report.date + " · UTC"
                         : view.usage.ready ? "No activity found"
                         : view.usage.busy ? "Reading local usage…" : "Activity report unavailable"
                    color: view.theme.muted
                    font.pixelSize: 13
                }
            }

            ColumnLayout {
                visible: view.width >= 720 && !!view.report.isoDate
                Layout.preferredWidth: 219
                Layout.maximumWidth: 219
                Layout.rightMargin: 12
                spacing: 1

                Repeater {
                    model: [
                        { ratio: view.report.capsuleInput, text: "Input", input: true },
                        { ratio: view.report.capsuleOutput, text: "Output", input: false }
                    ]

                    ColumnLayout {
                        id: heroMetric

                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: heroMetric.modelData.text
                            color: view.theme.muted
                            font.pixelSize: 11
                        }

                        TubeBar {
                            theme: view.theme
                            Layout.fillWidth: true
                            thickness: 5
                            inputRatio: heroMetric.modelData.input ? heroMetric.modelData.ratio : 0
                            outputRatio: heroMetric.modelData.input ? 0 : heroMetric.modelData.ratio
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: metrics.implicitHeight + 25
            radius: 16
            color: view.theme.tint(view.theme.background, 0.50)
            border.color: view.theme.border

            GridLayout {
                id: metrics
                anchors.fill: parent
                anchors.margins: 12
                columns: width >= 660 ? 4 : 2
                columnSpacing: 11
                rowSpacing: 15

                Repeater {
                    model: [
                        { key: "input", title: "Input tokens" },
                        { key: "output", title: "Output tokens" },
                        { key: "cached", title: "Cached tokens" },
                        { key: "reasoning", title: "Reasoning tokens" }
                    ]

                    RowLayout {
                        id: metricItem

                        required property var modelData
                        required property int index
                        readonly property var metric: view.report[modelData.key]

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        spacing: 10

                        Rectangle {
                            implicitWidth: 1
                            Layout.fillHeight: true
                            color: view.theme.border
                            visible: metricItem.index % metrics.columns !== 0
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: metricItem.index % metrics.columns === 0 ? 4 : 1
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: metricItem.modelData.title
                                elide: Text.ElideRight
                                color: view.theme.muted
                                font.pixelSize: 12
                            }

                            Text {
                                Layout.fillWidth: true
                                text: metricItem.metric.text
                                color: metricItem.modelData.key === "input" ? view.theme.accent
                                       : metricItem.modelData.key === "output" ? view.theme.output : view.theme.text
                                font.pixelSize: 23
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                text: metricItem.metric.coverage
                                color: view.theme.muted
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: chartGrid.implicitHeight + 20
            color: view.theme.tint(view.theme.background, 0.53)
            border.color: view.theme.border
            radius: 20

            GridLayout {
                id: chartGrid

                anchors.fill: parent
                anchors.margins: 10
                columns: width >= 780 ? 2 : 1
                columnSpacing: 12
                rowSpacing: 7

                Timeline {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 640
                    theme: view.theme
                    entries: view.report.timeline
                    groupLabel: view.groupLabel
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 350
                    implicitHeight: 306

                    Rectangle {
                        visible: chartGrid.columns === 2
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        width: 1
                        color: view.theme.border
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 11
                        anchors.leftMargin: 19
                        spacing: 9

                        Text {
                            Layout.fillWidth: true
                            text: "Token breakdown"
                            color: view.theme.text
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                            Accessible.role: Accessible.Heading
                        }

                        RowLayout {
                            spacing: 6

                            ActionButton {
                                theme: view.theme
                                text: "By harness"
                                emphasized: !view.byModel
                                onClicked: view.byModel = false
                            }

                            ActionButton {
                                theme: view.theme
                                text: "By model"
                                emphasized: view.byModel
                                onClicked: view.byModel = true
                            }
                        }

                        ListView {
                            id: comparison

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 6
                            model: view.byModel ? view.report.models : view.report.harnesses
                            ScrollBar.vertical: ScrollBar {}

                            delegate: ColumnLayout {
                                id: entry

                                required property var modelData
                                width: comparison.width - 8
                                spacing: 0

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        Layout.fillWidth: true
                                        text: entry.modelData.label
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        color: view.theme.text
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        text: entry.modelData.count
                                        color: view.theme.text
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                }

                                TubeBar {
                                    Layout.fillWidth: true
                                    theme: view.theme
                                    inputRatio: entry.modelData.ratio
                                    thickness: 5
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: comparison.count === 0
                                text: "No comparable rows"
                                color: view.theme.muted
                                font.pixelSize: 13
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Input + output for the latest " + view.groupLabel
                            color: view.theme.muted
                            font.pixelSize: 11
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.bottomMargin: 6
            spacing: 16

            Repeater {
                model: [
                    { key: "tools", label: "Tool calls" },
                    { key: "subagents", label: "Subagents" }
                ]

                ColumnLayout {
                    id: activityMetric

                    required property var modelData
                    readonly property var metric: view.report[modelData.key]
                    spacing: 3

                    Text {
                        text: activityMetric.modelData.label + "  " + activityMetric.metric.text
                        color: view.theme.text
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: activityMetric.metric.coverage
                        color: view.theme.muted
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
