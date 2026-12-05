package app.status.mobile.ipc;

import java.nio.ByteBuffer;

/**
 * Reads the type of a status-go signal envelope without parsing the whole document.
 *
 * status-go marshals {@code {"type":...,"event":...,"timestamp":...}} with "type" as the
 * first key, so the type is found by scanning the prefix. Anything else yields "".
 * Kept free of Android dependencies so it runs in JVM unit tests.
 */
public final class SignalEnvelope {
    private static final String TYPE_KEY = "\"type\"";
    private static final String EVENT_KEY = "\"event\"";
    private static final String ERROR_KEY = "\"error\"";

    private SignalEnvelope() {}

    /** Reads from {@code utf8}'s position to its limit without moving the position. */
    public static String typeOf(ByteBuffer utf8) {
        return utf8 == null ? "" : typeOf(new Latin1View(utf8));
    }

    public static String typeOf(CharSequence json) {
        if (json == null) return "";
        final int n = json.length();
        int i = skipWhitespace(json, 0, n);
        if (i >= n || json.charAt(i) != '{') return "";
        i = skipWhitespace(json, i + 1, n);
        if (!regionMatches(json, i, n, TYPE_KEY)) return "";
        i = skipWhitespace(json, i + TYPE_KEY.length(), n);
        if (i >= n || json.charAt(i) != ':') return "";
        i = skipWhitespace(json, i + 1, n);
        if (i >= n || json.charAt(i) != '"') return "";
        final int start = ++i;
        for (; i < n; i++) {
            final char c = json.charAt(i);
            if (c == '"') return json.subSequence(start, i).toString();
            // Escaped types never occur in practice; treat them as unknown.
            if (c == '\\' || c < 0x20 || c > 0x7e) return "";
        }
        return "";
    }

    /** Reads from {@code utf8}'s position to its limit without moving the position. */
    public static boolean hasEventError(ByteBuffer utf8) {
        return utf8 != null && hasEventError(new Latin1View(utf8));
    }

    /**
     * Whether the event starts with a non-empty "error". status-go marshals it first
     * (NodeLoginEvent), after the envelope's "type" and "epoch"; only string or number values
     * may come before "event".
     */
    public static boolean hasEventError(CharSequence json) {
        if (json == null) return false;
        final int n = json.length();
        int i = skipWhitespace(json, 0, n);
        if (i >= n || json.charAt(i) != '{') return false;
        i++;
        while (true) {
            i = skipWhitespace(json, i, n);
            if (regionMatches(json, i, n, EVENT_KEY)) {
                i = afterColon(json, i + EVENT_KEY.length(), n);
                if (i < 0 || i >= n || json.charAt(i) != '{') return false;
                i = skipWhitespace(json, i + 1, n);
                if (!regionMatches(json, i, n, ERROR_KEY)) return false;
                i = afterColon(json, i + ERROR_KEY.length(), n);
                return i >= 0 && i + 1 < n && json.charAt(i) == '"' && json.charAt(i + 1) != '"';
            }
            i = skipString(json, i, n);
            if (i < 0) return false;
            i = afterColon(json, i, n);
            if (i < 0) return false;
            i = skipScalar(json, i, n);
            if (i < 0) return false;
            i = skipWhitespace(json, i, n);
            if (i >= n || json.charAt(i) != ',') return false;
            i++;
        }
    }

    // The index after the ':' and its whitespace, -1 when none
    private static int afterColon(CharSequence s, int i, int n) {
        i = skipWhitespace(s, i, n);
        if (i >= n || s.charAt(i) != ':') return -1;
        return skipWhitespace(s, i + 1, n);
    }

    // The index after a string without escapes, -1 when none
    private static int skipString(CharSequence s, int i, int n) {
        if (i >= n || s.charAt(i) != '"') return -1;
        for (i++; i < n; i++) {
            final char c = s.charAt(i);
            if (c == '"') return i + 1;
            if (c == '\\') return -1;
        }
        return -1;
    }

    // The index after a string or a number, -1 when neither
    private static int skipScalar(CharSequence s, int i, int n) {
        if (i < n && s.charAt(i) == '"') return skipString(s, i, n);
        final int start = i;
        while (i < n && "-+.0123456789eE".indexOf(s.charAt(i)) >= 0) i++;
        return i > start ? i : -1;
    }

    private static int skipWhitespace(CharSequence s, int i, int n) {
        while (i < n) {
            final char c = s.charAt(i);
            if (c != ' ' && c != '\n' && c != '\r' && c != '\t') break;
            i++;
        }
        return i;
    }

    private static boolean regionMatches(CharSequence s, int i, int n, String expected) {
        if (n - i < expected.length()) return false;
        for (int k = 0; k < expected.length(); k++) {
            if (s.charAt(i + k) != expected.charAt(k)) return false;
        }
        return true;
    }

    /** Bytes as chars, so non-ASCII bytes never match the ASCII structure being scanned. */
    private static final class Latin1View implements CharSequence {
        private final ByteBuffer buf;
        private final int offset;
        private final int length;

        Latin1View(ByteBuffer buf) {
            this(buf, buf.position(), buf.remaining());
        }

        private Latin1View(ByteBuffer buf, int offset, int length) {
            this.buf = buf;
            this.offset = offset;
            this.length = length;
        }

        @Override
        public int length() {
            return length;
        }

        @Override
        public char charAt(int index) {
            return (char) (buf.get(offset + index) & 0xff);
        }

        @Override
        public CharSequence subSequence(int start, int end) {
            return new Latin1View(buf, offset + start, end - start);
        }

        @Override
        public String toString() {
            final char[] chars = new char[length];
            for (int i = 0; i < length; i++) chars[i] = charAt(i);
            return new String(chars);
        }
    }
}
