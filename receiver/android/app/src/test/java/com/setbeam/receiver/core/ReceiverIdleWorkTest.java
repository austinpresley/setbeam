package com.setbeam.receiver.core;

import static org.junit.Assert.*;

import com.setbeam.receiver.core.ReceiverControllerTest.FakeLoop;
import com.setbeam.receiver.core.ReceiverControllerTest.FakeMac;
import com.setbeam.receiver.core.ReceiverControllerTest.FakePlayer;

import java.util.Set;

import org.junit.Before;
import org.junit.Test;

/** One simulated hour per steady state, using the same clock and Mac as the recovery tests. */
public class ReceiverIdleWorkTest {
    private static final long HOUR_MS = 3_600_000;
    private final FakeLoop loop = new FakeLoop();
    private final AccessStoreTest.MemoryValues values = new AccessStoreTest.MemoryValues();
    private final AccessStoreTest.ReverseBox box = new AccessStoreTest.ReverseBox();
    private FakeMac mac;
    private ReceiverController controller;
    private AccessStore store;
    private ReceiverController.View view;
    private int views, extrasUpdates, writes, seals, opens;
    private boolean failPendingWrite, failSeal;

    @Before public void setUp() throws Exception {
        mac = new FakeMac();
        mac.clock = loop;
        store = new AccessStore(new AccessStore.KeyValue() {
            @Override public String get(String key) { return values.get(key); }
            @Override public boolean put(String key, String value) {
                writes++;
                return !(failPendingWrite && value.startsWith("v2|PENDING|")) && values.put(key, value);
            }
            @Override public boolean remove(String key) { return values.remove(key); }
            @Override public Set<String> keys() { return values.keys(); }
        }, new AccessStore.SecretBox() {
            @Override public String seal(String plain) throws Exception {
                seals++;
                if (failSeal) throw new Exception("keystore unavailable");
                return box.seal(plain);
            }
            @Override public String open(String sealed) {
                opens++;
                return box.open(sealed);
            }
        });
        controller = new ReceiverController(loop, Runnable::run, mac, store, new FakePlayer(loop),
                next -> { view = next; views++; });
        controller.setExtras(new SessionExtras(loop, Runnable::run, mac, snapshot -> extrasUpdates++));
    }

    @Test public void pendingHourSkipsRepeatedStorageWorkButKeepsTheRequestAlive() throws Exception {
        startPending();
        int joins = mac.joins, polls = mac.statePolls;
        loop.advance(HOUR_MS);
        report("pending", mac.joins - joins, mac.statePolls - polls, 0);
        assertEquals(1, mac.asks);
        assertEquals(1800, mac.joins - joins);
        assertEquals(2400, mac.statePolls - polls);
        assertEquals(ReceiverController.Phase.WAITING, view.phase);
        assertEquals(0, writes);
        assertEquals(0, seals);
        assertEquals(0, opens);
    }

    @Test public void admittedHourUsesOnlyTheControllerTimer() throws Exception {
        startPending();
        mac.decide("admitted");
        loop.advance(4000);
        assertEquals(ReceiverController.Phase.LIVE, view.phase);
        int beats = mac.heartbeats, polls = mac.statePolls, chats = mac.chatFetches;
        resetWorkCounts();
        loop.advance(HOUR_MS);
        report("admitted", 0, mac.statePolls - polls, mac.heartbeats - beats);
        assertEquals(ReceiverController.Phase.LIVE, view.phase);
        assertEquals(chats, mac.chatFetches);
        assertEquals(1200, mac.heartbeats - beats);
        assertEquals(2400, mac.statePolls - polls);
        assertEquals(14_400, loop.quarterSecondPosts);
    }

    @Test public void pendingPollRetriesAFailedCommitThenStopsWriting() throws Exception {
        failPendingWrite = true;
        startPending();
        assertEquals(AccessStore.Admission.NONE, saved().admission);

        failPendingWrite = false;
        loop.advance(2000);
        assertEquals(AccessStore.Admission.PENDING, saved().admission);
        assertEquals(mac.passFor("pending"), saved().pass);
        assertEquals(1, writes);
        loop.advance(4000);
        assertEquals(1, writes);
        assertEquals(1, mac.asks);
    }

    @Test public void pendingPollRetriesAnUnsealedPassThenStopsWriting() throws Exception {
        failSeal = true;
        startPending();
        assertTrue(saved().passUnreadable);

        failSeal = false;
        loop.advance(2000);
        assertEquals(mac.passFor("pending"), saved().pass);
        assertEquals(1, writes);
        loop.advance(4000);
        assertEquals(1, writes);
        assertEquals(1, mac.asks);
    }

    @Test public void pendingPollRepairsAnEvictedRecord() throws Exception {
        startPending();
        assertTrue(values.remove(AccessStore.PREFIX + controller.pathForTest().key));
        loop.advance(2000);
        assertEquals(mac.passFor("pending"), saved().pass);
        assertEquals(1, saved().asks);
        assertEquals(1, writes);
        loop.advance(4000);
        assertEquals(1, writes);
    }

    private void startPending() throws Exception {
        controller.start(HostConfig.parse("setbeam.local", "Stage TV"));
        loop.advance(1000);
        assertEquals(ReceiverController.Phase.WAITING, view.phase);
        resetWorkCounts();
    }

    private AccessStore.Record saved() { return store.load(controller.pathForTest().key); }

    private void resetWorkCounts() {
        loop.quarterSecondPosts = 0;
        views = extrasUpdates = writes = seals = opens = 0;
    }

    private void report(String phase, int joins, int polls, int beats) {
        System.out.printf("%s hour: 250ms posts=%d views=%d extras=%d puts=%d seals=%d opens=%d joins=%d polls=%d heartbeats=%d%n",
                phase, loop.quarterSecondPosts, views, extrasUpdates, writes, seals, opens, joins, polls, beats);
    }
}
