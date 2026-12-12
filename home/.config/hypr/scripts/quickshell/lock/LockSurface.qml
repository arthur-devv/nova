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
    }

    // Dark scrim for readable contrast on any wallpaper.
    Rectangle {
        anchors.fill: parent
        color: NovaColors.scrim
        opacity: root.hasWallpaper ? 0.55 : 0
    }

    Column {
        id: content
        anchors.centerIn: parent
        spacing: NovaScale.space("medium")

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.timeText
            color: NovaColors.textPrimary
            font.pixelSize: NovaScale.type("title") * 3
            font.weight: Font.Light
            objectName: "time"
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.dateText
            color: NovaColors.textSecondary
            font.pixelSize: NovaScale.type("section")
            objectName: "date"
        }
        Item { width: 1; height: NovaScale.space("large") }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.displayName
            color: NovaColors.textPrimary
            font.pixelSize: NovaScale.type("title")
            objectName: "name"
        }

        Rectangle {
            id: box
            anchors.horizontalCenter: parent.horizontalCenter
            width: NovaScale.px(320)
            height: NovaScale.px(44)
            radius: NovaScale.radius("control")
            color: NovaColors.surfaceSunken
            border.width: 1
            border.color: input.activeFocus ? NovaColors.focusRing : NovaColors.border
            opacity: root.checking ? 0.6 : 1.0
            transform: Translate { id: shift }

            TextInput {
                id: input
                anchors.fill: parent
                anchors.leftMargin: NovaScale.space("medium")
                anchors.rightMargin: NovaScale.space("medium")
                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.Password
                passwordCharacter: "●"
                color: NovaColors.textPrimary
                font.pixelSize: NovaScale.type("body")
                enabled: !root.checking
                focus: true
                clip: true
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                onAccepted: root._submit()
                Keys.onEscapePressed: input.text = ""
                onEnabledChanged: if (enabled) forceActiveFocus()
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.statusText
            color: root.auth !== null && (root.auth.state === "failed" || root.auth.status !== "" && !root.checking)
                   ? NovaColors.danger : NovaColors.textSecondary
            font.pixelSize: NovaScale.type("detail")
            objectName: "status"
        }
    }

    function _submit() {
        if (auth === null || input.text.length === 0 || checking)
            return
        var password = input.text
        input.text = ""            // the field never keeps the password
        auth.submit(password)
    }

    Component.onCompleted: input.forceActiveFocus()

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
