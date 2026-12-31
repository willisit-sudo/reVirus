add_library(virus_core SHARED bridge.cpp ${VIRUS_CORE_DIR}/port.cpp ${VIRUS_CORE_DIR}/patch/hooks.cpp)
target_include_directories(virus_core PRIVATE "${GODOT_HEADERS}" "${VIRUS_CORE_DIR}" "${VIRUS_CORE_DIR}/generated")
target_link_libraries(virus_core PRIVATE virus_generated amiga_runtime)
set_target_properties(virus_core PROPERTIES PREFIX "" LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/godot" RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/godot")
if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
    # Keep the statically linked C++ runtime mapped through process teardown.
    target_link_options(virus_core PRIVATE "-Wl,-z,nodelete")
endif()
