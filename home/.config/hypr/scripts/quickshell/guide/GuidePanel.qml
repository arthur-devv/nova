import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"
import "../premium"
import "GuideLogic.js" as Logic

// Nova Guide (CR-027): a short welcome, the user's real key bindings and an
// update check. Back-end output is data: parsed as JSON and shown as plain text.
Panel {
    activityPending: root.loading || root.saving
    id: root

    title: "Guide"
    headerIcon: ""

    // "welcome" | "keys" | "updates"; also receives the registry argument.
    property string page: "welcome"
    readonly property string currentPage: Logic.normalisePage(page)

    // Back ends. Always started with an argument list, never through a shell.
    property string settingsBackend: Quickshell.env("HOME") + "/.local/bin/nova-settings-edit"
    property string updateBackend: Quickshell.env("HOME") + "/.config/hypr/scripts/nova-update-check.py"

    // ---- loaded settings
    property bool loaded: false
    property bool loading: false
    property string loadError: ""
    property var settingsDoc: ({})
    property var bindingList: []
    property string mainModifier: "SUPER"
    property bool signInEnabled: false
    property string signInMessage: ""
    property bool saving: false

    // ---- derived data
    property string searchText: ""
    readonly property var firstKeyRows: Logic.firstKeys(bindingList, mainModifier)
    readonly property var allRows: Logic.groupBindings(bindingList, mainModifier)
    readonly property var shownGroups: allRows
        .map(function (g) { return { name: g.name, rows: Logic.filterRows(g.rows, searchText) } })
        .filter(function (g) { return g.rows.length > 0 })
    readonly property int shownRowCount: shownGroups.reduce(function (n, g) { return n + g.rows.length }, 0)

    // ---- updates
    property bool checking: false
    property string updateText: ""

    // ---- internal: reusable background job that runs one argument list
    component Job: Process {
        id: job
        property string input: ""
        property bool _hasInput: false
        property bool _done: false
        property bool _exited: false
        property bool _streamed: false
        property int _code: -1
        property string _out: ""
        signal finished(int code, string out)

        stdout: StdioCollector {
            onStreamFinished: { job._out = text; job._streamed = true; job._check() }
        }
        onStarted: {
            if (job._hasInput) {
                job.write(job.input)
                job.stdinEnabled = false   // closes standard input so the tool sees end of file
            }
        }
        onExited: exitCode => { job._code = exitCode; job._exited = true; job._check() }
        onRunningChanged: if (!job.running && !job._done) grace.restart()

        property Timer grace: Timer {
            interval: 400
            onTriggered: job._finish(job._exited ? job._code : -1)
        }

        function _check() { if (_exited && _streamed) _finish(_code) }
        function _finish(code) {
            if (_done) return
            _done = true
            grace.stop()
            finished(code, _out)
        }
        function start(argv, stdinText) {
            if (running) return
            _done = false; _exited = false; _streamed = false; _code = -1; _out = ""
            _hasInput = stdinText !== undefined && stdinText !== null
            input = _hasInput ? stdinText : ""
            stdinEnabled = _hasInput
            command = argv
            running = true
        }
    }

    Job {
        id: loadJob
        onFinished: (code, out) => root.loadFinished(code, out)
    }
    Job {
        id: saveJob
        onFinished: (code, out) => root.saveFinished(code, out)
    }
    Job {
        id: updateJob
        onFinished: (code, out) => root.updateFinished(code, out)
    }

    function parseObject(text) {
        try {
            var v = JSON.parse(text)
            return (v !== null && typeof v === "object" && !Array.isArray(v)) ? v : null
        } catch (e) {
            return null
        }
    }

    function load() {
        if (loadJob.running) return
        loading = true
        loadError = ""
        loadJob.start([settingsBackend, "load"], null)
    }

    function loadFinished(code, out) {
        loading = false
        var obj = code === 0 ? parseObject(out) : null
        var s = obj ? obj.settings : null
        if (!s || typeof s !== "object" || Array.isArray(s)) {
            loaded = false
            loadError = "Could not load your shortcuts."
            return
        }
        settingsDoc = s
        var kb = (s.keybindings && typeof s.keybindings === "object") ? s.keybindings : {}
        bindingList = Array.isArray(kb.list) ? kb.list : []
        mainModifier = typeof kb.mainModifier === "string" ? kb.mainModifier : "SUPER"
        signInEnabled = !!(s.general && s.general.showGuideAtStartup === true)
        signInSwitch.checked = signInEnabled
        loaded = true
    }

    function saveSignIn(wanted) {
        var doc = JSON.parse(JSON.stringify(settingsDoc))
        if (!doc.general || typeof doc.general !== "object") doc.general = {}
        doc.general.showGuideAtStartup = wanted
        signInMessage = ""
        saving = true
        pendingDoc = doc
        saveJob.start([settingsBackend, "save"], JSON.stringify(doc))
    }
    property var pendingDoc: null

    function saveFinished(code, out) {
        saving = false
        var obj = code === 0 ? parseObject(out) : null
        if (obj && obj.ok === true) {
            settingsDoc = pendingDoc
            signInEnabled = pendingDoc.general.showGuideAtStartup === true
        } else {
            signInMessage = "Could not save this setting."
        }
        pendingDoc = null
        signInSwitch.checked = signInEnabled
    }

    function checkForUpdates() {
        if (updateJob.running) return
        checking = true
        updateText = ""
        updateJob.start(["python3", updateBackend], null)
    }

    function updateFinished(code, out) {
        checking = false
        updateText = Logic.updateMessage(code === 0 ? parseObject(out) : null)
    }

    Component.onCompleted: load()

    // ---- shared look
    function px(n) { return NovaScale.px(n) }
    component Body: Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: theme.text
        font.family: UiPreferences.fontFamily
        font.pixelSize: theme.typeBody
    }
    component Muted: Body {
        color: theme.subtext0
        font.pixelSize: theme.detailTextSize
    }
    component Heading: Body {
        font.pixelSize: theme.typeSection
        font.weight: Font.DemiBold
    }
    MenuTheme { id: theme }

    ColumnLayout {
        anchors.fill: parent
        spacing: root.px(12)

        // Segmented control
        RowLayout {
            objectName: "pageSwitcher"
            spacing: root.px(6)
            Repeater {
                model: [{ id: "welcome", label: "Welcome" }, { id: "keys", label: "Shortcuts" },
                        { id: "updates", label: "Updates" }]
                PanelButton {
                    required property var modelData
                    objectName: "tab-" + modelData.id
                    label: modelData.label
                    selected: root.currentPage === modelData.id
                    onClicked: root.page = modelData.id
                }
            }
            Item { Layout.fillWidth: true }
        }

        // ---------------- Welcome
        Flickable {
            objectName: "welcomePage"
            visible: root.currentPage === "welcome"
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: welcomeColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ColumnLayout {
                id: welcomeColumn
                width: parent.width
                spacing: root.px(10)
                Heading { text: "Welcome to Nova" }
                Body { text: "The bar along the screen edge shows your workspaces, the time and your system status. Click an item on it to open its panel." }
                Body { text: "Panels appear on top of your windows. Press Escape or the close button to put one away." }
                Body { text: "Settings is where you change how Nova looks and behaves, including your keys and updates." }
                Heading { text: "Your first keys" }
                Muted { visible: !root.loaded && root.loading; text: "Loading…" }
                Repeater {
                    model: root.firstKeyRows
                    RowLayout {
                        required property var modelData
                        objectName: "firstKeyRow"
                        Layout.fillWidth: true
                        Body { Layout.preferredWidth: root.px(220); Layout.fillWidth: false; text: modelData.label }
                        Body { text: modelData.keys; font.weight: Font.DemiBold }
                    }
                }
                PanelButton {
                    objectName: "allShortcuts"
                    label: "All shortcuts"
                    onClicked: root.page = "keys"
                }
                Switch {
                    id: signInSwitch
                    objectName: "signInSwitch"
                    text: "Show the Guide when I sign in"
                    enabled: root.loaded && !root.saving
                    focusPolicy: Qt.StrongFocus
                    Accessible.name: text
                    // Only user input emits `toggled`; loading and reverting just set `checked`.
                    onToggled: root.saveSignIn(checked)
                    contentItem: Text {
                        text: signInSwitch.text
                        textFormat: Text.PlainText
                        color: theme.text
                        font.family: UiPreferences.fontFamily
                        font.pixelSize: theme.typeBody
                        leftPadding: signInSwitch.indicator.width + root.px(10)
                        verticalAlignment: Text.AlignVCenter
                    }
                    indicator: Rectangle {
                        implicitWidth: root.px(40)
                        implicitHeight: root.px(22)
                        radius: height / 2
                        color: signInSwitch.checked ? theme.sapphire : theme.surface1
                        border.width: signInSwitch.visualFocus ? 2 : 1
                        border.color: signInSwitch.visualFocus ? theme.focusRing : theme.controlOutline
                        Rectangle {
                            width: parent.height - 6
                            height: width
                            radius: width / 2
                            y: 3
                            x: signInSwitch.checked ? parent.width - width - 3 : 3
                            color: theme.text
                        }
                    }
                }
                Muted { objectName: "signInMessage"; visible: root.signInMessage !== ""; text: root.signInMessage }
            }
        }

        // ---------------- Keys
        ColumnLayout {
            objectName: "keysPage"
            visible: root.currentPage === "keys"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.px(8)

            RowLayout {
                Layout.fillWidth: true
                TextField {
                    id: searchField
                    objectName: "searchField"
                    Layout.fillWidth: true
                    placeholderText: "Search shortcuts"
                    enabled: root.loaded
                    Accessible.name: "Search shortcuts"
                    onTextChanged: root.searchText = text
                }
                PanelButton {
                    objectName: "editShortcuts"
                    label: "Edit shortcuts"
                    quiet: true
                    onClicked: DesktopNavigation.navigate("navigate", "advancedsettings", "2")
                }
            }
            Muted { objectName: "keysLoading"; visible: root.loading && !root.loaded; text: "Loading…" }
            RowLayout {
                visible: !root.loading && !root.loaded && root.loadError !== ""
                Body { objectName: "keysError"; Layout.fillWidth: true; text: root.loadError }
                PanelButton { objectName: "tryAgain"; label: "Try again"; onClicked: root.load() }
            }
            Muted {
                objectName: "keysEmpty"
                visible: root.loaded && root.shownRowCount === 0
                text: "No shortcuts match."
            }
            Flickable {
                visible: root.loaded
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: groupsColumn.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                ColumnLayout {
                    id: groupsColumn
                    width: parent.width - root.px(12)
                    spacing: root.px(4)
                    Repeater {
                        model: root.shownGroups
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: root.px(2)
                            Heading {
                                objectName: "groupHeader"
                                Layout.topMargin: root.px(8)
                                text: modelData.name
                            }
                            Repeater {
                                model: modelData.rows
                                Body {
                                    required property var modelData
                                    objectName: "keyRow"
                                    text: modelData.keys !== ""
                                        ? modelData.keys + " — " + modelData.description
                                        : modelData.description
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---------------- Updates
        ColumnLayout {
            objectName: "updatesPage"
            visible: root.currentPage === "updates"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.px(10)
            Body { text: "See whether a newer Nova release exists. Nothing is downloaded or installed." }
            PanelButton {
                objectName: "checkUpdates"
                label: root.checking ? "Checking…" : "Check for updates"
                enabled: !root.checking
                onClicked: root.checkForUpdates()
            }
            Body { objectName: "updateResult"; visible: root.updateText !== ""; text: root.updateText }
            Item { Layout.fillHeight: true }
        }
    }
}
