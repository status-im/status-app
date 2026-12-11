#include <QJniObject>

#include <cstring>

extern "C" Q_DECL_EXPORT int statusq_deviceDnsServer(char* buf, int size)
{
    if (!buf || size <= 0)
        return 0;
    buf[0] = '\0';

    QJniObject activity = QJniObject::callStaticObjectMethod(
        "org/qtproject/qt/android/QtNative", "activity", "()Landroid/app/Activity;");
    if (!activity.isValid())
        return 0;

    QJniObject server = QJniObject::callStaticObjectMethod(
        "app/status/mobile/DeviceDns", "firstServer",
        "(Landroid/content/Context;)Ljava/lang/String;", activity.object());
    const QByteArray text = server.isValid() ? server.toString().toUtf8() : QByteArray();
    if (text.isEmpty() || text.size() >= size)
        return 0;

    std::memcpy(buf, text.constData(), text.size() + 1);
    return text.size();
}
