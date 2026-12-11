-- Modular Chromium GN component builder for gcpkg.
--
-- Enables fine-grained atomic ports for individual Chromium GN targets
-- (//base:base, //url:url, //net:net, //mojo/core:..., //ui/gfx:...,
-- //cc:cc, //components/..., //services/..., //third_party/blink/...,
-- //content/...) sharing ONE Chromium source tree (supplied by `chromium-src`
-- or GCPKG_CHROMIUM_SRC) via depot_tools + gn + ninja, installing ONLY the
-- target component's library and headers into its isolated gcpkg prefix.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local gn = require("gcpkg.build_rules").load("gn")

local M = {}

function M.chromium_root(ctx)
    local envRoot = gcpkg.sys.getenv("GCPKG_CHROMIUM_SRC") or ""
    if envRoot ~= "" and fs.isdir(envRoot) then
        return envRoot
    end
    local dep = ctx.dep("chromium-src")
    if dep and dep.prefix then
        local cand = util.join(dep.prefix, "src")
        if fs.isdir(cand) then return cand end
        if fs.isdir(dep.prefix) then return dep.prefix end
    end
    return ctx.src
end

-- Build a single atomic Chromium GN target into ctx.prefix.
-- spec = {
--   gn_target = "//url:url",
--   header_dirs = { "url" },
--   lib_names = { "url" },
-- }
function M.build_gn_component(ctx, spec)
    local root = M.chromium_root(ctx)
    local outDir = util.join(ctx.build_dir, "out")
    local gnArgs = {
        is_debug = tostring(ctx.build_type and ctx.build_type() or "Release"):lower() == "debug",
        is_component_build = (ctx.linkage and ctx.linkage() == "shared") or false,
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
        gn_args = gnArgs,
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
    for _, lname in ipairs(spec.lib_names or {}) do
        for _, cand in ipairs({
            util.join(outDir, "lib" .. lname .. ".a"),
            util.join(outDir, "lib" .. lname .. ".so"),
            util.join(objRoot, (spec.header_dirs and spec.header_dirs[1] or ""), "lib" .. lname .. ".a"),
        }) do
            if fs.isfile(cand) then
                ctx.exec({ "cp", "-a", cand, libDst .. "/" }, { log = ctx.log })
            end
        end
    end

    -- Copy public headers for this atomic component
    for _, hdir in ipairs(spec.header_dirs or {}) do
        local srcH = util.join(root, hdir)
        if fs.isdir(srcH) then
            local dstH = util.join(incDst, hdir)
            fs.mkdirs(dstH)
            ctx.exec({ "sh", "-c",
                "cd '" .. srcH .. "' && find . -maxdepth 4 \\( -name '*.h' -o -name '*.hpp' -o -name '*.inc' \\) -exec cp --parents -a {} '" .. dstH .. "/' \\;" },
                { log = ctx.log, check = false })
        end
    end

    return {
        includes = { incDst },
        libdirs = { libDst },
        libs = spec.lib_names or {},
        binaries = {},
    }
end

return M
