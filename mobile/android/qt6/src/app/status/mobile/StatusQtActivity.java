package app.status.mobile;

import org.qtproject.qt.android.bindings.QtActivity;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.content.pm.PackageManager;
import android.content.pm.ProviderInfo;
import androidx.core.splashscreen.SplashScreen;
import androidx.core.splashscreen.SplashScreenViewProvider;
import java.util.concurrent.atomic.AtomicBoolean;
import android.content.ClipData;
import android.content.ContentResolver;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.provider.Settings;
import android.util.Log;
import im.status.mobileui.PushNotificationHelper;
import android.content.ActivityNotFoundException;
import android.widget.Toast;
import java.io.File;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import android.os.Environment;
import android.provider.DocumentsContract;

public class StatusQtActivity extends QtActivity {
    private static final String TAG = "StatusQtActivity";
    private static final long RESTART_KILL_DELAY_MS = 250L;

    // QtActivityBase.onDestroy() can deadlock on Android during Qt/EGL teardown;
    // if it hasn't completed within this window we force-kill the UI process.
    private static final long TEARDOWN_WATCHDOG_MS = 3000L;

    private static final AtomicBoolean splashShouldHide = new AtomicBoolean(false);
    // Else the splash goes with the first screen
    private static volatile boolean splashHeldUntilReleased = false;
    // 0: no splash to hold
    private static volatile long splashShownAtMs = 0;
    private static final Handler uiHandler = new Handler(Looper.getMainLooper());
    // UI thread only: the system's splash view, kept in the window until released
    private static SplashScreenViewProvider heldSplashView = null;
    private static final Runnable removeHeldSplashView = () -> {
        if (heldSplashView == null)
            return;
        heldSplashView.remove();
        heldSplashView = null;
    };
    private static StatusQtActivity sInstance = null;

    // App-private cache subdirectory holding copies of shared image streams.
    // Copies are made immediately at receipt (OS read grants on content URIs
    // expire once the source activity result is consumed); the Nim side owns
    // deletion after send/cancel and only ever deletes inside a directory of
    // this name (share_intake_cache.nim keeps the same constant).
    private static final String SHARE_INTAKE_CACHE_DIR = "share-intake";

    // Java mirror of the Nim pending intake slot (single, last-wins across
    // kinds): holds the intake URL or shared payload until mainWindowReady,
    // since on a cold start the native side isn't up yet to receive it.
    // Setting one clears the other; a replaced share's cached image copies are
    // deleted. No routing here — that lives at the Nim external-intake seam.
    //
    // Written from the Android UI thread, taken from the Qt thread: everything
    // below is guarded by intakeLock. userLoggedIn lives under the same lock so
    // "park because not logged in" and "mainWindowReady takes the slot" cannot
    // interleave — otherwise a share parked just after the one-shot take would
    // never be delivered.
    private static final Object intakeLock = new Object();
    private static boolean userLoggedIn = false;
    private static String pendingIntakeUrl = null;
    private static String pendingIntakeShareText = null;
    private static String[] pendingIntakeShareImagePaths = null;
    private static OpenedFileIntake.OpenedFile pendingIntakeFile = null;
    // A ticket per intake (under intakeLock). A share or file whose background
    // work finishes after a newer intake is stale: before login any newer
    // intake wins, like the slot; logged in, only a newer one of its kind.
    private static final IntakeSerials intakeSerials = new IntakeSerials();

    // Shared streams and opened files are vetted, type-resolved and copied off
    // the Android UI thread: the copy reads provider-backed (possibly
    // network-backed) streams and a multi-image share would ANR
    // onCreate/onNewIntent. One thread keeps intakes in arrival order; the
    // result hops back to the UI thread for the deliver-or-park decision, so
    // Qt is only ever called from
    // the threads that called it before. Tasks capture the application
    // context, not the activity: a recreated activity is fine, and a
    // finishing one kills the process (onDestroy), so the executor is never
    // shut down.
    private static final ExecutorService intakeExecutor =
            Executors.newSingleThreadExecutor(r -> {
                Thread t = new Thread(r, "status-intake");
                t.setDaemon(true);
                return t;
            });

    // JNI hooks: implemented in native code (StatusQ urlschemeevent.cpp) to
    // forward external intake to Qt — URLs (deep links and arbitrary web
    // links) and shared content (share target; a shared link arrives as text
    // and must launch the share flow, not URL routing; imagePaths are the
    // app-private cached copies, never OS-managed URIs).
    private static native void passDeepLinkToQt(String deepLink);
    private static native void passShareToQt(String text, String[] imagePaths);
    // "Open with": the URL to load (a content:// URI in place or a private
    // copy) with the provider's name and type for it.
    private static native void passFileToQt(String fileUrl, String name, String mimeType,
                                            boolean readable, boolean copied);

    @Override
    public void onCreate(Bundle savedInstanceState) {
        splashHeldUntilReleased = SplashHoldRules.holdsUntilReleased(
                Build.VERSION.SDK_INT, isLauncherStart(getIntent()));

        // Initialize the status-go UI stub bridge early.
        // (In the service-based architecture this forwards to the separate status-go process.)
        StatusGoStub.setContext(this);
        StatusGoStub.ensureInitialized(this);

        // IMPORTANT: call super.onCreate() after starting/binding the service.
        // QtActivity may start the Qt (Nim) side during super.onCreate(), and the Nim
        // onboarding resume check queries the service immediately on startup.
        super.onCreate(savedInstanceState);
        sInstance = this;

        if (Build.VERSION.SDK_INT >= 31) { // Android 12+
            SplashScreen splashScreen = SplashScreen.installSplashScreen(this);
            splashShownAtMs = SystemClock.uptimeMillis();
            // Held as a view of the drawn window: an undrawn one has no focus, and Back then ends in an ANR
            splashScreen.setOnExitAnimationListener(splashView -> {
                heldSplashView = splashView;
                final long heldMs = SystemClock.uptimeMillis() - splashShownAtMs;
                if (SplashHoldRules.keepOnScreen(splashShouldHide.get(), heldMs))
                    uiHandler.postDelayed(removeHeldSplashView, SplashHoldRules.MAX_HOLD_MS - heldMs);
                else
                    removeHeldSplashView.run();
            });
        }
        // Set up shake detection (used for share-on-shake)
        ShakeDetector.start(this);
        // Set up density change detection
        DensityListener.start(this);
        // Set up memory pressure detection
        MemoryPressureListener.start(this);

        // A fresh launch can't have an in-flight share flow: drop cached
        // copies a previous run left behind (killed before send/cancel
        // cleanup), before this launch's intent adds new ones.
        if (savedInstanceState == null) {
            sweepShareIntakeCache();
            OpenedFileIntake.sweep(this);
            sweepPickedFileCopies();
        }

        // Delivery dedup, not routing: getIntent() on an Activity recreation
        // (unlock, config change, process-death restore) or a history/recents
        // launch returns the task-root intent — possibly a days-old VIEW/SEND
        // a previous instance already processed. Re-processing it clobbers a
        // newer buffered share (URL buffering clears the pending share) or
        // replays an old deep link. Only a truly fresh launch handles the
        // creation intent; fresh warm deliveries arrive via onNewIntent.
        if (savedInstanceState == null && !isHistoryLaunch(getIntent())) {
            handleUrlIntake(getIntent());
            handleShareIntake(getIntent());
        }
    }

    private static boolean isHistoryLaunch(Intent intent) {
        return intent != null
                && (intent.getFlags() & Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0;
    }

    // Launchers set the reset flag; a notification tap or another app reusing the launch intent doesn't
    private static boolean isLauncherStart(Intent intent) {
        return intent != null
                && Intent.ACTION_MAIN.equals(intent.getAction())
                && intent.hasCategory(Intent.CATEGORY_LAUNCHER)
                && (intent.getFlags() & Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED) != 0
                && !isHistoryLaunch(intent);
    }

    @Override
    protected void onResume() {
        super.onResume();
        ShakeDetector.onResume(this);
        // Inform the status-go service that UI is visible so it can suppress OS notifications.
        StatusGoStub.setUiVisible(true);
    }

    @Override
    protected void onPause() {
        ShakeDetector.onPause();
        // Inform the status-go service that UI is no longer in foreground.
        StatusGoStub.setUiVisible(false);
        super.onPause();
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        handleUrlIntake(intent);
        handleShareIntake(intent);
    }

    @Override
    protected void onDestroy() {
        sInstance = null;
        uiHandler.removeCallbacks(removeHeldSplashView);
        heldSplashView = null;
        // QtActivityBase.onDestroy() can deadlock on Android: the Qt render
        // thread blocks in eglSwapBuffers on a Surface Android already
        // destroyed, the Qt GUI thread waits on it, and this (Android UI)
        // thread waits on the GUI thread inside flushWindowSystemEvents.
        // When the activity is really finishing, guarantee the process dies
        // so the task clears from recents and the next launch is a clean
        // cold start. Armed before super.onDestroy() since that call is what
        // hangs; runs on its own daemon thread because the main thread is
        // exactly what gets stuck.
        if (isFinishing()) {
            Thread watchdog = new Thread(() -> {
                try { Thread.sleep(TEARDOWN_WATCHDOG_MS); }
                catch (InterruptedException ignored) {}
                Log.w(TAG, "Qt teardown did not complete within "
                        + TEARDOWN_WATCHDOG_MS + "ms; force-killing UI process "
                        + android.os.Process.myPid());
                android.os.Process.killProcess(android.os.Process.myPid());
            }, "status-teardown-watchdog");
            watchdog.setDaemon(true);
            watchdog.start();
        }
        super.onDestroy();
        if (isFinishing()) {
            // Teardown returned without deadlocking — still ensure the
            // process exits so no stale activity lingers in the task.
            Log.w(TAG, "onDestroy complete; force-killing UI process "
                    + android.os.Process.myPid() + " to clear the task");
            android.os.Process.killProcess(android.os.Process.myPid());
        }
    }

    // Called from Qt via JNI: whether the splash waits for releaseSplash.
    public static boolean holdsSplash() {
        return splashHeldUntilReleased;
    }

    // Called from Qt via JNI: its watchdog counts from where the limit here does.
    public static long splashHeldMs() {
        final long shownAtMs = splashShownAtMs;
        return shownAtMs == 0 ? 0 : SystemClock.uptimeMillis() - shownAtMs;
    }

    // Called from Qt via JNI once the launch destination is on screen.
    public static void releaseSplash() {
        splashShouldHide.set(true);
        uiHandler.post(removeHeldSplashView);
    }

    // Called from Qt via JNI when the main window is loaded. Takes the pending
    // slot atomically: once the fields are nulled under the lock, a later
    // clearPendingShare() cannot delete the files being forwarded.
    public static void mainWindowReady() {
        if (!splashHeldUntilReleased)
            releaseSplash();

        final String url;
        final String shareText;
        final String[] shareImagePaths;
        final OpenedFileIntake.OpenedFile file;
        synchronized (intakeLock) {
            userLoggedIn = true;
            url = pendingIntakeUrl;
            shareText = pendingIntakeShareText;
            shareImagePaths = pendingIntakeShareImagePaths;
            file = pendingIntakeFile;
            pendingIntakeUrl = null;
            pendingIntakeShareText = null;
            pendingIntakeShareImagePaths = null;
            pendingIntakeFile = null;
        }
        if (url != null) {
            passDeepLinkToQt(url);
        }
        // Text and image paths are always set (non-null) and cleared together.
        if (shareText != null) {
            passShareToQt(shareText, shareImagePaths);
        }
        if (file != null) {
            passFile(file);
        }
    }

    private static void passFile(OpenedFileIntake.OpenedFile file) {
        passFileToQt(file.url, file.name, file.mimeType, file.readable, file.copied);
    }

    // Thin, decision-free platform layer: extract the URL payload from the
    // VIEW intent and forward it to the external-intake seam.
    private void handleUrlIntake(Intent intent) {
        if (intent == null) return;
        String action = intent.getAction();
        Uri data = intent.getData();
        if (Intent.ACTION_VIEW.equals(action) && data != null) {
            if (isFileUri(data)) {
                // The file the system was asked about when Status offered to open its type.
                if (!DefaultViewer.isProbe(this, data))
                    handleFileIntake(data, intent.getType());
                else
                    DefaultViewer.offeredFileReturned(intent.getType());
                return;
            }
            synchronized (intakeLock) {
                intakeSerials.next();
                if (!userLoggedIn) {
                    pendingIntakeUrl = data.toString();
                    clearPendingShareLocked();
                    clearPendingFileLocked(getApplicationContext());
                    return;
                }
            }
            passDeepLinkToQt(data.toString());
        }
    }

    private static boolean isFileUri(Uri uri) {
        return ContentResolver.SCHEME_CONTENT.equals(uri.getScheme())
                || ContentResolver.SCHEME_FILE.equals(uri.getScheme());
    }

    // "Open with": the file is looked at off the UI thread (the provider may
    // be slow), then passed on like a URL, or parked until login.
    private void handleFileIntake(Uri uri, String type) {
        final IntakeSerials.Ticket ticket;
        synchronized (intakeLock) {
            ticket = intakeSerials.next();
        }
        final Context app = getApplicationContext();
        final Handler ui = new Handler(Looper.getMainLooper());
        intakeExecutor.execute(() -> {
            final OpenedFileIntake.OpenedFile file = OpenedFileIntake.receive(app, uri, type);
            ui.post(() -> deliverFile(app, ticket, file));
        });
    }

    // UI thread. Logged in, every file opens; before login the slot keeps the
    // newest intake and a file overtaken by a later one is dropped.
    private static void deliverFile(Context ctx, IntakeSerials.Ticket ticket,
                                    OpenedFileIntake.OpenedFile file) {
        synchronized (intakeLock) {
            if (!userLoggedIn) {
                if (intakeSerials.isStale(ticket, false)) {
                    OpenedFileIntake.discard(ctx, file);
                    return;
                }
                clearPendingShareLocked();
                clearPendingFileLocked(ctx);
                pendingIntakeUrl = null;
                pendingIntakeFile = file;
                return;
            }
        }
        passFile(file);
    }

    // Last-wins: a replaced pending file must not leak its copy.
    // Caller holds intakeLock.
    private static void clearPendingFileLocked(Context ctx) {
        OpenedFileIntake.discard(ctx, pendingIntakeFile);
        pendingIntakeFile = null;
    }

    // Thin, decision-free platform layer: extract the shared payload from the
    // SEND/SEND_MULTIPLE intent — copying image streams to app-private cache
    // right away, before any read grant can expire — and forward it to the
    // external-intake seam.
    private void handleShareIntake(Intent intent) {
        if (intent == null) return;
        String action = intent.getAction();
        boolean isSend = Intent.ACTION_SEND.equals(action);
        boolean isSendMultiple = Intent.ACTION_SEND_MULTIPLE.equals(action);
        if (!isSend && !isSendMultiple) return;
        String type = intent.getType();
        if (type == null) return;
        // Android matches "text/*" and "*/*" intents against our concrete
        // text/plain and image/* filters, so the type can be a wildcard.
        boolean isWildcard = "*/*".equals(type);
        boolean isImageShare = type.startsWith("image/") || isWildcard;
        if (!isImageShare && !(isSend && type.startsWith("text/"))) return;

        String text = intent.getStringExtra(Intent.EXTRA_TEXT);
        if (text == null || text.isEmpty()) {
            text = intent.getStringExtra(Intent.EXTRA_SUBJECT);
        }
        if (text == null) text = "";

        final String shareText = text;
        final boolean fileAttached = hasStream(intent);
        final IntakeSerials.Ticket ticket;
        synchronized (intakeLock) {
            ticket = intakeSerials.nextShare();
        }
        final Context app = getApplicationContext();
        final Handler ui = new Handler(Looper.getMainLooper());
        intakeExecutor.execute(() -> {
            final String[] imagePaths = isImageShare
                    ? copySharedImagesToCache(app, extractStreamUris(app, intent, isSendMultiple))
                    : new String[0];
            ui.post(() -> deliverShare(app, ticket, isImageShare, fileAttached, shareText,
                    imagePaths));
        });
    }

    // UI thread. The decision the synchronous path used to make, now applied
    // to the copied result: pass to Qt when logged in, else park.
    private static void deliverShare(Context ctx, IntakeSerials.Ticket ticket, boolean isImageShare,
                                     boolean fileAttached, String text, String[] imagePaths) {
        final boolean usable = !text.isEmpty() || imagePaths.length > 0;
        synchronized (intakeLock) {
            if (intakeSerials.isStale(ticket, userLoggedIn)) {
                deleteFiles(imagePaths);
                return;
            }
            if (usable && !userLoggedIn) {
                clearPendingShareLocked();
                clearPendingFileLocked(ctx);
                pendingIntakeShareText = text;
                pendingIntakeShareImagePaths = imagePaths;
                pendingIntakeUrl = null;
                return;
            }
        }
        if (!usable) {
            if (ShareIntakeRules.explainsNothingShared(usable, isImageShare, fileAttached)) {
                Toast.makeText(ctx, "Only images and text can be shared to Status",
                        Toast.LENGTH_LONG).show();
            }
            return;
        }
        passShareToQt(text, imagePaths);
    }

    // A file in the share (a .txt arrives as text/plain with one), whatever its type.
    private static boolean hasStream(Intent intent) {
        if (intent.hasExtra(Intent.EXTRA_STREAM)) return true;
        final ClipData clip = intent.getClipData();
        if (clip == null) return false;
        for (int i = 0; i < clip.getItemCount(); ++i) {
            if (clip.getItemAt(i).getUri() != null) return true;
        }
        return false;
    }

    // Last-wins: a replaced pending share must not leak its cached copies.
    // Caller holds intakeLock.
    private static void clearPendingShareLocked() {
        if (pendingIntakeShareImagePaths != null) {
            deleteFiles(pendingIntakeShareImagePaths);
        }
        pendingIntakeShareImagePaths = null;
        pendingIntakeShareText = null;
    }

    private static void deleteFiles(String[] paths) {
        for (String path : paths) {
            new File(path).delete();
        }
    }

    private static List<Uri> extractStreamUris(Context ctx, Intent intent, boolean multiple) {
        ArrayList<Uri> uris = new ArrayList<>();
        if (multiple) {
            ArrayList<Uri> streams = intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM);
            if (streams != null) {
                for (Uri stream : streams) {
                    if (isSharableStream(ctx, stream)) uris.add(stream);
                }
            }
        } else {
            Uri stream = intent.getParcelableExtra(Intent.EXTRA_STREAM);
            if (isSharableStream(ctx, stream)) uris.add(stream);
        }
        return uris;
    }

    // The sender chooses the URI but we do the opening, so an unvetted stream
    // makes us a confused deputy: openInputStream() resolves file:// directly,
    // and a content:// URI on one of our OWN providers is readable by us
    // regardless of what the sender can reach. Either lets a zero-permission
    // app name a path in our private storage and have us copy it out.
    // Accept only content:// from somebody else.
    private static boolean isSharableStream(Context ctx, Uri uri) {
        if (uri == null) return false;
        if (!ContentResolver.SCHEME_CONTENT.equals(uri.getScheme())) {
            Log.w(TAG, "share intake: rejecting non-content stream: " + uri.getScheme());
            return false;
        }
        if (belongsToUs(ctx, uri)) {
            Log.w(TAG, "share intake: rejecting stream on our own provider: " + uri.getAuthority());
            return false;
        }
        return true;
    }

    // Resolved through PackageManager rather than compared against a literal:
    // the authority carries applicationIdSuffix (".debug"), and this also
    // covers any provider we add later.
    static boolean belongsToUs(Context ctx, Uri uri) {
        final String authority = uri.getAuthority();
        if (authority == null) return true; // unresolvable: treat as untrusted
        final ProviderInfo info =
                ctx.getPackageManager().resolveContentProvider(authority, 0);
        // Unknown authority: not ours, and openInputStream would fail anyway.
        if (info == null) return false;
        return ctx.getPackageName().equals(info.packageName);
    }

    // One over the composer's limit (Constants.maxUploadFiles): it keeps 30
    // and the extra image makes it show the limit warning.
    private static final int MAX_SHARED_IMAGES = 31;

    // Background thread. Copies up to MAX_SHARED_IMAGES shared image streams
    // into the share-intake cache dir and returns the copies' absolute paths. The
    // intent's declared type is the sender's claim about the share as a
    // whole; only the provider's per-stream answer is authoritative, so every
    // stream is resolved and anything not image/* is dropped. Streams that
    // fail to copy are skipped (the rest of the share still goes through).
    private static String[] copySharedImagesToCache(Context ctx, List<Uri> uris) {
        if (uris.isEmpty()) return new String[0];
        ArrayList<String> paths = new ArrayList<>();
        File dir = new File(ctx.getCacheDir(), SHARE_INTAKE_CACHE_DIR);
        if (!dir.exists() && !dir.mkdirs()) {
            Log.w(TAG, "share intake: cannot create cache dir " + dir);
            return new String[0];
        }
        ContentResolver resolver = ctx.getContentResolver();
        int index = 0;
        for (Uri uri : uris) {
            if (paths.size() == MAX_SHARED_IMAGES) break;
            String mime = resolver.getType(uri);
            if (mime == null || !mime.startsWith("image/")) {
                Log.w(TAG, "share intake: dropping non-image stream (" + mime + ")");
                continue;
            }
            File out = ShareImageTranscoder.copyNormalized(ctx, uri, mime, dir,
                    "share-" + System.currentTimeMillis() + "-" + (index++));
            if (out != null) paths.add(out.getAbsolutePath());
        }
        return paths.toArray(new String[0]);
    }

    private void sweepShareIntakeCache() {
        File[] files = new File(getCacheDir(), SHARE_INTAKE_CACHE_DIR).listFiles();
        if (files == null) return;
        for (File file : files) {
            file.delete();
        }
    }

    // Copies of files picked in the app's file dialogs, including those older
    // builds left in the cache root.
    private void sweepPickedFileCopies() {
        File[] copies = new File(getCacheDir(), PickedFileRules.COPIES_DIR).listFiles();
        if (copies != null) {
            for (File file : copies) {
                file.delete();
            }
        }
        File[] entries = getCacheDir().listFiles();
        if (entries == null) return;
        for (File file : entries) {
            if (file.isFile() && PickedFileRules.isLegacyCopyName(file.getName())) {
                file.delete();
            }
        }
    }

    // Backgrounds the whole task, revealing the app the user came from — used
    // when the share flow is cancelled ("cancel returns to the source app").
    // Called from Qt via JNI.
    public static void moveAppTaskToBack() {
        final StatusQtActivity activity = sInstance;
        if (activity != null) {
            activity.runOnUiThread(() -> activity.moveTaskToBack(true));
        }
    }

    private static final String EXTERNAL_STORAGE_AUTHORITY = "com.android.externalstorage.documents";

    /**
     * Shows a completed download in the system file UI. Called from Qt via JNI.
     * MobileWebView publishes it into the public Download folder (ADR 0006), so
     * aim at the file there; a file UI given the document URI opens its folder.
     */
    public static void showDownload(String path) {
        if (sInstance == null) return;

        final String name = path == null ? "" : new File(path).getName();
        final String documentId = "primary:" + Environment.DIRECTORY_DOWNLOADS
                + (name.isEmpty() ? "" : "/" + name);
        final Intent inFolder = new Intent(Intent.ACTION_VIEW)
                .setDataAndType(
                        DocumentsContract.buildDocumentUri(EXTERNAL_STORAGE_AUTHORITY, documentId),
                        DocumentsContract.Document.MIME_TYPE_DIR)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        if (startActivityOrLog(inFolder)) return;

        final Intent downloadsList = new Intent(android.app.DownloadManager.ACTION_VIEW_DOWNLOADS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        if (startActivityOrLog(downloadsList)) return;

        toastOnUiThread("No app can show the Downloads folder");
    }

    /// Vendor ROMs drop or restrict these activities; a refusal is expected.
    private static boolean startActivityOrLog(Intent intent) {
        try {
            sInstance.startActivity(intent);
            return true;
        } catch (ActivityNotFoundException | SecurityException e) {
            Log.w(TAG, "activity refused: " + intent.getAction(), e);
            return false;
        }
    }

    /// JNI calls arrive on Qt's thread, which has no Looper to post a Toast from.
    private static void toastOnUiThread(String text) {
        final StatusQtActivity activity = sInstance;
        if (activity == null) return;
        activity.runOnUiThread(() -> Toast.makeText(activity, text, Toast.LENGTH_SHORT).show());
    }

    // Opens the system Accessibility Settings screen. Called from Qt via JNI.
    public static void openAccessibilitySettings() {
        if (sInstance == null) return;
        final Intent intent = new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        if (!startActivityOrLog(intent))
            toastOnUiThread("Unable to open Accessibility Settings");
    }

    /**
     * Restarts the UI process and optionally stops the separate status-go service process.
     *
     * Called from Qt via JNI.
     */
    public static void restartApplication(boolean killBackend) {
        final StatusQtActivity activity = sInstance;
        final android.content.Context context = activity != null
                ? activity
                : StatusGoStub.getContext();

        if (context == null) {
            Log.w(TAG, "restartApplication: context is null");
            return;
        }

        if (killBackend) {
            StatusGoStub.stopService();
        }

        try {
            Intent launch = context.getPackageManager()
                    .getLaunchIntentForPackage(context.getPackageName());
            if (launch != null) {
                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK);
                context.startActivity(launch);
            } else {
                Log.w(TAG, "restartApplication: launch intent is null");
            }
        } catch (Throwable t) {
            Log.w(TAG, "restartApplication failed", t);
        }

        new Handler(Looper.getMainLooper()).postDelayed(
                () -> android.os.Process.killProcess(android.os.Process.myPid()),
                RESTART_KILL_DELAY_MS
        );
    }
}
