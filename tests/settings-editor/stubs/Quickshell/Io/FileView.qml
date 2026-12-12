import QtQuick
// Test-only FileView: reads the file once, synchronously (needs QML_XHR_ALLOW_FILE_READ=1).
QtObject {
    id: v
    property string path: ""
    property bool watchChanges: false
    property bool blockLoading: false
    property bool printErrors: true
    property string _text: ""
    signal loaded()
    signal loadFailed(int error)
    signal fileChanged()
    function text() { return _text }
    function reload() { _read() }
    function _read() {
        if (path === "") return
        try {
            var x = new XMLHttpRequest()
            x.open("GET", "file://" + path, false)
            x.send()
            if (x.status !== 200 && x.status !== 0 || x.responseText === "") { loadFailed(1); return }
            _text = x.responseText
            loaded()
        } catch (e) { loadFailed(1) }
    }
    Component.onCompleted: _read()
}
