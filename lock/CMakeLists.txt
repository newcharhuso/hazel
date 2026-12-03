# Builds the lock screen's QML plugin (Pond.System) from the headers ported from pond-interface.
cmake_minimum_required(VERSION 3.21)
project(hazel-lock LANGUAGES CXX)

find_package(Qt6 6.12 REQUIRED COMPONENTS Gui Qml DBus)
find_package(KF6NetworkManagerQt REQUIRED)
qt_standard_project_setup(REQUIRES 6.7)

set(SYSTEM lockscreen/frontend/system)
qt_add_qml_module(pond_system
    URI Pond.System
    VERSION 1.0
    OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/Pond/System"
    SOURCES ${SYSTEM}/NetworkStatus.h ${SYSTEM}/Logind.h ${SYSTEM}/CapsLock.h ${SYSTEM}/Battery.h
)
target_include_directories(pond_system PRIVATE ${SYSTEM})
target_link_libraries(pond_system PRIVATE KF6::NetworkManagerQt Qt6::DBus Qt6::Gui wayland-client)
set_target_properties(pond_systemplugin PROPERTIES INSTALL_RPATH "$ORIGIN")

# Put the built module where the service's QML_IMPORT_PATH looks for it: cmake --install <build dir>
# The libraries only through install(TARGETS): copied as files they would keep pointing into the build
# folder, and the plugin would stop loading once that is gone.
install(DIRECTORY "${CMAKE_BINARY_DIR}/Pond/System/" DESTINATION "${CMAKE_SOURCE_DIR}/qml/Pond/System" PATTERN "*.so" EXCLUDE)
install(TARGETS pond_system pond_systemplugin LIBRARY DESTINATION "${CMAKE_SOURCE_DIR}/qml/Pond/System")
