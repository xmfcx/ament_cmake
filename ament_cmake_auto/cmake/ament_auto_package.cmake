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
# The same applies to a library that the package created without
# ``ament_auto_add_library()`` and linked to one that it created with it:
# consumers do not get a target for it.
# Install all executable targets.
# On a clean symlink install, CMake copies exported libraries.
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
      # An installed target cannot refer to the source or build tree, or to a
      # target of this build that is not exported with it.
      foreach(library_name ${_ament_auto_target_libraries})
        _ament_auto_package_keep_in_build(${library_name}
          ${_ament_auto_target_libraries})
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
    install(
      TARGETS ${${PROJECT_NAME}_EXECUTABLES}
      DESTINATION ${_destination}
    )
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
# Wrap the parts of a target's interface that cannot be exported with the
# installed target in ``$<BUILD_INTERFACE:...>``.
#
# Targets of the same build keep using them. These are:
#
# * include directories in the source or build tree, which a package may have
#   added with ``target_include_directories(<target> PUBLIC ...)``
# * linked targets of this build that are not exported with the target, which
#   a package may have created with ``add_library()`` and linked with
#   ``target_link_libraries(<target> ...)``
#
# :param target: the name of the target
# :type target: string
# :param ARGN: the targets that are exported together with the target
# :type ARGN: list of strings
#
# @private
#
function(_ament_auto_package_keep_in_build target)
  foreach(_property
      INTERFACE_INCLUDE_DIRECTORIES
      INTERFACE_SYSTEM_INCLUDE_DIRECTORIES
      INTERFACE_LINK_LIBRARIES)
    get_property(_entries TARGET ${target} PROPERTY ${_property})
    set(_wrapped_entries "")
    set(_changed FALSE)
    # A generator expression that contains a list spans several entries.
    set(_open_expressions 0)
    foreach(_entry IN LISTS _entries)
      string(REGEX MATCHALL "\\$<" _opened "${_entry}")
      string(REGEX MATCHALL ">" _closed "${_entry}")
      list(LENGTH _opened _opened)
      list(LENGTH _closed _closed)
      set(_build_only FALSE)
      if(_open_expressions EQUAL 0 AND _opened EQUAL 0 AND _closed EQUAL 0)
        if(_property STREQUAL "INTERFACE_LINK_LIBRARIES")
          _ament_auto_package_is_unexported_target(
            _build_only "${_entry}" ${ARGN})
        else()
          foreach(_tree "${CMAKE_SOURCE_DIR}" "${CMAKE_BINARY_DIR}")
            string(FIND "${_entry}/" "${_tree}/" _position)
            if(_position EQUAL 0)
              set(_build_only TRUE)
            endif()
          endforeach()
        endif()
      endif()
      if(_build_only)
        list(APPEND _wrapped_entries "$<BUILD_INTERFACE:${_entry}>")
        set(_changed TRUE)
      else()
        list(APPEND _wrapped_entries "${_entry}")
      endif()
      math(EXPR _open_expressions "${_open_expressions} + ${_opened} - ${_closed}")
    endforeach()
    if(_changed)
      set_property(TARGET ${target} PROPERTY ${_property} "${_wrapped_entries}")
    endif()
  endforeach()
endfunction()

#
# Check if a linked item is a target of this build that is not exported.
#
# :param var: the output variable name
# :type var: string
# :param item: the linked item
# :type item: string
# :param ARGN: the targets that are exported
# :type ARGN: list of strings
#
# @private
#
function(_ament_auto_package_is_unexported_target var item)
  set(${var} FALSE PARENT_SCOPE)
  if(NOT TARGET "${item}")
    return()
  endif()
  get_target_property(_aliased "${item}" ALIASED_TARGET)
  if(_aliased)
    set(item "${_aliased}")
  endif()
  get_target_property(_imported "${item}" IMPORTED)
  if(NOT _imported AND NOT "${item}" IN_LIST ARGN)
    set(${var} TRUE PARENT_SCOPE)
  endif()
endfunction()
