cmake_minimum_required(VERSION 3.20)
project(FilesMediaThumbnail LANGUAGES CXX)
set(CMAKE_AUTOMOC ON)
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/plugins")
set(CMAKE_CXX_STANDARD 17)
# kcoreaddons_add_plugin() builds a static library unless this is ON; the
# thumbnailer must be a loadable module.
option(BUILD_SHARED_LIBS "Build plugins as shared modules" ON)
find_package(Qt6 REQUIRED COMPONENTS Core Gui)
find_package(KF6CoreAddons REQUIRED)
find_package(KF6KIO REQUIRED)
kcoreaddons_add_plugin(filesmediathumbnail SOURCES filesmedia.cpp INSTALL_NAMESPACE "kf6/thumbcreator")
target_link_libraries(filesmediathumbnail PRIVATE KF6::KIOGui KF6::CoreAddons Qt6::Gui)

set_target_properties(filesmediathumbnail PROPERTIES PREFIX "")

find_package(Qt6 REQUIRED COMPONENTS Widgets)
add_executable(preview-check check.cpp)
target_link_libraries(preview-check PRIVATE KF6::KIOGui KF6::CoreAddons Qt6::Widgets)
