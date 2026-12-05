package app.status.mobile.ipc;

import org.json.JSONObject;

/** Boot login: after a phone restart the service process logs the last-used profile in by itself. */
public final class BootLogin {
    /** Whether the boot-login record JSON names keyUid as its profile. */
    public static boolean recordBelongsTo(String recordJson, String keyUid) {
        if (keyUid == null || keyUid.isEmpty()) return false;
        final JSONObject record = parse(recordJson);
        return record != null && keyUid.equals(record.optString("keyUid", ""));
    }

    private static JSONObject parse(String json) {
        if (json == null || json.isEmpty()) return null;
        try {
            return new JSONObject(json);
        } catch (Exception e) {
            return null;
        }
    }
}
