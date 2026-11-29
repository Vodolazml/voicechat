# 0.6.9 (client only)

Viewers get all of a 60 fps share, evenly.

- 0.6.8 showed every picture the engine read, but read only ~34 of the sharer's 60 fps (2026-11-29, the
  sharer's log shows 60 captured, 59.9 sent, nothing skipped). libwebrtc's video stream keeps 1 decoded
  picture by default: one that came while we copied the previous one replaced it, unseen by our counters.
- The engine now reads with a queue of 8 pictures (NativeVideoStreamOptions) and holds each picture until
  its own time plus 3 ms (Playout: follows the latest arrivals, rising fast, sinking slowly, at most 100 ms),
  so clumps from the network reach the window evenly. The hold uses std's sleep on a blocking thread:
  tokio's timer overslept ~7 ms (up to 17 ms) on Windows, which spoiled the spacing and overflowed the queue.
- The minute log line adds late pictures and copy time, and a second line gives WebRTC's own numbers since
  the last one (received, decoded, dropped, packets lost, jitter, freezes). The library's queue-overflow
  warning is logged too.
- The fps on a watched share is now pictures that reached the window (one per screen refresh at most), not
  pictures received: bursts showed "60" while ~15 new pictures reached the screen. The line under it says how
  many came in and the longest pause when it is 50 ms or more. Each minute the log says "Watching N: R
  pictures received, S on screen; longest pause, pauses over 100 ms".
- Only the viewer's app needs 0.6.9.
