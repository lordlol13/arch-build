pragma Singleton
import Quickshell
import QtQuick

Singleton {
    id: root

    readonly property string fontFamily: "JetBrainsMono Nerd Font"
    readonly property int fontSize: 13

    // TokyoNight Palette (high-contrast, glassmorphic dark theme)
    readonly property color bg: "#1a1b26"
    readonly property color bgGlass: Qt.rgba(26 / 255, 27 / 255, 38 / 255, 0.88)
    readonly property color bgAlt: "#24283b"
    readonly property color pillBg: Qt.rgba(26 / 255, 27 / 255, 38 / 255, 0.82)
    readonly property color pillBgHover: Qt.rgba(41 / 255, 46 / 255, 66 / 255, 0.95)
    readonly property color pillBorder: Qt.rgba(122 / 255, 162 / 255, 247 / 255, 0.16)
    readonly property color pillBorderActive: Qt.rgba(122 / 255, 162 / 255, 247 / 255, 0.45)
    readonly property color inputBorder: "#414868"

    readonly property color fg: "#c0caf5"
    readonly property color fgMuted: "#a9b1d6"
    readonly property color fgDim: "#565f89"

    readonly property color blue: "#7aa2f7"
    readonly property color blueBg: Qt.rgba(122 / 255, 162 / 255, 247 / 255, 0.18)
    readonly property color purple: "#bb9af7"
    readonly property color purpleBg: Qt.rgba(187 / 255, 154 / 255, 247 / 255, 0.18)
    readonly property color cyan: "#7dcfff"
    readonly property color green: "#9ece6a"
    readonly property color yellow: "#e0af68"
    readonly property color orange: "#ff9e64"
    readonly property color red: "#f7768e"
}
