add_executable(virus_audio_test audio.cpp)
target_link_libraries(virus_audio_test PRIVATE amiga_runtime)
add_test(NAME virus_audio_test COMMAND virus_audio_test ${CMAKE_CURRENT_BINARY_DIR}/audio-roundtrip.state)

if(ARECOMP_ENABLE_INTERPRETER)
  add_executable(virus_hooks_test native_hooks.cpp ../host/hooks.cpp)
  target_include_directories(virus_hooks_test PRIVATE ${VIRUS_GENERATED_DIR}/patch)
  target_link_libraries(virus_hooks_test PRIVATE amiga_runtime)
  add_test(NAME virus_hooks_test COMMAND virus_hooks_test)
endif()

add_executable(virus_interrupt_resume_test interrupt_resume.cpp)
target_include_directories(virus_interrupt_resume_test PRIVATE ${VIRUS_GENERATED_DIR}/generated)
target_link_libraries(virus_interrupt_resume_test PRIVATE virus_generated amiga_runtime)
add_test(NAME virus_interrupt_resume_test COMMAND virus_interrupt_resume_test "${VIRUS_PAYLOAD}")

add_executable(virus_waves_test waves.cpp)
target_include_directories(virus_waves_test PRIVATE ${VIRUS_GENERATED_DIR}/generated)
target_link_libraries(virus_waves_test PRIVATE virus_generated amiga_runtime)
add_test(NAME virus_waves_test COMMAND virus_waves_test "${VIRUS_PAYLOAD}")

add_executable(virus_scene_test scene.cpp ${VIRUS_GENERATED_DIR}/port.cpp ../host/hooks.cpp)
target_include_directories(virus_scene_test PRIVATE ${VIRUS_GENERATED_DIR} ${VIRUS_GENERATED_DIR}/generated ${VIRUS_GENERATED_DIR}/patch)
target_link_libraries(virus_scene_test PRIVATE virus_generated amiga_runtime)
add_test(NAME virus_scene_test COMMAND virus_scene_test "${VIRUS_PAYLOAD}" "${CMAKE_CURRENT_SOURCE_DIR}/replays/missile.txt")
set_tests_properties(virus_scene_test PROPERTIES ENVIRONMENT "SDL_VIDEODRIVER=dummy;SDL_AUDIODRIVER=dummy")

add_test(NAME virus_encounter COMMAND virus_scene_test "${VIRUS_PAYLOAD}" "${CMAKE_CURRENT_SOURCE_DIR}/replays/missile.txt" encounter)
