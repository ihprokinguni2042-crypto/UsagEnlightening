pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

RowLayout {
    id: selector

    required property Theme theme
    required property var usage
    spacing: 4

    Repeater {
        model: [
            { label: "Day", group: "day" },
            { label: "Week", group: "week" },
            { label: "Month", group: "month" }
        ]

        ActionButton {
            required property var modelData
            theme: selector.theme
            text: modelData.label
            emphasized: selector.usage.group === modelData.group
            Accessible.name: "Group by " + modelData.label.toLowerCase()
            onClicked: selector.usage.group = modelData.group
        }
    }
}
