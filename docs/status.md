# Setbeam status

## Deep code review, 2026-12-12

The [28-section review](reviews/2026-12-12-setbeam-code-review.md) covers
`913400b`, including the macOS redesign since `617ab38`. It scores the
checkout 81/100. This branch records findings and leaves app behavior unchanged.

On this Mac, `scripts/check.sh` exited 0. Of 444 Swift cases, 435 passed and
nine were opt-in skips. All 39 Python and 91 Node checks, the native bridge
and all ten media probes passed. A separate `scripts/check-sharing-soak.sh 30`
run used the existing redesign package's supervised helpers. Two headless
Chrome viewers completed Hold, recovery from two stalls and Stop in 109.86 s
including setup. No tracked media process remained. The receiver passed 122
Python and 114 JVM tests. Offline Android lint reported six warnings and no
errors.

The separate collaboration browser script failed on an approval-off share
with `locator.fill: Timeout 30000ms exceeded.` at the hidden `#join-name`
field. A temporary copy opening the identity editor first passed all eight
layouts. The checked-in script still needs both entry paths covered.

With a three-second test delay in viewer settings, the outgoing preview
advanced from 5 to 26 frames by 2.62 s after requesting Hold while the
runtime still reported live. Confirmed Hold was silent in the normal probes.
The Source Details editor also retained the previous stream address after a
switch. Fix both, and verify Hold before New screen changes the desktop.
The latter is a code-order finding. Native focus and permission transitions,
new physical device tests and a new release install remain outside this run.

## macOS redesign implementation, 2026-12-05

The checkout implements all 15 [redesign proposals](redesign-proposals.html).
Sources now use an address-first editor, in-picture recovery, the Accsoon SEE
route inside its guide, and a shared Screen Recording status. People keeps
invitation tools when requests arrive. The Wi-Fi editor, Join Codes, and
floating viewer list use the new controls. The monitor speaker toggles directly,
the session name and chat identity edit in place, and menu bar frame saves show
their result at the point of action. Network, Diagnostics, and About use the
new layouts.

The developer app passed the bundled dependency and linkage audit, and the
ZIP passed strict signature verification after extraction. The final Join
Codes wording uses the actual unavailable reason and specifies that viewing
codes expire when sharing stops. All 12 focused redesign tests passed after
that correction. The preceding local `scripts/check.sh` exited 0. It counted
444 Swift cases across the app, core, and media probe suites, with nine opt-in
skips and zero failures. The Python and Node checks, preview bridge, and all
ten media probes passed. The package and logs are in
`build/redesign-implementation/`.

Native sample and loopback checks captured the changed screens in light and
dark mode. The recorded assertions include follow-up failures for dark-mode
Rename from the menu, light-mode Escape in chat identity, and the menu bar
frame-save result. The permission scenario captured the initial state and
recorded zero assertions. See `build/redesign-implementation/qa/`.

GUI checks paused after the harness sent foreground keyboard shortcuts to
Capture One during SetRelay PT-211. The harness now sends keys to the QA app
PID, gives each run fresh output, and requires explicit selection of the
menu bar test, which uses a desktop-wide click. The revised harness is ready
for a rerun once the Mac desktop is available. System permission prompt and
reopen behavior and physical transmitter tests are still pending.

## Redesign implementation, 2026-12-05

Austin approved all 15 proposals and the seven behavior changes in the
[redesign gallery](redesign-proposals.html). This checkout implements them
on `e1c9260`. It is a local developer build only, with no commit, release or
delivery.

1. **Stream address.** The link icon, Source → Enter Stream Address… and the
   chooser card open one address field inline in the source popover, or on
   the empty monitor. Return connects. A wrong scheme shows "Starts with
   rtsp://" before connecting. While sharing, the Hold note stays. Name, Source
   Wi-Fi and Remember (still on by default) live in Source Details. The form
   sheet is gone.
2. **Accsoon SEE.** The CineView guide has a Direct/Accsoon SEE switch, and
   each route keeps its own Tested or Untested mark. The SEE route runs in
   the chooser. The Wi-Fi step is ticked only from a joined `Accsoon_` network
   or a recognized transmitter. Server and key have copy buttons, and the key
   is never shown. While sharing, the switch needs an explicit "Receive from
   SEE". The guide closes after this Mac confirms a picture. There is no Done
   and no SEE sheet.
3. **RTSP recovery.** The stage shows the address without credentials. A
   click edits it, Return connects and Esc puts it back. Credentials carry
   over only to the same host and port. Retry and another source are quiet
   icons beside one "Retrying automatically" status. A closed window keeps
   Choose a Window…. Denied capture uses the shared row from 04. The title
   reads "No picture from this address" rather than "Can't reach", because
   Setbeam cannot tell reachability from a missing picture.
4. **Screen Recording.** The chooser, Settings and the monitor share one row
   (`ScreenRecordingAccess.swift`) with four states. Not asked shows Allow…
   (macOS's own request). Off shows Open System Settings. Reopen appears only
   when a live ScreenCaptureKit listing succeeds while this process's check
   still fails. On shows a green badge.
5. **People.** The compact card is the invitation, collapsed. Its chevron
   opens the Wi-Fi, address and print tools. The open state lives in the model
   and stays while people arrive. An address problem, including the inline
   Turn On Ask First and the IP link fallback, stays pinned on the collapsed
   card above the requests. This Mac only shows Choose Network….
6. **Viewing Wi-Fi.** A popover editor: a network list with Open marks, Other
   network… for typed names with an Open checkbox, and a secure password field.
   An explicit Save explains a missing password and keeps the draft after a
   Keychain failure ("Try Again"). "Scan with a phone to test" sits beside
   Save. Without Location access it offers typing and Show nearby names.
7. **Join Codes.** The sheet and the window share `JoinCodesContent`. It opens
   on a code that works. Watch, Wi-Fi and Both carry a lock and the reason
   when unavailable. Choose Viewing Network… takes the middle whenever no code
   can be shown, and a locked Wi-Fi code offers Re-enter Wi-Fi Password…. PDF,
   Print and the expiry notice are in both; the window adds Keep on Top.
8. **Floating viewers.** Rows reuse People's avatar, session, route, device,
   ✓ and ✕, plus counts. The unverified-name note is behind ⓘ. Remove appears
   only with Ask first on. The panel remains non-activating.
9. **Local sound.** The toolbar speaker toggles directly. The icon shows on,
   muted or no sound in this source. The tooltip, accessibility value and
   right-click menu carry the input detail and "Viewers aren't affected".
10. **Session title.** Edited in place in the source popover and People.
    Return keeps the change, Esc reverts and clicking away keeps it. Source →
    Rename Session… opens the popover field. The rename sheet is gone. Esc
    uses a window-scoped key monitor (`onEscapeWhileEditing`), because the
    field editor swallows SwiftUI's exit command.
11. **Chat identity.** A live avatar and pointer preview, the name field, and
    the 12 named swatches. Arrow keys move the selection and announce the
    colour. Return or clicking outside keeps the change; Esc restores the
    values from when it opened.
12. **Save local frame.** The menu bar uses a save icon labeled Save local
    frame, so the camera only means Attach Frame in chat. It uses the macOS
    Save panel. The result shows in the panel: the file name with Show in
    Finder, "No picture to save yet", or "Couldn't write there" with Choose
    Another…. The main window no longer shows menu bar save errors.
13. **Network.** One editable `.local` name with a one-line description, then
    "Use in viewing links" and "Let viewers type it". The latter shows "Needs
    Ask first" with Turn On Ask First before the switch is flipped. The tab now
    has a minimum height, so the address section is visible.
14. **Diagnostics.** Two rows: Copy (confirms "Copied" in place) and Session
    Log → Show in Finder, with the privacy line on the log row. The hardware
    note is removed; the evidence stays on the wireless cards and in the SEE
    switch.
15. **About.** Shows "Version 0.3.4 (46)" from the bundle, with a copy button.
    The Developer build chip appears only without a release update feed (the
    same rule Updates uses). Acknowledgments opens the licenses and the
    bundled notices.

Automated: local `scripts/check.sh` passed with 440 XCTest cases, nine opt-in
skips and no failures. The Python, Node and preview bridge checks and all ten
loopback media probes also passed. The new `RedesignBehaviorTests` cover the
following:

- address checks and credential handling
- the Screen Recording state machine and its shared wording
- Join Codes defaults and reasons
- title fallback
- the menu bar no-picture result
- the Wi-Fi editor request
- About version and developer label
- SEE route evidence and SEE guide routing

`SharingNavigationTests` reflect the removed sheets. The log is
`build/redesign-implementation/check.log`.

Native: the QA copy (`app.setbeam.qa.redesign`, build `dd5ea8c…`) ran with
isolated preferences and PID-scoped accessibility in light and dark:

- cold launch: 16/16 checks covered 01, 02, 03, 04, 10, 13, 14 and 15
- loopback sample share: 16/16 checks covered 05, 06, 07, 08, 09 and 11
- LAN sample share on `setbeam-qa.local`: 4/4 checks covered the pinned Ask
  first fix after an admitted request, its inline fix, and Stop leaving local
  monitoring running
- Launch Services launch: 2/2 checks showed the chooser and Settings both
  reading Not asked with Allow…

Every run ended with an empty process group. Captures are in
`build/redesign-implementation/qa/<appearance>-<scenario>-<id>/`.

Limits:

- Screen Recording: Off and Reopen were not produced on this Mac, because
  that would change Austin's privacy settings. Shell-launched copies inherit
  the terminal's grant, so they read On.
- SEE: only "Waiting for picture…" was observed. The close on a confirmed
  picture and every SEE behavior are untested with hardware.
- Address problem: the IP link fallback branch of the pinned problem was not
  produced natively.
- Wi-Fi editor: the network list needs Location access, which the QA bundle
  lacks; only manual entry was exercised. The Keychain failure state was not
  exercised natively.
- Join Codes: the Watch, Wi-Fi and Both code views need a non-loopback
  network and are covered by unit tests.
- Chat identity: arrow keys and VoiceOver were not exercised natively.
- Menu bar save: the Save panel, the written frame and the in-panel result
  were verified in dark before 05:47. The menu bar step is now opt-in
  (`--include-menu-bar`), because it clicks on the desktop as a whole, and it
  was not re-run while Capture One stayed open.
- About: a release build without the label is checked by unit test only.

QA incident: before 05:47, the harness sent keys through System Events to
whatever app was in front. During Austin's PT-211 test this closed and quit
Capture One twice (05:18:33 and 05:30:37). The keys now go only to the QA
process (`ax key` and `ax type` with `postToPid`). The Launch Services
launcher no longer activates the app. The permission run keeps the app's own
files in `/private/tmp`, because writing to this volume made macOS ask for
removable-volume access.

Package: `build/redesign-implementation/Setbeam.app`. It is an ad-hoc signed,
release-configuration developer build with no update feed, version 0.3.4 (46).
The build passed its signature, bundled dependency and linkage audits. The ZIP
is `build/redesign-implementation/Setbeam-Redesign-Developer.zip`
(66,621,311 bytes, SHA-256
`9765046b72c0dc66494a45a7139e18ac00f1b551e9e06fedf9f15167f5903359`). The
extracted copy passed `codesign --verify --deep --strict` and has the same
executable. Its bundle identifier is `app.setbeam.mac`, the same as the
installed app, so it should not be installed over Austin's copy.

## macOS redesign audit, 2026-12-05

The [standalone HTML audit](redesign-audit.html) documents 15 UI gaps in
Setbeam 0.3.4 build 46 at `e1c9260`. Four are marked first for follow-up:
editing an unreachable RTSP address, keeping invitation actions available
after someone requests access, simplifying the viewing Wi-Fi editor, and
giving the separate Join Codes window the same network recovery as its sheet.
The audit uses light and dark native captures and loopback sample sharing.
It identifies source-only findings separately. The report's embedded images,
internal links, and layout down to 320 px passed a local Chromium check.

The [before-and-after gallery](redesign-proposals.html) has a proposal for
each finding, with short task paths and mockups of the relevant recovery and
permission states. The gallery lists seven behavior decisions for review.
The local Chrome check covered light and dark layouts down to 320 px.

## Short address recovery, 2026-12-03

A saved short address can be paused when Ask first is off. People and
Settings → Network offer **Turn On Ask First** inline and explain that
every new viewer will need approval. People also offers **Turn On Local
Address** if that setting is off, and **Copy IP address link** whenever the
viewing link is ready. The choice to require approval stays with the
operator.

The old build reproduced the warning without an approval button. In a
separate developer build on this Mac, the inline button worked in People
and Network settings in light and dark mode. The sample share stayed live,
and a request from the restored short address appeared as pending. Turning
on the local address from People also restored the short address. With a
test process holding port 80, People offered the IP address link and the
short address recovered on Setbeam's automatic retry after the port cleared.
The developer package passed the signature, bundled dependency, and linkage
audits, and the extracted ZIP passed signature verification. Native checks
used the sample feed on one Mac.

Local `scripts/check.sh` passed 432 XCTest cases with nine opt-in skips,
the Python and Node checks, the preview bridge, and all ten media probes,
including viewer access, local address, and the short address on port 80.
Logs and window captures are in `build/short-address-recovery/`.

## Setbeam 0.3.4 build 46, 2026-12-03

The [public prerelease](https://github.com/austinpresley/setbeam/releases/tag/v0.3.4-build46)
ships the menu bar panel, New screen, and automatic update installation. The
README puts New screen with source setup and the menu bar with sharing. The
notarized DMG was built from `2c56c00` and is 67,553,304 bytes with SHA-256
`f9ead6868afa538baa15a754ee69523db1018f287decc869d518332ddc8f7536`.
The anonymous download and checksum match the staged assets. The
[signed update feed](https://austinpresley.github.io/setbeam/appcast.xml) serves
build 46 first. **Check for Updates…** in a disposable build 45 copy showed the
0.3.4 offer from that public feed.

The exact DMG passed a quarantined clean install and Gatekeeper checks in a
macOS 14.6.1 VM. Signed loopback upgrades installed build 46 from build 45 in
both automatic and interactive modes. The interactive check kept the sample
share live until the operator approved Quit, then relaunched into build 46 with
New screen available and all ten observed child processes gone. Force Quit
also emptied the observed helper groups. The interactive harness passed after
launching the disposable app with Launch Services from `/tmp`.

Local `scripts/check.sh` used the exact package helpers and fixtures. Swift
ran 432 XCTest cases with nine opt-in skips, and the Python, Node, preview
bridge, Pyro H, media integration, and source-recovery checks passed. The viewer
access probe initially reported `The video service could not start.` MediaMTX
logged `listen tcp :60267: bind: address already in use`. Viewer access and the
remaining media probes passed when run individually. See
`build/release-qa-build46/` for logs. The previous light and dark UI checks and
physical New screen evidence are recorded below.

## Menu bar and New screen integration, 2026-12-03

The source checkout combines the menu bar panel, New screen, and automatic
update installation with the build 45 release history. The README uses the
existing card design and native QA captures to show the menu bar panel and
the New screen device presets. Its download points to build 45, and the two
new cards are labeled as source-build features.

On this Mac, `scripts/check.sh` passed 432 XCTest cases with nine opt-in
skips, 39 Python checks, the viewer recovery and pointer checks, the native
preview bridge, and all ten media probes. The local app build passed its
signature, bundled dependency, and linkage audits. In a separate QA copy
with sample media, light and dark checks covered the preset and Custom
screen controls, a waiting viewer, and Hold, Resume, and Stop from the
menu bar. Local monitoring continued after Stop. No display was created
during this combined QA run. The earlier iPad 11″ creation evidence and the
remaining hardware checks are recorded below. Logs and captures are in
`build/github-integration/`.

## Menu bar panel, 2026-12-03

Austin asked for the menu bar to match the rest of the redesign: simple,
icon-driven and useful. The text menu is replaced by a window-style panel
(`MenuBarPanel.swift`); see the design standard's "Menu bar panel" section.

- Icon: an outlined monitor with the Go Live ring while private (template);
  red live, amber Hold, grey while changing, orange while outgoing media is
  unconfirmed. Waiting viewers add an amber count instead of replacing the
  tally, which previously hid Hold whenever someone was waiting.
- Panel: the local picture (another layer on the same pictures, fed only while
  open), Go Live or Hold/Resume with the global keycaps and Stop, request rows
  with Admit and Decline, people as avatars with joined/playing counts, found
  sources as icons (current ringed, ⋯ for the full chooser), and icons for
  local sound, floating preview, Save frame, Chat (unread badge), join codes
  and Copy link. Open Setbeam, Settings, Quit and an available update are
  header icons.
- The SwiftUI menu bar window grows but does not shrink by itself; after Stop
  it kept the taller Sharing layout with blank bands. The panel now resizes to
  its content with the top edge fixed.

Automated: `scripts/check.sh` passed (Python, Swift and media checks, including
the frame-rate, keyframe and Pyro H probes; `build/menu-bar/check.log`). New
`MenuBarTallyTests` cover the tally states and the request count.

Native QA with sample media in an isolated QA copy
(`build/menu-bar/check-menu-bar.py`), light and dark: empty, live, live with a
viewer and an unread message, Hold pressed in the panel (confirmed in the
experience state), a pending request with Ask first on, Resume and Stop
pressed in the panel, and private monitoring continuing after Stop. The panel
opens with a real click on the icon (AXPress does not open a window-style
extra). Captures are in `build/menu-bar/dark-9203b5a8/` and
`build/menu-bar/light-23e2e3ae/`. Integration mode serves loopback only, so
Copy link stayed disabled. Not exercised: Esc and keyboard-only navigation in
the panel, a menu bar crowded under the notch, and a real network share. No
physical hardware was involved.

The standalone menu bar checks ran before the New screen work was merged.

## Automatic update installation, 2026-12-03

Public build 45 checks daily for signed updates and asks the operator to
install. The checkout adds **Install updates automatically** in Settings →
Updates, on by default in release builds. Sparkle downloads in the background
and installs after normal Quit. Turning off automatic checks also pauses
automatic installation. Both preferences use Sparkle's saved settings.
Build 40 in Austin's Applications folder predates the updater and needs a
one-time manual install of a newer release.

A Developer ID QA package from `a1275da` passed the package audit and native
Settings checks in light and dark. Both toggles started on, disabling automatic
checks disabled the install toggle, and the install preference survived relaunch.
The signed loopback update installed on Quit using the bundled defaults, and all
209 installed files matched the signed disk image. A second run downloaded
during a loopback sample share. Canceling Quit kept the share live, and
confirming Quit installed the update. Results are in `build/automatic-updates/`.
Build 46 is the first public release with automatic installation.

Local `scripts/check.sh` passed 424 XCTest cases with nine opt-in skips,
39 Python checks, 90 Node checks, the preview bridge, and the Pyro H and
media probes. The source-recovery probe then stopped with `The video service
could not start.` MediaMTX logged `listen tcp :50295: bind: address already in
use`. The recovery probe passed both RTMP and RTSP reconnect checks on retry.
The seven remaining probes passed individually on their first runs. Results are
in `build/automatic-updates/check.log` and `build/automatic-updates/rechecks/`.
These were local software checks with no physical hardware validation.

## New screen, 2026-12-03

Austin approved the [New screen proposal](new-screen-proposal.md) ("Let's do
it"). Open questions took the recommended defaults: no mirror mode, and an
added screen is recreated only on request.

- A dashed New screen tile follows the found sources in the source switcher and
  on the empty stage (which shows one fewer found source to keep its width).
  It opens a page in the same popover: landscape or portrait, iPad 11″,
  iPad 13″, MacBook, iPhone, TV and Custom, each drawn at its true shape, with
  the pixel size in its tooltip. One click adds the screen and selects it;
  while sharing, the existing pause → play mark shows that viewers are held.
- Custom takes width and height (480 to 3840 each, at most 3840 × 2160 in
  total), a keep-shape lock and a Retina switch.
- The added screen is a normal display tile with its device icon and an eject
  button. Removing the current source's screen first returns to the previous
  source or another display. A dismissable "Move windows here" hint sits over
  a newly added screen; its tooltip names the green-button Move menu.
- Admitted viewers' pages now report their screen as held in the heartbeat
  (`screen`, optional). The New screen page offers each such viewer as a chip
  that makes a matching screen.
- `SBVirtualScreen` (new Objective-C target) wraps the undocumented
  `CGVirtualDisplay` classes and looks them up at run time, so their removal
  hides New screen rather than breaking launch. The iPhone preset is
  2560 × 1180 rather than the phone's 2556 × 1179, because Retina modes and the
  encoder need even sizes; a new test caught this.

Automated: `swift test` passed 430 XCTest cases with nine opt-in skips (175
app, 251 core, four probe), including new preset, identity, custom-size,
viewer-match and ledger tests. The viewer checks passed (77 recovery,
14 pointers), including a new heartbeat screen-shape check. See
`build/logs/new-screen-swift-tests.log`. `scripts/check.sh` then passed its
Python, Node, preview-bridge and Swift stages and eight probes (Pyro H, media
13 checks, recovery, viewer access, local address, short address, source
switching, formats) before the run hit a ten-minute command limit during the
frame-rate probe. The frame-rate (9) and keyframe-burst probes then passed
when run on their own. See `build/logs/new-screen-check.log` and the probe logs.

Physical, on this Mac (an M6 Mac whose only display is a 1920 × 1080 display),
with Austin's go-ahead. A standalone program first showed the wrapper makes a
2360 × 1640 display (1180 × 820 points at 2x) with the same UUID on repeat
creations, removed on release. On this Mac the added display **replaces** the
1920 × 1080 display rather than extending it, so every window moves onto it;
Austin's installed Setbeam was live during these short tests.

The first app run failed with "This Mac could not add a screen": the display
UUID is not available immediately after creation. Creation now waits up to
four seconds for the UUID and the AppKit listing, and the session log records
the failing step (`screen.add.failed`). In the isolated QA copy
(`build/new-screen/qa/check-new-screen.py`, run `run-767c5deb`), iPad 11″ from
the empty stage was monitored 2.8 s after the click. System Information listed
"iPad 11″ (Setbeam)" at 2360 × 1640, "Move windows here" appeared, and ffprobe
read 2360 × 1640 H.264 on both the local relay and, after Go Live (this Mac
only), the live output. Eject while it was the only display showed "Choose
another source before removing this screen." After Play sample (which held
viewers), eject removed the screen and the 1920 × 1080 display returned.
The QA app's children were gone after it exited. The quit waited at the
existing "Quit and end sharing?" alert and the script then ended the app.
Because all windows had moved to the new screen, the monitored picture showed
Austin's desktop; those captures were deleted, and only the preset-page capture
is kept. The source button showed the generic display icon; it now uses the
device icon, verified by build only. Accessibility names on the preset page were checked.

Not tested: a Mac with a separate monitor (extend rather than replace, and the
menu bar handoff), the green-button Move menu, Custom and portrait, viewer
chips with a real device, and any physical iPad, phone or TV. Encoding at
2752 × 2064 was not measured.

## Setbeam 0.3.3 build 45, 2026-12-03

The [public prerelease](https://github.com/austinpresley/setbeam/releases/tag/v0.3.3-build45)
ships Simpler v3 and the media efficiency work since build 44. The notarized
DMG was built from `d218a25`. The anonymous downloads match the staged DMG and
checksum. The signed [Sparkle feed](https://austinpresley.github.io/setbeam/appcast.xml)
serves build 45 as its newest update. The DMG is 67,377,123 bytes with SHA-256
`9a8cfb28a5ed0b6de97ab3f53f03003504443a26a91781d8ee79129e719e8627`.

Local `scripts/check.sh` passed using the candidate's helpers and fixtures.
It ran 424 XCTest cases with nine opt-in skips, 39 Python tests, 90 Node tests,
the native preview bridge check, and all ten media probes. The Android
receiver passed 114 local unit tests. WebKit played the sample, captured a
chat attachment, and passed seven layouts. The exact DMG and installed app
passed quarantine and Gatekeeper checks in a macOS 14.6.1 VM.

Quiet and interactive Sparkle updates replaced disposable build 44 copies.
The scheduled update waited in the menu while a sample was live. Installing
asked before ending the share, then relaunched build 45. The normal update
quit and a separate Force Quit test each cleaned up the observed media
processes. The first shortcut rehearsal sent Resume before Hold was confirmed.
The rerun waited for confirmation and verified Hold and Resume from Finder
while the private monitor kept playing.

GitHub Actions stayed disabled. Physical phone, capture input, and transmitter
checks remain open. The
[private DMG delivery](https://drive.google.com/drive/folders/1igXGvNEDkT3i3XLlJ042s8lcoMU8SPx0)
is verified, delivery `20261204T000152Z--239d147989a9`.

## README landing page, 2026-12-03

The README is now a short, picture-first landing page, following the app's
design standard. It has the icon, tagline, download button, a hero, three
feature cards (Any source, Watch in any browser, Hold in one click), a
three-step strip, and links. The art is in `Assets/readme/`. Its HTML master
and render script are local in `design/readme/` (ignored by Git). Run
`design/readme/render.sh <out>` to render it at 2x with headless Chrome.

All pictures come from build 44 UI captures with labeled sample media: the
Simpler v2 QA run (`build/simpler-v2/deliver/`) for the Mac window and LIVE
menu, and the viewer redesign captures for the browser and phone. The
unreleased Simpler v3 UI is not shown. The icon is the `make-icon.swift`
masked tile with transparent corners, replacing the white margin of
`Assets/Setbeam.png` on GitHub. The source chips are drawn glyphs, not app
captures. The README was rendered through GitHub's markdown API and checked in
the light and dark GitHub styles. No app code changed, and no automated checks
apply to this docs-only change.

## Simpler v3 implementation, 2026-12-03

Austin approved all six Simpler v3 changes ("implement everything"). The open
questions took the recommended defaults: ⌃⌥H, the chat notice collapses to the
open lock once the chat has a message, and a frame-rate change applies at once.

- Hold shortcut: Carbon `RegisterEventHotKey` (no Accessibility access) holds or
  resumes while sharing through `performAudienceAction`. A non-activating HUD
  shows progress, then pause or play only once `AudiencePresentation` reports
  `holding` or `sharing`, or a warning on failure or after 10 seconds. It uses
  `sharingType = .none`, and display capture already excludes Setbeam's
  windows. Settings → Keyboard offers ⌃⌥H, ⌃⌥Space, ⌃⌥⌘H or Off; a key
  conflict is reported there. The menu bar icon is the tally (amber pause, red
  dot) and its menu leads with Hold or Resume, Stop and viewer counts.
- Source switcher: the source button opens found sources as pictures, sharing
  `FoundSources` with the empty stage, plus the current and previous sources.
  Category icons, stream address, sample, rename and source settings follow.
  While sharing, a pause → play mark explains that switching holds viewers. The
  popover is always dark to match the stage.
- Source Details is a page in that popover (no sheet, no Save). Each change goes
  through the existing `SourceDetailsDraft.plan`; a different sound input while
  sharing keeps its confirmation. Transmitter rejoin waits for a password on
  Return or an open-network choice. `protectsSourceDraft` and its gates are gone.
- LIVE menu: Ask first and Pointers tiles; On my Mac and On display are icons
  inside Pointers. Quality is bars only, with Mbps in the tooltip and
  accessibility label. The network row is gone.
- Settings → Network is a list: click applies, AUTO marks the automatic choice,
  and sharing asks first. The local address and short address are switch rows
  with explanations behind ⓘ.
- Mac chat composer is one row (capture, field with open lock, avatar, send
  arrow). The empty chat shows the full notice.

`scripts/check.sh` passed 424 XCTest cases with nine opt-in skips (175 app,
245 core, four probe), 39 Python checks, the Node viewer checks and the preview
bridge, then stopped at the media probe with `The video service could not
start.` Austin's installed Setbeam was running its own MediaMTX, as in the v2
run. All nine probes then passed individually: media (13 checks), recovery,
viewer access, local address, short address, source switching, formats, frame
rates and keyframe bursts. See `build/logs/simpler-v3-check.log` and
`build/logs/v3-probes.out`. New tests cover the HUD outcome mapping, shortcut
persistence, and source settings no longer blocking other presentations. The
old dirty-sheet test was replaced because the draft gate no longer exists.

A QA copy (`build/simpler-v3/qa/`) ran native checks in light and dark with
sample media and isolated preferences: empty stage, Go Live opening People,
empty and populated chat, the source switcher, source settings, LIVE menu,
Settings → Network and Keyboard. ⌃⌥H sent through System Events from Finder held viewers and
then resumed them, observed in the experience state. Stop retired the link and private
monitoring continued. A second pass picked this Mac's display. It confirmed the
dark switcher in the light appearance, the frame-rate row, and that Cursor ring
applies at once. The HUD is excluded from `screencapture` by design, so its
layout was checked with an offscreen render, not on screen. Integration mode
serves loopback only, so the Network list showed This Mac only. A real network
choice, a transmitter rejoin password and a capture sound-input change were not
exercised. No physical phone, camera or transmitter was tested.

The ad-hoc signed developer build from `695604b` passed a strict signature check
and a repeat of the display-source QA pass. The [private delivery](https://drive.google.com/drive/folders/1ZNSmjBp3Zfy-cC3KODdcat7lEDeQrUnV)
is verified, delivery `20261203T090112Z--3e8f4de6b1f2`. It is not notarized.

## Simpler v3 proposal, 2026-12-03

Austin asked for another ease-of-use rethink with before/after mockups,
minimal text and clear icons. The [proposal](simpler-v3-proposal.md) has six
pairs: a global Hold shortcut with a menu bar tally and confirmation HUD, a
picture-based source switcher on the source button, a LIVE menu without Mbps
figures or a network row, a one-row Mac chat composer, network selection
without Apply, and source settings without Save. Befores 3 to 5 are Simpler
v2 QA captures; befores 1, 2 and 6 are redrawn from the current SwiftUI code
and marked as such. Afters are HTML mockups under ignored
`design/mockups/simpler-v3/`. Austin then approved all six; see the
implementation entry above.

## Opt-in media paths, 2026-11-29

Quit Setbeam first, then run the developer build from the folder containing
the extracted app to enable all three paths for that launch.

```sh
SETBEAM_PREVIEW_IOSURFACE=1 \
SETBEAM_DIRECT_SCREEN_PREVIEW=1 \
SETBEAM_EXPERIMENTAL_RTSP_VIDEOTOOLBOX=1 \
./Setbeam.app/Contents/MacOS/Setbeam
```

Guarded external RTSP audience decoding is available with
`SETBEAM_EXPERIMENTAL_RTSP_VIDEOTOOLBOX=1`. The bundled helper checks the
active H.264 or HEVC parameter set and decoded picture for explicit
square-pixel, video-range BT.709 SDR in 8-bit NV12. The filter time base
preserves distinct picture timestamps through encoding. An unsupported
format switches the audience publisher to software. The private publisher
and viewing link survive.

Generated H.264 and HEVC B-frame streams and an irregular HEVC fixture
passed the focused check with packaged helpers. A live H.264 parameter-set
change switched only the audience publisher. Chrome recovered on the
original tab and presented 26 moving pictures with 52,800 audio samples
and nonzero audio energy over the measurement interval. The private
monitor published 1,078 pictures with a maximum 58 ms gap, with one
upstream reader. The native test package also used hardware on tagged 1080p24
H.264 with B frames and software on full-range H.264 and HEVC Main 10.
Private playback kept advancing through each Stop. The packaged source
switch put viewers on Hold, retired the old RTSP reader, and resumed with
the generated window selected. These checks used generated loopback media.
In two alternating pairs using the same tagged 1080p24 H.264 feed,
the audience FFmpeg process used a median 12.20% of one core with
software decoding and 3.10% with guarded VideoToolbox over seven seconds.

`SETBEAM_DIRECT_SCREEN_PREVIEW=1` enables an app-owned NV12 copy of the
picture selected for Mac capture encoding. Three buffers bound that
path and retiring the capture releases unused copies. Renderers share
the latest picture. The private relay still determines readiness,
and remains the source for Save Frame, audience sharing, and monitor
fallback. Both visible Mac previews accepted frames from the generated
window at 30 and 1 fps with zero private preview helpers. Hold survived
private publisher replacement, and video advanced after Stop and after
the window was minimized and restored. Direct video also retains the
existing no-audio notice when the operator unmutes a silent input.

`SETBEAM_PREVIEW_IOSURFACE=1` enables authenticated surface transfer for
eligible native decoder frames. Raw and IOSurface helpers use the same
eight-slot budget across decoder replacement. The packaged 4K30 Sample
advanced in both visible windows through mute cycling and preview-helper
replacement. With all three flags enabled, the final package imported 100
surfaces from tagged 1080p RTSP and 125 from 4K RTSP during the observed
intervals. The audience used guarded hardware decoding with one upstream
reader. Full-range H.264 used IOSurfaces for monitoring and software for
the audience. HEVC Main 10 used raw preview and software audience decode.
Switching the 4K feed to the generated window held the audience, retired
the RTSP reader, and activated direct monitoring before Resume. Force
Quit reaped all six observed process groups. At initial startup,
the private path can return RTSP 404 before its publisher is online. The
bridge now returns a distinct temporary exit so the app retries the same
transport when the relay becomes ready. An isolated packaged smoke check
confirmed that exit status for an unpublished path.

The first 30 fps recovery check missed the unavailable interval in the
one-second UI telemetry. The runtime logged a 240 ms transition. The
rerun checks the runtime event and the replacement publisher identity.
The preview-helper restart check also matches the new supervisor against
the fresh telemetry to distinguish it from the retired helper's file.

The full local check on the combined checkout passed 421 XCTest cases
with nine opt-in skips, 39 Python tests, 90 Node checks, and all ten
media probes. Keyframes of 1,750 KiB reached local monitoring with 515
decoded pictures and no errors in seven seconds. The final developer
archive at `be9685f` passed strict signature, linkage and provenance
audits, the raw preview bridge check, and 35 focused cases with all three
flags enabled. A 60-second 4K soak passed with three deliberately retained
pictures from retired decoders, hidden windows, Hold, Resume, and Stop.
App footprint peaked at 136 MiB in the surface run and settled to 63 MiB
in the last sample. These are process footprints and include Core Video's
accounting for shared surfaces.

Two alternating pairs used the same final Mac package, silent 4K30 sample,
and visible main and floating previews. Over seven measured seconds per
arm, median CPU for the app and its preview helpers fell from 29.82% to
16.33% of one core with IOSurface transfer. Both arms published about
30.1 pictures per second. The measurement excludes other processes and
system video services.

Checks use generated sources and the Mac's current operating system. The
paths are opt-in while physical inputs, live display-mode changes, and
older macOS versions get separate qualification. The IOSurface spawn
setup uses macOS SPI and falls back if that API is unavailable.

Local results are under `build/logs/media-path-integration/`.
Austin Deliveries verified the Mac developer archive under Setbeam /
Media Paths.

## Steady-state work and source recovery, 2026-11-29

This round starts at `3b0ef5f`. The viewer gateway uses one monotonic
timer for HTTP request deadlines, SSE write deadlines, and pointer
WebSocket hello, silence, and write deadlines. Ordinary completion does
not scan the connection table. The next deadline is resolved when the
timer fires. State keepalives, pointer pongs, and slow-send coalescing
retain their existing cadence and behavior.

Across four paired 12.4-second loopback runs with 16 SSE streams and 107
staggered HTTP requests, maintenance callbacks went from 39 to two.
All requests and all 16 SSE keepalives arrived in both arms. With one
unfinished request, callbacks went from 42 to three and the socket
closed in 6.01 seconds, down from 6.10 seconds. Total gateway CPU stayed
within run-to-run variation. In three paired idle tests with 16 admitted
pointer WebSockets, callbacks went from 12 to two. All 32 pongs arrived
in each arm. A separate socket that never sent a hello closed in 3.01
seconds, down from 3.20. The focused Swift suite covered blocked sends,
SSE fallback, authentication, listener replacement, admission and
pointer clearing.

Network inventory uses one SystemConfiguration classification snapshot
for the sort. Six alternating pairs, with 61 sweeps per arm in each pair,
cut median CPU from 3.22 to 1.99 ms per scan and median elapsed time
from 4.19 to 3.01 ms. The p95 elapsed time varied and did not improve.
All 30 comparison pairs matched order, addresses, subnets, routers, and
Wi-Fi identities on the two-interface Mac. The warm camera and display
inventory was much smaller at 0.041 ms median elapsed time.

The source watchdog waits for the MediaMTX upstream path before
relaunching an exited RTSP or incoming-stream relay. Initial launches,
configuration retries, and timeout handling for an already running
publisher still use the existing path. Across three paired incoming RTMP
fixtures with 8, 13, and 22 seconds of initial sender absence, the
baseline launched 3, 4, and 5 extra FFmpeg processes. The updated arm
launched zero during each absence. Median time from the sender launch to
private video and Opus readiness fell from 6.10 to 3.08 seconds. These
tests measure process retries and relay readiness on loopback.

With approval disabled, the viewer ledger skips its pending-record scan.
Turning approval off already resolves those records. Approval-on expiry,
declined short-address requests, and the normal viewing link retain the
same admission rules.

Android TV checks chat and pointer maintenance on the existing controller
tick. It skips resaving a pending reply after the same sealed record has
been durably committed and is still present. The first reply after a
restart, storage failures, and changed admission still use normal writes.
Unchanged polls leave the persisted eviction timestamp at the last
successful write. Refusals stay protected from eviction.

Three paired JVM runs measured a simulated hour in each state. Admitted
playback scheduled 14,400 controller callbacks, down from 28,800. Waiting
for approval went from 1,800 commits, 1,800 seals, and 1,800 opens to zero
of each after the first durable write. The join polls, state polls, and
heartbeats kept their cadence. The integrated debug APK passed 114 JVM
tests, lint, assembly, and signature verification. These counts describe
scheduled callbacks and storage operations, with no physical power
measurement.

Closed browser chat follows a share- and pass-scoped history version on
admitted heartbeats. Opening or reconnecting refreshes immediately. A
missing or stale hint gets a 15-second fallback. Four Chrome tabs per
arm over three paired 20-second loopback windows made 48 idle history
requests before and zero after. Combined chat and heartbeat HTTP headers
and bodies fell from 126,800 to 87,880 bytes. Unread posts appeared on
the next heartbeat within three seconds. The previous idle poll showed
two of five matched posts earlier. Mixed-version, offline recovery,
stored-pass reload, removal, and link rotation checks passed in Chrome.
The integrated gateway replay with the packaged viewer assets also passed.
It made zero idle history requests while the baseline made 16. Both arms
made 28 heartbeats during the matched 20-second window.

The DeskPad follow-up changed capture size in a generated ScreenCaptureKit
window and kept the private and live paths running. At 4K, 1440p, and 1080p,
the median CPU subtotal for the measured media processes was 11.2%, 12.7%,
and 7.4% of one core. The subtotal excludes the browser, the native SwiftUI
monitor, WindowServer, and GPU work. Median first viewer picture stayed near
1.5 seconds. At a common inspection size, private 8-pixel text retained 55%
and 46% of the 4K ink contrast at 1440p and 1080p. Two viewer-only resize
controls kept the private 4K picture and used software decode, with the same
process subtotal at 37.5–43.2% of one core. The app keeps its capture size.

The cross-process IOSurface preview proof keeps audio and video timing on
the existing framed pipe and sends IOSurface rights for compatible hardware
frames. Five paired 4K30 runs reduced combined helper and Swift CPU from
647 to 221 ms across six seconds. The 1080p60 runs went from 528 to 352 ms.
First-publication ranges overlapped. At 4K, the raw arm copied 4.48 GB of
video in userspace and the prototype passed surfaces without those copies.
Frame bytes, range, aspect, and PCM matched. Two visible preview layers
accepted the same 180-frame stream. With slow consumers, eight leased
surfaces bounded the proof and PCM continued. One common surface budget
across helper replacement and compatibility fallback still need
production qualification.

The scratch proof also ran through the ad-hoc signed supervisor copied
from the package. It verified the child's parent, process group, and
kernel audit identity, then accepted only that sender. File fixtures
passed frame and PCM parity, format change, stale descriptors, and
abrupt exit. In two alternating pairs on live 4K30 loopback RTSP, raw
and IOSurface arms published all 198–199 received video frames and
scheduled advancing PCM. Median combined proof-process CPU fell from
1,488 to 469 ms over the seven-second runs. The median first publication
was 453 ms in both arms. The framed picture payload fell from 2.46 GB
to about 3.2 KB. The extra tests are under
`build/iosurface-supervisor-proof/` and use generated input. They do
not enable the transport in the developer package.

The previous guarded external RTSP decoder trial hit a duplicate HEVC DTS.
In three matched paced loopback trials, both decoder paths rounded distinct
picture timestamps to the same 24 fps encoder tick. The software muxer
corrected 25 duplicate timestamps by one tick, while strict hardware
decode exited on the first collision. Commit `f75852f` keeps the filter's
90 kHz time base on the existing opt-in path. All three trials published
with strictly increasing DTS and no corrections. H.264 and HEVC B-frame
fixtures produced ordered pictures and continuous decoded stereo PCM.
Chromium presented advancing WHEP video. A codec-tag change triggered the
existing software fallback and a fresh reader played on the same link.
Browser reconnection across that change and physical inputs remain open.

Two AVFoundation capture prototypes used generated NV12 and audio. Moving
the packet copy outside the capture lock cut 4K30 audio callback p99 from
204 to 7 µs, with no consistent total CPU change. Retaining eligible
planes cut median FFmpeg CPU from 264 to 205 ms. The retained-plane trial
fell back to copying when its bounded pool filled. Both prototypes matched
720 decoded 4K frames and preserved the tested packet timing and audio.
Physical capture pool capacity and live A/V delay remain unverified.

The outgoing thumbnail reader used a median 2.90% of one core at 4K30
with Chat and Sharing details closed. Resize accounted for 1.28% of a
core. A demand-only experiment removed the hidden reader and made the
LIVE indicator return to checking. In one paired accessibility check,
Chat capture readiness moved from 0.50 to 1.18 seconds after reopening.
The package keeps continuous confirmation and the existing capture path.

For Mac screen and window sources, a direct local picture from the encoder
handoff avoids the private RTSP reader and decoder. In paired generated 4K30
trials it saved 12.2 points of one core across the app and local helper using
a bounded app-owned copy. Borrowing the capture surface saved 14.7 points,
but renderer retention could exhaust the simulated capture pool. The copy
allowed all 60 producer acquisitions in that pressure test. The proof kept
both private and audience encodes, preserved framing and presenter pixels,
and checked that a raw frame could not establish relay readiness after
publisher loss. The raw capture and existing decode disagreed on matrix tags.
The bounded copy could normalize to the existing display metadata. Actual
ScreenCaptureKit and renderer lifetimes still need qualification.

At one and eight loopback viewers, pinned MediaMTX used 4.1% and 18.5% of
one core, and transport grew from 8.64 to 69.26 Mbps. UDP sends accounted
for 52% of sampled server CPU at eight viewers. In a separate paired
eight-viewer comparison, shared H.264 packet templates reduced CPU from
18.34% to 16.38% of one core and allocation volume from 463 to 279 MB per
24 seconds. The single-viewer control changed little. The scratch server
matched 50,414 RTP packets. Loopback pacing showed no loss advantage and
one paced run dropped 30 frames at presentation. The package retains the
pinned release.

The combined checkout at `dc2daf1` passed `scripts/check.sh` against the
signed developer package. It ran 408 XCTest cases with two opt-in skips,
39 Python tests, 90 Node checks, the preview bridge integration, and all
ten media probes. The final large-keyframe probe decoded 517 frames in
seven seconds with zero decoder errors. The extracted Mac ZIP passed
strict signature, provenance, and linkage checks. The receiver's 122
Python harness tests passed in addition to the JVM and APK checks above.
These packages contain the gateway, recovery, chat, network inventory,
and TV changes from this round. The media prototypes are separate.
Austin Deliveries verified both packages under Setbeam / Steady-State
Efficiency.

Local reproduction files are under `build/logs/steady-state-efficiency/`.

## Screen copies, audio scheduling, and viewer load, 2026-11-29

This round starts at `e49842b`. ScreenEncoder writes Annex B prefixes in one
owned output and uses CoreMedia's copy API if the sample crosses block
boundaries. The empty screen writer reuses that access unit's storage.
In six paired converter runs over 80 synthetic 5 MiB keyframes drawn from
separate buffers, median CPU time fell from 44.14 to 14.48 ms. In the
generated 4K H.264 fixture, 8,000 ordinary conversions fell from 34.37 to
16.34 ms, and the encoded output matched byte for byte. The tracked test
covers a split length prefix and rejects a truncated unit. These timings
isolate conversion from capture, encode, and presentation.

Unmuted native playback posts audio work when PCM is due, the audio epoch
changed, or a periodic renderer status check is due. Three paired silent
PCM runs each scheduled the same 192,000 samples during the measured four
seconds. Audio queue dispatches fell from 500 to 200 in that window and from
101 to four during an 800 ms input gap. The video preview and renderer
continued advancing. These counts measure scheduled work.

The packaged 4K sample passed local mute and unmute with the main and
floating previews in light and dark. Its first mixed fixture hit an RTSP
muxer timestamp error. The successful repeat used a 30-second generated
video and a continuous silent AAC track. The packaged ScreenCaptureKit
pressure probe also passed brief stalls, persistent recovery under Hold,
and shutdown. A separate padded-NV12 row-copy trial matched the bridge's
output hashes at both sizes and used slightly more helper CPU, so the
bridge retains its existing conversion.

Pointer fan-out now encodes each visible row once per flush. A channel
can skip a duplicate empty snapshot for the same revision. Clears after a
queued nonempty snapshot, nonempty refreshes, and control pongs still
go out. In three A/B runs per build with 16 loopback WebSockets, median
server-side preparation fell from 588.4 to 140.7 µs during motion and from
89.8 to 7.3 µs while idle. After the initial snapshots, the measured idle
runs sent zero pointer data frames, down from 3,632 across the baseline runs.

Chat compares a mutation revision scoped to the share and viewer pass
after admission. The browser uses that version for render decisions on
versioned responses and compares content on legacy arrays. Seven paired
loopback runs with 100 messages and eight reactions per message cut median
validator time from 55.67 to 0.21 µs and HTTP response time from 304.21 to
238.75 µs. Unchanged results still carried a four-byte body. Shorter
batches resolved ephemeral-port exhaustion in the first benchmark.

The Accsoon HEVC packetizer scans Annex B start codes in the existing
byte buffer. Across nine paired optimized runs of 450 generated access
units, median CPU fell from 69.19 to 18.13 ms at 21.28 Mbps and from
375.89 to 96.29 ms at 116 Mbps. All 44,188 normalized RTP packets matched.
An offline RTMS assembly and packetization replay also matched all 3,801
RTP packets and all 88 decoded frame hashes. Physical transmitter tests
remain separate.

The RTSP discovery trials retained the current settings. Faster isolated
joins changed mux timestamps, dropped sparse publisher startup, or switched
native decode to software. The silent reader trial reduced negotiated
tracks from two to one and showed no clear first-picture gain. A separate
sender-report check found a thumbnail PTS difference with video-only
negotiation, so that option stays in the lab.

Adaptive screen capture schedules the next still refresh or display
check. Changes arm the configured-rate burst that releases Annex B
pictures. With three paired generated-window runs, still callbacks fell
from 150 to 10 in five seconds. Median repaint-to-decode fell from 87.4 to
77.5 ms. The longest measured delay was about 115 ms in both arms. Median
first burst gap rose from 33.3 to 42.2 ms and later gaps stayed at 33.3 ms.
The integrated version preserves adaptive cadence for explicit rate caps
above 2 fps. Presenter cursor highlighting still requests the configured
rate. The no-picture display deadline has its own scheduler test. The final
packaged window's private relay ran at 1.97 fps still and 29.97 fps moving.
An explicit 5 fps cap ran at 1.97 fps still and 5.01 fps moving. The first
cadence probe missed timing fields in CSV output. It passed when reading
the packet JSON.

Android TV wakes the controller on the first accepted EGL swap after
admission, a surface reset, or a stale gap. The deterministic timing
fixture measured 1, 125, or 249 ms waiting for polling. The wakeup could
publish Live and playing evidence in the same simulated turn. The closed
diagnostics panel went from ten timer callbacks to zero over ten simulated
seconds. The integrated receiver passed 109 JVM tests, 122 Python harness
tests, lint, debug APK assembly, and APK signature verification. The isolated
emulator passed admission, diagnostics, Hold and Resume, Stop, and removal
across restart. The emulator repeat used a private-port test listener and
accessibility after an OCR timeout. A diagnostic run opened the default
MediaMTX MoQ ports briefly before cleanup. Later fixture runs disabled MoQ.
Physical TV latency and power remain unmeasured.

The private viewer-requested keyframe experiment remains opt-in in local
commit `97f3fca`. Twelve matched Chrome joins reduced median first picture
from 1,330 to 1,039 ms. Video RTP rose 32% during repeated joins. The
established viewer reported zero drops in four runs. Constrained links and
physical viewers still need qualification.

The guarded external RTSP VideoToolbox experiment remains opt-in in local
commit `160df7e`. The live BT.709 controls cut audience publisher CPU by
86% for 4K30 H.264 and 80% for 1080p24 HEVC. Full-range, missing tags,
non-square pixels, and Main 10 fell back. A separate HEVC fixture hit
non-monotonic DTS. Physical devices and browser recovery after format
changes remain unverified.

The built-in hardware audience publisher waits for video from the current
private publisher. A failure switches to software while that same input
is healthy. In three paired ScreenCaptureKit trials, median first guest
RTSP picture after a live private publisher exit fell from 4.89 to 2.71
seconds. Early Resume took 2.36 and 2.40 seconds, respectively, and the
updated arm kept VideoToolbox. The baseline had already switched to
software before the live exit. The regression exercises startup waiting,
outage recovery, Stop during a deferred start, and genuine hardware
failure. The isolated test run used the stock port 80 fixture, released it,
and passed an additional ephemeral-port repeat. The final packaged window
probe kept hardware decode and the same link through a live private
publisher exit, resumed video after Hold, and preserved private monitoring
after Stop.

An intermediate Mac checkout run stopped during the format probe when
MediaMTX reported a wildcard TCP bind conflict. The sequential run against
the combined package at `4f6b093` used `MTX_MOQ=no` and passed 407 XCTest
cases with two opt-in skips, 39 Python tests, 90 Node checks, the preview
bridge integration, and the first nine media probes. The last probe logged
two H.264 decoder errors when the monitor joined the 1,750 KiB keyframe
fixture. Two isolated repeats with the same packaged helpers decoded 531
and 522 frames in seven seconds without errors. The Chromium chat audit
and the extracted Mac developer ZIP's signature, bundled helper, and
linkage audits passed separately.

The Mac developer ZIP and TV debug APK were privately delivered and
verified under Austin Deliveries / Setbeam / Performance Round. The
keyframe and external decoder experiments are separate from these builds.

Local measurements are under `build/logs/performance-round-2026-11-29/`.

## Screen publisher backpressure, 2026-11-29

Setbeam pauses new raw screen encodes after 67 ms of continuous pipe
pressure. It retains the latest capture and drains queued encoded bytes in
order within the 8 MiB limit. A full drain resumes submissions. After one
second, a final nonblocking drain hands a still-blocked writer to the
existing source recovery, including when capture ticks have stopped.

In generated 4K30 runs, median time from reader resume to the first fresh
picture fell from 228.5 to 83.5 ms after a 400 ms pause. All three 800 ms
pauses kept the original encoder and publisher. The previous runs all
closed on overflow. The healthy controls skipped zero frames and every
submitted picture decoded in order. A persistent stall invoked recovery
once after about 1,006 ms of pressure. These are generated fixture results.

A real ScreenCaptureKit window probe using the packaged helpers kept all
media processes and the same viewing link through 400 and 800 ms pauses.
A longer pause retired the private publisher and recovered the same window
while the holding publisher stayed active. After a fresh private frame,
Resume decoded video on the same link and Stop kept private video advancing.
Shutdown reaped the owned helpers. An earlier probe resumed as soon as it
saw the replacement PID and got a transient RTSP 404 before recovery. The
repeat waited for the replacement to deliver a fresh frame.

The first checkout run exited with SIGPIPE during the short-address
listener tests. The test client now suppresses that signal on its own
socket, like the existing fragmented-request client. The repeat passed
398 XCTest cases with two opt-in skips, 39 Python tests, 90 Node checks,
and all ten media probes. The large-keyframe probe decoded 550 frames in
seven seconds with zero decoder errors. The window lifecycle probe passed
occlusion, resize, minimize and restore, and source identity checks. The
extracted developer ZIP passed signature and dependency audits. Real
display-mode changes and physical receivers remain outside this pass.

Private delivery `20261129T195533Z--be9987e28df3` is verified.
[Screen recovery developer build](https://drive.google.com/drive/folders/1SPVkr3Pmr4f_Zj3gRC-J-jGOar9EDg0B)

Local package and probe logs are under
`build/logs/screen-backpressure-2026-11-29/`.

## Native preview work and screen-sharing references, 2026-11-29

This pass starts at `f1b3597`. The source review records what Mira, RustDesk,
iShareScreen, OpenScreens, and DeskPad do with capture, buffers, or late
viewers. It links to the pinned production paths and the Setbeam experiments.
[Screen-sharing references](research/screen-sharing-performance-references-2026-11-29.md)

- The native decoder still uses its owned pipe. Setbeam reads up to 64 KiB
  from it per ready callback. In a generated 4K30 decode of 480 video and
  801 audio records, reader callbacks fell from about 365,580 to 91,969.
  Reader CPU fell from 0.77 to 0.35 seconds. Both arms delivered the same
  record counts, byte count, and final video timestamp. A separate run through
  the production reader matched the full 5.98 GB output by SHA-256. The
  regression test requires a four-byte read before EOF and checks byte order.
- The muted preview sleeps until video arrives or a picture is due. Three
  paired 2 fps trials cut the median active schedule from 354 to 11 callbacks
  and the two-second gap from 251 callbacks to zero. All eight pictures reached
  the preview, including after a timestamp reset and mute changes. A newly
  exposed timestamp jump now prompts an immediate clock check. Unmuted sound
  continues to use the existing repeating scheduler and shared clock.
- Before adding copy coalescing, three paired packaged runs used a generated
  4K30 sample and eight-second windows. Median app CPU fell from 15.75% to 9.36%
  of one core, with approximately 30 pictures published per second in both arms.
  Total helper CPU varied across runs. A separate playback run with a silent
  audio track verified that PCM starts again after two mute toggles while the
  picture keeps advancing. Stop preserved the monitor and Quit reaped its
  helpers.
- Under a 400 ms main-queue stall, the preview keeps one due raw frame and
  copies it when the main queue can accept it. Three paired 4K30 repeats
  with the integrated scheduler cut copies through recovery from 12 to 2 and
  copy CPU from 6.63 to 1.02 ms. The newest due picture was published on the
  main queue about 0.62 ms after release. Normal delivery, timestamp resets,
  source silence after the stall, and Stop passed.

The first silent 4K fixture attempt used a `pcm_u8` decoder absent from the
bundle. The successful generated fixture reused the bundled Hold audio track.
In the separate sparse check, the first 4K sample hit a publisher timestamp
error. The 1080p video-only repeat advanced at 1 fps and continued after Stop.
The first full suite stopped at `The video service could not start.` in
`testFailedApprovalEndsSharingBeforeUnsafeMediaCanRecover`. That case passed
in isolation. The second suite stopped at `Address already in use` in the
presence replacement fixture. It now lets the listener bind an OS-selected
port in one step.

The final `scripts/check.sh` passed against the packaged helpers. It covered
397 XCTest cases with two opt-in skips, 39 Python tests, 90 Node checks, and
ten media probes. The large-keyframe probe decoded 548 frames in seven
seconds with zero decoder errors. The exact developer app passed generated
4K30 main and floating preview checks in light and dark, repeated PCM mute
and unmute, 1 fps playback, Stop with continuing private video, and Force
Quit cleanup. The extracted developer ZIP passed signature and dependency
checks. Physical display changes, cameras, transmitters, and viewers remain
outside this pass.

Private delivery `20261129T193705Z--d52fddd5bbdc` is verified.
[Native preview developer build](https://drive.google.com/drive/folders/1u3oYfn2cGNYoQRP_HMoBU1QcE_S779cQ)

Measurements, probes, and copy-only test app bundles are under
`build/logs/cross-project-performance-2026-11-29/`.

## Publisher readiness, viewer recovery and camera ingest, 2026-11-29

This performance pass starts at `aac12c8`. GPT-6.2 Sol agents at xhigh
effort reviewed the source, private monitor, gateway, audience players,
and the design used by Sill. Candidate changes went through isolated trials
before they were added to the build.

FFmpeg's first positive video report now prompts Setbeam to check the
current publisher against MediaMTX's path and codec requirements. The
bundled helper checks progress every 200 ms during video startup and
returns to one report per second after the first positive count. The
500 ms watchdog still handles health and recovery. Hold and Resume both
close the existing publisher's process group before starting the successor.
The replacement can publish under the same viewing link on the first try,
even when the old publisher is paused.

| Median readiness, five paired sample runs | Previous | Updated |
| --- | ---: | ---: |
| Connect the sample | 1.662 s | 0.378 s |
| Go Live | 2.528 s | 0.506 s |
| Hold | 1.521 s | 0.231 s |
| Resume | 4.569 s | 0.910 s |

These times measure Setbeam confirming the relay's output. Each arm used its
packaged helpers and the same sample. Browser presentation also depends on
negotiation and keyframe timing.

The browser now gives each WHEP attempt its own bounded first-picture
window. In a deterministic regression with both bundled scripts, the previous
viewer discarded a healthy retry at 10.5 seconds and sent a third offer.
The updated page kept the second offer and displayed its first frame at
19.5 seconds. It still cleaned up the late original session and replaced
a retry that never presented a frame.
With a delayed offer in real loopback Chrome, the previous page sent
three offers. The updated page displayed video on its second offer.

Accsoon's receiver now mutates the existing fragment dictionaries while
preserving the message, byte, age and retransmission limits. Nine paired
optimized assembly trials used 24,576 datagrams per arm and workload. With
512 fragments per message in reverse order, median assembly CPU fell from
48.56 to 5.70 ms. The 8-fragment reverse-order workload fell from 7.09 to
5.26 ms. All synthetic outputs, acknowledgements and gap checks matched.

Sill's timestamped capture and bounded video queues led to a private pipe
trial. Its comparison used the same 65 encoded access units. At 1 fps the
first packet took 1,005 ms through raw H.264 and 0.91 ms through a custom
streamable Matroska writer. An isolated update fell from 818 ms to under
0.07 ms at the pipe. All decoded hashes matched. An additional six RTSP
trials preserved relative RTP timestamps. These are publisher measurements.
[Sill reference revision](https://github.com/Saffsanity/sill/commit/22ab5a3e36ca59cf08dcdc1587010a735ac87a28)

The opt-in implementation is in local commit `4ef56ac`. With the updated
readiness code, two pairs of real ScreenCaptureKit window runs measured
648 versus 290 ms median from an isolated patch change to its rendered
Chrome picture. Motion rose from 26.5 to 30.2 decoded fps, and the idle
RTP rate stayed around 1.3 Mbps. In these two pairs Go Live readiness fell
from 2.46 to 1.93 seconds. First browser join rose from 2.01 to 2.13 seconds
and late joins stayed around 1.15 seconds. All four runs passed Hold, Resume,
Stop and cleanup. An earlier pass based on `aac12c8` measured slower Go Live
with the framed pipe. The delivered app uses Annex B. The Matroska candidate
needs display-mode and hardware-viewer qualification before default use.

An external VideoToolbox audience trial cut publisher CPU by 81% for
generated 4K30 H.264 and 76% for generated 1080p24 HEVC Main. Both were
paced live RTSP with audio. The direct path signaled full-range H.264 as
limited range. Hardware decode for these external feeds remains an experiment
pending color eligibility and app-level fallback checks.

The first full check stopped in the `.local` probe with `An admitted viewer at
the local address did not receive its own reader.` The probe read from the
gateway immediately after enabling approval replaced the publisher. It now
waits for the replacement to become live and publishes that snapshot before
checking the admitted credential. That check passed in isolation. The first
WebKit run also used an older compiled checker and timed out waiting for the
chat button. The current checked-in WebKit script decoded the sample and passed
all seven layouts on the repeat.

The first opt-in Chrome soak waited for the hidden name field in a watch-first
share. Its next run reached both viewers, Hold, and Resume, then counted only
45,952 of 48,000 requested interleaved audio samples after Resume. The final
run used the existing Hold probe's decoded-sample clock and passed with
two Chrome viewers, 30 seconds of timed playback, silent Hold, restored audio,
publisher stalls, Stop with advancing private video, and 19 owned processes
accounted for at shutdown. The packaged sample also passed Force Quit cleanup.

The full repeat of `scripts/check.sh` passed with the final developer app's
bundled helpers. It ran 395 XCTest cases with two default skips, 39 Python
tests, 90 Node checks and all ten media probes. The large-keyframe probe
decoded 547 frames over seven seconds with zero decoder errors. ScreenCaptureKit
also passed the real window lifecycle probe. The package and its extracted ZIP
passed signature, provenance and dependency audits. Physical transmitters,
cameras and receivers remain outside these checks.

The ad hoc signed developer ZIP was verified in private delivery
`20261129T174407Z--6823346981c1`.
[Performance developer build](https://drive.google.com/drive/folders/1-PX6wk6cWmmxOFUbQNxHGCrNeBn3x6T7)

Local measurements and checks are under `build/logs/performance-loop-2026-11-29/`.

## Still screen sharing and idle work, 2026-11-27

Seven GPT-6.2 Sol agents at xhigh effort audited capture, encoding,
camera and transmitter paths, native previews, the gateway, browser and TV
playback, and startup. This pass starts at `748bb65`.

Mac display and window capture now skips redundant encode submissions.
ScreenCaptureKit can report a complete frame and a full-window dirty rectangle
even when the pixels match. Setbeam checks the visible luma and chroma bytes in
those frames. Still images refresh about twice per second. A change restores
the configured cadence immediately and sends a short burst so the existing
H.264 parser can release an isolated update. Presenter cursor highlighting
keeps the configured cadence for hit testing. The audience sends fewer full
keyframes while the refresh rate is low. Explicit 1 fps output uses its
existing keyframe schedule.

Three paired trials used the same release probe and generated Mac window at
approximately 1400 × 828. The fixed arm set `SETBEAM_FIXED_SCREEN_CADENCE=1`.
The host CPU figure covers the capture process and three media helpers. The
video figures count compressed payload and exclude audio and transport headers.

| Still-window median | Fixed | Adaptive |
| --- | ---: | ---: |
| Private video frames per second | 30.0 | 1.92 |
| Private video payload | 3.96 Mbps | 2.56 Mbps |
| Audience video payload | 2.72 Mbps | 1.59 Mbps |
| Host media CPU, percent of one core | 6.43% | 2.59% |
| Go Live to available output | 1.54 s | 2.00 s |
| Late RTSP reader to decoded picture | 1.09 s | 3.14 s |

The separate Chrome WebRTC pair measured RTP payload plus header bytes. A
still viewer fell from 2.42 to 1.37 Mbps and decoded about two refreshes per
second. The adaptive run rendered its isolated patch change after 647 ms
and averaged 26.5 decoded fps while the patch moved. The fixed run recorded
458 ms and 30.5 fps. Two joins in each arm rendered a first picture within
1.1 seconds. The longer keyframe spacing can delay a later join, depending on
when the viewer connects.

- The silent outgoing preview wakes for new video packets and scheduled
  presentation times. In four paired 384 × 216 at 8 fps trials, scheduler
  callbacks fell from a median of 499 to 63 over four seconds and from
  374 to zero in a three-second gap. Active process CPU fell from 34.8 to
  23.2 ms. All 36 expected frames arrived, including after a timestamp reset.
- An unchanged browser chat poll with 100 messages now returns four body
  bytes, down from 71,677. The standalone history processing median fell
  from 718 to 39 µs. The gateway checks each poll's share and admission before
  comparing the version. Android TV and older browser pages still receive
  their JSON array.
- The Wireless chooser reuses its first network inventory when there is no
  verifiable route to probe. Under that condition it makes one inventory
  call per poll. Median inventory time fell from 46.3 to 22.0 ms per poll
  over three runs of 120 polls per arm.

The first strict one-second private keyframe trial made VideoToolbox emit a
full keyframe at every half-second refresh. A 4K encoder sweep reproduced it.
The chosen 1.65-second limit produced six keyframes over 16 still refreshes
in that sweep, compared with 16 at one second. The initial text-heavy window
fixture intermittently aborted inside CoreText. The repeat uses generated
geometry and can move one small patch on demand.

Chrome passed real WHEP playback, Hold, Resume and Stop in both arms. The
real ScreenCaptureKit window probe passed occlusion, resize, minimize and
restore, exclusion of a replacement with the same title, and owned process
cleanup after the fixture change. The packaged native main and floating
previews showed the generated 4K sample in light and dark and kept playing
after Stop Sharing. Chrome also passed the chat regression checks. Physical
cameras, transmitters and TV receivers remain outside this verification.

The first full local check stopped in `ViewerAuthorizationFailureTests` with
`The video service could not start.` That case passed on the repeat. The final
`scripts/check.sh` run used the developer build's bundled tools and fixtures.
It ran 390 XCTest cases with two opt-in skips, 39 Python tests, 88 Node checks
and all ten media probes. The large-keyframe probe decoded 501 frames in seven
seconds with zero decoder errors.

The next measured CPU candidate is direct VideoToolbox decode-to-encode for
external 8-bit H.264 and HEVC. Isolated 4K file runs used 90–92% less audience
publisher CPU. It needs live recovery, Main 10 fallback, color and audio timing
checks before broadening the current eligibility. Other camera opportunities
include ownership of Accsoon fragment buffers and removing two raw AVFoundation
copies. A synthetic Accsoon packetization trial reduced median CPU from 47.2
to 32.3 ms for 240 units. The Pyro H route check and owned relay retirement
need performance measurements with a verified transmitter route.

For faster first pictures, a framed private pipe can avoid waiting for the next
Annex B access unit. An isolated Matroska trial emitted its first packet in
3 ms, compared with 912 ms for the tested raw pipe sequence. An event-driven
readiness check could also avoid part of the 500 ms health-poll delay. Viewer
feedback currently cannot request a new keyframe from the audience encoder.
Qualify loss recovery and late joins on a physical TV and phone before
lengthening that interval further. Other measured work includes coalescing
4K preview copies during main-thread stalls and measuring per-viewer WebRTC
egress under asymmetric loss.

Local measurements and test logs are under
`build/logs/static-screen-2026-11-27/`.

The ad hoc signed developer ZIP passed extraction, signature, and dependency
checks. Private delivery `20261128T044554Z--caa7701191e6` is verified.
[Still screen developer build](https://drive.google.com/drive/folders/1QKYH9SqwD0cFj6jySbM_U8TCcGxTvLJy)

## Performance follow-up, 2026-11-27

Five GPT-6.2 Sol agents at xhigh effort reviewed the shipped build 44
paths for media, native monitoring, browser playback and Android TV.
The follow-up keeps the existing independent private and audience feeds.

- The preview helper writes packed NV12 planes directly. Four paired
  runs with a generated 4K30 H.264 and Opus clip through a real stdout
  pipe reduced median helper CPU time from 0.25 to 0.20 seconds and
  peak physical footprint from 42.62 to 34.90 MiB. All runs delivered
  120 video frames and 201 PCM packets. The complete protocol output
  matched byte for byte. Packed and padded full-range H.264, resized
  video, HEVC and odd-size Motion JPEG also matched the baseline.
- The main monitor and source thumbnails subscribe directly to pictures
  through their AppKit layers. SwiftUI observes picture availability and
  dimensions. The floating window still draws from the same private
  decoder.
- Source changes and Quit retire the private reader off the main actor.
  Across three laps per arm with a deliberately stalled supervised
  helper, the median longest main-actor gap dropped from 2,026 to
  14.55 ms. All six groups exited. The replacement still waits about
  two seconds for the stalled reader to retire in this fixture.
- Remote viewer joins and heartbeats skip the full network inventory.
  An optimized standalone test of the gateway's address check over
  320 calls per arm measured a median of 11.989 ms before and 0.071 ms
  after. Both eligible addresses on the Mac matched the original
  classification. This measures the address check on the serial gateway
  queue. A separate physical viewer was unavailable.

The developer package passed its signature and dependency audit. The
packaged app's main and floating previews displayed the generated 4K
sample in light and dark mode. Both runs kept the private preview moving
after Stop Sharing and cleaned up the tracked processes on Quit.
The ad hoc signed developer ZIP passed extraction and signature checks.
Private delivery `20261128T032733Z--3f365cb54d0e` is verified.
[Performance developer build](https://drive.google.com/drive/folders/1DPUcuH_-5CqDB4_a3xgIa1z6ualbBG9m)

The first checkout check stopped on the loopback bridge timing test.
An initial RTCP clock adjustment of 116,911 µs exceeded the test's
window. The bridge check passed on the repeat. The first test compile
found an old `$picture` subscription in the opt-in soak test. The new
subscription compiles on the repeat. The first package build hit
XCBuild's `database is locked` error while that test build was running.
The package build succeeded when run on its own.

The repeat of `scripts/check.sh` passed with the packaged helpers and
fixtures. It ran 383 XCTest cases with two opt-in soaks skipped, 39 Python
tests, 88 browser Node checks and ten media probes. The private RTSP
playback test delivered 65 advancing frames without invalidating SwiftUI
layout. The large-keyframe probe decoded 523 frames with zero errors.
Physical transmitters, cameras and TVs were outside these checks.

Two packaged 4K starts took about 1.45 seconds from the start-sharing
event to confirmed audience output. In both, the preview decoded a
picture more than half a second before the readiness gate let the app
display it. Trace the FFmpeg progress and MediaMTX
checks before changing those gates. Other remaining candidates include
the three-second Wireless picker poll, copying Accsoon fragments,
the synchronous capture error read during audience controls, and
the silent preview's idle timer. Viewer work includes unchanged chat
history traffic, Android TV's first-frame polling delay, and the
browser's wait for the first usable keyframe after WHEP. Local
measurements are in `build/logs/performance-2026-11-27/`.
[Previous efficiency audit](research/efficiency-audit-2026-11-24.md)

## Setbeam 0.3.2 build 44, 2026-11-24

The [public prerelease](https://github.com/austinpresley/setbeam/releases/tag/v0.3.2-build44)
ships the Simpler v2 workflow, immediate Hold publisher cutoff, background
retirement of the outgoing preview, earlier browser join, and a bounded
preview payload reservation. Eligible preview readers and Setbeam-generated
inputs can decode through VideoToolbox. Failed hardware decoding retries in
software on the same input and viewing link. Pass-through sharing retains
software decoding for the audience encode.

Local `scripts/check.sh` passed on macOS 27 with packaged helpers and
fixtures. It ran 383 XCTest cases with two opt-in skips, 39 Python checks,
88 Node checks and ten media probes. One unchanged short-address test timed
out on the first run and passed both in isolation and in the full repeat.
The signed preview helper matched software frames and audio timing on the
8-bit hardware test and preserved aspect and BT.709 tags on resize. WebKit
played the sample, captured a chat attachment and passed seven layouts.
Quit and Force Quit left no owned media processes in the build 44 QA copies.

Apple accepted and stapled the signed app and DMG from `d5999f3`. A scheduled
Sparkle update waited in the menu during a live sample share. The interactive
install asked before ending the share, replaced a disposable build 43, and
relaunched build 44. Both interactive runs completed. Final replacement on
Project Vault took several minutes; the system-disk repeat completed promptly.
The quiet signed update also passed from a disposable build 43. The anonymous
DMG download and the HTTPS update feed match the staged artifacts. The DMG is
67,183,861 bytes with SHA-256
`325607c329367d2ff74d4f505a911a169daae1d7bfb4b7e44f10d7b7538fdb7d`.
The existing physical-device tests remain open.

The [private DMG delivery](https://drive.google.com/drive/folders/1C7HscvW2pONcGpcnn5i6VRz6xQa3-7dB) is verified, delivery `20261125T031011Z--93f437ee1ddd`.

## Efficiency audit, 2026-11-24

The local `improve/efficiency-audit` branch starts at Simpler v2 `12ca4f0`.
The [audit](research/efficiency-audit-2026-11-24.md) records findings from
36 GPT-6.2 Sol xhigh agents, with ranked changes and isolated QA evidence.

- With the outgoing preview stalled, the combined Hold trial shortened
  the time to the last observed old-publisher RTSP packet from 4.11
  seconds to 86 ms. Sample
  and simulated Pyro H checks decoded the held picture and silent PCM,
  kept private playback, and restored decoded video and audio on the same
  credential after Resume. Stop also benefited from off-main preview
  retirement.
- Starting browser join on the first accepted state cut median first
  picture from 2.29 to 0.64 seconds in Chrome and from 2.50 to 0.69 in
  desktop WebKit. The guarded path also passed the real Chrome Ask first
  check and 85 Node cases, including the existing suite.
- A validated packet-capacity reservation cut matched-cadence 4K app
  footprint from 814 to 125 MiB. An isolated reserve-only pipe validated
  all 36,000 frames in 20 minutes. Five concurrent 4K media processes used
  66.4% of one core in the current path and 17.0% in the VideoToolbox
  trial. Hardware startup and midstream software fallback need product
  integration and format qualification.

The final stock `scripts/check.sh` passed with matching Simpler v2 helpers.
It ran 380 XCTest cases with two opt-in skips, 39 Python checks, 87 Node
checks and ten media probes. The two-hour generated 4K repeat passed with
two Chrome viewers, simulated stalls, Hold and Resume, and Stop leaving
private frames advancing. It peaked at 840.8 MiB in the headless host.
First and final quarter means were 654.2 and 626.0 MiB. The first attempt
hit the memory-growth guard. The repeat sampled a full minute of warm-up
and kept the same thresholds. All 29 tracked media processes exited.

The prototypes live in ignored lab copies. The [audit](research/efficiency-audit-2026-11-24.md)
records the stock fixture retries and remaining physical device checks.
Local evidence is in `build/logs/efficiency-audit/`.

## Simpler v2 implementation, 2026-11-24

Austin approved all six Simpler v2 changes ("Do all"). Three open questions
took these defaults: the Sound check reports the outgoing audio track instead
of an Expected Sound choice, frame rate stays under the LIVE menu's ellipsis,
and unnamed viewers keep the gateway's existing device-and-session name
(such as "iPhone 2") rather than a new "Guest N" label.

- The empty monitor lists this Mac's displays (thumbnails only with Screen
  Recording already allowed), cameras and capture devices (device art, no
  camera opened), and the last working source with a clock. Category icons,
  Stream address and Sample follow as one row.
- Go Live opens People while nobody has joined. People holds the codes, the
  Picture, Sound, Wi-Fi and Scan readiness checks, requests and viewers. The
  codes shrink to a card once someone joins. Test My Setup and its sheet are
  removed; `SetupCheck` passes when another device plays the current output.
- The Sharing panel has People and Chat. The panel toolbar button is gone.
  The LIVE menu holds Hold or Resume, Stop, the Ask first, Pointers, On my Mac
  and On display tiles, and quality with frame rate under the ellipsis. A
  sliders button beside Go Live opens it before sharing. Viewing network,
  local address and short address moved to Settings → Network.
- Permissions are tiles with a status badge or one Allow or Settings action;
  reasons are behind ⓘ.
- With Ask first off, the viewer page joins without a name once it knows the
  session state, and plays at once. The avatar shows a person glyph and a
  6-second "Add your name" hint. Chat and pointing ask for a name first.
- Viewer rows show the name, device and one status icon; session detail is
  in help and accessibility, and ⓘ appears on hover or focus.

The first `scripts/check.sh` run passed 380 XCTest cases with two opt-in
skips, 73 viewer and 14 pointer Node checks, and the Pyro H probe, then
stopped at the media probe with `The video service could not start.`
Austin's installed Setbeam was running its own MediaMTX. The remaining nine
probes then passed individually: media, recovery, viewer access, local
address, short address, source switching, formats, frame rates and keyframe
bursts. See `build/logs/simpler-v2-check.log` and `build/logs/v2-probes.out`.
Three viewer checks were rewritten for watch-first; the name card checks now
run under approval.

A QA copy of the developer build ran native UI checks in light and dark with
sample media and an isolated preferences suite. It captured the empty stage,
Go Live opening People, People with an admitted fixture viewer, Chat, the LIVE
menu, and Settings Permissions and Network. Stop retired the QA link and
private monitoring continued in both runs. The first run showed a truncated
network sentence in the compact card and a cut-off region capture; the card
now reads "This Mac only" and the capture uses the owned window. Integration
mode serves loopback only, so the readiness strip, QR card and Go Live codes
on a real network were not exercised. No physical phone, camera or
transmitter was tested, and the browser watch-first flow ran only in the
Node harness.

## Simpler v2 proposal, 2026-11-24

Austin asked for another ease-of-use rethink with before/after mockups,
minimal text and clear icons. The [proposal](simpler-v2-proposal.md) has six
pairs: sources on the empty stage, Go Live opening the codes with a
self-filling readiness strip in place of Test My Setup, one People tab with
the panel cut from four tabs to two, audience options in the LIVE menu,
permission tiles, and viewers watching before naming themselves when Ask
first is off. Befores are captures from the current build and the viewer
redesign. Afters are HTML mockups under ignored `design/mockups/simpler-v2/`.
Design only at that point. Austin then approved all six; see the implementation entry above. The [gallery, PNGs and proposal](https://drive.google.com/drive/folders/1p0o9iaqaVQad1HfLfZRyKepVawfE2HWK)
are delivered with remote verification, delivery `20261124T201432Z--07f3e81cf660`.

## Audit remediation, 2026-11-24

The local `improve/audit-findings` branch starts at `250e738`, the source
review baseline for the build 43 candidate. It integrates 14 GPT-6.2 Sol
High workstreams. The branch and its developer builds are local.

Transmitter Wi-Fi rejoin now requires consent for the exact transmitter ID
and Wi-Fi name. Starting a share revokes an in-flight scan's permission to
associate. If association has already started, the operator retries Go Live
after the join finishes. The previous global setting needs to be re-enabled
for the intended transmitter. Older Pyro H setups need a fresh discovery
to record the verified route. A newly confirmed saved setup retires the
previous RTSP or RTMP credential. The approval control waits for an in-flight
change before accepting another one.

The integration session file requires an explicit Sample QA launch. It is
private from creation and is removed at session retirement if the path still
contains the file Setbeam wrote. The first focused local check passed 18
XCTest cases for these settings, permission gates, and export behavior. The
integrated local suite passed 385 XCTest cases with two opt-in skips, and
87 Node viewer and pointer checks passed. The release verification tools
passed 34 offline Python tests after the MediaMTX notices landed. The Android
build assembled both variants. The JVM suite passed 101 tests and lint
reported zero errors and eight warnings. The fake-device provisioning and
emulator harness suite passed 120 tests, and the two added startup
regressions passed their focused runs.

The package audit caught two Swift binary search paths into Xcode. Packaging
now strips those toolchain paths before signing while retaining system and
in-bundle linkage. A disposable supervisor fixture preserved the helper's
exit status and reaped an uncooperative descendant. It also refused startup
without its originating parent and cleaned the entire owned process group
after its fixture app was killed.

The isolated Mac app displayed Invite, People, Chat, Options, Floating
Preview, Test My Setup, Permissions, and the Wireless chooser in both
appearances. Stop retired the private QA link in both runs and native
monitoring continued. The first UI harness sent a chat request without its
required `action` and got HTTP 400. The corrected fixture posted a message.
Window capture initially excluded the floating window and assumed a wrong
Settings title. Capturing the correct owned windows verified both views.

All ten media probes passed with helpers and fixtures from the local app.
Sample and simulated Pyro H each decoded the known Hold picture with zero
outgoing PCM while moving private playback kept its audio. The bitrate and
cadence probe preserved the viewing identity. The keyframe probe decoded 498
frames in seven seconds with zero decoder errors. The helper bytes are
identical in the final developer package. See
`build/logs/audit-remediation-full-check.log` for exact inputs and results.

The final developer package passed local Chrome and macOS WebKit playback and
collaboration checks. Chrome also opened a copy of an active viewing tab
with a separate pass, then reloaded the original with its own pass intact.
Force Quit left no live processes in the five tracked app and helper groups.
The packaged preview bridge preserved 4:3 display aspect and tagged BT.709
video-range metadata during resize. See the browser, Force Quit, and preview
logs under `build/audit-remediation/browser/25d4958b` and `build/logs`.

The 1280 × 720 TV emulator passed pairing, admission, remote controls,
Hold and Resume, removal, decline, admission to a new share, and Stop with
a fresh private source. The Options strip clipped wrapped labels in an
earlier run. Its buttons now share a content-sized row, and the emulator
showed both lines. Chat and pointers appeared on screen. Connection Info
clipped their diagnostics, so the panel now scrolls and puts collaboration
status near the top. The newer APK passed remote controls, including
scrolling to the receiver version, and passed chat and pointers. Gateway
recovery restored Live and decoded 18 frames in 12 seconds against the
probe's 24-frame minimum in the full run. The isolated run recovered at
22.6 decoded fps and cleared that floor. The same run passed source, media
server, and emulator network recovery and restored its settings. See
`build/logs/audit-remediation-tv-e2e-wrapped.log` and
`build/logs/audit-remediation-tv-recovery-isolated.log`.

The startup check uses Android's actual per-profile install rows and seeds a
same-share admission before reboot. The graceful reboot kept the launcher
role and background-start permission. The receiver came to the front in 3.8
seconds after boot observation began and resumed moving playback without
remote input. The operator still saw the same admitted session. The run
restored HOME and the overlay setting. See
`build/logs/audit-remediation-tv-startup-retry.log`.

Finished release installation and update on macOS 14, HDMI and transmitter
qualification, audible timing, and spoken accessibility still need the
recorded field checks. The HTTPS design still needs the trust choice and
device checks in `docs/research/viewer-transport-protection-2026-11-14.md`.
Accsoon sound first detected after the private publisher starts still needs
a reconnect. Live track changes need exact-device audio evidence.

## Release and packaging audit fixes, 2026-11-24

The publisher verifies each candidate against the origin branch and tag, the
configured Sparkle public key, and the disk image's signed app. It resumes a
matching draft or public prerelease from verified assets. The Pages push uses
the same branch commit whose appcast was checked. A stale candidate can refresh
its feed while keeping the same verified disk image and tag.

Packaging builds into private scratch, audits the fresh app before replacing
the previous output, and checks cached runtime bytes against the pinned
archives, build flags, AVFoundation patch and toolchain. The bundle records
both the upstream and patched reader digests.

All 31 offline Python release and packaging tests passed, including the
temporary bare Git fixtures. Shell and Swift syntax checks also passed. The first server-race
fixture tried to update a Git ref from inside the receive quarantine and got
`ref updates forbidden inside quarantine environment`. The corrected fixture
uses a separate ref update and verifies that Git rejects the stale push.

The packaged capture patch can land independently. Use the fresh-extraction
runtime build when combining the two changes, and refresh the bundled reader
digest after merging the browser reader changes. A real clean-checkout package
build, macOS 14 installation and update, and the startup Force Quit regression
remain to be exercised with disposable builds. Supervisor lifecycle code was
left for that runtime check.

## MediaMTX dependency notices, 2026-11-24

Build 43 carries MediaMTX's MIT license. Its helper has the same Go build info
as the checksum-pinned MediaMTX 1.21.2 macOS arm64 release archive. The helper
reports Go 1.27.2 and MediaMTX revision `914e39535ece709919ac325aaeed98d394ed9093`.
All 84 Go dependency ZIPs matched the embedded `h1` and the exact upstream
`go.sum`. The archive-pinned hls.js 1.7.3 script also matched byte-for-byte in
both helper copies.

New packages include the [module inventory](../licenses/mediamtx/buildinfo.txt)
and [pinned notices](../licenses/mediamtx/notices.txt) with the existing MIT
license. Packaging verifies the whole upstream executable before signing.
The app audit checks the bundled notice digests and the Go build-info section.
Temporary staging passed with the extracted release binary and a copy of the
already-signed Build 43 helper. The pre-signing check rejected the signed
helper, and the audit rejected a modified Go build-info section. The full
local `scripts/check.sh` passed with temporary copies of the Build 43 helpers,
including 356 Swift cases with two opt-in cases skipped, 85 Node tests, and
all media probes. All 34 offline release tests passed in a separate run.
No signing or release ran for this change.

The exact `github.com/benburkert/openpgp` source is available and has no
standalone LICENSE. The bundle includes the historical Go-origin notices and
the fork's file-level keywrap license. Terms for fork-specific changes beyond
those source notices remain unresolved.

## QA evidence audit, 2026-11-24

The checkout checks accept the original build 43 Helpers and Resources/Fixtures
without building a second runtime. The check logs record SHA-256 for each input.
The reference build 43 disk image also matches its recorded SHA-256
`d876ec04a572bbdf3c2298ac81ce6a9cbc07d5d4ecf27f2f4c11d3a5c5f7bd84`.
That digest identifies the reference disk image. The local probes run checkout
code with the packaged helpers and fixtures.

The first full `scripts/check.sh` attempt passed 17 Python tests, 60 Node
tests, the preview bridge probe, and 191 core XCTest cases. The app suite
failed with `Could not start Native playback: No such file or directory`
because the preview still looked in checkout `Vendor/bin`. After passing
the selected helper directory to the preview, all 12 focused XCTest cases
passed. The native decoder presented 63 frames over 2.634 seconds with a
6.92 ms maximum shared-clock difference. The 4K driver scheduled 120 input
attempts over 2.003 seconds and encoded 116 frames.

The Sample media probe passed. It observed an existing guest decode and then
disconnect on Hold. A new guest decoded 47 frames that exactly matched the
bundled Hold artwork and 192,000 stereo PCM samples with a peak of zero. Over
the same window the private feed decoded 48 frames and had an audio peak of
3,022. Resume restored video and audio on the same guest credential. The
probe also passed source crash and stall recovery and media-server recovery
while held. All three owned media process groups exited at shutdown.
The simulated Pyro H probe also passed. Its new guest matched 47 held frames
and measured a zero peak across 192,000 stereo samples. The private feed
decoded 48 frames while the simulator retained one upstream reader.

The first Hold measurement started the video cutoff before its initial RTSP
keyframe and collected only 27 frames. A later attempt received all held
frames and a silent PCM window, but the captured-output logger had redacted
the reference frame hashes. The Pyro H simulation also collected 189,954
samples against an expected 192,000 when an audio timestamp gap crossed its
window. The final probe hashes native decoded frame planes to files, starts
the video window at its first decoded frame, and counts real PCM samples
without filling timestamp gaps with silence.

Viewer access, local address, and short address probes passed. The short
address used port 80 and decoded 61 RTSP frames under the admitted credential.
The invalid WHEP offer returned 400 after authorization and 401 for denied
credentials. Port 80 contention still has a listener retry XCTest and the
short-address probe records a separate skip when it has to substitute a port.

Chrome measured the checked-in viewer layout at eight sizes using fixture
states, rejected hidden and ancestor-clipped composer controls, and confirmed
presented-frame and detach checks against a moving canvas track. The force-quit
runner killed its own disposable fixture and found no live members in its app
group or three groups started with the build 43 supervisor. Native feedback also
rejected a stale frame count and accepted two newer exports with advancing
frames.

The 30-second live soak passed in 126.823 seconds with two Chrome viewers.
Both delivered moving frames after Resume and recovery. During Hold both
detached, and decoded outgoing audio peaked at zero across 48,000 stereo
samples. Audience and source publisher recovery were observed 15.868 and
20.483 seconds after their pauses. After Stop the private presented-frame
count advanced from 447 to 487, and cleanup found none of the 18 observed
media processes still running.

Native window screenshots, the full Chrome and WKWebView collaboration
sequences, Force Quit on a packaged Setbeam app, signed Sparkle installation,
and physical hardware qualification remain separate gates. The full check
was followed by focused reruns, so remaining full-suite media legs did not run
in this audit.

## Invitation and viewing network, 2026-11-24

Copy and the viewing QR use the current share's ready gateway binding. The
QR uses its IP, and Copy can use the active local name. Stop and rebind
clear the invitation before asynchronous work. Save and Print check the
listener attempt, approval setting, and Wi-Fi QR again after the dialog.
A listener retry supersedes the export snapshot even when its URL stays
the same.

An outage on the selected interface keeps sharing and Hold intent while
withdrawing invitations. An observed change to its subnet, router, or Wi-Fi
identity ends sharing and preserves private monitoring. If a previously
known identity is temporarily missing, the invitation waits for it. Trust
uses the metadata macOS reports, so networks with identical observed
interface, subnet, router, and Wi-Fi values cannot be distinguished.

Typing a new viewing Wi-Fi name clears the draft password and Open network
setting. A source connection or new share waits for an active Wi-Fi scan
to finish.

The local `scripts/check.sh` run before gateway binding alignment passed
335 XCTest cases with two opt-in soaks skipped, 17 Python tests, 60 Node
tests, and all ten bundled media probes. Its Swift run used the initial
invitation changes. A focused rebuild covered the inactive-link and
feedback fixes before the media probes proceeded. After alignment with
`ViewerGateway.readyBinding`, 48 focused XCTest cases passed, including
expired and loopback links, stale binds, network changes, and export
endorsements. The local-address and short-address probes also passed on
the aligned gateway, decoding 68 and 49 audience frames respectively.
Native Save and Print interactions and physical network switching remain
outside these fixture runs.

## Gateway and viewer ledger audit

State polling and server-sent events now carry a numeric `sequence` scoped
to the share. A stream starts with its current snapshot. Updates and
keepalives use one write slot per stream, with the latest snapshot sent
after a busy write and a five-second deadline for stalled writes.
Successful playback config includes the revision and sequence from the
same snapshot as its read credential. Ordinary HTTP has a separate
64-connection budget, a fixed request deadline, and bounded header and
route-specific body reads.

A named explicit Ask can include a random UUID `requestID`. Retrying that
UUID through the same entry path within 30 seconds returns the original
pass and its current decision while the record exists. Admission and
short-address rules still apply. Pending requests that miss their heartbeat
window cannot be revived or admitted by a late event. Ledger eviction,
listener replacement, and Stop retire affected presence channels.

SessionModel can use `approve(_:)`, `decline(_:)`, and `remove(_:)` with the
original `ViewerActivity`, and read `readyBinding` for the current
listener ID, address, port, and ask-only path in one snapshot. Refresh the
redirect and discovery when that binding changes or becomes unavailable.
MediaRuntime must confirm only readers accepted for the current share and
applied access configuration. Browser clients can scope sequence tracking
to their current share and use config revision and sequence to reject
stale playback results.

The focused local suite passed 66 tests, including the legacy receiver
admission flow. The first compile reported overlapping access to
`ViewerAccessLedger.records` while assigning a reader. Constructing the
reader before updating the record resolved it.

Local `scripts/check.sh` passed 336 XCTest cases with two opt-in soak
cases skipped, 17 Python tests, 60 Node tests, the preview bridge probe,
and the first seven media probes. Viewer access, local address, and
short address passed with the bundled helpers. The script stopped in the
60 fps media-format probe after measuring 59.670 fps and a 33.333 ms
frame interval against a 25.090 ms limit. The standalone media-format,
frame-rate, and keyframe probes all passed. The keyframe probe decoded
493 frames in seven seconds with no decoder errors. Live browser and TV
checks with the combined changes, physical tests, and opt-in soaks remain
outside this checkpoint.

## Scoped Pyro H playback, 2026-11-24

The discovered Pyro H setup now retains its Wi-Fi interface, local IPv4
address, subnet mask, router, access point BSSID, and RTSP port. Discovery and
private playback bind the same interface and local address. A matching
numeric address on a different route cannot open the saved stream. Older
Pyro H setups ask the operator to rediscover the input. If macOS withholds
the BSSID, the chooser explains how to allow Location access.

The new legacy-profile test initially failed with `XCTAssertThrowsError
failed: did not throw an error`. It passes with the fix. Local tests also
cover overlapping interface addresses, a different BSSID at the same IP,
a changed router, unavailable route information, and RTSP redirect rejection.
The bundled loopback fixture verified zero upstream readers during discovery,
one during playback and Hold, and zero after a simulated route change.
Hold retained the viewing link and silent output. Returning to the original
route restored one reader. The saved setup refused the mismatched route and
restored privately on the original route. Shutdown cleared the owned
processes.

Local `scripts/check.sh` passed 333 XCTest cases with two opt-in soaks
skipped, 17 Python checks, 60 Node checks, the preview bridge, and all ten
media probes. The generated Info.plist contains the updated Location
explanation. Physical Pyro H behavior and macOS Location prompts remain
unverified.

## Collaboration audit, 2026-11-24

Browser and Mac chat keep unavailable reply targets and stale attachments in
the draft until the sender replaces or removes them. Browser sends reconcile
against author-scoped request receipts that survive removal and eviction.
Chat history still uses one 100-row JSON array. The UTF-8 and encoded string
limits keep a full response below Android's 1 MiB cap. The response includes
attachment history alongside current JPEG availability.

Local headless Chromium verified reply and frame decisions, lost send
acknowledgments, retry with the same ID and payload, recovery after a polling
error, unread counts, ordered reactions, and scroll and focus preservation.
The final focused run passed 12 Swift tests, 49 viewer Node checks and 14
pointer Node checks. Local `scripts/check.sh` ran 330 XCTest cases with two
opt-in cases skipped and no failures, passed 17 Python tests and all ten
media probes. The final keyframe probe decoded 504 frames in seven seconds
with zero decoder errors. The browser used intercepted loopback responses.
Physical hardware and native chat window interactions remain unverified.

Browser collaboration uses the displayed reader's revision alongside the
gateway's revision. The parent integration supplies `freshOutgoingPicture`
for the Mac capture path. Browser capture uses the gateway's live revision
independently of native preview readiness. The TV contract and both preview
interfaces are recorded in [collaboration audit interfaces](collaboration-audit-interfaces.md).

## Source capture audit, 2026-11-24

Screen capture keeps the last complete picture during ScreenCaptureKit idle.
Blank or suspended capture drops it, including queued encoder output. Display
mode changes, stopped streams, and persistent VideoToolbox errors trigger
recovery for the selected source. The runtime waits for stream retirement
before opening the next input. The click-through shared pointer panel leaves
the presenter ring visible. The chooser rotates through eligible window
thumbnails and caches at most 18 results.

The AVFoundation patch opens the microphone object from the exact match and
bounds the first-sample waits. A local rebuild of pinned FFmpeg rejected
fabricated video and audio IDs with the disconnected-device errors. A
generated depth pixel produced VideoToolbox status `-12905` and one terminal
encoder failure after repeated errors.

A fake Master 4K on alternate loopback ports kept one upstream RTMS4 media
subscription for each of four runs. HEVC stayed live with unsupported audio,
absent audio packets, valid stereo AAC, and a change from valid to unsupported
audio after startup. Supported audio is mapped only if it arrives during the
startup check. An audio track already mapped at startup remains negotiated for
that publisher. Delayed status results no longer replace newer beacon media
flags or update a different host or discovery run.

The 49 focused tests passed, including the generated 4K screen pipe decode.
Local `scripts/check.sh` passed with the rebuilt helpers. The run reported
336 Swift tests with two opt-in skips, 17 Python tests, 60 Node tests, and all
ten media probes.
Real display mode changes, live ScreenCaptureKit stop timing, and capture-device
first-sample timing need physical verification. Hardware compatibility remains
limited to the recorded evidence. Packaging applies the updated AVFoundation
patch to pristine FFmpeg and rebuilds helpers when the patch changes.

## Unified release candidate, 2026-11-23

The local `release/unified-candidate` branch combines build 41’s signed updates
and Developer ID packaging with the November 21 Mac and browser redesign and
Android TV receiver. The combined build uses 0.3.1, build 43, and declares both
the existing RTSP Bonjour service and `_setbeam._tcp.` for receiver discovery.

Apple notarized and stapled the build 43 Mac app and disk image. All 11 Mach-O
files passed the signing and linkage audit. The disk image is staged privately
from source commit `a51a670`. Sparkle installed the final signed build into an
isolated QA copy made from the published build 41 binary. Both loopback
signatures verified, and all 125 installed files matched. A scheduled update
appeared in the menu while the final app's Sample share stayed LIVE. Chrome passed
eight layouts with decoded Sample playback and chat. macOS WebKit passed
seven layouts, rotation draft retention, and a frame attachment.

People expands one admitted viewer's details in place. Light and dark
click-throughs displayed real browser resolution, cadence, and drops, and
cleared those measurements on Hold. Early measurements included Chrome's
startup decode burst. The viewer now omits those outlying rates and waits for
a full sample interval before reporting frame rate. The 60 Node checks pass.

Highlight my cursor passed real ScreenCaptureKit capture of a generated
window and a generated virtual display at both 1 fps and 30 fps. Decoded
Chrome frames showed the ring on light and dark content and cleared it
after the pointer left. Hold, Resume, and Stop kept their expected states
and left private monitoring available. An interactive window covering the
cursor suppressed the highlight, and a moved and resized window retained it
at the original browser resolution. Source Details fit in both Mac
appearances. The initial test found that Quartz lists
full-screen utilities and cursor sprites above the selected window, so
window capture now uses AppKit's mouse hit test. The focused cursor and
settings suite passed 16 tests.

The first local suite reached the short-address check and got RTSP 404 during
its approval transition. The probe now waits for the restarted audience
publisher. Its focused rerun decoded 57 frames with the admitted reader.
Busy-workstation runs also reported 1.047 fps against 1.0 fps and 210 frames
against a 300-frame floor. Isolated reruns passed both checks, with 490 decoded
frames in seven seconds and no decoder errors in the keyframe run.

The final `scripts/check.sh` run passed with the notarized app's bundled
helpers and fixtures. It ran 328 XCTest cases with two opt-in cases skipped,
17 Python tests, 60 Node tests, and all ten media probes. The two timing-probe
corrections were test-only. The 1 fps check now measures eight seconds after
a 0.910-second RTP clock interval made its short average miss the 3% tolerance.
The preview test accepts one bounded initial RTCP shift in either direction
after an observed 116.300 ms startup interval. In the final run, the slow
upstream decoded at 1.011 fps and the keyframe check decoded 495 frames in
seven seconds with zero decoder errors. The opt-in soak runner also passed a
30-second smoke test with the notarized package's helpers and fixtures.

The two-hour endurance run completed 7,200 seconds of live 1080p30 playback
with two Chrome viewers and a moving synthetic source. The deliberate audience
and source stalls recovered in 14 and 21 seconds. Hold measured zero across
24,000 decoded outgoing PCM samples. After Stop, both viewers detached and
the private decoded frame count advanced from 72,225 to 72,284. The native
test host peaked at 48.7 MiB of physical footprint and its media helpers at
131.0 MiB. Chrome's aggregate RSS peaked at 1,130.9 MiB and the largest viewer
JavaScript heap was 4.1 MiB.

XCTest passed in 7,290.623 seconds. Both the Mac and browser reports recorded
completion in `build/logs/sharing-soak.iO1bSs/`. Editing the runner during the
test caused its enclosing shell to exit with a parse error after XCTest
passed. The two completion markers were verified directly. The current
`scripts/check-sharing-soak.sh` completed the packaged smoke run with both
markers and exit code zero.

Android assembled both APKs and passed 86 JVM tests and 102 provisioning tests.
Lint reported zero errors and eight warnings. The signed developer APK matches
the build from the November 19 recorded run. The first emulator check received
only part of the typed setup address. Its 1080p retry timed out in UIAutomator.
A separate playback run reached Android’s package manager and failed with
`Broken pipe (32)` before a share could start. A fresh 1280 × 720 emulator
boot passed 11 selected cases including admission, playback, remote controls,
chat, pointers, Hold, recovery, removal, and Stop. It restored its settings and
exited with an empty owned process group. A clean Gradle rerun again passed
all 86 JVM tests. The staged APK is the exact archive exercised by the emulator.

The physical iPad Safari Sample test passed at 1280 × 720 with Hold, same-tab
Resume, and Stop. A follow-up received no rotation or lock event during its
observation window. The onn receiver and Accsoon were unavailable for this
checkpoint. [Physical evidence](hardware-tests.md)

The notarized Mac disk image and emulator-tested Setbeam Receiver 0.2.1
developer APK were delivered and verified under Austin Deliveries / Setbeam /
Build 43. Delivery ID `20261124T042851Z--907151556fc1`.

## Native monitoring audit, 2026-11-24

The playback inbox keeps PCM queued during renderer backpressure. Mute and
clock changes invalidate queued PCM and packets still being assembled or
converted. The audio clock pauses for the renderer flush while video
continues on the shared host-time anchor. The pipe assembles one bounded
record at a time outside the inbox lock.

Native telemetry records frame publication and per-visible-layer enqueue
acceptance. A stalled layer retries the latest frame with up to two flushes.
The floating preview refits after a drag to another display. NV12 keeps pixel
aspect and supported color tags through the decoder and native sample.
Save Frame freezes the fresh private picture when invoked and writes an
aspect-correct sRGB JPEG atomically after destination selection.

The focused Swift suite passed 45 cases using the notarized build 43
helpers. Its isolated private RTSP probe published 64 frames in 2.5 seconds
at 1280 × 720 and 24 fps. The two passing runs recorded 7.07 ms and
12.37 ms maximum publication clock error, with 12 MiB and 11 MiB growth
in the 4K memory regression. Five Python timing tests and the
generated-file and loopback bridge probes passed.
The rebuilt bridge also passed a 382 × 214 NV12 fixture with 4:3 display
aspect and BT.709 tags. VideoToolbox omitted the fixture's primaries and
transfer tags on the first attempt. An explicit MP4 color tag fixture now
checks the bridge's stream-metadata fallback. One repeat with the build 43
helpers reported `fixture server did not start`. Its isolated retry passed.
An initial Swift build planned its source list while the export file was
being added and reported `cannot find 'LocalFrameExport' in scope`.
Both completed Swift runs included the new file.

The parent integration needs to fence outgoing availability and chat
attachments on the decoder generation as well as the publisher revision.
The 384-pixel, 8 fps outgoing decoder still decodes every compressed frame
before it drops or scales the decoded picture. Measure its process with
1080p30 and 4K30 live output, including CPU, footprint, wakeups, time to the
first fresh picture after a transition, and published cadence. Those
measurements can separate decode cost from scaling and IPC. Audible device
behavior, physical cross-display dragging, and calibrated color are still
open. Verification used generated sources and XCTest rather than an
installed app or the full media suite.

## Branch verification, 2026-11-21

Local `scripts/check.sh` passed 310 Swift cases with one opt-in soak skipped,
five Python tests, 58 Node tests, and all ten media probes. The short-address
probe used a substitute port while the TV fixture was listening on port 80.

The packaged Mac build passed strict recursive signature verification. All
six executables link only macOS system libraries.
Against its isolated Sample session, Chrome passed eight viewer layouts,
chat reactions and replies, frame attachments, and draft retention through
rotation. The first run reported `Composer touch targets remain 44 px`.
Restoring the 44 px targets resolved that failure. The next run timed out
clicking `#chat-toggle` after rotation because the controls had faded. The
check now taps the picture to reveal the controls before reopening chat.
macOS WebKit passed seven layouts, decoded playback, and frame attachment.

The Android build passed 86 JVM tests and assembled both APKs. Lint reported
zero errors and eight warnings. The debug APK matched the previously verified
0.2.1 developer APK and signer. All 102 provisioning tests passed locally.

The Google TV emulator passed discovery, approval, playback, remote controls,
chat and pointers, Hold, Resume, and removal. The first Stop check ran after
removal and timed out because the receiver stayed in `removed` instead of
`ended` or `searching`. The rerun started with a freshly admitted viewer and
passed Stop, continued local monitoring, and a new request on the next share.
Physical onn hardware and HDMI qualification remain open.

## Viewer page redesign, 2026-11-21

Austin approved the [viewer redesign](viewer-web-redesign.md) and its five
behavior changes. The viewer page now uses the full window for the picture.
The status tally and Sample label sit over the picture, and the viewer's
avatar sits in the corner. One icon dock holds sound, pointing, chat, picture
in picture, and full screen. On a large screen the dock fades after 3 s without
movement. The tally, Sample, and a muted-sound reminder stay visible. On a phone
held upright, the icons sit below the picture and chat stays open underneath.
The join card previews the viewer's avatar. The name note is behind ⓘ. Wait,
decline, removal, ended, and expired-link steps show one symbol and a short line.

The five behavior changes are in place:
- The screen stays on once the picture plays. The sun button is gone.
- Upright phones dock chat open, with no toggle. Turning sideways closes
  docked chat and restores the toggle.
- The not-encrypted notice is a lock button in the composer that opens the chat
  details.
- The help panel and three-dot menu are gone. Tooltips show the M, F, P, and C
  shortcuts. Network advice appears only after the picture drops or a join
  request fails.
- One tap on the pointer starts or stops pointing. Its hint shows for 4 s.
  Pointer options are in the avatar editor while pointing.

The second `scripts/check.sh` run passed. It ran 307 Swift tests, with 1 skipped,
plus 46 viewer and 12 pointer checks and 60 probe PASS lines. The first run
failed in `ViewerGatewayTests` because that test asserted the old expired-page
sentence. The assertion now checks the new sentence. Viewer checks for the
removed help, three-dot, and Keep Screen On controls were rewritten for the dock
idle, automatic screen-on, shortcuts, and one-tap pointing.

Browser QA ran headless Chrome against a local stand-in gateway, not a
Setbeam session. The stand-in served the shipped viewer files and played
`Fixtures/Demo.mp4` through canvas capture in place of WebRTC. A production
Setbeam was running on this Mac, so no integration-demo app was started.
Desktop at 1280×800 and phone at 390×844 completed join, wait, admit, chat,
the lock details, pointing, the avatar editor, rotation, Hold, and Stop.
Neither run had page errors or horizontal overflow.
`check-viewer-webkit.swift` passed all seven WebKit layouts against the
stand-in. `check-chat-webkit.swift` passed its automated steps on a LAN origin
and stopped at its manual Copy click, which was not performed. The Playwright
chat checks were updated for docked chat but were not run against an app
session. No physical phone, iPad, or Safari on iOS was tested. Light appearance
is unchanged.

## Simpler Mac monitor and Sharing panel, 2026-11-21

All eight Simpler v1 stages are implemented. Cold launch offers Screen,
Camera, Window, Wireless, the last working source when available, and
Sample. Click the last source to reconnect privately. Permissions open
from the relevant setup or Settings. The Wireless chooser shows the
recorded hardware evidence on each card, and recovery shows connection
steps with details on demand.

One toolbar tally shows Go Live, LIVE, HOLD and the transition states.
The toolbar exposes pending viewer requests and unread chat. Invite
shows Wi-Fi and Watch codes side by side. People puts requests before
admitted viewers and shows each session's playback health. Options
shows Apply Output after the bitrate or frame rate changes.

Local sample QA passed in light and dark. It opened every source route and
exercised shared playback, Hold, Resume, Admit, Decline, Remove, an output
change, and Stop with the local picture still running. The final Hold runs
reported a silent audio track. The packaged media probe measured silence
in the outgoing feed while the local preview continued. Vision decoded both
compact QR codes in light and dark screenshots. Recovery used a saved
transmitter fixture. The LAN name remained in macOS's checking state during
the UI run, so the invitation kept its IP fallback. Physical hardware
qualification is recorded separately in [hardware tests](hardware-tests.md).

The first Claude Opus 5.5 High review graded the implementation B+. The
follow-up centers the native window buttons, uses a macOS 14 copy symbol,
fixes dark-mode badge contrast and weak signal bars, and fits multiple
requests in the toolbar popover. The second review graded stages 3–8 A and
identified source label alignment in stages 1 and 2. Both rows now reserve
the same height for each icon. The Stop and output tests use real browser
playback. The Wi-Fi recovery mark reflects macOS withholding the network
name, and Options keeps the 1–15 fps choices under the ellipsis.

The first local `scripts/check.sh` run reached the media probe and reported
`The video service could not start.` The standalone media probe passed on
retry. The next run found a stale test reference to `viewersForDetails`.
After updating that test for stable People row order, the full check passed
309 Swift cases with one opt-in soak skipped, five Python cases, 59 Node
cases and all ten media probes. The final UI revision also passed all
125 runnable Mac app tests. The compact step initially timed out at
640 × 420 and 640 × 430. The final QA runs verified all three Wireless
cards at 640 × 472 and closed the chooser with Escape in both appearances.
The source tiles and category tabs share identical label baselines in
both captures. All eight stages were recaptured on the final executable
whose SHA-256 is `85f8133b3d76e2afe14828b973ad70fbc1794b575724af7bb809d255180fdf4e`.

Claude Opus 5.5 High signed off on every stage with an A. The compact
hardware chips can shorten at 640 points, and the cards retain their full
text in help and accessibility labels. QR decoding is recorded in
`build/simpler-v1/qr-vision-reviewed.log`.

The developer archive is `Setbeam-0.2.0-build42-simpler-v1-macOS-arm64.zip`.
Its SHA-256 is `c888d7286e85bac1a1af12ce57725bea34d750827118a71166d085d634f4544e`.
The extracted bundle passed strict recursive signature verification. It
is an unnotarized developer build with ad-hoc signatures. All 38
files matched the build and all six executables use arm64 and macOS
system libraries. The QA executable matched the distributable executable
byte-for-byte after removing the two ad-hoc signatures.

On the final reviewed source, local `scripts/check.sh` passed again with
the runtime helpers and fixtures from the extracted ZIP. The run passed
309 Swift tests with one opt-in soak skipped, five Python tests, 59 Node
tests, and all ten media probes. The result is recorded in
`build/simpler-v1/check-reviewed.log`. A separate macOS WebKit run decoded
the sample, exercised a chat frame attachment, and passed seven layouts.
Austin Deliveries verified the upload under Setbeam / Simpler v1.
Delivery ID `20261121T111353Z--23b5c1cf7d2f`.

## TV setup and remote controls, 2026-11-19

Receiver 0.2.1, version code 5, opens on a list of Macs. One OK on a
discovered Mac pairs and requests admission. Manual address entry and TV
startup have their own screens. Playback controls now fit in a single
icon-led row with clear focus. Short status messages tell the viewer
what to do next.

All 86 Android JVM tests pass, lint has zero errors and eight warnings,
and the debug APK matches the existing developer signer. The complete
local `scripts/check.sh` passed on retry after a UDP port collision.
All eight Google TV emulator steps passed against the real Mac stack.
Separate fresh-install checks verified pairing by discovery and typed
IPv4 address, each reaching the Mac's approval queue before media.
Physical onn hardware and HDMI qualification remain open.
[Verification](verification-tv-receiver-usability.md) records the runs.

The [developer APK and four before-and-after comparisons](https://drive.google.com/drive/folders/19wy9eb2L5EVlIfT2-Dk4_wH6ggj7p-nu)
are delivered with remote verification, delivery `20261119T083949Z--04c21d4a3b46`.

## TV receiver 0.2.0, 2026-11-18

Austin asked to fully build out the Android TV app, unattended. Receiver
0.2.0, version code 4, adds read-only session chat (a menu panel, plus
optional pop-ups). It shows other viewers' shared pointers as an option. It
adds a Sound choice and lists Macs on the network in setup. The menu gains a
second row and simple icons. Chat and pointers follow only the admitted
pass and clear at once on refusal, removal, lapse, a new share or Stop.
Pop-ups and pointers are off by default, so playback stays clean. No Mac
source changed.

An independent review found a pointer keepalive bug, ended-share chat
binding, test repeatability, chat focus and port filtering. All are fixed with
regression tests. The Android build passes 86 JVM tests and lint with zero
errors and 18 warnings. `verify-apk` confirms the existing developer signer.
The full `scripts/check.sh` passes: 310 Swift tests with one opt-in soak
skipped, five Python cases, 59 Node cases and all media stages.

All eight real-stack Google TV emulator steps pass, including the new
chat/pointers case. A second viewer's pointer stays visible past the Mac's
20 s silence limit. Earlier harness failures from slow 4K captures and OCR
misreads are recorded. The setup list is unit-tested only, and no hardware
claim changed. See [verification](verification-tv-receiver-0.2.0.md).
The [APK, screenshots, guide and checksums](https://drive.google.com/drive/folders/1JWAD4wLfm9KGshqXK7gOPmKDtP0J6KOW)
are delivered with remote verification, delivery `20261118T094113Z--5199e96d8b69`.
The receiver tree was still uncommitted at this checkpoint.

## Simpler UI proposal, 2026-11-18

Austin asked for an ease-of-use rethink with before/after mockups, keeping
text minimal and using clear icons. Eight pairs cover first run, the source
chooser, transmitter recovery, live, Hold, Invite, People and Options. The
proposals: one Go Live/LIVE/HOLD tally replaces the command bar, viewer
avatars with health rings, one-click admit, icon tabs with badges, source
tiles on the empty stage, a recovery checklist, and icon-led options. SAMPLE,
Untested and Stop Sharing stay as words. Befores are build 39 captures,
plus two redrawn from current SwiftUI source. Afters are HTML mockups under
ignored `design/mockups/simpler-v1/`. Design only: no app source changed and
no build, check or physical test ran. Austin has not yet chosen what to build.
The [gallery and PNGs](https://drive.google.com/drive/folders/1cYx-dsg7Awm_QBlsiX9M8rCvVaeEZ_YV)
are delivered with remote verification, delivery `20261118T081232Z--8897b21d86dd`.

## TV remote menu, 2026-11-18

Austin approved the OK menu. Receiver 0.1.2, version code 3, opens Receiver
options from OK during playback or from the status-card button. Left/Right
and OK select Connection info or Mac settings. Back dismisses the menu or
information overlay without leaving playback. The menu hides after 10 idle
seconds, with input extending that timer. Playback stays clean when it closes.

The local Android build passes 69 JVM tests and lint with zero errors and
18 warnings. APK verification confirms the existing developer signer. The
full local `scripts/check.sh` passes, including 310 Swift tests with one
opt-in soak skipped, five Python cases, 59 Node cases and all media stages.
All seven real-stack Google TV emulator cases pass, including menu navigation,
video continuing beneath it, timeout/reset, pending requests, Hold and removal.
Initial Back testing found a text-input transition on entering settings;
the initial keyboard is now hidden, and keyboard entry and single-Back return
are verified. The receiver is uninstalled, baseline settings/HOME are restored,
and owned fixtures, emulator and private adb server are stopped. Physical
qualification is unchanged. See [verification](verification-tv-receiver-remote-menu.md).
The [APK, screenshots and guide](https://drive.google.com/drive/folders/1MLyaxBlnTs1OUcN-TmhbKxoFhyXTjXhw)
are delivered with remote verification, delivery `20261118T062039Z--c8ebd63401e4`.

## Clean TV playback, 2026-11-18

Austin requested a clean receiver picture. Receiver 0.1.1, version code 2,
removes the persistent session-name/Live badge and puts the session name in
optional diagnostics. SAMPLE MEDIA stays visible for sample sources. Current
remote controls are documented; an OK controls menu is a proposal, not implemented.

The Android build passes 69 JVM tests, lint with zero errors and 18 warnings,
and APK verification with the existing developer signer. The full local
`scripts/check.sh` passes: 310 Swift tests with one opt-in soak skipped,
five Python cases, 59 Node cases and every media stage. Seven real-stack
emulator cases pass, including clean playback, OK diagnostics, Menu/Back,
approval, Hold/Resume and terminal removal. The receiver is uninstalled,
settings and HOME match baseline, and owned fixtures, emulator and private
adb server are stopped. No physical-device claim changed.
See [verification](verification-tv-receiver-clean-playback.md).
The [updated APK, clean capture and guide](https://drive.google.com/drive/folders/1YJU9i7r4Cs6I9ZcITo111TnkCr7PRyzs)
are delivered with remote verification, delivery `20261118T055940Z--6479b0d0b9aa`.

## Dedicated TV receiver developer handoff, 2026-11-17

Austin's Opus 5.5 High implementation and review team completed native
Android TV/Google TV Receiver 0.1.0, Mac discovery and reversible startup setup.
Final independent reviews approve the native runtime and startup tool with no
P0/P1/P2. The complete local `scripts/check.sh` passes: 310 Swift tests with
one opt-in soak skipped, five Python cases, 59 Node checks and all media stages.
Its 1,749 KB keyframe stage decodes 512 frames in seven seconds without errors.
Android passes 69 JVM tests and lint with zero errors; startup passes 102 tests
on Python 3.9 and 3.14, including process-kill and exact restore regressions.

Final Google TV emulator runs pass approval, native playback, privacy covers,
Hold/Resume, terminal refusal across restart, real-stack recovery, visible
re-pairing, lost-Mac searching and unattended next-share requests. A 4K source
decodes into a confirmed 3840x2160 buffer with a 1920x1080 interface, at about
10.7 fps with heavy emulator drops. This does not qualify sustained 4K30.

The stock launcher outranks Setbeam as HOME on this image. The tool detects
that and restores the prior Home choice. The receiver's own boot-start path
passes both graceful and hard emulator reboot with permission retained,
changed boot IDs, no input, advancing pictures and fresh Mac playback reports.
Restoration returns the app-op to default. The test receiver, emulator,
private adb server and owned media processes are cleaned up.

Developer Mac build 42 is packaged. All six arm64 executables pass strict
signatures and positive system-library-only audits; all 38 extracted files
match, and ZIP/signature/executable-permission checks pass. The installed
Mac app and public releases have not changed. Final APK SHA-256 is
`26689524ef065a5e475e07b7f2bb7c7e135f735682371e229e721b7ba86aa372`.
The [verification record](verification-tv-receiver.md) and
[detailed integration results](verification-tv-receiver-integration.md) retain
exact inputs, corrections, failed evidence and software qualification limits.
The [APK, Mac build, setup archive, guide, checksums and reboot capture](https://drive.google.com/drive/folders/1K4MjWoAgnKxLqbuWKiPIvO2yv7uibVNn)
are delivered privately with remote verification, delivery
`20261118T013155Z--de8577d659ae`.

No physical onn is qualified. Android 12/13 HOME changes are refused; the
boot-start permission and launcher fallback need exact-device testing. Real
power restoration, CEC/standby, Wi-Fi/mDNS, sustained decode, graphics memory,
energy saver and actual HDMI mode remain open in the
[physical checklist](../receiver/docs/hardware-qualification.md).

## Receiver provisioning audit, 2026-11-24

The provisioning tool pins the adb transport and checks device and profile
identity again before each write. It installs the inspected APK copy,
requires a fresh configuration acknowledgement, and leaves interrupted
changes open for restore. The TV integration driver completes read-only
device preflight before setup. It requires every selected case to pass and
checks the captured HOME, overlay, display, airplane and screen settings
during cleanup. The emulator supervisor and private adb server have separate
ownership checks.

The local receiver suite passed 118 tests. The new device and process
regressions used fake ADB and in-memory fixtures. The nine driver and
lifecycle tests also passed on Python 3.9. The first `scripts/check.sh` run
stopped at FFmpeg's missing `ffbuild/config.mak` in the fresh worktree.
The full rerun passed using the existing local pinned FFmpeg build.

Live emulator startup and reboot persistence, Platform-Tools compatibility,
and physical onn qualification remain open for this change.
[Receiver startup and restore](../receiver/docs/startup.md)

## Feature showcase assets, 2026-11-14

Created ten PNGs showing additions since 0.2.0 build 20: a 2400×1350 hero,
a 1200×1200 announcement, seven 1080×1350 core feature cards and a separate
build 41 installation/update card. Core claims follow the build 40 release
notes; the build 41 card is separately scoped to its published release branch.
Actual sample-session screenshots, editable self-contained HTML masters,
post copy, screenshot provenance and a contact sheet are retained under ignored
`design/launch/since-build20/`. All ten PNGs decode at their specified dimensions;
local HTML render checks pass image loading and artboard bounds. The gallery
passes all eight selections at 728 and 360 px without horizontal overflow.
The 28-file ZIP passes integrity validation. No app source changed, and no app
build, media suite, physical test or hosted CI ran for this artwork task.
The [asset pack and individual images](https://drive.google.com/drive/folders/1HApT9Bt7eEtTcehqGIvAYZtQni0QlXL_)
are delivered with remote verification, delivery `20261114T143206Z--f6fbf5fcb63d`.

## Viewer transport protection design, 2026-11-14

Austin asked to protect the viewer transport and chose HTTPS. The
[options note](research/viewer-transport-protection-2026-11-14.md) maps the
plain-HTTP traffic: link code, per-tab passes, chat, pointers, and WHEP Basic
credentials on a second origin. WebRTC media is already DTLS-SRTP. It compares
self-signed TLS, a per-Mac authority installed on viewer devices, and a public
DNS name, and recommends an opt-in per-Mac authority with WHEP proxied through
the gateway. Design only: no source changed and no build or check ran. A device
test of certificate warnings, `wss://`, WHEP and secure-context APIs on iPhone,
iPad, Android and Mac Safari must come before implementation. Austin's decisions
on profile installation, default and the short address are pending.

## Notarized install and signed updates, 0.3.0 build 41, 2026-11-14

Austin asked to make the public download installable and updatable, then
chose version 0.3.0. The [public prerelease](https://github.com/austinpresley/setbeam/releases/tag/v0.3.0-build41)
ships a Developer ID-signed, hardened-runtime, notarized and stapled disk
image. Sparkle 2.10.0 checks the signed feed at
`https://austinpresley.github.io/setbeam/appcast.xml` daily. Developer and
test launches never check. Scheduled updates wait while sharing, and
installing during a share uses the existing Quit confirmation. Media behavior
is unchanged from build 40.

Apple accepted both submissions with no issues after Austin renewed the
developer agreement. A quarantined copy of the disk image and its installed app
pass Gatekeeper as Notarized Developer ID; `syspolicy_check distribution`
passes. Sparkle installs a signed update end to end from that exact notarized
app. The anonymous download matches SHA-256
`e58e76f54a3d4f9c5c2835379f02de542c3efab51a1e2dbc448a687faa17dc57` (66,546,792
bytes). The live feed's signature verifies and matches the staged feed byte for byte. Build
40's release page points to build 41. The [disk image, checksum and notes](https://drive.google.com/drive/folders/1klN8wXxJ7HMOPH_lU9BvJC3JvCWurlKg)
are delivered privately, delivery `20261114T094021Z--faadbeacb7c2`.

The complete check passes in 729.93 s with the signed helpers: 309 Swift
tests, ten Python cases and every media stage. An independent GPT-6.1 Sol
review found three publication-safety defects; all are fixed and tested. The
first publish stopped when GitHub enabled Pages on its own (HTTP 409); the
fixed rerun resumed and finished. Details are in
[build 41 verification](verification-notarized-updates-2026-11-14.md).

Open: build 40 has no updater, so its users install build 41 once by hand.
Austin's installed copy is still build 40 and was left running. A published
build-to-build update, installation on a second Mac, and the interactive update
window are unverified. A pre-existing finding: Quit is refused while the
first-launch Permissions sheet is open, in build 39 too. Hardware
qualification is unchanged.

## Viewer access fixes and public update, build 40

Austin authorized the first three full-app review findings. Approved sessions
remain visible without heartbeats, with No recent update, unconfirmed playback
and an individual Remove action. Capacity preserves approved sessions and
unexpired pending requests. Failed credential or disconnect updates end sharing,
rotate the link and retain private monitoring. The requested approval policy
survives private errors, and Start applies the current choice atomically before
publishing. Approval changes are disabled during a pending media command.

Nine regressions were observed failing before their corrections. Both third-round
source reviews clear `930929c` with no blockers. The complete isolated packaged
`scripts/check.sh` passes in 730.764 seconds: 303 Swift tests with one opt-in
endurance soak skipped, five Python cases, 59 Node checks and all media stages.
Its 1,750 KB keyframe stage decodes 503 frames in seven seconds without errors.
All 178 frozen inputs remain unchanged. The accelerated writer test sends
79.35 GiB with 0 MiB reported footprint growth.

Actual Chrome viewers in both native appearances keep a no-heartbeat session
listed while it decodes 369/370 frames, then lose only that viewer's media on
Remove. The other viewer, same-page Hold/Resume and Stop preserving advancing
native frames pass. Eight Chrome and seven macOS WebKit layouts pass. Light/dark
status details fit their scroll areas. Earlier operator-timeout, fixture startup
and interrupted-check evidence is retained in
[build 40 verification](verification-release-build40.md); no test limit changed.

Build 40 is installed privately on the saved CineView setup, with all 38 files
matching the verified package. Six arm64 executables pass strict signatures and
system-library-only audits. Build 39 is preserved at
`~/Applications/.Setbeam-before-access-build40.app`. ZIP integrity, extracted
strict signatures and executable permissions pass. Archive SHA-256:
`b5421edd2b6fa0fae547704653cd29ce51ab804f308831afc6997c42d0a7edcf`.
The [build and checksum](https://drive.google.com/drive/folders/1MFCJzffS3IT6YXZAv7VSnZD_w8l2Op2O) are delivered privately with remote
verification, delivery `20261112T011502Z--e0c1a9df5009`. The [public prerelease](https://github.com/austinpresley/setbeam/releases/tag/v0.2.0-build40) is published; its anonymously downloaded
ZIP matches that same SHA-256. Build 20's release page points to this correction.
GitHub Actions remains disabled. Hardware compatibility is unchanged; physical
qualification and notarization remain open.

## Approved design implementation, build 39, 2026-11-11

All six audit findings are implemented on `design/audit-improvements`. The
previous uncommitted build-38 work is preserved as baseline commit `369f808`.
Recovery now places its explanation, next action and connection details in one
block. Wireless cards show physical-test limits before setup; simple categories
fit their content and longer guides grow. Sharing shows observed picture/audio
facts and separates joined sessions from fresh playback. Options groups
immediate controls and scoped Apply actions. Phone chat uses the remaining
screen height and a 54 px composer with 44 px capture and Send targets.

Native light/dark and generated window-source views are inspected. Seven
recorded native layout checks pass, including 12 pt window-card gaps and visible
recovery actions in a 640×472 window with 640×420 content. The wireless sheet is
456 pt high; its longer guide grows to 560 pt. The first guide iteration kept
the short height and required scrolling; scroll-content measurement corrected
that before completion. Native output drafts survive tab switches, Apply
changes the output while monitoring continues, and Cancel on a viewing-network
confirmation keeps sharing active.

Eight Chrome and seven macOS WebKit layouts pass with decoded sample media,
rotation drafts, images and compact draft controls. Actual browser viewers
follow native Hold/Resume. Admit first shows three joined and two playing,
then three playing after fresh playback arrives. Native frame telemetry
confirms the floating monitor advances and Stop preserves both local previews.
Two early manual fixture drivers timed out with
`page.waitForFunction: Timeout 30000ms exceeded.` One compared `On Hold` with
the browser's `On hold`; the other allowed too little time for the operator
step. The final state-based driver passes all phases. These are software
checks; physical iOS/keyboard, audible output, spoken VoiceOver and hardware
qualification remain separate.

The complete isolated `scripts/check.sh` passes using packaged helpers and
fixtures in 653.915 seconds: 293 Swift tests with one opt-in endurance soak
skipped, five Python cases, 59 Node checks and every media stage. The final
1,749 KB keyframe stage decodes 518 frames in seven seconds without errors.
No stage failed or needed a retry in that full run. All 173 source/test/script
inputs remain unchanged through it. All six arm64 executables pass strict
signature and system-library-only audits; all 38 built, extracted and installed
app files match. ZIP integrity and extracted executable permissions pass.

Build 39 is installed privately with the saved CineView setup and exactly one
visible main window. Build 38 is preserved at
`~/Applications/.Setbeam-before-design-build39.app`. The archive SHA-256 is
`094f46c70dfd7ba2840c763e93bcd7694829656638611fbb205669f7b8dc014c`.
The [comparison report](../design/implementation/build39/Setbeam-build39-verification.html)
contains implemented views, mockups, corrections and qualification limits.
The [build, comparison report and screenshots](https://drive.google.com/drive/folders/1RDhJkf8rbBB3dlD5nj5uD8F2mPZXBUzl)
are delivered privately with remote verification. Delivery ID:
`20261111T234908Z--55830b50f53c`.
This is an ad-hoc signed developer build. No hosted CI or upstream publication
ran, and no hardware-test record was promoted.

## Design audit and mockups, 2026-11-11

The [current design audit](../design/audits/2026-11-11-current/Setbeam-design-audit.html)
records six findings and five interactive HTML proposals. Highest priority is
one actionable recovery block and visible physical-test limits on wireless
cards. Medium priorities are content-sized source selection, visible outgoing
picture/audio facts, clearer Sharing Options, and a compact phone composer.
The approved picture-first and minimal floating-preview direction is retained.

Evidence combines installed build 38 observation, current UI source, build 37
native/browser captures, and explicitly labeled older source-chooser history.
Nine proposal images cover light/dark Mac appearances and the phone. Local HTML
checks confirm source-category switching, admission/playback separation,
options disclosures and staged drafts, a 54 px phone composer with 44 px capture
target, and all five report tabs, embedded images and themes at 390 px without
horizontal overflow. T3 browser snapshots timed out twice; visual/prototype
verification used its HTML renderer. These are design checks, not native UI or
physical-device qualification. No build or scripts/check.sh was run for
this design-only work. All 172 source, test and script baseline hashes are
unchanged. Implementation remains future work. Verification details are in
`design/audits/2026-11-11-current/verification.json`.
The [report, five preview images and complete mockup bundle](https://drive.google.com/drive/folders/11bIWF9VMWJCEEndRURwtudxI8Uu-SDZN)
are delivered privately with remote verification.

## Memory fix, build 38, 2026-11-11

Austin reported about 75 GB of RAM during whole-monitor sharing to an iPad and
phone on the GitHub version. VideoPipeWriter retained consumed Data backing
storage across append/drain cycles despite an empty pending count. The same
implementation is in public build 20. The writer now releases drained storage
and copies only unsent tails. Accsoon control output receives the same storage
correction. Native preview buffers have an eight-buffer ceiling across formats
and decoder recovery; hidden/closed monitor layers release queued pictures.

The focused writer regression fails before the fix at 193 MiB growth. Afterward
it sends 79.35 GiB with less than 1 MiB growth. Five preview regressions pass.
Two ten-minute runs pass with real display capture and a generated 4K relay,
each with simultaneous decoded phone/tablet Chrome viewers and Hold/Resume,
hidden/restored previews and Stop preserving monitoring. Display memory peaks
at 57.2 MiB instead of growing to 182.2 MiB; 4K peaks at 842.3 MiB and ends
below its early mean. Initial 4K warm-up measurement failures are retained in
[the investigation record](verification-memory-2026-11-11.md).

Build 38 is installed; all 38 app files match the verified package. Six arm64
executables pass strict signatures and system-library-only audits. The complete
local check passes 290 Swift tests, with one opt-in soak skipped by default,
five Python cases, 59 Node checks and all media integration stages. Its large
keyframe stage decodes 500 frames in seven seconds without errors. Native
light/dark main and floating pictures, Hold/Resume, floating close/reopen and
Stop preserving monitoring pass; normal Quit removes all 11 owned processes.
The [app and investigation report](https://drive.google.com/drive/folders/1DpS5rIvEQgU8NewqaGs0x2E9VDRKklPW)
are delivered privately with remote verification. Normal installed startup is
confirmed Private with the saved CineView setup. Build 37 is preserved at
`~/Applications/.Setbeam-before-memory-build38.app`. No hosted CI or GitHub
publication ran. Physical iOS and transmitter endurance
remain separate qualification; no hardware compatibility claim changed.

## Messages-style chat, build 37, 2026-11-11

Austin requested compact Apple-like bubbles and contextual reactions in every
view. Native Mac and browser phone/tablet/desktop chat now use grouped bubbles,
compact image attachments and no Like/Reply row at rest. Six reactions support
add/replace/remove with bounded per-participant state. Auth, media, Hold and Stop
remain unchanged. Native and browser context menus, touch hold/tap, keyboard and
accessibility paths remain available.

Opus design and round-2 findings are addressed. Fresh Chrome touch-drift, Copy
race/fallback, polling, auto-follow and deletion-focus checks pass. Mac WebKit
passes seven decoded/canvas layouts and a trusted exact Copy on insecure HTTP
LAN with no Clipboard API. Native default-keyboard hotkeys, colored emoji menu,
light/dark, dense six-reaction and compact reply/image controls are inspected.
All sample apps and relays were closed for the complete local check. It passes
282 Swift tests, 5 Python cases, 59 browser/pointer checks and every media stage,
including 499 decoded large-keyframe frames in seven seconds without errors.
Opus round 3 approves code/design with no blockers. Build 37 is installed
privately with exactly one main window. All 38 built/extracted/installed files
and 168 source inputs match; strict signatures, ZIP and six arm64/no-Homebrew-link
audits pass. [Opus 5.5 High final sign-off](reviews/2026-11-11-bubble-chat-opus-signoff.md)
approves delivery with no blockers. [App and current Mac/phone/tablet/desktop
screenshots](https://drive.google.com/drive/folders/1noTTii9VoUxeLuRXxkVTZPAAtFyydRCi) are delivered privately with remote verification.
The installed app opens privately with the saved source; build 36 is preserved
at ~/Applications/.Setbeam-before-messages-build37.app. Real iOS, Simulator and
spoken VoiceOver stay separate qualification. See
[build 37 evidence](verification-bubble-chat-2026-11-11.md).

## Single picture and native chat polish, build 36, 2026-11-10

Austin requested one media picture and cleaner chat. Sharing no longer repeats
its live thumbnail in either presentation. Native chat uses aligned rows,
compact images that enlarge on request, quiet message actions and one composer.
Outgoing picture/audio facts remain in status help and accessibility. Disabled
capture explains its reason, and the draft has a subtle keyboard-focus border.
Light/dark, compact reply/image drafts, separate-window initial focus, Hold and
Stop are inspected. Chat stays bounded and media ownership is unchanged.

[Opus 5.5 High round 3](reviews/2026-11-10-chat-polish-opus-signoff.md) approves
delivery with no blockers. The complete isolated check exits
0 with 279 Swift tests, 5 Python cases, 59 browser/pointer checks and all media
stages passing. Its 1,749 KB keyframe stage decodes 505 frames in seven seconds
without errors. The first run passed recovery then failed viewer-access startup
with `The video service could not start` while QA media was also running. The
isolated pass does not diagnose that first failure. No expectation or timeout
was changed. All six executables pass arm64/no-Homebrew-link/signature audits;
all 165 source inputs and 38 staged app files match. Build 36 is installed and freshly confirmed private with exactly one visible
main window. [App, light/dark screenshots and Opus sign-off](https://drive.google.com/drive/folders/1XWm0Wm_Aifdrx28gsbKjbuVeYckYEjdm) are delivered privately with remote verification.
Build 35 is preserved at ~/Applications/.Setbeam-before-chat-polish-build36.app.
Hardware, real iOS and spoken VoiceOver remain separate qualification. See
[build 36 evidence](verification-chat-polish-2026-11-10.md).

Current viewer-link phone/desktop captures are [delivered separately](https://drive.google.com/drive/folders/1NelaNCelwAnVxnqvbPEmrbTF2S53fMIj).
They show the existing browser chat; the build-36 polish above is native Mac
presentation only. These are Chrome viewport captures, not physical iOS tests.

## Collaboration and entry points, build 35, 2026-11-10

Version 0.2.0 build 35 is installed. S-011 through S-017 add shared-display
pointers for This Mac's screen, viewing Wi-Fi selection with honest password
checks, phone/tablet layouts, admitted session chat with replies/likes/images and
DigiTech moderation, independent floating/printable join codes, app reopening and
a focused menu bar. Viewer media access stays read-only; chat and images are
bounded in memory. Hold closes frame attachments immediately and Stop clears
collaboration while preserving monitoring. Physical password tests use a phone;
the editor never joins a network.

Opus 5.5 High round 3 found no code blockers and approved five items, requesting
extra viewport and cold-launch evidence for the remaining two. The additional
checks now pass. [Opus round 4](reviews/2026-11-10-opus-r4-signoff.md) approves all seven implementations for this developer build, with the recorded manual qualifications. The complete local scripts/check.sh
passes 279 Swift tests, 5 Python cases, 59 browser/pointer checks and all media
stages. Its 1,749 KB keyframe stage decodes 497 frames in seven seconds without
errors. Final Swift and focused UI/PDF/reopen checks pass, as does the release
probe using the packaged helpers and fixtures. The manually run engine checks
pass 8 Chrome and 7 macOS WKWebView sizes with real sample decoding, canvas
capture, draft retention and compact attachment/reply controls.

Controlled display checks show a named pointer on screen, no red pointer pixels
in the corresponding actual outgoing frame, click-through and typing, Hold
removal and Stop cleanup. PDF decoding recovers both exact QR payloads. Native
Print preview contains the codes. Reopen checks cover a closed/minimized main,
floating preview, detached Sharing and cold launch after quitting with the main
closed. Exactly one main window opens and sharing stays off. Literal Dock and
Spotlight UI are unavailable to this environment's automation; the common
Launch Services reopen callback is tested.

All 38 built, extracted and installed app files match. Strict signatures, ZIP
integrity and six arm64/no-Homebrew-link executable audits pass. The previous
installed app is preserved at ~/Applications/.Setbeam-before-collaboration-build35.app.
Final light/dark native chat and QR reference captures are inspected and readable. Opus sign-off is complete. [The app, screenshots and sign-off report](https://drive.google.com/drive/folders/10FqDt1tRmt67KqbS6QJcHBbwA2H0Usr0) are delivered privately with remote verification. The installed app is freshly confirmed private with exactly one visible main window.
No hosted CI, Git commit, push or PR ran. Real iOS/Safari/keyboard, phone Wi-Fi
association, paper scans, additional display configurations and spoken VoiceOver
remain separate qualification. Simulator interaction is unavailable because the
GUI is absent and T3 device access is disabled. See
[build 35 evidence](verification-collaboration-2026-11-10.md).

Previous installed checkpoint follows.

Updated: 2026-11-08. Version 0.2.0 build 34 is installed and open privately.
The reviewed design refinements keep native control sizes, use viewer-selected
circle colors, and make both QR codes clickable with a clear Enlarge Codes action.

## Design refinement, build 34

Main commands, menus and outgoing summaries use observed output plus pending or
failed Hold/Resume targets. Failures retry the intended change without claiming
confirmed picture suppression or silence. One Sharing detail home retains its
last tab and actual outgoing preview. The permanent monitor heading, duplicate
docked Start action and broad gear are removed. The independent Sharing window
has essential commands. Incoming guidance uses audience state and the input
binding. The approved floating geometry and all 39 media/probe/supervisor source
files remain unchanged.

Pending and joined circles follow each viewer's chosen color, including an
admitted color change; tooltip/AX names the color. All twelve choices pass the
ledger projection check. Actual Chrome/native checks retain the same media peer
while teal becomes lime, with a pink pending request beside it. The circles are
labels, not verified identities or playback proof.

Click either small QR or Enlarge Codes to open codes up to 320 points. Native
light/dark code payloads decode identically at both sizes. Browser sound stays
in the header, while secondary controls disclose without reserving picture
height or hiding focused controls. A first-click focus/click regression is
reproduced and fixed before final verification.

The complete packaged scripts/check.sh passes in 661.136 seconds with unchanged
inputs: 270 Swift tests, 5 Python cases, 58 browser/pointer checks and all media
stages. The 1,749 KB keyframe stage decodes 499 frames in seven seconds without
decoder errors. Native and actual Chrome flows pass in both appearances for
individual colors, QR enlargement, target-specific failed Hold/Resume, detached
commands, Resume and Stop preserving monitoring. Incoming ready-state UI is
covered by regression tests; its extra saved-key native fixture reaches macOS
Keychain authorization and is not a native pass. Required incoming waiting
steps are visually inspected in both appearances. Physical/manual qualification
remains separate.

All 37 built, extracted and installed app files match. Strict signatures, ZIP
integrity and six arm64/system-library-only executable audits pass. Build 33 is
preserved at `~/Applications/.Setbeam-before-design-build34.app`. The installed
build 34 is freshly confirmed private with no sheet. No hosted CI, commit,
push or PR ran. See [build 34 evidence](verification-design-implementation-2026-11-08.md)
and [download the app and screenshots](https://drive.google.com/drive/folders/1LrrJ6zCsSfImFJLplRC5Jz78xL334jSQ).
Private delivery completed with remote verification.

## Three-round design audit, 2026-11-07

Three sequential GPT-6.1 Sol xhigh critics reviewed the current UI, then each
preceding critique and ImageGen proposal against the approved design standard.
The [cumulative findings](../design/audits/2026-11-07-three-rounds/final-findings.md)
retain seven findings: one High, five Medium and one Low. Ten design judgments
and eight untested obligations remain separate. Audience Hold/Resume intent can
be presented as confirmed output; incoming setup has two source-derived copy
conditions to correct. Repeated commands and permanent secondary chrome are
lower priorities. No outgoing source leak or new hardware result is established.

All three reports, exact prompts, generated concepts and a comparison are in
`design/audits/2026-11-07-three-rounds/`. Final read-only verification matches
all 84 source entries in the retained build-33 manifest. No app code, build,
runtime test or live session changed. Concepts still approximate frame aspect
and floating geometry; native constants remain authoritative. Implementation
and the recorded behavioral/manual checks remain future work.
[Reports and all three concept images](https://drive.google.com/drive/folders/1WWFDpjXK8z3qda_HE-RcwNWnFFj8FLfC)
are delivered privately with remote verification.

## Floating preview refinement, build 33

The on-picture sample caption is removed. Sample identification stays in the
main window, floating accessibility label and tooltip. Confirmed Hold uses a
22% black veil with restrained desaturation and a dark centered Play control.
Recovery messages use the same placement for sample and other sources. The
design standard, guide and native reference images now describe this direction.

The dark interaction matrix passes all 16 checks. Light appearance passes Hold,
Resume, Stop, private monitoring, viewer actions and the sample AX label. Scoped
source loss/return confirms recovery layout at 220 and 340 points. Opus round 2
approves after fixing recovery spacing and updating the references.

The complete packaged `scripts/check.sh` rerun passes in 647.685 seconds with
unchanged inputs: 262 Swift tests, 5 Python cases, 55 viewer/pointer checks and
all media stages. The 1,749 KB keyframe check decoded 497 frames in seven seconds
without decoder errors. The first attempt failed on a generated live-frame
duration of 116,411 microseconds, over the existing 100,000 limit. That evidence
remains for follow-up; no test or threshold was changed. The successful rerun
does not establish the cause of the initial timing result.

All 37 built, extracted and installed app files match. Strict signatures and
six arm64/system-library-only executable audits pass. Receive, bridge, encode,
probe and supervisor source is unchanged. Build 32 is preserved at
`~/Applications/.Setbeam-before-preview-build33.app`. Private delivery completed
with remote verification. No hosted CI, commit, push or PR ran. Physical hardware,
real Capture One, audible output, spoken VoiceOver, trackpad pinch and older
macOS remain separate qualification. See
[build 33 evidence](verification-preview-refinement-build33-2026-11-06.md).

## Minimal floating preview, build 32

The floating picture has centered Hold/Resume, a confirmed-state light wash,
hover Close, and a small viewer/request shortcut. It has no footer, source name,
More, sound or Fit controls. The durable standard is
[design-standard.md](design-standard.md), with safe native reference images.

Actual outgoing readiness confirms the wash. Failures retry their intended
Hold/Resume target. Guarded pointer Resume cannot be released by a second click,
a boundary-crossing picture gesture or Close. Native key-view navigation works
without pointer operations taking the working app's keystrokes. Individual
viewer decisions revalidate viewing link, session, join time and admission.

Dark and light native checks cover rest/hover, pending transitions, real encoder
failure/retry, keyboard entry and return, gesture guards, minimum size and
private monitoring. A generated portrait source passes loss/return with Hold
and the viewing identity preserved. A real browser decodes actual video/audio,
follows Hold/Resume and the portrait format change, and ends its media on
individual removal. Stop leaves local monitoring live. White-document viewer
control contrast passes at 5.94:1. These are local software/runtime results.

Both Opus 5.5 high round-2 reviews approve, with no blocking findings. The full
`scripts/check.sh` run passes with packaged helpers/fixtures and unchanged source
inputs. Its 1,749 KB keyframe probe decoded 489 frames in seven seconds without
decoder errors. No runtime/bridge/probe/supervisor source changed for this task.

All 37 built, extracted and installed app files match. Strict signatures pass;
six executables are arm64 and link only system libraries. The ZIP includes
build notes, app hashes and a 161-input source manifest. Build 31 is preserved at
`~/Applications/.Setbeam-before-minimal-build32.app`. No hosted CI, commit, push
or PR ran. Physical hardware, real Capture One, audible output, spoken VoiceOver,
trackpad pinch and older macOS remain separate qualification. See
[implementation evidence](verification-minimal-preview-build32-2026-11-06.md).

## Minimal floating preview revision, 2026-11-06

Austin requested a simpler picture-first design. This revision removes both
bottom rows, source names, text status, separate Resume, More, sound and Fit.
Hover offers Hold and Close. A confirmed Hold adds a light wash and a persistent
centered play button to resume; a small viewer/request shortcut remains useful.
Opus 5.5 high endorsed this direction with refinements. No numerical rating was
assigned to the revision.

Twenty-one simulated interaction/geometry checks and rest/hover/compact HTML
renders pass. The app is unchanged; native implementation and qualification
remain. See [minimal preview design evidence](verification-floating-preview-minimal-2026-11-06.md).
The rest/hover images, interactive prototype and design notes are
[delivered privately](https://drive.google.com/drive/folders/1l8JngDCpIxhlXSx-oNuGuFjM4hpaBzh-).

## Floating preview design study, 2026-11-06

Superseded by Austin's minimal revision above. The earlier proposal and review
history remain as evidence, not the current design direction.

Austin requested a back-and-forth design debate with Claude Opus 5.5 at high
effort and a comparison with the current preview. Four review rounds reached
an explicit 10/10 design approval, shared by Sol. One attached 48-point bar
separates local picture/zoom/sound from audience state/requests/Hold, retaining
the 220-point minimum. No controls cover the picture or move on hover. Pending
or failed commands retain confirmed audience truth; pointer interactions must
leave the working app's keyboard focus alone.

The study passes 48 browser geometry combinations and standalone SwiftUI font
and layout renders at 1×/2×, including a synthetic dark source. These are design
checks. Native focus, accessibility, runtime commands and real-source behavior
remain unimplemented and unqualified for the proposal. Production app source
and the installed build are unchanged. The comparison, interactive prototype and
design notes are [delivered privately](https://drive.google.com/drive/folders/1gFCl1L81Yv2_ePZvJeDNg10rZ2Ztz_JH).
See [floating preview design evidence](verification-floating-preview-design-2026-11-06.md).

## Approved design refinement, build 31, 2026-11-05

Austin approved the combined Sol/Opus 5.5 high design proposal and three ImageGen
concepts, then requested implementation. Local monitoring has a dark surround
in both appearances. Labeled sharing controls sit above the picture. Sharing
keeps its outgoing preview above Invite, Viewers and Options, including in its
separate window. Invitations have an inline Wi-Fi editor, nearby link copying
and an IP fallback disclosure. The source chooser has larger complete window
previews, one card outline, a pinned last connection and a source-switch Hold
explanation. Source categories, individual admission and media behavior remain.

Both appearances pass native and real-browser checks for private restoration,
draft retention, admission, persistent outgoing status, compact controls,
source identity, automatic source-switch Hold, Resume, Stop, QR decoding and
floating monitoring. Selecting the current source preserves owned media
process IDs. All 29 added spatial values pass the grid check. The full packaged
check passed in 645.493 seconds with unchanged implementation inputs. It
decoded 503 frames in seven seconds from 1,749 KB keyframes without errors.
Its first attempt failed the unchanged startup duration bound at 116.778 ms;
both results are recorded. No runtime code or check limit changed.

Build 31 is installed and open at `~/Applications/Setbeam.app`, with the previous
installed build 29 preserved at `~/Applications/.Setbeam-before-design-build31.app`.
All 37 built, installed and extracted app files match, strict signatures pass,
and six arm64 executables link only system libraries. The app ZIP and three
native screenshots are delivered privately. No hosted CI, commit, push or PR
ran. Physical hardware, audible output, spoken VoiceOver and older macOS remain
separate qualification. See [design refinement verification](verification-design-refinement-2026-11-05.md).

## Suite reliability, build 30, 2026-11-04

Austin requested fixes for the complete-run timing and port-reuse failures. A repeated-handoff regression reproduced an asynchronous Network.framework socket-release race. The listener now gives that release a bounded one-second grace, keeps endpoint reuse disabled, and cancels stale retries by attempt. Two hundred immediate handoffs with real HTTP requests pass; an occupied port still belongs exclusively to its other owner.

The preview helper no longer mistakes the 90 kHz RTP clock for a frame rate and emits a reasonable initial duration. Tests preserve real RTCP clock alignment in either direction and require later positive durations to match source PTS. Cadence checks read completed-decode reorder depth, exclude the finite B-frame flush tail and account for measured fixture jitter; missing interior frames still fail. No source timestamps or encoder cadence settings were rewritten.

The first full local check passed in 645.4 seconds. A packaged check then caught an overly strict new assertion on a valid 322-microsecond positive alignment interval; five deterministic cases now cover that distinction. The final complete check passed in 643.967 seconds against the build-30 bundled helpers and fixtures, with no stage retries or skips. It decoded 498 frames in seven seconds from 1,749 KB keyframes without errors. Strict signatures, six arm64/system-only executables, all 37 app files and 155 source inputs are verified. Build 30 is delivered as a developer ZIP; the existing installed instance was left running. Physical qualification remains separate. See [suite reliability verification](verification-suite-reliability-2026-11-04.md).


## Organization and sharing panel, build 29, 2026-11-04

Austin approved the organization mockups and requested implementation, harsh Opus 5.5 critique, fixes, and a demonstration. The optional Sharing panel has Invite, Viewers, and Options; it can detach into a separate window while the source form remains open. Source Details stages its edits for Save/Cancel. Stream entry is direct. Settings owns permissions and diagnostics. Menus use Source, Monitor, Sharing, and Help. Browser identity editing keeps the same media peer and uses page flow on narrow screens. The runtime, source identity and physical hardware evidence are unchanged.

Opus round 1 returned CHANGES with four must and fifteen should findings, plus polish. The revisions include consistent staged source settings, preserved drafts and gated presentations/source return, native close/focus handling, compact outgoing status, clearer dependencies, a full-height inspector, side-by-side large codes, explicit saved-setup status, corrected navigation/accessibility text and natural-flow phone identity editing. Opus approved round 4 and the final caption polish. No core/probe source or test threshold changed.

All 241 Swift tests passed in the round-3 complete run; a later final run again timed out in the existing short-address port-reuse case, while all 88 app tests passed. That focused test passed unchanged afterward. All 55 browser/pointer checks pass. The packaged codec/format transitions, frame-rate and 1,749 KB keyframe probes pass, the latter decoding 509 frames in seven seconds without decoder errors. Earlier whole-script attempts also hit the unchanged preview startup duration assertion and the previously documented 50.067 ms live cadence limit. Those complete runs are failures, not full passes. Native and browser checks cover the actual card Review action, unsaved source retention, title-bar close/reopen, network fallback/recovery, saved setup, and one real browser with three synthetic waiting requests. Physical devices, spoken VoiceOver, audible output and older macOS remain separate qualification. See [organization verification](verification-organization-2026-11-04.md).

Build 29 is installed at `~/Applications/Setbeam.app`; build 28 is preserved at `~/Applications/.Setbeam-before-organization-build29.app`. All 37 installed files match the packaged candidate and strict signatures pass. Six executables are arm64 and link only system libraries. No commit, push, PR or hosted workflow ran.

Earlier dated entries below retain the menu names used by those builds. Current navigation is described above and in getting-started.md.

## Approved source chooser layout, build 28, 2026-11-04

Austin approved the ImageGen concept and requested implementation. Last connected is pinned above a native sidebar with Displays, Cameras & capture, Application windows, and Wireless transmitters. Windows have app/name search, app icons and counts, two equal-height cards, and stable secondary numbers for blank or duplicate labels. Current source closes without restarting. Availability names missing inputs and permissions; a saved capture setup requires its exact video and sound inputs and the relevant Camera/Microphone access. Enter stream address opens the expanded existing form. Wi-Fi Settings is in the wireless category and guides. Hidden categories retain window identities without taking unused previews.

A clean full local run passed 224 Swift tests. Sol found a false Available state when a saved sound input was missing or microphone access denied. The two regressions failed on the old algorithm and all 17 focused tests pass after the fix; Sol approved in round 2 on high, with no remaining findings. Native light/dark checks used two fixture apps and eight windows, covered search, exact private selection/restoration, category keyboard navigation, hidden/ended owners, guides and the stream form. Actual-frame checks confirm four complete equal-height cards and pinned navigation without clipping.

The broad script passed its earlier stages, then failed the unchanged format-cadence assertion; packaged retries also failed at 60 fps with a 33.333 ms maximum interval and 30 fps with a 50.066 ms maximum interval. Those failures are recorded rather than reported as a full pass. All nine packaged frame-rate checks and the large-keyframe probe passed, the latter decoding 506 frames without errors from 1,750 KB keyframes. A separate Swift run exited on SIGPIPE in unchanged core tests; its clean rerun passed. The full failure history and physical/permission/VoiceOver limits are in [approved chooser verification](verification-source-chooser-layout-2026-11-04.md).

The installed, archived and built app match across all 37 files, with strict signatures, ZIP integrity, system-only dependencies and 138 source hashes checked. The previous app is preserved. No commit, push, PR or hosted workflow ran. Private Austin Deliveries upload completed with remote verification. [Open build 28 delivery](https://drive.google.com/drive/folders/1NHFIm00Ek1aRExmtpZyZJ2tBzbgckVch).

## Source chooser, build 27, 2026-11-04

Austin requested the last confirmed source first, a cleaner section name, separate source categories, app groups with larger icons, fewer repeated labels, and application names for untitled windows. The chooser now starts with Recent source, followed by Displays, Cameras, Application windows, and Wireless transmitters. It omits sample choices, including a saved sample. Application groups have a 40 pt icon and one app name, cards retain their own window titles, and only the current window has a status caption. Blank and generic Untitled labels use the application name. Exact source identities, private restore, existing guides, and media flow are preserved.

All 217 Swift tests pass, including new grouping and title cases. Native light/dark fixture checks verified actual selection, picture confirmation, Recent source order, exact private restoration, the transmitter guide, keyboard opening and dismissal, and rendered layout geometry. Two earlier runs stopped at an old label expectation before the actual indexed assertion was corrected. GPT-6.1 Sol on high approved the seven-file task patch in one round with no findings; no behavior changed after approval. The full script stopped at the previously documented 50.067 ms cadence assertion in unchanged media code; the format probe passed unchanged against packaged helpers, followed by the remaining frame-rate and keyframe probes. The latter decoded 509 frames in seven seconds with no errors from 1,750 KB keyframes. The installed app matches all 37 packaged files, with strict signatures and archive integrity verified; the previous app is preserved. Private Austin Deliveries upload completed with remote verification. [Open build 27 delivery](https://drive.google.com/drive/folders/15bC6ys8rOHxqxAj9mMzpSii2TnlpOLsQ). Physical hardware and spoken VoiceOver qualification remain separate. See [source chooser verification](verification-source-chooser-2026-11-04.md).

## Short address and join request card, build 26, 2026-11-03

Viewers on the same network can now type only the local address, such as `setbeam.local`, choose their name and color, and ask to join, when the operator turns on Advanced > Viewer network > Let viewers ask from setbeam.local. The option is off by default. It works only while sharing, with Ask before viewers join, the local address, and a viewing network other devices can join. Each request waits for Admit.

- A wildcard IPv4 port-80 listener answers only connections to the viewing address, and only the active name or that address as `Host`. It redirects `GET /` to a separate ask-only code on the gateway. That code is never the link's code, which is also the shared media password.
- Port 80 in use, refused, or unavailable is named in Settings and the join sheet with the link or QR code as the fallback, and retried.
- Turning approval or the option off declines typed requests still waiting and never admits them. Stop retires the typed path with the link, and local monitoring continues.
- Every new request, from the link or the name, shows Setbeam's own corner card with Admit and Decline. It floats over other apps and the floating preview without taking focus. Requests are announced once and stale actions do nothing. They stay in the sharing bar, Picture and Viewers, the floating preview's controls, the menu bar, Feed > Show Join Requests, and the Dock badge.
- macOS notifications were not used, because they need a permission that can be denied or silenced. The card needs none.

The final `scripts/check.sh` passed: 214 Swift tests, 43 viewer and 12 pointer checks, and 60 probe PASS lines, including 8 from the new real-media `--short-address-test` on the real port 80. Its first run stopped at the known intermittent preview-bridge assertion in unchanged code; the second passed unchanged. The initial implementation check before review passed 209 Swift tests. An earlier `swift test` run failed only on a unit test that checked the old unavailable-page sentence. The test was updated with the new copy.

Isolated QA on this Mac used Ethernet and `setbeam-qa.local`:

- A real browser typed the name, asked, and played 1280×720 after one real click on Admit while Finder stayed frontmost.
- Native captures cover four requests, a dismissed card, answers given elsewhere, approval off, port 80 held by another process (recovered within 10 s), and Stop, in dark and light.
- T3 snapshots timed out again, so headless Chrome took the desktop browser capture.

Not covered: phones, other devices, multicast-blocking networks, or a real port-80 owner on set. A first click on the card's close button once did not reach the card while Calendar became frontmost, which was probably a system banner in the same corner (not confirmed). Evidence, the notification rationale, and limits are in [short address verification](verification-short-address-2026-11-03.md).

GPT-6.1 Sol round 1 (Standards and Spec, xhigh) withheld approval. Both reviewers found that a request already being read when the viewing address moved still got the redirect. Standards also found these problems:

- 3.23:1 white-on-accent buttons
- headers above 4 KB accepted across packets
- truncated text without tooltips
- no hover state
- duplicated probe helpers

All six are fixed:

- A moved address cancels open requests, and each reply rechecks the destination.
- Headers are bounded at 4 KB in total and get `431` past it.
- The card's buttons use an accent-derived palette at 7:1, and hover or press never lowers it.
- Tooltips show while another app is in front.
- The probe helpers are shared.

Regression tests failed on the r1 code and pass now. Native QA measured the buttons from captures in light and dark, at rest, on hover, and pressed. Admit is now at least 5.40:1 even read through the display profile; r1 was 3.23:1. Evidence and the review ledger are in [short address verification](verification-short-address-2026-11-03.md#review-round-1).

Both GPT-6.1 Sol round 2 passes approved with no actionable remaining findings. Standards independently passed 20 focused Swift tests and 55 viewer/pointer checks; Spec passed 32 focused Swift tests, the same browser checks, and 40 real-socket lifecycle cases. The only build-input change after approval is `CFBundleVersion` from 25 to 26. With signatures removed, the rebuilt executable is byte-identical to the reviewed candidate. Build 26 is installed at `~/Applications/Setbeam.app`; build 25 is preserved at `~/Applications/.Setbeam-before-short-address-build26.app`. The archive, fresh build, and installation match across all 37 app files, strict signatures pass, and all 140 source-input hashes match this checkout. Final packaged-runtime checks against the installed app passed: 7 access, 10 local-address, and 8 short-address checks. Private Austin Deliveries upload completed with remote verification under Setbeam / Short address. The receipt and link are recorded in [short address verification](verification-short-address-2026-11-03.md). No commit, push, PR or hosted workflow ran.

## Viewer identity, pointer view, transmitter setup, and permissions, build 25, 2026-11-03

A new browser tab now chooses one name and one of twelve colors before it plays, with approval on or off. That identity labels the operator's viewer row and the viewer's shared pointer. Connection help and the pointer panel reuse it through one editor and no longer have their own name fields. Ask to join, restored passes, fixed names under approval, no request on reload, and removed or expired links behave as before. Turning approval off while the form is open now keeps the card until the viewer presses Join. The operator's new Show pointers on this Mac toggle draws pointers on the main and floating monitors. It is off by default, never saved, resets at Stop, and is separate from Viewers can point. Choose a source always shows CineView Master 4K and Pyro H model cards with guided setup. The SEE bridge moved from Advanced into the CineView guide. A first-run Permissions sheet explains access for the chosen sources and asks only from an Allow button. Bare `setbeam.local` cannot open the feed: nothing listens on port 80, an unprivileged bind to port 80 succeeds only on the wildcard address on this macOS 27 build, and the link's private code is required. The UI now says so. An opt-in, approval-only short address is recorded as a decision for Austin.

The final `scripts/check.sh` passed on its first run: 194 Swift tests (5 new), 43 viewer and 12 pointer checks, and 52 probe PASS lines. Isolated native and browser QA ran on this Mac in dark and light, including a simulated loopback Pyro H stream through the new guide. T3 snapshots timed out again, so headless Chrome took the browser screenshots. No phone, second device, physical transmitter, or macOS permission dialog was exercised. A QA relaunch hit an existing Keychain prompt for the rebuilt ad-hoc binary. That QA process and its QA-only Keychain item were removed. Evidence, the port test, and limits are in [viewer setup verification](verification-viewer-setup-2026-11-03.md).

GPT-6.1 Sol (codex, high) approved in one round with no findings, after independently passing 43 viewer checks, 12 pointer checks, and 22 focused Swift tests. The review scope was 24 files, +875/−208, against `df085a5`. That scope is still byte-identical to the reviewed patch. After approval only `CFBundleVersion` moved from 24 to 25, so the code diff is now 25 files, +876/−209. The full check was not repeated; with signatures removed, the executable is byte-identical to the pre-review rebuild.

Build 25 is installed at `~/Applications/Setbeam.app`; build 24 is kept at `~/Applications/.Setbeam-before-viewer-setup-build25.app`. The installed app, the fresh build, and the extracted archive match across all 37 files, and strict recursive signatures pass. Executables are arm64 and link only system libraries; there are no Homebrew paths.

- Executable SHA-256: `6c573a81a28797d203557fd11dacc8fd409ba874252e867d73f8e343d903ceac`.
- Archive: `dist/Setbeam-0.2.0-build25.zip`, SHA-256 `89ea54ca5a23ac206f5838aa69217aa5a3fc6424a661f2b89dc6da9fad82a212`. It includes `BUILD-NOTES.md`, `APP-SHA256.txt`, and a 134-input `SOURCE-MANIFEST.txt` (SHA-256 `e4af0b0e82abcfdca2d565afb3d577c4bc562a038b9428eb44abeccf1e016d88`).
- Runtime: the packaged `--access-test` (7 PASS) and `--local-address-test` (10 PASS) passed against the installed app's helpers and fixtures.
- Screenshots: fresh build 25 captures show the 14 px Connection help gap (desktop and phone) and the Pyro H "Stream found" card and guide (dark and light). T3 snapshots timed out three times, so headless Chrome took the browser captures.
- Open: an unanswered Setbeam Keychain prompt from the earlier QA incident, and an unrelated diskutil administrator prompt, remain on screen untouched.

Physical transmitter, phone, second-device, and macOS permission-dialog testing remain open. Parent verification confirmed the archive checksum, ZIP integrity, all 37 app files against the build and installation, strict signatures, all 134 source inputs, and the unchanged reviewed behavior patch. Private Austin Deliveries upload completed with remote verification under Setbeam / Viewer setup. The receipt and link are in the verification note. No commit, push, PR, or hosted workflow ran. Computer use refused SecurityAgent access for safety reasons, so the stale QA Keychain prompt remains for Austin to dismiss with Deny.

## S-002 viewer join page, build 24, 2026-11-02

Under viewer approval, a browser session that has not been admitted now sees a join card in place of the picture and controls: Ask to join, Waiting for the operator with "Asking as Sam (session 4)", declined, removed, busy, link no longer active, and sharing ended. Admitted viewers keep the picture-first page. A name saved in the tab only pre-fills the form. The gateway now creates a request under approval only with an explicit `ask`, so a reload or a saved name never sends one by itself. Restored passes keep their state without a new request. A lapsed request returns to the form with the name kept. Failed sends wait for the viewer. Turning approval off while the form is open plays without a name. Under approval, Connection help shows a fixed name read-only, and a session admitted unnamed before approval can set one first label. Approval off, media authorization, per-viewer readers, Hold, Stop, pointers, and native UI are unchanged.

The final `scripts/check.sh` run passed: 189 Swift tests (3 new), 42 viewer checks (11 new), 12 pointer checks, and 52 probe PASS lines, including 3 new real-media gateway checks in `--access-test`. Earlier runs stopped at the known preview-bridge assertion in unchanged code, then at two existing callers that joined under approval without `ask`; both now send it. QA ran an isolated build 24 copy on this Mac, using T3 tabs and headless Chrome with desktop, phone, large-text, tablet, and landscape viewports. It covered operator Admit, Decline, and Remove, duplicate names, Hold, Resume, Stop, approval toggled off, and offline and lapsed requests. No physical phone, tablet, or second computer was tested. GPT-6.1 Sol on high approved in round 2. Its one should finding was fixed: when Stop retires the link while the form is open, the join page now shows the link as no longer active, and Try again keeps it unavailable. Both regression tests failed before the fix and pass after it; real browser transitions passed too. The post-fix full check passed on its first attempt. No finding was declined. Evidence and limits are in [viewer join verification](verification-viewer-join-2026-11-02.md).

Build 24 is installed at `~/Applications/Setbeam.app`. All 37 app files match the fresh local rebuild and extracted archive, strict recursive signatures and ZIP integrity pass, and the seven packaged real-media access checks pass. The archive and checksum are retained under ignored `dist/`. Reviewed source commit `12404e7` contains the implementation and accepted fix. No behavior code changed after approval; preexisting dirty notes are preserved. Private Austin Deliveries upload completed with remote verification; its receipt is in the verification note. No push, PR, or hosted workflow ran.

## S-006 local address, build 23, 2026-11-02

While sharing, Setbeam publishes a readable `.local` name for the viewing address, `setbeam.local` by default. Operators can change it in Advanced > Viewer network or turn it off. The system DNS-SD responder registers one address record on the selected viewing interface, with no administrator rights, internet service, Mac rename, or network change. A conflict moves to `name-2` and later numbers, and Settings, the join sheet, and the QR panel show the name in use. Only the link's host changes. The private code, approval, same-origin pointers, numeric WHEP media, Hold, Stop, and local monitoring are unchanged. Join codes and Copy IP address link keep the IP address. Stop and Quit remove the name, and expired links stay expired. The 64-character code still makes hand-typed links impractical.

The final `scripts/check.sh` passed in one run: 186 Swift tests (8 new), 31 viewer and 12 pointer checks, and every probe, including the new real-media `--local-address-test`. An earlier run hit the known intermittent preview-bridge assertion in unchanged code. Native QA of the candidate on this Mac covered Ethernet and Wi-Fi interfaces, a simulated second host taking the name, invalid input, rename while sharing, Stop and restart, approval, Hold and Resume in a browser at the name, off, and Quit cleanup, in dark and light. No second device, phone, or second Mac was tested. Evidence, screenshots, the cache-lifetime observation, and limits are in [local address verification](verification-friendly-address-2026-11-02.md). Claude Opus 5.5 implemented the change on high, and one GPT-6.1 Sol reviewer approved it on high in one round, with no blocking findings. A cleanup nit outside the current app lifecycle remains a documented follow-up. The reviewer independently passed all unit/browser and local-address checks, but its full run stopped at the unchanged preview-bridge duration assertion on line 98.

Build 23 is installed at `~/Applications/Setbeam.app`. All 37 app files match the fresh local rebuild and the extracted archive; strict recursive signatures and ZIP integrity pass. The final packaged-runtime local-address probe passes all 10 checks with 59 decoded audience frames. The archive and checksum are retained under ignored `dist/`; source commit `03952b8` contains the reviewed implementation. No behavior code changed after review. Private Austin Deliveries upload completed with remote verification; the full review ledger and delivery record are in the verification note. No push, PR, or hosted workflow ran.

## S-008 shared pointers with viewer admission, build 22, 2026-11-01

Admitted viewers can opt in to point at the shared picture with a name and one of six colors. The operator's main and floating monitors and other pointing viewers see the same named pointers, positioned on the picture rather than the page, including letterboxing, browser full screen, and floating zoom and pan. Pointers travel on a bounded, same-origin presence channel on the existing gateway, independent of capture and viewer frame rates. They fade 4 s after the last meaningful movement and clear on Hold, Stop, publisher revisions, removal, and disconnects. They never enter encoded media.

The necessary S-002, S-003, and S-005 foundations are included. Each tab gets a gateway-issued pass. Optional viewer approval asks for a name and waits for Admit or Decline. Admitted sessions read media with their own MediaMTX user, and removal revokes that user and ends its active sessions without interrupting other viewers. Ordinary link sharing is unchanged when approval is off. S-002, S-003, and S-005 remain partial; see the verification note. No password, hostname, presenter highlight, or drawing was added.

The final `scripts/check.sh` passes: 178 Swift tests, 31 viewer and 12 pointer browser checks, and all media probes, including a new real-media access probe. Two GPT-6.1 Sol reviewers approved in round 3 after fixes for late snapshots, opt-out timing, fade revival, native expiry, approval retry, and first-name naming. The ad-hoc signed build 22 is installed locally and delivered. Evidence, the review ledger, hashes, limits, and an observed intermittent preview-bridge timestamp failure in unchanged code are in [shared pointers verification](verification-shared-pointers-2026-11-01.md).

Reviewed code `c5e5ea6` and the final docs-only commit `926b6e7` are integrated
into the main checkout. Parent checks confirm all 131 packaged source inputs
match this checkout, all 37 installed app files match the package, the executable
and archive SHA-256 values match the handoff, and strict recursive signatures
pass. The archive, checksum, and seven delivered screenshots are retained under
ignored `dist/`. Private Austin Deliveries upload is remotely verified. No code
changed during parent integration, and no hosted CI, push, or PR was used.

The two-reviewer loop took three rounds on GPT-6.1 Sol with high reasoning effort.
All substantive findings were fixed; none was declined. The final diff is 35
files, +2966/-97, from +2831/-97 before review. Usage was not reported. S-008 is
marked implemented; S-002, S-003, and S-005 are explicitly partial in the backlog.
The sharing popover's growth can overlap underlying status text until reopened;
its controls remain readable. Physical mobile/multi-laptop checks and native
non-16:9 QA remain open, as detailed in the verification note.

## S-001 single application window, build 21, 2026-11-01

Choose a source now lists other applications' windows beside displays, with application, title, icon, and bounded live previews. Choosing one, such as Capture One, captures only that window through the existing in-app ScreenCaptureKit, encoder, and relay path. One capture feeds main and floating monitoring and sharing; Hold, Stop, readiness, recovery, the 3840 by 2160 bound, the 30 fps ceiling, and the saved capture and viewer frame rates are unchanged. Identity is the window number, owner process, and owner start time, never the title. Minimizing, hiding, or closing the window pauses the picture; a quit owner shows that the window closed. Setbeam never substitutes another window or the whole display. Relaunch restores a window privately only while that same window of the same process still exists; otherwise the operator chooses again. The chooser never requests Screen Recording access.

141 Swift tests (14 new), 26 viewer checks, and the complete `scripts/check.sh` pass. An earlier pre-review run hit the existing 50.067 ms format-cadence assertion on sample media; its isolated probes passed. Two GPT-6.1 Sol reviewers approved in round 2 after one retry-timing fix. A new opt-in real-capture probe proves only the selected window reaches local and audience outputs under an overlapping window, Hold replaces it, rename/move/resize keep it, minimize/restore returns it, and close/reopen never substitutes a same-titled window. Isolated native QA covered dark/light chooser and monitoring, browser Live/Hold/Resume/Stop, loss states, exact-window restoration at 1 fps, the permission-denied chooser, and normal Quit cleanup. Single-display only; multi-display, Capture One itself, attached sheets, and VoiceOver remain unverified. See [window source verification](verification-window-source-2026-11-01.md).

Reviewed commit `225fd5e` is integrated into the main checkout. The review diff
grew from 21 files, +931/-27, to +975/-27 after the retry regression test and final
evidence/ledger updates. The thumbnail observation nit remains a follow-up,
accepted by the reviewer; review usage was not reported. Nothing was pushed,
no PR was opened, and hosted CI stayed disabled.

Build 21 is installed at `~/Applications/Setbeam.app`. Parent verification confirms
its version, executable hash and strict signature, the archive hash, and all 114
packaged source/test/resource hashes against this checkout. The verified archive
and nine reviewed screenshots are also retained under ignored `dist/`; private
Austin Deliveries upload completed with remote verification. S-001 is marked
implemented in the backlog, with the remaining manual qualifications linked.

## Screen sharing and viewer collaboration backlog, 2026-10-31

Austin refined S-008 to include automatic fading of stationary pointers and their
name tags, viewer-selected preset colors, and pointer updates independent of video
frame rate. Idle expiry must survive a throttled or disconnected sender; repeated
heartbeats do not count as movement. The exact idle/fade timing remains a UX
choice. Cursor-shape customization is a later consideration. S-009 records
temporary arrows/circles for after the cursor-only collaboration feature.

This follow-up changes backlog text only. All 50 local Markdown links, nine unique
pending story IDs, dependency references, acceptance-check tags, and
`git diff --check` pass. The full local regression result below belongs to the
preceding backlog pass on unchanged app code; media tests were not repeated for
these text refinements. Additional viewer-workflow suggestions remain discussion
only.

Recorded Austin's future requests in [STORIES.md](STORIES.md), linked from the
execution plan. S-001 covers application-window sharing; S-002 through S-005
extend existing optional names and playback health with optional approval,
individual revocation, a candidate session password, and basic session details.
S-006 considers a friendly local address; S-007 and S-008 cover presenter
highlighting and optional shared named pointers over the picture, including the
Mac's monitor. The backlog preserves one received source, private media/admin
permissions, Hold/Stop behavior, and separation of annotations from encoded video.

This is planning only. Browser API documentation supports pointer feasibility;
no collaborative transport, admission control, password feature, or new media
capture behavior has been implemented. All 50 local Markdown links in the three
planning/status files, the initial eight unique story IDs, acceptance-check tags, and
`git diff --check` pass. An illustrative local pointer concept renders without
horizontal overflow at 728 pixels in dark appearance and 360 pixels in light
appearance; pointer visibility and matching picture-relative positions update in
both simulated views. This is a concept check, not a multi-device network test.

The complete local `scripts/check.sh` passes all 127 Swift tests, 26 viewer
checks, and the preview, simulated Pyro H, media, recovery, source-switching,
format, FPS, and large-keyframe probes. No hosted workflow ran. Native app UI,
physical devices, and hardware qualifications were not retested for this
documentation-only change.

## GitHub build 20 prerelease, 2026-10-29

Published the latest app code, `a635f3e`, as `v0.2.0-build20` on the development fork. The release ZIP includes the self-contained app, build notes, app hashes and a 106-file source/test/resource/script manifest. The executable matches the earlier Build 20 SHA256 exactly. The README now links the download and documents current inputs and limits, with fresh Build 20 sample-session captures of the dark/light Mac window, browser viewer and Picture settings. The repository description and topics reflect the current product. Detailed changes dated October 21–29 are in [release notes](releases/0.2.0-build20.md).

Evidence from this publication run and remaining limits are in [release verification](verification-release-build20-2026-10-29.md). This is a developer prerelease for Apple Silicon and macOS 14 or later, ad-hoc signed and not notarized. All validation ran locally; GitHub Actions remains disabled. Hardware qualifications are unchanged.

## Build 20 native Pyro H port, 2026-10-29

Restores Holly Share's Pyro H connection flow in the native chooser. Bounded discovery checks only the current Wi-Fi router, binds that interface/address, and describes the known `/live` endpoint on ports 5554/554/8554. It requires a complete H.264 SDP, opens no streaming connection, cancels when the chooser closes, and drains before source selection. Discovery pauses during network monitoring. The normal RTSP adapter receives the source once; main/floating monitoring, sharing, Hold/Stop and recovery retain the existing pipeline. Proven profiles save their exact endpoint in Keychain and restore privately. A compatible stream does not establish a model or unique hardware identity.

The initial complete check passed 127 Swift tests, 26 viewer checks, preview, Pyro H simulation, media, recovery and source switching, then hit the existing format assertion with a largest 50.067 ms interval at 30 fps. The unchanged full rerun with QA sessions closed passes all checks, including format/FPS/large-keyframe probes. Active dark/light native UI, simulated H.264/AAC main/floating/browser playback, zero upstream readers during discovery and one while monitoring/sharing, same-page Hold/Resume/Stop, exact-endpoint private restoration, and normal Quit cleanup pass. Strict signatures, system-only dependencies, resources/fixtures/notices, unchanged 99-file source matching, ZIP integrity and all 38 installed/extracted distribution files pass. Build 20 is installed locally, and private archive delivery completed with remote verification. See [Pyro H verification](verification-pyro-h-2026-10-29.md). All validation ran locally; hosted CI stayed disabled.

Austin confirmed a physical Pyro H was unavailable. The software port is implemented and simulated; physical model/firmware, audio/A/V timing, source formats, single-client/power-cycle behavior, latency, range and endurance remain open. No additional transmitter compatibility or physical-test pass is claimed.

## Build 19 display source previews, 2026-10-29

Connected displays now have rounded, updating thumbnails in Choose a source. Each preview fits its complete picture into 120 by 72 points beside the display name and resolution. Unselected displays use small, silent screenshots every two seconds while the sheet is open. The monitored display reuses the existing local feed. Opening the chooser never requests recording access; a denied grant shows Preview off and Enable Previews. Closing it cancels refresh and clears its images.

Debug/release builds and the complete local `scripts/check.sh` retry pass all 119 Swift tests, 26 viewer checks, and every preview/media/recovery/source-switching/format/FPS/keyframe probe. The first run failed an existing core test with `The video service could not start.` Its unchanged isolated rerun and the complete retry pass. Active dark/light chooser screenshots, actual thumbnail updates, permission-denied presentation, Escape, private 1920×1200 screen selection, existing-feed preview reuse, and normal Quit cleanup of all six owned helpers pass. Strict signatures, system-only dependencies, resources/notices, source matching, and archive checks pass. See [display-preview verification](verification-display-previews-2026-10-29.md). Build 19 is installed locally; private app/screenshot delivery completed with remote verification. Physical multi-display/portrait, hot-unplug, and VoiceOver speech checks remain open. Transmitter compatibility is unchanged. All checks ran locally, with hosted CI disabled.

## Latest main rebuild, 2026-10-29

Rebuilt the latest fetched `origin/main`, commit `67918577797b8feba902ef3c304449614c52daff`, without changing app code or test assertions. `scripts/build-app.sh` passes. The matching app is installed at `~/Applications/Setbeam.app` and archived at `dist/Setbeam-0.2.0-build18-macOS-arm64-rebuild.zip`. Private delivery completed with remote verification.

All 119 Swift tests and 26 viewer-controller checks pass. Checks using the frozen app's own helpers and fixtures pass sample/RTSP/RTMP media, source/server recovery, source switching, FPS changes, and large keyframes. The keyframe probe decoded 498 frames in seven seconds from 1,749 KB keyframes without decoder errors.

The complete `scripts/check.sh` does **not** pass on this rebuild. Both full attempts stop at `scripts/check-preview-bridge.py:102`, `assert all(0 < delta < 100_000 for delta in intervals)`. An unchanged isolated preview-bridge rerun passes. Running the remaining check commands separately reaches a format failure: `The live relay changed decoded cadence: expected 30.0 fps, measured 30.000913664188868, largest frame interval 0.050066000000000166 seconds.` After closing the native QA sessions, an unchanged isolated format rerun also fails: `The local relay changed decoded cadence: expected 60.0 fps, measured 59.61040509361171, largest frame interval 0.033332999999999835 seconds.` These failures remain unresolved. Exact logs are retained under ignored `build/latest-build-2026-10-29/`.

The frozen app launched from `/tmp` with isolated sample preferences. Native video advanced at 1280×720 and about 24 fps. Actual Chrome Incognito playback followed Hold, Resume, and Stop; local and floating monitoring continued after Stop. The active dark main-window capture is readable and unclipped. A light window was inspected through computer use, but its capture remained inactive and does not qualify as an active light-mode review. Normal Quit removed both QA apps and all recorded remaining descendants, six for the dark session and ten for the light session. The temporary Chrome window and T3 browser tab were closed. T3 snapshot inspection twice returned `Preview automation snapshot timed out after 15000ms.`, so Chrome was inspected through native computer use.

Strict recursive signatures, arm64 executables, system-only linked libraries, all six viewer resources, bundled fixtures/notices/FFmpeg sources, the matching 105-file source/test/build manifest, ZIP integrity, and every extracted file hash pass. The executable SHA256 is `a0ddab37bcd759b181c06f4cb1f14038c5e2c3c8a6e0fb48b7bde2f491e1ffcd`; the archive SHA256 is `1700f87c1bdd5d71661fb1cc7c378480eb73f2ed11b270235c427c82a6bf3a12`. This remains an ad-hoc signed Apple Silicon developer preview for macOS 14 or later, without notarization. All checks ran locally; no hosted workflows ran. No new physical hardware, audible synchronization, phone/Safari, or endurance evidence is claimed.

Build 17 was rebuilt for the main-branch handoff. All 118 Swift tests and 25 viewer checks pass. Packaged preview/media/recovery/source-switching checks pass. The full check stopped at one format-cadence assertion; the unchanged isolated format rerun and subsequent FPS/keyframe probes pass. Native and Chrome Guest sample playback, Hold/Resume/Stop, continued local monitoring, strict signatures, bundled dependencies/resources, archive integrity, and normal Quit cleanup pass. The exact failure, archive hashes, and remaining physical-test limits are recorded in [Build 17 handoff verification](verification-build17-2026-10-28.md).

## Build 18 UI review changes, 2026-10-28

Austin approved review items 1 and 3–7 and rejected item 2. Hold/Resume and Stop retain their existing icon-only controls and layout. The QR panel, join sheet, and setup check replace loopback invitations with a viewing-network action. Playback problems appear in the main footer and open the struggling sessions first. Escape closes browser Connection help from its name field and returns focus to Help. The source chooser puts local displays, detected capture devices, and the labeled sample before saved setups and empty wireless guidance. Picture settings has a dedicated sheet in the gear and Feed menus, separate from network credentials. Intentional Hold uses blue; recovery remains amber.

Initial local checks pass all 119 Swift tests and 26 viewer-controller checks. Packaged dark/light native checks and actual Chrome playback verify the new layouts, loopback guidance, viewer frame-rate Save, synthetic struggling-viewer heartbeats, blue Hold, continued local monitoring after Stop, and Escape focus restoration. Actual 1920×1200 screen capture stayed private while the light screen-specific settings were inspected. Both QA apps and all recorded owned descendants quit cleanly. The full packaged `scripts/check.sh` passes in one run, including preview, media, recovery, source switching, format, FPS, and large-keyframe probes. Sol approved all 15 changed files in one round with no findings. Strict signatures, all six viewer resources, system-only dependencies, the 105-file source/test/build manifest, and archive extraction/integrity pass. See [UI verification](verification-ui-2026-10-28.md) for evidence and remaining limits. GitHub Actions is disabled; all validation runs locally.

## Product scope

Setbeam receives, monitors, and shares video feeds. Computer displays used by DigiTechs and camera feeds are peer use cases. This Mac's screen is a peer source captured with ScreenCaptureKit.

## This Mac's screen implementation, 2026-10-26

The source chooser lists local displays by localized name and pixel resolution, with a Display fallback when macOS supplies no name, and labels this source No sound. The saved identity is a display UUID. One in-app ScreenCaptureKit stream excludes Setbeam's application windows, includes the cursor, and encodes monitoring-quality H.264 through VideoToolbox into the existing supervised FFmpeg/local relay. Capture retains native pixels up to 3840×2160 and cadence up to 30 fps. Existing audience controls and proven private restore use that same source adapter.

After rebasing onto Build 12, actual capture was verified with the packaged app launched from a shell holding Screen Recording access. The screen produced fresh native frames and passed the proven-setup gate. Setbeam's frontmost window was absent from its own preview. Sharing reached a Chromium-based browser at 1920×1080 decoding 60 frames per second. That run found and fixed near-static relay timestamps from the raw H.264 pipe; the frame step is now 16.7 ms and the outgoing thumbnail plays. Setbeam's own Screen Recording grant when opened from Finder, floating-preview exclusion, larger displays, and hot-unplug remain unverified. See [screen-source verification](verification-mac-screen-2026-10-26.md).

Before the rebase, the final `scripts/check.sh` passed all 80 Swift tests, five viewer checks, and all preview/media/recovery/source-switching/format probes. All five new screen-source tests passed. Later verification encountered intermittent existing preview cadence/timestamp and viewer-port-reuse assertions, recorded with their isolated reruns. Automated evidence and native limits are recorded in [screen-source verification](verification-mac-screen-2026-10-26.md). No new hardware compatibility claim is made. Real screen capture, readable fine text, visible exclusion of main/floating windows, display hot-unplug/reconnect, capture recovery, browser sharing, Hold/Stop with this source, and proven relaunch with captured frames still require a Screen Recording grant. The packaged app's permission-denied UI and exact privacy-pane link were verified natively; Setbeam was off in Screen & System Audio Recording. The isolated QA app was quit afterward.

Austin's Build 15 screen-sharing log showed the native preview cycling stopped/playing after 4K sharing started. Four causes were found and fixed. MediaMTX's default 512-packet reader queue discarded detailed keyframes mid-picture for the preview and audience readers; the runtime now sets 8192. On the real 4K display, a playback clock left behind by a late arrival evicted every later 4K picture before it was due; capacity eviction now restarts the clock. Every native window converted each frame to RGB on the CPU through CoreImage; pooled IOSurface pixel buffers now go to AVSampleBufferDisplayLayer, taking 4K monitoring from 38 to 59.5 presented fps and the app from 202% to 26% CPU. Keyframes above 8 MiB stopped the screen source; ScreenEncoder now withholds oversized pictures and restarts with a higher minimum QP. MediaMTX warnings now reach the session log. Two 4K60 encodes saturated the hardware encoder at about 51 fps, so at Austin's direction nothing Setbeam encodes exceeds 30 fps. The viewer encode overshot its allowance threefold at 1 fps with 4.5 MiB 4K keyframes that browsers could not assemble; its one-second rate limit now holds the allowance, and 1 fps 4K viewing went from no picture to live in 1 s. A play request aborted by a replaced source no longer shows Ready to play or stops viewer recovery. See [screen-sharing stability verification](verification-keyframe-bursts-2026-10-27.md).

## Current behavior

Build 15 adds Match source/display plus 1, 5, 10, 15, 24, 25, 30, and 60 fps in Advanced; the 4K stability work later capped both at 30 fps. Viewer frame rate drops frames before the audience encode, preserves timestamps and full dimensions, and never duplicates a slower incoming feed. Changing it and Viewer picture together replaces only one audience publisher, under the same server and viewing credential. Local monitoring of external sources keeps its received cadence. Screen capture frame rate separately sets the ScreenCaptureKit rate, capture timer, VideoToolbox cadence, and raw-pipe input rate. A screen-rate change retains sharing intent and any running Hold. Defaults match the source; saved rates do not restore sharing. The sample uses the same audience encoder so its FPS and bitrate controls also work. Native freshness allows three frame intervals at 1 fps while retaining bounded frozen-picture detection.

The final matched app passes strict signatures, six bundled viewer-resource comparisons, source/build-record matching, and system-only linked dependencies. The source/test manifest is frozen with the distribution. Source timestamp discovery remains enabled for external stream copying, including B pictures; slice-threaded decoding avoids long startup buffering at 1 fps. Screen-pipe writability drains large frames between capture ticks while retaining the 8 MiB bound. The 24 fps sample's AAC priming produces a 62.988 ms loop-boundary interval even in a direct file-only check; the format/FPS probes now account for that source timing. This is automated/native/browser evidence, not a new physical compatibility or image-quality qualification.

Private Build 15 delivery completed remote verification with the app archive and build notes. The final signed app restored the same selected display privately at 1 fps. All isolated QA apps and their owned helpers were closed afterward.

Build 14 implements the approved browser mockup. A compact feed name/Sample/status strip and icon toolbar share one full-screen player. The picture follows decoded dimensions and fits the available height without cropping. Sound appears only when an incoming audio track is unmuted, including WebRTC peers that negotiate an unused audio receiver. First connection, operator Hold, reconnection, blocked playback, and ended sessions have distinct presentations. Hold uses blue; recovery uses amber. A large Play control handles blocked playback, and unchanged live text is not rewritten on every decoded frame. F/M, double-click full screen, on-demand connection help, and feature-detected video PiP are available. Hold and Stop detach playback and leave PiP. Expired or unknown viewer navigation gets the same self-contained generic 404 page without exposing the current session; API and asset requests retain their access restrictions. Native phone full screen and video PiP cannot include the page's status strip.

Evidence: 101 Swift tests, the complete source and packaged-helper `scripts/check.sh` media/bridge/recovery/switching/format probes, and the final 18 viewer checks pass. Actual Chromium/native Chrome sample playback, whole-player full screen, Hold/Resume/Stop, PiP cleanup, generic expired-link reload, quiet live-status DOM updates, and emulated phone layouts pass. A synthetic 960 by 600 video-only sample proved the 16:10 picture and hidden sound control despite WebRTC's negotiated muted receiver. Strict signatures, source/resource matching, and system-only dependencies pass. Three Sol review rounds approved the final change. These are automated/synthetic/browser checks; physical phone, VoiceOver speech, hardware, and native phone/PiP presentation limits remain open.

Build 12 relays the received encoding to local monitoring. Master 4K HEVC and network or incoming H.264/H.265 are copied to the private relay instead of being re-encoded as 12 Mbps H.264 Baseline. Raw capture frames are encoded once at monitoring quality. Browsers receive the audience output's own H.264 Baseline encode at a per-viewer ceiling of 12, 6, or 3 Mbps, chosen under **Viewer picture** in Advanced. Capture devices open at their active size and highest cadence instead of a fixed 30 fps. A display-sleep assertion is held while a live local picture is visible. A redacted, rotating session log under `~/Library/Logs/Setbeam` records lifecycle commands, process restarts with decoded exit status, connection stages, viewer counts, and every source or audience readiness change with the inputs behind it. Viewer pages receive state as server-sent events, heartbeat about every 3 seconds, and fall back to polling. A **Keep screen on** control requests a Screen Wake Lock where the browser allows it and otherwise plays a 2 KB muted looping clip.

Evidence: `scripts/check.sh` passes all 89 Swift tests (59 core, 30 app), 11 viewer-controller checks, the preview-bridge checks, and the packaged media, recovery, source-switching, and format probes. The format probe verifies that HEVC Main and H.264 High with B frames reach the private relay unchanged at their source size and cadence, that the audience output is Baseline without B frames, and that a viewer-quality change restarts only the audience encode under the same server and credential. A simulated Master 4K route sent RTP HEVC with in-band parameter sets plus AAC into the runtime's exact passthrough arguments. MediaMTX reported H265 plus Opus, and the bundled preview bridge decoded 90 frames at exactly 30 fps with audio. In the packaged Build 12 app, `pmset -g assertions` showed "Setbeam live monitoring" while the picture was visible. Hiding the app released it, showing the app re-acquired it, Stop Sharing released only the sharing assertion, and Quit released both with no helper processes left. The Advanced picker and session-log button were inspected natively. Choosing Light restarted only the audience output. In a Chromium-based browser against the packaged app, live playback made no state polls and heartbeated about every 3 seconds. Hold reached the page 435 ms after the menu click. After Resume the page reacted 18 ms after the server's audience output became ready, which took 4.0 seconds for the sample. Stop ended the page in 202 ms and released keep-awake. That browser refused the Wake Lock request, and the fallback clip played and looped. The app's session log contained no viewing token, and probe logs contained no credential or secret-length strings. The same-port viewer restart test, previously intermittent, passed 40 of 40 runs after `stop()` began waiting for its cancelled listener.

An opt-in transmitter Wi-Fi rejoin is available in Advanced for a saved Master 4K with a known Wi-Fi name. It is off by default. When enabled, it asks for the Location access macOS requires to read Wi-Fi names. After the transmitter has been missing for 15 seconds without a picture, it joins that network through CoreWLAN with a Keychain-stored password, backing off from 20 seconds to two minutes. It never runs while sharing depends on Wi-Fi. Policy tests cover the timing, backoff, reset, opt-in, and blocking rules. On this Mac without Location access, CoreWLAN returned 59 nearby networks with every name hidden and an empty result for a name-filtered scan of an absent network, so Setbeam cannot associate with an unidentified network. An actual association, with Location granted and the physical transmitter power-cycled, has not been tested.

Not established by this build: the Master 4K passthrough on the physical transmitter, a physical capture device at 60 fps (none is attached to this Mac), phone screen-sleep behavior and Safari on iOS, and many simultaneous viewer streams. See [architecture](architecture.md) for the design.

Build 11 adds the approved optional join-code panel while retaining numeric-IP session links. Show QR codes widens the main window by 252 points when space permits, keeping the current picture size; Hide restores its previous width. Wi-Fi and feed codes stack beside the picture and scale with its height. The panel stays open through other controls, Hold, and Stop. Stop removes the feed code while leaving Wi-Fi and local monitoring available. Add/Edit viewing Wi-Fi returns directly to the panel and preserves the viewing link. Relaunch still restores privately; there is no reusable printed invitation, online lookup, or new Bonjour dependency.

The final self-contained Build 11 passes all 75 Swift tests, five viewer checks, and the packaged bridge/media/recovery/source-switching/format probes. Native default dark and compact light layouts, actual QR decoding with protected Wi-Fi punctuation, stable links during Wi-Fi edits and Hold, fresh codes after Stop/Start, same-page browser Resume/Stop, right-edge expansion, and normal/Force Quit process cleanup pass. These are automated/sample checks; physical phone scanning and Wi-Fi joining were not newly tested. See [QR panel verification](verification-qr-panel-2026-10-23.md).

Build 10 completes the four approved architecture changes. MediaRuntime owns session intent and health and recovers without UI status requests; snapshots are observational and lifecycle commands are serialized. Native main/floating playback shares timestamped video and a synchronized audio path instead of JPEG frames and separate audio decoding. External inputs normalize to verified H.264 Baseline without B frames and optional Opus while preserving dimensions and cadence. Source changes retain the same server, viewing identity, and running holding publisher, including an offline source, occupied incoming port, or partial configuration failure. Failed replacement preflight restores the previous source identity and local preview. Relaunch remains private.

The final self-contained Build 10 passes 75 Swift tests, five viewer-controller checks, file and actual-RTSP preview-bridge checks, and packaged sample/RTSP/RTMP, source/server recovery, continuous-Hold source-switching, and media-format probes. Native main/floating and Chromium Start/Hold/Resume/Stop pass. An isolated synthetic 1080p60 native check passes, normal Quit cleans all six private-monitoring descendants, and Force Quit cleans all ten sharing descendants. Strict signatures, system-only dependencies, bundled resource/source hashes, and the frozen source/test snapshot pass. This Mac still reaches the explained local-audio device timeout and returns to mute while video continues; audible synchronization and physical endurance remain open. See [architecture verification](verification-architecture-2026-10-23.md).

Build 9 separates actual outgoing-media health from the outgoing thumbnail. Normal Start, Hold, and Resume changes show bounded preparation states rather than false reconnection warnings. Fresh output ends preparation immediately; real later loss and unavailable holding output remain visible. All 51 Swift tests, five viewer checks, and packaged media/recovery/source-switching probes pass. Native Start/Hold/Resume checks pass without the false banners. A new quick demo uses moving footage and a visible pointer without added captions. See [outgoing-status verification](verification-outgoing-status-2026-10-21.md).

Build 8 replaces the sharing sidebar and repeated healthy/audio text with a full-width local picture, unified source/sound/floating-preview/gear toolbar, and one sharing-status footer. QR invitations and outgoing-picture/audio/viewer details open in native popovers. Hold/Resume and Stop stay visible during sharing. Setup tests, network settings, capture audio routing, Save frame, and diagnostics move into the gear and standard menus. Recovery, changed addresses, and missing outgoing media remain visible when needed. All 42 Swift tests, five viewer checks, and packaged media/recovery/source-switching probes pass with an unchanged source snapshot, strict signature verification, and system-only dependencies. Native dark/light and compact checks pass. The finished app restored the saved physical Master 4K privately with advancing native frames and Mac sound muted. See [layout verification](verification-layout-2026-10-20.md).

Build 7 adds safe source changes under Hold with a stable viewing link and return to the previous input, an actual outgoing-media thumbnail, Test my setup with other-device and listening checks, separate input/local/audience audio status, and active-sharing Quit protection. The source implementation passes all 33 core and 9 app Swift tests, 5 viewer-controller tests, and `scripts/check.sh`, including the new actual-media source-switching probe. Isolated native/Chromium switching, Hold/Resume, local-viewer exclusion, Quit cancel/confirm, and cleanup of all ten owned descendants pass. Physical phone and qualified transmitter power-cycle results are recorded below. See [safeguard verification](verification-safety-2026-10-20.md).

Build 7's earlier dedicated sharing column and healthy-picture labels are superseded by the approved Build 8 layout. The previous 900×720 light and 760×560 dark checks remain recorded in [main-window verification](verification-main-window-2026-10-20.md).

The source chooser shows detected capture names and illustrations, advertised RTSP sources with explicit paths, the last proven setup, an explicitly labeled sample, and discovered CineView Master 4K units. Stream addresses, manual viewer network selection, input sound routing, incoming RTMP, and diagnostics are in Advanced.

A setup is remembered after two seconds of sustained reception and fresh native playback. Complete network addresses and incoming credentials use Keychain. Capture inputs use persistent identities resolved inside bundled FFmpeg. The next launch restores the same source and floating preview privately. Sharing and Hold always start off.

Source stalls, helper failures, preview decoder failures, and server failures have bounded recovery. Healthy status requires fresh frames. Viewer counts distinguish opened pages from actual playback, and the same viewer page reconnects after audience media restarts. Hold suppresses outgoing source video/audio; Stop sharing preserves local monitoring.

Open viewers replace a peer after ten seconds without decoded video. Their state/configuration/heartbeat requests time out after five seconds, including body reads. Active sharing waits for the selected viewing interface through temporary network loss, preserving Hold, the viewing credential, and viewer server port. A changed IP address updates the viewing code and requires viewers at the old numeric address to rescan. Wi-Fi selection remains user controlled; automatic Wi-Fi association is not implemented.

The main window, source chooser, physical guidance, native menus, floating preview, and phone-friendly viewer have been polished. Light/dark appearance, keyboard actions, accessible labels, copied-link feedback, join codes, and desktop/phone-size Chromium layouts were inspected. Viewing Wi-Fi metadata can be edited without interrupting the feed or rotating its viewing link.

While connecting or recovering, the preview shows one stage label, a native activity indicator, and small progress marks. Direct Accsoon reception distinguishes monitor preparation, finding the selected transmitter, its connection acknowledgement, waiting for picture, and opening native playback. Generic network, incoming, capture, and sample inputs use the three observable stages without claiming transmitter discovery. Stages follow runtime signals rather than elapsed time. Missing Accsoon source video retains its physical guidance. The indicator clears only when reception and native playback are both fresh.

The build 7 floating preview adds pinch/scroll inspection and bounded drag-to-pan, with double-click or 0 to restore the whole picture. A separate hover strip stays outside the picture and displays the zoom percentage while magnified. It moves above the preview when there is no room below. Native sample checks passed its hover, scroll, pan, reset, minimum-size badge, and close/reopen behavior. Real routed mouse checks also passed ordinary window movement, edge/corner resizing, zoom, pan, and reset after correcting borderless AppKit handling. Eight new app geometry tests pass; `scripts/check.sh` passed before the final window-handling corrections, and the packaging owner is rerunning the final packaged check. Physical trackpad pinch and display/Space combinations remain open. The verified combined package is recorded below. See [PiP verification](verification-pip-2026-10-20.md).

## Approved layout review

The Build 7 layout review compared an actual isolated sample-session screenshot with the full-width monitor proposal. It included light/dark, Hold, Private, and settings examples plus the reason each visible control stays. Its browser controls and 360-/728-pixel previews passed inspection. Austin approved the privately delivered review and requested implementation. Build 8 is the native implementation. The review exports are archived locally outside the source files. No new hardware compatibility is implied.

## Physical Master 4K result

The exact tested unit is Accsoon CineView Master 4K. The same saved UID has reported product IDs 21 and 24, with firmware 3.30/raw 798; the earlier hardware status was raw 256/0x0100. Austin confirmed the physical unit is unchanged. Both observed product IDs are now recognized, with the product-24 live video, audio, Hold, and recovery route verified separately in the field record. Its direct RTMS4 input works through Accsoon_11D5 on this Apple Silicon Mac. Wi-Fi receives the source while Ethernet retains internet access and serves viewers. No vendor binary is bundled.

A real 1920×1080p60 computer display passed direct reception, legible frame export, main/floating playback, Chromium playback, Hold/Resume/Stop, proven setup restoration, helper recovery, and Wi-Fi rejoin. The AAC 48 kHz stereo input produced Opus and a live browser audio track. A killed input helper recovered fresh native frames in 4.3 seconds, preserving the saved source and private state. A deliberate Wi-Fi interruption also recovered the same source after rejoining its network.

The build 6 receiver check passed direct video/audio conversion, Hold/Stop, and three forced source-helper recoveries in 2.51, 2.97, and 3.01 seconds with Hold and the viewing credential retained. A following 120.5-second check recorded 118 fresh source/audience samples with zero outages. Wi-Fi selection was unchanged. This is short physical-source evidence with injected software failures, not a long session or transmitter power-cycle test.

Accsoon SEE 1.9.3 was installed and its agreement accepted with Austin's explicit approval. Its device list stayed empty on this Ethernet-plus-Wi-Fi Mac, so a vendor-picture baseline did not pass. The tested Setbeam route is direct reception, independent of SEE. A real no-input event was observed, and Setbeam correctly asks for a camera/computer picture when stream arrays are empty.

Build 7 verified the same confirmed unit with product ID 24: real 1920×1080 computer-display export, H.264/Opus conversion, silent outgoing Hold, local monitoring through Hold/Stop, and three source-helper recoveries in 2.37, 2.60, and 2.32 seconds. The completed 120-second continuous-run criterion failed with 2 unavailable samples of 116; recovery occurred, but the cause and duration of those readings were not independently measured.

A physical phone in Safari passed sample video and audible tone, 30-second lock/wake recovery, silent Hold, and automatic same-page Resume with sound. The real transmitter picture also played on that phone. After physical transmitter OFF/ON, macOS switched Wi-Fi to the regular LAN. Manually rejoining the transmitter's Wi-Fi restored the same source, fresh main/outgoing frames, and the same phone page without app Retry or browser reload. The viewing link remained unchanged. This is recovery after a manual Wi-Fi rejoin; automatic association is not implemented. Phone model and OS version were not supplied.

## Verification and packaging

Build 11 is `dist/Setbeam-0.2.0-build11-macOS-arm64/Setbeam.app`. Its frozen source/test snapshot, packaged checks, strict signatures, bundled viewer resources, system-only dependencies, and isolated native/browser sample verification pass. Finished build notes and a native sample screenshot accompany the archive. The app remains an ad-hoc signed developer preview. Physical compatibility and long-session limits are unchanged. See [QR panel verification](verification-qr-panel-2026-10-23.md).

Private Build 11 delivery completed remote verification with the finished app archive, build notes, and native sample screenshot. All isolated QA apps were closed, their owned helpers exited, and their viewing codes expired.

Build 10 is `dist/Setbeam-0.2.0-build10-macOS-arm64/Setbeam.app`. Its packaged-runtime checks passed 75 Swift tests, five viewer checks, and all media/recovery/source-switching/format probes with the source and test snapshot unchanged. Native sample and synthetic 1080p60 monitoring, browser audience controls, normal/Force Quit cleanup, strict signatures, resource/source hashes, and system-only dependencies passed. The archive includes finished build notes. The app remains an ad-hoc signed developer preview. Physical compatibility and long-session limits remain unchanged. See [architecture verification](verification-architecture-2026-10-23.md).

Private Build 10 delivery completed remote verification with the finished app archive and build notes. The production app and its saved hardware source were not operated during this pass.

Build 9 is `dist/Setbeam-0.2.0-build9-macOS-arm64/Setbeam.app`. Its final frozen source, packaged-runtime checks, signatures, resource hashes, and system-only dependencies pass. It opened privately with the same saved Master 4K and Mac sound muted. The physical source was unavailable at that checkpoint, so fresh hardware playback is not claimed for this build. The ad-hoc signed developer distribution and existing hardware limits are unchanged. See [verification](verification-outgoing-status-2026-10-21.md).

The private Build 9 delivery completed remote verification and contains the app archive, a 33-second quick click-through with moving sample footage and a visible pointer, and notes/footage attribution. The new video has no added captions and supersedes the earlier captioned walkthrough for the requested demo.

Build 8 is `dist/Setbeam-0.2.0-build8-macOS-arm64/Setbeam.app`. The final release source remained unchanged through packaging and `scripts/check.sh` against its packaged helpers and fixtures. Native release QA passed 900×636 dark/light, 640×472 light, first-run/private monitoring, invitations/join codes, audio details, and process cleanup. Force Quit stopped all ten sharing descendants; normal private Quit stopped all six. After quitting the old private build, the distribution app launched from `/tmp`, restored the same saved Master 4K, and was left monitoring privately with sound muted. The app is ad-hoc signed, self-contained, and not notarized. Exact hashes and final delivery evidence are in [layout verification](verification-layout-2026-10-20.md).

Private Build 8 delivery completed with remote verification. The delivery folder contains the finished app archive, build notes, and labeled native sample screenshots in dark/light appearances.

A 46-second native walkthrough was privately delivered with remote verification. It records the actual Build 8 sample session, with captions and pauses trimmed, showing Private, sharing/invitations, source and sound popovers, actual outgoing Hold, Resume, Stop, and the gear menu. The sample app was quit afterward; the production monitor was untouched. No app code or hardware claims changed.

All 42 Swift tests, comprising 33 core and 9 app tests, five viewer-controller checks, and `scripts/check.sh` with the final app's packaged helpers and fixtures pass. Connection-stage tests cover discovery, actual acknowledgement, fresh media, loss/recovery, and generic input routes. The actual-media probe covers sample, authenticated RTSP and RTMP, stable incoming destination restoration, actual silent Hold, read-only viewer restrictions, stopped/stalled source recovery, media-server recovery retaining the viewer credential and Hold, and owned-process cleanup. New RTSP/RTMP tests start offline and recover twice after sender loss while retaining audience intent and credentials.

Build 6 packaged Chromium checks recovered a frozen video track in 12.157 seconds and hung state requests in 14.120 seconds on the same page without an operator click. Native Hold, browser silence/closed playback, server recovery and Resume, and cleanup of all eight owned helpers after Force Quit passed. These are injected software checks, not physical phone or network-loss tests.

Build 6 normal Quit stopped the app and all eight owned descendants. Native automatic restoration after quitting an active held session restored the saved picture and floating preview with sharing and Hold off. The distribution app is self-contained, ad-hoc signed, and verified against system-only dynamic dependencies. Private delivery is recorded in the build 3 verification record.

Build 6 launched from `/tmp` and restored the same proven Master 4K privately with sharing and Hold off. Fresh main/floating native playback passed. The previous floating-preview preference was restored, and the finished app was left monitoring the source privately. Packaging and delivery are recorded in the recovery verification record.

Build 7 is `dist/Setbeam-0.2.0-build7-macOS-arm64/Setbeam.app`. The final source/test snapshot remained unchanged during packaging. Strict signature verification, bundled viewer hashes, and system-only dependencies pass. Launched from `/tmp` with isolated sample preferences, it produced fresh native/outgoing pictures and audio tracks; Force Quit cleaned up all ten owned descendants. The final app then restored the saved physical Master 4K privately with Picture ready and sharing off. See [main-window verification](verification-main-window-2026-10-20.md), [PiP verification](verification-pip-2026-10-20.md), and [safeguard verification](verification-safety-2026-10-20.md).

Private build 7 delivery completed with remote verification. Its delivery folder contains the earlier app archive and build notes. It was left monitoring the saved physical source privately at that checkpoint, and is now superseded by Build 8. Full build 7 packaging and delivery evidence is in [main-window verification](verification-main-window-2026-10-20.md).

## Current branding

Austin selected round 3, variant 1, Silver, as the interim Setbeam logo. `Assets/Setbeam.png` preserves the approved artwork; `scripts/make-icon.swift` generates its standard icon representations. Build 3 contained the correct ICNS, but About's system-provided application icon returned a generic placeholder in the screenshot session. Build 4 loads the bundled icon directly for About and assigns that image to the application icon at startup. Native visual inspection and a comparison against the decoded bundled icon pass. All 26 Swift tests and `scripts/check.sh`, including media integration, were rerun successfully. This correction adds no physical hardware evidence.

## Repository cleanup

On 2026-10-21, unused mockups, icon concepts, and review exports were archived locally under the ignored `build/` directory. The approved icon source is `Assets/Setbeam.png`; sample-image provenance stays with `Fixtures/`. The original `holly-share.sh` launcher, installer, page template, and reference documents now live together under `docs/upstream/`. Upstream and dependency notices remain intact.

Ignore rules cover build products, downloaded dependencies, runtime state, local credentials/settings, editor state, logs, and design experiments. Private delivery URLs were removed from the checked-in verification records. Source, tests, required assets, build scripts, and project documentation remain versioned.

The cleaned source passed `scripts/check.sh`: 51 Swift tests, five viewer-controller checks, and the actual-media, source-recovery, and source-switching probes using `Vendor/bin`. The moved artwork generated all ten icon sizes and an ICNS identical to the approved Build 9 icon. Shell syntax, local documentation links, staged-file checks, and ignore-rule checks passed. These are automated checks; native UI, browser playback, and physical hardware were not retested during this cleanup. The hardware limitations below still apply.

## GitHub README

On 2026-10-21, the README was shortened into a product introduction with the approved icon and real native screenshots that follow GitHub's light/dark appearance. Both images are unmodified Build 8 sample-session captures of the layout retained in Build 9. Fictional sample media is labeled. Detailed build, setup, monitoring, sharing, and recovery instructions moved to [getting-started.md](getting-started.md). Hardware limits, developer-preview status, upstream attribution, and license links remain visible.

GitHub's Markdown API preserved the themed picture markup. Rendered checks at 900- and 360-pixel widths confirmed loaded images, the correct theme-specific screenshot, working section navigation, and no horizontal overflow. All 25 local README/setup-guide links and image references passed, and both screenshot hashes match their recorded native captures. `scripts/check.sh` passed all 51 Swift tests, five viewer-controller checks, and the actual-media, source-recovery, and source-switching probes. These are documentation and automated checks; native app behavior and physical hardware were not retested for this change. The remaining evidence below is unchanged.

The publication format check initially failed with `Invalid PNG: Assets/screenshots/main-dark.png`. Both screenshots contain JPEG data and were renamed to `.jpg`, with README and setup-guide references updated. The original image bytes are unchanged. All 26 local references and section anchors passed the final check, both 900×636 JPEGs decoded successfully, and whitespace and private-content scans passed.

## Remaining evidence and release work

- The completed 120-second hardware soak failed its continuous criterion with 2 unavailable samples of 116. The two-hour check was explicitly deferred to Austin's next session. Long-session reliability remains open.
- Native audible output and A/V timing remain unverified. This Mac falls back to mute when its audio device does not respond; video and encoded source/audience audio continue. Audible sample sound passed on the phone; real-source audible sound and A/V timing remain open.
- Physical trackpad pinch, additional displays/Spaces, full VoiceOver, camera content, source format changes, latency, range, capacity, and coexistence with receivers/vendor apps remain untested. One phone result does not establish all phone models or OS versions.
- Hollyland models, physical USB/HDMI capture, other Master 4K firmware, Intel builds, and older macOS versions remain unverified. The build targets Apple Silicon macOS 14 or later and was tested on macOS 27.
- Build 12's monitoring passthrough needs a physical Master 4K recheck. That covers preview start time with the transmitter's own keyframe interval, CPU use of software HEVC decoding, and fine-text legibility compared with the earlier re-encode. Capture-device cadence, phone keep-awake, and viewer capacity at each quality setting also need physical tests. Use the session log to attribute any unavailable samples in the deferred two-hour run.
- 4K screen sharing was verified on a virtual display only; a physical 4K monitor, phones, and Master 4K sources need retesting. Physical phones and iPads at 4K, including Safari, need viewer verification. See [screen-sharing stability verification](verification-keyframe-bursts-2026-10-27.md).
- Developer ID signing/notarization and a stable public release remain separate work.

See [hardware-tests.md](hardware-tests.md), [experience-plan.md](experience-plan.md), [experience verification](verification-experience-2026-10-20.md), [recovery verification](verification-recovery-2026-10-20.md), and [architecture.md](architecture.md).
