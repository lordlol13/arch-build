pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Layouts

Scope {
    id: root

    property bool osdVisible: false
    property string osdIcon: ""
    property string osdLabel: "Volume"
    property int osdValue: 50
    property string osdRightText: "50%"
    property color osdAccent: Theme.blue

    signal volumeUpdated(int vol, bool muted)
    signal brightnessUpdated(int pct)

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    readonly property bool hasSinkAudio: Pipewire.defaultAudioSink !== null && Pipewire.defaultAudioSink.audio !== null
    readonly property bool hasSourceAudio: Pipewire.defaultAudioSource !== null && Pipewire.defaultAudioSource.audio !== null

    function showVolume(vol, muted) {
        if (muted) {
            osdIcon = "";
            osdLabel = "Muted";
            osdValue = 0;
            osdRightText = "0%";
            osdAccent = Theme.red;
        } else {
            if (vol <= 30) osdIcon = "";
            else if (vol <= 65) osdIcon = "";
            else osdIcon = "";
            osdLabel = "Volume";
            osdValue = Math.max(0, Math.min(100, vol));
            osdRightText = osdValue + "%";
            osdAccent = Theme.purple;
        }
        osdVisible = true;
        hideTimer.restart();
    }

    function showMic(vol, muted) {
        if (muted) {
            osdIcon = "";
            osdLabel = "Mic Muted";
            osdValue = 0;
            osdRightText = "OFF";
            osdAccent = Theme.red;
        } else {
            osdIcon = "";
            osdLabel = "Microphone";
            osdValue = Math.max(0, Math.min(100, vol));
            osdRightText = osdValue + "%";
            osdAccent = Theme.green;
        }
        osdVisible = true;
        hideTimer.restart();
    }

    function showBrightness(pct) {
        osdIcon = pct <= 30 ? "󰃞" : (pct <= 70 ? "󰃟" : "󰃠");
        osdLabel = "Brightness";
        osdValue = Math.max(0, Math.min(100, pct));
        osdRightText = osdValue + "%";
        osdAccent = Theme.yellow;
        osdVisible = true;
        hideTimer.restart();
    }

    function showNightLight(active) {
        osdIcon = active ? "󰖔" : "󰖨";
        osdLabel = "Night Light";
        osdValue = active ? 100 : 0;
        osdRightText = active ? "4500K" : "OFF";
        osdAccent = active ? Theme.yellow : Theme.blue;
        osdVisible = true;
        hideTimer.restart();
    }

    function triggerVolume() {
        if (hasSinkAudio) {
            const audio = Pipewire.defaultAudioSink.audio;
            const vol = Math.round(audio.volume * 100);
            const muted = !!audio.muted;
            volumeUpdated(vol, muted);
            showVolume(vol, muted);
        } else {
            volCheckProc.running = true;
        }
    }

    function adjustVolume(delta) {
        if (hasSinkAudio) {
            const audio = Pipewire.defaultAudioSink.audio;
            const nextVol = Math.max(0.0, Math.min(1.0, Math.round((audio.volume + delta) * 20) / 20));
            audio.volume = nextVol;
            const pct = Math.round(nextVol * 100);
            const muted = !!audio.muted;
            volumeUpdated(pct, muted);
            showVolume(pct, muted);
        } else {
            const arg = delta >= 0 ? Math.round(delta * 100) + "%+" : Math.round(-delta * 100) + "%-";
            volStepProc.command = delta >= 0
                ? ["wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", arg]
                : ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", arg];
            volStepProc.running = true;
        }
    }

    function toggleMute() {
        if (hasSinkAudio) {
            const audio = Pipewire.defaultAudioSink.audio;
            const nextMuted = !audio.muted;
            audio.muted = nextMuted;
            const pct = Math.round(audio.volume * 100);
            volumeUpdated(pct, nextMuted);
            showVolume(pct, nextMuted);
        } else {
            volStepProc.command = ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"];
            volStepProc.running = true;
        }
    }

    function triggerMic() {
        if (hasSourceAudio) {
            const audio = Pipewire.defaultAudioSource.audio;
            showMic(Math.round(audio.volume * 100), !!audio.muted);
        } else {
            micCheckProc.running = true;
        }
    }

    function toggleMicMute() {
        if (hasSourceAudio) {
            const audio = Pipewire.defaultAudioSource.audio;
            const nextMuted = !audio.muted;
            audio.muted = nextMuted;
            showMic(Math.round(audio.volume * 100), nextMuted);
        } else {
            micStepProc.running = true;
        }
    }

    function triggerBrightness() {
        sysfsCurBright.reload();
        sysfsMaxBright.reload();
        const cur = parseInt((sysfsCurBright.text() || "").trim());
        const max = parseInt((sysfsMaxBright.text() || "").trim());
        if (!isNaN(cur) && !isNaN(max) && max > 0) {
            const val = Math.round((cur / max) * 100);
            brightnessUpdated(val);
            showBrightness(val);
            return;
        }
        brightCheckProc.running = true;
    }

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
        id: volStepProc
        onExited: (code, status) => volCheckProc.running = true
    }

    Process {
        id: micStepProc
        command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]
        onExited: (code, status) => micCheckProc.running = true
    }

    Process {
        id: volCheckProc
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim();
                if (!line) return;
                const muted = line.indexOf("[MUTED]") !== -1;
                const m = line.match(/Volume:\s*([0-9.]+)/);
                const vol = m ? Math.round(parseFloat(m[1]) * 100) : 50;
                root.volumeUpdated(vol, muted);
                root.showVolume(vol, muted);
            }
        }
    }

    Process {
        id: micCheckProc
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"]
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim();
                if (!line) return;
                const muted = line.indexOf("[MUTED]") !== -1;
                const m = line.match(/Volume:\s*([0-9.]+)/);
                const vol = m ? Math.round(parseFloat(m[1]) * 100) : 100;
                root.showMic(vol, muted);
            }
        }
    }

    Process {
        id: brightCheckProc
        command: ["brightnessctl", "-m"]
        stdout: SplitParser {
            onRead: data => {
                const parts = data.trim().split(",");
                if (parts.length >= 4) {
                    const val = parseInt(parts[3].replace("%", ""));
                    if (!isNaN(val)) {
                        root.brightnessUpdated(val);
                        root.showBrightness(val);
                    }
                }
            }
        }
    }

    Timer {
        id: hideTimer
        interval: 1600
        repeat: false
        onTriggered: root.osdVisible = false
    }

    PanelWindow {
        id: osdWindow
        visible: root.osdVisible

        anchors {
            bottom: true
        }

        margins {
            bottom: 64
        }

        implicitWidth: 280
        implicitHeight: 56
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "quickshell-osd"
        exclusionMode: ExclusionMode.Ignore

        Rectangle {
            anchors.fill: parent
            radius: 14
            color: Theme.bgGlass
            border.color: root.osdAccent
            border.width: 1.5

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 12

                Text {
                    text: root.osdIcon
                    color: root.osdAccent
                    font.family: Theme.fontFamily
                    font.pixelSize: 20
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            Layout.fillWidth: true
                            text: root.osdLabel
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                        }

                        Text {
                            text: root.osdRightText
                            color: root.osdAccent
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }

                    Rectangle {
                        id: barTrack
                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        radius: 3
                        color: Theme.bgAlt

                        Rectangle {
                            height: parent.height
                            width: Math.round((parent.width * root.osdValue) / 100)
                            radius: 3
                            color: root.osdAccent

                            Behavior on width {
                                NumberAnimation {
                                    duration: 110
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
