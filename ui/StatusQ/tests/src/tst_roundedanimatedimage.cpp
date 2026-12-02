#include <QtTest>

#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QTcpServer>
#include <QTcpSocket>
#include <QtQuick/private/qquickimagebase_p.h>

#include <StatusQ/typesregistration.h>

namespace {

// Answers every request with the current gif
class GifServer : public QTcpServer
{
public:
    QByteArray gif;

    GifServer()
    {
        connect(this, &QTcpServer::newConnection, this, [this] {
            while (QTcpSocket* socket = nextPendingConnection()) {
                auto request = std::make_shared<QByteArray>();
                connect(socket, &QTcpSocket::readyRead, socket, [this, socket, request] {
                    request->append(socket->readAll());
                    if (!request->contains("\r\n\r\n"))
                        return;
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

} // namespace

class TestRoundedAnimatedImage : public QObject
{
    Q_OBJECT

    QQmlEngine* m_engine = nullptr;
    GifServer m_server;
    QByteArray m_animatedGif; // 256x256

    // A RoundedAnimatedImage playing the served gif
    std::unique_ptr<QObject> createImage(const QString& properties)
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
        image->setProperty("source",
                           QUrl(QStringLiteral("http://127.0.0.1:%1/a.gif").arg(m_server.serverPort())));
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

    // Stopped mid-animation, a network gif plays again from its start
    void remoteGifRestartsAfterStop()
    {
        auto image = createImage(QStringLiteral("keepNetworkData: true"));
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QTRY_VERIFY(image->property("currentFrame").toInt() >= 3);

        image->setProperty("playing", false);
        QVERIFY(!image->property("playing").toBool());

        image->setProperty("playing", true);
        QVERIFY(image->property("playing").toBool());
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
};

QTEST_MAIN(TestRoundedAnimatedImage)
#include "tst_roundedanimatedimage.moc"
