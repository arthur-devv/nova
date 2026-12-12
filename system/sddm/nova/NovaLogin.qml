import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Nova login screen. All SDDM objects are injected as properties so the item
// can be tested headless with stubs (see tests/sddm-theme).
Item {
    id: root

    property var sddmApi: null
    property var userModelApi: null
    property var sessionModelApi: null
    property var keyboardApi: null
    property var cfg: null
    property var textConstantsApi: null

    // ---- configuration (strings from theme.conf, validated, defaults as in B9)
    function cfgValue(key) {
        try { return cfg ? cfg[key] : undefined } catch (e) { return undefined }
    }
    function boolCfg(key, def) {
        var s = String(cfgValue(key)).toLowerCase()
        if (s === "true") return true
        if (s === "false") return false
        return def
    }
    function colorCfg(key, def) {
        var v = cfgValue(key)
        return (typeof v === "string" && /^#[0-9a-fA-F]{6}$/.test(v)) ? v : def
    }
    function textCfg(key, def) {
        var v = cfgValue(key)
        return (typeof v === "string" && v.trim() !== "") ? v.trim() : def
    }

    readonly property bool clock24: boolCfg("clock24", true)
    readonly property bool allowManualUser: boolCfg("allowManualUser", false)
    readonly property bool animationsOn: boolCfg("animations", true)
    readonly property string typeface: textCfg("typeface", "Inter")
    readonly property color colorBackdrop: colorCfg("colorBackdrop", "#1b1e25")
    readonly property color colorBase: colorCfg("colorBase", "#23262e")
    readonly property color colorSurface: colorCfg("colorSurface", "#2c3039")
    readonly property color colorText: colorCfg("colorText", "#eef0f6")
    readonly property color colorMuted: colorCfg("colorMuted", "#c2c7d3")
    readonly property color colorAccent: colorCfg("colorAccent", "#9db2e0")
    readonly property color colorError: colorCfg("colorError", "#e08f9b")

    // Background image: only a plain relative path inside the theme folder.
    readonly property string backgroundFile: {
        var v = textCfg("background", "")
        if (v === "" || v.indexOf("..") >= 0 || v.charAt(0) === "/" || v.indexOf(":") >= 0)
            return ""
        return v
    }

    // ---- scaling
    readonly property real u: Math.max(0.5, height / 1080)
    function px(v) { return Math.round(v * u) }

    // ---- state
    property var users: []        // [{name, label}]
    property var sessions: []     // [name]
    property int userIndex: 0
    property int sessionIndex: 0
    property bool busy: false
    property string message: ""
    property string armed: ""     // "reboot" | "poweroff" | ""
    property int shakeCount: 0
    property real shakeX: 0
    property date now: new Date()

    readonly property var userLabels: {
        var r = []
        for (var i = 0; i < users.length; ++i) r.push(users[i].label)
        if (allowManualUser) r.push("Other user…")
        return r
    }
    readonly property bool manualSelected: allowManualUser && userIndex >= users.length
    readonly property string currentUserName:
        manualSelected ? manualField.text.trim()
                       : (userIndex >= 0 && userIndex < users.length ? users[userIndex].name : "")

    // ---- model collection (works for QAbstractItemModel and ListModel)
    Repeater {
        id: userRepeater
        model: root.userModelApi
        delegate: Item {
            required property string name
            required property string realName
            visible: false
            width: 0
            height: 0
        }
        onItemAdded: root.rebuildUsers()
        onItemRemoved: root.rebuildUsers()
    }
    Repeater {
        id: sessionRepeater
        model: root.sessionModelApi
        delegate: Item {
            required property string name
            visible: false
            width: 0
            height: 0
        }
        onItemAdded: root.rebuildSessions()
        onItemRemoved: root.rebuildSessions()
    }
    property alias userRep: userRepeater
    property alias sessionRep: sessionRepeater

    function rebuildUsers() {
        var r = []
        for (var i = 0; i < userRepeater.count; ++i) {
            var it = userRepeater.itemAt(i)
            if (!it) continue
            var rn = String(it.realName || "")
            r.push({ name: String(it.name), label: rn !== "" ? rn : String(it.name) })
        }
        users = r
    }
    function rebuildSessions() {
        var r = []
        for (var i = 0; i < sessionRepeater.count; ++i) {
            var it = sessionRepeater.itemAt(i)
            if (it) r.push(String(it.name))
        }
        sessions = r
    }

    function initialSessionIndex() {
        var li = sessionModelApi ? Number(sessionModelApi.lastIndex) : -1
        if (isFinite(li) && li >= 0 && li < sessions.length) return Math.floor(li)
        for (var i = 0; i < sessions.length; ++i)
            if (sessions[i].indexOf("Hyprland") >= 0) return i
        return 0
    }
    function initialUserIndex() {
        var li = userModelApi ? Number(userModelApi.lastIndex) : -1
        if (isFinite(li) && li >= 0 && li < users.length) return Math.floor(li)
        return 0
    }

    // ---- login
    function doLogin() {
        if (busy || !sddmApi) return
        var name = currentUserName
        if (name === "") {
            message = "Enter a user name."
            if (manualSelected) manualField.forceActiveFocus()
            return
        }
        message = ""
        busy = true
        sddmApi.login(name, passwordField.text, sessionIndex)
    }
    function shake() {
        if (!animationsOn) return
        shakeCount++
        shakeAnim.restart()
    }
    function onLoginFailed() {
        busy = false
        passwordField.text = ""
        message = "Wrong password. Try again."
        passwordField.forceActiveFocus()
        shake()
    }

    // ---- power
    function powerPress(which) {
        if (!sddmApi) return
        if (which === "suspend") { sddmApi.suspend(); return }
        if (armed === which) {
            armed = ""
            confirmTimer.stop()
            if (which === "reboot") sddmApi.reboot()
            else sddmApi.powerOff()
        } else {
            armed = which
            confirmTimer.restart()
        }
    }

    Component.onCompleted: {
        rebuildUsers()
        rebuildSessions()
        userIndex = initialUserIndex()
        sessionIndex = initialSessionIndex()
        passwordField.forceActiveFocus()
    }

    Connections {
        target: root.sddmApi
        ignoreUnknownSignals: true
        function onLoginFailed() { root.onLoginFailed() }
    }

    Timer {
        id: clockTimer
        interval: 1000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }
    property alias confirmTimer: confirmTimer
    Timer {
        id: confirmTimer
        interval: 4000
        repeat: false
        onTriggered: root.armed = ""
    }
    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: root; property: "shakeX"; to: -root.px(14); duration: 45 }
        NumberAnimation { target: root; property: "shakeX"; to: root.px(14); duration: 70 }
        NumberAnimation { target: root; property: "shakeX"; to: -root.px(8); duration: 60 }
        NumberAnimation { target: root; property: "shakeX"; to: root.px(8); duration: 60 }
        NumberAnimation { target: root; property: "shakeX"; to: 0; duration: 45 }
    }

    // ---- visuals
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.colorBase }
            GradientStop { position: 1.0; color: root.colorBackdrop }
        }
    }
    Image {
        id: bgImage
        anchors.fill: parent
        source: root.backgroundFile !== "" ? Qt.resolvedUrl(root.backgroundFile) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: status === Image.Ready
    }

    Column {
        id: clockBox
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: root.px(64)
        spacing: root.px(4)
        Text {
            objectName: "clockText"
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.clock24 ? Qt.formatTime(root.now, "HH:mm")
                               : Qt.formatTime(root.now, "h:mm AP")
            color: root.colorText
            font.family: root.typeface
            font.pixelSize: root.px(96)
            font.weight: Font.Light
        }
        Text {
            objectName: "dateText"
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(root.now, Qt.locale().dateFormat(Locale.LongFormat))
            color: root.colorMuted
            font.family: root.typeface
            font.pixelSize: root.px(24)
        }
    }

    Rectangle {
        id: card
        objectName: "card"
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.px(40)
        width: Math.min(root.width * 0.9, root.px(460))
        height: cardColumn.implicitHeight + 2 * root.px(28)
        radius: root.px(20)
        color: root.colorSurface
        transform: Translate { x: root.shakeX }

        ColumnLayout {
            id: cardColumn
            anchors.fill: parent
            anchors.margins: root.px(28)
            spacing: root.px(14)

            Text {
                objectName: "userText"
                visible: root.userLabels.length <= 1
                Layout.fillWidth: true
                text: root.userLabels.length === 1 ? root.userLabels[0] : ""
                color: root.colorText
                font.family: root.typeface
                font.pixelSize: root.px(22)
                elide: Text.ElideRight
            }
            NovaComboBox {
                objectName: "userCombo"
                visible: root.userLabels.length > 1
                Layout.fillWidth: true
                u: root.u
                fill: root.colorBase
                fg: root.colorText
                ring: root.colorAccent
                fontName: root.typeface
                model: root.userLabels
                currentIndex: root.userIndex
                enabled: !root.busy
                onActivated: function (i) { root.userIndex = i }
            }
            TextField {
                id: manualField
                objectName: "manualUserField"
                visible: root.manualSelected
                Layout.fillWidth: true
                placeholderText: "User name"
                enabled: !root.busy
                color: root.colorText
                placeholderTextColor: root.colorMuted
                font.family: root.typeface
                font.pixelSize: root.px(15)
                implicitHeight: root.px(44)
                leftPadding: root.px(12)
                background: Rectangle {
                    radius: root.px(10)
                    color: root.colorBase
                    border.width: manualField.activeFocus ? Math.max(2, root.px(2)) : 1
                    border.color: manualField.activeFocus ? root.colorAccent : Qt.rgba(1, 1, 1, 0.12)
                }
                KeyNavigation.tab: passwordField
                onAccepted: passwordField.forceActiveFocus()
            }
            TextField {
                id: passwordField
                objectName: "passwordField"
                Layout.fillWidth: true
                focus: true
                echoMode: TextInput.Password
                placeholderText: "Password"
                enabled: !root.busy
                color: root.colorText
                placeholderTextColor: root.colorMuted
                font.family: root.typeface
                font.pixelSize: root.px(15)
                implicitHeight: root.px(44)
                leftPadding: root.px(12)
                background: Rectangle {
                    radius: root.px(10)
                    color: root.colorBase
                    border.width: passwordField.activeFocus ? Math.max(2, root.px(2)) : 1
                    border.color: passwordField.activeFocus ? root.colorAccent : Qt.rgba(1, 1, 1, 0.12)
                }
                onAccepted: root.doLogin()
                KeyNavigation.tab: sessionCombo
            }
            Text {
                objectName: "capsText"
                visible: root.keyboardApi ? root.keyboardApi.capsLock === true : false
                Layout.fillWidth: true
                text: "Caps Lock is on"
                color: root.colorText
                font.family: root.typeface
                font.pixelSize: root.px(13)
            }
            Text {
                objectName: "errorText"
                visible: root.message !== ""
                Layout.fillWidth: true
                text: root.message
                color: root.colorError
                font.family: root.typeface
                font.pixelSize: root.px(15)
                wrapMode: Text.WordWrap
            }
            NovaComboBox {
                id: sessionCombo
                objectName: "sessionCombo"
                Layout.fillWidth: true
                u: root.u
                fill: root.colorBase
                fg: root.colorText
                ring: root.colorAccent
                fontName: root.typeface
                model: root.sessions
                currentIndex: root.sessionIndex
                enabled: !root.busy
                onActivated: function (i) { root.sessionIndex = i }
                KeyNavigation.tab: loginButton
            }
            NovaButton {
                id: loginButton
                objectName: "loginButton"
                Layout.fillWidth: true
                u: root.u
                primary: true
                fill: root.colorAccent
                fg: root.colorBase
                ring: root.colorText
                fontName: root.typeface
                text: "Log in"
                enabled: !root.busy
                onClicked: root.doLogin()
            }
        }
    }

    Row {
        id: powerRow
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.px(24)
        spacing: root.px(12)

        NovaButton {
            objectName: "suspendButton"
            visible: root.sddmApi ? root.sddmApi.canSuspend === true : false
            u: root.u; fill: root.colorSurface; fg: root.colorText
            ring: root.colorAccent; fontName: root.typeface
            text: "Suspend"
            onClicked: root.powerPress("suspend")
        }
        NovaButton {
            objectName: "rebootButton"
            visible: root.sddmApi ? root.sddmApi.canReboot === true : false
            u: root.u; fill: root.colorSurface; fg: root.colorText
            ring: root.colorAccent; fontName: root.typeface
            text: root.armed === "reboot" ? "Press again to restart" : "Restart"
            onClicked: root.powerPress("reboot")
        }
        NovaButton {
            objectName: "powerOffButton"
            visible: root.sddmApi ? root.sddmApi.canPowerOff === true : false
            u: root.u; fill: root.colorSurface; fg: root.colorText
            ring: root.colorAccent; fontName: root.typeface
            text: root.armed === "poweroff" ? "Press again to shut down" : "Shut down"
            onClicked: root.powerPress("poweroff")
        }
    }
}
