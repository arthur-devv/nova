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
FocusScope {
    id: root
    readonly property string title: "Nova Search"
    readonly property bool hasQuery: query.trim().length > 0

    // ---- state exposed for tests and the host
    property string query: ""
    property var rows: []
    property int selectedIndex: -1
    readonly property int pageSize: 5
    property int firstResult: 0
    readonly property var visibleRows: rows.slice(firstResult, firstResult + pageSize)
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
    property int searchDelay: 90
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
        const next = query.trim() ? Rows.visibleRows(query, AppIndex.apps, WindowIndex.windows, backendRows) : [];
        if (!keepSelection) firstResult = 0;
        rows = next;
        let index = previous ? next.findIndex(r => r.appId === previous) : -1;
        selectedIndex = next.length ? Math.max(index, 0) : -1;
        revealSelection();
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
    function revealSelection() {
        firstResult = Math.max(0, Math.min(rows.length - pageSize, selectedIndex,
            Math.max(firstResult, selectedIndex - pageSize + 1)));
        if (selectedIndex >= 0)
            list.positionViewAtIndex(selectedIndex - firstResult, ListView.Contain);
    }
    onSelectedIndexChanged: revealSelection()
    function scrollResults(delta) {
        const start = Math.max(0, Math.min(firstResult + delta, rows.length - pageSize));
        if (start === firstResult) return;
        firstResult = start;
        selectedIndex = Math.max(start, Math.min(selectedIndex, start + pageSize - 1));
    }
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
    function closePanel() { panel.close(); }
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
            DesktopNavigation.navigate("navigate", act.panel, act.argument);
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
        else if (event.key === Qt.Key_PageDown) moveSelection(pageSize);
        else if (event.key === Qt.Key_PageUp) moveSelection(-pageSize);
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
    readonly property bool motionEnabled: !UiPreferences.reducedMotion && !NovaScale.reducedMotionActive
    property real reveal: 1
    NumberAnimation {
        id: entrance
        target: root
        property: "reveal"
        from: 0
        to: 1
        duration: NovaScale.motion("panel")
        easing.type: Easing.OutCubic
    }
    Process {
        id: refreshIndex
        command: ["python3", root.scriptsDir + "/aurora-command.py", "refresh"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.hasQuery && text.includes('"ready"') && ["All", "Files"].includes(Search.parse(root.query).category))
                    debounce.restart();
            }
        }
    }
    function opened() {
        if (!runner && visible && !refreshIndex.running) refreshIndex.running = true;
        query = "";
        errorText = "";
        rebuild(false);
        field.forceActiveFocus();
        if (motionEnabled) entrance.restart();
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
    function rowItem(index) { return list.itemAtIndex(index - firstResult); }

    FontMetrics { id: detailMetrics; font.pixelSize: NovaScale.type("detail") }
    readonly property real sectionHeight: Math.ceil(detailMetrics.height) + NovaScale.space("medium")
    readonly property real rowHeight: iconSize + 3 * NovaScale.space("small")
    readonly property real resultsHeight: visibleRows.length * rowHeight + Rows.sectionStarts(visibleRows).length * sectionHeight

    // ---- view
    // The host centres the slot. Keep the whole visible panel centred inside it.
    Panel {
        id: panel
        objectName: "searchPanel"
        showHeader: false
        activityPending: root.searching || (!AppIndex.loaded && !AppIndex.failed)
        activityY: fieldBox.height - 2
        sidebarLayout: true
        width: parent.width
        y: (root.height - height) / 2
        opacity: root.motionEnabled ? root.reveal : 1
        scale: root.motionEnabled ? 0.988 + 0.012 * root.reveal : 1

        // Animate only the results area, so opening never grows the field
        // from zero and the panel stays centred even when typing rapidly.
        property real expansion: root.hasQuery
            ? Math.max(root.resultsHeight, empty.implicitHeight + NovaScale.space("large"))
              + NovaScale.space("medium") + (errorLine.visible ? errorLine.implicitHeight : 0) : 0
        Behavior on expansion {
            enabled: root.motionEnabled
            NumberAnimation { duration: NovaScale.motion("panel"); easing.type: Easing.OutCubic }
        }
        height: Math.min(root.height, fieldBox.height + filters.height + expansion)
        border.color: field.activeFocus ? NovaColors.focusRing : NovaColors.border

        Item {
            id: fieldBox
            width: parent.width
            height: Math.max(NovaScale.px(62), field.implicitHeight + NovaScale.space("large"))

            AuroraIcon {
                x: NovaScale.px(20)
                anchors.verticalCenter: parent.verticalCenter
                width: NovaScale.px(24); height: width
                iconName: "launcher"
                colored: false
            }
            Rectangle {
                id: escapeHint
                visible: parent.width > NovaScale.px(430)
                anchors.right: parent.right
                anchors.rightMargin: NovaScale.space("medium")
                anchors.verticalCenter: parent.verticalCenter
                width: hint.implicitWidth + NovaScale.space("medium")
                height: hint.implicitHeight + NovaScale.space("small")
                radius: NovaScale.px(7)
                color: Qt.alpha(NovaColors.textPrimary, 0.065)
                border.color: Qt.alpha(NovaColors.textPrimary, 0.12)
                Text {
                    id: hint
                    anchors.centerIn: parent
                    text: "Esc"
                    color: NovaColors.textSecondary
                    font.family: UiPreferences.fontFamily
                    font.pixelSize: NovaScale.type("detail")
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                x: NovaScale.space("medium")
                width: parent.width - 2 * x
                height: 1
                color: NovaColors.border
            }
            TextInput {
                id: field
                objectName: "searchField"
                anchors.fill: parent
                anchors.leftMargin: NovaScale.px(58)
                anchors.rightMargin: escapeHint.visible ? escapeHint.width + 2 * NovaScale.space("medium") : NovaScale.space("medium")
                font.family: UiPreferences.fontFamily
                verticalAlignment: TextInput.AlignVCenter
                color: NovaColors.textPrimary
                selectionColor: NovaColors.accent
                selectedTextColor: NovaColors.textOnAccent
                font.pixelSize: NovaScale.type("section")
                clip: true
                focus: true
                Accessible.name: root.title
                onTextChanged: if (root.query !== text) root.query = text
                Keys.onPressed: event => root.handleKey(event)
                Text {
                    visible: field.text === "" && !field.inputMethodComposing
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.title
                    font.family: UiPreferences.fontFamily
                    color: NovaColors.textMuted
                    font.pixelSize: NovaScale.type("section")
                }
            }
        }

        Item {
            id: filters
            anchors.top: fieldBox.bottom
            width: parent.width
            height: NovaScale.px(46)
            readonly property var intent: Search.parse(root.query)
            Flickable {
                anchors.fill: parent
                anchors.leftMargin: NovaScale.space("medium")
                anchors.rightMargin: NovaScale.space("medium")
                clip: true
                contentWidth: scopes.width
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                Row {
                    id: scopes
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: NovaScale.space("small")
                    Repeater {
                        model: [["All", "", "All"], ["Apps", "apps ", "Apps"], ["Files", "files ", "Files"],
                                ["Recent", "recent ", "recent"], ["Contents", "content ", "content"],
                                ["Settings", "settings ", "Settings"], ["Windows", "windows ", "Windows"]]
                        delegate: Rectangle {
                            required property var modelData
                            objectName: "scope" + modelData[0]
                            readonly property bool active: (filters.intent.scope || filters.intent.category) === modelData[2]
                            width: scopeText.implicitWidth + NovaScale.space("medium")
                            height: scopeText.implicitHeight + NovaScale.space("small") * 2
                            radius: NovaScale.px(8)
                            color: Qt.alpha(NovaColors.accent, hover.pressed ? 0.28 : active ? 0.19 : hover.containsMouse ? 0.10 : 0)
                            Behavior on color {
                                enabled: root.motionEnabled
                                ColorAnimation { duration: NovaScale.motion("fast"); easing.type: Easing.OutQuad }
                            }
                            Accessible.role: Accessible.Button
                            Accessible.name: modelData[0]
                            function choose() {
                                root.query = modelData[1] + filters.intent.text;
                                field.cursorPosition = field.text.length;
                                field.forceActiveFocus();
                            }
                            Accessible.onPressAction: choose()
                            Text {
                                id: scopeText
                                anchors.centerIn: parent
                                text: modelData[0]
                                font.family: UiPreferences.fontFamily
                                font.pixelSize: NovaScale.type("detail")
                                font.weight: parent.active ? Font.DemiBold : Font.Medium
                                color: parent.active ? NovaColors.accent : NovaColors.textSecondary
                            }
                            MouseArea {
                                id: hover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: parent.choose()
                            }
                        }
                    }
                }
            }
        }

        ListView {
            id: list
            objectName: "resultList"
            visible: root.hasQuery
            opacity: root.hasQuery ? 1 : 0
            Behavior on opacity {
                enabled: root.motionEnabled
                NumberAnimation { duration: NovaScale.motion("fast"); easing.type: Easing.OutQuad }
            }
            anchors.top: filters.bottom
            anchors.topMargin: NovaScale.space("small")
            anchors.bottom: errorLine.visible ? errorLine.top : parent.bottom
            anchors.bottomMargin: NovaScale.space("small")
            x: NovaScale.space("small")
            width: parent.width - 2 * x
            clip: true
            model: root.visibleRows
            WheelHandler {
                enabled: root.rows.length > root.pageSize
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                property real remainder: 0
                onWheel: event => {
                    if (event.angleDelta.y > 0 ? !list.atYBeginning : !list.atYEnd) {
                        event.accepted = false;
                        return;
                    }
                    remainder += event.pixelDelta.y ? event.pixelDelta.y / root.rowHeight : event.angleDelta.y / 120;
                    const steps = Math.trunc(remainder);
                    remainder -= steps;
                    if (steps) root.scrollResults(-steps);
                    event.accepted = true;
                }
            }
            boundsBehavior: Flickable.StopAtBounds
            reuseItems: false

            delegate: Item {
                id: del
                required property var modelData
                required property int index
                readonly property int resultIndex: root.firstResult + index
                readonly property bool selected: resultIndex === root.selectedIndex
                readonly property bool showLabel: index === 0 || root.visibleRows[index - 1]?.sectionLabel !== modelData.sectionLabel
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
                    height: del.showLabel ? root.sectionHeight : 0
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: NovaScale.space("small")
                    text: del.modelData.sectionLabel
                    color: NovaColors.textMuted
                    font.pixelSize: NovaScale.type("detail")
                    font.family: UiPreferences.fontFamily
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    id: rowBox
                    y: label.height
                    width: parent.width
                    height: root.rowHeight
                    radius: NovaScale.radius("control")
                    color: "transparent"
                    Rectangle {
                        id: bg
                        anchors.fill: parent
                        radius: parent.radius
                        border.width: del.selected ? 1 : 0
                        border.color: UiPreferences.highContrast ? NovaColors.focusRing : Qt.alpha(NovaColors.accent, 0.26)
                        color: del.selected ? root.selectedColor : Qt.alpha(NovaColors.accent, 0)
                        Behavior on color {
                            enabled: root.motionEnabled
                            ColorAnimation { duration: NovaScale.motion("fast"); easing.type: Easing.OutQuad }
                        }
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
                            radius: NovaScale.radius("control")
                            color: Qt.alpha(NovaColors.accent, 0.14)
                            readonly property string settingIcon: ({
                                "setting:bluetooth":"bluetooth", "setting:network":"network", "setting:volume":"sound",
                                "setting:monitors":"displays", "setting:notifications":"notifications",
                                "setting:settings":"appearance", "setting:clipboard":"tools"
                            })[del.modelData.appId] || ""
                            Text {
                                anchors.centerIn: parent
                                visible: !badgeBox.settingIcon
                                text: Rows.firstLetter(del.modelData.name)
                                color: NovaColors.textPrimary
                                font.pixelSize: NovaScale.type("body")
                            }
                            AuroraIcon {
                                visible: badgeBox.settingIcon !== ""
                                anchors.centerIn: parent
                                width: NovaScale.px(20); height: width
                                iconName: badgeBox.settingIcon
                                colored: false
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
                        font.family: UiPreferences.fontFamily
                        font.weight: del.selected ? Font.DemiBold : Font.Medium
                        textFormat: Text.PlainText
                        text: del.modelData.name
                        elide: Text.ElideRight
                        color: NovaColors.textPrimary
                        font.pixelSize: NovaScale.type("body")
                    }
                    Text {
                        id: subtitle
                        anchors.right: del.selected ? returnHint.left : parent.right
                        anchors.rightMargin: NovaScale.space("medium")
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: UiPreferences.fontFamily
                        textFormat: Text.PlainText
                        width: Math.min(implicitWidth, parent.width * 0.4)
                        text: del.modelData.subtitle || ""
                        elide: del.modelData.sectionLabel === "Files" ? Text.ElideMiddle : Text.ElideRight
                        color: NovaColors.textSecondary
                        font.pixelSize: NovaScale.type("detail")
                    }
                    Text {
                        id: returnHint
                        visible: del.selected
                        anchors.right: parent.right
                        anchors.rightMargin: NovaScale.space("medium")
                        anchors.verticalCenter: parent.verticalCenter
                        text: "↵"
                        color: NovaColors.accent
                        font.pixelSize: NovaScale.type("section")
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onPositionChanged: root.selectedIndex = del.resultIndex
                        onClicked: { root.selectedIndex = del.resultIndex; root.activateRow(del.modelData); }
                    }
                }
            }
        }

        Text {
            id: empty
            objectName: "emptyText"
            visible: root.hasQuery && root.rows.length === 0
            anchors.top: filters.bottom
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
            visible: root.hasQuery && root.errorText !== ""
            bottomPadding: NovaScale.space("small")
            anchors.bottom: parent.bottom
            width: parent.width
            wrapMode: Text.WordWrap
            text: root.errorText
            color: NovaColors.danger
            font.pixelSize: NovaScale.type("detail")
        }
    }
}
