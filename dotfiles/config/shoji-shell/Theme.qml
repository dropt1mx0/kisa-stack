pragma Singleton
import QtQuick
import Quickshell

Singleton {
    // Soft Pink / Rose Liquid Glass palette
    readonly property color surface: "#251b24"
    readonly property color raised: "#382836"
    readonly property color hover: "#4c3649"
    readonly property color accent: "#f5b8d0"
    readonly property color ink: "#fcebf2"
    readonly property color muted: "#ccaebb"
    readonly property color line: "#694c63"
    readonly property color danger: "#ff8fa3"
    readonly property string font: "Adwaita Sans"
    readonly property int surfaceRadius: 10
    readonly property bool reducedMotion: Quickshell.env("SHOJI_REDUCED_MOTION") === "1"
    function duration(milliseconds) { return reducedMotion ? 0 : milliseconds; }
}
