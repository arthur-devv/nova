import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import ".."
import "LockLogic.js" as Logic

// Content of the lock screen on one monitor (B3, B5).
Item {
    id: root

    property var auth: null                 // LockAuth
    property string displayName: ""
    property bool capsLock: false           // fed by the shell when detectable
    property date now: clock.date
    property string wallpaperPointer: _cacheDir() + "/nova/theme/wallpaper"
    // Account picture: ~/.face, else ~/.face.icon; the initial is shown without one.
    property var facePaths: [String(Quickshell.env("HOME")) + "/.face", String(Quickshell.env("HOME")) + "/.face.icon"]
    property int _faceIndex: 0
    readonly property bool hasFace: face.status === Image.Ready

    readonly property string wallpaperPath: Logic.wallpaperPath(pointerFile.text())
    readonly property bool hasWallpaper: wallpaper.status === Image.Ready
    readonly property bool twelveHour: Logic.uses12Hour(Qt.locale().timeFormat(Locale.ShortFormat))
    readonly property string timeText: Qt.formatTime(now, twelveHour ? Qt.locale().timeFormat(Locale.ShortFormat) : "HH:mm")
    readonly property string dateText: Qt.formatDate(now, Qt.locale().dateFormat(Locale.LongFormat))
    readonly property bool checking: auth !== null && auth.state === "checking"
    readonly property string statusText: {
        if (auth !== null && auth.status !== "")
            return auth.status
        return capsLock ? "Caps Lock is on" : ""
    }
    readonly property alias field: input
    readonly property alias shake: shakeAnimation
    readonly property alias passwordText: input.text

    function clearField() { input.text = "" }

    function _cacheDir() {
        var v = Quickshell.env("XDG_CACHE_HOME")
        if (typeof v === "string" && v.length > 0 && v.charAt(0) === "/")
            return v
        return String(Quickshell.env("HOME")) + "/.cache"
    }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    FileView {
        id: pointerFile
        path: root.wallpaperPointer
        blockLoading: true
        printErrors: false
    }

    readonly property string fontFamily: "Inter"
    readonly property string initial: displayName.trim() !== "" ? displayName.trim().charAt(0).toUpperCase() : ""
    readonly property bool failedState: auth !== null && (auth.state === "failed" || auth.status !== "" && !checking)

    Rectangle {
        anchors.fill: parent
        color: NovaColors.background
    }

    Image {
        id: wallpaper
        anchors.fill: parent
        source: root.wallpaperPath !== "" ? "file://" + root.wallpaperPath : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: false
        visible: false
        layer.enabled: status === Image.Ready
    }

    MultiEffect {
        anchors.fill: parent
        source: wallpaper
        visible: root.hasWallpaper
        blurEnabled: true
        blur: 1.0
        blurMax: 64
        // Extra spread turns the picture (and the logo in the middle of Nova's
        // wallpapers) into a smooth wash of colour.
        blurMultiplier: 4
        saturation: 0.15
    }

    // Shade: darker at the top and bottom so the clock and the card read on
    // any wallpaper, lighter in the middle so the picture still shows.
    Rectangle {
        anchors.fill: parent
        opacity: root.hasWallpaper ? 1 : 0
        gradient: Gradient {
            GradientStop { position: 0.0; color: NovaColors.alpha(NovaColors.background, 0.72) }
            GradientStop { position: 0.45; color: NovaColors.alpha(NovaColors.background, 0.35) }
            GradientStop { position: 1.0; color: NovaColors.alpha(NovaColors.background, 0.85) }
        }
    }

    Item {
        id: content
        anchors.fill: parent
        opacity: 0
        transform: Translate { id: rise; y: NovaScale.reducedMotionActive ? 0 : NovaScale.px(16) }

        Column {
            id: clockGroup
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.22)
            spacing: NovaScale.px(4)

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.timeText
                color: NovaColors.textPrimary
                font.family: root.fontFamily
                font.pixelSize: NovaScale.px(112)
                font.weight: Font.Light
                font.letterSpacing: -NovaScale.px(3)
                font.features: { "tnum": 1 }
                objectName: "time"
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.dateText
                color: NovaColors.textSecondary
                font.family: root.fontFamily
                font.pixelSize: NovaScale.type("section") + NovaScale.px(2)
                font.weight: Font.Medium
                objectName: "date"
            }
        }

        // Frosted card with the person and the password field.
        Rectangle {
            id: card
            anchors.horizontalCenter: parent.horizontalCenter
            // The top edge stays put when a status line appears below the field.
            y: Math.max(clockGroup.y + clockGroup.height + NovaScale.px(40),
                        Math.round(parent.height * 0.5))
            width: NovaScale.px(380)
            height: cardColumn.implicitHeight + 2 * NovaScale.px(28)
            radius: NovaScale.px(28)
            color: NovaColors.alpha(NovaColors.surface, 0.72)
            border.width: 1
            border.color: NovaColors.alpha(NovaColors.textPrimary, 0.08)

            Column {
                id: cardColumn
                anchors.centerIn: parent
                width: parent.width - 2 * NovaScale.px(28)
                spacing: NovaScale.px(14)

                Rectangle {
                    objectName: "avatar"
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.initial !== "" || root.hasFace
                    width: NovaScale.px(64); height: width; radius: width / 2
                    gradient: Gradient {
                        GradientStop { position: 0; color: NovaColors.mix(NovaColors.accent, "#ffffff", 0.18) }
                        GradientStop { position: 1; color: NovaColors.mix(NovaColors.accent, NovaColors.background, 0.35) }
                    }
                    border.width: 2
                    border.color: NovaColors.alpha(NovaColors.textPrimary, 0.14)
                    Text {
                        anchors.centerIn: parent
                        visible: !root.hasFace
                        text: root.initial
                        color: NovaColors.textOnAccent
                        font.family: root.fontFamily
                        font.pixelSize: NovaScale.px(28)
                        font.weight: Font.DemiBold
                    }
                    Image {
                        id: face
                        objectName: "face"
                        anchors.fill: parent
                        anchors.margins: 2
                        source: root._faceIndex < root.facePaths.length ? "file://" + root.facePaths[root._faceIndex] : ""
                        sourceSize: Qt.size(NovaScale.px(128), NovaScale.px(128))
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        visible: false
                        layer.enabled: status === Image.Ready
                        onStatusChanged: if (status === Image.Error) root._faceIndex++
                    }
                    Item {
                        id: faceMask
                        anchors.fill: face
                        visible: false
                        layer.enabled: true
                        Rectangle { anchors.fill: parent; radius: width / 2 }
                    }
                    MultiEffect {
                        anchors.fill: face
                        source: face
                        visible: root.hasFace
                        maskEnabled: true
                        maskSource: faceMask
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: root.displayName
                    color: NovaColors.textPrimary
                    font.family: root.fontFamily
                    font.pixelSize: NovaScale.type("title")
                    font.weight: Font.DemiBold
                    objectName: "name"
                }

                Rectangle {
                    id: box
                    width: parent.width
                    height: NovaScale.px(48)
                    radius: height / 2
                    color: NovaColors.alpha(NovaColors.surfaceSunken, 0.85)
                    border.width: input.activeFocus ? 2 : 1
                    border.color: root.failedState ? NovaColors.danger
                                  : input.activeFocus ? NovaColors.focusRing : NovaColors.border
                    opacity: root.checking ? 0.6 : 1.0
                    transform: Translate { id: shift }
                    Behavior on border.color { ColorAnimation { duration: NovaScale.reducedMotionActive ? 0 : 150 } }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: NovaScale.px(20)
                        anchors.verticalCenter: parent.verticalCenter
                        visible: input.text.length === 0
                        text: root.checking ? "Checking…" : "Enter password"
                        color: NovaColors.textMuted
                        font.family: root.fontFamily
                        font.pixelSize: NovaScale.type("body")
                        objectName: "placeholder"
                    }

                    TextInput {
                        id: input
                        anchors.fill: parent
                        anchors.leftMargin: NovaScale.px(20)
                        anchors.rightMargin: go.width + NovaScale.px(8)
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "•"
                        color: NovaColors.textPrimary
                        font.family: root.fontFamily
                        font.pixelSize: NovaScale.type("body")
                        font.letterSpacing: NovaScale.px(3)
                        enabled: !root.checking
                        focus: true
                        clip: true
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                        onAccepted: root._submit()
                        Keys.onEscapePressed: input.text = ""
                        onEnabledChanged: if (enabled) forceActiveFocus()
                    }

                    // Unlock button: fills with the accent once something is typed.
                    Rectangle {
                        id: go
                        objectName: "unlockButton"
                        anchors.right: parent.right
                        anchors.rightMargin: NovaScale.px(6)
                        anchors.verticalCenter: parent.verticalCenter
                        width: NovaScale.px(36); height: width; radius: width / 2
                        color: input.text.length > 0 ? NovaColors.accent : NovaColors.alpha(NovaColors.textPrimary, 0.08)
                        Behavior on color { ColorAnimation { duration: NovaScale.reducedMotionActive ? 0 : 150 } }
                        Text {
                            anchors.centerIn: parent
                            text: "→"
                            color: input.text.length > 0 ? NovaColors.textOnAccent : NovaColors.textMuted
                            font.family: root.fontFamily
                            font.pixelSize: NovaScale.px(18)
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { root._submit(); input.forceActiveFocus() }
                        }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: root.statusText
                    visible: text !== ""
                    color: root.failedState ? NovaColors.danger : NovaColors.textSecondary
                    font.family: root.fontFamily
                    font.pixelSize: NovaScale.type("detail")
                    font.weight: Font.Medium
                    objectName: "status"
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: NovaScale.px(28)
            text: "Locked"
            color: NovaColors.textMuted
            font.family: root.fontFamily
            font.pixelSize: NovaScale.type("detail")
            font.weight: Font.Medium
            font.letterSpacing: NovaScale.px(2)
            font.capitalization: Font.AllUppercase
            objectName: "lockedHint"
        }
    }

    // Entrance: fade and rise; instant with Reduced Motion.
    ParallelAnimation {
        id: entrance
        NumberAnimation { target: content; property: "opacity"; to: 1; duration: NovaScale.reducedMotionActive ? 0 : 420; easing.type: Easing.OutCubic }
        NumberAnimation { target: rise; property: "y"; to: 0; duration: NovaScale.reducedMotionActive ? 0 : 420; easing.type: Easing.OutCubic }
    }

    function _submit() {
        if (auth === null || input.text.length === 0 || checking)
            return
        var password = input.text
        input.text = ""            // the field never keeps the password
        auth.submit(password)
    }

    Component.onCompleted: { input.forceActiveFocus(); entrance.start() }

    SequentialAnimation {
        id: shakeAnimation
        NumberAnimation { target: shift; property: "x"; to: -NovaScale.px(12); duration: 50 }
        NumberAnimation { target: shift; property: "x"; to: NovaScale.px(12); duration: 80 }
        NumberAnimation { target: shift; property: "x"; to: -NovaScale.px(8); duration: 70 }
        NumberAnimation { target: shift; property: "x"; to: 0; duration: 50 }
    }

    Connections {
        target: root.auth
        ignoreUnknownSignals: true
        function onStateChanged() {
            if (root.auth.state === "failed") {
                input.text = ""
                if (!NovaScale.reducedMotionActive)
                    shakeAnimation.restart()
            }
        }
    }
}
