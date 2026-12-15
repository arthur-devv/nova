import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"
Panel {
 id:root
    activityPending: root.busy
    readonly property bool busy:request.busy
 title:"Reading & comfort";headerIcon:"reading"
 property real textScale:UiPreferences.textScale
 property string fontChoice:UiPreferences.fontFamily
 property bool spaced:UiPreferences.readingSpace
 property bool colors:UiPreferences.colorfulControls
 property bool motion:UiPreferences.reducedMotion
 property bool moreTime:UiPreferences.extraReadingTime
 property string savedMessage:""
 readonly property bool dirty:textScale!==UiPreferences.textScale||fontChoice!==UiPreferences.fontFamily||spaced!==UiPreferences.readingSpace||colors!==UiPreferences.colorfulControls||motion!==UiPreferences.reducedMotion||moreTime!==UiPreferences.extraReadingTime
 function payload(){return {textScale:textScale,fontFamily:fontChoice,readingSpace:spaced,colorfulControls:colors,reducedMotion:motion,extraReadingTime:moreTime};}
 function reset(){textScale=UiPreferences.textScale;fontChoice=UiPreferences.fontFamily;spaced=UiPreferences.readingSpace;colors=UiPreferences.colorfulControls;motion=UiPreferences.reducedMotion;moreTime=UiPreferences.extraReadingTime;savedMessage="";}
 function balanced(){textScale=1.12;fontChoice="Inter";spaced=true;colors=true;motion=true;moreTime=true;savedMessage="";}
 AuroraRequest {id:request;script:"aurora-reading.py";onCompleted:d=>{if(!d.error&&d.message)root.savedMessage=d.message;}}
 ScrollView {
  id:scroll;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.bottom:footer.top;anchors.bottomMargin:16;contentWidth:availableWidth-12;clip:true;ScrollBar.vertical:MenuScrollBar{}
  ColumnLayout {
   width:scroll.contentWidth;spacing:20
   Text {Layout.fillWidth:true;text:"Make the desktop comfortable to read and use.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
   SectionLabel {text:"Reading"}
   GridLayout {
    Layout.fillWidth:true;columns:width>=780?2:1;columnSpacing:24;rowSpacing:20
    ColumnLayout {Layout.fillWidth:true;Layout.preferredWidth:1;Layout.alignment:Qt.AlignTop;spacing:16
     Text {text:"Text size";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;font.weight:Font.Medium}
     RowLayout {Layout.fillWidth:true;spacing:8
      Repeater {model:[{label:"Standard",value:1},{label:"Larger",value:1.12},{label:"Largest",value:1.25}]
       PanelButton {required property var modelData;objectName:"reading-size-"+modelData.label;Layout.fillWidth:true;Layout.preferredWidth:1;label:modelData.label;selected:root.textScale===modelData.value;onClicked:root.textScale=modelData.value}
      }
     }
     RowLayout {Layout.fillWidth:true;spacing:8
      Text {text:"Font";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
      PanelButton {objectName:"reading-font-Inter";label:"Inter";selected:root.fontChoice==="Inter";onClicked:root.fontChoice="Inter"}
      PanelButton {objectName:"reading-font-Noto";label:"Noto Sans";selected:root.fontChoice==="Noto Sans";onClicked:root.fontChoice="Noto Sans"}
      Item {Layout.fillWidth:true}
     }
     PreferenceToggle {objectName:"reading-spacing";Layout.fillWidth:true;title:"More reading space";description:"Space between letters, words and lines.";iconName:"reading";checked:root.spaced;onToggled:v=>root.spaced=v}
    }
    Rectangle {
     Layout.fillWidth:true;Layout.preferredWidth:1;Layout.fillHeight:true;implicitHeight:sample.implicitHeight+40;radius:root.theme.radiusCard;color:root.theme.surface0;border.width:1;border.color:root.theme.outline
     ColumnLayout {id:sample;x:20;y:20;width:parent.width-40;spacing:14
      Text {text:"Reading preview";color:root.theme.subtext0;font.family:root.fontChoice;font.pixelSize:Math.round(13*root.textScale)}
      Text {Layout.fillWidth:true;text:"Your next appointment";wrapMode:Text.WordWrap;color:root.theme.text;font.family:root.fontChoice;font.pixelSize:Math.round(22*root.textScale);font.weight:Font.DemiBold;font.letterSpacing:root.spaced?0.3:0}
      Text {Layout.fillWidth:true;text:"Today at 14:30. Select an event to see its details.";wrapMode:Text.WordWrap;lineHeight:root.spaced?1.45:1.2;color:root.theme.text;font.family:root.fontChoice;font.pixelSize:Math.round(15*root.textScale);font.letterSpacing:root.spaced?0.3:0;font.wordSpacing:root.spaced?1.2:0}
      Text {Layout.fillWidth:true;text:"I l 1   O 0   b d p q";color:root.theme.subtext0;font.family:root.fontChoice;font.pixelSize:Math.round(15*root.textScale);font.letterSpacing:root.spaced?0.3:0}
     }
    }
   }
   SectionLabel {text:"Comfort"}
   GridLayout {Layout.fillWidth:true;columns:width>=780?2:1;columnSpacing:12;rowSpacing:12
    PreferenceToggle {objectName:"reading-colors";Layout.fillWidth:true;Layout.preferredWidth:1;Layout.fillHeight:true;title:"Colour-coded controls";description:"Consistent colours. Clear state labels.";iconName:"appearance";checked:root.colors;onToggled:v=>root.colors=v}
    PreferenceToggle {objectName:"reading-motion";Layout.fillWidth:true;Layout.preferredWidth:1;Layout.fillHeight:true;title:"Still menus";description:"No menu or control animations.";iconName:"quiet";checked:root.motion;onToggled:v=>root.motion=v}
    PreferenceToggle {objectName:"reading-time";Layout.fillWidth:true;Layout.preferredWidth:1;Layout.columnSpan:parent.columns;title:"More time to read messages";description:"Keep confirmation messages visible for 12 seconds.";iconName:"clock";checked:root.moreTime;onToggled:v=>root.moreTime=v}
   }
   Text {Layout.fillWidth:true;text:"These choices apply to Nova panels and the top bar. Individual apps keep their own text and accessibility settings.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
  }
 }
 ColumnLayout {id:footer;anchors.left:parent.left;anchors.right:parent.right;anchors.bottom:parent.bottom;spacing:12
  Rectangle {Layout.fillWidth:true;implicitHeight:1;color:root.theme.outline}
  Text {Layout.fillWidth:true;text:request.error|| (request.busy?"Saving…":root.dirty?"Preview only. Select Save to change the desktop.":root.savedMessage||"Your choices are saved.");wrapMode:Text.WordWrap;color:request.error?root.theme.red:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail;Accessible.role:Accessible.StaticText}
  RowLayout {Layout.fillWidth:true;spacing:8
   PanelButton {objectName:"reading-balanced";label:"Balanced preset";quiet:true;onClicked:root.balanced()}
   PanelButton {label:"Do Not Disturb";quiet:true;onClicked:root.open("quietmode")}
   Item {Layout.fillWidth:true}
   PanelButton {objectName:"reading-reset";label:"Cancel changes";quiet:true;enabled:root.dirty&&!request.busy;onClicked:root.reset()}
   PanelButton {objectName:"reading-save";label:"Save";accented:true;enabled:root.dirty&&!request.busy;onClicked:request.run("apply",[JSON.stringify(root.payload())])}
  }
 }
}
