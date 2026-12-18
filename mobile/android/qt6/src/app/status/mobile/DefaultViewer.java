package app.status.mobile;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.net.Uri;
import android.provider.Settings;
import android.util.Log;

import androidx.core.content.FileProvider;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

/**
 * Whether Status opens a file type by default, and the way there and back. Only
 * the user picks a default, with "Always" when the system asks which app opens
 * the type.
 */
public final class DefaultViewer {
    private static final String TAG = "StatusDefaultViewer";

    // The Opened File the system was last asked about; it comes back when the user picks Status.
    private static volatile Uri offeredFile;
    // The type of the last offered file that came back to Status.
    private static volatile String returnedType;

    private DefaultViewer() {}

    /**
     * See {@link DefaultViewerRules#state}; "" for a type Status does not claim.
     * fileUrl is the Opened File on show, or "". Called from Qt via JNI.
     */
    public static String state(Context ctx, String mimeType, String fileUrl) {
        if (!DefaultViewerRules.isType(mimeType)) {
            return "";
        }
        try {
            PackageManager pm = ctx.getPackageManager();
            Intent view = askIntent(ctx, pm, mimeType, fileUrl);
            ResolveInfo chosen = pm.resolveActivity(view, PackageManager.MATCH_DEFAULT_ONLY);
            if (chosen == null || chosen.activityInfo == null) {
                return DefaultViewerRules.state(ctx.getPackageName(), null, false, null, false);
            }
            return DefaultViewerRules.state(ctx.getPackageName(),
                    chosen.activityInfo.packageName, isCandidate(pm, view, chosen),
                    String.valueOf(chosen.loadLabel(pm)), mimeType.equalsIgnoreCase(returnedType));
        } catch (RuntimeException e) {
            Log.w(TAG, "could not tell the default viewer: " + e.getClass().getSimpleName());
            return "";
        }
    }

    /**
     * Asks the system which app opens the type. False when it would not ask:
     * an app opens the type already. fileUrl is the Opened File on show, or "".
     * Called from Qt via JNI.
     */
    public static boolean offer(Activity activity, String mimeType, String fileUrl) {
        if (!DefaultViewerRules.isType(mimeType)) {
            return false;
        }
        try {
            PackageManager pm = activity.getPackageManager();
            Intent view = askIntent(activity, pm, mimeType, fileUrl);
            ResolveInfo chosen = pm.resolveActivity(view, PackageManager.MATCH_DEFAULT_ONLY);
            if (chosen == null || chosen.activityInfo == null) {
                return false;
            }
            if (isCandidate(pm, view, chosen)) {
                return false;
            }
            if (isOwn(activity, view.getData())) {
                writeProbe(activity, DefaultViewerRules.probeName(mimeType));
                view.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                offeredFile = null;
            } else {
                // Another app's file: Status cannot pass its read access on.
                offeredFile = view.getData();
            }
            returnedType = null;
            activity.startActivity(view);
            return true;
        } catch (ActivityNotFoundException | SecurityException | IOException e) {
            Log.w(TAG, "could not offer the default viewer: " + e.getClass().getSimpleName());
            return false;
        }
    }

    /** The types the user chose Status for. Called from Qt via JNI. */
    public static String[] types(Context ctx) {
        List<String> own = new ArrayList<>();
        try {
            PackageManager pm = ctx.getPackageManager();
            for (String type : DefaultViewerRules.TYPES) {
                // The choice holds for the apps of the file it was made with: the probe's or a media file's.
                if (opensByChoice(ctx, pm, viewIntent(ctx, type))
                        || opensByChoice(ctx, pm, new Intent(Intent.ACTION_VIEW)
                                .setDataAndType(Uri.parse(DefaultViewerRules.mediaUri(type)), type))) {
                    own.add(type);
                }
            }
        } catch (RuntimeException e) {
            Log.w(TAG, "could not list the default types: " + e.getClass().getSimpleName());
        }
        return own.toArray(new String[0]);
    }

    private static boolean opensByChoice(Context ctx, PackageManager pm, Intent view) {
        ResolveInfo chosen = pm.resolveActivity(view, PackageManager.MATCH_DEFAULT_ONLY);
        if (chosen == null || chosen.activityInfo == null) {
            return false;
        }
        int candidates = pm.queryIntentActivities(view, PackageManager.MATCH_DEFAULT_ONLY).size();
        return DefaultViewerRules.opensByChoice(ctx.getPackageName(), chosen.activityInfo.packageName, candidates);
    }

    /**
     * Stops Status opening any type by default. When the system keeps a type,
     * opens Status's app settings, where the user clears it. True when Status
     * opens no type by default afterwards. Called from Qt via JNI.
     */
    @SuppressWarnings("deprecation")
    public static boolean reset(Activity activity) {
        try {
            activity.getPackageManager().clearPackagePreferredActivities(activity.getPackageName());
        } catch (RuntimeException e) {
            Log.w(TAG, "could not clear the defaults: " + e.getClass().getSimpleName());
        }
        if (types(activity).length == 0) {
            return true;
        }
        try {
            activity.startActivity(appSettings(activity.getPackageName()));
        } catch (ActivityNotFoundException e) {
            Log.w(TAG, "no app settings to clear the defaults in");
        }
        return false;
    }

    /**
     * What the system says about the type, for the log: who opens it and which
     * apps it chooses from, for the probe and for the Opened File. Called from Qt via JNI.
     */
    public static String report(Context ctx, String mimeType, String fileUrl) {
        if (!DefaultViewerRules.isType(mimeType)) {
            return "";
        }
        try {
            PackageManager pm = ctx.getPackageManager();
            Intent probe = viewIntent(ctx, mimeType);
            StringBuilder report = new StringBuilder("type=").append(mimeType)
                    .append(" sdk=").append(android.os.Build.VERSION.SDK_INT)
                    .append(" device=").append(android.os.Build.MANUFACTURER).append(' ').append(android.os.Build.MODEL)
                    .append(" | probe: ").append(describe(pm, probe));
            Uri file = contentUri(fileUrl);
            if (file != null) {
                Intent real = new Intent(Intent.ACTION_VIEW).setDataAndType(file, mimeType);
                report.append(" | file(").append(file.getAuthority()).append("): ")
                        .append(DefaultViewerRules.sameApps(candidates(pm, probe), candidates(pm, real))
                                ? "the same apps" : describe(pm, real))
                        .append(" | asks=").append(isOwn(ctx, askIntent(ctx, pm, mimeType, fileUrl).getData())
                                ? "probe" : "file");
            }
            return report.toString();
        } catch (RuntimeException e) {
            return "type=" + mimeType + " failed: " + e.getClass().getSimpleName();
        }
    }

    /** The offered file came back: the user picked Status in the system's dialog. */
    static void offeredFileReturned(String mimeType) {
        returnedType = mimeType;
    }

    /** True for a file the system was asked about, which comes back to us when the user picks Status. */
    static boolean isProbe(Context ctx, Uri uri) {
        Uri offered = offeredFile;
        if (offered != null && offered.equals(uri)) {
            offeredFile = null;
            return true;
        }
        Uri probe = probeUri(ctx, "Status.pdf");
        String path = probe.getPath();
        String dir = path == null ? "" : path.substring(0, path.lastIndexOf('/'));
        return DefaultViewerRules.isProbe(probe.getAuthority(), dir, uri.getAuthority(), uri.getPath());
    }

    private static Intent viewIntent(Context ctx, String mimeType) {
        return new Intent(Intent.ACTION_VIEW)
                .setDataAndType(probeUri(ctx, DefaultViewerRules.probeName(mimeType)), mimeType);
    }

    // The system keeps "Always" with the apps it chose from and drops it when a
    // file brings another app in. So it is asked about the Opened File when
    // that file's apps differ from the probe's.
    private static Intent askIntent(Context ctx, PackageManager pm, String mimeType, String fileUrl) {
        Intent probe = viewIntent(ctx, mimeType);
        Uri file = contentUri(fileUrl);
        if (file == null || isOwn(ctx, file)) {
            return probe;
        }
        Intent real = new Intent(Intent.ACTION_VIEW).setDataAndType(file, mimeType);
        return DefaultViewerRules.sameApps(candidates(pm, probe), candidates(pm, real)) ? probe : real;
    }

    private static Uri contentUri(String fileUrl) {
        if (fileUrl == null || !fileUrl.startsWith("content://")) {
            return null;
        }
        return Uri.parse(fileUrl);
    }

    private static boolean isOwn(Context ctx, Uri uri) {
        return uri != null && (ctx.getPackageName() + ".qtprovider").equalsIgnoreCase(uri.getAuthority());
    }

    private static List<String> candidates(PackageManager pm, Intent view) {
        List<String> names = new ArrayList<>();
        for (ResolveInfo candidate : pm.queryIntentActivities(view, PackageManager.MATCH_DEFAULT_ONLY)) {
            if (candidate.activityInfo != null) {
                names.add(candidate.activityInfo.packageName + "/" + candidate.activityInfo.name);
            }
        }
        return names;
    }

    private static String describe(PackageManager pm, Intent view) {
        ResolveInfo chosen = pm.resolveActivity(view, PackageManager.MATCH_DEFAULT_ONLY);
        String opens = chosen == null || chosen.activityInfo == null
                ? "nobody" : chosen.activityInfo.packageName + "/" + chosen.activityInfo.name;
        return "opens=" + opens + " apps=" + candidates(pm, view);
    }

    private static Intent appSettings(String packageName) {
        return new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null));
    }

    // The system's own "Open with" dialog is not among the apps that open the type.
    private static boolean isCandidate(PackageManager pm, Intent view, ResolveInfo chosen) {
        List<ResolveInfo> candidates = pm.queryIntentActivities(view, PackageManager.MATCH_DEFAULT_ONLY);
        for (ResolveInfo candidate : candidates) {
            if (candidate.activityInfo != null
                    && candidate.activityInfo.packageName.equals(chosen.activityInfo.packageName)
                    && candidate.activityInfo.name.equals(chosen.activityInfo.name)) {
                return true;
            }
        }
        return false;
    }

    private static File probeFile(Context ctx, String name) {
        return new File(new File(ctx.getCacheDir(), DefaultViewerRules.PROBE_DIR), name);
    }

    private static Uri probeUri(Context ctx, String name) {
        return FileProvider.getUriForFile(ctx, ctx.getPackageName() + ".qtprovider", probeFile(ctx, name));
    }

    private static void writeProbe(Context ctx, String name) throws IOException {
        File file = probeFile(ctx, name);
        File dir = file.getParentFile();
        if (dir != null && !dir.isDirectory() && !dir.mkdirs()) {
            throw new IOException("no directory for the probe");
        }
        try (FileOutputStream out = new FileOutputStream(file)) {
            out.write(DefaultViewerRules.probeBytes(name));
        }
    }
}
