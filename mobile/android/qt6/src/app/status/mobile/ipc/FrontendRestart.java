package app.status.mobile.ipc;

import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Restarts the UI process after the status-go service went away: the next service is a fresh
 * backend the UI knows nothing about. Now when the UI is visible, else once it is visible again
 * (Android 10+ blocks activity starts from the background).
 */
final class FrontendRestart {
    static final String LOST_WHILE_HIDDEN = "statusgo_service_restarted";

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

    /** Now, or once the UI is visible again. */
    void restart(String reason) {
        if (hasUiVisibilityHint && uiVisible) now(reason);
        else lostWhileHidden = true;
    }

    /** True when the relaunch started (or one already did). A failed one waits for the UI. */
    boolean now(String cause) {
        final String reason = recovery.restartReason(cause);
        if (!requested.compareAndSet(false, true)) return true;
        final boolean marked = ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN.equals(reason);
        if (marked) platform.markLoginInterrupted();
        if (platform.relaunch(reason)) return true;
        if (marked) platform.clearLoginInterrupted();
        lostWhileHidden = true;
        requested.set(false);
        return false;
    }
}
