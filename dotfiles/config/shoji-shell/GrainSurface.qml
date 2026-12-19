import QtQuick

Rectangle {
    id: surface
    property real surfaceOpacity: 0.62
    property real grainOpacity: 0.18
    radius: 14
    clip: true
    readonly property color baseColor: Qt.darker(Theme.surface, 1.12)
    color: Qt.rgba(baseColor.r, baseColor.g, baseColor.b, surfaceOpacity)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.22)

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.15) }
            GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.04) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.10) }
        }
    }

    Image {
        anchors { fill: parent; margins: 1 }
        source: Qt.resolvedUrl("assets/panel-grain.png")
        fillMode: Image.Tile
        opacity: surface.grainOpacity
        asynchronous: true
    }
}
