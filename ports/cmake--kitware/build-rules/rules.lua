-- CMake build-system adapter rule port (`cmake--kitware/build-rules`). Loaded via `ctx.build_rule("cmake")`.
-- is all a port needs to gain CMake build functions. CMake itself is untouched.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local cmake_version = require("gcpkg.cmake_version")
local toolchain = require("gcpkg.toolchain")
local triplet = require("gcpkg.triplet")
local M = {}

local function define_key(arg)
    local key = tostring(arg):match("^%-D([^=]+)=")
    if not key then
        return nil
    end
    return key:match("^([%w_]+)") or key
end

-- Keep the LAST -DNAME=VALUE for each name. Feature args are appended last, so
-- they can override a recipe's default define; a repeated define is emitted
-- once. This is generic for every CMake port, not a zlib-specific workaround.
local function dedup_defines(cmd)
    local seen, out = {}, {}
    for i = #cmd, 1, -1 do
        local key = define_key(cmd[i])
        if key then
            if not seen[key] then
                seen[key] = true
                table.insert(out, 1, tostring(cmd[i]))
            end
        else
            table.insert(out, 1, tostring(cmd[i]))
        end
    end
    return out
end

local function toolchain_from_arg(arg)
    if define_key(arg) == "CMAKE_TOOLCHAIN_FILE" then
        return tostring(arg):match("^%-D[^=]+=(.*)$")
    end
    return nil
end

local function cache_toolchain(args)
    for i = 1, #args - 1 do
        if tostring(args[i]) == "-C" then
            local text = fs.read(args[i + 1]) or ""
            return text:match('set%(CMAKE_TOOLCHAIN_FILE%s+"([^"]+)"')
        end
    end
    return nil
end

local function policy_env(base)
    return util.merge(base or {}, cmake_version.policy_env(base))
end

-- A configure step must be a table lookup plus CMake's own project setup.
-- Anything slower than this is the signature of a surviving probe (a check_*
-- that still compiles, a find_package discovery, a configure script scanning
-- the host), so the step is time-boxed and the budget is NOT a per-port knob.
local CONFIGURE_BUDGET_SEC = 30

local function now_sec()
    -- The embedded Lua sandbox has no `io`; /proc/uptime gives sub-second
    -- resolution through gcpkg.fs, os.time() is the coarse fallback.
    local ok, text = pcall(function() return fs.read("/proc/uptime") end)
    if ok and type(text) == "string" then
        local v = tonumber(text:match("^(%d+%.?%d*)"))
        if v then return v end
    end
    return os.time()
end

function M.configure(o)
    local exec = o.exec or gcpkg.exec
    local build = util.abs(o.build_dir or util.join(o.src, "build"), o.src)
    fs.mkdirs(build)
    -- Shared triplet facts win over any hardcoded port define: the user
    -- global config and the one gcpkg probe describe the ACTUAL platform.
    local defines = util.merge(type(o.defines) == "table" and o.defines or {},
                              triplet.cmake_defines())
    -- Package-registry lookup and the pkg-config binary are framework policy,
    -- not port decisions: a configure must never resolve a dependency out of
    -- whatever user/system registry happens to exist on this machine, and it
    -- must go through the store's source-only pkg-config wrapper.  Every port
    -- (and every consumer project) gets the same three switches without
    -- spelling them out; a port that really wants something else still can,
    -- because an explicit define wins.
    for k, v in pairs({ CMAKE_FIND_USE_PACKAGE_REGISTRY = "OFF",
                        CMAKE_FIND_USE_SYSTEM_PACKAGE_REGISTRY = "OFF",
                        CMAKE_EXPORT_NO_PACKAGE_REGISTRY = "ON" }) do
        if defines[k] == nil then defines[k] = v end
    end
    -- Same category: configure must not discover host tools.  An upstream that
    -- stamps its version with `git describe` must use the release tarball's
    -- fallback instead of whatever repository happens to be on this machine.
    if defines.CMAKE_DISABLE_FIND_PACKAGE_Git == nil then
        defines.CMAKE_DISABLE_FIND_PACKAGE_Git = "ON"
        defines.GIT_EXECUTABLE = ""
    end
    -- Never auto-discover host ccache/sccache (writes outside gcpkgstore into
    -- $HOME/.cache/ccache and doubles preprocessor I/O over WSL DrvFs).
    if defines.CCACHE_PROGRAM == nil then defines.CCACHE_PROGRAM = "CCACHE_PROGRAM-NOTFOUND" end
    if defines.SCCACHE_PROGRAM == nil then defines.SCCACHE_PROGRAM = "SCCACHE_PROGRAM-NOTFOUND" end
    -- Default #1 priority linker: lld (-fuse-ld=lld) unless explicitly overridden.
    local ldFlags = toolchain.linker_flags()
    if #ldFlags > 0 then
        local ldText = table.concat(ldFlags, " ")
        for _, k in ipairs({
            "CMAKE_EXE_LINKER_FLAGS_INIT",
            "CMAKE_SHARED_LINKER_FLAGS_INIT",
            "CMAKE_MODULE_LINKER_FLAGS_INIT",
        }) do
            if defines[k] == nil then
                defines[k] = ldText
            elseif not tostring(defines[k]):find("-fuse-ld=", 1, true) then
                defines[k] = util.trim(tostring(defines[k]) .. " " .. ldText)
            end
        end
    end
    if defines.PKG_CONFIG_EXECUTABLE == nil then
        local wrapper = util.join(require("gcpkg.paths").store_root(),
                                  "bin", "gcpkg-pkg-config")
        if fs.isfile(wrapper) then defines.PKG_CONFIG_EXECUTABLE = wrapper end
    end
    -- R20: no port runs feature-detection probes by default. Projects may opt
    -- out (`cmake_no_probe: false`) for exotic upstream packages/versions.
    local disableTry = (o.no_probe ~= false)
    local noTry
    if disableTry then
        local trueResults = {}
        for _, k in ipairs(util.keys(defines)) do
            local v = tostring(defines[k])
            if v == "TRUE" or v == "true" or v == "1" or v == "ON" or v == "YES" then
                trueResults[#trueResults + 1] = k
                -- SDL3 probes LIBC_HAS_<X> then copies it into HAVE_<X>.
                if k:sub(1, 5) == "HAVE_" then
                    trueResults[#trueResults + 1] = "LIBC_HAS_" .. k:sub(6)
                end
            end
        end
        trueResults[#trueResults + 1] = "CMAKE_HAVE_LIBC_PTHREAD"
        -- Compiler-identity facts already proven by the single triplet probe:
        -- Clang and GCC always support inline/__inline__ __attribute__((always_inline)),
        -- __thread TLS, and __builtin_ctzl (checked by libjpeg-turbo and others via
        -- check_c_source_compiles).
        local tf = triplet.facts()
        if tf.compiler_id == "clang" or tf.compiler_id == "gcc" then
            trueResults[#trueResults + 1] = "INLINE_WORKS"
            trueResults[#trueResults + 1] = "HAVE_THREAD_LOCAL"
            trueResults[#trueResults + 1] = "HAVE_BUILTIN_CTZL"
            trueResults[#trueResults + 1] = "RIGHT_SHIFT_IS_UNSIGNED_COMPILES"
            trueResults[#trueResults + 1] = "HAVE_CPU_BASELINE_FLAGS"
        end
        if (tonumber(tf.cxx_standard) or 0) >= 201103 or tf.cxx17_capable then
            trueResults[#trueResults + 1] = "HAVE_CXX11"
            trueResults[#trueResults + 1] = "HAVE_STD_CXX11"
            trueResults[#trueResults + 1] = "HAVE_CXX14"
            trueResults[#trueResults + 1] = "SYSTEM_HAS_CXX"
            trueResults[#trueResults + 1] = "HAVE_CXX_ATOMICS_WITHOUT_LIB"
            trueResults[#trueResults + 1] = "HAVE_CXX_ATOMICS64_WITHOUT_LIB"
        end
        if tf.cxx17_capable then
            trueResults[#trueResults + 1] = "_COMPILER_TEST_RESULT"
            trueResults[#trueResults + 1] = "CXX17_COMPILER"
            trueResults[#trueResults + 1] = "COMPILER_SUPPORTS_CXX17"
            trueResults[#trueResults + 1] = "HAVE_CXX17"
            trueResults[#trueResults + 1] = "HAVE_STD_CXX17"
            trueResults[#trueResults + 1] = "SCN_CHARCONV_SUCCESS"
        end
        local hdr = tf.headers or {}
        if tonumber(hdr["math.h"]) == 1 or tostring(hdr["math.h"]) == "1" then
            trueResults[#trueResults + 1] = "HAVE_LIBM_MATH"
            trueResults[#trueResults + 1] = "standard_math_library_linked_to_automatically"
        end
        local fn = tf.functions or {}
        if tonumber(fn.pthread_create) == 1 or tostring(fn.pthread_create) == "1" then
            trueResults[#trueResults + 1] = "HAVE_PTHREADS"
            local def = tf.defined or {}
            if tonumber(def.PTHREAD_MUTEX_RECURSIVE) == 1 or tostring(def.PTHREAD_MUTEX_RECURSIVE) == "1" then
                trueResults[#trueResults + 1] = "HAVE_RECURSIVE_MUTEXES"
            end
            if tonumber(hdr["semaphore.h"]) == 1 or tostring(hdr["semaphore.h"]) == "1" then
                trueResults[#trueResults + 1] = "HAVE_PTHREADS_SEM"
            end
        end
        -- Loaded twice on purpose: CMAKE_PROJECT_INCLUDE_BEFORE runs before
        -- project(), CMAKE_PROJECT_INCLUDE after it.  Some builds (sol2)
        -- overwrite CMAKE_PROJECT_INCLUDE with their own file *before* calling
        -- project(), which silently dropped the shim entirely and let every
        -- check_*_compiler_flag really compile (~20 try_compile projects,
        -- 30s+ of configure).  BEFORE cannot be clobbered after the fact, so
        -- the shim always lands; the guard below makes the second load a no-op.
        local includeText = [==[
# Re-populate per-standard compile feature tables both before and after project()
# because COMPILER_FORCED skips CMakeDetermine*Compiler inspection and resets
# CMAKE_CXX11_COMPILE_FEATURES .. CMAKE_CXX23_COMPILE_FEATURES to empty during
# project(), which would otherwise make target_compile_features(... cxx_std_11)
# fall back to -std=c++98 when CMAKE_CXX_EXTENSIONS is OFF.
set(CMAKE_C90_COMPILE_FEATURES c_std_90 c_function_prototypes)
set(CMAKE_C99_COMPILE_FEATURES c_std_99 c_restrict c_variadic_macros)
set(CMAKE_C11_COMPILE_FEATURES c_std_11 c_static_assert)
set(CMAKE_C17_COMPILE_FEATURES c_std_17)
set(CMAKE_C23_COMPILE_FEATURES c_std_23)
set(CMAKE_C_COMPILE_FEATURES
  ${CMAKE_C90_COMPILE_FEATURES}
  ${CMAKE_C99_COMPILE_FEATURES}
  ${CMAKE_C11_COMPILE_FEATURES}
  ${CMAKE_C17_COMPILE_FEATURES}
  ${CMAKE_C23_COMPILE_FEATURES})
set(CMAKE_CXX98_COMPILE_FEATURES cxx_std_98 cxx_template_template_parameters)
set(CMAKE_CXX11_COMPILE_FEATURES
  cxx_std_11
  cxx_alias_templates cxx_alignas cxx_alignof cxx_attributes
  cxx_auto_type cxx_constexpr cxx_decltype cxx_decltype_incomplete_return_types
  cxx_default_function_template_args cxx_defaulted_functions
  cxx_defaulted_move_initializers cxx_delegating_constructors
  cxx_deleted_functions cxx_enum_forward_declarations
  cxx_explicit_conversions cxx_extended_friend_declarations cxx_extern_templates
  cxx_final cxx_func_identifier cxx_generalized_initializers
  cxx_inheriting_constructors cxx_inline_namespaces
  cxx_lambdas cxx_local_type_template_args
  cxx_long_long_type cxx_noexcept cxx_nonstatic_member_init cxx_nullptr
  cxx_override cxx_range_for cxx_raw_string_literals
  cxx_reference_qualified_functions cxx_right_angle_brackets cxx_rvalue_references
  cxx_sizeof_member cxx_static_assert cxx_strong_enums cxx_thread_local
  cxx_trailing_return_types cxx_unicode_literals cxx_uniform_initialization
  cxx_unrestricted_unions cxx_user_literals cxx_variadic_macros
  cxx_variadic_templates)
set(CMAKE_CXX14_COMPILE_FEATURES
  cxx_std_14
  cxx_aggregate_default_initializers cxx_attribute_deprecated
  cxx_binary_literals cxx_contextual_conversions cxx_decltype_auto
  cxx_digit_separators cxx_generic_lambdas cxx_lambda_init_captures
  cxx_relaxed_constexpr cxx_return_type_deduction cxx_variable_templates)
set(CMAKE_CXX17_COMPILE_FEATURES cxx_std_17)
set(CMAKE_CXX20_COMPILE_FEATURES cxx_std_20)
set(CMAKE_CXX23_COMPILE_FEATURES cxx_std_23)
set(CMAKE_CXX_COMPILE_FEATURES
  ${CMAKE_CXX98_COMPILE_FEATURES}
  ${CMAKE_CXX11_COMPILE_FEATURES}
  ${CMAKE_CXX14_COMPILE_FEATURES}
  ${CMAKE_CXX17_COMPILE_FEATURES}
  ${CMAKE_CXX20_COMPILE_FEATURES}
  ${CMAKE_CXX23_COMPILE_FEATURES})
set(CMAKE_C_STANDARD_COMPUTED_DEFAULT 17)
set(CMAKE_C_STANDARD_DEFAULT 17)
set(CMAKE_CXX_STANDARD_COMPUTED_DEFAULT 17)
set(CMAKE_CXX_STANDARD_DEFAULT 17)
if(UNIX AND NOT APPLE AND NOT CMAKE_LIBRARY_ARCHITECTURE)
  if(EXISTS "/usr/lib/${CMAKE_SYSTEM_PROCESSOR}-linux-gnu")
    set(CMAKE_LIBRARY_ARCHITECTURE "${CMAKE_SYSTEM_PROCESSOR}-linux-gnu")
  endif()
endif()
if(GCPKG_PROJECT_SHIM_LOADED)
  return()
endif()
set(GCPKG_PROJECT_SHIM_LOADED TRUE)
]==]
        includeText = includeText .. "set(GCPKG_TRUE_RESULTS\n"
        for _, k in ipairs(trueResults) do
            includeText = includeText .. "  " .. k .. "\n"
        end
        includeText = includeText .. ")\n"
        includeText = includeText .. "set(HAVE_CXX_ATOMICS_WITHOUT_LIB 1 CACHE INTERNAL \"gcpkg triplet fact\")\n"
        includeText = includeText .. "set(HAVE_CXX_ATOMICS64_WITHOUT_LIB 1 CACHE INTERNAL \"gcpkg triplet fact\")\n"
        includeText = includeText .. table.concat(triplet.cmake_fact_lines(), "\n") .. "\n"
        includeText = includeText .. [==[
# COMPILER_FORCED skips compiler inspection that normally populates implicit
# system include directories. Without them, find_package() hits in /usr/include
# emit `-isystem /usr/include`, shadowing libstdc++'s <cstdlib> `#include_next`.
if(UNIX)
  if(NOT CMAKE_C_IMPLICIT_INCLUDE_DIRECTORIES)
    set(CMAKE_C_IMPLICIT_INCLUDE_DIRECTORIES "/usr/include;/usr/local/include")
  endif()
  if(NOT CMAKE_CXX_IMPLICIT_INCLUDE_DIRECTORIES)
    set(CMAKE_CXX_IMPLICIT_INCLUDE_DIRECTORIES "/usr/include;/usr/local/include")
  endif()
endif()
if(NOT TARGET Threads::Threads)
  add_library(Threads::Threads INTERFACE IMPORTED)
  set_target_properties(Threads::Threads PROPERTIES
    INTERFACE_COMPILE_OPTIONS "-pthread"
    INTERFACE_LINK_LIBRARIES "-pthread")
endif()
set(Threads_FOUND TRUE)
set(CMAKE_THREAD_LIBS_INIT "-pthread")
if(UNIX)
  set(CMAKE_USE_PTHREADS_INIT 1)
endif()
if(ALSA_LIBRARY AND NOT TARGET ALSA::ALSA)
  add_library(ALSA::ALSA UNKNOWN IMPORTED)
  set_target_properties(ALSA::ALSA PROPERTIES
    IMPORTED_LOCATION "${ALSA_LIBRARY}"
    INTERFACE_INCLUDE_DIRECTORIES "${ALSA_INCLUDE_DIR}")
endif()

# Absolute no-probe: load the feature-test modules once, then replace
# every check_* command with a table lookup.  Nothing is compiled or
# executed and nothing is printed by these commands.
include(CheckIncludeFile OPTIONAL)
include(CheckIncludeFiles OPTIONAL)
include(CheckIncludeFileCXX OPTIONAL)
include(CheckSymbolExists OPTIONAL)
include(CheckCXXSymbolExists OPTIONAL)
include(CheckFunctionExists OPTIONAL)
include(CheckLibraryExists OPTIONAL)
include(CheckStructHasMember OPTIONAL)
include(CheckTypeSize OPTIONAL)
include(CheckCSourceCompiles OPTIONAL)
include(CheckCXXSourceCompiles OPTIONAL)
include(CheckCSourceRuns OPTIONAL)
include(CheckCXXSourceRuns OPTIONAL)
include(CheckSourceCompiles OPTIONAL)
include(CheckSourceRuns OPTIONAL)
include(CheckCCompilerFlag OPTIONAL)
include(CheckCXXCompilerFlag OPTIONAL)
include(CheckCompilerFlag OPTIONAL)
include(CheckLinkerFlag OPTIONAL)
include(CheckVariableExists OPTIONAL)
include(CheckFortranSourceCompiles OPTIONAL)
include(CheckFortranSourceRuns OPTIONAL)
include(CheckFortranFunctionExists OPTIONAL)

macro(gcpkg_probe_result _gcpkg_varname)
  if("${_gcpkg_varname}" IN_LIST GCPKG_TRUE_RESULTS)
    set(${_gcpkg_varname} TRUE)
  elseif(DEFINED ${_gcpkg_varname})
    #  R20: an explicitly supplied empty result means "not available".
    #  Upstream macros such as LZO's mfx_check_* treat ANY non-empty value
    #  (including FALSE) as "found", so the exact value must be preserved.
    #  No probe is run in any branch.
    set(${_gcpkg_varname} "${${_gcpkg_varname}}")
  else()
    set(_gcpkg_type_hit FALSE)
    if("${_gcpkg_varname}" MATCHES "^HAVE_(.+)$")
      set(_gcpkg_tn "${CMAKE_MATCH_1}")
      if(DEFINED GCPKG_FACT_TYPE_${_gcpkg_tn}
         AND NOT "${GCPKG_FACT_TYPE_${_gcpkg_tn}}" STREQUAL "")
        set(_gcpkg_type_hit TRUE)
      endif()
    endif()
    if(_gcpkg_type_hit)
      # Triplet probe already measured sizeof(<type>); answer check_c_source_compiles
      # type-existence checks (e.g., Expat's HAVE_OFF_T) truthfully from the table.
      set(${_gcpkg_varname} TRUE)
    else()
      set(${_gcpkg_varname} FALSE)
    endif()
  endif()
endmacro()

# Shared triplet facts: look a check up by its SEMANTICS (header/function/type)
# instead of by the port-specific variable name.  The table is produced once
# per install task by gcpkg's own probe; user facts override it.  Ports no
# longer hardcode endianness/sizes/HAVE_* per platform.
macro(gcpkg_fact_lookup _gcpkg_kind _gcpkg_name _gcpkg_outvar)
  string(TOLOWER "${_gcpkg_kind}_${_gcpkg_name}" _gcpkg_fkey)
  string(REGEX REPLACE "[^a-z0-9]" "_" _gcpkg_fkey "${_gcpkg_fkey}")
  string(TOUPPER "${_gcpkg_fkey}" _gcpkg_fkey)
  if(DEFINED GCPKG_FACT_${_gcpkg_fkey})
    set(${_gcpkg_outvar} "${GCPKG_FACT_${_gcpkg_fkey}}")
  else()
    gcpkg_probe_result(${_gcpkg_outvar})
  endif()
endmacro()

macro(check_include_file _gcpkg_a0 _gcpkg_a1)
  set(_gcpkg_req_found FALSE)
  if(CMAKE_REQUIRED_INCLUDES)
    foreach(_gcpkg_incdir ${CMAKE_REQUIRED_INCLUDES})
      if(EXISTS "${_gcpkg_incdir}/${_gcpkg_a0}")
        set(_gcpkg_req_found TRUE)
        break()
      endif()
    endforeach()
  endif()
  if(_gcpkg_req_found)
    set(${_gcpkg_a1} TRUE)
  else()
    gcpkg_fact_lookup(header "${_gcpkg_a0}" ${_gcpkg_a1})
  endif()
endmacro()
macro(check_include_file_cxx _gcpkg_a0 _gcpkg_a1)
  set(_gcpkg_req_found FALSE)
  if(CMAKE_REQUIRED_INCLUDES)
    foreach(_gcpkg_incdir ${CMAKE_REQUIRED_INCLUDES})
      if(EXISTS "${_gcpkg_incdir}/${_gcpkg_a0}")
        set(_gcpkg_req_found TRUE)
        break()
      endif()
    endforeach()
  endif()
  if(_gcpkg_req_found)
    set(${_gcpkg_a1} TRUE)
  else()
    gcpkg_fact_lookup(header "${_gcpkg_a0}" ${_gcpkg_a1})
  endif()
endmacro()
macro(check_function_exists _gcpkg_a0 _gcpkg_a1)
  gcpkg_fact_lookup(func "${_gcpkg_a0}" ${_gcpkg_a1})
endmacro()
macro(check_variable_exists _gcpkg_a0 _gcpkg_a1)
  gcpkg_fact_lookup(symbol "${_gcpkg_a0}" ${_gcpkg_a1})
endmacro()
# A source-compiles / source-runs / try_* check is answered from the result
# table, not from thin air: "does this snippet compile" can be a genuine
# language-level question (googletest asks whether it may use <string_view>, and
# answering "yes" while the library pass compiles at C++14 produced undefined
# references to Matcher<std::string_view>).  The framework answers the platform
# questions itself (check_include_file / check_symbol_exists / check_type_size /
# check_struct_has_member, library availability); everything else has to be a
# declared result, and a port that declares one must be able to point at the
# fact behind it.
macro(check_c_source_compiles _gcpkg_a0 _gcpkg_a1)
  gcpkg_probe_result(${_gcpkg_a1})
endmacro()
macro(check_cxx_source_compiles _gcpkg_a0 _gcpkg_a1)
  gcpkg_probe_result(${_gcpkg_a1})
endmacro()
macro(check_c_source_runs _gcpkg_a0 _gcpkg_a1)
  gcpkg_probe_result(${_gcpkg_a1})
endmacro()
macro(check_cxx_source_runs _gcpkg_a0 _gcpkg_a1)
  gcpkg_probe_result(${_gcpkg_a1})
endmacro()
# Compiler-FLAG checks are the one probe kind that must NOT answer "success" by
# default: "the compiler accepts -X" is not a platform fact, and projects use
# the answer to *add* the flag -- google benchmark's Intel-only "-wd654" was
# added to clang and killed the build the moment this probe said yes.  The
# check stays a lookup in the result table (explicit port/fact value wins,
# otherwise "not available"): not passing an optional flag is harmless, passing
# an unsupported one is not.
macro(check_c_compiler_flag _gcpkg_a0 _gcpkg_a1)
  gcpkg_probe_result(${_gcpkg_a1})
endmacro()
macro(check_cxx_compiler_flag _gcpkg_a0 _gcpkg_a1)
  gcpkg_probe_result(${_gcpkg_a1})
endmacro()
macro(check_fortran_source_compiles _gcpkg_a0 _gcpkg_a1)
  gcpkg_probe_result(${_gcpkg_a1})
endmacro()
macro(check_fortran_source_runs _gcpkg_a0 _gcpkg_a1)
  gcpkg_probe_result(${_gcpkg_a1})
endmacro()
macro(check_fortran_function_exists _gcpkg_a0 _gcpkg_a1)
  gcpkg_probe_result(${_gcpkg_a1})
endmacro()
macro(check_symbol_exists _gcpkg_a0 _gcpkg_a1 _gcpkg_a2)
  gcpkg_fact_lookup(symbol "${_gcpkg_a0}" ${_gcpkg_a2})
endmacro()
macro(check_cxx_symbol_exists _gcpkg_a0 _gcpkg_a1 _gcpkg_a2)
  if("${_gcpkg_a0}" STREQUAL "__cplusplus")
    set(${_gcpkg_a2} TRUE)
  else()
    gcpkg_fact_lookup(symbol "${_gcpkg_a0}" ${_gcpkg_a2})
  endif()
endmacro()
macro(check_source_compiles _gcpkg_a0 _gcpkg_a1 _gcpkg_a2)
  gcpkg_probe_result(${_gcpkg_a2})
endmacro()
macro(check_source_runs _gcpkg_a0 _gcpkg_a1 _gcpkg_a2)
  gcpkg_probe_result(${_gcpkg_a2})
endmacro()
macro(check_compiler_flag _gcpkg_a0 _gcpkg_a1 _gcpkg_a2)
  gcpkg_probe_result(${_gcpkg_a2})
endmacro()
macro(check_linker_flag _gcpkg_a0 _gcpkg_a1 _gcpkg_a2)
  gcpkg_probe_result(${_gcpkg_a2})
endmacro()
macro(check_library_exists _gcpkg_a0 _gcpkg_a1 _gcpkg_a2 _gcpkg_a3)
  gcpkg_probe_result(${_gcpkg_a3})
endmacro()
macro(check_struct_has_member _gcpkg_a0 _gcpkg_a1 _gcpkg_a2 _gcpkg_a3)
  gcpkg_fact_lookup(member "${_gcpkg_a0} ${_gcpkg_a1}" ${_gcpkg_a3})
endmacro()
macro(check_type_size _gcpkg_a0 _gcpkg_a1)
  gcpkg_fact_lookup(type "${_gcpkg_a0}" ${_gcpkg_a1})
  set(HAVE_${_gcpkg_a1} ${${_gcpkg_a1}})
endmacro()
# check_include_files("a.h;b.h;c.h" STDC_HEADERS) -- the multi-header form.
# Answering it from the shared fact table keeps this a table lookup instead of a
# compile: TRUE only if the one probe already saw EVERY header in the list.
# Without this, a library that gates its includes on the result (json-c's
# STDC_HEADERS guards <stdlib.h>/<string.h>) reads FALSE and does not compile at
# all, which then looks like a port bug when the platform fact is simply known.
macro(check_include_files)
  set(_gcpkg_args ${ARGV})
  list(LENGTH _gcpkg_args _gcpkg_nargs)
  if(_gcpkg_nargs LESS 2)
    set(_gcpkg_out_v "")
    set(_gcpkg_hdrs ${_gcpkg_args})
  else()
    math(EXPR _gcpkg_last_idx "${_gcpkg_nargs} - 1")
    list(GET _gcpkg_args ${_gcpkg_last_idx} _gcpkg_out_v)
    list(REMOVE_AT _gcpkg_args ${_gcpkg_last_idx})
    set(_gcpkg_hdrs ${_gcpkg_args})
  endif()
  # an explicitly supplied result (port define / user fact) always wins
  if(_gcpkg_out_v AND "${${_gcpkg_out_v}}" IN_LIST GCPKG_TRUE_RESULTS)
    set(${_gcpkg_out_v} "1")
  elseif(_gcpkg_out_v AND DEFINED ${_gcpkg_out_v}
         AND NOT "${${_gcpkg_out_v}}" STREQUAL "")
    set(${_gcpkg_out_v} "${${_gcpkg_out_v}}")
  else()
    set(_gcpkg_ok TRUE)
    set(_gcpkg_seen FALSE)
    foreach(_gcpkg_h ${_gcpkg_hdrs})
      if(NOT "${_gcpkg_h}" STREQUAL "")
        set(_gcpkg_seen TRUE)
        unset(_gcpkg_r)
        gcpkg_fact_lookup(header "${_gcpkg_h}" _gcpkg_r)
        string(TOLOWER "${_gcpkg_r}" _gcpkg_rl)
        if("${_gcpkg_rl}" STREQUAL "" OR "${_gcpkg_rl}" STREQUAL "0"
           OR "${_gcpkg_rl}" STREQUAL "no" OR "${_gcpkg_rl}" STREQUAL "false")
          set(_gcpkg_ok FALSE)
        endif()
      endif()
    endforeach()
    if(_gcpkg_ok AND _gcpkg_seen)
      set(${_gcpkg_out_v} "1")
    elseif(_gcpkg_out_v)
      set(${_gcpkg_out_v} "")
    endif()
  endif()
endmacro()

# COMPILER_FORCED also means CMake never learned the compiler's real standard
# level, so its feature emulation ("CMAKE_CXX_COMPILE_FEATURES is a fixed list")
# treats cxx_std_20 as already satisfied and emits NO -std= flag at all -- the TU
# then compiles at the compiler's own default (pfr's C++20-only tests silently
# built as C++17 and failed on a static_assert).  Translate the standard
# meta-features into CXX_STANDARD/C_STANDARD, which CMake honours without
# detection, and pass every other feature through to COMPILE_FEATURES exactly
# like the builtin command would.
macro(target_compile_features _gcpkg_tgt)
  set(_gcpkg_vis "PRIVATE")
  get_property(_gcpkg_tgt_type TARGET ${_gcpkg_tgt} PROPERTY TYPE)
  foreach(_gcpkg_f ${ARGN})
    if(_gcpkg_f STREQUAL "PRIVATE" OR _gcpkg_f STREQUAL "PUBLIC"
       OR _gcpkg_f STREQUAL "INTERFACE")
      set(_gcpkg_vis "${_gcpkg_f}")
    elseif(_gcpkg_f MATCHES "^cxx_std_([0-9]+)$")
      # Raise, never lower: a project-wide CMAKE_CXX_STANDARD=17 must not be
      # pulled back to 14 by a library target that only asks for cxx_std_14 --
      # googletest's gtest target asks for 14 while its own test TUs inherited
      # 17 from the global setting, and the C++17-only
      # Matcher<std::string_view> constructors were then defined in a library
      # compiled at 14 and missing at link time.
      if((_gcpkg_vis STREQUAL "PRIVATE" OR _gcpkg_vis STREQUAL "PUBLIC")
         AND NOT _gcpkg_tgt_type STREQUAL "INTERFACE_LIBRARY")
        get_property(_gcpkg_have TARGET ${_gcpkg_tgt} PROPERTY CXX_STANDARD)
        if(NOT _gcpkg_have OR _gcpkg_have LESS ${CMAKE_MATCH_1})
          set_property(TARGET ${_gcpkg_tgt} PROPERTY CXX_STANDARD ${CMAKE_MATCH_1})
          set_property(TARGET ${_gcpkg_tgt} PROPERTY CXX_STANDARD_REQUIRED ON)
        endif()
      endif()
      if(_gcpkg_vis STREQUAL "PUBLIC" OR _gcpkg_vis STREQUAL "INTERFACE")
        set_property(TARGET ${_gcpkg_tgt} APPEND PROPERTY INTERFACE_COMPILE_FEATURES ${_gcpkg_f})
      endif()
    elseif(_gcpkg_f MATCHES "^c_std_([0-9]+)$")
      if((_gcpkg_vis STREQUAL "PRIVATE" OR _gcpkg_vis STREQUAL "PUBLIC")
         AND NOT _gcpkg_tgt_type STREQUAL "INTERFACE_LIBRARY")
        get_property(_gcpkg_have TARGET ${_gcpkg_tgt} PROPERTY C_STANDARD)
        if(NOT _gcpkg_have OR _gcpkg_have LESS ${CMAKE_MATCH_1})
          set_property(TARGET ${_gcpkg_tgt} PROPERTY C_STANDARD ${CMAKE_MATCH_1})
          set_property(TARGET ${_gcpkg_tgt} PROPERTY C_STANDARD_REQUIRED ON)
        endif()
      endif()
      if(_gcpkg_vis STREQUAL "PUBLIC" OR _gcpkg_vis STREQUAL "INTERFACE")
        set_property(TARGET ${_gcpkg_tgt} APPEND PROPERTY INTERFACE_COMPILE_FEATURES ${_gcpkg_f})
      endif()
    else()
      if((_gcpkg_vis STREQUAL "PRIVATE" OR _gcpkg_vis STREQUAL "PUBLIC")
         AND NOT _gcpkg_tgt_type STREQUAL "INTERFACE_LIBRARY")
        set_property(TARGET ${_gcpkg_tgt} APPEND PROPERTY COMPILE_FEATURES ${_gcpkg_f})
      endif()
      if(_gcpkg_vis STREQUAL "PUBLIC" OR _gcpkg_vis STREQUAL "INTERFACE")
        set_property(TARGET ${_gcpkg_tgt} APPEND PROPERTY INTERFACE_COMPILE_FEATURES ${_gcpkg_f})
      endif()
    endif()
  endforeach()
endmacro()

# try_run is a probe too: give the table result, never compile or execute.
function(try_run run_var compile_var)
  if("${compile_var}" IN_LIST GCPKG_TRUE_RESULTS)
    set(${compile_var} TRUE PARENT_SCOPE)
    set(${run_var} 0 PARENT_SCOPE)
  else()
    set(${compile_var} FALSE PARENT_SCOPE)
    set(${run_var} FAILED_TO_RUN PARENT_SCOPE)
  endif()
endfunction()
function(try_compile result_var)
  if("${result_var}" IN_LIST GCPKG_TRUE_RESULTS)
    set(${result_var} TRUE PARENT_SCOPE)
  elseif(DEFINED ${result_var} AND NOT "${${result_var}}" STREQUAL "")
    set(${result_var} "${${result_var}}" PARENT_SCOPE)
  else()
    set(${result_var} FALSE PARENT_SCOPE)
  endif()
endfunction()
]==]
        noTry = util.join(build, "gcpkg-no-try-compile.cmake")
        fs.write(noTry, includeText)
    end
    local baseEnv = o.env
    local env = policy_env(baseEnv)
    local cmd = { "cmake", "-S", o.src, "-B", build,
                  "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
                  "-DCMAKE_INSTALL_PREFIX=" .. (o.prefix or util.join(build, "install")) }
    -- A port may carry its own project include (dependency wiring: a real
    -- find_package() for a source-built port, or a target upstream would
    -- otherwise fetch).  The framework COMPOSES it instead of letting the port
    -- chain-load the no-probe shim itself: BEFORE gets the no-probe shim alone
    -- (it must run before project() and before any find_package), INCLUDE gets
    -- no-probe followed by the port's file.
    local portInclude = defines.CMAKE_PROJECT_INCLUDE
    if portInclude ~= nil and tostring(portInclude) ~= "" and
       tostring(portInclude) ~= noTry then
        local chain = util.join(build, "gcpkg-project-include.cmake")
        local lines = {
            'include("' .. noTry .. '")',
            'include("' .. tostring(portInclude) .. '")',
            "",
        }
        fs.write(chain, table.concat(lines, "\n"))
        defines.CMAKE_PROJECT_INCLUDE = chain
    end
    if disableTry then
        local includeChain = defines.CMAKE_PROJECT_INCLUDE
        cmd[#cmd + 1] = "-DCMAKE_PROJECT_INCLUDE=" ..
                        tostring(includeChain or noTry)
        cmd[#cmd + 1] = "-DCMAKE_PROJECT_INCLUDE_BEFORE=" .. noTry
        -- CMake's own compiler test also uses try_compile.  FORCED makes
        -- CMakeTestCCompiler return immediately instead of launching another
        -- nested project; gcpkg has already selected and validated the compiler.
        cmd[#cmd + 1] = "-DCMAKE_C_COMPILER_FORCED=TRUE"
        cmd[#cmd + 1] = "-DCMAKE_C_COMPILER_WORKS=TRUE"
        cmd[#cmd + 1] = "-DCMAKE_CXX_COMPILER_FORCED=TRUE"
        cmd[#cmd + 1] = "-DCMAKE_CXX_COMPILER_WORKS=TRUE"
    end
    local args = o.args or {}
    local chainloads = {}
    if o.toolchain then chainloads[#chainloads + 1] = o.toolchain end
    if baseEnv then
        local inherited = baseEnv.GCPKG_CHAINLOAD_TOOLCHAIN_FILE
        if inherited and inherited ~= "" then chainloads[#chainloads + 1] = inherited end
    end
    for _, a in ipairs(args) do
        local t = toolchain_from_arg(a)
        if t then chainloads[#chainloads + 1] = t end
    end
    if defines.CMAKE_TOOLCHAIN_FILE then
        chainloads[#chainloads + 1] = tostring(defines.CMAKE_TOOLCHAIN_FILE)
    end
    local cacheChain = cache_toolchain(args)
    if cacheChain then chainloads[#chainloads + 1] = cacheChain end
    local crossArgs = toolchain.cmake_args({
        chainload = chainloads, compiler_from_env = true,
    })
    local policy_set = defines.CMAKE_POLICY_VERSION_MINIMUM ~= nil or
                       (baseEnv and baseEnv.CMAKE_POLICY_VERSION_MINIMUM ~= nil and
                        baseEnv.CMAKE_POLICY_VERSION_MINIMUM ~= "")
    for _, a in ipairs(args) do
        if define_key(a) == "CMAKE_POLICY_VERSION_MINIMUM" then
            policy_set = true
        end
    end
    local policy = cmake_version.policy_arg()
    if policy and not policy_set then
        cmd[#cmd + 1] = policy
    end
    local hasExplicitGen = (o.generator ~= nil and o.generator ~= "") or
                           (defines.CMAKE_MAKE_PROGRAM ~= nil and tostring(defines.CMAKE_MAKE_PROGRAM) ~= "") or
                           (baseEnv and baseEnv.CMAKE_GENERATOR ~= nil and baseEnv.CMAKE_GENERATOR ~= "")
    for _, a in ipairs(args) do
        local s = tostring(a)
        if s == "-G" or s:sub(1, 2) == "-G" then
            hasExplicitGen = true
            break
        end
    end
    -- Prefer Ninja over Unix Makefiles when available: 3-5x faster CMake
    -- generation and full-core parallel saturation with zero recursive make
    -- stalls. Respect an existing CMakeCache.txt generator on reconfigures.
    local effectiveGen = o.generator
    if not hasExplicitGen and not fs.isfile(util.join(build, "CMakeCache.txt")) then
        local pathStr = (env and env.PATH) or os.getenv("PATH") or "/usr/bin:/bin"
        local storeRoot = (os.getenv("GCPKG_STORE") or os.getenv("GCPKG_HOME") or ""):gsub("/+$", "")
        local storePrefix = storeRoot ~= "" and (storeRoot .. "/") or nil
        for dir in tostring(pathStr):gmatch("[^:;]+") do
            local inStore = storePrefix and (dir == storeRoot or dir:sub(1, #storePrefix) == storePrefix)
            if (inStore or not dir:match("^/mnt/[a-zA-Z]/")) and fs.isfile(util.join(dir, "ninja")) then
                effectiveGen = "Ninja"
                break
            end
        end
    end
    if effectiveGen then
        cmd[#cmd + 1] = "-G"
        cmd[#cmd + 1] = effectiveGen
    end
    if o.toolchain and not toolchain.is_cross() then
        cmd[#cmd + 1] = "-DCMAKE_TOOLCHAIN_FILE=" .. o.toolchain
    end
    for _, k in ipairs(util.keys(defines)) do
        cmd[#cmd + 1] = "-D" .. k .. "=" .. tostring(defines[k])
    end
    for _, a in ipairs(args) do
        cmd[#cmd + 1] = tostring(a)
    end
    -- Cross toolchain comes last: dedup_defines keeps it, and it chain-loads
    -- any port/project toolchain instead of dropping dependency injection.
    for _, a in ipairs(crossArgs) do
        cmd[#cmd + 1] = tostring(a)
    end
    local t0 = now_sec()
    exec(dedup_defines(cmd), { cwd = o.src, log = o.log, env = env })
    local secs = now_sec() - t0
    -- CMake reports its own phase split in its output:
    --   -- Configuring done (5.8s)
    --   -- Generating done (117.4s)
    -- Generation only writes build-system files for the whole project (curl:
    -- ~2k test scripts) and probes nothing, so the no-probe budget judges the
    -- CONFIGURE phase, where a stray check_*/try_compile/find_package would
    -- run.  Generation is reported, with its own allowance, so an explosion
    -- there stays visible instead of being blamed on probing.
    local cfg_secs, gen_secs
    if o.log then
        local ok, text = pcall(fs.read, o.log)
        if ok and type(text) == "string" then
            for v in text:gmatch("Configuring done %((%d+%.?%d*)s%)") do
                cfg_secs = tonumber(v)
            end
            for v in text:gmatch("Generating done %((%d+%.?%d*)s%)") do
                gen_secs = tonumber(v)
            end
        end
    end
    local budgeted = cfg_secs or secs
    fs.write(util.join(build, "gcpkg-configure.secs"),
             string.format("%.2f\n", secs))
    fs.write(util.join(build, "gcpkg-configure-phases.txt"),
             string.format("configure=%.2f\ngenerate=%.2f\ntotal=%.2f\n",
                           budgeted, gen_secs or -1, secs))
    local budget = o.configure_budget ~= nil and tonumber(o.configure_budget) or CONFIGURE_BUDGET_SEC
    local log = require("gcpkg.log")
    if cfg_secs and gen_secs then
        log.step(string.format("configure %s: %.1fs configure + %.1fs generate " ..
                               "(total %.1fs; budget %ds applies to configure: no " ..
                               "probe may compile or execute anything there)",
                               build, cfg_secs, gen_secs, secs, budget))
    else
        log.step(string.format("configure %s: %.1fs (budget %ds; no probe may " ..
                               "compile or execute anything here)",
                               build, secs, budget))
    end
    if budget > 0 and budgeted > budget / 2 then
        log.warn(string.format("configure of %s took %.1fs -- already half the " ..
                               "budget; check that nothing here is discovering " ..
                               "the host", build, budgeted))
    end
    if budget > 0 and budgeted > budget then
        error(string.format(
            "gcpkg: configure of %s took %.1fs, over the %ds budget. " ..
            "Something in the configure step is still probing: a check_*() or " ..
            "try_compile() that actually compiles, a find_package() discovery, " ..
            "or upstream scanning the host. Platform facts come from the single " ..
            "gcpkg probe (triplet facts table) -- extend that probe instead of " ..
            "letting configure investigate the machine (or set configure_budget in gcpkg.yaml).",
            build, budgeted, budget))
    end
    return build
end

-- Driver / consumer projects a port generates itself (test suites for
-- header-only libraries, external-project checks) are configured exactly like a
-- real build: through this module, so the no-probe result table, the forced
-- compiler checks, the CMake policy argument and the compiler all come from the
-- framework, and the configure step is timed against the same budget.
-- Ports must not write "cmake -S ... -B ..." by hand -- that is how a port ends
-- up re-declaring framework probe policy.
function M.driver(o)
    local defines = util.merge({ CMAKE_BUILD_TYPE = "Release" }, o.defines or {})
    local build = M.configure {
        src = o.src,
        build_dir = o.build_dir or util.join(o.src, "build"),
        prefix = o.prefix,
        defines = defines,
        -- Extra command-line arguments (a -Dcxxopts_DIR=..., a -C initial
        -- cache, a generator) are the caller's business; gcpkg still supplies
        -- compiler, short-circuit, policy and registry switches itself.
        args = o.args, generator = o.generator, toolchain = o.toolchain,
        exec = o.exec, log = o.log, env = o.env,
    }
    M.build {
        build_dir = build, jobs = o.jobs, targets = o.targets,
        exec = o.exec, log = o.log, env = o.env,
    }
    return build
end

function M.build(o)
    local exec = o.exec or gcpkg.exec
    local build = util.abs(o.build_dir or util.join(o.src, "build"), o.src)
    local cmd = { "cmake", "--build", build, "--parallel",
                  tostring(o.jobs or gcpkg.sys.nproc()) }
    for _, t in ipairs(o.targets or {}) do
        cmd[#cmd + 1] = "--target"
        cmd[#cmd + 1] = t
    end
    for _, a in ipairs(o.build_args or {}) do
        cmd[#cmd + 1] = tostring(a)
    end
    exec(cmd, { cwd = o.src, log = o.log, env = policy_env(o.env) })
    return build
end

function M.install(o)
    local exec = o.exec or gcpkg.exec
    local build = util.abs(o.build_dir or util.join(o.src, "build"), o.src)
    local cmd = { "cmake", "--install", build }
    if o.prefix then
        cmd[#cmd + 1] = "--prefix"
        cmd[#cmd + 1] = o.prefix
    end
    exec(cmd, { cwd = o.src, log = o.log, env = policy_env(o.env) })
    return build
end

function M.all(o)
    local build = M.configure(o)
    o = util.merge(o, { build_dir = build })
    M.build(o)
    M.install(o)
    return { compdb_files = { util.join(build, "compile_commands.json") } }
end

-- Recipe plugin entrypoint: invoked generically by the gcpkg microkernel (`recipe.lua`).
function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.cmake or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local recipeDefines = type(cfg.defines) == "function" and cfg.defines(ctx) or cfg.defines or {}
    local defines = util.merge(mopts.defines or {}, recipeDefines, mopts.override_defines or {})
    local prefixes = h.dependency_prefixes(ctx)
    if #prefixes > 0 and not defines.CMAKE_PREFIX_PATH then
        defines.CMAKE_PREFIX_PATH = table.concat(prefixes, ";")
    end
    if h.build_type then
        defines.CMAKE_BUILD_TYPE = h.build_type
    end
    if opt.pic ~= nil then
        defines.CMAKE_POSITION_INDEPENDENT_CODE = opt.pic and "ON" or "OFF"
    end
    if h.linkage == "shared" then
        defines.BUILD_SHARED_LIBS = "ON"
    elseif h.linkage == "static" then
        defines.BUILD_SHARED_LIBS = "OFF"
    end
    for _, k in ipairs(opt.remove_defines or {}) do
        defines[tostring(k)] = nil
    end
    for k, v in pairs(opt.defines or {}) do
        if v == false or v == "__unset__" then
            defines[tostring(k)] = nil
        else
            defines[tostring(k)] = tostring(v)
        end
    end

    local rawArgs = util.concat(util.deepcopy(cfg.args or {}), h.feature_args, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    for _, k in ipairs(util.keys(mopts.override_defines or {})) do
        args[#args + 1] = "-D" .. tostring(k) .. "=" .. tostring(mopts.override_defines[k])
    end
    if opt.build_type then
        args[#args + 1] = "-DCMAKE_BUILD_TYPE=" .. tostring(h.build_type)
    end
    if opt.pic ~= nil then
        args[#args + 1] = "-DCMAKE_POSITION_INDEPENDENT_CODE=" .. (opt.pic and "ON" or "OFF")
    end
    if opt.linkage == "shared" then
        args[#args + 1] = "-DBUILD_SHARED_LIBS=ON"
    elseif opt.linkage == "static" then
        args[#args + 1] = "-DBUILD_SHARED_LIBS=OFF"
    end
    for _, k in ipairs(util.keys(opt.defines or {})) do
        local v = opt.defines[k]
        if v ~= false and v ~= "__unset__" then
            args[#args + 1] = "-D" .. tostring(k) .. "=" .. tostring(v)
        end
    end

    return M.all {
        src = srcDir,
        build_dir = ctx.build_dir,
        prefix = ctx.prefix,
        exec = ctx.exec,
        log = ctx.log,
        jobs = opt.jobs or cfg.jobs or ctx.jobs,
        env = ctx.env,
        defines = defines,
        args = args,
        targets = opt.targets or cfg.targets,
        build_args = opt.build_args or cfg.build_args,
        no_probe = (opt.cmake_no_probe ~= nil) and opt.cmake_no_probe or cfg.no_probe,
        configure_budget = opt.configure_budget or cfg.configure_budget,
        generator = opt.generator or cfg.generator or ctx.env.GCPKG_CMAKE_GENERATOR
                    or gcpkg.sys.getenv("GCPKG_CMAKE_GENERATOR"),
    }
end

-- Inner project/workspace build entrypoint: invoked generically by `inner.lua`.
function M.run_inner(ctx, opts, compdb, h)
    local files = ctx.inject.files
    local result = M.all {
        src = ctx.project_dir,
        build_dir = util.abs(opts.build_dir or ctx.build_dir or files.build_dir),
        prefix = files.install_prefix,
        exec = ctx.exec, log = ctx.log, jobs = ctx.jobs,
        env = ctx.env,
        args = { "-C", files.cache },
    }
    for _, p in ipairs(result.compdb_files or {}) do compdb[#compdb + 1] = p end
    h.collect_compdb(ctx, opts, compdb)
end

return M
