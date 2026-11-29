package com.setbeam.receiver.core;

/** Attributes a successful buffer swap to the generation and surface that submitted the frame. */
public final class RenderedFrames {
    private static final long NS_PER_MS = 1_000_000L;
    private int generation;
    private long cutoffNs, lastNs, count;
    private boolean surface, notificationPending, notificationQueued;

    public synchronized void authorize(int value, long nowNs) {
        generation = value;
        reset(nowNs);
    }

    public synchronized void surface(boolean available, long nowNs) {
        surface = available;
        reset(nowNs);
    }

    private void reset(long nowNs) {
        cutoffNs = nowNs;
        lastNs = 0;
        count = 0;
        notificationPending = false;
    }

    /** Returns true when the render thread should queue a control-loop wakeup. */
    public synchronized boolean swapped(long submittedNs, long nowNs) {
        if (!surface || generation == 0 || submittedNs <= cutoffNs || submittedNs <= lastNs
                || submittedNs > nowNs || nowNs - submittedNs >= ReceiverController.FRESH_FRAME_MS * NS_PER_MS) return false;
        boolean firstFresh = !freshAt(nowNs);
        lastNs = submittedNs;
        count++;
        if (!firstFresh) return false;
        notificationPending = true;
        if (notificationQueued) return false;
        notificationQueued = true;
        return true;
    }

    /**
     * Called once per queued wakeup. A reset invalidates its evidence. If a new first swap
     * arrived while this wakeup was queued, it shares the same slot.
     */
    public synchronized int takeFreshSwap(long nowNs) {
        notificationQueued = false;
        int ready = notificationPending && freshAt(nowNs) ? generation : 0;
        notificationPending = false;
        return ready;
    }

    private boolean freshAt(long nowNs) {
        // Match the control loop's millisecond clock at the freshness boundary.
        long lastMs = lastNs / NS_PER_MS;
        return lastMs > 0 && nowNs / NS_PER_MS - lastMs < ReceiverController.FRESH_FRAME_MS;
    }

    public synchronized long lastFrameAt(int value) { return value == generation ? lastNs / NS_PER_MS : 0; }
    public synchronized long count(int value) { return value == generation ? count : 0; }
}
