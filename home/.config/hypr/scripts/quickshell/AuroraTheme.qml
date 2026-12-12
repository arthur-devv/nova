pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
QtObject {
 id:root
 // Safe startup fallback; authoritative saved values come from aurora-theme.json.
 property var data: {"base":"#222428","mantle":"#1b1d21","crust":"#17191d","text":"#f0f1f4","subtext0":"#c3c7cf","subtext1":"#a1a7b2","surface0":"#2b2e33","surface1":"#34383f","surface2":"#4b515c","overlay0":"#adb1bf","overlay1":"#c4c6d0","overlay2":"#d8dbe4","blue":"#83b5ff","sapphire":"#aecfff","peach":"#e4b782","green":"#79d0ae","red":"#ed929f","mauve":"#c1a2f0","pink":"#c6a8c9","yellow":"#e7bb6a","maroon":"#d98c9b","teal":"#89c5c6","tokens":{"radiusControl":10,"radiusCard":14,"radiusPanel":20,"spaceUnit":4,"spaceSmall":8,"spaceMedium":16,"spaceLarge":20,"typeDetail":13,"typeBody":15,"typeSection":17,"typeTitle":20,"iconSmall":18,"iconNavigation":20,"iconApplication":32,"motionFast":110,"motionPanel":170,"motionExit":90,"controlHeight":44,"disabledOpacity":0.6,"panelOpacity":0.96,"barOpacity":0.94,"shadowBlur":0.55,"shadowOpacity":0.22,"shadowOffset":5,"applicationFontPoints":10},"contrast":{"base":"#090a0c","subtext0":"#e0e3e9","subtext1":"#c9ced8","outline":"#858d9e"},"roles":{"ethernet":"green","network":"blue","bluetooth":"blue","quiet":"mauve","awake":"yellow","brightness":"yellow","sound":"mauve","calendar":"peach","notifications":"yellow","appearance":"mauve","reading":"green","power":"red"}}
 readonly property var tokens:data.tokens
 readonly property var contrast:data.contrast
 function colour(role){return data[role] || data.blue;}
 function controlColour(role){return colour(data.roles[role] || "blue");}
 function luminance(hex){let c=[1,3,5].map(i=>parseInt(String(hex).slice(i,i+2),16)/255).map(v=>v<=0.04045?v/12.92:Math.pow((v+0.055)/1.055,2.4));return .2126*c[0]+.7152*c[1]+.0722*c[2];}
 function contrastRatio(a,b){let x=luminance(a),y=luminance(b);return (Math.max(x,y)+.05)/(Math.min(x,y)+.05);}
 function onAccent(accent){return contrastRatio(accent,data.crust)>=contrastRatio(accent,data.text)?data.crust:data.text;}
 function applyColors(text){
  try {
   let next=JSON.parse(text);
   for(let key of Object.keys(data)) {
    if(typeof data[key]==="string" && !/^#[0-9a-fA-F]{6}$/.test(next[key] || ""))throw new Error("Invalid colour "+key);
   }
   if(!next.tokens || !next.contrast || !next.roles)throw new Error("Missing design tokens");
   for(let key of Object.keys(data.tokens))if(typeof next.tokens[key]!=="number" || !Number.isFinite(next.tokens[key]) || next.tokens[key]<0 || next.tokens[key]>1000)throw new Error("Invalid token "+key);
   for(let key of Object.keys(data.contrast))if(!/^#[0-9a-fA-F]{6}$/.test(next.contrast[key] || ""))throw new Error("Invalid contrast colour "+key);
   for(let key of Object.keys(data.roles))if(typeof next[next.roles[key]]!=="string")throw new Error("Invalid semantic role "+key);
   root.data=next;
  }catch(e){console.warn("Nova theme: retaining last valid design",String(e));}
 }
 property var file:FileView {
  path:Quickshell.env("AURORA_CONFIG_ROOT")?Quickshell.env("AURORA_CONFIG_ROOT")+"/scripts/quickshell/aurora-theme.json":Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/aurora-theme.json"
  watchChanges:true
  onFileChanged:reload()
  onLoaded:root.applyColors(text())
 }
}
