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

    private static final class FakePlatform implements FrontendRestart.Platform {
        final List<String> calls = new ArrayList<>();
        boolean canRelaunch = true;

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
    public void aNodeLoginEndsTheMarkOfADeathUnderTheLoginCall() {
        restart.connected();
        restart.uiVisibility(true);
        recovery.call(new DyingLogin(false, true), "LoginAccount", ByteBuffer.allocate(0));
        recovery.signalReceived(ServiceDeathRecovery.NODE_LOGIN_SIGNAL);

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
