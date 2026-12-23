#pragma once

#include <QObject>
#include <QUrl>
#include <QVariantList>
#include <QStringList>
#include <QQuickItem>
#include <QMouseEvent>

#if defined(Q_OS_LINUX) && !defined(Q_OS_ANDROID)
class QDBusVariant;
#endif

class SystemUtilsInternal : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int androidKeyboardHeight READ androidKeyboardHeight NOTIFY androidKeyboardHeightChanged)
    Q_PROPERTY(bool androidKeyboardVisible READ androidKeyboardVisible NOTIFY androidKeyboardVisibleChanged)
    Q_PROPERTY(int iosKeyboardHeight READ iosKeyboardHeight NOTIFY iosKeyboardHeightChanged)
    Q_PROPERTY(bool iosKeyboardVisible READ iosKeyboardVisible NOTIFY iosKeyboardVisibleChanged)
    // False where the app can't relaunch itself (iOS): ask the user to close and reopen it
    Q_PROPERTY(bool canRestartApplication READ canRestartApplication CONSTANT)
    Q_PROPERTY(bool systemColorSchemeIsDark READ systemColorSchemeIsDark NOTIFY systemColorSchemeIsDarkChanged FINAL)

public:
    explicit SystemUtilsInternal(QObject *parent = nullptr);
    ~SystemUtilsInternal() override;

    Q_INVOKABLE QString qtRuntimeVersion() const;
    // Gives memory back after a section's UI went away: trims the component
    // cache of the context's engine, collects JS garbage and, on Android,
    // releases the allocator's free pages. flushDeletes first deletes what is
    // scheduled for deletion, for when the event loop will not run again soon
    // (the way to the background).
    Q_INVOKABLE void releaseMemory(QObject *context, bool flushDeletes = false);
    // Desktop: relaunch on application destruction, preserving arguments, cwd and environment.
    // The application owner must release backend/single-instance resources before deleting qApp.
    Q_INVOKABLE void restartApplication() const;
    Q_INVOKABLE void restartApplication(bool killBackend) const;
    bool canRestartApplication() const;

    Q_INVOKABLE bool fileExists(const QString &path) const;
    // The Tab showing an Opened File is gone: end its iOS security scope or
    // delete its copy. No-op elsewhere.
    Q_INVOKABLE void releaseOpenedFile(const QString &path) const;
    // Releases a file the OS handed over that never reached a Tab.
    Q_INVOKABLE void releaseOpenedFileUrl(const QString &fileUrl) const;
    // {name, mimeType, readable} the platform gave for an Opened File whose
    // URL names no file Status can check (Android content://); empty otherwise.
    Q_INVOKABLE QVariantMap openedFileInfo(const QString &fileUrl) const;
    // Android: "self" when Status opens the type by default, "none" when the
    // system asks each time, "other:<app name>" when another app does; "" for a
    // type Status does not claim, and elsewhere. fileUrl is the Opened File on show.
    Q_INVOKABLE QString defaultViewer(const QString &mimeType, const QString &fileUrl = {}) const;
    // Android: shows the system's choice of app for the type. False when nothing
    // was shown, as when an app opens the type already.
    Q_INVOKABLE bool offerDefaultViewer(const QString &mimeType, const QString &fileUrl = {}) const;
    // Android: who opens the type and which apps the system chooses from, for the log.
    Q_INVOKABLE QString defaultViewerReport(const QString &mimeType, const QString &fileUrl = {}) const;
    // Android: the types Status opens by default; empty elsewhere.
    Q_INVOKABLE QStringList defaultViewerTypes() const;
    // Android: stops Status opening any type by default, or shows Status's app
    // settings where the user does. True when no type is left.
    Q_INVOKABLE bool resetDefaultViewer() const;
    Q_INVOKABLE bool ensureDirectory(const QString &path) const;

    // Desktop: reveal file in OS file manager. Android: open system Downloads UI.
    // iOS: no-op (Show in folder is hidden).
    Q_INVOKABLE void showInFolder(const QString &path) const;

    // Returns an upright copy of the image, carrying no EXIF orientation tag, so that crop
    // coordinates produced by Qt (which applies the tag) address the same pixels the backend
    // decodes (which does not). Images with no rotation tag are returned untouched.
    Q_INVOKABLE QUrl normalizeImageOrientation(const QUrl& imageUrl) const;

    Q_INVOKABLE void downloadImageByUrl(const QUrl& url, const QString& path);
    Q_INVOKABLE void synthetizeRightClick(QQuickItem* item, qreal x, qreal y, Qt::KeyboardModifiers modifiers) const;
    Q_INVOKABLE Qt::KeyboardModifiers queryKeyboardModifiers();
    Q_INVOKABLE Qt::MouseButtons mouseButtons();

    // a11y helpers
    Q_INVOKABLE bool isScreenReaderActive() const;
    Q_INVOKABLE bool hasAccessibilitySettings() const;
    Q_INVOKABLE void openAccessibilitySettings();

    // Set Android status bar icon color (true = light/white icons, false = dark/black icons)
    Q_INVOKABLE void setAndroidStatusBarIconColor(bool lightIcons);
    // Notify Android that the main window can take the intents received before it
    Q_INVOKABLE void setMainWindowReady();
    // Whether the native launch logo stays until releaseNativeSplash() (iOS, Android where it shows the logo)
    Q_INVOKABLE bool holdsNativeSplash() const;
    // How long it has been up where the app starts well after it (Android), else 0
    Q_INVOKABLE int nativeSplashHeldMs() const;
    Q_INVOKABLE void releaseNativeSplash();
    // Background the whole Android task, revealing the app the user came from
    // (share flow cancel: "return to the source app"); no-op elsewhere
    Q_INVOKABLE void moveAppTaskToBack();
    
    // Get Android keyboard state (uses WindowInsets API, works Android 11-16+)
    Q_INVOKABLE int androidKeyboardHeight() const;
    Q_INVOKABLE bool androidKeyboardVisible() const;
    Q_INVOKABLE void requestAndroidKeyboardShow();
    
    // Get iOS keyboard state
    Q_INVOKABLE int iosKeyboardHeight() const;
    Q_INVOKABLE bool iosKeyboardVisible() const;
    Q_INVOKABLE void setupIOSKeyboardTracking();
    Q_INVOKABLE void openIOSDocumentPicker(bool selectMultiple, const QStringList& nameFilters) const;
    Q_INVOKABLE void openIOSPhotoLibraryPicker(bool selectMultiple) const;

    // iOS native share sheet
    Q_INVOKABLE void iosShareFile(const QUrl& fileUrl) const;
    Q_INVOKABLE void iosShareFiles(const QVariantList& fileUrls) const;
    Q_INVOKABLE void iosSharePaths(const QStringList& filePaths) const;

    // Android native share sheet
    Q_INVOKABLE void androidSharePaths(const QStringList& filePaths) const;

    // Cross-platform share sheet
    Q_INVOKABLE void sharePaths(const QStringList& filePaths) const;

    // Debug helper (used from QML to verify signal handlers fire on device)
    Q_INVOKABLE void debugLog(const QString& message) const;

    // Start mobile shake detection
    // emits shakeDetected signal when shake is detected
    Q_INVOKABLE void startShakeDetection();

    // (native) screen helper
    Q_INVOKABLE qreal nativeDpr(QQuickWindow *window) const;

    Q_INVOKABLE void tryCloseActivePopups();

    // exposes qFuzzyCompare(double, double) to QML
    Q_INVOKABLE bool fuzzyCompare(const QJSValue &lhs, const QJSValue &rhs) const;

    void updateAndroidKeyboard(int height);
    void updateIOSKeyboard(int height, bool visible);

signals:
    // Emitted when event of type QEvent::Quit is detected by event filter on
    // QGuiApplication. It's helpful to handle close requests on mac coming from
    // various sources (shortcut, menu bar close icon, tray icon menu).
    void quit(bool spontaneous);
    void androidKeyboardHeightChanged();
    void androidKeyboardVisibleChanged();
    void iosKeyboardHeightChanged();
    void iosKeyboardVisibleChanged();
    void iosFilePickerAccepted(const QStringList& fileUrls);
    void iosFilePickerRejected();
    void shakeDetected();
    void imageSavedToGallery(const QString& destination);
    void imageSaveToGalleryFailed();
    void nativeDprChanged(qreal value);

    // Android: critical - the system is short of memory (onLowMemory, and
    // onTrimMemory RUNNING_LOW/CRITICAL below API 34); else a trim of the app
    // in the background (BACKGROUND, MODERATE, COMPLETE).
    void memoryPressure(bool critical);

    // The app left the front (Suspended or Hidden). Android stops the event
    // loop right after, so it is the last moment to run anything. No order
    // against Qt.application.state handlers is guaranteed.
    void enteringBackground();

    void systemColorSchemeIsDarkChanged();

private:
    int m_androidKeyboardHeight = 0;
    bool m_androidKeyboardVisible = false;
    int m_iosKeyboardHeight = 0;
    bool m_iosKeyboardVisible = false;

    bool m_systemColorSchemeIsDark{false};
    bool systemColorSchemeIsDark() const;
    void setSystemColorSchemeIsDark(bool newSystemColorSchemeIsDark);
#if defined(Q_OS_LINUX) && !defined(Q_OS_ANDROID)
    Q_SLOT void onPortalSettingChanged(const QString& nameSpace, const QString& keyName, const QDBusVariant& value);
#endif
};
