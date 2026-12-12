cmake_minimum_required(VERSION 3.21)
project(wknotify VERSION 0.1.0 LANGUAGES CXX)

find_package(Qt6 6.9 REQUIRED COMPONENTS Quick QuickControls2 WebEngineQuick Widgets Network)
qt_standard_project_setup(REQUIRES 6.9)

qt_add_executable(wknotify src/main.cpp)
target_compile_features(wknotify PRIVATE cxx_std_17)
target_link_libraries(wknotify PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::WebEngineQuick Qt6::Widgets Qt6::Network)

if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
    find_package(Qt6 REQUIRED COMPONENTS DBus)
    find_package(LayerShellQt 6.6 REQUIRED)
    find_package(PkgConfig REQUIRED)
    pkg_check_modules(Wayland REQUIRED IMPORTED_TARGET wayland-client)
    target_link_libraries(wknotify PRIVATE Qt6::DBus LayerShellQt::Interface PkgConfig::Wayland)
endif()

qt_add_resources(wknotify "ui" PREFIX "/" FILES
    src/Main.qml src/ReviewCard.qml src/review.js src/wknotify.svg)

include(GNUInstallDirs)
install(TARGETS wknotify RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
    install(FILES data/io.github.wknotify.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
    install(FILES src/wknotify.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps
        RENAME io.github.wknotify.svg)
endif()

include(CTest)
find_program(NODE_EXECUTABLE node)
if(BUILD_TESTING AND NODE_EXECUTABLE)
    add_test(NAME review-adapter COMMAND "${NODE_EXECUTABLE}" --test "${CMAKE_CURRENT_SOURCE_DIR}/tests/review.test.cjs")
endif()
