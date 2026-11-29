# 0.6.8 (client only)

Viewers can set the loudness of each screen share's sound.

- A speaker button on the watched share (shown on hover, next to "Развернуть"), in fullscreen next to the exit
  button, and a "Звук демонстрации" slider in the person's right-click menu. 0-200%, for this viewer only.
- It multiplies the general "Громкость чужих демонстраций" setting and is remembered per person
  (AudioSettings.screen_volumes, sent to the engine as Settings.screen_volumes).
- Only the viewer's app needs 0.6.8.
