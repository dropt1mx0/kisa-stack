import QtQuick

Item {
    id: handle
    required property string widgetId
    required property Item targetItem
    property real minWidth: 120
    property real minHeight: 80
    property real maxWidth: 1468
    property real maxHeight: 720
    property real defaultWidth: 0
    property real defaultHeight: 0

    anchors { right: parent.right; bottom: parent.bottom }
    width: 18
    height: 18
    z: 50

    readonly property bool active: area.containsMouse || area.pressed

    Rectangle {
        anchors { right: parent.right; bottom: parent.bottom; margins: 4 }
        width: 10; height: 10; radius: 5
        color: handle.active ? Theme.accent : Qt.rgba(1, 1, 1, 0.45)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.75)
        opacity: handle.active ? 0.95 : 0.0
        Behavior on opacity { NumberAnimation { duration: 140 } }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.SizeFDiagCursor
        property point startPos: Qt.point(0, 0)
        property real startW: 0
        property real startH: 0

        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                WidgetPrefs.resetSize(handle.widgetId);
                if (handle.defaultWidth > 0) handle.targetItem.width = handle.defaultWidth;
                if (handle.defaultHeight > 0) handle.targetItem.height = handle.defaultHeight;
                return;
            }
            startPos = mapToGlobal(mouse.x, mouse.y);
            startW = handle.targetItem.width;
            startH = handle.targetItem.height;
        }
        onPositionChanged: mouse => {
            if (!(mouse.buttons & Qt.LeftButton) || !pressed) return;
            const cur = mapToGlobal(mouse.x, mouse.y);
            const nw = Math.max(handle.minWidth, Math.min(handle.maxWidth, startW + (cur.x - startPos.x)));
            const nh = Math.max(handle.minHeight, Math.min(handle.maxHeight, startH + (cur.y - startPos.y)));
            handle.targetItem.width = Math.round(nw);
            handle.targetItem.height = Math.round(nh);
        }
        onReleased: mouse => {
            if (mouse.button === Qt.LeftButton)
                WidgetPrefs.setSize(handle.widgetId, handle.targetItem.width, handle.targetItem.height);
        }
        onDoubleClicked: {
            WidgetPrefs.resetSize(handle.widgetId);
            if (handle.defaultWidth > 0) handle.targetItem.width = handle.defaultWidth;
            if (handle.defaultHeight > 0) handle.targetItem.height = handle.defaultHeight;
        }
    }
}
