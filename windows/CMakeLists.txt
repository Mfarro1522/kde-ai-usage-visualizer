# Windows tray application. Only added on WIN32 (see the root CMakeLists.txt).

find_package(Qt6 6.5 REQUIRED COMPONENTS Widgets QuickControls2)

enable_language(RC)

set(AIUSAGE_APP_DIR ${CMAKE_BINARY_DIR}/app)
set(AIUSAGE_APP_DIR ${AIUSAGE_APP_DIR} PARENT_SCOPE)

# Everything except main(), so that tests/test_windows_app.cpp can link it.
add_library(aiusage_windows STATIC
    ${AIUSAGE_BACKEND_SOURCES}
    src/app.cpp
    src/autostart.cpp
    src/catalog.cpp
    src/shell.cpp
    src/theme.cpp
    src/trayicon.cpp
    src/widgetconfig.cpp
)
target_include_directories(aiusage_windows PUBLIC ${CMAKE_SOURCE_DIR}/src src)
target_compile_definitions(aiusage_windows
    PUBLIC AIUSAGE_VERSION_STRING="${PROJECT_VERSION}"
    PRIVATE UNICODE _UNICODE)
target_link_libraries(aiusage_windows PUBLIC
    Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Svg Qt6::Widgets
    ${AIUSAGE_PLATFORM_LIBS} dwmapi)

# QML, icons and translations travel inside the executable, with the same
# relative paths as in the repository.
file(GLOB_RECURSE AIUSAGE_QRC CONFIGURE_DEPENDS RELATIVE ${CMAKE_SOURCE_DIR}
    ${CMAKE_SOURCE_DIR}/contents/ui/*.qml
    ${CMAKE_SOURCE_DIR}/contents/ui/*.js
    ${CMAKE_SOURCE_DIR}/po/*.po
    ${CMAKE_SOURCE_DIR}/windows/icons/*
    ${CMAKE_SOURCE_DIR}/windows/qml/*.qml
    ${CMAKE_SOURCE_DIR}/windows/shim/*
    ${CMAKE_SOURCE_DIR}/windows/style/*)
# The Plasma root needs PlasmoidItem and is never loaded here.
list(REMOVE_ITEM AIUSAGE_QRC contents/ui/main.qml)
list(APPEND AIUSAGE_QRC contents/config/main.xml windows/src/aiusage.ico)
list(TRANSFORM AIUSAGE_QRC PREPEND ${CMAKE_SOURCE_DIR}/)

function(aiusage_embed_resources target)
    qt_add_resources(${target} aiusage_qml PREFIX "/" BASE ${CMAKE_SOURCE_DIR}
                     FILES ${AIUSAGE_QRC})
endfunction()
aiusage_embed_resources(aiusage_windows)

configure_file(src/app.rc.in app.rc @ONLY)
add_executable(aiusage_app WIN32 src/main.cpp ${CMAKE_CURRENT_BINARY_DIR}/app.rc)
target_link_libraries(aiusage_app PRIVATE aiusage_windows)
set_target_properties(aiusage_app PROPERTIES
    OUTPUT_NAME kde-ai-usage-visualizer
    RUNTIME_OUTPUT_DIRECTORY ${AIUSAGE_APP_DIR})

# Provider logos are looked up on disk, in resources/ next to the executable
# (Provider::brandIconPathForTheme).
add_custom_command(TARGET aiusage_app POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_directory
            ${CMAKE_SOURCE_DIR}/resources ${AIUSAGE_APP_DIR}/resources
    COMMAND ${CMAKE_COMMAND} -E rm -rf ${AIUSAGE_APP_DIR}/resources/icons)
