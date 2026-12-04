package app.status.mobile.ipc;

/**
 * Carries "the status-go service died during the login" from the dying UI process to the
 * restarted one. Android first creates the restart activity in the old process, so the mark
 * holds the writer's pid and only another process takes it, once. Times are milliseconds since
 * boot, so the mark also holds its boot.
 */
public final class LoginInterruptedMarker {
    static final long MAX_AGE_MS = 30_000L;
    private static final long BOOT_TIME_ROUNDING_MS = 10_000L;

    public interface Store {
        void write(int writerPid, long bootId, long writtenAt);
        /** 0 when nothing is stored. */
        int writerPid();
        long bootId();
        long writtenAt();
        void clear();
        /** Clears the mark, keeping the boot and write time of the fresh mark taken. */
        void taken(long bootId, long writtenAt);
        /** The write time of the fresh mark taken; 0 when none since the last write or clear. */
        long takenMarkWrittenAt();
    }

    private LoginInterruptedMarker() {}

    /**
     * Settings.Global.BOOT_COUNT, or without it (-1) the boot time from the wall clock, rounded
     * so the skew between the two clock reads doesn't matter; negative, never a boot count.
     */
    public static long bootId(int bootCount, long wallNowMs, long elapsedRealtimeMs) {
        if (bootCount >= 0) return bootCount;
        final long bootTime = wallNowMs - elapsedRealtimeMs;
        return -1 - Math.round((double) bootTime / BOOT_TIME_ROUNDING_MS);
    }

    // A boot time read one rounding step off (a wall-clock step) is the same boot
    private static boolean sameBoot(long a, long b) {
        if (a >= 0 || b >= 0) return a == b;
        return Math.abs(a - b) <= 1;
    }

    public static void mark(Store store, int writerPid, long bootId, long now) {
        store.write(writerPid, bootId, now);
    }

    public static boolean take(Store store, int myPid, long bootId, long now) {
        return take(store, myPid, () -> bootId, now);
    }

    /** bootId is read only when another process wrote the mark. */
    public static boolean take(Store store, int myPid, java.util.function.LongSupplier bootId, long now) {
        final int writer = store.writerPid();
        if (writer == 0 || writer == myPid) return false;
        final boolean fresh = fresh(store, myPid, bootId, now);
        if (fresh) {
            store.taken(store.bootId(), store.writtenAt());
        } else {
            store.clear();
        }
        return fresh;
    }

    static boolean fresh(Store store, int myPid, long bootId, long now) {
        return fresh(store, myPid, () -> bootId, now);
    }

    /**
     * Whether another process wrote a mark, taken or not (the restarted UI may take it before
     * this read), less than MAX_AGE_MS ago; the mark stays. bootId is read only for such a mark.
     */
    static boolean fresh(Store store, int myPid, java.util.function.LongSupplier bootId, long now) {
        final int writer = store.writerPid();
        final long at;
        if (writer != 0) {
            if (writer == myPid) return false;
            at = store.writtenAt();
        } else {
            at = store.takenMarkWrittenAt();
            if (at == 0) return false;
        }
        if (!sameBoot(store.bootId(), bootId.getAsLong())) return false;
        final long age = now - at;
        return age >= 0 && age <= MAX_AGE_MS;
    }
}
