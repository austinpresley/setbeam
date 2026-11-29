# Performance ideas from five screen-sharing projects

This pass asks where Setbeam can show a fresher picture or use less CPU while
keeping one source connection, private monitoring, and browser and TV playback.
The Setbeam baseline is `f1b3597`.

## Findings from the source

| Project | What its code does | What to test in Setbeam |
| --- | --- | --- |
| Mira | A connected viewer or RTCP picture-loss request sets one flag. The next encode can produce an intra picture. Its macOS capture callback copies NV12 planes before trying to enqueue a frame. | Test a coalesced request to the current audience encoder after an admitted reader attaches. Keep Setbeam's retained ScreenCaptureKit buffers. [Mira peer feedback](https://github.com/mira-screen-share/sharer/blob/c990ab438b987a0740525b2a13d01f2901f8900c/src/output/webrtc_peer.rs#L39-L98), [encoder](https://github.com/mira-screen-share/sharer/blob/c990ab438b987a0740525b2a13d01f2901f8900c/src/encoder/ffmpeg.rs#L63-L86), [capture](https://github.com/mira-screen-share/sharer/blob/c990ab438b987a0740525b2a13d01f2901f8900c/src/capture/macos/capture_engine.rs#L253-L345) |
| RustDesk | The Mac capture callback keeps one pending IOSurface. The client bounds decode backlog and can request a refresh on overflow. The shared sender uses receiver feedback to choose quality. | Measure the first picture's age after a blocked private relay reader resumes. Test a gate before encode if the encoded pipe replays stale frames. [RustDesk 1.5.3 capture](https://github.com/rustdesk/rustdesk/blob/95cca3f661f635b3cc85c04935fe8d96d8f432ef/libs/scrap/src/quartz/capturer.rs#L34-L64), [client overflow](https://github.com/rustdesk/rustdesk/blob/95cca3f661f635b3cc85c04935fe8d96d8f432ef/src/client/io_loop.rs#L1716-L1728), [receiver quality policy](https://github.com/rustdesk/rustdesk/blob/95cca3f661f635b3cc85c04935fe8d96d8f432ef/src/server/video_qos.rs#L730-L839) |
| iShareScreen | The browser path separates connection, decode, and canvas presentation. A late join can receive a cached keyframe and request a fresh one. Only the newest undrawn decoded frame survives to the next draw. | Time WHEP, ICE, first decode, and first picture independently. Test how much the wait for a usable keyframe contributes. [Join and keyframe replay](https://github.com/renegadelink/iShareScreen/blob/9ab40d3a3151524f954cff9d6239d891197c1705/src/isharescreen/frontend/wt/server.py#L826-L857), [browser decode and draw](https://github.com/renegadelink/iShareScreen/blob/9ab40d3a3151524f954cff9d6239d891197c1705/src/isharescreen/frontend/wt/static/index.html#L474-L580) |
| OpenScreens | The video compositor can combine updated bands with retained ones when a complete new picture would take longer. Its framebuffer path also posts a trailing snapshot after a burst. | Preserve Setbeam's last due frame if the preview goes still during a UI stall. Skip copying intermediate pictures the main and floating previews cannot display. [Band coalescer](https://github.com/burakgon/OpenScreens/blob/0be57b6ffe564cfa2d00c1050141e99267449d67/Vendor/rootshell-vnc/Sources/rootshellVNC/API/VNCSession.swift#L5688-L5752), [trailing snapshot](https://github.com/burakgon/OpenScreens/blob/0be57b6ffe564cfa2d00c1050141e99267449d67/Vendor/rootshell-vnc/Sources/rootshellVNC/API/VNCSession.swift#L4253-L4303) |
| DeskPad | A virtual monitor has independently selectable resolutions. Its own preview assigns the captured IOSurface to a layer. Virtual display creation uses a private Core Graphics interface. | Separate the workload saved by a smaller capture from the overhead of a virtual monitor. A generated window and public ScreenCaptureKit output sizing can test the first question. [Display modes and preview](https://github.com/Stengo/DeskPad/blob/c3349f0e237e000cb4826fb3ea1cdd1c44949461/DeskPad/Frontend/Screen/ScreenViewController.swift#L15-L103), [bridging header](https://github.com/Stengo/DeskPad/blob/c3349f0e237e000cb4826fb3ea1cdd1c44949461/DeskPad/DeskPad-Bridging-Header.h#L1) |

Mira's measurement starts when the consumer accepts a frame and stops when
a sender write returns. Setbeam's Chrome probes time the presented frame.
[Mira profiler](https://github.com/mira-screen-share/sharer/blob/c990ab438b987a0740525b2a13d01f2901f8900c/src/performance_profiler.rs#L39-L94)

## Setbeam experiments

### Late viewers and keyframes

In 16 loopback Chrome joins per arm on the same generated 1080p image at
2 fps, every viewer displayed the next keyframe. Median WHEP POST, ICE and
peer-connection stages each took under 4 ms in both arms.

| Sparse keyframe threshold | Median first picture | First-picture range | Steady video RTP per viewer |
| --- | ---: | ---: | ---: |
| 1.9 s | 1,077 ms | 218–1,940 ms | 1.54 Mbps |
| 1.0 s | 550 ms | 125–980 ms | 3.24 Mbps |

Keep the existing cadence. The shorter threshold doubled steady RTP traffic.
For an on-demand design, the private MediaMTX API can observe a connected
reader for the current `live` publisher. A private inherited descriptor can
carry one pending request to FFmpeg. Bind each request to the publisher's
lifetime across Hold, Resume and Stop. The pinned MediaMTX exposes aggregate
RTCP counters. Typed loss feedback still needs a connection to the encoder.
[MediaMTX reader lifecycle](https://github.com/bluenviron/mediamtx/blob/914e39535ece709919ac325aaeed98d394ed9093/internal/servers/webrtc/session.go#L487-L604)
· [RTCP handling](https://github.com/bluenviron/mediamtx/blob/914e39535ece709919ac325aaeed98d394ed9093/internal/protocols/webrtc/outbound_track.go#L44-L75)
· [VideoToolbox keyframe mapping](https://github.com/FFmpeg/FFmpeg/blob/n9.0.2/libavcodec/videotoolboxenc.c#L2457-L2516)

The private descriptor prototype used synthetic 2 fps video. It selected
the next submitted frame for an independently decodable IDR and reached mux
input in 857 ms. The scheduled GOP at the same phase took 1,850 ms. The mux
packet followed after one more input frame. The writer-close and request
coalescing controls passed in that encoder test.

A follow-up used 12 phase-matched Chrome pairs on a generated sparse feed.
A request after MediaMTX reported an attached reader cut median first
picture from 1,254 to 765 ms. The RTP window rose from 1.516 to 1.857 Mbps.
The 2-second scheduled GOP stayed in place and ten additional IDRs were
sent. Two of those arrived after the viewer already had a picture. The
established viewer in each arm decoded 52 frames with zero reported drops.
The scratch driver used the relay's ordinary logs. Product API integration,
typed loss feedback, and physical viewers remain open.

### Stalled screen readers

A preliminary gate skipped raw inputs while the encoded pipe was backed up.
At 4K30 with a 400 ms blocked reader, peak pending bytes fell from 4.28 MiB
to 282 KiB and median time to the first fresh picture fell from 229 to 84 ms.
The oldest pending picture stayed about 410 ms old. Every unstalled 4K
control skipped one or two pictures with that early gate.

Requiring 67 ms of continuous pressure before skipping kept all 177 frames
in each of three healthy 4K30 controls. At 400 and 800 ms stalls, the next
fresh picture arrived in median 83 and 95 ms, respectively. All six stalls
recovered in the same encoder and FFmpeg processes. A deliberately blocked
writer with capture ticks stopped failed once after about 1,010 ms. These
tests used generated input and owned private pipes.

The sustained-pressure gate is now implemented in `aff8354`. The integrated
ScreenCaptureKit probe verified short pauses and private publisher recovery
under Hold using a generated window. [Integrated verification](../status.md#screen-publisher-backpressure-2026-11-29)

### Timestamped screen output

A 1 fps picture-loss reset kept the Matroska timeline and recovered for
established and late RTSP readers. With a generated format or geometry
change, FFmpeg could decode new in-band SPS/PPS while the original Matroska
track still reported the old configuration. The isolated fix in `fa64d3f`
retires the pipe on a mismatched sync configuration or geometry. A new
publisher refreshed the SDP and emitted a correct portrait track. Same-format
encoder resets retained their PTS. The candidate remains opt-in while real
display-mode changes and hardware viewers await qualification.

### Smaller encoder inputs

With prepared buffers for one generated scene, shrinking the input from 4K
to 1080p reduced input pixels by 75%, median VideoToolbox encode time by 73%,
and H.264 payload by 84% over four paired 30 fps runs. Both arms decoded all
120 pictures and preserved the moving card's geometry. The 1-pixel grid
disappeared in downsampling, and the 2- and 4-pixel grids kept 50% and 75% of
their 4K contrast. These figures cover encode submission through flush on
prepared buffers. Capture overhead and real on-set text remain separate tests.

## Setbeam constraints

- The private relay already gets one ScreenCaptureKit source and retains the
  latest raw picture before VideoToolbox. It also serves camera and external
  inputs. Guard encoded dependencies across stalls and keep local monitoring
  available while the audience is held or stopped.
- A viewer-triggered keyframe must reach the active audience publisher through
  a private, bounded path. A late join or loss event from one viewer should
  leave other viewers' playback and the private monitor usable. Test sender
  bitrate, keyframe sizes, and the healthy peer under asymmetric loss.
- Adopt smaller capture dimensions only with text and image-quality evidence.
  The operator's monitor can need the fine detail a lower-resolution copy
  removes. Keep native source size during the preview experiments.
- The external VideoToolbox trial is a separate CPU lead. The direct path
  changed full-range H.264 signaling, and the HEVC fixture had non-square
  pixels. Guard the active decoded format and qualify the actual encoded output
  before enabling that path for external feeds.
