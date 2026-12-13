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

    readonly property var destination: popups ? popups.destination(uid, info.appName) : null
    readonly property string workspaceLabel: {
        if (!destination || !(destination.workspace > 0)) return ""
        const id = destination.workspace
        const name = AuroraControl.workspaceName(id)
        return name ? id + " · " + name : "Workspace " + id
    }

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
    Accessible.role: Accessible.Button
    Accessible.onPressAction: popups.activate(uid)
    Accessible.description: workspaceLabel ? "Switch to " + workspaceLabel : ""
    Accessible.name: info.appName + ". " + info.summary

    readonly property color accent: critical ? NovaColors.danger : NovaColors.accent
    HoverHandler { id: hover }

    Rectangle {
        id: panel
        width: parent.width
        implicitHeight: content.implicitHeight + NovaScale.px(26)
        radius: NovaScale.px(17)
        color: Qt.tint(NovaColors.surface, Qt.alpha(card.accent, cardMouse.pressed ? 0.16 : hover.hovered ? 0.10 : 0.035))
        border.width: 1
        border.color: hover.hovered || card.critical ? card.accent : Qt.alpha(NovaColors.textPrimary, 0.18)
        Behavior on color { ColorAnimation { duration: NovaScale.motion("exit") } }
        Behavior on border.color { ColorAnimation { duration: NovaScale.motion("exit") } }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: card.popups.activate(card.uid)
        }

        RowLayout {
            id: content
            x: NovaScale.px(15)
            y: NovaScale.px(11)
            width: parent.width - x - NovaScale.px(12)
            spacing: NovaScale.px(13)

            Rectangle {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: NovaScale.px(4)
                Layout.preferredWidth: NovaScale.px(46)
                Layout.preferredHeight: Layout.preferredWidth
                radius: NovaScale.px(14)
                color: Qt.alpha(card.accent, 0.11)
                border.color: Qt.alpha(card.accent, 0.14)
                Image {
                    id: iconView
                    anchors.centerIn: parent
                    width: NovaScale.icon("application")
                    height: width
                    sourceSize: Qt.size(width * 2, height * 2)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    readonly property url bell: Qt.resolvedUrl("../icons/notifications-accent.svg")
                    property bool failed: false
                    readonly property string wanted: card.info.iconSource
                    onWantedChanged: failed = false
                    onStatusChanged: if (status === Image.Error) failed = true
                    source: failed || card.info.iconKind === "generic" ? bell : wanted
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: NovaScale.space("unit")

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        id: appLabel
                        Layout.fillWidth: true
                        text: card.info.appName || "Notification"
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        color: card.accent
                        font.pixelSize: NovaScale.type("detail")
                    }
                    Rectangle {
                        visible: card.workspaceLabel !== ""
                        Layout.maximumWidth: content.width * 0.38
                        implicitWidth: destinationText.implicitWidth + NovaScale.px(16)
                        implicitHeight: destinationText.implicitHeight + NovaScale.px(6)
                        radius: height / 2
                        color: Qt.alpha(card.accent, 0.12)
                        Text {
                            id: destinationText
                            anchors.centerIn: parent
                            width: parent.width - NovaScale.px(16)
                            text: card.workspaceLabel
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: card.accent
                            font.pixelSize: NovaScale.font(12)
                            font.weight: Font.Medium
                        }
                    }
                    Text {
                        text: card.relTime
                        color: NovaColors.textSecondary
                        font.pixelSize: NovaScale.font(12)
                    }
                    Rectangle {
                        Layout.preferredWidth: NovaScale.icon("small") + NovaScale.space("small")
                        Layout.preferredHeight: Layout.preferredWidth
                        radius: width / 2
                        color: closeMouse.containsMouse ? Qt.alpha(card.accent, 0.18) : "transparent"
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
                    font.pixelSize: NovaScale.font(16)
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
                    lineHeight: 1.12
                    font.pixelSize: NovaScale.font(14)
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
                            implicitWidth: Math.min(parent.width, label.implicitWidth + NovaScale.px(24))
                            implicitHeight: label.implicitHeight + NovaScale.px(14)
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
                                width: parent.width - NovaScale.px(20)
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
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

    // A short glide keeps the text legible and the close button within reach.
    property real exitOpacity: 1
    opacity: exitOpacity * (1 - Math.max(0, x) / Math.max(1, slideIn.from))
    layer.enabled: slideIn.running || fadeOut.running
    NumberAnimation {
        id: slideIn
        target: card
        property: "x"
        from: NovaScale.px(24)
        to: 0
        duration: NovaScale.motion("panel")
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: fadeOut
        target: card
        property: "exitOpacity"
        to: 0
        duration: NovaScale.motion("exit")
        easing.type: Easing.InQuad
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
