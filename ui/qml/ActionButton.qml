import QtQuick
import QtQuick.Controls

Button {
    id: control

    required property Theme theme
    property bool emphasized: false
    property bool quiet: false
    property int textAlignment: Text.AlignHCenter

    hoverEnabled: true
    font.pixelSize: 13
    font.weight: Font.DemiBold
    leftPadding: 12
    rightPadding: 12
    topPadding: 8
    bottomPadding: 8
    implicitHeight: 36

    contentItem: Text {
        text: control.text
        color: !control.enabled ? control.theme.muted
                                : control.emphasized ? control.theme.ink : control.theme.text
        font: control.font
        horizontalAlignment: control.textAlignment
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        radius: 15
        color: control.emphasized && control.enabled ? control.theme.accent
               : control.hovered || control.down ? control.theme.hover
               : control.quiet ? "transparent" : control.theme.panel
        border.width: control.visualFocus ? 2 : control.quiet ? 0 : 1
        border.color: control.visualFocus ? control.emphasized ? control.theme.ink : control.theme.accent
                                          : control.theme.border
    }
}
