package app.status.mobile;

import android.app.Application;
import android.content.ContentProviderClient;
import android.content.Context;
import android.content.pm.ProviderInfo;
import android.os.Bundle;
import android.util.Base64;
import android.util.Log;

import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import java.security.UnrecoverableKeyException;

import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyPermanentlyInvalidatedException;
import android.security.keystore.KeyProperties;

/**
 * Framework-only silent secure storage used from Qt via JNI (SecureStorage QML type).
 *
 * Counterpart of SecureAndroidAuthentication with the OPPOSITE authentication contract:
 * the AES/GCM key in AndroidKeyStore is generated with user authentication NOT required,
 * so every operation is synchronous and never shows any system UI — this backs features
 * like "Stay logged in" where a credential must be readable silently at app startup.
 * The key never leaves the Keystore (hardware-backed where available); SharedPreferences
 * hold only {iv, ciphertext} per account and are excluded from all backups/transfers
 * (see res/xml/backup_rules.xml and data_extraction_rules.xml), keeping the credential
 * strictly device-local.
 *
 * The :statusgo process owns the entries (SecureStoreOwner); in any other process every call is
 * forwarded to it through SecureStoreProvider, so only one process ever commits this store.
 *
 * Every operation returns an explicit STATUS_* code (kept in sync with
 * securestorage_android.cpp) — absence and backend failure are never conflated:
 * STATUS_NOT_FOUND is returned only for genuine absence or corruption whose cleanup has
 * VERIFIABLY succeeded; failed cleanup or any backend error reports STATUS_ERROR, so
 * corrupted state can never linger behind a "does not exist" answer.
 *
 * All methods are synchronous and must not throw across JNI.
 */
public final class SecureStorageHelper {

    private static final String TAG = "SecureStorageHelper";

    // Deliberately distinct from SecureAndroidAuthentication's alias/prefs — the two
    // stores must never interfere (different keys, different auth requirements).
    private static final String ALIAS = "StatusSS_AES";
    private static final String PREFS_NAME = "StatusSecureStorage";
    private static final String KEY_CT_PREFIX = "ct_"; // ciphertext
    private static final String KEY_IV_PREFIX = "iv_"; // iv

    public static final String BOOT_LOGIN_RECORD_KEY = SecureStoreOwner.BOOT_LOGIN_RECORD_KEY;
    // The boot login's crash-loop guard (see BootLogin), plain entries in files of their own,
    // written by the owner process (:statusgo) only: its commits never rewrite the credential map.
    private static final String ATTEMPT_PREFS_NAME = "StatusBootLoginAttempt";
    private static final String BOOT_LOGIN_ATTEMPT_KEY = "status.bootLoginAttempt";
    private static final String REPLAYS_PREFS_NAME = "StatusBootLoginReplays";
    private static final String BOOT_LOGIN_REPLAYS_KEY = "status.bootLoginReplays";

    // Status codes (kept in sync with securestorage_android.cpp).
    public static final int STATUS_OK = SecureStoreOwner.STATUS_OK;
    public static final int STATUS_NOT_FOUND = SecureStoreOwner.STATUS_NOT_FOUND;
    public static final int STATUS_ERROR = SecureStoreOwner.STATUS_ERROR;

    // Android Keystore-generated AES/GCM IVs are exactly this long; any other decoded
    // length is a corrupted blob, not something cipher init could ever accept.
    private static final int GCM_IV_LENGTH = 12;

    private static SecureStorageHelper sInst;

    public static synchronized SecureStorageHelper getInstance(Context ctx) {
        if (sInst == null) sInst = new SecureStorageHelper(ctx.getApplicationContext());
        return sInst;
    }

    private final Context mContext;
    // Set in the owner process only.
    private final SecureStoreOwner mOwner;
    private final SecureStoreOwner.Ops mOps;

    private SecureStorageHelper(Context ctx) {
        this.mContext = ctx;
        if (isOwnerProcess(ctx)) {
            mOwner = new SecureStoreOwner(new SecureStoreOwner.Entries() {
                @Override
                public int set(String key, String value) {
                    return setEntry(key, value);
                }

                @Override
                public int get(String key, String[] out) {
                    return getEntry(key, out);
                }

                @Override
                public int has(String key) {
                    return hasEntry(key);
                }

                @Override
                public int delete(String key) {
                    return deleteEntry(key);
                }
            }, this::currentVersionCode,
                    recordJson -> app.status.mobile.ipc.BootLoginRecordStore.writeFromUi(mContext, recordJson)
                            ? STATUS_OK : STATUS_ERROR);
            mOps = SecureStoreOwner.client(mOwner::dispatch);
        } else {
            mOwner = null;
            mOps = SecureStoreOwner.client(this::callOwner);
        }
    }

    static String ownerAuthority(Context ctx) {
        return ctx.getPackageName() + ".securestore";
    }

    private static boolean isOwnerProcess(Context ctx) {
        String ownerProcess = ctx.getPackageName() + ":statusgo";
        try {
            final ProviderInfo info = ctx.getPackageManager().resolveContentProvider(ownerAuthority(ctx), 0);
            if (info != null && info.processName != null) ownerProcess = info.processName;
        } catch (Throwable t) {
            Log.w(TAG, "isOwnerProcess: provider lookup failed", t);
        }
        return ownerProcess.equals(Application.getProcessName());
    }

    /** SecureStoreProvider's call, in the owner process. */
    SecureStoreOwner.Reply dispatchAsOwner(String method, String arg, String value) {
        if (mOwner == null) return new SecureStoreOwner.Reply(STATUS_ERROR, null);
        return mOwner.dispatch(method, arg, value);
    }

    /**
     * An unstable provider reference: the owner process dying fails this call instead of
     * killing the calling process with it.
     */
    private SecureStoreOwner.Reply callOwner(String method, String arg, String value) throws Exception {
        final ContentProviderClient client =
                mContext.getContentResolver().acquireUnstableContentProviderClient(ownerAuthority(mContext));
        if (client == null) return null;
        try {
            final Bundle extras = new Bundle();
            extras.putString(SecureStoreProvider.EXTRA_VALUE, value);
            final Bundle reply = client.call(method, arg, extras);
            if (reply == null || !reply.containsKey(SecureStoreProvider.EXTRA_STATUS)) return null;
            return new SecureStoreOwner.Reply(reply.getInt(SecureStoreProvider.EXTRA_STATUS),
                    reply.getString(SecureStoreProvider.EXTRA_VALUE));
        } finally {
            client.close();
        }
    }

    /** Keystore reachable and usable (never prompts, never throws). */
    public boolean isAvailable() {
        try {
            KeyStore ks = KeyStore.getInstance("AndroidKeyStore");
            ks.load(null);
            return true;
        } catch (Throwable t) {
            Log.w(TAG, "isAvailable: Keystore unusable", t);
            return false;
        }
    }

    /** Encrypt and persist synchronously. */
    public int setCredential(String account, String secret) {
        return mOps.setCredential(account, secret);
    }

    /** On STATUS_OK the secret is written to out[0]. */
    public int getCredential(String account, String[] out) {
        return mOps.getCredential(account, out);
    }

    public int hasCredential(String account) {
        return mOps.hasCredential(account);
    }

    /** Remove the stored blob for an account. */
    public int deleteCredential(String account) {
        return mOps.deleteCredential(account);
    }

    /**
     * Stores the boot-login record written by the UI, stamped with this build's versionCode
     * so a later version can tell the record came from an older one.
     */
    public int setBootLoginRecord(String recordJson) {
        return mOps.setBootLoginRecord(recordJson);
    }

    /** On STATUS_OK the record JSON is written to out[0]. */
    public int getBootLoginRecord(String[] out) {
        return mOps.getBootLoginRecord(out);
    }

    public int deleteBootLoginRecord() {
        return mOps.deleteBootLoginRecord();
    }

    /** Deletes the record only when it belongs to keyUid; STATUS_NOT_FOUND otherwise. */
    public int deleteBootLoginRecordFor(String keyUid) {
        return mOps.deleteBootLoginRecordFor(keyUid);
    }

    private long currentVersionCode() throws android.content.pm.PackageManager.NameNotFoundException {
        return androidx.core.content.pm.PackageInfoCompat.getLongVersionCode(
                mContext.getPackageManager().getPackageInfo(mContext.getPackageName(), 0));
    }

    // ====== Entries at rest (owner process only) ======

    /** Encrypt and persist synchronously. */
    private int setEntry(String account, String secret) {
        try {
            Cipher enc;
            try {
                enc = newEncryptCipher();
            } catch (KeyPermanentlyInvalidatedException | UnrecoverableKeyException e) {
                // The key is dead (e.g. secure lock screen removed with policies that kill
                // keys, or a corrupted Keystore entry). Every stored blob is undecryptable
                // dead data — wipe consistently, then encrypt under a fresh key. A failed
                // wipe leaves the alias untouched so the next attempt retries.
                Log.w(TAG, "setCredential: key unusable, regenerating", e);
                if (!wipeAll()) return STATUS_ERROR;
                enc = newEncryptCipher();
            }
            byte[] ct = enc.doFinal(secret.getBytes(StandardCharsets.UTF_8));
            boolean stored = prefs().edit()
                    .putString(KEY_IV_PREFIX + account, Base64.encodeToString(enc.getIV(), Base64.NO_WRAP))
                    .putString(KEY_CT_PREFIX + account, Base64.encodeToString(ct, Base64.NO_WRAP))
                    .commit();
            return stored ? STATUS_OK : STATUS_ERROR;
        } catch (Throwable t) {
            Log.w(TAG, "setCredential failed", t);
            return STATUS_ERROR;
        }
    }

    /**
     * Decrypt synchronously; on STATUS_OK the secret is written to out[0].
     *
     * Corruption (incomplete pair, malformed Base64, unusable key, undecryptable blob) is
     * wiped before STATUS_NOT_FOUND is returned; when the wipe itself fails, STATUS_ERROR
     * is returned instead so hasCredential() cannot keep reporting ghost entries behind a
     * "does not exist" answer.
     */
    private int getEntry(String account, String[] out) {
        try {
            if (out == null || out.length < 1) return STATUS_ERROR;
            out[0] = null;

            final boolean hasIv = prefs().contains(KEY_IV_PREFIX + account);
            final boolean hasCt = prefs().contains(KEY_CT_PREFIX + account);
            if (!hasIv && !hasCt) return STATUS_NOT_FOUND;
            if (!hasIv || !hasCt) {
                // Half a pair is corruption — remove the remaining half, verified.
                Log.w(TAG, "getCredential: incomplete blob pair, wiping entry");
                return wipeEntry(account) ? STATUS_NOT_FOUND : STATUS_ERROR;
            }

            byte[] iv;
            byte[] ct;
            try {
                iv = loadBytes(KEY_IV_PREFIX + account);
                ct = loadBytes(KEY_CT_PREFIX + account);
            } catch (IllegalArgumentException e) {
                // Malformed Base64 — corruption, not absence.
                Log.w(TAG, "getCredential: malformed blob, wiping entry", e);
                return wipeEntry(account) ? STATUS_NOT_FOUND : STATUS_ERROR;
            }

            // Valid Base64 can still decode to an unusable payload; cipher init would
            // throw a non-recoverable exception on a wrong-length IV. That is corruption
            // too — wipe it (verified) instead of letting it reach the generic error
            // path and linger forever.
            if (iv == null || iv.length != GCM_IV_LENGTH || ct == null || ct.length == 0) {
                Log.w(TAG, "getCredential: invalid blob payload, wiping entry");
                return wipeEntry(account) ? STATUS_NOT_FOUND : STATUS_ERROR;
            }

            Cipher dec;
            try {
                dec = newDecryptCipher(iv);
            } catch (KeyPermanentlyInvalidatedException | UnrecoverableKeyException e) {
                // Key-level failure: every blob in this store is dead data.
                Log.w(TAG, "getCredential: key unusable, wiping store", e);
                return wipeAll() ? STATUS_NOT_FOUND : STATUS_ERROR;
            }

            try {
                out[0] = new String(dec.doFinal(ct), StandardCharsets.UTF_8);
                return STATUS_OK;
            } catch (javax.crypto.AEADBadTagException | javax.crypto.IllegalBlockSizeException e) {
                // Only these prove the BLOB is bad for this key: wrong key (e.g. restored
                // from another device despite the backup exclusions) or corrupted data —
                // unusable either way. Transient keystore failures (busy backend, pruned
                // operation, daemon restart) must NOT wipe a valid credential: they fall
                // through to the outer catch and report STATUS_ERROR.
                Log.w(TAG, "getCredential: undecryptable blob, wiping entry", e);
                return wipeEntry(account) ? STATUS_NOT_FOUND : STATUS_ERROR;
            }
        } catch (Throwable t) {
            // Transient backend failure — NOT "does not exist".
            Log.w(TAG, "getCredential failed", t);
            return STATUS_ERROR;
        }
    }

    /**
     * Presence-at-rest check (no prompt, no decryption). An incomplete pair is treated as
     * corruption: wiped (verified) and reported absent, or STATUS_ERROR when the wipe
     * fails.
     */
    private int hasEntry(String account) {
        try {
            final boolean hasIv = prefs().contains(KEY_IV_PREFIX + account);
            final boolean hasCt = prefs().contains(KEY_CT_PREFIX + account);
            if (hasIv && hasCt) return STATUS_OK;
            if (!hasIv && !hasCt) return STATUS_NOT_FOUND;

            Log.w(TAG, "hasCredential: incomplete blob pair, wiping entry");
            return wipeEntry(account) ? STATUS_NOT_FOUND : STATUS_ERROR;
        } catch (Throwable t) {
            Log.w(TAG, "hasCredential failed", t);
            return STATUS_ERROR;
        }
    }

    /**
     * Whether exactly one half of the {iv, ct} pair is stored. Read-only: wipes nothing. Read
     * under the owner's lock; only the owner process reads the entries.
     */
    public boolean hasIncompletePair(String account) {
        if (mOwner == null) return false;
        return mOwner.underLock(() -> {
            try {
                final android.content.SharedPreferences p = prefs();
                return p.contains(KEY_IV_PREFIX + account) != p.contains(KEY_CT_PREFIX + account);
            } catch (Throwable t) {
                Log.w(TAG, "hasIncompletePair failed", t);
                return false;
            }
        });
    }

    /** Remove the stored blob for an account. */
    private int deleteEntry(String account) {
        try {
            final boolean hasIv = prefs().contains(KEY_IV_PREFIX + account);
            final boolean hasCt = prefs().contains(KEY_CT_PREFIX + account);
            if (!hasIv && !hasCt) return STATUS_NOT_FOUND;
            return wipeEntry(account) ? STATUS_OK : STATUS_ERROR;
        } catch (Throwable t) {
            Log.w(TAG, "deleteCredential failed", t);
            return STATUS_ERROR;
        }
    }

    /**
     * Whether the stored boot-login record was written by another versionCode than this
     * build's (the app was updated since). False without a readable record.
     */
    public boolean isBootLoginRecordFromOtherVersion() {
        try {
            final String[] out = new String[1];
            if (getBootLoginRecord(out) != STATUS_OK) return false;
            return app.status.mobile.ipc.BootLoginRecordVersion.writtenByOtherVersion(out[0],
                    currentVersionCode());
        } catch (Throwable t) {
            Log.w(TAG, "isBootLoginRecordFromOtherVersion failed", t);
            return false;
        }
    }

    public String getBootLoginAttempt() {
        return getPlainEntry(attemptPrefs(), BOOT_LOGIN_ATTEMPT_KEY);
    }

    /** Stores the stamp, or clears it (null), synchronously; true when committed. */
    public boolean setBootLoginAttempt(String stamp) {
        return setPlainEntry(attemptPrefs(), BOOT_LOGIN_ATTEMPT_KEY, stamp);
    }

    public String getBootLoginReplays() {
        return getPlainEntry(replaysPrefs(), BOOT_LOGIN_REPLAYS_KEY);
    }

    /** Stores the entry, or clears it (null), synchronously; true when committed. */
    public boolean setBootLoginReplays(String entry) {
        return setPlainEntry(replaysPrefs(), BOOT_LOGIN_REPLAYS_KEY, entry);
    }

    private static String getPlainEntry(android.content.SharedPreferences prefs, String key) {
        final Object value = prefs.getAll().get(key);
        return value == null ? null : value.toString();
    }

    private static boolean setPlainEntry(android.content.SharedPreferences prefs, String key, String value) {
        try {
            final android.content.SharedPreferences.Editor edit = prefs.edit();
            if (value != null) {
                edit.putString(key, value);
            } else {
                edit.remove(key);
            }
            if (edit.commit()) return true;
            Log.w(TAG, "setPlainEntry " + key + ": commit failed");
        } catch (Throwable t) {
            Log.w(TAG, "setPlainEntry " + key + " failed", t);
        }
        return false;
    }

    // ====== Keystore helpers ======

    private SecretKey ensureKey() throws Exception {
        KeyStore ks = KeyStore.getInstance("AndroidKeyStore");
        ks.load(null);
        if (!ks.containsAlias(ALIAS)) {
            KeyGenParameterSpec spec = new KeyGenParameterSpec.Builder(
                    ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    // The whole point of this store: silently readable, no prompt ever.
                    .setUserAuthenticationRequired(false)
                    .build();
            KeyGenerator kg = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
            kg.init(spec);
            kg.generateKey();
        }
        KeyStore.SecretKeyEntry e = (KeyStore.SecretKeyEntry) ks.getEntry(ALIAS, null);
        return e.getSecretKey();
    }

    /**
     * Removes every stored blob and then the unusable AES key. Blobs are cleared first
     * (synchronously, result checked): if the alias were deleted first and the process
     * stopped before the prefs write, the next use would silently generate a fresh key
     * and the leftover ciphertext would become permanent ghost entries. Mirrors
     * SecureAndroidAuthentication.handleInvalidatedKey().
     *
     * @return true when the state is verifiably consistent again (blobs gone). Alias
     *         removal afterwards is best-effort: with the blobs gone no ghosts are
     *         possible, and a surviving dead alias merely re-triggers this cleanup.
     */
    private boolean wipeAll() {
        if (!prefs().edit().clear().commit()) {
            Log.w(TAG, "wipeAll: failed to clear credential blobs");
            return false;
        }
        try {
            KeyStore ks = KeyStore.getInstance("AndroidKeyStore");
            ks.load(null);
            if (ks.containsAlias(ALIAS)) ks.deleteEntry(ALIAS);
        } catch (Exception e) {
            Log.w(TAG, "wipeAll: failed to delete key alias", e);
        }
        return true;
    }

    /** Removes one account's blobs; the commit result is the verification. */
    private boolean wipeEntry(String account) {
        boolean ok = prefs().edit()
                .remove(KEY_IV_PREFIX + account)
                .remove(KEY_CT_PREFIX + account)
                .commit();
        if (!ok) Log.w(TAG, "wipeEntry: failed to remove blobs");
        return ok;
    }

    private Cipher newEncryptCipher() throws Exception {
        Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
        c.init(Cipher.ENCRYPT_MODE, ensureKey());
        return c;
    }

    private Cipher newDecryptCipher(byte[] iv) throws Exception {
        Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
        c.init(Cipher.DECRYPT_MODE, ensureKey(), new GCMParameterSpec(128, iv));
        return c;
    }

    // ====== Storage helpers ======

    private android.content.SharedPreferences prefs() {
        // Only the owner process (:statusgo) opens this file.
        return mContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
    }

    private android.content.SharedPreferences attemptPrefs() {
        return mContext.getSharedPreferences(ATTEMPT_PREFS_NAME, Context.MODE_PRIVATE);
    }

    private android.content.SharedPreferences replaysPrefs() {
        return mContext.getSharedPreferences(REPLAYS_PREFS_NAME, Context.MODE_PRIVATE);
    }

    /** @throws IllegalArgumentException on malformed Base64 (handled as corruption). */
    private byte[] loadBytes(String key) {
        String b64 = prefs().getString(key, null);
        return b64 == null ? null : Base64.decode(b64, Base64.NO_WRAP);
    }
}
