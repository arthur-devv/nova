import QtQuick
import "../character" as Character
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "." as Editors
import "../" as Shell
import "../AuroraCatalog.js" as Catalog
import "SettingsSearch.js" as SettingsSearch
import "../premium" as Premium
import "../volume" as Audio
import "../controlcenter" as Controls

Premium.Panel {
    id: root
    headerIcon:"settings"
    title: "Settings"
    subtitle: ""
    accentColor:theme.blue
    sidebarLayout: true
    showBack: false
    function categoryIcon(key) {
        return ({layouts: "workflow", workflow: "launcher", monitors: "displays"})[key] || key
    }
    function sidebarName(category) {return ({reading:"Reading",keyboard:"Keyboard",layouts:"Workspaces",recovery:"Recovery",versions:"Versions"})[category.key] || category.name;}
    property alias searchShortcut: settingsSearchShortcut
    property string activeMode: "overview"
    property string networkMode: "eth"
    property var about: ({version: "Loading…", system: "", hyprland: "", path: "", notes: ""})
    readonly property var categories: Catalog.settings.map(c=>Object.assign({},c,{group:c.group==="Nova"?"System":c.group})).sort((a,b)=>{
        const groups=["Desktop","Connections","Everyday","System"];
        const groupOrder=groups.indexOf(a.group)-groups.indexOf(b.group);
        if(groupOrder)return groupOrder;
        if(a.key==="overview")return -1;
        if(b.key==="overview")return 1;
        return Catalog.settings.findIndex(c=>c.key===a.key)-Catalog.settings.findIndex(c=>c.key===b.key);
    })
    readonly property var selected: categories.find(c => c.key === activeMode) || categories[0]
    readonly property var filtered: SettingsSearch.results(categories, search.text)
    readonly property bool searching: search.text.trim().length > 0
    property alias searchField: search
    property alias categoryView: categoriesList
    onFilteredChanged: categoriesList.currentIndex = -1
    readonly property var shortcuts: activeMode === "keyboard" ? [
        {label:"Edit keyboard shortcuts",widget:"advancedsettings",arg:"2"},
        {label:"Keyboard layouts & language",widget:"settings",arg:"general"},
        {label:"View shortcut guide",widget:"guide",arg:""}
    ] : activeMode === "startup" ? [
        {label:"Manage startup applications",widget:"advancedsettings",arg:"4"}
    ] : [
        {label:"Open launcher & manage favourites",widget:"applauncher",arg:""},
        {label:"Open clipboard history",widget:"clipboard",arg:""},
        {label:"Open desktop guide",widget:"guide",arg:""},
        {label:"General desktop options",widget:"settings",arg:"general"}
    ]
    function revealSelection() {let i=filtered.findIndex(c=>c.key===activeMode);if(i>=0)categoriesList.positionViewAtIndex(i,ListView.Contain)}
    onActiveModeChanged:Qt.callLater(revealSelection)
    Component.onCompleted:Qt.callLater(revealSelection)
    property string pendingCategory: ""
    property var pendingNavigation: null
    property bool navigationBusy: false
    property alias currentPage: page.item
    function choose(key) {
        if (key === "network" && SettingsSearch.normalize(search.text).split(" ").includes("wifi")) networkMode = "wifi";
        if (key === activeMode) return;
        const item = page.item;
        if (item && item.dirty !== undefined && typeof item.reset === "function") {
            if (item.busy) { navigationBusy = true; return; }
            if (item.dirty) { pendingNavigation = null; pendingCategory = key; Qt.callLater(() => {if(keepEditingButton.visible)keepEditingButton.forceActiveFocus(Qt.TabFocusReason);}); return; }
        }
        pendingCategory = ""; pendingNavigation = null; navigationBusy = false; activeMode = key;
    }
    Keys.onShortcutOverride: event => {
        if (event.key === Qt.Key_Escape && (pendingCategory !== "" || pendingNavigation !== null)) event.accepted = true;
    }
    Keys.onEscapePressed: event => {
        if (pendingCategory !== "" || pendingNavigation !== null) {
            pendingCategory = ""; pendingNavigation = null; search.forceActiveFocus();
        } else root.close();
        event.accepted = true;
    }
    function prepareNavigation(target, argument, reason) {
        if (target === "settings") {
            if (!argument || argument === activeMode) return true;
            choose(argument); return false;
        }
        const item = page.item;
        if (item && item.dirty !== undefined && typeof item.reset === "function") {
            if (item.busy) { navigationBusy = true; return false; }
            if (item.dirty) {
                pendingCategory = ""; pendingNavigation = {widget:target,argument:argument,command:reason === "navigation-back" ? "back" : target === "hidden" ? "close" : "navigate"};
                Qt.callLater(() => {if(keepEditingButton.visible)keepEditingButton.forceActiveFocus(Qt.TabFocusReason);});
                return false;
            }
        }
        pendingNavigation = null; return true;
    }
    function discardPreview() {
        const target = pendingCategory, navigation = pendingNavigation;
        if ((!target && !navigation) || !page.item || page.item.busy) return;
        page.item.reset(); pendingCategory = ""; pendingNavigation = null;
        if (navigation) Shell.DesktopNavigation.navigate(navigation.command,navigation.widget,navigation.argument);
        else activeMode = target;
    }
    Connections { target:page.item;ignoreUnknownSignals:true;function onBusyChanged(){if(page.item&&!page.item.busy)root.navigationBusy=false;} }
    function focusCategory(index) {
        if(!filtered.length)return;
        const target=Math.max(0,Math.min(filtered.length-1,index));
        categoriesList.currentIndex=target;
        categoriesList.positionViewAtIndex(target,ListView.Contain);
        Qt.callLater(()=>{let item=categoriesList.itemAtIndex(target);if(item)item.button.forceActiveFocus();});
    }
    Shortcut { id:settingsSearchShortcut;objectName:"settingsSearchShortcut";sequence: "Ctrl+K"; enabled:root.visible; onActivated: {search.forceActiveFocus();search.selectAll();} }
    Process {
        id: aboutReader
        command: ["python3", Quickshell.env("HOME") + "/.config/hypr/scripts/desktop-settings.py", "about"]
        running: true
        stdout: StdioCollector { onStreamFinished: {
            try { root.about = JSON.parse(text); }
            catch (_) { root.about = {version:"Unavailable",notes:"Could not read desktop information."}; }
        } }
    }
    RowLayout {
        anchors.fill: parent; anchors.margins: 12; anchors.topMargin: 4; spacing: 4
        Rectangle {
            Layout.preferredWidth:root.width<1000?220:240;Layout.minimumWidth:root.width<1000?220:240;Layout.maximumWidth:root.width<1000?220:240;Layout.fillHeight:true
            color: root.theme.sidebar
            radius: root.theme.radiusCard
            border.width: 1
            border.color: root.theme.cardOutline
            ColumnLayout {
                anchors.fill:parent;anchors.margins:12;spacing:10
                Shell.AuroraTextField {
                    id:search;objectName:"auroraSettingsSearch";clearButtonEnabled:true;Layout.fillWidth:true;implicitHeight:42
                    placeholderText:"Find a setting…";placeholderTextColor:root.theme.subtext1;color:root.theme.text
                    font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;leftPadding:38;selectByMouse:true
                    Shell.AuroraIcon {
                        anchors.left: parent.left; anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18; height: 18; iconName: "launcher"; colored: false
                    }
                    onAccepted:if(root.filtered.length)root.choose(root.filtered[0].key)
                    Accessible.name:"Search settings";Accessible.description:"Find a setting. Ctrl+K focuses this field"
                    Keys.onDownPressed:event=>{root.focusCategory(0);event.accepted=true}
                    Keys.onUpPressed:event=>{root.focusCategory(root.filtered.length-1);event.accepted=true}
                }
                ListView {
                    id:categoriesList;objectName:"settingsCategories";Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:4
                    model:root.filtered
                    ScrollBar.vertical:Shell.MenuScrollBar {}
                    delegate:Item {
                        id:category;property alias button:categoryButton;required property var modelData;required property int index
                        readonly property bool groupStart:!root.searching && (index===0 || root.filtered[index-1].group!==modelData.group)
                        width:ListView.view.width;height:categoryButton.height+(groupStart?32:0)
                        Text {visible:category.groupStart;x:10;y:6;text:category.modelData.group;color:root.theme.subtext1;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail;font.weight:Font.DemiBold}
                        Button {
                            id:categoryButton;objectName:"settingsCategory-"+category.modelData.key;y:category.groupStart?32:0;width:parent.width-10;height:Math.max(42,categoryCaption.implicitHeight+14);padding:10;hoverEnabled:true
                            Shell.AuroraToolTip {visible:categoryButton.hovered||categoryButton.visualFocus;text:category.modelData.name+" · "+category.modelData.detail}
                            Accessible.name:category.modelData.name
                            Accessible.description:root.activeMode===category.modelData.key?"Current settings page":"Open "+category.modelData.name+" settings"
                            focusPolicy:Qt.StrongFocus
                            Keys.onDownPressed:event=>{root.focusCategory(category.index+1);event.accepted=true}
                            Keys.onUpPressed:event=>{if(category.index===0)search.forceActiveFocus();else root.focusCategory(category.index-1);event.accepted=true}
                            Keys.onPressed:event=>{if(event.key===Qt.Key_Home){root.focusCategory(0);event.accepted=true}else if(event.key===Qt.Key_End){root.focusCategory(root.filtered.length-1);event.accepted=true}}
                            Keys.onReturnPressed:event=>{clicked();event.accepted=true}
                            Keys.onEnterPressed:event=>{clicked();event.accepted=true}
                            onClicked:root.choose(category.modelData.key)
                            background:Rectangle {radius:root.theme.radiusControl;color:root.theme.controlSurface(categoryButton.down,categoryButton.hovered,root.activeMode===category.modelData.key,true);border.width:categoryButton.visualFocus?2:root.activeMode===category.modelData.key?1:0;border.color:categoryButton.visualFocus?root.theme.focusRing:Qt.alpha(root.theme.blue,0.30);Behavior on color {ColorAnimation {duration:Shell.UiPreferences.reducedMotion?0:root.theme.motionFast}}}
                            contentItem:RowLayout {
                                spacing:10
                                Shell.AuroraIcon {
                                    Layout.preferredWidth: 20; Layout.preferredHeight: 20
                                    iconName: root.categoryIcon(category.modelData.key)
                                    colored: Shell.UiPreferences.colorfulControls && root.activeMode === category.modelData.key
                                }
                                ColumnLayout {id:categoryCaption;Layout.fillWidth:true;Layout.minimumWidth:0;spacing:4
                                    Text {Layout.fillWidth:true;text:root.sidebarName(category.modelData);color:root.activeMode===category.modelData.key?root.theme.sapphire:root.theme.text;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;font.weight:root.activeMode===category.modelData.key?Font.DemiBold:Font.Normal;maximumLineCount:1;elide:Text.ElideRight;wrapMode:Text.NoWrap;lineHeight:Shell.UiPreferences.lineHeight}
                                    Text {visible:root.searching;Layout.fillWidth:true;text:category.modelData.detail;color:root.theme.subtext0;font.family:Shell.UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;wrapMode:Text.WordWrap;lineHeight:Shell.UiPreferences.lineHeight}
                                }
                            }
                        }
                    }
                    Premium.MenuEmptyState {anchors.fill:parent;visible:root.filtered.length===0;iconName:"settings";title:"No settings found";detail:"Try a shorter word or clear the search."}
                }
                Text {Layout.fillWidth:true;text:root.searching ? root.filtered.length+" matching "+(root.filtered.length===1?"category":"categories") : "Ctrl+K to search";color:root.theme.subtext1;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
            }
        }
        ColumnLayout {
            Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumWidth:0;Layout.margins:12;Layout.topMargin:4;spacing:12
            Rectangle {
                visible:root.activeMode==="power";Layout.fillWidth:true;implicitHeight:58;radius:root.theme.radiusCard;color:Qt.alpha(root.theme.surface0,0.7)
                Text {anchors.left:parent.left;anchors.leftMargin:16;anchors.verticalCenter:parent.verticalCenter;text:"Keep Awake · "+(Shell.KeepAwake.enabled?"On":"Off");color:root.theme.text;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
                Premium.PanelButton {anchors.right:parent.right;anchors.rightMargin:10;anchors.verticalCenter:parent.verticalCenter;label:Shell.KeepAwake.enabled?"Turn off":"Turn on";onClicked:Shell.KeepAwake.enabled=!Shell.KeepAwake.enabled}
            }
            RowLayout {
                visible:root.activeMode==="network"
                Premium.PanelButton {label:"Ethernet";accented:root.networkMode==="eth";onClicked:root.networkMode="eth"}
                Premium.PanelButton {label:"Wi-Fi";accented:root.networkMode==="wifi";onClicked:root.networkMode="wifi"}
                Item {Layout.fillWidth:true}
            }
            ColumnLayout {
                Layout.fillWidth:true;visible:root.pendingCategory!=="" || root.pendingNavigation!==null || root.navigationBusy;spacing:8
                Premium.PanelNotice {Layout.fillWidth:true;text:root.navigationBusy ? "Saving your changes. Please wait before leaving this page." : "You have unsaved changes in "+root.selected.name+". Save them on this page, or discard them before leaving."}
                RowLayout {
                    visible:root.pendingCategory!=="" || root.pendingNavigation!==null;Layout.fillWidth:true;spacing:8
                    Item {Layout.fillWidth:true}
                    Premium.PanelButton {id:keepEditingButton;objectName:"settingsKeepEditing";label:"Keep editing";accented:true;onClicked:{root.pendingCategory="";root.pendingNavigation=null;root.searchField.forceActiveFocus();}}
                    Premium.PanelButton {objectName:"settingsDiscardPreview";label:"Discard changes";enabled:root.currentPage&&!root.currentPage.busy;onClicked:root.discardPreview()}
                }
            }
            Loader {
                id:page;Layout.fillWidth:true;Layout.fillHeight:true
                // Fade only the content when navigating. Keep the sidebar and focus stable.
                property real reveal: 1
                opacity: Shell.UiPreferences.reducedMotion ? 1 : reveal
                NumberAnimation {
                    id: pageEnter
                    target: page
                    property: "reveal"
                    from: 0.35; to: 1
                    duration: root.theme.motionFast
                    easing.type: Easing.OutCubic
                }
                Connections {
                    target: root
                    function onActiveModeChanged() {
                        if (root.visible && root.theme.motionFast) pageEnter.restart()
                    }
                }
                sourceComponent:root.activeMode==="character"?characterPage:root.activeMode==="reading"?readingPage:root.activeMode==="layouts"?layoutsPage:root.activeMode==="displays"||root.activeMode==="monitors"?displayPage:root.activeMode==="appearance"?appearancePage:["displays","calendar","power","recovery"].includes(root.activeMode)?desktopPage:["health","updates"].includes(root.activeMode)?healthPage:root.activeMode==="sound"?soundPage:["network","bluetooth"].includes(root.activeMode)?connectionPage:root.activeMode==="notifications"?notificationPage:root.activeMode==="about"?aboutPage:root.activeMode==="overview"?overviewPage:["keyboard","startup","general","monitors"].includes(root.activeMode)?editorPage:["versions","profiles"].includes(root.activeMode)?auroraPage:toolsPage
            }
        }
    }
    Component {id:characterPage;Character.CharacterSettings {}}
    Component {id:readingPage;Premium.ReadingPreferences {embedded:true}}
    Component {id:displayPage;Premium.DisplayManager {embedded:true}}
    Component {id:layoutsPage;Premium.WindowLayouts {embedded:true}}
    Component {id:editorPage;Editors.SettingsPopup {embedded:true;currentTab:root.activeMode==="keyboard" ? 2 : root.activeMode==="startup" ? 4 : root.activeMode==="monitors" ? 3 : 0}}
    Component {id:auroraPage;Premium.AuroraPage {embedded:true;activeMode:root.activeMode}}
    Component {id:desktopPage;Premium.DesktopSettings {embedded:true;activeMode:root.activeMode}}
    Component {id:healthPage;Premium.HealthPage {embedded:true;activeMode:root.activeMode}}
    Component {id:soundPage;Audio.VolumePopup {embedded:true}}
    Component {id:connectionPage;Premium.NetworkPopup {embedded:true;activeMode:root.activeMode==="bluetooth" ? "bt" : root.networkMode;initialMode:activeMode}}
    Component {id:appearancePage;Premium.AppearancePreferences {embedded:true}}
    Component {id:notificationPage;Premium.NotificationPreferences {embedded:true;notifModel:root.notifModel;liveNotifs:root.liveNotifs}}
    Component {
        id: overviewPage
        ScrollView {
            id:overviewScroll;contentWidth:Math.max(0,availableWidth-12);clip:true
            ScrollBar.vertical:Shell.MenuScrollBar {}
            ColumnLayout {
                width:overviewScroll.contentWidth;spacing:12
                GridLayout {
                    Layout.fillWidth:true;columns:width<570?1:2;uniformCellWidths:true;columnSpacing:16;rowSpacing:18
                    Repeater {
                        model:Array.from(new Set(root.categories.filter(c=>c.key!=="overview").map(c=>c.group)))
                        ColumnLayout {
                            id:settingsGroup;required property string modelData
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignTop
                            spacing: 8
                            Premium.SectionLabel {
                                Layout.leftMargin: 4
                                text: settingsGroup.modelData
                                color: root.theme.text
                                font.pixelSize: root.theme.typeSection
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: rows.implicitHeight + 8
                                radius: root.theme.radiusCard
                                color: root.theme.cardHighlight
                                border.width: 1
                                border.color: root.theme.cardOutline
                                ColumnLayout {
                                    id: rows
                                    x: 4; y: 4; width: parent.width - 8
                                    spacing: 0
                                    Repeater {
                                        model: root.categories.filter(c => c.key !== "overview" && c.group === settingsGroup.modelData)
                                        Premium.NavigationRow {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            grouped: true
                                            title: modelData.name
                                            Accessible.description: modelData.detail
                                            iconName: root.categoryIcon(modelData.key)
                                            onClicked: root.choose(modelData.key)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: toolsPage
        ColumnLayout {
            spacing:16
            Text {Layout.fillWidth:true;text:root.selected.name;color:root.theme.text;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeTitle;font.weight:Font.DemiBold}
            Text {font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;Layout.fillWidth:true;text:root.selected.detail;color:root.theme.subtext0;font.pixelSize:Shell.UiPreferences.fontSize(15);wrapMode:Text.WordWrap;lineHeight:Shell.UiPreferences.lineHeight}
            Repeater {
                model:root.shortcuts
                delegate: Premium.PanelButton {required property var modelData;Layout.fillWidth:true;implicitHeight:42;label:modelData.label;onClicked:root.open(modelData.widget,modelData.arg)}
            }
            Text {font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;Layout.fillWidth:true;visible:["keyboard","startup"].includes(root.activeMode);text:"Opens the detailed editor. Save your changes there, then use All settings to return.";color:root.theme.subtext0;font.pixelSize:root.theme.typeBody;wrapMode:Text.WordWrap;lineHeight:Shell.UiPreferences.lineHeight}
            Item {Layout.fillHeight:true}
        }
    }
    Component {
        id:aboutPage
        ScrollView {
            contentWidth:availableWidth;clip:true
            ScrollBar.vertical:Shell.MenuScrollBar {}
            ColumnLayout {
                width:parent.width;spacing:20
                RowLayout {Layout.fillWidth:true;spacing:18
                    Image {Layout.preferredWidth:64;Layout.preferredHeight:64;cache:false;source:"../AuroraMark.svg";sourceSize:Qt.size(128,128)}
                    ColumnLayout {Layout.fillWidth:true;spacing:5
                        Text {text:root.about.name||"Nova Desktop";color:root.theme.text;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:Shell.UiPreferences.fontSize(26);font.weight:Font.DemiBold}
                        Text {text:"About your desktop";color:root.theme.subtext0;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
                    }
                }
                Rectangle {
                    Layout.fillWidth:true;implicitHeight:versionDetails.implicitHeight+32;radius:root.theme.radiusCard;color:root.theme.surface0;border.width:1;border.color:root.theme.outline
                    RowLayout {id:versionDetails;anchors.fill:parent;anchors.margins:16;spacing:24
                        ColumnLayout {Layout.fillWidth:true;spacing:6
                            Text {text:"Version";color:root.theme.subtext0;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
                            Text {text:root.about.version||"Unavailable";color:root.theme.text;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:Shell.UiPreferences.fontSize(22);font.weight:Font.DemiBold}
                        }
                        Rectangle {Layout.preferredWidth:1;Layout.fillHeight:true;color:root.theme.outline}
                        ColumnLayout {Layout.fillWidth:true;spacing:6
                            Text {text:"Released";color:root.theme.subtext0;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
                            Text {text:root.about.date?Qt.formatDate(new Date(root.about.date),"d MMMM yyyy"):"Unavailable";color:root.theme.text;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
                        }
                    }
                }
                Text {text:"System information";color:root.theme.text;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:Shell.UiPreferences.fontSize(16);font.weight:Font.DemiBold}
                Rectangle {
                    Layout.fillWidth:true;implicitHeight:systemInfo.implicitHeight+32;radius:root.theme.radiusCard;color:root.theme.mantle
                    ColumnLayout {id:systemInfo;x:16;y:16;width:parent.width-32;spacing:12
                        Repeater {model:[{label:"Operating system",value:root.about.system||"Unavailable"},{label:"Window manager",value:"Hyprland "+(root.about.hyprland||"Unavailable")}]
                            RowLayout {required property var modelData;Layout.fillWidth:true
                                Text {Layout.fillWidth:true;text:modelData.label;color:root.theme.subtext0;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
                                Text {text:modelData.value;color:root.theme.text;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
                            }
                        }
                    }
                }
                RowLayout {Layout.fillWidth:true
                    Text {Layout.fillWidth:true;text:"Changes in this version";color:root.theme.text;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:Shell.UiPreferences.fontSize(16);font.weight:Font.DemiBold}
                    Premium.PanelButton {label:"Versions & recovery";quiet:true;onClicked:root.choose("versions")}
                }
                Rectangle {
                    Layout.fillWidth:true;implicitHeight:releaseNotes.implicitHeight+32;radius:root.theme.radiusCard;color:root.theme.surface0;border.width:1;border.color:root.theme.outline
                    ColumnLayout {id:releaseNotes;x:16;y:16;width:parent.width-32;spacing:12
                        Repeater {model:(root.about.notes||"No release notes recorded yet.").split("\n").map(l=>l.trim()).filter(l=>l.length&&!l.startsWith("Aurora Desktop")&&!l.startsWith("Nova Desktop"))
                            RowLayout {required property string modelData;Layout.fillWidth:true;spacing:10
                                Text {Layout.alignment:Qt.AlignTop;text:"•";color:root.theme.subtext1;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
                                Text {Layout.fillWidth:true;text:modelData.replace(/^•\s*/,"");textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:Shell.UiPreferences.lineHeight;color:root.theme.subtext0;font.family:Shell.UiPreferences.fontFamily;font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
                            }
                        }
                    }
                }
                Item {implicitHeight:8}
            }
        }
    }
}
