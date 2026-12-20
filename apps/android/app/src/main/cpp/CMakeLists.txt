cmake_minimum_required(VERSION 3.22.1)
project(bitech_llama LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Set LLAMA_CPP_DIR via Gradle externalNativeBuild arguments when building with llama.cpp source.
# Without it, the bridge compiles cleanly in stub mode so the Android app builds and runs
# full offline library/search/emergency flows before NDK llama.cpp is bundled.
set(LLAMA_CPP_DIR "" CACHE PATH "Path to llama.cpp source checkout")

add_library(bitech_llama SHARED llama_bridge.cpp)

if(LLAMA_CPP_DIR AND EXISTS "${LLAMA_CPP_DIR}/CMakeLists.txt")
    message(STATUS "Building bitech_llama with llama.cpp from ${LLAMA_CPP_DIR}")
    set(LLAMA_BUILD_TESTS OFF CACHE BOOL "" FORCE)
    set(LLAMA_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
    set(LLAMA_BUILD_SERVER OFF CACHE BOOL "" FORCE)
    add_subdirectory("${LLAMA_CPP_DIR}" "${CMAKE_BINARY_DIR}/llama_build" EXCLUDE_FROM_ALL)
    target_compile_definitions(bitech_llama PRIVATE BITECH_HAS_LLAMA=1)
    target_link_libraries(bitech_llama PRIVATE llama log)
else()
    message(STATUS "LLAMA_CPP_DIR not set; building bitech_llama in stub mode")
    target_compile_definitions(bitech_llama PRIVATE BITECH_HAS_LLAMA=0)
    target_link_libraries(bitech_llama PRIVATE log)
endif()
