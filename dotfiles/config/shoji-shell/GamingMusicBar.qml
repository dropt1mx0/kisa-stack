pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris

WidgetSurface {
    id: root
    implicitWidth: 744
    implicitHeight: 112
    radius: 16

    function isYoutubeMusic(candidate) {
        if (!candidate) return false;
        const id = String(candidate.identity || "").toLowerCase();
        const de = String(candidate.desktopEntry || "").toLowerCase();
        return id === "com.github.th-ch.youtube-music"
            || de === "com.github.th-ch.youtube-music"
            || id === "youtube music"
            || id === "pear desktop";
    }
    function sourceName(url) {
        const match = String(url || "").match(/^https:\/\/([^/?#]+)(?:[/?#]|$)/i);
        const host = match ? match[1].toLowerCase().replace(/:443$/, "") : "";
        if (host === "music.yandex.ru") return "Яндекс Музыка";
        if (["youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com"].includes(host)) return "YouTube";
        return host;
    }
    function playerSource(candidate) {
        if (isYoutubeMusic(candidate)) return "YouTube Music";
        return sourceName((candidate.metadata || {})["xesam:url"])
            || (/\s[-—]\sYouTube$/.test(candidate.trackTitle || "") ? "YouTube" : "");
    }
    function playerPid(candidate) {
        const match = String(candidate.dbusName || "").match(/\.instance(\d+)$/);
        return Number((candidate.metadata || {})["kde:pid"] || (match ? match[1] : 0));
    }

    readonly property var nativePlayer: capturePid > 1
        ? Mpris.players.values.find(p => p.isPlaying && !(p.metadata || {})["kde:pid"]
            && playerPid(p) === capturePid && playerSource(p)) || null : null
    readonly property var player: {
        if (!spectrumAvailable || capturePid <= 1 || ambiguousAudio) return null;
        const candidates = Mpris.players.values.filter(p => {
            if (p.dbusName === "org.mpris.MediaPlayer2.playerctld") return false;
            return playerPid(p) === capturePid && playerSource(p);
        });
        const native = root.nativePlayer;
        const matching = native ? candidates.filter(p => playerSource(p) === playerSource(native)) : candidates;
        const integrated = matching.filter(p => (p.metadata || {})["kde:pid"]);
        if (integrated.length === 1) return integrated[0];
        return matching.length === 1 ? matching[0] : null;
    }
    readonly property var fallbackPlayer: {
        const list = Mpris.players ? Mpris.players.values : [];
        let playingKnown = null;
        let ytMusicTitled = null;
        let ytMusicAny = null;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (!p || p.dbusName === "org.mpris.MediaPlayer2.playerctld") continue;
            if (!playingKnown && p.isPlaying && playerSource(p)) playingKnown = p;
            if (isYoutubeMusic(p)) {
                if (!ytMusicTitled && p.trackTitle) ytMusicTitled = p;
                if (!ytMusicAny) ytMusicAny = p;
            }
        }
        return playingKnown || ytMusicTitled || ytMusicAny || null;
    }
    readonly property var activePlayer: player || (!ambiguousAudio ? fallbackPlayer : null)
    readonly property var controlPlayer: activePlayer || Media.player
    readonly property string source: activePlayer ? playerSource(activePlayer)
        : playing && mateEngine ? "MateEngine" : ""
    readonly property bool playing: captureWanted && spectrumAvailable && capturePid > 1 && !ambiguousAudio
        && (!mateEngine || mateTrack.playing === true)
    property int capturePid: 0
    property string captureSource: ""
    readonly property bool mateEngine: captureSource === "mateengine"
    property var mateTrack: ({})
    readonly property string mateIcon: Qt.resolvedUrl("icons/mateengine.svg").toString()
    property bool ambiguousAudio: false

    readonly property string title: activePlayer ? (activePlayer.trackTitle || source)
        : ambiguousAudio ? "Несколько аудиопотоков"
        : playing ? (mateEngine ? (mateTrack.playing && mateTrack.title || "MateEngine") : "Звук браузера")
        : (Media.title || "Ничего не играет")
    readonly property string artist: activePlayer
        ? (activePlayer.trackArtist || (activePlayer.trackTitle ? source : (activePlayer.isPlaying ? source : "На паузе")))
        : ambiguousAudio ? "Источник неоднозначен"
        : playing ? (mateEngine ? (mateTrack.playing && mateTrack.artist || "MateEngine") : "Без данных о треке")
        : (Media.artist || "Включи музыку")
    readonly property string artwork: activePlayer ? activePlayer.trackArtUrl
        : mateEngine && playing ? (mateTrack.playing && mateTrack.artwork || mateIcon)
        : (Media.art || "")

    property var levels: []
    property bool spectrumAvailable: false
    readonly property bool captureWanted: visible
    readonly property real rawEnergy: playing ? Math.max.apply(Math, [0].concat(levels)) : 0
    readonly property real bass: playing ? Math.max.apply(Math, [0].concat(levels.slice(2, 9))) : 0
    property real energy: Math.max(0, (rawEnergy - 0.08) / 0.92)
    property real bassFloor: bass
    property real pulse: Math.min(1, Math.max(0, bass - bassFloor) * 4)
    property real flowTarget: 0
    property real flowPhase: flowTarget
    Behavior on energy { SmoothedAnimation { duration: 180; velocity: -1 } }
    Behavior on bassFloor { SmoothedAnimation { duration: 650; velocity: -1 } }
    Behavior on pulse { SmoothedAnimation { duration: 120; velocity: -1 } }
    Behavior on flowPhase { SmoothedAnimation { duration: 80; velocity: -1 } }

    border.color: playing
        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24 + pulse * 0.46)
        : Qt.rgba(1, 1, 1, 0.22)

    function spectrumColor(offset) {
        return Qt.hsla(0.54 + 0.36 * (0.5 + 0.5 * Math.sin(flowPhase - offset * 2.4)),
            0.62 + energy * 0.20, 0.70 + pulse * 0.08, 1);
    }

    Timer {
        interval: 66
        repeat: true
        running: root.captureWanted && root.spectrumAvailable && root.rawEnergy > 0.08
        property double lastTick: 0
        onRunningChanged: lastTick = Date.now()
        onTriggered: {
            const now = Date.now();
            root.flowTarget += Math.max(0, Math.min(0.1, (now - lastTick) / 1000))
                * (0.25 + root.energy * 1.4 + root.pulse * 1.8);
            lastTick = now;
        }
    }

    Process {
        id: spectrum
        command: ["python3", Qt.resolvedUrl("music-spectrum.py").toString().replace("file://", ""), "--auto"]
        stdout: SplitParser {
            onRead: data => {
                try {
                    const frame = JSON.parse(data);
                    if (!root.captureWanted) return;
                    if (!Number.isInteger(frame.pid) || frame.pid < 0 || typeof frame.ambiguous !== "boolean") return;
                    if (frame.source !== undefined && !["", "browser", "mateengine"].includes(frame.source)) return;
                    if (!Array.isArray(frame.bars) || frame.bars.length !== 24
                        || !frame.bars.every(v => typeof v === "number" && isFinite(v) && v >= 0 && v <= 1)) return;
                    root.levels = frame.bars;
                    root.capturePid = frame.pid;
                    root.captureSource = frame.source || "";
                    root.mateTrack = frame.source === "mateengine" && frame.track && typeof frame.track === "object" ? frame.track : ({});
                    root.ambiguousAudio = frame.ambiguous;
                    root.spectrumAvailable = frame.available === true;
                } catch (e) {}
            }
        }
        onExited: {
            root.levels = [];
            root.spectrumAvailable = false;
            if (root.captureWanted) restartTimer.restart();
        }
        Component.onCompleted: { if (root.captureWanted) running = true; }
    }
    Timer { id: restartTimer; interval: 2500; onTriggered: { if (root.captureWanted && !spectrum.running) spectrum.running = true; } }
    onCaptureWantedChanged: {
        if (captureWanted) { if (!spectrum.running) spectrum.running = true; }
        else { spectrum.running = false; levels = []; spectrumAvailable = false; }
    }

    // Subtle reactive liquid-glass accent wash behind the spectrum
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        opacity: root.playing ? (0.14 + root.energy * 0.24) : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.26) }
            GradientStop { position: 1.0; color: Qt.rgba(0.54, 0.78, 0.98, 0.28) }
        }
    }

    RowLayout {
        anchors { fill: parent; leftMargin: 16; rightMargin: 18; topMargin: 14; bottomMargin: 14 }
        spacing: 16

        ClippingRectangle {
            Layout.preferredWidth: 82
            Layout.preferredHeight: 82
            radius: 12
            color: Qt.rgba(1, 1, 1, 0.06)
            scale: 1.0 + root.pulse * 0.06
            Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
            Image {
                id: cover
                anchors.fill: parent
                source: root.artwork
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
            }
            PanelIcon {
                anchors.centerIn: parent
                width: 28; height: 28
                name: "music"; tint: Theme.accent
                visible: cover.status !== Image.Ready
            }
        }

        ColumnLayout {
            Layout.preferredWidth: 190
            Layout.maximumWidth: 210
            spacing: 4
            UiText {
                Layout.fillWidth: true
                text: root.title
                font.pixelSize: 16; font.weight: Font.DemiBold
                color: Theme.ink
            }
            UiText {
                Layout.fillWidth: true
                text: root.artist
                font.pixelSize: 12
                color: Theme.muted
            }
            UiText {
                Layout.fillWidth: true
                visible: root.source !== ""
                text: root.source
                font.pixelSize: 10
                color: Theme.accent
            }
        }

        RowLayout {
            spacing: 8
            ActionButton {
                translucent: true
                icon.source: Qt.resolvedUrl("icons/previous.svg")
                hint: "Предыдущий трек"
                implicitWidth: 36; implicitHeight: 36; padding: 8
                enabled: root.controlPlayer ? root.controlPlayer.canGoPrevious : Media.usable
                onClicked: { if (root.controlPlayer) root.controlPlayer.previous(); else Media.previous(); }
            }
            ActionButton {
                translucent: true
                hint: (root.controlPlayer && root.controlPlayer.isPlaying) || Media.playing ? "Пауза" : "Воспроизвести"
                implicitWidth: 44; implicitHeight: 44; padding: 8
                enabled: !!root.controlPlayer || Media.usable
                contentItem: MotionIcon {
                    kind: "playback"
                    active: (root.controlPlayer && root.controlPlayer.isPlaying) || root.playing || Media.playing
                    tint: Theme.accent
                }
                onClicked: {
                    if (root.controlPlayer && typeof root.controlPlayer.togglePlaying === "function")
                        root.controlPlayer.togglePlaying();
                    else Media.toggle();
                }
            }
            ActionButton {
                translucent: true
                icon.source: Qt.resolvedUrl("icons/next.svg")
                hint: "Следующий трек"
                implicitWidth: 36; implicitHeight: 36; padding: 8
                enabled: root.controlPlayer ? root.controlPlayer.canGoNext : Media.usable
                onClicked: { if (root.controlPlayer) root.controlPlayer.next(); else Media.next(); }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Row {
                anchors.fill: parent
                spacing: 6
                Repeater {
                    model: 24
                    Item {
                        required property int index
                        readonly property real raw: index < root.levels.length ? root.levels[index] : 0
                        readonly property real barHeight: root.playing ? Math.max(6, raw * (parent.height - 8)) : 5
                        width: Math.max(4, (parent.width - 23 * 6) / 24)
                        height: parent.height
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: parent.barHeight
                            radius: width / 2
                            color: root.playing
                                ? root.spectrumColor(parent.index / 24)
                                : Qt.rgba(Theme.ink.r, Theme.ink.g, Theme.ink.b, 0.16)
                            opacity: root.playing ? (0.65 + parent.raw * 0.35) : 0.45
                        }
                    }
                }
            }
        }
    }
}
