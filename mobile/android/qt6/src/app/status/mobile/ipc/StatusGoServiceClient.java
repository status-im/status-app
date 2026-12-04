package app.status.mobile.ipc;

import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.ServiceConnection;
import android.content.SharedPreferences;
import android.os.Handler;
import android.os.Build;
import android.os.IBinder;
import android.os.Looper;
import android.os.Process;
import android.os.RemoteException;
import android.os.SystemClock;
import android.os.TransactionTooLargeException;
import android.system.ErrnoException;
import android.util.Log;

import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.nio.ByteBuffer;

import app.status.mobile.StatusGoStub;

/** UI-process Binder client for {@link StatusGoService}. */
public final class StatusGoServiceClient {
    private static final String TAG = "StatusGoServiceClient";
    private static final long CONNECT_TIMEOUT_MS = 8000;
    private static final int LARGE_SIGNAL_WARN_BYTES = 256 * 1024;
    private static final long RESTART_KILL_DELAY_MS = 250L;
    private static final long DISCONNECT_SUPPRESSION_WINDOW_MS = 1000L;
    private static final String FRONTEND_RESTARTS_PREFS = "status_frontend_restarts";
    private static final String FRONTEND_RESTARTS_COUNT = "count";
    private static final String FRONTEND_RESTARTS_BOOT = "boot_id";
    private static final String FRONTEND_RESTARTS_AT = "written_at";

    private static final String LOGIN_INTERRUPTED_PREFS = "status_login_interrupted";
    private static final String LOGIN_INTERRUPTED_PID = "writer_pid";
    private static final String LOGIN_INTERRUPTED_AT = "written_at";
    private static final String LOGIN_INTERRUPTED_BOOT = "boot_id";
    private static final String LOGIN_INTERRUPTED_TAKEN = "taken_written_at";

    private static volatile StatusGoServiceClient sInstance;
    private static final Handler MAIN_HANDLER = new Handler(Looper.getMainLooper());

    /** Fire-and-forget background thread (dies when work finishes); avoids a long-lived executor. */
    private static void runUiVisibilityAsync(Runnable r) {
        new Thread(() -> {
            Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND);
            r.run();
        }, "StatusGo-UiVisibility").start();
    }

    public static StatusGoServiceClient get() {
        if (sInstance == null) {
            synchronized (StatusGoServiceClient.class) {
                if (sInstance == null) sInstance = new StatusGoServiceClient();
            }
        }
        return sInstance;
    }

    private final Object lock = new Object();
    private IStatusGoService service;
    private CountDownLatch connectedLatch;
    private boolean bindingInProgress = false;
    private boolean bound = false;
    private final ServiceDeathRecovery deathRecovery = new ServiceDeathRecovery();
    // Also holds the last UI visibility hint, replayed on (re)connect
    private final FrontendRestart frontendRestart =
            new FrontendRestart(deathRecovery, new AndroidRestartPlatform());

    private final IStatusGoSignalListener signalListener = new IStatusGoSignalListener.Stub() {
        @Override
        public void onSignal(byte[] utf8) {
            if (utf8 == null) return;
            deathRecovery.signalReceived(ByteBuffer.wrap(utf8));
            // Forward into the native stub callback (SetSignalEventCallback).
            StatusGoStub.nativeDeliverSignal(utf8);
        }

        @Override
        public void onSignalShm(IpcPayload signalPayload) {
            if (signalPayload == null) {
                Log.w(TAG, "onSignalShm: null payload");
                return;
            }

            try (IpcPayload payload = signalPayload) {
                final ByteBuffer utf8 = payload.buffer();
                deathRecovery.signalReceived(utf8);
                if (utf8.remaining() >= LARGE_SIGNAL_WARN_BYTES) {
                    Log.w(TAG, "received large status-go signal type=" + SignalEnvelope.typeOf(utf8)
                            + " sizeBytes=" + utf8.remaining());
                }
                StatusGoStub.nativeDeliverSignalDirect(utf8, utf8.remaining());
            } catch (ErrnoException e) {
                Log.w(TAG, "onSignalShm: shared memory read failed", e);
            }
        }
    };

    private final ServiceConnection conn = new ServiceConnection() {
        @Override
        public void onServiceConnected(ComponentName name, IBinder binder) {
            synchronized (lock) {
                service = IStatusGoService.Stub.asInterface(binder);
                bindingInProgress = false;
                bound = true;
                try {
                    service.registerSignalListener(signalListener);
                } catch (RemoteException e) {
                    Log.w(TAG, "onServiceConnected: registerSignalListener failed", e);
                }
                if (connectedLatch != null) connectedLatch.countDown();
            }
            if (frontendRestart.connected()) return;
            // Replay UI visibility on a background thread — the Binder call
            // reaches nativeCall("AppStateChange") which can block for seconds
            // if the Go runtime's memory was paged out (major faults).
            if (frontendRestart.hasUiVisibilityHint()) {
                final IStatusGoService s;
                synchronized (lock) {
                    s = service;
                }
                if (s != null) {
                    runUiVisibilityAsync(() -> {
                        try {
                            s.setUiVisible(frontendRestart.uiVisible());
                        } catch (RemoteException e) {
                            Log.w(TAG, "onServiceConnected: setUiVisible replay failed", e);
                        }
                    });
                }
            }
        }

        @Override
        public void onServiceDisconnected(ComponentName name) {
            synchronized (lock) {
                service = null;
                connectedLatch = null;
                bindingInProgress = false;
                bound = false;
            }
            frontendRestart.disconnected("statusgo_service_disconnected");
        }

        @Override
        public void onBindingDied(ComponentName name) {
            synchronized (lock) {
                service = null;
                connectedLatch = null;
                bindingInProgress = false;
                bound = false;
            }
            frontendRestart.disconnected("statusgo_binding_died");
        }

        @Override
        public void onNullBinding(ComponentName name) {
            synchronized (lock) {
                service = null;
                connectedLatch = null;
                bindingInProgress = false;
                bound = false;
            }
        }
    };

    private StatusGoServiceClient() {}

    /** True once, in the UI process a frontend restart for a login the service died under started. */
    public static boolean takeLoginInterrupted(Context context) {
        return LoginInterruptedMarker.take(loginInterruptedStore(context),
                Process.myPid(), () -> bootId(context), SystemClock.elapsedRealtime());
    }

    /**
     * For the service process: a fresh mark another process wrote, left for the UI to take, or
     * one the restarted UI took less than LoginInterruptedMarker.MAX_AGE_MS ago.
     */
    public static boolean loginInterruptedFresh(Context context) {
        return LoginInterruptedMarker.fresh(loginInterruptedStore(context), Process.myPid(),
                () -> bootId(context), SystemClock.elapsedRealtime());
    }

    private static long bootId(Context context) {
        return android.provider.Settings.Global.getInt(
                context.getApplicationContext().getContentResolver(),
                android.provider.Settings.Global.BOOT_COUNT, 0);
    }

    // Written by the dying UI process, read by the next one: commit() and a multi-process read
    @SuppressWarnings("deprecation")
    private static LoginInterruptedMarker.Store loginInterruptedStore(Context context) {
        final SharedPreferences prefs = context.getApplicationContext()
                .getSharedPreferences(LOGIN_INTERRUPTED_PREFS, Context.MODE_MULTI_PROCESS);
        return new LoginInterruptedMarker.Store() {
            @Override public void write(int writerPid, long bootId, long writtenAt) {
                prefs.edit().putInt(LOGIN_INTERRUPTED_PID, writerPid)
                        .putLong(LOGIN_INTERRUPTED_BOOT, bootId)
                        .putLong(LOGIN_INTERRUPTED_AT, writtenAt)
                        .remove(LOGIN_INTERRUPTED_TAKEN).commit();
            }
            @Override public int writerPid() { return prefs.getInt(LOGIN_INTERRUPTED_PID, 0); }
            @Override public long bootId() { return prefs.getLong(LOGIN_INTERRUPTED_BOOT, 0L); }
            @Override public long writtenAt() { return prefs.getLong(LOGIN_INTERRUPTED_AT, 0L); }
            @Override public void clear() { prefs.edit().clear().commit(); }
            @Override public void taken(long bootId, long writtenAt) {
                prefs.edit().clear().putLong(LOGIN_INTERRUPTED_BOOT, bootId)
                        .putLong(LOGIN_INTERRUPTED_TAKEN, writtenAt).commit();
            }
            @Override public long takenMarkWrittenAt() {
                return prefs.getLong(LOGIN_INTERRUPTED_TAKEN, 0L);
            }
        };
    }

    // Written by the dying UI process, read by the next one: commit() and a multi-process read
    @SuppressWarnings("deprecation")
    private static FrontendRestart.RestartCount restartCountStore(Context context) {
        final SharedPreferences prefs = context.getApplicationContext()
                .getSharedPreferences(FRONTEND_RESTARTS_PREFS, Context.MODE_MULTI_PROCESS);
        return new FrontendRestart.RestartCount() {
            @Override public int count() { return prefs.getInt(FRONTEND_RESTARTS_COUNT, 0); }
            @Override public long bootId() { return prefs.getLong(FRONTEND_RESTARTS_BOOT, 0L); }
            @Override public long writtenAt() { return prefs.getLong(FRONTEND_RESTARTS_AT, 0L); }
            @Override public void write(int count, long bootId, long writtenAt) {
                prefs.edit().putInt(FRONTEND_RESTARTS_COUNT, count)
                        .putLong(FRONTEND_RESTARTS_BOOT, bootId)
                        .putLong(FRONTEND_RESTARTS_AT, writtenAt).commit();
            }
            @Override public void clear() { prefs.edit().clear().commit(); }
        };
    }

    // Without a context nothing is counted
    private static final FrontendRestart.RestartCount NO_RESTART_COUNT =
            new FrontendRestart.RestartCount() {
                @Override public int count() { return 0; }
                @Override public long bootId() { return 0L; }
                @Override public long writtenAt() { return 0L; }
                @Override public void write(int count, long bootId, long writtenAt) {}
                @Override public void clear() {}
            };

    private static final class AndroidRestartPlatform implements FrontendRestart.Platform {
        @Override
        public FrontendRestart.RestartCount restartCount() {
            final Context app = StatusGoStub.getContext();
            if (app == null) return NO_RESTART_COUNT;
            return restartCountStore(app);
        }

        @Override
        public long currentBootId() {
            final Context app = StatusGoStub.getContext();
            if (app == null) return 0L;
            return bootId(app);
        }

        @Override
        public long elapsedRealtimeMs() {
            return SystemClock.elapsedRealtime();
        }

        @Override
        public void markLoginInterrupted() {
            final Context app = StatusGoStub.getContext();
            if (app == null) return;
            LoginInterruptedMarker.mark(loginInterruptedStore(app), Process.myPid(),
                    bootId(app), SystemClock.elapsedRealtime());
        }

        @Override
        public void clearLoginInterrupted() {
            final Context app = StatusGoStub.getContext();
            if (app == null) return;
            loginInterruptedStore(app).clear();
        }

        @Override
        public boolean relaunch(String reason) {
            return FrontendRestart.relaunch(AndroidRestartPlatform::startLaunchActivity,
                    () -> MAIN_HANDLER.postDelayed(
                            () -> android.os.Process.killProcess(android.os.Process.myPid()),
                            RESTART_KILL_DELAY_MS),
                    reason);
        }

        private static boolean startLaunchActivity(String reason) {
            final Context appContext = StatusGoStub.getContext();
            if (appContext == null) {
                Log.w(TAG, "relaunch: context is null, reason=" + reason);
                return false;
            }
            try {
                Intent launch = appContext.getPackageManager()
                        .getLaunchIntentForPackage(appContext.getPackageName());
                if (launch == null) {
                    Log.w(TAG, "relaunch: launch intent is null, reason=" + reason);
                    return false;
                }
                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK
                        | Intent.FLAG_ACTIVITY_CLEAR_TASK);
                launch.putExtra("status.recovery_reason", reason);
                appContext.startActivity(launch);
                return true;
            } catch (Throwable t) {
                Log.w(TAG, "relaunch: failed to relaunch app, reason=" + reason, t);
                return false;
            }
        }
    }

    private void resetConnection(Context appContext) {
        final boolean shouldUnbind;
        synchronized (lock) {
            service = null;
            connectedLatch = null;
            shouldUnbind = bound || bindingInProgress;
            bindingInProgress = false;
        }
        try {
            if (shouldUnbind) {
                frontendRestart.suppressDisconnect();
                appContext.getApplicationContext().unbindService(conn);
            }
        } catch (Throwable ignored) {
            // nothing unbound
        } finally {
            // With nothing bound, the 1 s window ends a death's suppression
            frontendRestart.unbindReturned(shouldUnbind);
            synchronized (lock) {
                bound = false;
            }
        }
    }

    // A death under a call: ends with the unbind that follows, else after a window
    private void suppressDisconnectRestart() {
        if (!frontendRestart.diedUnderCall()) return;
        MAIN_HANDLER.postDelayed(frontendRestart::disconnectSuppressionEnded,
                DISCONNECT_SUPPRESSION_WINDOW_MS);
    }

    public void ensureStartedAndBound(Context context) {
        final Context app = context.getApplicationContext();
        boolean shouldAttemptBind = false;
        synchronized (lock) {
            if (service != null) return;
            if (connectedLatch == null) connectedLatch = new CountDownLatch(1);
            if (!bound && !bindingInProgress) {
                bindingInProgress = true;
                shouldAttemptBind = true;
            }
        }
        if (!shouldAttemptBind) return;

        Intent i = new Intent(app, StatusGoService.class);
        i.setAction(StatusGoService.ACTION_START);
        try {
            // Start as a normal service; StatusGoService promotes itself to foreground only
            // when logged in.
            app.startService(i);
        } catch (Throwable t) {
            // Fallback: some OEMs are strict; best-effort start as foreground service.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                app.startForegroundService(i);
            } else {
                app.startService(i);
            }
        }
        boolean bindOk = false;
        try {
            // Bind for request/response.
            bindOk = app.bindService(i, conn, Context.BIND_AUTO_CREATE);
        } catch (Throwable t) {
            Log.w(TAG, "bindService failed", t);
        }
        if (!bindOk) {
            synchronized (lock) {
                bindingInProgress = false;
                bound = false;
                if (connectedLatch != null) {
                    connectedLatch.countDown();
                    connectedLatch = null;
                }
            }
        } else {
            synchronized (lock) {
                bound = true;
            }
        }
    }

    /**
     * Stops the status-go service process.
     *
     * Unbinds first so our binding can't keep the service alive, then delivers ACTION_STOP via
     * startService. startService is dispatched by the system's ActivityManager, so it is delivered
     * even after the UI process exits immediately afterwards (_exit(0)). The service then kills its
     * own process (see StatusGoService.onStartCommand), guaranteeing a clean login on next launch.
     */
    public void stopService(Context context) {
        final Context app = context.getApplicationContext();
        resetConnection(app);
        Intent i = new Intent(app, StatusGoService.class);
        i.setAction(StatusGoService.ACTION_STOP);
        try {
            app.startService(i);
        } catch (Throwable t) {
            Log.w(TAG, "stopService failed", t);
        }
    }

    /**
     * Calls status-go in the service process. {@code argsUtf8} is the JSON array of string
     * arguments; it is read during the call only. The caller must close() the result.
     */
    public IpcPayload call(Context context, String method, ByteBuffer argsUtf8) {
        final Context app = context.getApplicationContext();
        try {
            return callRecovering(app, method, argsUtf8);
        } finally {
            frontendRestart.sessionActivity();
        }
    }

    private IpcPayload callRecovering(Context app, String method, ByteBuffer argsUtf8) {
        try {
            return deathRecovery.call(new BinderConnection(app), method, argsUtf8);
        } catch (TransactionTooLargeException e) {
            return transactionTooLarge(method, argsUtf8, e);
        } catch (RemoteException e) {
            Log.w(TAG, "call failed", e);
            frontendRestart.ifEverConnected("statusgo_service_call_failed");
            return IpcPayload.inline("{\"error\":\"status-go service call failed\"}");
        }
    }

    private IStatusGoService awaitService(Context app) {
        ensureStartedAndBound(app);
        IStatusGoService s;
        CountDownLatch latch;
        synchronized (lock) {
            s = service;
            latch = connectedLatch;
        }
        if (s == null && latch != null) {
            try {
                latch.await(CONNECT_TIMEOUT_MS, TimeUnit.MILLISECONDS);
            } catch (InterruptedException ignored) {
            }
        }
        synchronized (lock) {
            return service;
        }
    }

    private final class BinderConnection
            implements ServiceDeathRecovery.Connection<IStatusGoService, IpcPayload,
                    RemoteException> {
        private final Context app;
        // One per call: the last answer made on this side of the binder
        private IpcPayload clientSideAnswer;

        BinderConnection(Context app) {
            this.app = app;
        }

        @Override
        public IStatusGoService bind() {
            return awaitService(app);
        }

        @Override
        public IpcPayload send(IStatusGoService s, String method, ByteBuffer argsUtf8)
                throws ServiceDeathRecovery.ServiceDiedException, RemoteException {
            if (s == null) {
                frontendRestart.ifEverConnected("statusgo_service_not_connected");
                clientSideAnswer =
                        IpcPayload.inline("{\"error\":\"status-go service not connected\"}");
                return clientSideAnswer;
            }
            try {
                final IpcPayload response = readRpc(s, method, argsUtf8);
                if (response == null) {
                    clientSideAnswer = IpcPayload.inline(
                            "{\"error\":\"shared memory request failed\"}");
                    return clientSideAnswer;
                }
                return response;
            } catch (android.os.DeadObjectException e) {
                Log.w(TAG, "service died during " + method, e);
                throw new ServiceDeathRecovery.ServiceDiedException(e);
            }
        }

        @Override
        public void diedUnderCall() {
            suppressDisconnectRestart();
        }

        @Override
        public void messengerStarted() {
            frontendRestart.messengerStarted();
        }

        @Override
        public boolean rpcSucceeded(IpcPayload response) {
            try {
                return ServiceDeathRecovery.rpcSucceeded(response.buffer());
            } catch (ErrnoException e) {
                return false;
            }
        }

        @Override
        public void rebind() {
            // Our own unbind: its disconnect restarts nothing
            resetConnection(app);
            ensureStartedAndBound(app);
        }

        @Override
        public void restartFrontend(String reason) {
            frontendRestart.restart(reason);
        }

        @Override
        public IpcPayload serviceDied(String response) {
            return IpcPayload.inline(response);
        }

        @Override
        public boolean reachedService(IpcPayload response) {
            return response != clientSideAnswer;
        }

        @Override
        public boolean succeeded(IpcPayload response) {
            try {
                return ServiceDeathRecovery.succeeded(response.buffer());
            } catch (ErrnoException e) {
                return false;
            }
        }

        @Override
        public String error(IpcPayload response) {
            try {
                return ServiceDeathRecovery.error(response.buffer());
            } catch (ErrnoException e) {
                return "";
            }
        }

        @Override
        public void release(IpcPayload response) {
            response.close();
        }

        @Override
        public String loginState(IpcPayload response) {
            try {
                return ServiceDeathRecovery.loginState(response.buffer());
            } catch (ErrnoException e) {
                return "";
            }
        }
    }

    // A payload problem, not a dead service: restarting the frontend cannot help.
    private static IpcPayload transactionTooLarge(String method, ByteBuffer argsUtf8,
            TransactionTooLargeException e) {
        Log.w(TAG, "call failed: transaction too large method=" + method
                + " argsBytes=" + argsUtf8.remaining(), e);
        return IpcPayload.inline("{\"error\":\"status-go transaction too large\"}");
    }

    /** Issues an rpcCall, sending large requests through SharedMemory; null when that failed. */
    private static IpcPayload readRpc(IStatusGoService s, String method, ByteBuffer argsUtf8)
            throws RemoteException {
        try (IpcPayload request = IpcPayload.of(
                argsUtf8, IpcPayload.INLINE_THRESHOLD_BYTES, "statusgo-request")) {
            final IpcPayload resp = s.rpcCall(method, request);
            if (resp == null) {
                return IpcPayload.inline("{\"error\":\"status-go service returned null\"}");
            }
            return resp;
        } catch (ErrnoException e) {
            Log.w(TAG, "rpcCall: shared memory request failed", e);
            return null;
        }
    }

    /**
     * Best-effort hint for whether UI is currently in foreground.
     * Dispatched to a background thread so the caller (including the UI thread) is never
     * blocked by the service-connection latch or the Binder call.
     */
    public void setUiVisible(Context context, boolean visible) {
        final Context app = context.getApplicationContext();
        if (frontendRestart.uiVisibility(visible)) return;
        runUiVisibilityAsync(() -> setUiVisibleSync(app, visible));
    }

    private void setUiVisibleSync(Context app, boolean visible) {
        ensureStartedAndBound(app);
        IStatusGoService s;
        CountDownLatch latch;
        synchronized (lock) {
            s = service;
            latch = connectedLatch;
        }
        if (s == null && latch != null) {
            try {
                latch.await(CONNECT_TIMEOUT_MS, TimeUnit.MILLISECONDS);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                return;
            }
        }
        synchronized (lock) {
            s = service;
        }
        if (s == null) return;
        try {
            s.setUiVisible(visible);
        } catch (RemoteException e) {
            Log.w(TAG, "setUiVisible failed", e);
            if (e instanceof android.os.DeadObjectException) {
                // Never re-sent: onServiceConnected replays the visibility to the new service
                frontendRestart.serviceDied("statusgo_set_ui_visible_failed");
                resetConnection(app);
                ensureStartedAndBound(app);
            }
        }
    }
}

