pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts

Scope {
    id: root

    property bool launcherVisible: false
    // Modes: "apps", "clipboard", "wallpaper", "power"
    property string mode: "apps"
    property var clipboardEntries: []
    property var wallpaperEntries: []
    property var appFrecency: ({})
    property var clipThumbMap: ({})

    readonly property var powerEntries: [
        { name: "Lock Screen", desc: "Lock session with hyprlock (SUPER + L)", iconText: "󰌾", cmd: ["loginctl", "lock-session"] },
        { name: "Suspend", desc: "Suspend laptop to RAM (low power sleep)", iconText: "󰤄", cmd: ["systemctl", "suspend"] },
        { name: "Reload Desktop", desc: "Reload Hyprland config & restore wallpaper", iconText: "󰑓", cmd: ["sh", "-c", "hyprctl reload && /home/aloha/.local/bin/set-video-wallpaper --restore"] },
        { name: "Logout Hyprland", desc: "Exit current Hyprland Wayland session", iconText: "󰍃", action: "logout" },
        { name: "Reboot System", desc: "Restart Arch Linux", iconText: "󰜉", cmd: ["systemctl", "reboot"] },
        { name: "Power Off", desc: "Shut down laptop completely", iconText: "⏻", cmd: ["systemctl", "poweroff"] }
    ]

    FileView {
        id: frecencyFile
        path: Quickshell.env("HOME") + "/.cache/quickshell_frecency.json"
        blockLoading: true
        printErrors: false
    }

    Component.onCompleted: {
        try {
            const raw = (frecencyFile.text() || "").trim();
            if (raw) {
                const parsed = JSON.parse(raw);
                if (parsed && typeof parsed === "object") {
                    root.appFrecency = parsed;
                }
            }
        } catch (e) {
            root.appFrecency = ({});
        }
    }

    function recordAppLaunch(appId) {
        if (!appId) return;
        const updated = Object.assign({}, root.appFrecency);
        updated[appId] = (updated[appId] || 0) + 1;
        root.appFrecency = updated;
        try {
            frecencyFile.setText(JSON.stringify(updated));
        } catch (e) {
            console.warn("Could not save frecency:", e);
        }
    }

    function openMode(targetMode) {
        mode = targetMode;
        searchInput.text = "";
        launcherWindow.searchQuery = "";
        launcherWindow.selectedIndex = 0;
        appList.positionViewAtBeginning();
        if (targetMode === "clipboard") {
            clipListProc.running = true;
        } else if (targetMode === "wallpaper") {
            wallListProc.running = true;
        }
        launcherVisible = true;
        searchInput.forceActiveFocus();
    }

    function open() {
        openMode("apps");
    }

    function close() {
        launcherVisible = false;
    }

    function toggle() {
        if (launcherVisible && mode === "apps") {
            close();
        } else {
            openMode("apps");
        }
    }

    function toggleClipboard() {
        if (launcherVisible && mode === "clipboard") {
            close();
        } else {
            openMode("clipboard");
        }
    }

    function toggleWallpaper() {
        if (launcherVisible && mode === "wallpaper") {
            close();
        } else {
            openMode("wallpaper");
        }
    }

    function togglePower() {
        if (launcherVisible && mode === "power") {
            close();
        } else {
            openMode("power");
        }
    }

    Process {
        id: clipListProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                const items = [];
                let hasImage = false;
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i];
                    if (!line.trim()) continue;
                    const tabIdx = line.indexOf("\t");
                    const clipId = tabIdx !== -1 ? line.substring(0, tabIdx).trim() : "";
                    const preview = tabIdx !== -1 ? line.substring(tabIdx + 1) : line;
                    const isImage = /\[\[\s*binary data.*\b(png|jpg|jpeg|webp|bmp|gif)\b/i.test(preview);
                    if (isImage) hasImage = true;
                    items.push({
                        raw: line,
                        clipId: clipId,
                        isImage: isImage,
                        name: preview,
                        desc: "Entry #" + (i + 1) + (isImage ? " • Image • Press Enter to copy" : " • Press Enter to copy"),
                        isClipboard: true
                    });
                }
                root.clipboardEntries = items;
                if (hasImage && !clipThumbProc.running) {
                    clipThumbProc.running = true;
                } else if (!hasImage) {
                    root.clipThumbMap = ({});
                }
            }
        }
    }

    Process {
        id: clipThumbProc
        command: ["/home/aloha/.config/quickshell/scripts/clip_thumbs.py", "--sync"]
        stdout: StdioCollector {
            onStreamFinished: {
                const trimmed = text.trim();
                if (!trimmed) return;
                try {
                    root.clipThumbMap = JSON.parse(trimmed);
                } catch (e) {
                    console.error("Clipboard thumb JSON error:", e);
                }
            }
        }
    }

    Process {
        id: wallListProc
        command: ["sh", "-c", "echo \"CURRENT:$(cat ~/.cache/current_wallpaper 2>/dev/null)\"; /home/aloha/.local/bin/set-video-wallpaper --list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                let currentPath = "";
                const items = [];
                let activeIdx = 0;
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line) continue;
                    if (line.startsWith("CURRENT:")) {
                        currentPath = line.substring(8).trim();
                        continue;
                    }
                    const fullPath = line;
                    const parts = fullPath.split("/");
                    const fileName = parts[parts.length - 1];
                    const lower = fileName.toLowerCase();
                    const isVideo = lower.endsWith(".mp4") || lower.endsWith(".webm") || lower.endsWith(".mkv") || lower.endsWith(".gif");
                    const isCurrent = (currentPath !== "" && fullPath === currentPath);
                    const prettyName = fileName.replace(/\.[^/.]+$/, "").replace(/[-_]/g, " ");
                    if (isCurrent) {
                        activeIdx = items.length;
                    }
                    items.push({
                        path: fullPath,
                        fileName: fileName,
                        name: prettyName,
                        desc: (isCurrent ? "Active Wallpaper • " : "") + (isVideo ? "Live Video Wallpaper (mpvpaper + Intel VAAPI)" : "Static High-Res Wallpaper (hyprpaper)"),
                        badge: (isCurrent ? "✓ " : "") + (isVideo ? "LIVE" : "STATIC"),
                        isCurrent: isCurrent,
                        isVideo: isVideo,
                        isWallpaper: true
                    });
                }
                root.wallpaperEntries = items;
                if (root.mode === "wallpaper" && !launcherWindow.searchQuery) {
                    launcherWindow.selectedIndex = activeIdx;
                    appList.positionViewAtIndex(activeIdx, ListView.Contain);
                }
            }
        }
    }

    HyprlandFocusGrab {
        id: focusGrab
        active: root.launcherVisible
        windows: [launcherWindow]
        onCleared: root.close()
    }

    PanelWindow {
        id: launcherWindow
        visible: root.launcherVisible

        implicitWidth: 540
        implicitHeight: 450
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.launcherVisible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "quickshell-launcher"

        property string searchQuery: ""
        property int selectedIndex: 0

        readonly property var filteredApps: {
            const q = launcherWindow.searchQuery.trim().toLowerCase();

            if (root.mode === "clipboard") {
                const raw = root.clipboardEntries;
                if (!q) return raw;
                const res = [];
                for (let i = 0; i < raw.length; i++) {
                    if ((raw[i].name || "").toLowerCase().indexOf(q) !== -1) {
                        res.push(raw[i]);
                    }
                }
                return res;
            }

            if (root.mode === "wallpaper") {
                const raw = root.wallpaperEntries;
                if (!q) return raw;
                const res = [];
                for (let i = 0; i < raw.length; i++) {
                    if ((raw[i].name || "").toLowerCase().indexOf(q) !== -1 || (raw[i].badge || "").toLowerCase().indexOf(q) !== -1) {
                        res.push(raw[i]);
                    }
                }
                return res;
            }

            if (root.mode === "power") {
                const raw = root.powerEntries;
                if (!q) return raw;
                const res = [];
                for (let i = 0; i < raw.length; i++) {
                    if ((raw[i].name || "").toLowerCase().indexOf(q) !== -1 || (raw[i].desc || "").toLowerCase().indexOf(q) !== -1) {
                        res.push(raw[i]);
                    }
                }
                return res;
            }

            const raw = DesktopEntries.applications.values;
            const frecency = root.appFrecency || ({});
            const result = [];
            for (let i = 0; i < raw.length; i++) {
                const entry = raw[i];
                if (!entry || entry.noDisplay) continue;
                if (!q) {
                    result.push(entry);
                } else {
                    const name = (entry.name || "").toLowerCase();
                    const generic = (entry.genericName || "").toLowerCase();
                    const comment = (entry.comment || "").toLowerCase();
                    const id = (entry.id || "").toLowerCase();
                    if (name.indexOf(q) !== -1 || generic.indexOf(q) !== -1 || comment.indexOf(q) !== -1 || id.indexOf(q) !== -1) {
                        result.push(entry);
                    }
                }
            }
            result.sort((a, b) => {
                const an = (a.name || "").toLowerCase();
                const bn = (b.name || "").toLowerCase();
                if (q) {
                    const aStarts = an.startsWith(q);
                    const bStarts = bn.startsWith(q);
                    if (aStarts && !bStarts) return -1;
                    if (!aStarts && bStarts) return 1;
                }
                const fa = frecency[a.id] || 0;
                const fb = frecency[b.id] || 0;
                if (fb !== fa) return fb - fa;
                return an.localeCompare(bn);
            });
            return result;
        }

        onVisibleChanged: {
            if (visible) {
                searchInput.text = "";
                searchQuery = "";
                selectedIndex = 0;
                searchInput.forceActiveFocus();
            }
        }

        function launchSelected() {
            if (filteredApps.length > 0 && selectedIndex >= 0 && selectedIndex < filteredApps.length) {
                const item = filteredApps[selectedIndex];
                root.close();
                if (root.mode === "clipboard" && item.isClipboard) {
                    const idPart = item.raw.split("\t")[0].trim();
                    if (/^\d+$/.test(idPart)) {
                        Quickshell.execDetached(["sh", "-c", "cliphist decode " + idPart + " | wl-copy"]);
                    }
                } else if (root.mode === "wallpaper" && item.isWallpaper) {
                    Quickshell.execDetached(["/home/aloha/.local/bin/set-video-wallpaper", item.path]);
                } else if (root.mode === "power" && item.action === "logout") {
                    Hyprland.dispatch(Hyprland.usingLua ? "hl.dsp.exit()" : "exit");
                } else if (root.mode === "power" && item.cmd) {
                    Quickshell.execDetached(item.cmd);
                } else {
                    if (item.id) {
                        root.recordAppLaunch(item.id);
                    }
                    if (item.runInTerminal && item.command && item.command.length > 0) {
                        const appClass = item.command[0].split("/").pop();
                        Quickshell.execDetached(["kitty", "--class", appClass, "-e"].concat(item.command));
                    } else if (item.execute) {
                        item.execute();
                    }
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: 14
            color: Theme.bgGlass
            border.color: Theme.pillBorderActive
            border.width: 1.5

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                // Mode Switcher Pill Bar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: [
                            { id: "apps", label: "󰀻  Apps", accent: Theme.blue },
                            { id: "clipboard", label: "󰅌  Clipboard", accent: Theme.cyan },
                            { id: "wallpaper", label: "󰸉  Wallpapers", accent: Theme.purple },
                            { id: "power", label: "⏻  Power", accent: Theme.red }
                        ]

                        delegate: Rectangle {
                            id: tabBtn
                            required property var modelData
                            readonly property bool isCurrent: root.mode === modelData.id

                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            radius: 8
                            color: isCurrent ? Qt.rgba(modelData.accent.r, modelData.accent.g, modelData.accent.b, 0.22) : (tabMouse.containsMouse ? Theme.bgAlt : "transparent")
                            border.color: isCurrent ? modelData.accent : Theme.pillBorder
                            border.width: 1

                            Behavior on color {
                                ColorAnimation { duration: 120 }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: tabBtn.modelData.label
                                color: tabBtn.isCurrent ? tabBtn.modelData.accent : Theme.fgMuted
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: tabBtn.isCurrent
                            }

                            MouseArea {
                                id: tabMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.openMode(tabBtn.modelData.id);
                                    launcherWindow.selectedIndex = 0;
                                    searchInput.forceActiveFocus();
                                }
                            }
                        }
                    }
                }

                // Search Box
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: 10
                    color: Theme.bgAlt
                    border.color: searchInput.activeFocus ? Theme.blue : Theme.inputBorder
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 8

                        Text {
                            text: ""
                            color: Theme.blue
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                        }

                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                            clip: true
                            focus: true

                            onTextChanged: {
                                launcherWindow.searchQuery = text;
                                launcherWindow.selectedIndex = 0;
                                appList.positionViewAtBeginning();
                            }

                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Escape) {
                                    root.close();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                                    if (launcherWindow.filteredApps.length > 0) {
                                        launcherWindow.selectedIndex = (launcherWindow.selectedIndex + 1) % launcherWindow.filteredApps.length;
                                        appList.positionViewAtIndex(launcherWindow.selectedIndex, ListView.Contain);
                                    }
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                                    if (launcherWindow.filteredApps.length > 0) {
                                        launcherWindow.selectedIndex = (launcherWindow.selectedIndex - 1 + launcherWindow.filteredApps.length) % launcherWindow.filteredApps.length;
                                        appList.positionViewAtIndex(launcherWindow.selectedIndex, ListView.Contain);
                                    }
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    launcherWindow.launchSelected();
                                    event.accepted = true;
                                }
                            }

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: {
                                    if (root.mode === "clipboard") return "Search clipboard history...";
                                    if (root.mode === "wallpaper") return "Filter static & live wallpapers...";
                                    if (root.mode === "power") return "Filter session actions...";
                                    return "Search applications...";
                                }
                                color: Theme.fgDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                visible: !searchInput.text
                            }
                        }

                        // Clear clipboard button in Clipboard mode
                        Rectangle {
                            visible: root.mode === "clipboard" && root.clipboardEntries.length > 0
                            Layout.preferredHeight: 24
                            Layout.preferredWidth: clearText.implicitWidth + 14
                            radius: 6
                            color: clearMouse.containsMouse ? Theme.red : Theme.bg
                            border.color: Theme.red
                            border.width: 1

                            Text {
                                id: clearText
                                anchors.centerIn: parent
                                text: "󰃢 Clear"
                                color: clearMouse.containsMouse ? Theme.bg : Theme.red
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }

                            MouseArea {
                                id: clearMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Quickshell.execDetached(["cliphist", "wipe"]);
                                    Quickshell.execDetached(["/home/aloha/.config/quickshell/scripts/clip_thumbs.py", "--clear"]);
                                    root.clipboardEntries = [];
                                    root.clipThumbMap = ({});
                                }
                            }
                        }
                    }
                }

                // Item List
                ListView {
                    id: appList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    model: launcherWindow.filteredApps
                    currentIndex: launcherWindow.selectedIndex

                    delegate: Rectangle {
                        id: entryRect
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: index === launcherWindow.selectedIndex
                        readonly property string subtitle: {
                            if (!modelData) return "";
                            if (modelData.desc) return modelData.desc;
                            if (modelData.comment) return modelData.comment;
                            if (modelData.genericName) return modelData.genericName;
                            return "";
                        }

                        width: appList.width
                        height: subtitle !== "" ? 46 : 38
                        radius: 10
                        color: isSelected ? Theme.blueBg : (entryMouse.containsMouse ? Qt.rgba(122 / 255, 162 / 255, 247 / 255, 0.08) : "transparent")
                        border.color: isSelected ? Theme.blue : "transparent"
                        border.width: isSelected ? 1 : 0

                        Behavior on color {
                            ColorAnimation { duration: 90 }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 12

                            Item {
                                id: iconBox
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26

                                readonly property string iconUrl: (root.mode === "apps" && entryRect.modelData && entryRect.modelData.icon)
                                    ? Quickshell.iconPath(entryRect.modelData.icon, true)
                                    : ""

                                readonly property string clipThumbPath: (root.mode === "clipboard" && entryRect.modelData && entryRect.modelData.isImage && entryRect.modelData.clipId && root.clipThumbMap[entryRect.modelData.clipId])
                                    ? root.clipThumbMap[entryRect.modelData.clipId]
                                    : ""

                                IconImage {
                                    anchors.centerIn: parent
                                    visible: iconBox.iconUrl !== ""
                                    implicitSize: 26
                                    source: iconBox.iconUrl
                                }

                                Image {
                                    anchors.fill: parent
                                    visible: iconBox.clipThumbPath !== ""
                                    source: iconBox.clipThumbPath !== "" ? ("file://" + iconBox.clipThumbPath) : ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    sourceSize.width: 48
                                    sourceSize.height: 48
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: iconBox.iconUrl === "" && iconBox.clipThumbPath === ""
                                    text: {
                                        if (root.mode === "clipboard") return "󰅌";
                                        if (root.mode === "wallpaper") return (entryRect.modelData && entryRect.modelData.isVideo) ? "󰕧" : "󰸉";
                                        if (root.mode === "power" && entryRect.modelData) return entryRect.modelData.iconText || "⏻";
                                        return "󰣆";
                                    }
                                    color: {
                                        if (root.mode === "power") return Theme.red;
                                        if (root.mode === "wallpaper") return (entryRect.modelData && entryRect.modelData.isVideo) ? Theme.purple : Theme.cyan;
                                        return entryRect.isSelected ? Theme.blue : Theme.fgMuted;
                                    }
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 18
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    text: entryRect.modelData ? (entryRect.modelData.name || "") : ""
                                    color: entryRect.isSelected ? Theme.fg : Theme.fgMuted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.bold: entryRect.isSelected
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: entryRect.subtitle !== ""
                                    Layout.fillWidth: true
                                    text: entryRect.subtitle
                                    color: Theme.fgDim
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            // Wallpaper type badge ("LIVE" vs "STATIC")
                            Rectangle {
                                visible: root.mode === "wallpaper" && entryRect.modelData && entryRect.modelData.badge !== undefined
                                Layout.preferredHeight: 20
                                Layout.preferredWidth: badgeLabel.implicitWidth + 12
                                radius: 6
                                color: (entryRect.modelData && entryRect.modelData.isVideo) ? Theme.purpleBg : Theme.blueBg
                                border.color: (entryRect.modelData && entryRect.modelData.isCurrent)
                                    ? Theme.green
                                    : ((entryRect.modelData && entryRect.modelData.isVideo) ? Theme.purple : Theme.cyan)
                                border.width: 1

                                Text {
                                    id: badgeLabel
                                    anchors.centerIn: parent
                                    text: (entryRect.modelData && entryRect.modelData.badge) ? entryRect.modelData.badge : ""
                                    color: (entryRect.modelData && entryRect.modelData.isCurrent)
                                        ? Theme.green
                                        : ((entryRect.modelData && entryRect.modelData.isVideo) ? Theme.purple : Theme.cyan)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                        }

                        MouseArea {
                            id: entryMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: launcherWindow.selectedIndex = entryRect.index
                            onClicked: {
                                launcherWindow.selectedIndex = entryRect.index;
                                launcherWindow.launchSelected();
                            }
                        }
                    }
                }
            }
        }
    }
}
