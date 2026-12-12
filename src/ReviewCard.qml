import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: card

    property bool anchored: false
    property alias content: body.data
    property string heading: qsTr("WaniKani reviews")
    signal dismiss()

    title: heading
    width: Math.min(387, Screen.desktopAvailableWidth - 40)
    height: Math.min(440, Screen.desktopAvailableHeight - 40)
    minimumWidth: 300
    minimumHeight: 300
    color: "transparent"
    flags: anchored ? Qt.Window | Qt.FramelessWindowHint : Qt.Window
    visible: false
    onClosing: (event) => {
        event.accepted = false
        dismiss()
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(card.palette.window, 0.88)
        border.color: card.palette.mid

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 6
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 6
                Layout.rightMargin: 2

                Image {
                    source: "wknotify.svg"
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                }

                Label {
                    text: card.heading
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                ToolButton {
                    text: "×"
                    font.pixelSize: 22
                    Accessible.name: qsTr("Hide review")
                    ToolTip.visible: hovered
                    ToolTip.text: Accessible.name
                    onClicked: card.dismiss()
                }
            }

            Item {
                id: body
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        onActivated: card.dismiss()
    }
}
