import QtQuick
Item {
    property bool maximized: false
    signal moveRequested(real dx, real dy)
    signal resizeRequested(real dx, real dy)
    signal maximizeRequested()
}
