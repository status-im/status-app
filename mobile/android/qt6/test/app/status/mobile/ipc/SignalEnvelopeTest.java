package app.status.mobile.ipc;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;

import org.junit.Test;

public class SignalEnvelopeTest {
    @Test
    public void readsTypeFromGoMarshalledEnvelope() {
        assertEquals("node.login",
                SignalEnvelope.typeOf("{\"type\":\"node.login\",\"event\":{\"error\":\"\"},\"timestamp\":1}"));
    }

    @Test
    public void toleratesWhitespace() {
        assertEquals("local-notifications",
                SignalEnvelope.typeOf(" {\n \"type\" : \"local-notifications\" ,\"event\":{}}"));
    }

    @Test
    public void readsTypeWithoutTouchingTheEvent() {
        final StringBuilder big = new StringBuilder("{\"type\":\"community.found\",\"event\":");
        // Unterminated event: a DOM parse would throw, the prefix scan must not care.
        for (int i = 0; i < 100_000; i++) big.append("[\"x\",");
        assertEquals("community.found", SignalEnvelope.typeOf(big));
    }

    @Test
    public void unknownWhenTypeIsNotTheFirstKey() {
        assertEquals("", SignalEnvelope.typeOf("{\"event\":{\"type\":\"node.login\"},\"type\":\"x\"}"));
    }

    @Test
    public void unknownForMalformedInput() {
        assertEquals("", SignalEnvelope.typeOf((String) null));
        assertEquals("", SignalEnvelope.typeOf(""));
        assertEquals("", SignalEnvelope.typeOf("[]"));
        assertEquals("", SignalEnvelope.typeOf("{\"type\":"));
        assertEquals("", SignalEnvelope.typeOf("{\"type\":\"unterminated"));
        assertEquals("", SignalEnvelope.typeOf("{\"type\":42}"));
        assertEquals("", SignalEnvelope.typeOf("{\"type\":\"a\\\"b\"}"));
    }

    @Test
    public void readsTypeFromUtf8BufferWithoutConsumingIt() {
        final byte[] bytes = "{\"type\":\"community.found\",\"event\":{\"name\":\"caf\u00e9\"}}"
                .getBytes(StandardCharsets.UTF_8);
        final ByteBuffer direct = ByteBuffer.allocateDirect(bytes.length);
        direct.put(bytes).flip();

        assertEquals("community.found", SignalEnvelope.typeOf(direct));
        assertEquals(0, direct.position());
        assertEquals("community.found", SignalEnvelope.typeOf(ByteBuffer.wrap(bytes)));
    }

    @Test
    public void respectsBufferBounds() {
        final byte[] bytes = "{\"type\":\"node.login\"}".getBytes(StandardCharsets.UTF_8);
        assertEquals("", SignalEnvelope.typeOf(ByteBuffer.wrap(bytes, 0, 12)));
        assertEquals("node.login", SignalEnvelope.typeOf(ByteBuffer.wrap(bytes, 0, bytes.length)));
    }

    @Test
    public void unknownForNonAsciiType() {
        assertEquals("", SignalEnvelope.typeOf(
                ByteBuffer.wrap("{\"type\":\"t\u00e9\"}".getBytes(StandardCharsets.UTF_8))));
        assertEquals("", SignalEnvelope.typeOf((ByteBuffer) null));
    }

    @Test
    public void readsAnEventErrorFromGoMarshalledEnvelope() {
        assertTrue(SignalEnvelope.hasEventError(
                "{\"type\":\"node.login\",\"epoch\":3,\"event\":{\"error\":\"bad\"},\"timestamp\":1}"));
        assertTrue(SignalEnvelope.hasEventError(" { \"type\" : \"node.login\" , \"epoch\" : 0 ,"
                + " \"event\" : { \"error\" : \"bad\" } }"));
        assertTrue(SignalEnvelope.hasEventError(ByteBuffer.wrap(
                "{\"type\":\"node.login\",\"event\":{\"error\":\"b\u00e9d\"}}"
                        .getBytes(StandardCharsets.UTF_8))));
    }

    @Test
    public void anEventWithoutALeadingErrorHasNone() {
        assertFalse(SignalEnvelope.hasEventError(
                "{\"type\":\"node.login\",\"epoch\":3,\"event\":{\"error\":\"\"},\"timestamp\":1}"));
        assertFalse(SignalEnvelope.hasEventError(
                "{\"type\":\"node.login\",\"epoch\":3,\"event\":{\"settings\":{\"error\":\"x\"}}}"));
        assertFalse(SignalEnvelope.hasEventError("{\"type\":\"node.login\",\"event\":null}"));
        assertFalse(SignalEnvelope.hasEventError("{\"type\":\"node.login\",\"epoch\":3}"));
        assertFalse(SignalEnvelope.hasEventError("{\"type\":\"node.login\",\"epoch\":3,\"event\":{\"error\":"));
        assertFalse(SignalEnvelope.hasEventError("{\"type\":\"a\\\"b\",\"event\":{\"error\":\"bad\"}}"));
        assertFalse(SignalEnvelope.hasEventError("{\"type\":{},\"event\":{\"error\":\"bad\"}}"));
        assertFalse(SignalEnvelope.hasEventError((String) null));
        assertFalse(SignalEnvelope.hasEventError((ByteBuffer) null));
        assertFalse(SignalEnvelope.hasEventError(""));
    }

    @Test
    public void readsAnEventErrorWhateverItsPositionInTheEvent() {
        assertTrue(SignalEnvelope.hasEventError(
                "{\"type\":\"node.login\",\"event\":{\"seq\":3,\"error\":\"bad\"}}"));
        assertTrue(SignalEnvelope.hasEventError("{\"type\":\"node.login\",\"epoch\":1,\"event\":"
                + "{ \"seq\" : 3 , \"done\":true,\"none\":null,\"settings\":{\"a\":[1,{\"b\":\"}\\\"]\"}],"
                + "\"error\":\"\"},\"names\":[\"x\"],\"error\":\"bad\"},\"timestamp\":1}"));
        assertTrue(SignalEnvelope.hasEventError(ByteBuffer.wrap(
                "{\"type\":\"node.login\",\"event\":{\"seq\":3,\"error\":\"b\u00e9d\"}}"
                        .getBytes(StandardCharsets.UTF_8))));
    }

    @Test
    public void anEventWithoutAnErrorAnywhereAtItsTopHasNone() {
        assertFalse(SignalEnvelope.hasEventError("{\"type\":\"node.login\",\"event\":"
                + "{\"seq\":3,\"settings\":{\"error\":\"x\",\"k\":[\"error\"]},\"account\":{}}}"));
        assertFalse(SignalEnvelope.hasEventError(
                "{\"type\":\"node.login\",\"event\":{\"seq\":3,\"error\":\"\"}}"));
        assertFalse(SignalEnvelope.hasEventError(
                "{\"type\":\"node.login\",\"event\":{\"seq\":3,\"error\":null}}"));
        assertFalse(SignalEnvelope.hasEventError(
                "{\"type\":\"node.login\",\"event\":{\"seq\":3,\"settings\":{\"a\":\"b\"}"));
        assertFalse(SignalEnvelope.hasEventError(
                "{\"type\":\"node.login\",\"event\":{\"seq\":3,\"error\":"));
    }
}
