#include <QDebug>
#include <QDirIterator>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QSettings>
#include <QTemporaryDir>
#include <QUrl>
#include <QtQuickTest>

#include <memory>

#include <StatusQ/typesregistration.h>

#include "storybook_nim.h"

#include "appstatedriver.h"
#include "backkeysender.h"
#include "fakevideosource.h"
#include "inputmethodtester.h"
#include "objectcounter.h"
#include "textdocumenttester.h"

using namespace Qt::Literals::StringLiterals;

extern "C" void statusq_installBoostedIncubationController(void* engine, int msPerTick,
                                                           int gentlePeriodMs, int boostGapMs);

class Setup : public QObject
{
    Q_OBJECT

    QTemporaryDir m_settingsDirectory;

public slots:
    void applicationAvailable() {
        // Same as the desktop app (src/nim_status_client.nim); read when a window is created.
        qputenv("QT_QUICK_FRAME_SYNCHRONOUS_HOVER_INTERVAL", "0"_ba);
        // Same as the desktop app: native styles (macOS, Windows) warn on every customized
        // StatusQ control even though the customization is applied.
        qputenv("QT_QUICK_CONTROLS_IGNORE_CUSTOMIZATION_WARNINGS", "1"_ba);
    }

    void qmlEngineAvailable(QQmlEngine *engine) {
        Q_INIT_RESOURCE(storybook);

        QGuiApplication::setOrganizationName(u"Status"_s);
        QGuiApplication::setOrganizationDomain(u"status.im"_s);
        if (!m_settingsDirectory.isValid())
            qFatal("Cannot create temporary QML test settings directory");
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, m_settingsDirectory.path());

        qputenv("QT_QUICK_CONTROLS_HOVER_ENABLED", "1"_ba);

        // Same controller the application installs (src/nim_status_client.nim).
        // Without it async Loaders incubate on Qt's render-loop budget, which
        // under offscreen rendering makes a section load take tens of seconds —
        // tests would be pinning a configuration the app never runs.
        statusq_installBoostedIncubationController(engine, 12, 300, 2);


        const QStringList additionalImportPaths {
            STATUSQ_MODULE_IMPORT_PATH,
            u"qrc:/"_s,
            QML_IMPORT_ROOT u"/../ui/app"_s,
            QML_IMPORT_ROOT u"/../ui/imports"_s,
            QML_IMPORT_ROOT u"/../ui/StatusQ/tests/qml"_s,
            QML_IMPORT_ROOT u"/stubs"_s,
            QML_IMPORT_ROOT u"/src"_s
        };

        for (const auto& path : additionalImportPaths)
            engine->addImportPath(path);

        registerStatusQTypes();
        auto* languageService = engine->singletonInstance<QObject*>("StatusQ", "LanguageService");
        if (!languageService)
            qFatal("Cannot initialize LanguageService for QML tests");
        languageService->setProperty("userUID", u"qml-tests"_s);
        storybook_nim_install(engine);

        // Test-only helper for driving the IME/input-method path from QML tests.
        qmlRegisterType<InputMethodTester>("Storybook.Testing", 1, 0, "InputMethodTester");
        qmlRegisterType<FakeVideoSource>("Storybook.Testing", 1, 0, "FakeVideoSource");
        qmlRegisterType<AppStateDriver>("Storybook.Testing", 1, 0, "AppStateDriver");
        qmlRegisterType<BackKeySender>("Storybook.Testing", 1, 0, "BackKeySender");
        qmlRegisterType<ObjectCounter>("Storybook.Testing", 1, 0, "ObjectCounter");
        qmlRegisterType<TextDocumentTester>("Storybook.Testing", 1, 0, "TextDocumentTester");

        qmlRegisterType(QUrl::fromLocalFile(QML_IMPORT_ROOT u"/../ui/StatusQ/src/StatusQ/Components/private/statusMessage/StatusTextMessage.qml"_s),
                        "Storybook.Testing", 1, 0, "BenchmarkTextMessage");
        qmlRegisterType(QUrl::fromLocalFile(QML_IMPORT_ROOT u"/pages/InlineLinkTextPage.qml"_s),
                        "Storybook.Testing", 1, 0, "InlineLinkTextPage");
        qmlRegisterType(QUrl::fromLocalFile(QML_IMPORT_ROOT u"/pages/ProfileLinksPage.qml"_s),
                        "Storybook.Testing", 1, 0, "ProfileLinksPage");
        qmlRegisterType(QUrl::fromLocalFile(QML_IMPORT_ROOT u"/pages/InlineLinkIntegrationPage.qml"_s),
                        "Storybook.Testing", 1, 0, "InlineLinkIntegrationPage");
        qmlRegisterType(QUrl::fromLocalFile(QML_IMPORT_ROOT u"/../ui/app/AppLayouts/Chat/stores/MessageStore.qml"_s),
                        "Storybook.Testing", 1, 0, "MessageStoreUnderTest");

        // Register the same context-property mocks the storybook app uses (e.g. userProfile),
        // so components that read them (via Utils) behave the same under test.
        QDirIterator mocksIt(QML_IMPORT_ROOT u"/stubs/nim/sectionmocks"_s, QDirIterator::Subdirectories);
        while (mocksIt.hasNext()) {
            mocksIt.next();
            if (!mocksIt.fileInfo().isFile() || mocksIt.fileInfo().suffix() != u"qml"_s)
                continue;

            QQmlComponent component(engine, QUrl::fromLocalFile(mocksIt.filePath()));
            if (component.status() != QQmlComponent::Ready) {
                qWarning() << "Failed to load mock for" << mocksIt.filePath() << component.errorString();
                continue;
            }

            auto objPtr = std::unique_ptr<QObject>(component.create());
            if (!objPtr || !objPtr->property("contextPropertyName").isValid())
                continue;

            const auto contextPropertyName = objPtr->property("contextPropertyName").toString();
            auto obj = objPtr.release();
            obj->setParent(engine);
            engine->rootContext()->setContextProperty(contextPropertyName, obj);
        }

        QStandardPaths::setTestModeEnabled(true);

        QLocale::setDefault(QLocale(QLocale::English, QLocale::UnitedStates));
    }
};

QUICK_TEST_MAIN_WITH_SETUP(QmlTests, Setup)

#include "main.moc"
