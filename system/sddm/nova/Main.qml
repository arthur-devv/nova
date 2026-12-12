import QtQuick

// SDDM entry point: hands the objects SDDM provides to the testable login item.
Item {
    id: page
    width: 1280
    height: 720

    NovaLogin {
        anchors.fill: parent
        sddmApi: sddm
        userModelApi: userModel
        sessionModelApi: sessionModel
        keyboardApi: keyboard
        cfg: config
        textConstantsApi: textConstants
    }
}
