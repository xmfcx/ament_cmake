foreach(mode IN ITEMS default targets objects custom namespace migration
    executables executables_exports executables_exports_legacy relocated)
  set(prefix "${CMAKE_CURRENT_BINARY_DIR}/${mode}/install")
  # Like a Yocto build, install into a staging prefix that is moved away
  # before any consumer runs.
  set(producer_prefix "${prefix}")
  if(mode STREQUAL "relocated")
    set(producer_prefix "${CMAKE_CURRENT_BINARY_DIR}/${mode}/relocation_staging")
  endif()
  set(stages producer consumer)
  if(mode STREQUAL "executables_exports_legacy")
    # the producer must stop with a clear message
    set(stages producer)
  endif()
  foreach(stage IN LISTS stages)
    set(test_command "")
    set(stage_prefix "${prefix}")
    if(stage STREQUAL "producer")
      set(stage_prefix "${producer_prefix}")
    elseif(NOT CMAKE_CROSSCOMPILING)
      set(test_command --test-command "${prefix}/bin/consumer${CMAKE_EXECUTABLE_SUFFIX}")
    endif()
    ament_add_test(${mode}_${stage}
      COMMAND "${CMAKE_CTEST_COMMAND}"
        --build-and-test "${CMAKE_CURRENT_SOURCE_DIR}/${stage}"
          "${CMAKE_CURRENT_BINARY_DIR}/${mode}/${stage}"
        --build-generator "${CMAKE_GENERATOR}"
        --build-target install
        --build-options
          "-DCMAKE_INSTALL_PREFIX=${stage_prefix}"
          "-Dmode=${mode}"
          "-DBUILD_TESTING=OFF"
        ${test_command}
      GENERATE_RESULT_FOR_RETURN_CODE_ZERO)
  endforeach()
  if(mode STREQUAL "executables_exports_legacy")
    set_tests_properties(${mode}_producer PROPERTIES
      PASS_REGULAR_EXPRESSION "EXPORT_LIBRARY_TARGETS\\)")
    continue()
  endif()
  set_tests_properties(${mode}_producer PROPERTIES FIXTURES_SETUP ${mode})
  set_tests_properties(${mode}_consumer PROPERTIES FIXTURES_REQUIRED ${mode})
  if(NOT producer_prefix STREQUAL prefix)
    ament_add_test(${mode}_move
      COMMAND "${CMAKE_COMMAND}"
        "-Dsource=${producer_prefix}"
        "-Ddestination=${prefix}"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/move_prefix.cmake"
      GENERATE_RESULT_FOR_RETURN_CODE_ZERO)
    set_tests_properties(${mode}_move PROPERTIES
      FIXTURES_REQUIRED ${mode}
      FIXTURES_SETUP ${mode}_moved)
    set_tests_properties(${mode}_consumer PROPERTIES
      FIXTURES_REQUIRED "${mode};${mode}_moved")
  endif()
  if(mode MATCHES "^(migration|relocated)$" AND NOT CMAKE_CROSSCOMPILING)
    ament_add_test(${mode}_legacy_consumer
      COMMAND "${prefix}/bin/legacy_consumer${CMAKE_EXECUTABLE_SUFFIX}"
      GENERATE_RESULT_FOR_RETURN_CODE_ZERO)
    set_tests_properties(${mode}_consumer PROPERTIES FIXTURES_SETUP ${mode}_installed)
    set_tests_properties(${mode}_legacy_consumer PROPERTIES FIXTURES_REQUIRED ${mode}_installed)
  endif()
endforeach()
