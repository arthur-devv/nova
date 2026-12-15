import QtQuick
import QtQuick.Layouts
import "../" as Shell
import "../character" as Character
import "../music" as Music
import "BarLogic.js" as Logic

// The bar's content. Everything it needs from the outside is a property or a
// signal, so it can be instantiated in a plain window with stub objects.
Item {
    id: root
    objectName: "barContent"

    property bool onyx: false
    readonly property var colors: onyx ? graphite : Shell.NovaColors
    // Local to the bar. Alerts and app artwork retain their original colours.
    QtObject {
        id: graphite
        readonly property color surface: "#090909"
        readonly property color surfaceRaised: "#1c1c1c"
        readonly property color border: "#333333"
        readonly property color textPrimary: "#eeeeee"
        readonly property color textMuted: "#ababab"
        readonly property color accent: "#cdcdcd"
        readonly property color focusRing: "#ffffff"
        readonly property color crust: "#101010"
        readonly property color mantle: surface
        readonly property color surface0: "#262626"
        readonly property color surface1: "#414141"
        readonly property color text: textPrimary
        readonly property color subtext0: "#bcbcbc"
        readonly property color subtext1: textMuted
        readonly property color blue: accent
        readonly property int radiusControl: Shell.NovaScale.radius("control")
    }

    // ---- inputs ---------------------------------------------------------
    property var status: Shell.NovaStatus                // network, bluetooth, ...
    property var navigation: Shell.DesktopNavigation     // navigate(), activeWidget
    property var notifModel: null                        // store model (B10)
    property var workspaces: []                          // [{id, name, windows}] on this monitor
    property var activeWorkspaceId: null
    property var trayItems: []                           // Quickshell tray items
    property var hostWindow: null                        // window for tray menus
    property bool hasPlayer: true                        // a media player exists
    property var clockNow: function () { return new Date() }
    property var calendar: Shell.CalendarService         // events, needsSignIn (stub-able)
    property bool trayExpanded: false                    // inline tray icons; not saved
    property bool twelveHour: Logic.is12Hour(Qt.locale().timeFormat(Locale.ShortFormat))

    // ---- outputs --------------------------------------------------------
    readonly property alias previewButton: strip.previewButton
    signal hyprDispatch(string command)

    // ---- derived state --------------------------------------------------
    readonly property string activeWidget: navigation ? navigation.activeWidget : "hidden"
    readonly property var net: Logic.networkInfo(status ? status.network : null)
    readonly property var kb: Logic.keyboardInfo(status ? status.keyboard : null)
    readonly property var audio: status ? status.audio : null
    readonly property bool audioVisible: !!audio && audio.available !== false
    readonly property var battery: Logic.batteryInfo(status ? status.power : null)
    readonly property bool unread: Logic.hasUnread(notifModel)
    readonly property var wsEntries: Logic.buildWorkspaces(workspaces, activeWorkspaceId)
    readonly property int wsActiveIndex: Logic.activeIndex(wsEntries)
    property date now: clockNow()
    readonly property string timeText: Logic.formatClock(now, twelveHour)
    readonly property string dateText: Qt.formatDate(now, "ddd, d MMM")
    readonly property var agendaInfo: Logic.agendaParts(calendar ? calendar.events : [],
        calendar ? !!calendar.needsSignIn : false, now, twelveHour)
    readonly property string agendaText: agendaInfo ? agendaInfo.title + " · " + agendaInfo.when : ""
    // The pill names the current or next event in place of the word "Calendar".
    readonly property string agendaTitle: agendaInfo ? agendaInfo.title : "Calendar"
    readonly property string agendaWhen: agendaInfo ? agendaInfo.when : ""
    readonly property string soundText: Logic.soundText(audio)
    readonly property bool trayWanted: Shell.UiPreferences.showTray && !!trayItems && trayItems.length > 0
    readonly property bool musicWanted: Shell.UiPreferences.showMedia && hasPlayer

    // crowding (L10): widths of every part when all are shown, independent of
    // what is currently hidden, so the plan cannot feed back on itself.
    readonly property real pillGap: Shell.NovaScale.px(8)
    readonly property real lineWidth: Math.min(Shell.NovaScale.px(120), agendaMetrics.width)
    readonly property real wordWidth: Math.min(Shell.NovaScale.px(220), calendarMetrics.width)
    readonly property real lineExtra: Shell.UiPreferences.showCalendar && agendaWhen !== "" ? 2 * pillGap + 1 + lineWidth : 0
    readonly property real wordExtra: Shell.UiPreferences.showCalendar ? 2 * pillGap + 1 + wordWidth : 0
    readonly property real dateExtra: Shell.UiPreferences.showDate
        ? dateLabel.implicitWidth + controlRow.spacing : 0
    readonly property real pillFull: timeMetrics.width + 2 * Shell.NovaScale.px(14) + lineExtra + wordExtra
    readonly property real rightFull: {
        var total = 0, n = 0
        var kids = rightGroup.children
        for (var i = 0; i < kids.length; i++) {
            var k = kids[i], w = 0
            if (k === musicBar) continue // counted separately by crowdingPlan
            if (k === agendaPill) w = pillFull
            else if (k === controlItem) w = Math.max(Shell.NovaScale.px(32), sliders.width + 2 * controlItem.padding + dateExtra)
            else if (k.visible) w = k.width
            if (w > 0) { total += w; n++ }
        }
        return total + Math.max(0, n - 1) * Shell.NovaScale.space("small")
    }
    readonly property var plan: Logic.crowdingPlan(width, {
        left: leftGroup.width, right: rightFull,
        music: musicWanted ? musicWidth : 0,
        agendaLine: lineExtra, calendarWord: wordExtra, date: dateExtra,
        margin: Shell.NovaScale.space("medium"), gap: Shell.NovaScale.space("small") })
    readonly property real musicWidth: 300
    readonly property alias clockTimer: clockTimer

    function navigate(widget, argument) { if (navigation) navigation.navigate("toggle", widget, argument || "") }

    function scrollWorkspaces(direction) {
        var target = Logic.scrollTarget(wsEntries, wsActiveIndex, direction)
        if (target !== null) activateWorkspace(target)
    }
    function activateWorkspace(id) {
        var cmd = Logic.workspaceDispatch(id)
        if (cmd !== "") hyprDispatch(cmd)
    }

    function syncWorkspaces() {
        var entries = wsEntries
        for (var i = 0; i < entries.length; i++) {
            if (i < wsModel.count) wsModel.set(i, entries[i])
            else wsModel.append(entries[i])
        }
        while (wsModel.count > entries.length) wsModel.remove(wsModel.count - 1)
    }
    onWsEntriesChanged: syncWorkspaces()
    Component.onCompleted: { syncWorkspaces(); tickClock() }

    ListModel { id: wsModel }

    // ---- clock ----------------------------------------------------------
    function tickClock() {
        now = clockNow()
        clockTimer.interval = Logic.msToNextMinute(now)
        clockTimer.restart()
    }
    Timer {
        id: clockTimer
        objectName: "clockTimer"
        repeat: false
        running: false
        onTriggered: root.tickClock()
    }
    TextMetrics { id: timeMetrics; text: root.twelveHour ? "12:59 PM" : "00:00"; font: timeText.font }
    TextMetrics { id: calendarMetrics; text: root.agendaTitle; font: calendarWord.font }
    TextMetrics { id: agendaMetrics; text: root.agendaWhen; font: agendaLineText.font }

    // ---- left group -----------------------------------------------------
    Row {
        id: leftGroup
        objectName: "leftGroup"
        x: Shell.NovaScale.space("medium")
        anchors.verticalCenter: parent.verticalCenter
        spacing: Shell.NovaScale.space("small")

        BarItem {
            colors: root.colors
            objectName: "novaButton"
            padding: Shell.NovaScale.px(2)
            name: "Nova Search"
            tooltipText: "Search apps, files and commands"
            selected: root.activeWidget === "applauncher"
            anchors.verticalCenter: parent.verticalCenter
            onClicked: button => root.navigate(button === Qt.LeftButton ? "applauncher" : "controlcenter")
            Image {
                source: Qt.resolvedUrl("../AuroraMarkBar.svg")
                sourceSize: Qt.size(Shell.NovaScale.px(56), Shell.NovaScale.px(56))
                width: Shell.NovaScale.px(28); height: width
                fillMode: Image.PreserveAspectFit
            }
        }
        Shell.WorkspaceStrip {
            id: strip
            activeColor: root.onyx ? "#9db2e0" : tones.blue
            barTheme: root.onyx ? graphite : null
            objectName: "workspaceStrip"
            anchors.verticalCenter: parent.verticalCenter
            workspaceModel: wsModel
            activeIndex: root.wsActiveIndex
            onActivateRequested: id => root.activateWorkspace(id)
            onMenuRequested: id => root.navigate("workspaces")
            WheelHandler {
                id: stripWheel
                property real remainder: 0
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    strip.previewButton = null
                    remainder += event.angleDelta.y
                    var steps = Math.trunc(remainder / 120)
                    remainder -= steps * 120
                    if (steps !== 0) root.scrollWorkspaces(steps < 0 ? 1 : -1)
                }
            }
        }
        Character.CharacterBar {
            id: characterBar
            barTheme: root.onyx ? graphite : null
            objectName: "characterBar"
            anchors.verticalCenter: parent.verticalCenter
            onOpenRequested: root.navigate("character")
        }
    }

    // ---- right group ----------------------------------------------------
    Row {
        id: rightGroup
        objectName: "rightGroup"
        anchors.right: parent.right
        anchors.rightMargin: Shell.NovaScale.space("medium")
        anchors.verticalCenter: parent.verticalCenter
        spacing: Shell.NovaScale.space("small")

        Music.MusicBar {
            id: musicBar
            barTheme: root.onyx ? graphite : null
            objectName: "musicBar"
            anchors.verticalCenter: parent.verticalCenter
            visible: root.musicWanted && !root.plan.music
            availableWidth: root.musicWidth
            selected: root.activeWidget === "music"
            onOpenRequested: root.navigate("music")
        }

        // L3 agenda pill
        BarItem {
            colors: root.colors
            id: agendaPill
            objectName: "agendaPill"
            name: "Agenda, " + root.timeText + (Shell.UiPreferences.showCalendar ? ", " + root.agendaText : "")
            tooltipText: root.agendaText
            selected: Logic.isActive(root.activeWidget, ["agenda", "calendar", "monthcalendar", "clock"])
            anchors.verticalCenter: parent.verticalCenter
            padding: Shell.NovaScale.px(14)
            itemHeight: Shell.NovaScale.px(32)
            cornerRadius: height / 2
            baseColor: root.colors.surfaceRaised
            outlineColor: root.colors.border
            onClicked: button => {
                if (button === Qt.MiddleButton) root.navigate("clock")
                else if (button === Qt.LeftButton) root.navigate("calendar")
            }
            Row {
                spacing: root.pillGap
                Text {
                    id: timeText
                    objectName: "agendaTime"
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.timeText
                    color: root.colors.textPrimary
                    font.pixelSize: Shell.NovaScale.font(15)
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    objectName: "agendaDivider1"
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: Shell.NovaScale.px(16)
                    color: root.colors.border
                    visible: Shell.UiPreferences.showCalendar && (calendarWord.visible || agendaLineText.visible)
                }
                Text {
                    id: calendarWord
                    objectName: "agendaLabel"
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Shell.UiPreferences.showCalendar && !root.plan.calendarWord
                    width: Math.min(Shell.NovaScale.px(220), implicitWidth)
                    text: root.agendaTitle
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.colors.textPrimary
                    font.pixelSize: Shell.NovaScale.font(15)
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    objectName: "agendaDivider2"
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: Shell.NovaScale.px(16)
                    color: root.colors.border
                    visible: calendarWord.visible && agendaLineText.visible
                }
                Text {
                    id: agendaLineText
                    objectName: "agendaLine"
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Shell.UiPreferences.showCalendar && root.agendaWhen !== "" && !root.plan.agendaLine
                    width: Math.min(Shell.NovaScale.px(120), implicitWidth)
                    text: root.agendaWhen
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.colors.textMuted
                    font.pixelSize: Shell.NovaScale.font(14)
                }
            }
        }

        // L4 tray: chevron, then the icons inline when expanded
        Row {
            id: trayGroup
            objectName: "trayGroup"
            visible: root.trayWanted
            spacing: Shell.NovaScale.px(2)
            anchors.verticalCenter: parent.verticalCenter
            BarItem {
                colors: root.colors
                id: trayChevron
                objectName: "trayChevron"
                name: root.trayExpanded ? "Hide tray icons" : "Show tray icons"
                tooltipText: name
                anchors.verticalCenter: parent.verticalCenter
                onClicked: button => { if (button === Qt.LeftButton) root.trayExpanded = !root.trayExpanded }
                SvgIcon {
                    objectName: "trayChevronIcon"
                    size: Shell.NovaScale.px(18)
                    color: root.colors.textPrimary
                    body: root.trayExpanded
                        ? '<path d="M6 15l6-6 6 6" fill="none" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'
                        : '<path d="M6 9l6 6 6-6" fill="none" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'
                }
            }
            Row {
                id: tray
                objectName: "tray"
                visible: root.trayExpanded
                spacing: Shell.NovaScale.px(2)
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    id: trayRepeater
                    model: root.trayItems
                    BarItem {
                        colors: root.colors
                        id: trayEntry
                        required property var modelData
                        required property int index
                        objectName: "trayItem-" + index
                        name: modelData.title || modelData.id || "Tray item"
                        tooltipText: modelData.tooltipTitle || modelData.title || ""
                        onClicked: button => {
                            if (button === Qt.LeftButton) modelData.activate()
                            else if (button === Qt.MiddleButton) modelData.secondaryActivate()
                            else if (button === Qt.RightButton && modelData.hasMenu) {
                                var p = trayEntry.mapToItem(null, 0, 0)   // the menu opens at the item's top edge
                                modelData.display(root.hostWindow, p.x, p.y)
                            }
                        }
                        Image {
                            source: trayEntry.modelData.icon
                            width: Shell.NovaScale.px(18); height: width
                            sourceSize: Qt.size(width * 2, height * 2)
                            fillMode: Image.PreserveAspectFit
                        }
                    }
                }
            }
        }

        BarItem {
            colors: root.colors
            objectName: "keyboardItem"
            visible: root.kb.visible
            name: "Keyboard layout " + root.kb.tooltip
            tooltipText: root.kb.tooltip
            anchors.verticalCenter: parent.verticalCenter
            onClicked: button => { if (button === Qt.LeftButton) root.hyprDispatch("switchxkblayout current next") }
            Text {
                text: root.kb.text
                color: root.colors.textPrimary
                font.pixelSize: Shell.NovaScale.font(14)
                font.weight: Font.DemiBold
            }
        }
        // Health (CR-110): only when something needs attention
        BarItem {
            colors: root.colors
            id: healthItem
            objectName: "healthItem"
            readonly property var health: root.status ? root.status.health : null
            readonly property bool critical: !!health && health.overall === "critical"
            visible: !Shell.AuroraControl.preferences.hideHealthFromBar
                     && !!health && !!health.available && (health.overall === "warn" || critical)
            name: "System health, " + (health && health.headline ? health.headline : "needs attention")
            tooltipText: health && health.headline ? health.headline : ""
            anchors.verticalCenter: parent.verticalCenter
            onClicked: button => { if (button === Qt.LeftButton) root.navigate("settings", "health") }
            Image {
                readonly property string tone: healthItem.critical ? Shell.NovaColors.danger : Shell.NovaColors.warning
                width: Shell.NovaScale.px(20); height: width
                sourceSize: Qt.size(width * 2, height * 2)
                source: "data:image/svg+xml;utf8," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M12 20s-7.5-4.6-7.5-10.2A4.3 4.3 0 0 1 12 7.3a4.3 4.3 0 0 1 7.5 2.5C19.5 15.4 12 20 12 20Z" fill="' + tone + '"/><path d="M5.5 12.5h3l1.5-2.5 2.5 4.5 1.5-2h4.5" fill="none" stroke="' + Shell.NovaColors.background + '" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>')
            }
        }
        // L6: only when there is no connection
        BarItem {
            colors: root.colors
            objectName: "networkItem"
            visible: Logic.networkOffline(root.net)
            name: "Network, " + root.net.tooltip
            tooltipText: root.net.tooltip
            selected: root.activeWidget === "network"
            anchors.verticalCenter: parent.verticalCenter
            onClicked: button => { if (button === Qt.LeftButton) root.navigate("network") }
            NetworkIcon {
                icon: root.net.icon; bars: root.net.bars; badge: root.net.badge
                size: Shell.NovaScale.px(20)
                color: root.colors.textPrimary
            }
        }
        // L7: icon and volume text
        BarItem {
            colors: root.colors
            id: soundItem
            objectName: "soundItem"
            visible: root.audioVisible
            name: "Sound " + root.soundText
            tooltipText: Logic.soundTooltip(root.audio)
            selected: root.activeWidget === "volume"
            anchors.verticalCenter: parent.verticalCenter
            onClicked: button => {
                if (button === Qt.MiddleButton) root.status.setMute("sink", "toggle")
                else if (button === Qt.LeftButton) root.navigate("volume")
            }
            Row {
                spacing: Shell.NovaScale.px(4)
                Shell.BarStatusIcon {
                    kind: "sound"
                    anchors.verticalCenter: parent.verticalCenter
                    volume: root.audio ? Logic.volumePercent(root.audio.volume) : 0
                    muted: root.audio ? !!root.audio.muted : false
                    foreground: root.colors.textPrimary
                    accent: root.colors.accent
                    width: Shell.NovaScale.px(20); height: width
                }
                Text {
                    objectName: "soundText"
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.soundText
                    color: root.colors.textPrimary
                    font.pixelSize: Shell.NovaScale.font(14)
                }
            }
            Shell.VolumeWheel {}
        }
        BarItem {
            colors: root.colors
            objectName: "batteryItem"
            visible: root.battery.visible
            name: "Battery " + root.battery.text
            tooltipText: root.battery.tooltip
            selected: root.activeWidget === "battery"
            anchors.verticalCenter: parent.verticalCenter
            onClicked: button => { if (button === Qt.LeftButton) root.navigate("battery") }
            Row {
                spacing: Shell.NovaScale.px(4)
                BatteryIcon {
                    objectName: "batteryIcon"
                    anchors.verticalCenter: parent.verticalCenter
                    percent: root.battery.percent
                    charging: root.battery.charging
                    size: Shell.NovaScale.px(20)
                    color: root.colors.textPrimary
                    fillColor: batteryText.color
                }
                Text {
                    id: batteryText
                    objectName: "batteryText"
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.battery.text
                    color: root.battery.band === "error" ? Shell.NovaColors.danger
                         : root.battery.band === "warning" ? Shell.NovaColors.warning
                         : root.colors.textPrimary
                    font.pixelSize: Shell.NovaScale.font(14)
                }
            }
        }
        BarItem {
            colors: root.colors
            objectName: "notificationsItem"
            name: root.unread ? "Notifications, unread" : "Notifications"
            tooltipText: root.unread ? "Unread notifications" : "Notifications"
            selected: root.activeWidget === "notifications"
            anchors.verticalCenter: parent.verticalCenter
            onClicked: button => { if (button === Qt.LeftButton) root.navigate("notifications") }
            Shell.BarStatusIcon {
                objectName: "notificationsIcon"
                kind: "notifications"
                unread: root.unread
                foreground: root.colors.textPrimary
                accent: root.colors.accent
                surface: root.colors.surface
                width: Shell.NovaScale.px(20); height: width
            }
        }

        // L9: divider, date, control centre
        Rectangle {
            objectName: "dateDivider"
            anchors.verticalCenter: parent.verticalCenter
            width: 1; height: Shell.NovaScale.px(20)
            color: root.colors.border
        }
        BarItem {
            colors: root.colors
            id: controlItem
            objectName: "controlCenterItem"
            name: "Control Centre" + (dateLabel.visible ? ", " + root.dateText : "")
            tooltipText: "Control Centre"
            selected: root.activeWidget === "controlcenter"
            anchors.verticalCenter: parent.verticalCenter
            onClicked: button => { if (button === Qt.LeftButton) root.navigate("controlcenter") }
            Row {
                id: controlRow
                spacing: Shell.NovaScale.space("small")
                Text {
                    id: dateLabel
                    objectName: "dateText"
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Shell.UiPreferences.showDate && !root.plan.date
                    text: root.dateText
                    color: root.colors.textPrimary
                    font.pixelSize: Shell.NovaScale.font(14)
                }
                SvgIcon {
                    id: sliders
                    objectName: "slidersIcon"
                    anchors.verticalCenter: parent.verticalCenter
                    size: Shell.NovaScale.px(20)
                    color: root.colors.textPrimary
                    // three lines, each with a round knob at a different position
                    body: '<path d="M4 6h16M4 12h16M4 18h16" fill="none" stroke-width="1.8" stroke-linecap="round"/>'
                        + '<circle cx="8" cy="6" r="2.6"/><circle cx="16" cy="12" r="2.6"/><circle cx="10" cy="18" r="2.6"/>'
                }
            }
        }
    }
}
