find_package(Threads REQUIRED)

add_executable(gcpkg
    main.cpp
    Engine.cpp
    Process.cpp
    FastJson.cpp
    LuaValue.cpp
    Scheduler.cpp
)

target_link_libraries(gcpkg PRIVATE PkgConfig::LUA PkgConfig::YAMLCPP Threads::Threads ${CMAKE_DL_LIBS})
set_target_properties(gcpkg PROPERTIES ENABLE_EXPORTS ON)

string(JOIN ";" GCPKG_LUA_INC_STR ${LUA_INCLUDE_DIRS})
target_compile_definitions(gcpkg PRIVATE
    GCPKG_SOURCE_ROOT="${CMAKE_SOURCE_DIR}"
    GCPKG_BINARY_ROOT="${CMAKE_BINARY_DIR}"
    GCPKG_LUA_INCLUDE_DIRS="${GCPKG_LUA_INC_STR}"
    GCPKG_PLUGIN_INCLUDE_DIR="${CMAKE_CURRENT_SOURCE_DIR}"
)

if (MSVC)
    target_compile_options(gcpkg PRIVATE /O2 /W3 /EHsc /utf-8 /DNOMINMAX /DWIN32_LEAN_AND_MEAN /D_CRT_SECURE_NO_WARNINGS)
elseif (CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
    target_compile_options(gcpkg PRIVATE -O2 -Wall -Wextra -Wno-unused-parameter)
endif()
