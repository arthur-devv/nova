import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import Quickshell
import QtQuick.Layouts
import "../"
Panel {
    id:root
    activityPending: root.busy
    readonly property bool busy:appearanceRequest.busy
    title:"Appearance";headerIcon:"appearance";accentColor:theme.blue
    property string density:UiPreferences.density
    property bool calendar:UiPreferences.showCalendar
    property bool media:UiPreferences.showMedia
    property bool tray:UiPreferences.showTray
    property bool date:UiPreferences.showDate
    property bool motion:UiPreferences.reducedMotion
    property bool contrast:UiPreferences.highContrast
    property string chosenAccent:String(theme.blue)
    property string wallpaper:""
    property int rounding:6
    property int borderWidth:1
    property var appearanceState:({})
    property var wallpaperChoices:[]
    property var accentChoices:[]
    function loadAppearance(d){appearanceState=d;chosenAccent=d.accent||String(theme.blue);wallpaper=d.wallpaper||"";rounding=d.rounding===undefined?6:d.rounding;borderWidth=d.borderWidth||1;wallpaperChoices=d.wallpapers||[];accentChoices=d.presets||[];}
    AuroraRequest{id:appearanceRequest;script:"aurora-appearance.py";onCompleted:d=>{if(d.error)return;root.loadAppearance(d);if(d.message)AuroraFeedback.show(d.message);}}
    Component.onCompleted:appearanceRequest.run("state")
    FileDialog{id:wallpaperFile;title:"Preview a wallpaper";nameFilters:["Images (*.png *.jpg *.jpeg *.webp)"];onAccepted:root.wallpaper=decodeURIComponent(selectedFile.toString().replace(/^file:\/\//,""))}
    readonly property bool dirty:density!==UiPreferences.density || calendar!==UiPreferences.showCalendar || media!==UiPreferences.showMedia || tray!==UiPreferences.showTray || date!==UiPreferences.showDate || motion!==UiPreferences.reducedMotion || contrast!==UiPreferences.highContrast || chosenAccent!==(appearanceState.accent||String(theme.blue)) || wallpaper!==(appearanceState.wallpaper||"") || rounding!==(appearanceState.rounding===undefined?6:appearanceState.rounding) || borderWidth!==(appearanceState.borderWidth||1)
    readonly property real previewFactor:density==="compact"?0.9:density==="large"?1.15:1
    function reset() {density=UiPreferences.density;calendar=UiPreferences.showCalendar;media=UiPreferences.showMedia;tray=UiPreferences.showTray;date=UiPreferences.showDate;motion=UiPreferences.reducedMotion;contrast=UiPreferences.highContrast;loadAppearance(appearanceState);}
    ScrollView {
        id:scroll;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.bottom:footer.top;anchors.bottomMargin:16;contentWidth:availableWidth-12;clip:true
        ScrollBar.vertical:MenuScrollBar {}
        ColumnLayout {
            width:scroll.contentWidth;spacing:16
            NavigationRow {Layout.fillWidth:true;title:"Nova wallpapers";detail:"Charcoal, Orbit, Tide, Ember, Onyx and Midnight";iconName:"appearance";onClicked:root.open("wallpaper")}
            NavigationRow {Layout.fillWidth:true;title:"Reading & comfort";detail:"Text size, reading space and still menus";iconName:"reading";onClicked:root.open("settings","reading")}
            Text {text:"Interface size";font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(18);color:root.theme.text;font.weight:Font.DemiBold}
            RowLayout {
                Layout.fillWidth:true
                Repeater {model:["compact","comfortable","large"];PanelButton {required property string modelData;Layout.fillWidth:true;Layout.preferredWidth:1;label:modelData.charAt(0).toUpperCase()+modelData.slice(1);selected:root.density===modelData;onClicked:root.density=modelData}}
            }
            Text {Layout.fillWidth:true;text:"Preview your choices below. The desktop changes when you select Apply.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;color:root.theme.subtext0}
            Rectangle {
                Layout.fillWidth:true;implicitHeight:Math.ceil(260*root.previewFactor+36);radius:root.theme.radiusCard;color:root.contrast?"#090a0c":root.theme.mantle;border.width:1;border.color:root.theme.outline;clip:true
                Image {anchors.fill:parent;source:root.wallpaper?"file://"+root.wallpaper:"";fillMode:Image.PreserveAspectCrop;asynchronous:true}
                Rectangle{anchors.fill:parent;color:"#55000000"}
                Column {
                    x:18;y:18;width:(parent.width-36)/root.previewFactor;spacing:14;scale:root.previewFactor;transformOrigin:Item.TopLeft
                    Rectangle {width:parent.width;height:34;radius:7;color:root.theme.surface0
                        Row {anchors.left:parent.left;anchors.leftMargin:10;anchors.verticalCenter:parent.verticalCenter;spacing:8
                            Image {source:"../AuroraMarkBar.svg";width:24;height:24;sourceSize:Qt.size(48,48);fillMode:Image.PreserveAspectFit}
                            Repeater {model:3;Rectangle {width:25;height:24;radius:5;color:index===0?root.chosenAccent:root.theme.surface1;Text {anchors.centerIn:parent;text:index+1;color:index===0?root.theme.onAccent:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}}}
                            
                        }
                        Text {anchors.centerIn:parent;visible:root.calendar && parent.width>560;text:"Calendar";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
                        Text {anchors.right:parent.right;anchors.rightMargin:10;anchors.verticalCenter:parent.verticalCenter;text:(root.media?"♫  ":"")+(root.tray?"⌄  ":"")+"55%  ◉  "+(root.date?Qt.formatDateTime(new Date(),"ddd, d MMM")+"  ":"")+"21:30";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
                    }
                    Text {text:"Nova Desktop preview";font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(20);font.weight:Font.DemiBold;color:root.theme.text}
                    Rectangle {width:parent.width;height:86;radius:root.rounding;color:root.theme.surface0;border.width:root.borderWidth;border.color:root.chosenAccent;Text {anchors.left:parent.left;anchors.leftMargin:14;anchors.verticalCenter:parent.verticalCenter;text:"Readable cards, neutral surfaces";font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;color:root.theme.text}}
                    Rectangle {width:110;height:36;radius:6;color:root.chosenAccent;Text {anchors.centerIn:parent;text:"Accent";font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail;color:root.theme.onAccent}}
                }
            }
            Text{text:"Accent colour";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(18);font.weight:Font.DemiBold}
            RowLayout{Layout.fillWidth:true
                Repeater{model:root.accentChoices
                    PanelButton{required property var modelData;label:modelData.name;selected:root.chosenAccent===modelData.color;onClicked:root.chosenAccent=modelData.color}
                }
            }
            Text{text:"Wallpaper preview";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(18);font.weight:Font.DemiBold}
            GridLayout{Layout.fillWidth:true;columns:3;columnSpacing:8;rowSpacing:8
                Repeater{model:root.wallpaperChoices.slice(0,24)
                    Button{id:wallpaperButton;required property var modelData;Layout.fillWidth:true;Layout.preferredHeight:86;padding:4;hoverEnabled:true;focusPolicy:Qt.StrongFocus;Accessible.name:modelData.name;onClicked:root.wallpaper=modelData.path
                        background:Rectangle{radius:6;color:root.theme.surface0;border.width:wallpaperButton.visualFocus||root.wallpaper===wallpaperButton.modelData.path?2:1;border.color:wallpaperButton.visualFocus?root.theme.focusRing:root.wallpaper===wallpaperButton.modelData.path?root.chosenAccent:wallpaperButton.hovered?root.theme.hoverOutline:root.theme.outline}
                        contentItem:Image{source:"file://"+wallpaperButton.modelData.path;fillMode:Image.PreserveAspectCrop;asynchronous:true;sourceSize:Qt.size(240,140)}
                    }
                }
            }
            RowLayout{Layout.fillWidth:true
                Text{Layout.fillWidth:true;text:root.wallpaper?root.wallpaper.split('/').pop():"No wallpaper selected";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail;elide:Text.ElideRight}
                PanelButton{label:"Browse image…";onClicked:wallpaperFile.open()}
            }
            Text{text:"Window styling";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(18);font.weight:Font.DemiBold}
            RowLayout{Layout.fillWidth:true
                Text{text:"Corners · "+root.rounding;Layout.preferredWidth:110;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
                AuroraSlider{Layout.fillWidth:true;from:0;to:16;stepSize:1;value:root.rounding;onMoved:root.rounding=Math.round(value)}
                Text{text:"Border";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
                SpinBox{from:1;to:3;value:root.borderWidth;onValueModified:root.borderWidth=value}
            }
            Text {text:"Optional top-bar items";font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(18);color:root.theme.text;font.weight:Font.DemiBold}
            PreferenceToggle {Layout.fillWidth:true;title:"Calendar summary";description:"Your current event in the centre of the bar.";iconName:"calendar";checked:root.calendar;onToggled:value=>root.calendar=value}
            PreferenceToggle {Layout.fillWidth:true;title:"Now Playing";description:"Quick access to the music playing on your desktop.";iconName:"sound";checked:root.media;onToggled:value=>root.media=value}
            PreferenceToggle {Layout.fillWidth:true;title:"Background apps";description:"Keep application tray controls within reach.";iconName:"launcher";checked:root.tray;onToggled:value=>root.tray=value}
            PreferenceToggle {Layout.fillWidth:true;title:"Date beside the clock";description:"Show the weekday and date in the top bar.";iconName:"clock";checked:root.date;onToggled:value=>root.date=value}
            Text {text:"Comfort & accessibility";font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(18);color:root.theme.text;font.weight:Font.DemiBold}
            PreferenceToggle {Layout.fillWidth:true;title:"Reduce motion";description:"Keep menus and controls still when they change.";iconName:"quiet";checked:root.motion;onToggled:value=>root.motion=value}
            PreferenceToggle {Layout.fillWidth:true;title:"Higher contrast";description:"Stronger text and outlines on darker surfaces.";iconName:"appearance";checked:root.contrast;onToggled:value=>root.contrast=value}

            PanelButton {label:"Clear recent search actions";quiet:true;onClicked:AuroraControl.run("clear-recent",[])}
        }
    }
    ColumnLayout {
        id:footer;anchors.left:parent.left;anchors.right:parent.right;anchors.bottom:parent.bottom;spacing:10
        Rectangle {Layout.fillWidth:true;height:1;color:root.theme.outline}
        RowLayout {
            Layout.fillWidth:true;spacing:12
            Text {Layout.fillWidth:true;text:appearanceRequest.error|| (appearanceRequest.busy?"Applying appearance…":root.dirty?"Preview · changes not applied":"Your appearance is up to date");color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
            PanelButton {label:"Reset preview";quiet:true;enabled:root.dirty;onClicked:root.reset()}
            PanelButton {objectName:"applyAppearance";label:"Apply changes";accented:true;enabled:root.dirty&&!appearanceRequest.busy;onClicked:appearanceRequest.run("apply",[JSON.stringify({density:root.density,showCalendar:root.calendar,showMedia:root.media,showTray:root.tray,showDate:root.date,reducedMotion:root.motion,highContrast:root.contrast,accent:root.chosenAccent,wallpaper:root.wallpaper,rounding:root.rounding,borderWidth:root.borderWidth})])}
        }
    }

}
