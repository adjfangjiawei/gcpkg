find_package(Threads REQUIRED)

add_executable(gcpkg
    main.cpp
    Engine.cpp
    Process.cpp
    BuiltinIO.cpp
    FastJson.cpp
    LuaValue.cpp
    Scheduler.cpp
)

target_link_libraries(gcpkg PRIVATE PkgConfig::LUA PkgConfig::YAMLCPP Threads::Threads ${CMAKE_DL_LIBS})
set_target_properties(gcpkg PROPERTIES ENABLE_EXPORTS ON)
if (TARGET PkgConfig::LIBARCHIVE)
    target_link_libraries(gcpkg PRIVATE PkgConfig::LIBARCHIVE)
    target_compile_definitions(gcpkg PRIVATE GCPKG_HAVE_LIBARCHIVE=1)
endif()
if (TARGET PkgConfig::LIBCURL)
    target_link_libraries(gcpkg PRIVATE PkgConfig::LIBCURL)
    target_compile_definitions(gcpkg PRIVATE GCPKG_HAVE_LIBCURL=1)
endif()
if (TARGET PkgConfig::LIBCRYPTO)
    target_link_libraries(gcpkg PRIVATE PkgConfig::LIBCRYPTO)
    target_compile_definitions(gcpkg PRIVATE GCPKG_HAVE_OPENSSL=1)
endif()

string(JOIN ";" GCPKG_LUA_INC_STR ${LUA_INCLUDE_DIRS})
target_compile_definitions(gcpkg PRIVATE
    GCPKG_SOURCE_ROOT="${CMAKE_SOURCE_DIR}"
    GCPKG_BINARY_ROOT="${CMAKE_BINARY_DIR}"
    GCPKG_LUA_INCLUDE_DIRS="${GCPKG_LUA_INC_STR}"
    GCPKG_PLUGIN_INCLUDE_DIR="${CMAKE_CURRENT_SOURCE_DIR}"
)

if (CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
    target_compile_options(gcpkg PRIVATE -O2 -Wall -Wextra -Wno-unused-parameter)
endif()
