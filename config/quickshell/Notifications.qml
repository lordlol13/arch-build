pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts

Scope {
    id: root

    property bool dnd: false

    function sanitizeBody(raw) {
        if (!raw) return "";
        let s = String(raw);
        // Preserve valid HTML entities while escaping stray '&'
        s = s.replace(/&(?!(amp|lt|gt|quot|apos|#\d+|#x[0-9a-fA-F]+);)/g, "&amp;");
        // Escape '<' unless it opens a safe Freedesktop notification markup tag
        s = s.replace(/<(?!\/?(?:b|i|u|a(?:\s+[^>]*)?|br\s*\/?)>)/gi, "&lt;");
        return s;
    }

    function dismissAll() {
        const list = notifServer.trackedNotifications.values.slice();
        for (let i = 0; i < list.length; i++) {
            if (list[i]) {
                list[i].dismiss();
            }
        }
    }

    NotificationServer {
        id: notifServer
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        actionsSupported: true
        imageSupported: true

        onNotification: notif => {
            if (!root.dnd) {
                notif.tracked = true;
            }
        }
    }

    PanelWindow {
        id: notifWindow
        visible: !root.dnd && notifServer.trackedNotifications.values.length > 0

        anchors {
            top: true
            right: true
        }

        margins {
            top: 48
            right: 12
        }

        implicitWidth: 360
        implicitHeight: Math.min(600, Math.max(1, notifColumn.implicitHeight))
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "quickshell-notifications"
        exclusionMode: ExclusionMode.Ignore

        Flickable {
            anchors.fill: parent
            contentWidth: width
            contentHeight: notifColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: notifColumn
                width: 360
                spacing: 8

            Repeater {
                model: notifServer.trackedNotifications

                delegate: Rectangle {
                    id: notifCard
                    required property var modelData

                    Layout.fillWidth: true
                    implicitHeight: cardContent.implicitHeight + 24
                    radius: 10
                    color: Qt.rgba(26 / 255, 27 / 255, 38 / 255, 0.95)
                    border.width: 2
                    border.color: {
                        if (!notifCard.modelData) return Theme.blue;
                        if (notifCard.modelData.urgency === NotificationUrgency.Critical) return Theme.red;
                        if (notifCard.modelData.urgency === NotificationUrgency.Low) return Theme.fgDim;
                        return Theme.blue;
                    }

                    Timer {
                        id: expireTimer
                        interval: {
                            if (!notifCard.modelData) return 5000;
                            if (notifCard.modelData.expireTimeout > 0) {
                                return notifCard.modelData.expireTimeout <= 100
                                    ? notifCard.modelData.expireTimeout * 1000
                                    : notifCard.modelData.expireTimeout;
                            }
                            return notifCard.modelData.urgency === NotificationUrgency.Critical ? 10000 : 5000;
                        }
                        running: notifCard.modelData !== null && !cardMouse.containsMouse
                        repeat: false
                        onTriggered: {
                            if (notifCard.modelData) {
                                notifCard.modelData.expire();
                            }
                        }
                    }

                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (notifCard.modelData) {
                                notifCard.modelData.dismiss();
                            }
                        }
                    }

                    ColumnLayout {
                        id: cardContent
                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                            margins: 12
                        }
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            IconImage {
                                visible: source !== ""
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                implicitSize: 20
                                source: {
                                    if (!notifCard.modelData) return "";
                                    if (notifCard.modelData.image) return notifCard.modelData.image;
                                    if (notifCard.modelData.appIcon) return Quickshell.iconPath(notifCard.modelData.appIcon, true);
                                    return "";
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: notifCard.modelData ? (notifCard.modelData.summary || notifCard.modelData.appName || "Notification") : ""
                                color: Theme.fg
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: notifCard.modelData && notifCard.modelData.appName !== ""
                                text: notifCard.modelData ? notifCard.modelData.appName : ""
                                color: Theme.blue
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }

                            Text {
                                text: "󰅖"
                                color: Theme.fgDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 13

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (notifCard.modelData) {
                                            notifCard.modelData.dismiss();
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            visible: notifCard.modelData && notifCard.modelData.body !== ""
                            Layout.fillWidth: true
                            text: notifCard.modelData ? root.sanitizeBody(notifCard.modelData.body) : ""
                            color: Theme.fgMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            textFormat: Text.StyledText
                        }

                        RowLayout {
                            visible: notifCard.modelData && notifCard.modelData.actions && notifCard.modelData.actions.length > 0
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: notifCard.modelData ? notifCard.modelData.actions : []

                                delegate: Rectangle {
                                    id: actionBtn
                                    required property var modelData
                                    Layout.preferredHeight: 24
                                    Layout.preferredWidth: actionLabel.implicitWidth + 16
                                    radius: 6
                                    color: actionMouse.containsMouse ? Theme.blue : Theme.bgAlt
                                    border.color: Theme.inputBorder
                                    border.width: 1

                                    Text {
                                        id: actionLabel
                                        anchors.centerIn: parent
                                        text: actionBtn.modelData ? actionBtn.modelData.text : ""
                                        color: actionMouse.containsMouse ? Theme.bg : Theme.fg
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                    }

                                    MouseArea {
                                        id: actionMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (actionBtn.modelData) {
                                                actionBtn.modelData.invoke();
                                            }
                                            if (notifCard.modelData && !notifCard.modelData.resident) {
                                                notifCard.modelData.dismiss();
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
    }
}
