//@ pragma UseQApplication
pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Io
import QtQuick

ShellRoot {
    id: root

    Bar {
        id: bar
        onToggleLauncher: launcher.toggle()
        onTogglePowerMenu: launcher.togglePower()
        onToggleWallpaperMenu: launcher.toggleWallpaper()
        onAdjustVolumeRequested: delta => osd.adjustVolume(delta)
        onToggleMuteRequested: osd.toggleMute()
        onShowBrightnessOsd: pct => osd.showBrightness(pct)
        onShowNightLightOsd: active => osd.showNightLight(active)
        onCalendarOpenChanged: {
            if (bar.calendarOpen) {
                launcher.close();
                bar.bluetoothOpen = false;
            }
        }
        onBluetoothOpenChanged: {
            if (bar.bluetoothOpen) {
                launcher.close();
                bar.calendarOpen = false;
            }
        }
    }

    Launcher {
        id: launcher
        onLauncherVisibleChanged: {
            if (launcher.launcherVisible) {
                bar.calendarOpen = false;
                bar.bluetoothOpen = false;
            }
        }
    }

    Notifications {
        id: notifications
    }

    Osd {
        id: osd
        onVolumeUpdated: (vol, muted) => {
            bar.fallbackVolume = vol;
            bar.fallbackMuted = muted;
        }
        onBrightnessUpdated: pct => {
            bar.brightnessPct = pct;
        }
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            launcher.toggle();
        }

        function open(): void {
            launcher.open();
        }

        function close(): void {
            launcher.close();
        }
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            launcher.toggleClipboard();
        }
    }

    IpcHandler {
        target: "wallpaper"

        function toggle(): void {
            launcher.toggleWallpaper();
        }
    }

    IpcHandler {
        target: "power"

        function toggle(): void {
            launcher.togglePower();
        }
    }

    IpcHandler {
        target: "osd"

        function volume(): void {
            osd.triggerVolume();
        }

        function volumeUp(): void {
            osd.adjustVolume(0.05);
        }

        function volumeDown(): void {
            osd.adjustVolume(-0.05);
        }

        function volumeMute(): void {
            osd.toggleMute();
        }

        function mic(): void {
            osd.triggerMic();
        }

        function micMute(): void {
            osd.toggleMicMute();
        }

        function brightness(): void {
            osd.triggerBrightness();
        }
    }

    IpcHandler {
        target: "nightlight"

        function toggle(): void {
            bar.toggleNightLight();
        }
    }

    IpcHandler {
        target: "bluetooth"

        function toggle(): void {
            bar.toggleBluetoothMenu();
        }

        function togglePower(): void {
            bar.toggleBluetoothPower();
        }
    }

    IpcHandler {
        target: "bar"

        function toggle(): void {
            bar.barVisible = !bar.barVisible;
        }
    }

    IpcHandler {
        target: "notifications"

        function dismissAll(): void {
            notifications.dismissAll();
        }

        function toggleDnd(): void {
            notifications.dnd = !notifications.dnd;
        }
    }
}
