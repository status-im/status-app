package app.status.mobile.ipc;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotEquals;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

public class LoginInterruptedMarkerTest {
    private static final int DYING_UI = 30472;
    private static final int NEW_UI = 30702;
    private static final int SERVICE = 30520;
    private static final long BOOT = 41L;

    private static final class MemoryStore implements LoginInterruptedMarker.Store {
        int pid;
        long at;
        long boot;
        long takenAt;

        @Override public void write(int writerPid, long bootId, long writtenAt) {
            pid = writerPid;
            boot = bootId;
            at = writtenAt;
            takenAt = 0;
        }
        @Override public int writerPid() { return pid; }
        @Override public long bootId() { return boot; }
        @Override public long writtenAt() { return at; }
        @Override public void clear() { pid = 0; boot = 0; at = 0; takenAt = 0; }
        @Override public void taken(long bootId, long writtenAt) {
            clear();
            boot = bootId;
            takenAt = writtenAt;
        }
        @Override public long takenMarkWrittenAt() { return takenAt; }
    }

    private final MemoryStore store = new MemoryStore();

    private int bootIdReads;

    private long readBootId() {
        bootIdReads++;
        return BOOT;
    }

    // The boot id costs a Settings read: only a mark another process wrote needs it
    @Test
    public void theBootIdIsReadOnlyForAnotherProcesssMark() {
        assertFalse(LoginInterruptedMarker.take(store, NEW_UI, this::readBootId, 11_000L));
        assertFalse(LoginInterruptedMarker.fresh(store, SERVICE, this::readBootId, 11_000L));
        assertEquals(0, bootIdReads);

        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);
        assertFalse(LoginInterruptedMarker.take(store, DYING_UI, this::readBootId, 10_020L));
        assertEquals(0, bootIdReads);

        assertTrue(LoginInterruptedMarker.take(store, NEW_UI, this::readBootId, 11_000L));
        assertEquals(1, bootIdReads);
    }

    @Test
    public void theRestartedUiTakesTheMark() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);

        assertTrue(LoginInterruptedMarker.take(store, NEW_UI, BOOT, 11_000L));
    }

    // Android first creates the restart activity in the old process, which then dies
    @Test
    public void theDyingUiNeverTakesTheMarkAndLeavesItForTheRestartedOne() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);

        assertFalse(LoginInterruptedMarker.take(store, DYING_UI, BOOT, 10_020L));
        assertTrue(LoginInterruptedMarker.take(store, NEW_UI, BOOT, 11_000L));
    }

    // The service process reads it without taking it: the restarted UI's skip-once decides
    @Test
    public void anotherProcessSeesAFreshMarkWithoutTakingIt() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);

        assertTrue(LoginInterruptedMarker.fresh(store, SERVICE, BOOT, 11_000L));
        assertTrue(LoginInterruptedMarker.take(store, NEW_UI, BOOT, 11_500L));
    }

    // The restarted UI may take the mark before a sticky-restarted service's boot login reads it
    @Test
    public void aMarkTheRestartedUiJustTookIsStillFreshForTheService() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);
        assertTrue(LoginInterruptedMarker.take(store, NEW_UI, BOOT, 11_000L));

        assertTrue(LoginInterruptedMarker.fresh(store, SERVICE, BOOT, 11_300L));
        assertFalse("still taken once", LoginInterruptedMarker.take(store, NEW_UI, BOOT, 11_500L));
    }

    // Taking the mark doesn't extend it: fresh until MAX_AGE_MS after the death
    @Test
    public void aTakenMarkIsFreshForTheAgeWindowAfterItsWrite() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);
        LoginInterruptedMarker.take(store, NEW_UI, BOOT, 11_000L);

        assertTrue(LoginInterruptedMarker.fresh(store, SERVICE, BOOT,
                10_000L + LoginInterruptedMarker.MAX_AGE_MS));
        assertFalse(LoginInterruptedMarker.fresh(store, SERVICE, BOOT,
                10_000L + LoginInterruptedMarker.MAX_AGE_MS + 1));
        assertFalse(LoginInterruptedMarker.fresh(store, SERVICE, BOOT, 9_999L));
    }

    @Test
    public void aMarkTakenInAnotherBootIsNotFresh() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);
        LoginInterruptedMarker.take(store, NEW_UI, BOOT, 11_000L);

        assertFalse(LoginInterruptedMarker.fresh(store, SERVICE, BOOT + 1, 11_300L));
    }

    @Test
    public void aStaleMarkTheUiDroppedIsNotFresh() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);
        assertFalse(LoginInterruptedMarker.take(store, NEW_UI, BOOT, 40_001L));

        assertFalse(LoginInterruptedMarker.fresh(store, SERVICE, BOOT, 40_002L));
    }

    @Test
    public void aStaleOrOwnMarkIsNotFresh() {
        assertFalse(LoginInterruptedMarker.fresh(store, SERVICE, BOOT, 11_000L));
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);

        assertFalse(LoginInterruptedMarker.fresh(store, DYING_UI, BOOT, 11_000L));
        assertFalse(LoginInterruptedMarker.fresh(store, SERVICE, BOOT,
                10_000L + LoginInterruptedMarker.MAX_AGE_MS + 1));
        assertFalse(LoginInterruptedMarker.fresh(store, SERVICE, BOOT, 9_000L));
    }

    @Test
    public void theMarkIsTakenOnce() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);
        LoginInterruptedMarker.take(store, NEW_UI, BOOT, 11_000L);

        assertFalse(LoginInterruptedMarker.take(store, NEW_UI, BOOT, 11_500L));
        assertFalse(LoginInterruptedMarker.take(store, 31000, BOOT, 12_000L));
    }

    @Test
    public void nothingToTakeWithoutAMark() {
        assertFalse(LoginInterruptedMarker.take(store, NEW_UI, BOOT, 11_000L));
    }

    @Test
    public void aMarkOlderThanThirtySecondsIsIgnored() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);

        assertFalse(LoginInterruptedMarker.take(store, NEW_UI, BOOT, 40_001L));
    }

    @Test
    public void aMarkThirtySecondsOldIsStillTaken() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);

        assertTrue(LoginInterruptedMarker.take(store, NEW_UI, BOOT, 40_000L));
    }

    // The clock counts from boot: a mark written before a phone restart reads as from the future
    @Test
    public void aMarkFromBeforeAPhoneRestartIsIgnored() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 900_000L);

        assertFalse(LoginInterruptedMarker.take(store, NEW_UI, BOOT, 5_000L));
        assertFalse(LoginInterruptedMarker.take(store, NEW_UI, BOOT, 5_001L));
    }

    // A phone restart within the age window: the boot id tells the boots apart
    @Test
    public void aMarkFromAnotherBootIsIgnoredEvenWhenItsAgeFits() {
        LoginInterruptedMarker.mark(store, DYING_UI, BOOT, 10_000L);

        assertFalse(LoginInterruptedMarker.fresh(store, SERVICE, BOOT + 1, 11_000L));
        assertFalse(LoginInterruptedMarker.take(store, NEW_UI, BOOT + 1, 11_000L));
    }

    @Test
    public void theBootIdIsTheBootCount() {
        assertEquals(41L, LoginInterruptedMarker.bootId(41, 1_700_000_000_000L, 5_000L));
    }

    // Without BOOT_COUNT: the boot time, rounded so the two clocks' read skew doesn't matter
    @Test
    public void withoutABootCountTheBootIdIsTheBootTime() {
        final long a = LoginInterruptedMarker.bootId(-1, 1_700_000_005_000L, 5_000L);
        final long b = LoginInterruptedMarker.bootId(-1, 1_700_000_065_003L, 65_000L);
        final long nextBoot = LoginInterruptedMarker.bootId(-1, 1_700_000_200_000L, 5_000L);

        assertEquals(a, b);
        assertNotEquals(a, nextBoot);
        assertTrue("never a boot count", a < 0);
    }

    // A wall-clock step between the write and the read moves the rounded boot time one step
    @Test
    public void withoutABootCountABootTimeOneStepOffIsTheSameBoot() {
        final long written = LoginInterruptedMarker.bootId(-1, 1_700_000_004_999L, 0L);
        final long read = LoginInterruptedMarker.bootId(-1, 1_700_000_005_000L + 8_000L, 0L);
        assertNotEquals(written, read);
        LoginInterruptedMarker.mark(store, DYING_UI, written, 10_000L);

        assertTrue(LoginInterruptedMarker.fresh(store, SERVICE, read, 11_000L));
        assertTrue(LoginInterruptedMarker.take(store, NEW_UI, read, 11_000L));
    }

    @Test
    public void withoutABootCountABootTimeTwoStepsOffIsAnotherBoot() {
        final long written = LoginInterruptedMarker.bootId(-1, 1_700_000_000_000L, 0L);
        LoginInterruptedMarker.mark(store, DYING_UI, written, 10_000L);

        assertFalse(LoginInterruptedMarker.fresh(store, SERVICE, written - 2, 11_000L));
        assertFalse(LoginInterruptedMarker.fresh(store, SERVICE, written + 2, 11_000L));
    }
}
