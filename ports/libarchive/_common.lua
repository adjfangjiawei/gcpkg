-- Unified Lightweight Atomic Build Engine for `ports/libarchive/*` (Boundary #48).
-- Architecture:
--   - `ports/libarchive/lib`      : renders `build/cmake/config.h.in` via `platform_macros.yaml`
--                                   (ZERO 2,300-line root CMake configure!), parses `libarchive/CMakeLists.txt`
--                                   dynamically, builds ONLY `libarchive`, exports pure relative CMake/pc +
--                                   `share/libarchive-internal/config.h`.
--   - `ports/libarchive/bsdtar`, `bsdcpio`, `bsdcat`, `bsdunzip` :
--                                   compile ONLY their own CLI sources + `libarchive_fe/` linking installed
--                                   `ports/libarchive/lib` with `$ORIGIN` RPATH (ZERO library rebuild!).
--   - `ports/libarchive`          : pure zero-rebuild umbrella.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function parse_cmake_set_list(text, varName)
    local out = {}
    local pat = "[Ss][Ee][Tt]%s*%(%s*" .. varName .. "%s+(.-)%)"
    local body = tostring(text or ""):match(pat)
    if not body then return out end
    for line in (body .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        local clean = line:gsub("#.*$", "")
        for tok in clean:gmatch("%S+") do
            tok = tok:gsub('^"(.*)"$', "%1")
            if tok ~= "" then out[#out + 1] = tok end
        end
    end
    return out
end

local function collect_link_closure(ctx, seedDep)
    local ordered, seen, allByKey = {}, {}, {}
    local depList = (type(ctx.deps) == "function") and ctx.deps() or {}
    for _, dm in ipairs(depList) do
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
    if seedDep then
        visit(seedDep)
    else
        for _, dm in ipairs(depList) do
            if dm and dm.key and dm.exports_link_artifacts ~= false then visit(dm) end
        end
    end
    return ordered
end

local function build_macros(ctx, prof, familyDir)
    local fs = ctx.fs
    local raw = yaml.parse(fs.read(util.join(familyDir, "platform_macros.yaml")) or "") or {}
    local macros = {}
    local function merge_layer(name)
        local blk = raw[name]
        if type(blk) == "table" then
            for k, v in pairs(blk) do macros[k] = v end
        end
    end
    merge_layer("common")
    if prof.os ~= "windows" then merge_layer("posix") end
    merge_layer(prof.os or "linux")
    if prof.arch == "x86" or prof.arch == "i686" or prof.arch == "armv7" then
        macros.SIZEOF_LONG_CODE = "#define SIZEOF_LONG 4"
        macros.SIZEOF_UNSIGNED_LONG_CODE = "#define SIZEOF_UNSIGNED_LONG 4"
    end

    local f = ctx.active_features or {}
    if f.zlib then macros.HAVE_ZLIB_H = true; macros.HAVE_LIBZ = true end
    if f.bzip2 then macros.HAVE_BZLIB_H = true; macros.HAVE_LIBBZ2 = true end
    if f.lzma then macros.HAVE_LZMA_H = true; macros.HAVE_LIBLZMA = true; macros.HAVE_LZMA_STREAM_ENCODER_MT = true end
    if f.zstd then macros.HAVE_ZSTD_H = true; macros.HAVE_LIBZSTD = true; macros.HAVE_ZSTD_compressStream = true end
    if f.lz4 then macros.HAVE_LZ4_H = true; macros.HAVE_LZ4HC_H = true; macros.HAVE_LIBLZ4 = true end
    if f.expat then macros.HAVE_EXPAT_H = true; macros.HAVE_LIBEXPAT = true end
    if f.pcre2 then macros.HAVE_PCRE2POSIX_H = true; macros.HAVE_LIBPCRE2 = true; macros.HAVE_LIBPCRE2POSIX = true end
    if f.openssl then
        macros.HAVE_LIBCRYPTO = true
        macros.HAVE_OPENSSL_EVP_H = true
        macros.ARCHIVE_CRYPTO_MD5_OPENSSL = true
        macros.ARCHIVE_CRYPTO_RMD160_OPENSSL = true
        macros.ARCHIVE_CRYPTO_SHA1_OPENSSL = true
        macros.ARCHIVE_CRYPTO_SHA256_OPENSSL = true
        macros.ARCHIVE_CRYPTO_SHA384_OPENSSL = true
        macros.ARCHIVE_CRYPTO_SHA512_OPENSSL = true
    elseif prof.os == "windows" then
        macros.ARCHIVE_CRYPTO_MD5_WIN = true
        macros.ARCHIVE_CRYPTO_SHA1_WIN = true
        macros.ARCHIVE_CRYPTO_SHA256_WIN = true
        macros.ARCHIVE_CRYPTO_SHA384_WIN = true
        macros.ARCHIVE_CRYPTO_SHA512_WIN = true
    end
    return macros
end

function M.build_lib(ctx)
    if ctx.mode == "external" or (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider) then
        local chDef = ctx.mode_def and ctx.mode_def.channel or {}
        local ch = ctx.use(chDef.provider or "plugins/channels/pkgconfig")
        return ch.install(ctx, chDef, { version_range = ctx.doc and ctx.doc.version_range })
    end

    local fs = ctx.fs
    local recipe = ctx.use("plugins/recipe")
    local atomic = recipe.atomic
    local tc = ctx.use("plugins/toolchain/c-toolchain")
    local cmake = ctx.use("plugins/systems/cmake")
    local acq = ctx.use("plugins/acquire/source-acquire")
    local prof = tc.target_profile(ctx.target_facts)
    local af = ctx.active_features or {}
    local isShared = (af.shared == true)
    local ver = tostring(ctx.version or "3.7.9")
    local familyDir = util.dirname(ctx.port_dir)

    local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
        scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
        cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
        offline = ctx.offline,
    })

    local genDir = util.join(ctx.build_dir, "gen")
    fs.mkdirs(genDir)
    local macros = build_macros(ctx, prof, familyDir)
    local cfgIn = assert(util.join(srcDir, "build", "cmake", "config.h.in"))
    local cfgOut = util.join(genDir, "config.h")
    atomic.render_config_h({
        template = cfgIn,
        output = cfgOut,
        macros = macros,
    })

    -- Dynamically parse `libarchive/CMakeLists.txt` (ZERO hardcoded C source list!)
    local laCmake = assert(fs.read(util.join(srcDir, "libarchive", "CMakeLists.txt")), "missing libarchive/CMakeLists.txt")
    local rawList = parse_cmake_set_list(laCmake, "libarchive_SOURCES")
    local srcFiles = {}
    local seenSrc = {}
    for _, f in ipairs(rawList) do
        if f:match("%.c$") then
            local p = util.join(srcDir, "libarchive", f)
            if fs.isfile(p) and not seenSrc[p] then seenSrc[p] = true; srcFiles[#srcFiles + 1] = p end
        end
    end
    -- Include bundled BLAKE2 reference sources (used by 7zip/rar5/zip filters)
    for _, extra in ipairs({ "archive_blake2sp_ref.c", "archive_blake2s_ref.c" }) do
        local p = util.join(srcDir, "libarchive", extra)
        if fs.isfile(p) and not seenSrc[p] then seenSrc[p] = true; srcFiles[#srcFiles + 1] = p end
    end
    if prof.os == "windows" then
        for _, wf in ipairs({ "archive_entry_copy_bhfi.c", "archive_read_disk_windows.c", "archive_windows.c", "archive_write_disk_windows.c", "filter_fork_windows.c" }) do
            local p = util.join(srcDir, "libarchive", wf)
            if fs.isfile(p) and not seenSrc[p] then seenSrc[p] = true; srcFiles[#srcFiles + 1] = p end
        end
    end
    assert(#srcFiles > 80, "ports/libarchive/lib: failed to parse libarchive_SOURCES (" .. tostring(#srcFiles) .. ")")

    local incDirs, libDirs, linkLibs, rpaths, pcReq = {}, {}, {}, {}, {}
    local seenI, seenL, seenR = {}, {}, {}
    local rpathOrigin = (prof.os == "macos" or prof.os == "darwin") and "@loader_path" or "$ORIGIN"
    rpaths[#rpaths + 1] = rpathOrigin
    seenR[rpathOrigin] = true

    local depMap = {
        { feat = "zlib",    port = "ports/zlib--madler",              pc = "zlib" },
        { feat = "bzip2",   port = "ports/bzip2--sourceware/libbz2",  pc = "bzip2" },
        { feat = "lzma",    port = "ports/xz--tukaani-project/liblzma", pc = "liblzma" },
        { feat = "zstd",    port = "ports/zstd--facebook/libzstd",    pc = "libzstd" },
        { feat = "lz4",     port = "ports/lz4/liblz4",                pc = "liblz4" },
        { feat = "openssl", port = "ports/openssl/crypto",            pc = "libcrypto" },
        { feat = "expat",   port = "ports/expat--libexpat/libexpat",  pc = "expat" },
        { feat = "pcre2",   port = "ports/pcre2--pcre2project/pcre2-8", pc = "libpcre2-8" },
    }
    for _, item in ipairs(depMap) do
        if af[item.feat] then
            local dm = ctx.dep(item.port)
            if dm then
                pcReq[#pcReq + 1] = item.pc
                for _, d in ipairs(dm.includes or {}) do
                    if not seenI[d] then seenI[d] = true; incDirs[#incDirs + 1] = d end
                end
                for _, d in ipairs(dm.libdirs or {}) do
                    if not seenL[d] then seenL[d] = true; libDirs[#libDirs + 1] = d end
                end
                for _, l in ipairs(dm.libs or {}) do
                    linkLibs[#linkLibs + 1] = l
                end
                if dm.key and dm.scope ~= "system" then
                    local rp = rpathOrigin .. "/../../" .. dm.key .. "/lib"
                    if not seenR[rp] then seenR[rp] = true; rpaths[#rpaths + 1] = rp end
                end
            end
        end
    end

    local pcPriv = {}
    if prof.os == "linux" then
        linkLibs[#linkLibs + 1] = "pthread"
        linkLibs[#linkLibs + 1] = "dl"
        pcPriv[#pcPriv + 1] = "-lpthread"
        pcPriv[#pcPriv + 1] = "-ldl"
    end

    local defs = { "HAVE_CONFIG_H", "PLATFORM_CONFIG_H=\"config.h\"", "_GNU_SOURCE" }
    if not isShared then defs[#defs + 1] = "LIBARCHIVE_STATIC" end

    local lines = {
        "cmake_minimum_required(VERSION 3.16)",
        "project(libarchive_atomic LANGUAGES C)",
        "add_library(archive " .. (isShared and "SHARED" or "STATIC"),
    }
    for _, sf in ipairs(srcFiles) do
        lines[#lines + 1] = '  "' .. sf:gsub("\\", "/") .. '"'
    end
    lines[#lines + 1] = ")"
    lines[#lines + 1] = "target_compile_definitions(archive PRIVATE " .. table.concat(defs, " ") .. ")"
    lines[#lines + 1] = 'target_include_directories(archive PRIVATE "' .. genDir:gsub("\\", "/") .. '" "'
        .. util.join(srcDir, "libarchive"):gsub("\\", "/") .. '")'
    if #incDirs > 0 then
        local qi = {}
        for _, d in ipairs(incDirs) do qi[#qi + 1] = '"' .. d:gsub("\\", "/") .. '"' end
        lines[#lines + 1] = "target_include_directories(archive PRIVATE " .. table.concat(qi, " ") .. ")"
    end
    if #libDirs > 0 then
        local ql = {}
        for _, d in ipairs(libDirs) do ql[#ql + 1] = '"' .. d:gsub("\\", "/") .. '"' end
        lines[#lines + 1] = "target_link_directories(archive PRIVATE " .. table.concat(ql, " ") .. ")"
    end
    if #linkLibs > 0 then
        lines[#lines + 1] = "target_link_libraries(archive PRIVATE " .. table.concat(linkLibs, " ") .. ")"
    end
    if isShared then
        lines[#lines + 1] = 'set_target_properties(archive PROPERTIES VERSION 13.7.9 SOVERSION 13 INSTALL_RPATH "'
            .. table.concat(rpaths, ";") .. '" BUILD_WITH_INSTALL_RPATH FALSE INSTALL_RPATH_USE_LINK_PATH FALSE)'
    else
        lines[#lines + 1] = "set_target_properties(archive PROPERTIES POSITION_INDEPENDENT_CODE ON)"
    end
    lines[#lines + 1] = "install(TARGETS archive ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)"
    lines[#lines + 1] = 'install(FILES "' .. util.join(srcDir, "libarchive", "archive.h"):gsub("\\", "/")
        .. '" "' .. util.join(srcDir, "libarchive", "archive_entry.h"):gsub("\\", "/") .. '" DESTINATION include)'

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

    -- Save rendered `config.h` for zero-reconfigure atomic CLI subports (`bsdtar`, `bsdcpio`, `bsdcat`, `bsdunzip`)
    local intDir = util.join(ctx.prefix, "share", "libarchive-internal")
    fs.mkdirs(intDir)
    fs.copy(cfgOut, util.join(intDir, "config.h"))

    local libNames = atomic.shared_lib_names("archive", "13.7.9", "13", prof.os)
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = "LibArchive",
        version = ver,
        target = "LibArchive::LibArchive",
        kind = isShared and "SHARED" or "STATIC",
        location = "lib/" .. (isShared and libNames.link or libNames.static),
        soname = isShared and libNames.soname or nil,
        compile_definitions = (not isShared) and { "LIBARCHIVE_STATIC" } or {},
    })
    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "libarchive",
        description = "library that can create and read several streaming archive formats",
        version = ver,
        libs = { "-larchive" },
        libs_private = pcPriv,
        requires_private = pcReq,
        cflags = (not isShared) and { "-DLIBARCHIVE_STATIC" } or {},
    })

    return {
        includes = { util.join(ctx.prefix, "include") },
        libdirs = { util.join(ctx.prefix, "lib") },
        libs = { "archive" },
        defines = (not isShared) and { "LIBARCHIVE_STATIC" } or {},
        linkage = isShared and "shared" or "static",
    }
end

function M.build_cli(ctx, toolName, subDir, cmakeListVar)
    if ctx.mode == "external" then
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
    end
    if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
        local ch = ctx.use(ctx.mode_def.channel.provider)
        return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
    end

    local fs = ctx.fs
    local recipe = ctx.use("plugins/recipe")
    local atomic = recipe.atomic
    local tc = ctx.use("plugins/toolchain/c-toolchain")
    local cmake = ctx.use("plugins/systems/cmake")
    local acq = ctx.use("plugins/acquire/source-acquire")
    local prof = tc.target_profile(ctx.target_facts)
    local familyDir = util.dirname(ctx.port_dir)

    local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
        scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
        cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
        offline = ctx.offline,
    })

    local libDep = assert(ctx.dep("ports/libarchive/lib"), "ports/libarchive/" .. toolName .. " requires installed ports/libarchive/lib")
    local genDir = util.join(ctx.build_dir, "gen")
    fs.mkdirs(genDir)
    local savedCfg = libDep.prefix and util.join(libDep.prefix, "share", "libarchive-internal", "config.h") or nil
    if savedCfg and fs.isfile(savedCfg) then
        fs.copy(savedCfg, util.join(genDir, "config.h"))
    else
        local macros = build_macros(ctx, prof, familyDir)
        atomic.render_config_h({
            template = util.join(srcDir, "build", "cmake", "config.h.in"),
            output = util.join(genDir, "config.h"),
            macros = macros,
        })
    end

    -- Dynamically parse `<subDir>/CMakeLists.txt` (ZERO hardcoded file lists, ZERO libarchive rebuild!)
    local cmTxt = assert(fs.read(util.join(srcDir, subDir, "CMakeLists.txt")), "missing " .. subDir .. "/CMakeLists.txt")
    local rawList = parse_cmake_set_list(cmTxt, cmakeListVar)
    local srcFiles, seenSrc = {}, {}
    for _, f in ipairs(rawList) do
        if f:match("%.c$") then
            local p = util.join(srcDir, subDir, f)
            if f:match("^%.%./") then
                local rel = f:gsub("^%.%./", "")
                p = util.join(srcDir, rel)
            end
            if fs.isfile(p) and not seenSrc[p] then seenSrc[p] = true; srcFiles[#srcFiles + 1] = p end
        end
    end
    if prof.os == "windows" then
        local wf = util.join(srcDir, subDir, toolName .. "_windows.c")
        if fs.isfile(wf) and not seenSrc[wf] then seenSrc[wf] = true; srcFiles[#srcFiles + 1] = wf end
    end
    assert(#srcFiles >= 2, "ports/libarchive/" .. toolName .. ": failed to parse " .. cmakeListVar)

    local linkDeps = collect_link_closure(ctx, libDep)
    local libDirs, linkLibs, rpaths = {}, {}, {}
    local seenL, seenR = {}, {}
    local rpathOrigin = (prof.os == "macos" or prof.os == "darwin") and "@loader_path" or "$ORIGIN"
    for _, dm in ipairs(linkDeps) do
        for _, d in ipairs(dm.libdirs or {}) do
            if not seenL[d] then seenL[d] = true; libDirs[#libDirs + 1] = d end
        end
        for _, l in ipairs(dm.libs or {}) do
            linkLibs[#linkLibs + 1] = l
        end
        if dm.key and dm.scope ~= "system" then
            local rp = rpathOrigin .. "/../../" .. dm.key .. "/lib"
            if not seenR[rp] then seenR[rp] = true; rpaths[#rpaths + 1] = rp end
        end
    end
    if prof.os == "linux" then
        linkLibs[#linkLibs + 1] = "pthread"
        linkLibs[#linkLibs + 1] = "dl"
    end

    local defs = { "HAVE_CONFIG_H", "PLATFORM_CONFIG_H=\"config.h\"", "_GNU_SOURCE" }
    if libDep.linkage ~= "shared" then defs[#defs + 1] = "LIBARCHIVE_STATIC" end

    local lines = {
        "cmake_minimum_required(VERSION 3.16)",
        "project(" .. toolName .. "_atomic LANGUAGES C)",
        "add_executable(" .. toolName,
    }
    for _, sf in ipairs(srcFiles) do
        lines[#lines + 1] = '  "' .. sf:gsub("\\", "/") .. '"'
    end
    lines[#lines + 1] = ")"
    lines[#lines + 1] = "target_compile_definitions(" .. toolName .. " PRIVATE " .. table.concat(defs, " ") .. ")"
    lines[#lines + 1] = 'target_include_directories(' .. toolName .. ' PRIVATE "' .. genDir:gsub("\\", "/") .. '" "'
        .. util.join(srcDir, subDir):gsub("\\", "/") .. '" "'
        .. util.join(srcDir, "libarchive_fe"):gsub("\\", "/") .. '" "'
        .. util.join(srcDir, "libarchive"):gsub("\\", "/") .. '")'
    if type(libDep.includes) == "table" and libDep.includes[1] then
        lines[#lines + 1] = 'target_include_directories(' .. toolName .. ' PRIVATE "' .. libDep.includes[1]:gsub("\\", "/") .. '")'
    end
    if #libDirs > 0 then
        local ql = {}
        for _, d in ipairs(libDirs) do ql[#ql + 1] = '"' .. d:gsub("\\", "/") .. '"' end
        lines[#lines + 1] = "target_link_directories(" .. toolName .. " PRIVATE " .. table.concat(ql, " ") .. ")"
    end
    if #linkLibs > 0 then
        lines[#lines + 1] = "target_link_libraries(" .. toolName .. " PRIVATE " .. table.concat(linkLibs, " ") .. ")"
    end
    if #rpaths > 0 then
        lines[#lines + 1] = 'set_target_properties(' .. toolName .. ' PROPERTIES INSTALL_RPATH "'
            .. table.concat(rpaths, ";") .. '" BUILD_WITH_INSTALL_RPATH FALSE INSTALL_RPATH_USE_LINK_PATH FALSE)'
    end
    lines[#lines + 1] = "install(TARGETS " .. toolName .. " RUNTIME DESTINATION bin)"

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
end

return M
