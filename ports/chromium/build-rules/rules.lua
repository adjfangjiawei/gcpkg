-- Modular Chromium GN component builder for gcpkg.
--
-- Enables fine-grained atomic ports for individual Chromium GN targets
-- (//base:base, //url:url, //net:net, //mojo/core:..., //ui/gfx:...,
-- //cc:cc, //components/..., //services/..., //third_party/blink/...,
-- //content/...) sharing ONE Chromium source tree (supplied by `chromium/src`
-- or GCPKG_CHROMIUM_SRC) via depot_tools + gn + ninja, installing ONLY the
-- target component's library and headers into its isolated gcpkg prefix.
local fs = nil -- bound lazily from ctx.fs
local util = require("gcpkg.util")
local atomic = nil -- bound lazily from ctx.use("plugins/recipe").atomic

local M = {}

function M.chromium_root(ctx)
    fs = ctx.fs
    local envRoot = (ctx and ctx.env and ctx.env.GCPKG_CHROMIUM_SRC) or ""
    if envRoot ~= "" and fs.isdir(envRoot) then
        return envRoot
    end
    local dep = ctx.dep("chromium/src") or ctx.dep("chromium-src")
    if dep and dep.prefix then
        local cand = util.join(dep.prefix, "src")
        if fs.isdir(cand) then return cand end
        if fs.isdir(dep.prefix) then return dep.prefix end
    end
    return ctx.src
end

local function format_gn_value(v)
    if type(v) == "boolean" then
        return v and "true" or "false"
    elseif type(v) == "number" then
        return tostring(v)
    else
        local s = tostring(v)
        if s == "true" or s == "false" or s:match("^%-?%d+$") or s:match("^%[.*%]$") or s:match('^".*"$') then
            return s
        end
        return '"' .. s:gsub('\\', '\\\\'):gsub('"', '\\"') .. '"'
    end
end

local function serialize_gn_args(tbl)
    local keys = {}
    for k in pairs(tbl or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    local out = {}
    for _, k in ipairs(keys) do
        out[#out + 1] = tostring(k) .. "=" .. format_gn_value(tbl[k])
    end
    return out
end

-- Build a single atomic Chromium GN target into ctx.prefix.
-- spec = {
--   gn_target = "//url:url",
--   header_dirs = { "url" },
--   lib_names = { "url" },
-- }
function M.build_gn_component(ctx, spec)
    fs = ctx.fs
    atomic = ctx.use("plugins/recipe").atomic
    -- Strict microkernel build-tool resolution (validates declared systems/gn dep).
    local gn = ctx.build_rule("gn")
    local root = M.chromium_root(ctx)
    local outDir = util.join(ctx.build_dir, "out")
    local gnArgs = {
        is_debug = tostring(ctx.build_type and ctx.build_type() or "Release"):lower() == "debug",
        is_component_build = (ctx.linkage and ctx.linkage() == "shared") or false,
        use_lld = true,
        use_custom_libcxx = false,
        treat_warnings_as_errors = false,
        enable_nacl = false,
    }
    -- Merge any project/manifest GN args from features.yaml / gcpkg.yaml
    local mo = ctx.manifest_options or {}
    for k, v in pairs(mo.defines or {}) do gnArgs[k] = v end
    for k, v in pairs((ctx.options and ctx.options.defines) or {}) do gnArgs[k] = v end

    gn.all {
        src = root,
        build_dir = outDir,
        args = serialize_gn_args(gnArgs),
        targets = { spec.gn_target },
        jobs = ctx.jobs,
        exec = ctx.exec,
        log = ctx.log,
        env = ctx.env,
    }

    local libDst = util.join(ctx.prefix, "lib")
    local incDst = util.join(ctx.prefix, "include")
    fs.mkdirs(libDst)
    fs.mkdirs(incDst)

    -- Copy built static/shared libraries for this target
    local objRoot = util.join(outDir, "obj")
    local installedLibs = {}
    for _, lname in ipairs(spec.lib_names or {}) do
        for _, cand in ipairs({
            util.join(outDir, "lib" .. lname .. ".a"),
            util.join(outDir, "lib" .. lname .. ".so"),
            util.join(objRoot, (spec.header_dirs and spec.header_dirs[1] or ""), "lib" .. lname .. ".a"),
        }) do
            if fs.isfile(cand) then
                fs.copy(cand, util.join(libDst, util.basename(cand)))
                installedLibs[#installedLibs + 1] = lname
            end
        end
    end

    -- Copy public headers for this atomic component
    for _, hdir in ipairs(spec.header_dirs or {}) do
        local srcH = util.join(root, hdir)
        if fs.isdir(srcH) then
            local dstH = util.join(incDst, hdir)
            fs.mkdirs(dstH)
            for _, rel in ipairs(fs.walk_files(srcH) or {}) do
                if rel:match("%.h$") or rel:match("%.hpp$") or rel:match("%.inc$") then
                    local dst = util.join(dstH, rel)
                    fs.mkdirs(util.dirname(dst))
                    fs.copy(util.join(srcH, rel), dst)
                end
            end
        end
    end

    -- Emit relocatable pkg-config metadata
    local pcName = (ctx.name or "chromium_component"):gsub("/", "_"):gsub("%-", "_")
    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = pcName,
        description = ctx.description or ("Chromium atomic component " .. tostring(spec.gn_target)),
        version = ctx.version or "0.0.0",
        libs = spec.lib_names or {},
        cflags = "-I${includedir}",
    })

    return {
        includes = { incDst },
        libdirs = { libDst },
        libs = spec.lib_names or {},
        binaries = {},
    }
end

return M
