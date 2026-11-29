package com.setbeam.receiver.core;

import org.junit.Test;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

public class RenderedFramesTest {
    private static long ns(long ms) { return ms * 1_000_000L; }

    @Test public void onlyFreshSwapsOnTheAuthorizedSurfaceCount() {
        RenderedFrames frames = new RenderedFrames();
        frames.authorize(1, ns(10));
        frames.swapped(ns(11), ns(12));
        assertEquals(0, frames.lastFrameAt(1));
        frames.surface(true, ns(20));
        frames.swapped(ns(11), ns(21));
        assertEquals(0, frames.count(1));
        frames.swapped(ns(23), ns(24));
        assertEquals(23, frames.lastFrameAt(1));
        assertEquals(1, frames.count(1));

        frames.authorize(2, ns(30));
        frames.swapped(ns(29), ns(31));
        frames.swapped(ns(32), ns(32 + ReceiverController.FRESH_FRAME_MS));
        assertEquals(0, frames.count(2));
        assertEquals(0, frames.lastFrameAt(1));
        frames.swapped(ns(2400), ns(2402));
        assertEquals(2400, frames.lastFrameAt(2));

        frames.surface(false, ns(2410));
        assertEquals(0, frames.lastFrameAt(2));
        frames.surface(true, ns(2420));
        frames.swapped(ns(2411), ns(2421));
        assertEquals(0, frames.lastFrameAt(2));
    }

    @Test public void oneWakeupCoversSuccessiveResetsUntilTheLoopConsumesIt() {
        RenderedFrames frames = new RenderedFrames();
        frames.surface(true, ns(1));
        frames.authorize(1, ns(2));
        assertTrue(frames.swapped(ns(3), ns(4)));
        assertFalse(frames.swapped(ns(5), ns(6)));
        for (int generation = 2; generation <= 50; generation++) {
            long reset = 10L * generation;
            frames.surface(false, ns(reset - 1));
            frames.surface(true, ns(reset));
            frames.authorize(generation, ns(reset + 1));
            assertFalse(frames.swapped(ns(reset), ns(reset + 2)));
            assertFalse(frames.swapped(ns(reset + 3), ns(reset + 4)));
        }
        assertEquals(50, frames.takeFreshSwap(ns(505)));
        assertEquals(0, frames.takeFreshSwap(ns(505)));
        assertEquals(1, frames.count(50));
    }

    @Test public void rejectedOrExpiredSwapsCannotSignalAndAStaleGapRearms() {
        RenderedFrames frames = new RenderedFrames();
        frames.surface(true, ns(1));
        frames.authorize(1, ns(2));
        assertFalse(frames.swapped(ns(4), ns(3)));
        assertFalse(frames.swapped(ns(3), ns(2003)));
        assertTrue(frames.swapped(ns(10) + 999_999L, ns(11)));
        assertFalse(frames.swapped(ns(4), ns(12)));
        assertEquals(0, frames.takeFreshSwap(ns(2010)));
        assertTrue(frames.swapped(ns(2010), ns(2010)));
        assertEquals(1, frames.takeFreshSwap(ns(2010)));
        assertFalse(frames.swapped(ns(3010), ns(3011)));
        assertTrue(frames.swapped(ns(5010), ns(5010)));
        assertEquals(1, frames.takeFreshSwap(ns(5010)));
    }
}
