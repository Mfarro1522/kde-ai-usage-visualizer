# C++ providers + QML plugin — built as a shared library that is loaded by
# plasmoidloader via the QML import `import org.kde.cuotas`.
add_library(kde_cuotas_qmlplugin SHARED
    provider.cpp
    httpprovider.cpp
    zaiprovider.cpp
    minimaxprovider.cpp
    providerregistry.cpp
    plugin.cpp
)

target_link_libraries(kde_cuotas_qmlplugin PUBLIC
    Qt6::Core
    Qt6::Gui
    Qt6::Network
    Qt6::Qml
    Qt6::Svg
    KF6I18n
    Plasma
    PlasmaQuick
)

target_include_directories(kde_cuotas_qmlplugin PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}
)

# Standard Qt6 QML import path: lib/qt6/qml/org/kde/cuotas/
# (KDE_INSTALL_QMLDIR is empty on some Arch/CachyOS ECM setups)
set(CUOTAS_QML_INSTALL_DIR "lib/qt6/qml/org/kde/cuotas")
install(TARGETS kde_cuotas_qmlplugin DESTINATION ${CUOTAS_QML_INSTALL_DIR})
install(FILES qmldir DESTINATION ${CUOTAS_QML_INSTALL_DIR})