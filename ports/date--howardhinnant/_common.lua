-- Shared Full-Acceptance Atomic Factory for `ports/date--howardhinnant/*` (v3.0.6).
-- Zero legacy `require("gcpkg.recipe")`, explicit `atomic.check_version_range`,
-- `resolve_inputs`, channel mode dispatch, externalized `platform_macros.yaml`,
-- relocatable `${pcfiledir}/../..` `.pc` & guarded `*Config.cmake` exports.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

function M.resolve_inputs(ctx)
    if ctx.mode and ctx.mode ~= "source" then return nil end
    local recipe = ctx.use("plugins/recipe")
    return recipe.resolve_inputs(ctx)
end

function M.dispatch_channel(ctx)
    if ctx.mode and ctx.mode ~= "source" then
        local ch = ctx.use("plugins/channels/" .. ctx.mode)
        return ch.install(ctx, ctx.mode_def and ctx.mode_def.channel or {})
    end
    return nil
end

function M.load_macros(ctx, prof, extraKeys)
    local p = util.join(ctx.port_dir, "..", "platform_macros.yaml")
    if not ctx.fs.isfile(p) then
        p = util.join(ctx.port_dir, "platform_macros.yaml")
    end
    local tbl = ctx.fs.isfile(p) and (yaml.parse(ctx.fs.read(p) or "") or {}) or {}
    local out = {}
    for _, d in ipairs(tbl.base or {}) do out[#out + 1] = d end
    for _, k in ipairs(extraKeys or {}) do
        for _, d in ipairs(tbl[k] or {}) do out[#out + 1] = d end
    end
    if prof and prof.os and type(tbl.os) == "table" then
        for _, d in ipairs(tbl.os[prof.os] or {}) do out[#out + 1] = d end
    end
    if ctx.options and ctx.options.only_c_locale == true then
        out[#out + 1] = "ONLY_C_LOCALE=1"
    end
    return out
end

function M.write_header_exports(ctx, atomic, opts)
    local ver = tostring(ctx.version or "3.0.6")
    local incDir = util.join(ctx.prefix, "include")
    ctx.fs.mkdirs(incDir)
    local guard = "_GCPKG_" .. opts.cmake_package:gsub("[^%w_]", "_"):upper() .. "_LOADED"
    local cmDir = util.join(ctx.prefix, "lib", "cmake", opts.cmake_package)
    ctx.fs.mkdirs(cmDir)
    local lines = {
        "# Relocatable header-only Config.cmake for " .. opts.cmake_package .. " (" .. ver .. ")",
        "get_property(_loaded GLOBAL PROPERTY " .. guard .. ")",
        "if(_loaded)",
        "  set(" .. opts.cmake_package .. "_FOUND TRUE)",
        "  return()",
        "endif()",
        "set_property(GLOBAL PROPERTY " .. guard .. " TRUE)",
        'get_filename_component(_PREFIX "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)',
    }
    for _, fd in ipairs(opts.find_deps or {}) do
        lines[#lines + 1] = string.format(
            'find_package(%s CONFIG REQUIRED PATHS "${_PREFIX}/../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
            fd.package, fd.key, fd.package
        )
    end
    lines[#lines + 1] = "if(NOT TARGET " .. opts.cmake_target .. ")"
    lines[#lines + 1] = "  add_library(" .. opts.cmake_target .. " INTERFACE IMPORTED)"
    lines[#lines + 1] = "  set_target_properties(" .. opts.cmake_target .. " PROPERTIES"
    lines[#lines + 1] = '    INTERFACE_INCLUDE_DIRECTORIES "${_PREFIX}/include"'
    lines[#lines + 1] = '    INTERFACE_COMPILE_FEATURES "cxx_std_11"'
    if #(opts.link_targets or {}) > 0 then
        lines[#lines + 1] = '    INTERFACE_LINK_LIBRARIES "' .. table.concat(opts.link_targets, ";") .. '"'
    end
    lines[#lines + 1] = "  )"
    lines[#lines + 1] = "endif()"
    lines[#lines + 1] = "set(" .. opts.cmake_package .. "_FOUND TRUE)"
    ctx.fs.write(util.join(cmDir, opts.cmake_package .. "Config.cmake"), table.concat(lines, "\n") .. "\n")
    ctx.fs.write(util.join(cmDir, opts.cmake_package .. "ConfigVersion.cmake"),
        'set(PACKAGE_VERSION "' .. ver .. '")\n' ..
        'if(PACKAGE_FIND_VERSION VERSION_LESS_EQUAL PACKAGE_VERSION)\n' ..
        '  set(PACKAGE_VERSION_COMPATIBLE TRUE)\n' ..
        '  if(PACKAGE_FIND_VERSION VERSION_EQUAL PACKAGE_VERSION)\n' ..
        '    set(PACKAGE_VERSION_EXACT TRUE)\n' ..
        '  endif()\n' ..
        'endif()\n')

    atomic.write_pc({
        prefix = ctx.prefix,
        name = opts.pc_name,
        description = opts.description,
        version = ver,
        requires = opts.pc_requires,
        libs = {},
        cflags = { "-I${includedir}" },
    })

    local allIncs = { incDir }
    for _, d in ipairs(opts.dep_manifests or {}) do
        for _, p in ipairs(d.includes or {}) do
            if not util.contains(allIncs, p) then allIncs[#allIncs + 1] = p end
        end
    end
    return {
        includes = allIncs,
        libdirs = {},
        libs = {},
        linkage = "header-only",
        exports_link_artifacts = false,
        cmake_dirs = { cmDir },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
    }
end

function M.build_header_atom(cfg)
    return function(ctx)
        local chRes = M.dispatch_channel(ctx)
        if chRes then return chRes end
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        atomic.check_version_range(ctx.port_id or cfg.port_id, ctx.version, "3.0.0", "4.99.99")

        local src = recipe.acquire_source(ctx)
        local dstDate = util.join(ctx.prefix, "include", "date")
        ctx.fs.mkdirs(dstDate)
        for _, h in ipairs(cfg.headers) do
            ctx.fs.copy(util.join(src, "include", "date", h), util.join(dstDate, h))
        end
        local lic = util.join(src, "LICENSE.txt")
        if ctx.fs.isfile(lic) then
            local licDir = util.join(ctx.prefix, "share", "licenses", cfg.pc_name)
            ctx.fs.mkdirs(licDir)
            ctx.fs.copy(lic, util.join(licDir, "LICENSE.txt"))
        end

        local findDeps, linkTargets, depManifests, pcReqs = {}, {}, {}, {}
        for _, dep in ipairs(cfg.consume_deps or {}) do
            local dm = assert(ctx.dep(dep.id), "missing consume dependency " .. dep.id)
            depManifests[#depManifests + 1] = dm
            findDeps[#findDeps + 1] = { package = dep.cmake_package, key = dm.key }
            linkTargets[#linkTargets + 1] = dep.cmake_target
            pcReqs[#pcReqs + 1] = dep.pc_name
        end

        return M.write_header_exports(ctx, atomic, {
            cmake_package = cfg.cmake_package,
            cmake_target = cfg.cmake_target,
            pc_name = cfg.pc_name,
            pc_requires = pcReqs,
            description = cfg.description,
            find_deps = findDeps,
            link_targets = linkTargets,
            dep_manifests = depManifests,
        })
    end
end

return M
