# SPDX-License-Identifier: GPL-3.0-or-later
cmake_minimum_required(VERSION 3.21)

project(caelestia-vpn-bench VERSION 0.5.1 LANGUAGES CXX)

include(GNUInstallDirs)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Network Sql)

# The installed Qt rewrite lives next to the original Python app without
# touching its files, so its installed binaries and paths keep the -2 suffix.
add_executable(caelestia-vpn-bench-2d
    backend/daemon.cpp
    backend/engine.cpp
    backend/stats.cpp)
target_compile_definitions(caelestia-vpn-bench-2d PRIVATE PROJECT_VERSION="${PROJECT_VERSION}")
target_include_directories(caelestia-vpn-bench-2d PRIVATE backend)
target_link_libraries(caelestia-vpn-bench-2d PRIVATE Qt6::Core Qt6::Network Qt6::Sql)

add_executable(caelestia-vpn-bench-2ctl cli/main.cpp)
target_compile_definitions(caelestia-vpn-bench-2ctl PRIVATE PROJECT_VERSION="${PROJECT_VERSION}")
target_include_directories(caelestia-vpn-bench-2ctl PRIVATE backend)
target_link_libraries(caelestia-vpn-bench-2ctl PRIVATE Qt6::Core Qt6::Network)

install(TARGETS caelestia-vpn-bench-2d caelestia-vpn-bench-2ctl DESTINATION ${CMAKE_INSTALL_BINDIR})

file(GLOB APP_QML CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/*.qml")
configure_file(Version.qml.in ${CMAKE_CURRENT_BINARY_DIR}/Version.qml @ONLY)
install(FILES ${APP_QML} ${CMAKE_CURRENT_BINARY_DIR}/Version.qml README.md LICENSE qmldir i18n_ru_en.js GaugeMath.js
    DESTINATION share/caelestia-vpn-bench-2)

install(FILES compat/Caelestia/Images/qmldir compat/Caelestia/Images/ImageAnalyser.qml
    DESTINATION share/caelestia-vpn-bench-2/compat/Caelestia/Images)

install(FILES
    extern/caelestia-palette/qmldir
    extern/caelestia-palette/CaelestiaPalette.qml
    extern/caelestia-palette/PaletteMath.qml
    DESTINATION share/caelestia-vpn-bench-2/extern/caelestia-palette)

configure_file(bin/caelestia-vpn-bench.in ${CMAKE_CURRENT_BINARY_DIR}/caelestia-vpn-bench-2 @ONLY)
install(PROGRAMS ${CMAKE_CURRENT_BINARY_DIR}/caelestia-vpn-bench-2 DESTINATION ${CMAKE_INSTALL_BINDIR})

configure_file(data/caelestia-vpn-bench.desktop.in ${CMAKE_CURRENT_BINARY_DIR}/caelestia-vpn-bench-2.desktop @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/caelestia-vpn-bench-2.desktop DESTINATION share/applications)

install(FILES data/icons/hicolor/scalable/apps/caelestia-vpn-bench.svg
    DESTINATION share/icons/hicolor/scalable/apps RENAME caelestia-vpn-bench-2.svg)
