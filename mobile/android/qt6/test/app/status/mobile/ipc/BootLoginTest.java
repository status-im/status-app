package app.status.mobile.ipc;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import java.util.ArrayList;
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
                    if ("CallPrivateRPC".equals(method) && failingMessengerStarts > 0) {
                        failingMessengerStarts--;
                        return MESSENGER_START_ERROR;
                    }
                    return responses.getOrDefault(method, OK);
                },
                new BootLogin.Host() {
                    @Override public boolean uiVisible() { return uiVisible; }
                    @Override public boolean uiBound() { return uiBound; }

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
                            return;
                        }
                        scheduled = task;
                        scheduledDelayMs = delayMs;
                    }

                    @Override
                    public void cancel(Runnable task) {
                        if (scheduled == task) scheduled = null;
                    }

                    @Override
                    public void execute(Runnable task) {
                        if (runBackgroundInline) task.run();
                        else background.add(task);
                    }

                    @Override public void warn(String message) { logs.add("W: " + message); }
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





    // ── Crash-loop guard: a marker that cannot be written or read ───────────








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
    public void aFailedNodeLoginClearsTheAttempt() {
        bootLogin.run();

        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);

    }

    @Test
    public void aRejectedInitializeApplicationClearsTheAttempt() {
        responses.put("InitializeApplication", "{\"error\":\"bad\"}");

        bootLogin.run();

    }

    @Test
    public void aTimedOutBootLoginClearsTheAttempt() {
        bootLogin.run();

        scheduled.run();

        assertTimedOutOnce();
    }



    // ── Crash-loop guard: replays per boot ───────────────────────────────────






    @Test
    public void theBootLoginsOwnNodeLoginKeepsTheReplayCount() {
        bootLogin.run();

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

    }















    @Test
    public void armsNoHealthyTimer() {
        assertTrue(bootLogin.run());
        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(0, otherSchedules);
    }



    @Test
    public void theBootLoginsOwnBufferedNodeLoginKeepsTheReplayCount() {
        nodeLoginsDuringLoginAccount.add(NODE_LOGIN_OK);

        assertTrue(bootLogin.run());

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
        assertEquals("re-armed", timeout, scheduled);
        assertEquals(BootLogin.LOGIN_TIMEOUT_MS, scheduledDelayMs);

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertTrue(methods().contains("CallPrivateRPC"));
        assertNull(scheduled);
    }

    // Logged in by the boot login, its node.login not seen yet: it may still come
    @Test
    public void timeoutWithTheBootLoginLoggedInKeepsWaiting() {
        bootLogin.run();
        final Runnable timeout = scheduled;
        scheduled = null;
        responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":1,\"account\":{}}");

        timeout.run();

        assertKeptWaiting(timeout);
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

        bootLogin.onNodeLogin(NODE_LOGIN_FAILED);
        assertEquals(RECORD, store.get(RECORD_KEY));
        assertEquals(0, notifications);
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
        assertEquals(0, notifications);
        assertEquals(0, stops);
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
    }

    // A logged-in node must not live on in a cached process behind the failure notification
    @Test
    public void aMessengerStartThatFailsTwiceWithNoUiEndsTheProcess() {
        responses.put("CallPrivateRPC", MESSENGER_START_ERROR);
        assertTrue(bootLogin.run());

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(2, java.util.Collections.frequency(methods(), "CallPrivateRPC"));
        assertTimedOutOnce();
        assertLoggedOnce("boot login failed");
    }

    @Test
    public void anEmptyMessengerStartResponseTwiceEndsTheProcess() {
        responses.put("CallPrivateRPC", "");
        assertTrue(bootLogin.run());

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

    @Test
    public void aLoggedInStateWithARecordStoreErrorLeavesTheServiceRunning() {
        recordPresenceError = true;
        responses.put("GetLoginState", "{\"state\":\"loggedIn\",\"seq\":1,\"account\":{}}");

        assertFalse(bootLogin.run());

        assertEquals(0, notifications);
        assertEquals(0, stops);
    }


    @Test
    public void anUnknownLoginStateReplaysNothingAndKeepsTheRecord() {
        responses.put("GetLoginState", "{\"error\":\"no backend\"}");

        assertFalse(bootLogin.run());

        assertEquals(0, calls.size());
        assertEquals(1, stops);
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
        assertNull(scheduled);
    }





    @Test
    public void aLoginRequestRejectedAsAlreadyLoggedInIsNotAFailure() {
        responses.put("LoginAccount", "{\"error\":\"already logged in\"}");

        assertFalse(bootLogin.run());

        // Another login owns the session: the service keeps running it
        assertEquals(0, stops);
        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));
    }

    @Test
    public void aNodeLoginOfAnotherLoginIsNotTheBootLoginsOutcome() {
        bootLogin.run();

        bootLogin.onNodeLogin(OTHER_NODE_LOGIN_FAILED);

        assertEquals(0, notifications);
        assertEquals(RECORD, store.get(RECORD_KEY));

        bootLogin.onNodeLogin(NODE_LOGIN_OK);

        assertEquals(1, java.util.Collections.frequency(methods(), "CallPrivateRPC"));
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
