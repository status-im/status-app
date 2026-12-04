package app.status.mobile.ipc;

import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Set;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;

import org.json.JSONArray;
import org.json.JSONObject;

/**
 * What a status-go call does when the service process dies under it. The new process has lost
 * all in-memory state, so the call is never re-sent (a login that kills the service must not
 * loop): it answers {@link #SERVICE_DIED_RESPONSE}, and the next call first replays the last
 * successful InitializeApplication. A death under any call but a login restarts the frontend;
 * a restart after a death during a login (one this UI sent, or a boot login GetLoginState reported
 * in progress; until node.login) carries the login-interrupted mark.
 * A login without node.login (local pairing) stays open, so a later death skips one silent login.
 * After node.login the window stays open until the messenger start answers.
 * A successful Logout ends any login window.
 */
final class ServiceDeathRecovery {
    static final String INITIALIZE_APPLICATION = "InitializeApplication";
    // One of StartupOnboardingWrapper.qml's d.ipcTransportErrors
    static final String SERVICE_DIED_ERROR = "status-go service died";
    static final String SERVICE_DIED_RESPONSE = "{\"error\":\"" + SERVICE_DIED_ERROR + "\"}";
    static final String CALL_PRIVATE_RPC = "CallPrivateRPC";
    // Ends the session: no login is running after it
    static final String LOGOUT = "Logout";
    // The CallPrivateRPC method that starts the messenger after node.login
    static final String MESSENGER_START = "wakuext_startMessenger";
    private static final byte[] MESSENGER_START_UTF8 =
            MESSENGER_START.getBytes(StandardCharsets.UTF_8);
    // A JSON-RPC answer's "error" or "result" key comes within its first bytes
    private static final int RPC_ANSWER_PREFIX_BYTES = 256;
    static final String NODE_LOGIN_SIGNAL = "node.login";
    // Marks the login interrupted for the restarted UI (FrontendRestart)
    static final String SERVICE_DIED_DURING_LOGIN = "statusgo_service_died_during_login";
    static final String GET_LOGIN_STATE = "GetLoginState";
    static final String SERVICE_DIED_UNDER_CALL = "statusgo_service_call_failed";
    // Nim LoginState (src/app_service/service/accounts/dto/accounts.nim)
    private static final String LOGIN_STATE_IN_PROGRESS = "inProgress";
    private static final String LOGIN_STATE_LOGGED_IN = "loggedIn";
    private static final String LOGIN_STATE_NONE = "none";

    // The status-go calls that start a login; it ends with node.login
    private static final Set<String> LOGIN_METHODS = new HashSet<>(Arrays.asList(
            "LoginAccount", "CreateAccountAndLogin", "RestoreAccountAndLogin", "Login",
            "LoginWithConfig", "LoginWithKeycard"));

    /** The service process died during the call. */
    static final class ServiceDiedException extends Exception {
        ServiceDiedException(Throwable cause) {
            super(cause);
        }
    }

    interface Connection<B, R, E extends Exception> {
        /** The bound service, waiting for a binding in progress; null when none came up. */
        B bind();

        /** One call on that service. */
        R send(B service, String method, ByteBuffer argsUtf8) throws ServiceDiedException, E;

        /** The service died under a call, before anything about the loss is counted. */
        default void diedUnderCall() {}

        /** Whether a CallPrivateRPC answer is a JSON-RPC result, read from its first bytes. */
        default boolean rpcSucceeded(R response) {
            return succeeded(response);
        }

        /** The messenger start answered with a result. */
        default void messengerStarted() {}

        /** Drops the dead binding and binds a new service process. */
        void rebind();

        /** Now, or once the UI is visible again. */
        void restartFrontend(String reason);

        /** An answer made on this side for a call that is not sent (e.g. the service died). */
        R serviceDied(String response);

        /** The "error" of an answer, "" when none or unreadable. */
        default String error(R response) {
            return "";
        }

        boolean succeeded(R response);

        /** False for an error made on this side (the call never reached the service). */
        default boolean reachedService(R response) {
            return true;
        }

        /** Frees the replayed InitializeApplication's response. */
        void release(R response);

        /** The "state" of a GetLoginState answer, "" when none. */
        String loginState(R response);
    }

    private final Object lock = new Object();
    // Counts the service processes lost; written without the lock (binder callbacks)
    private final AtomicInteger losses = new AtomicInteger();
    private final AtomicBoolean loginInProgress = new AtomicBoolean();
    // From node.login until the messenger start reaches a service: still the login window
    private final AtomicBoolean messengerStartPending = new AtomicBoolean();
    // A messenger start succeeded in this process
    private volatile boolean messengerStarted;
    // A service was lost during a login, until a later login reaches node.login
    private final AtomicBoolean lostDuringLogin = new AtomicBoolean();
    // The last loss was under the login call, until a service answers a login or node.login
    private final AtomicBoolean lostUnderTheLoginCall = new AtomicBoolean();
    // GetLoginState calls running: a node.login can arrive before the answer is read
    private final AtomicInteger loginStateCalls = new AtomicInteger();
    private final AtomicInteger nodeLogins = new AtomicInteger();
    // Guarded by lock
    private byte[] lastInitArgs;
    // Guarded by lock: the losses count the service was last initialized at
    private int initializedAt;

    <B, R, E extends Exception> R call(Connection<B, R, E> connection, String method,
            ByteBuffer argsUtf8) throws E {
        final boolean isInit = INITIALIZE_APPLICATION.equals(method);
        // Bound before the check: a loss after it leaves this binding dead, so the call fails
        B service = connection.bind();
        // Held across the replay: no call reaches the new service before InitializeApplication
        synchronized (lock) {
            if (!isInit && replayPending()) {
                // The call goes to the service the replay initialized, even when it died since
                final B initialized = connection.bind();
                final R failed = replay(connection, initialized, method, argsUtf8);
                if (failed != null) return failed;
                service = initialized;
            }
        }
        final boolean isLogin = LOGIN_METHODS.contains(method);
        final boolean isLoginState = GET_LOGIN_STATE.equals(method);
        if (isLoginState) loginStateCalls.incrementAndGet();
        try {
            return sendTracked(connection, service, method, argsUtf8, isInit, isLogin,
                    isLoginState);
        } finally {
            if (isLoginState) loginStateCalls.decrementAndGet();
        }
    }

    private <B, R, E extends Exception> R sendTracked(Connection<B, R, E> connection, B service,
            String method, ByteBuffer argsUtf8, boolean isInit, boolean isLogin,
            boolean isLoginState) throws E {
        if (isLogin) loginInProgress.set(true);
        final int seen = losses.get();
        final int loginsSeen = nodeLogins.get();
        final R response;
        boolean answered = false;
        try {
            response = connection.send(service, method, argsUtf8);
            answered = true;
        } catch (ServiceDiedException e) {
            answered = true;
            return died(connection, isLogin, method, argsUtf8);
        } finally {
            // A login call that threw never started a login
            if (isLogin && !answered) loginInProgress.set(false);
        }
        if (isLogin && connection.reachedService(response)) lostUnderTheLoginCall.set(false);
        if (isMessengerStart(method, argsUtf8)) messengerStartAnswered(connection, response);
        if (LOGOUT.equals(method)) logoutAnswered(connection, response);
        // Other responses can be multi-MB: never parsed here
        if (!isLogin && !isInit && !isLoginState) return response;
        final boolean succeeded = connection.succeeded(response);
        if (isLogin && !succeeded) loginInProgress.set(false);
        if (isInit && succeeded) remember(argsUtf8, seen);
        if (isLoginState && succeeded) {
            loginStateReported(connection.loginState(response), loginsSeen);
        }
        return response;
    }

    /** The service process went away. True when a login was in progress; it is over. */
    boolean serviceLost() {
        losses.incrementAndGet();
        // Both cleared
        final boolean duringLogin =
                loginInProgress.getAndSet(false) | messengerStartPending.getAndSet(false);
        if (duringLogin) lostDuringLogin.set(true);
        return duringLogin;
    }

    boolean watchesSignals() {
        return loginInProgress.get() || loginStateCalls.get() > 0;
    }

    void signalReceived(ByteBuffer utf8) {
        if (watchesSignals()) {
            final String type = SignalEnvelope.typeOf(utf8);
            signalReceived(type,
                    NODE_LOGIN_SIGNAL.equals(type) && SignalEnvelope.hasEventError(utf8));
        }
    }

    /** A signal whose event has no error. */
    void signalReceived(String type) {
        signalReceived(type, false);
    }

    /** A failed node.login ends the login: no messenger start follows it. */
    void signalReceived(String type, boolean failed) {
        if (!NODE_LOGIN_SIGNAL.equals(type)) return;
        nodeLogins.incrementAndGet();
        loggedIn();
        messengerStartPending.set(!failed);
    }

    /** The reason every frontend restart carries: a death during login wins over the cause. */
    String restartReason(String reason) {
        return lostDuringLogin.get() || lostUnderTheLoginCall.get()
                ? SERVICE_DIED_DURING_LOGIN : reason;
    }

    /** A JSON-RPC answer has a "result" and no "error" before it, within its first bytes. */
    static boolean rpcSucceeded(ByteBuffer responseUtf8) {
        final ByteBuffer prefix = responseUtf8.duplicate();
        if (prefix.remaining() > RPC_ANSWER_PREFIX_BYTES) {
            prefix.limit(prefix.position() + RPC_ANSWER_PREFIX_BYTES);
        }
        final String head = StandardCharsets.UTF_8.decode(prefix).toString();
        final int result = head.indexOf("\"result\"");
        final int error = head.indexOf("\"error\"");
        return result >= 0 && (error < 0 || result < error);
    }

    boolean loginInProgress() {
        return loginInProgress.get();
    }

    static String loginState(ByteBuffer responseUtf8) {
        try {
            final String json = StandardCharsets.UTF_8.decode(responseUtf8.duplicate()).toString();
            return new JSONObject(json).optString("state", "");
        } catch (Exception e) {
            return "";
        }
    }

    static String error(ByteBuffer responseUtf8) {
        try {
            final String json = StandardCharsets.UTF_8.decode(responseUtf8.duplicate()).toString();
            return new JSONObject(json).optString("error", "");
        } catch (Exception e) {
            return "";
        }
    }

    static boolean succeeded(ByteBuffer responseUtf8) {
        try {
            final String json = StandardCharsets.UTF_8.decode(responseUtf8.duplicate()).toString();
            return new JSONObject(json).optString("error", "").isEmpty();
        } catch (Exception e) {
            return false;
        }
    }

    // The adopt of a boot login this UI didn't start is inside the login window too
    // An "inProgress" answer a node.login overtook is a finished login; "none": no login runs
    private void loginStateReported(String state, int loginsSeen) {
        if (LOGIN_STATE_IN_PROGRESS.equals(state)) {
            loginInProgress.set(true);
            // Re-checked after the set: a node.login counted later clears it itself
            if (nodeLogins.get() != loginsSeen) loginInProgress.set(false);
        } else if (LOGIN_STATE_LOGGED_IN.equals(state)) {
            loggedIn();
        } else if (LOGIN_STATE_NONE.equals(state)) {
            loginInProgress.set(false);
        }
    }

    private void loggedIn() {
        loginInProgress.set(false);
        lostDuringLogin.set(false);
        lostUnderTheLoginCall.set(false);
    }

    // Searched in the request in the login window, or until a messenger start succeeded
    private boolean isMessengerStart(String method, ByteBuffer argsUtf8) {
        return (messengerStartPending.get() || !messengerStarted)
                && CALL_PRIVATE_RPC.equals(method)
                && contains(argsUtf8, MESSENGER_START_UTF8);
    }

    private <R> void messengerStartAnswered(Connection<?, R, ?> connection, R response) {
        if (!connection.reachedService(response)) return;
        messengerStartPending.set(false);
        if (!connection.rpcSucceeded(response)) return;
        messengerStarted = true;
        connection.messengerStarted();
    }

    private <R> void logoutAnswered(Connection<?, R, ?> connection, R response) {
        if (!connection.reachedService(response) || !connection.succeeded(response)) return;
        loginInProgress.set(false);
        messengerStartPending.set(false);
    }

    private static boolean contains(ByteBuffer haystack, byte[] needle) {
        final int start = haystack.position();
        final int last = haystack.limit() - needle.length;
        outer:
        for (int i = start; i <= last; i++) {
            for (int j = 0; j < needle.length; j++) {
                if (haystack.get(i + j) != needle[j]) continue outer;
            }
            return true;
        }
        return false;
    }

    // Guarded by lock
    private boolean replayPending() {
        return lastInitArgs != null && initializedAt != losses.get();
    }

    // Under lock. Null when the new service is initialized, else the answer for the unsent
    // call. A failed replay stays pending.
    private <B, R, E extends Exception> R replay(Connection<B, R, E> connection, B service,
            String method, ByteBuffer argsUtf8) throws E {
        final int seen = losses.get();
        final R response;
        try {
            response = connection.send(service, INITIALIZE_APPLICATION,
                    ByteBuffer.wrap(lastInitArgs));
        } catch (ServiceDiedException e) {
            return died(connection, false, method, argsUtf8);
        }
        final boolean succeeded = connection.succeeded(response);
        // A login keeps the transport error: the silent login must not take a refusal for a
        // stale credential
        final String refusal = !succeeded && connection.reachedService(response)
                && !LOGIN_METHODS.contains(method) ? connection.error(response) : "";
        connection.release(response);
        if (!succeeded) {
            return connection.serviceDied(refusal.isEmpty()
                    ? serviceDiedResponse(method, argsUtf8)
                    : errorResponse(method, argsUtf8, refusal));
        }
        initializedAt = seen;
        return null;
    }

    private <R> R died(Connection<?, R, ?> connection, boolean underTheLoginCall, String method,
            ByteBuffer argsUtf8) {
        // First: the disconnect this death brings must not restart without the mark
        connection.diedUnderCall();
        final boolean duringLogin = serviceLost();
        // The login caller got the error; a later restart still carries the mark
        if (underTheLoginCall) {
            lostDuringLogin.set(false);
            lostUnderTheLoginCall.set(true);
        }
        connection.rebind();
        // The new service has no session; the login caller handles its own error
        if (!underTheLoginCall) {
            connection.restartFrontend(
                    duringLogin ? SERVICE_DIED_DURING_LOGIN : SERVICE_DIED_UNDER_CALL);
        }
        return connection.serviceDied(serviceDiedResponse(method, argsUtf8));
    }

    // CallPrivateRPC callers parse a JSON-RPC response
    static String serviceDiedResponse(String method, ByteBuffer argsUtf8) {
        return errorResponse(method, argsUtf8, SERVICE_DIED_ERROR);
    }

    private static String errorResponse(String method, ByteBuffer argsUtf8, String error) {
        final String quoted = JSONObject.quote(error);
        if (!CALL_PRIVATE_RPC.equals(method)) return "{\"error\":" + quoted + "}";
        return "{\"jsonrpc\":\"2.0\",\"id\":" + requestIdJson(argsUtf8)
                + ",\"error\":{\"code\":-32000,\"message\":" + quoted + "}}";
    }

    // The id of the request in the ["<request>"] argument list, null when unreadable
    private static String requestIdJson(ByteBuffer argsUtf8) {
        try {
            final String json = StandardCharsets.UTF_8.decode(argsUtf8.duplicate()).toString();
            final Object id = new JSONObject(new JSONArray(json).getString(0)).opt("id");
            if (id instanceof String) return JSONObject.quote((String) id);
            if (id instanceof Number) return JSONObject.numberToString((Number) id);
        } catch (Exception e) {
            // unreadable request
        }
        return "null";
    }

    private void remember(ByteBuffer argsUtf8, int seen) {
        final ByteBuffer src = argsUtf8.duplicate();
        final byte[] copy = new byte[src.remaining()];
        src.get(copy);
        synchronized (lock) {
            lastInitArgs = copy;
            initializedAt = seen;
        }
    }
}
