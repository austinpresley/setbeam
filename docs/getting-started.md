# Getting started

Setbeam receives a computer display or camera feed on your Mac, then shares it with nearby browser viewers. The Mac's main window and floating preview use the same received feed.

## Install the prerelease

[Download Setbeam 0.3.4 build 46](https://github.com/austinpresley/setbeam/releases/tag/v0.3.4-build46) for an Apple Silicon Mac running macOS 14 or later. Open the disk image and drag **Setbeam** to Applications. FFmpeg, MediaMTX, the native preview helper, fixtures, and dependency notices are bundled. You do not need Homebrew to run it.

The app is signed with Developer ID and notarized by Apple, so macOS opens it normally. Setbeam checks for signed updates once a day. Choose **Setbeam → Check for Updates…** to check now, or turn off automatic checks in **Settings → Updates**. **Install updates automatically** is on by default in Settings → Updates. Setbeam downloads updates in the background and installs them when you quit. If you choose to install while sharing, Setbeam asks before ending the share.

Install build 46 manually if you use build 40 or earlier. After the signature change, macOS may ask again for Screen
Recording, Camera, Microphone or Location when you use the corresponding
feature. The Local Network privacy prompt and controls apply on macOS 15
and later.

Media and update checks ran on the development Mac with macOS 27. The notarized
installer also passed a clean install in a macOS 14.6.1 virtual machine. See the
[build 46 release notes](releases/0.3.4-build46.md).

## Build from source

Use an Apple Silicon Mac with macOS 14 or later. Install Xcode with Swift 6, Python 3.12 or newer, Node.js, `make`, `pkg-config`, and `curl`.

From the repository root:

```sh
scripts/build-runtime.sh
scripts/check.sh
scripts/build-app.sh
open build/Setbeam.app
```

Third-party build products stay under the ignored `Vendor/` directory. The app bundles its runtime and needs no Homebrew installation to run. Pinned versions and source hashes are in [runtime-lock.json](../runtime-lock.json); licensing and bundled source details are in [third-party notices](../THIRD_PARTY_NOTICES.md).

The default source build is ad-hoc signed, not notarized, and doesn't check for updates. Public releases are built with [the release procedure](releasing.md).

## Connect a source

Choose **Screen**, **Camera**, **Window**, or **Wireless** on the empty monitor. Click the last-source button to reconnect privately, or **Sample** to try the labeled demo. The source control at the top left opens the chooser or the current source’s actions. The **Stream address** tile under Wireless opens RTSP setup. The CineView guide offers the Accsoon SEE incoming-stream route. For this computer's display, choose **Screen** and select the display by name or resolution. Allow Setbeam in Screen Recording when requested, then retry. Setbeam excludes its own windows and includes your cursor. This source has no sound. If the display disconnects, Setbeam waits for that same display.

To share one application window instead, such as Capture One, choose it under **Windows** in the same chooser. Windows are listed with their application, title, and an updating preview once Setbeam has Screen Recording access; opening the chooser never asks for it. Only that window is shared, without sound, wherever it moves and even when other windows cover it. Its size when chosen sets the picture size; after a resize the whole window is fitted inside that picture without cropping. Minimizing it, hiding its application, or closing it pauses the picture until that same window is shown again. If its application quits, choose the window again: Setbeam never switches to another window or the whole display. The last-source button restores the same window only while its application is still running.

For the Accsoon CineView Master 4K direct Wi-Fi route tested with a 1080p60 computer display on firmware 3.30:

1. Power the transmitter and give it a live HDMI or SDI picture from a computer or camera.
2. Join the Wi-Fi network named on the transmitter's screen.
3. Choose the detected model and network in Setbeam.

Once Setbeam confirms a sustained picture and fresh local playback, it remembers the setup. On the next launch, click the last-source button to restore private monitoring with sharing and Hold off. Complete network addresses and incoming credentials use Keychain.

For the ported Hollyland Pyro H connection:

1. Power the Pyro H transmitter and supply a live HDMI picture from a computer or camera.
2. Join the **transmitter's** Wi-Fi on the Mac. Close HollyView or other clients receiving directly from that transmitter.
3. Open **Choose a source**. Setbeam checks only that Wi-Fi router for the original launcher's `/live` stream on ports 5554, 554, and 8554. Choose **Hollyland Pyro H** when an RTSP stream appears, after confirming the connected transmitter model.
4. Check the private picture, then start sharing when ready. For another IP/port, enter the complete RTSP address under **Wireless → Stream address** in the chooser.

The Pyro H software path is tested with simulated H.264/AAC media; a physical Pyro H has not been verified in Setbeam. Discovery checks for a reachable RTSP endpoint. Confirm the transmitter model yourself. A proven setup restores its exact saved address privately and retries that address after loss. It does not switch Wi-Fi or substitute another discovered endpoint. Discovery pauses during network-source monitoring to protect transmitters with a single-client limit. See [Pyro H verification](verification-pyro-h-2026-10-29.md) for evidence and the remaining hardware checks.

Connection route, model, and firmware matter. See [hardware tests](hardware-tests.md) for exact evidence and open checks. Other transmitters, camera-content formats, and physical capture hardware remain unverified.

## Create a screen

Choose **New screen** on the empty monitor or in the source switcher. Pick a
device preset in landscape or portrait, or choose **Custom** to enter a size.
When an admitted viewer reports their screen size, you can also choose their
name to match its shape. Setbeam adds the display and selects it as the source.
Move a window onto it using the green window button's **Move to** menu or by
dragging it across the display edge. Use the eject button on the source tile
to remove the screen. While sharing, switching to a new screen puts viewers on
Hold until you resume.

## Monitor on your Mac

Your monitor shows the picture as received. Transmitter and network streams are not re-encoded for local monitoring, and only the viewers' copy is converted for browsers. The Mac's display stays awake while a live picture is visible in the main window or floating preview.

The speaker control changes sound on this Mac. The adjacent picture-in-picture control opens the resizable [minimal floating preview](#minimal-floating-preview), with local inspection and audience actions.

Click the source name in the toolbar to switch sources: the sources this Mac
sees appear as pictures, the current one checked and the last working one marked
with a clock. The icons below open each category, a stream address or the sample.
The pencil renames the session. The sliders open **Source Details** for the
current source: capture frame rate, cursor ring, sound input, Remember, and
transmitter rejoin. Changes apply as you make them; a different sound input asks
first while sharing because it puts viewers on Hold. The Monitor menu has
**Save Frame**, and the Sharing menu has invitations, viewers, options and chat.
Permissions and diagnostics open from Settings or Help. When macOS denies a
camera or microphone request, open the indicated Privacy & Security pane, allow
Setbeam, and click **Retry Now** to reopen the requested device and sound input.

Native audible output remains unverified. On the development Mac, the audio device stalled during startup; Setbeam returned to mute with an explanation. The outgoing stream contains audio, and silent Hold is verified. See [current limits](status.md#remaining-evidence-and-release-work).

## Test while you invite

There is no separate test. Click **Go Live**: while nobody has joined, People
opens with the Wi-Fi and Watch codes and a row of four checks. Picture and Sound
read the actual outgoing feed. Wi-Fi shows the viewing network. Scan turns into
Playing when another device plays this output. Scan the Watch code with your own
phone to finish the check. If Ask first is on, admit that phone in **People**
and match its name and session to its request.

The Sound check reports whether the outgoing feed carries an audio track. It
does not prove audible playback; listen on the test device. **Stop Sharing** in
the LIVE menu ends the link and leaves the monitor running. For on-set checks,
follow the [Capture One and camera rehearsals](hardware-tests.md#current-manual-rehearsals).

## Invite viewers

Click **Go Live** in the toolbar. People opens with the codes while nobody has
joined. Later, click the faces or the QR icon in the toolbar, or use
**Sharing → Invite and People**. When a Wi-Fi code
is configured, scan it first, then scan the Watch code. Viewers can also open
the copied link. Click either QR code or the Enlarge icon for larger codes.
**Done** or Escape closes them. **Sharing → Show Large Join Codes…** opens the
same view. The Print icon opens a dated print preview.

Once someone joins, the codes shrink to a card at the top of **People**. Join
requests come next. Each request shows the session number and whether it came
through the viewing link or short address. Viewer rows show a name, device and
one playback icon; hover for details.
Use the check and cross to admit or decline a request. You can also answer directly from the
waiting avatar in the toolbar. Avatar rings reflect reported playback health.
Hover a row to reveal Remove when viewer approval is on. Names and colors are
chosen by viewers. An admitted browser session stays listed until you remove
it or stop sharing, including if its playback becomes unconfirmed.

The main window has one local picture. Sharing has two tabs, People and Chat.
Sharing can sit beside the monitor or in its own window. The independent window
keeps its own audience controls; opening or closing it never changes media.

The **LIVE** button opens Hold, Stop, the Ask first and Pointers tiles, and
viewer picture quality. With Pointers on, the eye icon in the tile shows pointers
on this Mac and the display icon draws them on a shared display. Before you go
live, the sliders button beside **Go Live** opens the same options. The viewing
network and local address are in **Settings → Network**: click a network to use
it. The automatic choice is marked AUTO. While sharing, Setbeam asks first,
because changing the network stops sharing.

If the viewing network is **This Mac only**, invitations show **Choose viewing network** instead of a QR code. It opens Settings → Network. Select a network your viewers can reach, then start sharing again.

With **Ask first** off, a viewer's picture plays as soon as the page opens.
The viewer adds a name the first time they chat or point. Until then the Mac
lists them by device and session, such as "iPhone 2".

Viewers need network access to the Mac. Ethernet can serve viewers while Wi-Fi receives a transmitter. Optional viewing Wi-Fi details add a join code without changing the Mac's Wi-Fi connection.

Each viewer receives a separate copy of the picture. With several phones on one Wi-Fi network, open the **LIVE** menu and choose fewer quality bars (three bars is 12 Mbps per viewer, two is 6, one is 3; hover shows the rate). Your local monitor is unaffected. Open viewer pages reconnect at the new rate.

For Capture One or other still-image review, set the viewers' **Frame rate** to **1 fps** from the ellipsis in the LIVE menu. Keep **Picture quality** at Best when image detail matters more than motion. FPS changes keep the same image dimensions and bitrate allowance, and external-source local monitoring keeps its original cadence. **Auto** restores the incoming rate, up to 30 fps.

When using **This Mac's screen** or an application window, the frame-rate row in Source Details independently controls the local capture rate. Choose **1 fps** there as well to reduce capture work, or leave **Match display** for the display's rate, up to 30 fps. Both FPS choices are remembered; relaunch still starts privately.

Viewer pages and signaling use local HTTP. Use a trusted local network and keep the viewing link private. It grants read-only media access; admitted viewers may use chat and pointers. Setbeam has no internet relay or remote account service.

## Use the menu bar

Click the Setbeam icon in the macOS menu bar to see the local picture, start
sharing, put viewers on Hold, or stop sharing. Waiting viewers appear with
**Admit** and **Decline** buttons. The bottom row gives you local sound, the
floating preview, Save Frame, chat, join codes, and the viewing link. The icon
shows red while live and amber while viewers are on Hold.

## Hold, resume, or stop

Click **Go Live** to start sharing. Hover over the picture and click the pause
button, or choose **Hold** from the **LIVE** tally. Hold replaces the audience’s
picture and suppresses source audio. The Mac keeps monitoring the source.
Setbeam shows **Applying Hold** until it confirms the holding picture and
silence, then switches the tally to **HOLD**. Click the large play button or
choose **Resume Sharing** from the tally to restore the feed through the same
viewer page. **Stop Sharing** is in the tally menu.

To hold or resume from another app, press **⌃⌥H**. A pause or play symbol
appears briefly once viewers are actually held or live again; it never appears in
the shared picture. The menu bar icon turns amber while viewers are held and red
while live, and its menu puts Hold or Resume first. Choose other keys, or Off, in
**Settings → Keyboard**.
**Stop Sharing** ends audience access while leaving your local monitor available. If a viewer permission change cannot be confirmed, Setbeam stops sharing and retires that viewing link. Your private monitor continues. Start sharing again to retry; permissions must apply before the outgoing picture starts.

On the viewer page the picture fills the window. One row of icons holds sound,
pointing, chat, picture in picture, and full screen. On a computer or tablet the
row floats over the picture and fades after a few seconds without movement. The
LIVE or HOLD tally, the Sample label, and a muted-sound reminder stay in view.
Keyboard focus and active pointing keep the row in view. Tooltips name the
shortcuts: M for sound, F for full screen, P for pointing, and C for chat.
On a phone held upright, the icons sit below the picture and chat stays open
underneath. Each viewer's avatar in the corner opens their name and color, plus
pointer options while they point. One tap on the pointer starts or stops
pointing. The screen stays on while the picture plays.

## Recover a connection

The selected source and open viewer pages retry after interruptions. Temporary viewing-network loss preserves sharing and Hold while Setbeam waits for the same interface. Wi-Fi selection stays under your control.

If a transmitter power cycle leaves the Mac on another Wi-Fi network, you can turn on **Rejoin** for the saved transmitter in Source Details and enter its Wi-Fi password, then press Return. It is off by default and asks for Location access, which macOS requires before an app can find a Wi-Fi network by name. Setbeam does not switch networks while viewers depend on the Mac's Wi-Fi.

If the Mac receives a different IP address, viewers need the updated viewing code. Stopping sharing or quitting ends the audience session. After quitting, select the last source to resume private monitoring.

To see what happened during a dropout, choose **Show Session Log** in Settings → Diagnostics. The log records connection, recovery, and sharing events with timestamps. It leaves out stream addresses, keys, and viewing links.

See [project status](status.md) for remaining work, [the execution plan](plan.md) for scope, and [architecture](architecture.md) for implementation details.

## README screenshots

The [README artwork](../Assets/readme/) uses native captures with labeled sample media. The original cards use build 44. The menu bar and New screen cards show the features introduced in build 46. See the [landing page record](status.md#readme-landing-page-2026-12-03) for capture details.

## Minimal floating preview

Use Monitor > Show Floating Preview to keep the local picture above your working
app. Hover reveals Close and, while sharing, the centered pause action. On Hold,
a subtle dark veil and a persistent play button let you resume. The local picture
continues beneath the veil. A small viewer shortcut stays visible when sessions
are joined or waiting and opens individual viewer actions.

Pointer use leaves your working app's keyboard focus alone. Use Monitor > Focus
Floating Preview for deliberate keyboard control. Tab moves through controls;
Space presses a focused action. Plus/minus and arrows inspect the picture; 0
fits it. Escape returns focus, and Command-W closes only the floating preview.

Pinch or scroll to zoom, drag a zoomed picture to pan, and double-click the
picture outside the controls to fit it. At full picture, drag to move the window
and use its edges to resize. A pointer Resume waits through the Mac's double-click
interval so another click or picture gesture can cancel it. Hold is immediate.
Sound and less frequent sharing settings remain in the main window and menus.


## Chat and shared display pointers

Open **Sharing → Show Chat** or press Command-4. Admitted viewers open chat from
the speech-bubble button in the viewer header. Each message uses its author's
name and cursor-color arrow. Reply, like, or capture a frame and preview it before
Send. The DigiTech can remove a message and its image for everyone. A badge marks
the DigiTech; viewer names are labels chosen by viewers.

Chat is shared within the current viewing session on the local network. It is
not encrypted, is held in memory and clears at Stop. Previously sent images stay
in chat during Hold. New frame attachments require live outgoing video and the
same source revision; the Mac uses its outgoing preview, never the private local
picture. Sample images keep their label. Unread messages appear in Sharing and
the viewer header.

For a **This Mac's screen** source, turn on Pointers and its display icon in the LIVE menu, or
**Show Pointers on Shared Display** in the Monitor menu. Pointers pass clicks and typing through
to the source app and stay outside Setbeam's captured video. This choice starts
off and resets at Stop, a source/display change, sleep or session deactivation.
Hold hides the overlay. External transmitting computers and application-window
sources cannot use this display overlay. Preview pointers remain a separate
choice.

## Viewing Wi-Fi and portable join codes

In People, edit viewing Wi-Fi and choose a cached network or type its name. macOS
asks for Location only after **Allow Wi-Fi Names…**. Refresh is explicit and is
unavailable during sharing or network-source reception. Selecting a name never
joins it. Secured networks require a password; select **Open network** only when
there is none. Password-format feedback is not a connection test. Save the
settings and scan the Wi-Fi code with a phone to test actual joining.

Choose **Sharing → Open Join Codes in Window** for independent resizable codes.
Select Both, Feed or Wi-Fi and use **Keep on Top** when needed. Save PDF and Print
produce dated snapshots. Viewing codes expire at Stop; a Wi-Fi code includes any
saved password. If a saved password is unavailable, re-enter it before exporting
that Wi-Fi code. Feed-only export remains available independently.

Opening Setbeam from Applications or the Dock brings back the main monitor,
including when it was closed or minimized. Reopening leaves current monitoring and sharing alone. After quitting, use the last-source button to reconnect privately. The menu-bar menu puts Open Setbeam first and
keeps sharing controls, floating preview and pending join requests close at hand.


In native chat, open a message's three-dot menu to Reply, Like or Remove for
Everyone. Click an image attachment to enlarge it. The composer is one row: the
camera attaches an outgoing frame for review, the arrow sends (⌘Return), and
your avatar opens identity editing. An empty chat states that it is not
encrypted and clears when sharing stops; after that the open lock in the field
carries the same notice.
The Sharing status tooltip reports outgoing picture confirmation and whether
an audio track is included without adding another picture.
