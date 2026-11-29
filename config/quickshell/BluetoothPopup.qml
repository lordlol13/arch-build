pragma ComponentBehavior: Bound
import Quickshell
import QtQuick
import QtQuick.Layouts

PopupWindow {
    id: root

    required property var anchorWindow
    required property var anchorItem
    required property var barRoot

    visible: true
    anchor {
        window: root.anchorWindow
        item: root.anchorItem
        edges: Edges.Bottom
        gravity: Edges.Bottom
    }
    implicitWidth: 350
    implicitHeight: Math.min(540, btPopupCol.implicitHeight + 28)
    color: "transparent"

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: Theme.bgGlass
        border.color: Theme.pillBorderActive
        border.width: 1.5

        ColumnLayout {
            id: btPopupCol
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 14
            }
            spacing: 12

            // HEADER: Icon, Title, Scan Button, Power Toggle
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "󰂯"
                    color: root.barRoot.btPowered ? Theme.blue : Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 18
                    font.bold: true
                }

                Text {
                    text: "Bluetooth"
                    color: Theme.fg
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.bold: true
                }

                Item { Layout.fillWidth: true }

                // Scan / Refresh Button (only if powered)
                Rectangle {
                    visible: root.barRoot.btPowered
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: scanRow.implicitWidth + 16
                    radius: 7
                    color: root.barRoot.btDiscovering ? Theme.blueBg : (scanMouse.containsMouse ? Theme.bgAlt : "transparent")
                    border.color: root.barRoot.btDiscovering ? Theme.blue : Theme.pillBorder
                    border.width: 1

                    RowLayout {
                        id: scanRow
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            text: root.barRoot.btDiscovering ? "󰑐" : "󰂰"
                            color: root.barRoot.btDiscovering ? Theme.blue : Theme.fgMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                        }

                        Text {
                            text: root.barRoot.btDiscovering ? "Scanning" : "Scan"
                            color: root.barRoot.btDiscovering ? Theme.blue : Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    MouseArea {
                        id: scanMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.barRoot.btDiscovering) {
                                root.barRoot.stopBluetoothScan();
                            } else {
                                root.barRoot.startBluetoothScan();
                            }
                        }
                    }
                }

                // Power Toggle Pill
                Rectangle {
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: powerToggleRow.implicitWidth + 16
                    radius: 7
                    color: root.barRoot.btPowered ? Theme.green : Theme.bgAlt
                    opacity: pwrMouse.containsMouse ? 0.9 : 1.0

                    RowLayout {
                        id: powerToggleRow
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            text: root.barRoot.btPowered ? "On" : "Off"
                            color: root.barRoot.btPowered ? Theme.bg : Theme.fgMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    MouseArea {
                        id: pwrMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.barRoot.toggleBluetoothPower()
                    }
                }
            }

            // ACTION PENDING / ERROR BANNER
            Rectangle {
                readonly property bool isError: !root.barRoot.btActionPending && root.barRoot.btStatusMessage.indexOf("Failed:") === 0
                visible: root.barRoot.btActionPending || root.barRoot.btStatusMessage !== ""
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(28, btBannerText.implicitHeight + 12)
                radius: 6
                color: isError ? Qt.rgba(247 / 255, 118 / 255, 142 / 255, 0.15) : Qt.rgba(224 / 255, 175 / 255, 104 / 255, 0.15)
                border.color: isError ? Theme.red : Theme.yellow
                border.width: 1

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 10
                        rightMargin: 10
                    }
                    spacing: 6

                    Text {
                        text: parent.parent.isError ? "󰅙" : "󱥸"
                        color: parent.parent.isError ? Theme.red : Theme.yellow
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }

                    Text {
                        id: btBannerText
                        Layout.fillWidth: true
                        text: root.barRoot.btStatusMessage
                        color: Theme.fg
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
            }

            // AIRPODS PAIRING TIP BANNER
            Rectangle {
                visible: root.barRoot.btPowered && !root.barRoot.btConnected && root.barRoot.btDiscovering
                Layout.fillWidth: true
                Layout.preferredHeight: tipText.implicitHeight + 14
                radius: 8
                color: Qt.rgba(187 / 255, 154 / 255, 247 / 255, 0.12)
                border.color: Theme.purple
                border.width: 1

                RowLayout {
                    anchors {
                        fill: parent
                        margins: 7
                    }
                    spacing: 8

                    Text {
                        text: "󰥰"
                        color: Theme.purple
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                    }

                    Text {
                        id: tipText
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: "Pair AirPods: Put both in case, keep lid open, hold back button until light pulses white."
                        color: Theme.fgMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                }
            }

            // BLUETOOTH OFF PLACEHOLDER
            ColumnLayout {
                visible: !root.barRoot.btPowered
                Layout.fillWidth: true
                Layout.preferredHeight: 120
                spacing: 8

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "󰂲"
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 36
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Bluetooth is disabled"
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: 120
                    radius: 8
                    color: Theme.blue
                    opacity: enableMouse.containsMouse ? 0.9 : 1.0

                    Text {
                        anchors.centerIn: parent
                        text: "Enable"
                        color: Theme.bg
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                    }

                    MouseArea {
                        id: enableMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.barRoot.toggleBluetoothPower()
                    }
                }
            }

            // DEVICE LISTINGS (Scrollable)
            Flickable {
                id: btFlickable
                visible: root.barRoot.btPowered
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(380, deviceCol.implicitHeight)
                contentHeight: deviceCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                WheelHandler {
                    target: btFlickable
                }

                ColumnLayout {
                    id: deviceCol
                    width: parent.width
                    spacing: 10

                    // 1. CONNECTED DEVICES
                    ColumnLayout {
                        visible: root.barRoot.btConnectedDevices.length > 0
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "CONNECTED (" + root.barRoot.btConnectedDevices.length + ")"
                            color: Theme.blue
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Repeater {
                            model: root.barRoot.btConnectedDevices
                            delegate: Rectangle {
                                id: connDevItem
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 46
                                radius: 8
                                color: Theme.bgAlt
                                border.color: Theme.blue
                                border.width: 1

                                RowLayout {
                                    anchors {
                                        fill: parent
                                        leftMargin: 10
                                        rightMargin: 8
                                    }
                                    spacing: 8

                                    Text {
                                        text: connDevItem.modelData.icon || "󰂱"
                                        color: Theme.blue
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 18
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            text: connDevItem.modelData.alias || connDevItem.modelData.name || connDevItem.modelData.mac
                                            color: Theme.fg
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            font.bold: true
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        RowLayout {
                                            spacing: 6

                                            Rectangle {
                                                Layout.preferredWidth: 6
                                                Layout.preferredHeight: 6
                                                radius: 3
                                                color: Theme.green
                                            }

                                            Text {
                                                text: {
                                                    let s = "Connected";
                                                    if (connDevItem.modelData.battery !== undefined && connDevItem.modelData.battery >= 0) {
                                                        s += " • " + connDevItem.modelData.battery + "% 󰥉";
                                                    }
                                                    return s;
                                                }
                                                color: Theme.green
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                            }
                                        }
                                    }

                                    // Disconnect Button
                                    Rectangle {
                                        Layout.preferredHeight: 26
                                        Layout.preferredWidth: disconText.implicitWidth + 14
                                        radius: 6
                                        color: disconMouse.containsMouse ? Qt.rgba(247 / 255, 118 / 255, 142 / 255, 0.25) : Theme.pillBg
                                        border.color: disconMouse.containsMouse ? Theme.red : Theme.pillBorder
                                        border.width: 1

                                        Text {
                                            id: disconText
                                            anchors.centerIn: parent
                                            text: "Disconnect"
                                            color: disconMouse.containsMouse ? Theme.red : Theme.fgMuted
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: disconMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.barRoot.disconnectBluetoothDevice(connDevItem.modelData.mac, connDevItem.modelData.alias || connDevItem.modelData.name)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 2. PAIRED DEVICES
                    ColumnLayout {
                        visible: root.barRoot.btPairedDevices.length > 0
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "SAVED DEVICES (" + root.barRoot.btPairedDevices.length + ")"
                            color: Theme.fgDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Repeater {
                            model: root.barRoot.btPairedDevices
                            delegate: Rectangle {
                                id: pairedDevItem
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 42
                                radius: 8
                                color: pairedItemMouse.containsMouse ? Theme.pillBgHover : Theme.pillBg
                                border.color: Theme.pillBorder
                                border.width: 1

                                RowLayout {
                                    anchors {
                                        fill: parent
                                        leftMargin: 10
                                        rightMargin: 8
                                    }
                                    spacing: 8

                                    Text {
                                        text: pairedDevItem.modelData.icon || "󰂯"
                                        color: pairedDevItem.modelData.is_airpods ? Theme.purple : Theme.fgMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 16
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            text: pairedDevItem.modelData.alias || pairedDevItem.modelData.name || pairedDevItem.modelData.mac
                                            color: Theme.fg
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            text: pairedDevItem.modelData.mac
                                            color: Theme.fgDim
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                        }
                                    }

                                    // Connect Button
                                    Rectangle {
                                        Layout.preferredHeight: 24
                                        Layout.preferredWidth: conText.implicitWidth + 12
                                        radius: 6
                                        color: conMouse.containsMouse ? Theme.blue : Theme.blueBg
                                        border.color: Theme.blue
                                        border.width: 1

                                        Text {
                                            id: conText
                                            anchors.centerIn: parent
                                            text: "Connect"
                                            color: conMouse.containsMouse ? Theme.bg : Theme.blue
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: conMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.barRoot.connectBluetoothDevice(pairedDevItem.modelData.mac, pairedDevItem.modelData.alias || pairedDevItem.modelData.name)
                                        }
                                    }

                                    // Remove / Forget Button
                                    Rectangle {
                                        Layout.preferredHeight: 24
                                        Layout.preferredWidth: 24
                                        radius: 6
                                        color: rmMouse.containsMouse ? Qt.rgba(247 / 255, 118 / 255, 142 / 255, 0.2) : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰅖"
                                            color: rmMouse.containsMouse ? Theme.red : Theme.fgDim
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                        }

                                        MouseArea {
                                            id: rmMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.barRoot.removeBluetoothDevice(pairedDevItem.modelData.mac, pairedDevItem.modelData.alias || pairedDevItem.modelData.name)
                                        }
                                    }
                                }

                                MouseArea {
                                    id: pairedItemMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    z: -1
                                }
                            }
                        }
                    }

                    // 3. DISCOVERED DEVICES
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: "DISCOVERED DEVICES"
                                color: Theme.fgDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: root.barRoot.btDiscovering
                                text: "󰑐 Searching..."
                                color: Theme.blue
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                            }
                        }

                        // Empty State
                        Rectangle {
                            visible: root.barRoot.btDiscoveredDevices.length === 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: 60
                            radius: 8
                            color: Theme.pillBg
                            border.color: Theme.pillBorder
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: root.barRoot.btDiscovering ? "Scanning for nearby devices..." : "Click 'Scan' to discover AirPods or other devices"
                                color: Theme.fgDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }
                        }

                        Repeater {
                            model: root.barRoot.btDiscoveredDevices
                            delegate: Rectangle {
                                id: discDevItem
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 42
                                radius: 8
                                color: discDevItem.modelData.is_airpods
                                    ? Qt.rgba(187 / 255, 154 / 255, 247 / 255, 0.12)
                                    : (discMouse.containsMouse ? Theme.pillBgHover : Theme.pillBg)
                                border.color: discDevItem.modelData.is_airpods ? Theme.purple : Theme.pillBorder
                                border.width: 1

                                RowLayout {
                                    anchors {
                                        fill: parent
                                        leftMargin: 10
                                        rightMargin: 8
                                    }
                                    spacing: 8

                                    Text {
                                        text: discDevItem.modelData.icon || "󰂯"
                                        color: discDevItem.modelData.is_airpods ? Theme.purple : Theme.fgMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 16
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        RowLayout {
                                            spacing: 6

                                            Text {
                                                text: discDevItem.modelData.name || discDevItem.modelData.mac
                                                color: discDevItem.modelData.is_airpods ? Theme.purple : Theme.fg
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                font.bold: discDevItem.modelData.is_airpods
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Rectangle {
                                                visible: discDevItem.modelData.is_airpods
                                                Layout.preferredHeight: 16
                                                Layout.preferredWidth: airpodBadgeText.implicitWidth + 8
                                                radius: 4
                                                color: Theme.purple
                                                Text {
                                                    id: airpodBadgeText
                                                    anchors.centerIn: parent
                                                    text: "AirPods"
                                                    color: Theme.bg
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 9
                                                    font.bold: true
                                                }
                                            }
                                        }

                                        Text {
                                            text: discDevItem.modelData.mac
                                            color: Theme.fgDim
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                        }
                                    }

                                    // Pair Button
                                    Rectangle {
                                        Layout.preferredHeight: 24
                                        Layout.preferredWidth: pairText.implicitWidth + 14
                                        radius: 6
                                        color: pairMouse.containsMouse
                                            ? (discDevItem.modelData.is_airpods ? Theme.purple : Theme.blue)
                                            : (discDevItem.modelData.is_airpods ? Theme.purpleBg : Theme.blueBg)
                                        border.color: discDevItem.modelData.is_airpods ? Theme.purple : Theme.blue
                                        border.width: 1

                                        Text {
                                            id: pairText
                                            anchors.centerIn: parent
                                            text: "Pair"
                                            color: pairMouse.containsMouse
                                                ? Theme.bg
                                                : (discDevItem.modelData.is_airpods ? Theme.purple : Theme.blue)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: pairMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.barRoot.pairBluetoothDevice(discDevItem.modelData.mac, discDevItem.modelData.name)
                                        }
                                    }
                                }

                                MouseArea {
                                    id: discMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    z: -1
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
