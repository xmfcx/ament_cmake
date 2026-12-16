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
# Invoke find_package() for all build and buildtool dependencies.
#
# :param REQUIRED: an optional list of dependencies to find with
#   ``REQUIRED``. Dependencies with components are always required.
# :type REQUIRED: list of strings
#
# All found package names are appended to the
# ``${PROJECT_NAME}_FOUND_BUILD_DEPENDS`` /
# ``${PROJECT_NAME}_FOUND_BUILDTOOL_DEPENDS`` variables.
#
# The content of the package specific variables of build dependencies
# ending with ``_DEFINITIONS``, ``_INCLUDE_DIRS`` and ``_LIBRARIES``
# are appended to the same variables starting with
# ``${PROJECT_NAME}_FOUND_``.
#
# **Public dependencies with CMake components**
#
# Declare the dependency as usual in package.xml. To request components,
# add an ``ament_cmake_auto`` entry inside the existing ``export`` element.
#
# .. code-block:: xml
#
#    <depend>boost</depend>
#    <export>
#      <build_type>ament_cmake</build_type>
#      <ament_cmake_auto dependency="boost" cmake_package="Boost"
#                        components="thread filesystem"/>
#    </export>
#
# ``dependency`` names the rosdep key. ``cmake_package`` defaults to that
# name. Components are required and separated by spaces. The dependency
# must be available for both building and exporting the library.
#
# .. code-block:: cmake
#
#    ament_auto_find_build_dependencies()
#    ament_auto_add_library(worker SHARED worker.cpp)
#    ament_auto_package(EXPORT_LIBRARY_TARGETS)
#
# This finds the components, links their targets and requests the same
# components when a consumer finds the installed package. Use ``targets``
# to list imported targets explicitly if the package does not supply
# them in ``<Package>_TARGETS`` or ``<Package>_LIBRARIES``.
#
# By default all automatic targets link the dependency. Use
# ``for_targets="worker"`` to limit direct linking to a local target.
# Both target lists accept space-separated names. Other targets can
# still inherit the dependency by linking ``worker``. All consumers of
# the package must be able to find its public components.
#
#]]
# @public
macro(ament_auto_find_build_dependencies)
  cmake_parse_arguments(_ARG "" "" "REQUIRED" ${ARGN})
  if(_ARG_UNPARSED_ARGUMENTS)
    message(FATAL_ERROR "ament_auto_find_build_dependencies() called with "
      "unused arguments: ${_ARG_UNPARSED_ARGUMENTS}")
  endif()

  if(NOT _AMENT_PACKAGE_NAME)
    ament_package_xml()
  endif()

  # ensure that the caller isn't expecting packages not listed in the manifest
  set(_unknown_packages "")
  foreach(_package_name ${_ARG_REQUIRED})
    if(NOT _package_name IN_LIST ${PROJECT_NAME}_BUILD_DEPENDS AND
      NOT _package_name IN_LIST ${PROJECT_NAME}_BUILDTOOL_DEPENDS
    )
      list(APPEND _unknown_packages ${_package_name})
    endif()
  endforeach()
  if(_unknown_packages)
    string(REPLACE ";" ", " _unknown_packages_str "${_unknown_packages}")
    message(FATAL_ERROR "ament_auto_find_build_dependencies() called with "
      "required packages that are not listed as a build/buildtool dependency "
      "in the package.xml: ${_unknown_packages_str}")
  endif()

  if("${${PROJECT_NAME}_EXPORT_TAGS}" MATCHES "(^|;)<ament_cmake_auto[ />]")
    set(_reader "${ament_cmake_auto_DIR}/ament_auto_components.py")
    stamp("${_reader}")
    get_executable_path(_python Python3::Interpreter CONFIGURE)
    set(_metadata "${CMAKE_CURRENT_BINARY_DIR}/ament_cmake_core/auto_components.cmake")
    execute_process(
      COMMAND "${_python}" "${_reader}" "${PACKAGE_XML_DIRECTORY}/package.xml" "${_metadata}"
      RESULT_VARIABLE _result)
    if(NOT _result EQUAL 0)
      message(FATAL_ERROR "Failed to read CMake components from package.xml")
    endif()
    include("${_metadata}")
  endif()

  # try to find_package() all build dependencies
  foreach(_dep ${${PROJECT_NAME}_BUILD_DEPENDS})
    set(_REQUIRED_KEYWORD "")
    if(_dep IN_LIST _ARG_REQUIRED)
      set(_REQUIRED_KEYWORD "REQUIRED")
    endif()
    set(_auto_package_name "${_dep}")
    set(_mapping "_${PROJECT_NAME}_AUTO_${_dep}")
    if(DEFINED ${_mapping}_PACKAGE)
      set(_auto_package_name "${${_mapping}_PACKAGE}")
      find_package(${_auto_package_name} REQUIRED COMPONENTS ${${_mapping}_COMPONENTS})
      if("${${_mapping}_TARGETS}" STREQUAL "")
        if(${_auto_package_name}_TARGETS)
          set(${_mapping}_TARGETS "${${_auto_package_name}_TARGETS}")
        else()
          set(${_mapping}_TARGETS "${${_auto_package_name}_LIBRARIES}")
        endif()
      endif()
      if("${${_mapping}_TARGETS}" STREQUAL "")
        message(FATAL_ERROR "No targets reported by ${_auto_package_name}. Specify targets in package.xml.")
      endif()
      foreach(_target IN LISTS ${_mapping}_TARGETS)
        if(NOT TARGET "${_target}")
          message(FATAL_ERROR "Expected a CMake target from ${_auto_package_name}, got '${_target}'. "
            "Specify targets in package.xml.")
        endif()
        get_target_property(_type "${_target}" TYPE)
        if(_type MATCHES "^(EXECUTABLE|MODULE_LIBRARY|UTILITY)$")
          message(FATAL_ERROR "Cannot link ${_type} '${_target}' from ${_auto_package_name}")
        endif()
      endforeach()
    else()
      find_package(${_dep} QUIET ${_REQUIRED_KEYWORD})
    endif()
    if(${_auto_package_name}_FOUND)
      list(APPEND ${PROJECT_NAME}_FOUND_BUILD_DEPENDS ${_dep})

      list(APPEND ${PROJECT_NAME}_FOUND_DEFINITIONS ${${_auto_package_name}_DEFINITIONS})
      list(APPEND ${PROJECT_NAME}_FOUND_INCLUDE_DIRS ${${_auto_package_name}_INCLUDE_DIRS})
      list(APPEND ${PROJECT_NAME}_FOUND_LIBRARIES ${${_auto_package_name}_LIBRARIES})
    endif()
  endforeach()

  # try to find_package() all buildtool dependencies
  foreach(_dep ${${PROJECT_NAME}_BUILDTOOL_DEPENDS})
    set(_REQUIRED_KEYWORD "")
    if(_dep IN_LIST _ARG_REQUIRED)
      set(_REQUIRED_KEYWORD "REQUIRED")
    endif()
    find_package(${_dep} QUIET ${_REQUIRED_KEYWORD})
    if(${_dep}_FOUND)
      list(APPEND ${PROJECT_NAME}_FOUND_BUILDTOOL_DEPENDS ${_dep})
    endif()
  endforeach()
endmacro()
