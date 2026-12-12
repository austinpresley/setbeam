# Linking live review to original files

Research for Setbeam, 2026-11-24. The question is which ambitious feature would change how crews use a Setbeam feed on set.

## Proposed feature

A viewer freezes the picture they see, circles a detail, and sends a note. Setbeam holds that frame and the marked area together. On the Mac, the operator can open the specific RAW or the corresponding frame in a camera original once Setbeam can establish the match. The operator can save these notes for post. The source files and their locations stay private to the operator.

The camera and display cases start with the same browser action. This is an extension of Setbeam's existing frame attachments and shared pointers. Today's chat clears at Stop, and the pointers describe the live picture even when viewers are at different frames. [Existing collaboration stories](../STORIES.md#s-008-point-together-with-named-viewer-cursors) · [Media flow](../architecture.md#media-flow)

## Verified workflows and products

| Product or workflow | Verified behavior | Implication for Setbeam |
| --- | --- | --- |
| Capture One Live and Live for Studio | Live shares a cloud collection for comments, ratings and color tags. Live for Studio shares collections on a local network with an iPad app. [Capture One Live](https://www.captureone.com/en/products/capture-one-live) · [Live for Studio](https://support.captureone.com/hc/en-us/articles/18120324362141-About-Live-for-Studio) | Start with the picture the client is already watching, including a display relayed by a transmitter. |
| QTAKE | Supports live monitoring and clip/frame-range notes and drawings. Matches imported RAW media to its own video assist clips, and offers hardware that preserves original clip filenames in SDI workflows. [QTAKE Sync](https://sync.qtake.app/) · [QTAKE workflow](https://qtakehd.com/wp-content/uploads/2023/10/QTAKEworkflow_brochure_2023c.pdf) | Frame-specific notes and original-file links have direct precedent. |
| Frame.io | Real-time logging can attach notes to eventual camera assets. The documented path matches synchronized timecodes sent by capture and logging devices. [Frame.io developer guide](https://developer.frame.io/camera-to-cloud/how-to-log-footage-in-real-time) | Start with the viewer's rendered picture, whose timing can differ from the recording. |
| Louper | Offers on-screen drawing in its rooms. Viewers can save a drawing to a specific timecode on an uploaded file. [Drawing on-screen](https://docs.louper.io/using-room/player-controls/drawing-on-screen) | Drawing on a live browser feed is already available. |
| Faini Made PIX | Local browser favorites export as a filename list for Capture One. [PIX workflow](https://www.fainimade.blog/2026/03/pix-share-images-without-cloud.html) | A local post handoff has precedent. PIX starts with the image files. |

DigiTech Lucien Sims describes combining a wireless client-monitor feed with Capture One Live for Studio so the art director can make selects on an iPad. That is one firsthand example of the two workflows running on the same set. VTR operator Ian Castañeda describes production teams wanting immediate playback and needing the correct scene and take. [Sims's setup](https://www.fainimade.blog/2024/11/a-few-of-your-favorite-things-for-2024.html) · [Castañeda's setup](https://pomfort.com/article/my-vtr-setup-ian-castaneda/)

## Feasibility and first test

- Capture the frame in the browser at the moment of the mark and keep it as evidence of what the viewer saw. WebRTC can expose an RTP timestamp on a frame callback. Test its availability and correlation to Setbeam's publisher across browsers and reconnects. A timestamp alone provides no original-file identity. [Video frame callback specification](https://wicg.github.io/video-rvfc/)
- Capture One documents AppleScript support. The installed dictionary exposes a selection change hook, the primary variant and its parent image path. Selection timing still needs to be correlated with the rendered picture. Source-side identity is one option where the DigiTech Mac can supply it. [Capture One automation](https://support.captureone.com/hc/en-us/articles/360002681418-Capture-One-Workflow-Automation-with-AppleScript)
- Where a transmitter carries only pixels, test matching the marked feed frame against previews from a folder the operator chooses. Image comparison can narrow candidates and image registration can align a mark to the original crop. Neither establishes how reliably the approach distinguishes consecutive captures. For cameras, try clip identity and source timecode where they survive transport. If the evidence is ambiguous, keep the marked reference and let the operator resolve it. [Apple Vision image comparison](https://developer.apple.com/documentation/vision/analyzing-image-similarity-with-feature-print) · [Atomos source timecode](https://support.atomos.com/hc/en-us/articles/6320605235855-Timecode)

The first test should use one real Capture One session through an existing wireless transmitter. Have two browsers at different delays mark images as the DigiTech flips through a near-identical burst. Include crop and zoom changes, an image absent from the chosen folder, and images that are indistinguishable in the feed. Score correct links, incorrect links and unresolved marks against separately recorded ground truth. Also check that the marks land on the right detail and that Hold and Stop block new viewer captures. The result determines whether pixels alone can solve enough cases or whether source-side metadata is required.
