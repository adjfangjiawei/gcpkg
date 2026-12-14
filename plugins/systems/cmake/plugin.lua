-- CMake Build-System Plugin (Boundaries #5, #39, #49, #78).
-- Architectural guarantees:
--   - Resolves `cmake` & `ninja` strictly from installed ports in scope (or caller `o.cmake`/`o.ninja`
--     in `[rules_only]` bootstrap mode). ZERO host `/usr/bin` leakage, ZERO `<store>/bin/` wrappers!
--   - Automatically injects `CMAKE_POLICY_VERSION_MINIMUM=3.5` for CMake >= 4 (Boundary #78).
--   - Deduplicates `-DNAME=VALUE` flags preserving the last explicit override.
--   - Uses orthogonal `c-toolchain` + `@profile` for cross-compilation (no Cartesian triplet files).
--   - ZERO `CANON_*` legacy variables!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local log = require("gcpkg.log")

local function define_key(arg)
    local key = tostring(arg):match("^%-D([^=]+)=")
    if not key then return nil end
    return key:match("^([%w_]+)") or key
end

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

local function cmake_quote(s)
    return tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"')
end

local function cmake_args_list(list)
    local out = {}
    for _, v in ipairs(util.uniq(list or {})) do
        out[#out + 1] = '"' .. cmake_quote(v) .. '"'
    end
    return table.concat(out, " ")
end

local function find_dep_bin(fs, dep, names)
    if not dep then return nil end
    if type(dep.bin_map) == "table" then
        for _, n in ipairs(names) do
            if dep.bin_map[n] and fs.isfile(dep.bin_map[n]) then return dep.bin_map[n] end
        end
    end
    if dep.prefix then
        for _, n in ipairs(names) do
            local cand = util.join(dep.prefix, "bin", n)
            if fs.isfile(cand) then return cand end
        end
    end
    return nil
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local tc = scope:use("plugins/toolchain/c-toolchain")
        local isWin = (util.path_sep() == ";")

        local npPath = util.join(manifest.prefix, "share", "gcpkg", "no_probe.yaml")
        local npData = fs.isfile(npPath) and (yaml.parse(fs.read(npPath) or "") or {}) or {}
        local versionCache = {}

        local function resolve_cmake(o)
            if o and type(o.cmake) == "string" and o.cmake ~= "" then return o.cmake end
            local dep = scope:dep("ports/cmake--kitware")
            local bin = find_dep_bin(fs, dep, isWin and { "cmake.exe", "cmake" } or { "cmake" })
            if bin then return bin end
            if o and type(o.ctx_dep) == "function" then
                local cdep = o.ctx_dep("ports/cmake--kitware")
                local cbin = find_dep_bin(fs, cdep, isWin and { "cmake.exe", "cmake" } or { "cmake" })
                if cbin then return cbin end
            end
            error("E_HOST_TOOL_FORBIDDEN: cmake binary not found in installed ports/cmake--kitware")
        end

        local function resolve_ninja(o)
            if o and type(o.ninja) == "string" and o.ninja ~= "" then return o.ninja end
            local dep = scope:dep("ports/ninja--ninja-build")
            local bin = find_dep_bin(fs, dep, isWin and { "ninja.exe", "ninja" } or { "ninja" })
            if bin then return bin end
            if o and type(o.ctx_dep) == "function" then
                local cdep = o.ctx_dep("ports/ninja--ninja-build")
                local cbin = find_dep_bin(fs, cdep, isWin and { "ninja.exe", "ninja" } or { "ninja" })
                if cbin then return cbin end
            end
            return nil
        end

        local function cmake_major(cmakeBin, env)
            if versionCache[cmakeBin] ~= nil then return versionCache[cmakeBin] end
            local out, code = scope:capture({ cmakeBin, "--version" }, { env = env, clean_env = true })
            local maj = 0
            if code == 0 and type(out) == "string" then
                maj = tonumber(out:match("cmake version (%d+)") or "") or 0
            end
            versionCache[cmakeBin] = maj
            return maj
        end

        local function policy_version(cmakeBin, env)
            return cmake_major(cmakeBin, env) >= 4 and "3.5" or nil
        end

        local function policy_env(cmakeBin, base)
            local pv = policy_version(cmakeBin, base)
            if not pv then return util.deepcopy(base or {}) end
            if base and base.CMAKE_POLICY_VERSION_MINIMUM and base.CMAKE_POLICY_VERSION_MINIMUM ~= "" then
                return util.deepcopy(base)
            end
            return util.merge(base or {}, { CMAKE_POLICY_VERSION_MINIMUM = pv })
        end

        local function toolchain_lines(opts)
            opts = opts or {}
            local prof = opts.profile or tc.target_profile(opts)
            local cc = opts.cc or tc.compiler("cc")
            local cxx = opts.cxx or tc.compiler("cxx")
            local cFlags = tc.compile_flags(prof, opts)
            local cxxAbi = tc.cxx_abi_flags(prof, opts)
            local ldParts = util.concat(cFlags, tc.linker_flags(), tc.abi_link_flags(prof, opts))
            local lines = {
                "set(GCPKG_TARGET_TRIPLE \"" .. cmake_quote(prof.llvm_triple) .. "\")",
                "set(CMAKE_SYSTEM_NAME \"" .. cmake_quote(prof.cmake_system_name) .. "\")",
                "set(CMAKE_SYSTEM_PROCESSOR \"" .. cmake_quote(prof.cmake_system_processor) .. "\")",
            }
            if prof.os == "android" then
                local abiName = (npData.android_abi_map or {})[prof.arch] or prof.arch
                local api = tostring((prof.facts and prof.facts.api_level) or 29)
                lines[#lines + 1] = "set(CMAKE_SYSTEM_VERSION \"" .. api .. "\")"
                lines[#lines + 1] = "set(CMAKE_ANDROID_API \"" .. api .. "\")"
                lines[#lines + 1] = "set(CMAKE_ANDROID_ARCH_ABI \"" .. cmake_quote(abiName) .. "\")"
                lines[#lines + 1] = "set(ANDROID_PLATFORM \"android-" .. api .. "\")"
                lines[#lines + 1] = "set(ANDROID_ABI \"" .. cmake_quote(abiName) .. "\")"
            end
            local function compBlock(var, envVar, realVar, fallback)
                if not opts.compiler_from_env then
                    return { "set(" .. var .. " \"" .. cmake_quote(fallback) .. "\")" }
                end
                return {
                    "if(NOT \"$ENV{" .. envVar .. "}\" STREQUAL \"\" AND NOT \"$ENV{" .. realVar .. "}\" STREQUAL \"\")",
                    "  set(" .. var .. " \"$ENV{" .. envVar .. "}\")",
                    "else()",
                    "  set(" .. var .. " \"" .. cmake_quote(fallback) .. "\")",
                    "endif()",
                }
            end
            for _, l in ipairs(compBlock("CMAKE_C_COMPILER", "CC", "GCPKG_CC_REAL", cc)) do lines[#lines + 1] = l end
            for _, l in ipairs(compBlock("CMAKE_CXX_COMPILER", "CXX", "GCPKG_CXX_REAL", cxx)) do lines[#lines + 1] = l end
            if tc.compiler_family() == "clang" then
                lines[#lines + 1] = "set(CMAKE_C_COMPILER_TARGET \"" .. cmake_quote(prof.llvm_triple) .. "\")"
                lines[#lines + 1] = "set(CMAKE_CXX_COMPILER_TARGET \"" .. cmake_quote(prof.llvm_triple) .. "\")"
            end
            if opts.sysroot and opts.sysroot ~= "" then
                lines[#lines + 1] = "set(CMAKE_SYSROOT \"" .. cmake_quote(opts.sysroot) .. "\")"
                lines[#lines + 1] = "set(CMAKE_FIND_ROOT_PATH \"" .. cmake_quote(opts.sysroot) .. "\")"
                lines[#lines + 1] = "set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)"
                lines[#lines + 1] = "set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)"
                lines[#lines + 1] = "set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)"
                lines[#lines + 1] = "set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)"
            end
            local cText = util.trim(table.concat(cFlags, " "))
            local cxxText = util.trim(table.concat(util.concat(cFlags, cxxAbi), " "))
            local ldText = util.trim(table.concat(ldParts, " "))
            lines[#lines + 1] = "set(CMAKE_C_FLAGS_INIT \"" .. cmake_quote(cText) .. "\")"
            lines[#lines + 1] = "set(CMAKE_CXX_FLAGS_INIT \"" .. cmake_quote(cxxText) .. "\")"
            lines[#lines + 1] = "set(CMAKE_EXE_LINKER_FLAGS_INIT \"" .. cmake_quote(ldText) .. "\")"
            lines[#lines + 1] = "set(CMAKE_SHARED_LINKER_FLAGS_INIT \"" .. cmake_quote(ldText) .. "\")"
            lines[#lines + 1] = "set(CMAKE_MODULE_LINKER_FLAGS_INIT \"" .. cmake_quote(ldText) .. "\")"
            for _, cl in ipairs(opts.chainload or {}) do
                if type(cl) == "string" and cl ~= "" and cl ~= opts.path then
                    lines[#lines + 1] = "if(EXISTS \"" .. cmake_quote(cl) .. "\")"
                    lines[#lines + 1] = "  include(\"" .. cmake_quote(cl) .. "\")"
                    lines[#lines + 1] = "endif()"
                end
            end
            return lines
        end

        local function write_no_probe_shim(buildDir, defines)
            local function buildFeatureBlocks(prefix, entries)
                local lines, refs = {}, {}
                for _, e in ipairs(entries or {}) do
                    local varName = "CMAKE_" .. prefix .. tostring(e.std) .. "_COMPILE_FEATURES"
                    refs[#refs + 1] = "  ${" .. varName .. "}"
                    lines[#lines + 1] = "set(" .. varName .. " " .. table.concat(e.features or {}, " ") .. ")"
                end
                lines[#lines + 1] = "set(CMAKE_" .. prefix .. "_COMPILE_FEATURES\n" .. table.concat(refs, "\n") .. ")"
                return table.concat(lines, "\n") .. "\n"
            end

            local trueResults = {}
            for _, k in ipairs(util.keys(defines or {})) do
                local v = tostring(defines[k])
                if v == "TRUE" or v == "true" or v == "1" or v == "ON" or v == "YES" then
                    trueResults[#trueResults + 1] = k
                end
            end
            local trCfg = npData.true_results or {}
            local function addList(list)
                for _, it in ipairs(list or {}) do trueResults[#trueResults + 1] = it end
            end
            addList(trCfg.always)
            local fam = tc.compiler_family()
            if fam == "clang" or fam == "gcc" then addList(trCfg.clang_or_gcc) end
            addList(trCfg.cxx11)
            addList(trCfg.cxx17)

            local chunks = {
                buildFeatureBlocks("C", npData.c_compile_features),
                buildFeatureBlocks("CXX", npData.cxx_compile_features),
                "set(CMAKE_C_STANDARD_COMPUTED_DEFAULT 17)\nset(CMAKE_C_STANDARD_DEFAULT 17)\n",
                "set(CMAKE_CXX_STANDARD_COMPUTED_DEFAULT 17)\nset(CMAKE_CXX_STANDARD_DEFAULT 17)\n",
                "if(GCPKG_PROJECT_SHIM_LOADED)\n  return()\nendif()\nset(GCPKG_PROJECT_SHIM_LOADED TRUE)\n",
                "set(GCPKG_TRUE_RESULTS\n  " .. table.concat(util.uniq(trueResults), "\n  ") .. "\n)\n",
                "if(NOT TARGET Threads::Threads)\n  add_library(Threads::Threads INTERFACE IMPORTED)\n",
                "  if(UNIX)\n    set_target_properties(Threads::Threads PROPERTIES INTERFACE_COMPILE_OPTIONS \"-pthread\" INTERFACE_LINK_LIBRARIES \"-pthread\")\n  endif()\nendif()\n",
                "set(Threads_FOUND TRUE)\n",
            }
            for _, modName in ipairs(npData.check_modules or {}) do
                chunks[#chunks + 1] = "include(" .. tostring(modName) .. " OPTIONAL)\n"
            end
            chunks[#chunks + 1] = [[
macro(gcpkg_probe_result _v)
  if("${_v}" IN_LIST GCPKG_TRUE_RESULTS)
    set(${_v} TRUE)
  elseif(DEFINED ${_v})
    set(${_v} "${${_v}}")
  else()
    set(${_v} FALSE)
  endif()
endmacro()
macro(check_c_compiler_flag _f _v)
  gcpkg_probe_result(${_v})
endmacro()
macro(check_cxx_compiler_flag _f _v)
  gcpkg_probe_result(${_v})
endmacro()
macro(check_compiler_flag _l _f _v)
  gcpkg_probe_result(${_v})
endmacro()
macro(check_linker_flag _l _f _v)
  gcpkg_probe_result(${_v})
endmacro()
]]
            local shimPath = util.join(buildDir, "gcpkg-no-try-compile.cmake")
            fs.write(shimPath, table.concat(chunks, ""))
            return shimPath
        end

        local function configure(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local src = assert(o.src, "cmake.configure: missing src")
            local build = o.build_dir or util.join(src, "build")
            fs.mkdirs(build)

            local cmakeBin = resolve_cmake(o)
            local prof = o.profile or tc.target_profile(o)
            local env = policy_env(cmakeBin, o.env)
            local defines = util.deepcopy(type(o.defines) == "table" and o.defines or {})
            for k, v in pairs(npData.default_defines or {}) do
                if defines[k] == nil then defines[k] = v end
            end
            if defines.CMAKE_DISABLE_FIND_PACKAGE_Git == nil then
                defines.CMAKE_DISABLE_FIND_PACKAGE_Git = "ON"
                defines.GIT_EXECUTABLE = ""
            end
            local ldFlags = tc.linker_flags()
            if #ldFlags > 0 then
                local ldText = table.concat(ldFlags, " ")
                for _, k in ipairs(npData.linker_flag_vars or {}) do
                    if defines[k] == nil then
                        defines[k] = ldText
                    elseif not tostring(defines[k]):find("-fuse-ld=", 1, true) then
                        defines[k] = util.trim(tostring(defines[k]) .. " " .. ldText)
                    end
                end
            end
            if defines.PKG_CONFIG_EXECUTABLE == nil and env.PKG_CONFIG and fs.isfile(env.PKG_CONFIG) then
                defines.PKG_CONFIG_EXECUTABLE = env.PKG_CONFIG
            end

            local useDestdir = (not isWin and type(o.final_prefix) == "string"
                                and o.final_prefix:sub(1, 1) == "/" and o.final_prefix ~= o.prefix
                                and o.use_destdir ~= false)
            local cfgPrefix = useDestdir and o.final_prefix or tostring(o.prefix or util.join(build, "install"))
            local cmd = {
                cmakeBin, "-S", src, "-B", build,
                "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
                "-DCMAKE_INSTALL_PREFIX=" .. cfgPrefix,
            }

            if o.no_probe == true then
                local shim = write_no_probe_shim(build, defines)
                local portInclude = defines.CMAKE_PROJECT_INCLUDE
                if portInclude and tostring(portInclude) ~= "" and tostring(portInclude) ~= shim then
                    local chain = util.join(build, "gcpkg-project-include.cmake")
                    fs.write(chain, 'include("' .. cmake_quote(shim) .. '")\ninclude("' .. cmake_quote(portInclude) .. '")\n')
                    defines.CMAKE_PROJECT_INCLUDE = chain
                else
                    defines.CMAKE_PROJECT_INCLUDE = shim
                end
                cmd[#cmd + 1] = "-DCMAKE_PROJECT_INCLUDE_BEFORE=" .. shim
                cmd[#cmd + 1] = "-DCMAKE_C_COMPILER_FORCED=TRUE"
                cmd[#cmd + 1] = "-DCMAKE_C_COMPILER_WORKS=TRUE"
                cmd[#cmd + 1] = "-DCMAKE_CXX_COMPILER_FORCED=TRUE"
                cmd[#cmd + 1] = "-DCMAKE_CXX_COMPILER_WORKS=TRUE"
            end

            local pv = policy_version(cmakeBin, env)
            if pv and defines.CMAKE_POLICY_VERSION_MINIMUM == nil then
                cmd[#cmd + 1] = "-DCMAKE_POLICY_VERSION_MINIMUM=" .. pv
            end

            local args = o.args or {}
            local hasExplicitGen = (o.generator and o.generator ~= "") or (defines.CMAKE_MAKE_PROGRAM and defines.CMAKE_MAKE_PROGRAM ~= "")
            for _, a in ipairs(args) do
                local s = tostring(a)
                if s == "-G" or s:sub(1, 2) == "-G" then hasExplicitGen = true; break end
            end
            local effectiveGen = o.generator
            if not hasExplicitGen and not fs.isfile(util.join(build, "CMakeCache.txt")) then
                local ninjaBin = resolve_ninja(o)
                if ninjaBin then
                    effectiveGen = "Ninja"
                    defines.CMAKE_MAKE_PROGRAM = defines.CMAKE_MAKE_PROGRAM or ninjaBin
                end
            end
            if effectiveGen and effectiveGen ~= "" then
                cmd[#cmd + 1] = "-G"
                cmd[#cmd + 1] = effectiveGen
            end

            local cross = tc.is_cross(prof, o.host_facts)
            if cross then
                local tcPath = util.join(build, "gcpkg-cross-toolchain.cmake")
                local chainloads = {}
                if o.toolchain then chainloads[#chainloads + 1] = o.toolchain end
                if defines.CMAKE_TOOLCHAIN_FILE then chainloads[#chainloads + 1] = defines.CMAKE_TOOLCHAIN_FILE end
                fs.write(tcPath, "# Generated by gcpkg plugins/systems/cmake\n" ..
                    table.concat(toolchain_lines({
                        profile = prof,
                        compiler_from_env = true,
                        sysroot = o.sysroot,
                        chainload = chainloads,
                        path = tcPath,
                    }), "\n") .. "\n")
                defines.CMAKE_TOOLCHAIN_FILE = tcPath
            else
                if o.toolchain then defines.CMAKE_TOOLCHAIN_FILE = o.toolchain end
                -- Explicitly pin active declared toolchain compilers on native builds too
                -- (prevents accidental host PATH compiler pickup when ports call `cmake.all` directly!).
                if defines.CMAKE_C_COMPILER == nil then
                    local okC, ccBin = pcall(tc.compiler, "cc")
                    if okC and type(ccBin) == "string" and ccBin ~= "" then defines.CMAKE_C_COMPILER = ccBin end
                end
                if defines.CMAKE_CXX_COMPILER == nil then
                    local okX, cxxBin = pcall(tc.compiler, "cxx")
                    if okX and type(cxxBin) == "string" and cxxBin ~= "" then defines.CMAKE_CXX_COMPILER = cxxBin end
                end
            end

            for _, k in ipairs(util.keys(defines)) do
                cmd[#cmd + 1] = "-D" .. k .. "=" .. tostring(defines[k])
            end
            for _, a in ipairs(args) do
                cmd[#cmd + 1] = tostring(a)
            end

            local t0 = os.time()
            exec(dedup_defines(cmd), { cwd = src, log = o.log, env = env })
            local secs = os.time() - t0
            local budget = tonumber(o.configure_budget) or tonumber(npData.configure_budget_sec) or 30
            if budget > 0 and secs > budget then
                log.warn(string.format("cmake configure of %s took %ds (budget %ds)", build, secs, budget))
            end
            return build
        end

        local function build_step(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local cmakeBin = resolve_cmake(o)
            local build = o.build_dir or util.join(assert(o.src, "cmake.build: missing src/build_dir"), "build")
            local cmd = { cmakeBin, "--build", build }
            if o.jobs then
                cmd[#cmd + 1] = "--parallel"
                cmd[#cmd + 1] = tostring(o.jobs)
            end
            for _, t in ipairs(o.targets or {}) do
                cmd[#cmd + 1] = "--target"
                cmd[#cmd + 1] = tostring(t)
            end
            for _, a in ipairs(o.build_args or {}) do
                cmd[#cmd + 1] = tostring(a)
            end
            exec(cmd, { cwd = o.src or build, log = o.log, env = policy_env(cmakeBin, o.env) })
            return build
        end

        local function move_tree_contents(srcDir, dstDir)
            if not fs.isdir(srcDir) then return end
            fs.mkdirs(dstDir)
            for _, name in ipairs(fs.listdir(srcDir) or {}) do
                local s = util.join(srcDir, name)
                local d = util.join(dstDir, name)
                if not fs.rename(s, d) then
                    if fs.is_symlink(s) then
                        local tgt = fs.readlink(s)
                        if tgt then fs.symlink(tgt, d) end
                        fs.rm(s)
                    elseif fs.isdir(s) then
                        move_tree_contents(s, d)
                        fs.rm(s)
                    else
                        fs.copy(s, d)
                        fs.rm(s)
                    end
                end
            end
        end

        local function install_step(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local cmakeBin = resolve_cmake(o)
            local build = o.build_dir or util.join(assert(o.src, "cmake.install: missing src/build_dir"), "build")
            local useDestdir = (not isWin and type(o.final_prefix) == "string"
                                and o.final_prefix:sub(1, 1) == "/" and o.final_prefix ~= o.prefix
                                and o.use_destdir ~= false)
            if useDestdir and o.prefix then
                local destRoot = util.join(build, ".gcpkg-destdir")
                if fs.isdir(destRoot) then fs.rm(destRoot) end
                fs.mkdirs(destRoot)
                local instEnv = util.merge(policy_env(cmakeBin, o.env), { DESTDIR = destRoot })
                exec({ cmakeBin, "--install", build }, { cwd = o.src or build, log = o.log, env = instEnv })
                move_tree_contents(destRoot .. o.final_prefix, o.prefix)
                pcall(fs.rm, destRoot)
                return build
            end
            local cmd = { cmakeBin, "--install", build }
            if o.prefix then
                cmd[#cmd + 1] = "--prefix"
                cmd[#cmd + 1] = o.prefix
            end
            exec(cmd, { cwd = o.src or build, log = o.log, env = policy_env(cmakeBin, o.env) })
            return build
        end

        local function all(o)
            local build = configure(o)
            local nextO = util.merge(o, { build_dir = build })
            build_step(nextO)
            if o.skip_install ~= true then
                install_step(nextO)
            end
            local cdb = util.join(build, "compile_commands.json")
            return { compdb_files = fs.isfile(cdb) and { cdb } or {} }
        end

        local function run_recipe(spec, ctx, h)
            local opt = ctx.options or {}
            local mopts = ctx.manifest_options or {}
            local cfg = spec.cmake or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and (util.isabs(cfg.source) and cfg.source or util.join(ctx.src, cfg.source)) or ctx.src)
            local recipeDefines = type(cfg.defines) == "function" and cfg.defines(ctx) or cfg.defines or {}
            local defines = util.merge(mopts.defines or {}, recipeDefines, mopts.override_defines or {})
            local prefixes = h.dependency_prefixes(ctx)
            if #prefixes > 0 and not defines.CMAKE_PREFIX_PATH then
                defines.CMAKE_PREFIX_PATH = table.concat(prefixes, ";")
            end
            if h.build_type then defines.CMAKE_BUILD_TYPE = h.build_type end
            if opt.pic ~= nil then defines.CMAKE_POSITION_INDEPENDENT_CODE = opt.pic and "ON" or "OFF" end
            if h.linkage == "shared" then defines.BUILD_SHARED_LIBS = "ON"
            elseif h.linkage == "static" then defines.BUILD_SHARED_LIBS = "OFF" end
            for _, k in ipairs(opt.remove_defines or {}) do defines[tostring(k)] = nil end
            for k, v in pairs(opt.defines or {}) do
                if v == false or v == "__unset__" then defines[tostring(k)] = nil
                else defines[tostring(k)] = tostring(v) end
            end
            local rawArgs = util.concat(util.deepcopy(cfg.args or {}), h.feature_args or {}, mopts.override_args or {})
            local args = h.apply_args(rawArgs, opt)
            return all({
                src = srcDir,
                build_dir = ctx.build_dir,
                prefix = ctx.prefix,
                final_prefix = ctx.final_prefix or ctx.logical_prefix,
                use_destdir = cfg.use_destdir,
                exec = ctx.exec,
                ctx_dep = ctx.dep,
                host_facts = ctx.host_facts,
                profile = ctx.target_facts and tc.target_profile(ctx.target_facts) or nil,
                log = ctx.log,
                jobs = opt.jobs or cfg.jobs or ctx.jobs,
                env = ctx.env,
                defines = defines,
                args = args,
                targets = opt.targets or cfg.targets,
                build_args = opt.build_args or cfg.build_args,
                no_probe = (opt.cmake_no_probe ~= nil) and opt.cmake_no_probe or cfg.no_probe,
                configure_budget = opt.configure_budget or cfg.configure_budget,
                generator = opt.generator or cfg.generator,
                skip_install = cfg.skip_install,
            })
        end

        local function emit_header_export(ctx, meta)
            local h = meta.header or {}
            local libdir = meta.libdir
            local incdir = meta.incdir
            local slug = meta.slug
            local cleanVer = meta.version or "0.1.0"
            local storePrefixDir = util.dirname(ctx.prefix)
            local function relocPath(p)
                local sp = tostring(p):gsub("\\", "/")
                local base = tostring(storePrefixDir):gsub("\\", "/") .. "/"
                if sp:sub(1, #base) == base then
                    return "${_IMPORT_PREFIX}/../" .. sp:sub(#base + 1)
                end
                return sp
            end
            local cmIncs = { "${_IMPORT_PREFIX}/include" }
            for _, di in ipairs(meta.dep_includes or {}) do
                if di ~= incdir then cmIncs[#cmIncs + 1] = relocPath(di) end
            end
            local extra = ""
            if #(meta.defines or {}) > 0 then
                extra = extra .. "\n      INTERFACE_COMPILE_DEFINITIONS \"" .. table.concat(meta.defines, ";") .. "\""
            end
            if #(meta.dep_libdirs or {}) > 0 then
                local dirs = {}
                for _, dl in ipairs(meta.dep_libdirs) do dirs[#dirs + 1] = relocPath(dl) end
                extra = extra .. "\n      INTERFACE_LINK_DIRECTORIES \"" .. table.concat(dirs, ";") .. "\""
            end
            if #(meta.dep_libs or {}) > 0 then
                extra = extra .. "\n      INTERFACE_LINK_LIBRARIES \"" .. table.concat(meta.dep_libs, ";") .. "\""
            end
            local function writeCfg(pkgName, tgtName, aliasTgt)
                local cmakeDir = util.join(libdir, "cmake", pkgName)
                local cfgFile = util.join(cmakeDir, pkgName .. "Config.cmake")
                if fs.isfile(cfgFile) then return end
                fs.mkdirs(cmakeDir)
                local guard = "_GCPKG_" .. pkgName:upper():gsub("[^A-Z0-9]", "_") .. "_LOADED"
                local aliasBlock = ""
                if aliasTgt and aliasTgt ~= tgtName then
                    aliasBlock = string.format(
                        "  if(NOT TARGET %s)\n    add_library(%s INTERFACE IMPORTED)\n" ..
                        "    set_target_properties(%s PROPERTIES\n      INTERFACE_INCLUDE_DIRECTORIES \"%s\"%s\n    )\n  endif()\n",
                        aliasTgt, aliasTgt, aliasTgt, table.concat(cmIncs, ";"), extra)
                end
                fs.write(cfgFile, string.format([[
get_property(_gcpkg_loaded GLOBAL PROPERTY %s)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY %s TRUE)
  get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
  get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
  get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
  get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
  if(NOT TARGET %s)
    add_library(%s INTERFACE IMPORTED)
    set_target_properties(%s PROPERTIES
      INTERFACE_INCLUDE_DIRECTORIES "%s"%s
    )
  endif()
%sendif()
]], guard, guard, tgtName, tgtName, tgtName, table.concat(cmIncs, ";"), extra, aliasBlock))
                fs.write(util.join(cmakeDir, pkgName .. "ConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
  if(PACKAGE_FIND_VERSION STREQUAL PACKAGE_VERSION)
    set(PACKAGE_VERSION_EXACT TRUE)
  endif()
endif()
]], cleanVer))
            end
            local cmPkg = h.cmake_package or slug
            local cmTgt = h.cmake_target or (cmPkg .. "::" .. cmPkg)
            writeCfg(cmPkg, cmTgt, slug .. "::" .. slug)
            if cmPkg ~= slug then writeCfg(slug, slug .. "::" .. slug, cmTgt) end
        end

        local function inject_prepare(ictx)
            local dir, f, files, h = ictx.dir, ictx.flags, ictx.files, ictx.helpers
            local tcFile = util.join(dir, "gcpkg-toolchain.cmake")
            local cacheFile = util.join(dir, "gcpkg-cache.cmake")
            local wrapper = util.join(dir, isWin and "gcpkg-cmake.cmd" or "gcpkg-cmake.sh")
            local env = {
                GCPKG_CMAKE_TOOLCHAIN_FILE = tcFile,
                GCPKG_CMAKE_CACHE_FILE = cacheFile,
                GCPKG_CMAKE_PREFIX_PATH = h.semicolon(f.prefixes),
                CMAKE_PREFIX_PATH = h.semicolon(f.prefixes),
                CMAKE_INSTALL_PREFIX = files.install_prefix,
                CMAKE_EXPORT_COMPILE_COMMANDS = "ON",
                CMAKE_TOOLCHAIN_FILE = tcFile,
            }
            local okBin, cmakeBin = pcall(resolve_cmake)
            if okBin and cmakeBin then
                local pv = policy_version(cmakeBin, env)
                if pv then env.CMAKE_POLICY_VERSION_MINIMUM = pv end
            end
            local envLines = {
                "export GCPKG_CMAKE_TOOLCHAIN_FILE=" .. h.shquote(tcFile),
                "export GCPKG_CMAKE_CACHE_FILE=" .. h.shquote(cacheFile),
                "export GCPKG_CMAKE_PREFIX_PATH=" .. h.shquote(h.semicolon(f.prefixes)),
                "export CMAKE_PREFIX_PATH=" .. h.shquote(h.semicolon(f.prefixes)) .. "${CMAKE_PREFIX_PATH:+;$CMAKE_PREFIX_PATH}",
                "export CMAKE_INSTALL_PREFIX=" .. h.shquote(files.install_prefix),
                "export CMAKE_EXPORT_COMPILE_COMMANDS=ON",
                "export CMAKE_TOOLCHAIN_FILE=" .. h.shquote(tcFile),
            }
            if env.CMAKE_POLICY_VERSION_MINIMUM then
                envLines[#envLines + 1] = "export CMAKE_POLICY_VERSION_MINIMUM=" .. h.shquote(env.CMAKE_POLICY_VERSION_MINIMUM)
            end
            return {
                files = { toolchain = tcFile, cache = cacheFile, cmake_wrapper = wrapper },
                env = env,
                env_lines = envLines,
                make_vars = {
                    GCPKG_CMAKE_PREFIX_PATH = h.semicolon(f.prefixes),
                    GCPKG_TOOLCHAIN_FILE = tcFile,
                    GCPKG_CMAKE_CACHE_FILE = cacheFile,
                },
            }
        end

        -- Boundary #78: ZERO `CANON_*` legacy variables!
        local function inject_write(ictx)
            local f, files, h = ictx.flags, ictx.files, ictx.helpers
            local prof = tc.target_profile(ictx.target_facts)
            local tcFlags = table.concat(tc.compile_flags(prof), " ")
            local cxxAbiFlags = table.concat(tc.cxx_abi_flags(prof), " ")
            local ldFlags = table.concat(util.concat(tc.linker_flags(), tc.abi_link_flags(prof)), " ")
            local initCFlags = util.trim((f.cppflags or "") .. " " .. tcFlags)
            local initCxxFlags = util.trim(initCFlags .. " " .. cxxAbiFlags)
            local initLDFlags = util.trim((f.ldflags or "") .. " " .. tcFlags .. " " .. ldFlags)

            local out = {
                "# Generated by gcpkg (plugins/systems/cmake) -- hermetic toolchain injection.",
                "set(GCPKG_ROOT \"" .. cmake_quote(files.root) .. "\")",
                "set(GCPKG_INJECT_DIR \"" .. cmake_quote(files.dir) .. "\")",
                "set(GCPKG_TARGET_PROFILE \"" .. cmake_quote(prof.id) .. "\")",
                "set(GCPKG_INSTALL_PREFIX \"" .. cmake_quote(files.install_prefix) .. "\")",
                "set(GCPKG_DEPS_JSON \"" .. cmake_quote(files.deps) .. "\")",
                "set(GCPKG_PREFIXES " .. cmake_args_list(f.prefixes) .. ")",
                "set(GCPKG_INCLUDE_DIRS " .. cmake_args_list(f.includes) .. ")",
                "set(GCPKG_LIBRARY_DIRS " .. cmake_args_list(f.libdirs) .. ")",
                "set(GCPKG_DEFINITIONS " .. cmake_args_list(f.defines) .. ")",
                "set(GCPKG_LINK_LIBRARIES " .. cmake_args_list(f.libs) .. ")",
            }
            if files.conan then
                out[#out + 1] = "set(GCPKG_CONAN_JSON \"" .. cmake_quote(files.conan) .. "\")"
                out[#out + 1] = "set(CONAN_DEPS_JSON \"" .. cmake_quote(files.conan) .. "\")"
            end
            if #(f.prefixes or {}) > 0 then
                out[#out + 1] = "list(INSERT CMAKE_PREFIX_PATH 0 " .. cmake_args_list(f.prefixes) .. ")"
            end
            out[#out + 1] = "set(CMAKE_FIND_PACKAGE_PREFER_CONFIG TRUE)"
            out[#out + 1] = "set(CMAKE_C_FLAGS_INIT \"" .. cmake_quote(initCFlags) .. "\")"
            out[#out + 1] = "set(CMAKE_CXX_FLAGS_INIT \"" .. cmake_quote(initCxxFlags) .. "\")"
            out[#out + 1] = "set(CMAKE_EXE_LINKER_FLAGS_INIT \"" .. cmake_quote(initLDFlags) .. "\")"
            out[#out + 1] = "set(CMAKE_SHARED_LINKER_FLAGS_INIT \"" .. cmake_quote(initLDFlags) .. "\")"
            out[#out + 1] = "set(CMAKE_MODULE_LINKER_FLAGS_INIT \"" .. cmake_quote(initLDFlags) .. "\")"
            out[#out + 1] = "set(ENV{PKG_CONFIG_PATH} \"" .. cmake_quote(h.colon(f.pkgconfig_dirs)) .. "\")"
            out[#out + 1] = "if(DEFINED GCPKG_CHAINLOAD_TOOLCHAIN_FILE AND EXISTS \"${GCPKG_CHAINLOAD_TOOLCHAIN_FILE}\")"
            out[#out + 1] = "  include(\"${GCPKG_CHAINLOAD_TOOLCHAIN_FILE}\")"
            out[#out + 1] = "endif()"
            fs.write(files.toolchain, table.concat(out, "\n") .. "\n")

            local cacheOut = {
                "# Generated by gcpkg (plugins/systems/cmake) -- inject with `cmake -C gcpkg-cache.cmake`.",
                "set(CMAKE_TOOLCHAIN_FILE \"" .. cmake_quote(files.toolchain) .. "\" CACHE FILEPATH \"gcpkg injection\" FORCE)",
                "set(CMAKE_PREFIX_PATH \"" .. cmake_quote(h.semicolon(f.prefixes)) .. "\" CACHE STRING \"gcpkg prefixes\" FORCE)",
                "set(CMAKE_INSTALL_PREFIX \"" .. cmake_quote(files.install_prefix) .. "\" CACHE PATH \"gcpkg prefix\" FORCE)",
                "set(CMAKE_EXPORT_COMPILE_COMMANDS ON CACHE BOOL \"gcpkg compdb\" FORCE)",
            }
            fs.write(files.cache, table.concat(cacheOut, "\n") .. "\n")
            local okBin, cmakeBin = pcall(resolve_cmake)
            local cmdBin = (okBin and cmakeBin) or "cmake"
            local body = isWin
                and ("call \"" .. files.env .. "\"\r\n\"" .. cmdBin .. "\" -C \"" .. files.cache .. "\" %*")
                or (". " .. h.shquote(files.env) .. "\nexec " .. h.shquote(cmdBin) .. " -C " .. h.shquote(files.cache) .. " \"$@\"\n")
            h.write_wrapper(files.cmake_wrapper, body)
            return { executables = { files.cmake_wrapper } }
        end

        local function run_inner(ctx, opts, compdb, h)
            local files = ctx.inject.files
            local result = all({
                src = ctx.project_dir,
                build_dir = opts.build_dir or ctx.build_dir or files.build_dir,
                prefix = files.install_prefix,
                exec = ctx.exec,
                log = ctx.log,
                jobs = ctx.jobs,
                env = ctx.env,
                args = { "-C", files.cache },
            })
            for _, p in ipairs(result.compdb_files or {}) do compdb[#compdb + 1] = p end
            if h and h.collect_compdb then h.collect_compdb(ctx, opts, compdb) end
        end

        local function detect_version(srcDir)
            local cm = fs.isfile(util.join(srcDir, "CMakeLists.txt")) and fs.read(util.join(srcDir, "CMakeLists.txt")) or nil
            if cm then
                return cm:match("project%s*%([^%)]-VERSION%s+([%d%.]+)")
                    or cm:match("CMAKE_PROJECT_VERSION%s+([%d%.]+)")
            end
            return nil
        end

        local api = {
            name = "cmake",
            priority = 10,
            markers = { "CMakeLists.txt" },
            resolve_cmake = resolve_cmake,
            policy_version = policy_version,
            policy_env = policy_env,
            configure = configure,
            build = build_step,
            install = install_step,
            all = all,
            driver = function(o)
                local b = configure(util.merge({ defines = { CMAKE_BUILD_TYPE = "Release" } }, o))
                build_step(util.merge(o, { build_dir = b }))
                return b
            end,
            run_recipe = run_recipe,
            run_inner = run_inner,
            emit_header_export = emit_header_export,
            inject_prepare = inject_prepare,
            inject_write = inject_write,
            toolchain_lines = toolchain_lines,
            detect_version = detect_version,
            relocatable_patterns = function()
                local rp = npData.relocatable_patterns or {}
                return {
                    subdirs = util.deepcopy(rp.subdirs or { "lib/cmake", "lib64/cmake", "share/cmake" }),
                    extensions = util.deepcopy(rp.extensions or { "%.cmake$" }),
                }
            end,
            translate_option = function(def, val, isOverridden, res)
                if not def.define then return false end
                local k = tostring(def.define)
                local v = (type(val) == "boolean") and tostring(val and (def.on_value or "ON") or (def.off_value or "OFF")) or tostring(val)
                res.defines = res.defines or {}
                res.override_defines = res.override_defines or {}
                res.defines[k] = v
                if isOverridden then res.override_defines[k] = v end
                return true
            end,
            describe_option = function(def)
                return def.define and ("-D" .. tostring(def.define)) or nil
            end,
        }

        return {
            api = api,
            services = {
                build_systems = {
                    cmake = { name = "cmake", impl = api, priority = 10 },
                },
            },
        }
    end,
}
