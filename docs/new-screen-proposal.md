# New screen proposal, 2026-12-03

Status: Austin approved it on 2026-12-03 ("Let's do it") and it is implemented
on this branch. Open questions took the recommended defaults: no mirror mode,
and an added screen is recreated only on request. See [status](status.md).

Austin asked for a quick way to create a display shaped like the device
viewers watch on, such as an iPad or a MacBook, so the shared picture fills
that screen. Presets come first, and a manual size is available.

Mockups are in `design/mockups/new-screen/` (ignored by Git). Run
`source/export.sh` to render them. All pictures are labelled sample media. No
physical iPad, phone or TV is shown working.

## Flow

1. The source switcher gets a dashed **New screen** tile after the found
   sources. The empty stage gets the same tile.
2. It opens a page in the same popover: landscape or portrait, then six
   device tiles drawn at their true shape (iPad 11″, iPad 13″, MacBook,
   iPhone, TV, Custom). Pixel sizes are in tooltips. While viewers are
   connected, a chip for each one (avatar plus device icon) makes a screen
   matching that viewer.
3. One click creates the screen and makes it the source. While live this
   follows the existing rule: switching holds viewers until Resume.
4. The stage shows the new, empty screen with a dismissable hint, "Move
   windows here." macOS's own green-button menu then offers
   "Move to iPad 11″ (Setbeam)". Dragging across the display edge also works.
5. The new screen stays in the switcher as a normal source tile. An eject
   button on hover removes it.

| Task | Now | Proposed | Steps |
| --- | --- | --- | --- |
| Share a picture shaped for an iPad | Install a third-party virtual display app, add a custom resolution, arrange it, then choose it in Setbeam | New screen → iPad 11″ | ~6 in two apps → 2 clicks |

## Presets

| Tile | Pixels (landscape) | Ratio | Mode |
| --- | --- | --- | --- |
| iPad 11″ | 2360 × 1640 | 1.44 | Retina (1180 × 820 pt) |
| iPad 13″ | 2752 × 2064 | 4:3 | Retina (1376 × 1032 pt) |
| MacBook | 3024 × 1964 | 1.54 | Retina (1512 × 982 pt) |
| iPhone | 2560 × 1180 | 19.5:9 | Retina (1280 × 590 pt) |
| TV | 1920 × 1080 | 16:9 | Standard |
| Custom | width × height | locked or free | Retina switch |

iPad 11″ covers iPad, iPad Air 11″ and iPad Pro 11″ within about 1%. iPad
mini (1.52) is closest to MacBook. Viewer chips use the size the viewer page
reports (`screen` size × `devicePixelRatio`), rounded to the nearest preset when
within 2%.

## How it works

- The screen is a virtual display made with `CGVirtualDisplay`, the same
  mechanism DeskPad and BetterDisplay use. This is **private API**: it works
  in Developer ID apps outside the App Store, but Apple can change it in any
  macOS release. If creation fails, the New screen tile is hidden and the
  rest of Setbeam is unaffected.
- The display then appears to ScreenCaptureKit like any other display, so it
  goes through the existing This Mac's screen capture with no new media path.
  Local preview, the floating preview and sharing still read the one feed.
- Each preset uses a fixed serial number so its display UUID stays stable,
  which keeps saved sources and the macOS arrangement working across launches.
- The display belongs to the Setbeam process. macOS removes it when Setbeam
  quits or crashes, and its windows return to the remaining displays. No helper
  process is needed.
- The viewer page already offers fullscreen. With a matching ratio,
  fullscreen on the iPad shows no bars.

## Alternative considered

A movable **frame** on an existing display, captured with ScreenCaptureKit's
public `sourceRect`. It needs no private API, but the operator has to keep
work inside an outline on their main screen, and the shared picture is lower
resolution. Keep it as a fallback if `CGVirtualDisplay` breaks.

## Open questions

- Should Setbeam recreate a remembered screen at launch, or only on request?
- Is a mirror mode needed (copying the main display onto the new screen)?
  macOS would letterbox or change the main display's resolution, which loses
  the benefit, so this proposal leaves it out.
- Should the iPad's own fullscreen be suggested on the viewer page when the
  ratio matches?

## Not tested

No physical iPad, iPhone, MacBook viewer or TV has played a New screen feed.
Encoding cost at 2752 × 2064 has not been measured. See [status](status.md) for
what was checked.
