# C++ providers + QML plugin for `import io.github.mfarro1522.aiusage`
# Pure Qt — no Plasma C++ linkage required (works on any Plasma 6 + Qt 6.5 host).
add_library(aiusage_qmlplugin SHARED
    provider.cpp
    httpprovider.cpp
    zaiprovider.cpp
    minimaxprovider.cpp
    codexprovider.cpp
    claudeprovider.cpp
    antigravityprovider.cpp
    opencodeprovider.cpp
    ptysession.cpp
    providerregistry.cpp
    quoparsers.cpp
    logging.cpp
    plugin.cpp
)

target_link_libraries(aiusage_qmlplugin PUBLIC
    Qt6::Core
    Qt6::Gui
    Qt6::Network
    Qt6::Qml
    Qt6::Svg
)

# Single source of truth for the version string reported by the Codex client
# (and any other in-binary version reference). ARQ-06: clientInfo used to ship
# a hardcoded "planfuel v0.3.0" while the package was already on 0.4.0.
target_compile_definitions(aiusage_qmlplugin PRIVATE
    AIUSAGE_VERSION_STRING="${PROJECT_VERSION}")

# openpty / login_tty
if(UNIX AND NOT APPLE)
    find_library(UTIL_LIB util)
    if(UTIL_LIB)
        target_link_libraries(aiusage_qmlplugin PUBLIC ${UTIL_LIB})
    endif()
endif()

target_include_directories(aiusage_qmlplugin PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}
)

install(TARGETS aiusage_qmlplugin DESTINATION ${AIUSAGE_QML_INSTALL_DIR})
install(FILES qmldir DESTINATION ${AIUSAGE_QML_INSTALL_DIR})
