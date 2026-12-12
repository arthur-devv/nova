pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
QtObject {
 id:root
 readonly property var players:Mpris.players.values.filter(p=>p.desktopEntry==="spotify")
 property string selectedName:""
 readonly property var player:players.find(p=>p.dbusName===selectedName)||players.find(p=>p.isPlaying)||players[0]||null
 readonly property string playerName:player?player.dbusName.replace(/^org\.mpris\.MediaPlayer2\./,""):""
 readonly property bool hasPlayback:!!player
 // Some browser players use the maximum signed MPRIS integer for unknown length.
 readonly property bool lengthKnown:!!player&&player.lengthSupported&&Number.isFinite(player.length)&&player.length>0&&player.length<2147483647
 property string fallbackArt:""
 // MPRIS uniqueId is numeric; preserve its type for the stale-cover check.
 property var coverTrack:null
 property bool coverPending:false
 // music_info.sh returns a bare filesystem path; Image.source needs a URL.
 readonly property string art:{
  let value=player?(player.trackArtUrl||fallbackArt):"";
  return value.startsWith("/")?"file://"+value:value;
 }
 function select(name){selectedName=name;}
 function seek(percent){if(!player||!player.canSeek||!lengthKnown||seeker.running)return;seeker.command=["bash",Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/music/player_control.sh","seek",String(percent),String(player.length),playerName];seeker.running=true;}
 function clock(seconds){let n=Math.max(0,Math.floor(seconds||0));return Math.floor(n/60)+":"+String(n%60).padStart(2,"0");}
 function localCover(){coverRetry.attempts=0;fallbackArt="";if(cover.running){coverPending=true;return;}if(!player||player.trackArtUrl||player.desktopEntry!=="spotify")return;coverTrack=player.uniqueId;cover.running=true;}
 property var changed:Connections {target:root.player;ignoreUnknownSignals:true;function onTrackChanged(){root.localCover();}function onTrackArtUrlChanged(){if(root.player&&!root.player.trackArtUrl)root.localCover();}}
 onPlayerChanged:localCover()
 property var seeker:Process {onExited:(code,status)=>{if(code!==0)AuroraFeedback.show("Could not seek in this player");}}
 // Preserve Aurora's embedded-cover extraction for Spotify local tracks.
 property var cover:Process {command:["bash",Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/music/music_info.sh"];stdout:StdioCollector{onStreamFinished:{try{let d=JSON.parse(text);if(root.player&&root.player.desktopEntry==="spotify"&&root.player.uniqueId===root.coverTrack&&!root.player.trackArtUrl)root.fallbackArt=d.artUrl||"";}catch(e){}}}onExited:()=>{if(root.coverPending){root.coverPending=false;root.localCover();return;}if(root.fallbackArt.includes("placeholder_blank.png"))coverRetry.restart();}}
 property var coverRetry:Timer{interval:1000;property int attempts:0;onTriggered:{if(attempts++<10&&root.player&&!root.player.trackArtUrl)root.cover.running=true;}}
}
