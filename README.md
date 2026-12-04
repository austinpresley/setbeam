<div align="center">
  <img src="Assets/readme/icon.png" width="128" alt="Setbeam app icon">
  <h1>Setbeam</h1>
  <p><strong>Monitor on your Mac. Share with the set.</strong></p>
  <a href="https://github.com/austinpresley/setbeam/releases/download/v0.3.3-build45/Setbeam-0.3.3-build45.dmg"><img src="Assets/readme/download.png" width="200" alt="Download Setbeam for Mac"></a>
  <p><sub>Free · macOS 14+ · Apple Silicon · Prerelease 0.3.3 (45)</sub></p>
</div>

<p><img src="Assets/readme/hero.png" width="100%" alt="Setbeam on a Mac monitoring a labeled sample feed while live, with a phone watching the same feed in its browser."></p>

<p><img src="Assets/readme/sources.png" width="100%" alt="Any source: your screen, one window, a camera, a wireless transmitter, or a network stream."></p>

<p><img src="Assets/readme/watch.png" width="100%" alt="Watch in any browser: a laptop and a phone watching the sample feed, with chat on the phone."></p>

<p><img src="Assets/readme/hold.png" width="100%" alt="Hold in one click: the LIVE menu's Hold button, and a phone viewer showing On hold."></p>

<p><img src="Assets/readme/steps.png" width="100%" alt="1. Install. 2. Pick a source. 3. Go Live."></p>

<p align="center"><sub>New in the source build. The download above is build 45.</sub></p>

<p><img src="Assets/readme/menu-bar.png" width="100%" alt="Right in the menu bar. Click the Setbeam icon to see the local picture, admit viewers, and hold or resume sharing."></p>

<p><img src="Assets/readme/new-screen.png" width="100%" alt="Create a screen. Choose New screen in the source picker, then pick a device preset or enter a custom size."></p>

<p align="center">
  <a href="docs/getting-started.md">Setup guide</a> &nbsp;·&nbsp;
  <a href="docs/releases/0.3.3-build45.md">What's new</a> &nbsp;·&nbsp;
  <a href="docs/hardware-tests.md">Tested hardware</a> &nbsp;·&nbsp;
  <a href="receiver/README.md">TV receiver</a>
</p>

<details>
<summary>Build from source</summary>

Install the [build prerequisites](docs/getting-started.md#build-from-source), then:

```sh
scripts/build-runtime.sh
scripts/check.sh
scripts/build-app.sh
open build/Setbeam.app
```

</details>

---

<p align="center"><sub>
Pictures show labeled sample media. Viewers join over your local network.<br>
Built on <a href="https://github.com/titleunknown/holly-share">Holly Share</a> by Faini Made (<a href="docs/upstream/README.md">original launcher</a>) · <a href="LICENSE">MIT license</a> · <a href="THIRD_PARTY_NOTICES.md">Third-party notices</a>
</sub></p>
