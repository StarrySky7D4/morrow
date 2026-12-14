# Project-level configuration.
cmake_minimum_required(VERSION 3.14)
project(morrow_studio LANGUAGES CXX)

# The name of the executable created for the application. Change this to change
# the on-disk name of your application.
set(BINARY_NAME "morrow_studio")

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(VERSION 3.14...3.25)

# Define build configuration option.
get_property(IS_MULTICONFIG GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
if(IS_MULTICONFIG)
  set(CMAKE_CONFIGURATION_TYPES "Debug;Profile;Release"
    CACHE STRING "" FORCE)
else()
  if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE "Debug" CACHE
      STRING "Flutter build mode" FORCE)
    set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
      "Debug" "Profile" "Release")
  endif()
endif()
# Define settings for the Profile build mode.
set(CMAKE_EXE_LINKER_FLAGS_PROFILE "${CMAKE_EXE_LINKER_FLAGS_RELEASE}")
set(CMAKE_SHARED_LINKER_FLAGS_PROFILE "${CMAKE_SHARED_LINKER_FLAGS_RELEASE}")
set(CMAKE_C_FLAGS_PROFILE "${CMAKE_C_FLAGS_RELEASE}")
set(CMAKE_CXX_FLAGS_PROFILE "${CMAKE_CXX_FLAGS_RELEASE}")

# Use Unicode for all projects.
add_definitions(-DUNICODE -D_UNICODE)

# Flutter plugins may compile multiple translation units into the same debug
# symbol database. Coordinate those writes on parallel MSVC builds.
if(MSVC)
  add_compile_options(/FS)
endif()

# Compilation settings that should be applied to most targets.
#
# Be cautious about adding new options here, as plugins use this function by
# default. In most cases, you should add new options to specific targets instead
# of modifying this function.
function(APPLY_STANDARD_SETTINGS TARGET)
  target_compile_features(${TARGET} PUBLIC cxx_std_17)
  target_compile_options(${TARGET} PRIVATE /W4 /WX /wd"4100")
  target_compile_options(${TARGET} PRIVATE /EHsc)
  target_compile_definitions(${TARGET} PRIVATE "_HAS_EXCEPTIONS=0")
  target_compile_definitions(${TARGET} PRIVATE "$<$<CONFIG:Debug>:_DEBUG>")
endfunction()

# Flutter library and tool build rules.
set(FLUTTER_MANAGED_DIR "${CMAKE_CURRENT_SOURCE_DIR}/flutter")
add_subdirectory(${FLUTTER_MANAGED_DIR})

# Application build; see runner/CMakeLists.txt.
add_subdirectory("runner")


# Set the Flutter bundle destination before plugin configuration can fail (for
# example while downloading media libraries). A retry no longer has CMake's
# INITIALIZED_TO_DEFAULT flag, so also recover that cached Windows default.
set(BUILD_BUNDLE_DIR "$<TARGET_FILE_DIR:${BINARY_NAME}>")
file(TO_CMAKE_PATH "$ENV{ProgramFiles}/${PROJECT_NAME}" MORROW_DEFAULT_INSTALL_DIR)
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT OR
   CMAKE_INSTALL_PREFIX STREQUAL MORROW_DEFAULT_INSTALL_DIR)
  set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH
    "Flutter application bundle destination" FORCE)
endif()

# Generated plugin build rules, which manage building the plugins and adding
# them to the application.
include(flutter/generated_plugins.cmake)


# The ordinary Windows build includes the workbench and independent theme.
add_custom_target(morrow_workbench_bundle
  COMMAND powershell.exe -NoProfile -ExecutionPolicy Bypass -File
    "${CMAKE_CURRENT_SOURCE_DIR}/../tool/build_workbench_bundle.ps1"
  WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/.."
  VERBATIM
)
add_dependencies(${BINARY_NAME} morrow_workbench_bundle)

# === Installation ===
# Support files are copied into place next to the executable, so that it can
# run in place. This is done instead of making a separate bundle (as on Linux)
# so that building and running from within Visual Studio will work.
# Make the "install" step default, as it's required to run.
set(CMAKE_VS_INCLUDE_INSTALL_TO_DEFAULT_BUILD 1)

set(INSTALL_BUNDLE_DATA_DIR "${CMAKE_INSTALL_PREFIX}/data")
set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}")

install(TARGETS ${BINARY_NAME} RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_ICU_DATA_FILE}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

if(PLUGIN_BUNDLED_LIBRARIES)
  install(FILES "${PLUGIN_BUNDLED_LIBRARIES}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endif()

install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/um_decrypt/native/windows/um_decrypt_ffi.dll"
  DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../packaging/licenses/um-MIT.txt"
  "${CMAKE_CURRENT_SOURCE_DIR}/../packaging/licenses/um-NOTICE.txt"
  DESTINATION "${CMAKE_INSTALL_PREFIX}/licenses" COMPONENT Runtime)

# Copy the native assets provided by the build.dart from all packages.
set(NATIVE_ASSETS_DIR "${PROJECT_BUILD_DIR}native_assets/windows/")
install(DIRECTORY "${NATIVE_ASSETS_DIR}"
   DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
   COMPONENT Runtime)

# Fully re-copy the assets directory on each build to avoid having stale files
# from a previous install.
set(FLUTTER_ASSET_DIR_NAME "flutter_assets")
install(CODE "
  set(MORROW_ASSET_SOURCE \"${PROJECT_BUILD_DIR}/${FLUTTER_ASSET_DIR_NAME}\")
  set(MORROW_BUNDLE_ROOT \"${CMAKE_INSTALL_PREFIX}\")
  set(MORROW_ASSET_DESTINATION \"${INSTALL_BUNDLE_DATA_DIR}/${FLUTTER_ASSET_DIR_NAME}\")
  include(\"${CMAKE_CURRENT_SOURCE_DIR}/cmake/install_flutter_assets.cmake\")
  " COMPONENT Runtime)

# Install the AOT library on non-Debug builds only.
install(FILES "${AOT_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  CONFIGURATIONS Profile;Release
  COMPONENT Runtime)

install(TARGETS morrow-document-page RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}" COMPONENT Runtime)
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../build/workbench-host/release/morrow-workbench-supervisor.exe"
  DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../build/workbench-host/release/morrow-workbench-host.exe"
  DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../build/workbench-host/release/morrow-migrate-library.exe"
  DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../build/workbench-host/bundle/workbench.morrowplugin"
  DESTINATION "${CMAKE_INSTALL_PREFIX}/plugins" COMPONENT Runtime)

install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../build/workbench-host/bundle/codex-assist.morrowplugin"
              "${CMAKE_CURRENT_SOURCE_DIR}/../build/workbench-host/bundle/http-forward.morrowplugin"
  DESTINATION "${CMAKE_INSTALL_PREFIX}/plugins" COMPONENT Runtime)

# Match the versioned file produced by build_mid_autumn_theme.ps1. Its own
# descriptor/artwork checks and immutable-package version check remain active.
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/../plugins/mid_autumn/theme.json" MORROW_THEME_DESCRIPTOR)
string(REGEX MATCH "\"version\"[ \t\r\n]*:[ \t\r\n]*\"([^\"]+)\"" MORROW_THEME_VERSION_FIELD
  "${MORROW_THEME_DESCRIPTOR}")
set(MORROW_THEME_VERSION "${CMAKE_MATCH_1}")
if(NOT MORROW_THEME_VERSION MATCHES "^[0-9]+\\.[0-9]+\\.[0-9]+$")
  message(FATAL_ERROR "Invalid Mid-Autumn theme package version")
endif()
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../build/mid-autumn-plugin/bundle/morrow-mid-autumn-${MORROW_THEME_VERSION}.morrowplugin"
  DESTINATION "${CMAKE_INSTALL_PREFIX}/plugins" COMPONENT Runtime)

# Match the versioned first-party layout and effect .morrowplugin files
# produced by tool/build_ui_plugins.ps1.
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/../plugins/layout_zen/layout.json" MORROW_LAYOUT_ZEN_DESCRIPTOR)
string(REGEX MATCH "\"version\"[ \t\r\n]*:[ \t\r\n]*\"([^\"]+)\"" MORROW_LAYOUT_ZEN_VERSION_FIELD
  "${MORROW_LAYOUT_ZEN_DESCRIPTOR}")
set(MORROW_LAYOUT_ZEN_VERSION "${CMAKE_MATCH_1}")
if(NOT MORROW_LAYOUT_ZEN_VERSION MATCHES "^[0-9]+\\.[0-9]+\\.[0-9]+$")
  message(FATAL_ERROR "Invalid Layout Zen plugin version")
endif()
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../build/ui-plugins/bundle/morrow-layout-zen-${MORROW_LAYOUT_ZEN_VERSION}.morrowplugin"
  DESTINATION "${CMAKE_INSTALL_PREFIX}/plugins" COMPONENT Runtime)

file(READ "${CMAKE_CURRENT_SOURCE_DIR}/../plugins/effect_eco_glass/effect.json" MORROW_EFFECT_ECO_DESCRIPTOR)
string(REGEX MATCH "\"version\"[ \t\r\n]*:[ \t\r\n]*\"([^\"]+)\"" MORROW_EFFECT_ECO_VERSION_FIELD
  "${MORROW_EFFECT_ECO_DESCRIPTOR}")
set(MORROW_EFFECT_ECO_VERSION "${CMAKE_MATCH_1}")
if(NOT MORROW_EFFECT_ECO_VERSION MATCHES "^[0-9]+\\.[0-9]+\\.[0-9]+$")
  message(FATAL_ERROR "Invalid Eco Glass effect plugin version")
endif()
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../build/ui-plugins/bundle/morrow-effect-eco-glass-${MORROW_EFFECT_ECO_VERSION}.morrowplugin"
  DESTINATION "${CMAKE_INSTALL_PREFIX}/plugins" COMPONENT Runtime)
