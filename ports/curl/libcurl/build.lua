-- Atomic `ports/curl/libcurl` (library only, ZERO curl CLI rebuild, pure relative CMake/pc).
local util = require("gcpkg.util")

local function find_lib(fs, dep, names)
    if not dep then return nil end
    local dirs = {}
    for _, d in ipairs(dep.libdirs or {}) do dirs[#dirs + 1] = d end
    if dep.prefix then
        dirs[#dirs + 1] = util.join(dep.prefix, "lib")
        dirs[#dirs + 1] = util.join(dep.prefix, "lib64")
    end
    for _, d in ipairs(dirs) do
        for _, n in ipairs(names) do
            local p = util.join(d, n)
            if fs.isfile(p) or fs.is_symlink(p) then return p end
        end
    end
    return nil
end

local function first_inc(dep)
    if not dep then return nil end
    if type(dep.includes) == "table" and dep.includes[1] then return dep.includes[1] end
    if dep.prefix then return util.join(dep.prefix, "include") end
    return nil
end

return {
    build = function(ctx)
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
        local ver = tostring(ctx.version or "8.13.0")

        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
            offline = ctx.offline,
        })

        local rpathOrigin = (prof.os == "macos" or prof.os == "darwin") and "@loader_path" or "$ORIGIN"
        local rpaths = { rpathOrigin }
        local seenRp = { [rpathOrigin] = true }
        for _, dm in ipairs(ctx.deps and ctx.deps() or {}) do
            if dm and dm.key and dm.scope ~= "system" then
                local rp = rpathOrigin .. "/../../" .. dm.key .. "/lib"
                if not seenRp[rp] then seenRp[rp] = true; rpaths[#rpaths + 1] = rp end
            end
        end

        local args = {
            "-DBUILD_SHARED_LIBS=" .. (isShared and "ON" or "OFF"),
            "-DBUILD_STATIC_LIBS=" .. (isShared and "OFF" or "ON"),
            "-DBUILD_CURL_EXE=OFF",
            "-DBUILD_TESTING=OFF",
            "-DBUILD_EXAMPLES=OFF",
            "-DBUILD_LIBCURL_DOCS=OFF",
            "-DBUILD_MISC_DOCS=OFF",
            "-DENABLE_CURL_MANUAL=OFF",
            "-DCURL_USE_LIBPSL=OFF",
            "-DUSE_LIBIDN2=OFF",
            "-DCURL_DISABLE_LDAP=ON",
            "-DCURL_DISABLE_LDAPS=ON",
            "-DCURL_DISABLE_NTLM=OFF",
            "-DCURL_USE_GSSAPI=OFF",
            "-DCMAKE_DISABLE_FIND_PACKAGE_Perl=ON",
            "-DCMAKE_DISABLE_FIND_PACKAGE_GSS=ON",
            "-DCMAKE_DISABLE_FIND_PACKAGE_LDAP=ON",
            "-DCMAKE_DISABLE_FIND_PACKAGE_LibPSL=ON",
            "-DCMAKE_DISABLE_FIND_PACKAGE_Libidn2=ON",
            "-DENABLE_IPV6=" .. ((af.ipv6 ~= false) and "ON" or "OFF"),
            "-DCMAKE_INSTALL_LIBDIR=lib",
            "-DCMAKE_INSTALL_RPATH=" .. table.concat(rpaths, ";"),
            "-DCMAKE_BUILD_WITH_INSTALL_RPATH=OFF",
            "-DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF",
        }

        local pcReq = {}
        local pcPriv = {}

        if af.openssl then
            local sslDep = ctx.dep("ports/openssl/ssl")
            local cryDep = ctx.dep("ports/openssl/crypto") or sslDep
            local sslLib = find_lib(fs, sslDep, { "libssl.so", "libssl.dylib", "libssl.a", "ssl.lib" })
            local cryLib = find_lib(fs, cryDep, { "libcrypto.so", "libcrypto.dylib", "libcrypto.a", "crypto.lib" })
            local incDir = first_inc(cryDep) or first_inc(sslDep)
            args[#args + 1] = "-DCURL_USE_OPENSSL=ON"
            if incDir then args[#args + 1] = "-DOPENSSL_INCLUDE_DIR=" .. incDir end
            if sslLib then args[#args + 1] = "-DOPENSSL_SSL_LIBRARY=" .. sslLib end
            if cryLib then args[#args + 1] = "-DOPENSSL_CRYPTO_LIBRARY=" .. cryLib end
            pcReq[#pcReq + 1] = "openssl"
        else
            args[#args + 1] = "-DCURL_USE_OPENSSL=OFF"
        end

        if af.zlib then
            local zDep = ctx.dep("ports/zlib--madler")
            local zLib = find_lib(fs, zDep, { "libz.so", "libz.dylib", "libz.a", "zlib.lib", "z.lib" })
            local zInc = first_inc(zDep)
            args[#args + 1] = "-DCURL_ZLIB=ON"
            if zInc then args[#args + 1] = "-DZLIB_INCLUDE_DIR=" .. zInc end
            if zLib then args[#args + 1] = "-DZLIB_LIBRARY=" .. zLib end
            pcReq[#pcReq + 1] = "zlib"
        else
            args[#args + 1] = "-DCURL_ZLIB=OFF"
        end

        if af.zstd then
            local zsDep = ctx.dep("ports/zstd--facebook/libzstd")
            local zsLib = find_lib(fs, zsDep, { "libzstd.so", "libzstd.dylib", "libzstd.a", "zstd.lib" })
            local zsInc = first_inc(zsDep)
            args[#args + 1] = "-DCURL_ZSTD=ON"
            if zsInc then args[#args + 1] = "-DZstd_INCLUDE_DIR=" .. zsInc end
            if zsLib then args[#args + 1] = "-DZstd_LIBRARY=" .. zsLib end
            pcReq[#pcReq + 1] = "libzstd"
        else
            args[#args + 1] = "-DCURL_ZSTD=OFF"
        end

        if af.brotli then
            local brDec = ctx.dep("ports/brotli--google/dec")
            local brCom = ctx.dep("ports/brotli--google/common")
            local dLib = find_lib(fs, brDec, { "libbrotlidec.so", "libbrotlidec.dylib", "libbrotlidec.a" })
            local cLib = find_lib(fs, brCom, { "libbrotlicommon.so", "libbrotlicommon.dylib", "libbrotlicommon.a" })
            local bInc = first_inc(brDec) or first_inc(brCom)
            args[#args + 1] = "-DCURL_BROTLI=ON"
            if bInc then args[#args + 1] = "-DBROTLI_INCLUDE_DIR=" .. bInc end
            if dLib then args[#args + 1] = "-DBROTLIDEC_LIBRARY=" .. dLib end
            if cLib then args[#args + 1] = "-DBROTLICOMMON_LIBRARY=" .. cLib end
            pcReq[#pcReq + 1] = "libbrotlidec"
        else
            args[#args + 1] = "-DCURL_BROTLI=OFF"
        end

        if af.http2 then
            local ngDep = ctx.dep("ports/nghttp2/libnghttp2")
            local ngLib = find_lib(fs, ngDep, { "libnghttp2.so", "libnghttp2.dylib", "libnghttp2.a" })
            local ngInc = first_inc(ngDep)
            args[#args + 1] = "-DUSE_NGHTTP2=ON"
            if ngInc then args[#args + 1] = "-DNGHTTP2_INCLUDE_DIR=" .. ngInc end
            if ngLib then args[#args + 1] = "-DNGHTTP2_LIBRARY=" .. ngLib end
            pcReq[#pcReq + 1] = "libnghttp2"
        else
            args[#args + 1] = "-DUSE_NGHTTP2=OFF"
        end

        if af.ssh then
            local shDep = ctx.dep("ports/libssh2")
            local shLib = find_lib(fs, shDep, { "libssh2.so", "libssh2.dylib", "libssh2.a" })
            local shInc = first_inc(shDep)
            args[#args + 1] = "-DCURL_USE_LIBSSH2=ON"
            if shInc then args[#args + 1] = "-DLIBSSH2_INCLUDE_DIR=" .. shInc end
            if shLib then args[#args + 1] = "-DLIBSSH2_LIBRARY=" .. shLib end
            pcReq[#pcReq + 1] = "libssh2"
        else
            args[#args + 1] = "-DCURL_USE_LIBSSH2=OFF"
        end

        if prof.os == "linux" then
            pcPriv[#pcPriv + 1] = "-lpthread"
            pcPriv[#pcPriv + 1] = "-ldl"
        end

        cmake.all({
            src = srcDir,
            build_dir = ctx.build_dir,
            prefix = ctx.prefix,
            exec = ctx.exec,
            ctx_dep = ctx.dep,
            host_facts = ctx.host_facts,
            profile = prof,
            log = ctx.log,
            jobs = ctx.jobs,
            env = ctx.env,
            args = args,
        })

        -- Preserve generated `curl_config.h` so atomic `ports/curl/cli` builds with ZERO re-configure!
        local genCfg = util.join(ctx.build_dir, "lib", "curl_config.h")
        if fs.isfile(genCfg) then
            local intDir = util.join(ctx.prefix, "share", "curl-internal")
            fs.mkdirs(intDir)
            fs.copy(genCfg, util.join(intDir, "curl_config.h"))
        end

        -- Overwrite upstream absolute-path CMake & pc files with pure relative relocatable packages.
        local cmakeDir = util.join(ctx.prefix, "lib", "cmake", "CURL")
        if fs.isdir(cmakeDir) then fs.rm(cmakeDir) end
        local libNames = atomic.shared_lib_names("curl", "4.8.0", "4", prof.os)
        atomic.write_cmake_config({
            prefix = ctx.prefix,
            package = "CURL",
            version = ver,
            target = "CURL::libcurl",
            kind = isShared and "SHARED" or "STATIC",
            location = "lib/" .. (isShared and libNames.link or libNames.static),
            soname = isShared and libNames.soname or nil,
            compile_definitions = (not isShared) and { "CURL_STATICLIB" } or {},
        })
        atomic.write_pkgconfig({
            prefix = ctx.prefix,
            name = "libcurl",
            description = "Library to transfer files with ftp, http, etc.",
            version = ver,
            libs = { "-lcurl" },
            libs_private = pcPriv,
            requires_private = pcReq,
            cflags = (not isShared) and { "-DCURL_STATICLIB" } or {},
        })

        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "curl" },
            defines = (not isShared) and { "CURL_STATICLIB" } or {},
            linkage = isShared and "shared" or "static",
        }
    end,
}
