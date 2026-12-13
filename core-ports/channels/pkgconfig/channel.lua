-- Install channel & ecosystem plugin: pkgconfig (`core-ports/channels/pkgconfig/channel.lua`).
--
-- Owns ALL pkg-config (.pc) resolution, `.pc` file generation (`write_pkgconfig`),
-- direct-scope `restrict_pkgconfig` wrapper, `PKG_CONFIG_PATH` / `PKG_CONFIG_SYSROOT_DIR`
-- dependency & cross-toolchain env hooks, header-only `.pc` export, injection symlink
-- aggregation, and relocatable `.pc` patterns so the microkernel knows NOTHING about pkg-config.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local execMod = require("gcpkg.exec")
local _cmeta = require("gcpkg.channels").channel_meta()

local M = { name = _cmeta.name or "pkgconfig", kind = _cmeta.kind or "foreign" }

local function parse_flags(flags)
    local includes, libdirs, libs, defines, others = {}, {}, {}, {}, {}
    local tokens = util.shellsplit(flags or "")
    local i = 1
    while i <= #tokens do
        local f = tokens[i]
        if f == "-I" and tokens[i + 1] then
            includes[#includes + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-I" and #f > 2 then
            includes[#includes + 1] = f:sub(3); i = i + 1
        elseif f == "-D" and tokens[i + 1] then
            defines[#defines + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-D" and #f > 2 then
            defines[#defines + 1] = f:sub(3); i = i + 1
        elseif f == "-L" and tokens[i + 1] then
            libdirs[#libdirs + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-L" and #f > 2 then
            libdirs[#libdirs + 1] = f:sub(3); i = i + 1
        elseif f == "-l" and tokens[i + 1] then
            libs[#libs + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-l" and #f > 2 then
            libs[#libs + 1] = f:sub(3); i = i + 1
        else
            others[#others + 1] = f; i = i + 1
        end
    end
    return includes, libdirs, libs, defines, others
end

function M.probe()
    if execMod.have("pkg-config") then
        local out, code = execMod.capture({ "pkg-config", "--version" }, { toolchain = false })
        if code == 0 then
            return true, (out or ""):gsub("%s+$", "")
        end
    end
    return false, "pkg-config not found"
end

function M.resolve(name, cfg)
    if type(name) ~= "string" or util.trim(name) == "" or name:match("^%-") or name:match("[%c]") then
        error("pkg-config channel: invalid package name: " .. tostring(name))
    end
    local capOpts = { env = cfg and cfg.env, toolchain = false }
    local flags, code = execMod.capture({ "pkg-config", "--cflags", "--libs", "--", name }, capOpts)
    if code ~= 0 then
        error("pkg-config cannot resolve '" .. name .. "'")
    end
    local verOut, vCode = execMod.capture({ "pkg-config", "--modversion", "--", name }, capOpts)
    local version = (vCode == 0 and verOut) and verOut:gsub("%s+$", "") or ""
    local pfxOut, pCode = execMod.capture({ "pkg-config", "--variable=prefix", "--", name }, capOpts)
    local prefix = (pCode == 0 and pfxOut) and util.trim(pfxOut) or nil
    if prefix == "" then prefix = nil end
    local includes, libdirs, libs, defines, others = parse_flags(flags)
    return {
        schema = 1,
        external = true,
        name = "pkgconfig:" .. name,
        key = "pkgconfig-" .. name:gsub("[^%w%._%-]", "_"),
        version = version ~= "" and version or "system",
        prefix = prefix,
        scope = "system",
        system_effects = { "pkgconfig:" .. name },
        relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
        includes = util.uniq(includes),
        libdirs = util.uniq(libdirs),
        libs = util.uniq(libs),
        defines = util.uniq(defines),
        link_flags = others,
        binaries = {}, deps = {}, features = {}, provides = {},
    }
end

local function discover_dirs(prefixes, libdirs)
    local dirs = {}
    local subdirs = _cmeta.pkgconfig_subdirs or { "lib/pkgconfig", "lib64/pkgconfig", "share/pkgconfig" }
    for _, p in ipairs(util.uniq(prefixes or {})) do
        for _, rel in ipairs(subdirs) do
            local d = util.join(p, rel)
            if fs.isdir(d) then dirs[#dirs + 1] = d end
        end
    end
    for _, d in ipairs(util.uniq(libdirs or {})) do
        local p = util.join(d, "pkgconfig")
        if fs.isdir(p) then dirs[#dirs + 1] = p end
    end
    return util.uniq(dirs)
end

local function write_pkgconfig(opts)
    local pcdir = util.join(opts.prefix, "lib", "pkgconfig")
    fs.mkdirs(pcdir)
    local lines = {
        "prefix=" .. opts.prefix,
        "exec_prefix=${prefix}",
        "libdir=${exec_prefix}/lib",
        "includedir=${prefix}/include",
        "",
        "Name: " .. opts.name,
        "Description: " .. (opts.description or opts.name),
        "Version: " .. tostring(opts.version or "0.0.0"),
    }
    if opts.requires and #opts.requires > 0 then
        lines[#lines + 1] = "Requires: " .. table.concat(opts.requires, " ")
    end
    local libsPart = {}
    if opts.libs and #opts.libs > 0 then
        if not opts.no_self_libdir then
            libsPart[#libsPart + 1] = "-L${libdir}"
        end
        if opts.libdirs and #opts.libdirs > 0 then
            for _, d in ipairs(opts.libdirs) do libsPart[#libsPart + 1] = "-L" .. tostring(d) end
        end
        for _, l in ipairs(opts.libs) do
            local s = tostring(l)
            libsPart[#libsPart + 1] = s:sub(1, 1) == "-" and s or ("-l" .. s)
        end
    end
    lines[#lines + 1] = "Libs: " .. table.concat(libsPart, " ")
    if opts.libs_private and #opts.libs_private > 0 then
        lines[#lines + 1] = "Libs.private: " .. table.concat(opts.libs_private, " ")
    end
    local cflags = opts.cflags or "-I${includedir}"
    lines[#lines + 1] = "Cflags: " .. cflags
    fs.write(util.join(pcdir, (opts.pc_name or opts.name) .. ".pc"), table.concat(lines, "\n") .. "\n")
end

local function pkgconfig_dirs(ctx)
    local prefixes, libdirs = {}, {}
    for _, m in ipairs(ctx.all_dependencies or {}) do
        if m.prefix then prefixes[#prefixes + 1] = m.prefix end
        for _, d in ipairs(m.libdirs or {}) do libdirs[#libdirs + 1] = d end
    end
    return discover_dirs(prefixes, libdirs)
end

local function restrict_pkgconfig(ctx)
    local dirs = table.concat(pkgconfig_dirs(ctx), ":")
    ctx.env.PKG_CONFIG_LIBDIR = dirs
    ctx.env.PKG_CONFIG_PATH = dirs

    local allowed = {}
    for _, m in ipairs(ctx.dependencies or {}) do
        for _, p in ipairs(m.includes or {}) do allowed[#allowed + 1] = p end
    end
    ctx.env.GCPKG_PKG_CONFIG_INCLUDE_PREFIXES = table.concat(util.uniq(allowed), ":")

    local tools = require("gcpkg.tools")
    local storeRoot = ctx.store and ctx.store.root or nil
    local function find_host_bin(names)
        local pathEnv = (ctx.env and ctx.env.PATH) or gcpkg.sys.getenv("PATH") or "/usr/local/bin:/usr/bin:/bin"
        local sepPat = (gcpkg.sys.os() == "windows") and "[^;]+" or "[^:]+"
        for dir in pathEnv:gmatch(sepPat) do
            if dir ~= "" then
                for _, n in ipairs(names) do
                    local cand = util.join(dir, n)
                    if fs.isfile(cand) then return cand end
                end
            end
        end
        return nil
    end
    local real = tools.resolve("pkg-config", storeRoot)
    if not fs.isfile(real) then
        local pkgconf = tools.resolve("pkgconf", storeRoot)
        if fs.isfile(pkgconf) then
            real = pkgconf
        else
            real = find_host_bin(_cmeta.tool_candidates or { "pkg-config", "pkgconf" }) or "/usr/bin/pkg-config"
        end
    end
    assert(fs.isfile(real), "pkg-config / pkgconf tool is missing: " .. tostring(real))
    local wrapperDir = (ctx.build_dir and ctx.build_dir ~= "") and ctx.build_dir or ctx.store.bin
    fs.mkdirs(wrapperDir)
    local wrapper = util.join(wrapperDir, "gcpkg-pkg-config")
    local tmpWrapper = wrapper .. ".tmp." .. tostring(os.time()) .. "." .. tostring(math.random(100000, 999999))
    fs.write(tmpWrapper, [==[
#!/usr/bin/env bash
set -u
real=${GCPKG_PKG_CONFIG_REAL:-/usr/bin/pkg-config}
[ -x "$real" ] || { echo "gcpkg: real pkg-config not executable: $real" >&2; exit 127; }

mode=libs
for arg in "$@"; do
    case "$arg" in
        --cflags|--cflags-only-I|--cflags-only-other) mode=cflags ;;
    esac
done

if [ "$mode" != cflags ]; then
    exec "$real" "$@"
fi

args=()
for arg in "$@"; do
    [ "$arg" = "--static" ] || args+=("$arg")
done
out=$("$real" "${args[@]}")
rc=$?
[ "$rc" -eq 0 ] || exit "$rc"

allowed=${GCPKG_PKG_CONFIG_INCLUDE_PREFIXES:-}
if [ -z "$allowed" ]; then
    printf '%s\n' "$out"
    exit 0
fi

IFS=: read -r -a prefixes <<< "$allowed"
kept=()
set -f
for token in $out; do
    if [[ "$token" == -I* ]]; then
        path=${token#-I}
        ok=0
        for prefix in "${prefixes[@]}"; do
            [ -n "$prefix" ] || continue
            prefix="${prefix%/}"
            if [[ "$path" == "$prefix" || "$path" == "$prefix/"* ]]; then ok=1; break; fi
        done
        [ "$ok" -eq 1 ] && kept+=("$token")
    else
        kept+=("$token")
    fi
done
set +f
printf '%s\n' "${kept[*]}"
]==])
    fs.chmod(tmpWrapper, 493)
    if not fs.rename(tmpWrapper, wrapper) then
        fs.copy(tmpWrapper, wrapper)
        fs.chmod(wrapper, 493)
        fs.rm(tmpWrapper)
    end
    ctx.env.GCPKG_PKG_CONFIG_REAL = real
    ctx.env.PKG_CONFIG = wrapper
    return dirs
end

M.helpers = {
    write_pkgconfig = write_pkgconfig,
    pkgconfig_dirs = pkgconfig_dirs,
    restrict_pkgconfig = restrict_pkgconfig,
}

-- Cross-toolchain sysroot hook (invoked by `toolchain.lua:env`)
function M.toolchain_env(e, tc, base)
    local sysroot = tc.sysroot and tc.sysroot() or nil
    if not sysroot or sysroot == "" then return end
    e.PKG_CONFIG_SYSROOT_DIR = sysroot
    local dirs = {
        util.join(sysroot, "usr", "lib", "pkgconfig"),
        util.join(sysroot, "usr", "share", "pkgconfig"),
    }
    local prev = (type(base) == "table" and base.PKG_CONFIG_LIBDIR)
              or gcpkg.sys.getenv("PKG_CONFIG_LIBDIR") or ""
    e.PKG_CONFIG_LIBDIR = util.trim((prev ~= "" and prev .. ":" or "") .. table.concat(dirs, ":"))
end

-- Dependency env hook (invoked by `port.lua:dependency_env`)
function M.dependency_env(ordered, env, h)
    local prefixes, libdirs = {}, {}
    for _, m in ipairs(ordered or {}) do
        if m.prefix then prefixes[#prefixes + 1] = m.prefix end
        for _, d in ipairs(m.libdirs or {}) do libdirs[#libdirs + 1] = d end
    end
    local dirs = discover_dirs(prefixes, libdirs)
    if #dirs > 0 then
        env.PKG_CONFIG_PATH = h.prepend_path(env.PKG_CONFIG_PATH or gcpkg.sys.getenv("PKG_CONFIG_PATH"), dirs)
    end
end

-- Header-only package export hook (invoked by `recipe.lua:header`)
function M.emit_header_export(ctx, meta)
    local h = meta.header or {}
    local pcName = h.pc_name or meta.slug
    local pcCflags = { "-I${includedir}" }
    for _, di in ipairs(meta.dep_includes or {}) do
        if di ~= meta.incdir then pcCflags[#pcCflags + 1] = "-I" .. tostring(di) end
    end
    for _, d in ipairs(meta.defines or {}) do
        pcCflags[#pcCflags + 1] = "-D" .. tostring(d)
    end
    local pcCflagsStr = table.concat(pcCflags, " ")
    local pcLibdirs = {}
    for _, dl in ipairs(meta.dep_libdirs or {}) do
        if dl ~= meta.libdir then pcLibdirs[#pcLibdirs + 1] = tostring(dl) end
    end
    local function emitOne(name)
        local pcFile = util.join(meta.libdir, "pkgconfig", name .. ".pc")
        if fs.isfile(pcFile) then return end
        write_pkgconfig({
            prefix = ctx.prefix,
            name = name,
            description = ctx.description or ("Header-only library " .. meta.slug),
            version = meta.version,
            no_self_libdir = true,
            libdirs = pcLibdirs,
            libs = meta.dep_libs or {},
            cflags = pcCflagsStr,
        })
    end
    emitOne(pcName)
    if pcName ~= meta.slug then emitOne(meta.slug) end
end

-- Injection fact-collection & preparation hooks (invoked by `inject.lua`)
function M.inject_collect(f, ordered, opts)
    local dirs = {}
    for _, m in ipairs(ordered or {}) do
        for _, d in ipairs(m.pkgconfig_dirs or {}) do dirs[#dirs + 1] = d end
    end
    for _, p in ipairs((opts and opts.projects) or {}) do
        for _, d in ipairs(p.pkgconfig_dirs or {}) do dirs[#dirs + 1] = d end
    end
    for _, d in ipairs((opts and opts.extra_pkgconfig_dirs) or {}) do dirs[#dirs + 1] = d end
    for _, d in ipairs(discover_dirs(f.prefixes, f.libdirs)) do dirs[#dirs + 1] = d end
    f.pkgconfig_dirs = util.uniq(dirs)
end

function M.inject_prepare(ictx)
    local f = ictx.flags
    local h = ictx.helpers
    local pcDir = util.join(ictx.dir, "pkgconfig")
    local pcPath = h.colon(f.pkgconfig_dirs)
    local envLines = {
        "export GCPKG_PKGCONFIG_DIR=" .. h.shquote(pcDir),
        "export GCPKG_PKG_CONFIG_PATH=" .. h.shquote(pcPath),
        "export PKG_CONFIG_ALLOW_SYSTEM_CFLAGS=1",
        "export PKG_CONFIG_ALLOW_SYSTEM_LIBS=1",
    }
    if pcPath ~= "" then
        envLines[#envLines + 1] = "export PKG_CONFIG_PATH=" .. h.shquote(pcPath) .. "${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
    end
    return {
        files = { pkgconfig = pcDir },
        env = {
            GCPKG_PKGCONFIG_DIR = pcDir,
            GCPKG_PKG_CONFIG_PATH = pcPath,
            PKG_CONFIG_PATH = h.appendVar("PKG_CONFIG_PATH", pcPath, ":"),
            PKG_CONFIG_ALLOW_SYSTEM_CFLAGS = "1",
            PKG_CONFIG_ALLOW_SYSTEM_LIBS = "1",
        },
        env_lines = envLines,
    }
end

function M.inject_write(ictx)
    local pcDir = ictx.files.pkgconfig
    if not pcDir then return {} end
    fs.rm(pcDir)
    fs.mkdirs(pcDir)
    for _, dir in ipairs(ictx.flags.pkgconfig_dirs or {}) do
        if fs.isdir(dir) then
            local entries = fs.listdir(dir) or {}
            table.sort(entries)
            for _, name in ipairs(entries) do
                if util.endswith(name, ".pc") then
                    local dst = util.join(pcDir, name)
                    if not fs.exists(dst) then
                        fs.symlink(util.join(dir, name), dst)
                    end
                end
            end
        end
    end
    return {}
end

-- Relocation patterns hook (invoked by `relocate.lua`)
function M.relocatable_patterns()
    local rp = _cmeta.relocatable_patterns or {}
    return {
        subdirs = util.deepcopy(rp.subdirs or { "lib/pkgconfig", "lib64/pkgconfig", "share/pkgconfig" }),
        extensions = util.deepcopy(rp.extensions or { "%.pc$" }),
    }
end

return M
