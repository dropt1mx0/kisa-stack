pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets

Item {
    id: root
    required property var shell
    property string outputName: ""

    readonly property bool showClock: WidgetPrefs.isVisible("gaming-clock")
    readonly property bool showArtwork: WidgetPrefs.isVisible("gaming-artwork")
    readonly property bool showProc: WidgetPrefs.isVisible("gaming-processes")
    readonly property bool showMusic: WidgetPrefs.isVisible("gaming-music")
    readonly property var metricDefs: [
        { id: "cpu", label: "CPU", icon: "home-cpu", accent: "#f5c2e7" },
        { id: "gpu", label: "GPU", icon: "home-gpu", accent: "#fab387" },
        { id: "ram", label: "RAM", icon: "home-memory", accent: "#89b4fa" },
        { id: "vram", label: "VRAM", icon: "home-vram", accent: Theme.accent }
    ]
    readonly property var visibleMetrics: metricDefs.filter(m => WidgetPrefs.isVisible("gaming-" + m.id))
    readonly property real metricCol0W: Math.max(
        visibleMetrics.length > 0 ? WidgetPrefs.widthFor("gaming-" + visibleMetrics[0].id, 154) : 0,
        visibleMetrics.length > 2 ? WidgetPrefs.widthFor("gaming-" + visibleMetrics[2].id, 154) : 0
    )
    readonly property real metricCol1W: Math.max(
        visibleMetrics.length > 1 ? WidgetPrefs.widthFor("gaming-" + visibleMetrics[1].id, 154) : 0,
        visibleMetrics.length > 3 ? WidgetPrefs.widthFor("gaming-" + visibleMetrics[3].id, 154) : 0
    )
    readonly property real metricRow0H: Math.max(
        visibleMetrics.length > 0 ? WidgetPrefs.heightFor("gaming-" + visibleMetrics[0].id, 108) : 0,
        visibleMetrics.length > 1 ? WidgetPrefs.heightFor("gaming-" + visibleMetrics[1].id, 108) : 0
    )
    readonly property real metricRow1H: Math.max(
        visibleMetrics.length > 2 ? WidgetPrefs.heightFor("gaming-" + visibleMetrics[2].id, 108) : 0,
        visibleMetrics.length > 3 ? WidgetPrefs.heightFor("gaming-" + visibleMetrics[3].id, 108) : 0
    )
    readonly property real metricsGridW: visibleMetrics.length === 0 ? 0
        : (visibleMetrics.length === 1 ? metricCol0W : metricCol0W + 12 + metricCol1W)
    readonly property real metricsGridH: visibleMetrics.length === 0 ? 0
        : (visibleMetrics.length <= 2 ? metricRow0H : metricRow0H + 12 + metricRow1H)

    readonly property real middleX: showClock ? clockCard.width + 24 : 0
    readonly property real middleW: Math.max(showArtwork ? artworkCard.width : 0, metricsGridW)
    readonly property real hasMiddle: showArtwork || visibleMetrics.length > 0
    readonly property real metricsTop: showArtwork ? artworkCard.height + 12 : 0
    readonly property real middleH: metricsTop + metricsGridH
    readonly property real procX: middleX + (hasMiddle ? middleW + 24 : 0)
    readonly property real topRowW: Math.max(
        showClock ? clockCard.width : 0,
        hasMiddle ? middleX + middleW : 0,
        showProc ? procX + processList.width : 0
    )
    readonly property real topRowH: Math.max(
        showClock ? clockCard.height : 0,
        hasMiddle ? middleH : 0,
        showProc ? processList.height : 0
    )
    readonly property real musicX: hasMiddle ? middleX : 0
    readonly property real musicY: Math.max(hasMiddle ? middleH : 0, showProc ? processList.height : 0) + 16

    implicitWidth: Math.max(320, topRowW, showMusic ? musicX + musicBar.width : 0)
    implicitHeight: Math.max(120, topRowH, showMusic ? musicY + musicBar.height : 0)
    width: implicitWidth
    height: implicitHeight
    SystemClock { id: clock; precision: SystemClock.Seconds }
    readonly property bool statsFresh: shell.statsAt > 0 && clock.date.getTime() - shell.statsAt < 10000
    readonly property var stats: statsFresh ? shell.stats : ({})
    readonly property bool gameFresh: shell.gameAt > 0 && clock.date.getTime() - shell.gameAt < 6000
    readonly property var game: gameFresh ? shell.game : ({})
    readonly property bool hasFps: typeof game.fps === "number" && isFinite(game.fps) && game.fps >= 0

    function metricValue(id) {
        if (id === "cpu") return stats.cpu;
        if (id === "gpu") return stats.gpu ? stats.gpu.load : null;
        if (id === "ram") return stats.ramTotal ? stats.ramUsed / stats.ramTotal * 100 : null;
        if (stats.gpu && stats.gpu.total > 0) return stats.gpu.used / stats.gpu.total * 100;
        return stats.gpu && stats.ramTotal ? stats.ramUsed / stats.ramTotal * 100 : null;
    }
    function metricDetail(id) {
        if (id === "cpu") return typeof stats.cpuTemperature === "number"
            ? Math.round(stats.cpuTemperature) + " °C" : "Процессор";
        if (id === "gpu") return stats.gpu
            ? (typeof stats.gpu.temperature === "number" ? stats.gpu.temperature + " °C"
                : typeof stats.gpu.freqMhz === "number" ? stats.gpu.freqMhz + " MHz" : "Встроенная")
            : "Видеокарта";
        if (id === "ram") return stats.ramTotal ? (stats.ramUsed / 1073741824).toFixed(1)
            + " / " + (stats.ramTotal / 1073741824).toFixed(0) + " GiB" : "Память";
        return stats.gpu && typeof stats.gpu.used === "number" && stats.gpu.total > 0
            ? (stats.gpu.used / 1024).toFixed(1) + " / " + (stats.gpu.total / 1024).toFixed(0) + " GiB"
            : (stats.gpu ? (typeof stats.gpu.freqMhz === "number" ? "Общая RAM · " + stats.gpu.freqMhz + " MHz" : "Общая RAM") : "Видеопамять");
    }

    FileDialog {
        id: photoPicker
        title: "Выбрать фото для виджета"
        nameFilters: ["Изображения (*.png *.jpg *.jpeg *.webp *.bmp *.avif)"]
        onAccepted: WidgetPrefs.setCustomPhoto(selectedFile.toString())
    }

    Item {
        id: clockCard
        visible: root.showClock
        width: WidgetPrefs.widthFor("gaming-clock", 700)
        height: WidgetPrefs.heightFor("gaming-clock", 420)
        WidgetResizeHandle {
            widgetId: "gaming-clock"
            targetItem: clockCard
            minWidth: 360; minHeight: 200
            defaultWidth: 700; defaultHeight: 420
        }
        Accessible.role: Accessible.Clock
        Accessible.name: Qt.formatDateTime(clock.date, "hh:mm:ss") + ", "
            + clock.date.toLocaleDateString(Qt.locale("ru_RU"), "dddd, d MMMM yyyy")
        Column {
            anchors.centerIn: parent
            width: parent.width - 64
            spacing: 14
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true; shadowColor: "#080810"; shadowOpacity: 1
                shadowVerticalOffset: 3; shadowBlur: 0.8; blurMax: 12
            }
            Item {
                width: parent.width; height: 170
                Row {
                    anchors.centerIn: parent
                    spacing: 12
                    Text {
                        id: hours
                        text: Qt.formatDateTime(clock.date, "hh:mm")
                        color: "white"; font.family: Theme.font
                        font.pixelSize: 144; font.weight: Font.DemiBold
                    }
                    Text {
                        y: hours.height - height - 16
                        text: Qt.formatDateTime(clock.date, ":ss")
                        color: Theme.ink; font.family: Theme.font
                        font.pixelSize: 56; font.weight: Font.Medium
                    }
                }
            }
            UiText {
                width: parent.width
                text: clock.date.toLocaleDateString(Qt.locale("ru_RU"), "dddd, d MMMM yyyy")
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 24; color: Theme.ink
            }
        }
    }
    ClippingRectangle {
        id: artworkCard
        visible: root.showArtwork
        x: root.middleX
        width: WidgetPrefs.widthFor("gaming-artwork", 320)
        height: WidgetPrefs.heightFor("gaming-artwork", 180)
        radius: 10
        color: Qt.darker(Theme.surface, 1.12)
        Image {
            id: artwork
            anchors.fill: parent
            source: root.game.art || WidgetPrefs.customPhoto || Qt.resolvedUrl("assets/home-artwork.jpg")
            asynchronous: true
            sourceSize: Qt.size(640, 360)
            fillMode: root.game.artKind === "logo" ? Image.PreserveAspectFit : Image.PreserveAspectCrop
        }
        MouseArea {
            id: artworkHover
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) WidgetPrefs.setCustomPhoto("");
                else photoPicker.open();
            }
        }
        Rectangle {
            anchors { left: parent.left; bottom: parent.bottom; margins: 10 }
            width: photoLabel.implicitWidth + 16; height: 26; radius: 13
            color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.72)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.24)
            opacity: artworkHover.containsMouse ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
            UiText {
                id: photoLabel
                anchors.centerIn: parent
                text: WidgetPrefs.customPhoto ? "Сменить фото (ПКМ — сброс)" : "Выбрать фото"
                font.pixelSize: 10
                color: Theme.ink
            }
        }
        WidgetResizeHandle {
            widgetId: "gaming-artwork"
            targetItem: artworkCard
            minWidth: 160; minHeight: 100
            defaultWidth: 320; defaultHeight: 180
        }
        Rectangle {
            anchors.fill: parent
            visible: root.hasFps
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: "#99080810" }
            }
        }
        WidgetSurface { anchors.fill: parent; color: "transparent" }
        PanelIcon {
            anchors.centerIn: parent
            width: 40; height: 40; name: "image"; tint: Theme.muted
            visible: artwork.status !== Image.Ready && !root.hasFps
        }
        Column {
            anchors { right: parent.right; bottom: parent.bottom; margins: 16 }
            visible: root.hasFps
            spacing: -6
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true; shadowColor: "#080810"; shadowOpacity: 1
                shadowVerticalOffset: 3; shadowBlur: 0.8; blurMax: 12
            }
            Text {
                anchors.right: parent.right
                text: root.hasFps ? Math.round(root.game.fps) : ""
                font.family: Theme.font; font.pixelSize: 64; font.weight: Font.Bold
                color: "white"; style: Text.Outline; styleColor: "#11111b"
            }
            Text {
                anchors.right: parent.right
                text: "FPS"
                font.family: Theme.font; font.pixelSize: 12; font.letterSpacing: 2
                color: "white"; style: Text.Outline; styleColor: "#11111b"
            }
        }
        Accessible.role: Accessible.Indicator
        Accessible.name: (root.game.name || "Steam") + ": "
            + (root.hasFps ? Math.round(root.game.fps) + " FPS" : "нет данных FPS")
    }
    Repeater {
        model: root.visibleMetrics
        WidgetSurface {
            id: metric
            required property int index
            required property var modelData
            readonly property var value: root.metricValue(modelData.id)
            readonly property bool known: typeof value === "number" && isFinite(value)
            x: root.middleX + (index % 2 === 1 ? root.metricCol0W + 12 : 0)
            y: root.metricsTop + (Math.floor(index / 2) === 1 ? root.metricRow0H + 12 : 0)
            width: WidgetPrefs.widthFor("gaming-" + modelData.id, 154)
            height: WidgetPrefs.heightFor("gaming-" + modelData.id, 108)
            WidgetResizeHandle {
                widgetId: "gaming-" + metric.modelData.id
                targetItem: metric
                minWidth: 110; minHeight: 84
                defaultWidth: 154; defaultHeight: 108
            }
            PanelIcon {
                x: 14; y: 12; width: 20; height: 20
                name: metric.modelData.icon; tint: metric.modelData.accent
            }
            UiText {
                x: 42; y: 14
                text: metric.modelData.label
                font.pixelSize: 10; font.letterSpacing: 1; color: metric.modelData.accent
            }
            UiText {
                x: 14; y: 34
                text: metric.known ? Math.round(metric.value) + "%" : "—"
                font.pixelSize: 30; font.weight: Font.DemiBold; color: Theme.ink
            }
            UiText {
                x: 14; y: 73; width: parent.width - 28
                text: root.metricDetail(metric.modelData.id)
                font.pixelSize: 9; color: Theme.muted
            }
            Rectangle {
                x: 14; y: 94; width: 126; height: 3; radius: 1.5
                color: Qt.rgba(Theme.ink.r, Theme.ink.g, Theme.ink.b, 0.09)
                Rectangle {
                    width: parent.width * (metric.known ? Math.max(0, Math.min(100, metric.value)) / 100 : 0)
                    height: parent.height; radius: parent.radius; color: metric.modelData.accent
                }
            }
            Accessible.role: Accessible.Indicator
            Accessible.name: modelData.label + ": "
                + (known ? Math.round(value) + "% " + root.metricDetail(modelData.id) : "нет свежих данных")
        }
    }
    GamingProcessList {
        id: processList
        visible: root.showProc
        x: root.procX; y: 0
        width: WidgetPrefs.widthFor("gaming-processes", 400)
        height: WidgetPrefs.heightFor("gaming-processes", 420)
        processes: root.stats.processes || ({})
        gameAppId: String(root.game.appId || "")
        gameName: root.game.name || ""
        gameArtwork: root.game.art || ""
        WidgetResizeHandle {
            widgetId: "gaming-processes"
            targetItem: processList
            minWidth: 260; minHeight: 180
            defaultWidth: 400; defaultHeight: 420
        }
    }
    GamingMusicBar {
        id: musicBar
        visible: root.showMusic
        x: root.musicX; y: root.musicY
        width: WidgetPrefs.widthFor("gaming-music", 744)
        height: WidgetPrefs.heightFor("gaming-music", 112)
        WidgetResizeHandle {
            widgetId: "gaming-music"
            targetItem: musicBar
            minWidth: 360; minHeight: 86
            defaultWidth: 744; defaultHeight: 112
        }
    }
    ActionButton {
        id: studioGear
        z: 100
        anchors { top: parent.top; right: parent.right; margins: 8 }
        implicitWidth: 32; implicitHeight: 32; padding: 7
        translucent: true
        hint: "Настроить виджеты"
        icon.source: Qt.resolvedUrl("icons/home-settings.svg")
        opacity: hovered ? 1.0 : 0.65
        Behavior on opacity { NumberAnimation { duration: 150 } }
        onClicked: WidgetPrefs.openStudio(root.outputName)
    }
}
