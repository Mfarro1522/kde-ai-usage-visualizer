# Unit tests for the JSON parsers of the HTTP-based providers.
#
# We compile a separate test executable that links against the same Qt
# modules as the plugin (Core + Network for QNetworkRequest in the base
# class, plus Test). We pull the provider .cpp files in directly rather
# than linking the plugin shared library, because the plugin registers
# QML types and would bring a main() conflict via the Q_PLUGIN_METADATA.

set(PARSER_TEST_SOURCES
    test_parsers.cpp
    ${CMAKE_SOURCE_DIR}/src/provider.cpp
    ${CMAKE_SOURCE_DIR}/src/httpprovider.cpp
    ${CMAKE_SOURCE_DIR}/src/zaiprovider.cpp
    ${CMAKE_SOURCE_DIR}/src/minimaxprovider.cpp
    ${CMAKE_SOURCE_DIR}/src/logging.cpp
    ${AIUSAGE_PLATFORM_SOURCES}
)

add_executable(test_parsers ${PARSER_TEST_SOURCES})
target_link_libraries(test_parsers PRIVATE
    ${AIUSAGE_PLATFORM_LIBS}
    Qt6::Core
    Qt6::Gui
    Qt6::Network
    Qt6::Test
)
target_include_directories(test_parsers PRIVATE ${CMAKE_SOURCE_DIR}/src)

# QSettings writes to the user home under the test runner's UID. In CI
# this is a throwaway HOME; locally it touches ~/.config/aiusage which
# is also where the plasmoid writes, so tests are read-only for the
# parsers themselves.
include(CTest)
add_test(NAME parser_tests COMMAND test_parsers)

# ── UI model tests (Phase 0) ──────────────────────────────────────────────
# Loads contents/ui/UsageUiModel.js into a QJSEngine and exercises the pure
# helpers (tightest, freshness, selection, severity, ...). These do NOT depend
# on the plugin's QML types, so we compile standalone against Qt6::Core + Test.
# The test executable reads the .js relative to CMAKE_SOURCE_DIR, which is the
# repo root, so contents/ui/UsageUiModel.js resolves correctly.
add_executable(test_uimodel test_uimodel.cpp)
target_link_libraries(test_uimodel PRIVATE
    Qt6::Core
    Qt6::Qml
    Qt6::Test
)
target_include_directories(test_uimodel PRIVATE ${CMAKE_SOURCE_DIR}/src)
add_test(NAME uimodel_tests COMMAND test_uimodel)
set_tests_properties(uimodel_tests PROPERTIES
    WORKING_DIRECTORY ${CMAKE_SOURCE_DIR})

# ── PTY session tests ─────────────────────────────────────────────────────
# Exercises PtySession: spawn a program, echo data, verify that the child is gone
# after close(). Each OS has its own test because the programs differ.
if(WIN32)
    add_executable(test_pty test_pty_windows.cpp ${AIUSAGE_PTY_SOURCES})
else()
    add_executable(test_pty test_pty.cpp ${AIUSAGE_PTY_SOURCES})
endif()
target_link_libraries(test_pty PRIVATE Qt6::Core Qt6::Test ${AIUSAGE_PTY_LIBS})
target_include_directories(test_pty PRIVATE ${CMAKE_SOURCE_DIR}/src)
add_test(NAME pty_tests COMMAND test_pty)

# ── SecureSettings regression ─────────────────────────────────────────────
# Linux: the credential file is 0600 / dir 0700 after a write.
# Windows: the values are DPAPI-encrypted on disk.
# Both isolate the settings location, so the developer's real file is not touched.
if(WIN32)
    add_executable(test_securesettings test_platform_windows.cpp ${AIUSAGE_PLATFORM_SOURCES})
else()
    add_executable(test_securesettings test_securesettings.cpp ${AIUSAGE_PLATFORM_SOURCES})
endif()
target_link_libraries(test_securesettings PRIVATE
    Qt6::Core Qt6::Network Qt6::Test ${AIUSAGE_PLATFORM_LIBS})
target_include_directories(test_securesettings PRIVATE ${CMAKE_SOURCE_DIR}/src)
add_test(NAME securesettings_tests COMMAND test_securesettings)

# ── QuoParsers unit tests (ARQ-08) ────────────────────────────────────────
# Pure-parser tests for Codex JSON-RPC, Antigravity quota/user-status and
# OpenCode subscription payloads. No provider/QProcess/QNetworkAccessManager.
add_executable(test_quoparsers
    test_quoparsers.cpp
    ${CMAKE_SOURCE_DIR}/src/quoparsers.cpp
    ${CMAKE_SOURCE_DIR}/src/provider.cpp
    ${CMAKE_SOURCE_DIR}/src/logging.cpp
    ${AIUSAGE_PLATFORM_SOURCES})
target_link_libraries(test_quoparsers PRIVATE
    ${AIUSAGE_PLATFORM_LIBS}
    Qt6::Core
    Qt6::Gui
    Qt6::Network
    Qt6::Test
)
target_include_directories(test_quoparsers PRIVATE ${CMAKE_SOURCE_DIR}/src)
add_test(NAME quoparsers_tests COMMAND test_quoparsers)

# ── In-app updates ────────────────────────────────────────────────────────
add_executable(test_updatemanager test_updatemanager.cpp
    ${CMAKE_SOURCE_DIR}/src/updatemanager.cpp
    ${CMAKE_SOURCE_DIR}/src/logging.cpp
    ${AIUSAGE_PLATFORM_SOURCES})
target_link_libraries(test_updatemanager PRIVATE
    ${AIUSAGE_PLATFORM_LIBS} Qt6::Core Qt6::Network Qt6::Test)
target_include_directories(test_updatemanager PRIVATE ${CMAKE_SOURCE_DIR}/src)
target_compile_definitions(test_updatemanager PRIVATE AIUSAGE_VERSION_STRING="1.9.0")
add_test(NAME updatemanager_tests COMMAND test_updatemanager)

# ── Windows shim coverage ─────────────────────────────────────────────────
# Runs on every OS on purpose: it fails when shared QML uses a Kirigami/Plasma
# type, property or icon that windows/shim or windows/icons does not provide, so
# a change made on Linux cannot silently break Windows.
add_executable(test_shim test_shim.cpp)
target_link_libraries(test_shim PRIVATE Qt6::Core Qt6::Test)
target_compile_definitions(test_shim PRIVATE AIUSAGE_SOURCE_DIR="${CMAKE_SOURCE_DIR}")
add_test(NAME shim_tests COMMAND test_shim)

# ── Windows app smoke test ────────────────────────────────────────────────
if(WIN32)
    add_executable(test_windows_app test_windows_app.cpp)
    target_link_libraries(test_windows_app PRIVATE aiusage_windows Qt6::Test)
    # Next to the app, so provider logos resolve like in production.
    set_target_properties(test_windows_app PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY ${AIUSAGE_APP_DIR})
    add_test(NAME windows_app_tests COMMAND test_windows_app)
endif()

# QtTest prints nothing on Windows when stdout is not a console, which would hide
# why a test failed.
if(WIN32)
    get_property(_all_tests DIRECTORY PROPERTY TESTS)
    set_tests_properties(${_all_tests} PROPERTIES ENVIRONMENT "QT_FORCE_STDERR_LOGGING=1")
endif()
