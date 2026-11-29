//! The computer's sound for a screen share: what the speakers play, without VoiceChat itself (otherwise
//! friends would hear their own voices back), or only one program's sound when one window is shared.
//!
//! Windows' process loopback (Windows 10 2004 and later, Windows 11) does both: it captures the mix of
//! every program except one process tree, or of one process tree only. The result is 48 kHz stereo,
//! handed out in 10 ms blocks of interleaved 16-bit samples.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

pub const RATE: u32 = 48_000;
pub const CHANNELS: usize = 2;
/// Samples (both channels) in one 10 ms block.
pub const BLOCK: usize = RATE as usize / 100 * CHANNELS;

/// Whose sound: everything except `pid`'s process tree, or only that tree.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Scope {
    AllExcept(u32),
    Only(u32),
}

/// Captures until `stop`; `deliver` gets each 10 ms block. `ready` reports once whether capture started.
/// VCVOICE_FAKE_SHARE_AUDIO=tone gives a test tone instead (440 Hz left, 660 Hz right), on any system.
pub fn run(
    scope: Scope,
    stop: Arc<AtomicBool>,
    ready: std::sync::mpsc::Sender<Result<(), String>>,
    mut deliver: impl FnMut(&[i16]),
) -> Result<(), String> {
    if std::env::var("VCVOICE_FAKE_SHARE_AUDIO").as_deref() == Ok("tone") {
        let _ = ready.send(Ok(()));
        let _ = scope;
        let mut block = vec![0i16; BLOCK];
        let mut n: u64 = 0;
        let start = std::time::Instant::now();
        let mut blocks: u64 = 0;
        while !stop.load(Ordering::Relaxed) {
            for frame in block.chunks_exact_mut(CHANNELS) {
                let t = n as f32 / RATE as f32;
                frame[0] = ((t * 440.0 * std::f32::consts::TAU).sin() * 8000.0) as i16;
                frame[1] = ((t * 660.0 * std::f32::consts::TAU).sin() * 8000.0) as i16;
                n += 1;
            }
            deliver(&block);
            blocks += 1;
            let due = start + std::time::Duration::from_millis(blocks * 10);
            if let Some(wait) = due.checked_duration_since(std::time::Instant::now()) {
                std::thread::sleep(wait);
            }
        }
        return Ok(());
    }
    imp::run(scope, stop, ready, &mut deliver)
}

/// The process that owns a window (for sharing one program's sound with its window).
pub fn window_process(hwnd: u64) -> Option<u32> {
    imp::window_process(hwnd)
}

#[cfg(not(windows))]
mod imp {
    use super::*;

    pub fn run(
        _scope: Scope,
        _stop: Arc<AtomicBool>,
        ready: std::sync::mpsc::Sender<Result<(), String>>,
        _deliver: &mut dyn FnMut(&[i16]),
    ) -> Result<(), String> {
        let reason = "sound capture of a share works on Windows only".to_string();
        let _ = ready.send(Err(reason.clone()));
        Err(reason)
    }

    pub fn window_process(_hwnd: u64) -> Option<u32> {
        None
    }
}

#[cfg(windows)]
mod imp {
    use super::*;
    use windows::core::{implement, Interface, Ref};
    use windows::Win32::Foundation::{CloseHandle, HANDLE, HWND, WAIT_OBJECT_0};
    use windows::Win32::Media::Audio::*;
    use windows::Win32::System::Com::StructuredStorage::PROPVARIANT;
    use windows::Win32::System::Com::{CoInitializeEx, CoUninitialize, BLOB, COINIT_MULTITHREADED};
    use windows::Win32::System::Threading::{CreateEventW, WaitForSingleObject};
    use windows::Win32::System::Variant::VT_BLOB;
    use windows::Win32::UI::WindowsAndMessaging::GetWindowThreadProcessId;

    #[implement(IActivateAudioInterfaceCompletionHandler)]
    struct Activated(std::sync::mpsc::Sender<()>);

    impl IActivateAudioInterfaceCompletionHandler_Impl for Activated_Impl {
        fn ActivateCompleted(&self, _operation: Ref<IActivateAudioInterfaceAsyncOperation>) -> windows::core::Result<()> {
            let _ = self.0.send(());
            Ok(())
        }
    }

    struct Event(HANDLE);

    impl Drop for Event {
        fn drop(&mut self) {
            unsafe {
                let _ = CloseHandle(self.0);
            }
        }
    }

    fn open(scope: Scope) -> Result<IAudioClient, String> {
        let (target, mode) = match scope {
            Scope::AllExcept(pid) => (pid, PROCESS_LOOPBACK_MODE_EXCLUDE_TARGET_PROCESS_TREE),
            Scope::Only(pid) => (pid, PROCESS_LOOPBACK_MODE_INCLUDE_TARGET_PROCESS_TREE),
        };
        let mut params = AUDIOCLIENT_ACTIVATION_PARAMS {
            ActivationType: AUDIOCLIENT_ACTIVATION_TYPE_PROCESS_LOOPBACK,
            Anonymous: AUDIOCLIENT_ACTIVATION_PARAMS_0 {
                ProcessLoopbackParams: AUDIOCLIENT_PROCESS_LOOPBACK_PARAMS { TargetProcessId: target, ProcessLoopbackMode: mode },
            },
        };
        // Never dropped: PropVariantClear would free the blob, which is `params` on our stack.
        let mut variant = std::mem::ManuallyDrop::new(PROPVARIANT::default());
        unsafe {
            let inner = &mut *variant.Anonymous.Anonymous;
            inner.vt = VT_BLOB;
            inner.Anonymous.blob = BLOB {
                cbSize: std::mem::size_of::<AUDIOCLIENT_ACTIVATION_PARAMS>() as u32,
                pBlobData: &mut params as *mut _ as *mut u8,
            };
        }
        let (tx, rx) = std::sync::mpsc::channel();
        let handler: IActivateAudioInterfaceCompletionHandler = Activated(tx).into();
        let operation = unsafe {
            ActivateAudioInterfaceAsync(VIRTUAL_AUDIO_DEVICE_PROCESS_LOOPBACK, &IAudioClient::IID, Some(&*variant), &handler)
        }
        .map_err(|e| format!("this Windows cannot capture program sound ({e}); Windows 10 2004 or later is needed"))?;
        rx.recv_timeout(std::time::Duration::from_secs(5)).map_err(|_| "sound capture did not start in 5 s".to_string())?;
        let mut result = windows::core::HRESULT(0);
        let mut unknown: Option<windows::core::IUnknown> = None;
        unsafe { operation.GetActivateResult(&mut result, &mut unknown) }.map_err(|e| e.to_string())?;
        result.ok().map_err(|e| format!("sound capture refused: {e}"))?;
        unknown.ok_or("no audio client")?.cast::<IAudioClient>().map_err(|e| e.to_string())
    }

    pub fn run(
        scope: Scope,
        stop: Arc<AtomicBool>,
        ready: std::sync::mpsc::Sender<Result<(), String>>,
        deliver: &mut dyn FnMut(&[i16]),
    ) -> Result<(), String> {
        unsafe {
            let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
        }
        let result = (|| -> Result<(), String> {
            let started = (|| -> Result<(IAudioClient, IAudioCaptureClient, Event), String> {
                let client = open(scope)?;
                let format = WAVEFORMATEX {
                    wFormatTag: 1, // PCM
                    nChannels: CHANNELS as u16,
                    nSamplesPerSec: RATE,
                    nAvgBytesPerSec: RATE * CHANNELS as u32 * 2,
                    nBlockAlign: CHANNELS as u16 * 2,
                    wBitsPerSample: 16,
                    cbSize: 0,
                };
                unsafe {
                    client
                        .Initialize(
                            AUDCLNT_SHAREMODE_SHARED,
                            AUDCLNT_STREAMFLAGS_LOOPBACK | AUDCLNT_STREAMFLAGS_EVENTCALLBACK | AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM,
                            200_000, // 20 ms
                            0,
                            &format,
                            None,
                        )
                        .map_err(|e| format!("Initialize: {e}"))?;
                }
                let event = Event(unsafe { CreateEventW(None, false, false, None) }.map_err(|e| e.to_string())?);
                unsafe { client.SetEventHandle(event.0) }.map_err(|e| format!("SetEventHandle: {e}"))?;
                let capture: IAudioCaptureClient = unsafe { client.GetService() }.map_err(|e| format!("GetService: {e}"))?;
                unsafe { client.Start() }.map_err(|e| format!("Start: {e}"))?;
                Ok((client, capture, event))
            })();
            let (client, capture, event) = match started {
                Ok(v) => {
                    let _ = ready.send(Ok(()));
                    v
                }
                Err(e) => {
                    let _ = ready.send(Err(e.clone()));
                    return Err(e);
                }
            };
            let mut pending: Vec<i16> = Vec::with_capacity(BLOCK * 4);
            while !stop.load(Ordering::Relaxed) {
                // The event fires about every 10 ms while something plays; when everything is quiet the
                // stream delivers nothing at all, so wake up regularly to see `stop`.
                if unsafe { WaitForSingleObject(event.0, 200) } != WAIT_OBJECT_0 {
                    continue;
                }
                loop {
                    let packet = unsafe { capture.GetNextPacketSize() }.map_err(|e| format!("GetNextPacketSize: {e}"))?;
                    if packet == 0 {
                        break;
                    }
                    let mut data: *mut u8 = std::ptr::null_mut();
                    let (mut frames, mut flags) = (0u32, 0u32);
                    unsafe { capture.GetBuffer(&mut data, &mut frames, &mut flags, None, None) }
                        .map_err(|e| format!("GetBuffer: {e}"))?;
                    let count = frames as usize * CHANNELS;
                    if flags & AUDCLNT_BUFFERFLAGS_SILENT.0 as u32 != 0 || data.is_null() {
                        pending.extend(std::iter::repeat(0i16).take(count));
                    } else {
                        let samples = unsafe { std::slice::from_raw_parts(data as *const i16, count) };
                        pending.extend_from_slice(samples);
                    }
                    unsafe { capture.ReleaseBuffer(frames) }.map_err(|e| format!("ReleaseBuffer: {e}"))?;
                }
                let whole = pending.len() / BLOCK * BLOCK;
                for block in pending[..whole].chunks_exact(BLOCK) {
                    deliver(block);
                }
                pending.drain(..whole);
            }
            unsafe {
                let _ = client.Stop();
            }
            Ok(())
        })();
        unsafe { CoUninitialize() };
        result
    }

    pub fn window_process(hwnd: u64) -> Option<u32> {
        let mut pid = 0u32;
        unsafe { GetWindowThreadProcessId(HWND(hwnd as usize as *mut core::ffi::c_void), Some(&mut pid)) };
        (pid != 0).then_some(pid)
    }
}
