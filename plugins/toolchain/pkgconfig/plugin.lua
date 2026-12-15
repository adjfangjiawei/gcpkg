-- Store Package `.pc` Generator & Isolated `pkgconf` Wrapper (Boundaries #2, #39, #47, #49).
-- Strictly separated from `plugins/channels/pkgconfig` (foreign host importer).
-- ALWAYS emits pure relocatable `prefix=${pcfiledir}/../..` `.pc` files and places
-- per-build `gcpkg-pkg-config` wrappers strictly in `ctx.build_dir/.gcpkg-bin/` (NEVER `<store>/bin/`!).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function shquote(s)
    return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local backingPort = tostring(facts.backing_port or "")
        local pcDep = backingPort ~= "" and scope:dep(backingPort) or nil
        local isWin = (util.path_sep() == ";")

        local function pkgconf_bin()
            local names = facts.binary_names or {}
            if pcDep and type(pcDep.bin_map) == "table" then
                for _, name in ipairs(names) do
                    if pcDep.bin_map[name] and fs.isfile(pcDep.bin_map[name]) then
                        return pcDep.bin_map[name]
                    end
                end
            end
            if pcDep and pcDep.prefix then
                local exts = isWin and { ".exe", "" } or { "" }
                for _, name in ipairs(names) do
                    for _, ext in ipairs(exts) do
                        local cand = util.join(pcDep.prefix, "bin", name .. ext)
                        if fs.isfile(cand) then return cand end
                    end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: pkgconf missing from installed " .. backingPort)
        end

        local function discover_dirs(manifests, fsApi)
            local cfs = fsApi or fs
            local dirs = {}
            for _, m in ipairs(manifests or {}) do
                if m and m.prefix then
                    for _, sub in ipairs(facts.pc_subdirs or {}) do
                        local d = util.join(m.prefix, sub)
                        if cfs.isdir(d) then dirs[#dirs + 1] = d end
                    end
                end
            end
            return util.uniq(dirs)
        end

        -- Pure relocatable `.pc` emitter (Boundary #49: `prefix=${pcfiledir}/../..`!).
        local function write_pc(opts)
            local pcDir = util.join(opts.prefix, "lib", "pkgconfig")
            fs.mkdirs(pcDir)
            local lines = {
                "prefix=${pcfiledir}/../..",
                "exec_prefix=${prefix}",
                "libdir=${exec_prefix}/lib",
                "includedir=${prefix}/include",
                "",
                "Name: " .. tostring(opts.name),
                "Description: " .. tostring(opts.description or opts.name),
                "Version: " .. tostring(opts.version or "0.0.0"),
            }
            if type(opts.requires) == "table" and #opts.requires > 0 then
                lines[#lines + 1] = "Requires: " .. table.concat(opts.requires, " ")
            end
            if type(opts.requires_private) == "table" and #opts.requires_private > 0 then
                lines[#lines + 1] = "Requires.private: " .. table.concat(opts.requires_private, " ")
            end
            local libsPart = {}
            if type(opts.libs) == "table" and #opts.libs > 0 then
                if not opts.no_self_libdir then libsPart[#libsPart + 1] = "-L${libdir}" end
                for _, l in ipairs(opts.libs) do
                    local s = tostring(l)
                    libsPart[#libsPart + 1] = s:sub(1, 1) == "-" and s or ("-l" .. s)
                end
            end
            lines[#lines + 1] = "Libs: " .. table.concat(libsPart, " ")
            if type(opts.libs_private) == "table" and #opts.libs_private > 0 then
                lines[#lines + 1] = "Libs.private: " .. table.concat(opts.libs_private, " ")
            end
            local cflags = opts.cflags
            if type(cflags) == "table" then
                cflags = table.concat(cflags, " ")
            elseif not cflags or cflags == "" then
                cflags = "-I${includedir}"
            end
            lines[#lines + 1] = "Cflags: " .. tostring(cflags)
            local outPath = util.join(pcDir, tostring(opts.pc_name or opts.name) .. ".pc")
            fs.write(outPath, table.concat(lines, "\n") .. "\n")
            return outPath
        end

        -- Boundary #39: Per-build isolated pkg-config wrapper inside `buildDir/.gcpkg-bin/`.
        local function prepare_env(buildDir, depManifests, fsApi)
            local real = pkgconf_bin()
            local sep = util.path_sep()
            local dirs = discover_dirs(depManifests, fsApi)
            local dirStr = table.concat(dirs, sep)
            if dirStr == "" then
                -- Prevent pkgconf from falling back to host `/usr/lib/pkgconfig` when empty!
                local emptyPc = util.join(buildDir, ".gcpkg-empty-pc")
                fs.mkdirs(emptyPc)
                dirStr = emptyPc
            end
            local binDir = util.join(buildDir, ".gcpkg-bin")
            fs.mkdirs(binDir)
            local wrapper = util.join(binDir, isWin and "gcpkg-pkg-config.cmd" or "gcpkg-pkg-config")
            if isWin then
                fs.write(wrapper, "@echo off\r\n\"" .. real:gsub("/", "\\") .. "\" %*\r\n")
            else
                fs.write(wrapper, "#!/bin/sh\nexec " .. shquote(real) .. " \"$@\"\n")
                pcall(fs.chmod, wrapper, 493)
            end
            return {
                PKG_CONFIG = wrapper,
                PKG_CONFIG_LIBDIR = dirStr,
                PKG_CONFIG_PATH = dirStr,
                PKG_CONFIG_ALLOW_SYSTEM_CFLAGS = "1",
                PKG_CONFIG_ALLOW_SYSTEM_LIBS = "1",
            }, wrapper, dirs
        end

        local api = {
            pkgconf_bin = pkgconf_bin,
            discover_dirs = discover_dirs,
            write_pc = write_pc,
            prepare_env = prepare_env,
        }
        return {
            api = api,
            services = { pkgconfig = { store = { name = "store", impl = api, priority = 10 } } },
        }
    end,
}
