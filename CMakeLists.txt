# SPDX-License-Identifier: GPL-3.0-or-later
cmake_minimum_required(VERSION 3.21)

project(caelestia-vpn-bench VERSION 0.1.0 LANGUAGES CXX)

include(GNUInstallDirs)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Network Sql)

add_executable(caelestia-vpn-benchd
    backend/daemon.cpp
    backend/engine.cpp
    backend/stats.cpp)
target_compile_definitions(caelestia-vpn-benchd PRIVATE PROJECT_VERSION="${PROJECT_VERSION}")
target_include_directories(caelestia-vpn-benchd PRIVATE backend)
target_link_libraries(caelestia-vpn-benchd PRIVATE Qt6::Core Qt6::Network Qt6::Sql)

add_executable(caelestia-vpn-benchctl cli/main.cpp)
target_compile_definitions(caelestia-vpn-benchctl PRIVATE PROJECT_VERSION="${PROJECT_VERSION}")
target_include_directories(caelestia-vpn-benchctl PRIVATE backend)
target_link_libraries(caelestia-vpn-benchctl PRIVATE Qt6::Core Qt6::Network)

install(TARGETS caelestia-vpn-benchd caelestia-vpn-benchctl DESTINATION ${CMAKE_INSTALL_BINDIR})

file(GLOB APP_QML CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/*.qml")
configure_file(Version.qml.in ${CMAKE_CURRENT_BINARY_DIR}/Version.qml @ONLY)
install(FILES ${APP_QML} ${CMAKE_CURRENT_BINARY_DIR}/Version.qml README.md LICENSE qmldir
    DESTINATION share/caelestia-vpn-bench)

install(FILES
    extern/caelestia-palette/qmldir
    extern/caelestia-palette/CaelestiaPalette.qml
    extern/caelestia-palette/PaletteMath.qml
    DESTINATION share/caelestia-vpn-bench/extern/caelestia-palette)

configure_file(bin/caelestia-vpn-bench.in ${CMAKE_CURRENT_BINARY_DIR}/caelestia-vpn-bench @ONLY)
install(PROGRAMS ${CMAKE_CURRENT_BINARY_DIR}/caelestia-vpn-bench DESTINATION ${CMAKE_INSTALL_BINDIR})

configure_file(data/caelestia-vpn-bench.desktop.in ${CMAKE_CURRENT_BINARY_DIR}/caelestia-vpn-bench.desktop @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/caelestia-vpn-bench.desktop DESTINATION share/applications)

install(FILES data/icons/hicolor/scalable/apps/caelestia-vpn-bench.svg
    DESTINATION share/icons/hicolor/scalable/apps)
