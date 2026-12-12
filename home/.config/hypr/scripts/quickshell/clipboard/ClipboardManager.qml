import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
import "../premium" as Premium

Premium.Panel {
    id: root
    title: "Clipboard"
    headerIcon: "tools"
    accentColor: theme.blue
    subtitle: paused ? "History paused — saved copies remain available" : ""

    // ---- state ------------------------------------------------------------
    property var clips: []
    property int total: 0
    property bool paused: false
    property bool confirmClear: false
    property string error: ""
    property string action: "list"
    property bool appending: false
    property bool reloadPending: false
    property string loadedQuery: ""
    property string selectedId: ""
    property int selectedIndex: -1
    property var previewData: null
    property int revision: 0
    // Re-read on a timer so "2 minutes ago" does not go stale while the panel sits open.
    property double now: Date.now()
    readonly property string currentQuery: search.text
    readonly property bool resultsCurrent: loadedQuery === search.text && !debounce.running
    readonly property string backend: Quickshell.env("HOME") + "/.config/hypr/scripts/aurora-clipboard.py"
    readonly property var selectedEntry: {
        let tick = root.revision;
        return selectedIndex >= 0 && selectedIndex < clipModel.count ? clipModel.get(selectedIndex).entry : null;
    }
    readonly property string selectedKind: kindOf(selectedEntry)
    // The list preview is capped at 800 characters; the detail pane asks the
    // backend for the whole thing and falls back until that arrives.
    readonly property string detailText: {
        let entry = root.selectedEntry;
        if (!entry || entry.type === "image") return "";
        if (previewData && previewData.id === root.selectedId && previewData.fullText) return previewData.fullText;
        return entry.content || "";
    }

    // ---- content classification -------------------------------------------
    function kindOf(entry) {
        if (!entry) return "none";
        if (entry.type === "image") return "image";
        let text = String(entry.content || "").trim();
        if (text === "") return "text";
        if (/^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(text)) return "colour";
        if (/^[a-z][a-z0-9+.-]*:\/\/\S+$/i.test(text) || /^www\.[^\s]+$/i.test(text)) return "link";
        if (/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(text)) return "email";
        if (/^(~|\.{0,2}\/)[^\0\n]*$/.test(text) && !/\s/.test(text)) return "path";
        if (/^-?[\d][\d\s,._]*%?$/.test(text)) return "number";
        if (text.indexOf("\n") >= 0) return /[{};()=><]|^\s*(const|let|var|def|function|class|import|from|if|for|while|return)\b/m.test(text) ? "code" : "multiline";
        return "text";
    }
    function badgeFor(kind) {
        return kind === "colour" ? "COLOUR" : kind === "link" ? "LINK" : kind === "email" ? "EMAIL"
             : kind === "path" ? "PATH" : kind === "number" ? "NUMBER" : kind === "code" ? "CODE"
             : kind === "image" ? "IMAGE" : kind === "multiline" ? "TEXT" : "TEXT";
    }
    function kindColour(kind, entry) {
        if (kind === "colour" && entry) return swatchColour(entry);
        return kind === "link" ? theme.blue : kind === "email" ? theme.teal : kind === "path" ? theme.peach
             : kind === "code" ? theme.mauve : kind === "number" ? theme.yellow : kind === "image" ? theme.green
             : theme.subtext0;
    }
    // Qt parses #RGB / #RRGGBB / #AARRGGBB; anything else would log a warning.
    function swatchColour(entry) {
        let text = String(entry && entry.content || "").trim();
        return /^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(text) ? text : root.theme.surface2;
    }
    function monospaced(kind) {
        return kind === "code" || kind === "path" || kind === "colour" || kind === "number";
    }
    function summaryFor(entry) {
        if (!entry) return "";
        if (entry.type === "image") return "Copied image";
        let text = String(entry.content || "");
        return text.trim() === "" ? "Whitespace" : text.replace(/\s+/g, " ").trim();
    }

    // ---- time -------------------------------------------------------------
    function relativeTime(ts) {
        if (!ts) return "";
        let seconds = Math.max(0, root.now / 1000 - ts);
        if (seconds < 45) return "just now";
        if (seconds < 90) return "a minute ago";
        if (seconds < 3600) return Math.round(seconds / 60) + " minutes ago";
        if (seconds < 7200) return "an hour ago";
        if (seconds < 86400) return Math.round(seconds / 3600) + " hours ago";
        if (seconds < 172800) return "yesterday";
        if (seconds < 604800) return Math.round(seconds / 86400) + " days ago";
        return Qt.formatDate(new Date(ts * 1000), "d MMM");
    }
    function groupOf(entry) {
        if (!entry) return "Earlier";
        if (entry.pinned) return "Pinned";
        if (!entry.ts) return "Earlier";
        let stamp = entry.ts * 1000;
        let today = new Date(root.now);
        let midnight = new Date(today.getFullYear(), today.getMonth(), today.getDate()).getTime();
        if (stamp >= midnight) return "Today";
        if (stamp >= midnight - 86400000) return "Yesterday";
        if (stamp >= midnight - 6 * 86400000) return "Earlier this week";
        return "Earlier";
    }

    // ---- model ------------------------------------------------------------
    ListModel { id: clipModel; dynamicRoles: true }
    function syncModel() {
        let previousGroup = "";
        for (let i = 0; i < clips.length; i++) {
            let group = groupOf(clips[i]);
            let row = {entry: clips[i], group: group, showHeader: group !== previousGroup};
            previousGroup = group;
            if (i < clipModel.count) clipModel.set(i, row); else clipModel.append(row);
        }
        if (clipModel.count > clips.length) clipModel.remove(clips.length, clipModel.count - clips.length);
        revision++;
        restoreSelection();
    }
    function restoreSelection() {
        if (clipModel.count === 0) { selectedIndex = -1; selectedId = ""; previewData = null; return; }
        let index = -1;
        for (let i = 0; i < clipModel.count; i++) if (clipModel.get(i).entry.id === selectedId) { index = i; break; }
        if (index < 0) index = Math.min(Math.max(selectedIndex, 0), clipModel.count - 1);
        select(index, false);
    }
    function select(index, reveal) {
        if (index < 0 || index >= clipModel.count) return;
        selectedIndex = index;
        let id = clipModel.get(index).entry.id;
        if (id !== selectedId) { selectedId = id; previewData = null; previewDebounce.restart(); }
        if (reveal) list.positionViewAtIndex(index, ListView.Contain);
    }
    function move(delta) {
        if (clipModel.count === 0) return;
        select(Math.min(clipModel.count - 1, Math.max(0, (selectedIndex < 0 ? 0 : selectedIndex) + delta)), true);
        maybeLoadMore();
    }

    // ---- backend ----------------------------------------------------------
    function refresh() {
        if (worker.running) { reloadPending = true; return; }
        appending = false; action = "list"; error = "";
        worker.requestQuery = search.text; worker.requestOffset = 0;
        worker.command = ["python3", backend, "list", search.text, "0"];
        worker.running = true;
    }
    function loadMore() {
        if (worker.running || !resultsCurrent || clips.length >= total) return;
        appending = true; action = "list";
        worker.requestQuery = search.text; worker.requestOffset = clips.length;
        worker.command = ["python3", backend, "list", search.text, String(clips.length)];
        worker.running = true;
    }
    function maybeLoadMore() { if (clips.length < total) loadMore(); }
    function run(kind, key) {
        if (worker.running) return;
        if (["copy", "pin", "unpin", "delete"].includes(kind) && !resultsCurrent) return;
        appending = false; action = kind; error = "";
        worker.requestQuery = search.text; worker.requestOffset = 0;
        worker.command = ["python3", backend, kind].concat(key ? [key] : []);
        worker.running = true;
    }
    function copySelected() { if (selectedEntry) run("copy", selectedEntry.id); }
    function togglePinSelected() { if (selectedEntry) run(selectedEntry.pinned ? "unpin" : "pin", selectedEntry.id); }
    function deleteSelected() {
        if (!selectedEntry) return;
        let target = selectedEntry.id;
        // Land on the following row once this one disappears, the way a list should.
        selectedId = selectedIndex + 1 < clipModel.count ? clipModel.get(selectedIndex + 1).entry.id : "";
        run("delete", target);
    }
    function fetchPreview() {
        let entry = root.selectedEntry;
        if (!entry || entry.type === "image") return;
        if (previewWorker.running) { previewDebounce.restart(); return; }
        previewWorker.command = ["python3", backend, "preview", entry.id];
        previewWorker.running = true;
    }

    onActiveFocusChanged: if (activeFocus) Qt.callLater(() => { if (root.visible) search.forceActiveFocus(); })
    Component.onCompleted: refresh()
    onVisibleChanged: {
        if (visible) { now = Date.now(); refresh(); }
        else { confirmClear = false; previewData = null; }
    }
    Timer { id: debounce; interval: 160; onTriggered: root.refresh() }
    Timer { id: previewDebounce; interval: 130; onTriggered: root.fetchPreview() }
    Timer { interval: 30000; repeat: true; running: root.visible; onTriggered: root.now = Date.now() }

    Process {
        id: worker
        property string requestQuery: ""
        property int requestOffset: 0
        stdout: StdioCollector { onStreamFinished: {
            if (root.action === "list" && worker.requestQuery !== search.text) { root.reloadPending = true; return; }
            try {
                let d = JSON.parse(text);
                root.error = d.error || "";
                if (d.error) { AuroraFeedback.show(d.error); return; }
                if (root.action === "list") {
                    let items = d.items || [];
                    root.clips = (root.appending && worker.requestOffset > 0) ? root.clips.concat(items) : items;
                    root.total = d.total || 0;
                    root.paused = !!d.paused;
                    root.loadedQuery = worker.requestQuery;
                    root.syncModel();
                } else {
                    if (d.paused !== undefined) root.paused = d.paused;
                    if (d.message) AuroraFeedback.show(d.message);
                    if (root.action === "copy") root.close(); else root.reloadPending = true;
                }
            } catch (e) { root.error = "Clipboard unavailable. Try Refresh."; }
        }}
        onExited: () => { if (root.reloadPending) { root.reloadPending = false; Qt.callLater(() => root.refresh()); } }
    }
    Process {
        id: previewWorker
        stdout: StdioCollector { onStreamFinished: {
            try {
                let d = JSON.parse(text);
                if (!d.error && d.id === root.selectedId) root.previewData = d;
            } catch (e) {}
        }}
    }

    headerActions: [
        Premium.PanelButton {
            objectName: "clipboardPause"
            label: root.paused ? "Resume" : "Pause"
            quiet: true
            accented: root.paused
            enabled: !worker.running && root.resultsCurrent
            onClicked: root.run(root.paused ? "resume" : "pause")
        },
        Premium.PanelButton {
            objectName: "clipboardClear"
            label: "Clear"
            quiet: true
            dangerous: root.confirmClear
            enabled: !worker.running
            onClicked: root.confirmClear = !root.confirmClear
        }
    ]

    // ---- small shared pieces ----------------------------------------------
    component Badge: Rectangle {
        id: badge
        property string label: ""
        property color tone: root.theme.subtext0
        implicitWidth: badgeText.implicitWidth + 14
        implicitHeight: Math.round(18 * UiPreferences.densityFactor)
        radius: height / 2
        color: Qt.alpha(badge.tone, 0.16)
        border.width: 1
        border.color: Qt.alpha(badge.tone, 0.30)
        Text {
            id: badgeText
            anchors.centerIn: parent
            text: badge.label
            textFormat: Text.PlainText
            color: badge.tone
            font.family: UiPreferences.fontFamily
            font.pixelSize: Math.max(10, root.theme.typeDetail - 3)
            font.weight: Font.DemiBold
            font.letterSpacing: 0.6
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        AuroraTextField {
            id: search
            objectName: "auroraClipboardSearch"
            Layout.fillWidth: true
            clearButtonEnabled: true
            placeholderText: "Search all clipboard history…"
            Accessible.name: "Search clipboard history"
            onTextChanged: { root.previewData = null; root.confirmClear = false; debounce.restart(); }
            Keys.onUpPressed: event => { root.move(-1); event.accepted = true }
            Keys.onDownPressed: event => { root.move(1); event.accepted = true }
            Keys.onReturnPressed: event => { root.copySelected(); event.accepted = true }
            Keys.onEnterPressed: event => { root.copySelected(); event.accepted = true }
            Keys.onPressed: event => {
                // AuroraTextField's own context-menu keys are re-declared here, because
                // this handler replaces the one it declares.
                if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
                    search.openEditMenu(12, search.height); event.accepted = true;
                } else if (event.key === Qt.Key_P && (event.modifiers & Qt.AltModifier)) {
                    root.togglePinSelected(); event.accepted = true;
                } else if ((event.key === Qt.Key_Backspace && (event.modifiers & Qt.AltModifier))
                        || (event.key === Qt.Key_Delete && (event.modifiers & Qt.ShiftModifier))) {
                    root.deleteSelected(); event.accepted = true;
                } else if (event.key === Qt.Key_PageDown) {
                    root.move(8); event.accepted = true;
                } else if (event.key === Qt.Key_PageUp) {
                    root.move(-8); event.accepted = true;
                } else if (event.key === Qt.Key_Home && (event.modifiers & Qt.ControlModifier)) {
                    root.select(0, true); event.accepted = true;
                } else if (event.key === Qt.Key_End && (event.modifiers & Qt.ControlModifier)) {
                    root.select(clipModel.count - 1, true); event.accepted = true;
                } else if (event.key === Qt.Key_Escape && search.text !== "") {
                    // Esc clears the search first and only closes the panel once it is empty.
                    search.clear(); event.accepted = true;
                }
            }
        }

        Premium.PanelNotice {
            Layout.fillWidth: true
            visible: root.error !== ""
            text: root.error
            error: true
        }

        Rectangle {
            visible: root.confirmClear
            Layout.fillWidth: true
            implicitHeight: confirmBody.implicitHeight + 24
            radius: root.theme.radiusCard
            color: Qt.alpha(root.theme.red, 0.10)
            border.width: 1
            border.color: Qt.alpha(root.theme.red, 0.30)
            ColumnLayout {
                id: confirmBody
                x: 14; y: 12; width: parent.width - 28; spacing: 10
                Text {
                    Layout.fillWidth: true
                    text: "Clear history, pinned items and the current clipboard?"
                    textFormat: Text.PlainText; wrapMode: Text.WordWrap
                    color: root.theme.text
                    font.family: UiPreferences.fontFamily; font.pixelSize: root.theme.typeBody
                    font.letterSpacing: UiPreferences.letterSpacing; font.wordSpacing: UiPreferences.wordSpacing
                    lineHeight: UiPreferences.lineHeight
                }
                RowLayout {
                    spacing: 8
                    Premium.PanelButton {
                        label: "Clear clipboard"; dangerous: true; enabled: !worker.running
                        onClicked: { root.confirmClear = false; root.run("clear"); }
                    }
                    Premium.PanelButton { label: "Cancel"; quiet: true; onClicked: root.confirmClear = false }
                }
            }
        }

        // ---- split: history on the left, the selected item on the right ----
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            Rectangle {
                // Measured off the panel, not the enclosing layout: reading the
                // parent layout's width here feeds its own rearrange back on itself.
                Layout.preferredWidth: Math.round(root.width * 0.42)
                Layout.minimumWidth: 220
                Layout.fillHeight: true
                radius: root.theme.radiusCard
                color: Qt.alpha(root.theme.mantle, 0.55)
                border.width: 1
                border.color: root.theme.cardOutline
                clip: true

                ListView {
                    id: list
                    objectName: "clipboardList"
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    spacing: 2
                    model: clipModel
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: MenuScrollBar {}
                    onContentYChanged: if (contentHeight > height && contentY + height > contentHeight - 400) root.maybeLoadMore()
                    onCountChanged: if (contentHeight <= height) Qt.callLater(() => root.maybeLoadMore())
                    displaced: Transition { NumberAnimation { properties: "y"; duration: UiPreferences.reducedMotion ? 0 : root.theme.motionFast; easing.type: Easing.OutCubic } }
                    remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: UiPreferences.reducedMotion ? 0 : root.theme.motionFast } }

                    delegate: Column {
                        id: clipRow
                        required property var entry
                        required property string group
                        required property bool showHeader
                        required property int index
                        readonly property string kind: root.kindOf(clipRow.entry)
                        readonly property bool selected: root.selectedIndex === clipRow.index
                        width: list.width - 12
                        spacing: 0

                        Item { width: 1; height: clipRow.showHeader && clipRow.index > 0 ? 12 : 0 }
                        Text {
                            visible: clipRow.showHeader
                            height: visible ? implicitHeight + 8 : 0
                            leftPadding: 10
                            text: clipRow.group.toUpperCase()
                            textFormat: Text.PlainText
                            color: root.theme.subtext1
                            font.family: UiPreferences.fontFamily
                            font.pixelSize: Math.max(10, root.theme.typeDetail - 3)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.8
                        }

                        Rectangle {
                            id: rowCard
                            width: parent.width
                            height: Math.max(52, rowBody.implicitHeight + 18)
                            radius: root.theme.radiusControl
                            color: clipRow.selected ? Qt.alpha(root.accentColor, 0.18)
                                 : rowHover.hovered ? Qt.alpha(root.theme.text, 0.06) : "transparent"
                            border.width: clipRow.selected ? 1 : 0
                            border.color: Qt.alpha(root.accentColor, 0.38)
                            Behavior on color { ColorAnimation { duration: UiPreferences.reducedMotion ? 0 : root.theme.motionFast } }

                            // Selection rail, the way a macOS source list marks its row.
                            Rectangle {
                                width: 3; height: parent.height - 16; radius: 1.5
                                x: 0; y: 8
                                color: root.accentColor
                                opacity: clipRow.selected ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: UiPreferences.reducedMotion ? 0 : root.theme.motionFast } }
                            }

                            HoverHandler { id: rowHover }
                            TapHandler {
                                onSingleTapped: { root.select(clipRow.index, false); search.forceActiveFocus(); }
                                onDoubleTapped: { root.select(clipRow.index, false); root.copySelected(); }
                            }

                            RowLayout {
                                id: rowBody
                                x: 12; y: 9; width: parent.width - 24
                                spacing: 10

                                // Images and colours earn a visual; everything else reads better as text.
                                Rectangle {
                                    visible: clipRow.kind === "image" || clipRow.kind === "colour"
                                    Layout.preferredWidth: visible ? 34 : 0
                                    Layout.preferredHeight: 34
                                    Layout.alignment: Qt.AlignVCenter
                                    radius: 8
                                    clip: true
                                    color: clipRow.kind === "colour" ? root.swatchColour(clipRow.entry) : root.theme.crust
                                    border.width: 1
                                    border.color: Qt.alpha(root.theme.text, 0.14)
                                    Image {
                                        anchors.fill: parent
                                        visible: clipRow.kind === "image"
                                        source: clipRow.kind === "image" && clipRow.entry.image ? "file://" + clipRow.entry.image : ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        sourceSize: Qt.size(68, 68)
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        Layout.fillWidth: true
                                        text: root.summaryFor(clipRow.entry)
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                        color: root.theme.text
                                        font.family: root.monospaced(clipRow.kind) ? "JetBrains Mono" : UiPreferences.fontFamily
                                        font.pixelSize: root.theme.typeBody
                                        font.letterSpacing: UiPreferences.letterSpacing
                                        font.wordSpacing: UiPreferences.wordSpacing
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                        color: clipRow.entry.pinned ? root.accentColor : root.theme.subtext1
                                        font.family: UiPreferences.fontFamily
                                        font.pixelSize: root.theme.typeDetail
                                        font.letterSpacing: UiPreferences.letterSpacing
                                        text: {
                                            let parts = [];
                                            if (clipRow.entry.pinned) parts.push("Pinned");
                                            parts.push(root.badgeFor(clipRow.kind).toLowerCase());
                                            let when = root.relativeTime(clipRow.entry.ts);
                                            if (when) parts.push(when);
                                            return parts.join(" · ");
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Premium.MenuEmptyState {
                    anchors.fill: parent
                    visible: clipModel.count === 0
                    iconName: "tools"
                    title: root.error ? "Clipboard unavailable"
                         : worker.running || debounce.running || !root.resultsCurrent ? "Loading clipboard"
                         : root.currentQuery ? "No matching copies" : "Clipboard is empty"
                    detail: root.error ? "Use Refresh to try again."
                          : worker.running || debounce.running || !root.resultsCurrent ? "Your saved copies will appear shortly."
                          : root.currentQuery ? "Try a different word or clear the search."
                          : root.paused ? "Resume history to keep new copies here."
                          : "Copy text or an image to find it here."
                }
            }

            // ---- detail pane ----
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: root.theme.radiusCard
                color: Qt.alpha(root.theme.surface0, 0.55)
                border.width: 1
                border.color: root.theme.cardOutline
                clip: true

                Premium.MenuEmptyState {
                    anchors.fill: parent
                    visible: !root.selectedEntry
                    iconName: "tools"
                    title: "Nothing selected"
                    detail: clipModel.count > 0 ? "Pick a copy to see all of it here." : ""
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10
                    visible: !!root.selectedEntry

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Badge {
                            label: root.badgeFor(root.selectedKind)
                            tone: root.kindColour(root.selectedKind, root.selectedEntry)
                        }
                        Badge {
                            visible: !!root.selectedEntry && root.selectedEntry.pinned
                            label: "PINNED"
                            tone: root.accentColor
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: root.selectedEntry ? root.relativeTime(root.selectedEntry.ts) : ""
                            textFormat: Text.PlainText
                            color: root.theme.subtext1
                            font.family: UiPreferences.fontFamily
                            font.pixelSize: root.theme.typeDetail
                            font.letterSpacing: UiPreferences.letterSpacing
                        }
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.theme.cardOutline }

                    // Image
                    Image {
                        visible: !!root.selectedEntry && root.selectedEntry.type === "image"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        source: visible && root.selectedEntry.image ? "file://" + root.selectedEntry.image : ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                    }

                    // Colour swatch
                    ColumnLayout {
                        visible: root.selectedKind === "colour"
                        Layout.fillWidth: true
                        spacing: 10
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 96
                            radius: root.theme.radiusCard
                            color: root.selectedEntry ? root.swatchColour(root.selectedEntry) : "transparent"
                            border.width: 1
                            border.color: Qt.alpha(root.theme.text, 0.18)
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.detailText
                            textFormat: Text.PlainText
                            horizontalAlignment: Text.AlignHCenter
                            color: root.theme.text
                            font.family: "JetBrains Mono"
                            font.pixelSize: root.theme.typeSection
                        }
                        Item { Layout.fillHeight: true }
                    }

                    // Text / code
                    ScrollView {
                        visible: !!root.selectedEntry && root.selectedEntry.type === "text" && root.selectedKind !== "colour"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: availableWidth
                        clip: true
                        ScrollBar.vertical: MenuScrollBar {}
                        TextEdit {
                            width: parent.width
                            text: root.detailText
                            readOnly: true
                            selectByMouse: true
                            textFormat: TextEdit.PlainText
                            wrapMode: TextEdit.Wrap
                            color: root.theme.text
                            selectionColor: Qt.alpha(root.accentColor, 0.35)
                            selectedTextColor: root.theme.text
                            font.family: root.monospaced(root.selectedKind) ? "JetBrains Mono" : UiPreferences.fontFamily
                            font.pixelSize: root.theme.typeBody
                            font.letterSpacing: UiPreferences.letterSpacing
                            font.wordSpacing: UiPreferences.wordSpacing
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: root.theme.subtext1
                        font.family: UiPreferences.fontFamily
                        font.pixelSize: root.theme.typeDetail
                        font.letterSpacing: UiPreferences.letterSpacing
                        text: {
                            let entry = root.selectedEntry;
                            if (!entry) return "";
                            if (entry.type === "image") return entry.mime;
                            let body = root.detailText;
                            let lines = body === "" ? 0 : body.split("\n").length;
                            return body.length + (body.length === 1 ? " character" : " characters")
                                 + " · " + lines + (lines === 1 ? " line" : " lines");
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Premium.PanelButton {
                            objectName: "clipboardCopy"
                            Layout.fillWidth: true
                            label: "Copy"
                            accented: true
                            accentColor: root.accentColor
                            enabled: !worker.running && root.resultsCurrent && !!root.selectedEntry
                            onClicked: root.copySelected()
                        }
                        Premium.PanelButton {
                            objectName: "clipboardPin"
                            label: root.selectedEntry && root.selectedEntry.pinned ? "Unpin" : "Pin"
                            quiet: true
                            selected: !!root.selectedEntry && root.selectedEntry.pinned
                            enabled: !worker.running && root.resultsCurrent && !!root.selectedEntry
                            onClicked: root.togglePinSelected()
                        }
                        Premium.PanelButton {
                            objectName: "clipboardDelete"
                            label: "Delete"
                            quiet: true
                            dangerous: true
                            enabled: !worker.running && root.resultsCurrent && !!root.selectedEntry
                            onClicked: root.deleteSelected()
                        }
                    }
                }
            }
        }

        // ---- keyboard hints ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Text {
                Layout.fillWidth: true
                text: "↑↓ move   ↵ copy   Alt+P pin   Alt+⌫ delete   Esc close"
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.theme.subtext1
                font.family: UiPreferences.fontFamily
                font.pixelSize: root.theme.typeDetail
                font.letterSpacing: UiPreferences.letterSpacing
            }
            Text {
                text: !root.resultsCurrent ? "Updating…"
                    : root.total ? (root.selectedIndex >= 0 ? (root.selectedIndex + 1) + " of " + root.total
                                                            : clipModel.count + " of " + root.total)
                    : "0 items"
                textFormat: Text.PlainText
                color: root.theme.subtext1
                font.family: UiPreferences.fontFamily
                font.pixelSize: root.theme.typeDetail
                font.letterSpacing: UiPreferences.letterSpacing
            }
        }
    }
}
