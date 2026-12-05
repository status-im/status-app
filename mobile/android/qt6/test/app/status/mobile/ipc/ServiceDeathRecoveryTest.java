package app.status.mobile.ipc;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.util.LinkedList;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Deque;
import java.util.List;

import org.junit.Test;

public class ServiceDeathRecoveryTest {
    private static final String INIT = ServiceDeathRecovery.INITIALIZE_APPLICATION;
    private static final String CALL_PRIVATE_RPC = ServiceDeathRecovery.CALL_PRIVATE_RPC;
    // As the Nim side sends it: one JSON-RPC request as a string in the argument list
    private static final String MESSENGER_START_ARGS =
            "[\"{\\\"jsonrpc\\\":\\\"2.0\\\",\\\"id\\\":7,\\\"method\\\":"
            + "\\\"wakuext_startMessenger\\\",\\\"params\\\":[]}\"]";
    private static final String OTHER_RPC_ARGS =
            "[\"{\\\"jsonrpc\\\":\\\"2.0\\\",\\\"id\\\":8,\\\"method\\\":"
            + "\\\"wakuext_chats\\\",\\\"params\\\":[]}\"]";
    private static final String RPC_RESULT = "{\"jsonrpc\":\"2.0\",\"id\":7,\"result\":{}}";
    private static final String RPC_ERROR =
            "{\"jsonrpc\":\"2.0\",\"id\":7,\"error\":{\"code\":-32000,\"message\":\"x\"}}";
    private static final String DIED = "DIED";
    private static final String OK = "{\"error\":\"\"}";

    /** A service connection whose answers are scripted; {@code null} = the process dies. */
    private static final class FakeConnection
            implements ServiceDeathRecovery.Connection<Integer, String, RuntimeException> {
        final List<String> sent = new ArrayList<>();
        // The binding each call went through
        final List<Integer> sentTo = new ArrayList<>();
        final Deque<String> script = new LinkedList<>();
        int rebinds;
        int released;
        final List<String> restarts = new ArrayList<>();
        // Runs inside the next send, before its answer
        Runnable duringNextSend;
        int successChecks;
        String lastDiedResponse;
        boolean alwaysDie;
        RuntimeException throwOnNextCall;
        // Runs while the next bind waits for a binding
        Runnable onNextBind;
        int bindings;
        // An answer made on this side of the binder: the service never saw the call
        String clientSideAnswer;
        int messengerStarts;

        @Override
        public Integer bind() {
            if (onNextBind != null) {
                final Runnable r = onNextBind;
                onNextBind = null;
                r.run();
            }
            return ++bindings;
        }

        @Override
        public String send(Integer service, String method, ByteBuffer argsUtf8)
                throws ServiceDeathRecovery.ServiceDiedException {
            sent.add(method + "(" + StandardCharsets.UTF_8.decode(argsUtf8.duplicate()) + ")");
            sentTo.add(service);
            if (duringNextSend != null) {
                final Runnable r = duringNextSend;
                duringNextSend = null;
                r.run();
            }
            if (throwOnNextCall != null) {
                final RuntimeException e = throwOnNextCall;
                throwOnNextCall = null;
                throw e;
            }
            final String answer = alwaysDie ? null : (script.isEmpty() ? OK : script.poll());
            if (answer == null) throw new ServiceDeathRecovery.ServiceDiedException(null);
            return answer;
        }

        @Override
        public void rebind() {
            rebinds++;
        }

        @Override
        public boolean reachedService(String response) {
            return response != clientSideAnswer;
        }

        @Override
        public void restartFrontend(String reason) {
            restarts.add(reason);
        }

        @Override
        public String serviceDied(String response) {
            lastDiedResponse = response;
            return DIED;
        }

        @Override
        public boolean succeeded(String response) {
            successChecks++;
            return ServiceDeathRecovery.succeeded(
                    ByteBuffer.wrap(response.getBytes(StandardCharsets.UTF_8)));
        }

        @Override
        public void release(String response) {
            released++;
        }

        @Override
        public String error(String response) {
            return ServiceDeathRecovery.error(
                    ByteBuffer.wrap(response.getBytes(StandardCharsets.UTF_8)));
        }

        @Override
        public String loginState(String response) {
            return ServiceDeathRecovery.loginState(
                    ByteBuffer.wrap(response.getBytes(StandardCharsets.UTF_8)));
        }

        @Override
        public boolean rpcSucceeded(String response) {
            return ServiceDeathRecovery.rpcSucceeded(
                    ByteBuffer.wrap(response.getBytes(StandardCharsets.UTF_8)));
        }

        @Override
        public void messengerStarted() {
            messengerStarts++;
        }

        void dieOnNextCall() {
            script.add(null);
        }
    }

    private final ServiceDeathRecovery recovery = new ServiceDeathRecovery();
    private final FakeConnection service = new FakeConnection();

    private String call(String method, String args) {
        return recovery.call(service, method,
                ByteBuffer.wrap(args.getBytes(StandardCharsets.UTF_8)));
    }

    @Test
    public void deathMidCallReturnsServiceDiedAndNeverResendsTheCall() {
        call(INIT, "a");
        service.dieOnNextCall();

        assertEquals(DIED, call("LoginAccount", "dek"));

        assertEquals(Arrays.asList("InitializeApplication(a)", "LoginAccount(dek)"), service.sent);
        assertEquals(1, service.rebinds);
    }

    @Test
    public void nextCallReplaysInitializeApplicationOnceThenSendsTheCall() {
        call(INIT, "a");
        service.dieOnNextCall();
        call("LoginAccount", "dek");

        assertEquals(OK, call("GetSettings", "x"));
        call("GetSettings", "y");

        assertEquals(Arrays.asList("InitializeApplication(a)", "LoginAccount(dek)",
                "InitializeApplication(a)", "GetSettings(x)", "GetSettings(y)"), service.sent);
        assertEquals(1, service.released);
    }

    @Test
    public void noReplayWhenTheNextCallIsInitializeApplication() {
        call(INIT, "a");
        service.dieOnNextCall();
        call("LoginAccount", "dek");

        call(INIT, "b");
        call("GetSettings", "x");

        assertEquals(Arrays.asList("InitializeApplication(a)", "LoginAccount(dek)",
                "InitializeApplication(b)", "GetSettings(x)"), service.sent);
    }

    @Test
    public void replaysTheLastSuccessfulInitializeApplicationOnly() {
        call(INIT, "a");
        service.script.add("{\"error\":\"rejected\"}");
        call(INIT, "b");
        service.dieOnNextCall();
        call("LoginAccount", "dek");

        call("GetSettings", "x");

        assertEquals("InitializeApplication(a)", service.sent.get(3));
    }

    @Test
    public void noReplayBeforeAnyInitializeApplication() {
        service.dieOnNextCall();
        call("GetSettings", "x");

        call("GetSettings", "y");

        assertEquals(Arrays.asList("GetSettings(x)", "GetSettings(y)"), service.sent);
    }

    @Test
    public void aServiceThatKeepsDyingIsNeverRetriedInALoop() {
        call(INIT, "a");
        service.alwaysDie = true;

        assertEquals(DIED, call("LoginAccount", "dek"));
        assertEquals(DIED, call("LoginAccount", "dek"));

        // One send per call: the dying login, then only the replay (which died too)
        assertEquals(Arrays.asList("InitializeApplication(a)", "LoginAccount(dek)",
                "InitializeApplication(a)"), service.sent);
        assertEquals(2, service.rebinds);
    }

    @Test
    public void aFailedReplayKeepsTheCallUnsentAndReplaysAgainNextTime() {
        call(INIT, "a");
        service.dieOnNextCall();
        call("LoginAccount", "dek");
        service.script.add("{\"error\":\"status-go service not connected\"}");

        assertEquals(DIED, call("LoginAccount", "dek2"));
        assertEquals(OK, call("GetSettings", "x"));

        assertEquals(Arrays.asList("InitializeApplication(a)", "LoginAccount(dek)",
                "InitializeApplication(a)", "InitializeApplication(a)", "GetSettings(x)"),
                service.sent);
        assertEquals(2, service.released);
    }

    @Test
    public void aReplayThatThrowsStaysPending() {
        call(INIT, "a");
        service.dieOnNextCall();
        call("LoginAccount", "dek");
        service.throwOnNextCall = new IllegalStateException("transaction failed");

        try {
            call("GetSettings", "x");
        } catch (IllegalStateException expected) {
        }
        call("GetSettings", "y");

        assertEquals(Arrays.asList("InitializeApplication(a)", "LoginAccount(dek)",
                "InitializeApplication(a)", "InitializeApplication(a)", "GetSettings(y)"),
                service.sent);
    }

    @Test
    public void aServiceLostOutsideACallArmsTheReplay() {
        call(INIT, "a");

        recovery.serviceLost();
        call("GetSettings", "x");
        call("GetSettings", "y");

        assertEquals(Arrays.asList("InitializeApplication(a)", "InitializeApplication(a)",
                "GetSettings(x)", "GetSettings(y)"), service.sent);
        assertEquals(0, service.rebinds);
    }

    @Test
    public void aServiceLostBeforeAnyInitializeApplicationReplaysNothing() {
        recovery.serviceLost();
        call("GetSettings", "x");

        assertEquals(Arrays.asList("GetSettings(x)"), service.sent);
    }

    @Test
    public void aServiceLostWhileALoginIsInProgressIsADeathDuringLogin() {
        call(INIT, "a");
        call("LoginAccount", "dek");

        assertTrue(recovery.serviceLost());
        // The login ended with the service
        assertFalse(recovery.serviceLost());
    }

    @Test
    public void everyLoginCallStartsALogin() {
        for (String login : Arrays.asList("LoginAccount", "CreateAccountAndLogin",
                "RestoreAccountAndLogin", "Login", "LoginWithConfig", "LoginWithKeycard")) {
            call(login, "x");
            assertTrue(login, recovery.serviceLost());
        }
    }

    @Test
    public void nodeLoginAndTheMessengerStartEndTheLogin() {
        call("LoginAccount", "dek");

        recovery.signalReceived("node.login");
        call(CALL_PRIVATE_RPC, MESSENGER_START_ARGS);

        assertFalse(recovery.serviceLost());
    }

    @Test
    public void aNodeLoginWithAnErrorEndsTheLogin() {
        call("LoginAccount", "dek");

        recovery.signalReceived(ByteBuffer.wrap(("{\"type\":\"node.login\",\"epoch\":1,"
                + "\"event\":{\"error\":\"invalid password\"},\"timestamp\":1}")
                .getBytes(StandardCharsets.UTF_8)));

        assertFalse(recovery.serviceLost());
    }

    @Test
    public void aNodeLoginWithAnErrorAfterItsSeqEndsTheLogin() {
        call("LoginAccount", "dek");

        recovery.signalReceived(ByteBuffer.wrap(("{\"type\":\"node.login\",\"epoch\":1,"
                + "\"event\":{\"seq\":3,\"error\":\"invalid password\"},\"timestamp\":1}")
                .getBytes(StandardCharsets.UTF_8)));

        assertFalse(recovery.serviceLost());
    }

    @Test
    public void aSeqFirstNodeLoginWithoutAnErrorKeepsTheLoginOpenUntilTheMessengerStart() {
        call("LoginAccount", "dek");

        recovery.signalReceived(ByteBuffer.wrap(("{\"type\":\"node.login\",\"epoch\":1,"
                + "\"event\":{\"seq\":3,\"settings\":{\"error\":\"x\"}},\"timestamp\":1}")
                .getBytes(StandardCharsets.UTF_8)));

        assertTrue(recovery.serviceLost());
    }

    @Test
    public void aNodeLoginSignalWithoutAnErrorKeepsTheLoginOpenUntilTheMessengerStart() {
        call("LoginAccount", "dek");

        recovery.signalReceived(ByteBuffer.wrap(("{\"type\":\"node.login\",\"epoch\":1,"
                + "\"event\":{\"settings\":{}},\"timestamp\":1}")
                .getBytes(StandardCharsets.UTF_8)));

        assertTrue(recovery.serviceLost());
    }

    @Test
    public void aLogoutEndsTheLoginWindow() {
        call("LoginAccount", "dek");
        recovery.signalReceived("node.login");

        call("Logout", "");

        assertFalse(recovery.serviceLost());
    }

    @Test
    public void aLogoutEndsALoginBeforeNodeLogin() {
        call("LoginAccount", "dek");

        call("Logout", "");

        assertFalse(recovery.serviceLost());
    }

    @Test
    public void aFailedLogoutKeepsTheLoginWindow() {
        call("LoginAccount", "dek");
        recovery.signalReceived("node.login");
        service.script.add("{\"error\":\"logout failed\"}");

        call("Logout", "");

        assertTrue(recovery.serviceLost());
    }

    @Test
    public void aLogoutAnswerMadeOnThisSideKeepsTheLoginWindow() {
        call("LoginAccount", "dek");
        recovery.signalReceived("node.login");
        service.clientSideAnswer = "{\"result\":\"made here\"}";
        service.script.add(service.clientSideAnswer);

        call("Logout", "");

        assertTrue(recovery.serviceLost());
    }

    @Test
    public void aDeathUnderTheMessengerStartAfterNodeLoginIsADeathDuringTheLogin() {
        call(INIT, "a");
        call("LoginAccount", "dek");
        recovery.signalReceived("node.login");
        service.dieOnNextCall();

        call(CALL_PRIVATE_RPC, MESSENGER_START_ARGS);

        assertEquals(Arrays.asList(ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN),
                service.restarts);
    }

    @Test
    public void aDeathOnItsOwnBeforeTheMessengerStartAnsweredIsADeathDuringTheLogin() {
        call("LoginAccount", "dek");
        recovery.signalReceived("node.login");
        call(CALL_PRIVATE_RPC, OTHER_RPC_ARGS);

        assertTrue(recovery.serviceLost());
        assertEquals(ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN,
                recovery.restartReason("statusgo_service_disconnected"));
    }

    @Test
    public void aMessengerStartErrorAlsoEndsTheLogin() {
        call("LoginAccount", "dek");
        recovery.signalReceived("node.login");
        service.script.add(RPC_ERROR);
        call(CALL_PRIVATE_RPC, MESSENGER_START_ARGS);
        service.dieOnNextCall();

        call(CALL_PRIVATE_RPC, OTHER_RPC_ARGS);

        assertEquals(Arrays.asList(ServiceDeathRecovery.SERVICE_DIED_UNDER_CALL),
                service.restarts);
        assertEquals(0, service.messengerStarts);
    }

    @Test
    public void aMessengerStartResultIsReported() {
        call("LoginAccount", "dek");
        recovery.signalReceived("node.login");
        service.script.add(RPC_RESULT);

        call(CALL_PRIVATE_RPC, MESSENGER_START_ARGS);
        call(CALL_PRIVATE_RPC, OTHER_RPC_ARGS);

        assertEquals(1, service.messengerStarts);
    }

    @Test
    public void aMessengerStartAnswerMadeOnThisSideKeepsTheLoginOpen() {
        call("LoginAccount", "dek");
        recovery.signalReceived("node.login");
        service.clientSideAnswer = "{\"error\":\"status-go service not connected\"}";
        service.script.add(service.clientSideAnswer);

        call(CALL_PRIVATE_RPC, MESSENGER_START_ARGS);

        assertTrue(recovery.serviceLost());
    }

    @Test
    public void anRpcAnswerSucceedsWhenItsResultComesBeforeAnyError() {
        assertTrue(ServiceDeathRecovery.rpcSucceeded(utf8(RPC_RESULT)));
        assertFalse(ServiceDeathRecovery.rpcSucceeded(utf8(RPC_ERROR)));
        assertFalse(ServiceDeathRecovery.rpcSucceeded(utf8(ServiceDeathRecovery.SERVICE_DIED_RESPONSE)));
        assertFalse(ServiceDeathRecovery.rpcSucceeded(utf8("")));
        assertTrue(ServiceDeathRecovery.rpcSucceeded(
                utf8("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"error\":\"in a message\"}}")));
        final StringBuilder big = new StringBuilder("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":[");
        for (int i = 0; i < 100_000; i++) big.append("\"error\",");
        assertTrue(ServiceDeathRecovery.rpcSucceeded(utf8(big.append("1]}").toString())));
    }

    @Test
    public void otherSignalsDoNotEndTheLogin() {
        call("LoginAccount", "dek");

        recovery.signalReceived("node.ready");

        assertTrue(recovery.serviceLost());
    }

    @Test
    public void aRejectedLoginCallStartsNoLogin() {
        service.script.add("{\"error\":\"login in progress\"}");
        call("LoginAccount", "dek");

        assertFalse(recovery.serviceLost());
    }

    @Test
    public void aDeathUnderTheLoginCallIsAnsweredToTheCallerNotADeathDuringLogin() {
        call(INIT, "a");
        service.dieOnNextCall();
        call("LoginAccount", "dek");

        assertFalse(recovery.serviceLost());
        assertEquals(Arrays.asList(), service.restarts);
    }

    // Until a service answers a login, no later restart may run a silent login unmarked
    @Test
    public void aLaterLossAfterADeathUnderTheLoginCallStillCarriesTheMark() {
        call(INIT, "a");
        service.dieOnNextCall();
        call("LoginAccount", "dek");

        recovery.serviceLost();

        assertEquals(ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN,
                recovery.restartReason("statusgo_service_restarted"));
    }

    @Test
    public void aLaterLossAfterAnAnsweredLoginIsNotADeathDuringLogin() {
        call(INIT, "a");
        service.dieOnNextCall();
        call("LoginAccount", "dek");
        service.script.add(OK);
        service.script.add("{\"error\":\"wrong password\"}");
        call("LoginAccount", "dek");

        recovery.serviceLost();

        assertEquals("statusgo_service_restarted",
                recovery.restartReason("statusgo_service_restarted"));
    }

    // No service answered it: a later restart must still carry the mark
    @Test
    public void aClientSideTransportErrorOnTheNextLoginKeepsTheMark() {
        call(INIT, "a");
        service.dieOnNextCall();
        call("LoginAccount", "dek");
        service.clientSideAnswer = "{\"error\":\"shared memory request failed\"}";
        service.script.add(OK);
        service.script.add(service.clientSideAnswer);
        call("LoginAccount", "dek");

        recovery.serviceLost();

        assertEquals(ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN,
                recovery.restartReason("statusgo_service_restarted"));
    }

    @Test
    public void aDeathUnderAnotherCallWhileALoginRunsInterruptsTheLogin() {
        call(INIT, "a");
        call("LoginAccount", "dek");
        service.dieOnNextCall();

        assertEquals(DIED, call("GetLoginState", ""));

        assertEquals(Arrays.asList(ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN),
                service.restarts);
        assertFalse(recovery.serviceLost());
    }

    @Test
    public void aDeathUnderACallWhileLoggedInRestartsTheFrontend() {
        // The new service has no session: the UI must not stay on it
        call("LoginAccount", "dek");
        recovery.signalReceived("node.login");
        call(CALL_PRIVATE_RPC, MESSENGER_START_ARGS);
        service.dieOnNextCall();

        call("GetSettings", "x");

        assertEquals(Arrays.asList(ServiceDeathRecovery.SERVICE_DIED_UNDER_CALL),
                service.restarts);
    }

    @Test
    public void aDeathUnderTheReplayRestartsTheFrontend() {
        call(INIT, "a");
        recovery.serviceLost();
        service.dieOnNextCall();

        assertEquals(DIED, call("GetSettings", "x"));

        assertEquals(Arrays.asList(ServiceDeathRecovery.SERVICE_DIED_UNDER_CALL),
                service.restarts);
    }

    @Test
    public void aNodeLoginBeforeTheLoginStateAnswerEndsTheAdoptedLogin() {
        // The boot login finishes while GetLoginState is answering "inProgress"
        service.script.add("{\"state\":\"inProgress\",\"seq\":3}");
        service.duringNextSend = () -> recovery.signalReceived(
                utf8("{\"type\":\"node.login\",\"event\":{},\"timestamp\":1}"));

        call("GetLoginState", "");

        assertFalse(recovery.loginInProgress());
        call(CALL_PRIVATE_RPC, MESSENGER_START_ARGS);
        assertFalse(recovery.serviceLost());
    }

    @Test
    public void signalsAreReadWhileALoginStateCallRuns() {
        service.duringNextSend = () -> assertTrue(recovery.watchesSignals());
        call("GetLoginState", "");

        assertFalse(recovery.watchesSignals());
    }

    @Test
    public void signalsAreNotReadOutsideALogin() {
        assertFalse(recovery.watchesSignals());
        call("LoginAccount", "dek");
        assertTrue(recovery.watchesSignals());
    }

    @Test
    public void aServiceLostWhileLoggedInIsNotADeathDuringLogin() {
        call("LoginAccount", "dek");
        recovery.signalReceived("node.login");
        call(CALL_PRIVATE_RPC, MESSENGER_START_ARGS);
        call("GetSettings", "x");

        assertFalse(recovery.serviceLost());
    }

    @Test
    public void aLoginStateInProgressAnswerIsALoginInProgress() {
        // The adopt of a running boot login: this UI sent no login call
        service.script.add("{\"state\":\"inProgress\",\"seq\":3}");
        call("GetLoginState", "");

        assertTrue(recovery.serviceLost());
    }

    @Test
    public void nodeLoginAndTheMessengerStartEndAnAdoptedLogin() {
        service.script.add("{\"state\":\"inProgress\",\"seq\":3}");
        call("GetLoginState", "");

        recovery.signalReceived("node.login");
        call(CALL_PRIVATE_RPC, MESSENGER_START_ARGS);

        assertFalse(recovery.serviceLost());
    }

    @Test
    public void aLoginStateNoneAnswerEndsAnAdoptedLogin() {
        // The adopted boot login failed or was logged out: no node.login comes
        service.script.add("{\"state\":\"inProgress\",\"seq\":3}");
        call("GetLoginState", "");
        service.script.add("{\"state\":\"none\",\"seq\":3}");
        call("GetLoginState", "");

        assertFalse(recovery.loginInProgress());
        assertFalse(recovery.serviceLost());
    }

    @Test
    public void aLoginStateLoggedInOrNoneAnswerIsNoLoginInProgress() {
        service.script.add("{\"state\":\"none\",\"seq\":0}");
        call("GetLoginState", "");
        assertFalse(recovery.serviceLost());

        call("LoginAccount", "dek");
        service.script.add("{\"state\":\"loggedIn\",\"seq\":4,\"account\":{}}");
        call("GetLoginState", "");
        assertFalse(recovery.serviceLost());
    }

    @Test
    public void loginStateReadsTheStateField() {
        assertEquals("inProgress", ServiceDeathRecovery.loginState(
                utf8("{\"state\":\"inProgress\",\"seq\":1}")));
        assertEquals("", ServiceDeathRecovery.loginState(utf8("{\"error\":\"x\"}")));
        assertEquals("", ServiceDeathRecovery.loginState(utf8("not json")));
    }

    @Test
    public void theRestartReasonIsTheGivenOneWhenNoLoginWasLost() {
        assertEquals("statusgo_service_not_connected",
                recovery.restartReason("statusgo_service_not_connected"));
    }

    @Test
    public void everyRestartAfterADeathDuringLoginSaysSo() {
        call("LoginAccount", "dek");
        recovery.serviceLost();

        assertEquals(ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN,
                recovery.restartReason("statusgo_service_not_connected"));
        assertEquals(ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN,
                recovery.restartReason("statusgo_service_call_failed"));
    }

    @Test
    public void aLaterLossKeepsTheDeathDuringLogin() {
        call("LoginAccount", "dek");
        recovery.serviceLost();

        recovery.serviceLost();

        assertEquals(ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN,
                recovery.restartReason("statusgo_service_restarted"));
    }

    @Test
    public void aDeathUnderAnotherCallDuringLoginIsADeathDuringLogin() {
        call(INIT, "a");
        call("LoginAccount", "dek");
        service.dieOnNextCall();
        call("GetSettings", "x");

        assertEquals(ServiceDeathRecovery.SERVICE_DIED_DURING_LOGIN,
                recovery.restartReason("statusgo_service_disconnected"));
    }

    @Test
    public void aLoginThatReachesNodeLoginEndsTheDeathDuringLogin() {
        call("LoginAccount", "dek");
        recovery.serviceLost();

        call("LoginAccount", "dek");
        recovery.signalReceived("node.login");

        assertEquals("statusgo_service_disconnected",
                recovery.restartReason("statusgo_service_disconnected"));
    }

    @Test
    public void aLoginStateLoggedInAnswerEndsTheDeathDuringLogin() {
        call("LoginAccount", "dek");
        recovery.serviceLost();

        service.script.add("{\"state\":\"loggedIn\",\"seq\":4,\"account\":{}}");
        call("GetLoginState", "");

        assertEquals("statusgo_service_disconnected",
                recovery.restartReason("statusgo_service_disconnected"));
    }

    @Test
    public void aLossWhileACallWaitsForTheBindingReplaysBeforeTheCall() {
        call(INIT, "a");
        // Another thread's call died and rebinds while this one waits for the new binding
        service.onNextBind = recovery::serviceLost;

        call("CallPrivateRPC", "x");

        assertEquals(Arrays.asList("InitializeApplication(a)", "InitializeApplication(a)",
                "CallPrivateRPC(x)"), service.sent);
    }

    // The replayed service dies and a replacement is bound before the call goes out
    @Test
    public void theCallAfterAReplayGoesThroughTheServiceTheReplayInitialized() {
        call(INIT, "a");
        recovery.serviceLost();
        service.duringNextSend = () -> service.onNextBind = recovery::serviceLost;
        service.script.add(OK);
        service.dieOnNextCall();

        assertEquals(DIED, call("GetSettings", "x"));
        assertEquals(service.sentTo.get(1), service.sentTo.get(2));
        call("GetSettings", "y");

        assertEquals(Arrays.asList("InitializeApplication(a)", "InitializeApplication(a)",
                "GetSettings(x)", "InitializeApplication(a)", "GetSettings(y)"), service.sent);
        assertEquals(service.sentTo.get(3), service.sentTo.get(4));
    }

    @Test
    public void otherCallsResponsesAreNeverParsed() {
        call("GetSettings", "x");
        call("CallPrivateRPC", "[]");

        assertEquals(0, service.successChecks);
    }

    @Test
    public void aLoginCallThatThrowsStartsNoLogin() {
        service.throwOnNextCall = new IllegalStateException("transaction failed");
        try {
            call("LoginAccount", "dek");
        } catch (IllegalStateException expected) {
        }

        assertFalse(recovery.loginInProgress());
        assertFalse(recovery.serviceLost());
        assertEquals("statusgo_service_disconnected",
                recovery.restartReason("statusgo_service_disconnected"));
    }

    @Test
    public void succeededReadsTheErrorField() {
        assertTrue(ServiceDeathRecovery.succeeded(utf8("{\"error\":\"\"}")));
        assertTrue(ServiceDeathRecovery.succeeded(utf8("{\"accounts\":[]}")));
        assertFalse(ServiceDeathRecovery.succeeded(utf8("{\"error\":\"no\"}")));
        assertFalse(ServiceDeathRecovery.succeeded(utf8("not json")));
    }

    @Test
    public void aCallPrivateRpcTheServiceDiedUnderGetsAJsonRpcError() {
        call(INIT, "a");
        service.dieOnNextCall();

        call("CallPrivateRPC",
                "[\"{\\\"jsonrpc\\\":\\\"2.0\\\",\\\"id\\\":7,\\\"method\\\":\\\"x\\\"}\"]");

        assertEquals("{\"jsonrpc\":\"2.0\",\"id\":7,\"error\":{\"code\":-32000,"
                + "\"message\":\"status-go service died\"}}", service.lastDiedResponse);
    }

    @Test
    public void aCallPrivateRpcWithoutAReadableIdGetsANullId() {
        call(INIT, "a");
        service.dieOnNextCall();

        call("CallPrivateRPC", "not json");

        assertEquals("{\"jsonrpc\":\"2.0\",\"id\":null,\"error\":{\"code\":-32000,"
                + "\"message\":\"status-go service died\"}}", service.lastDiedResponse);
    }

    @Test
    public void aCallPrivateRpcAfterARefusedReplayGetsAJsonRpcErrorWithTheRefusal() {
        call(INIT, "a");
        recovery.serviceLost();
        service.script.add("{\"error\":\"not \\\"ready\\\"\"}");

        call("CallPrivateRPC", "[\"{\\\"id\\\":\\\"abc\\\"}\"]");

        assertEquals("{\"jsonrpc\":\"2.0\",\"id\":\"abc\",\"error\":{\"code\":-32000,"
                + "\"message\":\"not \\\"ready\\\"\"}}", service.lastDiedResponse);
    }

    // A replay the service answered with an error: the call gets that error, not a transport
    // error the UI would show as "interrupted" again and again
    @Test
    public void aReplayTheServiceRefusesAnswersTheCallWithTheRefusalAndStaysPending() {
        call(INIT, "a");
        recovery.serviceLost();
        service.script.add("{\"error\":\"bad config\"}");

        call("GetSettings", "x");
        assertEquals("{\"error\":\"bad config\"}", service.lastDiedResponse);
        call("GetSettings", "y");

        assertEquals(Arrays.asList("InitializeApplication(a)", "InitializeApplication(a)",
                "InitializeApplication(a)", "GetSettings(y)"), service.sent);
    }

    // The login never reached status-go: interrupted, so the silent login keeps its
    // "Stay logged in" credential and boot-login record
    @Test
    public void aLoginCallAfterARefusedReplayGetsTheTransportError() {
        call(INIT, "a");
        recovery.serviceLost();
        service.script.add("{\"error\":\"bad config\"}");

        call("LoginAccount", "dek");

        assertEquals(ServiceDeathRecovery.SERVICE_DIED_RESPONSE, service.lastDiedResponse);
        assertEquals(Arrays.asList("InitializeApplication(a)", "InitializeApplication(a)"),
                service.sent);
    }

    @Test
    public void aReplayThatNeverReachedTheServiceKeepsTheTransportError() {
        call(INIT, "a");
        recovery.serviceLost();
        service.clientSideAnswer = "{\"error\":\"status-go service not connected\"}";
        service.script.add(service.clientSideAnswer);

        call("LoginAccount", "dek");

        assertEquals(ServiceDeathRecovery.SERVICE_DIED_RESPONSE, service.lastDiedResponse);
    }

    @Test
    public void otherCallsTheServiceDiedUnderKeepThePlainError() {
        call(INIT, "a");
        service.dieOnNextCall();

        call("GetSettings", "x");

        assertEquals(ServiceDeathRecovery.SERVICE_DIED_RESPONSE, service.lastDiedResponse);
    }

    @Test
    public void serviceDiedResponseHasTheStubErrorShape() {
        assertEquals("{\"error\":\"status-go service died\"}",
                ServiceDeathRecovery.SERVICE_DIED_RESPONSE);
    }

    private static ByteBuffer utf8(String s) {
        return ByteBuffer.wrap(s.getBytes(StandardCharsets.UTF_8));
    }
}
