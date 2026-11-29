import QtQuick
import QtQuick.Controls.Basic
import VoiceChat

// Loudness of one person's shared screen sound, for us only (on top of the general setting).
Popup {
    id: pop
    property int userId: 0
    property real value: 1
    width: 240
    padding: 14
    background: Rectangle { radius: 12; color: Theme.card; border.width: 1; border.color: Theme.line }
    onAboutToShow: value = backend.screenVolume(userId)
    contentItem: SliderRow {
        title: "Звук демонстрации"
        from: 0; to: 2
        value: pop.value
        onMoved: (v) => { pop.value = v; backend.setScreenVolume(pop.userId, v) }
    }
}
