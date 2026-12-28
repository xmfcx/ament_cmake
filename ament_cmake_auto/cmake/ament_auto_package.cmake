# Copyright 2014 Open Source Robotics Foundation, Inc.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

#[[[
# Export information, install files and targets, execute the
# extension point ``ament_auto_package`` and invoke
# ``ament_package()``.
#
# :param INSTALL_TO_PATH: if set, install executables to `bin` so that
#   they are available on the `PATH`.
#   By default they are being installed into `lib/${PROJECT_NAME}`.
#   It is currently not possible to install some executable into `bin`
#   and some into `lib/${PROJECT_NAME}`.
#   Libraries are not affected by this option.
#   They are always installed into `lib` and `dll`s into `bin`.
# :type INSTALL_TO_PATH: option
# :param INSTALL_TO_SHARE: a list of directories to be installed to the
#   package's share directory
# :type INSTALL_TO_SHARE: list of strings
# :param USE_SCOPED_HEADER_INSTALL_DIR: deprecated after Jazzy
# :type USE_SCOPED_HEADER_INSTALL_DIR: option
# :param ARGN: any other arguments are passed through to ament_package()
# :type ARGN: list of strings
#
# Export all found build dependencies which are also run
# dependencies.
# If the package has an include directory install all recursively
# found header files (ending in h, hh, hpp, hxx) and export the
# include directory.
# Install all library targets and export them both ways: by name in
# ``${PROJECT_NAME}_LIBRARIES`` and as CMake targets in
# ``${PROJECT_NAME}_TARGETS``, including interface libraries.
# The target namespace defaults to ``${PROJECT_NAME}::`` and follows any
# earlier call to ``ament_export_targets()``. The export set
# ``${PROJECT_NAME}AutoTargets`` is reserved for these targets. Earlier
# manual export sets must not include or depend on them.
# MODULE libraries are installed separately and exported by name only
# on non-Windows platforms. Object libraries are exported as targets only.
# The link interface of an exported target follows package.xml, see
# ``ament_auto_add_library()``. If a public dependency is found separately,
# export it under its CMake name before calling this macro, for example
# ``ament_export_dependencies(Eigen3)`` for ``eigen``.
# Include directories in the source or build tree that the package added to
# the interface of a library, for example with
# ``target_include_directories(<target> PUBLIC src)``, are kept for targets
# of the same build and left out of the exported target.
# Install all executable targets.
# Executables added with ``ament_auto_add_executable(EXPORT)`` use the
# reserved export set ``${PROJECT_NAME}AutoExecutables``.
# On a clean symlink install, CMake copies exported libraries and
# executables.
#
#]]
# @public

macro(ament_auto_package)
  cmake_parse_arguments(_ARG_AMENT_AUTO_PACKAGE
    "INSTALL_TO_PATH;USE_SCOPED_HEADER_INSTALL_DIR"
    ""
    "INSTALL_TO_SHARE"
    ${ARGN})
  # passing all unparsed arguments to ament_package()

  # export all found build dependencies which are also run dependencies
  set(_run_depends
    ${${PROJECT_NAME}_BUILD_EXPORT_DEPENDS}
    ${${PROJECT_NAME}_BUILDTOOL_EXPORT_DEPENDS}
    ${${PROJECT_NAME}_EXEC_DEPENDS})
  foreach(_dep
      ${${PROJECT_NAME}_FOUND_BUILD_DEPENDS}
      ${${PROJECT_NAME}_FOUND_BUILDTOOL_DEPENDS})
    if(_dep IN_LIST _run_depends)
      ament_export_dependencies("${_dep}")
    endif()
  endforeach()

  # export and install include directory of this package if it has one
  if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/include")
    ament_export_include_directories("include/${PROJECT_NAME}")
    install(DIRECTORY include/ DESTINATION include/${PROJECT_NAME})
    foreach(library_name ${${PROJECT_NAME}_LIBRARIES})
      target_include_directories(${library_name} BEFORE INTERFACE
        "$<INSTALL_INTERFACE:include/${PROJECT_NAME}>")
    endforeach()
  endif()

  # export and install all libraries
  if(NOT "${${PROJECT_NAME}_LIBRARIES}" STREQUAL "")
    set(without_interfaces "")
    set(_ament_auto_target_libraries "")
    set(_ament_auto_module_libraries "")
    set(_auto_export_options "")
    foreach(library_name ${${PROJECT_NAME}_LIBRARIES})
      get_target_property(library_type ${library_name} TYPE)
      # Interface and object libraries have no library file to find by name.
      # Windows plugins have no import library for find_library().
      if(NOT "${library_type}" MATCHES "^(INTERFACE|OBJECT)_LIBRARY$" AND
          NOT (WIN32 AND "${library_type}" STREQUAL "MODULE_LIBRARY"))
        list(APPEND without_interfaces ${library_name})
      endif()
      # Consumers link every exported target and cannot link a MODULE library.
      if("${library_type}" STREQUAL "MODULE_LIBRARY")
        list(APPEND _ament_auto_module_libraries ${library_name})
      else()
        list(APPEND _ament_auto_target_libraries ${library_name})
        if(NOT "${library_type}" STREQUAL "INTERFACE_LIBRARY")
          set(_auto_export_options HAS_LIBRARY_TARGET)
        endif()
      endif()
    endforeach()

    # old-style CMake variables
    ament_export_libraries(${without_interfaces})

    if(NOT "${_ament_auto_module_libraries}" STREQUAL "")
      install(
        TARGETS ${_ament_auto_module_libraries}
        ARCHIVE DESTINATION lib
        LIBRARY DESTINATION lib
        RUNTIME DESTINATION bin
      )
    endif()

    # modern CMake targets
    if(NOT "${_ament_auto_target_libraries}" STREQUAL "")
      # An installed target cannot refer to the source or build tree.
      foreach(library_name ${_ament_auto_target_libraries})
        _ament_auto_package_keep_include_directories_in_build(${library_name})
      endforeach()
      if("${PROJECT_NAME}AutoTargets" IN_LIST _AMENT_CMAKE_EXPORT_TARGETS)
        message(FATAL_ERROR "ament_auto_package() reserves the export set "
          "'${PROJECT_NAME}AutoTargets'. Use a different name for manual exports.")
      endif()
      install(
        TARGETS ${_ament_auto_target_libraries}
        EXPORT ${PROJECT_NAME}AutoTargets
        OBJECTS DESTINATION lib/${PROJECT_NAME}
        ARCHIVE DESTINATION lib
        LIBRARY DESTINATION lib
        RUNTIME DESTINATION bin
      )
      # ament_export_targets() applies the last namespace to every export set.
      if(DEFINED _AMENT_CMAKE_EXPORT_TARGETS_NAMESPACE)
        list(APPEND _auto_export_options NAMESPACE "${_AMENT_CMAKE_EXPORT_TARGETS_NAMESPACE}")
      endif()
      ament_export_targets(${PROJECT_NAME}AutoTargets ${_auto_export_options})
    endif()
  endif()

  # install all executables
  if(NOT ${PROJECT_NAME}_EXECUTABLES STREQUAL "")
    if(_ARG_AMENT_AUTO_PACKAGE_INSTALL_TO_PATH)
      set(_destination "bin")
    else()
      set(_destination "lib/${PROJECT_NAME}")
    endif()
    set(_ament_auto_installed_executables ${${PROJECT_NAME}_EXECUTABLES})
    if(NOT "${_${PROJECT_NAME}_AMENT_AUTO_EXPORTED_EXECUTABLES}" STREQUAL "")
      list(REMOVE_ITEM _ament_auto_installed_executables
        ${_${PROJECT_NAME}_AMENT_AUTO_EXPORTED_EXECUTABLES})
    endif()
    if(NOT "${_ament_auto_installed_executables}" STREQUAL "")
      install(
        TARGETS ${_ament_auto_installed_executables}
        DESTINATION ${_destination}
      )
    endif()
  endif()

  # export executables in their own export set, which ament_export_targets()
  # does not know: consumers link everything in ${PROJECT_NAME}_TARGETS
  if(NOT "${_${PROJECT_NAME}_AMENT_AUTO_EXPORTED_EXECUTABLES}" STREQUAL "")
    set(_ament_auto_set "${PROJECT_NAME}AutoExecutables")
    if(_ament_auto_set IN_LIST _AMENT_CMAKE_EXPORT_TARGETS)
      message(FATAL_ERROR "ament_auto_add_executable(EXPORT) reserves the "
        "export set '${_ament_auto_set}'. Use a different name for manual exports.")
    endif()
    foreach(_ament_auto_executable ${_${PROJECT_NAME}_AMENT_AUTO_EXPORTED_EXECUTABLES})
      # Consumers only need the location. Usage requirements may name targets
      # outside any export set or absolute paths, so drop them unless other
      # code links the executable.
      get_target_property(_ament_auto_enable_exports
        ${_ament_auto_executable} ENABLE_EXPORTS)
      if(NOT _ament_auto_enable_exports)
        set_target_properties(${_ament_auto_executable} PROPERTIES
          INTERFACE_COMPILE_DEFINITIONS ""
          INTERFACE_COMPILE_OPTIONS ""
          INTERFACE_INCLUDE_DIRECTORIES ""
          INTERFACE_LINK_DEPENDS ""
          INTERFACE_LINK_DIRECTORIES ""
          INTERFACE_LINK_LIBRARIES ""
          INTERFACE_LINK_OPTIONS ""
          INTERFACE_PRECOMPILE_HEADERS ""
          INTERFACE_SOURCES ""
          INTERFACE_SYSTEM_INCLUDE_DIRECTORIES "")
      endif()
    endforeach()
    install(
      TARGETS ${_${PROJECT_NAME}_AMENT_AUTO_EXPORTED_EXECUTABLES}
      EXPORT ${_ament_auto_set}
      DESTINATION ${_destination}
    )
    if(DEFINED _AMENT_CMAKE_EXPORT_TARGETS_NAMESPACE)
      set(_ament_auto_namespace "${_AMENT_CMAKE_EXPORT_TARGETS_NAMESPACE}")
    else()
      set(_ament_auto_namespace "${PROJECT_NAME}::")
    endif()
    install(
      EXPORT ${_ament_auto_set}
      DESTINATION share/${PROJECT_NAME}/cmake
      NAMESPACE "${_ament_auto_namespace}"
      FILE "${_ament_auto_set}Export.cmake"
    )
    set(_ament_auto_names "")
    foreach(_ament_auto_executable ${_${PROJECT_NAME}_AMENT_AUTO_EXPORTED_EXECUTABLES})
      get_target_property(_ament_auto_name ${_ament_auto_executable} EXPORT_NAME)
      if(_ament_auto_name STREQUAL "_ament_auto_name-NOTFOUND" OR _ament_auto_name STREQUAL "")
        set(_ament_auto_name "${_ament_auto_executable}")
      endif()
      list(APPEND _ament_auto_names "${_ament_auto_namespace}${_ament_auto_name}")
    endforeach()
    set(_ament_auto_extra
      "${CMAKE_CURRENT_BINARY_DIR}/ament_cmake_auto/ament_cmake_auto_executables-extras.cmake")
    file(WRITE "${_ament_auto_extra}.tmp"
      "# generated by ament_auto_package()\n"
      "include(\"\${${PROJECT_NAME}_DIR}/${_ament_auto_set}Export.cmake\")\n"
      "set(${PROJECT_NAME}_EXECUTABLE_TARGETS \"${_ament_auto_names}\")\n")
    # avoid touching the file, which would rerun CMake
    configure_file("${_ament_auto_extra}.tmp" "${_ament_auto_extra}" COPYONLY)
    # Import executables after their libraries and before the package's post files.
    list(INSERT ${PROJECT_NAME}_CONFIG_EXTRAS_POST 0 "${_ament_auto_extra}")
  endif()

  # install directories to share
  foreach(_dir ${_ARG_AMENT_AUTO_PACKAGE_INSTALL_TO_SHARE})
    install(
      DIRECTORY "${_dir}"
      DESTINATION "share/${PROJECT_NAME}"
    )
  endforeach()

  ament_execute_extensions(ament_auto_package)

  ament_package(${_ARG_AMENT_AUTO_PACKAGE_UNPARSED_ARGUMENTS})
endmacro()

#
# Wrap the include directories of a target's interface that are in the source
# or build tree in ``$<BUILD_INTERFACE:...>``.
#
# A package may have added such directories with
# ``target_include_directories(<target> PUBLIC ...)``.
# Targets of the same build keep using them, but CMake refuses to export
# them with the installed target.
#
# :param target: the name of the target
# :type target: string
#
# @private
#
function(_ament_auto_package_keep_include_directories_in_build target)
  foreach(_property INTERFACE_INCLUDE_DIRECTORIES INTERFACE_SYSTEM_INCLUDE_DIRECTORIES)
    get_property(_directories TARGET ${target} PROPERTY ${_property})
    set(_wrapped_directories "")
    set(_changed FALSE)
    # A generator expression that contains a list spans several entries.
    set(_open_expressions 0)
    foreach(_directory IN LISTS _directories)
      string(REGEX MATCHALL "\\$<" _opened "${_directory}")
      string(REGEX MATCHALL ">" _closed "${_directory}")
      list(LENGTH _opened _opened)
      list(LENGTH _closed _closed)
      set(_in_tree FALSE)
      if(_open_expressions EQUAL 0 AND _opened EQUAL 0 AND _closed EQUAL 0)
        foreach(_tree "${CMAKE_SOURCE_DIR}" "${CMAKE_BINARY_DIR}")
          string(FIND "${_directory}/" "${_tree}/" _position)
          if(_position EQUAL 0)
            set(_in_tree TRUE)
          endif()
        endforeach()
      endif()
      if(_in_tree)
        list(APPEND _wrapped_directories "$<BUILD_INTERFACE:${_directory}>")
        set(_changed TRUE)
      else()
        list(APPEND _wrapped_directories "${_directory}")
      endif()
      math(EXPR _open_expressions "${_open_expressions} + ${_opened} - ${_closed}")
    endforeach()
    if(_changed)
      set_property(TARGET ${target} PROPERTY ${_property} "${_wrapped_directories}")
    endif()
  endforeach()
endfunction()
