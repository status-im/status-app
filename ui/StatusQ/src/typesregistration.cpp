#include "StatusQ/attachmentpreparer.h"
#include "StatusQ/audioutils.h"
#include "StatusQ/skeletontileitem.h"
#include "StatusQ/rippleitem.h"
#include "StatusQ/browserbackendcapabilities.h"
#include "StatusQ/clipboardutils.h"
#include "StatusQ/incubationhints.h"
#include "StatusQ/syncedframenotifier.h"
#include "StatusQ/constantrole.h"
#include "StatusQ/contextmenueventfilter.h"
#include "StatusQ/chattextitem.h"
#include "StatusQ/chattextappearance.h"
#include "StatusQ/chatsinglelinetextitem.h"
#include "StatusQ/messageheaderappearance.h"
#include "StatusQ/messageheaderdata.h"
#include "StatusQ/messageheaderitem.h"
#include "StatusQ/messageheaderservices.h"
#include "StatusQ/fastexpressionfilter.h"
#include "StatusQ/fastexpressionrole.h"
#include "StatusQ/fastexpressionsorter.h"
#include "StatusQ/fonts.h"
#include "StatusQ/formatteddoubleproperty.h"
#include "StatusQ/genericvalidator.h"
#include "StatusQ/httpstats.h"
#include "StatusQ/imageencoderutils.h"
#include "StatusQ/keychain.h"
#include "StatusQ/securestorage.h"
#include "StatusQ/localnetworkpermission.h"
#include "StatusQ/markdownutils.h"
#include "StatusQ/networkchecker.h"
#include "StatusQ/oneoffilter.h"
#include "StatusQ/permissionutilsinternal.h"
#include "StatusQ/rendersizedimage.h"
#include "StatusQ/roundedanimatedimage.h"
#include "StatusQ/roundedrendersizedimage.h"
#include "StatusQ/delegatepool.h"
#include "StatusQ/rowbinder.h"
#include "StatusQ/rxvalidator.h"
#include "StatusQ/shareutils.h"
#include "StatusQ/statuscolors.h"
#include "StatusQ/statusemojimodel.h"
#include "StatusQ/chatinputhighlighter.h"
#include "StatusQ/spellchecker.h"
#include "StatusQ/inputmethodeventfilter.h"
#include "StatusQ/stringutilsinternal.h"
#include "StatusQ/systemutilsinternal.h"
#include "StatusQ/textdocumentutilsinternal.h"
#include "StatusQ/theme.h"
#include "StatusQ/undefinedfilter.h"
#include "StatusQ/urlutils.h"
#include "StatusQ/stablearraysorter.h"
#include "StatusQ/statuslayoutstate.h"
#include "StatusQ/NativeSwipeHandlerItem.h"
#include "StatusQ/NativeIndicatorItem.h"
#include "StatusQ/NativePasteButtonItem.h"

#if defined(STATUSQ_HAS_MOBILEWEBVIEW)
#include "MobileWebView/mobilewebviewbackend.h"
#endif

#if defined(STATUSQ_HAS_QTWEBENGINE)
#include "StatusQ/browserprofileutils.h"
#endif

// Forward declare platform-specific registration functions
// These are implemented in the respective platform files
#if defined(Q_OS_IOS) || defined(Q_OS_ANDROID) || defined(Q_OS_MACOS)
extern void registerNativeSwipeHandlerItemType();
extern void registerNativeIndicatorItemType();
#endif
#if defined(Q_OS_IOS)
extern void registerNativePasteButtonItemType();
extern "C" void statusq_linkSceneKeyWindowFix();
extern "C" void statusq_installEdgeSwipeBack();
#endif
#if defined(Q_OS_IOS) || defined(Q_OS_MACOS)
extern "C" void statusq_linkAccessibilityCrashFilter();
#endif

#include <qtmodelstoolkit/registerqmltypes.h>
#include <qqmlsortfilterproxymodeltypes.h>

#include <MobileUI>

#include "l10n/languagemodel.h"
#include "l10n/languageservice.h"
#include "wallet/managetokenscontroller.h"
#include "wallet/managetokensmodel.h"
#include "onboarding/enums.h"


#include <QQmlEngine>

void registerStatusQTypes() {
    qmlRegisterType<ChatInputHighlighter>("StatusQ", 0, 1, "ChatInputHighlighter");
    qmlRegisterUncreatableType<SpellChecker>("StatusQ", 0, 1, "SpellChecker",
                                            QStringLiteral("Owned by ChatInputHighlighter"));
    qmlRegisterType<InputMethodEventFilter>("StatusQ", 0, 1, "InputMethodEventFilter");
    qmlRegisterType<ContextMenuEventFilter>("StatusQ", 0, 1, "ContextMenuEventFilter");
    qmlRegisterUncreatableType<InputMethodEvent>(
                "StatusQ", 0, 1, "InputMethodEvent",
                QStringLiteral("InputMethodEvent is created by InputMethodEventFilter"));
    qmlRegisterType<RXValidator>("StatusQ", 0, 1, "RXValidator");
    qmlRegisterType<RowBinder>("StatusQ", 0, 1, "RowBinder");
    qmlRegisterType<SyncedFrameNotifier>("StatusQ", 0, 1, "SyncedFrameNotifier");
    qmlRegisterType<SkeletonTileItem>("StatusQ", 0, 1, "SkeletonTileItem");
    qmlRegisterType<RippleItem>("StatusQ", 0, 1, "RippleItem");
    qmlRegisterType<DelegatePool>("StatusQ", 0, 1, "DelegatePool");
    qmlRegisterType<DelegatePoolKind>("StatusQ", 0, 1, "DelegatePoolKind");
    qmlRegisterTypesAndRevisions<ChatTextSegment>("StatusQ", 0);
    qmlRegisterType<ChatSingleLineTextItem>("StatusQ", 0, 1, "ChatSingleLineTextItem");
    qmlRegisterType<ChatTextAppearance>("StatusQ", 0, 1, "ChatTextAppearance");
    qmlRegisterTypesAndRevisions<MessageHeaderData>("StatusQ", 0);
    qmlRegisterType<MessageHeaderItem>("StatusQ", 0, 1, "MessageHeaderItem");
    qmlRegisterType<MessageHeaderAppearance>("StatusQ", 0, 1, "MessageHeaderAppearance");
    qmlRegisterType<MessageHeaderServices>("StatusQ", 0, 1, "MessageHeaderServices");
    qmlRegisterType<ChatTextItem>("StatusQ", 0, 1, "ChatTextItem");

    qmlRegisterUncreatableType<QValidator>(
                "StatusQ", 0, 1,
                "Validator", QStringLiteral("This is abstract type, cannot be created directly."));
    qmlRegisterType<GenericValidator>("StatusQ", 0, 1, "GenericValidator");

    qmlRegisterType<ManageTokensController>("StatusQ.Models", 0, 1, "ManageTokensController");
    qmlRegisterType<ManageTokensModel>("StatusQ.Models", 0, 1, "ManageTokensModel");

    qmlRegisterType<LanguageModel>("StatusQ.Models", 0, 1, "LanguageModel");
    qmlRegisterSingletonType<LanguageService>("StatusQ", 0, 1, "LanguageService", [](QQmlEngine*, QJSEngine*) {
        return new LanguageService;
    });

    qmlRegisterType<NetworkChecker>("StatusQ", 0, 1, "NetworkChecker");

    qmlRegisterType<FastExpressionFilter>("StatusQ", 0, 1, "FastExpressionFilter");
    qmlRegisterType<FastExpressionRole>("StatusQ", 0, 1, "FastExpressionRole");
    qmlRegisterType<FastExpressionSorter>("StatusQ", 0, 1, "FastExpressionSorter");
    qmlRegisterType<StableArraySorter>("StatusQ", 0, 1, "StableArraySorter");
    qmlRegisterType<OneOfFilter>("StatusQ", 0, 1, "OneOfFilter");
    qmlRegisterType<UndefinedFilter>("StatusQ", 0, 1, "UndefinedFilter");
    qmlRegisterType<ConstantRole>("StatusQ", 0, 1, "ConstantRole");

    qmlRegisterType<StatusEmojiModel>("StatusQ", 0, 1, "StatusEmojiModel");
    qmlRegisterType<FormattedDoubleProperty>("StatusQ", 0, 1, "FormattedDoubleProperty");


    qmlRegisterSingletonType<ClipboardUtils>("StatusQ", 0, 1, "ClipboardUtils", &ClipboardUtils::qmlInstance);
    qmlRegisterSingletonType<IncubationHints>("StatusQ", 0, 1, "IncubationHints",
                                              [](QQmlEngine* engine, QJSEngine*) -> QObject* {
        return new IncubationHints(engine);
    });
    qmlRegisterSingletonType<HttpStats>("StatusQ", 0, 1, "HttpStats", &HttpStats::qmlInstance);
    qmlRegisterSingletonType<ImageEncoderUtils>("StatusQ", 0, 1, "ImageEncoderUtils",
                                                [](QQmlEngine *engine, QJSEngine *scriptEngine) {
        return ImageEncoderUtils::qmlInstance(engine, scriptEngine);
    });
    qmlRegisterSingletonType<AttachmentPreparer>("StatusQ", 0, 1, "AttachmentPreparer",
                                                 &AttachmentPreparer::qmlInstance);
    qmlRegisterSingletonType<UrlUtils>("StatusQ", 0, 1, "UrlUtils", [](QQmlEngine* engine, QJSEngine*) {
        return new UrlUtils(engine);
    });
    qmlRegisterSingletonType<MarkdownUtils>("StatusQ", 0, 1, "MarkdownUtils", [](QQmlEngine*, QJSEngine*) {
        return new MarkdownUtils;
    });
    qmlRegisterSingletonType<ShareUtils>("StatusQ", 0, 1, "ShareUtils", [](QQmlEngine*, QJSEngine*) {
        return new ShareUtils;
    });
    qmlRegisterSingletonType<AudioUtils>("StatusQ", 0, 1, "AudioUtils", [](QQmlEngine* engine, QJSEngine*) {
        return new AudioUtils(engine);
    });

    qmlRegisterType<Keychain>("StatusQ", 0, 1, "Keychain");
    qRegisterMetaType<Keychain::Status>();
    qmlRegisterType<SecureStorage>("StatusQ", 0, 1, "SecureStorage");
    qRegisterMetaType<SecureStorage::Status>();

    // Workaround for https://bugreports.qt.io/browse/QTBUG-86428
    qmlRegisterAnonymousType<QAbstractItemModel>("StatusQ", 1);

    qmlRegisterSingletonType<StringUtilsInternal>(
        "StatusQ.Internal", 0, 1, "StringUtils", [](QQmlEngine* engine, QJSEngine*) {
            return new StringUtilsInternal(engine);
        });

    qmlRegisterSingletonType<TextDocumentUtilsInternal>(
        "StatusQ.Internal", 0, 1, "TextDocumentUtils", [](QQmlEngine* engine, QJSEngine*) {
            return new TextDocumentUtilsInternal(engine);
        });

    qmlRegisterSingletonType<SystemUtilsInternal>(
        "StatusQ.Core", 0, 1, "SystemUtils", [](QQmlEngine*, QJSEngine*) {
            return new SystemUtilsInternal;
        });

    qmlRegisterSingletonType<PermissionUtilsInternal>(
        "StatusQ.Internal", 0, 1, "PermissionUtils", [](QQmlEngine*, QJSEngine*) {
            return new PermissionUtilsInternal;
        });

    qmlRegisterType<LocalNetworkPermission>("StatusQ.Core", 0, 1, "LocalNetworkPermission");
    qmlRegisterSingletonType("StatusQ.Core", 0, 1, "TestConfig", [](QQmlEngine*, QJSEngine* jsEngine) {
        auto config = jsEngine->newObject();
        config.setProperty(QStringLiteral("testMode"), bool(STATUSQ_TESTMODE));
        return config;
    });
    qmlRegisterType<RenderSizedImage>("StatusQ.Components.private", 0, 1, "RenderSizedImage");
    qmlRegisterType<RoundedRenderSizedImage>("StatusQ.Components.private", 0, 1, "RoundedRenderSizedImage");
    qmlRegisterType<RoundedAnimatedImage>("StatusQ.Components.private", 0, 1, "RoundedAnimatedImage");
    qmlRegisterAnonymousType<RoundedImageBorder>("StatusQ.Components.private", 0);

    // onboarding
    qmlRegisterSingletonType<OnboardingEnums>("AppLayouts.Onboarding.enums", 1, 0,
                                              "Onboarding", [](QQmlEngine*, QJSEngine*) {
                                                  return new OnboardingEnums;
                                              });

    qmlRegisterSingletonType<StatusColors>("StatusQ.Core.Theme", 0, 1, "StatusColors",
                                           [](QQmlEngine*, QJSEngine*) {
                                               return new StatusColors;
                                           });

    qmlRegisterSingletonType<Fonts>("StatusQ.Core.Theme", 0, 1, "Fonts",
                                           [](QQmlEngine*, QJSEngine*) {
                                               return new Fonts;
                                           });

    qmlRegisterUncreatableType<Theme>("StatusQ.Core.Theme", 0, 1,
                                      "Theme", QStringLiteral("This is attached type, cannot be created directly."));

    qmlRegisterUncreatableType<ThemePalette>("StatusQ.Core.Theme", 0, 1,
                                             "ThemePalette", QStringLiteral("Theme palette cannot be created directly."));

    qmlRegisterUncreatableType<StatusLayoutState>("StatusQ.Layout", 0, 1,
                                                  "StatusLayoutState", QStringLiteral("StatusLayoutState is an attached property type"));

#if defined(STATUSQ_HAS_MOBILEWEBVIEW)
    qmlRegisterType<MobileWebViewBackend>("StatusQ.CustomWebView", 1, 0, "MobileWebViewBackend");
#endif

    qmlRegisterSingletonType<BrowserBackendCapabilities>(
        "StatusQ.Internal", 0, 1, "BrowserBackendCapabilities", [](QQmlEngine*, QJSEngine*) {
            return new BrowserBackendCapabilities;
        });

#if defined(STATUSQ_HAS_QTWEBENGINE)
    qmlRegisterSingletonType<BrowserProfileUtils>(
        "StatusQ.Internal", 0, 1, "BrowserProfileUtils", [](QQmlEngine*, QJSEngine*) {
            return new BrowserProfileUtils;
        });
#endif
    // Register NativeSwipeHandler + NativeIndicator (native on iOS/Android/macOS)
#if defined(Q_OS_IOS) || defined(Q_OS_ANDROID) || defined(Q_OS_MACOS)
    registerNativeSwipeHandlerItemType();
    registerNativeIndicatorItemType();
#else
    qmlRegisterType<NativeSwipeHandlerItem>("StatusQ.Controls", 0, 1, "NativeSwipeHandlerItem");
    qmlRegisterType<NativeIndicatorItem>("StatusQ.Controls", 0, 1, "NativeIndicatorItem");
#endif

#if defined(Q_OS_IOS)
    registerNativePasteButtonItemType();
#else
    qmlRegisterType<NativePasteButtonItem>("StatusQ.Controls", 0, 1, "NativePasteButtonItem");
#endif

#if defined(Q_OS_IOS)
    statusq_linkSceneKeyWindowFix();
    statusq_installEdgeSwipeBack();
#endif

#if defined(Q_OS_IOS) || defined(Q_OS_MACOS)
    // Force-link the Qt 6.11 a11y crash filter TU for STATUSQ_STATIC_LIB builds
    // (constructor alone is not a live reference; #21450, #21491).
    statusq_linkAccessibilityCrashFilter();
#endif

#ifdef BUNDLE_QML_RESOURCES
#if defined(STATUSQ_HAS_MOBILEWEBVIEW)
    Q_INIT_RESOURCE(customwebview);
#endif
#ifdef BUNDLE_STATUSQ_QML
    Q_INIT_RESOURCE(statusq);
    Q_INIT_RESOURCE(img);
    Q_INIT_RESOURCE(png);
#if defined(Q_OS_ANDROID) || defined(Q_OS_IOS)
    Q_INIT_RESOURCE(png_mobile);
#else
    Q_INIT_RESOURCE(png_desktop);
#endif
#endif
#endif

    Q_INIT_RESOURCE(fonts);
    Q_INIT_RESOURCE(statusq_dictionaries);
    Q_INIT_RESOURCE(statusq_shaders);
    Q_INIT_RESOURCE(statusq_shaders_border);

    qtmt::registerQmlTypes();
    qqsfpm::registerTypes();
    MobileUI::registerQML();
}
