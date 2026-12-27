import QtQuick

Item {
    id: glass

    required property Theme theme
    property real surfaceOpacity: 0.72
    property real cornerRadius: 25
    property real intensity: 1.0
    property bool motionActive: true
    property real phase: 0

    Rectangle {
        anchors.fill: parent
        radius: glass.cornerRadius
        color: glass.theme.tint(glass.theme.background, glass.surfaceOpacity)
        border.color: glass.theme.tint(glass.theme.accent, 0.40)
    }

    Canvas {
        id: waves
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const painter = getContext("2d")
            const w = width
            const h = height
            if (w < 2 || h < 2)
                return

            const r = Math.min(glass.cornerRadius, w / 2, h / 2)
            painter.reset()
            painter.clearRect(0, 0, w, h)
            painter.save()
            painter.beginPath()
            painter.moveTo(r, 0)
            painter.lineTo(w - r, 0)
            painter.quadraticCurveTo(w, 0, w, r)
            painter.lineTo(w, h - r)
            painter.quadraticCurveTo(w, h, w - r, h)
            painter.lineTo(r, h)
            painter.quadraticCurveTo(0, h, 0, h - r)
            painter.lineTo(0, r)
            painter.quadraticCurveTo(0, 0, r, 0)
            painter.closePath()
            painter.clip()

            const bloom = painter.createRadialGradient(w * 0.80, h * 0.18, 0, w * 0.80, h * 0.18, w * 0.68)
            bloom.addColorStop(0, Qt.rgba(0.48, 0.15, 0.89, 0.26 * glass.intensity))
            bloom.addColorStop(1, Qt.rgba(0.48, 0.15, 0.89, 0))
            painter.fillStyle = bloom
            painter.fillRect(0, 0, w, h)

            const coral = painter.createRadialGradient(w * 0.78, h * 0.90, 0, w * 0.78, h * 0.90, w * 0.62)
            coral.addColorStop(0, Qt.rgba(0.93, 0.15, 0.32, 0.19 * glass.intensity))
            coral.addColorStop(1, Qt.rgba(0.93, 0.15, 0.32, 0))
            painter.fillStyle = coral
            painter.fillRect(0, 0, w, h)

            const stroke = painter.createLinearGradient(0, h, w, h * 0.14)
            stroke.addColorStop(0, Qt.rgba(0.70, 0.17, 0.81, 0.03 * glass.intensity))
            stroke.addColorStop(0.42, Qt.rgba(0.91, 0.22, 0.58, 0.21 * glass.intensity))
            stroke.addColorStop(0.78, Qt.rgba(1.0, 0.24, 0.33, 0.27 * glass.intensity))
            stroke.addColorStop(1, Qt.rgba(0.68, 0.27, 1.0, 0.12 * glass.intensity))
            painter.lineWidth = 0.8
            painter.strokeStyle = stroke

            const steps = 54
            const count = h < 100 ? 7 : 17
            for (let line = 0; line < count; ++line) {
                painter.beginPath()
                for (let point = 0; point <= steps; ++point) {
                    const t = point / steps
                    const x = t * w
                    const ripples = Math.sin(t * 7.8 + line * 0.14 + glass.phase) * 0.12
                                  + Math.sin(t * 15.1 - glass.phase * 0.61) * 0.032
                    const y = h * (0.30 + line * 0.035 + t * 0.17 + ripples)
                    if (point === 0)
                        painter.moveTo(x, y)
                    else
                        painter.lineTo(x, y)
                }
                painter.stroke()
            }
            painter.restore()
        }

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
    }

    Timer {
        interval: 80
        repeat: true
        running: glass.visible && glass.motionActive && !glass.theme.reducedMotion

        onTriggered: {
            glass.phase += 0.035
            waves.requestPaint()
        }
    }
}
