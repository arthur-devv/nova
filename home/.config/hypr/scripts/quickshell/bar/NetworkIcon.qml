import QtQuick

// Wi-Fi bars, Ethernet, VPN badge, disconnected (slashed) and airplane glyphs.
SvgIcon {
    id: root
    property string icon: "disconnected"
    property int bars: 0
    property string badge: ""
    readonly property string wifiBars: {
        var s = ""
        for (var i = 0; i < 4; i++) {
            var h = 5 + i * 4.5
            s += '<rect x="' + (3 + i * 5) + '" y="' + (20 - h) + '" width="3.4" height="' + h
               + '" rx="1" fill-opacity="' + (i < bars ? 1 : 0.28) + '"/>'
        }
        return s
    }
    readonly property string ethernet: '<path d="M4 6h16v8h-3v4H7v-4H4Z M8.5 9v3 M12 9v3 M15.5 9v3" fill="none" stroke-width="1.8" stroke-linejoin="round"/>'
    readonly property string airplane: '<path d="M21 14.5v-1.6L13.5 8.4V4.2a1.5 1.5 0 0 0-3 0v4.2L3 12.9v1.6l7.5-2.2v4.3l-2 1.5v1.5l3.5-1 3.5 1v-1.5l-2-1.5v-4.3Z"/>'
    readonly property string slash: '<path d="M4 4l16 16" fill="none" stroke-width="2" stroke-linecap="round"/>'
    readonly property string vpn: '<circle cx="18" cy="6" r="4.2" fill-opacity="1"/><path d="M16.2 6h3.6" stroke="#000000" stroke-opacity="0" />'
    body: icon === "wifi" ? wifiBars + (badge === "vpn" ? vpn : "")
        : icon === "ethernet" ? ethernet + (badge === "vpn" ? vpn : "")
        : icon === "vpn" ? ethernet + vpn
        : icon === "airplane" ? airplane
        : wifiBars + slash
}
