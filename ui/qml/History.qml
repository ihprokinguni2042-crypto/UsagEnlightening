pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: page

    required property Theme theme
    required property var usage
    readonly property var columns: [
        { name: "Period (UTC)", width: 121, numeric: false },
        { name: "Harness", width: 134, numeric: false },
        { name: "Model", width: 171, numeric: false },
        { name: "Input", width: 104, numeric: true },
        { name: "Output", width: 99, numeric: true },
        { name: "Cached", width: 99, numeric: true },
        { name: "Reasoning", width: 98, numeric: true },
        { name: "Tools", width: 68, numeric: true },
        { name: "Subagents", width: 87, numeric: true }
    ]
    readonly property int tableWidth: columns.reduce((sum, column) => sum + column.width, 0) + 24

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            TextField {
                id: filter

                Layout.fillWidth: true
                Layout.maximumWidth: 520
                implicitHeight: 40
                color: page.theme.text
                placeholderTextColor: page.theme.muted
                placeholderText: "Filter by date, harness, or model"
                Accessible.name: "Filter usage history"
                leftPadding: 12
                rightPadding: 12
                font.pixelSize: 13
                selectByMouse: true
                onTextChanged: page.usage.filterHistory(text)

                background: Rectangle {
                    radius: 8
                    color: page.theme.panel
                    border.color: filter.activeFocus ? page.theme.accent : page.theme.border
                    border.width: filter.activeFocus ? 2 : 1
                }
            }

            ActionButton {
                theme: page.theme
                visible: filter.text.length > 0
                text: "Clear"
                onClicked: filter.clear()
            }

            Item { Layout.fillWidth: true }

            Text {
                text: page.usage.history.count + (page.usage.history.count === 1 ? " row" : " rows")
                color: page.theme.muted
                font.pixelSize: 13
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: page.theme.panel
            border.color: page.theme.border
            radius: 11

            Flickable {
                id: horizontal

                anchors.fill: parent
                anchors.margins: 1
                contentWidth: scrollContent.width
                contentHeight: height
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                ScrollBar.horizontal: ScrollBar {
                    policy: ScrollBar.AsNeeded
                }

                ColumnLayout {
                    id: scrollContent

                    width: Math.max(horizontal.width, page.tableWidth)
                    height: horizontal.height
                    spacing: 0

                    Rectangle {
                        id: tableHeader

                        Layout.fillWidth: true
                        implicitHeight: 41
                        color: page.theme.recessed

                        Row {
                            x: 12
                            height: tableHeader.height

                            Repeater {
                                model: page.columns

                                Text {
                                    required property var modelData
                                    width: modelData.width
                                    height: tableHeader.height
                                    verticalAlignment: Text.AlignVCenter
                                    horizontalAlignment: modelData.numeric ? Text.AlignRight : Text.AlignLeft
                                    rightPadding: 10
                                    text: modelData.name
                                    color: page.theme.muted
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    Accessible.role: Accessible.ColumnHeader
                                }
                            }
                        }
                    }

                    ListView {
                        id: table

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.bottomMargin: horizontal.contentWidth > horizontal.width ? 10 : 0
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        reuseItems: true
                        model: page.usage.history
                        ScrollBar.vertical: ScrollBar {}

                        delegate: Rectangle {
                            id: row

                            required property int index
                            required property string periodText
                            required property string harnessText
                            required property string modelText
                            required property string inputText
                            required property string outputText
                            required property string cachedText
                            required property string reasoningText
                            required property string toolsText
                            required property string subagentsText
                            readonly property var cells: [periodText, harnessText, modelText,
                                inputText, outputText, cachedText, reasoningText, toolsText, subagentsText]

                            width: table.width
                            height: 41
                            color: rowHover.hovered ? page.theme.hover
                                                   : index % 2 === 0 ? page.theme.panel : page.theme.sidebar

                            HoverHandler { id: rowHover }

                            Row {
                                x: 12
                                height: row.height

                                Repeater {
                                    model: page.columns

                                    Text {
                                        id: cell

                                        required property var modelData
                                        required property int index
                                        width: modelData.width
                                        height: row.height
                                        verticalAlignment: Text.AlignVCenter
                                        horizontalAlignment: modelData.numeric ? Text.AlignRight : Text.AlignLeft
                                        rightPadding: 10
                                        text: row.cells[index]
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        color: text === "—" ? page.theme.muted : page.theme.text
                                        font.pixelSize: 12
                                        Accessible.name: modelData.name + ": " + (text === "—" ? "Unavailable" : text)

                                        HoverHandler { id: cellHover }
                                        ToolTip {
                                            visible: cellHover.hovered && cell.truncated
                                            delay: 300

                                            contentItem: Text {
                                                text: cell.text
                                                textFormat: Text.PlainText
                                                color: page.theme.text
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    x: (horizontal.width - width) / 2
                    y: (horizontal.height - height) / 2
                    visible: table.count === 0
                    text: page.usage.busy ? "Reading local usage…"
                          : filter.text.length > 0 && page.usage.ready ? "No matching usage rows"
                          : page.usage.ready ? "No usage rows recorded" : "Activity report unavailable"
                    color: page.theme.muted
                    font.pixelSize: 13
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: "— marks a count the harness did not report."
            color: page.theme.muted
            font.pixelSize: 12
        }
    }
}
