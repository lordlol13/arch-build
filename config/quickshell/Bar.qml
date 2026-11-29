pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts

Scope {
    id: root

    property bool barVisible: true
    property bool calendarOpen: false
    property bool bluetoothOpen: false
    property var activePopupScreen: null
    property bool nightLightActive: false
    property int calYearOffset: 0
    property int calMonthOffset: 0

    function defaultPopupScreen() {
        return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null;
    }

    // Bluetooth reactive state
    property bool btPowered: false
    property bool btDiscovering: false
    property bool btConnected: false
    property string btPrimaryName: ""
    property int btPrimaryBattery: -1
    property string btPrimaryIcon: "󰂯"
    property var btConnectedDevices: []
    property var btPairedDevices: []
    property var btDiscoveredDevices: []
    property string btStatusMessage: ""
    property bool btActionPending: false

    function refreshBluetoothStatus() {
        if (!btStatusProc.running) {
            btStatusProc.running = true;
        }
    }

    function toggleBluetoothMenu(targetScreen) {
        calendarOpen = false;
        bluetoothOpen = !bluetoothOpen;
        if (bluetoothOpen) {
            activePopupScreen = targetScreen || defaultPopupScreen();
            refreshBluetoothStatus();
            btPollTimer.restart();
        } else if (!calendarOpen) {
            activePopupScreen = null;
        }
    }

    function toggleBluetoothPower() {
        if (!btPowerProc.running) {
            btPowerProc.running = true;
        }
    }

    function startBluetoothScan() {
        Quickshell.execDetached(["/home/aloha/.config/quickshell/scripts/bluetooth.py", "scan-start", "25"]);
        root.btDiscovering = true;
        btScanRefreshTimer.restart();
        btPollTimer.restart();
    }

    function stopBluetoothScan() {
        Quickshell.execDetached(["/home/aloha/.config/quickshell/scripts/bluetooth.py", "scan-stop"]);
        root.btDiscovering = false;
        btScanRefreshTimer.restart();
        btPollTimer.restart();
    }

    function pairBluetoothDevice(mac, name) {
        if (root.btActionPending || btActionProc.running) return;
        btStatusClearTimer.stop();
        root.btActionPending = true;
        root.btStatusMessage = "Pairing with " + (name || mac) + "...";
        btActionProc.command = ["/home/aloha/.config/quickshell/scripts/bluetooth.py", "pair", mac];
        btActionProc.running = true;
    }

    function connectBluetoothDevice(mac, name) {
        if (root.btActionPending || btActionProc.running) return;
        btStatusClearTimer.stop();
        root.btActionPending = true;
        root.btStatusMessage = "Connecting to " + (name || mac) + "...";
        btActionProc.command = ["/home/aloha/.config/quickshell/scripts/bluetooth.py", "connect", mac];
        btActionProc.running = true;
    }

    function disconnectBluetoothDevice(mac, name) {
        if (root.btActionPending || btActionProc.running) return;
        btStatusClearTimer.stop();
        root.btActionPending = true;
        root.btStatusMessage = "Disconnecting " + (name || mac) + "...";
        btActionProc.command = ["/home/aloha/.config/quickshell/scripts/bluetooth.py", "disconnect", mac];
        btActionProc.running = true;
    }

    function removeBluetoothDevice(mac, name) {
        if (root.btActionPending || btActionProc.running) return;
        btStatusClearTimer.stop();
        root.btActionPending = true;
        root.btStatusMessage = "Removing " + (name || mac) + "...";
        btActionProc.command = ["/home/aloha/.config/quickshell/scripts/bluetooth.py", "remove", mac];
        btActionProc.running = true;
    }

    signal toggleLauncher()
    signal togglePowerMenu()
    signal toggleWallpaperMenu()
    signal adjustVolumeRequested(real delta)
    signal toggleMuteRequested()
    signal showBrightnessOsd(int pct)
    signal showNightLightOsd(bool active)

    function toggleNightLight() {
        nightLightActive = !nightLightActive;
        if (nightLightActive) {
            Quickshell.execDetached([
                "sh", "-c",
                "pkill -x hyprsunset 2>/dev/null; for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x hyprsunset >/dev/null || break; sleep 0.05; done; exec hyprsunset -t 4500"
            ]);
        } else {
            Quickshell.execDetached(["pkill", "-x", "hyprsunset"]);
        }
        root.showNightLightOsd(nightLightActive);
    }

    // Track default PipeWire sink so volume/mute properties stay bound reactively
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // Real-time keyboard layout updates via Hyprland IPC events (0ms latency on SUPER + Space)
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event && event.name === "activelayout") {
                const lower = (event.data || "").toLowerCase();
                if (lower.indexOf("russian") !== -1 || lower.endsWith(",ru")) {
                    root.kbLayout = "RU";
                } else {
                    root.kbLayout = "US";
                }
            }
        }
    }

    // Fallback/immediate volume state via wpctl
    property int fallbackVolume: 50
    property bool fallbackMuted: false

    readonly property bool hasPwAudio: Pipewire.defaultAudioSink !== null && Pipewire.defaultAudioSink.audio !== null
    readonly property int audioVolume: hasPwAudio
        ? Math.round(Pipewire.defaultAudioSink.audio.volume * 100)
        : fallbackVolume
    readonly property bool audioMuted: hasPwAudio
        ? Pipewire.defaultAudioSink.audio.muted
        : fallbackMuted

    Process {
        id: wpctlProc
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim();
                if (!line) return;
                root.fallbackMuted = line.indexOf("[MUTED]") !== -1;
                const m = line.match(/Volume:\s*([0-9.]+)/);
                if (m) {
                    root.fallbackVolume = Math.round(parseFloat(m[1]) * 100);
                }
            }
        }
    }

    function adjustVolume(delta) {
        root.adjustVolumeRequested(delta);
    }

    function toggleMute() {
        root.toggleMuteRequested();
    }

    function readBrightnessFromSysfs() {
        sysfsCurBright.reload();
        sysfsMaxBright.reload();
        const cur = parseInt((sysfsCurBright.text() || "").trim());
        const max = parseInt((sysfsMaxBright.text() || "").trim());
        if (!isNaN(cur) && !isNaN(max) && max > 0) {
            root.brightnessPct = Math.round((cur / max) * 100);
            return true;
        }
        return false;
    }

    // Screen brightness state
    property int brightnessPct: 50

    FileView {
        id: sysfsCurBright
        path: "/sys/class/backlight/intel_backlight/brightness"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: sysfsMaxBright
        path: "/sys/class/backlight/intel_backlight/max_brightness"
        blockLoading: true
        printErrors: false
    }

    Process {
        id: brightStepProc
        onExited: (code, status) => {
            if (!root.readBrightnessFromSysfs() && !brightProc.running) {
                brightProc.running = true;
            }
            root.showBrightnessOsd(root.brightnessPct);
        }
    }

    Process {
        id: brightProc
        command: ["brightnessctl", "-m"]
        stdout: SplitParser {
            onRead: data => {
                const parts = data.trim().split(",");
                if (parts.length >= 4) {
                    const val = parseInt(parts[3].replace("%", ""));
                    if (!isNaN(val)) {
                        root.brightnessPct = val;
                    }
                }
            }
        }
    }

    // Keyboard layout state (US / RU)
    property string kbLayout: "US"

    Process {
        id: kbProc
        command: ["sh", "-c", "hyprctl devices -j 2>/dev/null | grep -qi '\"active_keymap\": *\"[^\"]*russian' && echo RU || echo US"]
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim();
                if (line === "RU" || line === "US") {
                    root.kbLayout = line;
                }
            }
        }
    }

    // Night Light (hyprsunset) state sync
    Process {
        id: nightLightCheckProc
        command: ["sh", "-c", "pgrep -x hyprsunset >/dev/null 2>&1 && echo 1 || echo 0"]
        stdout: SplitParser {
            onRead: data => {
                root.nightLightActive = (data.trim() === "1");
            }
        }
    }

    // Network status (event-driven via nmcli monitor + 30s fallback sync)
    property string netText: "󰖪 Disconnected"

    Process {
        id: netProc
        command: [
            "sh", "-c",
            "nmcli -t -f TYPE,STATE,CONNECTION,DEVICE dev status 2>/dev/null | awk -F: '$2==\"connected\" { if ($1==\"wifi\") { print \"WIFI:\" $3; found=1; exit } else if ($1==\"ethernet\") { print \"ETH:\" $4; found=1; exit } } END { if (!found) print \"NONE\" }'"
        ]
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim();
                if (line.startsWith("WIFI:")) {
                    root.netText = " " + line.substring(5);
                } else if (line.startsWith("ETH:")) {
                    const dev = line.substring(4);
                    ethIpProc.devName = dev;
                    ethIpProc.running = true;
                } else if (!line || line === "NONE") {
                    root.netText = "󰖪 Disconnected";
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0) {
                root.netText = "󰖪 Disconnected";
            }
        }
    }

    Process {
        id: netMonitorProc
        command: ["nmcli", "monitor"]
        running: root.barVisible
        stdout: SplitParser {
            onRead: data => {
                if (data.trim() && !netDebounceTimer.running) {
                    netDebounceTimer.start();
                }
            }
        }
    }

    Timer {
        id: netDebounceTimer
        interval: 1000
        repeat: false
        onTriggered: {
            if (!netProc.running) {
                netProc.running = true;
            }
        }
    }

    Process {
        id: ethIpProc
        property string devName: "eth0"
        command: ["sh", "-c", "ip -4 -o addr show dev \"$1\" 2>/dev/null | awk '{split($4,a,\"/\"); print a[1]; exit}'", "_", ethIpProc.devName]
        stdout: SplitParser {
            onRead: data => {
                const ip = data.trim();
                root.netText = "󰈀 " + (ip ? ip : ethIpProc.devName);
            }
        }
    }

    // Battery status (UPower primary + sysfs fallback)
    property int sysfsCapacity: 100
    property bool sysfsCharging: false
    property bool hasSysfsBattery: false

    Process {
        id: batProc
        command: [
            "sh", "-c",
            "for b in /sys/class/power_supply/BAT*; do [ -f \"$b/capacity\" ] && echo \"$(cat \"$b/capacity\"):$(cat \"$b/status\")\" && break; done"
        ]
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim();
                if (!line) return;
                const parts = line.split(":");
                if (parts.length >= 2) {
                    const cap = parseInt(parts[0]);
                    if (!isNaN(cap)) {
                        root.sysfsCapacity = cap;
                        root.hasSysfsBattery = true;
                    }
                    const st = parts[1].trim();
                    root.sysfsCharging = (st === "Charging" || st === "Full");
                }
            }
        }
    }

    readonly property bool upowerReady: UPower.displayDevice !== null && UPower.displayDevice.ready && UPower.displayDevice.isLaptopBattery
    readonly property int batteryCapacity: {
        if (upowerReady) {
            const p = UPower.displayDevice.percentage;
            return Math.round(p <= 1.0 ? p * 100 : p);
        }
        return sysfsCapacity;
    }
    readonly property bool batteryCharging: {
        if (upowerReady) {
            return UPower.displayDevice.state === UPowerDeviceState.Charging
                || UPower.displayDevice.state === UPowerDeviceState.FullyCharged
                || UPower.displayDevice.state === UPowerDeviceState.PendingCharge;
        }
        return sysfsCharging;
    }
    readonly property string batteryIcon: {
        if (batteryCharging) return "󰂄";
        const icons = ["󰁺", "󰁼", "󰁾", "󰂀", "󰁹"];
        const idx = Math.min(4, Math.max(0, Math.floor((batteryCapacity - 1) / 20)));
        return icons[idx];
    }
    readonly property color batteryColor: {
        if (!batteryCharging && batteryCapacity <= 15) return Theme.red;
        if (!batteryCharging && batteryCapacity <= 30) return Theme.yellow;
        return Theme.green;
    }

    Component.onCompleted: {
        kbProc.running = true;
        nightLightCheckProc.running = true;
        if (!root.readBrightnessFromSysfs()) brightProc.running = true;
        netProc.running = true;
        refreshBluetoothStatus();
        if (!root.hasPwAudio) wpctlProc.running = true;
        if (!root.upowerReady) batProc.running = true;
    }

    // Bluetooth background status, event monitor, and action handlers
    Process {
        id: btStatusProc
        command: ["/home/aloha/.config/quickshell/scripts/bluetooth.py", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.trim()) return;
                try {
                    const data = JSON.parse(text);
                    root.btPowered = !!data.powered;
                    root.btDiscovering = !!data.discovering;
                    root.btConnected = !!data.connected;
                    root.btPrimaryName = data.primary_name || "";
                    root.btPrimaryBattery = (data.primary_battery !== undefined) ? data.primary_battery : -1;
                    root.btPrimaryIcon = data.primary_icon || (root.btPowered ? "󰂯" : "󰂲");
                    root.btConnectedDevices = data.connected_devices || [];
                    root.btPairedDevices = data.paired_devices || [];
                    root.btDiscoveredDevices = data.discovered_devices || [];
                } catch (e) {
                    console.error("Bluetooth JSON Parse error:", e);
                }
            }
        }
    }

    Process {
        id: btPowerProc
        command: ["/home/aloha/.config/quickshell/scripts/bluetooth.py", "toggle-power"]
        onExited: (code, status) => {
            root.refreshBluetoothStatus();
            btPollTimer.restart();
        }
    }

    Timer {
        id: btStatusClearTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (!root.btActionPending) {
                root.btStatusMessage = "";
            }
        }
    }

    Process {
        id: btActionProc
        property string lastActionOutput: ""
        stdout: StdioCollector {
            onStreamFinished: {
                btActionProc.lastActionOutput = text.trim();
                root.btActionPending = false;
                let failedMsg = "";
                if (btActionProc.lastActionOutput) {
                    try {
                        const res = JSON.parse(btActionProc.lastActionOutput);
                        if (res && res.success === false) {
                            const detail = String(res.output || "Bluetooth action failed").trim().split("\n")[0];
                            failedMsg = "Failed: " + detail;
                        }
                    } catch (e) {
                        // Ignore non-JSON output
                    }
                }
                if (failedMsg) {
                    root.btStatusMessage = failedMsg;
                    btStatusClearTimer.restart();
                    Quickshell.execDetached(["/home/aloha/.local/bin/notify-send", "-a", "Bluetooth", "-u", "normal", "Bluetooth Error", failedMsg]);
                } else {
                    root.btStatusMessage = "";
                }
                root.refreshBluetoothStatus();
            }
        }
        onExited: (code, status) => {
            root.btActionPending = false;
            if (code !== 0 && !root.btStatusMessage) {
                root.btStatusMessage = "Failed: Bluetooth command exited with code " + code;
                btStatusClearTimer.restart();
            }
            root.refreshBluetoothStatus();
        }
    }

    // Event-driven BlueZ D-Bus monitor (ignores RSSI spam; coalesces state/battery changes)
    Process {
        id: btMonitorProc
        command: [
            "dbus-monitor", "--system",
            "type='signal',sender='org.bluez',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged'",
            "type='signal',sender='org.bluez',interface='org.freedesktop.DBus.ObjectManager'"
        ]
        running: root.barVisible
        stdout: SplitParser {
            onRead: data => {
                if (data.indexOf("\"Powered\"") !== -1
                    || data.indexOf("\"Connected\"") !== -1
                    || data.indexOf("\"Discovering\"") !== -1
                    || data.indexOf("\"Percentage\"") !== -1
                    || data.indexOf("InterfacesAdded") !== -1
                    || data.indexOf("InterfacesRemoved") !== -1) {
                    if (!btDebounceTimer.running) {
                        btDebounceTimer.start();
                    }
                }
            }
        }
    }

    Timer {
        id: btDebounceTimer
        interval: 1200
        repeat: false
        onTriggered: root.refreshBluetoothStatus()
    }

    Timer {
        id: btScanRefreshTimer
        interval: 500
        repeat: false
        onTriggered: root.refreshBluetoothStatus()
    }

    // Fast Bluetooth polling ONLY while popup is open; 60s safety-net when closed
    Timer {
        id: btPollTimer
        interval: root.bluetoothOpen ? (root.btDiscovering ? 2000 : 3500) : 60000
        running: root.barVisible
        repeat: true
        triggeredOnStart: false
        onTriggered: {
            root.refreshBluetoothStatus();
            if (!btMonitorProc.running) btMonitorProc.running = true;
        }
    }

    // Slow safety-net timer (30s): PipeWire/UPower/nmcli-monitor handle real-time updates
    Timer {
        id: fallbackPollTimer
        interval: 30000
        running: root.barVisible
        repeat: true
        triggeredOnStart: false
        onTriggered: {
            if (!root.hasPwAudio && !wpctlProc.running) wpctlProc.running = true;
            if (!root.upowerReady && !batProc.running) batProc.running = true;
            if (!netProc.running) netProc.running = true;
            if (!netMonitorProc.running) netMonitorProc.running = true;
            if (!nightLightCheckProc.running) nightLightCheckProc.running = true;
        }
    }

    // Rare brightness drift resync (60s); OSD IPC updates root.brightnessPct immediately
    Timer {
        id: brightSyncTimer
        interval: 60000
        running: root.barVisible
        repeat: true
        triggeredOnStart: false
        onTriggered: {
            if (!root.readBrightnessFromSysfs() && !brightProc.running) {
                brightProc.running = true;
            }
        }
    }

    // Helper for Interactive Calendar Grid
    readonly property var calendarViewDate: {
        const now = clock.date;
        return new Date(now.getFullYear() + root.calYearOffset, now.getMonth() + root.calMonthOffset, 1);
    }

    readonly property var calendarDays: {
        const view = root.calendarViewDate;
        const year = view.getFullYear();
        const month = view.getMonth();
        const now = clock.date;
        const todayYear = now.getFullYear();
        const todayMonth = now.getMonth();
        const todayDate = now.getDate();

        const firstDayOfWeek = (new Date(year, month, 1).getDay() + 6) % 7; // Monday = 0
        const daysInMonth = new Date(year, month + 1, 0).getDate();
        const daysInPrevMonth = new Date(year, month, 0).getDate();

        const cells = [];
        for (let i = firstDayOfWeek - 1; i >= 0; i--) {
            cells.push({ day: daysInPrevMonth - i, currentMonth: false, isToday: false });
        }
        for (let d = 1; d <= daysInMonth; d++) {
            const isToday = (year === todayYear && month === todayMonth && d === todayDate);
            cells.push({ day: d, currentMonth: true, isToday: isToday });
        }
        while (cells.length % 7 !== 0 || cells.length < 35) {
            const nextDay = cells.length - (firstDayOfWeek + daysInMonth) + 1;
            cells.push({ day: nextDay, currentMonth: false, isToday: false });
        }
        return cells;
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: barWindow
            required property var modelData
            screen: modelData
            visible: root.barVisible

            anchors {
                top: true
                left: true
                right: true
            }

            implicitHeight: 36
            margins {
                top: 6
                left: 10
                right: 10
                bottom: 0
            }

            color: "transparent"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "quickshell-bar"

            HyprlandFocusGrab {
                active: (root.calendarOpen || root.bluetoothOpen) && (root.activePopupScreen === barWindow.screen)
                windows: [barWindow].concat(calPopupLoader.item ? [calPopupLoader.item] : []).concat(btPopupLoader.item ? [btPopupLoader.item] : [])
                onCleared: {
                    root.calendarOpen = false;
                    root.bluetoothOpen = false;
                    root.activePopupScreen = null;
                }
            }

            Item {
                anchors.fill: parent

                // LEFT MODULES: Menu + Workspaces + Active Window Title
                RowLayout {
                    anchors {
                        left: parent.left
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 6

                    // Custom Menu Button ("  ")
                    Rectangle {
                        id: menuPill
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: menuText.implicitWidth + 18
                        radius: 10
                        color: menuMouse.containsMouse ? Theme.pillBgHover : Theme.pillBg
                        border.color: menuMouse.containsMouse ? Theme.blue : Theme.pillBorder
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            id: menuText
                            anchors.centerIn: parent
                            text: "  "
                            color: Theme.blue
                            font.family: Theme.fontFamily
                            font.pixelSize: 15
                        }

                        MouseArea {
                            id: menuMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                root.calendarOpen = false;
                                if (mouse.button === Qt.RightButton) {
                                    root.toggleWallpaperMenu();
                                } else {
                                    root.toggleLauncher();
                                }
                            }
                        }
                    }

                    // Hyprland Workspaces Pill
                    Rectangle {
                        id: workspacesPill
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: Math.max(36, wsRow.implicitWidth + 18)
                        radius: 10
                        color: Theme.pillBg
                        border.color: Theme.pillBorder
                        border.width: 1

                        Behavior on Layout.preferredWidth {
                            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                        }

                        WheelHandler {
                            onWheel: event => {
                                if (event.angleDelta.y > 0) {
                                    Hyprland.dispatch(Hyprland.usingLua ? 'hl.dsp.focus({ workspace = "e-1" })' : "workspace e-1");
                                } else if (event.angleDelta.y < 0) {
                                    Hyprland.dispatch(Hyprland.usingLua ? 'hl.dsp.focus({ workspace = "e+1" })' : "workspace e+1");
                                }
                            }
                        }

                        RowLayout {
                            id: wsRow
                            anchors.centerIn: parent
                            spacing: 4

                            Repeater {
                                model: {
                                    const list = [];
                                    const raw = Hyprland.workspaces.values;
                                    for (let i = 0; i < raw.length; i++) {
                                        if (raw[i] && raw[i].id > 0) {
                                            list.push(raw[i]);
                                        }
                                    }
                                    list.sort((a, b) => a.id - b.id);
                                    return list;
                                }

                                delegate: Rectangle {
                                    id: wsDelegate
                                    required property var modelData
                                    readonly property bool isActive: modelData.active
                                        || (Hyprland.focusedWorkspace !== null && Hyprland.focusedWorkspace.id === modelData.id)

                                    Layout.preferredHeight: 22
                                    Layout.preferredWidth: isActive ? Math.max(30, wsLabel.implicitWidth + 16) : Math.max(24, wsLabel.implicitWidth + 10)
                                    radius: 7
                                    color: isActive ? Theme.blueBg : (wsMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                                    border.color: isActive ? Theme.blue : "transparent"
                                    border.width: isActive ? 1 : 0

                                    Behavior on Layout.preferredWidth {
                                        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on color {
                                        ColorAnimation { duration: 120 }
                                    }

                                    Text {
                                        id: wsLabel
                                        anchors.centerIn: parent
                                        text: wsDelegate.modelData.id.toString()
                                        color: wsDelegate.isActive ? Theme.blue : Theme.fgDim
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        font.bold: wsDelegate.isActive
                                    }

                                    MouseArea {
                                        id: wsMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: wsDelegate.modelData.activate()
                                    }
                                }
                            }
                        }
                    }

                    // Active Window Title Pill
                    Rectangle {
                        id: activeWinPill
                        readonly property string winTitle: (Hyprland.activeToplevel && Hyprland.activeToplevel.title) ? Hyprland.activeToplevel.title : ""
                        visible: winTitle !== ""
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: Math.min(280, winTitleText.implicitWidth + 22)
                        radius: 10
                        color: Theme.pillBg
                        border.color: Theme.pillBorder
                        border.width: 1

                        Text {
                            id: winTitleText
                            anchors.fill: parent
                            anchors.leftMargin: 11
                            anchors.rightMargin: 11
                            verticalAlignment: Text.AlignVCenter
                            text: activeWinPill.winTitle
                            color: Theme.fgMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                }

                // CENTER MODULE: Clock & Interactive Calendar Trigger
                Rectangle {
                    id: clockPill
                    anchors.centerIn: parent
                    height: 30
                    width: clockText.implicitWidth + 24
                    radius: 10
                    color: (clockMouse.containsMouse || root.calendarOpen) ? Theme.pillBgHover : Theme.pillBg
                    border.color: root.calendarOpen ? Theme.blue : Theme.pillBorder
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        id: clockText
                        anchors.centerIn: parent
                        text: " " + Qt.formatDateTime(clock.date, "HH:mm") + "   " + Qt.formatDateTime(clock.date, "ddd, dd MMM")
                        color: Theme.fg
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }

                    MouseArea {
                        id: clockMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.bluetoothOpen = false;
                            root.calYearOffset = 0;
                            root.calMonthOffset = 0;
                            root.calendarOpen = !root.calendarOpen;
                            root.activePopupScreen = root.calendarOpen ? barWindow.screen : null;
                        }
                    }
                }

                // RIGHT MODULES: Keyboard, NightLight, Brightness, Audio, Network, Battery, SystemTray, Power
                RowLayout {
                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 6

                    // Keyboard Layout Pill (US / RU)
                    Rectangle {
                        id: kbPill
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: kbText.implicitWidth + 18
                        radius: 10
                        color: kbMouse.containsMouse ? Theme.pillBgHover : Theme.pillBg
                        border.color: Theme.pillBorder
                        border.width: 1

                        Text {
                            id: kbText
                            anchors.centerIn: parent
                            text: " " + root.kbLayout
                            color: root.kbLayout === "RU" ? Theme.orange : Theme.fgMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                        }

                        MouseArea {
                            id: kbMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"]);
                            }
                        }
                    }

                    // Night Light (hyprsunset) Pill
                    Rectangle {
                        id: nightLightPill
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: nightLightText.implicitWidth + 18
                        radius: 10
                        color: nightLightMouse.containsMouse ? Theme.pillBgHover : Theme.pillBg
                        border.color: root.nightLightActive ? Theme.yellow : Theme.pillBorder
                        border.width: 1

                        Text {
                            id: nightLightText
                            anchors.centerIn: parent
                            text: root.nightLightActive ? "󰖔" : "󰖨"
                            color: root.nightLightActive ? Theme.yellow : Theme.fgDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 15
                        }

                        MouseArea {
                            id: nightLightMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleNightLight()
                        }
                    }

                    // Brightness Pill (scroll wheel adjusts screen brightness synchronously with OSD)
                    Rectangle {
                        id: brightPill
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: brightText.implicitWidth + 20
                        radius: 10
                        color: brightMouse.containsMouse ? Theme.pillBgHover : Theme.pillBg
                        border.color: Theme.pillBorder
                        border.width: 1

                        Text {
                            id: brightText
                            anchors.centerIn: parent
                            text: (root.brightnessPct <= 30 ? "󰃞 " : (root.brightnessPct <= 70 ? "󰃟 " : "󰃠 ")) + root.brightnessPct + "%"
                            color: Theme.yellow
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }

                        MouseArea {
                            id: brightMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onWheel: wheel => {
                                if (brightStepProc.running) return;
                                if (wheel.angleDelta.y > 0) {
                                    brightStepProc.command = ["brightnessctl", "-e4", "-n2", "set", "5%+"];
                                    brightStepProc.running = true;
                                } else if (wheel.angleDelta.y < 0) {
                                    brightStepProc.command = ["brightnessctl", "-e4", "-n2", "set", "5%-"];
                                    brightStepProc.running = true;
                                }
                            }
                        }
                    }

                    // Audio / PipeWire Pill
                    Rectangle {
                        id: audioPill
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: audioText.implicitWidth + 22
                        radius: 10
                        color: audioMouse.containsMouse ? Theme.pillBgHover : Theme.pillBg
                        border.color: Theme.pillBorder
                        border.width: 1

                        readonly property string volumeIcon: {
                            if (root.audioMuted) return "";
                            if (root.audioVolume <= 30) return "";
                            if (root.audioVolume <= 65) return "";
                            return "";
                        }

                        Text {
                            id: audioText
                            anchors.centerIn: parent
                            text: root.audioMuted ? " Muted" : (audioPill.volumeIcon + " " + root.audioVolume + "%")
                            color: root.audioMuted ? Theme.red : Theme.purple
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }

                        MouseArea {
                            id: audioMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.LeftButton) {
                                    Quickshell.execDetached(["kitty", "--class", "wiremix", "-e", "wiremix"]);
                                } else if (mouse.button === Qt.RightButton) {
                                    root.toggleMute();
                                }
                            }
                            onWheel: wheel => {
                                if (wheel.angleDelta.y > 0) {
                                    root.adjustVolume(0.05);
                                } else if (wheel.angleDelta.y < 0) {
                                    root.adjustVolume(-0.05);
                                }
                            }
                        }
                    }

                    // Bluetooth Pill
                    Rectangle {
                        id: btPill
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: btRow.implicitWidth + 20
                        radius: 10
                        color: btMouse.containsMouse ? Theme.pillBgHover : (root.bluetoothOpen ? Theme.bgAlt : Theme.pillBg)
                        border.color: root.bluetoothOpen ? Theme.pillBorderActive : (root.btConnected ? Theme.blue : Theme.pillBorder)
                        border.width: root.btConnected || root.bluetoothOpen ? 1.5 : 1

                        RowLayout {
                            id: btRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                text: !root.btPowered ? "󰂲" : (root.btConnected ? root.btPrimaryIcon : "󰂯")
                                color: !root.btPowered ? Theme.fgDim : (root.btConnected ? Theme.blue : Theme.fgMuted)
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }

                            Text {
                                text: {
                                    if (!root.btPowered) return "Off";
                                    if (root.btConnected) {
                                        let s = root.btPrimaryName;
                                        if (s.length > 12) s = s.substring(0, 10) + "…";
                                        if (root.btPrimaryBattery >= 0) {
                                            s += " " + root.btPrimaryBattery + "%";
                                        }
                                        return s;
                                    }
                                    return "BT";
                                }
                                color: root.btConnected ? Theme.fg : Theme.fgMuted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                                font.bold: root.btConnected
                            }
                        }

                        MouseArea {
                            id: btMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.LeftButton) {
                                    root.toggleBluetoothMenu(barWindow.screen);
                                } else if (mouse.button === Qt.RightButton) {
                                    root.toggleBluetoothPower();
                                }
                            }
                        }
                    }

                    // Network Pill
                    Rectangle {
                        id: netPill
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: netLabel.implicitWidth + 22
                        radius: 10
                        color: netMouse.containsMouse ? Theme.pillBgHover : Theme.pillBg
                        border.color: Theme.pillBorder
                        border.width: 1

                        Text {
                            id: netLabel
                            anchors.centerIn: parent
                            text: root.netText
                            color: Theme.cyan
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }

                        MouseArea {
                            id: netMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["kitty", "--class", "nmtui", "-e", "nmtui"])
                        }
                    }

                    // Battery Pill
                    Rectangle {
                        id: batPill
                        visible: root.upowerReady || root.hasSysfsBattery
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: batLabel.implicitWidth + 22
                        radius: 10
                        color: Theme.pillBg
                        border.color: Theme.pillBorder
                        border.width: 1

                        Text {
                            id: batLabel
                            anchors.centerIn: parent
                            text: root.batteryIcon + " " + root.batteryCapacity + "%"
                            color: root.batteryColor
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }
                    }

                    // System Tray Pill
                    Rectangle {
                        id: trayPill
                        visible: SystemTray.items.values.length > 0
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: trayRow.implicitWidth + 20
                        radius: 10
                        color: Theme.pillBg
                        border.color: Theme.pillBorder
                        border.width: 1

                        RowLayout {
                            id: trayRow
                            anchors.centerIn: parent
                            spacing: 10

                            Repeater {
                                model: SystemTray.items

                                delegate: Item {
                                    id: trayDelegate
                                    required property var modelData
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18

                                    IconImage {
                                        anchors.centerIn: parent
                                        implicitSize: 16
                                        source: trayDelegate.modelData.icon
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mouse => {
                                            if (mouse.button === Qt.LeftButton) {
                                                if (trayDelegate.modelData.onlyMenu && trayDelegate.modelData.hasMenu) {
                                                    const pos = trayDelegate.mapToItem(null, 0, trayDelegate.height);
                                                    trayDelegate.modelData.display(barWindow, Math.round(pos.x), Math.round(pos.y));
                                                } else {
                                                    trayDelegate.modelData.activate();
                                                }
                                            } else if (mouse.button === Qt.RightButton) {
                                                if (trayDelegate.modelData.hasMenu) {
                                                    const pos = trayDelegate.mapToItem(null, 0, trayDelegate.height);
                                                    trayDelegate.modelData.display(barWindow, Math.round(pos.x), Math.round(pos.y));
                                                }
                                            } else if (mouse.button === Qt.MiddleButton) {
                                                trayDelegate.modelData.secondaryActivate();
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Power Menu Pill ("⏻")
                    Rectangle {
                        id: powerPill
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: 32
                        radius: 10
                        color: powerMouse.containsMouse ? Qt.rgba(247 / 255, 118 / 255, 142 / 255, 0.22) : Theme.pillBg
                        border.color: powerMouse.containsMouse ? Theme.red : Theme.pillBorder
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            anchors.centerIn: parent
                            text: "⏻"
                            color: Theme.red
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                        }

                        MouseArea {
                            id: powerMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.calendarOpen = false;
                                root.bluetoothOpen = false;
                                root.togglePowerMenu();
                            }
                        }
                    }
                }
            }

            // Lazy-loaded Monthly Calendar & Bluetooth Popups
            LazyLoader {
                id: calPopupLoader
                active: root.calendarOpen && (root.activePopupScreen === barWindow.screen)
                component: CalendarPopup {
                    anchorWindow: barWindow
                    anchorItem: clockPill
                    clockDate: clock.date
                    calendarViewDate: root.calendarViewDate
                    calendarDays: root.calendarDays
                    onPrevMonth: root.calMonthOffset -= 1
                    onNextMonth: root.calMonthOffset += 1
                }
            }

            LazyLoader {
                id: btPopupLoader
                active: root.bluetoothOpen && (root.activePopupScreen === barWindow.screen)
                component: BluetoothPopup {
                    anchorWindow: barWindow
                    anchorItem: btPill
                    barRoot: root
                }
            }
        }
    }
}
