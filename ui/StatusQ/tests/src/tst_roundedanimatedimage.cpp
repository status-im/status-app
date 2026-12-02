#include <QtTest>

#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QTcpServer>
#include <QTcpSocket>
#include <QtQuick/private/qquickimagebase_p.h>

#include <StatusQ/typesregistration.h>

namespace {

// Answers every request with the same gif
class GifServer : public QTcpServer
{
public:
    explicit GifServer(const QByteArray& gif)
    {
        connect(this, &QTcpServer::newConnection, this, [this, gif] {
            while (QTcpSocket* socket = nextPendingConnection()) {
                connect(socket, &QTcpSocket::readyRead, socket, [socket, gif] {
                    if (!socket->readAll().contains("\r\n\r\n"))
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

} // namespace

class TestRoundedAnimatedImage : public QObject
{
    Q_OBJECT

    QQmlEngine* m_engine = nullptr;
    std::unique_ptr<GifServer> m_server;

    // A RoundedAnimatedImage playing the served gif (256x256)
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
                           QUrl(QStringLiteral("http://127.0.0.1:%1/a.gif").arg(m_server->serverPort())));
        return image;
    }

    static bool isReady(const QObject* image)
    {
        return image->property("status").toInt() == QQuickImageBase::Ready;
    }

private slots:
    void initTestCase()
    {
        m_engine = new QQmlEngine(this);
        m_engine->addImportPath(QStringLiteral(STATUSQ_MODULE_IMPORT_PATH));
        registerStatusQTypes();

        QFile file(QStringLiteral(TEST_ASSETS_DIR "animated.gif"));
        QVERIFY(file.open(QIODevice::ReadOnly));
        m_server = std::make_unique<GifServer>(file.readAll());
        QVERIFY(m_server->listen(QHostAddress::LocalHost));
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

    void remoteGifWiderThanMaxSourceWidthIsScaledDown()
    {
        auto image = createImage(QStringLiteral("maxSourceWidth: 100"));
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QCOMPARE(image->property("implicitWidth").toReal(), 100);
        QCOMPARE(image->property("implicitHeight").toReal(), 100);
    }

    void remoteGifNarrowerThanMaxSourceWidthKeepsItsSize()
    {
        auto image = createImage(QStringLiteral("maxSourceWidth: 512; keepNetworkData: true"));
        QVERIFY(image);
        QTRY_VERIFY(isReady(image.get()));
        QCOMPARE(image->property("implicitWidth").toReal(), 256);
        QCOMPARE(image->property("implicitHeight").toReal(), 256);
    }
};

QTEST_MAIN(TestRoundedAnimatedImage)
#include "tst_roundedanimatedimage.moc"
