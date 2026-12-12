import QtQuick
import QtQuick.Layouts
import "../"
import "NotificationPopupLogic.js" as Logic

// One popup card (CR-014 B3). Pure view: `popups` supplies the data and
// receives the user's choices.
Item {
    id: card

    required property var popups
    required property int uid
    required property int rev        // bumped by popups when content changes
    required property bool closing

    readonly property var info: { card.rev; return card.popups ? card.popups.snapshot(card.uid) : card.empty }
    readonly property var empty: ({ summary: "", body: "", bodyMarkup: "", appName: "", iconSource: "", urgency: "normal", receivedAt: 0, actions: [] })
    readonly property bool critical: info.urgency === "critical"
    readonly property string relTime: popups ? Logic.relativeTime(popups.nowMs - info.receivedAt) : ""

    readonly property alias slideAnimation: slideIn
    readonly property alias fadeAnimation: fadeOut
    readonly property alias summaryText: summaryLabel
    readonly property alias bodyText: bodyLabel
    readonly property alias iconImage: iconView
    readonly property alias appNameText: appLabel
    readonly property alias closeArea: closeMouse
    readonly property alias cardArea: cardMouse
    readonly property alias actionButtons: actionRepeater

    width: popups ? popups.cardWidth : 0
    implicitHeight: panel.implicitHeight
    height: implicitHeight
    Accessible.role: Accessible.Pane
    Accessible.name: info.summary

    // Calm, subtle shadow without GPU effects.
    Rectangle {
        anchors.fill: panel
        anchors.topMargin: NovaScale.px(2)
        anchors.leftMargin: NovaScale.px(1)
        anchors.rightMargin: NovaScale.px(1)
        anchors.bottomMargin: -NovaScale.px(3)
        radius: panel.radius
        color: Qt.rgba(0, 0, 0, 0.14)
    }

    Rectangle {
        id: panel
        width: parent.width
        implicitHeight: content.implicitHeight + 2 * NovaScale.space("small") + NovaScale.px(4)
        radius: NovaScale.radius("card")
        color: NovaColors.surface
        border.width: 1
        border.color: NovaColors.border
        clip: true

        Rectangle {
            id: edge
            width: NovaScale.px(4)
            height: parent.height
            color: card.critical ? NovaColors.danger
                 : card.info.urgency === "low" ? NovaColors.textMuted : NovaColors.accent
        }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: card.popups.activate(card.uid)
        }

        RowLayout {
            id: content
            x: edge.width + NovaScale.space("small")
            y: NovaScale.space("small") + NovaScale.px(2)
            width: parent.width - x - NovaScale.space("small")
            spacing: NovaScale.space("small")

            Image {
                id: iconView
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: NovaScale.icon("application")
                Layout.preferredHeight: NovaScale.icon("application")
                sourceSize.width: width
                sourceSize.height: height
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                // Icon themes differ between systems: the generic case and any
                // icon that fails to load use Nova's own bell instead of the
                // "missing image" placeholder.
                readonly property url bell: Qt.resolvedUrl("../icons/notifications-accent.svg")
                property bool failed: false
                readonly property string wanted: card.info.iconSource
                onWantedChanged: failed = false
                onStatusChanged: if (status === Image.Error) failed = true
                source: failed || card.info.iconKind === "generic" ? bell : wanted
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: NovaScale.space("unit")

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        id: appLabel
                        Layout.fillWidth: true
                        text: card.info.appName + " · " + card.relTime
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        color: NovaColors.textSecondary
                        font.pixelSize: NovaScale.type("detail")
                    }
                    Rectangle {
                        Layout.preferredWidth: NovaScale.icon("small") + NovaScale.space("small")
                        Layout.preferredHeight: Layout.preferredWidth
                        radius: width / 2
                        color: closeMouse.containsMouse ? NovaColors.surfaceRaised : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: "Close notification"
                        Accessible.onPressAction: card.popups.closeCard(card.uid)
                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            color: NovaColors.textSecondary
                            font.pixelSize: NovaScale.type("section")
                        }
                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: card.popups.closeCard(card.uid)
                        }
                    }
                }

                Text {
                    id: summaryLabel
                    Layout.fillWidth: true
                    text: card.info.summary
                    textFormat: Text.PlainText
                    font.bold: true
                    font.pixelSize: NovaScale.type("body")
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    color: NovaColors.textPrimary
                    visible: text !== ""
                }

                Text {
                    id: bodyLabel
                    Layout.fillWidth: true
                    text: card.info.bodyMarkup
                    textFormat: Text.StyledText
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    color: NovaColors.textSecondary
                    linkColor: NovaColors.accent
                    font.pixelSize: NovaScale.type("detail")
                    visible: text !== ""
                    onLinkActivated: link => card.popups.openLink(link)
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: NovaScale.space("small")
                    visible: actionRepeater.count > 0
                    Repeater {
                        id: actionRepeater
                        model: card.info.actions
                        delegate: Rectangle {
                            id: button
                            required property var modelData
                            implicitWidth: label.implicitWidth + 2 * NovaScale.space("small")
                            implicitHeight: label.implicitHeight + NovaScale.space("small")
                            radius: NovaScale.radius("control")
                            color: buttonMouse.containsMouse ? NovaColors.surfaceRaised : NovaColors.surfaceSunken
                            border.width: 1
                            border.color: NovaColors.border
                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.text
                            Accessible.onPressAction: card.popups.invokeAction(card.uid, modelData.id)
                            Text {
                                id: label
                                anchors.centerIn: parent
                                text: button.modelData.text
                                textFormat: Text.PlainText
                                color: NovaColors.textPrimary
                                font.pixelSize: NovaScale.type("detail")
                            }
                            MouseArea {
                                id: buttonMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: card.popups.invokeAction(card.uid, button.modelData.id)
                            }
                        }
                    }
                }
            }
        }
    }

    // B6 motion: slide in from the right, fade out. Instant when reduced.
    NumberAnimation {
        id: slideIn
        target: card
        property: "x"
        from: card.popups ? card.popups.cardWidth + card.popups.marginRight : 0
        to: 0
        duration: NovaScale.motion("panel")
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: fadeOut
        target: card
        property: "opacity"
        to: 0
        duration: NovaScale.motion("exit")
    }
    onYChanged: if (popups) popups.updateInputRects()
    onHeightChanged: if (popups) popups.updateInputRects()
    onClosingChanged: if (closing && fadeOut.duration > 0) fadeOut.start()

    Component.onCompleted: {
        popups.registerCard(uid, card)
        if (slideIn.duration > 0) {
            card.x = slideIn.from
            slideIn.start()
        }
    }
    Component.onDestruction: if (popups && typeof popups.unregisterCard === "function") popups.unregisterCard(uid, card)
}
