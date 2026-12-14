-- Zig `cc`/`c++` Hermetic Libc-Floor Compiler Driver Plugin (Boundaries #8, #39, #78).
-- Synthesizes thin `zig-cc` / `zig-cxx` shims strictly inside per-build `buildDir/.gcpkg-shims/`
-- (NEVER global `<store>/bin/`!) to prevent multi-VM concurrency races.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function shquote(s)
    return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local profileApi = scope:use("@profile")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local backingPort = tostring(facts.backing_port or "")
        local binName = tostring(facts.binary_name or "zig")
        local zigDep = backingPort ~= "" and scope:dep(backingPort) or nil
        local isWin = (util.path_sep() == ";")

        local function zig_bin()
            if zigDep and type(zigDep.bin_map) == "table" and zigDep.bin_map[binName] then
                return zigDep.bin_map[binName]
            end
            if zigDep and zigDep.prefix then
                for _, n in ipairs(isWin and { binName .. ".exe", binName } or { binName }) do
                    local cand = util.join(zigDep.prefix, "bin", n)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: " .. binName .. " missing from installed " .. backingPort)
        end

        local function zig_target(prof, opts)
            prof = prof or profileApi.compose(opts)
            local zArch = (facts.arch_aliases or {})[prof.arch] or prof.arch
            if prof.os == "linux" then
                if prof.libc == "musl" then return zArch .. "-linux-musl" end
                local base = zArch .. "-linux-gnu"
                local floor = opts and opts.libc_version
                if floor and floor ~= "" then return base .. "." .. tostring(floor) end
                return base
            end
            local mapped = (facts.os_targets or {})[prof.os] or prof.os
            return zArch .. "-" .. tostring(mapped)
        end

        -- Boundary #8 & #39: Write shims strictly into isolated per-build `buildDir/.gcpkg-shims/`.
        local function prepare_shims(buildDir, prof, opts)
            local zBin = zig_bin()
            local zTgt = zig_target(prof, opts)
            local shimDir = util.join(buildDir, ".gcpkg-shims")
            fs.mkdirs(shimDir)
            local ext = isWin and ".cmd" or ""
            local ccShim = util.join(shimDir, "zig-cc" .. ext)
            local cxxShim = util.join(shimDir, "zig-cxx" .. ext)
            local function write_one(dst, sub)
                if isWin then
                    fs.write(dst, "@echo off\r\n\"" .. zBin:gsub("/", "\\") .. "\" " .. sub .. " -target " .. zTgt .. " %*\r\n")
                else
                    fs.write(dst, "#!/bin/sh\nexec " .. shquote(zBin) .. " " .. sub .. " -target " .. zTgt .. " \"$@\"\n")
                    pcall(fs.chmod, dst, 493)
                end
            end
            write_one(ccShim, "cc")
            write_one(cxxShim, "c++")
            return { cc = ccShim, cxx = cxxShim, zig_target = zTgt }
        end

        local function compile_shared_plugin(opts)
            local zBin = zig_bin()
            local prof = profileApi.compose(opts.profile)
            local isCxx = (opts.lang == "cxx" or opts.std and tostring(opts.std):find("++", 1, true))
            local cmd = { zBin, isCxx and "c++" or "cc", "-target", zig_target(prof, opts), "-shared", "-fPIC", "-O2" }
            for _, d in ipairs(opts.defines or {}) do cmd[#cmd + 1] = "-D" .. tostring(d) end
            for _, inc in ipairs(opts.includes or {}) do cmd[#cmd + 1] = "-I" .. tostring(inc) end
            for _, fl in ipairs(opts.cflags or {}) do cmd[#cmd + 1] = tostring(fl) end
            for _, src in ipairs(opts.sources or {}) do cmd[#cmd + 1] = tostring(src) end
            cmd[#cmd + 1] = "-o"; cmd[#cmd + 1] = tostring(opts.output)
            for _, ld in ipairs(opts.libdirs or {}) do cmd[#cmd + 1] = "-L" .. tostring(ld) end
            for _, rp in ipairs(opts.rpaths or {}) do cmd[#cmd + 1] = "-Wl,-rpath," .. tostring(rp) end
            for _, fl in ipairs(opts.ldflags or {}) do cmd[#cmd + 1] = tostring(fl) end
            for _, lib in ipairs(opts.libs or {}) do
                local s = tostring(lib)
                cmd[#cmd + 1] = (s:sub(1, 1) == "-" or s:find("/", 1, true)) and s or ("-l" .. s)
            end
            scope:exec(cmd, { log = opts.log, clean_env = true })
            return opts.output
        end

        local api = {
            name = "zig",
            abi_family = "clang",
            supports_libc_floor = true,
            facts = facts,
            zig_bin = zig_bin,
            zig_target = zig_target,
            prepare_shims = prepare_shims,
            compiler = function(kind, buildDir, prof, opts)
                if buildDir then
                    local s = prepare_shims(buildDir, prof, opts)
                    return (kind == "cxx" or kind == "c++") and s.cxx or s.cc
                end
                return zig_bin()
            end,
            linker = function() return nil end,
            linker_flags = function() return {} end,
            bintool = function(name) return zig_bin() .. " " .. tostring(name) end,
            build_type_flags = function(bt)
                local map = facts.build_type_flags or {}
                return util.deepcopy(map[tostring(bt or "Release"):lower()] or map.release or { "-O2", "-DNDEBUG" })
            end,
            pic_flag = function() return "-fPIC" end,
            std_flag = function(lang, std)
                if not std or std == "" then return nil end
                local s = tostring(std)
                if s:match("^%-std=") then return s end
                return (lang == "cxx" or lang == "c++") and ("-std=c++" .. s:gsub("^c%+%+", "")) or ("-std=c" .. s:gsub("^c", ""))
            end,
            compile_flags = function(prof, opts) return (prof or profileApi.compose(opts)).compiler_flags(opts) end,
            cxx_abi_flags = function(prof, opts) return (prof or profileApi.compose(opts)).cxx_flags(opts) end,
            abi_link_flags = function(prof, opts)
                prof = prof or profileApi.compose(opts)
                return prof.stdlib == "libc++" and { "-stdlib=libc++" } or {}
            end,
            compile_shared_plugin = compile_shared_plugin,
            compile = function(_, spec)
                local prof = profileApi.compose(spec.profile)
                local outPath = spec.output or util.join(spec.prefix, "lib", "gcpkg-plugins",
                    tostring(spec.name or "plugin"):gsub("[^%w_%-]", "_") .. (prof.shared_ext or ".so"))
                fs.mkdirs(util.dirname(outPath))
                compile_shared_plugin(util.merge(spec, { output = outPath }))
                return { path = outPath, symbol = spec.symbol or spec.entry, abi_mode = spec.abi_mode or "gcpkg_vtable" }
            end,
        }
        return {
            api = api,
            services = {
                c_driver = { zig = { name = "zig", impl = api, priority = 30 } },
                native_plugin_builder = { zig = { name = "zig", impl = api, priority = 30 } },
            },
        }
    end,
}
