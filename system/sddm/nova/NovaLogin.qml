import QtQuick
import QtQuick.Controls
import QtQuick.Effects

// Nova login screen. All SDDM objects are injected as properties so the item
// can be tested headless with stubs (see tests/sddm-theme).
Item {
    id: root

    property var sddmApi: null
    property var userModelApi: null
    property var sessionModelApi: null
    property var keyboardApi: null
    property var cfg: null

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
    readonly property real u: Math.max(0.6, Math.min(1, height / 540, width / 760))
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
            required property string icon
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
            var rn = String(it.realName || "").split(",")[0].trim()
            // SDDM hands out its generic silhouette when an account has no picture;
            // the initial looks better than that.
            var ic = String(it.icon || "")
            if (ic.indexOf("/sddm/faces/") >= 0 || ic.charAt(0) !== "/") ic = ""
            r.push({ name: String(it.name), label: rn !== "" ? rn : String(it.name), icon: ic })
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
        var password = passwordField.text
        passwordField.clear()
        sddmApi.login(name, password, sessionIndex)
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
        NumberAnimation { target: root; property: "shakeX"; to: -root.px(12); duration: 50 }
        NumberAnimation { target: root; property: "shakeX"; to: root.px(12); duration: 80 }
        NumberAnimation { target: root; property: "shakeX"; to: -root.px(8); duration: 70 }
        NumberAnimation { target: root; property: "shakeX"; to: 0; duration: 50 }
    }

    // ---- visuals (same design as the Nova lock screen, LockSurface.qml)
    readonly property string initial: {
        var label = manualSelected ? manualField.text.trim()
                  : (userIndex >= 0 && userIndex < users.length ? users[userIndex].label : "")
        return label !== "" ? label.charAt(0).toUpperCase() : ""
    }
    readonly property string faceIcon:
        !manualSelected && userIndex >= 0 && userIndex < users.length ? users[userIndex].icon : ""
    function tint(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

    Rectangle {
        anchors.fill: parent
        color: root.colorBase
    }
    Image {
        id: bgImage
        anchors.fill: parent
        source: root.backgroundFile !== "" ? Qt.resolvedUrl(root.backgroundFile) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        readonly property bool software: GraphicsInfo.api === GraphicsInfo.Software
        visible: software
        // Software rendering lacks shader blur. Upscale a small thumbnail instead.
        sourceSize.width: software ? 32 : -1
        layer.enabled: !software && status === Image.Ready
    }
    MultiEffect {
        anchors.fill: parent
        source: bgImage
        visible: !bgImage.software && bgImage.status === Image.Ready
        blurEnabled: true
        blur: 1
        blurMax: 64
        // Extra spread turns the picture (and the logo in the middle of Nova's
        // wallpapers) into a smooth wash of colour.
        blurMultiplier: 4
        saturation: 0.15
    }
    // Shade: darker at the top and bottom, lighter in the middle.
    Rectangle {
        anchors.fill: parent
        visible: bgImage.status === Image.Ready
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.tint(root.colorBackdrop, 0.72) }
            GradientStop { position: 0.45; color: root.tint(root.colorBackdrop, 0.35) }
            GradientStop { position: 1.0; color: root.tint(root.colorBackdrop, 0.85) }
        }
    }

    Item {
        id: stage
        anchors.fill: parent
        opacity: root.animationsOn ? 0 : 1
        transform: Translate { id: rise; y: root.animationsOn ? root.px(16) : 0 }
        Component.onCompleted: if (root.animationsOn) entrance.start()
        ParallelAnimation {
            id: entrance
            NumberAnimation { target: stage; property: "opacity"; to: 1; duration: 420; easing.type: Easing.OutCubic }
            NumberAnimation { target: rise; property: "y"; to: 0; duration: 420; easing.type: Easing.OutCubic }
        }

    Column {
        objectName: "lockContent"
        anchors.centerIn: parent
        spacing: root.px(4)
        Text {
            objectName: "clockText"
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.clock24 ? Qt.formatTime(root.now, "HH:mm")
                               : Qt.formatTime(root.now, "h:mm AP")
            color: root.colorText
            font.family: root.typeface
            font.pixelSize: root.px(112)
            font.weight: Font.Light
            font.letterSpacing: -root.px(3)
            font.features: { "tnum": 1 }
        }
        Text {
            objectName: "dateText"
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(root.now, Qt.locale().dateFormat(Locale.LongFormat))
            color: root.colorMuted
            font.family: root.typeface
            font.pixelSize: root.px(19)
            font.weight: Font.Medium
        }
        Item { width: 1; height: root.px(40) }

        // Frosted card with the person and the password field.
        Rectangle {
            id: card
            objectName: "loginCard"
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.px(380)
            height: cardColumn.implicitHeight + 2 * root.px(28)
            radius: root.px(28)
            color: root.tint(root.colorSurface, 0.72)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)

        Column {
            id: cardColumn
            anchors.centerIn: parent
            width: parent.width - 2 * root.px(28)
            spacing: root.px(14)

        Rectangle {
            objectName: "avatar"
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.initial !== "" || faceImage.status === Image.Ready
            width: root.px(64); height: width; radius: width / 2
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(root.colorAccent, 1.12) }
                GradientStop { position: 1; color: Qt.darker(root.colorAccent, 1.45) }
            }
            border.width: 2
            border.color: Qt.rgba(1, 1, 1, 0.14)
            Text {
                anchors.centerIn: parent
                visible: faceImage.status !== Image.Ready
                text: root.initial
                color: root.colorBackdrop
                font.family: root.typeface
                font.pixelSize: root.px(28)
                font.weight: Font.DemiBold
            }
            Image {
                id: faceImage
                objectName: "face"
                anchors.fill: parent
                anchors.margins: 2
                source: root.faceIcon !== "" ? "file://" + root.faceIcon : ""
                sourceSize: Qt.size(root.px(128), root.px(128))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
                layer.enabled: status === Image.Ready
            }
            Item {
                id: faceMask
                anchors.fill: faceImage
                visible: false
                layer.enabled: true
                Rectangle { anchors.fill: parent; radius: width / 2 }
            }
            MultiEffect {
                anchors.fill: faceImage
                source: faceImage
                visible: faceImage.status === Image.Ready
                maskEnabled: true
                maskSource: faceMask
            }
        }
        Text {
            objectName: "userText"
            visible: root.userLabels.length <= 1
            width: parent.width
            text: root.userLabels.length === 1 ? root.userLabels[0] : ""
            color: root.colorText
            font.family: root.typeface
            font.pixelSize: root.px(22)
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            elide: Text.ElideRight
        }
        NovaComboBox {
            objectName: "userCombo"
            visible: root.userLabels.length > 1
            width: parent.width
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
            width: parent.width
            placeholderText: "User name"
            enabled: !root.busy
            color: root.colorText
            placeholderTextColor: root.colorMuted
            font.family: root.typeface
            font.pixelSize: root.px(15)
            implicitHeight: root.px(48)
            leftPadding: root.px(20)
            background: Rectangle {
                radius: height / 2
                color: root.tint(root.colorBackdrop, 0.85)
                border.width: manualField.activeFocus ? 2 : 1
                border.color: manualField.activeFocus ? root.colorAccent : Qt.rgba(1, 1, 1, 0.12)
            }
            KeyNavigation.tab: passwordField
            onAccepted: passwordField.forceActiveFocus()
        }
        Rectangle {
            width: parent.width
            height: root.px(48)
            radius: height / 2
            color: root.tint(root.colorBackdrop, 0.85)
            border.width: passwordField.activeFocus ? 2 : 1
            border.color: root.message !== "" ? root.colorError
                          : passwordField.activeFocus ? root.colorAccent : "#454b59"
            opacity: root.busy ? 0.6 : 1
            transform: Translate { x: root.shakeX }

            Text {
                anchors.left: parent.left
                anchors.leftMargin: root.px(20)
                anchors.verticalCenter: parent.verticalCenter
                visible: passwordField.length === 0
                text: root.busy ? "Signing in…" : "Enter password"
                color: root.colorMuted
                font.family: root.typeface
                font.pixelSize: root.px(15)
                objectName: "passwordPlaceholder"
            }
            TextInput {
                id: passwordField
                objectName: "passwordField"
                anchors.fill: parent
                anchors.leftMargin: root.px(20)
                anchors.rightMargin: loginButton.width + root.px(12)
                verticalAlignment: TextInput.AlignVCenter
                focus: true
                clip: true
                echoMode: TextInput.Password
                passwordCharacter: "•"
                enabled: !root.busy
                color: root.colorText
                font.family: root.typeface
                font.pixelSize: root.px(15)
                font.letterSpacing: root.px(3)
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                onAccepted: root.doLogin()
                Keys.onEscapePressed: clear()
                KeyNavigation.tab: loginButton
            }
            // Log-in button: fills with the accent once something is typed.
            ToolButton {
                id: loginButton
                objectName: "loginButton"
                anchors.right: parent.right
                anchors.rightMargin: root.px(6)
                anchors.verticalCenter: parent.verticalCenter
                width: root.px(36)
                height: width
                enabled: !root.busy
                Accessible.name: "Log in"
                contentItem: Text {
                    text: "→"
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    font.family: root.typeface
                    font.pixelSize: root.px(18)
                    font.weight: Font.DemiBold
                    color: passwordField.length ? root.colorBackdrop : root.colorMuted
                }
                background: Rectangle {
                    radius: width / 2
                    color: passwordField.length ? root.colorAccent
                         : loginButton.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                    border.width: loginButton.activeFocus ? 2 : 0
                    border.color: root.colorText
                }
                onClicked: root.doLogin()
                KeyNavigation.tab: sessionCombo
            }
        }
        Item {
            width: parent.width
            height: caps.visible || error.visible ? Math.max(caps.implicitHeight, error.implicitHeight) : 0
            Text {
                id: caps
                objectName: "capsText"
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !root.message && root.keyboardApi ? root.keyboardApi.capsLock === true : false
                text: "Caps Lock is on"
                color: root.colorMuted
                font.family: root.typeface
                font.pixelSize: root.px(13)
                font.weight: Font.Medium
            }
            Text {
                id: error
                objectName: "errorText"
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.message !== ""
                text: root.message
                color: root.colorError
                font.family: root.typeface
                font.pixelSize: root.px(13)
                font.weight: Font.Medium
            }
        }
        }
        }
    }

    NovaComboBox {
        id: sessionCombo
        objectName: "sessionCombo"
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: root.px(24)
        width: Math.min(root.px(240), root.width - powerRow.width - root.px(72))
        visible: root.sessions.length > 1
        u: root.u
        fill: root.tint(root.colorSurface, 0.72)
        fg: root.colorText
        ring: root.colorAccent
        fontName: root.typeface
        model: root.sessions
        currentIndex: root.sessionIndex
        enabled: !root.busy
        onActivated: function (i) {
            root.sessionIndex = i
            passwordField.forceActiveFocus()
        }
    }

    Row {
        id: powerRow
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.px(24)
        spacing: root.px(8)

        NovaButton {
            objectName: "suspendButton"
            visible: root.sddmApi ? root.sddmApi.canSuspend === true : false
            u: root.u; fill: root.tint(root.colorSurface, 0.72); fg: root.colorText
            ring: root.colorAccent; fontName: root.typeface
            text: "Suspend"
            onClicked: root.powerPress("suspend")
        }
        NovaButton {
            objectName: "rebootButton"
            visible: root.sddmApi ? root.sddmApi.canReboot === true : false
            u: root.u; fill: root.armed === "reboot" ? root.tint(root.colorError, 0.28) : root.tint(root.colorSurface, 0.72); fg: root.colorText
            ring: root.colorAccent; fontName: root.typeface
            text: root.armed === "reboot" ? "Press again to restart" : "Restart"
            onClicked: root.powerPress("reboot")
        }
        NovaButton {
            objectName: "powerOffButton"
            visible: root.sddmApi ? root.sddmApi.canPowerOff === true : false
            u: root.u; fill: root.armed === "poweroff" ? root.tint(root.colorError, 0.28) : root.tint(root.colorSurface, 0.72); fg: root.colorText
            ring: root.colorAccent; fontName: root.typeface
            text: root.armed === "poweroff" ? "Press again to shut down" : "Shut down"
            onClicked: root.powerPress("poweroff")
        }
    }
    }
}
