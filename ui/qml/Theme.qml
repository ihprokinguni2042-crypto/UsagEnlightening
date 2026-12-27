import QtQuick

QtObject {
    required property color accent
    required property bool reducedMotion
    readonly property color background: "#21112e"
    readonly property color sidebar: "#ae271633"
    readonly property color panel: "#9c2d1a3c"
    readonly property color recessed: "#b51b1028"
    readonly property color hover: "#7546295b"
    readonly property color border: "#7a79618c"
    readonly property color text: "#fff4ff"
    readonly property color muted: "#d0bbd7"
    readonly property color output: "#ff738f"
    readonly property color alert: "#ffc196"
    readonly property color ink: "#1b0b2b"

    function tint(base: color, alpha: real): color {
        return Qt.rgba(base.r, base.g, base.b, alpha)
    }
}
