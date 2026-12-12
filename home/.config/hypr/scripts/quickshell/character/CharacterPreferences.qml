import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import "../" as Shell
import "../premium" as Premium
ScrollView {
 id:root;clip:true;contentWidth:availableWidth
 ScrollBar.vertical:Shell.MenuScrollBar {height:parent.height}
 property bool showTitle:true
 property bool showFeedback:true
 Shell.MenuTheme {id:theme}
 readonly property var st:Shell.CharacterStore.state
 readonly property var prefs:st.preferences
 function configure(p){Shell.CharacterStore.run("configure",p)}
 FileDialog {id:avatarPicker;title:"Choose a local profile image";nameFilters:["Images (*.png *.jpg *.jpeg *.webp)"];onAccepted:avatar.text=decodeURIComponent(selectedFile.toString().replace("file://",""))}
 FileDialog {id:backupPicker;title:"Choose a Nova Character backup";nameFilters:["SQLite backups (*.sqlite3)"];onAccepted:restorePath.text=decodeURIComponent(selectedFile.toString().replace("file://",""))}
 ColumnLayout {width:root.availableWidth;spacing:14
  NovaText {visible:root.showTitle;heading:true;text:"Character"}
  NovaText {visible:root.showFeedback&&Shell.CharacterStore.message!=="";Layout.fillWidth:true;text:Shell.CharacterStore.message;color:Shell.CharacterStore.failed?theme.red:theme.blue}
  NovaText {Layout.fillWidth:true;muted:true;text:"Progress stays on this computer. Detection only proposes XP; every award needs your confirmation."}
  Flow {Layout.fillWidth:true;spacing:8
   Premium.PanelButton {label:root.prefs.enabled?"Disable Character":"Enable Character";onClicked:root.configure({enabled:!root.prefs.enabled})}
   Premium.PanelButton {label:root.prefs.detection?"Pause detection":"Resume detection";onClicked:root.configure({detection:!root.prefs.detection})}
   Premium.PanelButton {label:"Open Character";onClicked:Shell.CharacterStore.launch()}
  }
  NovaText {Layout.fillWidth:true;muted:true;text:"Service: "+Shell.CharacterStore.service.state+(Shell.CharacterStore.service.app?" · "+Shell.CharacterStore.service.app:"")+"\nThe latest minute is buffered to exclude idle time. Lock and sleep time are excluded; Keep Awake never counts as activity.";font.pixelSize:Shell.UiPreferences.fontSize(12)}
  NovaText {heading:true;text:"Profile"}
  CharacterAvatar {avatar:avatar.text;size:88;Layout.preferredWidth:88;Layout.preferredHeight:88}
  RowLayout {spacing:10
   Repeater {model:[{id:"builder",name:"Builder"},{id:"explorer",name:"Explorer"},{id:"maker",name:"Maker"}]
    Premium.PanelButton {required property var modelData;label:modelData.name;selected:avatar.text==="builtin:"+modelData.id||(!avatar.text&&modelData.id==="builder");onClicked:avatar.text="builtin:"+modelData.id}
   }
  }
  Shell.AuroraTextField {id:name;Layout.fillWidth:true;text:root.st.character.name;placeholderText:"Character name";Accessible.name:"Character name"}
  Shell.AuroraTextField {id:characterTitle;Layout.fillWidth:true;text:root.st.character.title;placeholderText:"Character title";Accessible.name:"Character title"}
  RowLayout {Layout.fillWidth:true
   Shell.AuroraTextField {id:avatar;Layout.fillWidth:true;text:root.st.character.avatar;placeholderText:"Optional local profile image";Accessible.name:"Profile image path"}
   Premium.PanelButton {label:"Choose image";onClicked:avatarPicker.open()}
  }
  Premium.PanelButton {label:"Save profile";enabled:!Shell.CharacterStore.busy;onClicked:Shell.CharacterStore.run("profile",{name:name.text,avatar:avatar.text,title:characterTitle.text})}
  NovaText {heading:true;text:"Activity detection"}
  NovaText {Layout.fillWidth:true;muted:true;text:"Only explicitly listed application classes are monitored. Window titles, typed text, messages, documents, audio and screen images are never collected. One focus suggestion per skill per day."}
  Flow {Layout.fillWidth:true;spacing:8
   NovaText {text:"Focus suggestion after"}
   SpinBox {id:minutes;from:10;to:120;value:root.prefs.session_minutes || 25;editable:true;Accessible.name:"Focus session minutes"}
   NovaText {text:"active minutes"}
   Premium.PanelButton {label:"Save";onClicked:root.configure({session_minutes:minutes.value})}
  }
  Repeater {model:Object.keys(root.prefs.apps || {})
   RowLayout {required property string modelData;Layout.fillWidth:true
    NovaText {Layout.fillWidth:true;text:modelData+" → "+Shell.CharacterStore.skillName(root.prefs.apps[modelData])}
    Premium.PanelButton {label:"Stop monitoring";quiet:true;onClicked:{let apps=Object.assign({},root.prefs.apps);delete apps[modelData];root.configure({apps:apps});}}
   }
  }
  RowLayout {Layout.fillWidth:true
   Shell.AuroraTextField {id:appClass;Layout.fillWidth:true;placeholderText:"Exact application class, e.g. Code";Accessible.name:"Application class"}
   Shell.AuroraComboBox {id:appSkill;Layout.preferredWidth:210;model:root.st.skills;textRole:"name";Accessible.name:"Application primary skill"}
   Premium.PanelButton {label:"Add";onClicked:{let apps=Object.assign({},root.prefs.apps);apps[appClass.text]=root.st.skills[appSkill.currentIndex].id;root.configure({apps:apps});}}
  }
  NovaText {heading:true;text:"Notifications"}
  Flow {Layout.fillWidth:true;spacing:8
   Premium.PanelButton {label:root.prefs.notifications?"Notifications on":"Notifications off";selected:!!root.prefs.notifications;onClicked:root.configure({notifications:!root.prefs.notifications})}
   Premium.PanelButton {label:root.prefs.suggestion_notifications?"Suggestion alerts on":"Suggestion alerts off";selected:!!root.prefs.suggestion_notifications;onClicked:root.configure({suggestion_notifications:!root.prefs.suggestion_notifications})}
  }
  NovaText {Layout.fillWidth:true;muted:true;text:"Uses the desktop notification centre and its Do Not Disturb controls. Alerts are suppressed while locked or in fullscreen. Pending suggestions remain in Activity."}
  NovaText {heading:true;text:"Integrations"}
  NovaText {Layout.fillWidth:true;muted:true;text:"Local import adapters are available for GitHub and fitness evidence. No account is connected and Nova makes no network requests. Enabling an adapter allows explicit local imports; it does not connect an account."}
  Flow {Layout.fillWidth:true;spacing:8
   Premium.PanelButton {label:(root.prefs.integrations.github?"Disable":"Enable")+" GitHub imports";onClicked:{let i=Object.assign({},root.prefs.integrations);i.github=!i.github;root.configure({integrations:i});}}
   Premium.PanelButton {label:(root.prefs.integrations.fitness?"Disable":"Enable")+" fitness imports";onClicked:{let i=Object.assign({},root.prefs.integrations);i.fitness=!i.fitness;root.configure({integrations:i});}}
  }
  NovaText {heading:true;text:"Timezone"}
  NovaText {Layout.fillWidth:true;muted:true;text:"Caps use local dates and weeks beginning Monday. Timezone becomes fixed after the first award so changing it cannot bypass caps."}
  RowLayout {Layout.fillWidth:true
   Shell.AuroraTextField {id:zone;Layout.fillWidth:true;text:root.prefs.timezone || "Europe/London";Accessible.name:"Character timezone"}
   Premium.PanelButton {label:"Save timezone";onClicked:root.configure({timezone:zone.text})}
  }
  NovaText {heading:true;text:"Your data"}
  NovaText {Layout.fillWidth:true;muted:true;text:"Export includes all records and the audit trail. Backups can be restored here. Restore and reset each create a safety backup first."}
  Flow {Layout.fillWidth:true;spacing:8
   Premium.PanelButton {label:"Export JSON";enabled:!Shell.CharacterStore.busy;onClicked:Shell.CharacterStore.run("export",{path:Shell.CharacterStore.dataDir+"/export-"+Date.now()+".json"})}
   Premium.PanelButton {label:"Create backup";enabled:!Shell.CharacterStore.busy;onClicked:Shell.CharacterStore.run("backup",{path:Shell.CharacterStore.dataDir+"/backup-"+Date.now()+".sqlite3"})}
  }
  NovaText {Layout.fillWidth:true;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(12);text:"Saved in "+Shell.CharacterStore.dataDir}
  RowLayout {Layout.fillWidth:true
   Shell.AuroraTextField {id:restorePath;Layout.fillWidth:true;placeholderText:"Backup file path";Accessible.name:"Restore backup path"}
   Premium.PanelButton {label:"Choose backup";onClicked:backupPicker.open()}
  }
  Shell.AuroraTextField {id:confirmation;Layout.fillWidth:true;placeholderText:"Type RESTORE, CLEAR or RESET to confirm the matching action";Accessible.name:"Data action confirmation"}
  Flow {Layout.fillWidth:true;spacing:8
   Premium.PanelButton {label:"Restore backup";enabled:confirmation.text==="RESTORE"&&restorePath.text!==""&&!Shell.CharacterStore.busy;onClicked:{Shell.CharacterStore.run("restore",{path:restorePath.text,confirmation:confirmation.text});confirmation.text="";}}
   Premium.PanelButton {label:"Clear dismissed details";enabled:confirmation.text==="CLEAR"&&!Shell.CharacterStore.busy;onClicked:{Shell.CharacterStore.run("clear-dismissed",{confirmation:confirmation.text});confirmation.text="";}}
   Premium.PanelButton {label:"Reset character";dangerous:true;enabled:confirmation.text==="RESET"&&!Shell.CharacterStore.busy;onClicked:{Shell.CharacterStore.run("reset",{confirmation:confirmation.text});confirmation.text="";}}
  }
  Item {implicitHeight:12}
  NovaText {Layout.fillWidth:true;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(12);text:"Clear removes dismissed titles, evidence and notes; duplicate references remain. Reset starts again at level 1 and keeps an automatic backup. Approved XP history is otherwise append-only."}
 }
}
