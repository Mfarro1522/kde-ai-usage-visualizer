cmake_minimum_required(VERSION 3.21)

# PlanFuel — Plasma 6 plasmoid for AI coding-plan remaining quota
project(planfuel VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickWidgets Svg)

# Plasma 6 packages — CachyOS/Arch puts the config at /usr/lib/cmake/Plasma/
# but no KF6-prefixed name. Use CONFIG mode to load it directly.
find_package(Plasma CONFIG REQUIRED)
find_package(PlasmaQuick CONFIG REQUIRED)
find_package(KF6I18n CONFIG REQUIRED)
find_package(KF6CoreAddons CONFIG REQUIRED)
find_package(KF6Config CONFIG REQUIRED)

include(KDEInstallDirs)
include(KDECompilerSettings NO_POLICY_SCOPE)
include(KDECMakeSettings)

# C++ providers + QML plugin
add_subdirectory(src)

# Install plasmoid metadata + QML + assets
install(FILES package/metadata.json
        DESTINATION ${KDE_INSTALL_DATADIR}/plasma/plasmoids/org.kde.cuotas)

install(DIRECTORY contents/
        DESTINATION ${KDE_INSTALL_DATADIR}/plasma/plasmoids/org.kde.cuotas/contents
        PATTERN "*.qmlc" EXCLUDE
        PATTERN "*.jsc" EXCLUDE)

install(DIRECTORY resources/
        DESTINATION ${KDE_INSTALL_DATADIR}/plasma/plasmoids/org.kde.cuotas/resources)