cmake_minimum_required(VERSION 3.19)

project(StatusQ)

option(STATUSQ_BUILD_SANITY_CHECKER "Enable to build StatusQ Sanity Checker application" ON)
option(STATUSQ_BUILD_TESTS "Enable to build StatusQ UI auto tests" ON)
option(STATUSQ_STATIC_LIB "Enable to build StatusQ as a static library" OFF)

# Allow files to be excluded
set(STATUSQ_SANITY_CHECKER_EXCLUDE_FILES "" CACHE STRING "Semicolon-separated list of files to exclude from sanity checker")


set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Although SHARED libraries set this to ON by default,
# all static libraries, that are built into this SHARED,
# should also be build with -fPIC.
# This fixes it.
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/lib)
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/lib)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)

if(MSVC)
  add_definitions(/MP)
endif()

find_package(QT 6.12.1 NAMES Qt6 REQUIRED COMPONENTS Core)

find_package(Qt6 COMPONENTS
        Core CorePrivate Qml Gui GuiPrivate Quick QuickPrivate QuickLayoutsPrivate QuickControls2 ShaderTools WebChannel Svg Network Multimedia REQUIRED)

if(CMAKE_SYSTEM_NAME MATCHES "Linux" AND NOT ANDROID)
    find_package(Qt6 COMPONENTS DBus REQUIRED)
endif()

# QML test hooks flag (TestConfig.testMode, registered from C++ so it needs no QML compile at runtime)
option(STATUSQ_TESTMODE "Enable QML test hooks (TestConfig.testMode)" OFF)

if (CMAKE_BUILD_TYPE STREQUAL "Debug")
    find_package(Qt6 COMPONENTS QuickTest REQUIRED)
endif()

add_subdirectory(../../vendor/SortFilterProxyModel SortFilterProxyModel)

target_compile_options(SortFilterProxyModel PRIVATE -w)

### StatusQ library
### TODO: Move to a subdirectory for readability and better structure

if (NOT DEFINED STATUSQ_SHADOW_BUILD)

    #   About the STATUSQ_SHADOW_BUILD option.
    #
    #   This is an option that defaults to OFF in Debug mode and ON otherwise.
    #   When ON:
    #     - resources are compiled into a shared library
    #   When OFF:
    #     - no resources are compiled, it's expected to use QML/JS sources
    #
    #   STATUSQ_SHADOW_BUILD mode is created for storybook hot reloading
    #   without copying all qml files to build directory.
    #
    #   It's expected for the app to add ${STATUSQ_MODULE_IMPORT_PATH} to
    #   QQmlApplicationEngine::addImportPath.
    #

    if (CMAKE_BUILD_TYPE STREQUAL "Debug")
        set(STATUSQ_SHADOW_BUILD OFF)
    else()
        set(STATUSQ_SHADOW_BUILD ON)
    endif()
endif()

set(STATUSQ_SOURCE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/src/StatusQ")

if (${STATUSQ_SHADOW_BUILD})
    set(STATUSQ_MODULE_IMPORT_PATH ":/")
else()
    set(STATUSQ_MODULE_IMPORT_PATH "${CMAKE_CURRENT_SOURCE_DIR}/src")
endif()

if (NOT PROJECT_IS_TOP_LEVEL)
    set(STATUSQ_MODULE_IMPORT_PATH "${STATUSQ_MODULE_IMPORT_PATH}" PARENT_SCOPE)
    set(STATUSQ_SHADOW_BUILD "${STATUSQ_SHADOW_BUILD}" PARENT_SCOPE)
endif ()

if (${STATUSQ_STATIC_LIB})
    set(LIB_TYPE STATIC)
else()
    set(LIB_TYPE SHARED)
endif ()

# When OFF, the application must bundle statusq.qrc and the asset qrcs itself
# (e.g. to run the QML through the Qt Quick Compiler, which only sees app resources).
option(STATUSQ_BUNDLE_QML "Embed StatusQ QML sources and assets into the library" ON)

if (${STATUSQ_SHADOW_BUILD})
    add_definitions(-DBUNDLE_QML_RESOURCES)
    set(STATUSQ_QRC_FILES "")

    if (${STATUSQ_BUNDLE_QML})
        add_definitions(-DBUNDLE_STATUSQ_QML)
        list(APPEND STATUSQ_QRC_FILES
            src/statusq.qrc
            src/assets/img/img.qrc
            src/assets/png/png.qrc)

        # Platform-specific PNG bundles
        if(ANDROID OR IOS)
            list(APPEND STATUSQ_QRC_FILES
                src/assets/png/png-mobile.qrc
            )
        else()
            list(APPEND STATUSQ_QRC_FILES
                src/assets/png/png-desktop.qrc
            )
        endif()
    endif()

    if (${STATUSQ_STATIC_LIB})
        # randlib would complain about the generated .o files. Generate cpp files instead.
        qt_add_resources(STATUSQ_QRC_COMPILED ${STATUSQ_QRC_FILES})
    else()
        qt_add_big_resources(STATUSQ_QRC_COMPILED ${STATUSQ_QRC_FILES})
    endif()
endif()

# static resources (fonts, ...)
list(APPEND STATUSQ_QRC_STATIC "src/assets/fonts/fonts.qrc")
if (ANDROID OR IOS)
    # qt_add_big_resources() not supported on iOS/Android
    qt_add_resources(STATUSQ_QRC_COMPILED ${STATUSQ_QRC_STATIC})
else()
    qt_add_big_resources(STATUSQ_QRC_COMPILED ${STATUSQ_QRC_STATIC})
endif()

add_library(StatusQ ${LIB_TYPE}
        ${STATUSQ_QRC_COMPILED}
        include/StatusQ/attachmentpreparer.h
        include/StatusQ/audioutils.h
        include/StatusQ/skeletontileitem.h
        include/StatusQ/rippleitem.h
        include/StatusQ/backgroundgraphicsrelease.h
        include/StatusQ/browserbackendcapabilities.h
        include/StatusQ/chatinputhighlighter.h
        include/StatusQ/clipboardutils.h
        include/StatusQ/incubationhints.h
        include/StatusQ/syncedframenotifier.h
        include/StatusQ/constantrole.h
        include/StatusQ/contextmenueventfilter.h
        include/StatusQ/delegatepool.h
        include/StatusQ/chattextformat.h
        include/StatusQ/chatsinglelinetextitem.h
        include/StatusQ/chattextappearance.h
        include/StatusQ/messageheaderappearance.h
        include/StatusQ/messageheaderdata.h
        include/StatusQ/messageheaderitem.h
        include/StatusQ/messageheaderservices.h
        include/StatusQ/chattextitem.h
        include/StatusQ/chattextsegment.h
        include/StatusQ/fastexpressionfilter.h
        include/StatusQ/fastexpressionrole.h
        include/StatusQ/fastexpressionsorter.h
        include/StatusQ/fonts.h
        include/StatusQ/formatteddoubleproperty.h
        include/StatusQ/genericvalidator.h
        include/StatusQ/httpstats.h
        include/StatusQ/imageencoderutils.h
        include/StatusQ/imagepreparation.h
        include/StatusQ/inputmethodeventfilter.h
        include/StatusQ/keychain.h
        include/StatusQ/securestorage.h
        include/StatusQ/markdownast.h
        include/StatusQ/markdownhtml.h
        include/StatusQ/markdownparser.h
        include/StatusQ/markdownutils.h
        include/StatusQ/mentiontextobject.h
        include/StatusQ/networkaccessfactory.h
        include/StatusQ/osnotification.h
        include/StatusQ/urlschemeevent.h
        include/StatusQ/NativeSwipeHandlerItem.h
        include/StatusQ/backkey.h
        include/StatusQ/NativeIndicatorItem.h
        include/StatusQ/NativePasteButtonItem.h
        include/StatusQ/localnetworkpermission.h
        include/StatusQ/networkchecker.h
        include/StatusQ/oneoffilter.h
        include/StatusQ/permissionutilsinternal.h
        include/StatusQ/rendersizedimage.h
        include/StatusQ/roundedanimatedimage.h
        include/StatusQ/roundedimagebase.h
        include/StatusQ/roundedrendersizedimage.h
        include/StatusQ/rowbinder.h
        include/StatusQ/rxvalidator.h
        include/StatusQ/shareutils.h
        include/StatusQ/spellchecker.h
        include/StatusQ/stablearraysorter.h
        include/StatusQ/statuscolors.h
        include/StatusQ/statusemojimodel.h
        include/StatusQ/stringutilsinternal.h
        include/StatusQ/systemutilsinternal.h
        include/StatusQ/textdocumentutilsinternal.h
        include/StatusQ/theme.h
        include/StatusQ/themepalette.h
        include/StatusQ/typesregistration.h
        include/StatusQ/undefinedfilter.h
        include/StatusQ/urlutils.h
        include/StatusQ/statuslayoutstate.h
        src/attachmentpreparer.cpp
        src/audioutils.cpp
        src/skeletontileitem.cpp
        src/rippleitem.cpp
        src/scenegraphanimation.cpp
        src/scenegraphanimation.h
        src/backgroundgraphicsrelease.cpp
        src/browserbackendcapabilities.cpp
        src/chatinputhighlighter.cpp
        src/spellchecker.cpp
        src/clipboardutils.cpp
        src/incubationhints.cpp
        src/syncedframenotifier.cpp
        src/constantrole.cpp
        src/delegatepool.cpp
        src/chatsinglelinetextitem.cpp
        src/chattextaccessibility.cpp
        src/chattextaccessibility.h
        src/roundedrectnode.cpp
        src/roundedrectnode.h
        src/chattextappearance.cpp
        src/messageheaderappearance.cpp
        src/messageheaderitem.cpp
        src/messageheaderservices.cpp
        src/messageheadertext.cpp
        src/messageheadertext.h
        src/messageheadertime.cpp
        src/messageheadertime.h
        src/chattextitem.cpp
        src/externc.cpp
        src/fastexpressionfilter.cpp
        src/fastexpressionrole.cpp
        src/fastexpressionsorter.cpp
        src/fonts.cpp
        src/formatteddoubleproperty.cpp
        src/genericvalidator.cpp
        src/httpstats.cpp
        src/imageencoderutils.cpp
        src/imagepreparation.cpp
        src/inputmethodeventfilter.cpp
        src/keychain.cpp
        src/securestorage.cpp
        src/osnotification.cpp
        src/urlschemeevent.cpp
        src/localnetworkpermission.cpp
        src/localnetworkpermission_backend.h
        src/markdownast.cpp
        src/markdownhtml.cpp
        src/markdownparser.cpp
        src/markdownutils.cpp
        src/mentiontextobject.cpp
        src/networkaccessfactory.cpp
        src/networkchecker.cpp
        src/oneoffilter.cpp
        src/permissionutilsinternal.cpp
        src/rendersizedimage.cpp
        src/roundedanimatedimage.cpp
        src/roundedimagebase.cpp
        src/roundedrendersizedimage.cpp
        src/rowbinder.cpp
        src/rxvalidator.cpp
        src/stablearraysorter.cpp
        src/statuscolors.cpp
        src/emojitable.h
        src/emojitable_data.cpp
        src/statusemojimodel.cpp
        src/stringutilsinternal.cpp
        src/systemutilsinternal.cpp
        src/textdocumentutilsinternal.cpp
        src/theme.cpp
        src/themepalette.cpp
        src/typesregistration.cpp
        src/undefinedfilter.cpp
        src/urlutils.cpp
        src/statuslayoutstate.cpp
        src/backkey.cpp
        src/ios_utils.h
        include/StatusQ/shareintake.h
        include/StatusQ/openedfileintake.h
        src/openedfileintake.cpp

        src/StatusQ/Controls/NativeSwipeHandlerItem.cpp
        src/StatusQ/Controls/NativeIndicatorItem.cpp
        src/StatusQ/Controls/NativePasteButtonItem.cpp

        # wallet
        src/wallet/managetokenscontroller.cpp
        src/wallet/managetokenscontroller.h
        src/wallet/managetokensmodel.cpp
        src/wallet/managetokensmodel.h
        src/wallet/tokendata.cpp
        src/wallet/tokendata.h

        # onboarding
        src/onboarding/enums.h

        # l10n
        src/l10n/languagemodel.h
        src/l10n/languagemodel.cpp
        src/l10n/languageservice.h
        src/l10n/languageservice.cpp
        )

target_compile_features(StatusQ PRIVATE cxx_std_17)
target_compile_definitions(StatusQ PRIVATE STATUSQ_TESTMODE=$<BOOL:${STATUSQ_TESTMODE}>)
target_link_libraries(${PROJECT_NAME} PRIVATE Qt6::GuiPrivate Qt6::QuickPrivate
        Qt6::QuickLayoutsPrivate)

if (${CMAKE_SYSTEM_NAME} MATCHES "Darwin")
    find_library(AppKit AppKit)
    find_library(Foundation Foundation)
    find_library(Security Security)
    find_library(LocalAuthentication LocalAuthentication)
    target_link_libraries(${PROJECT_NAME} PRIVATE ${AppKit} ${Foundation} ${Security} ${LocalAuthentication})
    find_library(WebKit WebKit)
    find_library(QuartzCore QuartzCore)
    find_library(UserNotifications UserNotifications)
    target_link_libraries(${PROJECT_NAME} PRIVATE ${AppKit} ${Foundation} ${Security} ${LocalAuthentication} ${WebKit} ${QuartzCore} ${UserNotifications})
    qt_import_plugins(${PROJECT_NAME} INCLUDE Qt6::QDarwinCameraPermissionPlugin)
    target_sources(StatusQ PRIVATE
        src/shareutils_other.cpp
        src/shareintake_other.cpp
        src/openedfileintake_other.cpp
        src/keychain_apple.mm
        src/securestorage_apple.mm
        src/osnotification_apple.mm
        src/accessibility_crash_filter.mm
        src/StatusQ/Controls/NativeSwipeHandlerItem_macos.mm
        src/StatusQ/Controls/NativeIndicatorItem_macos.mm
    )
elseif (${CMAKE_SYSTEM_NAME} MATCHES "iOS")
    find_library(UIKit UIKit)
    find_library(Foundation Foundation)
    find_library(Security Security)
    find_library(LocalAuthentication LocalAuthentication)
    target_link_libraries(${PROJECT_NAME} PRIVATE ${UIKit} ${Foundation} ${Security} ${LocalAuthentication})
    find_library(WebKit WebKit)
    find_library(UserNotifications UserNotifications)
    find_library(CoreMotion CoreMotion)
    find_library(PhotosUI PhotosUI)
    find_library(AVFoundation AVFoundation REQUIRED)
    target_link_libraries(${PROJECT_NAME} PRIVATE ${UIKit} ${Foundation} ${Security} ${LocalAuthentication} ${WebKit} ${UserNotifications} ${CoreMotion} ${PhotosUI} ${AVFoundation})
    target_sources(StatusQ PRIVATE
        src/ios_utils.mm
        src/shareutils_ios.mm
        src/shareintake_ios.mm
        src/openedfileintake_ios.mm
        src/keychain_apple.mm
        src/securestorage_apple.mm
        src/accessibility_crash_filter.mm
        src/StatusQ/Controls/NativeSwipeHandlerItem_ios.mm
        src/StatusQ/Controls/NativeIndicatorItem_ios.mm
        src/StatusQ/Controls/NativePasteButtonItem_ios.mm
        src/localnetworkpermission_ios.mm
        src/scene_key_window_ios.mm
        src/edge_swipe_back_ios.mm
        src/launch_cover_ios.mm
        src/launch_logo_animation_ios.mm
    )
    # Keep AudioUtils cross-platform while allowing native AVAudioSession setup on iOS.
    set_source_files_properties(src/audioutils.cpp PROPERTIES COMPILE_OPTIONS "-x;objective-c++")
elseif (${CMAKE_SYSTEM_NAME} MATCHES "Android")
    target_sources(StatusQ PRIVATE
        src/keychain_android.cpp
        src/securestorage_android.cpp
        src/safutils_android.cpp
        src/lifecycleutils_android.cpp
        src/StatusQ/Controls/NativeSwipeHandlerItem_android.cpp
        src/StatusQ/Controls/NativeIndicatorItem_android.cpp
        src/shareutils_android.cpp
        src/shareintake_other.cpp
        src/openedfileintake_android.cpp
    )
elseif (WIN32)
    target_sources(StatusQ PRIVATE
        src/shareutils_other.cpp
        src/shareintake_other.cpp
        src/openedfileintake_other.cpp
        src/keychain_other.cpp
        src/securestorage_windows.cpp
    )
elseif (${CMAKE_SYSTEM_NAME} MATCHES "Linux")
    find_package(PkgConfig REQUIRED)
    pkg_check_modules(LibSecret REQUIRED IMPORTED_TARGET libsecret-1)
    target_link_libraries(StatusQ PRIVATE PkgConfig::LibSecret)
    target_sources(StatusQ PRIVATE
        src/shareutils_other.cpp
        src/shareintake_other.cpp
        src/openedfileintake_other.cpp
        src/keychain_other.cpp
        src/securestorage_linux.cpp
    )
else ()
    target_sources(StatusQ PRIVATE
        src/shareutils_other.cpp
        src/shareintake_other.cpp
        src/openedfileintake_other.cpp
        src/keychain_other.cpp
        src/securestorage_other.cpp
    )
endif ()

# Shell_NotifyIcon (OSNotification Windows leg) requires shell32 and user32.
# SecureStorage requires crypt32 (DPAPI: CryptProtectData/CryptUnprotectData).
if(WIN32)
    target_link_libraries(StatusQ PRIVATE shell32 user32 crypt32)
endif()

if(CMAKE_SYSTEM_NAME MATCHES "Linux" AND NOT ANDROID)
    target_link_libraries(StatusQ PRIVATE Qt::DBus)
endif()

include(FetchContent)
set(FETCHCONTENT_TRY_FIND_PACKAGE_MODE NEVER)

# Keep Hunspell private and static, including in shared StatusQ builds.
function(statusq_add_hunspell)
    set(BUILD_SHARED_LIBS OFF)
    FetchContent_Declare(
        Hunspell
        GIT_REPOSITORY https://github.com/hunspell/hunspell.git
        GIT_TAG 5497ebc625955d64a8ecc23c25c81405a1f8a309
    )
    FetchContent_MakeAvailable(Hunspell)
endfunction()
statusq_add_hunspell()
target_link_libraries(StatusQ PRIVATE hunspell)

set(_dict_big "")
if (NOT (ANDROID OR IOS))
    set(_dict_big BIG_RESOURCES)
endif()
qt_add_resources(StatusQ "statusq_dictionaries"
    PREFIX "/StatusQ/dictionaries"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}/src/assets/dictionaries"
    ${_dict_big}
    FILES
        src/assets/dictionaries/bg_BG.aff
        src/assets/dictionaries/bg_BG.dic
        src/assets/dictionaries/bg_BG_README.txt
        src/assets/dictionaries/cs_CZ.aff
        src/assets/dictionaries/cs_CZ.dic
        src/assets/dictionaries/en_US.aff
        src/assets/dictionaries/en_US.dic
        src/assets/dictionaries/en_GB.aff
        src/assets/dictionaries/en_GB.dic
        src/assets/dictionaries/es_ES.aff
        src/assets/dictionaries/es_ES.dic
        src/assets/dictionaries/fr_FR.aff
        src/assets/dictionaries/fr_FR.dic
        src/assets/dictionaries/ko_KR.aff
        src/assets/dictionaries/ko_KR.dic
        src/assets/dictionaries/pl_PL.aff
        src/assets/dictionaries/pl_PL.dic
        src/assets/dictionaries/pl_PL_README.txt
        src/assets/dictionaries/ro_RO.aff
        src/assets/dictionaries/ro_RO.dic
        src/assets/dictionaries/ru_RU.aff
        src/assets/dictionaries/ru_RU.dic
        src/assets/dictionaries/ru_RU_README.txt
        src/assets/dictionaries/sr_Latn_RS.aff
        src/assets/dictionaries/sr_Latn_RS.dic
        src/assets/dictionaries/sr_RS.aff
        src/assets/dictionaries/sr_RS.dic
        src/assets/dictionaries/sr_RS_README.txt
        src/assets/dictionaries/uk_UA.aff
        src/assets/dictionaries/uk_UA.dic
        src/assets/dictionaries/HUNSPELL_COPYING.MPL
        src/assets/dictionaries/SOURCES
)

qt_add_shaders(StatusQ "statusq_shaders"
    # the batch renderer needs this variant of material vertex shaders
    BATCHABLE
    PREFIX "/StatusQ/shaders"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}/src/assets/shaders"
    FILES
        src/assets/shaders/edgefade.frag
        src/assets/shaders/ripple.frag
        src/assets/shaders/ripple.vert
        src/assets/shaders/roundedimage.frag
        src/assets/shaders/roundedrendersizedimage.frag
        src/assets/shaders/roundedrendersizedimage.vert
        src/assets/shaders/skeletontile.frag
        src/assets/shaders/skeletontile.vert
)
# The loading tile drawn where a mask texture is opaque
qt_add_shaders(StatusQ "statusq_shaders_skeletonmask"
    PREFIX "/StatusQ/shaders"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}/src/assets/shaders"
    DEFINES MASK
    FILES
        src/assets/shaders/skeletontile.frag
    OUTPUTS
        skeletontilemask.frag.qsb
)
# A rounded image's border alone, for when there is no image
qt_add_shaders(StatusQ "statusq_shaders_border"
    PREFIX "/StatusQ/shaders"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}/src/assets/shaders"
    DEFINES NO_TEXTURE
    FILES
        src/assets/shaders/roundedrendersizedimage.frag
    OUTPUTS
        roundedrendersizedimageborder.frag.qsb
)

if(IOS OR ANDROID OR CMAKE_SYSTEM_NAME MATCHES "Darwin")
    FetchContent_Declare(
      MobileWebView

      GIT_REPOSITORY https://github.com/status-im/mobilewebview.git
      GIT_TAG f9c6b692c3b1e65e503703389f39af5d88dfabc5
      SOURCE_SUBDIR mobilewebview
    )
    FetchContent_MakeAvailable(MobileWebView)

    if(TARGET MobileWebView)
        target_link_libraries(StatusQ PRIVATE MobileWebView)
        target_compile_definitions(StatusQ PRIVATE STATUSQ_HAS_MOBILEWEBVIEW=1)
        if(ANDROID AND DEFINED mobilewebview_SOURCE_DIR)
            file(WRITE "${CMAKE_BINARY_DIR}/mobilewebview_java_dir.txt"
                "${mobilewebview_SOURCE_DIR}/mobilewebview/android/src")
        endif()
        install(TARGETS MobileWebView
                RUNTIME DESTINATION StatusQ
                LIBRARY DESTINATION StatusQ
                ARCHIVE DESTINATION StatusQ
                )
    endif()
endif()

FetchContent_Declare(
  QtModelsToolkit

  GIT_REPOSITORY https://github.com/status-im/QtModelsToolkit.git
  GIT_TAG 914e1d04ff4850a839da94f54d95dbd580cbd290
)

FetchContent_MakeAvailable(QtModelsToolkit)

FetchContent_Declare(
  MobileUI

  GIT_REPOSITORY https://github.com/status-im/MobileUI.git
  GIT_TAG 50917eb9cde14cf96e61646cbed71f835ee72d1b
)
FetchContent_MakeAvailable(MobileUI)

target_link_libraries(StatusQ PRIVATE
        Qt::Core
        Qt::Qml
        Qt::Gui
        Qt::Quick
        Qt::QuickControls2
        Qt::WebChannel
        Qt::Svg
        Qt::Network
        Qt::Multimedia # audioutils (previously linked only transitively through SCodes)
        SortFilterProxyModel
        QtModelsToolkit
        MobileUI
        )

if(NOT (IOS OR ANDROID))
    find_package(Qt6 COMPONENTS WebEngineQuick QUIET)
    if(TARGET Qt::WebEngineQuick)
        target_sources(StatusQ PRIVATE
            include/StatusQ/browsercertdistrust.h
            include/StatusQ/browserlocalfilegrants.h
            include/StatusQ/browserprofileutils.h
            src/browsercertdistrust.cpp
            src/browserlocalfilegrants.cpp
            src/browserprofileutils.cpp
        )
        target_link_libraries(StatusQ PRIVATE Qt::WebEngineQuick)
        target_compile_definitions(StatusQ PRIVATE STATUSQ_HAS_QTWEBENGINE=1)
    endif()
endif()

if (CMAKE_BUILD_TYPE STREQUAL "Debug")
    target_link_libraries(StatusQ PRIVATE
            Qt::QuickTest
            )
endif()

target_include_directories(StatusQ PUBLIC include)

option(MONITORING "Build the QML monitoring/introspection tools" OFF)
set(MONITORING_QML_ENTRY_POINT "" CACHE STRING "QML file that starts the monitoring tool UI")
if(MONITORING)
    include(${CMAKE_CURRENT_SOURCE_DIR}/../MonitoringSources.cmake)
    target_sources(StatusQ PRIVATE ${MONITORING_SOURCES} ${MONITORING_HEADERS})
    target_include_directories(StatusQ PRIVATE ${MONITORING_INCLUDE_PATH})
    target_compile_definitions(StatusQ PRIVATE MONITORING
        MONITORING_QML_ENTRY_POINT="${MONITORING_QML_ENTRY_POINT}")
    find_package(Qt6 6.11 COMPONENTS QmlPrivate REQUIRED)
    target_link_libraries(StatusQ PRIVATE Qt::QmlPrivate)
endif()

install(TARGETS StatusQ
        RUNTIME DESTINATION StatusQ
        LIBRARY DESTINATION StatusQ
        )

# https://doc.qt.io/qtcreator/creator-qml-modules-with-plugins.html#importing-qml-modules
set(QML_IMPORT_PATH
        ${CMAKE_SOURCE_DIR}/src;${QML_IMPORT_PATH}
        CACHE STRING "")

### Add other subdirectories

if (${STATUSQ_BUILD_SANITY_CHECKER})
    add_subdirectory(sanity_checker)
endif ()

if (${STATUSQ_BUILD_TESTS})
    enable_testing()
    add_subdirectory(tests)
endif ()
