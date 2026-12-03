# Simpler v3 proposal, 2026-12-03

Status: Austin approved all six changes on 2026-12-03 ("implement everything")
and they are implemented on this branch. Open questions took the recommended
defaults: ⌃⌥H, the chat notice collapses to the lock after the first message,
and a frame-rate change applies at once. See [status](status.md).

Austin asked for another ease-of-use rethink with before/after mockups, minimal
text and clear icons. Simpler v2 removed whole steps from setup and inviting.
This round goes after what is left: work that still needs Setbeam in front,
text menus and forms that duplicate the picture-first screens, numbers the
operator should not have to read, and Apply or Save steps.

Mockups are in `design/mockups/simpler-v3/` (ignored by Git). Run
`source/export.sh` to render the after screens and crop the befores, then
`python3 -I source/build_gallery.py Setbeam-simpler-v3.html` and
`source/export_pairs.sh` to rebuild the gallery and pair PNGs. Befores 3, 4
and 5 are captures from the Simpler v2 QA run (`build/simpler-v2/deliver/`).
Befores 1, 2 and 6 have no current capture and are redrawn from
`MainView`, `MonitorSourcePopover` and `SourceDetailsView`, and are marked as
redrawn. All pictures are labelled sample media. No physical hardware is shown working.

## Direction

The operator should never have to leave the app they are working in, read a
number, or confirm a change that already shows on screen.

| # | Task | Now | Proposed | Steps |
| --- | --- | --- | --- | --- |
| 1 | Hold from another app | Switch to Setbeam, open LIVE, choose Hold. ⌘⇧H works only while Setbeam is in front | A global shortcut (⌃⌥H by default) holds and resumes from any app. The menu bar icon becomes the tally (red live, amber pause). Its menu puts Hold or Resume first. A HUD shows the pause or play symbol after the outgoing state is confirmed | 3 → 1 key |
| 2 | Switch source | Source button opens a text menu; Choose source opens the chooser; pick a tab, then a card | Source button opens the found sources as pictures, the current one checked and the last one marked with a clock. Category icons, the session name pencil and details sliders sit below. While live, a pause → play mark shows that switching holds viewers | 4 → 2 |
| 3 | LIVE menu | Hold, Stop, three tiles, 3/6/12 Mbps, a network chip | Hold, Stop, two tiles. Pointers holds its On my Mac and On display options as small icons. Quality is three bars with Mbps in the tooltip. The network row leaves; People already shows it | 9 labels → 4 |
| 4 | Chat on the Mac | Field, then camera, name menu and a Send text button, then a notice line | One row like the phone: capture, field with the open-lock icon, avatar for identity, arrow to send. The full notice shows while the chat is empty | 3 rows → 1 |
| 5 | Viewing network | Pop-up menu, Apply Viewing Network, two sentences, local address toggle | A list of networks with icons; the automatic choice is marked. Choosing one applies it, and asks first only while sharing. `setbeam.local` is one row with its switch. Explanations move behind ⓘ | pick + Apply → pick |
| 6 | Source settings | A sheet with three groups, five captions, Cancel and Save | A popover from the sliders button: name, frame rate as one row (1, 15, 30, match), and tiles for cursor ring, Remember (trash to forget) and sound. Changes apply as made | edit + Save → edit |

## Behavior changes needing approval

1. Register a global Hold/Resume shortcut with `RegisterEventHotKey`, which
   needs no Accessibility permission. It is editable in Settings and does
   nothing while not sharing. The HUD is a Setbeam window, so display and
   window capture already exclude it. It appears only after the outgoing
   Hold or Resume is confirmed, and shows progress while that is pending.
2. The menu bar icon reflects the sharing tally. Clicking it still opens the
   menu; Hold or Resume is the first item with the shortcut shown.
3. The source button opens the visual switcher in place of the text menu.
   Play Sample moves to the category row; Return to previous source becomes
   the clock-marked tile.
4. Pointer sub-options fold into the Pointers tile. Mbps labels move to
   tooltips and accessibility values. The LIVE menu loses its network row.
5. The Mac chat composer adopts the phone's one-row layout. The design
   standard currently asks for the encryption and lifetime notice to stay
   visible in one line. This proposal shows it in full while the chat is
   empty and as the open-lock icon (tooltip and VoiceOver label) after that.
6. Network choice applies on selection. While sharing it keeps today's
   confirmation, because changing it stops sharing and reconnects viewers.
7. Source settings apply immediately and the draft/Save model is removed. A
   different sound input keeps its confirmation, because it reconnects the
   source and puts viewers on Hold.

## Unchanged

- Hold sends the holding picture and silence; local monitoring continues
  through Hold and Stop.
- Changing source while sharing still holds viewers until the operator resumes.
- SAMPLE stays a word over sample media. Wireless tiles keep their tested or
  untested hardware marks from `hardware-tests.md`.
- Ask first admission and the join request card are unchanged.
- Every icon keeps an accessible name, tooltip and keyboard path.

## Open questions

- Is ⌃⌥H the right default shortcut, or should the first Go Live ask for one?
- Should the chat notice collapse to the icon after the first message, or stay a line?
- Should a frame-rate change while sharing apply at once or ask first like the sound input?
