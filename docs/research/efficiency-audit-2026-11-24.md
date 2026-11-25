# Setbeam efficiency audit

November 24, 2026 · Simpler v2 baseline at `12ca4f0` · `improve/efficiency-audit`

Move preview-reader retirement off the path of Hold and Stop, and cut
the current audience publisher immediately on Hold. The next changes
should start browser join as soon as state is known and reserve private
preview packet capacity after validation. Among the measured generated
4K H.264 roles, the direct VideoToolbox publisher had the largest CPU
reduction. Its startup and recovery work still needs qualification.

This audit uses checked source paths, isolated measurements on Austin's Mac,
and proposals with explicit verification gates. The run treats display and
camera inputs as peers. The largest measurements use synthetic media. Field
qualification still belongs in [hardware tests](../hardware-tests.md).
Thirty-six GPT-6.2 Sol xhigh agents contributed across waves of up to three.

## First implementation sequence

| Order | Change | Evidence and verification gate |
| --- | --- | --- |
| 1 | Remove preview shutdown from Hold and Stop, and retire the old publisher immediately on Hold | Two separate retirement waits surfaced under a stalled reader. The combined trial cut observed source packets at an attached RTSP guest in 86 ms. Keep the same link, confirmed held media, private playback and supervised cleanup in the gate. |
| 2 | Start watch-first join when the initial state arrives | Fresh Chrome and desktop WebKit Sample contexts reached a first picture sooner. Limit the trigger to a genuinely fresh unnamed tab. Verify approval, restored passes and actual viewer devices. |
| 3 | Reserve the validated private preview packet size | At matched 4K cadence, packaged app footprint fell from 814 to 125 MiB and the visible layer kept pace. Test app cancellation, input bounds, format changes and decoder recovery. |
| 4 | Enable VideoToolbox decode for compatible H.264 and HEVC | The pinned build compiles both software decoders and the VideoToolbox encoder. Measure preview and publisher independently. Keep the software path for Motion JPEG and unsupported profiles. |
| 5 | Reduce the always-on outgoing picture check | It has no persistent thumbnail and still decodes every compressed frame. Test a verified keyframe-based check and an on-demand chat capture. Keep the revision and decoder-generation fences. |
| 6 | Remove repeated Mac and gateway inventory work | Compare equal model publications, cached exact locality, and discovery limited to its owning picker. Test interface changes and actual remote peers to exercise the branches loopback skips. |
| 7 | Make viewer and collaboration costs proportional to change | Keep full state for a new or recovering client. Compare versioned chat, batched pointer snapshots and reduced playback startup work with Chrome, WebKit and the TV receiver. |

## Hold and Stop

`SessionModel.setAudienceHold` stops the outgoing decoder on the main actor
before revoking chat capture and calling the runtime. Stop also retires the
decoder before it submits the runtime stop. `ManagedChild.stop` sends TERM,
waits in 25 ms increments and escalates after two seconds. Hold additionally
waits for the runtime operation gate, which can be parked in controller I/O.
[Mac commands](../../Sources/SetbeamApp/SessionModel.swift#L1082) ·
[Child retirement](../../Sources/SetbeamCore/ManagedChild.swift#L103) ·
[Runtime transitions](../../Sources/SetbeamCore/MediaRuntime.swift#L450)

I compiled the checkout's `ManagedChild` with `swiftc -O` and ran a local child
through the packaged supervisor. It announced readiness, accepted TERM, and
waited the specified time before exiting. The table measures synchronous stop
wall time on the main actor. It isolates waiting and scheduling from Setbeam's
network, renderer, and media transitions.

| Fixture's TERM response | Samples | Median stop | Observed range |
| ---: | ---: | ---: | ---: |
| 0 ms | 10 | 30.2 ms | 25.8–35.8 ms |
| 15 ms | 10 | 33.1 ms | 25.4–35.3 ms |
| 80 ms | 10 | 108.1 ms | 92.2–122.8 ms |
| 350 ms | 10 | 368.3 ms | 358.8–388.0 ms |
| 3,000 ms | 3 | 2,010.8 ms | 2,003.6–2,026.3 ms |

A second test ran the ad-hoc signed Simpler v2 app in a separate preferences
suite and a loopback Sample session. It paused the owned outgoing decoder
with SIGSTOP in half the trials. Timings start when the AX helper begins
the action, including its lookup, and end at the first matching gateway
state. The gateway was checked about every 45 ms. There were three trials
per cell, with other work running on the Mac.

| Gateway change | Reader responding, median | Reader paused, median |
| --- | ---: | ---: |
| Hold reported | 440 ms | 2,663 ms |
| Old invite retired by Stop | 216 ms | 2,146 ms |

The app reported private playback after every trial. AXPress reported failure in
the paused cases even though the gateway changed state afterward. These
timings end at the control plane. Media-cutoff and held picture latency
need their own receiver observations.

A separate A/B moved outgoing decoder retirement onto a serial background
queue in a scratch app. It invalidated stale results on the main actor,
waited before starting a replacement and awaited retirement on normal Quit.
The two apps used the same packaged helpers and Sample media. Each case
paused the owned outgoing reader and ran four paired Chrome trials. The
observer checked changing decoded video pixels and audible-signal PCM
windows before attempting the action. Time starts at scoped AX helper
invocation.

| Chrome receiver metric | Current median | Background retirement median |
| --- | ---: | ---: |
| Hold to last changing picture | 2,138 ms | 114 ms |
| Hold to last PCM window above threshold | 2,215 ms | 149 ms |
| Stop to last changing picture | 2,073 ms | 56 ms |
| Stop to last PCM window above threshold | 2,139 ms | 111 ms |

All 16 cases ended in the expected browser state and detached after
the action, then held about 750 ms of observed quiet. Both apps kept
reporting private playback. Video timings use a browser frame callback
with a changing canvas hash. Audio timings use analyser windows, which
can extend past the last sample. These are Chrome receiver observations
on the same Mac. The RTSP Hold probe supplies separate held-media
evidence, and the physical acceptance run should time actual pixels
and sound. This trial covered retiring the preview reader. Runtime FIFO
delay still needs a separate candidate if it remains in the critical path.

The scratch app completed normal Quit in three further trials while the
paused decoder was still awaiting retirement after Stop. All six tracked
owned groups exited on each trial. The same pending-retirement case
cleared all six groups in three Force Quit trials as well. One other
Force Quit attempt timed out while preparing its Sample session and was
repeated. A separate startup Force Quit check cleared its four observed
groups.

The scratch app also resumed on the original link with advancing
private frames and a new outgoing decoder. Confirmed Hold appeared
3.63–4.50 seconds after the scoped AX action in three trials. The old
reader had exited by the time Resume became available. In two other
runs, Stop superseded a pending Resume and four seconds of owned-tree
sampling found only the private reader. One timing run reached the
terminal gateway state in 62 ms, then rotated the old URL to HTTP 404
in 1.90 seconds. Measure command, gateway state, credential retirement,
and media cutoff as separate events.

A direct guest exposed the publisher wait independently of Chrome's
quick detach. I compared three signed QA apps with two loopback Sample
trials per arm. Each paused its owned silent preview reader, then pressed
Hold while the same authorized RTSP guest received advancing video and
audio. The third app added the existing immediate publisher-stop policy
to Hold. Its outgoing preview retirement matched the second app.

| From the Hold action | Current | Preview retirement off main | Both changes |
| --- | ---: | ---: | ---: |
| Gateway reported Hold | 2,139 ms | 108 ms | 121 ms |
| Last original video access unit | 4,112 ms | 2,102 ms | 86 ms |
| Last original audio access unit | 4,112 ms | 2,102 ms | 86 ms |
| Attached RTSP reader reached EOF | 4,113 ms | 2,104 ms | 88 ms |

The unit clock observes flushed FFmpeg stream-copy output at the RTSP
reader. A read can contain both tracks. Wire arrival, displayed pixels
and decoded audio use different clocks. All six trials retained the
original link for Hold, kept native
private playback and cleared the owned process groups. The old-publisher
wait accounts for about two seconds in this comparison. With immediate
retirement, the Sample and simulated Pyro H media probes confirmed held
artwork, zero-valued decoded PCM, advancing private playback and media
process cleanup. Sample decoded restored source motion and audio on the
same link. The simulated Pyro H probe kept the link through source and
route recovery during Hold. An extended replay decoded 47 video frames,
20 distinct, and 96,000 stereo PCM frames on the original guest
credential after Resume. The upstream reader count stayed at one. The
successful capture rebased video to its first decoded frame and derived
audio timestamps from decoded sample count. Original RTP A/V timing
needs a separate check. Two earlier captures with the raw RTP
timeline missed the intended two-second sample-window checks. Three
Hold confirmations across the earlier Sample and simulated Pyro H runs
took 1.21–1.60 seconds after `hold.on`.
[Hold lifecycle](../../Sources/SetbeamCore/MediaRuntime.swift#L462) ·
[Existing immediate Stop](../../Sources/SetbeamCore/MediaRuntime.swift#L629)

Hold confirmation has its own latency after browser detachment. Across
11 local session timelines, `audience.available` followed `hold.on` by
3.018–3.604 seconds. Subtracting the logged frame age put the latest
advancing publisher report 3.017–3.181 seconds after `hold.on`. That
calculation gives the latest report only. Measure the old process exit
and replacement spawn to divide the preceding interval.

Four isolated launches of the held publisher per interval found the
MediaMTX path available about 38 ms after launch. Median first positive
FFmpeg frame progress was 1,014 ms at the current one-second report
interval and 263 ms at 250 ms. The fixture is fixed H.264 artwork with
stereo silence. Test a startup-only faster signal before adding
ongoing reporting work during Hold. Keep verified artwork, zero-valued
held PCM, the same link, and Resume gated on confirmed held media.
[Publisher reporting interval](../../Sources/SetbeamCore/MediaRuntime.swift#L280) ·
[Held output check](../../Sources/SetbeamProbe/HoldProbe.swift#L68)

The runtime also writes its Hold or Stop log record before retiring the
audience publisher. `SessionLog.record` does synchronous file operations
under its lock. Include log wall time in the cut trace. Test a blocked
local log writer to decide whether the marker should be timestamped
immediately and persisted after cutoff. Retain record order, permissions,
redaction and rotation. [Runtime command order](../../Sources/SetbeamCore/MediaRuntime.swift#L450) ·
[Session logging](../../Sources/SetbeamCore/SessionLog.swift#L36)

Fence stale generations and close the live attachment gate before any suspension.
Retire readers on a serialized owner that can be awaited on Quit. Stage and
test the media cutoff independently of old reader retirement. During forced
stalls verify the last outgoing source packet, first held image and silent
Opus, private cadence, existing-reader disconnect, and same-link Resume.
Measure runtime-gate wait separately. [Hold fixture](../../Sources/SetbeamProbe/HoldProbe.swift) ·
[Force Quit check](../../scripts/check-force-quit.py)

## Media decode, relay and capture

- **Three decoders run while Live.** The private viewer decodes `local`,
  the audience publisher decodes `local` before VideoToolbox encode, and
  the silent outgoing picture check decodes `live`. The publisher's
  timestamp filter runs after software decode, including at a 1 fps audience
  cap. The bundled build has the VideoToolbox framework and encoder, while
  its explicit component list omits H.264 and HEVC hardware accelerators.
  Check actual hardware frame formats. For direct decode-to-encode, gate on
  compatible even dimensions and a format the encoder can accept. Exercise
  damaged keyframes, a no-picture decoder, late input and 1 fps reconnection.
  The previous hardware experiment encountered damaged 4K burst input.
  [Runtime launch](../../Sources/SetbeamCore/MediaRuntime.swift#L566) ·
  [Audience contract](../../Sources/SetbeamCore/MediaOutputContract.swift#L37) ·
  [FFmpeg flags](../../scripts/build-runtime.sh#L41) ·
  [Earlier damaged-input trial](../verification-keyframe-bursts-2026-10-27.md#L101)
- **The outgoing size and rate limits apply after decoding.** Live starts the
  silent 384-pixel, 8 fps reader even without viewers. A keyframe-based check
  would still validate the actual output. Chat can request a fresh decode from
  that publisher generation. Benchmark first picture, age at capture,
  behavior after forced recovery, and low-rate input before changing readiness.
  [Preview activation](../../Sources/SetbeamApp/SessionModel.swift#L670) ·
  [Post-decode limits](../../Sources/SetbeamPreviewBridge/main.c#L116) ·
  [Capture gate](../../Sources/SetbeamApp/SessionModel.swift#L1191)
- **A 4K private preview moves 12,441,600 bytes of NV12 per frame.** At 30 fps
  the helper's raw output is 356 MiB/s, and at 60 fps it is 712 MiB/s.
  Those figures exclude copies inside the helper, pipe, Swift packet parser
  and pixel pool. Start with bytes copied, CPU time in each copy, and time
  blocked on the pipe. Prototype direct assembly into bounded transport
  storage or a supervised IOSurface handoff. Preserve PTS, sample aspect,
  color, the eight-surface budget across generations and two-window rendering.
  [Pipe records](../../Sources/SetbeamPreviewBridge/main.c#L26) ·
  [Swift packet assembly](../../Sources/SetbeamApp/PreviewProtocol.swift#L37) ·
  [Pool](../../Sources/SetbeamApp/PreviewPicturePool.swift#L20)

  An isolated optimized Swift probe fed the exact parser 120 synthetic
  frames per lap. The trial added one capacity reservation after header
  validation and verified frame dimensions, payload count and the final
  payload byte. Below are medians over nine recorded laps per case.
  Process CPU time is the comparison metric. A separate wall-time run
  was heavily contended, and the packet sizes here are test inputs.

  | 4K synthetic pipe chunks | Current parser CPU/frame | Reserved CPU/frame |
  | ---: | ---: | ---: |
  | 16 KiB | 1.39 ms | 0.24 ms |
  | 64 KiB | 1.36 ms | 0.21 ms |
  | 1 MiB | 1.65 ms | 0.25 ms |

  At 64 KiB and 30 fps the difference is about 34 ms of CPU per second
  for packet assembly. Test real pipe chunks, malformed headers and
  stalled renderers before adopting it. Size-based reservation can
  commit capacity earlier, so check physical footprint alongside CPU.
- **The playback scheduler wakes at 8 ms intervals.** Each decoder starts a
  timer, for up to 250 scheduled ticks per second across both in Live.
  Packet-driven wakeups plus a deadline for the next due sample could replace
  most ticks. When windows are hidden, keep the audio and freshness policy
  and skip redundant view delivery. Cache the fixed PCM format description
  and reuse C audio conversion buffers if allocation traces show pressure.
  Test mute and reanchor during audio backpressure and measure A/V error
  at low and full cadence.
  [Preview playback](../../Sources/SetbeamApp/NativePreview.swift#L173)

  A deterministic 12-second model compiled alongside the actual inbox
  selected 96 pictures for the 384 × 216 outgoing case with either
  policy. It counted 1,500 periodic decisions and 97 coalesced deadline
  decisions. Its 60 fps video and audio case also showed a failure mode
  for the redesign. An eager callback at every arrival plus display
  deadline counted 1,920 decisions, 28% above polling. Test the silent
  outgoing path first and count timer changes and actual wakeups as
  well as callback counts. The model establishes scheduling behavior
  for its synthetic arrival times.
- **Wait for a real path when an upstream is missing.** Network and incoming
  sources start a normalizing FFmpeg child against `source` regardless of
  availability. Audience retry can do the same against `local`. Once capped
  at ten seconds, an absent publisher can launch about six times a minute.
  Let MediaMTX keep upstream ownership. Gate a missing child on observed
  path readiness, wake promptly on recovery and treat a stalled running
  child separately. Keep Hold independent of that decision.
  [Publisher launch](../../Sources/SetbeamCore/MediaRuntime.swift#L324) ·
  [Recovery](../../Sources/SetbeamCore/MediaRuntime.swift#L826)
- **Consolidate the 500 ms health read.** While sharing the serialized operation
  gate covers two sequential MediaMTX API reads and JSON decoding. Check
  whether one bounded list read can preserve the same freshness and health
  signals. Publish visible state on change while retaining the independent
  process watchdog. Test a controller stall, Stop during an outstanding
  request, source startup and an audience generation replacement.
  [Health and observations](../../Sources/SetbeamCore/MediaRuntime.swift#L806)
- **Pre-encode Hold audio only if timing passes.** Hold already copies the
  H.264 artwork and encodes silent AAC to Opus each run. The media agent's
  three-loop fixture retained all 288 compressed video hashes and zero
  PCM with a pre-encoded Opus variant. A paced 200-packet clip decoded
  575,688 stereo frames compared with 576,000 today, consistent with an
  initial 312-sample pre-skip. RTSP and WebRTC seam timing and runtime CPU
  savings remain to be measured.
  [Hold publisher](../../Sources/SetbeamCore/MediaRuntime.swift#L569)

Retain upstream stream copy, the separate private and audience outputs, and
the queue budget that fixed dropped large keyframes. A narrower MediaMTX
writer queue needs per-reader loss and backlog evidence. A passthrough
audience route needs a separate contract for bitrate, cadence, changes in
source metadata and browser compatibility. The raw capture path has two
encodes because its high-detail private picture and browser-compatible
audience have different requirements. [Media architecture](../architecture.md#media-flow)

## VideoToolbox prototype checks

I rebuilt the pinned FFmpeg 9.0.2 in scratch with the existing options
and explicit H.264 and HEVC VideoToolbox decoders. The test preview
selected the VideoToolbox frame format and downloaded accepted frames
into the existing software output path. This still copies pixels. In
eight file cases, the first 24 video frames matched the software
decoder's pixel hashes, PTS, duration, shape and color/aspect metadata.
The cases covered generated 1080p and 4K H.264, and the shipped H.264
and HEVC compatibility clips, at source size and 384-pixel output.
The VideoToolbox frame format identifies the backend. The HEVC
session would need its hardware-use property checked to prove which
engine ran it.

The extra HEVC Main file also matched the software preview byte for
byte in both VideoToolbox paths. Main10 matched all 24 decoded frames
at source 10-bit precision after aligning the pixel formats. Its native
NV12 preview hashes differed. Three sampled frames kept identical
luma and had chroma differences of at most one 8-bit code value.
Thumbnail hashes and color, timing and geometry fields matched.
Keep a fidelity gate for native Main10 and test HDR display and actual
hardware use separately. Direct Baseline publishing remains a separate
eligibility check.

The initial 4K RTSP thumbnail join failed inside the decoder. Five
instrumented repeats started with an unflagged packet and all got
VideoToolbox status `-12909` before a picture. Five paired trials that
waited for the first key-flagged access unit on this closed-GOP source
all produced a picture. First-picture time in the five successful
starts ranged from 303 to 922 ms. This establishes a join failure and
a fixture-level remedy. Other H.264 and HEVC sources require verified random-access semantics. Keep parameter sets, test
open-GOP/B-picture input, and require a bounded software fallback for
unsupported profiles and damaged input during streaming.

The damaged-input tests distinguished two cases after valid startup.
With one whole P-reference access unit omitted, software and VideoToolbox
each emitted 119 of 120 thumbnail pictures and matched the clean image
again at the next IDR. Omitting one of four slices from reference picture
45 left software emitting all 120 and matching again at picture 60.
VideoToolbox emitted 45, reported decoder status `-12909` and exited
with process status 1 before the next IDR. These staged Annex B inputs resolve recovery by picture
number. They establish a concrete need to test fallback separately from
the startup keyframe gate.

One paced 1080p30 loopback test omitted a slice at 4.5 seconds. An
experiment supervisor observed the hardware helper exit and opened a
software reader on the same relay. The first fresh software picture
arrived 446 ms after the observed exit, and the original publisher
and MediaMTX source identity remained active. The standalone test
exercised a thumbnail reader and a video-only clip. Production needs
per-role fallback, with audio policy and freshness enforced on a real
source. Key the decision to a stable input epoch and observed format.
Every current publisher revision and preview generation changes during
replacement, so either by itself would clear a failure latch too early.
[Publisher revision](../../Sources/SetbeamCore/MediaRuntime.swift#L581) ·
[Decoder generation](../../Sources/SetbeamApp/NativePreview.swift#L70)

### Process CPU on generated loopback video

Austin's Mac is an Apple M6, Mac18,5, running macOS 27.0 build 26A425.
The input was a 30 fps H.264 pattern with a 48 kHz tone. Each case has
three shuffled-order runs, with ten measured seconds after a warm-up.
CPU is helper user plus system time as a percentage of one logical
core, using the Mac's timebase. A Python receiver continuously drained the preview pipe and counted
its records. The publisher was measured as a
separate loopback relay. Background load varied. These comparisons
exclude other app processes, hardware power and display work.

| Preview helper | 1080p30 CPU | 4K30 CPU | Emitted video cadence |
| --- | ---: | ---: | ---: |
| Current private, with audio | 8.2% | 21.2% | 30 fps |
| VideoToolbox private, keyframe-gated startup | 3.3% | 7.5% | 30 fps |
| Current silent outgoing | 7.6% | 18.0% | about 7.5 fps |
| VideoToolbox silent outgoing, keyframe-gated startup | 2.3% | 3.4% | about 7.5 fps |
| Software keyframes-only outgoing trial | 1.1% | 1.9% | about 1 fps |

At 4K, median first private pipe picture took 957 ms with software and
1,051 ms with the gated VideoToolbox trial. The thin outgoing cases took
873 ms and 1,079 ms respectively. The 1 fps proof reader requires separate chat capture
and readiness rules, including freshness over a long draft.
[Current chat attachment fence](../../Sources/SetbeamApp/SessionModel.swift#L1178)

| Audience publisher | Current decode and encode CPU | Hardware decode with host download | Direct VideoToolbox frame handoff |
| --- | ---: | ---: | ---: |
| 1080p30 input → 30 fps | 8.9% | 4.7% | 2.9% |
| 1080p30 input → 1 fps | 6.9% | 2.3% | 2.0% |
| 4K30 input → 30 fps | 21.6% | 11.9% | 3.0% |
| 4K30 input → 1 fps | 15.9% | 3.0% | 1.8% |

The direct trial handed a VideoToolbox-backed frame to the bundled
encoder while retaining the audience cadence filter. The input
dimensions were even and the decoded video was 8-bit. Independent
RTSP inspection reported Baseline H.264 at the expected dimensions
with Opus and video-range BT.709. At 4K30 the publisher's physical
footprint medians were 131.9 MiB current, 113.5 MiB downloaded and
23.8 MiB direct. The values describe this one process. The first
FFmpeg progress record is a reporting marker with a one-second
interval. Measure first displayed frame separately at the receiver.

All 24 publisher trials with a hardware decoder logged decode warnings
before RTSP output opened, and none after that marker. All 24 reported advancing output and produced inspectable streams in the
observed window. Add an explicit
startup gate and test damaged input, renewal and unsupported formats
before enabling it. Restore the existing ceil-to-even and pixel-format
guard in the software arm. A direct frame path has to prove compatible
color, format and geometry before admitting each source. Test both
helpers in parallel under 4K camera and screen workloads to check
shared media-engine headroom.
[Audience arguments](../../Sources/SetbeamCore/MediaOutputContract.swift#L37)

The mapped-plane trial retained the same decode and first-keyframe gate.
In three paired 4K private trials, reading directly from the mapped
VideoToolbox planes reduced helper CPU from 7.4% to 6.0% of one core
and footprint from 46.6 to 32.8 MiB. Both emitted about 30 fps. The
raw pipe and the app's IOSurface copy still ran in both cases. Test
mapped range/color metadata and keep a transfer fallback for formats
that cannot be mapped.

### Concurrent 4K30 pipeline

Three 14-second trials per arm ran one generated sender, one MediaMTX,
the audience publisher, the private audio/video preview and the
outgoing thumbnail preview simultaneously. The trial used direct
VideoToolbox frames in the publisher, gated mapped frames for the
private preview, and gated hardware decode for the outgoing preview.
Both pipes drained into the probe. The measured CPU belongs to these
five media processes. Native rendering, browser decode and device
power need separate measurement.

| Combined media processes | Current | VideoToolbox trial |
| --- | ---: | ---: |
| Median CPU, one logical core | 66.4% | 17.0% |
| Median physical footprint | 281 MiB | 126 MiB |

Both arms checked decoded preview and publisher progress, expected
audience format and a publisher replacement. The private picture
advanced while the audience publisher was stopped. The same source
sender and private decoder stayed active when sharing output resumed.
The owned group audit passed each time. This is an RTSP fixture with
scope limited to the tested 8-bit H.264 input path. Test source modes,
real viewers, transition timing and fallback before broader use.

## 4K preview footprint

A packaged 4K QA app with the standard parser measured 799 MiB median
physical footprint over 40 seconds of Live with no viewers and 765 MiB
over 40 seconds of private playback after Stop. Peaks were 866 and
873 MiB. These numbers are the app process, separate from helper
footprint and Chrome RSS. The added `vmmap -summary` command timed out
after 20 seconds, after both sampling windows had completed.

The 30-second headless live trial also used 800–824 MiB during
warm-up, without a display layer. It fell to 35 MiB during the
forced source stall and returned above 800 MiB when private frames
resumed. That makes active private preview important to the diagnosis.
The earlier memory investigation found mostly dirty large allocations
in comparable 4K tests with a much smaller live heap. The historical
cumulative encoded-pipe retention defect has its own distinct cause and fix.
[Earlier memory investigation](../verification-memory-2026-11-11.md#L84)

The known packed picture ownership is about 47.5 MiB for two queued,
one assembling and one converting 4K frame, plus up to about 94.9 MiB
in eight leased private surfaces before stride and allocator overhead.
The outgoing thumbnail contributes about 0.95 MiB/s of raw pipe payload
at eight frames per second, and its compressed decode is separate.
Compare reading the raw pipe, assembling and dropping packets, retaining
the inbox and making pooled pictures. Sample live and reserved malloc
beside physical footprint. Prove bounded reuse through a stalled
renderer and a decoder replacement before adopting it.
[Inbox limits](../../Sources/SetbeamApp/PreviewProtocol.swift#L126) ·
[Surface leases](../../Sources/SetbeamApp/PreviewPicturePool.swift#L20)

A second packaged-app comparison alternated three 40-second trials
per arm, with Live and zero viewers. After validating a header, the
trial reserved the known payload size before appending any chunks.
Both apps used identical generated media and helper files, and wrote
the same test telemetry. Each footprint entry below is the median of
the three trial medians. This is app CPU and physical footprint. The
compared runs shared the Mac with other work.

| 4K app metric | Current parser | Reserved payload |
| --- | ---: | ---: |
| Median physical footprint | 822 MiB | 122 MiB |
| Median trial peak | 871 MiB | 134 MiB |
| Process CPU, one logical core | 24.0% | 14.1% |
| Parsed video pictures per second | 29.9 | 24.4 |
| Published video pictures per second | 27.4 | 21.7 |

Throughput varied across trials. Even the lowest current trial median
was 682 MiB, and the highest reservation trial median was 133 MiB.
One nearly matched pair parsed 29.87 and 29.20 fps while using 822 and
133 MiB. A lower-load repeat used two alternated 35-second paired trials
and added the visible main-layer count.

| Matched-cadence app repeat | Current parser | Reserved payload |
| --- | ---: | ---: |
| Median physical footprint | 814 MiB | 125 MiB |
| Process CPU, one logical core | 24.5% | 17.3% |
| Parsed pictures per second | 30.01 | 29.88 |
| Published and main-layer-accepted pictures per second | 28.88 | 29.33 |

In the first pair the layer accepted 29.28 fps in both apps. In the
second it accepted 28.48 and 29.37 fps. Those are layer enqueue counts.
Validate malformed headers, partial payloads, audio mute epochs and
decoder recovery, and compare other formats before rollout.

The isolated pipe trial ran three 16-second laps per arm with paced
3840 × 2160 SBPF records. All nine laps validated all 480 frame headers,
timestamps and payload edges. Both parsers used the production
`FileHandle.availableData` pattern. The direct drain used one reusable
POSIX buffer and provides a pipeline-cost reference.

| 4K pipe receiver | Steady cadence | Reader CPU | Physical footprint across trial medians |
| --- | ---: | ---: | ---: |
| Current parser | 30.0 fps | 14.7% | 77–599 MiB |
| Header-sized reservation | 30.0 fps | 9.8% | 13.9 MiB |
| Reusable drain reference | 30.0 fps | 3.0% | 13.8 MiB |

The standalone receiver reproduced the footprint difference before any
Core Video or display buffer was involved. The difference persisted at
matched pipe throughput. Compare the app-visible cadence separately.

The reserved parser then completed 20 minutes of the same synthetic
pipe input. It validated all 36,000 frames at 30.0 fps, passing 417.14
GiB of NV12 payload. The reader used 8.73% of one core and reached a
14.14 MiB physical peak. First and final quarter means were 13.91 and
14.06 MiB. The stand-alone pipe result covers packet handling before
display and rendering.

The allocation bounds probe covered ten fresh parser processes. A
validated 8K header reserved 96 MiB with an immediate physical increase
of 48 KiB. Reading 64 KiB of payload and then reaching EOF left the
reserve live until parser destruction, with a measured 112 KiB physical
increase. Both parsers emitted zero incomplete records and rejected
oversized or inconsistent headers. Those results describe the parser
in a standalone process. Verify the app's EOF, cancellation and decoder
retirement paths through the same cases.

The first longer 4K run stopped roughly one minute into live playback.
Its ten warm-up samples peaked at 733 MiB. A later sample reached
835 MiB and tripped the 96 MiB growth guard. That sample recorded
about 30 MiB live and 72 MiB reserved in the malloc statistics. The
repeat sampled 60 seconds of warm-up and kept the same absolute
footprint, growth and trend limits.

The repeat passed all 7,200 live seconds in 7,345 seconds including
setup and transitions. It used the baseline headless app test host,
the matching Simpler v2 helpers, one generated 4K30 source with tone,
and two independent 3840 × 2160 Chrome playback contexts. Across the
three Live intervals, native publication counters advanced at
27.5–29.5 fps. Chrome total-frame counters advanced at 28.9–29.9 fps,
with separate moving-picture checks. The audience and source helpers
recovered from deliberate stalls in 14.94 and 18.86 seconds. Hold
produced a zero peak across 24,000 stereo PCM frames. After Stop both
viewers detached, the private preview advanced another 60 frames,
and all 29 tracked media processes exited. Both completion markers
and the runner exit status were verified.

| Sustained baseline runtime | Measured result |
| --- | ---: |
| Native host steady median / peak physical footprint | 644.1 / 840.8 MiB |
| Native host first / final quarter mean | 654.2 / 626.0 MiB |
| Aggregate media helper peak physical footprint | 478.5 MiB |
| Aggregate Chrome peak RSS | 906.4 MiB |
| Host live / reserved malloc peaks | 43.6 / 109.5 MiB |

The headless evidence directory is `sharing-soak.9S8OUU` under the
scratch runner's `build/logs`. The 4K fixture and extra allocator
sampling were limited to that audit runner. The corresponding failed
run is `sharing-soak.JxanZ2`.

## Source capture and transmitters

- **Remove per-fragment dictionary copies in Accsoon ingest.** The assembler
  pulls a message value out of a dictionary, updates its nested fragments
  and puts the value back. Larger incomplete messages copy more entries
  as they grow. Give one receive queue mutable ownership of each message
  and keep the packet, byte and age bounds. Compare ordered, reordered,
  missing and resent fragments, exact audio and HEVC access units, and
  ACK and NAK timing before measuring an actual transmitter.
  [Fragment assembler](../../Sources/SetbeamCore/AccsoonReceiver.swift#L591)

  The capture agent compared the exact production function with a
  queue-owned storage trial compiled using `swiftc -O`. Each lap fed
  4,096 prebuilt 1,200-byte fragments in reverse index order and compared
  each emitted message byte-for-byte. Medians of seven alternating
  paired laps measure process CPU for assembly.

  | Fragments per message | Current assembler | Queue-owned trial |
  | ---: | ---: | ---: |
  | 1 | 2.85 ms | 2.87 ms |
  | 32 | 2.37 ms | 1.33 ms |
  | 128 | 4.30 ms | 1.37 ms |
  | 512 | 15.64 ms | 1.56 ms |
  | 1,024 | 31.01 ms | 1.44 ms |
- **Reuse Accsoon receive and repacketization storage.** UDP and TCP
  recreate 64 KiB scratch buffers during the polling loop. HEVC output
  creates a NAL, a fragment payload and a final RTP packet along the same
  path. Reuse owned scratch and packet ranges, validate a whole access unit
  before publishing it, and preserve the 8 and 16 MiB bounds and parameter
  set replay. [Socket receive](../../Sources/SetbeamCore/AccsoonReceiver.swift#L346) ·
  [RTP assembly](../../Sources/SetbeamCore/AccsoonReceiver.swift#L648)
- **Measure the USB/camera path before changing format.** The pinned
  AVFoundation demuxer copies the retained pixel buffer into an AVPacket
  while holding its capture lock. The software frame then copies into the
  VideoToolbox input pool. Two packed 4K30 8-bit 4:2:0 payload copies
  account for about 746 MB/s of payload, or 1.49 GB/s of reads plus writes.
  This is a byte count. Try releasing the capture lock before copying
  a retained frame, and measure native NV12 before adding a supervised
  direct CVPixelBuffer-to-encoder route. Keep exact device identity,
  pixel-format fallback, original cadence and timestamps, audio selection
  and permissions. Test multiple HDMI/USB devices and 1080p, 4K and 60 Hz.
  [Capture arguments](../../Sources/SetbeamCore/MediaRuntime.swift#L243) ·
  [Pinned AVFoundation patch](../../scripts/patch-avfoundation.py)
- **Reduce window cursor highlight work.** A qualifying frame can query
  Quartz window inventory, process identity and AppKit hit tests on the
  main actor. Drawing the ring also copies the complete NV12 frame before
  touching a small area. At 4K30 that copy carries 373 MB/s of payload.
  Measure the main-actor query and capture-queue copy separately. Cache
  only a freshly validated unchanged composition, and test hit testing,
  click-through panels, overlays, display changes, idle windows and 1 fps.
  [Window hit testing](../../Sources/SetbeamCore/PresenterCursorHighlight.swift#L151) ·
  [NV12 copy](../../Sources/SetbeamCore/PresenterCursorHighlight.swift#L214)
- **Bound the path from hardware encode to the pipe.** ScreenEncoder
  builds an AVCC temporary and then Annex B before applying the keyframe
  budget. A measured faster converter can reserve the output, read
  segmented CoreMedia buffers correctly and skip stale generations before
  conversion. The partial-write path copies the outstanding tail when
  another access unit arrives. Measure whether a bounded FIFO with
  offsets and vectored writes helps. Retain byte order, keyframe
  limits, parameter sets and existing stall handling.
  [Annex B conversion](../../Sources/SetbeamCore/ScreenEncoder.swift#L103) ·
  [Pipe writer](../../Sources/SetbeamCore/VideoPipeWriter.swift#L23)
- **Separate capture callbacks when the encoder blocks.** ScreenCaptureKit
  callbacks, VideoToolbox submissions, cursor work and pipe draining
  share a queue. Count long submits and scheduling slip. If they coincide
  with dropped or late frames, trial a bounded latest-picture handoff
  that retires stale generations. SetRelay's live analysis code uses
  one active and one pending item with generation checks. Preserve blank
  and suspended capture, idle-screen picture continuity and 1 fps input.
  [Capture queue](../../Sources/SetbeamCore/MacScreenCapture.swift#L213)
- **Profile Pyro H relay wakeups before changing the route check.**
  The scoped relay polls its socket and revalidates the selected
  interface, address and BSSID. It also buffers and copies TCP data
  while checking RTSP boundaries. A wakeable I/O path and direct forwarding
  of validated RTP records could reduce repeated polling and copies.
  Preserve redirect rejection, exact route identity and the current
  cutoff on network loss. Test fragmented TCP input and prove one
  upstream reader, then repeat on the exact transmitter.
  [Scoped Pyro H loop](../../Sources/SetbeamCore/PyroHPlayback.swift#L34) ·
  [Forwarding](../../Sources/SetbeamCore/PyroHPlayback.swift#L126)

### Keep the media boundaries while measuring simpler gains

The ScreenCaptureKit encoder already uses Baseline H.264 with a
resolution-and-rate-based target, about 83 Mb/s at 4K30. The USB
capture path uses High profile at a 40 Mb/s target. Browser passthrough
needs the actual bitrate, cadence, keyframe and color contract even
when the source already says Baseline.
[Screen encoder](../../Sources/SetbeamCore/ScreenEncoder.swift#L73) ·
[USB output contract](../../Sources/SetbeamCore/MediaOutputContract.swift#L50)

If private transport costs stay high after reservation and mapping,
try a source-native screen tap on the exact post-cursor picture sent to
the encoder. Use independent bounded storage so renderers cannot retain
ScreenCaptureKit's producer queue. Give this picture its own readiness.
The private tap could display while a later relay stage is still opening.
Keep the verified encoded route for audience and sample checks. Apply
the same principle separately to camera, with AVFoundation ownership,
device permission and audio clocks intact.
[Capture frame selection](../../Sources/SetbeamCore/MacScreenCapture.swift#L282)

A shared compressed-source decoder would add a dependency between the
private view and Live. Compare it only if the independent fast paths
leave meaningful duplicate cost. Its audience encoder must remain
independently stoppable and accept bounded same-epoch surface leases
and audio. Verify that a slow audience never blocks the private feed,
and keep the compressed private relay as a fallback where needed.

## Mac idle and operator work

- **Publish shared state only when it changes.** The stable stopped tick writes
  two nil window fields and a false pointer field. Each third tick writes
  capture, display and network arrays. During monitoring a half-second
  snapshot writes up to seven `@Published` fields or structs before the pointer
  update. An isolated Combine probe emitted three notifications for an equal
  Boolean, equal nil and no-op mutation. SwiftUI can coalesce those notices.
  Floating controls queue a callback before their equality check. Keep the
  private freshness timeline current and publish the derived state when
  it changes. SetRelay's equal-roster guard is a useful precedent.
  [Model poll and apply](../../Sources/SetbeamApp/SessionModel.swift#L629) ·
  [Floating controls](../../Sources/SetbeamApp/FloatingPreviewControls.swift#L42)
- **Give each discovery pass one owner.** The chooser leaves Wireless and
  stops discovery, then the app poll can reopen the Accsoon listener on any
  chooser tab. Its idle receive timeout is 250 ms. Scope the listen loop to
  Wireless and leave active receiver observations independent. Full window
  inventory also runs across tabs, and a saved window's availability can
  synchronously enumerate Quartz windows in the body. Move exact saved-window
  refresh outside the body, and retain its PID-start identity on reconnect.
  Pause covered empty-stage thumbnails and use the visible tiles as capture
  targets. [Chooser lifecycle](../../Sources/SetbeamApp/SourceChooser.swift#L59) ·
  [Saved window availability](../../Sources/SetbeamApp/SourceChooser.swift#L378) ·
  [Accsoon discovery socket](../../Sources/SetbeamCore/AccsoonDiscovery.swift#L127)
- **Keep periodic inventory off the main actor.** Three AVFoundation
  discovery sessions and Mac display enumeration run every three seconds.
  The same work queries interface metadata in the sort comparator. Build
  one descriptor table per refresh, move the snapshot creation off-main and
  refresh on relevant notifications. Preserve direct validation before
  Wi-Fi or invitation changes. Verify startup, sleep/wake, DHCP renewal and
  route identity on the same interface.
  [Capture inventory](../../Sources/SetbeamCore/CaptureDiscovery.swift#L6) ·
  [Network inventory](../../Sources/SetbeamCore/NetworkAddress.swift#L50)
- **Suspend unused picture subscribers.** The floating picture is already
  shared from the private decoder, and hidden layers already decline frames.
  Its retained closed-window subscription and controls can still wake.
  The main view can use the floating window's direct AppKit delivery and
  publish aspect or availability changes separately. Test hidden/restored
  windows, the double-monitor case and cross-display drag.
  [Native floating window](../../Sources/SetbeamApp/FloatingPreview.swift#L68) ·
  [Main preview](../../Sources/SetbeamApp/PlayerView.swift#L5) ·
  [Hidden layer behavior](../../Sources/SetbeamApp/PictureLayerView.swift#L81)

- **Reduce repeated presentation work in People and Chat.** The compact
  People card can rebuild its invitation and re-read gateway binding up
  to seven times per body evaluation. A network label or copy help can
  also enumerate interfaces synchronously. Pass one presentation snapshot
  with cached interface descriptors and revalidate before copy, print
  or admission. QR rendering already runs by payload identity. Measure
  its fresh Core Image context and same-payload remounts before caching
  across surfaces, and only show an image matching the current binding.
  Chat already has a lazy list and bounded image cache. Index parent
  replies and format time once per visible row, then publish an image
  cache change in one update. Verify superseded invites, code decoding,
  attachment eviction, focus and scroll behavior.
  [People card](../../Sources/SetbeamApp/SharingPanel.swift#L104) ·
  [QR task](../../Sources/SetbeamApp/MainView.swift#L331) ·
  [Chat rows](../../Sources/SetbeamApp/SessionChatView.swift#L208)
- **Update the source-display pointer panel on change.** Stable Live
  reconciliation can repeatedly resolve the same display and order the
  panel forward, even when geometry and excluded capture membership
  stay equal. Measure calls, memoize that membership and reapply ordering
  on actual display or Space changes. Verify click-through behavior,
  exclusion, and removal on Hold and Stop.
  [Model reconciliation](../../Sources/SetbeamApp/SessionModel.swift#L368) ·
  [Pointer panel](../../Sources/SetbeamApp/SourceDisplayPointers.swift#L11)

## Audio

- Have the permanently silent outgoing helper negotiate video only.
  It skips opening an Opus decoder today, but accepts and probes the
  audio track. Test the pinned RTSP demuxer's video-only option before
  applying it to that established reader. Keep the independent audio
  track and guest Hold silence checks.
  [Preview helper setup](../../Sources/SetbeamPreviewBridge/main.c#L80)
- Local mute still decodes, converts and pipes approximately 375 KiB/s
  of stereo PCM before headers when the source has sound. Let the app
  skip copying validated muted records, then decide if a bounded command
  to suppress pipe PCM earns its cost. Preserve audio-presence metadata,
  an Opus decoder's state and the original video connection. Require a
  generation or acknowledgment across mute/unmute so old pending PCM
  cannot sound after reanchor. Share the immutable native PCM format
  and reuse the bridge conversion allocation. Schedule only due audio
  or necessary renderer recovery when Sound is enabled.
  [Default local mute](../../Sources/SetbeamApp/SessionModel.swift#L247) ·
  [Pipe consumption](../../Sources/SetbeamApp/NativePreview.swift#L205) ·
  [Bridge conversion](../../Sources/SetbeamPreviewBridge/main.c#L168)
- The AVFoundation capture adapter gives audio a one-sample pending
  slot behind a video-first read under the shared lock. At 4K measure
  callback wait, overwritten audio and PTS gaps before changing depth.
  First compare retaining the frame under the lock and copying after
  release. Use separated stereo tones and a video cue to verify PTS,
  channel separation and audible alignment. Browser mute and TV Sound
  remain local playback controls.
  [Capture mode selection](../../Sources/SetbeamCore/MediaRuntime.swift#L243) ·
  [Browser sound](../../Sources/SetbeamApp/Resources/viewer.js#L323)

## Gateway and collaboration

- **Memoize exact viewer locality.** A remote join or heartbeat calls
  `NetworkAddress.available()` on the serial gateway queue just to tell
  whether the peer is this Mac. An optimized standalone build of the
  checkout's full inventory took 13.7 ms median and 34.7 ms p95 over
  30 warm calls on the shared Mac, with 10.1 ms median process CPU.
  Loopback skips the scan. At a three-second heartbeat cadence, 16
  remote clients produce about 5.3 scans per second. Reuse a snapshot of
  eligible addresses and refresh on changes to the network. Test aliases,
  renewal and a second device. Keep authorization independent of the
  locality label. [Gateway classification](../../Sources/SetbeamCore/ViewerGateway.swift#L634) ·
  [Inventory](../../Sources/SetbeamCore/NetworkAddress.swift#L50)
- **Version chat history per admitted viewer.** Polling fetches the whole
  history every two seconds with chat open and every five with it closed.
  Native chat computes a full projection every second. Encoding a
  full synthetic history using the checkout's Swift types produced
  84,717 bytes. It used 100 messages of 500 ASCII bytes, 99 replies,
  17 recurring authors and two reaction types per row. At two seconds
  per poll, that is 145.4 MiB/hour per browser for unchanged bodies.
  Over 31 batches of ten calls, projection plus JSON used 0.543 ms
  median thread CPU per call and 0.575 ms p95. Projection alone used
  0.028 ms median. This standalone result covers the data work before
  lock wait, sockets and browser processing. Return an unchanged response
  with admission checked, or piggyback a change version on a pass-scoped
  heartbeat. Increment it for posts, edits to reaction state, moderation,
  deletion and attachment expiry. Retain a full snapshot path for old
  clients and recovery. [Browser chat](../../Sources/SetbeamApp/Resources/chat.js#L85) ·
  [Gateway chat](../../Sources/SetbeamCore/ViewerGateway+Chat.swift#L56) ·
  [Operator projection](../../Sources/SetbeamApp/SessionModel.swift#L1156)
- **Send pointer snapshots where they changed.** Pings, ignored moves,
  equal runtime updates and pending-send completion can all schedule a
  flush. At 16 moving participants the gateway filters and encodes 15 peer
  rows per recipient. A sustained 33 ms scenario with synthetic positions
  estimates 6.52 Mb/s aggregate JSON payload before framing. Track
  visible changes and expiry, and keep a per-client delivery version.
  Share encoded rows while preserving client-specific own-pointer
  exclusion for old clients. Compare bytes and lock hold for 1, 8 and
  16 moving peers, plus an idle group and a delayed reader.
  [Gateway dispatch](../../Sources/SetbeamCore/ViewerGateway.swift#L151) ·
  [Pointer receive](../../Sources/SetbeamCore/ViewerGateway+Presence.swift#L122) ·
  [Pointer send](../../Sources/SetbeamCore/ViewerGateway+Presence.swift#L221)
- **Keep attachment ImageIO off interaction and socket queues.** The
  operator capture already encodes away from the main actor. Send
  synchronously validates and can recompress that JPEG again. Remote
  sanitation runs outside the lock on the serial gateway queue and can
  try several sizes and quality levels. Use bounded work and recheck
  admission, session identity and current publisher revision when the
  result returns. Verify that Hold remains prompt while normal attachments
  are being sent. [Native capture](../../Sources/SetbeamApp/SessionModel.swift#L1191) ·
  [Gateway post](../../Sources/SetbeamCore/ViewerGateway+Chat.swift#L9) ·
  [JPEG preparation](../../Sources/SetbeamCore/SessionChat.swift#L174)

## Browser startup and viewer activity

- **Join as soon as the first authoritative state allows it.** A new unnamed
  viewer currently calls `join` before `state.json` completes. The successful
  reply marks state known but does not call `join`, so the viewer ordinarily
  waits for the 1.5-second periodic tick. Start the eligible watch-first join
  when the state lands. Preserve the Ask first gate and pass reuse, and test
  both ordering directions for initial HTTP and SSE. In a no-file Node VM
  using the current source, a fresh browser made only `state.json` before
  the first tick. Calling the guarded join once after the first accepted
  state brought join, config and heartbeat forward in the trial. With
  Ask first on, it showed Ask to join and made no join or config request.
  This measures event ordering.
  [Startup](../../Sources/SetbeamApp/Resources/viewer.js#L950) ·
  [Join guard](../../Sources/SetbeamApp/Resources/viewer.js#L640) ·
  [Existing timed mock](../../scripts/check-viewer-recovery.js#L488)
- **Skip generic SDP probes for the Setbeam reader contract.** The reader
  starts three short-lived peer connections to probe stereo PCMA/PCMU,
  multiopus and L16 before the actual WHEP peer. The audience currently
  publishes H.264 Baseline and optional stereo Opus. Test one peer per
  startup and rebuild, retaining required normal Opus handling and any
  fallback for generic readers. Time config, SDP work, application OPTIONS,
  offer POST, ICE and first decoded frame separately. The gateway returns
  configuration and the browser exchanges WHEP directly with MediaMTX.
  [Probe setup](../../Sources/SetbeamApp/Resources/reader.js#L66) ·
  [Codec probes](../../Sources/SetbeamApp/Resources/reader.js#L438) ·
  [Gateway configuration](../../Sources/SetbeamCore/ViewerGateway.swift#L597)
- **Compress the static allowlist.** Seven shipped viewer assets total
  171,328 bytes and compress to 46,536 bytes with gzip level 6, a 73%
  reduction in payload. SetRelay's Swift server caches representations
  separately. Precompress or cache once in Setbeam, negotiate encoding
  and keep admission checks and dynamic no-store responses. Measure cold
  and warm startup separately, including parsing and WHEP.
  [Asset loading](../../Sources/SetbeamApp/AppAssets.swift#L19) ·
  [Gateway static routes](../../Sources/SetbeamCore/ViewerGateway.swift)
- **Measure and cache pointer geometry.** Receiving a snapshot changes marker
  positions then reads picture bounds within the marker loop. At the
  participant limit and 33 ms flush cadence this can be about 455 geometry
  reads per viewer per second. A source-based VM test got 450 bound reads
  and 900 marker-position writes from 30 snapshots of 15 peers, with one
  changing peer. Measure once per geometry change and batch
  marker writes. Verify fullscreen, rotation, letterbox, same-pass recovery,
  local pointer accuracy and expiry. [Pointer placement](../../Sources/SetbeamApp/Resources/pointers.js#L144)
- **Keep periodic health separate from unchanged UI.** The 1.5-second
  reconcile tick reaches full UI update even when state stays equal. The
  decoded frame callback already updates the frame clock without rebuilding
  the DOM. The Node VM saw zero writes from 450 frame callbacks, and
  145 player property writes from ten steady live ticks over 15 seconds.
  Of those writes 143 repeated the existing value. The hidden fixture
  still wrote 130 properties. Keep heartbeat, recovery, decoder fallback, hidden behavior and
  Picture in Picture state while reducing repeated style and property writes.
  [UI update](../../Sources/SetbeamApp/Resources/viewer.js#L205) ·
  [Frame progress](../../Sources/SetbeamApp/Resources/viewer.js#L388) ·
  [Periodic reconciliation](../../Sources/SetbeamApp/Resources/viewer.js#L916)

- **Combine pending status requests.** A pending browser fixture made 40
  state GETs and 40 join POSTs in 60 seconds, with no config or SSE. Let
  the existing admitted-session setup remain separate and test a
  pass-scoped pending wait or report richer status with join. Protect short
  approval response time and finish held requests on cancellation or Stop.
  [Join polling](../../Sources/SetbeamApp/Resources/viewer.js#L640) ·
  [State polling](../../Sources/SetbeamApp/Resources/viewer.js#L877)
- **Load chat images near the list viewport.** With eight retained frame
  attachments the list can request up to 1 MiB of JPEG payload for 64 × 36
  cells, including offscreen rows. A changed history currently searches
  for a reply target in every row. Index IDs once, update changed rows
  and fetch thumbnails near the visible list. Keep the explicit full
  attachment open, ensure WebKit's embedded/offscreen cases, and verify
  attachment removal while a fetch is outstanding.
  [Chat rows and attachments](../../Sources/SetbeamApp/Resources/chat.js#L340) ·
  [Frame limits](../../Sources/SetbeamCore/SessionChat.swift#L71)
- **Measure retry overlap and viewer effects before changing behavior.**
  The inner reader retries after a negotiation can time out, while the
  outer viewer also schedules a stale-frame replacement. Instrument
  overlapping peer construction and late POST settlement under a stalled
  answer. Keep the late-session cleanup. Test the 64 × 64 keep-awake
  clip across reconnect, Hold, audio prompts and Picture in Picture on
  an actual HTTP LAN route. A loopback browser run exercises different
  wake-lock eligibility. Check effect cost before trading the viewer's
  backdrop blur for a static tint.
  [Reader lifecycle](../../Sources/SetbeamApp/Resources/reader.js) ·
  [Viewer recovery](../../Sources/SetbeamApp/Resources/viewer.js#L388) ·
  [Wake clip](../../Sources/SetbeamApp/Resources/keepawake.js)

### Chrome first-picture trial

An isolated packaged Sample session used six fresh Chrome contexts per
variant. All variants intercepted the same two script responses locally.
The first-picture timer was Chrome's first video frame callback after
navigation. The trial changed only when the existing guarded join runs.
A third arm also disabled the three extra codec probes.

| Browser variant | Median first frame | Observed range | Median state reply to join | Peers created each time |
| --- | ---: | ---: | ---: | ---: |
| Current | 2,291 ms | 1,605–2,698 ms | 1,456 ms | 4 |
| Join on first accepted state | 638 ms | 411–1,310 ms | 1.3 ms | 4 |
| Immediate join with extra probes disabled | 677 ms | 531–907 ms | 2.4 ms | 1 |

The first-state change is the demonstrated startup saving. Skipping the
probes reliably removed three peer constructions. This small trial
showed overlapping first-picture timings for the two immediate-join arms.
The real browser timings cover the open Sample path. The approval-on
ordering check used the scripted VM. Verify actual Safari viewers,
restored passes, video-only and stereo negotiation and changes
in approval or publisher identity while the tab loads.

The timing builds called the existing join guard on the first state.
Offline ordering tests found a duplicate same-pass resume when its
Pending response beat that state. Restrict the new kickoff to a tab
that had been waiting for state, with no known pass, ask or viewer name.
Evaluate that condition before committing the first accepted state,
then keep terminal-state and media-reset handling ahead of join. This
version passed 85 VM checks, including the 73 existing checks and
added approval-change, pending, duplication and restoration cases.
In a packaged loopback session with Ask first actually enabled, a
fresh Chrome tab using that guard made zero join or playback requests
before the explicit Ask action. It then sent its intended ask, reached
Pending and made no config or WHEP request while pending.

Desktop WKWebView also reproduced the first-state gain in fresh ephemeral
contexts against the packaged Sample. The current median was 2,499 ms
over six completed trials, and immediate join took 686 ms over six. The
first immediate attempt reported a fixture setup-or-cleanup failure and
was repeated. These times measure the first video frame callback with
Live confirmed. Physical Safari and other device validation remain open.

## Source startup and recovery

- **Start retry on the publisher edge.** Manual Retry retires the existing
  source and leaves launch to the next 500 ms health pass. The UI also
  restarts preview right away, potentially opening an absent path and
  starting a three-second decoder cooldown. Time the gap before changing
  it. Start one replacement for the selected generation and attach the
  decoder at the new publisher's openable-path edge. Keep a healthy
  publisher when recovery is decoder-only.
  [Runtime retry](../../Sources/SetbeamCore/MediaRuntime.swift#L409) ·
  [Model retry](../../Sources/SetbeamApp/SessionModel.swift#L997) ·
  [Decoder retries](../../Sources/SetbeamApp/NativePreview.swift#L94)
- **Separate picture timing from operator confirmation.** In 13 packaged
  Sample launch logs, prepare to private preview publication took 1.62 s
  median, and prepare to the source-available event took 1.79 s median.
  In eight runs the picture event came 503–705 ms before source available.
  A first-progress notification could reduce the 500 ms polling quantization
  while retaining separate path validation, fresh pixels and the two-second
  saved-setup proof. Avoid deferring preview until the existing combined
  check. Return the private playback descriptor, snapshot and generation
  with the prepare result to collapse small actor round trips. Prepare
  also writes the server configuration a second time before first spawn.
  [Prepare](../../Sources/SetbeamCore/MediaRuntime.swift#L137) ·
  [Readiness](../../Sources/SetbeamCore/MediaRuntime.swift#L874) ·
  [Operator check](../../Sources/SetbeamApp/SessionModel.swift#L303)
- **Start the first 1 fps encode on a complete frame.** The ScreenCaptureKit
  timer can tick before capture starts and then wait another interval.
  Trial starting the schedule from the first eligible image, with the next
  tick no earlier than the selected interval. Preserve blank/suspend,
  cursor, resize and stale-frame rules. Test display and application-window
  capture at 1 and 30 fps. For USB and network cameras, separately measure
  input setup, first usable access unit and preview publication.
  [Capture timer](../../Sources/SetbeamCore/MacScreenCapture.swift#L234) ·
  [First sample](../../Sources/SetbeamCore/MacScreenCapture.swift#L256)
- **Bound stuck startup and cancel stale retries.** Test a local server
  that accepts TCP and withholds an RTSP reply. The bridge passes
  `rw_timeout`, while the pinned RTSP demuxer propagates its own
  `timeout` option to the socket. Verify an actual monotonic startup
  deadline before changing it. ScreenCaptureKit start/stop can be in flight
  under the runtime operation gate. Keep source retirement exclusive
  when work exceeds a deadline. The window-return task should be fenced
  by the exact source attempt so a delayed retry cannot recycle a new
  source. Preserve process and source identity through a stale completion.
  [Bridge RTSP options](../../Sources/SetbeamPreviewBridge/main.c#L80) ·
  [Capture retirement](../../Sources/SetbeamCore/MacScreenCapture.swift#L359) ·
  [Window return](../../Sources/SetbeamApp/SessionModel.swift#L709)

## Audience capacity and quality

These are nominal media budgets using the configured video ceiling plus
96 kb/s Opus per viewer. Actual live bytes depend on content. Transport
overhead, retransmits and shared Wi-Fi airtime are additional.

| Concurrent viewers | Best | Balanced | Light |
| ---: | ---: | ---: | ---: |
| 1 | 12.1 Mb/s | 6.1 Mb/s | 3.1 Mb/s |
| 2 | 24.2 Mb/s | 12.2 Mb/s | 6.2 Mb/s |
| 8 | 96.8 Mb/s | 48.8 Mb/s | 24.8 Mb/s |
| 16 | 193.5 Mb/s | 97.5 Mb/s | 49.5 Mb/s |

A recorded 1.54 MiB keyframe would total 24.64 MiB across 16 receivers
if all copies aligned. That implies 2.07 seconds of serialization on
one ideal 100 Mb/s bottleneck. This is a burst model, and the tested
queue interface describes packet slots. Measure actual footprint per receiver. The existing 8,192 slots protect access units as large as
the server accepts. A 4,096-slot estimate falls below the screen
publisher's 6 MiB size guard. Measure per-path age and loss before
altering the global queue. [Output budgets](../../Sources/SetbeamCore/MediaOutputContract.swift#L3) ·
[Keyframe evidence](../verification-keyframe-bursts-2026-10-27.md#L73)

A reversible audience-only test can cap the 4K long edge at 1,920 pixels
while keeping even dimensions, display aspect, audio, bitrate and cadence.
For a 16:9 stream this produces 75% fewer output pixels at the same cadence.
Repeat current 3, 6 and 12 Mb/s at source size to separate bitrate from
decoder work. Evaluate fine Capture One text beside moving camera inputs
and verify private fidelity. Lowering frame rate alone leaves dimensions
and the bitrate allowance in place. [Audience contract](../../Sources/SetbeamCore/MediaOutputContract.swift#L37)

Three 16-second laps per arm used one paced synthetic
4K30 source and the packaged software-decode / VideoToolbox-encode
path. The 1080p arm added software scaling. All nine runs held about
30 fps, showed the expected dimensions and Baseline H.264 with stereo
Opus, and retained the same advancing private source.

| Audience arm | Publisher CPU, one core | Publisher footprint | MediaMTX publication ingress |
| --- | ---: | ---: | ---: |
| 4K, requested 6 Mb/s | 19.31% | 132.95 MiB | 5.25 Mb/s |
| 1080p, requested 6 Mb/s | 34.65% | 70.47 MiB | 4.36 Mb/s |
| 4K, requested 3 Mb/s | 18.92% | 132.95 MiB | 4.52 Mb/s |

At the same requested rate, 1080p used 47% less publisher memory and
17% less measured publication ingress, with 79% more publisher CPU
in this software-scaling trial. Lower-resolution viewing can save
receiver work. Choose the host path with its actual scaling cost, and
test source detail before offering the change as a quality setting.
These ingress counts describe one synthetic moving input and one
publication, before distribution to viewers.

A separate packet capture on the final lap counted 5.01, 4.18 and
4.31 Mb/s of H.264 video across 7.9 media seconds per arm, with about
0.12 Mb/s of Opus in each. The 4K Light result exceeded its 3 Mb/s
request in actual compressed video bytes. Use measured encoder output
and viewer transport before relying on the nominal setting as a LAN
budget. The fixture measures generated motion. Test fine display text,
camera motion and wireless capacity separately.

Quality changes restart one publisher and viewers rebuild their peers on
the new revision. Time each stage through first displayed frame during
simultaneous recovery, with one degraded peer beside healthy peers. Use
media reader and byte counters for capacity. The roster's fresh-playing
reports miss background peers, and struggling can reflect decoder drops
as well as the network. Validate 1, 2, 8 and 16 views across actual routes
before drawing a capacity conclusion. The ledger and pending limits
describe admission, not measured throughput.
[Publisher replacement](../../Sources/SetbeamCore/MediaRuntime.swift#L600) ·
[Browser measurements](../../Sources/SetbeamApp/Resources/viewer.js#L733) ·
[Admission ledger](../../Sources/SetbeamCore/ViewerAccess.swift#L26)

## Android TV receiver

- **Skip unchanged durable pending records.** A successful pending reply
  every two seconds drives the same pass through KeyStore open, new
  authenticated encryption and synchronous preferences commit. The
  maximum is about 1,800 repeated writes in a continuously pending hour.
  Preserve the first persisted request, changed decisions and retry after
  a failed write. Test reboot with pending, denied and removed records as
  well as an admitted same-share request. Compare keystore operations
  and control-loop time independently of server poll rate.
  [Pending loop](../../receiver/android/app/src/main/java/com/setbeam/receiver/core/ReceiverController.java#L331) ·
  [Access persistence](../../receiver/android/app/src/main/java/com/setbeam/receiver/core/AccessStore.java#L105)
- **Emit UI changes on visible state, then revisit the scheduler.**
  The controller and extras both reconcile at 4 Hz. Unchanged controller
  views still cross to the main thread, and hidden diagnostics wake at
  1 Hz. Deduplicate the projected view first and sample diagnostics when
  visible. Use deadlines for the remaining admission and freeze checks.
  Retain the immediate Hold, Stop and mute fences, and test recovery at
  1 fps before changing watchdog cadence.
  [Controller tick](../../receiver/android/app/src/main/java/com/setbeam/receiver/core/ReceiverController.java#L217) ·
  [Extras scheduling](../../receiver/android/app/src/main/java/com/setbeam/receiver/core/SessionExtras.java#L134) ·
  [Activity updates](../../receiver/android/app/src/main/java/com/setbeam/receiver/MainActivity.java#L460)
- **Measure decoder and composition as distinct costs.** A bounded
  per-generation render gate already gives EGL the WebRTC frame buffer.
  Current Surface sizing tracks the full decoded buffer while Android
  can request a larger HDMI mode independently of its 1080p UI. An
  output-sized aspect-fit buffer could save composition work on a
  confirmed smaller HDMI chain. Preserve full 4K when the display
  supports it. Test the cost and delay of releasing oversized buffers
  during extended Hold. The emulator showed 3840 × 2160 buffers and
  10.7–10.8 decoded fps with 267 of 450 frames dropped. The exact
  device, HDMI mode, graphics memory and visible display rate need
  physical measurement.
  [Picture surface](../../receiver/android/app/src/main/java/com/setbeam/receiver/PictureView.java#L108) ·
  [Decoder selection](../../receiver/android/app/src/main/java/com/setbeam/receiver/WebRtcPlayer.java#L505) ·
  [4K emulator evidence](../verification-tv-receiver-integration.md#L143)
- **Trace WHEP setup and teardown before tuning deadlines.** The peer
  deadline begins before previous teardown on the RTC queue. The offer
  waits up to two seconds for gathering, then sends the POST. Record
  teardown, ICE choice, answer, first decode and first successful swap
  separately. Trial trickle only if gathering dominates, with TCP
  fallback and late-session cleanup. Coalesce superseded work if stale
  starts dominate, retaining one peer and timely global mute. The
  receiver already reuses EGL and the renderer, and DELETE is already
  on a separate bounded executor. The displayed frame clock stores
  the submitted frame time after successful swap. Measure optical
  timing separately.
  [RTC setup and retirement](../../receiver/android/app/src/main/java/com/setbeam/receiver/WebRtcPlayer.java#L191) ·
  [Rendered frame clock](../../receiver/android/app/src/main/java/com/setbeam/receiver/core/RenderedFrames.java#L25)

## Development and validation

- **Avoid native rebuilds for browser-only changes.** The runtime key
  hashes the whole lock file, including the shipped reader digest.
  A reader change can rebuild Opus and FFmpeg, re-extract MediaMTX
  and recompile the preview bridge. Separate the signed bundle's JS
  integrity check from the native stage keys. Cache exact archives,
  options, toolchain, patch and output digests. Five warm reads of the
  current 131.5 MB validation workload took 92 ms median. Retain hash
  checks and avoid the unrelated cold rebuild.
  [Cache inputs](../../scripts/build-support.py#L20) ·
  [Runtime build](../../scripts/build-runtime.sh#L14) ·
  [Bridge build](../../scripts/build-preview-bridge.sh#L9)
- **Give check stages their own timing and input record.** A matching-helper
  run spent 203.7 of 252.2 seconds in 14 Core cases covering actual
  transports, authority and recovery. Preserve those full-gate cases
  and make the faster focused lane explicit. A private run directory
  could retain elapsed time, exit status and helper digests when a
  later probe fails. Support a scoped retry while keeping the first
  run's failure visible. Chrome soak screenshot readbacks and per-second
  `ps` processes are useful recovery instrumentation. Sample those
  more sparsely in a CPU comparison to separate observer cost.
  [Full check driver](../../scripts/check.sh) ·
  [Chrome soak samples](../../scripts/check-sharing-memory-browser.js#L87)
- **Use the fixture's bound port and actual publisher readiness.** A
  gateway replacement test frees its chosen port before the replacement
  binds. The full check and its isolated rerun both failed with POSIX 48. Port zero still exercises a
  replacement generation and the old stream's EOF. An explicitly
  occupied-port test needs to retain ownership until the handoff.
  The RTSP-only bridge fixture can disable the pinned MediaMTX's default
  MoQ listeners and replace its fixed 300 ms wait with a ready signal.
  Keep an owned helper's redacted bind detail. Product port selection
  also probes TCP for a path later bound by TCP and UDP. An initial
  confirmed collision can be retried before any link exists. Existing
  links need their original ports and recovery rules.
  [Gateway replacement test](../../Tests/SetbeamCoreTests/ViewerGatewayTests.swift#L298) ·
  [Bridge fixture](../../scripts/check-preview-bridge.py#L88) ·
  [MediaRuntime ports](../../Sources/SetbeamCore/MediaRuntime.swift#L137)
- **Batch bundle classification and reuse exact release evidence.**
  Three trials found all 129 bundle file types matched with a NUL-delimited
  batch, including 11 Mach-O binaries. Per-file calls took 0.785–0.883 s,
  batch 0.103–0.126 s. Signature and linkage checks stay independent.
  A larger occasional saving is resuming a failed notarization from
  verified artifact hashes and submission ID. Android's existing warm
  Gradle runs already finish in 5–7 seconds with 93 of 95 tasks up to date.
  [Bundle classification](../../scripts/audit-app.py#L145) ·
  [Release staging](../../scripts/release.py#L409)

## What to take from SetRelay

- Keep private status snapshots and resource limits tied to observable
  change. SetRelay's roster equality check, per-asset gzip representations,
  and bounded latest-work frame analysis map directly to the proposals
  above. Its 500 ms photo producer throttle raised renders in an iPad
  run without improving visible refinement. Sender rate alone is an
  incomplete result. Predictive compressed packets and audio need ordered
  delivery or explicit recovery.
- SetRelay's bounded HTTP reuse went from 442 connections to six in one
  controlled 437-photo run. Other client-paced trials saw no wall-time
  gain. Setbeam's finite gateway responses currently close their
  connection. Try reuse only if socket accept counts and cold first-picture
  timing justify it. Preserve fresh authorization and deadlines on each
  request. WHEP has its own transport.
  [Gateway response framing](../../Sources/SetbeamCore/ViewerGateway.swift#L680)
- SetRelay's approval broker answers the initial ask, parks a repeat by
  decision identity, wakes it on change and revalidates. A Setbeam trial
  can park one opt-in wait per pending pass and share with a dedicated
  capacity bound and explicit peer-close cleanup. Preserve request expiry,
  short-address retirement, reader confirmation and legacy clients.
  [Gateway request bounds](../../Sources/SetbeamCore/ViewerGateway.swift#L136) ·
  [Approval age](../../Sources/SetbeamCore/ViewerAccess.swift#L28)
- SetRelay's selected-render reservation was tested while other work was
  deliberately held. Apply that test design to Setbeam control requests
  alongside admitted attachment processing. Keep bounded worker bytes
  and revalidate a completed attachment's publisher revision. The two
  products use different media and their actual capacity limits need
  different measurements.
- Adopt separate clocks and opaque event correlation for receiver latency.
  Label source frames, use a common visual/audio cue and record the Mac
  and two receivers with one high-frame-rate recording. Collect input,
  first output, last source picture and PCM for Hold, same-link Resume
  and private continuity after Stop. The native counter measures
  main-actor publication and the layer counter measures an enqueue.
  Optical presentation and audible timing need their own record.
  [Native counters](../../Sources/SetbeamApp/NativePreview.swift#L159) ·
  [Layer acceptance](../../Sources/SetbeamApp/PictureLayerView.swift#L92)

## Verification record

The branch uses Simpler v2 at `12ca4f0`. Measurements used local
generated input and separately identified ad-hoc QA builds. The audit,
prototypes and checks preserve the upstream project notices and the
established physical qualification scope. The tracked work is this
report and the status entry. Lab binaries, fixtures and raw runs live
under ignored `build/logs/efficiency-audit/`.
An existing development FFmpeg generated the HEVC and multi-slice test
clips. The compared preview and publishing paths used packaged or
rebuilt pinned helpers.

- The first stock `scripts/check.sh` run used the earlier developer
  package's helpers and passed 380 XCTest cases with
  two opt-in skips, 39 Python checks and 87 Node checks. It passed
  the earlier media probes and reached the local-address assertion
  that an admitted viewer did not receive its own reader. That
  assertion combines config, credential and WHEP checks. Enabling
  approval launches a replacement publisher before media is observed
  ready. The original log leaves the failed condition undetermined.
  A focused scratch probe waited for that revision to become Live
  and retained the strict, separate WHEP assertion. It passed.
- The matching-helper stock run stopped at XCTest POSIX 48, Address
  already in use, in the gateway listener-replacement case. The same
  case failed on an isolated rerun. The shared startup continuation
  leaves the failed bind and socket owner unknown. Scratch tests
  passed with a kernel-assigned replacement port and with replacement
  on the active port. Both preserve the original share and close the
  accepted stream. Stock local-address, short-address, source
  switching, format, frame-rate and keyframe probes passed separately
  with the matching Simpler v2 helpers.
- A third stock run with the exact Simpler v2 helpers exited zero.
  It ran 380 XCTest cases including two opt-in skips, 39 Python checks,
  87 Node checks and ten media probes. The large-keyframe probe
  decoded 502 frames in seven seconds with zero decoder errors.
- Android's offline JVM task exited zero with all 23 Gradle tasks
  up to date. Its retained results are 101 successful cases across
  ten suites. The receiver timing and HDMI proposals above remain
  separate from this JVM verification.
- The 30-second live 4K smoke passed with two independent Chrome
  contexts, private and outgoing preview, Hold, Resume, forced
  audience and source stalls, and Stop. Elapsed test time was 126
  seconds with setup and transitions. Hold produced 24,000 zero-valued
  stereo PCM frames in its half-second sample, then private frames
  continued after Stop. Observed stall-to-recovery times were 15.7
  seconds for the audience publisher and 17.8 for the source. The
  process group audit found no survivors.
- The headless baseline and scratch measurements give separate evidence
  for playback, helper CPU, allocator footprint, browser presentation
  and command cutoff. To compare them, hold resolution, cadence, tone,
  viewer count, ownership and visibility fixed. Record the background
  load, exact helper bytes and local observation clock. Source cameras,
  transmitters, actual Safari clients, the exact Google TV HDMI chain,
  and audible and optical timing still have physical gates.

Representative raw logs on Austin's Mac are
`viewer-cutoff-ab.ndjson`, `browser-join.log`,
`webkit-first-picture.log`, `preview-pipe-memory.log` and
`probe-summary.log` in the audit log directory. The stage matrix and
packaged app rows are `lab/preview-cpu.ndjson`,
`lab/publisher-cpu.ndjson`, and `lab/app-reserve-ab.ndjson`.
