cmake_minimum_required(VERSION 3.25)
project(InstantGSWindows LANGUAGES CXX CUDA)

if(NOT CMAKE_CXX_COMPILER_ID STREQUAL "MSVC" OR NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
    message(FATAL_ERROR "Use x64 MSVC.")
endif()
find_package(Python 3.11 REQUIRED COMPONENTS Interpreter Development.Module)
get_filename_component(src "${CMAKE_CURRENT_SOURCE_DIR}/../instantgs" ABSOLUTE)
file(TO_CMAKE_PATH "$ENV{CUDA_PATH}" toolkit)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED YES)
add_compile_definitions(NOMINMAX WIN32_LEAN_AND_MEAN)
add_compile_options("$<$<COMPILE_LANGUAGE:CXX>:/bigobj;/utf-8;/fp:precise;/permissive-;/Zc:__cplusplus>")

# Match cl's raw localized /showIncludes prefix even on UTF-8 consoles with a
# non-UTF-8 system code page. Ninja uses this to track header dependencies.
if(CMAKE_GENERATOR STREQUAL "Ninja" AND NOT CMAKE_CL_SHOWINCLUDES_PREFIX MATCHES "^Note:")
    set(probe "${CMAKE_CURRENT_BINARY_DIR}/include_probe.cpp")
    file(WRITE "${probe}" "#include <stddef.h>\n")
    execute_process(COMMAND "${CMAKE_CXX_COMPILER}" /nologo /showIncludes /Zs "${probe}"
        ENCODING NONE OUTPUT_VARIABLE includes)
    if(includes MATCHES "([^\r\n]+: +)[A-Za-z]:")
        set(CMAKE_CL_SHOWINCLUDES_PREFIX "${CMAKE_MATCH_1}")
    endif()
endif()

file(GLOB_RECURSE kernels CONFIGURE_DEPENDS "${src}/*.cu")
# CUDA 12.9 ptxas on Windows crashes for this kernel on SM 120. The driver
# assembles its PTX on first use. All other kernels are compiled ahead of time.
if(CMAKE_CUDA_COMPILER_VERSION VERSION_GREATER_EQUAL 12.9 AND
   CMAKE_CUDA_COMPILER_VERSION VERSION_LESS 13 AND CMAKE_CUDA_ARCHITECTURES STREQUAL "120-real")
    list(FILTER kernels EXCLUDE REGEX "/loss\\.cu$")
    add_library(instantgs_loss OBJECT "${src}/training/loss.cu")
    set_property(TARGET instantgs_loss PROPERTY CUDA_ARCHITECTURES 120-virtual)
    list(APPEND kernels $<TARGET_OBJECTS:instantgs_loss>)
endif()
add_library(instantgs_kernels STATIC ${kernels})
foreach(target instantgs_kernels instantgs_loss)
    if(TARGET ${target})
        target_include_directories(${target} PRIVATE "${src}")
        target_compile_options(${target} PRIVATE -O3 --expt-relaxed-constexpr -Xcompiler=/bigobj -Xcompiler=/permissive- -Xcompiler=/Zc:__cplusplus)
        set_target_properties(${target} PROPERTIES CUDA_STANDARD 17 CUDA_STANDARD_REQUIRED YES
            CUDA_RUNTIME_LIBRARY Shared)
    endif()
endforeach()

Python_add_library(instantgs_cuda_context MODULE "${src}/interface/context.cpp")
target_include_directories(instantgs_cuda_context PRIVATE "${toolkit}/include")
target_link_libraries(instantgs_cuda_context PRIVATE "${toolkit}/lib/x64/cuda.lib")
Python_add_library(instantgs_image_loader MODULE image_loader.cpp)
target_link_libraries(instantgs_image_loader PRIVATE ole32 windowscodecs)

add_executable(test_paths test_paths.cpp ../viewer/model.cpp)
target_include_directories(test_paths PRIVATE ../viewer)

execute_process(COMMAND "${Python_EXECUTABLE}" -c
    "import importlib.util; print(next(iter(importlib.util.find_spec('torch').submodule_search_locations)))"
    OUTPUT_VARIABLE torch OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY)
file(TO_CMAKE_PATH "${torch}" torch)
file(GLOB_RECURSE host CONFIGURE_DEPENDS "${src}/*.cpp")
list(FILTER host EXCLUDE REGEX "/(context|image_loader)\\.cpp$")
Python_add_library(_instantgs MODULE ${host})
target_include_directories(_instantgs PRIVATE "${src}" "${torch}/include"
    "${torch}/include/torch/csrc/api/include" "${toolkit}/include")
target_compile_definitions(_instantgs PRIVATE TORCH_EXTENSION_NAME=_instantgs
    __CUDA_NO_HALF_OPERATORS__ __CUDA_NO_HALF_CONVERSIONS__
    __CUDA_NO_BFLOAT16_CONVERSIONS__ __CUDA_NO_HALF2_OPERATORS__)
target_link_directories(_instantgs PRIVATE "${torch}/lib" "${toolkit}/lib/x64")
set_target_properties(_instantgs PROPERTIES CUDA_RUNTIME_LIBRARY Shared)
target_link_libraries(_instantgs PRIVATE instantgs_kernels c10 c10_cuda torch torch_cpu
    torch_cuda torch_python cuda cudart)
