"""Screen-share sound end to end on a local dev LiveKit (livekit-server --dev):

- the engine's video process "u7" shares a screen with sound (VCVOICE_FAKE_SHARE_AUDIO=tone: 440 Hz left,
  660 Hz right) - run under Xvfb so there is a screen;
- a Python client "u9" receives the "screen share audio" track (it decodes mono: the stock SDK with two peer
  connections, as the local dev server 1.9 has, does not ask for stereo);
- the voice engine "9-audio" (fake devices) plays it only while it watches user 7, in stereo.

Run: livekit-server --dev; Xvfb :99 & DISPLAY=:99 python share_audio_test.py target/release/vcvoice
"""
import asyncio, base64, json, os, subprocess, sys, threading, time

import numpy as np
from livekit import api, rtc

URL = "ws://127.0.0.1:7880"
ROOM = "channel-sound"
BIN = sys.argv[1]
KEYS = {7: ("0a01aaaa", os.urandom(32)), 9: ("0c03cccc", os.urandom(32))}


def token(identity):
    return (api.AccessToken("devkey", "secret").with_identity(identity)
            .with_grants(api.VideoGrants(room_join=True, room=ROOM)).to_jwt())


def key_index(key_id):
    return int(key_id[:4], 16) % 16


class Engine:
    def __init__(self, *args, env=None):
        self.p = subprocess.Popen([BIN, *args], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                  text=True, bufsize=1, env={**os.environ, **(env or {})})
        self.events = []
        threading.Thread(target=self._read, daemon=True).start()
        threading.Thread(target=self._err, args=(args,), daemon=True).start()

    def _read(self):
        for line in self.p.stdout:
            ev = json.loads(line)
            if ev.get("ev") != "vf":
                self.events.append(ev)

    def _err(self, args):
        for line in self.p.stderr:
            if "Screen share" in line or "sound" in line.lower() or "WARN" in line:
                print(f"[{' '.join(args) or 'voice'}] {line.rstrip()}")

    def send(self, **msg):
        self.p.stdin.write(json.dumps(msg) + "\n")
        self.p.stdin.flush()

    def wait(self, pred, timeout=20):
        end = time.time() + timeout
        while time.time() < end:
            for e in list(self.events):
                if pred(e):
                    return e
            time.sleep(0.05)
        raise TimeoutError(self.events[-5:])

    def keys(self):
        for uid, (kid, key) in KEYS.items():
            if uid == self.uid:
                self.send(cmd="local_key", id=kid, key=base64.b64encode(key).decode())
            else:
                self.send(cmd="remote_key", user_id=uid, id=kid, key=base64.b64encode(key).decode())


async def listener(stop, got):
    room = rtc.Room()
    opts = rtc.RoomOptions(auto_subscribe=True, encryption=rtc.E2EEOptions(
        key_provider_options=rtc.KeyProviderOptions(ratchet_window_size=0)))

    @room.on("track_subscribed")
    def _sub(track, pub, p):
        if pub.source != rtc.TrackSource.SOURCE_SCREENSHARE_AUDIO:
            return
        got["track"] = True

        async def read():
            async for ev in rtc.AudioStream(track, sample_rate=48000, num_channels=2):
                f = ev.frame
                data = np.frombuffer(f.data, dtype=np.int16).reshape(-1, 2).astype(np.float32)
                got["frames"] = got.get("frames", 0) + 1
                got["peak"] = max(got.get("peak", 0), float(np.abs(data).max()))
                got["diff"] = max(got.get("diff", 0), float(np.abs(data[:, 0] - data[:, 1]).mean()))
        asyncio.ensure_future(read())

    await room.connect(URL, token("u9"), options=opts)
    kp = room.e2ee_manager.key_provider
    kp.set_key("u9", KEYS[9][1], key_index(KEYS[9][0]))
    for ident in ("u7", "7-audio"):
        kp.set_key(ident, KEYS[7][1], key_index(KEYS[7][0]))
    while not stop.is_set():
        await asyncio.sleep(0.1)
    await room.disconnect()


def played(voice):
    voice.send(cmd="stats", id=1)
    ev = voice.wait(lambda e: e.get("ev") == "stats" and e.get("id") == 1)
    voice.events.remove(ev)
    return ev


def main():
    video = Engine("--video", env={"VCVOICE_FAKE_SHARE_AUDIO": "tone"})
    video.uid = 7
    video.wait(lambda e: e.get("ev") == "ready")
    video.keys()
    voice = Engine(env={"VCVOICE_FAKE_AUDIO": "silence"})
    voice.uid = 9
    voice.wait(lambda e: e.get("ev") == "ready")
    voice.send(cmd="settings", settings={"echo_cancellation": False, "noise": "off"})
    voice.keys()
    voice.send(cmd="start")
    stop, got = threading.Event(), {}
    loop = asyncio.new_event_loop()
    t = threading.Thread(target=lambda: loop.run_until_complete(listener(stop, got)), daemon=True)
    t.start()
    voice.send(cmd="connect", url=URL, token=token("9-audio"), my_id=9)
    voice.wait(lambda e: e.get("ev") == "state" and e.get("state") == "connected")
    video.send(cmd="vconnect", url=URL, token=token("u7"), my_id=7)
    video.wait(lambda e: e.get("ev") == "vstate" and e.get("state") == "connected")
    video.send(cmd="share", kind="monitor", ident="1", rect=[0, 0, 1280, 720], width=1280, height=720, fps=30,
               bitrate=2_000_000, encoder="", audio=True, app_pid=os.getpid())
    time.sleep(4)
    played(voice)
    time.sleep(2)
    before = played(voice)  # not watching: nothing plays
    voice.send(cmd="watch_sound", user_id=7, on=True)
    time.sleep(4)
    played(voice)
    time.sleep(2)
    watching = played(voice)
    voice.send(cmd="watch_sound", user_id=7, on=False)
    time.sleep(2)
    played(voice)
    time.sleep(2)
    after = played(voice)
    problems = [e for e in video.events if e.get("ev") in ("vproblem", "key_problem")]
    print("not watching:", before["played_peak_db"], "watching:", watching["played_peak_db"],
          "left-right:", watching["played_side_db"], "after:", after["played_peak_db"])
    print("listener:", got, "problems:", problems)
    stop.set()
    t.join(5)
    for e in (video, voice):
        e.send(cmd="quit")
        e.p.wait(10)
    ok = (got.get("frames", 0) > 200 and got.get("peak", 0) > 4000 and watching["played_side_db"] > -20
          and before["played_peak_db"] < -60 and watching["played_peak_db"] > -30 and after["played_peak_db"] < -60
          and not problems)
    print("RESULT:", "PASS" if ok else "FAIL")
    sys.exit(0 if ok else 1)


main()
