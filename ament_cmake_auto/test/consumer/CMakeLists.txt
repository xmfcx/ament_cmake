cmake_minimum_required(VERSION 3.12)
project(auto_consumer C)

if(DEFINED test_install_prefix)
  set(CMAKE_INSTALL_PREFIX "${test_install_prefix}")
endif()

# The fixture installs outside the toolchain's search roots.
find_package(auto_producer REQUIRED CONFIG
  PATHS "${CMAKE_INSTALL_PREFIX}" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)

# Keep the toolchain's staging prefix until find_package() has loaded dependencies.
if(DEFINED test_install_prefix)
  set(CMAKE_STAGING_PREFIX "${test_install_prefix}")
endif()

# ament_auto_package() exports libraries both by name and as targets.
# An object library has no library file and the custom mode exports by hand.
if(NOT mode MATCHES "^(objects|custom)$" AND
    (NOT auto_producer_LIBRARIES OR NOT auto_producer_TARGETS))
  message(FATAL_ERROR "Expected libraries '${auto_producer_LIBRARIES}' "
    "and targets '${auto_producer_TARGETS}'")
endif()

if(mode STREQUAL "module")
  file(GLOB plugin "${CMAKE_INSTALL_PREFIX}/lib/*plugin*")
  if(NOT plugin OR TARGET auto_producer::plugin)
    message(FATAL_ERROR "Expected an installed plugin without an imported target")
  endif()
endif()

if(mode STREQUAL "relocated")
  # No CMake file may refer to the prefix it was installed into. The shell
  # setup scripts of ament_cmake_core keep it as a default and are not
  # read by find_package().
  file(GLOB_RECURSE installed_files "${CMAKE_INSTALL_PREFIX}/share/auto_producer/cmake/*")
  if(NOT installed_files)
    message(FATAL_ERROR "No installed files found")
  endif()
  foreach(installed_file IN LISTS installed_files)
    file(STRINGS "${installed_file}" stale_paths REGEX "relocation_staging")
    if(stale_paths)
      message(FATAL_ERROR "${installed_file} refers to the staging prefix: ${stale_paths}")
    endif()
  endforeach()
endif()

if(mode MATCHES "^(migration|relocated)$")
  # the old-style variables keep working next to the targets
  add_executable(legacy_consumer main.c)
  target_include_directories(legacy_consumer PRIVATE ${auto_producer_INCLUDE_DIRS})
  target_link_libraries(legacy_consumer ${auto_producer_LIBRARIES})
  install(TARGETS legacy_consumer DESTINATION bin)
endif()

if(mode MATCHES "^(default|relocated|namespace)$")
  if(NOT EXISTS "${CMAKE_INSTALL_PREFIX}/lib/auto_producer/tool${CMAKE_EXECUTABLE_SUFFIX}" OR
      TARGET auto_producer::tool OR TARGET vendor::tool)
    message(FATAL_ERROR "Expected an installed tool without an imported target")
  endif()
endif()

add_executable(consumer main.c)
if(NOT mode STREQUAL "default")
  if(mode STREQUAL "namespace")
    set(expected_targets "vendor::extra;vendor::headers;vendor::answer")
    target_link_libraries(consumer vendor::extra vendor::answer)
  else()
    set(expected_targets "auto_producer::headers;auto_producer::answer")
    if(mode STREQUAL "relocated")
      # like ament_auto_depend_on_packages(), which links every target
      target_link_libraries(consumer ${auto_producer_TARGETS})
    else()
      target_link_libraries(consumer auto_producer::answer)
    endif()
  endif()
  if(NOT auto_producer_TARGETS STREQUAL expected_targets)
    message(FATAL_ERROR "Unexpected imported targets: ${auto_producer_TARGETS}")
  endif()
  target_compile_definitions(consumer PRIVATE EXPECT_HEADERS)
else()
  # link through the old-style variables only
  target_include_directories(consumer PRIVATE ${auto_producer_INCLUDE_DIRS})
  target_link_libraries(consumer ${auto_producer_LIBRARIES})
endif()
install(TARGETS consumer DESTINATION bin)
