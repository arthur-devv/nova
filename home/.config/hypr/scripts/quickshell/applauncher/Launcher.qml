import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../"
import "../premium"
import "LauncherRows.js" as Rows
import "LauncherSearch.js" as Search

// Nova launcher panel (CR-017), registry name `applauncher`.
// One search box for apps, windows, settings, calculations, files, clipboard
// items and the web. Row building and activation decisions live in
// LauncherRows.js; this file only does the I/O.
Panel {
    id: root
    title: "Search"

    // ---- state exposed for tests and the host
    property string query: ""
    property var rows: []
    property int selectedIndex: -1
    property bool searching: false
    property bool searchFailed: false
    property string errorText: ""
    property var backendRows: []
    property double lastLoadAt: 0
    readonly property bool searchFocused: field.activeFocus
    readonly property string emptyText: Search.emptyMessage(query, AppIndex.loaded, AppIndex.failed, searching, searchFailed)

    // ---- seams (tests replace these; null means the real thing)
    property string scriptsDir: Quickshell.env("HOME") + "/.config/hypr/scripts"
    property string homeDir: Quickshell.env("HOME")
    property int searchDelay: 150
    property int staleAfterMs: 60000
    property var runner: null        // function(argv, callback(ok, stdoutText))
    property var launchHook: null    // function(argv, workingDirectory)
    property var dispatchHook: null  // function(dispatchString)
    property var iconLookup: null    // function(name) -> url or ""
    property var clock: function () { return Date.now(); }

    readonly property real iconSize: NovaScale.icon("application")
    readonly property color selectedColor: Qt.alpha(NovaColors.accent, 0.18)
    property int _requestId: 0

    // ---- rows
    function rebuild(keepSelection) {
        const previous = keepSelection && selectedIndex >= 0 && selectedIndex < rows.length ? rows[selectedIndex].appId : "";
        const next = Rows.visibleRows(query, AppIndex.apps, WindowIndex.windows, backendRows);
        rows = next;
        let index = previous ? next.findIndex(r => r.appId === previous) : -1;
        selectedIndex = next.length ? Math.max(index, 0) : -1;
    }
    onQueryChanged: {
        if (field.text !== query) field.text = query;
        errorText = "";
        backendRows = [];
        searchFailed = false;
        _requestId++;              // any reply still in flight is now stale
        searching = query.trim() !== "";
        if (searching) debounce.restart(); else debounce.stop();
        rebuild(false);
    }
    onBackendRowsChanged: rebuild(true)
    onSelectedIndexChanged: if (selectedIndex >= 0) list.positionViewAtIndex(selectedIndex, ListView.Contain)
    Connections { target: AppIndex; function onAppsChanged() { root.lastLoadAt = root.clock(); root.rebuild(true); } }
    Connections { target: WindowIndex; function onWindowsChanged() { root.rebuild(true); } }

    // ---- processes
    function runScript(script, args, callback) {
        const argv = ["python3", scriptsDir + "/" + script].concat(args);
        if (runner) { runner(argv, callback); return; }
        processFactory.createObject(root, {command: argv, done: callback, running: true});
    }
    Component {
        id: processFactory
        Item {
            id: job
            visible: false
            property var command: []
            property var done: null
            property bool running: false
            property string output: ""
            property bool exitedOk: false
            property bool haveExit: false
            property bool haveOutput: false
            property bool finished: false
            function finish(ok) {
                if (finished) return;
                finished = true;
                const callback = done;
                destroy();
                if (callback) callback(ok, output);
            }
            Process {
                command: job.command
                running: job.running
                stdout: StdioCollector {
                    onStreamFinished: { job.output = text; job.haveOutput = true; if (job.haveExit) job.finish(job.exitedOk); }
                }
                onExited: (code, status) => { job.exitedOk = code === 0 && status === 0; job.haveExit = true; if (job.haveOutput) job.finish(job.exitedOk); }
            }
            Timer { interval: 10000; running: true; onTriggered: job.finish(false) }
        }
    }

    // ---- back-end search, debounced
    Timer {
        id: debounce
        interval: root.searchDelay
        onTriggered: {
            const id = ++root._requestId;
            root.runScript("aurora-command.py", ["search", root.query], (ok, text) => {
                if (id !== root._requestId) return;   // an older reply never wins
                root.searching = false;
                const reply = ok ? Rows.parseSearchReply(text) : {ok: false, rows: []};
                root.searchFailed = !reply.ok;
                root.backendRows = reply.rows;
            });
        }
    }

    // ---- activation
    function closePanel() { root.close(); }
    function activateRow(row) {
        const act = Rows.activation(row);
        if (act.kind === "app") {
            if (launchHook) launchHook(act.argv, homeDir);
            else Quickshell.execDetached({command: act.argv, workingDirectory: homeDir});
            closePanel();
        } else if (act.kind === "window") {
            const request = "focuswindow address:" + act.address;
            if (dispatchHook) dispatchHook(request); else HyprDispatch.dispatch(request);
            closePanel();
        } else if (act.kind === "setting") {
            DesktopNavigation.navigate("navigate", act.panel, "");
        } else if (act.kind === "command") {
            errorText = "";
            runScript(act.script === "clipboard" ? "aurora-clipboard.py" : "aurora-command.py", act.args, (ok, text) => {
                const error = Rows.parseActionReply(text, ok);
                if (error) errorText = error; else closePanel();
            });
        }
    }
    function activateSelected() { if (selectedIndex >= 0 && selectedIndex < rows.length) activateRow(rows[selectedIndex]); }

    // ---- keys
    function moveSelection(delta) { selectedIndex = Rows.clampIndex(selectedIndex + delta, rows.length); }
    function handleKey(event) {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        let handled = true;
        if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N)) moveSelection(1);
        else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_P)) moveSelection(-1);
        else if (event.key === Qt.Key_PageDown) moveSelection(5);
        else if (event.key === Qt.Key_PageUp) moveSelection(-5);
        else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            const target = Rows.nextSectionStart(rows, selectedIndex, event.key === Qt.Key_Backtab);
            if (target >= 0) selectedIndex = target;
        }
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) activateSelected();
        else if (event.key === Qt.Key_Escape) { if (query !== "") query = ""; else closePanel(); }
        else handled = false;
        event.accepted = handled;
    }

    // ---- opening
    function opened() {
        query = "";
        errorText = "";
        rebuild(false);
        field.forceActiveFocus();
        if (clock() - lastLoadAt > staleAfterMs) AppIndex.refresh();
    }
    onVisibleChanged: if (visible) opened()
    Component.onCompleted: opened()

    // ---- icons
    function iconSourceFor(icon) {
        const kind = Rows.iconKind(icon);
        if (kind === "file") return Rows.fileUrl(icon);
        if (kind === "theme") return iconLookup ? String(iconLookup(icon) || "") : String(Quickshell.iconPath(icon, true) || "");
        return "";
    }
    function rowItem(index) { return list.itemAtIndex(index); }

    // ---- view
    Item {
        anchors.fill: parent

        Rectangle {
            id: fieldBox
            width: parent.width
            height: NovaScale.px(44)
            radius: NovaScale.radius("control")
            color: NovaColors.surfaceSunken
            border.width: 1
            border.color: field.activeFocus ? NovaColors.focusRing : NovaColors.border

            TextInput {
                id: field
                objectName: "searchField"
                anchors.fill: parent
                anchors.leftMargin: NovaScale.space("medium")
                anchors.rightMargin: NovaScale.space("medium")
                verticalAlignment: TextInput.AlignVCenter
                color: NovaColors.textPrimary
                selectionColor: NovaColors.accent
                selectedTextColor: NovaColors.textOnAccent
                font.pixelSize: NovaScale.type("body")
                clip: true
                focus: true
                Accessible.name: "Search"
                onTextChanged: if (root.query !== text) root.query = text
                Keys.onPressed: event => root.handleKey(event)
                Text {
                    visible: field.text === "" && !field.inputMethodComposing
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Search apps, windows and settings"
                    color: NovaColors.textMuted
                    font.pixelSize: NovaScale.type("body")
                }
            }
        }

        ListView {
            id: list
            objectName: "resultList"
            anchors.top: fieldBox.bottom
            anchors.topMargin: NovaScale.space("small")
            anchors.bottom: errorLine.visible ? errorLine.top : parent.bottom
            width: parent.width
            clip: true
            model: root.rows
            boundsBehavior: Flickable.StopAtBounds
            reuseItems: false

            delegate: Item {
                id: del
                required property var modelData
                required property int index
                readonly property bool selected: index === root.selectedIndex
                readonly property bool showLabel: index === 0 || root.rows[index - 1].sectionLabel !== modelData.sectionLabel
                readonly property string iconSource: root.iconSourceFor(modelData.icon)
                readonly property bool hasImage: iconSource !== "" && iconImage.status !== Image.Error
                property alias background: bg
                property alias subtitleItem: subtitle
                property alias labelItem: label
                property alias badge: badgeBox
                property alias image: iconImage
                width: ListView.view ? ListView.view.width : 0
                height: (showLabel ? label.height : 0) + rowBox.height

                Text {
                    id: label
                    visible: del.showLabel
                    height: visible ? implicitHeight + NovaScale.space("small") : 0
                    verticalAlignment: Text.AlignBottom
                    leftPadding: NovaScale.space("small")
                    text: del.modelData.sectionLabel
                    color: NovaColors.textMuted
                    font.pixelSize: NovaScale.type("detail")
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1
                }
                Rectangle {
                    id: rowBox
                    y: label.height
                    width: parent.width
                    height: root.iconSize + NovaScale.space("small") * 2
                    radius: NovaScale.radius("control")
                    color: "transparent"
                    Rectangle {
                        id: bg
                        anchors.fill: parent
                        radius: parent.radius
                        color: del.selected ? root.selectedColor : "transparent"
                    }
                    Item {
                        id: iconBox
                        x: NovaScale.space("small")
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.iconSize
                        height: root.iconSize
                        Image {
                            id: iconImage
                            anchors.fill: parent
                            visible: del.hasImage
                            source: del.iconSource
                            sourceSize: Qt.size(width * 2, height * 2)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }
                        Rectangle {
                            id: badgeBox
                            anchors.fill: parent
                            visible: !del.hasImage
                            radius: width / 2
                            color: NovaColors.surfaceRaised
                            Text {
                                anchors.centerIn: parent
                                text: Rows.firstLetter(del.modelData.name)
                                color: NovaColors.textPrimary
                                font.pixelSize: NovaScale.type("body")
                            }
                        }
                    }
                    Text {
                        id: title
                        anchors.left: iconBox.right
                        anchors.leftMargin: NovaScale.space("medium")
                        anchors.right: subtitle.left
                        anchors.rightMargin: NovaScale.space("small")
                        anchors.verticalCenter: parent.verticalCenter
                        text: del.modelData.name
                        elide: Text.ElideRight
                        color: NovaColors.textPrimary
                        font.pixelSize: NovaScale.type("body")
                    }
                    Text {
                        id: subtitle
                        anchors.right: parent.right
                        anchors.rightMargin: NovaScale.space("medium")
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.width * 0.4)
                        text: del.modelData.subtitle || ""
                        elide: Text.ElideRight
                        color: NovaColors.textSecondary
                        font.pixelSize: NovaScale.type("detail")
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onPositionChanged: root.selectedIndex = del.index
                        onClicked: { root.selectedIndex = del.index; root.activateRow(del.modelData); }
                    }
                }
            }
        }

        Text {
            objectName: "emptyText"
            visible: root.rows.length === 0
            anchors.top: fieldBox.bottom
            anchors.topMargin: NovaScale.space("large")
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.emptyText
            color: NovaColors.textSecondary
            font.pixelSize: NovaScale.type("body")
        }

        Text {
            id: errorLine
            objectName: "errorLine"
            visible: root.errorText !== ""
            anchors.bottom: parent.bottom
            width: parent.width
            wrapMode: Text.WordWrap
            text: root.errorText
            color: NovaColors.danger
            font.pixelSize: NovaScale.type("detail")
        }
    }
}
