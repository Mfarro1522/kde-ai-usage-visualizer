cmake_minimum_required(VERSION 3.21)

# KDE AI Usage Visualizer — Plasma 6 plasmoid for AI coding-plan quotas
project(kde-ai-usage-visualizer VERSION 0.5.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

# ── Qt (required on every distro) ──────────────────────────────────────────
find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Network Qml Quick Svg)
# Qt6::Test is optional — tests are skipped silently if unavailable.
find_package(Qt6Test QUIET)

include(cmake/AiusageSources.cmake)

# ── Windows: tray application ──────────────────────────────────────────────
# Same backend (src/) and same QML components (contents/ui), different host.
# Nothing below this block runs on Windows, and nothing in windows/ is built on
# Linux. See AGENTS.md.
if(WIN32)
    add_subdirectory(windows)
    if(Qt6Test_FOUND)
        enable_testing()
        add_subdirectory(tests)
    endif()
    return()
endif()

# ── ECM / KDE install dirs (optional; fall back to XDG-ish paths) ──────────
find_package(ECM QUIET NO_MODULE)
if(ECM_FOUND)
    set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
    include(KDEInstallDirs)
    include(KDECMakeSettings OPTIONAL)
    include(ECMPoQmTools OPTIONAL RESULT_VARIABLE _ecm_poqm)
    # Compile and install the Spanish catalog. ECMPoQmTools was included but
    # never invoked (ARQ-05): the .po existed yet no .qm reached the install
    # tree, so every C++/QML string showed in English regardless of LANGUAGE.
    if(COMMAND ecm_install_po_files_as_qm)
        ecm_install_po_files_as_qm(po)
    endif()
endif()

# Plasma C++ libs are NOT required — this is a QML applet + pure Qt network plugin.
# We only install into Plasma's plasmoid directory layout.
if(NOT DEFINED KDE_INSTALL_DATADIR OR KDE_INSTALL_DATADIR STREQUAL "")
    set(KDE_INSTALL_DATADIR "share")
endif()

# QML module install dir — portable across Arch / Fedora / Debian / openSUSE.
# Prefer Qt6's real import root (…/qt6/qml). KDE_INSTALL_QMLDIR is often
# wrong for user prefixes (e.g. "lib/qml") so it is only a weak hint.
function(aiusage_resolve_qmldir out_var)
    # 1) Explicit override. AIUSAGE_QMLDIR is the current name; PLANFUEL_QMLDIR
    #    is accepted as a legacy alias for backwards compatibility (ARQ-06).
    if(DEFINED AIUSAGE_QMLDIR AND NOT AIUSAGE_QMLDIR STREQUAL "")
        set(${out_var} "${AIUSAGE_QMLDIR}" PARENT_SCOPE)
        return()
    endif()
    if(DEFINED PLANFUEL_QMLDIR AND NOT PLANFUEL_QMLDIR STREQUAL "")
        set(${out_var} "${PLANFUEL_QMLDIR}" PARENT_SCOPE)
        return()
    endif()

    # 2) qtpaths → system Qt QML root, then rewrite to relative under prefix
    find_program(QTPATHS NAMES qtpaths6 qtpaths)
    if(QTPATHS)
        execute_process(
            COMMAND ${QTPATHS} --query QT_INSTALL_QML
            OUTPUT_VARIABLE _qt_qml
            OUTPUT_STRIP_TRAILING_WHITESPACE
            ERROR_QUIET
        )
        if(_qt_qml)
            # e.g. /usr/lib/qt6/qml → lib/qt6/qml (works for any prefix)
            if(_qt_qml MATCHES "/lib64/qt6/qml")
                set(${out_var} "lib64/qt6/qml" PARENT_SCOPE)
                return()
            elseif(_qt_qml MATCHES "/lib/qt6/qml")
                set(${out_var} "lib/qt6/qml" PARENT_SCOPE)
                return()
            elseif(_qt_qml MATCHES "/lib/qml")
                # Some distros still use lib/qml for Qt6
                set(${out_var} "lib/qml" PARENT_SCOPE)
                return()
            endif()
        endif()
    endif()

    # 3) Qt6 CMake package
    if(DEFINED QT6_INSTALL_QML AND NOT QT6_INSTALL_QML STREQUAL "")
        if(IS_ABSOLUTE "${QT6_INSTALL_QML}")
            if(QT6_INSTALL_QML MATCHES "/lib64/qt6/qml")
                set(${out_var} "lib64/qt6/qml" PARENT_SCOPE)
            elseif(QT6_INSTALL_QML MATCHES "/lib/qt6/qml")
                set(${out_var} "lib/qt6/qml" PARENT_SCOPE)
            else()
                set(${out_var} "${QT6_INSTALL_QML}" PARENT_SCOPE)
            endif()
        else()
            set(${out_var} "${QT6_INSTALL_QML}" PARENT_SCOPE)
        endif()
        return()
    endif()

    # 4) Weak KDE hint only if it already looks like a Qt6 path
    if(DEFINED KDE_INSTALL_QMLDIR AND KDE_INSTALL_QMLDIR MATCHES "qt6")
        set(${out_var} "${KDE_INSTALL_QMLDIR}" PARENT_SCOPE)
        return()
    endif()

    # 5) Fallbacks
    if(EXISTS "/usr/lib64/qt6/qml" OR EXISTS "${CMAKE_INSTALL_PREFIX}/lib64/qt6/qml")
        set(${out_var} "lib64/qt6/qml" PARENT_SCOPE)
    else()
        set(${out_var} "lib/qt6/qml" PARENT_SCOPE)
    endif()
endfunction()

aiusage_resolve_qmldir(AIUSAGE_QML_BASE)
set(AIUSAGE_QML_INSTALL_DIR "${AIUSAGE_QML_BASE}/io/github/mfarro1522/aiusage")
message(STATUS "aiusage QML module install dir: ${AIUSAGE_QML_INSTALL_DIR}")

add_subdirectory(src)

set(PLASMOID_ID io.github.mfarro1522.aiusage)
set(PLASMOID_DIR ${KDE_INSTALL_DATADIR}/plasma/plasmoids/${PLASMOID_ID})

install(FILES package/metadata.json DESTINATION ${PLASMOID_DIR})
# AppStream metainfo — fall back to ${KDE_INSTALL_DATADIR}/metainfo if ECM
# didn't define the dir (portable across distros without ECM).
if(NOT DEFINED KDE_INSTALL_METAINFODIR OR KDE_INSTALL_METAINFODIR STREQUAL "")
    set(KDE_INSTALL_METAINFODIR "${KDE_INSTALL_DATADIR}/metainfo")
endif()
install(FILES package/io.github.mfarro1522.aiusage.metainfo.xml
        DESTINATION ${KDE_INSTALL_METAINFODIR})
install(DIRECTORY contents/
        DESTINATION ${PLASMOID_DIR}/contents
        PATTERN "*.qmlc" EXCLUDE
        PATTERN "*.jsc" EXCLUDE)
install(DIRECTORY resources/
        DESTINATION ${PLASMOID_DIR}/resources
        PATTERN "icons" EXCLUDE)
# App icon (hicolor) — fall back to ${KDE_INSTALL_DATADIR}/icons.
if(NOT DEFINED KDE_INSTALL_ICONDIR OR KDE_INSTALL_ICONDIR STREQUAL "")
    set(KDE_INSTALL_ICONDIR "${KDE_INSTALL_DATADIR}/icons")
endif()
install(DIRECTORY resources/icons/hicolor/
        DESTINATION ${KDE_INSTALL_ICONDIR}/hicolor)

# ── Tests (optional — skipped if Qt6Test is unavailable) ───────────────────
if(Qt6Test_FOUND)
    message(STATUS "Qt6Test found — enabling parser unit tests")
    enable_testing()
    add_subdirectory(tests)
else()
    message(STATUS "Qt6Test not found — skipping unit tests")
endif()
