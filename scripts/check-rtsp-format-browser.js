// Same-tab WHEP regression driven by ExternalRTSPVideoToolboxTests.
const fs = require('node:fs');
const assert = require('node:assert/strict');
const [linkFile, recoveryFile, playwrightModule, chromePath] = process.argv.slice(2);
const {chromium} = require(playwrightModule || 'playwright-core');

async function measure(page) {
  return page.evaluate(async () => {
    const video = document.querySelector('video');
    const stream = video.srcObject;
    const track = stream?.getAudioTracks()[0];
    const peer = window.rtspTestPeers.find(pc => pc.getReceivers().some(receiver => receiver.track === track));
    if (!track || !peer || document.getElementById('state').textContent !== 'Live feed' || video.muted || video.paused) return null;
    const audio = async () => {
      const report = await peer.getStats(track);
      return [...report.values()].find(stat => stat.type === 'inbound-rtp' && stat.kind === 'audio');
    };
    const firstAudio = await audio();
    const canvas = document.createElement('canvas');
    canvas.width = video.videoWidth;
    canvas.height = video.videoHeight;
    const context = canvas.getContext('2d', {willReadFrequently: true});
    const luma = new Set();
    let id, frames = 0, firstTime, lastTime;
    const sample = (_, frame) => {
      firstTime ??= frame.mediaTime;
      lastTime = frame.mediaTime;
      frames++;
      context.drawImage(video, 0, 0);
      luma.add(context.getImageData(10, 3, 1, 1).data[0]);
      id = video.requestVideoFrameCallback(sample);
    };
    id = video.requestVideoFrameCallback(sample);
    await new Promise(resolve => setTimeout(resolve, 1100));
    video.cancelVideoFrameCallback(id);
    const lastAudio = await audio();
    if (video.srcObject !== stream || video.muted || video.paused ||
        document.getElementById('state').textContent !== 'Live feed') return null;
    return {frames, videoSeconds: lastTime - firstTime, pictureLevels: luma.size,
      audioSamples: lastAudio?.totalSamplesReceived - firstAudio?.totalSamplesReceived,
      audioEnergy: lastAudio?.totalAudioEnergy - firstAudio?.totalAudioEnergy};
  });
}

async function verifyPlayback(page) {
  for (let attempt = 0; attempt < 4; attempt++) {
    const observed = await measure(page);
    if (observed?.frames >= 8 && observed.videoSeconds >= 0.4 && observed.pictureLevels >= 4 &&
        observed.audioSamples >= 12_000 && observed.audioEnergy > 0) return observed;
    if (attempt === 3) throw new Error('Chrome playback did not advance: ' + JSON.stringify(observed));
    await new Promise(resolve => setTimeout(resolve, 150));
  }
}

(async () => {
  const link = fs.readFileSync(linkFile, 'utf8');
  assert.match(link, /^http:\/\/127\.0\.0\.1:\d+\/s\/[a-zA-Z0-9]+\/$/);
  const browser = await chromium.launch({
    executablePath: chromePath || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    headless: true,
    args: ['--mute-audio', '--disable-background-networking', '--disable-sync', '--no-first-run',
      '--no-proxy-server', '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost, EXCLUDE 127.0.0.1']
  });
  try {
    const page = await browser.newPage({viewport: {width: 900, height: 600}});
    const errors = [];
    let navigations = 0;
    page.on('framenavigated', frame => { if (frame === page.mainFrame()) navigations++; });
    page.on('pageerror', error => errors.push(error.message));
    await page.addInitScript(() => {
      window.rtspTestPeers = [];
      window.RTCPeerConnection = class extends RTCPeerConnection {
        constructor(...args) { super(...args); window.rtspTestPeers.push(this); }
      };
    });
    await page.goto(link);
    await page.waitForFunction(() => document.getElementById('state').textContent === 'Live feed' &&
      document.querySelector('video').readyState >= 2, null, {timeout: 12_000});
    await page.locator('#sound').click();
    await page.waitForFunction(() => !document.querySelector('video').muted);
    const before = await verifyPlayback(page);
    await page.evaluate(() => { window.streamBeforeFormatChange = document.querySelector('video').srcObject; });
    const lastBefore = Date.now();
    console.log(JSON.stringify({chrome: browser.version(), before}));

    const recoveryDeadline = Date.now() + 35_000;
    while (!fs.existsSync(recoveryFile)) {
      if (Date.now() > recoveryDeadline) throw new Error('The RTSP audience publisher did not report recovery');
      await new Promise(resolve => setTimeout(resolve, 100));
    }
    const publisherReady = Date.now();
    await page.waitForFunction(() => {
      const video = document.querySelector('video');
      return document.getElementById('state').textContent === 'Live feed' && !video.muted &&
        video.readyState >= 2 && video.srcObject && video.srcObject !== window.streamBeforeFormatChange;
    }, null, {timeout: 35_000});
    const after = await verifyPlayback(page);
    assert.ok(page.url() === link, 'Viewer URL changed');
    assert.equal(navigations, 1, 'Viewer document reloaded');
    assert.deepEqual(errors, []);
    const end = Date.now();
    console.log(JSON.stringify({after, navigations, msBetweenSamples: end - lastBefore,
      msAfterPublisherReady: end - publisherReady}));
  } finally {
    await browser.close();
  }
})().catch(error => {
  console.error(error.message.replace(/\/s\/[^/\s'"]+/g, '/s/<REDACTED>'));
  process.exitCode = 1;
});
