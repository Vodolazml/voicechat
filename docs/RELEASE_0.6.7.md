# 0.6.7 (client only)

Watching a screen share is smooth at 60 fps.

- The engine handed a viewer's window at most 30 pictures a second and picked them by arrival time. Pictures
  come in clumps after the network and the decoder, so a 55-60 fps share reached the screen as an uneven
  18-20 fps (report 2026-11-29: 39470 decoded, 13808 shown in 721 s).
- Now up to 60 pictures a second are shown, picked evenly by each picture's own timestamp, with half a slot
  of slack for jitter. A share at or below 60 fps loses no pictures; a faster one is thinned evenly.
- Only the viewer's app needs 0.6.7.
- Tests: native/vcvoice `cargo test` (ShowPacer), video_interop_test.py.
