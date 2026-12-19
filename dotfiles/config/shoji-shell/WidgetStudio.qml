pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: studio
    required property var output
    screen: output
    anchors { top: true; bottom: true; left: true; right: true }
    visible: WidgetPrefs.studioOpen && (!WidgetPrefs.studioOutput || WidgetPrefs.studioOutput === output.name)
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "shoji-widget-studio"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: "transparent"
    onVisibleChanged: { if (visible) focusScope.forceActiveFocus(); }

    readonly property var widgets: [
        { id: "gaming-clock", name: "Часы", defW: 700, defH: 420, minW: 340, maxW: 900, minH: 180, maxH: 520 },
        { id: "gaming-artwork", name: "Фото / Арт", defW: 320, defH: 180, minW: 160, maxW: 540, minH: 100, maxH: 360 },
        { id: "gaming-cpu", name: "CPU", defW: 154, defH: 108, minW: 110, maxW: 280, minH: 84, maxH: 200 },
        { id: "gaming-gpu", name: "GPU", defW: 154, defH: 108, minW: 110, maxW: 280, minH: 84, maxH: 200 },
        { id: "gaming-ram", name: "RAM", defW: 154, defH: 108, minW: 110, maxW: 280, minH: 84, maxH: 200 },
        { id: "gaming-vram", name: "VRAM", defW: 154, defH: 108, minW: 110, maxW: 280, minH: 84, maxH: 200 },
        { id: "gaming-processes", name: "Приложения", defW: 400, defH: 420, minW: 260, maxW: 560, minH: 180, maxH: 540 },
        { id: "gaming-music", name: "Музыка", defW: 744, defH: 112, minW: 360, maxW: 1100, minH: 86, maxH: 200 }
    ]

    FileDialog {
        id: studioPhotoPicker
        title: "Выбрать фото для виджета"
        nameFilters: ["Изображения (*.png *.jpg *.jpeg *.webp *.bmp *.avif)"]
        onAccepted: WidgetPrefs.setCustomPhoto(selectedFile.toString())
    }

    FocusScope {
        id: focusScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: WidgetPrefs.closeStudio()

        MouseArea {
            anchors.fill: parent
            onClicked: WidgetPrefs.closeStudio()
        }

        WidgetSurface {
            id: card
            width: Math.min(540, parent.width - 48)
            height: Math.min(600, parent.height - 96)
            anchors.centerIn: parent
            radius: 18
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors { fill: parent; margins: 20 }
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    PanelIcon { name: "home-settings"; tint: Theme.accent }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        UiText { text: "Рабочее пространство виджетов"; font.pixelSize: 17; font.weight: Font.DemiBold }
                        UiText { text: "Скрывайте и меняйте размер — остальные подстроятся без наложений"; font.pixelSize: 11; color: Theme.muted }
                    }
                    SettingsActionButton {
                        icon.source: Qt.resolvedUrl("icons/close.svg")
                        implicitWidth: 32; padding: 7
                        hint: "Закрыть"
                        onClicked: WidgetPrefs.closeStudio()
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingsActionButton {
                        text: "Выбрать фото"
                        highlighted: true
                        onClicked: studioPhotoPicker.open()
                    }
                    SettingsActionButton {
                        text: "Сбросить фото"
                        enabled: WidgetPrefs.customPhoto !== ""
                        onClicked: WidgetPrefs.setCustomPhoto("")
                    }
                    Item { Layout.fillWidth: true }
                    SettingsActionButton {
                        text: "Сбросить всё"
                        onClicked: WidgetPrefs.resetAll()
                    }
                }

                ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: availableWidth
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                    ColumnLayout {
                        width: parent.width
                        spacing: 10

                        Repeater {
                            model: studio.widgets
                            delegate: Rectangle {
                                id: rowCard
                                required property var modelData
                                readonly property bool shown: WidgetPrefs.isVisible(modelData.id)
                                readonly property int curW: Math.round(WidgetPrefs.widthFor(modelData.id, modelData.defW))
                                readonly property int curH: Math.round(WidgetPrefs.heightFor(modelData.id, modelData.defH))
                                Layout.fillWidth: true
                                implicitHeight: rowCol.implicitHeight + 20
                                radius: 12
                                color: Qt.rgba(1, 1, 1, shown ? 0.055 : 0.025)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, shown ? 0.16 : 0.08)

                                ColumnLayout {
                                    id: rowCol
                                    anchors { fill: parent; margins: 10 }
                                    spacing: 8

                                    RowLayout {
                                        Layout.fillWidth: true
                                        UiText {
                                            text: rowCard.modelData.name
                                            font.pixelSize: 13; font.weight: Font.DemiBold
                                            Layout.fillWidth: true
                                        }
                                        UiText {
                                            text: rowCard.curW + " × " + rowCard.curH
                                            font.pixelSize: 11; color: Theme.muted
                                        }
                                        SettingsToggle {
                                            hint: "Показать " + rowCard.modelData.name
                                            selected: rowCard.shown
                                            onRequested: selected => WidgetPrefs.setVisible(rowCard.modelData.id, selected)
                                        }
                                    }

                                    RowLayout {
                                        visible: rowCard.shown
                                        Layout.fillWidth: true
                                        spacing: 10
                                        UiText { text: "Ш"; font.pixelSize: 11; color: Theme.muted; Layout.preferredWidth: 14 }
                                        PanelSlider {
                                            Layout.fillWidth: true
                                            from: rowCard.modelData.minW; to: rowCard.modelData.maxW; stepSize: 4
                                            value: rowCard.curW
                                            onMoved: WidgetPrefs.setSize(rowCard.modelData.id, value, rowCard.curH)
                                        }
                                        UiText { text: "В"; font.pixelSize: 11; color: Theme.muted; Layout.preferredWidth: 14 }
                                        PanelSlider {
                                            Layout.fillWidth: true
                                            from: rowCard.modelData.minH; to: rowCard.modelData.maxH; stepSize: 4
                                            value: rowCard.curH
                                            onMoved: WidgetPrefs.setSize(rowCard.modelData.id, rowCard.curW, value)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
