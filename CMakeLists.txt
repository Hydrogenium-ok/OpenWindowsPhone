cmake_minimum_required(VERSION 3.16)

project(owp-shell LANGUAGES C CXX)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS ON)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick Network Multimedia DBus)

# WebEngine is optional: the browser and maps use WebEngineQuick when the
# distribution provides it, otherwise the QML pages keep their fallback.
find_package(Qt6 QUIET COMPONENTS WebEngineQuick)

add_executable(owp-shell
    src/main.cpp
    src/SystemLauncher.cpp
    src/SystemLauncher.h
    src/core.c
    src/core.h
    src/owpfetch.c
    src/owpfetch.h
)

target_include_directories(owp-shell PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/src
)

# Runtime data directory (qml/, assets/). Defaults to the checkout, but can be
# overridden for packaged/standalone builds, e.g. -DOWP_SOURCE_DIR=/opt/owp.
set(OWP_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}" CACHE PATH "OWP runtime data directory")

target_compile_definitions(owp-shell PRIVATE
    OWP_SOURCE_DIR="${OWP_SOURCE_DIR}"
)

target_link_libraries(owp-shell PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::Network
    Qt6::Multimedia
    Qt6::DBus
)

# Standalone owpfetch binary (no Qt dependency).
add_executable(owpfetch
    src/owpfetch_main.c
    src/owpfetch.c
    src/owpfetch.h
)
target_include_directories(owpfetch PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/src
)

if(TARGET Qt6::WebEngineQuick)
    target_link_libraries(owp-shell PRIVATE Qt6::WebEngineQuick)
    target_compile_definitions(owp-shell PRIVATE OWP_HAVE_WEBENGINE=1)
    message(STATUS "OWP: QtWebEngineQuick found, native web views enabled")
else()
    message(STATUS "OWP: QtWebEngineQuick not found, web views use QML fallback")
endif()

# POSIX pseudo-terminal helpers (openpty/forkpty) live in libutil on Linux.
include(CheckLibraryExists)
check_library_exists(util openpty "" OWP_HAVE_LIBUTIL)
if(OWP_HAVE_LIBUTIL)
    target_link_libraries(owp-shell PRIVATE util)
endif()

include(GNUInstallDirs)
install(TARGETS owp-shell owpfetch RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(DIRECTORY qml assets DESTINATION ${CMAKE_INSTALL_DATADIR}/owp)
install(PROGRAMS session/owp-session DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES session/owp-wayland.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/wayland-sessions RENAME owp.desktop)
install(FILES session/owp-x11.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/xsessions RENAME owp.desktop)
