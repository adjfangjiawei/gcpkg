-- Zero-recompile umbrella for `ports/date--howardhinnant` (v3.0.6).
-- Aggregates enabled atomic modules, generates relocatable `dateConfig.cmake` (`date::date` + `date::date-tz`)
-- and `date.pc`, and dispatches non-source modes (`apt`, `dnf`, `brew`, `vcpkg`).
local util = require("gcpkg.util")
local common = load_local("_common.lua")

local MODULES = {
    { id = "ports/date--howardhinnant/calendar",    pkg = "DateCalendar",   tgt = "date::calendar",    pc = "date-calendar" },
    { id = "ports/date--howardhinnant/iso-week",    pkg = "DateIsoWeek",    tgt = "date::iso_week",    pc = "date-iso-week" },
    { id = "ports/date--howardhinnant/julian",      pkg = "DateJulian",     tgt = "date::julian",      pc = "date-julian" },
    { id = "ports/date--howardhinnant/islamic",     pkg = "DateIslamic",    tgt = "date::islamic",     pc = "date-islamic" },
    { id = "ports/date--howardhinnant/solar-hijri", pkg = "DateSolarHijri", tgt = "date::solar_hijri", pc = "date-solar-hijri" },
    { id = "ports/date--howardhinnant/tz",          pkg = "DateTz",         tgt = "date::date-tz",     pc = "date-tz" },
    { id = "ports/date--howardhinnant/ptz",         pkg = "DatePtz",        tgt = "date::ptz",         pc = "date-ptz" },
}

return {
    resolve_inputs = common.resolve_inputs,
    build = function(ctx)
        local chRes = common.dispatch_channel(ctx)
        if chRes then return chRes end
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        atomic.check_version_range(ctx.port_id or "ports/date--howardhinnant", ctx.version, "3.0.0", "4.99.99")

        local ver = tostring(ctx.version or "3.0.6")
        local findDeps, targets, pcReqs, incs, libdirs, libs = {}, {}, {}, {}, {}, {}
        for _, m in ipairs(MODULES) do
            local dm = ctx.dep(m.id)
            if dm then
                findDeps[#findDeps + 1] = { package = m.pkg, key = dm.key }
                targets[#targets + 1] = m.tgt
                pcReqs[#pcReqs + 1] = m.pc
                for _, p in ipairs(dm.includes or {}) do
                    if not util.contains(incs, p) then incs[#incs + 1] = p end
                end
                for _, p in ipairs(dm.libdirs or {}) do
                    if not util.contains(libdirs, p) then libdirs[#libdirs + 1] = p end
                end
                for _, l in ipairs(dm.libs or {}) do
                    if not util.contains(libs, l) then libs[#libs + 1] = l end
                end
            end
        end

        local cmDir = util.join(ctx.prefix, "lib", "cmake", "date")
        ctx.fs.mkdirs(cmDir)
        local lines = {
            "# Relocatable umbrella Config.cmake for date (" .. ver .. ")",
            "get_property(_loaded GLOBAL PROPERTY _GCPKG_DATE_UMBRELLA_LOADED)",
            "if(_loaded)",
            "  set(date_FOUND TRUE)",
            "  return()",
            "endif()",
            "set_property(GLOBAL PROPERTY _GCPKG_DATE_UMBRELLA_LOADED TRUE)",
            'get_filename_component(_PREFIX "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)',
        }
        for _, fd in ipairs(findDeps) do
            lines[#lines + 1] = string.format(
                'find_package(%s CONFIG REQUIRED PATHS "${_PREFIX}/../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                fd.package, fd.key, fd.package
            )
        end
        lines[#lines + 1] = "if(NOT TARGET date::date)"
        lines[#lines + 1] = "  add_library(date::date INTERFACE IMPORTED)"
        if #targets > 0 then
            lines[#lines + 1] = '  set_target_properties(date::date PROPERTIES INTERFACE_LINK_LIBRARIES "' .. table.concat(targets, ";") .. '")'
        end
        lines[#lines + 1] = "endif()"
        lines[#lines + 1] = "set(date_FOUND TRUE)"
        ctx.fs.write(util.join(cmDir, "dateConfig.cmake"), table.concat(lines, "\n") .. "\n")
        ctx.fs.write(util.join(cmDir, "dateConfigVersion.cmake"),
            'set(PACKAGE_VERSION "' .. ver .. '")\n' ..
            'if(PACKAGE_FIND_VERSION VERSION_LESS_EQUAL PACKAGE_VERSION)\n' ..
            '  set(PACKAGE_VERSION_COMPATIBLE TRUE)\n' ..
            '  if(PACKAGE_FIND_VERSION VERSION_EQUAL PACKAGE_VERSION)\n' ..
            '    set(PACKAGE_VERSION_EXACT TRUE)\n' ..
            '  endif()\n' ..
            'endif()\n')

        atomic.write_pc({
            prefix = ctx.prefix,
            name = "date",
            description = "Howard Hinnant C++ date & timezone libraries (umbrella)",
            version = ver,
            requires = pcReqs,
            libs = {},
        })

        return {
            meta = true,
            includes = incs,
            libdirs = libdirs,
            libs = libs,
            cmake_dirs = { cmDir },
            pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
        }
    end,
}
