package app.status.mobile.ipc;

import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicLong;

/**
 * Restarts the UI process after the status-go service went away: the next service is a fresh
 * backend the UI knows nothing about (logged out, or logged in by itself through the boot
 * login). Now when the UI is visible, else once it is visible again (Android 10+ blocks
 * activity starts from the background).
 */
final class FrontendRestart {
    static final String LOST_WHILE_HIDDEN = "statusgo_service_restarted";
    // After this many restarts without a healthy session in between, a restart carries the
    // login-interrupted mark: the restarted UI logs in only when asked, so a service that dies on
    // every login can't restart the UI forever
    static final int QUICK_RESTARTS_CAP = 2;
    // Without a death this long after a successful messenger start: healthy, the count resets
    static final long HEALTHY_SESSION_MS = 10 * 60_000L;
    // Crash loops restart within seconds: a count older than this is not one
    static final long QUICK_RESTART_WINDOW_MS = 30 * 60_000L;

    /** The restarts since the last healthy session, kept across UI processes. */
    interface RestartCount {
        /** 0 when nothing is stored. */
        int count();
        long bootId();
        long writtenAt();
        void write(int count, long bootId, long writtenAt);
        void clear();
    }

    interface Platform {
        /** Persists "the service died during the login" for the restarted UI process. */
        void markLoginInterrupted();

        /** Drops that mark: the relaunch it went with did not start. */
        void clearLoginInterrupted();

        /**
         * Starts the launch activity in a new task and kills this process shortly after.
         * False when the start failed; the process is then kept.
         */
        boolean relaunch(String reason);

        RestartCount restartCount();

        /** Settings.Global.BOOT_COUNT */
        long currentBootId();

        /** Milliseconds since boot. */
        long elapsedRealtimeMs();
    }

    interface Starter {
        /** Starts the launch activity in a new task; false when it could not. */
        boolean start(String reason);
    }

    /** The relaunch: this process ends only when the launch activity started. */
    static boolean relaunch(Starter starter, Runnable endProcessSoon, String reason) {
        final boolean started;
        try {
            started = starter.start(reason);
        } catch (RuntimeException e) {
            return false;
        }
        if (started) endProcessSoon.run();
        return started;
    }

    private final ServiceDeathRecovery recovery;
    private final Platform platform;
    private final AtomicBoolean requested = new AtomicBoolean();
    // Our own unbind, or a death already counted: the next disconnect restarts nothing
    private final AtomicBoolean disconnectSuppressed = new AtomicBoolean();
    private volatile boolean uiVisible;
    private volatile boolean hasUiVisibilityHint;
    private volatile boolean everConnected;
    private volatile boolean lostWhileHidden;
    // The binding went away after the last connect
    private volatile boolean disconnectedSinceConnect;
    // When the messenger started in this session, -1 when not (any more)
    private final AtomicLong messengerStartedAt = new AtomicLong(-1);

    FrontendRestart(ServiceDeathRecovery recovery, Platform platform) {
        this.recovery = recovery;
        this.platform = platform;
    }

    boolean hasUiVisibilityHint() {
        return hasUiVisibilityHint;
    }

    boolean uiVisible() {
        return uiVisible;
    }

    /** True when the frontend restarts instead: the hint is not sent. */
    boolean uiVisibility(boolean visible) {
        uiVisible = visible;
        hasUiVisibilityHint = true;
        if (!visible || !lostWhileHidden) return false;
        lostWhileHidden = false;
        return now(LOST_WHILE_HIDDEN);
    }

    /** A service connected. True when the frontend restarts instead. */
    boolean connected() {
        everConnected = true;
        disconnectedSinceConnect = false;
        if (!lostWhileHidden || !hasUiVisibilityHint || !uiVisible) return false;
        lostWhileHidden = false;
        return now(LOST_WHILE_HIDDEN);
    }

    /** The next disconnect is ours or one a caller handles: it restarts nothing. */
    void suppressDisconnect() {
        disconnectSuppressed.set(true);
    }

    /**
     * A death under a call: its disconnect restarts nothing. False when that disconnect
     * already came, so a suppression would swallow the next service's.
     */
    boolean diedUnderCall() {
        if (disconnectedSinceConnect) return false;
        suppressDisconnect();
        return true;
    }

    /** Our unbind returned (its connection never calls back) or the window expired. */
    void disconnectSuppressionEnded() {
        disconnectSuppressed.set(false);
    }

    /** Our unbind returned. With nothing unbound, a death's suppression stays for its disconnect. */
    void unbindReturned(boolean unbound) {
        if (unbound) disconnectSuppressionEnded();
    }

    /** The binding went away (binder callback), suppressed or not. */
    void disconnected(String reason) {
        disconnectedSinceConnect = true;
        serviceGone(disconnectSuppressed.getAndSet(false), reason);
    }

    /** The binding went away (binder callback); {@code ownUnbind} counts and restarts nothing. */
    void serviceGone(boolean ownUnbind, String reason) {
        if (ownUnbind) return;
        recovery.serviceLost();
        if (!everConnected) return;
        restart(reason);
    }

    /** The service died under a call ServiceDeathRecovery doesn't run. */
    void serviceDied(String reason) {
        recovery.serviceLost();
        restart(reason);
    }

    /** No service answered though one was connected before. */
    void ifEverConnected(String reason) {
        if (everConnected) restart(reason);
    }

    /** The messenger start answered with a result: the session may become healthy. */
    void messengerStarted() {
        messengerStartedAt.set(platform.elapsedRealtimeMs());
    }

    /**
     * For every status-go call: the first one HEALTHY_SESSION_MS after the messenger start, with
     * no death since, resets the restart count. No timer: the uptime clock stops in deep sleep.
     */
    void sessionActivity() {
        final long startedAt = messengerStartedAt.get();
        if (!healthy(startedAt)) return;
        if (!messengerStartedAt.compareAndSet(startedAt, -1)) return;
        platform.restartCount().clear();
    }

    /**
     * Now, or once the UI is visible again. A session healthy when its service went away resets
     * the count first: in the background the UI makes no calls, so sessionActivity never ran.
     */
    void restart(String reason) {
        if (healthy(messengerStartedAt.getAndSet(-1))) platform.restartCount().clear();
        if (hasUiVisibilityHint && uiVisible) now(reason);
        else lostWhileHidden = true;
    }

    /** True when the relaunch started (or one already did). A failed one waits for the UI. */
    boolean now(String cause) {
        final String reason = recovery.restartReason(cause);
        if (!requested.compareAndSet(false, true)) return true;
        final RestartCount count = platform.restartCount();
        final long bootId = platform.currentBootId();
        final long at = platform.elapsedRealtimeMs();
        final int quick = quickRestarts(count, bootId, at);
        final boolean marked = ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN.equals(reason)
                || quick >= QUICK_RESTARTS_CAP;
        if (marked) platform.markLoginInterrupted();
        // Before the relaunch: the process ends soon after it
        count.write(quick + 1, bootId, at);
        if (platform.relaunch(reason)) return true;
        if (quick == 0) count.clear();
        else count.write(quick, bootId, at);
        if (marked) platform.clearLoginInterrupted();
        lostWhileHidden = true;
        requested.set(false);
        return false;
    }

    private boolean healthy(long messengerStartedAt) {
        return messengerStartedAt >= 0
                && platform.elapsedRealtimeMs() - messengerStartedAt >= HEALTHY_SESSION_MS;
    }

    // Counted in this boot and the crash-loop window only
    private static int quickRestarts(RestartCount count, long bootId, long now) {
        final int n = count.count();
        if (n <= 0 || count.bootId() != bootId || count.writtenAt() > now) return 0;
        if (now - count.writtenAt() >= QUICK_RESTART_WINDOW_MS) return 0;
        return n;
    }
}
