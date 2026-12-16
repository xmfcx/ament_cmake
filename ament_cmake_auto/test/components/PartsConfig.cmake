set(Parts_LIBRARIES "")
foreach(component IN LISTS Parts_FIND_COMPONENTS)
  if(NOT TARGET Parts::${component})
    add_library(Parts::${component} INTERFACE IMPORTED)
    set_property(TARGET Parts::${component} PROPERTY
      INTERFACE_COMPILE_DEFINITIONS "HAS_${component}")
  endif()
  list(APPEND Parts_LIBRARIES Parts::${component})
endforeach()
