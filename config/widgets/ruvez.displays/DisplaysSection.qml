pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: section

    property string title
    property bool open: false
    property color textColor
    property color hoverColor
    property color restColor: "transparent"
    property font font
    property font iconFont
    property string chevronClosed
    property string chevronOpen
    property int duration: 150
    property int badge: 0
    property color badgeColor
    property color badgeTextColor
    property int contentSpacing: 6
    property bool animate: false
    default property alias content: body.data

    signal toggled()

    spacing: 0

    Rectangle {
        id: header

        Layout.fillWidth: true
        implicitHeight: 28
        radius: 4
        color: headerArea.containsMouse || header.activeFocus ? section.hoverColor : section.restColor
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: section.badge > 0 ? qsTr("%1, изменений: %2").arg(section.title).arg(section.badge)
                                           : section.title
        Accessible.onPressAction: {
            section.animate = true
            section.toggled()
        }
        Keys.onReturnPressed: {
            section.animate = true
            section.toggled()
        }
        Keys.onSpacePressed: {
            section.animate = true
            section.toggled()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            spacing: 6

            Text {
                text: section.open ? section.chevronOpen : section.chevronClosed
                textFormat: Text.PlainText
                color: section.textColor
                font.family: section.iconFont.family
                font.weight: section.iconFont.weight
                font.variableAxes: section.iconFont.variableAxes
                font.pixelSize: 10
            }

            Text {
                Layout.fillWidth: true
                text: section.title
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: section.textColor
                font: section.font
            }

            Rectangle {
                visible: section.badge > 0
                implicitHeight: 16
                implicitWidth: Math.max(implicitHeight, badgeText.implicitWidth + 10)
                radius: implicitHeight / 2
                color: section.badgeColor

                Text {
                    id: badgeText

                    anchors.centerIn: parent
                    text: String(section.badge)
                    textFormat: Text.PlainText
                    color: section.badgeTextColor
                    font.family: section.font.family
                    font.pixelSize: 11
                    font.weight: 600
                }
            }
        }

        MouseArea {
            id: headerArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                section.animate = true
                section.toggled()
            }
        }
    }

    Item {
        id: holder

        Layout.fillWidth: true
        implicitHeight: section.open ? body.implicitHeight + section.contentSpacing : 0
        clip: sliding.running || !section.open
        visible: implicitHeight > 0

        Behavior on implicitHeight {
            enabled: section.animate

            NumberAnimation {
                id: sliding

                duration: section.duration
                easing.type: Easing.OutCubic
            }
        }

        ColumnLayout {
            id: body

            y: section.contentSpacing
            width: parent.width
            spacing: section.contentSpacing
        }
    }
}
