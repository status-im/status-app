#include "StatusQ/systemutilsinternal.h"
#include "StatusQ/openedfileintake.h"

#include <QDateTime>
#include <QDesktopServices>
#include <QGuiApplication>
#include <QImage>
#include <QImageReader>
#include <QUrl>
#include <QUuid>
#include <QMimeDatabase>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QSslError>
#include <QProcess>
#include <QProcessEnvironment>
#include <QSaveFile>
#include <QStandardPaths>
#include <QDebug>
#include <QMetaObject>
#include <QPointer>
#include <QQmlEngine>
#include <QQuickWindow>
#include <qpa/qplatformscreen.h>
#include <QStyleHints>

#if defined(Q_OS_LINUX) && !defined(Q_OS_ANDROID)
#include <QDBusInterface>
#include <QDBusReply>
#include <optional>
#endif

#include <atomic>
#include <mutex>

#ifdef Q_OS_ANDROID
#include <QJniObject>
#include <QJniEnvironment>
#include <QtCore/qnativeinterface.h>
#include <malloc.h>
#endif

#ifdef Q_OS_IOS
#include "ios_utils.h"

extern "C" void statusq_releaseLaunchCover();
#endif

using namespace Qt::Literals::StringLiterals;

class QuitFilter : public QObject
{
    Q_OBJECT

public:
    using QObject::QObject;

    bool eventFilter(QObject* obj, QEvent* ev) override
    {
        if (ev->type() == QEvent::Quit)
            emit quit(ev->spontaneous());

        return false;
    }

signals:
    void quit(bool spontaneous);
};

static std::atomic<SystemUtilsInternal*> s_systemUtilsInternal = nullptr;

#ifdef Q_OS_IOS
static void handleIOSKeyboardChanged(int height, bool visible);
static void iosShakeDetected();
static void handleIOSFilePickerAccepted(const QStringList& fileUrls);
static void handleIOSFilePickerRejected();
#endif

#ifdef Q_OS_ANDROID
extern "C" {
static void jni_nativeShakeDetected(JNIEnv*, jclass);
static void jni_nativeDensityChanged(JNIEnv*, jclass, jfloat density);
static void jni_nativeMemoryPressure(JNIEnv*, jclass, jboolean critical);
static void jni_nativeKeyboardHeightChanged(JNIEnv*, jclass, jint height);
}
#endif

#if defined(Q_OS_LINUX) && !defined(Q_OS_ANDROID)
namespace LinuxPortalSettings {
constexpr auto dbusService = "org.freedesktop.portal.Desktop"_L1;
constexpr auto dbusPath = "/org/freedesktop/portal/desktop"_L1;
constexpr auto dbusIface = "org.freedesktop.portal.Settings"_L1;

constexpr auto appearanceNamespace = "org.freedesktop.appearance"_L1;
constexpr auto colorSchemeKeyName = "color-scheme"_L1;

constexpr quint32 kPortalColorSchemeDarkValue = 1; // 0 == unknown; 1 == dark; 2 == light
constexpr quint32 kPortalColorSchemeUnknownValue = 0;

Q_REQUIRED_RESULT std::optional<bool> isLinuxPortalColorSchemeDark() {
    QDBusInterface settingsIface(dbusService, dbusPath, dbusIface);
    if (!settingsIface.isValid() || !settingsIface.connection().isConnected())
        return {};
    settingsIface.setTimeout(1000);
    QDBusReply<QVariant> reply = settingsIface.call("Read"_L1, appearanceNamespace, colorSchemeKeyName);
    if (!reply.isValid()) {
        qWarning() << Q_FUNC_INFO << "Error getting 'color-scheme' Linux portal settings value:" << reply.error();
        return {};
    }

    const auto retVal = qvariant_cast<QDBusVariant>(reply.value()).variant().value<quint32>(); // QVariant <-> QDBusVariant roundtrip required
    if (retVal == kPortalColorSchemeUnknownValue)
        return {};
    return retVal == kPortalColorSchemeDarkValue;
}
}
#endif

SystemUtilsInternal::SystemUtilsInternal(QObject *parent)
    : QObject{parent}
{
    s_systemUtilsInternal = this;
    auto app = QCoreApplication::instance();
    auto filter = new QuitFilter(this);
    app->installEventFilter(filter);

    QObject::connect(filter, &QuitFilter::quit, this, &SystemUtilsInternal::quit);

    connect(qGuiApp, &QGuiApplication::applicationStateChanged, this,
            [this, wasInBackground = false](Qt::ApplicationState state) mutable {
        const bool inBackground = state == Qt::ApplicationSuspended
                                  || state == Qt::ApplicationHidden;
        if (inBackground && !wasInBackground)
            emit enteringBackground();
        wasInBackground = inBackground;
    });

    // get+set the default dark color scheme system value
    bool isDark = false;
#if defined(Q_OS_LINUX) && !defined(Q_OS_ANDROID)
    if (auto isDarkAndValid = LinuxPortalSettings::isLinuxPortalColorSchemeDark(); isDarkAndValid) {
        isDark = *isDarkAndValid;

        auto sessionBus = QDBusConnection::sessionBus();
        sessionBus.connect(LinuxPortalSettings::dbusService, LinuxPortalSettings::dbusPath, LinuxPortalSettings::dbusIface, "SettingChanged"_L1,
                           this, SLOT(onPortalSettingChanged(QString,QString,QDBusVariant)));
    } else
#endif
    {
        isDark = qGuiApp->styleHints()->colorScheme() == Qt::ColorScheme::Dark;
        // track dark theme system changes via QStyleHints
        connect(qGuiApp->styleHints(), &QStyleHints::colorSchemeChanged, this, [this](Qt::ColorScheme colorScheme) {
            setSystemColorSchemeIsDark(colorScheme == Qt::ColorScheme::Dark);
        });
    }

    setSystemColorSchemeIsDark(isDark);

#ifdef Q_OS_ANDROID
    // Register native methods for the density and memory pressure listeners,
    // and start the density listener
    static std::once_flag densityRegOnce;
    std::call_once(densityRegOnce, []{
        QJniEnvironment env;
        jclass clazz = env->FindClass("app/status/mobile/DensityListener");
        if (clazz) {
            const JNINativeMethod methods[] = {
                { const_cast<char*>("nativeOnDensityChanged"),
                  const_cast<char*>("(F)V"),
                  reinterpret_cast<void*>(jni_nativeDensityChanged) },
            };
            jint rc = env->RegisterNatives(clazz, methods, jint(std::size(methods)));
            env->DeleteLocalRef(clazz);
            if (rc != 0) {
                qWarning() << "[Android Density] RegisterNatives failed:" << rc;
            }
        }
        env.checkAndClearExceptions();

        clazz = env->FindClass("app/status/mobile/MemoryPressureListener");
        if (clazz) {
            const JNINativeMethod methods[] = {
                { const_cast<char*>("nativeOnMemoryPressure"),
                  const_cast<char*>("(Z)V"),
                  reinterpret_cast<void*>(jni_nativeMemoryPressure) },
            };
            jint rc = env->RegisterNatives(clazz, methods, jint(std::size(methods)));
            env->DeleteLocalRef(clazz);
            if (rc != 0) {
                qWarning() << "[Android MemoryPressure] RegisterNatives failed:" << rc;
            }
        }
        env.checkAndClearExceptions();

        QJniObject activity = QNativeInterface::QAndroidApplication::context();
        if (activity.isValid()) {
            QJniObject::callStaticMethod<void>(
                "app/status/mobile/DensityListener",
                "start",
                "(Landroid/app/Activity;)V",
                activity.object<jobject>()
            );
        }
    });

    static std::once_flag keyboardRegOnce;
    std::call_once(keyboardRegOnce, []{
        QJniEnvironment env;
        jclass clazz = env->FindClass("app/status/mobile/KeyboardUtil");
        if (clazz) {
            const JNINativeMethod methods[] = {
                { const_cast<char*>("nativeOnKeyboardHeightChanged"),
                  const_cast<char*>("(I)V"),
                  reinterpret_cast<void*>(jni_nativeKeyboardHeightChanged) },
            };
            jint rc = env->RegisterNatives(clazz, methods, jint(std::size(methods)));
            env->DeleteLocalRef(clazz);
            if (rc != 0) {
                qWarning() << "[Android Keyboard] RegisterNatives failed:" << rc;
            }
        }
    });

    QJniObject activity = QNativeInterface::QAndroidApplication::context();
    if (activity.isValid()) {
        QJniObject::callStaticMethod<void>(
            "app/status/mobile/KeyboardUtil",
            "start",
            "(Landroid/app/Activity;)V",
            activity.object<jobject>()
        );
    }
#endif

#ifdef Q_OS_IOS
    // Set up iOS keyboard tracking
    ::setIOSKeyboardCallback(handleIOSKeyboardChanged);
    ::setupIOSKeyboardTracking();
    ::setIOSFilePickerCallbacks(handleIOSFilePickerAccepted, handleIOSFilePickerRejected);
#endif
}

SystemUtilsInternal::~SystemUtilsInternal()
{
    auto self = this;
    s_systemUtilsInternal.compare_exchange_strong(self, nullptr);
}

QString SystemUtilsInternal::qtRuntimeVersion() const {
    return qVersion();
}

void SystemUtilsInternal::releaseMemory(QObject *context, bool flushDeletes)
{
    if (flushDeletes)
        QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
    if (auto engine = context ? qmlEngine(context) : nullptr) {
        engine->trimComponentCache();
        engine->collectGarbage();
    }
#ifdef Q_OS_ANDROID
#ifndef M_PURGE_ALL
#define M_PURGE_ALL (-104)
#endif
    if (mallopt(M_PURGE_ALL, 0) != 1)
        mallopt(M_PURGE, 0);
#endif
}

bool SystemUtilsInternal::fileExists(const QString &path) const
{
    return !path.isEmpty() && QFileInfo::exists(path) && QFileInfo(path).isFile();
}

void SystemUtilsInternal::releaseOpenedFile(const QString &path) const
{
    Status::OpenedFileIntake::release(path);
}

void SystemUtilsInternal::releaseOpenedFileUrl(const QString &fileUrl) const
{
    Status::OpenedFileIntake::releaseUrl(fileUrl);
}

QVariantMap SystemUtilsInternal::openedFileInfo(const QString &fileUrl) const
{
    return Status::OpenedFileIntake::description(fileUrl);
}

#ifdef Q_OS_ANDROID
namespace {
QString defaultViewerText(const char *method, const QString &mimeType, const QString &fileUrl)
{
    QJniObject context = QNativeInterface::QAndroidApplication::context();
    if (!context.isValid())
        return {};
    return QJniObject::callStaticObjectMethod(
               "app/status/mobile/DefaultViewer", method,
               "(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;",
               context.object<jobject>(), QJniObject::fromString(mimeType).object<jstring>(),
               QJniObject::fromString(fileUrl).object<jstring>())
        .toString();
}
}
#endif

QString SystemUtilsInternal::defaultViewer(const QString &mimeType, const QString &fileUrl) const
{
#ifdef Q_OS_ANDROID
    return defaultViewerText("state", mimeType, fileUrl);
#else
    Q_UNUSED(mimeType)
    Q_UNUSED(fileUrl)
    return {};
#endif
}

QString SystemUtilsInternal::defaultViewerReport(const QString &mimeType, const QString &fileUrl) const
{
#ifdef Q_OS_ANDROID
    return defaultViewerText("report", mimeType, fileUrl);
#else
    Q_UNUSED(mimeType)
    Q_UNUSED(fileUrl)
    return {};
#endif
}

bool SystemUtilsInternal::offerDefaultViewer(const QString &mimeType, const QString &fileUrl) const
{
#ifdef Q_OS_ANDROID
    QJniObject activity = QNativeInterface::QAndroidApplication::context();
    if (!activity.isValid())
        return false;
    return QJniObject::callStaticMethod<jboolean>("app/status/mobile/DefaultViewer", "offer",
                                                  "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Z",
                                                  activity.object<jobject>(),
                                                  QJniObject::fromString(mimeType).object<jstring>(),
                                                  QJniObject::fromString(fileUrl).object<jstring>());
#else
    Q_UNUSED(mimeType)
    Q_UNUSED(fileUrl)
    return false;
#endif
}

QStringList SystemUtilsInternal::defaultViewerTypes() const
{
    QStringList types;
#ifdef Q_OS_ANDROID
    QJniObject context = QNativeInterface::QAndroidApplication::context();
    if (!context.isValid())
        return types;
    QJniObject array = QJniObject::callStaticObjectMethod("app/status/mobile/DefaultViewer", "types",
                                                          "(Landroid/content/Context;)[Ljava/lang/String;",
                                                          context.object<jobject>());
    if (!array.isValid())
        return types;
    QJniEnvironment env;
    const auto items = array.object<jobjectArray>();
    const jsize count = env->GetArrayLength(items);
    for (jsize i = 0; i < count; ++i)
        types << QJniObject::fromLocalRef(env->GetObjectArrayElement(items, i)).toString();
#endif
    return types;
}

bool SystemUtilsInternal::resetDefaultViewer() const
{
#ifdef Q_OS_ANDROID
    QJniObject activity = QNativeInterface::QAndroidApplication::context();
    if (!activity.isValid())
        return false;
    return QJniObject::callStaticMethod<jboolean>("app/status/mobile/DefaultViewer", "reset",
                                                  "(Landroid/app/Activity;)Z",
                                                  activity.object<jobject>());
#else
    return true;
#endif
}

bool SystemUtilsInternal::ensureDirectory(const QString &path) const
{
    if (path.isEmpty())
        return false;
    QDir dir(path);
    if (dir.exists())
        return true;
    return dir.mkpath(QStringLiteral("."));
}

namespace {

constexpr auto normalizedImagePrefix = "statusq_oriented_"_L1;

// A normalized copy outlives the crop dialog - the backend only reads the path once the user
// saves - so nothing here can know when one is done. Drop leftovers from previous runs instead,
// sparing recent ones in case a second instance is still holding them.
void sweepStaleNormalizedImages()
{
    const QDir tempDir(QStandardPaths::writableLocation(QStandardPaths::TempLocation));
    const auto cutoff = QDateTime::currentDateTime().addDays(-1);

    const auto candidates = tempDir.entryInfoList({normalizedImagePrefix + "*.jpg"_L1}, QDir::Files);
    for (const auto& candidate : candidates) {
        if (candidate.lastModified() < cutoff)
            QFile::remove(candidate.absoluteFilePath());
    }
}

} // namespace

QUrl SystemUtilsInternal::normalizeImageOrientation(const QUrl& imageUrl) const
{
    if (!imageUrl.isValid() || !imageUrl.isLocalFile())
        return imageUrl;

    const QString sourcePath = imageUrl.toLocalFile();

    QImageReader reader(sourcePath);
    reader.setAutoTransform(true);

    // Only JPEG (and TIFF) handlers report a transformation; PNG's eXIf chunk is deliberately
    // not honoured by Qt, so normalizing PNGs here would introduce the very mismatch we remove.
    if (reader.transformation() == QImageIOHandler::TransformationNone)
        return imageUrl;

    const QImage upright = reader.read();
    if (upright.isNull()) {
        qWarning() << "SystemUtilsInternal::normalizeImageOrientation: cannot read"
                   << sourcePath << reader.errorString();
        return imageUrl;
    }

    static std::once_flag sweepOnce;
    std::call_once(sweepOnce, sweepStaleNormalizedImages);

    const auto targetPath =
        QDir(QStandardPaths::writableLocation(QStandardPaths::TempLocation))
            .filePath(normalizedImagePrefix
                      + QUuid::createUuid().toString(QUuid::WithoutBraces) + ".jpg"_L1);

    if (!upright.save(targetPath, "JPEG", 92)) {
        qWarning() << "SystemUtilsInternal::normalizeImageOrientation: cannot write"
                   << targetPath;
        return imageUrl;
    }

    return QUrl::fromLocalFile(targetPath);
}

void SystemUtilsInternal::showInFolder(const QString &path) const
{
#ifdef Q_OS_IOS
    Q_UNUSED(path);
    // Show in folder is hidden on iOS (no folder UI to open).
    return;
#elif defined(Q_OS_ANDROID)
    QJniObject::callStaticMethod<void>(
        "app/status/mobile/StatusQtActivity",
        "showDownload",
        "(Ljava/lang/String;)V",
        QJniObject::fromString(path).object<jstring>()
    );
#else
    if (path.isEmpty())
        return;

    // accept both "file:/foo/bar" and "/foo/bar"
    const QUrl url = QUrl::fromUserInput(path);
    if (!url.isValid() || !url.isLocalFile()) {
        qWarning() << "showInFolder: not a local file:" << path;
        return;
    }

    const QString localPath = url.toLocalFile();
    if (!QFile::exists(localPath)) {
        qWarning() << "showInFolder: path does not exist:" << localPath;
        return;
    }

    const QFileInfo info(localPath);

#if defined(Q_OS_MACOS)
    // Reveal and select the file in Finder.
    const QString target = info.isFile() ? info.absoluteFilePath() : info.absolutePath();
    QProcess::startDetached(QStringLiteral("open"), {QStringLiteral("-R"), target});
#elif defined(Q_OS_WIN)
    // Reveal and select the file in Explorer (/select,<path> must be one arg).
    const QString native = QDir::toNativeSeparators(
        info.isFile() ? info.absoluteFilePath() : info.absolutePath());
    QProcess::startDetached(QStringLiteral("explorer.exe"),
                            {QStringLiteral("/select,%1").arg(native)});
#else
    // Linux and others: open the containing directory.
    const QString dir = info.isDir() ? info.absoluteFilePath() : info.absolutePath();
    QDesktopServices::openUrl(QUrl::fromLocalFile(dir));
#endif
#endif
}

#if QT_CONFIG(process) && !defined(Q_OS_ANDROID)
namespace {
// What to relaunch. In an AppImage the binary runs from a mount that goes away with this
// process, so the AppImage itself is relaunched - but only when this binary is its payload:
// APPIMAGE and APPDIR are inherited by anything started from an AppImage.
QString restartProgram()
{
    const auto binary = QCoreApplication::applicationFilePath();
    const auto appImage = qEnvironmentVariable("APPIMAGE");
    const auto appDirValue = qEnvironmentVariable("APPDIR");
    // Checked before QDir: an empty path stands for the current directory there
    if (appImage.isEmpty() || appDirValue.isEmpty())
        return binary;
    const auto appDir = QDir(appDirValue).canonicalPath();
    if (appDir.isEmpty()
            || !QFileInfo(binary).canonicalFilePath().startsWith(appDir + QLatin1Char('/')))
        return binary;
    return appImage;
}
} // namespace
#endif

bool SystemUtilsInternal::canRestartApplication() const
{
#if defined(Q_OS_ANDROID)
    return true;
#elif QT_CONFIG(process) && !defined(Q_OS_IOS)
    return true;
#else
    return false;
#endif
}

void SystemUtilsInternal::restartApplication() const
{
    restartApplication(false);
}

void SystemUtilsInternal::restartApplication(bool killBackend) const
{
#ifdef Q_OS_ANDROID
    QJniObject::callStaticMethod<void>(
        "app/status/mobile/StatusQtActivity",
        "restartApplication",
        "(Z)V",
        static_cast<jboolean>(killBackend)
    );
    return;
#else
    Q_UNUSED(killBackend);
#if QT_CONFIG(process)
    auto app = QCoreApplication::instance();
    static QPointer<QCoreApplication> restartingApplication;
    if (restartingApplication == app)
        return;

    restartingApplication = app;
    const auto program = restartProgram();
    const auto arguments = QCoreApplication::arguments().mid(1);
    const auto workingDirectory = QDir::currentPath();
    const auto environment = QProcessEnvironment::systemEnvironment();
    qInfo() << "Application restart scheduled after shutdown:" << program;

    // Nim tears down the backend and single-instance server before deleting qApp.
    // Do not use this as the connection context: QML singletons die during teardown.
    QObject::connect(app, &QObject::destroyed,
                     [program, arguments, workingDirectory, environment] {
        QProcess process;
        process.setProgram(program);
        process.setArguments(arguments);
        process.setWorkingDirectory(workingDirectory);
        process.setProcessEnvironment(environment);
        // Apps might close their output pipes when the original process exits.
        // Inheriting them can kill the replacement with SIGPIPE on its first log.
        process.setStandardInputFile(QProcess::nullDevice());
        process.setStandardOutputFile(QProcess::nullDevice());
        process.setStandardErrorFile(QProcess::nullDevice());
        qint64 pid = 0;
        if (!process.startDetached(&pid))
            qCritical() << "Failed to restart application:" << program << process.errorString();
        else
            qInfo() << "Restarted application:" << program << "PID:" << pid;
    });
    QMetaObject::invokeMethod(app, &QCoreApplication::exit, Qt::QueuedConnection, EXIT_SUCCESS);
#else
    qWarning() << "Cannot restart application: Qt process support is disabled; quitting instead";
    QMetaObject::invokeMethod(qApp, &QCoreApplication::exit, Qt::QueuedConnection, EXIT_SUCCESS);
#endif
#endif
}

bool save(const QByteArray& imageData, const QString& targetDir)
{
    // Get current Date/Time information to use in naming of the image file
    const auto dateTimeString = QDateTime::currentDateTime().toString(
                QStringLiteral("yyyy-MM-dd_HH-mm-ss"));

    // Get the preferred extension
    QMimeDatabase mimeDb;
    auto ext = mimeDb.mimeTypeForData(imageData).preferredSuffix();
    if (ext.isEmpty())
        ext = QStringLiteral("jpg");

    // Construct the target path
    const auto targetFile = QStringLiteral("%1/image_%2.%3").arg(
                targetDir, dateTimeString, ext);

    if (!QDir().mkpath(targetDir)) {
        qWarning() << "SystemUtilsInternal::downloadImageByUrl: "
                      "Failed to create target directory:"
                   << targetDir;
        return false;
    }

    // Save the image in a safe way
    QSaveFile image(targetFile);
    if (!image.open(QIODevice::WriteOnly)) {
        qWarning() << "SystemUtilsInternal::downloadImageByUrl: "
                        "Downloading image failed while opening the save file:"
                    << targetFile;
        return false;
    }

    if (image.write(imageData) == -1) {
        qWarning() << "SystemUtilsInternal::downloadImageByUrl: "
                        "Downloading image failed while saving to file:"
                    << targetFile;
        return false;
    }

    if (!image.commit()) {
        qWarning() << "SystemUtilsInternal::downloadImageByUrl: "
                      "Downloading image failed while committing the save file:"
                   << targetFile;
        return false;
    }

    return true;
}

#ifdef Q_OS_ANDROID
static bool saveToAndroidGallery(const QByteArray& imageData)
{
    QMimeDatabase mimeDb;
    const auto mimeType = mimeDb.mimeTypeForData(imageData);
    auto ext = mimeType.preferredSuffix();
    if (ext.isEmpty())
        ext = QStringLiteral("jpg");
    auto mime = mimeType.name();
    if (mime.isEmpty())
        mime = QStringLiteral("image/jpeg");

    const auto dateTimeString = QDateTime::currentDateTime().toString(
                QStringLiteral("yyyy-MM-dd_HH-mm-ss"));
    const auto displayName = QStringLiteral("image_%1.%2").arg(dateTimeString, ext);

    const auto tempPath = QStandardPaths::writableLocation(QStandardPaths::TempLocation)
                          + QChar('/') + displayName;
    {
        QFile tempFile(tempPath);
        if (!tempFile.open(QIODevice::WriteOnly)) {
            qWarning() << "saveToAndroidGallery: failed to open temp file:" << tempPath;
            return false;
        }
        if (tempFile.write(imageData) == -1) {
            qWarning() << "saveToAndroidGallery: failed to write temp file:" << tempPath;
            QFile::remove(tempPath);
            return false;
        }
    } // tempFile flushed and closed here before JNI reads it

    QJniObject ctx = QNativeInterface::QAndroidApplication::context();
    const bool ok = QJniObject::callStaticMethod<jboolean>(
        "app/status/mobile/MediaStoreHelper",
        "insertImageFromPath",
        "(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Z",
        ctx.object(),
        QJniObject::fromString(tempPath).object<jstring>(),
        QJniObject::fromString(mime).object<jstring>(),
        QJniObject::fromString(displayName).object<jstring>()
    );
    QFile::remove(tempPath);

    if (!ok) {
        qWarning() << "saveToAndroidGallery: MediaStore insertion failed for" << displayName;
        return false;
    }

    return true;
}

#endif

void SystemUtilsInternal::downloadImageByUrl(
        const QUrl& url, const QString& path)
{
    static thread_local QNetworkAccessManager manager;
    manager.setAutoDeleteReplies(true);

    QNetworkReply *reply = manager.get(QNetworkRequest(url));

    // The image may be served from the local Status Go node (https://localhost:…)
    // which uses a self-signed certificate. Accept SSL errors only for localhost
    // so we match the behaviour of the engine's QML network access manager.
    if (url.host() == QLatin1String("localhost") || url.host() == QLatin1String("127.0.0.1")) {
        QObject::connect(reply, &QNetworkReply::sslErrors, reply,
                         [reply](const QList<QSslError>&) { reply->ignoreSslErrors(); });
    }

    // accept both "file:/foo/bar" and "/foo/bar"
    const auto parsedPath = QUrl::fromUserInput(path);

    auto targetDir = parsedPath.toLocalFile();

    if (targetDir.isEmpty())
        targetDir = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);

    QObject::connect(reply, &QNetworkReply::finished, this, [this, reply, targetDir] {
        if(reply->error() != QNetworkReply::NoError) {
            qWarning() << "SystemUtilsInternal::downloadImageByUrl: Downloading image"
                       << reply->request().url() << "failed:" << reply->errorString();
            emit imageSaveToGalleryFailed();
            return;
        }

        // Extract the image data to be able to load and save it
        const auto btArray = reply->readAll();
        if (btArray.isEmpty()) {
            qWarning() << "SystemUtilsInternal::downloadImageByUrl: Empty image data";
            emit imageSaveToGalleryFailed();
            return;
        }

#ifdef Q_OS_IOS
        QPointer<SystemUtilsInternal> self(this);
        saveImageToPhotosAlbumAsync(btArray, [self](bool success) {
            if (!self)
                return;

            QMetaObject::invokeMethod(self, [self, success]() {
                if (success)
                    emit self->imageSavedToGallery(QStringLiteral(""));
                else
                    emit self->imageSaveToGalleryFailed();
            }, Qt::QueuedConnection);
        });
        return;
#endif

        bool success = false;
        QString destination;
    #ifdef Q_OS_ANDROID
        success = saveToAndroidGallery(btArray);
        // Android does not provide the saved file path back, so we return an empty string and show a generic success message
        destination = QStringLiteral("");
#else
        success = save(btArray, targetDir);
        destination = targetDir;
#endif

        if (success)
            emit imageSavedToGallery(destination);
        else
            emit imageSaveToGalleryFailed();
    });
}

bool SystemUtilsInternal::isScreenReaderActive() const
{
#ifdef Q_OS_IOS
    return false;
#else
    // TODO extend with OS native checks
    return true;
#endif
}

bool SystemUtilsInternal::hasAccessibilitySettings() const
{
    // NOTE: see also SystemUtilsInternal::openAccessibilitySettings() below
#if defined(Q_OS_ANDROID) || defined(Q_OS_LINUX)
    return true;
#else
    return false;
#endif
}

void SystemUtilsInternal::openAccessibilitySettings()
{
    // NOTE: see also SystemUtilsInternal::hasAccessibilitySettings() above
#ifdef Q_OS_ANDROID
    QJniObject::callStaticMethod<void>(
        "app/status/mobile/StatusQtActivity",
        "openAccessibilitySettings",
        "()V"
        );
#elif defined(Q_OS_LINUX)
    QProcess::startDetached(QStringLiteral("gnome-control-center"), {QStringLiteral("universal-access")});
#else
    qWarning() << "SystemUtilsInternal::openAccessibilitySettings not implemented for this platform";
#endif
}

void SystemUtilsInternal::synthetizeRightClick(QQuickItem* item, qreal x, qreal y,
                                               Qt::KeyboardModifiers modifiers) const
{
    if (!item)
        return;

    const QPointF localPos(x, y);
    const QPointF globalPos = item->mapToGlobal(localPos);

    auto leftClickRelease = new QMouseEvent(
        QEvent::MouseButtonRelease, localPos, globalPos, Qt::LeftButton, Qt::NoButton, modifiers);
    auto rightClickPress = new QMouseEvent(
        QEvent::MouseButtonPress, localPos, globalPos, Qt::RightButton, Qt::NoButton, modifiers);
    auto rightClickRelease = new QMouseEvent(
        QEvent::MouseButtonRelease, localPos, globalPos, Qt::RightButton, Qt::NoButton, modifiers);

    QCoreApplication::postEvent(item, leftClickRelease);
    QCoreApplication::postEvent(item, rightClickPress);
    QCoreApplication::postEvent(item, rightClickRelease);
}

Qt::KeyboardModifiers SystemUtilsInternal::queryKeyboardModifiers()
{
    return QGuiApplication::queryKeyboardModifiers();
}

Qt::MouseButtons SystemUtilsInternal::mouseButtons()
{
    return QGuiApplication::mouseButtons();
}

void SystemUtilsInternal::setAndroidStatusBarIconColor(bool lightIcons)
{
#ifdef Q_OS_ANDROID
    QJniObject activity = QNativeInterface::QAndroidApplication::context();
    if (activity.isValid()) {
        QJniObject::callStaticMethod<void>(
            "app/status/mobile/StatusBarUtil",
            "setStatusBarIconColor",
            "(Landroid/app/Activity;Z)V",
            activity.object<jobject>(),
            lightIcons
        );
    }
#else
    Q_UNUSED(lightIcons);
#endif
}

void SystemUtilsInternal::setMainWindowReady()
{
#ifdef Q_OS_ANDROID
    QJniObject::callStaticMethod<void>(
        "app/status/mobile/StatusQtActivity",
        "mainWindowReady",
        "()V"
    );
#endif
}

bool SystemUtilsInternal::holdsNativeSplash() const
{
#if defined(Q_OS_ANDROID)
    return QJniObject::callStaticMethod<jboolean>(
        "app/status/mobile/StatusQtActivity",
        "holdsSplash",
        "()Z"
    );
#elif defined(Q_OS_IOS)
    return true;
#else
    return false;
#endif
}

int SystemUtilsInternal::nativeSplashHeldMs() const
{
#if defined(Q_OS_ANDROID)
    return static_cast<int>(QJniObject::callStaticMethod<jlong>(
        "app/status/mobile/StatusQtActivity",
        "splashHeldMs",
        "()J"
    ));
#else
    // iOS: the cover comes up with the window, no earlier than the QML that asks
    return 0;
#endif
}

void SystemUtilsInternal::releaseNativeSplash()
{
#if defined(Q_OS_ANDROID)
    QJniObject::callStaticMethod<void>(
        "app/status/mobile/StatusQtActivity",
        "releaseSplash",
        "()V"
    );
#elif defined(Q_OS_IOS)
    statusq_releaseLaunchCover();
#endif
}

void SystemUtilsInternal::moveAppTaskToBack()
{
#ifdef Q_OS_ANDROID
    QJniObject::callStaticMethod<void>(
        "app/status/mobile/StatusQtActivity",
        "moveAppTaskToBack",
        "()V"
    );
#endif
}

int SystemUtilsInternal::androidKeyboardHeight() const
{
    return m_androidKeyboardHeight;
}

bool SystemUtilsInternal::androidKeyboardVisible() const
{
    return m_androidKeyboardVisible;
}

void SystemUtilsInternal::updateAndroidKeyboard(int height)
{
    const bool visible = height > 0;

    if (m_androidKeyboardHeight != height) {
        m_androidKeyboardHeight = height;
        emit androidKeyboardHeightChanged();
    }

    if (m_androidKeyboardVisible != visible) {
        m_androidKeyboardVisible = visible;
        emit androidKeyboardVisibleChanged();
    }
}

void SystemUtilsInternal::updateIOSKeyboard(int height, bool visible)
{
    if (m_iosKeyboardHeight != height) {
        m_iosKeyboardHeight = height;
        emit iosKeyboardHeightChanged();
    }

    if (m_iosKeyboardVisible != visible) {
        m_iosKeyboardVisible = visible;
        emit iosKeyboardVisibleChanged();
    }
}

void SystemUtilsInternal::requestAndroidKeyboardShow()
{
#ifdef Q_OS_ANDROID
    auto activity = QNativeInterface::QAndroidApplication::context();
    if (!activity.isValid()) {
        return;
    }
    QJniObject::callStaticMethod<void>(
        "app/status/mobile/KeyboardUtil",
        "requestKeyboardShow",
        "(Landroid/app/Activity;)V",
        activity.object()
    );
#endif
}

int SystemUtilsInternal::iosKeyboardHeight() const
{
    return m_iosKeyboardHeight;
}

bool SystemUtilsInternal::iosKeyboardVisible() const
{
    return m_iosKeyboardVisible;
}

void SystemUtilsInternal::setupIOSKeyboardTracking()
{
#ifdef Q_OS_IOS
    ::setupIOSKeyboardTracking();
#endif
}

void SystemUtilsInternal::openIOSDocumentPicker(bool selectMultiple, const QStringList& nameFilters) const
{
#ifdef Q_OS_IOS
    ::presentIOSDocumentPicker(selectMultiple, nameFilters);
#else
    Q_UNUSED(selectMultiple);
    Q_UNUSED(nameFilters);
#endif
}

void SystemUtilsInternal::openIOSPhotoLibraryPicker(bool selectMultiple) const
{
#ifdef Q_OS_IOS
    ::presentIOSPhotoLibraryPicker(selectMultiple);
#else
    Q_UNUSED(selectMultiple);
#endif
}

void SystemUtilsInternal::iosShareFile(const QUrl& fileUrl) const
{
#ifdef Q_OS_IOS
    const QString localPath = fileUrl.isLocalFile() ? fileUrl.toLocalFile() : QString();
    if (localPath.isEmpty())
        return;
    ::presentIOSShareSheetForFilePath(localPath);
#else
    Q_UNUSED(fileUrl);
#endif
}

void SystemUtilsInternal::iosShareFiles(const QVariantList& fileUrls) const
{
#ifdef Q_OS_IOS
    QStringList paths;
    paths.reserve(fileUrls.size());
    for (const auto& v : fileUrls) {
        if (v.canConvert<QUrl>()) {
            const QUrl url = v.toUrl();
            const QString p = url.isLocalFile() ? url.toLocalFile() : QString();
            if (!p.isEmpty())
                paths.push_back(p);
        } else if (v.canConvert<QString>()) {
            // Allow passing either a raw local path or a file:// URL string.
            const QString s = v.toString();
            if (s.isEmpty())
                continue;
            const QUrl url = QUrl::fromUserInput(s);
            const QString p = url.isLocalFile() ? url.toLocalFile() : s;
            if (!p.isEmpty())
                paths.push_back(p);
        }
    }
    if (paths.isEmpty())
        return;
#ifdef QT_DEBUG
    qInfo() << "[iOS Share] SystemUtilsInternal::iosShareFiles paths=" << paths.size()
            << " sample=" << (paths.size() > 0 ? paths.first() : QString());
#endif
    ::presentIOSShareSheetForFilePaths(paths);
#else
    Q_UNUSED(fileUrls);
#endif
}

void SystemUtilsInternal::iosSharePaths(const QStringList& filePaths) const
{
#ifdef Q_OS_IOS
    QStringList paths;
    paths.reserve(filePaths.size());
    for (const auto& s : filePaths) {
        if (s.isEmpty())
            continue;
        const QUrl url = QUrl::fromUserInput(s);
        const QString p = url.isLocalFile() ? url.toLocalFile() : s;
        if (!p.isEmpty())
            paths.push_back(p);
    }
    if (paths.isEmpty())
        return;
#ifdef QT_DEBUG
    qInfo() << "[iOS Share] SystemUtilsInternal::iosSharePaths paths=" << paths.size()
            << " sample=" << (paths.size() > 0 ? paths.first() : QString());
#endif
    ::presentIOSShareSheetForFilePaths(paths);
#else
    Q_UNUSED(filePaths);
#endif
}

void SystemUtilsInternal::androidSharePaths(const QStringList& filePaths) const
{
#ifdef Q_OS_ANDROID
    QJniObject activity = QNativeInterface::QAndroidApplication::context();
    if (!activity.isValid())
        return;

    QJniObject arrayList("java/util/ArrayList");
    if (!arrayList.isValid())
        return;

    for (const auto& s : filePaths) {
        if (s.isEmpty())
            continue;
        QJniObject jStr = QJniObject::fromString(s);
        arrayList.callMethod<jboolean>("add", "(Ljava/lang/Object;)Z", jStr.object<jstring>());
    }

    const int count = arrayList.callMethod<jint>("size", "()I");
    if (count <= 0)
        return;

    QJniObject::callStaticMethod<void>(
        "app/status/mobile/ShareUtils",
        "sharePaths",
        "(Landroid/app/Activity;Ljava/util/ArrayList;)V",
        activity.object<jobject>(),
        arrayList.object<jobject>()
    );
#else
    Q_UNUSED(filePaths);
#endif
}

void SystemUtilsInternal::sharePaths(const QStringList& filePaths) const
{
#if defined(Q_OS_IOS)
    iosSharePaths(filePaths);
#elif defined(Q_OS_ANDROID)
    androidSharePaths(filePaths);
#else
    Q_UNUSED(filePaths);
#endif
}

void SystemUtilsInternal::debugLog(const QString& message) const
{
    qInfo() << "[QML]" << message;
}

void SystemUtilsInternal::startShakeDetection()
{
#ifdef Q_OS_ANDROID
    static std::once_flag regOnce;
    std::call_once(regOnce, []{
        // Set up Android shake detection and event-driven native callback
        QJniObject activity = QNativeInterface::QAndroidApplication::context();
        if (activity.isValid()) {
            QJniObject::callStaticMethod<void>(
                "app/status/mobile/ShakeDetector",
                "start",
                "(Landroid/app/Activity;)V",
                activity.object<jobject>()
            );
        }
        QJniEnvironment env;
        jclass clazz = env->FindClass("app/status/mobile/ShakeDetector");
        if (!clazz) return;

        const JNINativeMethod methods[] = {
            { const_cast<char*>("nativeShakeDetected"),
              const_cast<char*>("()V"),
              reinterpret_cast<void*>(jni_nativeShakeDetected) },
        };

        jint rc = env->RegisterNatives(clazz, methods, jint(std::size(methods)));
        env->DeleteLocalRef(clazz);

        if (rc != 0) {
            qWarning() << "[Android Shake] RegisterNatives failed:" << rc;
        }
    });
#endif

#ifdef Q_OS_IOS
    ::setIOSShakeCallback(&iosShakeDetected);
    ::setIOSShakeToEditEnabled(false);
    // Set up iOS shake detection
    ::setupIOSShakeDetection();
#endif
}

#ifndef Q_OS_ANDROID
namespace {
// The global QT_SCALE_FACTOR, read the same way QHighDpiScaling::initHighDpiScaling() does
// (once, at startup; invalid or missing means 1.0). Qt doesn't expose it publicly
qreal globalQtScaleFactor()
{
    static const qreal factor = [] {
        bool ok = false;
        const qreal value = qEnvironmentVariable("QT_SCALE_FACTOR").toDouble(&ok);
        return ok && value > 0 ? value : qreal(1);
    }();
    return factor;
}
} // namespace
#endif

qreal SystemUtilsInternal::nativeDpr(QQuickWindow *window) const
{
#ifdef Q_OS_ANDROID
    Q_UNUSED(window);
    // Access standard Android context and get display metrics density
    QJniObject activity = QNativeInterface::QAndroidApplication::context();
    if (activity.isValid()) {
        QJniObject resources = activity.callObjectMethod("getResources", "()Landroid/content/res/Resources;");
        if (resources.isValid()) {
            QJniObject metrics = resources.callObjectMethod("getDisplayMetrics", "()Landroid/util/DisplayMetrics;");
            if (metrics.isValid()) {
                return metrics.getField<float>("density");
            }
        }
    }
    return 1.0f;
#else
    if (!window) {
        qWarning() << Q_FUNC_INFO << "invalid window, returning scaling of 1.0";
        return 1.0;
    }

    auto screen = window->screen();
    if (!screen) {
        qWarning() << Q_FUNC_INFO << "invalid window's screen, returning scaling of 1.0";
        return 1.0;
    }

    // QScreen's DPR is QT_SCALE_FACTOR * Qt's per-screen factor * platform DPR. The per-screen
    // factor carries the OS scale on Windows/X11 (where the platform DPR is always 1.0 and the
    // scale comes from the logical DPI), already resolved by Qt with its rounding policy,
    // QT_ENABLE_HIGHDPI_SCALING, QT_SCREEN_SCALE_FACTORS etc. Dividing out our own zoom
    // (the global QT_SCALE_FACTOR) leaves the native baseline on every desktop platform
    return screen->devicePixelRatio() / globalQtScaleFactor();
#endif
}

void SystemUtilsInternal::tryCloseActivePopups()
{
    const auto windows = qGuiApp->topLevelWindows();
    for (auto window: windows) {
        const auto childrenList = window->findChildren<QObject *>();
        for (auto child: childrenList) {
            if (child && child->inherits("QQuickPopupItem")) {
                auto popupObject = child->parent();

                if (popupObject && !popupObject->inherits("QQuickToolTip")) {
                    const auto opened = popupObject->property("opened").toBool();
                    const auto closeable = popupObject->property("closePolicy").toInt() > 0; // Popup::NoAutoClose = 0x00
                    if (opened && closeable) {
                        QMetaObject::invokeMethod(popupObject, "close");
                    }
                }
            }
        }
    }
}

bool SystemUtilsInternal::fuzzyCompare(const QJSValue &lhs, const QJSValue &rhs) const
{
    if (!lhs.isNumber() || !rhs.isNumber()) {
        qWarning() << Q_FUNC_INFO << ": param is not a JS Number";
        return false;
    }
    return qFuzzyCompare(lhs.toNumber(), rhs.toNumber());
}

#ifdef Q_OS_IOS
static void handleIOSKeyboardChanged(int height, bool visible)
{
    auto self = s_systemUtilsInternal.load();
    if (!self)
        return;
    QMetaObject::invokeMethod(self, [self, height, visible]() {
        self->updateIOSKeyboard(height, visible);
    }, Qt::QueuedConnection);
}

static void iosShakeDetected()
{
    QMetaObject::invokeMethod(qApp, []() {
        auto self = s_systemUtilsInternal.load();
        if (!self)
            return;
#ifdef QT_DEBUG
        qInfo() << "[iOS Shake] SystemUtilsInternal: shakeDetected signal emitted";
#endif
        emit self->shakeDetected();
    }, Qt::QueuedConnection);
}

static void handleIOSFilePickerAccepted(const QStringList& fileUrls)
{
    auto self = s_systemUtilsInternal.load();
    if (!self)
        return;
    QMetaObject::invokeMethod(self, &SystemUtilsInternal::iosFilePickerAccepted,
                              Qt::QueuedConnection, fileUrls);
}

static void handleIOSFilePickerRejected()
{
    auto self = s_systemUtilsInternal.load();
    if (!self)
        return;
    QMetaObject::invokeMethod(self, &SystemUtilsInternal::iosFilePickerRejected,
                              Qt::QueuedConnection);
}
#endif

#ifdef Q_OS_ANDROID
static void jni_nativeShakeDetected(JNIEnv*, jclass)
{
    QMetaObject::invokeMethod(qApp, []() {
        auto self = s_systemUtilsInternal.load();
        if (!self)
            return;
#ifdef QT_DEBUG
        qInfo() << "[Android Shake] SystemUtilsInternal: shakeDetected signal emitted";
#endif
        emit self->shakeDetected();
    }, Qt::QueuedConnection);
}

static void jni_nativeDensityChanged(JNIEnv*, jclass, jfloat density)
{
    QMetaObject::invokeMethod(qApp, [density]() {
        auto self = s_systemUtilsInternal.load();
        if (!self)
            return;
#ifdef QT_DEBUG
        qInfo() << "[Android Density] SystemUtilsInternal: nativeDprChanged signal emitted with" << density;
#endif
        emit self->nativeDprChanged(static_cast<qreal>(density));
    }, Qt::QueuedConnection);
}

static void jni_nativeMemoryPressure(JNIEnv*, jclass, jboolean critical)
{
    if (!qApp)
        return;
    QMetaObject::invokeMethod(qApp, [critical]() {
        if (auto self = s_systemUtilsInternal.load())
            emit self->memoryPressure(critical);
    }, Qt::QueuedConnection);
}

static void jni_nativeKeyboardHeightChanged(JNIEnv*, jclass, jint height)
{
    QMetaObject::invokeMethod(qApp, [height]() {
        if (auto self = s_systemUtilsInternal.load())
            self->updateAndroidKeyboard(static_cast<int>(height));
    }, Qt::QueuedConnection);
}
#endif

bool SystemUtilsInternal::systemColorSchemeIsDark() const
{
    return m_systemColorSchemeIsDark;
}

void SystemUtilsInternal::setSystemColorSchemeIsDark(bool newSystemColorSchemeIsDark)
{
    if (m_systemColorSchemeIsDark == newSystemColorSchemeIsDark)
        return;
    m_systemColorSchemeIsDark = newSystemColorSchemeIsDark;
    emit systemColorSchemeIsDarkChanged();
}

#if defined(Q_OS_LINUX) && !defined(Q_OS_ANDROID)
void SystemUtilsInternal::onPortalSettingChanged(const QString &nameSpace, const QString &keyName, const QDBusVariant &value)
{
    if (nameSpace == LinuxPortalSettings::appearanceNamespace && keyName == LinuxPortalSettings::colorSchemeKeyName) {
        const auto retVal = value.variant().value<quint32>();
        if (retVal == LinuxPortalSettings::kPortalColorSchemeUnknownValue)
            return;
        setSystemColorSchemeIsDark(retVal == LinuxPortalSettings::kPortalColorSchemeDarkValue);
    }
}
#endif

#include "systemutilsinternal.moc"
