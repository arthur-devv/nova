import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../" as Shell
import "../premium" as Premium
import "SettingsEditorLogic.js" as Logic

// Advanced settings editor (CR-020). Edits a draft copy of the settings v2
// document; talks to the back end only through an argument-list Process.
Premium.Panel {
    activityPending: root.busy
    id: root
    title: "Advanced settings"
    showHeader: !embedded
    objectName: "settingsEditor"

    // ---- public contract (B1)
    property var currentTab: 0
    readonly property bool dirty: loaded !== null && draft !== null && !Logic.equal(draft, loaded)
    readonly property bool busy: loading || saving
    function reset() {
        if (loaded === null) return
        draft = Logic.clone(loaded)
        cancelBindingEdit()
        confirmRestore = false
        notice = null
    }

    // ---- test hooks / configuration
    property string backend: Quickshell.env("HOME") + "/.local/bin/nova-settings-edit"
    property var backendEnvironment: ({})

    // ---- state
    property var loaded: null
    property var draft: null
    property var actions: []
    property bool loading: false
    property bool saving: false
    property string loadError: ""
    property var loadDiagnostics: []
    property var saveDiagnostics: []
    property var notice: null          // {kind: "ok"|"error", text}
    property bool confirmRestore: false
    property string search: ""
    property int editIndex: -1         // binding being edited; -1 none
    property bool editIsNew: false
    property var editBinding: null

    readonly property int tab: Logic.normaliseTab(currentTab)
    readonly property bool ready: draft !== null && loadError === ""
    readonly property bool editable: ready && !busy
    readonly property var errorList: draft === null ? [] : Logic.draftErrors(draft)
    readonly property bool hasErrors: errorList.length > 0
    readonly property string mainModifier: draft && draft.keybindings ? draft.keybindings.mainModifier : "SUPER"
    readonly property var bindingList: draft && draft.keybindings ? draft.keybindings.list : []
    readonly property var conflictSet: Logic.conflicts(bindingList, mainModifier)
    readonly property var filtered: Logic.filterBindings(bindingList, mainModifier, search)
    readonly property var layoutList: draft && draft.keyboard ? draft.keyboard.layouts : []
    readonly property var optionList: draft && draft.keyboard ? draft.keyboard.options : []
    readonly property var startupList: draft && draft.startup ? draft.startup : []
    readonly property var monitorList: draft && draft.monitors ? draft.monitors : []

    function px(n) { return Shell.NovaScale.px(n) }

    // ---- draft API
    function getValue(path) {
        var o = draft
        var parts = path.split(".")
        for (var i = 0; i < parts.length && o !== null && o !== undefined; i++) o = o[parts[i]]
        return o
    }
    function setValue(path, value) {
        if (draft === null) return
        var d = Logic.clone(draft)
        var parts = path.split("."), o = d
        for (var i = 0; i < parts.length - 1; i++) {
            if (o[parts[i]] === null || typeof o[parts[i]] !== "object") o[parts[i]] = {}
            o = o[parts[i]]
        }
        o[parts[parts.length - 1]] = value
        draft = d
        notice = null
    }
    function edit(fn) {            // fn receives a clone of the draft and mutates it
        if (draft === null) return
        var d = Logic.clone(draft)
        fn(d)
        draft = d
        notice = null
    }
    function addLayout() { edit(function (d) { if (d.keyboard.layouts.length < 8) d.keyboard.layouts.push("") }) }
    function removeLayout(i) {
        if (layoutList.length <= 1) return false
        edit(function (d) { d.keyboard.layouts = Logic.removeAt(d.keyboard.layouts, i) })
        return true
    }
    function moveLayout(i, delta) { edit(function (d) { d.keyboard.layouts = Logic.moveItem(d.keyboard.layouts, i, i + delta) }) }
    function addOption() { edit(function (d) { d.keyboard.options.push("") }) }
    function removeOption(i) { edit(function (d) { d.keyboard.options = Logic.removeAt(d.keyboard.options, i) }) }
    function addStartup(command, shell) {
        edit(function (d) { if (d.startup.length < 100) d.startup.push({ command: command || "", shell: shell === true }) })
    }
    function removeStartup(i) { edit(function (d) { d.startup = Logic.removeAt(d.startup, i) }) }
    function moveStartup(i, delta) { edit(function (d) { d.startup = Logic.moveItem(d.startup, i, i + delta) }) }
    function addMonitor() { edit(function (d) { if (d.monitors.length < 16) d.monitors.push(Logic.newMonitor()) }) }
    function removeMonitor(i) { edit(function (d) { d.monitors = Logic.removeAt(d.monitors, i) }) }
    function setMonitor(i, fn) { edit(function (d) { if (d.monitors[i]) fn(d.monitors[i]) }) }

    // ---- binding editing
    function beginBindingEdit(i) {
        if (!editable || i < 0 || i >= bindingList.length) return
        editIndex = i; editIsNew = false; editBinding = Logic.clone(bindingList[i])
    }
    function beginNewBinding() {
        if (!editable || bindingList.length >= 500) return
        editIndex = bindingList.length; editIsNew = true; editBinding = Logic.newBinding()
    }
    function cancelBindingEdit() { editIndex = -1; editIsNew = false; editBinding = null }
    function applyBindingEdit() {
        if (editBinding === null || Logic.validateBinding(editBinding) !== "") return false
        var b = Logic.clone(editBinding), i = editIndex, isNew = editIsNew
        edit(function (d) {
            if (isNew) d.keybindings.list.push(b)
            else d.keybindings.list[i] = b
        })
        cancelBindingEdit()
        return true
    }
    function removeBinding(i) {
        cancelBindingEdit()
        edit(function (d) { d.keybindings.list = Logic.removeAt(d.keybindings.list, i) })
    }
    function duplicateBinding(i) {
        cancelBindingEdit()
        edit(function (d) {
            var c = Logic.clone(d.keybindings.list[i])
            if (c) d.keybindings.list = Logic.insertAt(d.keybindings.list, i + 1, c)
        })
    }
    function setMainModifier(m) { setValue("keybindings.mainModifier", m) }
    function restoreDefaults() {
        confirmRestore = false
        if (!editable) return
        defaultsJob.start()
    }

    // ---- back end jobs
    function load() {
        if (loading || saving) return
        loading = true; loadError = ""; notice = null
        loadJob.start()
    }
    function save() {
        if (!dirty || hasErrors || busy || !ready) return
        saving = true; notice = null; saveDiagnostics = []
        saveJob.start()
    }
    function parse(text) {
        try { var v = JSON.parse(text); return (v !== null && typeof v === "object") ? v : null } catch (e) { return null }
    }
    function finishLoad(code, text) {
        loading = false
        var r = code === 0 ? parse(text) : null
        if (r === null || r.settings === null || typeof r.settings !== "object") {
            loadError = "The settings could not be loaded."
            return
        }
        loaded = Logic.clone(r.settings)
        draft = Logic.clone(r.settings)
        actions = Array.isArray(r.actions) ? r.actions : []
        loadDiagnostics = Array.isArray(r.diagnostics) ? r.diagnostics : []
        cancelBindingEdit()
    }
    function finishSave(code, text) {
        saving = false
        var r = parse(text)
        if (r !== null && r.ok === true && r.settings && typeof r.settings === "object") {
            loaded = Logic.clone(r.settings)
            draft = Logic.clone(r.settings)
            saveDiagnostics = []
            notice = { kind: "ok", text: "Saved" }
        } else {
            saveDiagnostics = r !== null && Array.isArray(r.diagnostics) ? r.diagnostics
                : [{ level: "error", pointer: "", message: "The settings could not be saved." }]
            notice = { kind: "error", text: "Not saved" }
        }
    }
    function finishDefaults(code, text) {
        var r = code === 0 ? parse(text) : null
        if (r === null || !r.keybindings || !Array.isArray(r.keybindings.list)) {
            notice = { kind: "error", text: "The default bindings could not be loaded." }
            return
        }
        cancelBindingEdit()
        edit(function (d) {
            d.keybindings.mainModifier = r.keybindings.mainModifier
            d.keybindings.list = Logic.clone(r.keybindings.list)
        })
    }

    component Job: Process {
        id: job
        property string verb: ""
        property string input: ""
        property var done: null           // function(code, text)
        property int code: -1
        property string text: ""
        property bool streamDone: false
        property bool exitedDone: false
        command: [root.backend, verb]
        environment: root.backendEnvironment
        stdinEnabled: input !== ""
        stdout: StdioCollector {
            onStreamFinished: { job.text = text; job.streamDone = true; job.maybeFinish() }
        }
        function start() {
            code = -1; text = ""; streamDone = false; exitedDone = false
            running = true
            if (input !== "") { write(input); stdinEnabled = false }
        }
        function maybeFinish() {
            if (streamDone && exitedDone && done) done(code, text)
        }
        onExited: (exitCode, exitStatus) => { code = exitStatus === 0 ? exitCode : -1; exitedDone = true; maybeFinish() }
    }
    Job { id: loadJob; verb: "load"; done: root.finishLoad }
    Job { id: saveJob; verb: "save"; done: root.finishSave
        function start() {
            input = JSON.stringify(root.draft)
            code = -1; text = ""; streamDone = false; exitedDone = false
            running = true
            write(input)
            stdinEnabled = false
        }
    }
    Job { id: defaultsJob; verb: "defaults"; done: root.finishDefaults }

    Component.onCompleted: load()

    // ---- shared look
    component Heading: Text {
        color: root.theme.text; font.pixelSize: root.theme.typeSection; font.weight: Font.DemiBold
        textFormat: Text.PlainText; Layout.fillWidth: true; wrapMode: Text.WordWrap
    }
    component Hint: Text {
        color: root.theme.subtext0; font.pixelSize: root.theme.detailTextSize
        textFormat: Text.PlainText; Layout.fillWidth: true; wrapMode: Text.WordWrap
    }
    component ErrText: Text {
        color: root.theme.red; font.pixelSize: root.theme.detailTextSize
        textFormat: Text.PlainText; wrapMode: Text.WordWrap; visible: text !== ""
    }
    component Field: TextField {
        color: root.theme.text; selectByMouse: true; font.pixelSize: root.theme.typeBody
        placeholderTextColor: root.theme.subtext0
        implicitHeight: root.theme.buttonHeight
        background: Rectangle {
            radius: root.theme.radiusControl; color: root.theme.surface0
            border.width: parent.activeFocus ? 2 : 1
            border.color: parent.activeFocus ? root.theme.focusRing : root.theme.controlOutline
        }
    }
    component Label: Text {
        color: root.theme.text; font.pixelSize: root.theme.typeBody; textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
    }
    component Check: CheckBox {
        id: cb
        property alias textColor: lbl.color
        contentItem: Text { id: lbl; text: cb.text; leftPadding: cb.indicator.width + 6; color: root.theme.text
            font.pixelSize: root.theme.typeBody; verticalAlignment: Text.AlignVCenter; textFormat: Text.PlainText }
    }
    component SmallButton: Premium.PanelButton {
        implicitWidth: Math.max(root.px(36), implicitContentWidth + leftPadding + rightPadding)
    }
    component Combo: ComboBox {
        implicitHeight: root.theme.buttonHeight
        font.pixelSize: root.theme.typeBody
    }
    // Number entry that keeps what the user is typing until it parses.
    component NumberField: Field {
        id: nf
        property real value: 0
        property real from: 0
        property real to: 100
        property bool integer: false
        signal edited(real v)
        readonly property bool bad: !(text.trim() !== "" && isFinite(Number(text)) && Number(text) >= from
                                    && Number(text) <= to && (!integer || Math.floor(Number(text)) === Number(text)))
        text: String(value)
        onValueChanged: if (Number(text) !== value || text.trim() === "") text = String(value)
        onTextEdited: if (!bad) edited(Number(text))
        Layout.preferredWidth: root.px(90)
    }

    // ---- layout
    ColumnLayout {
        anchors.fill: parent
        spacing: root.px(8)

        // tab bar (standalone only)
        RowLayout {
            objectName: "tabBar"
            visible: !root.embedded
            Layout.fillWidth: true
            spacing: root.px(6)
            Repeater {
                model: [{ n: 0, t: "General" }, { n: 2, t: "Keyboard & shortcuts" }, { n: 3, t: "Displays" }, { n: 4, t: "Start-up" }]
                delegate: Premium.PanelButton {
                    required property var modelData
                    objectName: "tab" + modelData.n
                    label: modelData.t
                    selected: root.tab === modelData.n
                    onClicked: root.currentTab = modelData.n
                }
            }
            Item { Layout.fillWidth: true }
        }

        Label {
            objectName: "loadingText"
            visible: root.loading
            text: "Loading settings…"
        }

        // load failure
        RowLayout {
            objectName: "loadError"
            visible: root.loadError !== ""
            Layout.fillWidth: true
            ErrText { text: root.loadError; Layout.fillWidth: true; visible: true }
            Premium.PanelButton { objectName: "tryAgainButton"; label: "Try again"; onClicked: root.load() }
        }

        // load diagnostics (dismissible)
        Rectangle {
            objectName: "loadNotice"
            visible: root.loadDiagnostics.length > 0
            Layout.fillWidth: true
            implicitHeight: noticeCol.implicitHeight + root.px(16)
            radius: root.theme.radiusControl; color: root.theme.surface0
            RowLayout {
                anchors.fill: parent; anchors.margins: root.px(8)
                ColumnLayout {
                    id: noticeCol; Layout.fillWidth: true; spacing: 2
                    Repeater {
                        model: root.loadDiagnostics
                        delegate: Hint {
                            required property var modelData
                            text: (modelData.pointer ? Logic.pointerText(modelData.pointer) + ": " : "") + modelData.message
                        }
                    }
                }
                SmallButton { objectName: "dismissNotice"; label: "Dismiss"; onClicked: root.loadDiagnostics = [] }
            }
        }

        // pages
        StackLayout {
            id: pages
            Layout.fillWidth: true; Layout.fillHeight: true
            visible: root.draft !== null
            enabled: root.editable
            currentIndex: root.tab === 0 ? 0 : root.tab === 2 ? 1 : root.tab === 3 ? 2 : 3

            // ===== General
            Flickable {
                objectName: "pageGeneral"
                clip: true; contentWidth: width; contentHeight: gen.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ColumnLayout {
                    id: gen
                    width: parent.width - root.px(12); spacing: root.px(10)
                    Heading { text: "General" }
                    RowLayout {
                        Label { text: "Workspaces"; Layout.preferredWidth: root.px(200) }
                        SpinBox {
                            objectName: "workspaceCount"; from: 1; to: 20; editable: true
                            value: Number(root.getValue("general.workspaceCount")) || 1
                            onValueModified: root.setValue("general.workspaceCount", value)
                        }
                        ErrText { text: Logic.validateWorkspaceCount(root.getValue("general.workspaceCount")) }
                    }
                    Check { objectName: "showGuide"; text: "Show the guide at start-up"
                        checked: root.getValue("general.showGuideAtStartup") === true
                        onToggled: root.setValue("general.showGuideAtStartup", checked) }
                    Check { objectName: "showHelp"; text: "Show the help button"
                        checked: root.getValue("general.showHelpButton") === true
                        onToggled: root.setValue("general.showHelpButton", checked) }
                    RowLayout {
                        Label { text: "Interface scale"; Layout.preferredWidth: root.px(200) }
                        Combo {
                            objectName: "scale"
                            model: Logic.scaleChoices(root.getValue("interface.scale"))
                            currentIndex: model.indexOf(root.getValue("interface.scale"))
                            onActivated: i => root.setValue("interface.scale", model[i])
                        }
                    }
                    RowLayout {
                        Label { text: "Wallpaper folder"; Layout.preferredWidth: root.px(200) }
                        Field { objectName: "wallpaperFolder"; Layout.fillWidth: true
                            text: String(root.getValue("wallpaper.folder") ?? "")
                            onTextEdited: root.setValue("wallpaper.folder", text) }
                    }
                    ErrText { text: Logic.validateFolder(root.getValue("wallpaper.folder")) }
                    RowLayout {
                        Label { text: "Update channel"; Layout.preferredWidth: root.px(200) }
                        Combo {
                            objectName: "channel"; model: ["stable", "testing"]
                            currentIndex: model.indexOf(root.getValue("updates.channel"))
                            onActivated: i => root.setValue("updates.channel", model[i])
                        }
                    }
                    RowLayout {
                        Label { text: "Update source"; Layout.preferredWidth: root.px(200) }
                        Field { objectName: "updateSource"; Layout.fillWidth: true
                            placeholderText: "Default"
                            text: String(root.getValue("updates.source") ?? "")
                            onTextEdited: root.setValue("updates.source", text) }
                    }
                }
            }

            // ===== Keyboard & shortcuts: one ListView, layouts above the bindings
            ListView {
                id: bindView
                objectName: "pageKeyboard"
                clip: true; cacheBuffer: 400
                boundsBehavior: Flickable.StopAtBounds
                model: root.filtered
                header: Item {
                    width: bindView.width; height: kbHeader.implicitHeight + root.px(8)
                    ColumnLayout {
                        id: kbHeader
                        width: parent.width - root.px(12); spacing: root.px(8)
                        Heading { text: "Keyboard layouts" }
                        Hint { text: "The first layout is the default." }
                        Repeater {
                            model: root.layoutList.length
                            delegate: RowLayout {
                                required property int index
                                spacing: root.px(6)
                                readonly property string value: String(root.layoutList[index] ?? "")
                                Field { objectName: "layout" + index; Layout.preferredWidth: root.px(160)
                                    text: value; onTextEdited: root.edit(function (d) { d.keyboard.layouts[index] = text }) }
                                SmallButton { objectName: "layoutUp" + index; label: "Up"; enabled: index > 0; onClicked: root.moveLayout(index, -1) }
                                SmallButton { objectName: "layoutDown" + index; label: "Down"; enabled: index < root.layoutList.length - 1; onClicked: root.moveLayout(index, 1) }
                                SmallButton { objectName: "layoutRemove" + index; label: "Remove"; onClicked: root.removeLayout(index) }
                                ErrText { objectName: "layoutError" + index; text: Logic.validateLayout(value) }
                            }
                        }
                        RowLayout {
                            SmallButton { objectName: "addLayout"; label: "Add layout"; enabled: root.layoutList.length < 8; onClicked: root.addLayout() }
                            Hint { text: root.layoutList.length <= 1 ? "At least one layout is needed." : "" }
                        }
                        Heading { text: "Keyboard options" }
                        Repeater {
                            model: root.optionList.length
                            delegate: RowLayout {
                                required property int index
                                spacing: root.px(6)
                                readonly property string value: String(root.optionList[index] ?? "")
                                Field { objectName: "option" + index; Layout.preferredWidth: root.px(220); placeholderText: "caps:escape"
                                    text: value; onTextEdited: root.edit(function (d) { d.keyboard.options[index] = text }) }
                                SmallButton { objectName: "optionRemove" + index; label: "Remove"; onClicked: root.removeOption(index) }
                                ErrText { objectName: "optionError" + index; text: Logic.validateOption(value) }
                            }
                        }
                        SmallButton { objectName: "addOption"; label: "Add option"; onClicked: root.addOption() }

                        Heading { text: "Key bindings" }
                        RowLayout {
                            Label { text: "Main modifier" }
                            Combo {
                                objectName: "mainModifier"; model: ["SUPER", "ALT", "CTRL"]
                                currentIndex: model.indexOf(root.mainModifier)
                                onActivated: i => root.setMainModifier(model[i])
                            }
                            Field { objectName: "bindingSearch"; Layout.fillWidth: true; placeholderText: "Search bindings"
                                text: root.search; onTextEdited: root.search = text }
                        }
                        RowLayout {
                            SmallButton { objectName: "addBinding"; label: "Add binding"; enabled: root.bindingList.length < 500; onClicked: root.beginNewBinding() }
                            SmallButton { objectName: "restoreBindings"; label: "Restore default bindings"; onClicked: root.confirmRestore = true }
                            Hint { objectName: "bindingCount"; text: root.filtered.length + " of " + root.bindingList.length }
                        }
                        RowLayout {
                            objectName: "restoreConfirm"; visible: root.confirmRestore
                            Label { text: "Replace all key bindings with Nova's defaults?" }
                            SmallButton { objectName: "restoreYes"; label: "Replace"; accented: true; onClicked: root.restoreDefaults() }
                            SmallButton { objectName: "restoreNo"; label: "Cancel"; onClicked: root.confirmRestore = false }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: root.editBinding !== null && root.editIsNew
                            sourceComponent: bindingFormComponent
                        }
                    }
                }
                delegate: Item {
                    id: row
                    required property int index
                    required property int modelData      // index into the draft list
                    readonly property var binding: root.bindingList[modelData]
                    readonly property bool conflicted: root.conflictSet[modelData] === true
                    readonly property bool editing: root.editIndex === modelData && !root.editIsNew
                    width: bindView.width - root.px(12)
                    height: rowCol.implicitHeight + root.px(6)
                    ColumnLayout {
                        id: rowCol
                        width: parent.width; spacing: root.px(4)
                        Rectangle {
                            objectName: "bindingRow" + row.modelData
                            Layout.fillWidth: true
                            implicitHeight: rowLayout.implicitHeight + root.px(10)
                            radius: root.theme.radiusControl
                            color: row.editing ? root.theme.selection : root.theme.surface0
                            border.width: row.conflicted ? 2 : (activeFocus ? 2 : 0)
                            border.color: row.conflicted ? root.theme.red : root.theme.focusRing
                            activeFocusOnTab: true
                            property bool conflicted: row.conflicted
                            Keys.onReturnPressed: root.beginBindingEdit(row.modelData)
                            Keys.onEnterPressed: root.beginBindingEdit(row.modelData)
                            MouseArea { anchors.fill: parent; onClicked: root.beginBindingEdit(row.modelData) }
                            RowLayout {
                                id: rowLayout
                                anchors.fill: parent; anchors.margins: root.px(5); spacing: root.px(8)
                                Label { text: Logic.keysText(row.binding, root.mainModifier); font.weight: Font.DemiBold; Layout.preferredWidth: root.px(200); elide: Text.ElideRight }
                                Label { text: Logic.describe(row.binding); color: root.theme.subtext1; Layout.fillWidth: true; elide: Text.ElideRight }
                                ErrText { objectName: "conflictMark" + row.modelData; visible: row.conflicted; text: "Conflict" }
                                SmallButton { objectName: "dupBinding" + row.modelData; label: "Duplicate"; onClicked: root.duplicateBinding(row.modelData) }
                                SmallButton { objectName: "removeBinding" + row.modelData; label: "Remove"; dangerous: true; onClicked: root.removeBinding(row.modelData) }
                            }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: row.editing
                            sourceComponent: bindingFormComponent
                        }
                    }
                }
                footer: Item { width: 1; height: root.px(8) }
                ScrollBar.vertical: ScrollBar {}
            }

            // ===== Displays
            ListView {
                objectName: "pageDisplays"
                clip: true; boundsBehavior: Flickable.StopAtBounds
                model: root.monitorList.length
                spacing: root.px(8)
                header: ColumnLayout {
                    width: ListView.view.width - root.px(12); spacing: root.px(8)
                    Heading { text: "Displays" }
                    Hint { objectName: "monitorsEmpty"; visible: root.monitorList.length === 0; text: "Hyprland chooses automatically." }
                    SmallButton { objectName: "addMonitor"; label: "Add display"; enabled: root.monitorList.length < 16; onClicked: root.addMonitor() }
                }
                delegate: Rectangle {
                    id: mon
                    required property int index
                    readonly property var m: root.monitorList[index] ?? ({})
                    readonly property bool byName: m.match && m.match.name !== undefined
                    readonly property bool preferred: m.mode === "preferred" || m.mode === undefined
                    readonly property bool autoPos: m.position === "auto" || m.position === undefined
                    width: ListView.view.width - root.px(12)
                    implicitHeight: monCol.implicitHeight + root.px(16)
                    height: implicitHeight
                    radius: root.theme.radiusControl; color: root.theme.surface0
                    ColumnLayout {
                        id: monCol
                        anchors.fill: parent; anchors.margins: root.px(8); spacing: root.px(6)
                        RowLayout {
                            Combo { objectName: "monMatch" + index; model: ["Name", "Description"]
                                currentIndex: mon.byName ? 0 : 1
                                onActivated: i => root.setMonitor(mon.index, function (e) { e.match = i === 0 ? { name: "" } : { description: "" } }) }
                            Field { objectName: "monId" + index; Layout.fillWidth: true; placeholderText: "DP-1"
                                text: String(mon.m.match ? (mon.m.match.name ?? mon.m.match.description ?? "") : "")
                                onTextEdited: root.setMonitor(mon.index, function (e) { if (mon.byName) e.match = { name: text }; else e.match = { description: text } }) }
                            SmallButton { objectName: "monRemove" + index; label: "Remove"; dangerous: true; onClicked: root.removeMonitor(mon.index) }
                        }
                        RowLayout {
                            Check { objectName: "monPreferred" + index; text: "Preferred mode"; checked: mon.preferred
                                onToggled: root.setMonitor(mon.index, function (e) { e.mode = checked ? "preferred" : { width: 1920, height: 1080, refresh: 60 } }) }
                            NumberField { visible: !mon.preferred; objectName: "monW" + index; integer: true; from: 1; to: 16384
                                value: mon.preferred ? 0 : mon.m.mode.width
                                onEdited: v => root.setMonitor(mon.index, function (e) { e.mode.width = v }) }
                            Label { visible: !mon.preferred; text: "×" }
                            NumberField { visible: !mon.preferred; objectName: "monH" + index; integer: true; from: 1; to: 16384
                                value: mon.preferred ? 0 : mon.m.mode.height
                                onEdited: v => root.setMonitor(mon.index, function (e) { e.mode.height = v }) }
                            Label { visible: !mon.preferred; text: "@" }
                            NumberField { visible: !mon.preferred; objectName: "monR" + index; from: 1; to: 1000
                                value: mon.preferred ? 0 : mon.m.mode.refresh
                                onEdited: v => root.setMonitor(mon.index, function (e) { e.mode.refresh = v }) }
                            Label { visible: !mon.preferred; text: "Hz" }
                        }
                        RowLayout {
                            Check { objectName: "monAuto" + index; text: "Automatic position"; checked: mon.autoPos
                                onToggled: root.setMonitor(mon.index, function (e) { e.position = checked ? "auto" : { x: 0, y: 0 } }) }
                            Label { visible: !mon.autoPos; text: "x" }
                            NumberField { visible: !mon.autoPos; objectName: "monX" + index; integer: true; from: -100000; to: 100000
                                value: mon.autoPos ? 0 : mon.m.position.x
                                onEdited: v => root.setMonitor(mon.index, function (e) { e.position.x = v }) }
                            Label { visible: !mon.autoPos; text: "y" }
                            NumberField { visible: !mon.autoPos; objectName: "monY" + index; integer: true; from: -100000; to: 100000
                                value: mon.autoPos ? 0 : mon.m.position.y
                                onEdited: v => root.setMonitor(mon.index, function (e) { e.position.y = v }) }
                        }
                        RowLayout {
                            Label { text: "Scale" }
                            NumberField { objectName: "monScale" + index; from: 0.25; to: 4; value: Number(mon.m.scale ?? 1)
                                onEdited: v => root.setMonitor(mon.index, function (e) { e.scale = v }) }
                            Label { text: "Transform" }
                            SpinBox { objectName: "monTransform" + index; from: 0; to: 7; value: Number(mon.m.transform ?? 0)
                                onValueModified: root.setMonitor(mon.index, function (e) { e.transform = value }) }
                            Check { objectName: "monEnabled" + index; text: "Enabled"; checked: mon.m.enabled !== false
                                onToggled: root.setMonitor(mon.index, function (e) { e.enabled = checked }) }
                        }
                        ErrText { text: Logic.validateMonitor(mon.m) }
                    }
                }
                ScrollBar.vertical: ScrollBar {}
            }

            // ===== Start-up
            ListView {
                objectName: "pageStartup"
                clip: true; boundsBehavior: Flickable.StopAtBounds
                model: root.startupList.length
                spacing: root.px(6)
                header: ColumnLayout {
                    width: ListView.view.width - root.px(12); spacing: root.px(8)
                    Heading { text: "Start-up programs" }
                    Hint { visible: root.startupList.length === 0; text: "Nothing runs at sign-in." }
                    SmallButton { objectName: "addStartup"; label: "Add program"; enabled: root.startupList.length < 100; onClicked: root.addStartup("", false) }
                }
                delegate: ColumnLayout {
                    id: st
                    required property int index
                    readonly property var entry: root.startupList[index] ?? ({})
                    width: ListView.view.width - root.px(12); spacing: 2
                    RowLayout {
                        spacing: root.px(6)
                        Field { objectName: "startupCommand" + index; Layout.fillWidth: true; placeholderText: "Command"
                            text: String(st.entry.command ?? "")
                            onTextEdited: root.edit(function (d) { d.startup[st.index].command = text }) }
                        Check { objectName: "startupShell" + index; text: "Run through the shell"; checked: st.entry.shell === true
                            onToggled: root.edit(function (d) { d.startup[st.index].shell = checked }) }
                        SmallButton { objectName: "startupUp" + index; label: "Up"; enabled: index > 0; onClicked: root.moveStartup(st.index, -1) }
                        SmallButton { objectName: "startupDown" + index; label: "Down"; enabled: index < root.startupList.length - 1; onClicked: root.moveStartup(st.index, 1) }
                        SmallButton { objectName: "startupRemove" + index; label: "Remove"; dangerous: true; onClicked: root.removeStartup(st.index) }
                    }
                    Hint { visible: st.entry.shell === true; text: "Allows shell syntax such as pipes and variables." }
                    ErrText { objectName: "startupError" + index; text: Logic.validateCommand(st.entry.command) }
                }
                ScrollBar.vertical: ScrollBar {}
            }
        }

        // save diagnostics / result
        ColumnLayout {
            objectName: "resultArea"
            visible: root.notice !== null || root.saveDiagnostics.length > 0
            Layout.fillWidth: true; spacing: 2
            Label { objectName: "noticeText"; visible: root.notice !== null
                text: root.notice ? root.notice.text : ""
                color: root.notice && root.notice.kind === "ok" ? root.theme.green : root.theme.red }
            Repeater {
                model: root.saveDiagnostics
                delegate: ErrText {
                    required property var modelData
                    objectName: "saveDiagnostic"
                    visible: true
                    text: (modelData.pointer ? Logic.pointerText(modelData.pointer) + ": " : "") + modelData.message
                }
            }
        }

        // footer
        RowLayout {
            Layout.fillWidth: true
            ErrText { objectName: "blockedText"; visible: root.ready && root.hasErrors; Layout.fillWidth: true
                text: "Fix the marked entries to save." }
            Item { Layout.fillWidth: true; visible: !(root.ready && root.hasErrors) }
            Premium.PanelButton { objectName: "revertButton"; label: "Revert"; enabled: root.dirty && !root.busy; onClicked: root.reset() }
            Premium.PanelButton { objectName: "saveButton"; label: "Save"; accented: true
                enabled: root.dirty && !root.hasErrors && !root.busy; onClicked: root.save() }
        }
    }

    // ---- inline binding form (B6); edits a copy and applies on Enter
    Component {
        id: bindingFormComponent
        Rectangle {
            id: form
            objectName: "bindingForm"
            readonly property var b: root.editBinding
            implicitHeight: formCol.implicitHeight + root.px(16)
            radius: root.theme.radiusControl; color: root.theme.mantle
            border.width: 1; border.color: root.theme.controlOutline
            Component.onCompleted: keyField.forceActiveFocus()
            function setField(name, value) {
                var c = Logic.clone(root.editBinding); c[name] = value; root.editBinding = c
            }
            function toggleIn(name, item, on) {
                var c = Logic.clone(root.editBinding), l = (c[name] || []).filter(function (x) { return x !== item })
                if (on) l.push(item)
                c[name] = l; root.editBinding = c
            }
            Keys.onEscapePressed: event => { root.cancelBindingEdit(); event.accepted = true }
            Keys.onReturnPressed: event => { root.applyBindingEdit(); event.accepted = true }
            Keys.onEnterPressed: event => { root.applyBindingEdit(); event.accepted = true }
            ColumnLayout {
                id: formCol
                anchors.fill: parent; anchors.margins: root.px(8); spacing: root.px(6)
                Flow {
                    Layout.fillWidth: true; spacing: root.px(8)
                    Repeater {
                        model: ["MAIN", "SUPER", "ALT", "CTRL", "SHIFT"]
                        delegate: Check {
                            required property string modelData
                            objectName: "mod" + modelData
                            text: modelData === "MAIN" ? "Main (" + root.mainModifier + ")" : modelData
                            checked: form.b && form.b.modifiers.indexOf(modelData) >= 0
                            onToggled: form.toggleIn("modifiers", modelData, checked)
                        }
                    }
                }
                RowLayout {
                    Label { text: "Key" ; Layout.preferredWidth: root.px(80) }
                    Field { id: keyField; objectName: "formKey"; Layout.fillWidth: true; placeholderText: "Return, Q, mouse:272"
                        text: form.b ? form.b.key : ""; onTextEdited: form.setField("key", text) }
                    ErrText { text: form.b && form.b.key !== "" ? Logic.validateKey(form.b.key) : "" }
                }
                RowLayout {
                    Label { text: "Action"; Layout.preferredWidth: root.px(80) }
                    Combo {
                        objectName: "formAction"
                        readonly property string cur: form.b ? form.b.action : ""
                        model: root.actions.indexOf(cur) >= 0 || cur === "" ? root.actions : root.actions.concat([cur])
                        currentIndex: model.indexOf(cur)
                        onActivated: i => form.setField("action", model[i])
                    }
                    ErrText { text: form.b && form.b.action === "" ? "Choose an action" : "" }
                }
                RowLayout {
                    Label { text: "Argument"; Layout.preferredWidth: root.px(80) }
                    Field { objectName: "formArgument"; Layout.fillWidth: true
                        text: form.b ? form.b.argument : ""; onTextEdited: form.setField("argument", text) }
                    ErrText { text: form.b ? Logic.validateArgument(form.b.argument) : "" }
                }
                Flow {
                    Layout.fillWidth: true; spacing: root.px(8)
                    Repeater {
                        model: ["repeat", "locked", "release", "mouse", "nonConsuming"]
                        delegate: Check {
                            required property string modelData
                            objectName: "flag" + modelData
                            text: modelData
                            checked: form.b && form.b.flags.indexOf(modelData) >= 0
                            onToggled: form.toggleIn("flags", modelData, checked)
                        }
                    }
                }
                RowLayout {
                    Item { Layout.fillWidth: true }
                    Premium.PanelButton { objectName: "formCancel"; label: "Cancel"; onClicked: root.cancelBindingEdit() }
                    Premium.PanelButton { objectName: "formApply"; label: root.editIsNew ? "Add" : "Apply"; accented: true
                        enabled: form.b !== null && Logic.validateBinding(form.b) === ""; onClicked: root.applyBindingEdit() }
                }
            }
        }
    }
}
