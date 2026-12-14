-- Orthogonal Factorized Target Profile Composer (Boundaries #64, #66, #67, #68, #76).
-- Composes `os x arch x libc x stdlib x hw` by delegating to each active factor plugin's
-- own `plugin.lua` methods & `facts.yaml` (ZERO Cartesian triplet tables, ZERO hardcoded
-- glibc/libstdc++ fallbacks, and single `-dM -E` cross-compiler verification that NEVER
-- executes target binaries on the build host!).
local util = require("gcpkg.util")
local abi = require("gcpkg.abi")

local function parse_target_spec(spec)
    if type(spec) == "table" then return util.deepcopy(spec) end
    local out = {}
    local s = util.trim(tostring(spec or ""))
    if s == "" then return out end
    for token in s:gmatch("[^,]+") do
        local k, v = token:match("^%s*([%w_%-]+)%s*=%s*(.-)%s*$")
        if k and v ~= "" then
            if k == "hw" then
                out.hw = out.hw or {}
                out.hw[#out.hw + 1] = v
            elseif k == "api" or k == "api_level" then
                out.api_level = tonumber(v) or v
            elseif k == "page_size" then
                out.page_size = tonumber(v) or v
            else
                out[k] = v
            end
        end
    end
    return out
end

local function synthesize_triples(osFacts, archFacts, libcFacts, opts)
    opts = opts or {}
    local llvmArch = archFacts.llvm_arch or archFacts.arch or "unknown"
    local gnuArch = archFacts.gnu_arch or llvmArch
    local osName = osFacts.os or "unknown"
    local libcName = libcFacts.runtime or "unknown"
    local api = tostring(opts.api_level or osFacts.default_api_level or "")

    -- Honor OS-plugin-provided templates first so brand-new OS plugins (OpenBSD/Haiku/etc.)
    -- need zero changes to `profiles/compose`.
    if osFacts.llvm_triple_template then
        local function subst(tmpl)
            return tostring(tmpl)
                :gsub("{llvm_arch}", llvmArch)
                :gsub("{gnu_arch}", gnuArch)
                :gsub("{libc}", libcName)
                :gsub("{api_level}", api)
                :gsub("{os}", osName)
        end
        return subst(osFacts.llvm_triple_template),
               subst(osFacts.gnu_triple_template or osFacts.llvm_triple_template)
    end

    if osName == "linux" then
        local env = (libcName == "musl") and "musl" or "gnu"
        if archFacts.abi == "eabihf" then env = env .. "eabihf" end
        return llvmArch .. "-unknown-linux-" .. env, gnuArch .. "-linux-" .. env
    elseif osName == "android" then
        local apiNum = (api ~= "" and api) or "29"
        local env = (archFacts.abi == "eabi" or archFacts.abi == "eabihf") and "androideabi" or "android"
        return llvmArch .. "-none-linux-" .. env .. apiNum, gnuArch .. "-linux-" .. env
    elseif osName == "freebsd" then
        return llvmArch .. "-unknown-freebsd", gnuArch .. "-unknown-freebsd"
    elseif osName == "macos" then
        local minOs = opts.macos_version and tostring(opts.macos_version) or ""
        return llvmArch .. "-apple-darwin" .. minOs, gnuArch .. "-apple-darwin"
    elseif osName == "windows" then
        local env = (libcName == "msvcrt") and "gnu" or "msvc"
        return llvmArch .. "-pc-windows-" .. env, gnuArch .. "-w64-mingw32"
    end
    return llvmArch .. "-unknown-" .. osName, gnuArch .. "-unknown-" .. osName
end

return {
    init = function(scope, _)
        local fs = scope:fs()

        local function compose(opts)
            opts = parse_target_spec(opts)
            local osSvc = scope:service("os", opts.os)
            local archSvc = scope:service("arch", opts.arch)
            local libcSvc = scope:service("libc", opts.libc)
            local stdlibSvc = scope:service("stdlib", opts.stdlib)

            if not osSvc or not osSvc.facts then
                error("E_PROFILE_INCOMPLETE: no active @os factor plugin in scope")
            end
            if not archSvc or not archSvc.facts then
                error("E_PROFILE_INCOMPLETE: no active @arch factor plugin in scope")
            end
            if not libcSvc or not libcSvc.facts then
                error("E_PROFILE_INCOMPLETE: no active @libc factor plugin in scope (refusing blind glibc fallback)")
            end
            if not stdlibSvc or not stdlibSvc.facts then
                error("E_PROFILE_INCOMPLETE: no active @stdlib factor plugin in scope (refusing blind libstdc++ fallback)")
            end

            local osF = osSvc.facts
            local archF = archSvc.facts
            local libcF = libcSvc.facts
            local stdlibF = stdlibSvc.facts

            local llvmTriple, gnuTriple = synthesize_triples(osF, archF, libcF, opts)
            local hwList = {}
            local hwServices = {}
            local seenHw = {}
            for _, hName in ipairs(opts.hw or {}) do
                local hn = tostring(hName)
                if not seenHw[hn] then
                    local hSvc = scope:service("hw", hn)
                    if not hSvc then
                        error("E_PROFILE_INCOMPLETE: requested hardware factor '" .. hn .. "' is not in scope")
                    end
                    seenHw[hn] = true
                    hwList[#hwList + 1] = hn
                    hwServices[hn] = hSvc
                end
            end
            table.sort(hwList)

            local defPage = tonumber(osF.default_page_size) or 4096
            local effPage = tonumber(opts.page_size) or defPage
            local idParts = {
                tostring(osF.os),
                tostring(archF.arch),
                tostring(libcF.runtime),
                tostring(stdlibF.runtime),
            }
            if opts.api_level then idParts[#idParts + 1] = "api" .. tostring(opts.api_level) end
            if opts.macos_version and opts.macos_version ~= "" then idParts[#idParts + 1] = "macos" .. tostring(opts.macos_version) end
            if effPage ~= defPage then idParts[#idParts + 1] = "pg" .. tostring(effPage) end
            if opts.isa and opts.isa ~= "" then idParts[#idParts + 1] = tostring(opts.isa) end
            for _, h in ipairs(hwList) do idParts[#idParts + 1] = h end
            local profileId = table.concat(idParts, "-")

            local flatFacts = {
                os = osF.os,
                kernel = osF.kernel,
                userland = osF.userland,
                posix = osF.posix == true,
                binfmt = osF.binfmt,
                arch = archF.arch,
                family = archF.family,
                bits = archF.bits,
                endian = archF.endian,
                arch_abi = archF.abi,
                libc = libcF.runtime,
                stdlib = stdlibF.runtime,
                api_level = opts.api_level or osF.default_api_level,
                page_size = opts.page_size or osF.default_page_size or 4096,
                isa = opts.isa or archF.default_isa,
            }

            return {
                id = profileId,
                os = osF.os,
                kernel = osF.kernel,
                posix = osF.posix == true,
                binfmt = osF.binfmt,
                arch = archF.arch,
                family = archF.family,
                bits = archF.bits,
                endian = archF.endian,
                libc = libcF.runtime,
                stdlib = stdlibF.runtime,
                hw = hwList,
                llvm_triple = opts.triple or llvmTriple,
                gnu_triple = gnuTriple,
                cmake_system_name = osF.cmake_system_name or osF.cmake_system or osF.os,
                cmake_system_processor = archF.cmake_processor or archF.arch,
                meson_cpu_family = archF.meson_cpu_family or archF.family or archF.arch,
                shared_ext = osF.shared_ext or ".so",
                static_ext = osF.static_ext or ".a",
                exe_ext = osF.exe_ext or "",
                rpath_style = osF.rpath_style,
                page_size = flatFacts.page_size,
                facts = flatFacts,
                -- Delegate active factor plugin methods directly to callers
                os_plugin = osSvc,
                arch_plugin = archSvc,
                libc_plugin = libcSvc,
                stdlib_plugin = stdlibSvc,
                hw_plugins = hwServices,
                compiler_flags = function(flagOpts)
                    local flags = {}
                    if archSvc.compiler_flags then
                        local isaArg = (type(flagOpts) == "table" and flagOpts.isa)
                            or (type(flagOpts) == "string" and flagOpts)
                            or opts.isa
                        for _, f in ipairs(archSvc.compiler_flags(isaArg) or {}) do
                            flags[#flags + 1] = f
                        end
                    end
                    return flags
                end,
                cxx_flags = function(flagOpts)
                    local flags = {}
                    if stdlibSvc.cxx_flags then
                        for _, f in ipairs(stdlibSvc.cxx_flags(flagOpts or opts) or {}) do
                            flags[#flags + 1] = f
                        end
                    end
                    return flags
                end,
                link_flags = function(flagOpts)
                    local flags = {}
                    if libcSvc.link_flags then
                        for _, f in ipairs(libcSvc.link_flags(flagOpts or opts) or {}) do
                            flags[#flags + 1] = f
                        end
                    end
                    if stdlibSvc.link_flags then
                        for _, f in ipairs(stdlibSvc.link_flags(flagOpts or opts) or {}) do
                            flags[#flags + 1] = f
                        end
                    end
                    return flags
                end,
                rpath_flags = function(relDir)
                    if osSvc.rpath_flags then return osSvc.rpath_flags(relDir) end
                    return {}
                end,
            }
        end

        local probeSeq = 0
        -- Single `-dM -E` static cross-compiler verification (Boundary #68):
        -- NEVER compiles or executes target binaries on the build host!
        local function verify_compiler_macros(ccPath, extraFlags, workDir, profOpts)
            if not ccPath or ccPath == "" then
                error("E_PROFILE_VERIFY: explicit compiler path required for macro verification")
            end
            local prof = compose(profOpts)
            probeSeq = probeSeq + 1
            local emptyC = util.join(workDir, string.format(".gcpkg_probe_empty_%d_%d.c", os.time(), probeSeq))
            fs.mkdirs(workDir)
            fs.write(emptyC, "\n")
            local cmd = { ccPath }
            for _, fl in ipairs(extraFlags or {}) do cmd[#cmd + 1] = fl end
            cmd[#cmd + 1] = "-dM"
            cmd[#cmd + 1] = "-E"
            cmd[#cmd + 1] = "-x"
            cmd[#cmd + 1] = "c"
            cmd[#cmd + 1] = emptyC
            local okCap, out, code, err = pcall(function()
                return scope:capture(cmd, { cwd = workDir, clean_env = true })
            end)
            pcall(fs.rm, emptyC)
            if not okCap then
                return false, "compiler macro probe error: " .. tostring(out)
            end
            if code ~= 0 then
                return false, "compiler macro probe failed (exit " .. tostring(code) .. "): " .. tostring(err or "")
            end
            local macros = {}
            for _, line in ipairs(util.lines(out or "")) do
                local k, v = line:match("^#define%s+([%w_]+)%s*(.*)$")
                if k then macros[k] = (v == "" and "1" or v) end
            end
            if prof.os_plugin and prof.os_plugin.verify_macros then
                local ok, err = prof.os_plugin.verify_macros(macros)
                if not ok then return false, "OS macro check failed: " .. tostring(err) end
            end
            if prof.arch_plugin and prof.arch_plugin.verify_macros then
                local ok, err = prof.arch_plugin.verify_macros(macros)
                if not ok then return false, "Arch macro check failed: " .. tostring(err) end
            end
            return true, macros
        end

        local function cmake_defines(prof)
            prof = prof or compose()
            return {
                "-DCMAKE_SYSTEM_NAME=" .. tostring(prof.cmake_system_name),
                "-DCMAKE_SYSTEM_PROCESSOR=" .. tostring(prof.cmake_system_processor),
            }
        end

        local function probe_host(opts)
            local prof = compose(opts)
            local hostAbi = abi.probe_host(scope, opts)
            return {
                profile = prof,
                abi = hostAbi,
            }
        end

        local api = {
            parse_target_spec = parse_target_spec,
            compose = compose,
            verify_compiler_macros = verify_compiler_macros,
            cmake_defines = cmake_defines,
            probe_host = probe_host,
        }
        return {
            api = api,
            services = {
                profile = {
                    compose = { name = "compose", impl = api, priority = 10 },
                },
            },
        }
    end,
}
