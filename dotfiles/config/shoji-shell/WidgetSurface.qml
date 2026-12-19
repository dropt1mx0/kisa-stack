import QtQuick

Rectangle {
    id: surface
    property real grainAlpha: 0.035
    radius: 16
    color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.52)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.24)
    clip: true

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.20) }
            GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.05) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.14) }
        }
    }
}
