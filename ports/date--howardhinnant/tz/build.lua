local util = require("gcpkg.util")
local common = load_local("../_common.lua")

return {
    resolve_inputs = common.resolve_inputs,
    build = function(ctx)
        local chRes = common.dispatch_channel(ctx)
        if chRes then return chRes end
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        atomic.check_version_range(ctx.port_id or "ports/date--howardhinnant/tz", ctx.version, "3.0.0", "4.99.99")

        local prof = tc.target_profile(ctx.target_facts)
        local isShared = ctx.active_features and ctx.active_features.shared == true
        local remoteApi = ctx.active_features and ctx.active_features["remote-api"] == true

        local src = recipe.acquire_source(ctx)
        local calDep = assert(ctx.dep("ports/date--howardhinnant/calendar"), "missing ports/date--howardhinnant/calendar")
        local calInc = (calDep.includes and calDep.includes[1]) or util.join(calDep.prefix, "include")

        local dstDate = util.join(ctx.prefix, "include", "date")
        ctx.fs.mkdirs(dstDate)
        for _, h in ipairs({ "tz.h", "tz_private.h", "ios.h" }) do
            local sp = util.join(src, "include", "date", h)
            if ctx.fs.isfile(sp) then ctx.fs.copy(sp, util.join(dstDate, h)) end
        end

        local defs = common.load_macros(ctx, prof, { remoteApi and "tz_remote" or "tz_local" })
        local incDirs = { util.join(ctx.prefix, "include"), calInc, util.join(src, "include") }
        local linkLibs = {}
        local findDeps = { { package = "DateCalendar", key = calDep.key, target = "date::calendar" } }
        local linkTargets = { "date::calendar" }
        local pcReqs = { "date-calendar" }

        if remoteApi then
            local curlDep = assert(ctx.dep("ports/curl"), "missing ports/curl for remote-api")
            for _, d in ipairs(curlDep.includes or {}) do incDirs[#incDirs + 1] = d end
            local curlLib = atomic.find_dep_lib(curlDep, { "curl" })
            if curlLib then linkLibs[#linkLibs + 1] = curlLib end
            pcReqs[#pcReqs + 1] = "libcurl"
        end
        if prof.os ~= "windows" then
            linkLibs[#linkLibs + 1] = "pthread"
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 3 }
        atomic.build_atomic_lib(ctx, {
            lib_name = "date-tz",
            sources = { util.join(src, "src", "tz.cpp") },
            include_dirs = incDirs,
            defines = defs,
            compile_options = (prof.os == "windows") and { "/std:c++17" } or { "-std=c++17" },
            link_libraries = linkLibs,
            shared = isShared,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 3),
            languages = "CXX",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        local names = atomic.shared_lib_names("date-tz", verInfo.version, tostring(verInfo.major or 3), prof.os)
        local loc = isShared and ((prof.os == "windows") and ("bin/" .. names.real) or ("lib/" .. names.real))
            or ("lib/" .. names.static)
        atomic.write_cmake_config({
            prefix = ctx.prefix,
            package = "DateTz",
            target = "date::date-tz",
            alias = "date::tz",
            version = verInfo.version,
            kind = isShared and "SHARED" or "STATIC",
            location = loc,
            soname = isShared and names.soname or nil,
            find_deps = findDeps,
            link_libraries = linkTargets,
            artifact_key = ctx.key,
        })
        atomic.write_pc({
            prefix = ctx.prefix,
            name = "date-tz",
            description = "Howard Hinnant IANA timezone library (libdate-tz)",
            version = verInfo.version,
            requires = pcReqs,
            libs = { "-ldate-tz" },
            libs_private = (prof.os ~= "windows") and { "-lpthread" } or {},
        })

        return {
            includes = { util.join(ctx.prefix, "include"), calInc },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "date-tz" },
            linkage = isShared and "shared" or "static",
            cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", "DateTz") },
            pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
        }
    end,
}
