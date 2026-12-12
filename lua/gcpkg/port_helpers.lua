-- gcpkg.port_helpers -- dependency prefix, compiler flag, pkg-config isolation,
-- and recipe helper utilities for source-built ports.
-- Keeps direct vs. transitive dependency scopes strictly separated so compiler
-- probes and pkg-config --cflags never leak unrelated include paths or host -dev trees.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

function M.dep_prefix(ctx, name)
    local m = ctx.dep(name)
    assert(m and m.prefix, "missing dependency prefix: " .. tostring(name))
    return m.prefix
end

function M.dep_include(ctx, name, sub)
    local p = M.dep_prefix(ctx, name)
    return sub and util.join(p, "include", sub) or util.join(p, "include")
end

function M.lib_file(ctx, name, lib)
    local m = ctx.dep(name)
    assert(m, "missing dependency: " .. tostring(name))
    for _, d in ipairs(m.libdirs or {}) do
        for _, f in ipairs({ "lib" .. lib .. ".a", "lib" .. lib .. ".so", "lib" .. lib .. ".dylib", lib .. ".lib", "lib" .. lib .. ".dll.a" }) do
            local p = util.join(d, f)
            if fs.isfile(p) then return p end
        end
    end
    error("missing lib" .. lib .. " for dependency " .. tostring(name))
end

function M.direct_prefixes(ctx)
    local out = {}
    for _, m in ipairs(ctx.dependencies or {}) do
        if m.prefix then out[#out + 1] = m.prefix end
    end
    return util.uniq(out)
end

function M.all_prefixes(ctx)
    local out = {}
    for _, m in ipairs(ctx.all_dependencies or {}) do
        if m.prefix then out[#out + 1] = m.prefix end
    end
    return util.uniq(out)
end

function M.cmake_prefix(ctx)
    return table.concat(M.direct_prefixes(ctx), ";")
end

function M.all_cmake_prefix(ctx)
    return table.concat(M.all_prefixes(ctx), ";")
end

function M.direct_path_list(ctx, field)
    local out = {}
    for _, m in ipairs(ctx.dependencies or {}) do
        for _, p in ipairs(m[field] or {}) do out[#out + 1] = p end
    end
    return table.concat(util.uniq(out), ";")
end

function M.path_list(ctx, field)
    return M.direct_path_list(ctx, field)
end

function M.all_path_list(ctx, field)
    local out = {}
    for _, m in ipairs(ctx.all_dependencies or {}) do
        for _, p in ipairs(m[field] or {}) do out[#out + 1] = p end
    end
    return table.concat(util.uniq(out), ";")
end

function M.dep_include_flags(ctx, name)
    local m = ctx.dep(name)
    assert(m, "missing dependency: " .. tostring(name))
    local out = {}
    for _, p in ipairs(m.includes or {}) do out[#out + 1] = "-I" .. p end
    return table.concat(out, " ")
end

-- CMAKE_REQUIRED_INCLUDES is a CMake list of directories, not a shell flag
-- string. Passing "-I..." here makes try_compile search bogus paths like
-- <scratch>/-I/prefix/include.
function M.dep_include_dirs(ctx, name)
    local m = ctx.dep(name)
    assert(m, "missing dependency: " .. tostring(name))
    return table.concat(util.uniq(m.includes or {}), ";")
end

function M.pkgconfig_dirs(ctx)
    local dirs = {}
    for _, p in ipairs(M.all_prefixes(ctx)) do
        for _, rel in ipairs({ "lib/pkgconfig", "lib64/pkgconfig", "share/pkgconfig" }) do
            local d = util.join(p, rel)
            if fs.isdir(d) then dirs[#dirs + 1] = d end
        end
    end
    for _, m in ipairs(ctx.all_dependencies or {}) do
        for _, d in ipairs(m.libdirs or {}) do
            local p = util.join(d, "pkgconfig")
            if fs.isdir(p) then dirs[#dirs + 1] = p end
        end
    end
    return util.uniq(dirs)
end

function M.restrict_pkgconfig(ctx)
    local dirs = table.concat(M.pkgconfig_dirs(ctx), ":")
    ctx.env.PKG_CONFIG_LIBDIR = dirs
    ctx.env.PKG_CONFIG_PATH = dirs

    -- Direct dependency include prefixes are the ONLY -I paths allowed from
    -- pkg-config cflags. --libs --static still sees the full dependency graph.
    local allowed = {}
    for _, m in ipairs(ctx.dependencies or {}) do
        for _, p in ipairs(m.includes or {}) do allowed[#allowed + 1] = p end
    end
    ctx.env.GCPKG_PKG_CONFIG_INCLUDE_PREFIXES =
        table.concat(util.uniq(allowed), ":")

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
            real = find_host_bin({ "pkg-config", "pkgconf" }) or "/usr/bin/pkg-config"
        end
    end
    assert(fs.isfile(real), "pkg-config / pkgconf tool is missing: " .. tostring(real))
    -- Write into per-build dir (falling back to atomic swap in store.bin) to avoid
    -- ETXTBSY / truncation races across concurrent parallel_dag worker VMs.
    local wrapperDir = (ctx.build_dir and ctx.build_dir ~= "") and ctx.build_dir or ctx.store.bin
    fs.mkdirs(wrapperDir)
    local wrapper = util.join(wrapperDir, "gcpkg-pkg-config")
    local tmpWrapper = wrapper .. ".tmp." .. tostring(os.time()) .. "." .. tostring(math.random(100000, 999999))
    fs.write(tmpWrapper, [==[
#!/usr/bin/env bash
# gcpkg pkg-config wrapper: --static is needed for --libs, but must not drag
# private dependency include paths into --cflags for every compile unit.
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
    fs.chmod(tmpWrapper, 493) -- 0755
    if not fs.rename(tmpWrapper, wrapper) then
        fs.copy(tmpWrapper, wrapper)
        fs.chmod(wrapper, 493)
        fs.rm(tmpWrapper)
    end
    ctx.env.GCPKG_PKG_CONFIG_REAL = real
    ctx.env.PKG_CONFIG = wrapper
    return dirs
end

function M.enable_source_wrap_proxy(ctx)
    local okP, proxyMod = pcall(require, "gcpkg.proxy")
    local p = (okP and proxyMod.active and proxyMod.active().url)
           or gcpkg.sys.getenv("HTTPS_PROXY")
           or gcpkg.sys.getenv("HTTP_PROXY")
           or gcpkg.sys.getenv("https_proxy")
           or gcpkg.sys.getenv("http_proxy")
    if p and p ~= "" then
        for _, k in ipairs({ "http_proxy", "https_proxy", "HTTP_PROXY", "HTTPS_PROXY",
                             "ALL_PROXY", "all_proxy" }) do
            ctx.env[k] = p
        end
    end
    ctx.env.GIT_TERMINAL_PROMPT = "0"
end

local function direct_values(ctx, field)
    local out = {}
    for _, m in ipairs(ctx.dependencies or {}) do
        for _, value in ipairs(m[field] or {}) do
            out[#out + 1] = value
        end
    end
    return util.uniq(out)
end

-- Only direct dependency exports belong in --extra-cflags / --extra-ldflags.
-- ctx.includes / ctx.libdirs contain the whole transitive closure; injecting
-- those into a configure line makes every compiler probe search dozens of
-- unrelated headers.
function M.flags(ctx)
    local cflags, ldflags = {}, {}
    for _, i in ipairs(direct_values(ctx, "includes")) do
        cflags[#cflags + 1] = "-I" .. i
    end
    for _, d in ipairs(direct_values(ctx, "defines")) do
        cflags[#cflags + 1] = "-D" .. d
    end
    for _, d in ipairs(direct_values(ctx, "libdirs")) do
        ldflags[#ldflags + 1] = "-L" .. d
    end
    return table.concat(cflags, " "), table.concat(ldflags, " ")
end

function M.license(ctx, files)
    local doc = util.join(ctx.prefix, "share", "doc", ctx.name)
    fs.mkdirs(doc)
    local copied = 0
    for _, f in ipairs(files) do
        local p = util.join(ctx.src, f)
        if fs.isfile(p) or fs.isdir(p) then
            ctx.exec({ "cp", "-a", p, doc }, { log = ctx.log })
            copied = copied + 1
        end
    end
    assert(copied > 0, "no license files installed for " .. ctx.name)
end

function M.clean_build(ctx)
    fs.rm(ctx.build_dir)
    fs.mkdirs(ctx.build_dir)
end

return M
