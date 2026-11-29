package com.setbeam.receiver.core;

import java.util.function.Consumer;

import org.junit.Test;

import static com.setbeam.receiver.core.ReceiverController.Phase.CONNECTING;
import static com.setbeam.receiver.core.ReceiverController.Phase.LIVE;
import static com.setbeam.receiver.core.ReceiverController.Phase.PAUSED;
import static com.setbeam.receiver.core.ReceiverController.Phase.STALLED;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

/** Exercises the real controller and swap clock without EGL, network I/O or wall time. */
public class FirstSwapControlTest {
    private static final class Fixture implements ReceiverController.Player {
        final ReceiverControllerTest.FakeLoop loop = new ReceiverControllerTest.FakeLoop();
        final ReceiverControllerTest.FakeMac mac = new ReceiverControllerTest.FakeMac();
        final RenderedFrames frames = new RenderedFrames();
        final ReceiverController controller;
        ReceiverController.View view;
        long liveAt, playingAt;
        int generation, wakeups;

        Fixture() throws Exception {
            mac.clock = loop;
            controller = new ReceiverController(loop, task -> {
                boolean wasPlaying = mac.reportedPlaying;
                task.run();
                if (!wasPlaying && mac.reportedPlaying) playingAt = loop.now();
            }, mac, new AccessStore(new AccessStoreTest.MemoryValues(), new AccessStoreTest.ReverseBox()), this, next -> {
                if (next.phase == LIVE && (view == null || view.phase != LIVE)) liveAt = loop.now();
                view = next;
            });
            frames.surface(true, nowNs());
            controller.start(HostConfig.parse("setbeam.local", "Stage TV"));
            loop.advance(1000);
            mac.decide("admitted");
            loop.advance(3000);
            assertEquals(CONNECTING, view.phase);
            assertTrue(generation > 0);
            assertFalse(mac.reportedPlaying);
        }

        long nowNs() { return loop.now() * 1_000_000L; }

        @Override public void play(int value, Gateway.Playback playback) {
            generation = value;
            frames.authorize(value, nowNs());
        }

        @Override public void stop() {
            generation = 0;
            frames.authorize(0, nowNs());
        }

        @Override public long lastFrameAt(int value) { return frames.lastFrameAt(value); }

        void swap(boolean notify) {
            if (frames.swapped(nowNs(), nowNs()) && notify) {
                wakeups++;
                loop.post(() -> controller.playerRendered(frames.takeFreshSwap(nowNs())));
            }
        }

        void startPicture() {
            loop.advance(1);
            swap(true);
            loop.advance(0);
            assertEquals(LIVE, view.phase);
        }
    }

    @Test public void firstSwapReconcilesBeforeTheNextTick() throws Exception {
        compareFirstSwaps("admission", CONNECTING, f -> {});
    }

    @Test public void firstSwapAfterSurfaceResetReconcilesBeforeTheNextTick() throws Exception {
        compareFirstSwaps("surface reset", STALLED, f -> {
            f.startPicture();
            f.frames.surface(false, f.nowNs());
            f.frames.surface(true, f.nowNs());
            f.loop.advance(ReceiverController.TICK_MS - 1);
        });
    }

    @Test public void firstSwapAfterStaleReconcilesBeforeTheNextTick() throws Exception {
        compareFirstSwaps("stale gap", STALLED, f -> {
            f.startPicture();
            f.loop.advance(ReceiverController.FRESH_FRAME_MS + ReceiverController.TICK_MS - 1);
        });
    }

    private void compareFirstSwaps(String scenario, ReceiverController.Phase covered, Consumer<Fixture> prepare) throws Exception {
        compareFirstSwaps(scenario, covered, prepare, false);
        compareFirstSwaps(scenario, covered, prepare, true);
    }

    private void compareFirstSwaps(String scenario, ReceiverController.Phase covered,
                                   Consumer<Fixture> prepare, boolean notify) throws Exception {
        for (long offset : new long[]{1, 125, 249}) {
            Fixture f = new Fixture();
            prepare.accept(f);
            assertEquals(covered, f.view.phase);
            assertFalse(f.mac.reportedPlaying);
            f.loop.advance(offset);
            long swappedAt = f.loop.now();
            f.swap(notify);
            f.loop.advance(0);
            if (!notify) {
                assertEquals(covered, f.view.phase);
                assertFalse(f.mac.reportedPlaying);
                f.loop.advance(ReceiverController.TICK_MS - offset);
            }
            assertEquals(LIVE, f.view.phase);
            assertTrue(f.mac.reportedPlaying);
            assertEquals(f.mac.revision, f.mac.reportedRevision);
            long wait = notify ? 0 : ReceiverController.TICK_MS - offset;
            assertEquals(wait, f.liveAt - swappedAt);
            assertEquals(wait, f.playingAt - swappedAt);
            System.out.printf("%s, %s +%d ms: Live +%d ms, playing +%d ms%n",
                    scenario, notify ? "swap wakeup" : "poll-only", offset,
                    f.liveAt - swappedAt, f.playingAt - swappedAt);
        }
    }

    @Test public void sparsePlaybackStaysLiveAndRecoversFromStaleBetweenTicks() throws Exception {
        Fixture f = new Fixture();
        f.loop.advance(1);
        for (int i = 0; i < 5; i++) {
            f.swap(true);
            f.loop.advance(i == 4 ? 0 : 1000);
            assertEquals(LIVE, f.view.phase);
        }
        assertEquals("1 fps is fresh and sends only the first wakeup", 1, f.wakeups);
        f.loop.advance(2249);
        assertEquals(STALLED, f.view.phase);
        assertFalse(f.mac.reportedPlaying);
        int generation = f.generation;
        f.loop.advance(1);
        f.swap(true);
        assertEquals(STALLED, f.view.phase);
        f.loop.advance(0);
        assertEquals(LIVE, f.view.phase);
        assertTrue(f.mac.reportedPlaying);
        assertEquals(f.loop.now(), f.playingAt);
        assertEquals(generation, f.generation);
        assertEquals(2, f.wakeups);
    }

    @Test public void aSurfaceResetBeforeDeliveryInvalidatesTheQueuedSwap() throws Exception {
        Fixture f = new Fixture();
        f.loop.advance(1);
        f.swap(true);
        f.frames.surface(false, f.nowNs());
        f.frames.surface(true, f.nowNs());
        f.loop.advance(0);
        assertEquals(CONNECTING, f.view.phase);
        assertFalse(f.mac.reportedPlaying);
        f.loop.advance(1);
        f.swap(true);
        f.loop.advance(0);
        assertEquals(LIVE, f.view.phase);
        assertTrue(f.mac.reportedPlaying);
    }

    @Test public void queuedSwapCannotReopenThePictureAfterStop() throws Exception {
        Fixture f = new Fixture();
        f.loop.advance(1);
        f.loop.post(f.controller::stop);
        f.swap(true);
        f.loop.advance(0);
        assertEquals(PAUSED, f.view.phase);
        assertFalse(f.mac.reportedPlaying);
        assertEquals(0, f.generation);
    }
}
