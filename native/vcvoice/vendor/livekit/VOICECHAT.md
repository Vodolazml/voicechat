livekit 0.11.0 from crates.io, unchanged except two places (search "VoiceChat patch"):

- src/room/participant/local_participant.rs: a track published with source ScreenshareAudio asks the
  server for stereo (AddTrackRequest.stereo and the TF_STEREO audio feature), so the server's answer
  carries "stereo=1" and Opus sends the share's sound in stereo.
- src/rtc_engine/peer_transport.rs: the subscriber answer (two peer connections, older servers) gets
  "stereo=1" on Opus like the single-PC offer, so stereo sound is decoded in stereo.

Voices stay mono: their sources are mono. Drop this copy when the upstream crate does both itself.
