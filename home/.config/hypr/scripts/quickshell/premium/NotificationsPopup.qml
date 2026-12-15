import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
Panel {
    id:root
    property bool referenceStyle:embedded
    // The Control Centre places Do Not Disturb in its own row, below the list.
    property bool showQuietControl:true
    panelColor: root.theme.panel
    radius: theme.radiusPanel
    border.width: embedded ? 0 : 1
    border.color: theme.panelOutline
    showHeader:!referenceStyle
    headerIcon:"notifications"
    title:"Notifications"
    subtitle:notificationCount>0?notificationCount+(notificationCount===1?" notification":" notifications"):""
    // Only show a back arrow when there is a previous menu.
    showBack:DesktopNavigation.canGoBack
    // Declared inline (not as sibling children referenced by id) so these buttons
    // are only ever parented into the header slot, never also into Panel's
    // default content area.
    headerActions:[
        ToolButton {
            id:settingsButton;objectName:"notificationSettingsButton"
            implicitWidth:Math.max(36,Math.round(36*UiPreferences.densityFactor));implicitHeight:implicitWidth;hoverEnabled:true;focusPolicy:Qt.StrongFocus
            Accessible.name:"Notification settings";onClicked:root.open("settings","notifications")
            contentItem:AuroraIcon {iconName:"settings";colored:false}
            background:Rectangle {radius:root.theme.radiusControl;color:settingsButton.down?root.theme.surface1:settingsButton.hovered?Qt.alpha(root.theme.text,0.095):"transparent";border.width:settingsButton.visualFocus?2:0;border.color:root.theme.focusRing}
            AuroraToolTip {visible:settingsButton.hovered||settingsButton.visualFocus;text:"Notification settings"}
        }
    ]
    TapHandler {enabled:!root.embedded;acceptedButtons:Qt.RightButton;onTapped:notificationMenu.popup()}
    AuroraMenu {
        id:notificationMenu
        AuroraMenuItem {text:"Notification settings";onTriggered:root.open("settings","notifications")}
        AuroraMenuItem {text:"Control Centre";onTriggered:root.open("controlcenter")}
        AuroraMenuItem {text:"Close";onTriggered:root.close()}
    }
    property var groups:[]
    property bool groupsDirty:true
    readonly property var appLookup:{
        let result=Object.create(null);
        for(let app of AppIndex.apps){result[normalApp(app.name)]=app;result[normalApp(app.appId.replace(/\.desktop$/,""))]=app;}
        return result;
    }
    function normalApp(value){return String(value||"").toLowerCase().replace(/[^a-z0-9]/g,"");}
    function findApp(name){
        let key=normalApp(name);
        if(!key)return null;
        let exact=appLookup[key];
        if(exact)return exact;
        // Some apps send a short notification app-name ("Claude", "zen") that doesn't
        // match their longer desktop entry ("Claude S&S", "Zen Browser"). Fall back to
        // a containment match so their real icon/name still resolve to a profile.
        if(key.length<3)return null;
        let best=null,bestDiff=0;
        for(let app of AppIndex.apps){
            let appKey=normalApp(app.name);
            if(appKey.length<3||!(appKey.includes(key)||key.includes(appKey)))continue;
            let diff=Math.abs(appKey.length-key.length);
            if(!best||diff<bestDiff){best=app;bestDiff=diff;}
        }
        return best;
    }
    function requestRebuild(){groupsDirty=true;if(visible)Qt.callLater(rebuild);}
    onAppLookupChanged:requestRebuild()
    property var expandedNotifications:({})
    property var expandedGroups:({})
    property var undoRows:[]
    property string undoLabel:""
    readonly property real targetMasterWidth:360
    readonly property real targetMasterHeight:Math.min(520,Screen.height-100)
    property double now:Date.now()
    readonly property int notificationCount:notifModel?notifModel.count:0
    Timer {interval:60000;running:root.visible;repeat:true;onTriggered:root.now=Date.now()}
    onVisibleChanged:{if(visible){now=Date.now();expandedGroups=({});if(groupsDirty)requestRebuild();}}
    function setExpanded(uid,value){let states=Object.assign({},expandedNotifications);states[String(uid)]=value;expandedNotifications=states;}
    function alertCount(items){return items.reduce((count,item)=>count+item.ids.length,0);}
    function iconUrl(icon){
        if(!icon)return "";
        if(icon.startsWith("/"))return "file://"+icon;
        if(/^(file:|data:image\/|image:\/\/icon\/|qrc:)/.test(icon))return icon;
        if(icon.includes("://"))return "";
        return "image://icon/"+icon;
    }
    // Desktop-internal notification senders (screenshots, timers, Nova itself) have no
    // installed .desktop entry for findApp() to match, and the system icon theme can't
    // be trusted to carry every name (e.g. "camera-photo" fails to load via Qt's icon
    // provider even though it exists in Papirus-Dark) — so give these a bundled icon
    // directly, the same way Nova's own mark is handled below.
    readonly property var systemIcons: ({
        screenshot:"screenshot",screenshots:"screenshot",screenshotsystem:"screenshot",
        screenrecorder:"bar-recording",
        quickshelltimer:"clock",desktoptimer:"clock",
        nova:"__nova__",aurora:"__nova__"
    })
    function systemIconUrl(name){
        let icon=systemIcons[normalApp(name)];
        if(!icon)return "";
        if(icon==="__nova__")return iconUrl(Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/AuroraMark.svg");
        return iconUrl(Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/icons/"+icon+".svg");
    }
    function iconCandidates(name,hint){
        let app=findApp(name);
        let values=[iconUrl(hint),systemIconUrl(name),app?iconUrl(app.icon):""];
        return values.filter((v,i)=>v&&values.indexOf(v)===i);
    }
    function timeLabel(timestamp){
        if(!timestamp)return "";
        let age=Math.max(0,now-timestamp),date=new Date(timestamp),today=new Date(now);
        if(age<60000)return "Now";
        if(age<3600000)return Math.floor(age/60000)+"m ago";
        if(age<86400000 && date.toDateString()===today.toDateString())return Math.floor(age/3600000)+"h ago";
        let yesterday=new Date(today);yesterday.setDate(today.getDate()-1);
        if(date.toDateString()===yesterday.toDateString())return "Yesterday";
        return Qt.formatDateTime(date,"d MMM");
    }
    function parseActions(text){try{let a=JSON.parse(text);return Array.isArray(a)?a:[];}catch(e){return [];}}
    function openAction(uid,text){
        if(!liveNotifs||!liveNotifs[uid])return "";
        let actions=parseActions(text);
        let action=actions.find(a=>a.id==="default") || actions.find(a=>/^open$/i.test(a.text||""));
        return action?action.id:"";
    }
    function secondaryActions(uid,text){let primary=openAction(uid,text);return parseActions(text).filter(a=>a.id!==primary&&a.id!=="default"&&!!(liveNotifs&&liveNotifs[uid]));}
    function appIdentity(raw){
        let value=String(raw||"Other apps");
        let key=normalApp(value);
        if(key==="aurora"||key==="nova")return "Nova";
        if(key==="aurorafiles"||key==="novafiles")return "Nova Files";
        if(key==="screenshot"||key==="screenshots")return "Screenshot";
        if(key==="screenshotsystem")return "Screenshot System";
        if(key==="screenrecorder")return "Screen Recorder";
        if(key==="quickshelltimer"||key==="desktoptimer")return "Timer";
        if(/^Control Centre (?:delivery|quiet|notification|privacy|focus) check(?:\s|$)/i.test(value))return "Nova";
        let app=findApp(value);
        return app?app.name:value;
    }
    function markRead(ids, value) {
        const selected = new Set(ids)
        for (let i = 0; i < notifModel.count; ++i) {
            if (selected.has(notifModel.get(i).uid))
                notifModel.setProperty(i, "isRead", value)
        }
    }
    function toggleGroup(name){let states=Object.assign({},expandedGroups);states[name]=!states[name];expandedGroups=states;}
    function rebuild(){
        if(!visible){groupsDirty=true;return;}
        groupsDirty=false;
        now=Date.now();let result=[];
        if(notifModel)for(let i=0;i<notifModel.count;i++){
            let n=notifModel.get(i),name=appIdentity(n.appName),group=result.find(g=>g.name===name);
            if(!group){group={name:name,iconPath:n.iconPath||"",items:[]};result.push(group);}
            if(!group.iconPath&&n.iconPath)group.iconPath=n.iconPath;
            group.items.push({uid:n.uid,ids:[n.uid],appName:n.appName,summary:n.summary||"",body:n.body||"",isRead:!!n.isRead,receivedAt:n.receivedAt||0,actionsJson:n.actionsJson||"[]"});
        }
        result.forEach(g=>{g.items.sort((a,b)=>b.receivedAt-a.receivedAt);g.actionable=g.items.some(it=>root.parseActions(it.actionsJson).length>0);});
        // Groups with an item needing a decision (an action button) surface above
        // plain informational ones; recency only breaks the tie within each tier.
        result.sort((a,b)=>(b.actionable-a.actionable)||((b.items[0].receivedAt||0)-(a.items[0].receivedAt||0)));groups=result;
        if(!result.length){expandedNotifications=({});expandedGroups=({});}
    }
    Component.onCompleted:requestRebuild()
    onNotifModelChanged:requestRebuild()
    Connections {target:root.notifModel;ignoreUnknownSignals:true;function onCountChanged(){root.requestRebuild();}function onDataChanged(){root.requestRebuild();}}
    function finishClear(){
        let pending=undoRows.slice();undoRows=[];undoTimer.stop();
        pending.forEach(row=>{
            DesktopNavigation.navigate("dismiss-notification","",String(row.uid));
            let live=liveNotifs?liveNotifs[row.uid]:null;
            try{if(live&&typeof live.close==="function")live.close();}catch(e){}
            if(liveNotifs)delete liveNotifs[row.uid];
        });
    }
    function clearIds(ids){
        if(!notifModel)return;
        finishClear();let removed=[],wanted=new Set(ids),runs=[],start=-1,length=0;
        // Snapshot first, then remove contiguous ranges. Model changes schedule one refresh.
        for(let i=notifModel.count-1;i>=0;i--){
            let n=notifModel.get(i);
            if(wanted.has(n.uid)){
                removed.push({uid:n.uid,appName:n.appName,summary:n.summary,body:n.body,iconPath:n.iconPath||"",isRead:!!n.isRead,receivedAt:n.receivedAt||0,actionsJson:n.actionsJson||"[]"});
                start=i;length++;
            }else if(length){runs.push({start:start,count:length});length=0;}
        }
        if(length)runs.push({start:start,count:length});
        for(let row of removed)DesktopNavigation.navigate("hide-notification","",String(row.uid));
        for(let run of runs)notifModel.remove(run.start,run.count);
        undoRows=removed;undoLabel=removed.length+(removed.length===1?" notification cleared":" notifications cleared");
        if(removed.length)undoTimer.restart();requestRebuild();
    }
    function undoClear(){
        if(!notifModel||!undoRows.length)return;let rows=undoRows.slice();undoRows=[];undoTimer.stop();
        rows.sort((a,b)=>a.receivedAt-b.receivedAt);
        rows.forEach(row=>{let exists=false;for(let i=0;i<notifModel.count;i++)if(notifModel.get(i).uid===row.uid)exists=true;if(!exists)notifModel.insert(0,row);});requestRebuild();
    }
    function dismiss(uid){clearIds([uid]);}
    function clearApp(name){let group=groups.find(g=>g.name===name);if(group)clearIds(group.items.map(n=>n.uid));}
    function clearAll(){let ids=[];if(notifModel)for(let i=0;i<notifModel.count;i++)ids.push(notifModel.get(i).uid);clearIds(ids);}
    function installedApp(name){return AppIndex.apps.find(app=>appIdentity(app.name)===appIdentity(name));}
    function targetWindow(item) {
        let live = liveNotifs && liveNotifs[item.uid]
        return NotificationApps.target(item.appName, live && live.desktopEntry)
    }
    function canOpen(item){return !!targetWindow(item)||!!openAction(item.uid,item.actionsJson)||!!installedApp(item.appName);}
    function openNotification(item){
        let existing = targetWindow(item)
        let action = openAction(item.uid, item.actionsJson)
        if (existing) { root.close(); WindowIndex.focus(existing.address) }
        if (action) { invoke(item.uid, action); return }
        if (existing) return
        let app=installedApp(item.appName);if(!app)return;
        Quickshell.execDetached(["hyprctl","dispatch","exec","--",app.exec]);root.close();
    }
    function invoke(uid,identifier){let n=liveNotifs?liveNotifs[uid]:null;if(n&&n.actions)for(let i=0;i<n.actions.length;i++)if(n.actions[i].identifier===identifier){n.actions[i].invoke();return;}}
    Timer {id:undoTimer;interval:5000;onTriggered:root.finishClear()}
    component AppLogo:Rectangle {
        id:logo
        property string appName:""
        property string iconHint:""
        readonly property var candidates:root.iconCandidates(appName,iconHint)
        property int candidateIndex:0
        onCandidatesChanged:candidateIndex=0
        width:32;height:32;radius:9;color:Qt.alpha(root.theme.surface0,0.55)
        Image {
            id:appImage;objectName:"notificationLogo-"+logo.appName
            anchors.centerIn:parent;width:26;height:26;sourceSize:Qt.size(52,52);fillMode:Image.PreserveAspectFit
            source:logo.candidates.length?logo.candidates[Math.min(logo.candidateIndex,logo.candidates.length-1)]:""
            onStatusChanged:if(status===Image.Error&&logo.candidateIndex+1<logo.candidates.length)logo.candidateIndex++
        }
        AuroraIcon {anchors.centerIn:parent;iconName:"notifications";colored:false;width:22;height:22;visible:appImage.status!==Image.Ready}
    }
    component MessageCard: Button {
        id:card
        required property var item
        readonly property bool expanded:root.expandedNotifications[String(item.uid)]===true
        readonly property bool openable:root.canOpen(item)
        property real dragOffset:0
        objectName:"notificationCard-"+item.uid
        implicitHeight:message.implicitHeight+24;padding:12;hoverEnabled:true;focusPolicy:Qt.StrongFocus
        Accessible.name:item.summary+". "+item.body
        Accessible.description:openable?"Notification. Click to open the app, or clear to dismiss.":"Notification. Use Clear to dismiss."
        onClicked:{
            if(openable){root.markRead([item.uid], true);root.openNotification(item);return;}
            if(notificationSummary.truncated||notificationBody.truncated||expanded)root.setExpanded(item.uid,!expanded);
        }
        Keys.onReturnPressed:if(enabled)clicked()
        Keys.onEnterPressed:if(enabled)clicked()
        Keys.onDownPressed:event=>{nextItemInFocusChain().forceActiveFocus();event.accepted=true}
        Keys.onUpPressed:event=>{nextItemInFocusChain(false).forceActiveFocus();event.accepted=true}
        Behavior on implicitHeight {NumberAnimation {duration:UiPreferences.reducedMotion?0:180;easing.type:Easing.OutCubic}}
        transform:Translate{x:card.dragOffset}
        opacity:Math.max(0,1-Math.abs(card.dragOffset)/card.width*0.9)
        // Swipe/drag-to-dismiss: a touchpad reports as a pointer device, so a
        // horizontal drag past ~35% of the card's width reads the same as a swipe.
        DragHandler {
            id:dragHandler;target:null;xAxis.enabled:true;yAxis.enabled:false
            onActiveChanged:{
                if(active)return;
                if(Math.abs(card.dragOffset)>card.width*0.35)root.dismiss(card.item.uid);
                else card.dragOffset=0;
            }
            onTranslationChanged:card.dragOffset=translation.x
        }
        Behavior on dragOffset {enabled:!dragHandler.active&&!UiPreferences.reducedMotion;NumberAnimation{duration:180;easing.type:Easing.OutCubic}}
        background:Rectangle {
            radius: root.theme.radiusCard
            color: card.down ? root.theme.surface2 : card.hovered ? root.theme.surface1
                : card.item.isRead ? root.theme.cardHighlight : Qt.tint(root.theme.cardHighlight, Qt.alpha(root.theme.blue, 0.06))
            border.width:card.visualFocus?2:1;border.color:card.visualFocus?root.theme.focusRing:card.item.isRead?root.theme.cardOutline:Qt.alpha(root.theme.blue,0.24)
            Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:150}}
        }
        contentItem:ColumnLayout {
            id:message;spacing:6
            RowLayout {
                Layout.fillWidth:true;spacing:8
                ToolButton {
                    id: readToggle
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 26
                    Layout.alignment: Qt.AlignTop
                    Accessible.name: card.item.isRead ? "Mark as unread" : "Mark as read"
                    onClicked: root.markRead([card.item.uid], !card.item.isRead)
                    background: Rectangle {
                        radius: 8
                        color: readToggle.hovered || readToggle.visualFocus ? root.theme.surface2 : "transparent"
                    }
                    contentItem: Item {
                        Rectangle {
                            anchors.centerIn: parent
                            width: 9
                            height: 9
                            radius: 5
                            color: card.item.isRead ? "transparent" : root.theme.blue
                            border.color: card.item.isRead ? root.theme.subtext1 : root.theme.blue
                        }
                    }
                    AuroraToolTip { visible: readToggle.hovered; text: readToggle.Accessible.name }
                }
                Text {id:notificationSummary;Layout.fillWidth:true;Layout.minimumWidth:0;text:card.item.summary||"Notification";textFormat:Text.PlainText;wrapMode:Text.WordWrap;maximumLineCount:card.expanded?10000:2;elide:Text.ElideRight;lineHeight:UiPreferences.lineHeight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(14);font.weight:Font.Medium}
                Text {visible:card.item.receivedAt>0;Layout.alignment:Qt.AlignTop;text:root.timeLabel(card.item.receivedAt);color:root.theme.subtext1;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(11);topPadding:2}
                ToolButton {
                    id:clearCard;objectName:"clearNotification-"+card.item.uid
                    Layout.alignment:Qt.AlignTop;Layout.preferredWidth:28;Layout.preferredHeight:28;padding:7;hoverEnabled:true;focusPolicy:Qt.StrongFocus
                    Accessible.name:"Clear "+card.item.summary
                    onClicked:root.dismiss(card.item.uid)
                    Keys.onReturnPressed:if(enabled)clicked()
                    Keys.onEnterPressed:if(enabled)clicked()
                    contentItem:AuroraIcon {iconName:"close";colored:false;width:16;height:16}
                    background:Rectangle {radius:root.theme.radiusControl;color:clearCard.down?root.theme.surface2:clearCard.hovered?root.theme.surface1:"transparent";border.width:clearCard.visualFocus?2:clearCard.hovered?1:0;border.color:clearCard.visualFocus?root.theme.focusRing:clearCard.hovered?root.theme.red:Qt.alpha(root.theme.text,0.1);Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:150}}}
                    AuroraToolTip {visible:clearCard.hovered||clearCard.visualFocus;text:"Clear notification"}
                }
            }
            Text {id:notificationBody;Layout.fillWidth:true;visible:text.length>0;text:card.item.body;textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;maximumLineCount:card.expanded?10000:2;elide:Text.ElideRight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
            Flow {
                // Only shown when there's actually something to do beyond the default
                // click-to-open / clear — keeps plain informational cards button-free.
                Layout.fillWidth:true;Layout.topMargin:visible?2:0;visible:secondary.count>0||notificationSummary.truncated||notificationBody.truncated||card.expanded;spacing:6
                PanelButton {objectName:"openNotification-"+card.item.uid;visible:root.canOpen(card.item)&&secondary.count>0;label:"Open";implicitHeight:30;onClicked:root.openNotification(card.item)}
                Repeater {id:secondary;model:root.secondaryActions(card.item.uid,card.item.actionsJson)
                    PanelButton {required property var modelData;label:modelData.text;implicitHeight:30;onClicked:root.invoke(card.item.uid,modelData.id)}
                }
                PanelButton {id:readMoreButton;quiet:true;uiScale:0.88;leftPadding:6;rightPadding:6;
                    background:Rectangle {radius:6;color:readMoreButton.hovered?root.theme.surface1:"transparent";border.width:readMoreButton.visualFocus?2:0;border.color:root.theme.focusRing}
                    objectName:"expandNotification-"+card.item.uid;visible:notificationSummary.truncated||notificationBody.truncated||card.expanded;label:card.expanded?"Read less":"Read more";implicitHeight:30;onClicked:root.setExpanded(card.item.uid,!card.expanded)}
            }
        }
    }
    ColumnLayout {
        anchors.fill:parent;spacing:8
        QuietControl {visible:root.showQuietControl;Layout.fillWidth:true;theme:root.theme}
        RowLayout {
            Layout.fillWidth:true;Layout.preferredHeight:34
            Text {Layout.fillWidth:true;text:root.referenceStyle?"Notifications":"History";color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeSection;font.weight:Font.DemiBold}
            ToolButton {
                visible: root.notificationCount > 0
                id:referenceClear;objectName:"referenceClearNotifications";implicitWidth:36;implicitHeight:28;hoverEnabled:true;Accessible.name:"Clear all notifications";enabled:root.notificationCount>0
                onClicked:root.clearAll()
                contentItem:Text {text:"󰆴";font.family:"Iosevka Nerd Font";font.pixelSize:15;color:referenceClear.enabled?root.theme.text:root.theme.subtext1;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                background:Rectangle {radius:14;color:!referenceClear.enabled?root.theme.cardHighlight:referenceClear.hovered?root.theme.surface2:root.theme.surface1;border.width:referenceClear.visualFocus?2:0;border.color:root.theme.focusRing}
                AuroraToolTip {visible:referenceClear.hovered;text:"Clear all notifications"}
            }
        }
        Text {Layout.fillWidth:true;visible:AuroraControl.focusEnabled;text:(AuroraControl.focusEnabled?"Paused by Focus":"Popups paused")+" · notifications still saved here";wrapMode:Text.WordWrap;color:root.theme.subtext1;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
        Rectangle {visible:!root.referenceStyle;Layout.fillWidth:true;Layout.preferredHeight:1;color:Qt.alpha(root.theme.text,0.07)}
        ListView {
            id:list;objectName:"notificationGroups"
            Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:10;model:root.groups
            ScrollBar.vertical:MenuScrollBar {}
            remove:Transition {NumberAnimation {property:"opacity";to:0;duration:UiPreferences.reducedMotion?0:160}}
            displaced:Transition {NumberAnimation {properties:"x,y";duration:UiPreferences.reducedMotion?0:180;easing.type:Easing.OutCubic}}
            delegate:Column {
                id:group;required property var modelData
                readonly property int unread: modelData.items.filter(n => !n.isRead).length
                readonly property bool expanded:root.expandedGroups[modelData.name]===true
                width:Math.max(0,list.width-(list.contentHeight>list.height?10:0));spacing:6
                RowLayout {
                    width:parent.width;spacing:8
                    AppLogo {appName:group.modelData.name;iconHint:group.modelData.iconPath;Layout.preferredWidth:28;Layout.preferredHeight:28}
                    Text {Layout.fillWidth:true;text:group.modelData.name;textFormat:Text.PlainText;elide:Text.ElideRight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody;font.weight:Font.DemiBold}
                    Text {visible:group.unread>0;text:group.unread+" unread";color:root.theme.blue;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
                    ToolButton {
                        id:groupMore;objectName:"groupMore-"+group.modelData.name
                        implicitWidth:30;implicitHeight:30;hoverEnabled:true;focusPolicy:Qt.StrongFocus
                        Accessible.name:"More actions for "+group.modelData.name
                        onClicked:groupMenu.popup(groupMore,0,groupMore.height+4)
                        contentItem:Text {text:"⋯";color:root.theme.text;font.pixelSize:UiPreferences.fontSize(18);horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                        background:Rectangle {radius:root.theme.radiusControl;color:groupMore.down?root.theme.surface2:groupMore.hovered||groupMenu.visible?root.theme.surface1:"transparent";border.width:groupMore.visualFocus?2:0;border.color:root.theme.focusRing}
                        AuroraMenu {
                            id:groupMenu
                            AuroraMenuItem {
                                text: "Mark all as read"
                                enabled: group.unread > 0
                                onTriggered: root.markRead(group.modelData.items.map(n => n.uid), true)
                            }
                            AuroraMenuItem {objectName:"clearApp-"+group.modelData.name;text:"Clear from "+group.modelData.name;dangerous:true;onTriggered:root.clearApp(group.modelData.name)}
                        }
                    }
                }
                MessageCard {width:group.width;item:group.modelData.items[0]}
                DisclosureContent {
                    objectName:"groupContents-"+group.modelData.name;width:group.width;expanded:group.expanded
                    Repeater {model:group.expanded?group.modelData.items.slice(1):[];MessageCard {required property var modelData;Layout.fillWidth:true;item:modelData}}
                }
                DisclosureButton {objectName:"expandGroup-"+group.modelData.name;visible:group.modelData.items.length>1;expanded:group.expanded;section:group.modelData.name;label:group.expanded?"Show less":"Show "+(group.modelData.items.length-1)+" more";onClicked:root.toggleGroup(group.modelData.name)}
            }
            Column {
                id: emptyState
                objectName: "notificationEmptyState"
                // Centre on the visible list, not its (possibly empty) content item.
                parent: list
                anchors.centerIn: parent
                width: Math.min(parent.width - 32, 280)
                readonly property bool shown: list.count === 0
                visible: opacity > 0.01
                opacity: shown ? 1 : 0
                scale: shown ? 1 : 0.97
                Behavior on opacity { NumberAnimation { duration: UiPreferences.reducedMotion ? 0 : root.theme.motionPanel; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: UiPreferences.reducedMotion ? 0 : root.theme.motionPanel; easing.type: Easing.OutCubic } }
                spacing: root.theme.spaceSmall
                Item {
                    visible: list.height >= 196
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 168; height: 88
                    layer.enabled: NovaColors.onyx
                    layer.effect: MultiEffect { saturation: -1 }
                    Image {
                        anchors.fill: parent
                        source: "../icons/nova-orbit.svg"
                        sourceSize: Qt.size(336, 176)
                    }
                    Image {
                        anchors.centerIn: parent
                        source: "../AuroraMarkBar.svg"
                        width: 34; height: 34
                        sourceSize: Qt.size(68, 68)
                    }
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: "You're all caught up"
                    wrapMode: Text.WordWrap
                    color: root.theme.text
                    font.family: UiPreferences.fontFamily
                    font.pixelSize: root.theme.typeBody
                    font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: list.height >= 100
                    text: AuroraControl.quietEnabled || AuroraControl.dndEnabled
                        ? "Do Not Disturb is on. New notifications will wait here quietly."
                        : "New notifications will appear here."
                    color: root.theme.subtext0
                    font.family: UiPreferences.fontFamily
                    font.pixelSize: root.theme.typeDetail
                    lineHeight: UiPreferences.lineHeight
                }
            }
        }
        Rectangle {
            objectName:"notificationUndoBar";Layout.fillWidth:true;implicitHeight:44;visible:root.undoRows.length>0;radius:root.theme.radiusControl;color:root.theme.selection
            RowLayout {anchors.fill:parent;anchors.leftMargin:12;anchors.rightMargin:4
                Text {Layout.fillWidth:true;text:root.undoLabel;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
                PanelButton {objectName:"notificationUndo";label:"Undo";accented:true;accentColor:root.theme.blue;implicitHeight:36;onClicked:root.undoClear()}
            }
        }
    }
}
