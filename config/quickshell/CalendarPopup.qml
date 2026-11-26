pragma ComponentBehavior: Bound
import Quickshell
import QtQuick
import QtQuick.Layouts

PopupWindow {
    id: root

    required property var anchorWindow
    required property var anchorItem
    required property var clockDate
    required property var calendarViewDate
    required property var calendarDays

    signal prevMonth()
    signal nextMonth()

    visible: true
    anchor {
        window: root.anchorWindow
        item: root.anchorItem
        edges: Edges.Bottom
        gravity: Edges.Bottom
    }
    implicitWidth: 284
    implicitHeight: calCol.implicitHeight + 28
    color: "transparent"

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: Theme.bgGlass
        border.color: Theme.pillBorderActive
        border.width: 1.5

        ColumnLayout {
            id: calCol
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 14
            }
            spacing: 10

            // Month Navigation Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 7
                    color: prevMouse.containsMouse ? Theme.bgAlt : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "‹"
                        color: Theme.fg
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        font.bold: true
                    }

                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.prevMonth()
                    }
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.formatDateTime(root.calendarViewDate, "MMMM yyyy")
                    color: Theme.blue
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.bold: true
                }

                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 7
                    color: nextMouse.containsMouse ? Theme.bgAlt : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "›"
                        color: Theme.fg
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        font.bold: true
                    }

                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.nextMonth()
                    }
                }
            }

            // Weekday Headers (Mon - Sun)
            GridLayout {
                Layout.fillWidth: true
                columns: 7
                columnSpacing: 4
                rowSpacing: 4

                Repeater {
                    model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                    delegate: Text {
                        id: weekdayText
                        required property string modelData
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: weekdayText.modelData
                        color: (weekdayText.modelData === "Sa" || weekdayText.modelData === "Su") ? Theme.purple : Theme.fgDim
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                    }
                }

                // Day Cells
                Repeater {
                    model: root.calendarDays
                    delegate: Rectangle {
                        id: dayCell
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        radius: 7
                        color: dayCell.modelData.isToday ? Theme.blue : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: dayCell.modelData.day.toString()
                            color: {
                                if (dayCell.modelData.isToday) return Theme.bg;
                                if (!dayCell.modelData.currentMonth) return Theme.fgDim;
                                return Theme.fg;
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: dayCell.modelData.isToday
                        }
                    }
                }
            }

            // Footer with Full Date
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.pillBorder
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Qt.formatDateTime(root.clockDate, "dddd, dd MMMM yyyy")
                color: Theme.fgMuted
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }
        }
    }
}
