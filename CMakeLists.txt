cmake_minimum_required(VERSION 3.21)
set(WKNOTIFY_VERSION 0)
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION")
    file(STRINGS VERSION WKNOTIFY_VERSION LIMIT_COUNT 1)
endif()
project(wknotify VERSION ${WKNOTIFY_VERSION} LANGUAGES CXX)

find_package(Qt6 6.9 REQUIRED COMPONENTS Quick QuickControls2 WebEngineQuick Widgets Network)
qt_standard_project_setup(REQUIRES 6.9)

qt_add_executable(wknotify src/main.cpp src/Autostart.h)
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
    string(TIMESTAMP RELEASE_DATE "%Y-%m-%d" UTC)
    configure_file(data/io.github.wknotify.metainfo.xml.in io.github.wknotify.metainfo.xml @ONLY)
    install(FILES "${CMAKE_CURRENT_BINARY_DIR}/io.github.wknotify.metainfo.xml"
        DESTINATION ${CMAKE_INSTALL_DATADIR}/metainfo)
    install(FILES data/io.github.wknotify.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
    install(FILES src/wknotify.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps
        RENAME io.github.wknotify.svg)
endif()

include(CTest)
find_program(NODE_EXECUTABLE node)
if(BUILD_TESTING AND NODE_EXECUTABLE)
    add_test(NAME review-adapter COMMAND "${NODE_EXECUTABLE}" --test "${CMAKE_CURRENT_SOURCE_DIR}/tests/review.test.cjs")
endif()

if(BUILD_TESTING AND CMAKE_SYSTEM_NAME STREQUAL "Linux")
    qt_add_executable(autostart-test tests/autostart.cpp src/Autostart.h)
    target_include_directories(autostart-test PRIVATE src)
    target_link_libraries(autostart-test PRIVATE Qt6::Core Qt6::DBus)
    add_test(NAME autostart COMMAND autostart-test)
    set_tests_properties(autostart PROPERTIES SKIP_RETURN_CODE 77)
endif()
