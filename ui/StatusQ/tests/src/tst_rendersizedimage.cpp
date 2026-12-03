// RenderSizedImage across live device pixel ratio changes. Qt's
// QQuickImageBase::itemChange reloads on a DPR change and may call the private
// updateDevicePixelRatio hook again outside load(); sourceSize must stay
// logical and the decode must follow the new DPR without ratcheting.

#include <QtTest>

#include <QGuiApplication>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>

#include <QtGui/private/qhighdpiscaling_p.h>
#include <QtGui/qpa/qwindowsysteminterface.h>
#include <QtQuick/private/qquickimagebase_p.h>
#include <QtQuick/private/qquickimagebase_p_p.h>

#include <StatusQ/rendersizedimage.h>
#include <StatusQ/typesregistration.h>

namespace {

QSize decodedSize(QQuickItem* image)
{
    auto base = qobject_cast<QQuickImageBase*>(image);
    const auto pix = QQuickImageBasePrivate::get(base)->currentPix;
    return { pix->width(), pix->height() };
}

// Mirrors the decode step boundaries of RenderSizedImage
int decodeBucket(qreal devicePx)
{
    int boundary = 0;
    while (boundary < devicePx && boundary < 2048)
        boundary += qMax(16, qCeil(boundary / 8.0));
    return qMin(boundary, 2048);
}

void setDevicePixelRatio(QQuickWindow* window, qreal dpr)
{
    QHighDpiScaling::setScreenFactor(window->screen(), dpr);
    QWindowSystemInterface::handleWindowDevicePixelRatioChanged<
            QWindowSystemInterface::SynchronousDelivery>(window);
}

// Answers every request with 404 and counts them
class NotFoundServer : public QTcpServer
{
public:
    int requests = 0;

    NotFoundServer()
    {
        connect(this, &QTcpServer::newConnection, this, [this] {
            while (QTcpSocket* socket = nextPendingConnection()) {
                connect(socket, &QTcpSocket::readyRead, socket, [this, socket] {
                    if (!socket->readAll().contains("\r\n\r\n"))
                        return;
                    ++requests;
                    socket->write("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n"
                                  "Connection: close\r\n\r\n");
                    socket->disconnectFromHost();
                });
                connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
            }
        });
    }
};

} // namespace

class TestRenderSizedImage : public QObject
{
    Q_OBJECT

    QQmlEngine* m_engine = nullptr;

private slots:
    void initTestCase()
    {
        m_engine = new QQmlEngine(this);
        m_engine->addImportPath(QStringLiteral(STATUSQ_MODULE_IMPORT_PATH));
        registerStatusQTypes();
    }

    void cleanup()
    {
        for (auto screen : QGuiApplication::screens())
            QHighDpiScaling::setScreenFactor(screen, 1.0);
    }

    // Runs before knownNativeSizesStayBounded fills the native size cache
    void vectorSourcesMatchedByMimeType_data()
    {
        QTest::addColumn<QString>("asset");
        QTest::addColumn<QString>("fileName");
        QTest::addColumn<bool>("vector");

        const QString svg = QStringLiteral(ASSETS_DIR "img/icons/action-add.svg");
        const QString svgz = QStringLiteral(TEST_ASSETS_DIR "action-add.svgz");
        const QString png = QStringLiteral(ASSETS_DIR "png/wallet/wallet-green.png");
        QTest::addRow("svg") << svg << "icon.svg" << true;
        QTest::addRow("svg upper case") << svg << "ICON.SVG" << true;
        QTest::addRow("svgz") << svgz << "icon.svgz" << true;
        QTest::addRow("svgz mixed case") << svgz << "Icon.SvgZ" << true;
        QTest::addRow("png") << png << "icon.png" << false;
        QTest::addRow("svg in base name") << png << "svg.png" << false;
    }

    void vectorSourcesMatchedByMimeType()
    {
        QFETCH(QString, asset);
        QFETCH(QString, fileName);
        QFETCH(bool, vector);

        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QString path = dir.filePath(fileName);
        QVERIFY(QFile::copy(asset, path));

        QQmlComponent component(m_engine);
        component.setData(R"(
            import QtQuick
            import StatusQ.Components.private
            Window {
                width: 300; height: 300; visible: true
                property alias image: img
                RenderSizedImage { id: img; fillMode: Image.PreserveAspectFit }
            })", QUrl());
        std::unique_ptr<QObject> root(component.create());
        QVERIFY2(root, qPrintable(component.errorString()));
        QVERIFY(QTest::qWaitForWindowExposed(qobject_cast<QQuickWindow*>(root.get())));
        auto image = root->property("image").value<QQuickItem*>();
        QVERIFY(image);

        const int knownBefore = RenderSizedImage::knownNativeSizeCount();
        image->setProperty("source", QUrl::fromLocalFile(path));
        QTRY_COMPARE(image->property("status").toInt(), int(QQuickImageBase::Ready));

        QCOMPARE(image->property("vector").toBool(), vector);
        // Only a raster source gets its native size probed from the header
        QCOMPARE(RenderSizedImage::knownNativeSizeCount() - knownBefore, vector ? 0 : 1);
    }

    void knownNativeSizesStayBounded()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const int sources = RenderSizedImage::maxKnownNativeSizes + 100;
        QImage pixels(8, 8, QImage::Format_ARGB32);
        pixels.fill(Qt::red);

        QQmlComponent component(m_engine);
        component.setData(R"(
            import QtQuick
            import StatusQ.Components
            StatusImage { width: 4; height: 4; fillMode: Image.PreserveAspectCrop }
        )", QUrl());
        std::unique_ptr<QObject> image(component.create());
        QVERIFY2(image, qPrintable(component.errorString()));

        for (int i = 0; i < sources; ++i) {
            const QString path = dir.filePath(QStringLiteral("%1.png").arg(i));
            QVERIFY(pixels.save(path));
            image->setProperty("source", QUrl::fromLocalFile(path));
            QTRY_COMPARE(image->property("status").toInt(), int(QQuickImageBase::Ready));
            QVERIFY(RenderSizedImage::knownNativeSizeCount() <= RenderSizedImage::maxKnownNativeSizes);
        }
        QCOMPARE(RenderSizedImage::knownNativeSizeCount(), RenderSizedImage::maxKnownNativeSizes);
    }

    // A dead remote source is requested and reported once, not once per item and reload
    void failedRemoteSourceWarnsOnce()
    {
        NotFoundServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        const QUrl source(QStringLiteral("http://127.0.0.1:%1/logo.png").arg(server.serverPort()));
        const int failedBefore = RenderSizedImage::knownFailedSourceCount();

        QQmlComponent component(m_engine);
        component.setData(R"(
            import QtQuick
            import StatusQ.Components
            Item {
                property alias source: repeater.source
                property alias model: repeater.model
                Repeater {
                    id: repeater
                    property url source
                    model: 3
                    StatusImage { width: 20; height: 20; source: repeater.source }
                }
            })", QUrl());

        QTest::ignoreMessage(QtWarningMsg,
                             QRegularExpression(QStringLiteral("Error transferring")));
        std::unique_ptr<QObject> root(component.create());
        QVERIFY2(root, qPrintable(component.errorString()));
        root->setProperty("source", source);

        const auto images = [&root] {
            QList<QQuickItem*> items;
            for (auto child : qobject_cast<QQuickItem*>(root.get())->childItems())
                if (qobject_cast<RenderSizedImage*>(child))
                    items << child;
            return items;
        };
        QCOMPARE(images().size(), 3);
        for (auto image : images())
            QTRY_COMPARE(image->property("status").toInt(), int(QQuickImageBase::Error));
        QCOMPARE(server.requests, 1);
        QCOMPARE(RenderSizedImage::knownFailedSourceCount() - failedBefore, 1);

        // Re-created items, a reload in place: no request, no warning
        QTest::failOnWarning(QRegularExpression(QStringLiteral("Error transferring")));
        root->setProperty("model", 0);
        root->setProperty("model", 2);
        QCOMPARE(images().size(), 2);
        for (auto image : images()) {
            QCOMPARE(image->property("status").toInt(), int(QQuickImageBase::Error));
            image->setProperty("source", QUrl());
            image->setProperty("source", source);
            QCOMPARE(image->property("status").toInt(), int(QQuickImageBase::Error));
        }
        QTest::qWait(100);
        QCOMPARE(server.requests, 1);
    }

    void missingLocalSourceIsNotReloaded()
    {
        QQmlComponent component(m_engine);
        component.setData(R"(
            import QtQuick
            import StatusQ.Components
            Window {
                width: 300; height: 300; visible: true
                property alias image: img
                StatusImage { id: img; width: 24; height: 24 }
            })", QUrl());
        std::unique_ptr<QObject> root(component.create());
        QVERIFY2(root, qPrintable(component.errorString()));
        QVERIFY(QTest::qWaitForWindowExposed(qobject_cast<QQuickWindow*>(root.get())));
        auto image = root->property("image").value<QQuickItem*>();
        QVERIFY(image);

        int finished = 0;
        QObject::connect(qobject_cast<QQuickImageBase*>(image), &QQuickImageBase::statusChanged,
                         image, [&] { ++finished; });
        QTest::ignoreMessage(QtWarningMsg, QRegularExpression(QStringLiteral("Cannot open")));
        image->setProperty("source", QUrl::fromLocalFile(QStringLiteral("/nonexistent/missing.png")));
        QTRY_COMPARE(image->property("status").toInt(), int(QQuickImageBase::Error));

        const int afterError = finished;
        QTest::qWait(100);
        QCOMPARE(finished, afterError);
    }

    void dprChangesKeepSourceSizeLogical_data()
    {
        QTest::addColumn<QString>("asset");
        QTest::addColumn<int>("nativeSide");
        QTest::addColumn<int>("size");
        QTest::addColumn<bool>("async");

        for (bool async : { false, true }) {
            const char* mode = async ? "async" : "sync";
            for (int size : { 16, 32, 128 }) {
                QTest::addRow("large %s %d", mode, size)
                        << "png/status-logo-icon.png" << 1024 << size << async;
                QTest::addRow("small %s %d", mode, size)
                        << "png/wallet/wallet-green.png" << 72 << size << async;
            }
        }
    }

    void dprChangesKeepSourceSizeLogical()
    {
        QFETCH(QString, asset);
        QFETCH(int, nativeSide);
        QFETCH(int, size);
        QFETCH(bool, async);

        QQmlComponent component(m_engine);
        component.setData(QStringLiteral(R"(
            import QtQuick
            import StatusQ.Components
            Window {
                width: 300; height: 300; visible: true
                property alias image: img
                StatusImage { id: img; width: %1; height: %1; asynchronous: %2; source: "%3" }
            })").arg(size).arg(async ? "true" : "false")
                                  .arg(QUrl::fromLocalFile(QStringLiteral(ASSETS_DIR) + asset)
                                               .toString()).toUtf8(),
                          QUrl());
        std::unique_ptr<QObject> root(component.create());
        QVERIFY2(root, qPrintable(component.errorString()));
        auto window = qobject_cast<QQuickWindow*>(root.get());
        QVERIFY(window);
        auto image = root->property("image").value<QQuickItem*>();
        QVERIFY(image);

        QList<QSize> sourceSizesAtStatus;
        QObject::connect(qobject_cast<QQuickImageBase*>(image), &QQuickImageBase::statusChanged,
                         image, [&] { sourceSizesAtStatus << image->property("sourceSize").toSize(); });

        for (qreal dpr : { 1.0, 2.0, 1.0, 2.0 }) {
            setDevicePixelRatio(window, dpr);
            QCOMPARE(window->devicePixelRatio(), dpr);
            QTRY_COMPARE(image->property("status").toInt(), int(QQuickImageBase::Ready));
            QTRY_COMPARE(decodedSize(image).width(),
                         qMin(decodeBucket(size * window->devicePixelRatio()), nativeSide));

            QCOMPARE(image->property("sourceSize").toSize(), QSize(size, size));
            const int expectedImplicit = decodeBucket(size * window->devicePixelRatio()) >= nativeSide
                    ? nativeSide : size;
            QCOMPARE(image->implicitWidth(), qreal(expectedImplicit));
        }

        for (const QSize& seen : std::as_const(sourceSizesAtStatus))
            QCOMPARE(seen, QSize(size, size));
    }

    void maxDecodeDevicePixelRatioCapsDecode()
    {
        QQmlComponent component(m_engine);
        component.setData(QStringLiteral(R"(
            import QtQuick
            import StatusQ.Components
            Window {
                width: 300; height: 300; visible: true
                property alias image: img
                StatusImage { id: img; width: 100; height: 100; source: "%1" }
            })").arg(QUrl::fromLocalFile(QStringLiteral(ASSETS_DIR "png/status-logo-icon.png"))
                             .toString()).toUtf8(),
                          QUrl());
        std::unique_ptr<QObject> root(component.create());
        QVERIFY2(root, qPrintable(component.errorString()));
        auto window = qobject_cast<QQuickWindow*>(root.get());
        auto image = root->property("image").value<QQuickItem*>();
        QVERIFY(image);
        const auto ready = [image] {
            return image->property("status").toInt() == int(QQuickImageBase::Ready);
        };

        QCOMPARE(image->property("maxDecodeDevicePixelRatio").toReal(),
                 RenderSizedImage::defaultMaxDecodeDevicePixelRatio);

        setDevicePixelRatio(window, 3.0);
        QTRY_VERIFY(ready());
        QTRY_COMPARE(decodedSize(image).width(), decodeBucket(100 * 2.0));

        // Same capped decode: no reload
        int statusChanges = 0;
        QObject::connect(qobject_cast<QQuickImageBase*>(image), &QQuickImageBase::statusChanged,
                         image, [&statusChanges] { ++statusChanges; });
        setDevicePixelRatio(window, 2.5);
        QTest::qWait(50);
        QCOMPARE(statusChanges, 0);
        QCOMPARE(decodedSize(image).width(), decodeBucket(100 * 2.0));

        // Below the screen's ratio, including below 1x
        image->setProperty("maxDecodeDevicePixelRatio", 0.5);
        QTRY_VERIFY(ready());
        QTRY_COMPARE(decodedSize(image).width(), decodeBucket(100 * 0.5));

        // 0, negative and NaN mean no cap
        for (qreal noCap : { 0.0, -1.0, qQNaN() }) {
            image->setProperty("maxDecodeDevicePixelRatio", 0.5);
            QTRY_COMPARE(decodedSize(image).width(), decodeBucket(100 * 0.5));
            QSignalSpy changed(image, SIGNAL(maxDecodeDevicePixelRatioChanged()));
            image->setProperty("maxDecodeDevicePixelRatio", noCap);
            QCOMPARE(image->property("maxDecodeDevicePixelRatio").toReal(), 0.0);
            QTRY_COMPARE(decodedSize(image).width(), decodeBucket(100 * 2.5));
            image->setProperty("maxDecodeDevicePixelRatio", noCap);
            QCOMPARE(changed.count(), 1);
        }
    }

    void decodeRatioFollowsCap_data()
    {
        QTest::addColumn<qreal>("cap");
        QTest::addColumn<qreal>("dpr");
        QTest::addColumn<qreal>("decodedFor");

        QTest::newRow("no cap, 3x") << 0.0 << 3.0 << 3.0;
        QTest::newRow("cap 2, 3x") << 2.0 << 3.0 << 2.0;
        QTest::newRow("cap 2, 2x") << 2.0 << 2.0 << 2.0;
        QTest::newRow("cap 2, 1x") << 2.0 << 1.0 << 1.0;
        QTest::newRow("cap above the screen's, 3x") << 4.0 << 3.0 << 3.0;
        QTest::newRow("negative cap, 3x") << -1.0 << 3.0 << 3.0;
    }

    void decodeRatioFollowsCap()
    {
        QFETCH(qreal, cap);
        QFETCH(qreal, dpr);
        QFETCH(qreal, decodedFor);
        const int size = 128;

        QQmlComponent component(m_engine);
        component.setData(QStringLiteral(R"(
            import QtQuick
            import StatusQ.Components
            Window {
                width: 300; height: 300; visible: true
                property alias image: img
                StatusImage {
                    id: img
                    width: %1; height: %1
                    maxDecodeDevicePixelRatio: %2
                    source: "%3"
                }
            })").arg(size).arg(cap)
                                  .arg(QUrl::fromLocalFile(QStringLiteral(
                                               ASSETS_DIR "png/status-logo-icon.png")).toString())
                                  .toUtf8(),
                          QUrl());
        std::unique_ptr<QObject> root(component.create());
        QVERIFY2(root, qPrintable(component.errorString()));
        auto window = qobject_cast<QQuickWindow*>(root.get());
        QVERIFY(window);
        auto image = root->property("image").value<QQuickItem*>();
        QVERIFY(image);

        setDevicePixelRatio(window, dpr);
        QCOMPARE(window->devicePixelRatio(), dpr);
        QTRY_COMPARE(image->property("status").toInt(), int(QQuickImageBase::Ready));
        QTRY_COMPARE(decodedSize(image).width(), decodeBucket(size * decodedFor));
        QCOMPARE(image->property("sourceSize").toSize(), QSize(size, size));
        QCOMPARE(image->implicitWidth(), qreal(size));
    }

    void decodeRatioCapChangeReloads()
    {
        const int size = 128;
        QQmlComponent component(m_engine);
        component.setData(QStringLiteral(R"(
            import QtQuick
            import StatusQ.Components
            Window {
                width: 300; height: 300; visible: true
                property alias image: img
                StatusImage { id: img; width: %1; height: %1; source: "%2" }
            })").arg(size)
                                  .arg(QUrl::fromLocalFile(QStringLiteral(
                                               ASSETS_DIR "png/status-logo-icon.png")).toString())
                                  .toUtf8(),
                          QUrl());
        std::unique_ptr<QObject> root(component.create());
        QVERIFY2(root, qPrintable(component.errorString()));
        auto window = qobject_cast<QQuickWindow*>(root.get());
        QVERIFY(window);
        auto image = root->property("image").value<QQuickItem*>();
        QVERIFY(image);

        setDevicePixelRatio(window, 3.0);
        QTRY_COMPARE(decodedSize(image).width(), decodeBucket(size * 2.0));

        QVERIFY(image->setProperty("maxDecodeDevicePixelRatio", 0.0));
        QTRY_COMPARE(decodedSize(image).width(), decodeBucket(size * 3.0));
        QCOMPARE(image->implicitWidth(), qreal(size));

        QVERIFY(image->setProperty("maxDecodeDevicePixelRatio", 2.0));
        QTRY_COMPARE(decodedSize(image).width(), decodeBucket(size * 2.0));
        QCOMPARE(image->implicitWidth(), qreal(size));
    }

    void communityCardBannerIsDecodedForAtMost2x()
    {
        const QUrl source = QUrl::fromLocalFile(QStringLiteral(ASSETS_DIR "png/status-logo-icon.png"));
        QQmlComponent component(m_engine);
        component.setData(QStringLiteral(R"(
            import QtQuick
            import StatusQ.Components
            Window {
                width: 600; height: 600; visible: true
                property alias card: card
                StatusCommunityCard { id: card; banner: "%1" }
            })").arg(source.toString()).toUtf8(),
                          QUrl());
        std::unique_ptr<QObject> root(component.create());
        QVERIFY2(root, qPrintable(component.errorString()));
        auto window = qobject_cast<QQuickWindow*>(root.get());
        QVERIFY(window);
        auto card = root->property("card").value<QQuickItem*>();
        QVERIFY(card);

        QQuickItem* banner = nullptr;
        for (auto image : card->findChildren<RenderSizedImage*>())
            if (image->source() == source)
                banner = image;
        QVERIFY(banner);
        QTRY_COMPARE(banner->property("status").toInt(), int(QQuickImageBase::Ready));
        const QSizeF cardSize = card->size();
        const QSizeF cardImplicitSize(card->implicitWidth(), card->implicitHeight());
        const QSizeF bannerSize = banner->size();

        // a square 1024 px source covering the banner box: decoded at the box width
        setDevicePixelRatio(window, 2.0);
        QTRY_COMPARE(decodedSize(banner).width(), decodeBucket(bannerSize.width() * 2.0));
        QVERIFY(decodeBucket(bannerSize.width() * 2.0) < decodeBucket(bannerSize.width() * 3.0));

        // the same capped decode at 3x: no reload
        QSignalSpy reloaded(qobject_cast<QQuickImageBase*>(banner), &QQuickImageBase::statusChanged);
        QVERIFY(reloaded.isValid());
        setDevicePixelRatio(window, 3.0);
        QCOMPARE(window->devicePixelRatio(), 3.0);
        QTest::qWait(50);
        QVERIFY(reloaded.isEmpty());
        QCOMPARE(decodedSize(banner).width(), decodeBucket(bannerSize.width() * 2.0));

        QCOMPARE(card->size(), cardSize);
        QCOMPARE(QSizeF(card->implicitWidth(), card->implicitHeight()), cardImplicitSize);
        QCOMPARE(banner->size(), bannerSize);
    }
};

QTEST_MAIN(TestRenderSizedImage)
#include "tst_rendersizedimage.moc"
