import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

// Full-window settings that slide in over the app.
Rectangle {
    id: root
    color: Theme.bg
    property int tab: 0
    readonly property var s: backend.settings
    signal closed()
    signal openSafety()

    readonly property var tabs: [
        {icon: "mic", title: "Голос"},
        {icon: "monitor", title: "Экран"},
        {icon: "keyboard", title: "Горячие клавиши"},
        {icon: "layers", title: "Оверлей"},
        {icon: "bell", title: "Уведомления"},
        {icon: "shield", title: "Аккаунт и устройства"},
        {icon: "palette", title: "Внешний вид"},
        {icon: "bug", title: "О программе"}
    ]

    // The mic test (level meter) keeps the microphone and its processing running: only while the voice
    // tab is shown and our window is in front, not behind a game.
    readonly property bool micTestWanted: visible && tab === 0 && Qt.application.state === Qt.ApplicationActive
    onMicTestWantedChanged: backend.setMicTest(micTestWanted)
    onVisibleChanged: {
        if (visible) { backend.refreshDevices(); backend.loadSessions(); backend.loadTelegram() }
    }
    Keys.onEscapePressed: root.closed()

    // Settings cover the main window; without this, clicks on empty places fell through to the channel
    // list underneath and joined whatever voice channel was there.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: (wheel) => wheel.accepted = true
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillHeight: true; Layout.preferredWidth: 250
            color: Theme.panel
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 14; anchors.topMargin: 28; spacing: 2
                Text { text: "НАСТРОЙКИ"; color: Theme.faint; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.Bold; Layout.leftMargin: 10; Layout.bottomMargin: 8 }
                Repeater {
                    model: root.tabs
                    delegate: Rectangle {
                        Layout.fillWidth: true; height: 38; radius: 8
                        color: index === root.tab ? Theme.cardHover : (h.hovered ? Theme.card : "transparent")
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 10; spacing: 10
                            Icon { name: modelData.icon; color: index === root.tab ? Theme.accent2 : Theme.muted; width: 18; height: 18 }
                            Text { text: modelData.title; color: index === root.tab ? Theme.text : Theme.muted; font.family: Theme.font; font.pixelSize: 14; Layout.fillWidth: true }
                        }
                        HoverHandler { id: h; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.tab = index }
                    }
                }
                Item { Layout.fillHeight: true }
                Rectangle {
                    Layout.fillWidth: true; height: 38; radius: 8; color: lh.hovered ? Qt.rgba(1, 0.3, 0.42, 0.12) : "transparent"
                    RowLayout { anchors.fill: parent; anchors.leftMargin: 10; spacing: 10
                        Icon { name: "logout"; color: Theme.bad; width: 18; height: 18 }
                        Text { text: "Выйти из аккаунта"; color: Theme.bad; font.family: Theme.font; font.pixelSize: 14 } }
                    HoverHandler { id: lh; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { root.closed(); backend.logout() } }
                }
            }
        }

        Flickable {
            Layout.fillWidth: true; Layout.fillHeight: true
            contentHeight: page.implicitHeight + 80
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { width: 8 }

            ColumnLayout {
                id: page
                x: 40; y: 32
                width: Math.min(680, parent.width - 120)
                spacing: 14

                Text { text: root.tabs[root.tab].title; color: Theme.text; font.family: Theme.font; font.pixelSize: 24; font.weight: Font.Bold; Layout.bottomMargin: 6 }

                // ---------------------------------------------------------------- voice
                Loader {
                    active: root.tab === 0; visible: active; Layout.fillWidth: true
                    sourceComponent: ColumnLayout {
                    spacing: 14
                    RowLayout {
                        Layout.fillWidth: true; spacing: 14
                        Select {
                            title: "Микрофон"
                            options: backend.inputDevices.map(function(n) { return {value: n, title: n === "" ? "Как в Windows (по умолчанию)" : n} })
                            current: root.s.input_device
                            onPicked: (v) => backend.setSetting("input_device", v)
                        }
                        Select {
                            title: "Наушники / динамики"
                            options: backend.outputDevices.map(function(n) { return {value: n, title: n === "" ? "Как в Windows (по умолчанию)" : n} })
                            current: root.s.output_device
                            onPicked: (v) => backend.setSetting("output_device", v)
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 28
                        SliderRow { title: "Громкость микрофона"; from: 0; to: 2; value: root.s.input_gain; onMoved: (v) => backend.setSetting("input_gain", v) }
                        SliderRow { title: "Громкость звука"; from: 0; to: 2; value: root.s.output_volume; onMoved: (v) => backend.setSetting("output_volume", v) }
                    }
                    Card {
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 10
                            RowLayout {
                                Text { text: "Проверка микрофона"; color: Theme.text; font.family: Theme.font; font.pixelSize: 14; Layout.fillWidth: true }
                                Text { text: backend.transmitting ? "Вас слышно" : "Тишина"; color: backend.transmitting ? Theme.good : Theme.faint; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                            }
                            LevelMeter {
                                Layout.fillWidth: true
                                level: backend.micLevel
                                active: backend.transmitting
                                threshold: root.s.mode === "voice" && !root.s.auto_threshold ? (root.s.threshold_db + 60) / 60 : 0
                            }
                            Text { text: "Говорите: полоска покажет уровень, а зелёный цвет значит, что голос уходит друзьям."; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.WordWrap }
                            // The mic's trigger level, right under the meter so it can be set while watching it.
                            // Works with any noise suppression, including "Стандартное".
                            Segmented {
                                visible: root.s.mode === "voice"
                                title: "Порог срабатывания микрофона"
                                options: [{value: "auto", title: "Автоматически"}, {value: "manual", title: "Вручную"}]
                                current: root.s.auto_threshold ? "auto" : "manual"
                                onPicked: (v) => backend.setSetting("auto_threshold", v === "auto")
                            }
                            SliderRow {
                                visible: root.s.mode === "voice" && !root.s.auto_threshold
                                title: "Порог"; from: -70; to: -10; stepSize: 1; value: root.s.threshold_db; suffix: " дБ"; displayScale: 1
                                onMoved: (v) => backend.setSetting("threshold_db", v)
                            }
                            Text {
                                visible: root.s.mode === "voice"
                                text: root.s.auto_threshold ? "Порог подстраивается под шум комнаты сам."
                                                            : "Белая метка на полоске — порог. Тише неё микрофон молчит: поставьте её чуть выше шума комнаты и клавиатуры, но ниже вашего голоса."
                                color: Theme.faint; font.family: Theme.font; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.WordWrap
                            }
                        }
                    }
                    Segmented {
                        title: "Режим передачи"
                        options: [{value: "voice", title: "По голосу"}, {value: "ptt", title: "По кнопке (push-to-talk)"}]
                        current: root.s.mode
                        onPicked: (v) => backend.setSetting("mode", v)
                    }
                    KeyCapture {
                        visible: root.s.mode === "ptt"
                        title: "Кнопка рации"; hint: "Работает поверх игр: держите и говорите. Подойдут боковые кнопки мыши."
                        value: root.s.key_ptt; onChanged: (v) => backend.setSetting("key_ptt", v)
                    }
                    Segmented {
                        title: "Шумоподавление"
                        options: [{value: "off", title: "Выключено"}, {value: "standard", title: "Стандартное"}, {value: "strong", title: backend.strongNoiseAvailable ? "Сильное (ИИ)" : "Сильное (ИИ недоступен)"}]
                        current: root.s.noise
                        onPicked: (v) => backend.setSetting("noise", v)
                    }
                    Toggle { title: "Эхоподавление"; hint: "Друзья не услышат себя, если вы без наушников"; checked: root.s.echo_cancellation; onToggled: (v) => backend.setSetting("echo_cancellation", v) }
                    Toggle { title: "Автоусиление микрофона"; hint: "Держит громкость вашего голоса ровной"; checked: root.s.auto_gain; onToggled: (v) => backend.setSetting("auto_gain", v) }
                    Toggle { title: "Выравнивать громкость друзей"; hint: "Тихих делает громче, громких — тише. Громкость каждого можно поднять до 300% правой кнопкой по нему"; checked: root.s.normalize_voices; onToggled: (v) => backend.setSetting("normalize_voices", v) }
                                    }
                }

                // ---------------------------------------------------------------- screen
                Loader {
                    active: root.tab === 1; visible: active; Layout.fillWidth: true
                    sourceComponent: ColumnLayout {
                    spacing: 14
                    Segmented {
                        title: "Качество по умолчанию"
                        options: backend.screenPresets.map(function(p) { return {value: p.key, title: p.title} })
                        current: root.s.screen_preset
                        onPicked: (v) => backend.setSetting("screen_preset", v)
                    }
                    Toggle { title: "Передавать звук компьютера"; hint: "Друзья слышат игру, видео и музыку. Звук VoiceChat (ваши голоса) не передаётся. При показе окна — только звук этой программы. Нужна Windows 10 2004 или новее"; checked: root.s.share_audio !== false; onToggled: (v) => backend.setSetting("share_audio", v) }
                    SliderRow { title: "Громкость чужих демонстраций"; from: 0; to: 2; value: root.s.screen_volume === undefined ? 1 : root.s.screen_volume; onMoved: (v) => backend.setSetting("screen_volume", v) }
                    Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: Theme.muted; font.family: Theme.font; font.pixelSize: 13
                        text: "Смотреть трансляцию друга: кнопка «Смотреть» на его плитке. Двойной клик разворачивает картинку в окне, F11 или ещё один двойной клик открывают видео на весь экран. Пока вы не смотрите, видео не скачивается и не тратит интернет." }
                                    }
                }

                // ---------------------------------------------------------------- hotkeys
                Loader {
                    active: root.tab === 2; visible: active; Layout.fillWidth: true
                    sourceComponent: ColumnLayout {
                    spacing: 6
                    Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: Theme.muted; font.family: Theme.font; font.pixelSize: 13; Layout.bottomMargin: 8
                        text: "Клавиши работают, пока вы в голосовом канале, даже когда игра на весь экран. Игра продолжит получать нажатия как обычно." }
                    KeyCapture { title: "Рация (push-to-talk)"; value: root.s.key_ptt; onChanged: (v) => backend.setSetting("key_ptt", v) }
                    KeyCapture { title: "Выключить / включить микрофон"; value: root.s.key_mute; onChanged: (v) => backend.setSetting("key_mute", v) }
                    KeyCapture { title: "Выключить / включить звук"; value: root.s.key_deafen; onChanged: (v) => backend.setSetting("key_deafen", v) }
                    KeyCapture { title: "Показать / скрыть оверлей"; value: root.s.key_overlay; onChanged: (v) => backend.setSetting("key_overlay", v) }
                                    }
                }

                // ---------------------------------------------------------------- overlay
                Loader {
                    active: root.tab === 3; visible: active; Layout.fillWidth: true
                    sourceComponent: ColumnLayout {
                    spacing: 14
                    Toggle { title: "Оверлей поверх игры"; hint: "Маленький список: кто в канале и кто говорит. Мышь проходит сквозь него, фокус он не забирает"; checked: root.s.overlay_enabled; onToggled: (v) => backend.setSetting("overlay_enabled", v) }
                    Toggle { title: "Показывать только говорящих"; checked: root.s.overlay_speakers_only; onToggled: (v) => backend.setSetting("overlay_speakers_only", v) }
                    Segmented {
                        title: "Поверх полноэкранной игры"
                        options: [{value: "speaking", title: "Только когда говорят"}, {value: "hide", title: "Не показывать"}, {value: "always", title: "Всегда"}]
                        current: root.s.overlay_in_game || "speaking"
                        onPicked: (v) => backend.setSetting("overlay_in_game", v)
                    }
                    Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12
                        text: "Любое окно поверх игры отнимает у неё FPS: Windows перестаёт выводить игру на экран напрямую. Пока все молчат, оверлея над игрой нет." }
                    Segmented {
                        title: "Положение на экране"
                        options: [{value: "top-left", title: "Слева сверху"}, {value: "top-right", title: "Справа сверху"}, {value: "bottom-left", title: "Слева снизу"}, {value: "bottom-right", title: "Справа снизу"}, {value: "custom", title: "Своё место"}]
                        current: root.s.overlay_corner
                        onPicked: (v) => backend.setSetting("overlay_corner", v)
                    }
                    RowLayout {
                        visible: root.s.overlay_corner === "custom"
                        Layout.fillWidth: true; spacing: 28
                        SliderRow { title: "По горизонтали"; from: 0; to: 1; value: root.s.overlay_x; onMoved: (v) => backend.setSetting("overlay_x", v) }
                        SliderRow { title: "По вертикали"; from: 0; to: 1; value: root.s.overlay_y; onMoved: (v) => backend.setSetting("overlay_y", v) }
                    }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 28
                        SliderRow { title: "Размер"; from: 0.7; to: 1.6; value: root.s.overlay_scale; onMoved: (v) => backend.setSetting("overlay_scale", v) }
                        SliderRow { title: "Видимость фона"; from: 0; to: 1; value: root.s.overlay_opacity; onMoved: (v) => backend.setSetting("overlay_opacity", v) }
                        SliderRow { title: "Видимость текста"; from: 0.15; to: 1; value: root.s.overlay_text_opacity === undefined ? 1 : root.s.overlay_text_opacity; onMoved: (v) => backend.setSetting("overlay_text_opacity", v) }
                    }
                    Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12
                        text: "Оверлей виден в играх в режиме «Оконный без рамки» / «Borderless». В эксклюзивном полноэкранном режиме Windows не позволяет рисовать поверх игры." }
                                    }
                }

                // ---------------------------------------------------------------- notifications
                Loader {
                    active: root.tab === 4; visible: active; Layout.fillWidth: true
                    sourceComponent: ColumnLayout {
                    spacing: 6
                    Toggle { title: "Голосовые подсказки"; hint: "«Микрофон выключен», «Звук включён» и т. п. при нажатии кнопок и горячих клавиш. Без них — короткий сигнал"; checked: root.s.voice_prompts; onToggled: (v) => backend.setSetting("voice_prompts", v) }
                    Toggle { title: "Звук, когда кто-то заходит или выходит"; checked: root.s.sound_join_leave; onToggled: (v) => backend.setSetting("sound_join_leave", v) }
                    Toggle { title: "Звук, когда кто-то включает демонстрацию экрана или камеру"; checked: root.s.sound_video; onToggled: (v) => backend.setSetting("sound_video", v) }
                    Toggle { title: "Звук новых сообщений в канале звонка"; checked: root.s.sound_messages; onToggled: (v) => backend.setSetting("sound_messages", v) }
                    Toggle { title: "Уведомлять, когда меня упомянули (@логин)"; checked: root.s.notify_mentions; onToggled: (v) => backend.setSetting("notify_mentions", v) }
                    Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12; Layout.topMargin: 8
                        text: "Приложение никогда не показывает всплывающие окна поверх игры и не забирает фокус. Ошибки и события появляются здесь, в правом верхнем углу." }
                                    }
                }

                // ---------------------------------------------------------------- account
                Loader {
                    active: root.tab === 5; visible: active; Layout.fillWidth: true
                    sourceComponent: ColumnLayout {
                    spacing: 14
                    Card {
                        RowLayout {
                            Layout.fillWidth: true; spacing: 14
                            Avatar { size: 56; initials: backend.me.initials || "?"; color: backend.me.color || Theme.accent; source: backend.myAvatar }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Text { text: backend.me.display_name || ""; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.Bold }
                                Text { text: "@" + (backend.me.username || ""); color: Theme.muted; font.family: Theme.font; font.pixelSize: 13 }
                            }
                            PrimaryButton { secondary: true; text: "Коды безопасности"; onClicked: root.openSafety() }
                        }
                    }
                    Text { text: "ИМЯ"; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                    Card {
                        Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "Так вас видят все друзья: в каналах, в чате и на сцене. Логин для входа не меняется."; color: Theme.muted; font.family: Theme.font; font.pixelSize: 13 }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 10
                            Field { id: myName; Layout.fillWidth: true; text: backend.me.display_name || ""; maximumLength: 120; onAccepted: backend.setDisplayName(text) }
                            PrimaryButton { text: "Сохранить"; enabled: myName.text.trim().length > 0 && myName.text.trim() !== (backend.me.display_name || ""); onClicked: backend.setDisplayName(myName.text) }
                        }
                    }
                    Text { text: "АВАТАРКА"; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                    Card {
                        PicturePicker {
                            Layout.fillWidth: true
                            source: backend.myAvatar
                            initials: backend.me.initials || "?"; color: backend.me.color || Theme.accent
                            hint: "Её видят друзья в каналах, в чате и на сцене. Картинка обрежется до квадрата."
                            onPicked: (url) => backend.setMyAvatar(url)
                            onCleared: backend.setMyAvatar("")
                        }
                    }
                    Text { visible: backend.telegram.available === true; text: "TELEGRAM"; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                    Card {
                        visible: backend.telegram.available === true
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.WordWrap; color: Theme.muted; font.family: Theme.font; font.pixelSize: 13
                            text: backend.telegram.linked
                                  ? "Подключён" + (backend.telegram.tg_username ? " @" + backend.telegram.tg_username : "") + " · бот @" + backend.telegram.bot_username + ". Бот напишет, когда кто-то зайдёт в голосовой канал вашего пространства, если вас там нет."
                                  : "Привяжите свой Telegram к аккаунту: бот @" + (backend.telegram.bot_username || "") + " будет писать, когда кто-то заходит в голосовой канал."
                        }
                        Toggle {
                            visible: backend.telegram.linked === true
                            title: "Сообщать, когда кто-то заходит в голосовой канал"
                            checked: backend.telegram.notify_joins === true
                            onToggled: (v) => backend.setTelegramJoins(v)
                        }
                        RowLayout {
                            spacing: 10
                            PrimaryButton { text: backend.telegram.linked ? "Привязать другой Telegram" : "Подключить Telegram"; secondary: backend.telegram.linked === true; onClicked: backend.connectTelegram() }
                            PrimaryButton { visible: backend.telegram.linked === true; secondary: true; text: "Отключить"; onClicked: backend.disconnectTelegram() }
                        }
                    }
                    Text { text: "УСТРОЙСТВА, ГДЕ ВЫ ВОШЛИ"; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                    Repeater {
                        model: backend.sessions
                        delegate: Rectangle {
                            Layout.fillWidth: true; height: 58; radius: 12; color: Theme.panel2
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 10; spacing: 12
                                Icon { name: "monitor"; color: modelData.current ? Theme.good : Theme.muted; width: 22; height: 22 }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: (modelData.device_name || "Устройство") + (modelData.current ? " · это устройство" : ""); color: Theme.text; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text { text: (modelData.ip_address || "") + " · активность " + (modelData.last_used_at || "").replace("T", " ").substring(0, 16); color: Theme.faint; font.family: Theme.font; font.pixelSize: 11 }
                                }
                                PrimaryButton { visible: !modelData.current; implicitHeight: 32; secondary: true; text: "Отключить"; onClicked: backend.revokeSession(modelData.id) }
                            }
                        }
                    }
                    PrimaryButton { secondary: true; text: "Выйти на всех других устройствах"; onClicked: backend.revokeOtherSessions() }
                    Text { text: "СМЕНА ПАРОЛЯ"; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold; Layout.topMargin: 10 }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 10
                        Field { id: oldPwd; Layout.fillWidth: true; placeholderText: "Текущий пароль"; echoMode: TextInput.Password }
                        Field { id: newPwd; Layout.fillWidth: true; placeholderText: "Новый пароль"; echoMode: TextInput.Password }
                        PrimaryButton { text: "Сменить"; enabled: oldPwd.text && newPwd.text.length >= 8; onClicked: backend.changePassword(oldPwd.text, newPwd.text) }
                    }
                    PasswordMeter { Layout.fillWidth: true; value: newPwd.text }
                    Text { text: "УДАЛЕНИЕ АККАУНТА"; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold; Layout.topMargin: 10 }
                    Card {
                        Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "Удаляются имя, аватарка, пароль, входы, тексты ваших сообщений и отправленные файлы. Это отзывает согласие на обработку данных. Вернуть аккаунт будет нельзя."; color: Theme.muted; font.family: Theme.font; font.pixelSize: 13 }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 10
                            Field { id: deletePwd; Layout.fillWidth: true; placeholderText: "Пароль для подтверждения"; echoMode: TextInput.Password }
                            PrimaryButton {
                                danger: true; text: "Удалить аккаунт"; enabled: deletePwd.text.length > 0 && !backend.busy
                                onClicked: confirmDelete.ask("Удалить аккаунт навсегда?", "Восстановить его будет нельзя.", "Удалить",
                                                             function() { backend.deleteAccount(deletePwd.text) })
                            }
                        }
                    }
                    ConfirmDialog { id: confirmDelete }
                                    }
                }

                // ---------------------------------------------------------------- appearance
                Loader {
                    active: root.tab === 6; visible: active; Layout.fillWidth: true
                    sourceComponent: ColumnLayout {
                    spacing: 14
                    Text { text: "АКЦЕНТНЫЙ ЦВЕТ"; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                    Row {
                        spacing: 12
                        Repeater {
                            model: ["#7c5cff", "#3ea6ff", "#22c3a6", "#2fd67b", "#ffb020", "#ff7849", "#ff3d9a", "#e0e0f0"]
                            delegate: Rectangle {
                                width: 40; height: 40; radius: 20; color: modelData
                                border.width: root.s.accent === modelData ? 3 : 0; border.color: "white"
                                scale: sh.hovered ? 1.1 : 1
                                Behavior on scale { NumberAnimation { duration: Theme.fast } }
                                HoverHandler { id: sh; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: backend.setSetting("accent", modelData) }
                            }
                        }
                    }
                    Toggle { title: "Закрытие окна сворачивает в трей"; hint: "Звонок продолжается, приложение остаётся у часов"; checked: root.s.close_to_tray; onToggled: (v) => backend.setSetting("close_to_tray", v) }
                    Toggle { title: "Запускать вместе с Windows"; hint: "Сразу в трее, без окна"; checked: root.s.autostart; onToggled: (v) => backend.setSetting("autostart", v) }
                                    }
                }

                // ---------------------------------------------------------------- about
                Loader {
                    active: root.tab === 7; visible: active; Layout.fillWidth: true
                    sourceComponent: ColumnLayout {
                    spacing: 14
                    Card {
                        RowLayout {
                            Layout.fillWidth: true
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Text { text: "VoiceChat " + backend.version; color: Theme.text; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Bold }
                                Text { text: backend.updateInfo.version ? "Доступна версия " + backend.updateInfo.version : "У вас последняя версия"; color: backend.updateInfo.version ? Theme.accent2 : Theme.muted; font.family: Theme.font; font.pixelSize: 13 }
                            }
                            PrimaryButton { visible: !!backend.updateInfo.version; text: backend.updateProgress >= 0 ? Math.round(backend.updateProgress * 100) + "%" : "Обновить"; enabled: backend.updateProgress < 0; onClicked: backend.installUpdate() }
                        }
                    }
                    Card {
                        RowLayout {
                            Layout.fillWidth: true
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Text { text: "Что-то не работает?"; color: Theme.text; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                                Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "Сохраните отчёт и отправьте администратору. В нём журнал и настройки звука, без паролей и ключей."; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12 }
                            }
                            PrimaryButton { secondary: true; text: "Сохранить отчёт"; onClicked: backend.saveReport() }
                        }
                    }
                    Card {
                        Text { text: "Документы"; color: Theme.text; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.WordWrap
                            text: "<a href='privacy' style='color:#b4a5ff; text-decoration:none'>Политика конфиденциальности</a> · "
                                  + "<a href='terms' style='color:#b4a5ff; text-decoration:none'>Пользовательское соглашение</a> · "
                                  + "<a href='consent' style='color:#b4a5ff; text-decoration:none'>Согласие на обработку данных</a> · "
                                  + "<a href='licenses' style='color:#b4a5ff; text-decoration:none'>Лицензии компонентов</a>"
                            textFormat: Text.RichText; lineHeight: 1.3
                            color: Theme.muted; font.family: Theme.font; font.pixelSize: 13
                            onLinkActivated: (link) => Qt.openUrlExternally(backend.legalUrl("", link))
                            HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                        }
                    }
                                    }
                }
            }
        }
    }

    IconButton {
        anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 24
        glyph: "close"; size: 40; tip: "Закрыть (Esc)"
        onClicked: root.closed()
    }
}
