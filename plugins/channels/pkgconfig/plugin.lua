-- Foreign Host pkg-config Importer Channel (Boundaries #2, #43, #47, #79).
-- Strictly separated from `plugins/toolchain/pkgconfig` (which owns Store `.pc` generation
-- and depends on `ports/pkgconf`). This plugin ONLY imports external host `pkgconfig:<name>`
-- using explicitly declared `sys-ports/pkg-config-cli` (ZERO bare `/usr/bin/pkg-config`!),
-- accepts both string package names and channel spec tables `{ package = ... }`, and projects
-- ONLY package-matched headers, libraries, and relocatable `.pc` into `<ctx.prefix>`
-- (NEVER leaks bare `/usr/include` or `/usr/lib`!).
local util = require("gcpkg.util")
local version = require("gcpkg.version")

local SYSTEM_BARE_DIRS = {
    ["/usr/include"] = true,
    ["/usr/local/include"] = true,
    ["/include"] = true,
    ["/usr/lib"] = true,
    ["/usr/lib64"] = true,
    ["/usr/local/lib"] = true,
    ["/lib"] = true,
    ["/lib64"] = true,
}

local function is_bare_system_dir(d)
    local norm = tostring(d or ""):gsub("\\", "/"):gsub("/+$", "")
    if SYSTEM_BARE_DIRS[norm] then return true end
    if norm:match("^/usr/include/[%w_]+%-linux%-gnu$") then return true end
    if norm:match("^/usr/lib/[%w_]+%-linux%-gnu$") then return true end
    return false
end

local function parse_flags(flags)
    local includes, libdirs, libs, defines, others = {}, {}, {}, {}, {}
    local tokens = util.shellsplit(flags or "")
    local i = 1
    while i <= #tokens do
        local f = tokens[i]
        if f == "-I" and tokens[i + 1] then includes[#includes + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-I" and #f > 2 then includes[#includes + 1] = f:sub(3); i = i + 1
        elseif f == "-D" and tokens[i + 1] then defines[#defines + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-D" and #f > 2 then defines[#defines + 1] = f:sub(3); i = i + 1
        elseif f == "-L" and tokens[i + 1] then libdirs[#libdirs + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-L" and #f > 2 then libdirs[#libdirs + 1] = f:sub(3); i = i + 1
        elseif f == "-l" and tokens[i + 1] then libs[#libs + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-l" and #f > 2 then libs[#libs + 1] = f:sub(3); i = i + 1
        else others[#others + 1] = f; i = i + 1 end
    end
    return util.uniq(includes), util.uniq(libdirs), util.uniq(libs), util.uniq(defines), others
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/pkg-config-cli")

        local function pc_bin()
            if cli and type(cli.bin_map) == "table" then
                if cli.bin_map["pkg-config"] then return cli.bin_map["pkg-config"] end
                if cli.bin_map.pkgconf then return cli.bin_map.pkgconf end
            end
            if cli and cli.prefix then
                for _, n in ipairs({ "pkg-config", "pkgconf", "pkg-config.exe", "pkgconf.exe" }) do
                    local cand = util.join(cli.prefix, "bin", n)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: pkg-config/pkgconf missing from installed sys-ports/pkg-config-cli")
        end

        local function pc_var(bin, name, var)
            local out, code = scope:capture({ bin, "--variable=" .. var, "--", name }, { clean_env = true })
            if code == 0 and out then
                local v = util.trim(out)
                if v ~= "" then return v end
            end
            return nil
        end

        local function resolve(ctx, pkgSpec, opts)
            opts = opts or {}
            local specTbl = type(pkgSpec) == "table" and pkgSpec or {}
            local name = type(pkgSpec) == "table"
                and (pkgSpec.package or pkgSpec.pkgconfig or pkgSpec.name)
                or pkgSpec
            if type(name) ~= "string" or util.trim(name) == "" or name:match("^%-") then
                error("channels/pkgconfig: invalid package name: " .. tostring(name))
            end
            name = util.trim(name)

            local bin = pc_bin()
            local flags, code = scope:capture({ bin, "--cflags", "--libs", "--", name }, { clean_env = true })
            if code ~= 0 then
                error("E_EXTERNAL_TOOL_MISSING: channels/pkgconfig cannot resolve host package '" .. name .. "'")
            end
            local verOut, vCode = scope:capture({ bin, "--modversion", "--", name }, { clean_env = true })
            local ver = (vCode == 0 and verOut) and util.trim(verOut) or "system"
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and ver ~= "system" and not version.satisfies(ver, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: pkgconfig '" .. name .. "' version " .. ver
                      .. " violates " .. tostring(verRange))
            end

            local includes, libdirs, libs, defines, others = parse_flags(flags)
            local pcIncDir = pc_var(bin, name, "includedir")
            local pcLibDir = pc_var(bin, name, "libdir")
            local pcFileDir = pc_var(bin, name, "pcfiledir")

            local candLibDirs = util.deepcopy(libdirs)
            if pcLibDir and fs.isdir(pcLibDir) then candLibDirs[#candLibDirs + 1] = pcLibDir end
            for _, d in ipairs({ "/usr/lib/x86_64-linux-gnu", "/usr/lib/aarch64-linux-gnu", "/usr/lib64", "/usr/lib", "/usr/local/lib" }) do
                if fs.isdir(d) then candLibDirs[#candLibDirs + 1] = d end
            end
            candLibDirs = util.uniq(candLibDirs)

            local candIncDirs = util.deepcopy(includes)
            if pcIncDir and fs.isdir(pcIncDir) then candIncDirs[#candIncDirs + 1] = pcIncDir end
            for _, d in ipairs({ "/usr/include/x86_64-linux-gnu", "/usr/include/aarch64-linux-gnu", "/usr/include", "/usr/local/include" }) do
                if fs.isdir(d) then candIncDirs[#candIncDirs + 1] = d end
            end
            candIncDirs = util.uniq(candIncDirs)

            -- Collect strictly package-owned files for shadow projection into `<ctx.prefix>` (NEVER bare /usr/include!).
            local ownedFiles = {}
            local seenOwned = {}
            local function add_owned(p)
                if p and p ~= "" and fs.isfile(p) and not seenOwned[p] then
                    seenOwned[p] = true
                    ownedFiles[#ownedFiles + 1] = p
                end
            end
            local function add_owned_dir(dir)
                if dir and fs.isdir(dir) then
                    for _, rel in ipairs(fs.walk_files(dir) or {}) do
                        add_owned(util.join(dir, rel))
                    end
                end
            end

            -- 1. `.pc` file itself
            if pcFileDir then
                local pcFile = util.join(pcFileDir, name .. ".pc")
                add_owned(pcFile)
            end

            -- 2. Libraries declared by `-l<lib>`
            for _, lib in ipairs(libs) do
                for _, ld in ipairs(candLibDirs) do
                    for _, candName in ipairs({
                        "lib" .. lib .. ".so",
                        "lib" .. lib .. ".dylib",
                        "lib" .. lib .. ".a",
                        lib .. ".lib",
                    }) do
                        local p = util.join(ld, candName)
                        if fs.isfile(p) or fs.is_symlink(p) then
                            add_owned(p)
                        end
                    end
                end
            end

            -- 3. Headers: explicit `specTbl.headers`, dedicated non-system `-I` dirs, or package-stem headers
            if type(specTbl.headers) == "table" and #specTbl.headers > 0 then
                for _, hRel in ipairs(specTbl.headers) do
                    for _, id in ipairs(candIncDirs) do
                        local p = util.join(id, hRel)
                        if fs.isdir(p) then add_owned_dir(p) else add_owned(p) end
                    end
                end
            else
                -- Dedicated non-bare include dirs (e.g. Homebrew Cellar, /usr/include/foo-1.0)
                for _, id in ipairs(includes) do
                    if not is_bare_system_dir(id) and fs.isdir(id) then
                        add_owned_dir(id)
                    end
                end
                if pcIncDir and not is_bare_system_dir(pcIncDir) and fs.isdir(pcIncDir) then
                    add_owned_dir(pcIncDir)
                end
                -- Package-stem header matching inside standard system include dirs
                local stems = {}
                local function add_stem(s)
                    s = tostring(s or ""):lower():gsub("^lib", "")
                    if s ~= "" and not util.contains(stems, s) then stems[#stems + 1] = s end
                end
                add_stem(name)
                for _, l in ipairs(libs) do add_stem(l) end
                -- Well-known header aliases for core C libraries whose header stem differs from lib stem
                local STEM_ALIASES = {
                    z = { "zlib", "zconf" },
                    zlib = { "zlib", "zconf" },
                    bz2 = { "bzlib" },
                    bzip2 = { "bzlib" },
                    crypto = { "openssl" },
                    ssl = { "openssl" },
                    openssl = { "openssl" },
                    brotlidec = { "brotli" },
                    brotlicommon = { "brotli" },
                    ssh2 = { "libssh2" },
                    ["pcre2-8"] = { "pcre2" },
                }
                local extraStems = {}
                for _, st in ipairs(stems) do
                    for _, al in ipairs(STEM_ALIASES[st] or {}) do
                        if not util.contains(extraStems, al) then extraStems[#extraStems + 1] = al end
                    end
                end
                for _, al in ipairs(extraStems) do
                    if not util.contains(stems, al) then stems[#stems + 1] = al end
                end
                for _, id in ipairs(candIncDirs) do
                    if fs.isdir(id) then
                        for _, st in ipairs(stems) do
                            local sub = util.join(id, st)
                            if fs.isdir(sub) then add_owned_dir(sub) end
                            for _, entry in ipairs(fs.listdir(id) or {}) do
                                local low = entry:lower()
                                if low:match("%.h$") and (low == st .. ".h" or low:sub(1, #st + 1) == st .. "_" or low:sub(1, #st + 1) == st .. "-") then
                                    add_owned(util.join(id, entry))
                                end
                            end
                        end
                    end
                end
            end

            local projected
            if ctx and ctx.prefix and #ownedFiles > 0 then
                projected = ext.project_package_files(ctx, ownedFiles, opts)
            else
                projected = {
                    scope = "system",
                    portable = false,
                    includes = {},
                    libdirs = {},
                    binaries = {},
                    bin_map = {},
                    libs = {},
                    liveness_paths = {},
                }
            end

            -- Merge parsed link libraries/defines while NEVER leaking bare `/usr/include` or `/usr/lib`.
            local safeIncs = projected.includes or {}
            if #safeIncs == 0 then
                for _, d in ipairs(includes) do
                    if not is_bare_system_dir(d) then safeIncs[#safeIncs + 1] = d end
                end
            end
            local safeLibDirs = projected.libdirs or {}
            if #safeLibDirs == 0 then
                for _, d in ipairs(libdirs) do
                    if not is_bare_system_dir(d) then safeLibDirs[#safeLibDirs + 1] = d end
                end
            end

            projected.actual_version = ver
            projected.external_origin = pcFileDir and util.join(pcFileDir, name .. ".pc") or ("pkgconfig:" .. name)
            projected.channel = { provider = "plugins/channels/pkgconfig", package = name, raw_version = ver }
            projected.system_effects = { "pkgconfig:" .. name }
            projected.includes = util.uniq(safeIncs)
            projected.libdirs = util.uniq(safeLibDirs)
            projected.libs = (#libs > 0) and util.uniq(libs) or (projected.libs or {})
            projected.defines = util.uniq(defines)
            projected.link_flags = others
            projected.host_provenance = {
                channel = "plugins/channels/pkgconfig",
                ownership = "referenced",
                requested_packages = { name },
                referenced_packages = { name },
                installed_packages = {},
                transitive_installed = {},
                host_paths_never_delete = true,
            }
            return projected
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/pkgconfig") then
                return nil
            end
            local okBin, bin = pcall(pc_bin)
            if not okBin then return { ok = false, reason = "host pkg-config CLI vanished" } end
            local pkg = tostring(m.channel.package or "")
            local verOut, vCode = scope:capture({ bin, "--modversion", "--", pkg }, { clean_env = true })
            if vCode ~= 0 then
                return { ok = false, reason = "pkgconfig package '" .. pkg .. "' is no longer present on host" }
            end
            local curVer = util.trim(verOut or "")
            if m.channel.raw_version and m.channel.raw_version ~= "system" and curVer ~= m.channel.raw_version then
                return { ok = false, reason = "pkgconfig package '" .. pkg .. "' version drifted ("
                                              .. tostring(m.channel.raw_version) .. " -> " .. curVer .. ")" }
            end
            return { ok = true }
        end

        local function probe_binding(_, pkgSpec)
            local name = type(pkgSpec) == "table"
                and (pkgSpec.package or pkgSpec.pkgconfig or pkgSpec.name)
                or pkgSpec
            if type(name) ~= "string" or util.trim(name) == "" or name:match("^%-") then
                return { installed = false }
            end
            name = util.trim(name)
            local okBin, bin = pcall(pc_bin)
            if not okBin then return { installed = false } end
            local verOut, vCode = scope:capture({ bin, "--modversion", "--", name }, { clean_env = true })
            if vCode ~= 0 then return { installed = false } end
            local ver = util.trim(verOut or "")
            local pcFileDir = pc_var(bin, name, "pcfiledir")
            return {
                installed = true,
                actual_version = ver ~= "" and ver or "system",
                origin = pcFileDir and util.join(pcFileDir, name .. ".pc") or ("pkgconfig:" .. name),
            }
        end

        local api = { name = "pkgconfig", resolve = resolve, install = resolve, probe_binding = probe_binding, parse_flags = parse_flags }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = { channel = { pkgconfig = { name = "pkgconfig", impl = api, priority = 50 } } },
        }
    end,
}
