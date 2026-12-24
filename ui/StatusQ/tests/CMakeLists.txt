project(TestStatusQ LANGUAGES CXX)

set(CMAKE_AUTOMOC ON)

find_package(Qt${QT_VERSION_MAJOR} COMPONENTS
        QuickTest Qml Quick QuickPrivate QuickLayoutsPrivate WebEngineQuick Multimedia REQUIRED)

##############
# Test Library
##############

add_library(StatusQTestLib
    src/TestHelpers/imageinspector.cpp
    src/TestHelpers/imageinspector.h
    src/TestHelpers/MonitorQtOutput.cpp
    src/TestHelpers/MonitorQtOutput.h
    src/TestHelpers/modelaccessobserverproxy.cpp
    src/TestHelpers/modelaccessobserverproxy.h
)

target_link_libraries(StatusQTestLib PUBLIC Qt::Core Qt::Quick Qt::QuickTest Qt::Test StatusQ)
target_link_libraries(StatusQTestLib PRIVATE Qt::QuickPrivate Qt::QuickLayoutsPrivate)
target_include_directories(StatusQTestLib PUBLIC src)

enable_testing()

###########
# QML Tests
###########

file(GLOB_RECURSE TEST_QML_FILES "*.qml")
add_executable(StatusQQmlTests main.cpp "${TEST_QML_FILES}")

target_compile_definitions(StatusQQmlTests PRIVATE
    STATUSQ_MODULE_IMPORT_PATH="${STATUSQ_MODULE_IMPORT_PATH}"
    # no need to copy around qml test files for shadow builds - just set the respective define
    QUICK_TEST_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}"
)
target_link_libraries(StatusQQmlTests PRIVATE Qt::QuickTest Qt::Qml Qt::Quick
    Qt::WebEngineQuick StatusQ StatusQTestLib
)
add_test(NAME StatusQQmlTests WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
    COMMAND StatusQQmlTests -input "${CMAKE_CURRENT_SOURCE_DIR}"
)

###########
# C++ Tests
###########

add_executable(MarkdownParserTest src/tst_markdownparser.cpp)
target_link_libraries(MarkdownParserTest PRIVATE Qt::Test StatusQ)
add_test(NAME MarkdownParserTest COMMAND MarkdownParserTest)

add_executable(MarkdownHtmlTest src/tst_markdownhtml.cpp)
target_link_libraries(MarkdownHtmlTest PRIVATE Qt::Test StatusQ)
add_test(NAME MarkdownHtmlTest COMMAND MarkdownHtmlTest)

# MarkdownUtils pulls in QFont (QtGui) via its header, so this test also needs Qt::Gui.
add_executable(MarkdownUtilsTest src/tst_markdownutils.cpp)
target_link_libraries(MarkdownUtilsTest PRIVATE Qt::Test Qt::Gui StatusQ)
add_test(NAME MarkdownUtilsTest COMMAND MarkdownUtilsTest)

add_executable(ChatTextAccessibilityTest src/tst_chattextaccessibility.cpp)
target_link_libraries(ChatTextAccessibilityTest PRIVATE Qt::Test Qt::Gui Qt::Quick Qt::QuickPrivate StatusQ)
add_test(NAME ChatTextAccessibilityTest COMMAND ChatTextAccessibilityTest)

qt_add_executable(TestSpellChecker src/tst_spellchecker.cpp)
target_link_libraries(TestSpellChecker PRIVATE Qt::Test StatusQ)
add_test(NAME TestSpellChecker COMMAND TestSpellChecker)

qt_add_executable(TestLanguageService src/tst_languageservice.cpp)
target_include_directories(TestLanguageService PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_link_libraries(TestLanguageService PRIVATE Qt::Test StatusQ)
qt_add_resources(TestLanguageService "incomplete_dictionaries"
    PREFIX "/StatusQ/dictionaries"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}/assets/dictionaries"
    FILES
        assets/dictionaries/missing_dic.aff
        assets/dictionaries/missing_aff.dic
)
add_test(NAME TestLanguageService COMMAND TestLanguageService)

# Parser benchmark — a reference point for optimisation. Labelled "benchmark" so it can be
# excluded from a normal run (ctest -LE benchmark) or run alone (ctest -R MarkdownParserBenchmark).
add_executable(MarkdownParserBenchmark src/tst_markdownparser_benchmark.cpp)
target_link_libraries(MarkdownParserBenchmark PRIVATE Qt::Test StatusQ)
# Fixed, small iteration count keeps the whole benchmark under ~10s (QBENCHMARK otherwise
# auto-tunes to many iterations + calibration). Enough for a stable-enough reference number.
add_test(NAME MarkdownParserBenchmark COMMAND MarkdownParserBenchmark -iterations 5)
set_tests_properties(MarkdownParserBenchmark PROPERTIES LABELS "benchmark")

find_package(Qt${QT_VERSION_MAJOR} COMPONENTS Test REQUIRED)

add_executable(TestManageTokensController tst_ManageTokensController.cpp)
target_link_libraries(TestManageTokensController PRIVATE Qt::Test Qt::Gui Qt::Qml StatusQ)
target_include_directories(TestManageTokensController PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../src/wallet)
add_test(NAME TestManageTokensController COMMAND TestManageTokensController)

add_executable(TestHttpStats src/tst_httpstats.cpp)
target_link_libraries(TestHttpStats PRIVATE Qt::Test Qt::Gui Qt::Qml StatusQ)
add_test(NAME TestHttpStats COMMAND TestHttpStats)

qt_add_executable(TestFonts src/tst_fonts.cpp)
target_link_libraries(TestFonts PRIVATE Qt::Test Qt::Gui Qt::GuiPrivate Qt::Qml StatusQ)
add_test(NAME TestFonts COMMAND TestFonts)

add_executable(TestRowBinder src/tst_rowbinder.cpp)
target_link_libraries(TestRowBinder PRIVATE Qt::Test Qt::Gui Qt::Qml StatusQ)
add_test(NAME TestRowBinder COMMAND TestRowBinder)

add_executable(TestDelegatePool src/tst_delegatepool.cpp)
target_link_libraries(TestDelegatePool PRIVATE Qt::Test Qt::Gui Qt::Qml Qt::Quick StatusQ)
add_test(NAME TestDelegatePool COMMAND TestDelegatePool)

add_executable(TestNetworkAccessFactory src/tst_networkaccessfactory.cpp)
target_link_libraries(TestNetworkAccessFactory PRIVATE Qt::Test Qt::Network Qt::Qml StatusQ)
add_test(NAME TestNetworkAccessFactory COMMAND TestNetworkAccessFactory)

add_executable(TestRenderSizedImage src/tst_rendersizedimage.cpp)
target_link_libraries(TestRenderSizedImage PRIVATE Qt::Test Qt::Gui Qt::GuiPrivate Qt::Network Qt::Qml Qt::Quick
    Qt::QuickPrivate StatusQ)
target_compile_definitions(TestRenderSizedImage PRIVATE
    STATUSQ_MODULE_IMPORT_PATH="${STATUSQ_MODULE_IMPORT_PATH}"
    ASSETS_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../src/assets/"
    TEST_ASSETS_DIR="${CMAKE_CURRENT_SOURCE_DIR}/TestComponents/assets/")
add_test(NAME TestRenderSizedImage COMMAND TestRenderSizedImage)

add_executable(TestRoundedAnimatedImage src/tst_roundedanimatedimage.cpp)
target_link_libraries(TestRoundedAnimatedImage PRIVATE Qt::Test Qt::Gui Qt::Network Qt::Qml Qt::Quick Qt::QuickPrivate StatusQ)
target_compile_definitions(TestRoundedAnimatedImage PRIVATE
    STATUSQ_MODULE_IMPORT_PATH="${STATUSQ_MODULE_IMPORT_PATH}"
    TEST_ASSETS_DIR="${CMAKE_CURRENT_SOURCE_DIR}/TestComponents/assets/")
add_test(NAME TestRoundedAnimatedImage COMMAND TestRoundedAnimatedImage)
add_test(NAME TestRoundedAnimatedImage2x COMMAND TestRoundedAnimatedImage localGifUsesThe2xFileSize)
set_tests_properties(TestRoundedAnimatedImage2x PROPERTIES ENVIRONMENT "QT_SCALE_FACTOR=2")

add_executable(TestImagePreparation src/tst_imagepreparation.cpp)
target_link_libraries(TestImagePreparation PRIVATE Qt::Test Qt::Gui Qt::Qml StatusQ)
target_compile_definitions(TestImagePreparation PRIVATE
    TEST_ASSETS_DIR="${CMAKE_CURRENT_SOURCE_DIR}/TestComponents/assets/")
add_test(NAME TestImagePreparation COMMAND TestImagePreparation)

add_executable(TestIncubationCadence src/tst_incubationcadence.cpp)
target_link_libraries(TestIncubationCadence PRIVATE Qt::Test Qt::Gui Qt::Qml Qt::Quick StatusQ)
add_test(NAME TestIncubationCadence COMMAND TestIncubationCadence)

add_executable(TestStatusEmojiModel src/tst_statusemojimodel.cpp)
target_link_libraries(TestStatusEmojiModel PRIVATE Qt::Test Qt::Qml StatusQ)
target_include_directories(TestStatusEmojiModel PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_compile_definitions(TestStatusEmojiModel PRIVATE
    EMOJI_LIST_JSON="${CMAKE_CURRENT_SOURCE_DIR}/../src/StatusQ/Core/Utils/emojiList.json")
add_test(NAME TestStatusEmojiModel COMMAND TestStatusEmojiModel)

# Conformance checks for the generated COLRv0 emoji font (tools/emoji/README.md).
qt_add_executable(TestEmojiFont src/tst_emojifont.cpp)
target_link_libraries(TestEmojiFont PRIVATE Qt::Test Qt::Gui Qt::Qml StatusQ)
target_compile_definitions(TestEmojiFont PRIVATE
    EMOJI_LIST_JSON="${CMAKE_CURRENT_SOURCE_DIR}/../src/StatusQ/Core/Utils/emojiList.json")
add_test(NAME TestEmojiFont COMMAND TestEmojiFont)
# Paints glyphs, so it needs a platform plugin that works on headless builders.
set_tests_properties(TestEmojiFont PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")

add_executable(TestBackgroundGraphicsRelease src/tst_backgroundgraphicsrelease.cpp)
target_link_libraries(TestBackgroundGraphicsRelease PRIVATE Qt::Test Qt::Gui Qt::Quick StatusQ)
add_test(NAME TestBackgroundGraphicsRelease COMMAND TestBackgroundGraphicsRelease)

qt_add_executable(TestOpenedFileIntake src/tst_openedfileintake.cpp)
target_link_libraries(TestOpenedFileIntake PRIVATE Qt::Test StatusQ)
add_test(NAME TestOpenedFileIntake COMMAND TestOpenedFileIntake)

add_executable(TestIncubationController src/tst_incubationcontroller.cpp)
target_link_libraries(TestIncubationController PRIVATE Qt::Test Qt::Gui Qt::Qml Qt::Quick StatusQ)
add_test(NAME TestIncubationController COMMAND TestIncubationController)

add_executable(TestKeyboardState src/tst_keyboardstate.cpp)
target_link_libraries(TestKeyboardState PRIVATE Qt::Test Qt::Gui Qt::Quick StatusQ)
add_test(NAME TestKeyboardState COMMAND TestKeyboardState)

add_executable(TestNetworkChecker src/tst_networkchecker.cpp)
target_link_libraries(TestNetworkChecker PRIVATE Qt::Test Qt::Network Qt::GuiPrivate StatusQ)
add_test(NAME TestNetworkChecker COMMAND TestNetworkChecker)

add_executable(TestSyncedFrameNotifier src/tst_syncedframenotifier.cpp)
target_link_libraries(TestSyncedFrameNotifier PRIVATE Qt::Test Qt::Gui Qt::Quick StatusQ)
add_test(NAME TestSyncedFrameNotifier COMMAND TestSyncedFrameNotifier)

qt_add_executable(TestAudioUtils src/tst_audioutils.cpp)
target_link_libraries(TestAudioUtils PRIVATE Qt::Test Qt::Gui Qt::Multimedia StatusQ)
add_test(NAME TestAudioUtils COMMAND TestAudioUtils)

if(NOT ANDROID AND NOT IOS)
    qt_add_executable(TestBrowserCertDistrust src/tst_browsercertdistrust.cpp)
    target_link_libraries(TestBrowserCertDistrust PRIVATE Qt::Test Qt::Network Qt::WebEngineQuick StatusQ)
    add_test(NAME TestBrowserCertDistrust COMMAND TestBrowserCertDistrust)

    qt_add_executable(TestRestartApplication src/tst_restartapplication.cpp)
    target_link_libraries(TestRestartApplication PRIVATE Qt::Test Qt::Network Qt::Quick StatusQ)
    add_test(NAME TestRestartApplication COMMAND TestRestartApplication)

    qt_add_executable(TestBrowserLocalFileGrants src/tst_browserlocalfilegrants.cpp)
    target_link_libraries(TestBrowserLocalFileGrants PRIVATE Qt::Test StatusQ)
    add_test(NAME TestBrowserLocalFileGrants COMMAND TestBrowserLocalFileGrants)
endif()
