import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"

ColumnLayout {
    id: editor
    property var event: null
    property bool confirming: false
    readonly property var minutes: [-1, 0, 5, 10, 15, 30, 60, 1440]
    signal finished(string day)
    spacing: 10
    MenuTheme { id: tones }
    function begin(day, item) {
        event = item
        confirming = false
        CalendarService.localError = ""
        titleField.text = item ? item.summary : ""
        location.text = item ? item.location : ""
        dateField.text = item ? item.originalDate : Qt.formatDate(day, "yyyy-MM-dd")
        allDay.checked = !!item && item.allDay
        const hour = Math.min(22, new Date().getHours() + 1)
        start.text = item && !item.allDay ? item.start.slice(11,16) : String(hour).padStart(2,"0") + ":00"
        end.text = item && !item.allDay ? item.end.slice(11,16) : String(hour+1).padStart(2,"0") + ":00"
        group.currentIndex = item ? group.model.indexOf(item.calendar) : 0
        repeatBox.currentIndex = item ? repeatBox.model.indexOf(item.repeat) : 0
        reminder.currentIndex = item ? minutes.indexOf(item.reminder) : 0
        titleField.forceActiveFocus()
    }
    Connections {
        target: CalendarService
        function onSaved() { if (editor.visible) editor.finished(dateField.text) }
    }
    component LabelText: Text {
        color: tones.subtext0
        font.pixelSize: 13
        textFormat: Text.PlainText
    }
    LabelText {
        text: !editor.event ? "New event" : editor.event.repeat === "Never" ? "Edit event" : "Edit entire series"
        color: tones.text
        font.pixelSize: 18
        font.bold: true
    }
    AuroraTextField {
        id: titleField
        objectName: "eventTitle"
        Layout.fillWidth: true
        placeholderText: "Event title"
        maximumLength: 200
    }
    AuroraTextField {
        id: location
        Layout.fillWidth: true
        placeholderText: "Location (optional)"
        maximumLength: 300
    }
    RowLayout {
        AuroraTextField {
            id: dateField
            Layout.fillWidth: true
            Accessible.name: "Start date, year-month-day"
            placeholderText: "YYYY-MM-DD"
        }
        PanelCheckBox { id: allDay; text: "All day" }
    }
    RowLayout {
        visible: !allDay.checked
        LabelText { text: "From" }
        AuroraTextField { id: start; Layout.fillWidth: true; Accessible.name: "Start time"; placeholderText: "09:00" }
        LabelText { text: "to" }
        AuroraTextField { id: end; Layout.fillWidth: true; Accessible.name: "End time"; placeholderText: "10:00" }
    }
    GridLayout {
        columns: 2
        columnSpacing: 14
        rowSpacing: 8
        LabelText { text: "Calendar" }
        AuroraComboBox { id: group; Layout.fillWidth: true; model: ["Personal","Work","Study"]; Accessible.name: "Calendar" }
        LabelText { text: "Repeat" }
        AuroraComboBox { id: repeatBox; Layout.fillWidth: true; model: ["Never","Daily","Weekly","Monthly","Yearly"]; Accessible.name: "Repeat" }
        LabelText { text: "Remind me" }
        AuroraComboBox {
            id: reminder
            Layout.fillWidth: true
            model: ["Never","At start","5 minutes before","10 minutes before","15 minutes before","30 minutes before","1 hour before","1 day before"]
            Accessible.name: "Reminder"
        }
    }
    LabelText {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        visible: text !== ""
        text: CalendarService.localError
        color: tones.red
    }
    RowLayout {
        Layout.fillWidth: true
        enabled: !CalendarService.saving
        PanelButton {
            visible: !!editor.event
            dangerous: true
            label: !editor.confirming ? "Delete" : editor.event && editor.event.repeat !== "Never" ? "Delete series?" : "Delete event?"
            onClicked: {
                if (!editor.confirming) editor.confirming = true
                else CalendarService.mutate({action:"delete", id:editor.event.localId})
            }
        }
        Item { Layout.fillWidth: true }
        PanelButton { label: "Cancel"; onClicked: editor.confirming ? editor.confirming = false : editor.finished("") }
        PanelButton {
            objectName: "saveEvent"
            label: "Save"
            visible: !editor.confirming
            enabled: titleField.text.trim() !== ""
            accented: true
            onClicked: CalendarService.mutate({
                action:"save", id:editor.event ? editor.event.localId : "",
                summary:titleField.text, location:location.text, date:dateField.text,
                from:start.text, to:end.text, allDay:allDay.checked, calendar:group.currentText,
                repeat:repeatBox.currentText, reminder:editor.minutes[reminder.currentIndex]
            })
        }
    }
}
