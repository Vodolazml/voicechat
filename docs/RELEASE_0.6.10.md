# 0.6.10 (client only)

- Speakers with more than two channels (a 7.1 headset such as the Logitech G733 with G HUB surround on) get
  voices on the front left/right only; the other channels stay silent. The same voice on all 8 channels went
  through the headset's surround virtualiser from every side and sounded "from a barrel" (2026-12-04, PC3).
- Chat: when the server's copy of our own message arrives before the upload returns, it sat grouped under our
  "sending" row; removing that row left it under the previous author's name (Серега's file showed under
  Evgen's message). The row after a removed one now gets its name and day line recomputed.
