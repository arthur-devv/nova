import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
// System health and Software updates (CR-110). Both pages read the same
// report from nova-health; fixes and updates run through it too.
Panel {
    activityPending: root.busy && !root.updating
    id: root
    property string activeMode: "health"
    readonly property bool updatesMode: activeMode === "updates"
    headerIcon: updatesMode ? "updates" : "health"
    title: updatesMode ? "Software updates" : "System health"
    accentColor: theme.blue

    property var report: null
    property bool checking: false
    property bool refreshing: false
    property string pendingConfirm: ""
    property string message: ""
    property bool failed: false
    property string actionOutput: ""
    property bool updating: false
    property var progress: ({})
    property bool showLog: false
    property var updateLog: []
    property string updateResult: ""     // "", "done", "cancelled" or "failed"
    property double updateStarted: 0
    property bool updateSeen: false      // show progress: started here, or found running
    property bool showAllUpdates: false
    property double now: Date.now()
    readonly property string tool: Quickshell.env("HOME") + "/.local/bin/nova-health"
    readonly property var updates: report && report.updates ? report.updates : ({pacman:[],aur:[],flatpak:[],errors:[]})
    readonly property int updateCount: (updates.pacman||[]).length + (updates.aur||[]).length + (updates.flatpak||[]).length
    readonly property var issues: report ? (report.issues||[]).filter(i => !updatesMode || i.area === "updates") : []
    readonly property var attention: issues.filter(i => i.level === "warn" || i.level === "critical")
    readonly property bool restartNeeded: !!(report && report.restart && report.restart.needed)
    readonly property bool busy: checking || worker.running || updating

    function levelColor(level) { return level === "critical" ? theme.red : level === "warn" ? theme.yellow : level === "info" ? theme.blue : theme.green }
    function human(n) {
        if (n === undefined || n === null) return "";
        const units = ["B","KB","MB","GB","TB"]; let i = 0, v = n;
        while (v >= 1000 && i < units.length - 1) { v /= 1000; i++; }
        return (v >= 100 || i === 0 ? Math.round(v) : v.toFixed(1)) + " " + units[i];
    }
    function ago(seconds) {
        if (!seconds) return "not yet";
        const d = Math.max(0, Math.round(now / 1000 - seconds));
        if (d < 60) return "just now";
        if (d < 3600) return Math.round(d / 60) + " min ago";
        if (d < 86400) return Math.round(d / 3600) + " h ago";
        return Math.round(d / 86400) + " days ago";
    }

    function check(refresh) {
        if (checker.running) return;
        checking = true; refreshing = !!refresh;
        checker.command = [tool, updatesMode ? "quick" : "check"].concat(refresh ? ["--refresh"] : []);
        checker.running = true;
    }
    function act(a) {
        if (busy) return;
        if (a.id === "open-updates") { DesktopNavigation.navigate("navigate", "settings", "updates"); return; }
        if (a.id === "open-space") { scroll.ScrollBar.vertical.position = Math.max(0, storageHeader.y / Math.max(1, column.height)); return; }
        const key = a.id + ":" + (a.args || []).join(",");
        if (a.confirm && pendingConfirm !== key) { pendingConfirm = key; failed = false; message = a.confirm + " Press " + a.label + " again to go ahead."; return; }
        pendingConfirm = ""; failed = false; actionOutput = "";
        message = a.root ? "Waiting for your password…" : "Working…";
        worker.command = [tool, "act", a.id].concat(a.args || []);
        worker.running = true;
    }
    // The update runs detached (nova-health update --log), so closing Settings
    // cannot stop pacman halfway; this page only follows its log.
    function startUpdate() {
        if (busy) return;
        progress = {}; showLog = false; updateLog = []; updateResult = ""; pendingConfirm = ""; message = ""; failed = false;
        updating = true; updateSeen = true; updateStarted = Date.now() / 1000;
        Quickshell.execDetached([tool, "update", "--log"]);
        poll.restart();
    }
    function pollUpdate() { if (!updateState.running) updateState.running = true; }
    function terminal(cmd) { Quickshell.execDetached(["kitty", "--hold", "-e"].concat(cmd)); }

    onActiveModeChanged: { pendingConfirm = ""; message = ""; showAllUpdates = false; if (visible) { check(false); pollUpdate() } }
    onVisibleChanged: if (visible) { check(false); pollUpdate() }
    Component.onCompleted: { check(false); pollUpdate() }
    Timer { id: poll; interval: 1000; repeat: true; running: root.updating && root.visible; onTriggered: root.pollUpdate() }
    Timer { interval: 30000; running: root.visible; repeat: true; onTriggered: root.now = Date.now() }

    Process {
        id: checker
        stdout: StdioCollector { onStreamFinished: {
            try { root.report = JSON.parse(text); }
            catch (_) { root.failed = true; root.message = "Could not read the health report. Try again."; }
        } }
        onExited: { root.checking = false; root.refreshing = false; root.now = Date.now(); }
    }
    Process {
        id: worker
        stdout: StdioCollector { onStreamFinished: {
            try { const r = JSON.parse(text); root.failed = !r.ok; root.message = r.message; root.actionOutput = r.output || ""; }
            catch (_) { root.failed = true; root.message = "The action failed. Try again."; }
        } }
        onExited: root.check(false)
    }
    Process {
        id: updateState
        command: [root.tool, "update-state"]
        stdout: StdioCollector { onStreamFinished: {
            let st; try { st = JSON.parse(text); } catch (_) { return; }
            if (st.running) { root.progress = st.progress || {}; root.updateResult = ""; root.updating = true; root.updateSeen = true; root.updateLog = st.lines; return; }
            if (!root.updating) return;   // nothing started from here: leave old logs alone
            // Just started: the old log is still there until the update takes its lock.
            if ((st.changed || 0) < root.updateStarted - 2 && Date.now() / 1000 - root.updateStarted < 20) return;
            root.updateLog = st.lines; root.updateResult = st.result || "failed"; root.updating = false; root.showLog = root.updateResult === "failed";
            root.check(false);
        } }
    }

    component Body: Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; textFormat: Text.PlainText; color: root.theme.subtext0; lineHeight: UiPreferences.lineHeight; font.family: UiPreferences.fontFamily; font.letterSpacing: UiPreferences.letterSpacing; font.wordSpacing: UiPreferences.wordSpacing; font.pixelSize: root.theme.typeBody }
    component Heading: Text { textFormat: Text.PlainText; color: root.theme.text; font.family: UiPreferences.fontFamily; font.letterSpacing: UiPreferences.letterSpacing; font.pixelSize: UiPreferences.fontSize(16); font.weight: Font.DemiBold; Layout.topMargin: 10 }

    ScrollView {
        id: scroll
        anchors.fill: parent
        contentWidth: Math.max(0, availableWidth - 12)
        clip: true
        ScrollBar.vertical: MenuScrollBar { parent: scroll; anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right }
        ColumnLayout {
            id: column
            width: scroll.contentWidth; spacing: 12

            // ------------------------------------------------ summary
            MenuCard {
                objectName: "healthSummary"
                visible: !root.updatesMode || !root.updating
                Layout.fillWidth: true; padding: 20
                accent: root.updatesMode ? root.theme.blue : root.levelColor(root.report ? root.report.overall : "ok"); tinted: true
                RowLayout {
                    width: parent.width; spacing: 16
                    Rectangle {
                        Layout.preferredWidth: 52; Layout.preferredHeight: 52; radius: 26
                        color: Qt.alpha(summaryColor, 0.16)
                        readonly property color summaryColor: !root.report ? root.theme.overlay1 : root.updatesMode ? (root.updateCount ? root.theme.blue : root.theme.green) : root.levelColor(root.report.overall)
                        AuroraIcon { anchors.centerIn: parent; width: 26; height: 26; iconName: root.updatesMode ? "updates" : "health"; colored: true }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 3
                        Text {
                            objectName: "summaryTitle"
                            Layout.fillWidth: true; elide: Text.ElideRight; color: root.theme.text
                            font.family: UiPreferences.fontFamily; font.pixelSize: UiPreferences.fontSize(20); font.weight: Font.DemiBold
                            text: !root.report ? "Checking your system…"
                                : root.updatesMode ? (root.updateCount ? root.updateCount + (root.updateCount === 1 ? " update is" : " updates are") + " ready" : (root.updates.errors || []).length ? "Update check incomplete" : "Your software is up to date")
                                : root.attention.length === 0 ? "Everything looks good"
                                : root.attention.length === 1 ? "1 thing needs your attention" : root.attention.length + " things need your attention"
                        }
                        Body {
                            text: root.checking ? (root.refreshing ? "Asking the servers for updates…" : "Checking…")
                                : root.updatesMode ? "Last checked " + root.ago(root.updates.checked) + (root.updateCount ? " · " + [(root.updates.pacman||[]).length ? (root.updates.pacman.length + " system") : "", (root.updates.aur||[]).length ? (root.updates.aur.length + " AUR") : "", (root.updates.flatpak||[]).length ? (root.updates.flatpak.length + " Flatpak") : ""].filter(s => s).join(", ") : "")
                                : "Disks, drives, background services and updates · checked " + root.ago(root.report ? root.report.generated : 0)
                        }
                    }
                    PanelButton { objectName: "checkAgain"; label: root.updatesMode ? "Check now" : "Check again"; enabled: !root.busy; onClicked: root.check(root.updatesMode) }
                    PanelButton {
                        objectName: "updateNow"; visible: root.updatesMode && (root.updates.pacman||[]).length + (root.updates.flatpak||[]).length > 0
                        label: "Update now"; accented: true; enabled: !root.busy; onClicked: root.startUpdate()
                    }
                }
            }

            PanelNotice { Layout.fillWidth: true; text: root.message; error: root.failed }

            PreferenceToggle {
                objectName: "hideHealthFromBar"
                Layout.fillWidth: true
                visible: !root.updatesMode
                title: "Hide from bottom bar"
                description: "Hides the icon even for critical alerts. Checks and notifications are unchanged."
                iconName: "health"
                checked: !!AuroraControl.preferences.hideHealthFromBar
                onToggled: value => AuroraControl.run("health-bar", [value ? "hide" : "show"])
            }

            // ------------------------------------------------ restart banner
            PanelNotice {
                objectName: "restartBanner"
                Layout.fillWidth: true; visible: root.updatesMode && !root.updating && root.restartNeeded
                text: "Restart to finish updating. A new kernel is installed; until you restart, some devices may not work."
                tint: root.theme.yellow
            }

            // ------------------------------------------------ update progress
            MenuCard {
                objectName: "updateProgress"
                Layout.fillWidth: true; visible: root.updatesMode && root.updateSeen
                padding: 20; tinted: true; accent: progressBody.tone
                ColumnLayout {
                    id: progressBody
                    width: parent.width; spacing: 13
                    readonly property int percent: root.updating ? Math.min(100, root.progress.percent ?? -1) : root.updateResult === "done" ? 100 : -1
                    readonly property color tone: root.updating ? root.theme.blue : root.updateResult === "done" ? root.theme.green : root.updateResult === "failed" ? root.theme.red : root.theme.overlay1
                    RowLayout {
                        Layout.fillWidth: true; spacing: 12
                        Rectangle {
                            Layout.preferredWidth: 40; Layout.preferredHeight: 40; radius: 20
                            color: Qt.alpha(progressBody.tone, .14)
                            AuroraIcon { anchors.centerIn: parent; width: 22; height: 22; iconName: "updates"; colored: true }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 3
                            Text {
                                Layout.fillWidth: true; elide: Text.ElideRight; textFormat: Text.PlainText
                                color: root.theme.text; font.family: UiPreferences.fontFamily
                                font.pixelSize: UiPreferences.fontSize(19); font.weight: Font.DemiBold
                                text: root.updating ? root.progress.stage || "Preparing update…" : root.updateResult === "done" ? "Update finished" : root.updateResult === "cancelled" ? "Update cancelled" : "Update stopped"
                            }
                            Body {
                                text: root.updating ? root.progress.detail || (root.progress.total && progressBody.percent < 0 ? "Waiting for download measurements…" : "Keep your computer on")
                                    : root.updateResult === "done" ? "System update complete. AUR packages update separately."
                                    : root.updateResult === "cancelled" ? "You can try again when ready." : "Check the log below for details."
                            }
                        }
                        Text {
                            objectName: "measuredPercent"
                            visible: progressBody.percent >= 0
                            text: progressBody.percent + "%"; color: progressBody.tone
                            font.family: UiPreferences.fontFamily; font.weight: Font.DemiBold
                            font.pixelSize: UiPreferences.fontSize(24); font.features: {"tnum": 1}
                        }
                    }
                    Rectangle {
                        id: track
                        Layout.fillWidth: true; implicitHeight: 12; radius: 6
                        visible: progressBody.percent >= 0
                        color: Qt.alpha(progressBody.tone, .16)
                        Accessible.role: Accessible.ProgressBar
                        Accessible.name: (root.progress.stage || "Update") + " " + progressBody.percent + "%"
                        Rectangle {
                            objectName: "measuredFill"
                            height: parent.height; radius: 6; color: progressBody.tone
                            width: track.width * Math.max(0, progressBody.percent) / 100
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 10
                        visible: root.updating && !!(root.progress.total || root.progress.amount)
                        Body {
                            text: root.progress.amount ? root.progress.amount + (root.progress.total ? " of " + root.progress.total : "") : (root.progress.total || "") + " total"
                            color: root.theme.text
                        }
                        Body { Layout.fillWidth: false; text: root.progress.rate || "" }
                        Body { Layout.fillWidth: false; visible: !!root.progress.eta; text: (root.progress.eta || "") + " left" }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        PanelButton { quiet: true; label: root.showLog ? "Hide details" : "Show details"; onClicked: root.showLog = !root.showLog }
                        Item { Layout.fillWidth: true }
                        PanelButton { visible: root.updateResult === "failed"; label: "Try again"; enabled: !root.busy; onClicked: root.startUpdate() }
                        PanelButton { visible: root.updateResult === "done" && root.restartNeeded; label: "Restart now"; accented: true; onClicked: root.act({id:"restart-now",label:"Restart now",args:[],confirm:"Restart the computer now? Save your work first.",root:false}) }
                    }
                    Rectangle {
                        visible: root.showLog
                        Layout.fillWidth: true; Layout.preferredHeight: 150; radius: 10; color: root.theme.crust; clip: true
                        ListView {
                            id: logView
                            anchors.fill: parent; anchors.margins: 10
                            model: root.updateLog; spacing: 1
                            onModelChanged: if (root.showLog) Qt.callLater(positionViewAtEnd)
                            onVisibleChanged: if (visible) Qt.callLater(positionViewAtEnd)
                            delegate: Text { width: logView.width; text: modelData; textFormat: Text.PlainText; wrapMode: Text.WrapAnywhere; color: root.theme.subtext0; font.family: "JetBrains Mono"; font.pixelSize: 12 }
                        }
                    }
                }
            }

            // ------------------------------------------------ issues
            Heading { visible: !root.updatesMode && root.issues.length > 0; text: "Needs attention" }
            Repeater {
                model: root.updatesMode ? [] : root.issues
                MenuCard {
                    required property var modelData
                    Layout.fillWidth: true; accent: root.levelColor(modelData.level); tinted: true
                    RowLayout {
                        width: parent.width; spacing: 14
                        Rectangle { Layout.alignment: Qt.AlignTop; Layout.topMargin: 6; Layout.preferredWidth: 10; Layout.preferredHeight: 10; radius: 5; color: root.levelColor(modelData.level) }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Text { Layout.fillWidth: true; text: modelData.title; wrapMode: Text.WordWrap; color: root.theme.text; font.family: UiPreferences.fontFamily; font.pixelSize: root.theme.typeBody; font.weight: Font.DemiBold }
                            Body { text: modelData.detail }
                        }
                        Repeater {
                            model: modelData.actions
                            PanelButton {
                                required property var modelData
                                Layout.alignment: Qt.AlignVCenter
                                label: modelData.label; enabled: !root.busy
                                accented: root.pendingConfirm === modelData.id + ":" + (modelData.args || []).join(",")
                                onClicked: root.act(modelData)
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------ storage
            Heading { id: storageHeader; visible: !root.updatesMode; text: "Storage" }
            Repeater {
                model: root.updatesMode || !root.report ? [] : root.report.disks
                MenuCard {
                    required property var modelData
                    Layout.fillWidth: true
                    ColumnLayout {
                        width: parent.width; spacing: 8
                        RowLayout {
                            Layout.fillWidth: true
                            Text { Layout.fillWidth: true; text: modelData.mount === "/" ? "System disk" : modelData.mount; elide: Text.ElideRight; color: root.theme.text; font.family: UiPreferences.fontFamily; font.pixelSize: root.theme.typeBody; font.weight: Font.DemiBold }
                            Text { text: root.human(modelData.free) + " free of " + root.human(modelData.total); color: root.theme.subtext0; font.family: UiPreferences.fontFamily; font.pixelSize: root.theme.typeBody; font.features: {"tnum": 1} }
                        }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 8; radius: 4; color: root.theme.surface1
                            Rectangle { width: parent.width * Math.min(1, modelData.percent / 100); height: parent.height; radius: 4; color: modelData.percent >= 95 ? root.theme.red : modelData.percent >= 85 ? root.theme.yellow : root.theme.blue }
                        }
                    }
                }
            }
            SectionLabel { visible: !root.updatesMode && !!root.report && (root.report.space || []).length > 0; text: "SPACE YOU CAN FREE UP"; Layout.topMargin: 4 }
            Body { visible: !root.updatesMode && !!root.report && root.report.space === undefined; text: "Working out how much space can be freed…" }
            Repeater {
                model: root.updatesMode || !root.report ? [] : (root.report.space || [])
                MenuCard {
                    required property var modelData
                    Layout.fillWidth: true
                    RowLayout {
                        width: parent.width; spacing: 14
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 3
                            Text { Layout.fillWidth: true; text: modelData.name; elide: Text.ElideRight; color: root.theme.text; font.family: UiPreferences.fontFamily; font.pixelSize: root.theme.typeBody; font.weight: Font.DemiBold }
                            Body { text: modelData.detail; maximumLineCount: 2; elide: Text.ElideRight }
                        }
                        Text { text: root.human(modelData.bytes); color: root.theme.text; font.family: UiPreferences.fontFamily; font.pixelSize: root.theme.typeBody; font.features: {"tnum": 1} }
                        PanelButton {
                            label: modelData.action.label; enabled: !root.busy
                            accented: root.pendingConfirm === modelData.action.id + ":" + (modelData.action.args || []).join(",")
                            onClicked: root.act(modelData.action)
                        }
                    }
                }
            }

            // ------------------------------------------------ drives
            Heading { visible: !root.updatesMode && !!root.report && (root.report.drives || []).length > 0; text: "Drives" }
            Repeater {
                model: root.updatesMode || !root.report ? [] : (root.report.drives || [])
                MenuCard {
                    required property var modelData
                    Layout.fillWidth: true
                    RowLayout {
                        width: parent.width; spacing: 12
                        Rectangle { Layout.preferredWidth: 10; Layout.preferredHeight: 10; radius: 5; color: modelData.problems.length ? root.theme.red : root.theme.green }
                        Text { Layout.fillWidth: true; text: modelData.model; elide: Text.ElideRight; color: root.theme.text; font.family: UiPreferences.fontFamily; font.pixelSize: root.theme.typeBody; font.weight: Font.DemiBold }
                        Text {
                            color: root.theme.subtext0; font.family: UiPreferences.fontFamily; font.pixelSize: root.theme.typeBody
                            text: [modelData.problems.length ? "Needs attention" : "Healthy", modelData.temperatureC !== null ? modelData.temperatureC + " °C" : "", modelData.powerOnHours ? Math.round(modelData.powerOnHours).toLocaleString(Qt.locale(), "f", 0) + " hours used" : ""].filter(s => s).join(" · ")
                        }
                    }
                }
            }

            // ------------------------------------------------ updates lists
            Repeater {
                model: !root.updatesMode ? [] : [
                    {key: "pacman", title: "System packages", note: ""},
                    {key: "aur", title: "AUR packages", note: "Built from source, so they update in a terminal where you can follow along."},
                    {key: "flatpak", title: "Flatpak apps", note: ""}]
                ColumnLayout {
                    required property var modelData
                    readonly property var list: root.updates[modelData.key] || []
                    visible: list.length > 0
                    Layout.fillWidth: true; spacing: 8
                    RowLayout {
                        Layout.fillWidth: true; Layout.topMargin: 8
                        Heading { Layout.topMargin: 0; Layout.fillWidth: true; text: modelData.title + " · " + list.length }
                        PanelButton { visible: modelData.key === "aur"; label: "Update in terminal"; enabled: !root.busy; onClicked: root.terminal(["yay", "-Sua"]) }
                    }
                    Body { visible: modelData.note !== ""; text: modelData.note }
                    MenuCard {
                        Layout.fillWidth: true; padding: 6
                        Column {
                            width: parent.width
                            Repeater {
                                model: root.showAllUpdates ? list : list.slice(0, 8)
                                RowLayout {
                                    required property var modelData
                                    width: parent.width; height: 34; spacing: 12
                                    Text { Layout.leftMargin: 10; Layout.fillWidth: true; text: modelData.name; elide: Text.ElideRight; color: root.theme.text; font.family: UiPreferences.fontFamily; font.pixelSize: root.theme.typeBody }
                                    Text { Layout.rightMargin: 10; text: modelData.old ? modelData.old + "  →  " + modelData.new : modelData.new; elide: Text.ElideMiddle; Layout.maximumWidth: 320; color: root.theme.subtext0; font.family: UiPreferences.fontFamily; font.pixelSize: root.theme.typeDetail; font.features: {"tnum": 1} }
                                }
                            }
                        }
                    }
                    PanelButton { visible: !root.showAllUpdates && list.length > 8; quiet: true; label: "Show all " + list.length; onClicked: root.showAllUpdates = true }
                }
            }
            Repeater {
                model: root.updatesMode && !root.updating ? (root.updates.errors || []) : []
                PanelNotice { required property var modelData; Layout.fillWidth: true; error: true; text: "Could not check: " + modelData }
            }

            // ------------------------------------------------ output of the last fix
            Rectangle {
                visible: !root.updatesMode && root.actionOutput !== ""
                Layout.fillWidth: true; Layout.preferredHeight: Math.min(220, out.implicitHeight + 20); radius: 10; color: root.theme.crust; clip: true
                Text { id: out; x: 10; y: 10; width: parent.width - 20; text: root.actionOutput; wrapMode: Text.WrapAnywhere; color: root.theme.subtext0; font.family: "JetBrains Mono"; font.pixelSize: 12 }
            }
            Item { Layout.preferredHeight: 8 }
        }
    }
}
