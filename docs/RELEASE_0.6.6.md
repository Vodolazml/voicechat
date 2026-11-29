# 0.6.6 (client only)

Screen shares carry sound.

- Sharing a screen sends the computer's sound in stereo (Opus 128 kbit/s, no noise suppression), without
  VoiceChat's own sound (voices, UI sounds): Windows process loopback excludes the app's process tree.
  Sharing a window sends only that window's program (and its child processes).
- Needs Windows 10 2004 or later. Where sound capture is not available the picture goes out without sound
  and the sharer gets a notice.
- Viewers hear a share's sound only while they watch it. It plays in stereo through the voice engine and the
  echo canceller hears it too. Settings → Демонстрация: "Передавать звук компьютера" (on by default) and
  "Громкость чужих демонстраций".
- Both sides need 0.6.6: older apps neither send nor play share sound (they keep working otherwise).
- The engine's speakers path is stereo now (voices still play in the middle).
- livekit crate 0.11.0 is vendored with two small changes for stereo (native/vcvoice/vendor/livekit/VOICECHAT.md).
- `vcvoice --selftest` also checks the sound capture for 3 s.
- Test: native/vcvoice/share_audio_test.py (local dev LiveKit, Xvfb).
