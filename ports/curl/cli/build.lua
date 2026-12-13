-- Atomic `ports/curl/cli` (compiles ONLY `src/*.c` + curlx helpers, linking installed `ports/curl/libcurl`!).
local util = require("gcpkg.util")

local function parse_makefile_var(text, varName)
    local out = {}
    local capture = false
    for line in (tostring(text or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        if not capture then
            local rhs = line:match("^%s*" .. varName .. "%s*=%s*(.*)$")
            if rhs then
                local cont = rhs:match("\\%s*$") ~= nil
                rhs = rhs:gsub("\\%s*$", "")
                for tok in rhs:gmatch("%S+") do out[#out + 1] = tok end
                capture = cont
            end
        else
            local cont = line:match("\\%s*$") ~= nil
            local clean = line:gsub("\\%s*$", "")
            for tok in clean:gmatch("%S+") do out[#out + 1] = tok end
            capture = cont
        end
    end
    return out
end

local function collect_link_closure(ctx)
    local ordered = {}
    local seen = {}
    local allByKey = {}
    for _, dm in ipairs(ctx.deps and ctx.deps() or {}) do
        if dm and dm.key then allByKey[dm.key] = dm end
    end
    local function visit(dm)
        if not dm or not dm.key or seen[dm.key] then return end
        seen[dm.key] = true
        ordered[#ordered + 1] = dm
        for _, rk in ipairs(dm.runtime_deps or {}) do
            if allByKey[rk] then visit(allByKey[rk]) end
        end
    end
    local root = ctx.dep("ports/curl/libcurl")
    if root then visit(root) end
    return ordered
end

return {
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end

        local fs = ctx.fs
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local cmake = ctx.use("plugins/systems/cmake")
        local acq = ctx.use("plugins/acquire/source-acquire")
        local prof = tc.target_profile(ctx.target_facts)

        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
            offline = ctx.offline,
        })

        local libcurlDep = assert(ctx.dep("ports/curl/libcurl"), "ports/curl/cli requires installed ports/curl/libcurl")
        local genDir = util.join(ctx.build_dir, "gen")
        fs.mkdirs(genDir)

        -- Reuse `curl_config.h` produced by `ports/curl/libcurl` (zero duplicate configure!)
        local savedCfg = libcurlDep.prefix and util.join(libcurlDep.prefix, "share", "curl-internal", "curl_config.h") or nil
        if savedCfg and fs.isfile(savedCfg) then
            fs.copy(savedCfg, util.join(genDir, "curl_config.h"))
        else
            -- Clean POSIX fallback when linking an external/OS libcurl
            local osTag = (prof.os or "linux") .. "-" .. (prof.arch or "x86_64")
            fs.write(util.join(genDir, "curl_config.h"), table.concat({
                "#ifndef HEADER_CURL_CONFIG_H",
                "#define HEADER_CURL_CONFIG_H",
                "#define OS \"" .. osTag .. "\"",
                "#define HAVE_CONFIG_H 1",
                "#define HAVE_ARPA_INET_H 1",
                "#define HAVE_FCNTL_H 1",
                "#define HAVE_INTTYPES_H 1",
                "#define HAVE_LIBGEN_H 1",
                "#define HAVE_LOCALE_H 1",
                "#define HAVE_NETDB_H 1",
                "#define HAVE_NETINET_IN_H 1",
                "#define HAVE_POLL_H 1",
                "#define HAVE_PWD_H 1",
                "#define HAVE_SIGNAL_H 1",
                "#define HAVE_STDBOOL_H 1",
                "#define HAVE_STDINT_H 1",
                "#define HAVE_STDLIB_H 1",
                "#define HAVE_STRINGS_H 1",
                "#define HAVE_STRING_H 1",
                "#define HAVE_SYS_IOCTL_H 1",
                "#define HAVE_SYS_PARAM_H 1",
                "#define HAVE_SYS_SELECT_H 1",
                "#define HAVE_SYS_SOCKET_H 1",
                "#define HAVE_SYS_STAT_H 1",
                "#define HAVE_SYS_TIME_H 1",
                "#define HAVE_SYS_TYPES_H 1",
                "#define HAVE_SYS_UTIME_H 0",
                "#define HAVE_TERMIOS_H 1",
                "#define HAVE_UNISTD_H 1",
                "#define HAVE_UTIME_H 1",
                "#define HAVE_BASENAME 1",
                "#define HAVE_FCNTL_O_NONBLOCK 1",
                "#define HAVE_FTRUNCATE 1",
                "#define HAVE_GETEUID 1",
                "#define HAVE_GETPWUID 1",
                "#define HAVE_GETTIMEOFDAY 1",
                "#define HAVE_GMTIME_R 1",
                "#define HAVE_LOCALTIME_R 1",
                "#define HAVE_PIPE 1",
                "#define HAVE_POLL 1",
                "#define HAVE_SELECT 1",
                "#define HAVE_SETLOCALE 1",
                "#define HAVE_SIGACTION 1",
                "#define HAVE_SIGINTERRUPT 1",
                "#define HAVE_SIGNAL 1",
                "#define HAVE_SIGSETJMP 1",
                "#define HAVE_STRCASECMP 1",
                "#define HAVE_STRDUP 1",
                "#define HAVE_STRERROR_R 1",
                "#define HAVE_STRTOK_R 1",
                "#define HAVE_STRTOLL 1",
                "#define HAVE_UTIME 1",
                "#define HAVE_UTIMES 1",
                "#define HAVE_CLOCK_GETTIME_MONOTONIC 1",
                "#define SIZEOF_INT 4",
                "#define SIZEOF_LONG 8",
                "#define SIZEOF_OFF_T 8",
                "#define SIZEOF_CURL_OFF_T 8",
                "#define SIZEOF_SIZE_T 8",
                "#define SIZEOF_TIME_T 8",
                "#define USE_OPENSSL 1",
                "#define HAVE_LIBZ 1",
                "#endif",
            }, "\n") .. "\n")
        end

        -- Dynamically parse `src/Makefile.inc` so ZERO source filenames are hardcoded.
        local mkInc = assert(fs.read(util.join(srcDir, "src", "Makefile.inc")), "missing curl src/Makefile.inc")
        local srcFiles = {}
        local seenSrc = {}
        for _, f in ipairs(parse_makefile_var(mkInc, "CURL_CFILES")) do
            local p = util.join(srcDir, "src", f)
            if fs.isfile(p) and not seenSrc[p] then seenSrc[p] = true; srcFiles[#srcFiles + 1] = p end
        end
        for _, f in ipairs(parse_makefile_var(mkInc, "CURLX_CFILES")) do
            local clean = f:gsub("^%.%./", "")
            local p = util.join(srcDir, clean)
            if fs.isfile(p) and not seenSrc[p] then seenSrc[p] = true; srcFiles[#srcFiles + 1] = p end
        end
        assert(#srcFiles > 10, "ports/curl/cli: failed to parse CURL_CFILES from src/Makefile.inc")

        local linkDeps = collect_link_closure(ctx)
        local libDirs, linkLibs, rpaths = {}, {}, {}
        local seenD, seenR = {}, {}
        local rpathOrigin = (prof.os == "macos" or prof.os == "darwin") and "@loader_path" or "$ORIGIN"
        local function resolve_dep_lib(dm, libName)
            local searchDirs = {}
            for _, d in ipairs(dm.libdirs or {}) do searchDirs[#searchDirs + 1] = d end
            if dm.prefix then
                searchDirs[#searchDirs + 1] = util.join(dm.prefix, "lib")
                searchDirs[#searchDirs + 1] = util.join(dm.prefix, "lib64")
            end
            local preferShared = (dm.linkage == "shared")
            local exts = preferShared
                and { ".so", ".dylib", ".a", ".lib" }
                or  { ".a", ".so", ".dylib", ".lib" }
            for _, d in ipairs(searchDirs) do
                for _, ext in ipairs(exts) do
                    local p = util.join(d, "lib" .. libName .. ext)
                    if fs.isfile(p) or fs.is_symlink(p) then return '"' .. p:gsub("\\", "/") .. '"' end
                    local p2 = util.join(d, libName .. ext)
                    if fs.isfile(p2) or fs.is_symlink(p2) then return '"' .. p2:gsub("\\", "/") .. '"' end
                end
            end
            return libName
        end
        for _, dm in ipairs(linkDeps) do
            for _, d in ipairs(dm.libdirs or {}) do
                if not seenD[d] then seenD[d] = true; libDirs[#libDirs + 1] = d end
            end
            for _, l in ipairs(dm.libs or {}) do
                linkLibs[#linkLibs + 1] = resolve_dep_lib(dm, l)
            end
            if dm.key and dm.scope ~= "system" then
                local rp = rpathOrigin .. "/../../" .. dm.key .. "/lib"
                if not seenR[rp] then seenR[rp] = true; rpaths[#rpaths + 1] = rp end
            end
        end
        if prof.os == "linux" then
            linkLibs[#linkLibs + 1] = "pthread"
            linkLibs[#linkLibs + 1] = "dl"
            linkLibs[#linkLibs + 1] = "m"
        end

        local defs = { "HAVE_CONFIG_H" }
        if libcurlDep.linkage ~= "shared" then
            defs[#defs + 1] = "CURL_STATICLIB"
        end

        local lines = {
            "cmake_minimum_required(VERSION 3.16)",
            "project(curl_cli LANGUAGES C)",
            "add_executable(curl_bin",
        }
        for _, sf in ipairs(srcFiles) do
            lines[#lines + 1] = '  "' .. sf:gsub("\\", "/") .. '"'
        end
        lines[#lines + 1] = ")"
        lines[#lines + 1] = "set_target_properties(curl_bin PROPERTIES OUTPUT_NAME curl)"
        lines[#lines + 1] = "target_compile_definitions(curl_bin PRIVATE " .. table.concat(defs, " ") .. ")"
        lines[#lines + 1] = 'target_include_directories(curl_bin PRIVATE "' .. genDir:gsub("\\", "/") .. '" "'
            .. util.join(srcDir, "src"):gsub("\\", "/") .. '" "'
            .. util.join(srcDir, "lib"):gsub("\\", "/") .. '" "'
            .. util.join(srcDir, "include"):gsub("\\", "/") .. '")'
        if type(libcurlDep.includes) == "table" and libcurlDep.includes[1] then
            lines[#lines + 1] = 'target_include_directories(curl_bin PRIVATE "' .. libcurlDep.includes[1]:gsub("\\", "/") .. '")'
        end
        if #libDirs > 0 then
            local qd = {}
            for _, d in ipairs(libDirs) do qd[#qd + 1] = '"' .. d:gsub("\\", "/") .. '"' end
            lines[#lines + 1] = "target_link_directories(curl_bin PRIVATE " .. table.concat(qd, " ") .. ")"
        end
        if #linkLibs > 0 then
            lines[#lines + 1] = "target_link_libraries(curl_bin PRIVATE " .. table.concat(linkLibs, " ") .. ")"
        end
        if #rpaths > 0 then
            lines[#lines + 1] = 'set_target_properties(curl_bin PROPERTIES INSTALL_RPATH "' .. table.concat(rpaths, ";")
                .. '" BUILD_WITH_INSTALL_RPATH FALSE INSTALL_RPATH_USE_LINK_PATH FALSE)'
        end
        lines[#lines + 1] = "install(TARGETS curl_bin RUNTIME DESTINATION bin)"

        local cmDir = util.join(ctx.build_dir, "cm_src")
        fs.mkdirs(cmDir)
        fs.write(util.join(cmDir, "CMakeLists.txt"), table.concat(lines, "\n") .. "\n")

        cmake.all({
            src = cmDir,
            build_dir = util.join(ctx.build_dir, "cm_build"),
            prefix = ctx.prefix,
            exec = ctx.exec,
            ctx_dep = ctx.dep,
            host_facts = ctx.host_facts,
            profile = prof,
            log = ctx.log,
            jobs = ctx.jobs,
            env = ctx.env,
        })

        return {
            binaries = { util.join(ctx.prefix, "bin") },
        }
    end,
}
