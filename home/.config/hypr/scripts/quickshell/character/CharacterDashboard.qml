import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../" as Shell
import "../premium" as Premium
Rectangle {
 id:root;color:Shell.UiPreferences.highContrast || Shell.NovaColors.onyx ?theme.base:"#14171c"
 readonly property color cardColor:Shell.UiPreferences.highContrast || Shell.NovaColors.onyx ?theme.surface0:"#272b33"
 Shell.MenuTheme {id:theme}
 property string page:"Overview"
 property string selectedAttribute:""
 property string selectedSkill:""
 property var editing:null
 property var questEditing:null
 readonly property var st:Shell.CharacterStore.state
 readonly property var prefs:st.preferences
 readonly property var filteredHistory:st.events.filter(e=>(!selectedSkill || e.skill===selectedSkill) && (!selectedAttribute || st.skills.some(s=>s.id===e.skill&&s.attribute===selectedAttribute)))
 function logActivity(){editing=null;page="Activity";Qt.callLater(()=>{if(pageLoader.item && pageLoader.item.newActivity)pageLoader.item.newActivity()});}
 Shortcut {enabled:root.visible;sequence:"Ctrl+1";onActivated:root.page="Overview"}
 Shortcut {enabled:root.visible;sequence:"Ctrl+N";onActivated:root.logActivity()}
 Shortcut {enabled:root.visible;sequence:"Ctrl+,";onActivated:root.page="Preferences"}
 RowLayout {anchors.fill:parent;spacing:0
  Rectangle {Layout.preferredWidth:root.width<1000?180:210;Layout.fillHeight:true;Layout.minimumHeight:0;color:Shell.NovaColors.onyx?theme.mantle:"#1d2128"
   ScrollView {id:sidebar;objectName:"characterSidebar";anchors.fill:parent;anchors.margins:14;clip:true;contentWidth:availableWidth
    ScrollBar.vertical:Shell.MenuScrollBar {height:parent.height}
    ColumnLayout {width:sidebar.availableWidth;spacing:6
     NovaText {text:"NOVA";font.pixelSize:Shell.UiPreferences.fontSize(12);font.letterSpacing:3;color:theme.blue;Layout.topMargin:12}
     NovaText {text:"Character";heading:true;Layout.bottomMargin:24}
     Repeater {model:["Overview","Attributes","Skills","Quests","Achievements","Activity","Analytics"]
      Premium.PanelButton {required property string modelData;objectName:"characterNav"+modelData;Layout.fillWidth:true;label:modelData+(modelData==="Activity"&&root.st.pending?" · "+root.st.pending:"");selected:root.page===modelData;quiet:true;onClicked:{root.page=modelData;root.selectedAttribute="";root.selectedSkill="";}}
     }
     Rectangle {Layout.fillWidth:true;implicitHeight:1;color:theme.outline;Layout.topMargin:18;Layout.bottomMargin:12}
     Premium.PanelButton {Layout.fillWidth:true;label:"Preferences";selected:root.page==="Preferences";quiet:true;onClicked:root.page="Preferences"}
     Premium.PanelButton {Layout.fillWidth:true;label:root.prefs.detection?"Pause tracking":"Resume tracking";quiet:true;onClicked:Shell.CharacterStore.run("configure",{detection:!root.prefs.detection})}
     NovaText {Layout.fillWidth:true;Layout.topMargin:20;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(12);text:"Your progress, at your pace.\nNo streaks. No penalties."}
     Item {implicitHeight:20}
    }
   }
  }
  ColumnLayout {Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:0;Layout.minimumWidth:0;Layout.margins:root.width<1000?20:30;spacing:20
   RowLayout {Layout.fillWidth:true;spacing:16
    ColumnLayout {Layout.fillWidth:true;spacing:6
     NovaText {text:root.page;heading:true;font.pixelSize:28}
     NovaText {Layout.fillWidth:true;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(13);text:root.page==="Overview"?"Build a record of the things that matter to you.":root.page==="Activity"?"Review the outcome. You decide what counts.":root.page==="Preferences"?"Local tracking, privacy and your data.":"Small actions become lasting progress."}
    }
    Premium.PanelButton {visible:root.page!=="Preferences";label:"Log activity";accented:true;enabled:root.prefs.enabled;onClicked:root.logActivity()}
   }
   Rectangle {visible:Shell.CharacterStore.message!=="";Layout.fillWidth:true;implicitHeight:notice.implicitHeight+20;radius:10;color:Qt.alpha(Shell.CharacterStore.failed?theme.red:theme.blue,0.12)
    NovaText {id:notice;anchors.fill:parent;anchors.margins:10;text:Shell.CharacterStore.message;color:Shell.CharacterStore.failed?theme.red:theme.text}
   }
   NovaText {visible:!root.prefs.enabled;Layout.fillWidth:true;text:"Nova Character is disabled. Your progress is safely stored.";color:theme.yellow}
   Loader {id:pageLoader;objectName:"characterPage";Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:0;Layout.preferredHeight:0;Layout.minimumWidth:0;clip:true;sourceComponent:root.page==="Overview"?overview:root.page==="Attributes"||root.page==="Skills"?development:root.page==="Activity"?activity:root.page==="Quests"?quests:root.page==="Achievements"?achievements:root.page==="Analytics"?analytics:preferences}
  }
 }
 Component {id:overview
  ScrollView {id:scroll;objectName:"characterOverviewScroll";clip:true;contentWidth:availableWidth
   ScrollBar.vertical:Shell.MenuScrollBar {height:parent.height}
   ColumnLayout {width:scroll.availableWidth;spacing:24
    Rectangle {Layout.fillWidth:true;implicitHeight:identity.implicitHeight+40;radius:18;color:root.cardColor;border.width:1;border.color:Qt.alpha(theme.blue,0.24)
     ColumnLayout {id:identity;anchors{top:parent.top;left:parent.left;right:parent.right;margins:20} spacing:14
      RowLayout {Layout.fillWidth:true;spacing:20
       Button {objectName:"characterEditAvatar";Layout.preferredWidth:80;Layout.preferredHeight:80;hoverEnabled:true;Accessible.name:"Customise character avatar";onClicked:root.page="Preferences"
        contentItem:CharacterAvatar {avatar:root.st.character.avatar;size:80}
        background:Rectangle {radius:26;color:"transparent";border.width:parent.visualFocus?2:0;border.color:theme.blue}
       }
       ColumnLayout {Layout.fillWidth:true;spacing:5
        NovaText {text:root.st.character.name;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(15)}
        NovaText {Layout.fillWidth:true;text:root.st.character.title;heading:true;font.pixelSize:30}
        NovaText {text:"Level "+root.st.character.level;color:theme.blue;font.pixelSize:Shell.UiPreferences.fontSize(17);font.weight:Font.DemiBold}
       }
       Premium.PanelButton {visible:scroll.width>680;label:"Edit profile";quiet:true;onClicked:root.page="Preferences"}
      }
      RowLayout {Layout.fillWidth:true
       NovaText {Layout.fillWidth:true;text:root.st.character.required?"Progress to level "+(root.st.character.level+1):"Maximum level";font.weight:Font.DemiBold}
       NovaText {text:root.st.character.current+" / "+root.st.character.required+" XP";color:theme.blue;font.pixelSize:Shell.UiPreferences.fontSize(14)}
      }
      Rectangle {Layout.fillWidth:true;implicitHeight:12;radius:6;color:theme.surface1
       Rectangle {height:parent.height;width:parent.width*root.st.character.fraction;radius:6;color:theme.blue}
      }
      Rectangle {Layout.fillWidth:true;implicitHeight:1;color:theme.outline}
      RowLayout {Layout.fillWidth:true;spacing:12
       Image {source:"assets/mind.svg";Layout.preferredWidth:22;Layout.preferredHeight:22}
       ColumnLayout {Layout.fillWidth:true;spacing:4
        NovaText {text:"NEXT MILESTONE";font.pixelSize:Shell.UiPreferences.fontSize(11);font.letterSpacing:1.5;color:theme.blue}
        NovaText {Layout.fillWidth:true;font.pixelSize:Shell.UiPreferences.fontSize(14);text:{let a=root.st.achievements.find(a=>!a.unlocked);return a?a.name+" · "+a.description:"Every milestone unlocked. Keep building."}}
       }
      }
     }
    }
    RowLayout {Layout.fillWidth:true
     NovaText {Layout.fillWidth:true;text:"Six ways to grow";heading:true;font.pixelSize:Shell.UiPreferences.fontSize(21)}
     NovaText {muted:true;text:"Choose an attribute to explore";font.pixelSize:Shell.UiPreferences.fontSize(12);visible:scroll.width>650}
    }
    GridLayout {Layout.fillWidth:true;columns:width<580?1:width<900?2:3;uniformCellWidths:true;columnSpacing:16;rowSpacing:16
     Repeater {model:root.st.attributes;ProgressCard {required property var modelData;objectName:"attribute-"+modelData.id;entry:modelData;Layout.fillWidth:true;interactive:true;onSelected:{root.selectedAttribute=modelData.id;root.page="Attributes";}}}
    }
    Rectangle {Layout.fillWidth:true;implicitHeight:weekly.implicitHeight+40;radius:theme.radiusCard;color:root.cardColor
     ColumnLayout {id:weekly;anchors{left:parent.left;right:parent.right;top:parent.top;margins:20} spacing:12
      NovaText {heading:true;text:"This week";font.pixelSize:Shell.UiPreferences.fontSize(20)}
      NovaText {muted:true;text:root.st.budget.weekly+" / 300 repeatable XP · "+root.st.budget.daily+" / 60 today";font.pixelSize:Shell.UiPreferences.fontSize(14)}
      Rectangle {Layout.fillWidth:true;implicitHeight:7;radius:4;color:theme.surface1;Rectangle {height:parent.height;width:parent.width*Math.min(1,root.st.budget.weekly/300);radius:4;color:theme.blue}}
      NovaText {muted:true;font.pixelSize:Shell.UiPreferences.fontSize(12);text:"A ceiling, never a target. Milestones are separate."}
     }
    }
    NovaText {text:"Recent activity";heading:true;font.pixelSize:Shell.UiPreferences.fontSize(21)}
    NovaText {visible:root.st.activities.length===0;Layout.fillWidth:true;muted:true;text:"Your story starts here. Log something meaningful, or review a suggested activity."}
    Repeater {model:root.st.activities.slice(0,5);NovaText {required property var modelData;Layout.fillWidth:true;text:modelData.title+" · "+modelData.status+" · "+modelData.xp+" XP"}}
    Item {objectName:"characterOverviewEnd";implicitHeight:24;Layout.fillWidth:true}
   }
  }
 }
 Component {id:development
  ScrollView {id:dev;clip:true;contentWidth:availableWidth
   ScrollBar.vertical:Shell.MenuScrollBar {height:parent.height}
   ColumnLayout {width:dev.availableWidth;spacing:16
    NovaText {visible:!!root.selectedAttribute||!!root.selectedSkill;heading:true;text:root.selectedSkill?Shell.CharacterStore.skillName(root.selectedSkill):root.selectedAttribute?root.st.attributes.find(a=>a.id===root.selectedAttribute).name:""}
    Premium.PanelButton {visible:!!root.selectedAttribute||!!root.selectedSkill;label:"Show all";onClicked:{root.selectedAttribute="";root.selectedSkill="";}}
    ProgressCard {visible:!!root.selectedAttribute&&!root.selectedSkill;Layout.fillWidth:true;entry:root.st.attributes.find(a=>a.id===root.selectedAttribute)||{id:"mind",name:"Mind",level:1,current:0,required:80,fraction:0};interactive:false}
    NovaText {visible:!!root.selectedAttribute&&!root.selectedSkill;heading:true;text:"Skills in this attribute";font.pixelSize:Shell.UiPreferences.fontSize(20)}
    GridLayout {Layout.fillWidth:true;columns:width<700?1:2;uniformCellWidths:true;columnSpacing:12;rowSpacing:12
     Repeater {model:root.page==="Attributes"&&!root.selectedAttribute?root.st.attributes:root.st.skills.filter(s=>(!root.selectedAttribute||s.attribute===root.selectedAttribute)&&(!root.selectedSkill||s.id===root.selectedSkill))
      ProgressCard {required property var modelData;entry:modelData;Layout.fillWidth:true;interactive:true;onSelected:{if(root.page==="Attributes"&&!root.selectedAttribute)root.selectedAttribute=modelData.id;else root.selectedSkill=modelData.id;}}
     }
    }
    NovaText {visible:!!root.selectedAttribute||!!root.selectedSkill;text:"Progress history";heading:true}
    NovaText {visible:(!!root.selectedAttribute||!!root.selectedSkill)&&root.filteredHistory.length===0;text:"No XP recorded yet. Every skill begins at level 1.";muted:true}
    Repeater {model:root.selectedAttribute||root.selectedSkill?root.filteredHistory:[];NovaText {required property var modelData;Layout.fillWidth:true;text:Shell.CharacterStore.stamp(modelData.created)+" · "+modelData.title+" · "+(modelData.delta>0?"+":"")+modelData.delta+" XP"}}
   }
  }
 }
 Component {id:activity
  ScrollView {id:act;clip:true;contentWidth:availableWidth
   ScrollBar.vertical:Shell.MenuScrollBar {height:parent.height}
   property bool form:false
   function newActivity(){root.editing=null;titleField.text="";unitField.text="";outcome.text="";confirm.checked=false;form=true;titleField.forceActiveFocus();}
   ColumnLayout {width:act.availableWidth;spacing:14
    NovaText {text:"Pending review · "+root.st.pending;heading:true}
    NovaText {visible:!root.st.pending;text:"Nothing waiting for approval.";muted:true}
    Repeater {model:root.st.activities.filter(a=>a.status==="pending")
     Rectangle {required property var modelData;Layout.fillWidth:true;implicitHeight:pendingBody.implicitHeight+28;radius:14;color:root.cardColor
      ColumnLayout {id:pendingBody;anchors{left:parent.left;right:parent.right;top:parent.top;margins:14} spacing:8
       NovaText {Layout.fillWidth:true;text:modelData.title;font.weight:Font.DemiBold}
       NovaText {Layout.fillWidth:true;muted:true;text:Shell.CharacterStore.skillName(modelData.skill)+" · "+modelData.xp+" XP · "+modelData.source+(modelData.milestone?" · Milestone":"")}
       NovaText {visible:!!modelData.evidence;Layout.fillWidth:true;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(12);text:modelData.evidence}
       RowLayout {
        Premium.PanelButton {label:"Review / edit";enabled:!Shell.CharacterStore.busy;onClicked:{root.editing=modelData;titleField.text=modelData.title;unitField.text=modelData.unit;outcome.text=modelData.note;skill.currentIndex=root.st.skills.findIndex(s=>s.id===modelData.skill);reward.currentIndex=[5,10,20,30,50,100].indexOf(modelData.xp);confirm.checked=false;act.form=true;act.contentItem.contentY=0;}}
        Premium.PanelButton {label:"Dismiss";quiet:true;enabled:!Shell.CharacterStore.busy;onClicked:Shell.CharacterStore.run("dismiss",{sid:modelData.suggestion_id})}
       }
      }
     }
    }
    Rectangle {visible:act.form;Layout.fillWidth:true;implicitHeight:formBody.implicitHeight+32;radius:14;color:root.cardColor
     ColumnLayout {id:formBody;anchors{left:parent.left;right:parent.right;top:parent.top;margins:16} spacing:10
      NovaText {text:root.editing?"Review meaningful work":"Log an activity";heading:true}
      NovaText {text:"Activity"}
      Shell.AuroraTextField {id:titleField;Layout.fillWidth:true;placeholderText:"What did you complete?";Accessible.name:"Activity title"}
      NovaText {visible:!root.editing;text:"Work item reference"}
      Shell.AuroraTextField {id:unitField;visible:!root.editing;Layout.fillWidth:true;placeholderText:"One stable reference, e.g. chapter-3-summary";Accessible.name:"Work item reference"}
      NovaText {visible:!root.editing;Layout.fillWidth:true;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(12);text:"Use the same reference for the same work across quests and integrations. Do not split one activity into several rewards."}
      RowLayout {Layout.fillWidth:true
       Shell.AuroraComboBox {id:skill;Layout.fillWidth:true;model:root.st.skills;textRole:"name";Accessible.name:"Primary skill"}
       Shell.AuroraComboBox {id:reward;Layout.preferredWidth:210;model:["Micro task · 5 XP","Standard task · 10 XP","Focused session · 20 XP","Difficult challenge · 30 XP","Milestone · 50 XP","Major achievement · 100 XP"];currentIndex:1;displayText:["5 XP · Micro task","10 XP · Standard","20 XP · Focused","30 XP · Challenge","50 XP · Milestone","100 XP · Achievement"][currentIndex];Accessible.name:"XP reward"}
      }
      NovaText {text:"Meaningful outcome"}
      Shell.AuroraTextField {id:outcome;Layout.fillWidth:true;placeholderText:"Describe the result, without private details";Accessible.name:"Meaningful outcome"}
      NovaText {visible:reward.currentIndex>=4;Layout.fillWidth:true;color:theme.yellow;text:"Milestone rewards are exempt from caps. Reserve these for a distinct, significant accomplishment."}
      CheckBox {id:confirm;visible:!!root.editing;text:"I confirm meaningful work was completed";palette.windowText:theme.text;Accessible.name:text}
      RowLayout {
       Premium.PanelButton {label:root.editing?"Save edits":"Save suggestion";accented:!root.editing;enabled:!Shell.CharacterStore.busy;onClicked:{let xp=[5,10,20,30,50,100][reward.currentIndex];if(root.editing)Shell.CharacterStore.run("edit",{sid:root.editing.suggestion_id,title:titleField.text,skill:root.st.skills[skill.currentIndex].id,xp:xp,note:outcome.text});else Shell.CharacterStore.run("suggest",{title:titleField.text,skill:root.st.skills[skill.currentIndex].id,xp:xp,milestone:xp>=50,unit:unitField.text,evidence:outcome.text});}}
       Premium.PanelButton {visible:!!root.editing;label:"Approve "+(root.editing?root.editing.xp:0)+" XP";accented:true;enabled:confirm.checked&&!Shell.CharacterStore.busy&&root.editing&&titleField.text===root.editing.title&&root.st.skills[skill.currentIndex].id===root.editing.skill&&[5,10,20,30,50,100][reward.currentIndex]===root.editing.xp;onClicked:Shell.CharacterStore.run("approve",{sid:root.editing.suggestion_id,note:outcome.text,confirmed:true})}
       Premium.PanelButton {label:"Cancel";quiet:true;onClicked:act.form=false}
      }
      NovaText {visible:!!root.editing;Layout.fillWidth:true;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(12);text:"Save any changed title, skill or reward before approving."}
     }
    }
    Connections {target:Shell.CharacterStore;function onSucceeded(action){if(action==="approve"||action==="suggest")act.form=false;if(action==="edit") {act.form=false;root.editing=null;}}}
    NovaText {text:"Activity history";heading:true}
    Repeater {model:root.st.activities.filter(a=>a.status!=="pending");RowLayout {required property var modelData;Layout.fillWidth:true
     NovaText {Layout.fillWidth:true;text:Shell.CharacterStore.stamp(modelData.occurred)+" · "+modelData.title+" · "+modelData.status;muted:true}
     Premium.PanelButton {visible:modelData.status==="dismissed";label:"Review again";quiet:true;enabled:!Shell.CharacterStore.busy;onClicked:Shell.CharacterStore.run("reopen",{sid:modelData.suggestion_id})}
    }}
    NovaText {text:"XP ledger & corrections";heading:true}
    NovaText {Layout.fillWidth:true;muted:true;text:"Corrections preserve the original award. Achievements remain as historical milestones; corrections do not reopen cap headroom."}
    Repeater {model:root.st.events
     ColumnLayout {required property var modelData;Layout.fillWidth:true;spacing:6
      NovaText {Layout.fillWidth:true;text:Shell.CharacterStore.stamp(modelData.created)+" · "+modelData.title+" · "+(modelData.delta>0?"+":"")+modelData.delta+" XP"+(modelData.correction_of?" · correction":"")}
      NovaText {Layout.fillWidth:true;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(12);text:modelData.reason}
      RowLayout {visible:!modelData.correction_of;Layout.fillWidth:true
       Shell.AuroraTextField {id:correctAmount;Layout.preferredWidth:100;placeholderText:"New XP";validator:IntValidator {bottom:0;top:modelData.delta} Accessible.name:"Corrected total XP"}
       Shell.AuroraTextField {id:correctReason;Layout.fillWidth:true;placeholderText:"Reason for correction";Accessible.name:placeholderText}
       Premium.PanelButton {label:"Correct";enabled:correctAmount.text!==""&&correctReason.text.trim().length>0&&!Shell.CharacterStore.busy;onClicked:Shell.CharacterStore.run("correct",{eid:modelData.id,new_xp:Number(correctAmount.text),reason:correctReason.text})}
      }
     }
    }
   }
  }
 }
 Component {id:quests
  ScrollView {id:questView;clip:true;contentWidth:availableWidth
   ScrollBar.vertical:Shell.MenuScrollBar {height:parent.height}
   property bool form:false
   ColumnLayout {width:questView.availableWidth;spacing:14
    RowLayout {Layout.fillWidth:true;NovaText {Layout.fillWidth:true;muted:true;text:"Daily, weekly and long-term objectives. Missing one never costs XP."}
     Premium.PanelButton {label:"Create quest";onClicked:{root.questEditing=null;qt.text="";qd.text="";questView.form=true;}}
    }
    Rectangle {visible:questView.form;Layout.fillWidth:true;implicitHeight:qform.implicitHeight+32;radius:14;color:root.cardColor
     ColumnLayout {id:qform;anchors{left:parent.left;right:parent.right;top:parent.top;margins:16} spacing:10
      NovaText {heading:true;text:root.questEditing?"Edit quest":"New quest"}
      Shell.AuroraTextField {id:qt;Layout.fillWidth:true;placeholderText:"A clear, meaningful objective";Accessible.name:"Quest title"}
      RowLayout {Layout.fillWidth:true
       Shell.AuroraComboBox {id:qs;Layout.fillWidth:true;model:root.st.skills;textRole:"name";Accessible.name:"Quest skill"}
       Shell.AuroraComboBox {id:qc;model:["daily","weekly","long-term"];Accessible.name:"Quest cadence"}
       Shell.AuroraComboBox {id:qx;model:[5,10,20,30,50,100];Accessible.name:"Quest XP";currentIndex:1}
      }
      Shell.AuroraTextField {id:qd;Layout.fillWidth:true;placeholderText:"Optional due date · YYYY-MM-DD";Accessible.name:"Quest due date"}
      RowLayout {
       Premium.PanelButton {label:"Save quest";accented:true;enabled:!Shell.CharacterStore.busy;onClicked:Shell.CharacterStore.run("quest",{id:root.questEditing?root.questEditing.id:null,title:qt.text,skill:root.st.skills[qs.currentIndex].id,xp:[5,10,20,30,50,100][qx.currentIndex],cadence:qc.currentText,due:qd.text})}
       Premium.PanelButton {label:"Cancel";onClicked:questView.form=false}
      }
     }
    }
    Connections {target:Shell.CharacterStore;function onSucceeded(action){if(action==="quest")questView.form=false;}}
    Repeater {model:["daily","weekly","long-term"]
     ColumnLayout {required property string modelData;Layout.fillWidth:true;spacing:10
      NovaText {heading:true;text:parent.modelData==="daily"?"Daily quests":parent.modelData==="weekly"?"Weekly quests":"Long-term objectives"}
      Repeater {model:root.st.quests.filter(q=>q.cadence===modelData&&!q.archived)
       Rectangle {required property var modelData;Layout.fillWidth:true;implicitHeight:qbody.implicitHeight+28;radius:14;color:root.cardColor
        ColumnLayout {id:qbody;anchors{left:parent.left;right:parent.right;top:parent.top;margins:14} spacing:8
         NovaText {Layout.fillWidth:true;text:modelData.title;font.weight:Font.DemiBold}
         NovaText {muted:true;Layout.fillWidth:true;text:Shell.CharacterStore.skillName(modelData.skill)+" · "+modelData.xp+" XP · "+(modelData.status==="approved"?"Completed":modelData.status)+(modelData.due?" · Due "+modelData.due:"")}
         RowLayout {
          Premium.PanelButton {label:modelData.status==="pending"?"Review in Activity":modelData.status==="dismissed"?"Review again":"Mark complete";enabled:(modelData.status==="open"||modelData.status==="pending"||modelData.status==="dismissed")&&!Shell.CharacterStore.busy;onClicked: {if(modelData.status==="pending")root.page="Activity";else Shell.CharacterStore.run("complete-quest",{qid:modelData.id});}}
          Premium.PanelButton {label:"Edit";quiet:true;onClicked:{root.questEditing=modelData;qt.text=modelData.title;qd.text=modelData.due;qs.currentIndex=root.st.skills.findIndex(s=>s.id===modelData.skill);qc.currentIndex=["daily","weekly","long-term"].indexOf(modelData.cadence);qx.currentIndex=[5,10,20,30,50,100].indexOf(modelData.xp);questView.form=true;}}
          Premium.PanelButton {label:"Archive";quiet:true;enabled:!Shell.CharacterStore.busy;onClicked:Shell.CharacterStore.run("archive-quest",{qid:modelData.id})}
         }
        }
       }
      }
     }
    }
    NovaText {visible:root.st.quests.length===0;Layout.fillWidth:true;muted:true;text:"Create a quest that fits your life. It can be small."}
    NovaText {heading:true;text:"Completed quest history"}
    Repeater {model:root.st.activities.filter(a=>a.quest_id&&a.status==="approved");NovaText {required property var modelData;Layout.fillWidth:true;muted:true;text:modelData.title+" · "+modelData.day}}
   }
  }
 }
 Component {id:achievements
  ScrollView {id:av;clip:true;contentWidth:availableWidth
   ScrollBar.vertical:Shell.MenuScrollBar {height:parent.height}
   ColumnLayout {width:av.availableWidth;spacing:12
    NovaText {Layout.fillWidth:true;muted:true;text:"Milestones recognise your journey. Unlocking one never creates a second XP award."}
    Repeater {model:root.st.achievements
     Rectangle {required property var modelData;Layout.fillWidth:true;implicitHeight:abody.implicitHeight+32;radius:14;color:root.cardColor
      ColumnLayout {id:abody;anchors{left:parent.left;right:parent.right;top:parent.top;margins:16} spacing:6
       NovaText {text:(modelData.unlocked?"✓  ":"○  ")+modelData.name;heading:true;color:modelData.unlocked?theme.yellow:theme.text}
       NovaText {Layout.fillWidth:true;muted:true;text:modelData.description}
       NovaText {muted:true;font.pixelSize:Shell.UiPreferences.fontSize(12);text:modelData.unlocked?"Unlocked "+Shell.CharacterStore.stamp(modelData.unlocked):"Still ahead — no deadline"}
      }
     }
    }
   }
  }
 }
 Component {id:analytics
  ScrollView {id:an;clip:true;contentWidth:availableWidth
   ScrollBar.vertical:Shell.MenuScrollBar {height:parent.height}
   ColumnLayout {width:an.availableWidth;spacing:16
    NovaText {heading:true;text:"XP over time"}
    NovaText {visible:!root.st.daily.length;muted:true;text:"Your first approved activity will start your timeline."}
    Repeater {model:root.st.daily.slice(0,30).reverse()
     RowLayout {required property var modelData;Layout.fillWidth:true
      NovaText {Layout.preferredWidth:110;text:modelData.day;font.pixelSize:Shell.UiPreferences.fontSize(13)}
      Rectangle {Layout.fillWidth:true;implicitHeight:18;radius:4;color:root.cardColor;Rectangle {height:parent.height;width:parent.width*Math.abs(modelData.xp)/Math.max(60,...root.st.daily.map(d=>Math.abs(d.xp)));radius:4;color:modelData.xp<0?theme.red:theme.blue}}
      NovaText {Layout.preferredWidth:60;text:modelData.xp+" XP";font.pixelSize:Shell.UiPreferences.fontSize(13)}
     }
    }
    NovaText {heading:true;text:"Weekly progress"}
    Repeater {model:root.st.weekly || [];NovaText {required property var modelData;text:"Week of "+modelData.week+" · "+modelData.xp+" net XP"}}
    NovaText {heading:true;text:"Monthly progress"}
    Repeater {model:root.st.monthly;NovaText {required property var modelData;text:modelData.month+" · "+modelData.xp+" net XP"}}
    NovaText {heading:true;text:"Character level timeline"}
    Repeater {model:{let xp=0;return (root.st.timeline || []).map(d=>{xp+=d.xp;let level=1;while(level<100&&xp>=100*level+10*level*(level-1)/2)level++;return {day:d.day,level:level,xp:xp}})} NovaText {required property var modelData;text:modelData.day+" · Level "+modelData.level+" · "+modelData.xp+" XP";muted:true}}
    NovaText {heading:true;text:"Attribute development"}
    GridLayout {Layout.fillWidth:true;columns:width<650?1:2;uniformCellWidths:true;columnSpacing:12;rowSpacing:12
     Repeater {model:root.st.attributes;ProgressCard {required property var modelData;entry:modelData;Layout.fillWidth:true}}
    }
    NovaText {heading:true;text:"Skill development"}
    Repeater {model:root.st.skills;NovaText {required property var modelData;Layout.fillWidth:true;text:modelData.name+" · Level "+modelData.level+" · "+modelData.xp+" XP";muted:true}}
   }
  }
 }
 Component {id:preferences;CharacterPreferences {showFeedback:false}}
}
