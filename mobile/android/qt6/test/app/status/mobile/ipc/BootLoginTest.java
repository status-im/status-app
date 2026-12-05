package app.status.mobile.ipc;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import org.json.JSONArray;
import org.json.JSONObject;
import org.junit.Before;
import org.junit.Test;

public class BootLoginTest {
    private static final String KEY_UID = "0xkeyuid";
    private static final String RECORD_KEY = "status.bootLoginRecord";
    private static final String ATTEMPT_KEY = "status.bootLoginAttempt";
    private static final String REPLAYS_KEY = "status.bootLoginReplays";
    private static final String DEK_HEX = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
    private static final String CREDENTIAL = "dek:" + DEK_HEX;
    private static final String RECORD = "{\"version\":1,\"keyUid\":\"" + KEY_UID + "\","
            + "\"versionCode\":42,"
            + "\"initRequest\":{\"dataDir\":\"/data/status\",\"logEnabled\":true},"
            + "\"loginRequest\":{\"keyUid\":\"" + KEY_UID + "\",\"kdfIterations\":3200,"
            + "\"walletConnectProjectID\":\"wc-id\"}}";
    private static final String NODE_LOGIN_OK =
            "{\"type\":\"node.login\",\"event\":{\"error\":\"\",\"seq\":1,\"account\":{}}}";
    private static final String NODE_LOGIN_FAILED =
            "{\"type\":\"node.login\",\"event\":{\"error\":\"wrong dek\",\"seq\":1}}";
    /** A node.login of another login (another seq), e.g. a UI login's. */
    private static final String OTHER_NODE_LOGIN_OK =
            "{\"type\":\"node.login\",\"event\":{\"error\":\"\",\"seq\":2,\"account\":{}}}";
    private static final String OTHER_NODE_LOGIN_FAILED =
            "{\"type\":\"node.login\",\"event\":{\"error\":\"wrong password\",\"seq\":2}}";
    private static final String OK = "{\"error\":\"\"}";

    private static final class Call {
        final String method;
        final String argsJson;

        Call(String method, String argsJson) {
            this.method = method;
            this.argsJson = argsJson;
        }

        JSONObject singleArg() throws Exception {
            return new JSONObject(new JSONArray(argsJson).getString(0));
        }
    }

    /** The secure store: the record and the credential side by side, as on the device. */
    private final Map<String, String> store = new HashMap<>();
    private boolean recordUnreadable;
    private boolean credentialUnreadable;
    /** The presence check itself hits a store error. */
    private boolean recordPresenceError;
    private boolean credentialPresenceError;
    /** ACTION_STOP lands while the replay reads the credential. */
    private boolean stopWhileReadingTheCredential;
    private final List<Runnable> background = new ArrayList<>();
    private boolean runBackgroundInline = true;
    /** An undecryptable blob: the store wipes that one entry, then reports it absent. */
    private boolean recordBlobCorrupt;
    private boolean credentialBlobCorrupt;
    /** The store key is invalidated: the first decrypt wipes every entry (wipeAll). */
    private boolean keyInvalidated;
    /** Only one half of the {iv, ct} pair is stored. */
    private boolean recordHalfPair;
    private boolean credentialHalfPair;
    private boolean recordWriteFails;
    private final List<String> logs = new ArrayList<>();
    private final Map<String, String> responses = new HashMap<>();
    private boolean uiVisible;
    private boolean uiBound;
    private boolean uiRestartAfterInterruptedLogin;
    /** The UI binds (and shows, when uiVisibleOnBind) while the replay calls this method. */
    private String bindUiOnCall;
    private boolean uiVisibleOnBind;
    private int loginStateQueries;
    private final List<Call> calls = new ArrayList<>();
    private int pauses;
    private BootLogin.Condition pauseCondition;
    private int recordDeletes;
    private int stops;
    private int processEnds;
    private int notifications;
    private int notificationCancels;
    private Runnable scheduled;
    private long bootCount = 7;
    /** statusGo calls and pauses, in the order they were issued. */
    private final List<String> events = new ArrayList<>();
    private boolean attemptWriteFails;
    private boolean attemptReadError;
    private boolean replaysReadError;
    private boolean replaysWriteFails;
    private long elapsedMs = 30_000L;
    /** How many messenger starts fail before one succeeds. */
    private int failingMessengerStarts;
    /** node.login signals status-go delivers while LoginAccount has not answered yet. */
    private final List<String> nodeLoginsDuringLoginAccount = new ArrayList<>();
    /** ACTION_STOP lands while the replay calls this method. */
    private String stopOnCall;
    private long versionCode = 42;
    private long scheduledDelayMs = -1;
    /** Timers armed with any delay other than the login timeout's. */
    private int otherSchedules;
    private final List<Runnable> otherScheduled = new ArrayList<>();
    /** The login state status-go reports once the boot login's messenger start is called. */
    private String loginStateOnMessengerStart;
    private BootLogin bootLogin;

    @Before
    public void setUp() {
        store.put(RECORD_KEY, RECORD);
        store.put(KEY_UID, CREDENTIAL);
        responses.put("GetLoginState", "{\"state\":\"none\",\"seq\":0}");
        responses.put("LoginAccount", "{\"error\":\"\",\"seq\":1}");
        bootLogin = newBootLogin(true);
    }

    /** The secure store: the record, the credential and the crash-loop guard's entries, as on the device. */
    private class FakeStore implements BootLogin.Store {
        @Override
        public boolean recordExists() throws BootLogin.StoreException {
            if (recordHalfPair) throw new BootLogin.StoreException(true);
            if (recordPresenceError) throw new BootLogin.StoreException(false);
            return store.containsKey(RECORD_KEY);
        }

        @Override
        public String readRecord() throws BootLogin.StoreException {
            if (recordUnreadable) throw new BootLogin.StoreException(false);
            if (keyInvalidated) store.clear();
            if (recordBlobCorrupt) store.remove(RECORD_KEY);
            return store.get(RECORD_KEY);
        }

        @Override
        public boolean writeRecord(String recordJson) {
            if (recordWriteFails) return false;
            store.put(RECORD_KEY, recordJson);
            return true;
        }

        @Override
        public void deleteRecord() {
            recordDeletes++;
            store.remove(RECORD_KEY);
        }

        @Override
        public boolean credentialExists(String keyUid) throws BootLogin.StoreException {
            if (credentialHalfPair) throw new BootLogin.StoreException(true);
            if (credentialPresenceError) throw new BootLogin.StoreException(false);
            return store.containsKey(keyUid);
        }

        @Override
        public String readCredential(String keyUid) throws BootLogin.StoreException {
            if (stopWhileReadingTheCredential) bootLogin.onStop();
            if (credentialUnreadable) throw new BootLogin.StoreException(false);
            if (credentialBlobCorrupt) store.remove(keyUid);
            return store.get(keyUid);
        }

        @Override
        public String attempt() throws BootLogin.StoreException {
            if (attemptReadError) throw new BootLogin.StoreException(false);
            return store.get(ATTEMPT_KEY);
        }

        @Override
        public boolean markAttempt(String stamp) {
            if (attemptWriteFails) return false;
            store.put(ATTEMPT_KEY, stamp);
            return true;
        }

        @Override
        public void clearAttempt() {
            store.remove(ATTEMPT_KEY);
        }

        @Override
        public String replays() throws BootLogin.StoreException {
            if (replaysReadError) throw new BootLogin.StoreException(false);
            return store.get(REPLAYS_KEY);
        }

        @Override
        public boolean setReplays(String entry) {
            if (replaysWriteFails) return false;
            if (entry == null) store.remove(REPLAYS_KEY);
            else store.put(REPLAYS_KEY, entry);
            return true;
        }
    }

    private final BootLogin.Store recordStore = new FakeStore();

    private BootLogin newBootLogin(boolean enabled) {
        return new BootLogin(
                enabled,
                recordStore,
                (method, argsJson) -> {
                    if (method.equals(bindUiOnCall)) {
                        uiBound = true;
                        uiVisible = uiVisibleOnBind;
                    }
                    if ("GetLoginState".equals(method)) {
                        loginStateQueries++;
                        return responses.get(method);
                    }
                    calls.add(new Call(method, argsJson));
                    events.add(method);
                    if (method.equals(stopOnCall)) bootLogin.onStop();
                    if ("LoginAccount".equals(method)) {
                        for (String signal : nodeLoginsDuringLoginAccount) bootLogin.onNodeLogin(signal);
                    }
                    if ("CallPrivateRPC".equals(method) && loginStateOnMessengerStart != null) {
                        responses.put("GetLoginState", loginStateOnMessengerStart);
                    }
                    if ("CallPrivateRPC".equals(method) && failingMessengerStarts > 0) {
                        failingMessengerStarts--;
                        return MESSENGER_START_ERROR;
                    }
                    return responses.getOrDefault(method, OK);
                },
                new BootLogin.Host() {
                    @Override public boolean uiVisible() { return uiVisible; }
                    @Override public boolean uiBound() { return uiBound; }
                    @Override public boolean uiRestartsAfterInterruptedLogin() {
                        return uiRestartAfterInterruptedLogin;
                    }

                    @Override
                    public void pauseServices(BootLogin.Condition stillHidden) {
                        events.add("PauseServices");
                        pauses++;
                        pauseCondition = stillHidden;
                    }

                    @Override public void stop() { stops++; }
                    @Override public void endProcess() { processEnds++; }
                    @Override public void notifyFailure() { notifications++; }
                    @Override public void cancelFailureNotification() { notificationCancels++; }

                    @Override
                    public void schedule(Runnable task, long delayMs) {
                        if (delayMs != BootLogin.LOGIN_TIMEOUT_MS) {
                            otherSchedules++;
                            otherScheduled.add(task);
                            return;
                        }
                        scheduled = task;
                        scheduledDelayMs = delayMs;
                    }

                    @Override
                    public void cancel(Runnable task) {
                        otherScheduled.remove(task);
                        if (scheduled == task) scheduled = null;
                    }

                    @Override
                    public void execute(Runnable task) {
                        if (runBackgroundInline) task.run();
                        else background.add(task);
                    }

                    @Override public void warn(String message) { logs.add("W: " + message); }
                    @Override public void info(String message) { logs.add("I: " + message); }
                    @Override public long bootCount() { return bootCount; }
                    @Override public long versionCode() { return versionCode; }
                    @Override public long elapsedRealtimeMs() { return elapsedMs; }
                });
    }

    private void runBackground() {
        final List<Runnable> tasks = new ArrayList<>(background);
        background.clear();
        for (Runnable task : tasks) task.run();
    }

    private List<String> methods() {
        final List<String> out = new ArrayList<>();
        for (Call call : calls) out.add(call.method);
        return out;
    }

    private void assertStoreErrorKeptTheRecord() {
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, recordDeletes);
        assertEquals(0, notifications);
        assertEquals(1, stops);
        assertEquals(0, calls.size());
        assertFalse(store.containsKey(ATTEMPT_KEY));
    }

    private void assertFailedOnce() {
        assertEquals("credential untouched", CREDENTIAL, store.get(KEY_UID));
        assertFailedOnceWhateverTheCredential();
    }

    private void assertFailedOnceWhateverTheCredential() {
        assertNull("boot-login record deleted", store.get(RECORD_KEY));
        assertEquals(1, stops);
        assertEquals(1, notifications);
        assertNull("no timeout left pending", scheduled);
    }

    private void assertTimedOutOnce() {
        assertNull("boot-login record deleted", store.get(RECORD_KEY));
        assertEquals("credential untouched", CREDENTIAL, store.get(KEY_UID));
        assertEquals(1, notifications);
        assertEquals(1, processEnds);
    }

    private void assertLoggedOnce(String phrase) {
        int n = 0;
        for (String line : logs) if (line.contains(phrase)) n++;
        assertEquals(logs.toString(), 1, n);
    }

    private void assertNothingToReplay() {
        assertEquals(0, notifications);
        assertEquals(1, stops);
        assertEquals(0, calls.size());
    }

    // ── Happy path ───────────────────────────────────────────────────────────

    @Test
    public void replaysTheRecordWithTheDekInjected() throws Exception {
        assertTrue(bootLogin.run());

        assertEquals(2, calls.size());
        assertEquals("InitializeApplication", calls.get(0).method);
        assertEquals("/data/status", calls.get(0).singleArg().getString("dataDir"));

        assertEquals("LoginAccount", calls.get(1).method);
        final JSONObject login = calls.get(1).singleArg();
        assertEquals(DEK_HEX, login.getString("dek"));
        assertEquals(KEY_UID, login.getString("keyUid"));
        assertEquals(3200, login.getInt("kdfIterations"));
        assertEquals("wc-id", login.getString("walletConnectProjectID"));
        assertEquals(0, stops);
    }

    @Test
    public void replaysARecordWrittenByAnOlderVersionAsIs() throws Exception {
        store.put(RECORD_KEY, RECORD.replace("\"versionCode\":42", "\"versionCode\":1"));

        assertTrue(bootLogin.run());

        assertEquals(2, calls.size());
        assertEquals("LoginAccount", calls.get(1).method);
        assertEquals(DEK_HEX, calls.get(1).singleArg().getString("dek"));
        assertTrue(store.containsKey(RECORD_KEY));
        assertEquals(0, notifications);
        assertEquals(0, stops);
    }

    @Test
    public void waitsForNodeLoginWithATimeout() {
        bootLogin.run();

        assertEquals(BootLogin.LOGIN_TIMEOUT_MS, scheduledDelayMs);
        assertEquals(5 * 60_000L, BootLogin.LOGIN_TIMEOUT_MS);
    }

    @Test
    public void successfulNodeLoginKeepsTheRecordAndCancelsTheTimeout() {
        bootLogin.run();

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertNull(scheduled);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, stops);
        assertEquals(0, notifications);
        assertEquals(1, pauses);
    }

    // ── Crash-loop guard: an attempt that never finished ─────────────────────

    /** The process dies (its timer with it); START_STICKY recreates the service. */
    private void dieAndRestart() {
        scheduled = null;
        calls.clear();
        bootLogin = newBootLogin(true);
    }

    @Test
    public void aBootLoginThatKilledTheProcessFailsTheNextReplayInsteadOfLooping() {
        bootLogin.run();
        dieAndRestart();

        assertFalse(bootLogin.run());

        assertEquals("no second login attempt", 0, calls.size());
        assertFailedOnce();
        assertFalse("attempt marker cleared", store.containsKey(ATTEMPT_KEY));
    }





    // ── Crash-loop guard: a marker that cannot be written or read ───────────

    @Test
    public void anAttemptThatCannotBeMarkedSkipsTheReplayAndKeepsTheRecord() {
        attemptWriteFails = true;

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, recordDeletes);
        assertEquals(0, notifications);
        assertEquals(1, stops);
        assertLoggedOnce("attempt marker");
    }

    @Test
    public void anAttemptThatCannotBeMarkedLeavesNoReplayInThisProcess() {
        attemptWriteFails = true;
        bootLogin.run();
        attemptWriteFails = false;

        assertTrue("a later trigger replays", bootLogin.run());
    }

    @Test
    public void anAttemptMarkerReadErrorSkipsTheReplayAndKeepsTheRecord() {
        attemptReadError = true;

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, recordDeletes);
        assertEquals(0, notifications);
        assertEquals(1, stops);
        assertLoggedOnce("attempt marker");
    }

    // A reboot, a shutdown or the package manager's kill during an update ended the replay
    @Test
    public void anAttemptFromAnEarlierBootIsStaleAndTheRecordReplays() {
        bootLogin.run();
        dieAndRestart();
        bootCount++;

        assertTrue(bootLogin.run());

        assertEquals(0, notifications);
        assertEquals(0, recordDeletes);
        assertTrue(methods().contains("LoginAccount"));
        assertEquals(BootLogin.runStamp(8, 42), store.get(ATTEMPT_KEY));
    }

    @Test
    public void anAttemptFromAnOlderVersionIsStaleAndTheRecordReplays() {
        bootLogin.run();
        dieAndRestart();
        versionCode++;

        assertTrue(bootLogin.run());

        assertEquals(0, notifications);
        assertEquals(0, recordDeletes);
        assertTrue(methods().contains("LoginAccount"));
        assertEquals(BootLogin.runStamp(7, 43), store.get(ATTEMPT_KEY));
    }

    // The package manager killed :statusgo mid-replay for an update: MY_PACKAGE_REPLACED
    // follows at once, with the old version's attempt marker still stored
    @Test
    public void anUpdateAfterAnAttemptOfThePreviousVersionReplaysWithoutAFailure() {
        bootLogin.run();
        dieAndRestart();
        versionCode++;

        assertTrue(BootLoginTrigger.startsBootLogin("android.intent.action.MY_PACKAGE_REPLACED",
                () -> BootLogin.startsOnBoot(true, recordStore)));
        assertTrue(bootLogin.run());

        assertEquals("LoginAccount", calls.get(calls.size() - 1).method);
        assertEquals(0, notifications);
        assertEquals(0, recordDeletes);
        assertEquals(0, stops);
        assertTrue(store.containsKey(RECORD_KEY));
        assertEquals(BootLogin.runStamp(7, 43), store.get(ATTEMPT_KEY));
    }

    @Test
    public void aFinishedBootLoginLetsTheNextRestartReplayAgain() {
        bootLogin.run();
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        dieAndRestart();

        assertTrue(bootLogin.run());

        assertEquals(2, calls.size());
        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    @Test
    public void aSecondTriggerWhileTheReplayRunsInThisProcessIsANoOp() {
        bootLogin.run();
        calls.clear();

        assertFalse(bootLogin.run());

        assertEquals("no second login attempt", 0, calls.size());
        assertEquals(0, notifications);
        assertEquals(0, recordDeletes);
        assertEquals(0, stops);
        assertTrue("first replay still pending", store.containsKey(ATTEMPT_KEY));

        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    @Test
    public void aTriggerAfterTheReplayFailedInThisProcessReplaysAgain() {
        bootLogin.run();
        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);
        store.put(RECORD_KEY, RECORD);
        calls.clear();

        assertTrue(bootLogin.run());

        assertEquals(2, calls.size());
    }

    @Test
    public void aDeliberateStopDuringTheReplayIsNotACrash() {
        bootLogin.run();

        bootLogin.onStop();
        dieAndRestart();

        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertTrue(bootLogin.run());
        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    @Test
    public void aStopWithNoReplayInThisProcessKeepsALeftoverAttempt() {
        bootLogin.run();
        dieAndRestart();

        bootLogin.onStop();

        assertTrue(store.containsKey(ATTEMPT_KEY));
    }

    @Test
    public void aFailedNodeLoginClearsTheAttempt() {
        bootLogin.run();

        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);

        assertFalse(store.containsKey(ATTEMPT_KEY));
    }

    @Test
    public void aRejectedInitializeApplicationClearsTheAttempt() {
        responses.put("InitializeApplication", "{\"error\":\"bad\"}");

        bootLogin.run();

        assertFalse(store.containsKey(ATTEMPT_KEY));
    }

    @Test
    public void aTimedOutBootLoginClearsTheAttempt() {
        bootLogin.run();

        scheduled.run();

        assertTimedOutOnce();
        assertFalse(store.containsKey(ATTEMPT_KEY));
    }

    @Test
    public void aNewRecordWriteClearsAnUnfinishedAttempt() {
        bootLogin.run();
        dieAndRestart();

        assertTrue(BootLogin.writeFromUi(recordStore, RECORD));

        assertTrue(bootLogin.run());
        assertEquals(0, notifications);
    }

    @Test
    public void aFailedRecordWriteKeepsTheAttempt() {
        bootLogin.run();
        recordWriteFails = true;

        assertFalse(BootLogin.writeFromUi(recordStore, RECORD));

        assertTrue(store.containsKey(ATTEMPT_KEY));
    }


    // ── Crash-loop guard: replays per boot ───────────────────────────────────

    /** A replay whose messenger starts, so its attempt ends, then the process dies. */
    private void replayThenDieAfterTheMessengerStarted() {
        assertTrue(bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        assertFalse("attempt ended", store.containsKey(ATTEMPT_KEY));
        dieAndRestart();
    }

    @Test
    public void aReplayThatKeepsDyingAfterTheMessengerStartedStopsAtTheCap() {
        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT; i++) replayThenDieAfterTheMessengerStarted();

        assertFalse(bootLogin.run());

        assertEquals("no login attempt", 0, calls.size());
        assertEquals("record kept", RECORD, store.get(RECORD_KEY));
        assertEquals(0, recordDeletes);
        assertEquals(1, notifications);
        assertEquals(1, stops);
        assertEquals("no kill loop", 0, processEnds);
        assertLoggedOnce("replays in this boot");
    }

    @Test
    public void theReplayCapNotifiesOnlyOnce() {
        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT; i++) replayThenDieAfterTheMessengerStarted();
        bootLogin.run();
        dieAndRestart();

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(1, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    @Test
    public void aNewBootResetsTheReplayCount() {
        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT; i++) replayThenDieAfterTheMessengerStarted();
        bootLogin.run();
        dieAndRestart();
        bootCount++;

        assertTrue(bootLogin.run());

        assertTrue(methods().contains("LoginAccount"));
    }

    @Test
    public void aNewVersionResetsTheReplayCount() {
        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT; i++) replayThenDieAfterTheMessengerStarted();
        versionCode++;

        assertTrue(bootLogin.run());
    }

    @Test
    public void aUiLoginResetsTheReplayCount() {
        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT; i++) replayThenDieAfterTheMessengerStarted();

        bootLogin.onNodeLogin(OTHER_NODE_LOGIN_OK);

        assertFalse(store.containsKey(REPLAYS_KEY));
        assertTrue(bootLogin.run());
        assertEquals(0, notifications);
    }

    @Test
    public void theBootLoginsOwnNodeLoginKeepsTheReplayCount() {
        bootLogin.run();

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertTrue(store.containsKey(REPLAYS_KEY));
    }

    @Test
    public void aFailedUiLoginKeepsTheReplayCount() {
        replayThenDieAfterTheMessengerStarted();

        bootLogin.onNodeLogin(OTHER_NODE_LOGIN_FAILED);

        assertTrue(store.containsKey(REPLAYS_KEY));
    }

    // A resumed session (the UI adopted the boot login) rewrites the record: not a UI login
    @Test
    public void aResumedSessionsRecordWriteKeepsTheReplayCount() {
        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT; i++) replayThenDieAfterTheMessengerStarted();

        assertTrue(BootLogin.writeFromUi(recordStore, RECORD));

        assertFalse(bootLogin.run());
        assertEquals(0, calls.size());
    }

    /**
     * A replay whose messenger starts, then after `uptimeMs` of elapsedRealtime the service
     * handles a signal or call, then the process dies. No timer fires.
     */
    private void replayThenActiveThenDieAfter(long uptimeMs) {
        assertTrue(bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        elapsedMs += uptimeMs;
        bootLogin.onSessionActivity();
        dieAndRestart();
    }

    /**
     * A replay whose process dies 5 s after its messenger started, then the phone dozes for
     * 15 min of elapsedRealtime before the sticky restart (scheduled on uptime) runs.
     */
    private void replayThenDieQuicklyThenDoze() {
        assertTrue(bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        elapsedMs += 5_000L;
        bootLogin.onSessionActivity();
        dieAndRestart();
        elapsedMs += 15 * 60_000L;
    }

    /** A replay whose process dies seconds after its messenger started (sticky backoff). */
    private void replayThenDieQuickly() {
        replayThenActiveThenDieAfter(5_000L);
    }

    @Test
    public void quickDeathsSeparatedByALongDozeHitTheCapAndNotify() {
        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT; i++) replayThenDieQuicklyThenDoze();

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(1, notifications);
    }

    @Test
    public void replaysThatEachRanHealthyForTenMinutesKeepReplaying() {
        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT; i++) {
            replayThenActiveThenDieAfter(BootLogin.HEALTHY_SESSION_MS);
        }

        assertTrue(bootLogin.run());

        assertEquals(0, notifications);
        assertTrue(methods().contains("LoginAccount"));
    }

    @Test
    public void aHealthySessionLetsTheNextThreeReplaysRun() {
        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT - 1; i++) replayThenDieQuickly();
        replayThenActiveThenDieAfter(BootLogin.HEALTHY_SESSION_MS);

        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT; i++) {
            assertTrue("replay " + (i + 1) + " after the healthy session", bootLogin.run());
            bootLogin.onNodeLogin(NODE_LOGIN_OK);
            elapsedMs += 5_000L;
            dieAndRestart();
        }

        assertFalse("quick deaths hit the cap again", bootLogin.run());
        assertEquals(1, notifications);
    }

    @Test
    public void aHealthySessionResetsTheCountWhileItIsAlive() {
        assertTrue(bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        assertTrue(store.containsKey(REPLAYS_KEY));

        elapsedMs += BootLogin.HEALTHY_SESSION_MS + 1_000L;
        bootLogin.onSessionActivity();

        assertFalse(store.containsKey(REPLAYS_KEY));
    }

    @Test
    public void aHealthySessionResetsTheCountOnce() {
        assertTrue(bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        elapsedMs += BootLogin.HEALTHY_SESSION_MS;
        bootLogin.onSessionActivity();
        store.put(REPLAYS_KEY, BootLogin.runStamp(7, 42) + "#2");

        elapsedMs += 60_000L;
        bootLogin.onSessionActivity();

        assertEquals(BootLogin.runStamp(7, 42) + "#2", store.get(REPLAYS_KEY));
        assertLoggedOnce("I: boot login: the session ran");
    }

    @Test
    public void aSecondBootLoginInTheSameProcessResetsTheCountAgain() {
        assertTrue(bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        elapsedMs += BootLogin.HEALTHY_SESSION_MS;
        bootLogin.onSessionActivity();
        assertFalse(store.containsKey(REPLAYS_KEY));

        assertTrue("the next boot login in this process", bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        assertEquals(BootLogin.runStamp(7, 42) + "#1", store.get(REPLAYS_KEY));
        elapsedMs += BootLogin.HEALTHY_SESSION_MS;
        bootLogin.onSessionActivity();

        assertFalse(store.containsKey(REPLAYS_KEY));
    }

    @Test
    public void activityBeforeTenMinutesKeepsTheCount() {
        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT; i++) {
            replayThenActiveThenDieAfter(BootLogin.HEALTHY_SESSION_MS - 1_000L);
        }

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(1, notifications);
    }

    @Test
    public void activityBeforeTheMessengerStartedKeepsTheCount() {
        assertTrue(bootLogin.run());
        elapsedMs += BootLogin.HEALTHY_SESSION_MS;

        bootLogin.onSessionActivity();

        assertEquals(BootLogin.runStamp(7, 42) + "#1", store.get(REPLAYS_KEY));
    }

    @Test
    public void activityWithoutABootLoginKeepsTheCount() {
        store.put(REPLAYS_KEY, BootLogin.runStamp(7, 42) + "#2");
        elapsedMs += BootLogin.HEALTHY_SESSION_MS;

        bootLogin.onSessionActivity();

        assertEquals(BootLogin.runStamp(7, 42) + "#2", store.get(REPLAYS_KEY));
    }

    @Test
    public void quickDeathsHitTheCap() {
        for (int i = 0; i < BootLogin.MAX_REPLAYS_PER_BOOT; i++) replayThenDieQuickly();

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(1, notifications);
    }

    @Test
    public void aMessengerRejectedTwiceWithAUiBoundArmsNoHealthySession() {
        assertTrue(bootLogin.run());
        uiBound = true;
        failingMessengerStarts = 2;

        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        elapsedMs += BootLogin.HEALTHY_SESSION_MS + 1_000L;
        bootLogin.onSessionActivity();

        assertEquals(BootLogin.runStamp(7, 42) + "#1", store.get(REPLAYS_KEY));
    }

    @Test
    public void aMessengerStartedOnTheRetryArmsTheHealthySession() {
        assertTrue(bootLogin.run());
        failingMessengerStarts = 1;

        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        elapsedMs += BootLogin.HEALTHY_SESSION_MS;
        bootLogin.onSessionActivity();

        assertFalse(store.containsKey(REPLAYS_KEY));
    }

    @Test
    public void aReplayEntryFromAPreviousBootIsIgnored() {
        store.put(REPLAYS_KEY, BootLogin.runStamp(6, 42) + "#3");

        assertTrue(bootLogin.run());

        assertEquals(BootLogin.runStamp(7, 42) + "#1", store.get(REPLAYS_KEY));
    }

    @Test
    public void elapsedTimeAloneDoesNotResetAStoredCount() {
        store.put(REPLAYS_KEY, BootLogin.runStamp(7, 42) + "#2");
        elapsedMs += BootLogin.HEALTHY_SESSION_MS;

        assertTrue(bootLogin.run());
        assertEquals(BootLogin.runStamp(7, 42) + "#3", store.get(REPLAYS_KEY));
        dieAndRestart();
        elapsedMs += BootLogin.HEALTHY_SESSION_MS;

        assertFalse("capped", bootLogin.run());
        assertEquals(0, calls.size());
    }

    @Test
    public void armsNoHealthyTimer() {
        assertTrue(bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(0, otherSchedules);
    }

    @Test
    public void aUiLoginBufferedWhileLoginAccountRanResetsTheReplayCount() {
        replayThenDieAfterTheMessengerStarted();
        nodeLoginsDuringLoginAccount.add(OTHER_NODE_LOGIN_OK);

        assertTrue(bootLogin.run());

        assertFalse(store.containsKey(REPLAYS_KEY));
    }

    @Test
    public void aUiLoginBufferedBeforeARejectedAnswerResetsTheReplayCount() {
        replayThenDieAfterTheMessengerStarted();
        nodeLoginsDuringLoginAccount.add(OTHER_NODE_LOGIN_OK);
        responses.put("LoginAccount", "{\"error\":\"already logged in\"}");

        assertFalse(bootLogin.run());

        assertFalse(store.containsKey(REPLAYS_KEY));
    }

    @Test
    public void theBootLoginsOwnBufferedNodeLoginKeepsTheReplayCount() {
        nodeLoginsDuringLoginAccount.add(NODE_LOGIN_OK);

        assertTrue(bootLogin.run());

        assertTrue(store.containsKey(REPLAYS_KEY));
    }

    @Test
    public void anAttemptMarkerThatCannotBeWrittenUsesNoReplay() {
        attemptWriteFails = true;

        assertFalse(bootLogin.run());

        assertFalse(store.containsKey(REPLAYS_KEY));
    }

    @Test
    public void aReplayCountThatCannotBeWrittenLeavesNoAttemptMarker() {
        replaysWriteFails = true;

        assertFalse(bootLogin.run());

        assertFalse(store.containsKey(ATTEMPT_KEY));
    }

    @Test
    public void aReplayCountReadErrorSkipsTheReplayAndKeepsTheRecord() {
        replaysReadError = true;

        assertFalse(bootLogin.run());

        assertStoreErrorKeptTheRecord();
        assertLoggedOnce("replay count");
    }

    @Test
    public void aReplayCountThatCannotBeWrittenSkipsTheReplayAndKeepsTheRecord() {
        replaysWriteFails = true;

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);
        assertEquals(1, stops);
    }

    // ── Nothing to replay: stop, no notification ─────────────────────────────

    @Test
    public void noRecordDoesNothingAndStops() {
        store.remove(RECORD_KEY);

        assertFalse(bootLogin.run());

        assertNothingToReplay();
    }

    @Test
    public void noCredentialDeletesTheOrphanedRecordAndStops() {
        store.remove(KEY_UID);

        assertFalse(bootLogin.run());

        assertNothingToReplay();
        assertNull("orphaned record deleted", store.get(RECORD_KEY));
    }

    @Test
    public void credentialThatIsNotADekDeletesTheOrphanedRecord() {
        store.put(KEY_UID, "my password");

        assertFalse(bootLogin.run());

        assertNothingToReplay();
        assertNull("orphaned record deleted", store.get(RECORD_KEY));
        assertEquals("my password", store.get(KEY_UID));
    }

    // A tagged DEK that can't be one is a corrupt credential, not "Stay logged in" turned off
    @Test
    public void taggedDekOfTheWrongLengthFailsTheBootLogin() {
        assertMalformedTaggedDekFails("dek:123");
    }

    @Test
    public void taggedDekThatIsNotHexFailsTheBootLogin() {
        assertMalformedTaggedDekFails("dek:" + DEK_HEX.replace('a', 'z'));
    }

    private void assertMalformedTaggedDekFails(String malformed) {
        store.put(KEY_UID, malformed);

        assertFalse(bootLogin.run());

        assertEquals("credential untouched", malformed, store.get(KEY_UID));
        assertFailedOnceWhateverTheCredential();
    }

    @Test
    public void recordFromAnOlderAppVersionIsReplayedNotFailed() {
        store.put(RECORD_KEY, RECORD.replace("\"versionCode\":42", "\"versionCode\":1"));

        assertTrue(bootLogin.run());

        assertEquals(0, notifications);
        assertEquals(0, stops);
    }

    @Test
    public void aUiRestartingAfterAnInterruptedLoginSkipsTheReplayAndKeepsTheRecord() {
        uiRestartAfterInterruptedLogin = true;

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(0, loginStateQueries);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertEquals(0, notifications);
        assertEquals(0, stops);
        assertEquals(1, logs.size());
    }


    @Test
    public void doesNotStopWhileAUiIsBound() {
        store.remove(RECORD_KEY);
        uiBound = true;

        assertFalse(bootLogin.run());

        assertEquals(0, stops);
    }

    // ── Failures: delete the record, stop, one notification ──────────────────

    @Test
    public void unreadableRecordFails() {
        store.put(RECORD_KEY, "{not json");

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertFailedOnce();
    }

    @Test
    public void recordMissingTheLoginRequestFails() {
        store.put(RECORD_KEY, "{\"version\":1,\"keyUid\":\"" + KEY_UID + "\",\"initRequest\":{}}");

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertFailedOnce();
    }

    @Test
    public void recordStoreErrorKeepsTheRecord() {
        recordUnreadable = true;

        assertFalse(bootLogin.run());

        assertStoreErrorKeptTheRecord();
    }

    @Test
    public void credentialStoreErrorKeepsTheRecord() {
        credentialUnreadable = true;

        assertFalse(bootLogin.run());

        assertStoreErrorKeptTheRecord();
    }

    @Test
    public void recordPresenceStoreErrorKeepsTheRecord() {
        recordPresenceError = true;

        assertFalse(bootLogin.run());

        assertStoreErrorKeptTheRecord();
    }

    @Test
    public void credentialPresenceStoreErrorKeepsTheRecord() {
        credentialPresenceError = true;

        assertFalse(bootLogin.run());

        assertStoreErrorKeptTheRecord();
    }

    @Test
    public void storeErrorDoesNotStopWhileAUiIsBound() {
        uiBound = true;
        recordUnreadable = true;

        assertFalse(bootLogin.run());

        assertEquals(0, stops);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    @Test
    public void recordWipedAsUndecryptableFails() {
        recordBlobCorrupt = true;

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertFailedOnce();
    }

    @Test
    public void credentialWipedAsUndecryptableFails() {
        credentialBlobCorrupt = true;

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertNull("the store wiped the undecryptable credential", store.get(KEY_UID));
        assertFailedOnceWhateverTheCredential();
    }

    @Test
    public void invalidatedStoreKeyFailsAndTheStoreWipesTheCredentialToo() {
        keyInvalidated = true;

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertNull("wipeAll took the credential with it", store.get(KEY_UID));
        assertFailedOnceWhateverTheCredential();
    }

    @Test
    public void halfRecordPairFails() {
        recordHalfPair = true;

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertFailedOnce();
    }

    @Test
    public void halfCredentialPairFails() {
        credentialHalfPair = true;

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertNull(store.get(RECORD_KEY));
        assertEquals(1, stops);
        assertEquals(1, notifications);
    }

    @Test
    public void storeErrorIsLoggedAsAStoreError() {
        recordUnreadable = true;

        bootLogin.run();

        assertLoggedOnce("store error");
        assertEquals(0, countLogs("boot login failed"));
    }

    @Test
    public void wipedEntryIsLoggedAsUndecryptable() {
        recordBlobCorrupt = true;

        bootLogin.run();

        assertLoggedOnce("undecryptable");
        assertEquals(0, countLogs("store error"));
    }

    @Test
    public void halfPairIsLoggedAsUndecryptable() {
        credentialHalfPair = true;

        bootLogin.run();

        assertLoggedOnce("undecryptable");
        assertEquals(0, countLogs("store error"));
    }

    private int countLogs(String phrase) {
        int n = 0;
        for (String line : logs) if (line.contains(phrase)) n++;
        return n;
    }

    @Test
    public void rejectedInitFailsAndSkipsTheLogin() {
        responses.put("InitializeApplication", "{\"error\":\"init failed\"}");

        assertFalse(bootLogin.run());

        assertEquals(1, calls.size());
        assertEquals("InitializeApplication", calls.get(0).method);
        assertFailedOnce();
    }

    @Test
    public void rejectedLoginFails() {
        responses.put("LoginAccount", "{\"error\":\"bad request\"}");

        assertFalse(bootLogin.run());

        assertEquals(2, calls.size());
        assertFailedOnce();
    }

    @Test
    public void unparsableStatusGoResponseFails() {
        responses.put("InitializeApplication", "not json");

        assertFalse(bootLogin.run());

        assertFailedOnce();
    }

    @Test
    public void nodeLoginWithAnErrorFails() {
        bootLogin.run();

        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);

        assertFailedOnce();
        assertEquals(0, pauses);
    }

    @Test
    public void timeoutWithNoUiDeletesTheRecordNotifiesAndEndsTheProcess() {
        bootLogin.run();
        final Runnable timeout = scheduled;

        timeout.run();

        assertTimedOutOnce();
    }

    // status-go is still running the boot login (database migrations after an update can
    // outlast the timeout): ending the process would leave the database dirty for good
    @Test
    public void timeoutWhileTheBootLoginIsStillInProgressKeepsWaiting() {
        bootLogin.run();
        final Runnable timeout = scheduled;
        scheduled = null;
        responses.put("GetLoginState", "{\"state\":\"inProgress\",\"seq\":1}");

        timeout.run();

        assertEquals(0, notifications);
        assertEquals(0, processEnds);
        assertEquals(0, stops);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertTrue(store.containsKey(ATTEMPT_KEY));
        assertEquals("re-armed", timeout, scheduled);
        assertEquals(BootLogin.LOGIN_TIMEOUT_MS, scheduledDelayMs);

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertTrue(methods().contains("CallPrivateRPC"));
        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertNull(scheduled);
    }

    // Logged in by the boot login with its node.login missed: waiting would re-arm forever
    @Test
    public void timeoutWithTheBootLoginLoggedInStartsTheMessenger() {
        bootLogin.run();
        final Runnable timeout = scheduled;
        scheduled = null;
        responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":1,\"account\":{}}");

        timeout.run();

        assertEquals(Arrays.asList("InitializeApplication", "LoginAccount", "CallPrivateRPC", "PauseServices"),
                events);
        assertNull("not re-armed", scheduled);
        assertEquals(0, notifications);
        assertEquals(0, processEnds);
        assertEquals(0, stops);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertFalse(store.containsKey(ATTEMPT_KEY));

        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        assertEquals("the late node.login starts nothing more", 1,
                Collections.frequency(methods(), "CallPrivateRPC"));
    }

    // status-go's answer can't be read: nothing says the boot login is gone
    @Test
    public void timeoutWithAnUnreadableLoginStateKeepsWaiting() {
        bootLogin.run();
        final Runnable timeout = scheduled;
        scheduled = null;
        responses.put("GetLoginState", "{\"error\":\"no backend\"}");

        timeout.run();

        assertKeptWaiting(timeout);
    }

    // Logged out while it runs: status-go still tears it down
    @Test
    public void timeoutWhileTheBootLoginTearsDownKeepsWaiting() {
        bootLogin.run();
        final Runnable timeout = scheduled;
        scheduled = null;
        responses.put("GetLoginState", "{\"state\":\"none\",\"seq\":1,\"endingLoggedOut\":true}");

        timeout.run();

        assertKeptWaiting(timeout);
    }

    // The boot login was logged out and a newer login runs: abandoned, nothing failed
    @Test
    public void timeoutWithANewerLoginLoggedInAbandonsTheBootLogin() {
        assertAbandonedAtTheTimeout("{\"state\":\"loggedIn\",\"seq\":2,\"account\":{}}");
    }

    @Test
    public void timeoutWithANewerLoginInProgressAbandonsTheBootLogin() {
        assertAbandonedAtTheTimeout("{\"state\":\"inProgress\",\"seq\":2}");
    }

    @Test
    public void timeoutWithANewerLoginEndedAbandonsTheBootLogin() {
        assertAbandonedAtTheTimeout("{\"state\":\"none\",\"seq\":2}");
    }

    private void assertAbandonedAtTheTimeout(String loginState) {
        bootLogin.run();
        final Runnable timeout = scheduled;
        scheduled = null;
        responses.put("GetLoginState", loginState);

        timeout.run();

        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);
        assertEquals(0, processEnds);
        assertEquals(0, stops);
        assertNull("not re-armed", scheduled);
        assertFalse("the attempt ended", store.containsKey(ATTEMPT_KEY));

        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);

        // No replay left running: a later trigger replays
        responses.put("GetLoginState", "{\"state\":\"none\",\"seq\":2}");
        assertTrue("a later trigger replays", bootLogin.run());
    }

    private void assertKeptWaiting(Runnable timeout) {
        assertEquals(0, notifications);
        assertEquals(0, processEnds);
        assertEquals(0, stops);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals("re-armed", timeout, scheduled);
        assertEquals(BootLogin.LOGIN_TIMEOUT_MS, scheduledDelayMs);
    }

    @Test
    public void timeoutWithTheBootLoginNoLongerInProgressTimesOut() {
        bootLogin.run();
        responses.put("GetLoginState", "{\"state\":\"none\",\"seq\":1}");

        scheduled.run();

        assertTimedOutOnce();
    }

    @Test
    public void theTimeoutReadsTheLoginStateOffTheTimerThread() {
        runBackgroundInline = false;
        bootLogin.run();
        final int queries = loginStateQueries;

        scheduled.run();

        assertEquals(queries, loginStateQueries);
        assertEquals(0, processEnds);
        runBackground();
        assertTimedOutOnce();
    }

    // The failure is queued: a UI login completing before it runs owns the session and the record
    @Test
    public void aNodeLoginErrorSupersededByANewerLoginBeforeItsCleanupKeepsTheNewRecord() {
        runBackgroundInline = false;
        bootLogin.run();
        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);
        responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":2,\"account\":{}}");
        final String uiRecord = RECORD.replace("\"kdfIterations\":3200", "\"kdfIterations\":3201");
        store.put(RECORD_KEY, uiRecord);

        runBackground();

        assertEquals(uiRecord, store.get(RECORD_KEY));
        assertEquals(0, recordDeletes);
        assertEquals(0, notifications);
        assertEquals(0, stops);
        assertEquals(0, processEnds);
        assertFalse("the attempt ended", store.containsKey(ATTEMPT_KEY));
        assertLoggedOnce("boot login abandoned: a newer login (seq 2)");
    }

    @Test
    public void aBufferedNodeLoginErrorSupersededBeforeItsCleanupKeepsTheNewRecord() {
        runBackgroundInline = false;
        nodeLoginsDuringLoginAccount.add(NODE_LOGIN_FAILED);
        bootLogin.run();
        responses.put("GetLoginState", "{\"state\":\"inProgress\",\"seq\":2}");

        runBackground();

        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);
        assertEquals(0, stops);
        assertFalse("the attempt ended", store.containsKey(ATTEMPT_KEY));
    }

    @Test
    public void aQueuedNodeLoginErrorOfTheLatestLoginStillFails() {
        runBackgroundInline = false;
        bootLogin.run();
        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);
        responses.put("GetLoginState", "{\"state\":\"none\",\"seq\":1}");

        runBackground();

        assertFailedOnce();
    }

    // Nothing says a newer login owns the session yet: the cleanup waits for a readable state
    @Test
    public void aNodeLoginErrorWithAnUnreadableLoginStateDefersTheCleanup() {
        bootLogin.run();
        responses.put("GetLoginState", "{\"error\":\"no backend\"}");

        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);

        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, recordDeletes);
        assertEquals(0, notifications);
        assertEquals(0, stops);
        assertEquals("one recheck pending", 1, otherScheduled.size());
    }

    @Test
    public void aDeferredNodeLoginErrorFindingANewerLoginKeepsIt() {
        bootLogin.run();
        responses.put("GetLoginState", "{\"error\":\"no backend\"}");
        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);
        responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":2,\"account\":{}}");

        otherScheduled.remove(0).run();

        assertTheNewerLoginKeptTheSession();
        assertTrue(otherScheduled.isEmpty());
        assertLoggedOnce("boot login abandoned: a newer login (seq 2)");
    }

    @Test
    public void aDeferredNodeLoginErrorFailsOnceTheStateShowsNoNewerLogin() {
        bootLogin.run();
        responses.put("GetLoginState", "{\"error\":\"no backend\"}");
        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);

        otherScheduled.remove(0).run();
        assertEquals("still unreadable: checks again", 1, otherScheduled.size());
        assertEquals(RECORD, store.get(RECORD_KEY));
        responses.put("GetLoginState", "{\"state\":\"none\",\"seq\":1}");
        otherScheduled.remove(0).run();

        assertFailedOnce();
        assertTrue(otherScheduled.isEmpty());
    }

    // Still unreadable after OWNERSHIP_RECHECK_LIMIT rechecks: as with no newer login, it fails
    @Test
    public void aNodeLoginErrorStillUnreadableAfterTheRecheckLimitFails() {
        bootLogin.run();
        responses.put("GetLoginState", "{\"error\":\"no backend\"}");
        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);

        for (int i = 1; i < BootLogin.OWNERSHIP_RECHECK_LIMIT; i++) {
            otherScheduled.remove(0).run();
            assertEquals("recheck " + i + ": checks again", 1, otherScheduled.size());
            assertEquals(RECORD, store.get(RECORD_KEY));
        }
        otherScheduled.remove(0).run();

        assertFailedOnce();
        assertTrue("no recheck left", otherScheduled.isEmpty());
    }

    // A UI bound since may have written the record: it stays, the attempt still ends
    @Test
    public void aNodeLoginErrorStillUnreadableAfterTheRecheckLimitKeepsTheRecordOfABoundUi() {
        bootLogin.run();
        responses.put("GetLoginState", "{\"error\":\"no backend\"}");
        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);
        for (int i = 1; i < BootLogin.OWNERSHIP_RECHECK_LIMIT; i++) {
            otherScheduled.remove(0).run();
        }
        uiBound = true;

        otherScheduled.remove(0).run();

        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, recordDeletes);
        assertEquals(0, stops);
        assertFalse("attempt marker cleared", store.containsKey(ATTEMPT_KEY));
        assertTrue("no recheck left", otherScheduled.isEmpty());
        assertLoggedOnce("boot login failed: node.login error");
    }

    @Test
    public void aStopCancelsADeferredNodeLoginErrorCleanup() {
        bootLogin.run();
        responses.put("GetLoginState", "{\"error\":\"no backend\"}");
        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);
        final Runnable recheck = otherScheduled.get(0);
        responses.put("GetLoginState", "{\"state\":\"none\",\"seq\":1}");

        bootLogin.onStop();
        recheck.run();

        assertTrue(otherScheduled.isEmpty());
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);
        assertEquals(0, stops);
    }

    @Test
    public void lateNodeLoginAfterTheTimeoutDoesNotNotifyAgain() {
        bootLogin.run();
        final Runnable timeout = scheduled;
        timeout.run();

        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);
        timeout.run();

        assertTimedOutOnce();
    }

    @Test
    public void timeoutWithAVisibleUiNeitherEndsTheProcessNorNotifies() {
        bindUiOnCall = "LoginAccount";
        uiVisibleOnBind = true;
        bootLogin.run();
        final Runnable timeout = scheduled;

        timeout.run();

        assertEquals(0, processEnds);
        assertEquals(0, stops);
        assertEquals(0, notifications);
        assertNull("boot-login record deleted", store.get(RECORD_KEY));
        assertEquals(CREDENTIAL, store.get(KEY_UID));
    }

    @Test
    public void lateSuccessAfterTheTimeoutWithAUiBoundIsLeftToTheUi() {
        bindUiOnCall = "LoginAccount";
        uiVisibleOnBind = true;
        bootLogin.run();
        scheduled.run();

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(0, processEnds);
        assertEquals(0, stops);
        assertEquals(0, notifications);
        assertEquals(0, pauses);
    }

    @Test
    public void failureWhileAUiIsVisibleDoesNotNotify() {
        bindUiOnCall = "LoginAccount";
        uiVisibleOnBind = true;
        responses.put("LoginAccount", "{\"error\":\"bad request\"}");

        bootLogin.run();

        assertEquals(0, notifications);
        assertEquals(0, stops);
        assertNull(store.get(RECORD_KEY));
    }

    @Test
    public void failureWhileAUiIsBoundDoesNotStop() {
        bindUiOnCall = "LoginAccount";
        responses.put("LoginAccount", "{\"error\":\"bad request\"}");

        bootLogin.run();

        assertEquals(0, stops);
        assertEquals(1, notifications);
        assertNull(store.get(RECORD_KEY));
    }

    @Test
    public void failedNodeLoginOutsideABootLoginIsIgnored() {
        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);

        assertEquals(0, notifications);
        assertEquals(0, stops);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    // ── Pause rule ───────────────────────────────────────────────────────────

    @Test
    public void nodeLoginWithNoVisibleUiPauses() {
        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(1, pauses);
    }

    @Test
    public void nodeLoginWithAVisibleUiDoesNotPause() {
        uiVisible = true;

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(0, pauses);
    }

    @Test
    public void failedNodeLoginDoesNotPause() {
        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);

        assertEquals(0, pauses);
    }

    // ── Feature flag and service starts ──────────────────────────────────────

    @Test
    public void pauseIsDroppedWhenTheUiBecomesVisibleBeforeItRuns() {
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        assertEquals(1, pauses);
        assertTrue(pauseCondition.holds());

        uiVisible = true;

        assertFalse(pauseCondition.holds());
    }

    @Test
    public void runsForTheBootActionAndForASystemRestartWithoutUi() {
        assertTrue(BootLogin.runsOnStart(true, true, false, false));
        assertTrue(BootLogin.runsOnStart(true, false, true, false));
        assertFalse(BootLogin.runsOnStart(true, false, true, true));
        assertFalse(BootLogin.runsOnStart(true, false, false, false));
    }

    @Test
    public void aSystemRestartWithTheFeatureOffKeepsTheServiceAsOnMaster() {
        assertFalse(BootLogin.runsOnStart(false, false, true, false));
        assertFalse(BootLogin.runsOnStart(false, false, true, true));
    }

    @Test
    public void featureOffRemovesTheRecordInsteadOfLoggingIn() {
        bootLogin = newBootLogin(false);

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(1, recordDeletes);
        assertEquals(1, stops);
        assertEquals(0, notifications);
    }

    @Test
    public void bootCompletedStartsTheServiceOnlyWithARecord() {
        assertTrue(BootLogin.startsOnBoot(true, recordStore));
        store.remove(RECORD_KEY);
        assertFalse(BootLogin.startsOnBoot(true, recordStore));
        assertEquals(0, recordDeletes);
    }

    @Test
    public void bootCompletedWithTheFeatureOffRemovesTheRecord() {
        assertFalse(BootLogin.startsOnBoot(false, recordStore));

        assertEquals(1, recordDeletes);
    }

    @Test
    public void aRecordBelongsToTheProfileNamedInIt() {
        assertTrue(BootLogin.recordBelongsTo(RECORD, KEY_UID));
    }

    @Test
    public void aRecordDoesNotBelongToAnotherProfile() {
        assertFalse(BootLogin.recordBelongsTo(RECORD, "0xother"));
    }

    @Test
    public void noProfileOwnsAMissingOrUnreadableRecord() {
        assertFalse(BootLogin.recordBelongsTo(RECORD, ""));
        assertFalse(BootLogin.recordBelongsTo(RECORD, null));
        assertFalse(BootLogin.recordBelongsTo(null, KEY_UID));
        assertFalse(BootLogin.recordBelongsTo("not json", KEY_UID));
        assertFalse(BootLogin.recordBelongsTo("{\"version\":1}", KEY_UID));
    }

    // A sign-out logs the backend out: the signed-out profile must not resume after a
    // phone restart, even when the UI's own record delete failed
    @Test
    public void aSucceededLogoutRemovesTheRecord() {
        BootLogin.onLogoutResponse("{\"error\":\"\",\"signalEpoch\":3}", recordStore);

        assertEquals(1, recordDeletes);
        assertNull(store.get(RECORD_KEY));
    }

    @Test
    public void aFailedLogoutKeepsTheRecord() {
        BootLogin.onLogoutResponse("{\"error\":\"logout failed\"}", recordStore);
        BootLogin.onLogoutResponse("not json", recordStore);
        BootLogin.onLogoutResponse("", recordStore);

        assertEquals(0, recordDeletes);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    // ── Boot: whether BOOT_COMPLETED starts the boot login ───────────────────

    @Test
    public void bootWithNoRecordStartsNothing() {
        store.remove(RECORD_KEY);

        assertFalse(BootLogin.startsOnBoot(true, recordStore));
    }

    @Test
    public void bootWithARecordStartsTheBootLogin() {
        assertTrue(BootLogin.startsOnBoot(true, recordStore));
    }

    @Test
    public void bootWithAHalfRecordPairStartsTheBootLoginSoItCanFail() {
        recordHalfPair = true;

        assertTrue(BootLogin.startsOnBoot(true, recordStore));
        assertEquals(0, recordDeletes);
    }

    @Test
    public void bootWithAStoreErrorStartsNothing() {
        recordPresenceError = true;

        assertFalse(BootLogin.startsOnBoot(true, recordStore));
    }

    @Test
    public void bootWithAHalfRecordPairAndTheFeatureOffRemovesIt() {
        recordHalfPair = true;

        assertFalse(BootLogin.startsOnBoot(false, recordStore));
        assertEquals(1, recordDeletes);
    }

    // ── The store's presence check, as the receiver and the service run it ───

    /** A store like SecureStorageHelper: hasCredential wipes a half pair and reports it absent. */
    private final class HalfPairWipingStore implements BootLogin.EntryStore {
        boolean halfPair;
        boolean present;
        int wipes;

        @Override
        public boolean hasIncompletePair(String account) {
            return halfPair;
        }

        @Override
        public boolean exists(String account) {
            if (halfPair) {
                halfPair = false;
                wipes++;
                return false;
            }
            return present;
        }
    }

    private BootLogin.Store recordIn(HalfPairWipingStore entries) {
        return new FakeStore() {
            @Override
            public boolean recordExists() throws BootLogin.StoreException {
                return BootLogin.entryExists(entries, RECORD_KEY);
            }
        };
    }

    @Test
    public void bootWithAHalfRecordPairInTheStoreStartsTheBootLoginWithoutWipingIt() {
        final HalfPairWipingStore entries = new HalfPairWipingStore();
        entries.halfPair = true;

        assertTrue(BootLogin.startsOnBoot(true, recordIn(entries)));
        assertEquals("the half pair is left for the failure path", 0, entries.wipes);
    }

    @Test
    public void bootWithARecordInTheStoreStartsTheBootLogin() {
        final HalfPairWipingStore entries = new HalfPairWipingStore();
        entries.present = true;

        assertTrue(BootLogin.startsOnBoot(true, recordIn(entries)));
    }

    @Test
    public void bootWithNothingInTheStoreStartsNothing() {
        assertFalse(BootLogin.startsOnBoot(true, recordIn(new HalfPairWipingStore())));
    }

    // ── A deliberate stop racing the replay ──────────────────────────────────

    @Test
    public void aStopBeforeTheReplayLeavesNoMarkerAndReplaysNothing() {
        bootLogin.onStop();

        assertFalse(bootLogin.run());

        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertEquals(0, calls.size());
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);
    }

    @Test
    public void aStopWhileTheReplayReadsTheStoreLeavesNoMarker() {
        stopWhileReadingTheCredential = true;

        assertFalse(bootLogin.run());

        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertEquals(0, calls.size());
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);
    }

    // ── The messenger start after the boot login ─────────────────────────────

    @Test
    public void successfulNodeLoginOfABootLoginStartsTheMessengerOnce() throws Exception {
        assertTrue(bootLogin.run());

        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        final List<String> methods = methods();
        assertEquals(1, java.util.Collections.frequency(methods, "CallPrivateRPC"));
        final JSONObject rpc = calls.get(methods.indexOf("CallPrivateRPC")).singleArg();
        assertEquals("wakuext_startMessenger", rpc.getString("method"));
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertEquals(0, notifications);
        assertEquals(0, stops);
    }

    @Test
    public void theMessengerStartsOffTheSignalThreadWithTheAttemptStillMarked() {
        runBackgroundInline = false;
        assertTrue(bootLogin.run());

        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        assertFalse(methods().contains("CallPrivateRPC"));
        assertTrue("a crash in the start still counts as the boot login's",
                store.containsKey(ATTEMPT_KEY));

        runBackground();
        assertTrue(methods().contains("CallPrivateRPC"));
        assertFalse(store.containsKey(ATTEMPT_KEY));
    }

    @Test
    public void aUiLoginDoesNotStartTheMessenger() {
        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertFalse(methods().contains("CallPrivateRPC"));
    }

    @Test
    public void failedNodeLoginOfABootLoginDoesNotStartTheMessenger() {
        assertTrue(bootLogin.run());

        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);

        assertFalse(methods().contains("CallPrivateRPC"));
    }

    private static final String MESSENGER_START_ERROR =
            "{\"jsonrpc\":\"2.0\",\"id\":1,\"error\":{\"code\":-32000,\"message\":\"boom\"}}";

    @Test
    public void aMessengerStartErrorIsRetriedOnce() {
        failingMessengerStarts = 1;
        assertTrue(bootLogin.run());

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(2, java.util.Collections.frequency(methods(), "CallPrivateRPC"));
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);
        assertEquals(0, processEnds);
        assertFalse(store.containsKey(ATTEMPT_KEY));
    }

    // A logged-in node must not live on in a cached process behind the failure notification
    @Test
    public void aMessengerStartThatFailsTwiceWithNoUiEndsTheProcess() {
        responses.put("CallPrivateRPC", MESSENGER_START_ERROR);
        assertTrue(bootLogin.run());
        responses.put("GetLoginState", LOGGED_IN_AS_THE_BOOT_LOGIN);

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(2, java.util.Collections.frequency(methods(), "CallPrivateRPC"));
        assertTimedOutOnce();
        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertLoggedOnce("boot login failed");
    }

    @Test
    public void anEmptyMessengerStartResponseTwiceEndsTheProcess() {
        responses.put("CallPrivateRPC", "");
        assertTrue(bootLogin.run());
        responses.put("GetLoginState", LOGGED_IN_AS_THE_BOOT_LOGIN);

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertTimedOutOnce();
    }

    // The session goes on under the bound UI, which starts the messenger when it attaches
    @Test
    public void aMessengerStartThatFailsTwiceWithAUiBoundKeepsTheRecord() {
        responses.put("CallPrivateRPC", MESSENGER_START_ERROR);
        assertTrue(bootLogin.run());
        uiBound = true;

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);
        assertEquals(0, processEnds);
        assertEquals(0, stops);
        assertFalse(store.containsKey(ATTEMPT_KEY));
    }

    private static final String LOGGED_IN_AS_THE_BOOT_LOGIN = "{\"state\":\"loggedIn\",\"seq\":1,\"account\":{}}";

    private void assertTheNewerLoginKeptTheSession() {
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, recordDeletes);
        assertEquals(0, notifications);
        assertEquals(0, stops);
        assertEquals(0, processEnds);
        assertFalse("the attempt ended", store.containsKey(ATTEMPT_KEY));
    }

    // The messenger start is queued: the UI signing the boot login out and logging in meanwhile owns the session
    @Test
    public void aQueuedMessengerStartOfABootLoginANewerLoginReplacedStartsNothing() {
        runBackgroundInline = false;
        assertTrue(bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        responses.put("GetLoginState", "{\"state\":\"inProgress\",\"seq\":2}");

        runBackground();

        assertFalse(methods().contains("CallPrivateRPC"));
        assertTheNewerLoginKeptTheSession();
        assertLoggedOnce("boot login abandoned: a newer login (seq 2)");
    }

    @Test
    public void aQueuedMessengerStartOfABootLoginSignedOutStartsNothing() {
        runBackgroundInline = false;
        assertTrue(bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        responses.put("GetLoginState", "{\"state\":\"none\",\"seq\":1}");

        runBackground();

        assertFalse(methods().contains("CallPrivateRPC"));
        assertTheNewerLoginKeptTheSession();
    }

    @Test
    public void aQueuedMessengerStartOfABootLoginStillTearingDownStartsNothing() {
        runBackgroundInline = false;
        assertTrue(bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":1,\"endingLoggedOut\":true}");

        runBackground();

        assertFalse(methods().contains("CallPrivateRPC"));
        assertTheNewerLoginKeptTheSession();
    }

    @Test
    public void aMessengerStartFailingTwiceUnderANewerLoginKeepsThatLogin() {
        responses.put("CallPrivateRPC", MESSENGER_START_ERROR);
        assertTrue(bootLogin.run());
        responses.put("GetLoginState", LOGGED_IN_AS_THE_BOOT_LOGIN);
        loginStateOnMessengerStart = "{\"state\":\"inProgress\",\"seq\":2}";

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(2, Collections.frequency(methods(), "CallPrivateRPC"));
        assertTheNewerLoginKeptTheSession();
        assertLoggedOnce("boot login abandoned: a newer login (seq 2)");
    }

    @Test
    public void aMessengerStartFailingTwiceWithAnUnreadableLoginStateDefersTheCleanup() {
        responses.put("CallPrivateRPC", MESSENGER_START_ERROR);
        assertTrue(bootLogin.run());
        responses.put("GetLoginState", LOGGED_IN_AS_THE_BOOT_LOGIN);
        loginStateOnMessengerStart = "{\"error\":\"no backend\"}";

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);
        assertEquals(0, processEnds);
        assertEquals("one recheck pending", 1, otherScheduled.size());
    }

    @Test
    public void aDeferredCleanupEndsTheProcessOnceTheBootLoginStillOwnsTheSession() {
        responses.put("CallPrivateRPC", MESSENGER_START_ERROR);
        assertTrue(bootLogin.run());
        loginStateOnMessengerStart = "{\"error\":\"no backend\"}";
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        final Runnable recheck = otherScheduled.remove(0);
        responses.put("GetLoginState", "{\"error\":\"no backend\"}");

        recheck.run();
        assertEquals("still unreadable: checks again", 1, otherScheduled.size());
        assertEquals(0, processEnds);
        responses.put("GetLoginState", LOGGED_IN_AS_THE_BOOT_LOGIN);
        otherScheduled.remove(0).run();

        assertTimedOutOnce();
        assertTrue(otherScheduled.isEmpty());
    }

    @Test
    public void aDeferredCleanupStillUnreadableAfterTheRecheckLimitEndsTheProcess() {
        responses.put("CallPrivateRPC", MESSENGER_START_ERROR);
        assertTrue(bootLogin.run());
        loginStateOnMessengerStart = "{\"error\":\"no backend\"}";
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        responses.put("GetLoginState", "{\"error\":\"no backend\"}");

        for (int i = 1; i < BootLogin.OWNERSHIP_RECHECK_LIMIT; i++) {
            otherScheduled.remove(0).run();
            assertEquals("recheck " + i + ": checks again", 1, otherScheduled.size());
            assertEquals(0, processEnds);
        }
        otherScheduled.remove(0).run();

        assertTimedOutOnce();
        assertTrue("no recheck left", otherScheduled.isEmpty());
    }

    @Test
    public void aDeferredCleanupFindingANewerLoginKeepsIt() {
        responses.put("CallPrivateRPC", MESSENGER_START_ERROR);
        assertTrue(bootLogin.run());
        loginStateOnMessengerStart = "{\"error\":\"no backend\"}";
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":2,\"account\":{}}");

        otherScheduled.remove(0).run();

        assertTheNewerLoginKeptTheSession();
        assertTrue(otherScheduled.isEmpty());
    }

    @Test
    public void aDeferredCleanupWithAUiBoundLeavesTheSessionToIt() {
        responses.put("CallPrivateRPC", MESSENGER_START_ERROR);
        assertTrue(bootLogin.run());
        loginStateOnMessengerStart = "{\"error\":\"no backend\"}";
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        uiBound = true;
        responses.put("GetLoginState", LOGGED_IN_AS_THE_BOOT_LOGIN);

        otherScheduled.remove(0).run();

        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, processEnds);
        assertEquals(0, notifications);
        assertTrue(otherScheduled.isEmpty());
    }

    @Test
    public void aStopCancelsADeferredCleanup() {
        responses.put("CallPrivateRPC", MESSENGER_START_ERROR);
        assertTrue(bootLogin.run());
        loginStateOnMessengerStart = "{\"error\":\"no backend\"}";
        bootLogin.onNodeLogin(NODE_LOGIN_OK);
        final Runnable recheck = otherScheduled.get(0);
        responses.put("GetLoginState", LOGGED_IN_AS_THE_BOOT_LOGIN);

        bootLogin.onStop();
        recheck.run();

        assertTrue(otherScheduled.isEmpty());
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, processEnds);
        assertEquals(0, notifications);
    }

    // ── Round 2: an existing session, node.login attribution, destroy ────────

    @Test
    public void aBootLoginWithAUiBoundReplaysNothingAndKeepsTheRecord() {
        uiBound = true;

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(0, stops);
        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertFalse(store.containsKey(ATTEMPT_KEY));
    }

    @Test
    public void aLateBootLoginWhileLoggedInReplaysNothingAndKeepsTheRecord() {
        responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":3,\"account\":{}}");

        assertFalse(bootLogin.run());

        assertEquals(1, loginStateQueries);
        assertEquals(0, calls.size());
        assertEquals(0, stops);
        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertNull(scheduled);
    }

    @Test
    public void aBootLoginWhileALoginIsInProgressReplaysNothing() {
        responses.put("GetLoginState", "{\"state\":\"inProgress\",\"seq\":3}");

        assertFalse(bootLogin.run());
        bootLogin.onNodeLogin(OTHER_NODE_LOGIN_FAILED);

        assertEquals(0, calls.size());
        assertEquals(0, stops);
        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    @Test
    public void aLoggedInStateDoesNotFailAHalfRecordPair() {
        recordHalfPair = true;
        responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":1,\"account\":{}}");

        assertFalse(bootLogin.run());

        assertEquals(0, notifications);
        assertEquals(0, recordDeletes);
        assertEquals(0, stops);
    }

    // A late BOOT_COMPLETED after the user logged in and swiped the UI away
    @Test
    public void aLoggedInStateWithABadCredentialLeavesTheServiceRunning() {
        for (String credential : Arrays.asList(null, "dek:zz", "password")) {
            setUp();
            stops = 0;
            if (credential == null) store.remove(KEY_UID);
            else store.put(KEY_UID, credential);
            responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":1,\"account\":{}}");

            assertFalse(bootLogin.run());

            assertEquals(String.valueOf(credential), 0, stops);
            assertEquals(String.valueOf(credential), RECORD, store.get(RECORD_KEY));
        }
        assertEquals(0, notifications);
    }

    @Test
    public void aLoggedInStateWithARecordStoreErrorLeavesTheServiceRunning() {
        recordPresenceError = true;
        responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":1,\"account\":{}}");

        assertFalse(bootLogin.run());

        assertEquals(0, notifications);
        assertEquals(0, stops);
    }

    @Test
    public void aLoggedInStateDoesNotFailALeftoverAttempt() {
        bootLogin.run();
        dieAndRestart();
        responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":1,\"account\":{}}");

        assertFalse(bootLogin.run());

        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    // Nothing says the session is gone: no replay, and the service isn't stopped either
    @Test
    public void anUnknownLoginStateReplaysNothingAndKeepsTheRecord() {
        responses.put("GetLoginState", "{\"error\":\"no backend\"}");

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(0, stops);
        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    @Test
    public void aLoginRequestRejectedOverAnotherLoginIsNotAFailure() {
        responses.put("LoginAccount", "{\"error\":\"a login is already in progress\"}");

        assertFalse(bootLogin.run());

        // Another login owns the session: the service keeps running it
        assertEquals(0, stops);
        assertEquals(0, notifications);
        assertEquals(0, recordDeletes);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertNull(scheduled);
    }

    @Test
    public void aBootLoginDuringALoggedOutLoginsTeardownIsSkippedKeepingTheRecord() {
        // status-go reads none while a logged-out login tears down, and refuses every login
        replayThenDieAfterTheMessengerStarted();
        final String replays = store.get(REPLAYS_KEY);
        responses.put("GetLoginState", "{\"state\":\"none\",\"seq\":2,\"endingLoggedOut\":true}");
        responses.put("LoginAccount", "{\"error\":\"a login is already in progress\"}");

        assertFalse(bootLogin.run());

        assertEquals("nothing sent into the teardown", 0, calls.size());
        assertEquals("replay count unchanged", replays, store.get(REPLAYS_KEY));
        // As for a login in progress: the teardown ends on its own, nothing to stop
        assertEquals(0, stops);
        assertEquals(0, notifications);
        assertEquals(0, recordDeletes);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertNull(scheduled);
    }

    @Test
    public void aLoginRequestRejectedBusyHandsItsReplayBack() {
        replayThenDieAfterTheMessengerStarted();
        final String replays = store.get(REPLAYS_KEY);
        responses.put("LoginAccount", "{\"error\":\"a login is already in progress\"}");

        assertFalse(bootLogin.run());

        assertEquals(replays, store.get(REPLAYS_KEY));
    }

    @Test
    public void aLoginRequestRejectedBusyKeepsAUiLoginsReset() {
        replayThenDieAfterTheMessengerStarted();
        responses.put("LoginAccount", "{\"error\":\"a login is already in progress\"}");
        runBackgroundInline = false;
        nodeLoginsDuringLoginAccount.add(OTHER_NODE_LOGIN_OK);

        assertFalse(bootLogin.run());
        runBackground();

        assertFalse("the UI login's reset stands", store.containsKey(REPLAYS_KEY));
    }

    @Test
    public void aLoginRequestRejectedBusyKeepsAResetThatLandedFirst() {
        replayThenDieAfterTheMessengerStarted();
        responses.put("LoginAccount", "{\"error\":\"a login is already in progress\"}");
        nodeLoginsDuringLoginAccount.add(OTHER_NODE_LOGIN_OK);

        assertFalse(bootLogin.run());

        assertFalse("the UI login's reset stands", store.containsKey(REPLAYS_KEY));
    }

    @Test
    public void aLoginRequestRejectedAsAlreadyLoggedInIsNotAFailure() {
        responses.put("LoginAccount", "{\"error\":\"already logged in\"}");

        assertFalse(bootLogin.run());

        // Another login owns the session: the service keeps running it
        assertEquals(0, stops);
        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertFalse(store.containsKey(ATTEMPT_KEY));
    }

    @Test
    public void aNodeLoginOfAnotherLoginIsNotTheBootLoginsOutcome() {
        bootLogin.run();

        bootLogin.onNodeLogin(OTHER_NODE_LOGIN_FAILED);

        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertTrue("still waiting", store.containsKey(ATTEMPT_KEY));

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(1, java.util.Collections.frequency(methods(), "CallPrivateRPC"));
        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertNull(scheduled);
    }

    @Test
    public void onlyTheBootLoginsSeqIsItsOutcomeEvenIfTheSignalBeatsTheAnswer() {
        responses.put("GetLoginState", "{\"state\":\"none\",\"seq\":6}");
        responses.put("LoginAccount", "{\"error\":\"\",\"seq\":7}");
        bootLogin.run();

        bootLogin.onNodeLogin(NODE_LOGIN_OK.replace("\"seq\":1", "\"seq\":7"));

        assertEquals(1, java.util.Collections.frequency(methods(), "CallPrivateRPC"));
        assertNull(scheduled);
    }

    // The UI bound after the bound check and its login took the seq before the boot login's
    @Test
    public void aFailedUiLoginBeforeTheAnswerIsNotTheBootLoginsOutcome() {
        nodeLoginsDuringLoginAccount.add(OTHER_NODE_LOGIN_FAILED.replace("\"seq\":2", "\"seq\":1"));
        responses.put("LoginAccount", "{\"error\":\"\",\"seq\":2}");

        assertTrue(bootLogin.run());

        assertEquals(0, notifications);
        assertEquals(0, stops);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertTrue("still waiting", store.containsKey(ATTEMPT_KEY));
        assertTrue(scheduled != null);

        bootLogin.onNodeLogin(OTHER_NODE_LOGIN_OK);

        assertEquals(1, java.util.Collections.frequency(methods(), "CallPrivateRPC"));
        assertNull(scheduled);
    }

    @Test
    public void theBootLoginsNodeLoginBeforeTheAnswerIsMatchedOnceItArrives() {
        nodeLoginsDuringLoginAccount.add(NODE_LOGIN_OK);

        assertTrue(bootLogin.run());

        assertEquals(1, java.util.Collections.frequency(methods(), "CallPrivateRPC"));
        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertNull("no timeout left pending", scheduled);
    }

    // The pause must reach a started messenger, so it is queued after the start
    @Test
    public void theBootLoginsNodeLoginBeforeTheAnswerPausesAfterTheMessengerStart() {
        nodeLoginsDuringLoginAccount.add(NODE_LOGIN_OK);

        assertTrue(bootLogin.run());

        assertEquals(1, pauses);
        assertTrue(events.toString(),
                events.indexOf("CallPrivateRPC") >= 0
                        && events.indexOf("CallPrivateRPC") < events.indexOf("PauseServices"));
    }

    @Test
    public void anotherLoginsNodeLoginBeforeARejectedAnswerStillPauses() {
        nodeLoginsDuringLoginAccount.add(OTHER_NODE_LOGIN_OK);
        responses.put("LoginAccount", "{\"error\":\"a login is already in progress\"}");

        assertFalse(bootLogin.run());

        assertEquals(1, pauses);
    }

    @Test
    public void anEarlyNodeLoginWithAVisibleUiDoesNotPause() {
        nodeLoginsDuringLoginAccount.add(NODE_LOGIN_OK);
        uiVisible = true;

        bootLogin.run();

        assertEquals(0, pauses);
    }

    @Test
    public void theBootLoginsFailedNodeLoginBeforeTheAnswerFailsIt() {
        nodeLoginsDuringLoginAccount.add(NODE_LOGIN_FAILED);

        bootLogin.run();

        assertFailedOnce();
        assertFalse(methods().contains("CallPrivateRPC"));
    }

    @Test
    public void anEarlyNodeLoginIsMatchedOnlyByTheReplayThatSawIt() {
        nodeLoginsDuringLoginAccount.add(OTHER_NODE_LOGIN_FAILED);
        bootLogin.run();
        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(1, java.util.Collections.frequency(methods(), "CallPrivateRPC"));
        assertEquals(0, notifications);
    }

    @Test
    public void aStopDuringInitializeApplicationSendsNoLoginRequest() {
        stopOnCall = "InitializeApplication";

        assertFalse(bootLogin.run());

        assertFalse(methods().contains("LoginAccount"));
        assertNull(scheduled);
        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertEquals(0, notifications);
    }

    @Test
    public void aStopDuringLoginAccountArmsNoTimeout() {
        stopOnCall = "LoginAccount";

        bootLogin.run();
        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertNull(scheduled);
        assertFalse(methods().contains("CallPrivateRPC"));
        assertEquals(0, notifications);
    }

    // A failure posted by an earlier boot login no longer applies
    @Test
    public void theBootLoginsSuccessCancelsTheFailureNotification() {
        bootLogin.run();

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(1, notificationCancels);
    }

    // A UI login after a failed boot login: the notice no longer applies
    @Test
    public void anotherLoginsSuccessCancelsTheFailureNotification() {
        bootLogin.onNodeLogin(OTHER_NODE_LOGIN_OK);

        assertEquals(1, notificationCancels);
    }

    @Test
    public void aFailedLoginLeavesTheFailureNotification() {
        bootLogin.onNodeLogin(OTHER_NODE_LOGIN_FAILED);

        assertEquals(0, notificationCancels);
    }

    @Test
    public void theFailureNotificationIsCancelledOffTheSignalThread() {
        runBackgroundInline = false;

        bootLogin.onNodeLogin(OTHER_NODE_LOGIN_OK);
        assertEquals(0, notificationCancels);

        runBackground();
        assertEquals(1, notificationCancels);
    }

    @Test
    public void featureOffSuccessDoesNotTouchTheNotification() {
        bootLogin = newBootLogin(false);

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(0, notificationCancels);
    }

    @Test
    public void aFailedNodeLoginFailsTheBootLoginOffTheSignalThread() {
        runBackgroundInline = false;
        bootLogin.run();

        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);

        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);
        runBackground();
        assertFailedOnce();
        assertEquals(0, notificationCancels);
    }

    @Test
    public void onlyTheFirstNodeLoginBelongsToTheBootLogin() {
        bootLogin.run();
        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);

        assertEquals(0, notifications);
        assertEquals(0, stops);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    @Test
    public void aDestroyWhileWaitingForNodeLoginClearsTheAttemptAndAbandonsTheBootLogin() {
        bootLogin.run();

        bootLogin.onStop();

        assertFalse(store.containsKey(ATTEMPT_KEY));
        assertNull("no timeout left pending", scheduled);
        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);
        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    @Test
    public void timeoutWithAHiddenBoundUiNotifiesButKeepsTheProcess() {
        bindUiOnCall = "LoginAccount";
        bootLogin.run();

        scheduled.run();

        assertEquals(1, notifications);
        assertEquals(0, processEnds);
        assertNull(store.get(RECORD_KEY));
    }

    @Test
    public void featureOffNodeLoginDoesNotPauseAsOnMaster() {
        bootLogin = newBootLogin(false);

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(0, pauses);
    }
}
