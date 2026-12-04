package app.status.mobile.ipc;

import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.atomic.AtomicBoolean;

import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Boot login: after a phone restart the service process logs the last-used profile in by
 * itself, so notifications resume without opening the app. The UI writes the boot-login record
 * (the init and login requests of its last "Stay logged in" login, without the DEK); this class
 * replays it with the DEK from the prompt-free secure store and never builds a request itself.
 *
 * <p>A bound UI or an existing login owns the session: nothing is replayed and the record stays.
 * A failed boot login deletes the record (never the credential), ends the session unless a UI
 * is bound and notifies unless a UI is visible. A store error is transient: the record stays.
 *
 * <p>Crash-loop guard: a replay holds an attempt marker stamped with the boot and app version,
 * so a replay that finds its own run's marker (the last one ended the process) fails. Replays
 * are also counted per boot and version up to MAX_REPLAYS_PER_BOOT, for a status-go that dies
 * after the replay ended; a UI login or a healthy session resets the count.
 *
 * <p>It also owns the pause rule: logged in with no visible UI means paused, as a backgrounded
 * app (messaging stays on).
 */
public final class BootLogin {
    private static final String DEK_PREFIX = "dek:";
    private static final int DEK_HEX_LENGTH = 64;
    private static final String START_MESSENGER_REQUEST =
            "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"wakuext_startMessenger\",\"params\":[]}";

    /**
     * How long a boot login waits for node.login. LoginAccount opens the database, so the first
     * one after an update runs the migrations; re-armed while status-go still runs the login.
     */
    static final long LOGIN_TIMEOUT_MS = 5 * 60_000L;

    /** How long a boot login's failure cleanup waits on an unreadable login state. */
    static final long OWNERSHIP_RECHECK_MS = 60_000L;
    /** Still unreadable after this many rechecks (as long as the login timeout): cleaned up as owned. */
    static final int OWNERSHIP_RECHECK_LIMIT = 5;

    /** Whether the boot login still owns status-go's session. */
    private enum Ownership { OWNED, LOST, UNKNOWN }

    /** status-go's rejections of a login request over another login (pkg/backend/login_state.go). */
    private static final String ERR_LOGIN_IN_PROGRESS = "a login is already in progress";
    private static final String ERR_ALREADY_LOGGED_IN = "already logged in";

    /** Replays of the record allowed in one boot of one app version. */
    static final int MAX_REPLAYS_PER_BOOT = 3;
    private static final String REPLAYS_SEPARATOR = "#";
    /**
     * A replayed session alive this long after its messenger start, on elapsedRealtime, is
     * healthy. A crash loop dies within seconds of the start.
     */
    static final long HEALTHY_SESSION_MS = 10 * 60_000L;

    /** The secure store cannot give the entry: a store error, or a corrupt entry. */
    static final class StoreException extends Exception {
        /** An incomplete blob pair rather than a store error. */
        final boolean corrupt;

        StoreException(boolean corrupt) {
            this.corrupt = corrupt;
        }
    }

    /** The prompt-free secure store as the boot login uses it. */
    interface Store {
        /** Checked without decrypting. */
        boolean recordExists() throws StoreException;

        /** The record JSON, or null when there is none. */
        String readRecord() throws StoreException;

        boolean writeRecord(String recordJson);

        void deleteRecord();

        /** Checked without decrypting. */
        boolean credentialExists(String keyUid) throws StoreException;

        /** The account's "Stay logged in" credential, or null when there is none. */
        String readCredential(String keyUid) throws StoreException;

        /** The stamp of a replay that started and never ended, or null. */
        String attempt() throws StoreException;

        boolean markAttempt(String stamp);

        void clearAttempt();

        /** The replay count entry, {@code stamp#count}, or null. */
        String replays() throws StoreException;

        /** Stores the replay count entry, or clears it (null). */
        boolean setReplays(String entry);
    }

    /** The secure store's presence checks for one entry. */
    interface EntryStore {
        /** Whether only one half of the entry's {iv, ct} pair is stored. Read-only. */
        boolean hasIncompletePair(String account);

        /** Whether the entry is stored; wipes a corrupt entry and reports it absent. */
        boolean exists(String account) throws StoreException;
    }

    /** Presence at rest: a half pair is checked first, as the store's own check wipes it. */
    static boolean entryExists(EntryStore store, String account) throws StoreException {
        if (store.hasIncompletePair(account)) throw new StoreException(true);
        return store.exists(account);
    }

    interface StatusGo {
        /** Calls status-go with a JSON array of string arguments; returns its response. */
        String call(String method, String argsJson);
    }

    interface Condition {
        boolean holds();
    }

    /** The service the boot login runs in. */
    interface Host {
        boolean uiVisible();

        boolean uiBound();

        /** A UI restarts after the service died during its login: its skip-once decides. */
        boolean uiRestartsAfterInterruptedLogin();

        /** Pauses the services unless stillHidden no longer holds when the pause runs. */
        void pauseServices(Condition stillHidden);

        void stop();

        /** Stops the service and ends its process, as ACTION_STOP does. */
        void endProcess();

        void notifyFailure();

        void cancelFailureNotification();

        void schedule(Runnable task, long delayMs);

        void cancel(Runnable task);

        /** Runs the task on the service's background executor. */
        void execute(Runnable task);

        void warn(String message);

        void info(String message);

        /** Settings.Global.BOOT_COUNT. */
        long bootCount();

        long versionCode();

        long elapsedRealtimeMs();
    }

    private final boolean enabled;
    private final Store store;
    private final StatusGo statusGo;
    private final Host host;
    /** Off the timer thread: the check calls status-go. */
    private final Runnable loginTimeout;

    private final Object lock = new Object();
    /** LoginAccount was accepted and the boot login's node.login has not arrived. */
    private boolean awaitingNodeLogin;
    private long bootLoginSeq;
    /** LoginAccount has not answered: node.login outcomes (seq to logged in) wait for its seq. */
    private boolean loginCallInFlight;
    private final Map<Long, Boolean> earlyNodeLogins = new HashMap<>();
    /** A successful node.login arrived during LoginAccount: its pause waits for the answer. */
    private boolean earlyPause;
    /** This process marked an attempt: a second trigger must not read it as a crash. */
    private boolean replaying;
    /** ACTION_STOP or destroy: no replay may start or mark an attempt. */
    private boolean stopping;
    /** A failure cleanup waits for a readable login state. */
    private Runnable pendingOwnershipRecheck;
    /** Rechecks since the login state was last readable. */
    private int unreadableRechecks;
    /** The boot login's messenger start on elapsedRealtime; -1 before it or once reset. */
    private volatile long messengerStartedAtMs = -1;
    private final AtomicBoolean healthyReset = new AtomicBoolean();

    BootLogin(boolean enabled, Store store, StatusGo statusGo, Host host) {
        this.enabled = enabled;
        this.store = store;
        this.statusGo = statusGo;
        this.host = host;
        this.loginTimeout = () -> host.execute(this::onLoginTimeout);
    }

    /**
     * The UI's record write. A new record clears an unfinished attempt of an older one. The
     * replay count stays: a resumed session rewrites the record too.
     */
    static boolean writeFromUi(Store store, String recordJson) {
        if (!store.writeRecord(recordJson)) return false;
        store.clearAttempt();
        return true;
    }

    /**
     * BOOT_COMPLETED: whether to start the service for a boot login. A corrupt record starts it
     * too, so the boot login fails and notifies. With the feature off any record is removed.
     */
    static boolean startsOnBoot(boolean enabled, Store store) {
        boolean stored;
        try {
            stored = store.recordExists();
        } catch (StoreException e) {
            stored = e.corrupt;
        }
        if (!stored) return false;
        if (!enabled) {
            store.deleteRecord();
            return false;
        }
        return true;
    }

    /**
     * Whether a service start runs the boot login: the boot action, or the system recreating
     * the service (START_STICKY, null intent) with no UI bound to log in again. With the
     * feature off a system restart leaves an idle foreground service, as before boot login.
     */
    static boolean runsOnStart(boolean enabled, boolean bootAction, boolean stickyRestart, boolean uiBound) {
        return bootAction || (enabled && stickyRestart && !uiBound);
    }

    /**
     * Replays the boot-login record. Returns true when status-go accepted the login request;
     * the outcome arrives later as node.login.
     */
    boolean run() {
        if (!enabled) {
            store.deleteRecord();
            stopUnlessUiBound();
            return false;
        }
        synchronized (lock) {
            if (replaying || stopping) return false;
        }
        if (host.uiBound()) {
            host.warn("boot login skipped: a UI is bound");
            return false;
        }
        // Before the login state query: the restarted UI may take the mark meanwhile
        if (host.uiRestartsAfterInterruptedLogin()) {
            host.warn("boot login skipped: the UI restarts after a login the service died in");
            return false;
        }
        if (!loggedOut()) return false;
        // The store wipes an entry it cannot decrypt and reports it absent: check presence first
        try {
            if (!store.recordExists()) {
                stopUnlessUiBound();
                return false;
            }
        } catch (StoreException e) {
            return storeFailure("record", e);
        }

        // An unreadable marker or count leaves the guard off, so nothing replays
        final String attempt;
        try {
            attempt = store.attempt();
        } catch (StoreException e) {
            return skipOnStoreError("attempt marker");
        }
        if (stamp().equals(attempt)) return fail("the previous boot login never finished");
        if (attempt != null) {
            host.warn("boot login: the previous attempt ended with a restart or an update, replaying");
            store.clearAttempt();
        }
        final String replaysEntry;
        try {
            replaysEntry = store.replays();
        } catch (StoreException e) {
            return skipOnStoreError("replay count");
        }
        final int replays = replaysOfThisRun(replaysEntry);
        if (replays >= MAX_REPLAYS_PER_BOOT) return stopReplaying(replays);

        final String recordJson;
        try {
            recordJson = store.readRecord();
        } catch (StoreException e) {
            return storeFailure("record", e);
        }
        if (recordJson == null) return fail("record undecryptable (the store wiped it)");
        final JSONObject record = parse(recordJson);
        final String keyUid = record == null ? "" : record.optString("keyUid", "");
        final JSONObject initRequest = record == null ? null : record.optJSONObject("initRequest");
        final JSONObject loginRequest = record == null ? null : record.optJSONObject("loginRequest");
        if (keyUid.isEmpty() || initRequest == null || loginRequest == null) return fail("corrupt record");

        final String credential;
        try {
            if (!store.credentialExists(keyUid)) return dropOrphanedRecord("no credential");
            credential = store.readCredential(keyUid);
        } catch (StoreException e) {
            return storeFailure("credential", e);
        }
        if (credential == null) return fail("credential undecryptable (the store wiped it)");
        if (!credential.startsWith(DEK_PREFIX)) return dropOrphanedRecord("the credential is not a DEK");
        final String dek = dekFrom(credential);
        if (dek == null) return fail("credential is a malformed DEK");

        // Under the lock with the stop check: a stop lands before the marker, or clears it
        final boolean marked;
        final String countedEntry;
        synchronized (lock) {
            if (stopping) return false;
            countedEntry = stamp() + REPLAYS_SEPARATOR + (replays + 1);
            marked = store.markAttempt(stamp()) && store.setReplays(countedEntry);
            if (!marked) store.clearAttempt();
            replaying = marked;
        }
        if (!marked) {
            host.warn("boot login skipped: the attempt marker or the replay count cannot be written");
            stopUnlessUiBound();
            return false;
        }
        if (!succeeded(statusGo.call("InitializeApplication", args(initRequest.toString())))) {
            return fail("InitializeApplication rejected");
        }
        try {
            loginRequest.put("dek", dek);
        } catch (Exception e) {
            return fail("cannot add the DEK to the login request");
        }

        synchronized (lock) {
            if (stopping) return false;
            loginCallInFlight = true;
            earlyNodeLogins.clear();
            earlyPause = false;
        }
        final JSONObject response = parse(statusGo.call("LoginAccount", args(loginRequest.toString())));
        final String error = response == null ? "unparsable response" : response.optString("error", "");
        Boolean earlyOutcome = null;
        long seq = 0;
        boolean uiLoggedInEarly = false;
        final boolean pauseLater;
        synchronized (lock) {
            loginCallInFlight = false;
            pauseLater = earlyPause;
            earlyPause = false;
            if (stopping) {
                earlyNodeLogins.clear();
                return false;
            }
            if (error.isEmpty()) {
                bootLoginSeq = response.optLong("seq");
                seq = bootLoginSeq;
                earlyOutcome = earlyNodeLogins.get(bootLoginSeq);
                awaitingNodeLogin = earlyOutcome == null;
            }
            // A rejected LoginAccount started no login: every buffered node.login is another's
            for (Map.Entry<Long, Boolean> early : earlyNodeLogins.entrySet()) {
                if (early.getValue() && (!error.isEmpty() || early.getKey() != bootLoginSeq)) uiLoggedInEarly = true;
            }
            earlyNodeLogins.clear();
        }
        if (uiLoggedInEarly) host.execute(this::resetReplays);
        if (!error.isEmpty()) {
            if (pauseLater) pauseIfHidden();
            if (ERR_LOGIN_IN_PROGRESS.equals(error) || ERR_ALREADY_LOGGED_IN.equals(error)) {
                host.warn("boot login skipped: LoginAccount rejected: " + error);
                endAttempt();
                handBackReplay(countedEntry, replaysEntry);
                return false;
            }
            return fail("LoginAccount rejected");
        }
        if (earlyOutcome != null) {
            bootLoginOutcome(earlyOutcome, seq);
        } else {
            host.schedule(loginTimeout, LOGIN_TIMEOUT_MS);
        }
        if (pauseLater) pauseIfHidden();
        return true;
    }

    /**
     * For every node.login: a successful login (the UI's too) removes a failure notification,
     * the boot login's own node.login (matched by seq) is its outcome, a UI login resets the
     * replay count, and the pause rule applies. One that arrives before LoginAccount answered
     * waits for the answer's seq, and so does its pause.
     */
    void onNodeLogin(String signalJson) {
        final JSONObject signal = parse(signalJson);
        final JSONObject event = signal == null ? null : signal.optJSONObject("event");
        if (event == null) return;
        final boolean loggedIn = event.optString("error", "").isEmpty();
        final long seq = event.optLong("seq", 0);
        // Off the signal thread: a Binder call to the notification manager
        if (enabled && loggedIn) host.execute(host::cancelFailureNotification);
        synchronized (lock) {
            if (loginCallInFlight) {
                earlyNodeLogins.put(seq, loggedIn);
                if (loggedIn) earlyPause = true;
                return;
            }
        }
        if (takeAwaitingNodeLogin(seq)) {
            bootLoginOutcome(loggedIn, seq);
        } else if (enabled && loggedIn && !isBootLoginSeq(seq)) {
            host.execute(this::resetReplays);
        }
        if (loggedIn) pauseIfHidden();
    }

    /**
     * For every status-go signal and call the service handles: the first one HEALTHY_SESSION_MS
     * after the boot login's messenger start resets the replay count, once. No timer: the
     * uptime clock stops in deep sleep.
     */
    void onSessionActivity() {
        final long startedAtMs = messengerStartedAtMs;
        if (!enabled || startedAtMs < 0) return;
        if (host.elapsedRealtimeMs() - startedAtMs < HEALTHY_SESSION_MS) return;
        if (!healthyReset.compareAndSet(false, true)) return;
        messengerStartedAtMs = -1;
        host.info("boot login: the session ran " + HEALTHY_SESSION_MS + " ms after its messenger start, resetting the replay count");
        host.execute(this::resetReplays);
    }

    /**
     * ACTION_STOP or the service being destroyed: a deliberate stop, so a replay running in this
     * process clears its marker. A pending boot login is abandoned.
     */
    void onStop() {
        final boolean wasReplaying;
        final Runnable recheck;
        synchronized (lock) {
            stopping = true;
            wasReplaying = replaying;
            replaying = false;
            recheck = pendingOwnershipRecheck;
            pendingOwnershipRecheck = null;
        }
        takeAwaitingNodeLogin(null);
        if (recheck != null) host.cancel(recheck);
        if (wasReplaying) store.clearAttempt();
    }

    /** Whether the boot-login record JSON names keyUid as its profile. */
    public static boolean recordBelongsTo(String recordJson, String keyUid) {
        if (keyUid == null || keyUid.isEmpty()) return false;
        final JSONObject record = parse(recordJson);
        return record != null && keyUid.equals(record.optString("keyUid", ""));
    }

    /**
     * For every Logout response: a logged-out profile (a sign-out) must not resume after a
     * phone restart. The next login writes a new record.
     */
    static void onLogoutResponse(String response, Store store) {
        if (succeeded(response)) store.deleteRecord();
    }

    /** Queued before the pause, so the pause applies to a started messenger. */
    private void bootLoginOutcome(boolean loggedIn, long seq) {
        host.execute(loggedIn ? () -> startMessenger(seq) : () -> failUnlessSuperseded(seq));
    }

    /**
     * A newer login may have run since the node.login error: it owns the session and the record.
     * An unreadable login state waits and checks again.
     */
    private void failUnlessSuperseded(long seq) {
        final JSONObject state = parse(statusGo.call("GetLoginState", "[]"));
        if (state == null || state.optString("state", "").isEmpty()) {
            recheckLater(() -> failUnlessSuperseded(seq), "node.login error",
                    () -> failAsOwned("node.login error"));
            return;
        }
        loginStateRead();
        final long stateSeq = state.optLong("seq", -1);
        if (stateSeq > seq) {
            abandoned("a newer login (seq " + stateSeq + ") runs");
            return;
        }
        fail("node.login error");
    }

    private void abandoned(String reason) {
        host.warn("boot login abandoned: " + reason);
        endAttempt();
    }

    /**
     * Starts the messenger as the UI does after its login, retrying once (status-go undoes a
     * failed start). The UI may have signed the boot login out and started a newer login since
     * node.login: then nothing starts. After a second failure a bound UI keeps the session (its
     * own start retries); with none the process ends rather than keep a logged-in node in a
     * cached process.
     */
    private void startMessenger(long seq) {
        if (ownership(seq) == Ownership.LOST) return;
        if (!messengerStarted() && !messengerStarted()) {
            endProcessUnlessSuperseded(seq);
            return;
        }
        endAttempt();
        messengerStartedAtMs = host.elapsedRealtimeMs();
    }

    /**
     * Ends the process only while no UI is bound and the boot login owns the session; an
     * unreadable login state waits and checks again.
     */
    private void endProcessUnlessSuperseded(long seq) {
        if (host.uiBound()) {
            host.warn("boot login: wakuext_startMessenger rejected twice, left to the bound UI");
            endAttempt();
            messengerStartedAtMs = host.elapsedRealtimeMs();
            return;
        }
        final Ownership ownership = ownership(seq);
        if (ownership != Ownership.UNKNOWN) loginStateRead();
        if (ownership == Ownership.OWNED) {
            failEndingProcess("wakuext_startMessenger rejected twice");
            return;
        }
        if (ownership == Ownership.LOST) return;
        recheckLater(() -> endProcessUnlessSuperseded(seq), "wakuext_startMessenger rejected twice",
                () -> failEndingProcess("wakuext_startMessenger rejected twice"));
    }

    private void loginStateRead() {
        synchronized (lock) {
            unreadableRechecks = 0;
        }
    }

    /**
     * Runs the cleanup again in OWNERSHIP_RECHECK_MS on the background executor, unless a stop
     * comes first. Still unreadable after OWNERSHIP_RECHECK_LIMIT rechecks, nothing says a newer
     * login runs: asOwned cleans up as when the boot login owns the session.
     */
    private void recheckLater(Runnable cleanup, String failure, Runnable asOwned) {
        synchronized (lock) {
            if (stopping) return;
            if (unreadableRechecks >= OWNERSHIP_RECHECK_LIMIT) {
                unreadableRechecks = 0;
            } else {
                unreadableRechecks++;
                asOwned = null;
            }
        }
        if (asOwned != null) {
            host.warn("boot login: " + failure + ", login state still unreadable after "
                    + OWNERSHIP_RECHECK_LIMIT + " rechecks, cleaning up");
            asOwned.run();
            return;
        }
        final Runnable[] recheck = new Runnable[1];
        recheck[0] = () -> host.execute(() -> {
            synchronized (lock) {
                if (stopping || pendingOwnershipRecheck != recheck[0]) return;
                pendingOwnershipRecheck = null;
            }
            cleanup.run();
        });
        synchronized (lock) {
            if (stopping) return;
            pendingOwnershipRecheck = recheck[0];
        }
        host.warn("boot login: " + failure + ", login state unreadable, checking again in "
                + OWNERSHIP_RECHECK_MS + " ms");
        host.schedule(recheck[0], OWNERSHIP_RECHECK_MS);
    }

    /** LOST is logged as an abandon: a newer login runs, or the boot login was logged out. */
    private Ownership ownership(long seq) {
        final JSONObject state = parse(statusGo.call("GetLoginState", "[]"));
        final String kind = state == null ? "" : state.optString("state", "");
        if (kind.isEmpty()) return Ownership.UNKNOWN;
        final long stateSeq = state.optLong("seq", -1);
        if (stateSeq > seq) {
            abandoned("a newer login (seq " + stateSeq + ") runs");
            return Ownership.LOST;
        }
        if (stateSeq != seq) return Ownership.UNKNOWN;
        if ("none".equals(kind) || state.optBoolean("endingLoggedOut", false)) {
            abandoned("it was logged out");
            return Ownership.LOST;
        }
        return "loggedIn".equals(kind) ? Ownership.OWNED : Ownership.UNKNOWN;
    }

    private boolean messengerStarted() {
        return rpcSucceeded(statusGo.call("CallPrivateRPC", args(START_MESSENGER_REQUEST)));
    }

    private void pauseIfHidden() {
        if (enabled && !host.uiVisible()) host.pauseServices(() -> !host.uiVisible());
    }

    private boolean isBootLoginSeq(long seq) {
        synchronized (lock) {
            return seq == bootLoginSeq;
        }
    }

    /** Clears the pending boot login; true when there was one. With a seq, only its own. */
    private boolean takeAwaitingNodeLogin(Long seq) {
        synchronized (lock) {
            if (!awaitingNodeLogin) return false;
            if (seq != null && seq != bootLoginSeq) return false;
            awaitingNodeLogin = false;
        }
        host.cancel(loginTimeout);
        return true;
    }

    /**
     * No node.login in time. A boot login status-go still runs (migrations) keeps waiting:
     * killing it would leave the database dirty. So do one logged out and still tearing down,
     * and an unreadable login state. One logged in had its node.login missed: its messenger
     * starts. A newer login means the boot login was logged out: it is abandoned, that login
     * owns the session and the record.
     */
    private void onLoginTimeout() {
        final long seq;
        synchronized (lock) {
            if (!awaitingNodeLogin) return;
            seq = bootLoginSeq;
        }
        final JSONObject state = parse(statusGo.call("GetLoginState", "[]"));
        final String kind = state == null ? "" : state.optString("state", "");
        final long stateSeq = kind.isEmpty() ? -1 : state.optLong("seq", -1);
        if (stateSeq > seq) {
            if (takeAwaitingNodeLogin(null)) abandoned("a newer login (seq " + stateSeq + ") runs");
            return;
        }
        final boolean endingLoggedOut = !kind.isEmpty() && state.optBoolean("endingLoggedOut", false);
        if (stateSeq == seq && "loggedIn".equals(kind) && !endingLoggedOut) {
            if (!takeAwaitingNodeLogin(null)) return;
            host.warn("boot login: logged in without its node.login, starting the messenger");
            bootLoginOutcome(true, seq);
            pauseIfHidden();
            return;
        }
        final boolean bootLoginRuns = stateSeq == seq && ("inProgress".equals(kind) || endingLoggedOut);
        if (kind.isEmpty() || bootLoginRuns) {
            host.warn("boot login still " + (kind.isEmpty() ? "unknown" : kind) + " after "
                    + LOGIN_TIMEOUT_MS + " ms, waiting");
            synchronized (lock) {
                if (!awaitingNodeLogin) return;
            }
            host.schedule(loginTimeout, LOGIN_TIMEOUT_MS);
            return;
        }
        if (takeAwaitingNodeLogin(null)) failEndingProcess("no node.login within " + LOGIN_TIMEOUT_MS + " ms");
    }

    /**
     * Whether status-go has no login in progress, logged in or tearing down; any of those owns
     * the session. An unknown state says nothing is gone either: no replay, no stop.
     */
    private boolean loggedOut() {
        final JSONObject loginState = parse(statusGo.call("GetLoginState", "[]"));
        final String state = loginState == null ? "" : loginState.optString("state", "");
        // A logged-out login still tearing down refuses every login, as one in progress does
        final boolean endingLoggedOut = loginState != null && loginState.optBoolean("endingLoggedOut", false);
        if ("none".equals(state) && !endingLoggedOut) return true;
        String described = state.isEmpty() ? "unknown" : state;
        if (endingLoggedOut) described = "endingLoggedOut";
        host.warn("boot login skipped: login state " + described);
        return false;
    }

    /** A store error is transient: the record stays. A corrupt entry fails the boot login. */
    private boolean storeFailure(String entry, StoreException e) {
        if (!e.corrupt) return skipOnStoreError(entry);
        return fail(entry + " undecryptable (incomplete blob pair)");
    }

    private boolean skipOnStoreError(String entry) {
        host.warn("boot login skipped: " + entry + " store error");
        stopUnlessUiBound();
        return false;
    }

    /** "Stay logged in" was turned off: the record can never replay, so it goes. */
    private boolean dropOrphanedRecord(String reason) {
        host.warn("boot login skipped: " + reason + ", deleting the record");
        store.deleteRecord();
        stopUnlessUiBound();
        return false;
    }

    private boolean fail(String reason) {
        failed(reason);
        stopUnlessUiBound();
        return false;
    }

    /** status-go may be logged in: with no UI bound the process ends rather than live on half logged in. */
    private void failEndingProcess(String reason) {
        failed(reason);
        if (!host.uiBound()) host.endProcess();
    }

    /** Nothing read the login state: a bound UI may have written the record since, so it stays. */
    private void failAsOwned(String reason) {
        final boolean uiBound = host.uiBound();
        if (uiBound) host.warn("boot login: a UI is bound, the record stays");
        failed(reason, !uiBound);
        stopUnlessUiBound();
    }

    private void failed(String reason) {
        failed(reason, true);
    }

    private void failed(String reason, boolean deleteRecord) {
        host.warn("boot login failed: " + reason);
        if (deleteRecord) store.deleteRecord();
        endAttempt();
        if (!host.uiVisible()) host.notifyFailure();
    }

    private void endAttempt() {
        synchronized (lock) {
            replaying = false;
        }
        store.clearAttempt();
    }

    /** A UI login or a healthy session: replays of this boot no longer follow one another. */
    private void resetReplays() {
        store.setReplays(null);
    }

    /** A replay that never ran gives its count back, unless a reset changed the entry since. */
    private void handBackReplay(String countedEntry, String previousEntry) {
        try {
            if (countedEntry.equals(store.replays())) store.setReplays(previousEntry);
        } catch (StoreException e) {
            host.warn("boot login: the replay count cannot be read, keeping it");
        }
    }

    private int replaysOfThisRun(String entry) {
        if (entry == null) return 0;
        final String[] parts = entry.split(REPLAYS_SEPARATOR, -1);
        if (parts.length != 2 || !stamp().equals(parts[0])) return 0;
        try {
            return Integer.parseInt(parts[1]);
        } catch (NumberFormatException e) {
            return 0;
        }
    }

    /** The cap: the record stays for the next boot; moving the count past it notifies once. */
    private boolean stopReplaying(int replays) {
        host.warn("boot login skipped: " + replays + " replays in this boot, keeping the record for the next one");
        if (replays == MAX_REPLAYS_PER_BOOT
                && store.setReplays(stamp() + REPLAYS_SEPARATOR + (replays + 1))
                && !host.uiVisible()) {
            host.notifyFailure();
        }
        stopUnlessUiBound();
        return false;
    }

    /** This boot and app version: a marker or count of any other run is stale. */
    private String stamp() {
        return runStamp(host.bootCount(), host.versionCode());
    }

    static String runStamp(long bootCount, long versionCode) {
        return bootCount + ":" + versionCode;
    }

    private void stopUnlessUiBound() {
        if (!host.uiBound()) host.stop();
    }

    private static String dekFrom(String credential) {
        if (credential == null || !credential.startsWith(DEK_PREFIX)) return null;
        final String hex = credential.substring(DEK_PREFIX.length());
        if (hex.length() != DEK_HEX_LENGTH) return null;
        for (int i = 0; i < hex.length(); i++) {
            final char c = hex.charAt(i);
            if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))) return null;
        }
        return hex;
    }

    private static JSONObject parse(String json) {
        if (json == null || json.isEmpty()) return null;
        try {
            return new JSONObject(json);
        } catch (Exception e) {
            return null;
        }
    }

    private static String args(String singleArg) {
        return new JSONArray().put(singleArg).toString();
    }

    private static boolean rpcSucceeded(String response) {
        final JSONObject parsed = parse(response);
        return parsed != null
                && (!parsed.has("error") || parsed.isNull("error") || "".equals(parsed.opt("error")));
    }

    private static boolean succeeded(String response) {
        final JSONObject parsed = parse(response);
        return parsed != null && parsed.optString("error", "").isEmpty();
    }
}
