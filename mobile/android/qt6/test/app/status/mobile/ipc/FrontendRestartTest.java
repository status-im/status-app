package app.status.mobile.ipc;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

import org.junit.Test;

public class FrontendRestartTest {
    private static final String DURING_LOGIN = ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN;

    private static final class FakeRestartCount implements FrontendRestart.RestartCount {
        int count;
        long bootId;
        long writtenAt;

        @Override public int count() { return count; }
        @Override public long bootId() { return bootId; }
        @Override public long writtenAt() { return writtenAt; }
        @Override public void write(int count, long bootId, long writtenAt) {
            this.count = count;
            this.bootId = bootId;
            this.writtenAt = writtenAt;
        }
        @Override public void clear() { write(0, 0L, 0L); }
    }

    /** Shared by the UI processes of a test, as the device is. */
    private static final class FakePlatform implements FrontendRestart.Platform {
        final List<String> calls = new ArrayList<>();
        boolean canRelaunch = true;
        final FakeRestartCount restarts = new FakeRestartCount();
        long boot = 7L;
        long nowMs = 60_000L;

        @Override public FrontendRestart.RestartCount restartCount() { return restarts; }
        @Override public long currentBootId() { return boot; }
        @Override public long elapsedRealtimeMs() { return nowMs; }

        @Override
        public void markLoginInterrupted() {
            calls.add("mark");
        }

        @Override
        public void clearLoginInterrupted() {
            calls.add("clearMark");
        }

        @Override
        public boolean relaunch(String reason) {
            if (!canRelaunch) return false;
            calls.add("relaunch:" + reason);
            return true;
        }
    }

    private final ServiceDeathRecovery recovery = new ServiceDeathRecovery();
    private final FakePlatform platform = new FakePlatform();
    private final FrontendRestart restart = new FrontendRestart(recovery, platform);

    private void login() {
        recovery.call(new ServiceDeathRecoveryLogin(), "LoginAccount", ByteBuffer.allocate(0));
    }

    private static final String DISCONNECTED = "statusgo_service_disconnected";
    private static final String MESSENGER_START_ARGS =
            "[\"{\\\"jsonrpc\\\":\\\"2.0\\\",\\\"id\\\":7,\\\"method\\\":"
            + "\\\"wakuext_startMessenger\\\",\\\"params\\\":[]}\"]";

    /** A new UI process, visible and connected, on the same device. */
    private FrontendRestart visibleProcess() {
        final FrontendRestart process = new FrontendRestart(new ServiceDeathRecovery(), platform);
        process.connected();
        process.uiVisibility(true);
        return process;
    }

    /** A UI process that logs in on its own and starts the messenger, then the service dies. */
    private void autoLoginThenDeath(long sessionMs) {
        final FrontendRestart process = visibleProcess();
        platform.nowMs += 5_000L;
        process.messengerStarted();
        platform.nowMs += sessionMs;
        process.sessionActivity();
        process.serviceGone(false, DISCONNECTED);
    }

    /** A UI process that never starts the messenger; the service dies after sessionMs. */
    private void deathWithoutAMessengerStart(long sessionMs) {
        final FrontendRestart process = visibleProcess();
        platform.nowMs += sessionMs;
        process.serviceGone(false, DISCONNECTED);
    }

    private static ByteBuffer utf8(String json) {
        return ByteBuffer.wrap(json.getBytes(StandardCharsets.UTF_8));
    }

    private static List<String> relaunches(String... reasons) {
        final List<String> calls = new ArrayList<>();
        for (String r : reasons) {
            if (r.startsWith("mark:")) {
                calls.add("mark");
                r = r.substring("mark:".length());
            }
            calls.add("relaunch:" + r);
        }
        return calls;
    }

    @Test
    public void aDeathUnderTheMessengerStartAfterNodeLoginMarksTheLoginInterrupted() {
        restart.connected();
        restart.uiVisibility(true);
        login();
        recovery.signalReceived(ServiceDeathRecovery.NODE_LOGIN_SIGNAL);
        final Scripted service = new Scripted();
        service.dieNext = true;

        recovery.call(service, ServiceDeathRecovery.CALL_PRIVATE_RPC,
                ByteBuffer.wrap(MESSENGER_START_ARGS.getBytes(StandardCharsets.UTF_8)));

        assertEquals(Arrays.asList("mark", "relaunch:" + DURING_LOGIN), platform.calls);
    }

    @Test
    public void afterTwoQuickRestartsTheThirdCarriesTheLoginInterruptedMark() {
        autoLoginThenDeath(30_000L);
        autoLoginThenDeath(30_000L);
        autoLoginThenDeath(30_000L);
        autoLoginThenDeath(30_000L);

        assertEquals(relaunches(DISCONNECTED, DISCONNECTED, "mark:" + DISCONNECTED,
                "mark:" + DISCONNECTED), platform.calls);
    }

    @Test
    public void aHealthySessionResetsTheRestartCount() {
        autoLoginThenDeath(30_000L);
        autoLoginThenDeath(30_000L);

        autoLoginThenDeath(FrontendRestart.HEALTHY_SESSION_MS);
        autoLoginThenDeath(30_000L);

        assertEquals(relaunches(DISCONNECTED, DISCONNECTED, DISCONNECTED, DISCONNECTED),
                platform.calls);
        assertEquals(2, platform.restarts.count);
    }

    @Test
    public void aHealthySessionResetsTheCountEvenWhenTheProcessEndsWithoutADeath() {
        autoLoginThenDeath(30_000L);
        autoLoginThenDeath(30_000L);
        final FrontendRestart process = visibleProcess();
        process.messengerStarted();
        platform.nowMs += FrontendRestart.HEALTHY_SESSION_MS;

        process.sessionActivity();

        assertEquals(0, platform.restarts.count);
    }

    @Test
    public void aSessionWithoutAMessengerStartIsNotHealthy() {
        autoLoginThenDeath(30_000L);
        autoLoginThenDeath(30_000L);
        final FrontendRestart process = visibleProcess();
        platform.nowMs += 2 * FrontendRestart.HEALTHY_SESSION_MS;
        process.sessionActivity();

        process.serviceGone(false, DISCONNECTED);

        assertEquals(relaunches(DISCONNECTED, DISCONNECTED, "mark:" + DISCONNECTED),
                platform.calls);
    }

    @Test
    public void aDeathBeforeTheSessionIsHealthyKeepsTheCountThoughTheRestartWaits() {
        autoLoginThenDeath(30_000L);
        autoLoginThenDeath(30_000L);
        final FrontendRestart process = visibleProcess();
        process.messengerStarted();
        process.uiVisibility(false);
        process.serviceGone(false, DISCONNECTED);
        platform.nowMs += FrontendRestart.HEALTHY_SESSION_MS;
        process.sessionActivity();

        assertTrue(process.uiVisibility(true));

        assertEquals(relaunches(DISCONNECTED, DISCONNECTED,
                "mark:" + FrontendRestart.LOST_WHILE_HIDDEN), platform.calls);
    }

    @Test
    public void restartsCountInTheirOwnBootOnly() {
        autoLoginThenDeath(30_000L);
        autoLoginThenDeath(30_000L);
        platform.boot = 8L;
        platform.nowMs = 20_000L;

        autoLoginThenDeath(30_000L);

        assertEquals(relaunches(DISCONNECTED, DISCONNECTED, DISCONNECTED), platform.calls);
        assertEquals(1, platform.restarts.count);
    }

    @Test
    public void aRelaunchThatCouldNotStartIsNotCounted() {
        autoLoginThenDeath(30_000L);
        platform.canRelaunch = false;

        visibleProcess().now("a");

        assertEquals(1, platform.restarts.count);
    }

    @Test
    public void aSessionHealthyWhenTheServiceDiesResetsTheCountWithoutACall() {
        autoLoginThenDeath(30_000L);
        autoLoginThenDeath(30_000L);
        final FrontendRestart process = visibleProcess();
        process.messengerStarted();
        process.uiVisibility(false);
        platform.nowMs += 3 * 60 * 60_000L;

        process.serviceGone(false, DISCONNECTED);

        assertEquals(0, platform.restarts.count);
        assertTrue(process.uiVisibility(true));
        assertEquals(relaunches(DISCONNECTED, DISCONNECTED, FrontendRestart.LOST_WHILE_HIDDEN),
                platform.calls);
    }

    @Test
    public void restartsFarApartAreNotQuick() {
        deathWithoutAMessengerStart(30_000L);
        deathWithoutAMessengerStart(2 * 24 * 60 * 60_000L);

        deathWithoutAMessengerStart(2 * 24 * 60 * 60_000L);

        assertEquals(relaunches(DISCONNECTED, DISCONNECTED, DISCONNECTED), platform.calls);
    }

    @Test
    public void aCountOlderThanTheCrashLoopWindowIsIgnored() {
        autoLoginThenDeath(30_000L);
        autoLoginThenDeath(30_000L);

        deathWithoutAMessengerStart(FrontendRestart.QUICK_RESTART_WINDOW_MS);

        assertEquals(relaunches(DISCONNECTED, DISCONNECTED, DISCONNECTED), platform.calls);
        assertEquals(1, platform.restarts.count);
    }

    @Test
    public void aFailedNodeLoginLeavesNoLoginWindowForALaterDeath() {
        restart.connected();
        restart.uiVisibility(true);
        login();
        recovery.signalReceived(utf8("{\"type\":\"node.login\",\"epoch\":3,"
                + "\"event\":{\"error\":\"invalid password\"},\"timestamp\":1}"));

        restart.serviceGone(false, DISCONNECTED);

        assertEquals(relaunches(DISCONNECTED), platform.calls);
    }

    @Test
    public void aSeqFirstFailedNodeLoginLeavesNoLoginWindowForALaterDeath() {
        restart.connected();
        restart.uiVisibility(true);
        login();
        recovery.signalReceived(utf8("{\"type\":\"node.login\",\"epoch\":3,"
                + "\"event\":{\"seq\":4,\"error\":\"invalid password\"},\"timestamp\":1}"));

        restart.serviceGone(false, DISCONNECTED);

        assertEquals(relaunches(DISCONNECTED), platform.calls);
    }

    @Test
    public void aDeathAfterASuccessfulNodeLoginSignalBeforeTheMessengerStartMarksTheLogin() {
        restart.connected();
        restart.uiVisibility(true);
        login();
        recovery.signalReceived(utf8("{\"type\":\"node.login\",\"epoch\":3,"
                + "\"event\":{\"settings\":{\"error\":\"x\"}},\"timestamp\":1}"));

        restart.serviceGone(false, DISCONNECTED);

        assertEquals(relaunches("mark:" + DURING_LOGIN), platform.calls);
    }

    @Test
    public void aDeathAfterALogoutEndedTheSessionIsNotADeathDuringTheLogin() {
        restart.connected();
        restart.uiVisibility(true);
        login();
        recovery.signalReceived(ServiceDeathRecovery.NODE_LOGIN_SIGNAL);
        recovery.call(new ServiceDeathRecoveryLogin(), "Logout", ByteBuffer.allocate(0));

        restart.serviceGone(false, DISCONNECTED);

        assertEquals(relaunches(DISCONNECTED), platform.calls);
    }

    @Test
    public void aDisconnectWhileVisibleRestartsNow() {
        restart.connected();
        restart.uiVisibility(true);

        restart.serviceGone(false, "statusgo_service_disconnected");

        assertEquals(Arrays.asList("relaunch:statusgo_service_disconnected"), platform.calls);
    }

    @Test
    public void ourOwnUnbindRestartsNothing() {
        restart.connected();
        restart.uiVisibility(true);

        restart.serviceGone(true, "statusgo_service_disconnected");

        assertEquals(Arrays.asList(), platform.calls);
    }

    @Test
    public void aDisconnectBeforeAnyConnectionRestartsNothing() {
        restart.uiVisibility(true);

        restart.serviceGone(false, "statusgo_binding_died");

        assertEquals(Arrays.asList(), platform.calls);
    }

    @Test
    public void aDisconnectDuringLoginIsCountedBeforeTheReasonIsChosen() {
        restart.connected();
        restart.uiVisibility(true);
        login();

        restart.serviceGone(false, "statusgo_service_disconnected");

        assertEquals(Arrays.asList("mark", "relaunch:" + DURING_LOGIN), platform.calls);
    }

    @Test
    public void aLossWhileHiddenRestartsOnceVisibleAgain() {
        restart.connected();
        restart.uiVisibility(false);
        restart.serviceGone(false, "statusgo_service_disconnected");
        assertEquals(Arrays.asList(), platform.calls);

        assertTrue(restart.uiVisibility(true));

        assertEquals(Arrays.asList("relaunch:" + FrontendRestart.LOST_WHILE_HIDDEN),
                platform.calls);
    }

    @Test
    public void aConnectWhileStillHiddenWaitsForTheUi() {
        restart.connected();
        restart.uiVisibility(false);
        restart.serviceGone(false, "statusgo_service_disconnected");

        assertFalse(restart.connected());
        assertEquals(Arrays.asList(), platform.calls);
    }

    @Test
    public void aVisibleHintWithoutALossRestartsNothing() {
        assertFalse(restart.uiVisibility(true));
        assertEquals(Arrays.asList(), platform.calls);
    }

    @Test
    public void aDeathUnderTheVisibilityHintRestartsLikeAnyLoss() {
        restart.connected();
        restart.uiVisibility(true);

        restart.serviceDied("statusgo_set_ui_visible_failed");

        assertEquals(Arrays.asList("relaunch:statusgo_set_ui_visible_failed"), platform.calls);
    }

    @Test
    public void aDeathUnderTheVisibilityHintDuringLoginMarksTheLoginInterrupted() {
        restart.connected();
        restart.uiVisibility(true);
        login();

        restart.serviceDied("statusgo_set_ui_visible_failed");

        assertEquals(Arrays.asList("mark", "relaunch:" + DURING_LOGIN), platform.calls);
    }

    @Test
    public void theFrontendRestartsOnce() {
        restart.connected();
        restart.uiVisibility(true);

        restart.now("a");
        restart.now("b");

        assertEquals(Arrays.asList("relaunch:a"), platform.calls);
    }

    @Test
    public void aRelaunchThatCouldNotStartCanBeRequestedAgain() {
        platform.canRelaunch = false;
        restart.now("a");
        platform.canRelaunch = true;

        restart.now("b");

        assertEquals(Arrays.asList("relaunch:b"), platform.calls);
    }

    @Test
    public void aStartedRelaunchEndsTheProcess() {
        final List<String> calls = new ArrayList<>();

        assertTrue(FrontendRestart.relaunch(reason -> {
            calls.add("start:" + reason);
            return true;
        }, () -> calls.add("end"), "a"));

        assertEquals(Arrays.asList("start:a", "end"), calls);
    }

    @Test
    public void aRelaunchThatFailedToStartReportsItAndKeepsTheProcess() {
        final List<String> calls = new ArrayList<>();

        assertFalse(FrontendRestart.relaunch(reason -> false, () -> calls.add("end"), "a"));
        assertFalse(FrontendRestart.relaunch(reason -> {
            throw new IllegalStateException("no activity");
        }, () -> calls.add("end"), "a"));

        assertEquals(Arrays.asList(), calls);
    }

    @Test
    public void notConnectedRestartsNowOnlyAfterAConnection() {
        restart.uiVisibility(true);
        restart.ifEverConnected("statusgo_service_not_connected");
        assertEquals(Arrays.asList(), platform.calls);

        restart.connected();
        restart.ifEverConnected("statusgo_service_not_connected");

        assertEquals(Arrays.asList("relaunch:statusgo_service_not_connected"), platform.calls);
    }

    // A start from the background is blocked without throwing: the hidden process must stay
    @Test
    public void notConnectedWhileHiddenRestartsOnceVisibleAgain() {
        restart.connected();
        restart.uiVisibility(false);

        restart.ifEverConnected("statusgo_service_call_failed");
        assertEquals(Arrays.asList(), platform.calls);

        assertTrue(restart.uiVisibility(true));
        assertEquals(Arrays.asList("relaunch:" + FrontendRestart.LOST_WHILE_HIDDEN),
                platform.calls);
    }

    @Test
    public void aRelaunchThatFailedOnTheVisibleHintIsRetriedOnTheNextOne() {
        restart.connected();
        restart.uiVisibility(false);
        login();
        restart.disconnected("statusgo_service_disconnected");
        platform.canRelaunch = false;

        assertFalse("the hint goes to the service", restart.uiVisibility(true));
        assertEquals("the mark goes with the failed relaunch",
                Arrays.asList("mark", "clearMark"), platform.calls);

        platform.canRelaunch = true;
        restart.uiVisibility(false);
        assertTrue(restart.uiVisibility(true));
        assertEquals(Arrays.asList("mark", "clearMark", "mark", "relaunch:" + DURING_LOGIN),
                platform.calls);
    }

    @Test
    public void aFailedRelaunchWhileVisibleIsRetriedOnceVisibleAgain() {
        restart.connected();
        restart.uiVisibility(true);
        platform.canRelaunch = false;
        restart.disconnected("statusgo_service_disconnected");
        platform.canRelaunch = true;

        assertTrue(restart.uiVisibility(true));

        assertEquals(Arrays.asList("relaunch:" + FrontendRestart.LOST_WHILE_HIDDEN),
                platform.calls);
    }

    @Test
    public void aSuppressedDisconnectRestartsNothing() {
        restart.connected();
        restart.uiVisibility(true);

        restart.suppressDisconnect();
        restart.disconnected("statusgo_service_disconnected");

        assertEquals(Arrays.asList(), platform.calls);
    }

    // The death's disconnect came before the call saw the death: a suppression set then would
    // swallow the next service's disconnect
    @Test
    public void aDeathUnderACallAfterItsDisconnectLeavesTheNextDisconnectUnsuppressed() {
        restart.connected();
        restart.uiVisibility(true);
        platform.canRelaunch = false;

        restart.disconnected("first");
        assertFalse(restart.diedUnderCall());
        restart.connected();
        platform.canRelaunch = true;
        restart.disconnected("second");

        assertEquals(Arrays.asList("relaunch:second"), platform.calls);
    }

    @Test
    public void aDeathUnderACallBeforeItsDisconnectSuppressesIt() {
        restart.connected();
        restart.uiVisibility(true);
        restart.disconnected("first");
        restart.connected();

        assertTrue(restart.diedUnderCall());
        restart.disconnected("second");

        assertEquals(Arrays.asList("relaunch:first"), platform.calls);
    }

    // The unbind returned: the forgotten connection never calls back, the next disconnect is real
    @Test
    public void aDisconnectAfterOurUnbindReturnedRestarts() {
        restart.connected();
        restart.uiVisibility(true);

        restart.suppressDisconnect();
        restart.disconnectSuppressionEnded();
        restart.disconnected("statusgo_binding_died");

        assertEquals(Arrays.asList("relaunch:statusgo_binding_died"), platform.calls);
    }

    @Test
    public void aSuppressionCoversOneDisconnect() {
        restart.connected();
        restart.uiVisibility(true);

        restart.suppressDisconnect();
        restart.disconnected("statusgo_service_disconnected");
        restart.disconnected("statusgo_binding_died");

        assertEquals(Arrays.asList("relaunch:statusgo_binding_died"), platform.calls);
    }

    // DEAD_REPLY on the caller thread and the disconnect on the main looper come in any order;
    // the login caller handles its own error, so the restart only ever comes with the mark
    @Test
    public void aDeathUnderTheLoginCallNeverRestartsWithoutTheMarkDisconnectFirst() {
        restart.connected();
        restart.uiVisibility(true);

        recovery.call(new DyingLogin(true, false), "LoginAccount", ByteBuffer.allocate(0));

        assertEquals(Arrays.asList("mark", "relaunch:" + DURING_LOGIN), platform.calls);
    }

    @Test
    public void aDeathUnderTheLoginCallNeverRestartsWithoutTheMarkDiedFirst() {
        restart.connected();
        restart.uiVisibility(true);

        recovery.call(new DyingLogin(false, true), "LoginAccount", ByteBuffer.allocate(0));

        assertEquals(Arrays.asList(), platform.calls);
    }

    // The disconnect armed a restart while hidden; the death under the login call that follows
    // must not leave it unmarked
    @Test
    public void aDeathUnderTheLoginCallWhileHiddenRestartsWithTheMarkDisconnectFirst() {
        restart.connected();
        restart.uiVisibility(false);

        recovery.call(new DyingLogin(true, false), "LoginAccount", ByteBuffer.allocate(0));
        assertEquals(Arrays.asList(), platform.calls);

        assertTrue(restart.uiVisibility(true));
        assertEquals(Arrays.asList("mark", "relaunch:" + DURING_LOGIN), platform.calls);
    }

    // AMS restarts a crashing service later each time: the next call can find none connected
    @Test
    public void notConnectedAfterADeathUnderTheLoginCallRestartsWithTheMark() {
        restart.connected();
        restart.uiVisibility(true);
        recovery.call(new DyingLogin(false, true), "LoginAccount", ByteBuffer.allocate(0));

        recovery.call(new NotConnected(), "LoginAccount", ByteBuffer.allocate(0));

        assertEquals(Arrays.asList("mark", "relaunch:" + DURING_LOGIN), platform.calls);
    }

    @Test
    public void aFailedCallAfterADeathUnderTheLoginCallRestartsWithTheMark() {
        restart.connected();
        restart.uiVisibility(true);
        recovery.call(new DyingLogin(false, true), "LoginAccount", ByteBuffer.allocate(0));

        restart.ifEverConnected("statusgo_service_call_failed");

        assertEquals(Arrays.asList("mark", "relaunch:" + DURING_LOGIN), platform.calls);
    }

    @Test
    public void aDeathUnderTheVisibilityHintAfterADeathUnderTheLoginCallRestartsWithTheMark() {
        restart.connected();
        restart.uiVisibility(true);
        recovery.call(new DyingLogin(false, true), "LoginAccount", ByteBuffer.allocate(0));

        restart.serviceDied("statusgo_set_ui_visible_failed");

        assertEquals(Arrays.asList("mark", "relaunch:" + DURING_LOGIN), platform.calls);
    }

    // The next login a service answered decides from here on
    @Test
    public void anAnsweredLoginEndsTheMarkOfADeathUnderTheLoginCall() {
        restart.connected();
        restart.uiVisibility(true);
        recovery.call(new DyingLogin(false, true), "LoginAccount", ByteBuffer.allocate(0));
        recovery.call(new ServiceDeathRecoveryLogin("{\"error\":\"wrong password\"}"),
                "LoginAccount", ByteBuffer.allocate(0));

        restart.serviceDied("statusgo_set_ui_visible_failed");

        assertEquals(Arrays.asList("relaunch:statusgo_set_ui_visible_failed"), platform.calls);
    }

    @Test
    public void aNodeLoginAndTheMessengerStartEndTheMarkOfADeathUnderTheLoginCall() {
        restart.connected();
        restart.uiVisibility(true);
        recovery.call(new DyingLogin(false, true), "LoginAccount", ByteBuffer.allocate(0));
        recovery.signalReceived(ServiceDeathRecovery.NODE_LOGIN_SIGNAL);
        recovery.call(new ServiceDeathRecoveryLogin(), ServiceDeathRecovery.CALL_PRIVATE_RPC,
                ByteBuffer.wrap(MESSENGER_START_ARGS.getBytes(StandardCharsets.UTF_8)));

        restart.serviceDied("statusgo_set_ui_visible_failed");

        assertEquals(Arrays.asList("relaunch:statusgo_set_ui_visible_failed"), platform.calls);
    }

    // The disconnect cleared "bound" before the death was handled, so our rebind unbound
    // nothing, and its callback runs after the next call: the death is counted once
    @Test
    public void aDeathUnderACallIsCountedOnceWhenItsDisconnectComesLate() {
        restart.connected();
        restart.uiVisibility(true);
        final Scripted service = new Scripted();
        recovery.call(service, ServiceDeathRecovery.INITIALIZE_APPLICATION,
                ByteBuffer.wrap("a".getBytes(StandardCharsets.UTF_8)));
        service.dieNext = true;
        recovery.call(service, "LoginAccount", ByteBuffer.allocate(0));
        recovery.call(service, "GetSettings", ByteBuffer.allocate(0));

        restart.disconnected("statusgo_service_disconnected");
        recovery.call(service, "GetSettings", ByteBuffer.allocate(0));

        assertEquals(Arrays.asList(ServiceDeathRecovery.INITIALIZE_APPLICATION, "LoginAccount",
                ServiceDeathRecovery.INITIALIZE_APPLICATION, "GetSettings", "GetSettings"),
                service.sent);
    }

    // The binder callback cleared "bound" and has not called disconnected() yet: the rebind
    // after the death unbinds nothing, and must leave the suppression for that disconnect
    @Test
    public void aDisconnectInFlightDuringTheRebindAfterADeathUnderTheLoginCallStaysSuppressed() {
        restart.connected();
        restart.uiVisibility(true);
        final Scripted service = new Scripted();
        service.dieNext = true;

        recovery.call(service, "LoginAccount", ByteBuffer.allocate(0));
        restart.disconnected("statusgo_service_disconnected");

        assertEquals(Arrays.asList(), platform.calls);
    }

    /** Records the calls; the next one dies when asked. Wired as StatusGoServiceClient. */
    private final class Scripted
            implements ServiceDeathRecovery.Connection<Integer, String, RuntimeException> {
        final List<String> sent = new ArrayList<>();
        boolean dieNext;

        @Override public Integer bind() { return 1; }
        @Override public String send(Integer s, String m, ByteBuffer a)
                throws ServiceDeathRecovery.ServiceDiedException {
            sent.add(m);
            if (!dieNext) return "{}";
            dieNext = false;
            throw new ServiceDeathRecovery.ServiceDiedException(new RuntimeException("dead"));
        }
        @Override public void diedUnderCall() { restart.diedUnderCall(); }
        // As resetConnection with nothing bound
        @Override public void rebind() { restart.unbindReturned(false); }
        @Override public void restartFrontend(String reason) { restart.restart(reason); }
        @Override public String serviceDied(String response) { return response; }
        @Override public boolean succeeded(String response) {
            return ServiceDeathRecovery.succeeded(
                    ByteBuffer.wrap(response.getBytes(StandardCharsets.UTF_8)));
        }
        @Override public void release(String response) {}
        @Override public String loginState(String response) { return ""; }
    }

    /** No service came up in time: StatusGoServiceClient's send with no binding. */
    private final class NotConnected
            implements ServiceDeathRecovery.Connection<Integer, String, RuntimeException> {
        @Override public Integer bind() { return null; }
        @Override public String send(Integer s, String m, ByteBuffer a) {
            restart.ifEverConnected("statusgo_service_not_connected");
            return "{\"error\":\"status-go service not connected\"}";
        }
        @Override public void rebind() {}
        @Override public void restartFrontend(String reason) { restart.restart(reason); }
        @Override public String serviceDied(String response) { return response; }
        @Override public boolean succeeded(String response) { return false; }
        @Override public void release(String response) {}
        @Override public String loginState(String response) { return ""; }
    }

    /**
     * The login call dies; the disconnect comes before the caller sees DEAD_REPLY, or while
     * the death is handled before our unbind. Wired as StatusGoServiceClient wires it.
     */
    private final class DyingLogin
            implements ServiceDeathRecovery.Connection<Integer, String, RuntimeException> {
        private final boolean disconnectBeforeReply;
        private final boolean disconnectBeforeUnbind;

        DyingLogin(boolean disconnectBeforeReply, boolean disconnectBeforeUnbind) {
            this.disconnectBeforeReply = disconnectBeforeReply;
            this.disconnectBeforeUnbind = disconnectBeforeUnbind;
        }

        @Override public Integer bind() { return 1; }
        @Override public String send(Integer s, String m, ByteBuffer a)
                throws ServiceDeathRecovery.ServiceDiedException {
            if (disconnectBeforeReply) restart.disconnected("statusgo_service_disconnected");
            throw new ServiceDeathRecovery.ServiceDiedException(new RuntimeException("dead"));
        }
        @Override public void diedUnderCall() { restart.diedUnderCall(); }
        @Override public void rebind() {
            if (disconnectBeforeUnbind) restart.disconnected("statusgo_service_disconnected");
            restart.suppressDisconnect();
            restart.disconnectSuppressionEnded();
        }
        @Override public void restartFrontend(String reason) { restart.restart(reason); }
        @Override public String serviceDied(String response) { return response; }
        @Override public boolean succeeded(String response) { return false; }
        @Override public void release(String response) {}
        @Override public String loginState(String response) { return ""; }
    }

    /** Answers every call; enough to start a login. */
    private static final class ServiceDeathRecoveryLogin
            implements ServiceDeathRecovery.Connection<Integer, String, RuntimeException> {
        private final String answer;

        ServiceDeathRecoveryLogin() {
            this("{}");
        }

        ServiceDeathRecoveryLogin(String answer) {
            this.answer = answer;
        }

        @Override public Integer bind() { return 1; }
        @Override public String send(Integer s, String m, ByteBuffer a) { return answer; }
        @Override public void rebind() {}
        @Override public void restartFrontend(String reason) {}
        @Override public String serviceDied(String response) { return response; }
        @Override public boolean succeeded(String response) {
            return ServiceDeathRecovery.succeeded(
                    ByteBuffer.wrap(response.getBytes(StandardCharsets.UTF_8)));
        }
        @Override public void release(String response) {}
        @Override public String loginState(String response) { return ""; }
    }
}
