#include <QtTest>

#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QtQuick/private/qquickimagebase_p.h>

#include <StatusQ/typesregistration.h>

namespace {

// Answers every request with the current gif
class GifServer : public QTcpServer
{
public:
    QByteArray gif;
    int requests = 0;

    GifServer()
    {
        connect(this, &QTcpServer::newConnection, this, [this] {
            while (QTcpSocket* socket = nextPendingConnection()) {
                auto request = std::make_shared<QByteArray>();
                connect(socket, &QTcpSocket::readyRead, socket, [this, socket, request] {
                    request->append(socket->readAll());
                    if (!request->contains("\r\n\r\n"))
                        return;
                    ++requests;
                    socket->write("HTTP/1.1 200 OK\r\nContent-Type: image/gif\r\n"
                                  "Content-Length: " + QByteArray::number(gif.size())
                                  + "\r\nConnection: close\r\n\r\n");
                    socket->write(gif);
                    socket->disconnectFromHost();
                });
                connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
            }
        });
    }
};

QByteArray readAsset(const QString& name)
{
    QFile file(QStringLiteral(TEST_ASSETS_DIR) + name);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

// The gif with a comment of the given size before its first image
QByteArray withLeadingComment(const QByteArray& gif, int commentSize)
{
    constexpr int ScreenDescriptorEnd = 13;
    const auto flags = static_cast<quint8>(gif.at(10));
    const int colorTableSize = (flags & 0x80) ? 3 * (1 << ((flags & 0x07) + 1)) : 0;

    QByteArray comment("\x21\xFE", 2);
    for (int left = commentSize; left > 0; left -= 255) {
        const int block = qMin(left, 255);
        comment.append(char(block));
        comment.append(block, 'x');
    }
    comment.append('\0');

    QByteArray result = gif;
    result.insert(ScreenDescriptorEnd + colorTableSize, comment);
    return result;
}

// The gif with its logical screen set to the given size, the first frame
// unchanged
QByteArray withLogicalScreen(const QByteArray& gif, const QSize& size)
{
    QByteArray result = gif;
    result[6] = char(size.width() & 0xFF);
    result[7] = char(size.width() >> 8);
    result[8] = char(size.height() & 0xFF);
    result[9] = char(size.height() >> 8);
    return result;
}

bool writeFile(const QString& path, const QByteArray& data)
{
    QFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(data) == data.size();
}

} // namespace

class TestRoundedAnimatedImage : public QObject
{
    Q_OBJECT

    QQmlEngine* m_engine = nullptr;
    GifServer m_server;
    QByteArray m_animatedGif; // 256x256

    // A RoundedAnimatedImage playing the served gif
    std::unique_ptr<QObject> createImage(const QString& properties, const QUrl& source = {})
    {
        QQmlComponent component(m_engine);
        component.setData(QStringLiteral(R"(
            import QtQuick
            import StatusQ.Components.private
            RoundedAnimatedImage {
                cache: false
                playing: true
                %1
            })").arg(properties).toUtf8(), QUrl());
        std::unique_ptr<QObject> image(component.create());
        if (!image) {
            qWarning() << component.errorString();
            return image;
        }
        image->setProperty("source", source.isEmpty() ? QUrl(QStringLiteral("http://127.0.0.1:%1/a.gif")
                                                                  .arg(m_server.serverPort()))
                                                       : source);
        return image;
    }

    static bool isReady(const QObject* image)
    {
        return image->property("status").toInt() == QQuickImageBase::Ready;
    }

    static QSize implicitSize(const QObject* image)
    {
        return QSize(image->property("implicitWidth").toInt(), image->property("implicitHeight").toInt());
    }

private slots:
    void initTestCase()
    {
        m_engine = new QQmlEngine(this);
        m_engine->addImportPath(QStringLiteral(STATUSQ_MODULE_IMPORT_PATH));
        registerStatusQTypes();

        m_animatedGif = readAsset(QStringLiteral("animated.gif"));
        QVERIFY(!m_animatedGif.isEmpty());
        QVERIFY(m_server.listen(QHostAddress::LocalHost));
    }

    void init()
    {
        m_server.gif = m_animatedGif;
        m_server.requests = 0;
    }

    void remoteGifLoopsWithoutFrameCache()
    {
        auto image = createImage(QStringLiteral("keepNetworkData: true"));
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));

        int lastFrame = 0;
        bool wrapped = false;
        QTRY_VERIFY_WITH_TIMEOUT(([&] {
            const int frame = image->property("currentFrame").toInt();
            if (frame < lastFrame)
                wrapped = true;
            lastFrame = frame;
            return wrapped;
        }()), 10000);
        QVERIFY(image->property("playing").toBool());
    }

    void remoteGifRestartsAfterStop_data()
    {
        QTest::addColumn<bool>("cache");
        QTest::newRow("cache off") << false;
        QTest::newRow("cache on") << true;
    }

    // Stopped mid-animation, a network gif plays again from its start
    void remoteGifRestartsAfterStop()
    {
        QFETCH(bool, cache);
        auto image = createImage(QStringLiteral("keepNetworkData: true"));
        QVERIFY(image);
        image->setProperty("cache", cache);
        QTRY_VERIFY(isReady(image.get()));
        const int lastFrame = image->property("frameCount").toInt() - 1;
        QVERIFY(lastFrame > 2);
        QTRY_VERIFY(image->property("currentFrame").toInt() >= 2);
        QVERIFY(image->property("currentFrame").toInt() < lastFrame);

        image->setProperty("playing", false);
        QVERIFY(!image->property("playing").toBool());

        image->setProperty("playing", true);
        QVERIFY(image->property("playing").toBool());
        // Qt >= 6.12 jumps to frame 0 and shows the next one at once
        QVERIFY(image->property("currentFrame").toInt() <= 1);
        // past the frames read before the stop
        int maxFrame = 0;
        QTRY_VERIFY_WITH_TIMEOUT((maxFrame = qMax(maxFrame, image->property("currentFrame").toInt()))
                                     == lastFrame, 10000);
        QVERIFY(image->property("playing").toBool());
    }

    // Sent back to its first frame while playing, a network gif plays on
    void remoteGifPlaysOnFromFrameZero()
    {
        auto image = createImage(QStringLiteral("keepNetworkData: true"));
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QTRY_VERIFY(image->property("currentFrame").toInt() >= 3);

        image->setProperty("currentFrame", 0);
        QCOMPARE(image->property("currentFrame").toInt(), 0);
        QTRY_VERIFY(image->property("currentFrame").toInt() >= 3);
        QVERIFY(image->property("playing").toBool());
    }

    // Without keepNetworkData a network gif plays through once
    void remoteGifPlaysOnceByDefault()
    {
        auto image = createImage({});
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QTRY_VERIFY_WITH_TIMEOUT(!image->property("playing").toBool(), 10000);
    }

    void remoteGifLargerThanMaxSourceSizeIsScaledDown_data()
    {
        QTest::addColumn<QString>("keepNetworkData");
        QTest::newRow("streamed") << QStringLiteral("false");
        QTest::newRow("kept") << QStringLiteral("true");
    }

    void remoteGifLargerThanMaxSourceSizeIsScaledDown()
    {
        QFETCH(QString, keepNetworkData);
        auto image = createImage(QStringLiteral("maxSourceSize: Qt.size(100, 100); keepNetworkData: ")
                                 + keepNetworkData);
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QCOMPARE(implicitSize(image.get()), QSize(100, 100));
    }

    void remoteGifSmallerThanMaxSourceSizeKeepsItsSize()
    {
        auto image = createImage(QStringLiteral("maxSourceSize: Qt.size(512, 512); keepNetworkData: true"));
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QCOMPARE(implicitSize(image.get()), QSize(256, 256));
    }

    // 64x512: only its height exceeds the bound
    void remoteGifTallerThanMaxSourceSizeIsScaledDown()
    {
        m_server.gif = readAsset(QStringLiteral("portrait.gif"));
        QVERIFY(!m_server.gif.isEmpty());

        auto image = createImage(QStringLiteral("maxSourceSize: Qt.size(128, 128); keepNetworkData: true"));
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QCOMPARE(implicitSize(image.get()), QSize(16, 128));
    }

    // the image size is only known past the comment
    void remoteGifWithLongLeadingCommentIsScaledDown_data()
    {
        remoteGifLargerThanMaxSourceSizeIsScaledDown_data();
    }

    void remoteGifWithLongLeadingCommentIsScaledDown()
    {
        QFETCH(QString, keepNetworkData);
        m_server.gif = withLeadingComment(m_animatedGif, 100 * 1024);

        auto image = createImage(QStringLiteral("maxSourceSize: Qt.size(100, 100); keepNetworkData: ")
                                 + keepNetworkData);
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QCOMPARE(implicitSize(image.get()), QSize(100, 100));
    }

    // A gif's decoded frames can be larger than its reported size: Qt's gif
    // reader reports the first frame's size when the logical screen is much
    // larger, but decodes the whole logical screen
    void largeLogicalScreenIsScaledDown_data()
    {
        QTest::addColumn<QString>("keepNetworkData");
        QTest::addColumn<bool>("local");
        QTest::newRow("streamed") << QStringLiteral("false") << false;
        QTest::newRow("kept") << QStringLiteral("true") << false;
        QTest::newRow("local") << QStringLiteral("false") << true;
    }

    void largeLogicalScreenIsScaledDown()
    {
        QFETCH(QString, keepNetworkData);
        QFETCH(bool, local);
        m_server.gif = withLogicalScreen(m_animatedGif, QSize(4000, 4000));
        QTemporaryDir dir;
        const QString file = dir.filePath(QStringLiteral("screen.gif"));
        QVERIFY(writeFile(file, m_server.gif));

        auto image = createImage(QStringLiteral("maxSourceSize: Qt.size(300, 300); keepNetworkData: ")
                                     + keepNetworkData,
                                 local ? QUrl::fromLocalFile(file) : QUrl());
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QCOMPARE(implicitSize(image.get()), QSize(300, 300));
    }

    void zeroDimensionLeavesThatAxisUnbounded_data()
    {
        QTest::addColumn<QString>("asset");
        QTest::addColumn<QSize>("maxSourceSize");
        QTest::addColumn<QSize>("expected");
        QTest::newRow("width") << QStringLiteral("animated.gif") << QSize(100, 0) << QSize(100, 100);
        QTest::newRow("height") << QStringLiteral("portrait.gif") << QSize(0, 128) << QSize(16, 128);
        QTest::newRow("neither") << QStringLiteral("animated.gif") << QSize(0, 0) << QSize(256, 256);
    }

    void zeroDimensionLeavesThatAxisUnbounded()
    {
        QFETCH(QString, asset);
        QFETCH(QSize, maxSourceSize);
        QFETCH(QSize, expected);
        m_server.gif = readAsset(asset);

        auto image = createImage(QStringLiteral("maxSourceSize: Qt.size(%1, %2); keepNetworkData: true")
                                     .arg(maxSourceSize.width())
                                     .arg(maxSourceSize.height()));
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QCOMPARE(implicitSize(image.get()), expected);
    }

    // A kept gif is re-decoded from its data, not fetched again, and not at
    // all when the bound doesn't change its size
    void maxSourceSizeChangeReusesKeptData()
    {
        auto image = createImage(QStringLiteral("maxSourceSize: Qt.size(512, 512); keepNetworkData: true"));
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QCOMPARE(m_server.requests, 1);

        int statusChanges = 0;
        connect(qobject_cast<QQuickImageBase*>(image.get()), &QQuickImageBase::statusChanged, this,
                [&statusChanges] { ++statusChanges; });

        image->setProperty("maxSourceSize", QSize(1024, 1024));
        QCOMPARE(statusChanges, 0);
        QCOMPARE(implicitSize(image.get()), QSize(256, 256));

        image->setProperty("maxSourceSize", QSize(128, 128));
        QTRY_COMPARE(implicitSize(image.get()), QSize(128, 128));
        QVERIFY(isReady(image.get()));
        QCOMPARE(statusChanges, 0);
        QTRY_VERIFY(image->property("currentFrame").toInt() >= 3);

        image->setProperty("maxSourceSize", QSize());
        QTRY_COMPARE(implicitSize(image.get()), QSize(256, 256));
        QCOMPARE(m_server.requests, 1);
    }

    // At a device pixel ratio of 2 (QT_SCALE_FACTOR=2) the size is read from
    // the @2x file loaded
    void localGifUsesThe2xFileSize()
    {
        QTemporaryDir dir;
        QVERIFY(writeFile(dir.filePath(QStringLiteral("a.gif")), readAsset(QStringLiteral("portrait.gif"))));
        QVERIFY(writeFile(dir.filePath(QStringLiteral("a@2x.gif")), m_animatedGif));

        auto image = createImage(QStringLiteral("maxSourceSize: Qt.size(128, 128)"),
                                 QUrl::fromLocalFile(dir.filePath(QStringLiteral("a.gif"))));
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        if (qApp->devicePixelRatio() != 2)
            QSKIP("needs a device pixel ratio of 2");
        QCOMPARE(image->property("sourceSize").toSize(), QSize(128, 128));
    }
};

QTEST_MAIN(TestRoundedAnimatedImage)
#include "tst_roundedanimatedimage.moc"
