pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property bool loaded: false
    property var sizes: ({})
    property var hidden: ({})
    property string customPhoto: ""
    property string pendingText: ""
    property bool studioOpen: false
    property string studioOutput: ""

    function openStudio(outputName) {
        studioOutput = outputName || "";
        studioOpen = true;
    }
    function closeStudio() {
        studioOpen = false;
    }
    function isVisible(id) {
        return hidden[id] !== true;
    }
    function setVisible(id, visible) {
        if (!id) return;
        const next = Object.assign({}, hidden);
        if (visible) delete next[id];
        else next[id] = true;
        hidden = next;
        save();
    }
    function widthFor(id, fallback) {
        const entry = sizes[id];
        return entry && typeof entry.w === "number" && entry.w > 0 ? entry.w : fallback;
    }
    function heightFor(id, fallback) {
        const entry = sizes[id];
        return entry && typeof entry.h === "number" && entry.h > 0 ? entry.h : fallback;
    }
    function setSize(id, w, h) {
        if (!id) return;
        const next = Object.assign({}, sizes);
        next[id] = { w: Math.round(w), h: Math.round(h) };
        sizes = next;
        save();
    }
    function resetSize(id) {
        if (!id || !sizes[id]) return;
        const next = Object.assign({}, sizes);
        delete next[id];
        sizes = next;
        save();
    }
    function resetAll() {
        sizes = ({});
        hidden = ({});
        save();
    }
    function setCustomPhoto(url) {
        customPhoto = String(url || "");
        save();
    }
    function save() {
        if (!loaded) return;
        pendingText = JSON.stringify({
            version: 1,
            sizes: sizes,
            hidden: hidden,
            customPhoto: customPhoto
        }, null, 2) + "\n";
        store.setText(pendingText);
    }

    FileView {
        id: store
        path: Settings.configHome + "/shoji-shell/widget-layout.json"
        preload: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            if (root.loaded) return;
            try {
                const data = JSON.parse(text());
                if (data && typeof data === "object") {
                    if (data.sizes && typeof data.sizes === "object" && !Array.isArray(data.sizes))
                        root.sizes = data.sizes;
                    if (data.hidden && typeof data.hidden === "object" && !Array.isArray(data.hidden))
                        root.hidden = data.hidden;
                    if (typeof data.customPhoto === "string")
                        root.customPhoto = data.customPhoto;
                }
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: { root.loaded = true; }
    }
}
