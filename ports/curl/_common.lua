-- Unified Lightweight Atomic Build Engine for `ports/curl/*` (Redline 6 / §7.3).
-- Architecture (ZERO upstream root CMakeLists.txt, ZERO proto-mail/proto-misc/giant core):
--   L0 `ports/curl/config`            : pure-platform `curl_config.h`, public `curl/*.h`, ABI-stable patched `urldata.h`
--   L1 Shared internal `curlx`        : shared between `libcurl` and `cli` (ZERO duplicate compilation!)
--   L1 Core functional atoms (16)     : containers, mprintf, parsedate, rand, speedcheck, thrdqueue, netrc,
--                                       urlapi, cookie, mime, hsts, altsvc, pingpong, cfilters, transfer, easy
--   L1 Networking/Auth/Crypto (12)    : vdns, vauth-{basic,digest,ntlm,sasl,spnego,oauth2,sigv4},
--                                       vtls (-> openssl/ssl), vssh (-> libssh2/lib), vquic, proxy, encoding (-> zlib/zstd)
--   L1 Per-protocol atoms (14)        : proto-{http,ftp,file,smtp,imap,pop3,tftp,rtsp,dict,telnet,gopher,smb,mqtt,ldap}
--   L2 Thin assembly `libcurl`        : compiles ONLY 5 tiny dispatch/option glue files (`url.c` patched per enabled protocols!)
--                                       and thin-assembles all enabled atom `.a` archives (ZERO atom C recompilation!)
--   L3 `cli`                          : strictly `src/*.c` linking `curlx` + `libcurl`
--   Root `ports/curl`                 : zero-rebuild umbrella meta port
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

-- Exact 100% complete, disjoint classification of all 179 `lib/*.c` files in curl 8.13.x.
local SOURCE_MAP = {
    -- curlx (shared with CLI)
    ["base64.c"]              = "curlx",
    ["curl_multibyte.c"]      = "curlx",
    ["dynbuf.c"]              = "curlx",
    ["nonblock.c"]            = "curlx",
    ["strparse.c"]            = "curlx",
    ["strcase.c"]             = "curlx",
    ["timediff.c"]            = "curlx",
    ["timeval.c"]             = "curlx",
    ["version_win32.c"]       = "curlx",
    ["warnless.c"]            = "curlx",
    -- containers
    ["hash.c"]                = "containers",
    ["hash_offt.c"]           = "containers",
    ["llist.c"]               = "containers",
    ["slist.c"]               = "containers",
    ["splay.c"]               = "containers",
    ["bufq.c"]                = "containers",
    ["bufref.c"]              = "containers",
    ["dynhds.c"]              = "containers",
    -- single-point core functional atoms
    ["mprintf.c"]             = "mprintf",
    ["parsedate.c"]           = "parsedate",
    ["rand.c"]                = "rand",
    ["speedcheck.c"]          = "speedcheck",
    ["progress.c"]            = "speedcheck",
    ["curl_threads.c"]        = "thrdqueue",
    ["thrdqueue.c"]           = "thrdqueue",
    ["socketpair.c"]          = "thrdqueue",
    ["select.c"]              = "thrdqueue",
    ["netrc.c"]               = "netrc",
    ["curl_get_line.c"]       = "netrc",
    ["urlapi.c"]              = "urlapi",
    ["escape.c"]              = "urlapi",
    ["idn.c"]                 = "urlapi",
    ["curl_fnmatch.c"]        = "urlapi",
    ["strequal.c"]            = "urlapi",
    ["strdup.c"]              = "urlapi",
    ["curl_memrchr.c"]        = "urlapi",
    ["cookie.c"]              = "cookie",
    ["psl.c"]                 = "cookie",
    ["mime.c"]                = "mime",
    ["formdata.c"]            = "mime",
    ["fopen.c"]               = "mime",
    ["rename.c"]              = "mime",
    ["hsts.c"]                = "hsts",
    ["altsvc.c"]              = "altsvc",
    ["pingpong.c"]            = "pingpong",
    -- cfilters & socket/platform transport base
    ["cfilters.c"]            = "cfilters",
    ["cf-socket.c"]           = "cfilters",
    ["cf-https-connect.c"]    = "cfilters",
    ["connect.c"]             = "cfilters",
    ["conncache.c"]           = "cfilters",
    ["cshutdn.c"]             = "cfilters",
    ["if2ip.c"]               = "cfilters",
    ["inet_ntop.c"]           = "cfilters",
    ["inet_pton.c"]           = "cfilters",
    ["curl_addrinfo.c"]       = "cfilters",
    ["curl_gethostname.c"]    = "cfilters",
    ["curl_endian.c"]         = "cfilters",
    ["getenv.c"]              = "cfilters",
    ["strerror.c"]            = "cfilters",
    ["curl_trc.c"]            = "cfilters",
    ["memdebug.c"]            = "cfilters",
    ["dllmain.c"]             = "cfilters",
    ["system_win32.c"]        = "cfilters",
    ["macos.c"]               = "cfilters",
    ["amigaos.c"]             = "cfilters",
    -- transfer & multi event engine
    ["transfer.c"]            = "transfer",
    ["request.c"]             = "transfer",
    ["multi.c"]               = "transfer",
    ["multi_ev.c"]            = "transfer",
    ["share.c"]               = "transfer",
    ["sendf.c"]               = "transfer",
    ["cw-out.c"]              = "transfer",
    ["cw-pause.c"]            = "transfer",
    ["headers.c"]             = "transfer",
    ["curl_range.c"]          = "transfer",
    ["getinfo.c"]             = "transfer",
    -- easy
    ["easy.c"]                = "easy",
    -- vdns
    ["hostip.c"]              = "vdns",
    ["hostip4.c"]             = "vdns",
    ["hostip6.c"]             = "vdns",
    ["hostasyn.c"]            = "vdns",
    ["hostsyn.c"]             = "vdns",
    ["asyn-thread.c"]         = "vdns",
    ["asyn-ares.c"]           = "vdns",
    ["doh.c"]                 = "vdns",
    ["httpsrr.c"]             = "vdns",
    -- vauth-* (7 distinct auth atoms)
    ["vauth/vauth.c"]         = "vauth-basic",
    ["vauth/cleartext.c"]     = "vauth-basic",
    ["vauth/cram.c"]          = "vauth-basic",
    ["hmac.c"]                = "vauth-basic",
    ["md4.c"]                 = "vauth-basic",
    ["md5.c"]                 = "vauth-basic",
    ["sha256.c"]              = "vauth-basic",
    ["curl_sha512_256.c"]     = "vauth-basic",
    ["curl_des.c"]            = "vauth-basic",
    ["vauth/digest.c"]        = "vauth-digest",
    ["vauth/digest_sspi.c"]   = "vauth-digest",
    ["http_digest.c"]         = "vauth-digest",
    ["vauth/ntlm.c"]          = "vauth-ntlm",
    ["vauth/ntlm_sspi.c"]     = "vauth-ntlm",
    ["curl_ntlm_core.c"]      = "vauth-ntlm",
    ["http_ntlm.c"]           = "vauth-ntlm",
    ["curl_sasl.c"]           = "vauth-sasl",
    ["vauth/gsasl.c"]         = "vauth-sasl",
    ["vauth/spnego_gssapi.c"] = "vauth-spnego",
    ["vauth/spnego_sspi.c"]   = "vauth-spnego",
    ["vauth/krb5_gssapi.c"]   = "vauth-spnego",
    ["vauth/krb5_sspi.c"]     = "vauth-spnego",
    ["curl_gssapi.c"]         = "vauth-spnego",
    ["curl_sspi.c"]           = "vauth-spnego",
    ["http_negotiate.c"]      = "vauth-spnego",
    ["krb5.c"]                = "vauth-spnego",
    ["vauth/oauth2.c"]        = "vauth-oauth2",
    ["http_aws_sigv4.c"]      = "vauth-sigv4",
    -- vtls (OpenSSL backend; alternative TLS backends explicitly excluded)
    ["vtls/vtls.c"]           = "vtls",
    ["vtls/vtls_scache.c"]    = "vtls",
    ["vtls/vtls_spack.c"]     = "vtls",
    ["vtls/hostcheck.c"]      = "vtls",
    ["vtls/keylog.c"]         = "vtls",
    ["vtls/cipher_suite.c"]   = "vtls",
    ["vtls/x509asn1.c"]       = "vtls",
    ["vtls/openssl.c"]        = "vtls",
    ["vtls/bearssl.c"]        = "_excluded",
    ["vtls/gtls.c"]           = "_excluded",
    ["vtls/mbedtls.c"]        = "_excluded",
    ["vtls/mbedtls_threadlock.c"] = "_excluded",
    ["vtls/rustls.c"]         = "_excluded",
    ["vtls/schannel.c"]       = "_excluded",
    ["vtls/schannel_verify.c"] = "_excluded",
    ["vtls/sectransp.c"]      = "_excluded",
    ["vtls/wolfssl.c"]        = "_excluded",
    -- vssh (libssh2 backend)
    ["vssh/curl_path.c"]      = "vssh",
    ["vssh/libssh2.c"]        = "vssh",
    ["vssh/libssh.c"]         = "_excluded",
    ["vssh/wolfssh.c"]        = "_excluded",
    -- vquic
    ["vquic/vquic.c"]         = "vquic",
    ["vquic/vquic-tls.c"]     = "vquic",
    ["vquic/curl_msh3.c"]     = "_excluded",
    ["vquic/curl_ngtcp2.c"]   = "_excluded",
    ["vquic/curl_osslq.c"]    = "_excluded",
    ["vquic/curl_quiche.c"]   = "_excluded",
    -- proxy (cf-h1-proxy + cf-h2-proxy + cf-haproxy + http_proxy + noproxy + socks*)
    ["cf-h1-proxy.c"]         = "proxy",
    ["cf-h2-proxy.c"]         = "proxy",
    ["cf-haproxy.c"]          = "proxy",
    ["http_proxy.c"]          = "proxy",
    ["noproxy.c"]             = "proxy",
    ["socks.c"]               = "proxy",
    ["socks_gssapi.c"]        = "proxy",
    ["socks_sspi.c"]          = "proxy",
    -- encoding
    ["content_encoding.c"]    = "encoding",
    -- 14 per-protocol atoms (ZERO proto-mail / ZERO proto-misc!)
    ["http.c"]                = "proto-http",
    ["http1.c"]               = "proto-http",
    ["http2.c"]               = "proto-http",
    ["http_chunks.c"]         = "proto-http",
    ["ws.c"]                  = "proto-http",
    ["ftp.c"]                 = "proto-ftp",
    ["ftplistparser.c"]       = "proto-ftp",
    ["fileinfo.c"]            = "proto-ftp",
    ["file.c"]                = "proto-file",
    ["smtp.c"]                = "proto-smtp",
    ["imap.c"]                = "proto-imap",
    ["pop3.c"]                = "proto-pop3",
    ["tftp.c"]                = "proto-tftp",
    ["rtsp.c"]                = "proto-rtsp",
    ["curl_rtmp.c"]           = "proto-rtsp",
    ["dict.c"]                = "proto-dict",
    ["telnet.c"]              = "proto-telnet",
    ["gopher.c"]              = "proto-gopher",
    ["smb.c"]                 = "proto-smb",
    ["mqtt.c"]                = "proto-mqtt",
    ["ldap.c"]                = "proto-ldap",
    ["openldap.c"]            = "proto-ldap",
    -- thin-assembly glue (ONLY 5 tiny files compiled in ports/curl/libcurl)
    ["url.c"]                 = "_assembly_glue",
    ["version.c"]             = "_assembly_glue",
    ["setopt.c"]              = "_assembly_glue",
    ["easyoptions.c"]         = "_assembly_glue",
    ["easygetopt.c"]          = "_assembly_glue",
}

local ALL_ATOMS_ORDER = {
    "easy",
    "proto-http", "proto-ftp", "proto-file", "proto-smtp", "proto-imap",
    "proto-pop3", "proto-tftp", "proto-rtsp", "proto-dict", "proto-telnet",
    "proto-gopher", "proto-smb", "proto-mqtt", "proto-ldap",
    "proxy", "encoding", "vtls", "vssh", "vquic",
    "vauth-sigv4", "vauth-oauth2", "vauth-spnego", "vauth-sasl", "vauth-ntlm", "vauth-digest", "vauth-basic",
    "vdns", "transfer", "cfilters", "pingpong",
    "altsvc", "hsts", "mime", "cookie", "urlapi", "netrc",
    "thrdqueue", "speedcheck", "rand", "parsedate", "mprintf", "containers", "curlx",
}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

local function first_inc(dep)
    if not dep then return nil end
    if type(dep.includes) == "table" and dep.includes[1] then return dep.includes[1] end
    if dep.prefix then return util.join(dep.prefix, "include") end
    return nil
end

local function collect_atom_sources(fs, libDir, atomName, activeFeatures)
    local af = activeFeatures or {}
    local extraAllowed = {}
    if atomName == "vtls" then
        if af.mbedtls then extraAllowed["vtls/mbedtls.c"] = true; extraAllowed["vtls/mbedtls_threadlock.c"] = true end
        if af.wolfssl then extraAllowed["vtls/wolfssl.c"] = true end
        if af.gnutls then extraAllowed["vtls/gtls.c"] = true end
        if af.schannel then extraAllowed["vtls/schannel.c"] = true; extraAllowed["vtls/schannel_verify.c"] = true end
        if af.sectransp then extraAllowed["vtls/sectransp.c"] = true end
    elseif atomName == "vquic" then
        if af["http3-ngtcp2"] then extraAllowed["vquic/curl_ngtcp2.c"] = true end
        if af["http3-openssl"] then extraAllowed["vquic/curl_osslq.c"] = true end
    end
    local out = {}
    local files = fs.walk_files(libDir) or {}
    table.sort(files)
    for _, rel in ipairs(files) do
        local norm = rel:gsub("\\", "/")
        if norm:match("%.c$") then
            -- Support curl 8.14+ curlx/ subdir transparently
            local lookup = norm:gsub("^curlx/", "")
            local owner = SOURCE_MAP[norm] or SOURCE_MAP[lookup]
            if not owner then
                error("E_RECIPE_SOURCE_DRIFT: curl unclassified upstream source lib/" .. norm)
            end
            if owner == atomName then
                if not (atomName == "vtls" and norm == "vtls/openssl.c" and af["no-openssl"] == true) then
                    out[#out + 1] = util.join(libDir, norm)
                end
            elseif extraAllowed[norm] then
                out[#out + 1] = util.join(libDir, norm)
            end
        end
    end
    assert(#out > 0, "curl/" .. atomName .. ": resolved 0 source files in " .. libDir)
    return out
end

function M.config()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "8.13.0")
            atomic.check_version_range(ctx.name, ver, "8.0.0", "13.99.99")

            local srcDir = recipe.acquire_source(ctx)
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
            local af = ctx.active_features or {}
            if af["no-ipv6"] ~= true then
                macros.USE_IPV6 = 1
            end
            local curlOs = string.format('"%s-unknown-%s"', tostring(prof.arch or "x86_64"), tostring(prof.os or "linux"))
            macros.OS = curlOs
            macros.CURL_OS = curlOs

            local incDir = util.join(ctx.prefix, "include")
            local pubCurlDir = util.join(incDir, "curl")
            local privDir = util.join(ctx.prefix, "share", "curl-internal")
            fs.mkdirs(pubCurlDir)
            fs.mkdirs(privDir)

            atomic.render_config_h({ output = util.join(privDir, "curl_config.h"), macros = macros, guard = "GCPKG_CURL_CONFIG_H" })

            -- Install public include/curl/*.h
            local srcPub = util.join(srcDir, "include", "curl")
            for _, rel in ipairs(fs.walk_files(srcPub) or {}) do
                if rel:match("%.h$") then
                    fs.copy(util.join(srcPub, rel), util.join(pubCurlDir, rel))
                end
            end

            -- Copy internal lib/**/*.h headers into privDir
            local srcLib = util.join(srcDir, "lib")
            for _, rel in ipairs(fs.walk_files(srcLib) or {}) do
                if rel:match("%.h$") then
                    local dstF = util.join(privDir, rel)
                    fs.mkdirs(util.dirname(dstF))
                    fs.copy(util.join(srcLib, rel), dstF)
                end
            end

            -- §7.0.4 Patch `urldata.h` in privDir so `struct Curl_easy` / `struct connectdata` have
            -- 100% IDENTICAL ABI layout across all 44 atoms without polluting L0 config with optional
            -- external library headers (`libssh2.h`, `openssl/*.h`, `nghttp2/*.h`)!
            local origUrldata = util.join(srcLib, "urldata.h")
            local patchedUrldata = util.join(privDir, "urldata.h")
            atomic.patch_file_anchors(origUrldata, patchedUrldata, {
                {
                    desc = "pad union proto so optional sshc member never alters struct connectdata size",
                    find = "unsigned int unused:1; /* avoids empty union */",
                    replace = "unsigned char _gcpkg_proto_pad[1024];\n    unsigned int unused:1; /* avoids empty union */",
                    min_matches = 1,
                    max_matches = 1,
                },
                {
                    desc = "keep pure-curl-type OpenSSL pointer/flags slot ABI-invariant",
                    find = "#if defined(USE_OPENSSL)\n  /* void instead of ENGINE to avoid bleeding OpenSSL into this header */",
                    replace = "#if 1 /* gcpkg ABI-invariant slot (USE_OPENSSL) */\n  /* void instead of ENGINE to avoid bleeding OpenSSL into this header */",
                    min_matches = 1,
                    max_matches = 1,
                },
                {
                    desc = "keep pure-curl-type nghttp2 priority struct ABI-invariant",
                    find = "#ifdef USE_NGHTTP2\nstruct Curl_data_prio_node {",
                    replace = "#if 1 /* gcpkg ABI-invariant slot (USE_NGHTTP2) */\nstruct Curl_data_prio_node {",
                    min_matches = 1,
                    max_matches = 1,
                },
                {
                    desc = "keep pure-curl-type nghttp2 priority fields ABI-invariant",
                    find = "#ifdef USE_NGHTTP2\n  /* tree like dependencies only implemented in nghttp2 */",
                    replace = "#if 1 /* gcpkg ABI-invariant slot (USE_NGHTTP2) */\n  /* tree like dependencies only implemented in nghttp2 */",
                    min_matches = 1,
                    max_matches = 1,
                },
                {
                    desc = "keep pure-curl-type nghttp2 exclusive bit ABI-invariant",
                    find = "  int weight;\n#ifdef USE_NGHTTP2\n  BIT(exclusive);\n#endif",
                    replace = "  int weight;\n  BIT(exclusive);",
                    min_matches = 1,
                    max_matches = 1,
                },
                {
                    desc = "keep pure-curl-type SSH string enum slots ABI-invariant",
                    find = "#ifdef USE_SSH\n  STRING_SSH_PRIVATE_KEY,",
                    replace = "#if 1 /* gcpkg ABI-invariant slot (USE_SSH) */\n  STRING_SSH_PRIVATE_KEY,",
                    min_matches = 1,
                    max_matches = 1,
                },
                {
                    desc = "keep pure-curl-type libssh2 hostkey callback slots ABI-invariant",
                    find = "#ifdef USE_LIBSSH2\n  curl_sshhostkeycallback ssh_hostkeyfunc;",
                    replace = "#if 1 /* gcpkg ABI-invariant slot (USE_LIBSSH2) */\n  curl_sshhostkeycallback ssh_hostkeyfunc;",
                    min_matches = 1,
                    max_matches = 1,
                },
                {
                    desc = "keep pure-curl-type SSH key callback slots ABI-invariant",
                    find = "#ifdef USE_SSH\n  curl_sshkeycallback ssh_keyfunc;",
                    replace = "#if 1 /* gcpkg ABI-invariant slot (USE_SSH) */\n  curl_sshkeycallback ssh_keyfunc;",
                    min_matches = 1,
                    max_matches = 1,
                },
                {
                    desc = "keep pure-curl-type SSH compression bit ABI-invariant",
                    find = "#ifdef USE_SSH\n  BIT(ssh_compression);",
                    replace = "#if 1 /* gcpkg ABI-invariant slot (USE_SSH) */\n  BIT(ssh_compression);",
                    min_matches = 1,
                    max_matches = 1,
                },
            }, { port = ctx.name, fs = ctx.fs })

            local lic = util.join(srcDir, "COPYING")
            if fs.isfile(lic) then
                fs.mkdirs(util.join(ctx.prefix, "share", "doc", "curl"))
                fs.copy(lic, util.join(ctx.prefix, "share", "doc", "curl", "COPYING"))
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "curl_config",
                target = "CURL::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "curl_config",
                file = "curl_config",
                description = "curl L0 pure-platform config and canonical headers",
                version = ver,
                libs = {},
            })
            return {
                includes = { incDir },
                libdirs = {},
                libs = {},
                cmake_package = "curl_config",
                cmake_target = "CURL::config",
                pc_name = "curl_config",
            }
        end,
        formal_install = function(ctx)
            local vfs = ctx.fs
            local ver = tostring(ctx.version or "8.13.0")
            local fprefix = ctx.final_prefix or ctx.prefix
            local facts = ctx.target_facts or {}
            local src = ctx.mode_def and ctx.mode_def.source
            if src and src.url then
                ctx.sim:fetch_source(src.url, src.sha256, { cached = (src.sha256 ~= nil and src.sha256 ~= "" and not (ctx.faults and ctx.faults.network_down)) })
            end
            local pmPath = util.join(ctx.port_dir, "..", "platform_macros.yaml")
            local pmText = vfs.read(pmPath)
            local pmRaw = pmText and yaml.parse(pmText) or {}
            local osName = tostring(facts.os or "linux")
            local arch = tostring(facts.arch or "x86_64")
            local bits = (arch == "x86" or arch == "armv7" or arch == "wasm32") and "32" or "64"
            local posix = (osName ~= "windows")
            local macros = {}
            local function merge(t) if type(t) == "table" then for k, v in pairs(t) do macros[k] = v end end end
            local m = pmRaw.macros or {}
            merge(m.base)
            if posix then merge(m.posix) end
            if type(m.os) == "table" then merge(m.os[osName]) end
            if type(m.bits) == "table" then merge(m.bits[bits]) end
            local af = ctx.active_features or {}
            if af["no-ipv6"] ~= true then
                macros.USE_IPV6 = 1
            end
            macros.OS = string.format('"%s-unknown-%s"', arch, osName)
            macros.CURL_OS = macros.OS

            local pubCurlDir = util.join(ctx.prefix, "include", "curl")
            local privDir = util.join(ctx.prefix, "share", "curl-internal")
            vfs.mkdirs(pubCurlDir); vfs.mkdirs(privDir)
            local lines = { "#ifndef GCPKG_CURL_CONFIG_H", "#define GCPKG_CURL_CONFIG_H" }
            local ks = {}
            for k in pairs(macros) do ks[#ks + 1] = k end
            table.sort(ks)
            for _, k in ipairs(ks) do lines[#lines + 1] = "#define " .. k .. " " .. tostring(macros[k]) end
            lines[#lines + 1] = "#endif\n"
            vfs.write(util.join(privDir, "curl_config.h"), table.concat(lines, "\n"))
            vfs.write(util.join(pubCurlDir, "curl.h"), "/* formal curl.h " .. ver .. " */\n")
            vfs.write(util.join(privDir, "urldata.h"), "/* formal ABI-invariant patched urldata.h */\n")
            local pcDir = util.join(ctx.prefix, "lib", "pkgconfig")
            local cmDir = util.join(ctx.prefix, "lib", "cmake", "curl_config")
            vfs.mkdirs(pcDir); vfs.mkdirs(cmDir)
            vfs.write(util.join(pcDir, "curl_config.pc"), "Name: curl_config\nVersion: " .. ver .. "\n")
            vfs.write(util.join(cmDir, "curl_configConfig.cmake"), "# formal CURL::config\n")
            ctx.intent.record("config_render", ctx.name, { version = ver, os = osName, arch = arch, macro_count = #ks, patched_urldata = true }, "ok")
            return {
                includes = { util.join(fprefix, "include") },
                libdirs = {},
                libs = {},
                cmake_package = "curl_config",
                cmake_target = "CURL::config",
                pc_name = "curl_config",
            }
        end,
    }
end

function M.atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "curl/_common: missing atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "8.13.0")
            atomic.check_version_range(ctx.name, ver, "8.0.0", "13.99.99")

            local cfgDep = assert(ctx.dep("ports/curl/config"), "missing ports/curl/config")
            local srcDir = recipe.acquire_source(ctx)
            local af = ctx.active_features or {}
            local sources = collect_atom_sources(fs, util.join(srcDir, "lib"), spec.atom_name, af)

            -- Put privInc FIRST so patched ABI-invariant `urldata.h` and `curl_config.h` shadow raw src/lib!
            local privInc = util.join(cfgDep.prefix, "share", "curl-internal")
            local pubInc = util.join(cfgDep.prefix, "include")
            local incDirs = { privInc, pubInc, util.join(srcDir, "lib"), util.join(srcDir, "include") }
            local defs = { "HAVE_CONFIG_H", "BUILDING_LIBCURL", "CURL_STATICLIB" }
            if af["no-ipv6"] == true then defs[#defs + 1] = "USE_IPV6=0" end

            -- Feature-scoped defines ONLY on the exact atom owning that feature (§7.0.2).
            -- Explicitly disable unrequested third-party backends so ZERO host headers (<ldap.h>, <gssapi.h>, etc.) leak in!
            local sslDep = ctx.dep("ports/openssl/ssl")
            local cryptoDep = ctx.dep("ports/openssl/crypto")
            local mbedDep = ctx.dep("ports/mbedtls--mbed-tls")
            local wolfDep = ctx.dep("ports/wolfssl--wolfssl")
            local gnutlsDep = ctx.dep("ports/gnutls--gnu")
            local ngDep = ctx.dep("ports/nghttp2/libnghttp2") or ctx.dep("ports/nghttp2")
            local ngtcp2Dep = ctx.dep("ports/ngtcp2--ngtcp2")
            local nghttp3Dep = ctx.dep("ports/nghttp3--ngtcp2")
            local sshDep = ctx.dep("ports/libssh2/lib") or ctx.dep("ports/libssh2")
            local zDep = ctx.dep("ports/zlib--madler/libz") or ctx.dep("ports/zlib--madler")
            local zstdDep = ctx.dep("ports/zstd--facebook/libzstd") or ctx.dep("ports/zstd--facebook")
            local brotliDep = ctx.dep("ports/brotli--google/libbrotlidec") or ctx.dep("ports/brotli--google")
            local caresDep = ctx.dep("ports/c-ares--c-ares")
            local idn2Dep = ctx.dep("ports/libidn2--gnu")
            local pslDep = ctx.dep("ports/libpsl--rockdaboot")
            local ldapDep = ctx.dep("ports/openldap--openldap")
            local krb5Dep = ctx.dep("ports/krb5--mit")
            local gsaslDep = ctx.dep("ports/libgsasl--gnu")
            local rtmpDep = ctx.dep("ports/rtmpdump--mplayerhq")

            if not ldapDep then
                defs[#defs + 1] = "CURL_DISABLE_LDAP=1"
                defs[#defs + 1] = "CURL_DISABLE_LDAPS=1"
            end
            if not krb5Dep and prof.os ~= "windows" then
                defs[#defs + 1] = "CURL_DISABLE_KERBEROS_AUTH=1"
                defs[#defs + 1] = "CURL_DISABLE_NEGOTIATE_AUTH=1"
            end
            if af["no-websockets"] == true then
                defs[#defs + 1] = "CURL_DISABLE_WEBSOCKETS=1"
            end

            if spec.atom_name == "vtls" then
                if sslDep and af["no-openssl"] ~= true then
                    defs[#defs + 1] = "USE_OPENSSL"
                    defs[#defs + 1] = "USE_SSL"
                    local si = first_inc(sslDep); if si then incDirs[#incDirs + 1] = si end
                    local ci = first_inc(cryptoDep); if ci then incDirs[#incDirs + 1] = ci end
                elseif mbedDep and af.mbedtls then
                    defs[#defs + 1] = "USE_MBEDTLS"
                    defs[#defs + 1] = "USE_SSL"
                    local mi = first_inc(mbedDep); if mi then incDirs[#incDirs + 1] = mi end
                elseif wolfDep and af.wolfssl then
                    defs[#defs + 1] = "USE_WOLFSSL"
                    defs[#defs + 1] = "USE_SSL"
                    local wi = first_inc(wolfDep); if wi then incDirs[#incDirs + 1] = wi end
                elseif gnutlsDep and af.gnutls then
                    defs[#defs + 1] = "USE_GNUTLS"
                    defs[#defs + 1] = "USE_SSL"
                    local gi = first_inc(gnutlsDep); if gi then incDirs[#incDirs + 1] = gi end
                elseif af.schannel and prof.os == "windows" then
                    defs[#defs + 1] = "USE_SCHANNEL"
                    defs[#defs + 1] = "USE_SSL"
                elseif af.sectransp and prof.os == "macos" then
                    defs[#defs + 1] = "USE_SECTRANSP"
                    defs[#defs + 1] = "USE_SSL"
                end
            elseif spec.atom_name == "vssh" and sshDep then
                defs[#defs + 1] = "USE_LIBSSH2"
                defs[#defs + 1] = "USE_SSH"
                local shi = first_inc(sshDep); if shi then incDirs[#incDirs + 1] = shi end
            elseif spec.atom_name == "proto-http" then
                if ngDep then
                    defs[#defs + 1] = "USE_NGHTTP2"
                    defs[#defs + 1] = "USE_HTTP2"
                    local ni = first_inc(ngDep); if ni then incDirs[#incDirs + 1] = ni end
                end
            elseif spec.atom_name == "vquic" then
                if ngtcp2Dep and nghttp3Dep and af["http3-ngtcp2"] then
                    defs[#defs + 1] = "USE_NGTCP2"
                    defs[#defs + 1] = "USE_NGHTTP3"
                    defs[#defs + 1] = "USE_HTTP3"
                    local i1 = first_inc(ngtcp2Dep); if i1 then incDirs[#incDirs + 1] = i1 end
                    local i2 = first_inc(nghttp3Dep); if i2 then incDirs[#incDirs + 1] = i2 end
                elseif nghttp3Dep and sslDep and af["http3-openssl"] then
                    defs[#defs + 1] = "USE_OPENSSL_QUIC"
                    defs[#defs + 1] = "USE_NGHTTP3"
                    defs[#defs + 1] = "USE_HTTP3"
                    local i1 = first_inc(nghttp3Dep); if i1 then incDirs[#incDirs + 1] = i1 end
                    local i2 = first_inc(sslDep); if i2 then incDirs[#incDirs + 1] = i2 end
                end
            elseif spec.atom_name == "encoding" then
                if zDep then
                    defs[#defs + 1] = "HAVE_LIBZ"
                    local zi = first_inc(zDep); if zi then incDirs[#incDirs + 1] = zi end
                end
                if zstdDep then
                    defs[#defs + 1] = "HAVE_ZSTD"
                    local zsi = first_inc(zstdDep); if zsi then incDirs[#incDirs + 1] = zsi end
                end
                if brotliDep then
                    defs[#defs + 1] = "HAVE_BROTLI"
                    local bi = first_inc(brotliDep); if bi then incDirs[#incDirs + 1] = bi end
                end
            elseif spec.atom_name == "vdns" and caresDep then
                defs[#defs + 1] = "USE_ARES"
                local ci = first_inc(caresDep); if ci then incDirs[#incDirs + 1] = ci end
            elseif spec.atom_name == "urlapi" and idn2Dep then
                defs[#defs + 1] = "USE_LIBIDN2"
                local ii = first_inc(idn2Dep); if ii then incDirs[#incDirs + 1] = ii end
            elseif spec.atom_name == "cookie" and pslDep then
                defs[#defs + 1] = "USE_LIBPSL"
                local pi = first_inc(pslDep); if pi then incDirs[#incDirs + 1] = pi end
            elseif spec.atom_name == "proto-ldap" and ldapDep then
                defs[#defs + 1] = "USE_OPENLDAP"
                local li = first_inc(ldapDep); if li then incDirs[#incDirs + 1] = li end
            elseif spec.atom_name == "vauth-spnego" and krb5Dep then
                defs[#defs + 1] = "HAVE_GSSAPI"
                defs[#defs + 1] = "HAVE_GSSGNU"
                local ki = first_inc(krb5Dep); if ki then incDirs[#incDirs + 1] = ki end
            elseif spec.atom_name == "vauth-sasl" and gsaslDep then
                defs[#defs + 1] = "USE_GSASL"
                local gi = first_inc(gsaslDep); if gi then incDirs[#incDirs + 1] = gi end
            elseif spec.atom_name == "proto-rtsp" and rtmpDep then
                defs[#defs + 1] = "USE_LIBRTMP"
                local ri = first_inc(rtmpDep); if ri then incDirs[#incDirs + 1] = ri end
            elseif spec.atom_name == "proxy" then
                if ngDep then
                    defs[#defs + 1] = "USE_NGHTTP2"
                    defs[#defs + 1] = "USE_HTTP2"
                    local ni = first_inc(ngDep); if ni then incDirs[#incDirs + 1] = ni end
                end
                if krb5Dep then
                    defs[#defs + 1] = "HAVE_GSSAPI"
                    local ki = first_inc(krb5Dep); if ki then incDirs[#incDirs + 1] = ki end
                end
            elseif spec.atom_name == "rand" or spec.atom_name == "vauth-basic" or spec.atom_name == "vauth-ntlm" then
                if cryptoDep and af["no-openssl"] ~= true then
                    defs[#defs + 1] = "USE_OPENSSL"
                    defs[#defs + 1] = "USE_SSL"
                    local ci = first_inc(cryptoDep); if ci then incDirs[#incDirs + 1] = ci end
                end
            end

            -- On POSIX, drop CURL_STATICLIB during compilation so exported symbols keep default visibility for shared assembly
            if prof.os ~= "windows" then
                for i = #defs, 1, -1 do
                    if defs[i] == "CURL_STATICLIB" then table.remove(defs, i) end
                end
            end

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = util.uniq(incDirs),
                defines = defs,
            })

            local libNames = atomic.shared_lib_names(spec.lib_name, ver, "4", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. libNames.static,
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = spec.pc_name,
                file = spec.pc_name,
                description = spec.description or ("curl atomic component: " .. spec.atom_name),
                version = ver,
                libs = { "-l" .. spec.lib_name },
            })
            return {
                linkage = "static",
                includes = { pubInc },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
            }
        end,
        formal_install = function(ctx)
            local vfs = ctx.fs
            local ver = tostring(ctx.version or "8.13.0")
            local fprefix = ctx.final_prefix or ctx.prefix
            local src = ctx.mode_def and ctx.mode_def.source
            if src and src.url then
                ctx.sim:fetch_source(src.url, src.sha256, { cached = (src.sha256 ~= nil and src.sha256 ~= "" and not (ctx.faults and ctx.faults.network_down)) })
            end
            local cfgDep = assert(ctx.dep("ports/curl/config"), "formal curl/" .. spec.atom_name .. ": missing ports/curl/config")
            local pubInc = (type(cfgDep.includes) == "table" and cfgDep.includes[1]) or util.join(cfgDep.prefix, "include")
            local atomFiles = {}
            for f, owner in pairs(SOURCE_MAP) do
                if owner == spec.atom_name then atomFiles[#atomFiles + 1] = "lib/" .. f end
            end
            table.sort(atomFiles)
            local stageLib = util.join(ctx.prefix, "lib")
            local pcDir = util.join(stageLib, "pkgconfig")
            local cmDir = util.join(stageLib, "cmake", spec.cmake_package)
            vfs.mkdirs(stageLib); vfs.mkdirs(pcDir); vfs.mkdirs(cmDir)
            local isWin = ((ctx.target_facts and ctx.target_facts.os) == "windows")
            local archiveFile = isWin and (spec.lib_name .. ".lib") or ("lib" .. spec.lib_name .. ".a")
            vfs.write(util.join(stageLib, archiveFile), "!<arch>\n# formal " .. spec.lib_name .. " " .. ver .. "\n")
            vfs.write(util.join(pcDir, spec.pc_name .. ".pc"), "Name: " .. spec.pc_name .. "\nVersion: " .. ver .. "\nLibs: -L${libdir} -l" .. spec.lib_name .. "\n")
            vfs.write(util.join(cmDir, spec.cmake_package .. "Config.cmake"), "# formal " .. spec.cmake_target .. "\n")
            ctx.intent.record("compile_atom", ctx.name, { atom = spec.atom_name, lib_name = spec.lib_name, sources = atomFiles, source_count = #atomFiles }, "ok")
            return {
                linkage = "static",
                includes = { pubInc },
                libdirs = { util.join(fprefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
            }
        end,
    }
end

function M.libcurl()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                return ctx.use("plugins/recipe").install_channel(ctx)
            end

            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "8.13.0")
            local sover = "4"
            local isShared = (ctx.active_features and ctx.active_features.shared == true)
            atomic.check_version_range(ctx.name, ver, "8.0.0", "13.99.99")

            local cfgDep = assert(ctx.dep("ports/curl/config"), "missing ports/curl/config")
            local srcDir = recipe.acquire_source(ctx)
            local privInc = util.join(cfgDep.prefix, "share", "curl-internal")
            local pubInc = util.join(cfgDep.prefix, "include")

            local glueIncDirs = { privInc, pubInc, util.join(srcDir, "lib"), util.join(srcDir, "include") }
            local af = ctx.active_features or {}
            local glueDefs = { "HAVE_CONFIG_H", "BUILDING_LIBCURL" }
            if (not isShared) and prof.os == "windows" then glueDefs[#glueDefs + 1] = "CURL_STATICLIB" end
            if af["no-websockets"] == true then glueDefs[#glueDefs + 1] = "CURL_DISABLE_WEBSOCKETS=1" end
            if af["no-ipv6"] == true then glueDefs[#glueDefs + 1] = "USE_IPV6=0" end

            local extLibs, rpathDeps, findDeps, linkTargets, pcReqs = {}, {}, {}, {}, {}
            local function add_ext(dep, libNames, defPkg, defTgt, defPc)
                if not dep then return end
                local p = assert(atomic.find_dep_lib(dep, libNames, { fs = ctx.fs }), "curl/libcurl: missing library for " .. tostring(dep.name or defPkg))
                extLibs[#extLibs + 1] = p
                local inc = first_inc(dep)
                if inc then glueIncDirs[#glueIncDirs + 1] = inc end
                if dep.scope ~= "system" and dep.key then
                    rpathDeps[#rpathDeps + 1] = dep.key
                    findDeps[#findDeps + 1] = {
                        package = dep.cmake_package or defPkg,
                        target = dep.cmake_target or defTgt,
                        key = dep.key,
                    }
                    linkTargets[#linkTargets + 1] = dep.cmake_target or defTgt
                else
                    linkTargets[#linkTargets + 1] = libNames[1]
                end
                pcReqs[#pcReqs + 1] = dep.pc_name or defPc
            end

            local sslDep = ctx.dep("ports/openssl/ssl")
            local cryptoDep = ctx.dep("ports/openssl/crypto")
            local mbedDep = ctx.dep("ports/mbedtls--mbed-tls")
            local wolfDep = ctx.dep("ports/wolfssl--wolfssl")
            local gnutlsDep = ctx.dep("ports/gnutls--gnu")
            local ngDep = ctx.dep("ports/nghttp2/libnghttp2") or ctx.dep("ports/nghttp2")
            local ngtcp2Dep = ctx.dep("ports/ngtcp2--ngtcp2")
            local nghttp3Dep = ctx.dep("ports/nghttp3--ngtcp2")
            local sshDep = ctx.dep("ports/libssh2/lib") or ctx.dep("ports/libssh2")
            local zDep = ctx.dep("ports/zlib--madler/libz") or ctx.dep("ports/zlib--madler")
            local zstdDep = ctx.dep("ports/zstd--facebook/libzstd") or ctx.dep("ports/zstd--facebook")
            local brotliDep = ctx.dep("ports/brotli--google/libbrotlidec") or ctx.dep("ports/brotli--google")
            local caresDep = ctx.dep("ports/c-ares--c-ares")
            local idn2Dep = ctx.dep("ports/libidn2--gnu")
            local pslDep = ctx.dep("ports/libpsl--rockdaboot")
            local ldapDep = ctx.dep("ports/openldap--openldap")
            local krb5Dep = ctx.dep("ports/krb5--mit")
            local gsaslDep = ctx.dep("ports/libgsasl--gnu")
            local rtmpDep = ctx.dep("ports/rtmpdump--mplayerhq")

            if not ldapDep then
                glueDefs[#glueDefs + 1] = "CURL_DISABLE_LDAP=1"
                glueDefs[#glueDefs + 1] = "CURL_DISABLE_LDAPS=1"
            end
            if not krb5Dep and prof.os ~= "windows" then
                glueDefs[#glueDefs + 1] = "CURL_DISABLE_KERBEROS_AUTH=1"
                glueDefs[#glueDefs + 1] = "CURL_DISABLE_NEGOTIATE_AUTH=1"
            end
            if sslDep and af["no-openssl"] ~= true then
                glueDefs[#glueDefs + 1] = "USE_OPENSSL"
                glueDefs[#glueDefs + 1] = "USE_SSL"
                add_ext(sslDep, { "ssl" }, "OpenSSLSSL", "OpenSSL::SSL", "libssl")
            elseif mbedDep and af.mbedtls then
                glueDefs[#glueDefs + 1] = "USE_MBEDTLS"
                glueDefs[#glueDefs + 1] = "USE_SSL"
                add_ext(mbedDep, { "mbedtls" }, "MbedTLS", "MbedTLS::mbedtls", "mbedtls")
            elseif wolfDep and af.wolfssl then
                glueDefs[#glueDefs + 1] = "USE_WOLFSSL"
                glueDefs[#glueDefs + 1] = "USE_SSL"
                add_ext(wolfDep, { "wolfssl" }, "WolfSSL", "WolfSSL::wolfssl", "wolfssl")
            elseif gnutlsDep and af.gnutls then
                glueDefs[#glueDefs + 1] = "USE_GNUTLS"
                glueDefs[#glueDefs + 1] = "USE_SSL"
                add_ext(gnutlsDep, { "gnutls" }, "GnuTLS", "GnuTLS::GnuTLS", "gnutls")
            elseif af.schannel and prof.os == "windows" then
                glueDefs[#glueDefs + 1] = "USE_SCHANNEL"
                glueDefs[#glueDefs + 1] = "USE_SSL"
            elseif af.sectransp and prof.os == "macos" then
                glueDefs[#glueDefs + 1] = "USE_SECTRANSP"
                glueDefs[#glueDefs + 1] = "USE_SSL"
            end
            if cryptoDep and af["no-openssl"] ~= true then
                add_ext(cryptoDep, { "crypto" }, "OpenSSLCrypto", "OpenSSL::Crypto", "libcrypto")
            end
            if ngDep then
                glueDefs[#glueDefs + 1] = "USE_NGHTTP2"
                glueDefs[#glueDefs + 1] = "USE_HTTP2"
                add_ext(ngDep, { "nghttp2" }, "nghttp2", "nghttp2::nghttp2", "libnghttp2")
            end
            if ngtcp2Dep and nghttp3Dep and af["http3-ngtcp2"] then
                glueDefs[#glueDefs + 1] = "USE_NGTCP2"
                glueDefs[#glueDefs + 1] = "USE_NGHTTP3"
                glueDefs[#glueDefs + 1] = "USE_HTTP3"
                add_ext(ngtcp2Dep, { "ngtcp2" }, "ngtcp2", "ngtcp2::ngtcp2", "libngtcp2")
                add_ext(nghttp3Dep, { "nghttp3" }, "nghttp3", "nghttp3::nghttp3", "libnghttp3")
            elseif nghttp3Dep and sslDep and af["http3-openssl"] then
                glueDefs[#glueDefs + 1] = "USE_OPENSSL_QUIC"
                glueDefs[#glueDefs + 1] = "USE_NGHTTP3"
                glueDefs[#glueDefs + 1] = "USE_HTTP3"
                add_ext(nghttp3Dep, { "nghttp3" }, "nghttp3", "nghttp3::nghttp3", "libnghttp3")
            end
            if sshDep then
                glueDefs[#glueDefs + 1] = "USE_LIBSSH2"
                glueDefs[#glueDefs + 1] = "USE_SSH"
                add_ext(sshDep, { "ssh2" }, "libssh2", "libssh2::libssh2", "libssh2")
            end
            if zDep then
                glueDefs[#glueDefs + 1] = "HAVE_LIBZ"
                add_ext(zDep, { "z", "zlib" }, "ZLIB", "ZLIB::ZLIB", "zlib")
            end
            if zstdDep then
                glueDefs[#glueDefs + 1] = "HAVE_ZSTD"
                add_ext(zstdDep, { "zstd" }, "zstd", "zstd::libzstd", "libzstd")
            end
            if brotliDep then
                glueDefs[#glueDefs + 1] = "HAVE_BROTLI"
                add_ext(brotliDep, { "brotlidec" }, "Brotli", "Brotli::decoder", "libbrotlidec")
            end
            if caresDep then
                glueDefs[#glueDefs + 1] = "USE_ARES"
                add_ext(caresDep, { "cares" }, "c-ares", "c-ares::cares", "libcares")
            end
            if idn2Dep then
                glueDefs[#glueDefs + 1] = "USE_LIBIDN2"
                add_ext(idn2Dep, { "idn2" }, "libidn2", "libidn2::libidn2", "libidn2")
            end
            if pslDep then
                glueDefs[#glueDefs + 1] = "USE_LIBPSL"
                add_ext(pslDep, { "psl" }, "libpsl", "libpsl::libpsl", "libpsl")
            end
            if ldapDep then
                glueDefs[#glueDefs + 1] = "USE_OPENLDAP"
                add_ext(ldapDep, { "ldap" }, "OpenLDAP", "OpenLDAP::ldap", "ldap")
            end
            if krb5Dep then
                glueDefs[#glueDefs + 1] = "HAVE_GSSAPI"
                add_ext(krb5Dep, { "gssapi_krb5" }, "KRB5", "KRB5::gssapi_krb5", "krb5-gssapi")
            end
            if gsaslDep then
                glueDefs[#glueDefs + 1] = "USE_GSASL"
                add_ext(gsaslDep, { "gsasl" }, "libgsasl", "libgsasl::gsasl", "libgsasl")
            end
            if rtmpDep then
                glueDefs[#glueDefs + 1] = "USE_LIBRTMP"
                add_ext(rtmpDep, { "rtmp" }, "librtmp", "librtmp::rtmp", "librtmp")
            end

            -- §7.0.4 Patch `lib/url.c` in isolated work dir to strip disabled protocol handlers
            -- WITHOUT defining `CURL_DISABLE_*` (keeping 100% identical struct ABI across all atoms!).
            local urlSrc = util.join(srcDir, "lib", "url.c")
            local protoHandlers = {
                { atom = "proto-ftp",    syms = { "&Curl_handler_ftp,", "&Curl_handler_ftps," } },
                { atom = "proto-file",   syms = { "&Curl_handler_file," } },
                { atom = "proto-smtp",   syms = { "&Curl_handler_smtp,", "&Curl_handler_smtps," } },
                { atom = "proto-imap",   syms = { "&Curl_handler_imap,", "&Curl_handler_imaps," } },
                { atom = "proto-pop3",   syms = { "&Curl_handler_pop3,", "&Curl_handler_pop3s," } },
                { atom = "proto-tftp",   syms = { "&Curl_handler_tftp," } },
                { atom = "proto-rtsp",   syms = { "&Curl_handler_rtsp," } },
                { atom = "proto-dict",   syms = { "&Curl_handler_dict," } },
                { atom = "proto-telnet", syms = { "&Curl_handler_telnet," } },
                { atom = "proto-gopher", syms = { "&Curl_handler_gopher,", "&Curl_handler_gophers," } },
                { atom = "proto-smb",    syms = { "&Curl_handler_smb,", "&Curl_handler_smbs," } },
                { atom = "proto-mqtt",   syms = { "&Curl_handler_mqtt," } },
                { atom = "proto-ldap",   syms = { "&Curl_handler_ldap,", "&Curl_handler_ldaps," } },
            }
            local patchRules = {}
            for _, ph in ipairs(protoHandlers) do
                if not ctx.dep("ports/curl/" .. ph.atom) then
                    for _, sym in ipairs(ph.syms) do
                        patchRules[#patchRules + 1] = {
                            desc = "omit disabled protocol handler " .. sym,
                            find = sym,
                            replace = "/* gcpkg: " .. ph.atom .. " disabled */",
                            min_matches = 1,
                            max_matches = 1,
                        }
                    end
                end
            end
            if #patchRules > 0 then
                local patchedUrl = util.join(ctx.build_dir, "glue-src", "url.c")
                atomic.patch_file_anchors(urlSrc, patchedUrl, patchRules, { port = ctx.name, fs = ctx.fs })
                urlSrc = patchedUrl
            end

            local glueSources = {
                urlSrc,
                util.join(srcDir, "lib", "version.c"),
                util.join(srcDir, "lib", "setopt.c"),
                util.join(srcDir, "lib", "easyoptions.c"),
                util.join(srcDir, "lib", "easygetopt.c"),
            }

            local atomArchives = {}
            for _, atomName in ipairs(ALL_ATOMS_ORDER) do
                local dm = ctx.dep("ports/curl/" .. atomName)
                if dm then
                    local libBase = "curl_" .. atomName:gsub("%-", "_")
                    atomArchives[#atomArchives + 1] = assert(atomic.find_dep_lib(dm, { libBase }, { static_only = true, fs = ctx.fs }), "missing archive for curl/" .. atomName)
                end
            end

            local sysLibs = {}
            if prof.os == "windows" then
                sysLibs[#sysLibs + 1] = "ws2_32"
                sysLibs[#sysLibs + 1] = "crypt32"
                sysLibs[#sysLibs + 1] = "bcrypt"
            elseif prof.posix and prof.os ~= "macos" then
                sysLibs[#sysLibs + 1] = "pthread"
                sysLibs[#sysLibs + 1] = "dl"
            end
            local allLinkLibs = {}
            for _, l in ipairs(extLibs) do allLinkLibs[#allLinkLibs + 1] = l end
            for _, s in ipairs(sysLibs) do allLinkLibs[#allLinkLibs + 1] = s end

            atomic.assemble_library(ctx, {
                lib_name = "curl",
                version = ver,
                soversion = sover,
                shared = isShared,
                atom_archives = atomArchives,
                glue_sources = glueSources,
                include_dirs = util.uniq(glueIncDirs),
                defines = glueDefs,
                link_libs = allLinkLibs,
                dep_keys = rpathDeps,
            })
            local names = atomic.shared_lib_names("curl", ver, sover, prof.os)

            -- Install public headers into libcurl prefix
            local dstPub = util.join(ctx.prefix, "include", "curl")
            local srcPub = util.join(cfgDep.prefix, "include", "curl")
            fs.mkdirs(dstPub)
            for _, rel in ipairs(fs.walk_files(srcPub) or {}) do
                if rel:match("%.h$") then fs.copy(util.join(srcPub, rel), util.join(dstPub, rel)) end
            end
            local docSrc = util.join(cfgDep.prefix, "share", "doc", "curl", "COPYING")
            if fs.isfile(docSrc) then
                fs.mkdirs(util.join(ctx.prefix, "share", "doc", "curl"))
                fs.copy(docSrc, util.join(ctx.prefix, "share", "doc", "curl", "COPYING"))
            end

            local fullLinkTargets = {}
            for _, t in ipairs(linkTargets) do fullLinkTargets[#fullLinkTargets + 1] = t end
            for _, s in ipairs(sysLibs) do fullLinkTargets[#fullLinkTargets + 1] = s end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "CURL",
                target = "CURL::libcurl",
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.real or names.static),
                soname = isShared and names.soname or nil,
                find_deps = findDeps,
                link_libraries = fullLinkTargets,
                compile_definitions = isShared and {} or { "CURL_STATICLIB" },
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libcurl",
                file = "libcurl",
                description = "Library to transfer files with URLs (thin-assembled from 44 functional atoms)",
                version = ver,
                requires_private = util.uniq(pcReqs),
                libs = { "-lcurl" },
                cflags = isShared and {} or { "-DCURL_STATICLIB" },
                libs_private = (prof.posix and prof.os ~= "macos") and { "-lpthread", "-ldl" } or {},
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { util.join(ctx.prefix, "include") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "curl" },
                defines = isShared and {} or { "CURL_STATICLIB" },
                binaries = {},
                cmake_package = "CURL",
                cmake_target = "CURL::libcurl",
                pc_name = "libcurl",
            }
        end,
        formal_install = function(ctx)
            local vfs = ctx.fs
            local ver = tostring(ctx.version or "8.13.0")
            local mode = tostring(ctx.mode or "source")
            local fprefix = ctx.final_prefix or ctx.prefix
            if mode ~= "source" and ctx.mode_def and ctx.mode_def.channel then
                local pkg = ctx.mode_def.channel.package or "libcurl"
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkg) .. "' drifted")
                end
                if ctx.mode_def.mutates_host == true and ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkg) .. "' via " .. tostring(mode) .. " requires --allow-host-install")
                end
                ctx.intent.record("channel_install", ctx.name, { mode = mode, package = pkg }, "ok")
                vfs.mkdirs(util.join(ctx.prefix, "include", "curl")); vfs.mkdirs(util.join(ctx.prefix, "lib"))
                vfs.write(util.join(ctx.prefix, "include", "curl", "curl.h"), "/* formal channel curl.h */\n")
                vfs.write(util.join(ctx.prefix, "lib", "libcurl.so"), "ELF-FORMAL-LIBCURL")
                return { scope = "system", portable = false, linkage = "shared", includes = { util.join(fprefix, "include") }, libdirs = { util.join(fprefix, "lib") }, libs = { "curl" }, cmake_package = "CURL", cmake_target = "CURL::libcurl", pc_name = "libcurl" }
            end
            local src = ctx.mode_def and ctx.mode_def.source
            if src and src.url then
                ctx.sim:fetch_source(src.url, src.sha256, { cached = (src.sha256 ~= nil and src.sha256 ~= "" and not (ctx.faults and ctx.faults.network_down)) })
            end
            local isShared = (ctx.active_features and ctx.active_features.shared == true)
            local cfgDep = assert(ctx.dep("ports/curl/config"), "formal curl/libcurl: missing ports/curl/config")
            local linkedAtoms = {}
            for _, atomName in ipairs(ALL_ATOMS_ORDER) do
                if ctx.dep("ports/curl/" .. atomName) then linkedAtoms[#linkedAtoms + 1] = atomName end
            end
            local stageInc = util.join(ctx.prefix, "include")
            local stageLib = util.join(ctx.prefix, "lib")
            local pcDir = util.join(stageLib, "pkgconfig")
            local cmDir = util.join(stageLib, "cmake", "CURL")
            vfs.mkdirs(util.join(stageInc, "curl")); vfs.mkdirs(stageLib); vfs.mkdirs(pcDir); vfs.mkdirs(cmDir)
            vfs.write(util.join(stageInc, "curl", "curl.h"), "/* formal libcurl public header " .. ver .. " */\n")
            local osName = tostring((ctx.target_facts and ctx.target_facts.os) or "linux")
            local libFile = isShared and (osName == "macos" and "libcurl.4.dylib" or (osName == "windows" and "curl.dll" or "libcurl.so.4")) or (osName == "windows" and "curl.lib" or "libcurl.a")
            vfs.write(util.join(stageLib, libFile), "FORMAL-ASSEMBLED-LIBCURL-" .. ver .. "\n")
            vfs.write(util.join(pcDir, "libcurl.pc"), "Name: libcurl\nVersion: " .. ver .. "\nLibs: -L${libdir} -lcurl\n")
            vfs.write(util.join(cmDir, "CURLConfig.cmake"), "# formal CURL::libcurl\n")
            ctx.intent.record("assemble_lib", ctx.name, { version = ver, shared = isShared, glue_count = 5, atom_count = #linkedAtoms, atoms = linkedAtoms, cfg_prefix = cfgDep.prefix }, "ok")
            return {
                linkage = isShared and "shared" or "static",
                includes = { util.join(fprefix, "include") },
                libdirs = { util.join(fprefix, "lib") },
                libs = { "curl" },
                defines = isShared and {} or { "CURL_STATICLIB" },
                binaries = {},
                cmake_package = "CURL",
                cmake_target = "CURL::libcurl",
                pc_name = "libcurl",
            }
        end,
    }
end

function M.cli()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            if ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, ctx.mode_def.probe or {})
            end
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                return ctx.use("plugins/recipe").install_channel(ctx)
            end
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "8.13.0")
            atomic.check_version_range(ctx.name, ver, "8.0.0", "13.99.99")

            local cfgDep = assert(ctx.dep("ports/curl/config"), "missing ports/curl/config")
            local curlxDep = assert(ctx.dep("ports/curl/curlx"), "missing ports/curl/curlx")
            local libDep = assert(ctx.dep("ports/curl/libcurl"), "missing ports/curl/libcurl")
            local srcDir = recipe.acquire_source(ctx)

            -- Strictly compile ONLY src/*.c (ZERO duplicate lib/curlx compilation!)
            local srcSub = util.join(srcDir, "src")
            local sources = {}
            local files = fs.walk_files(srcSub) or {}
            table.sort(files)
            for _, rel in ipairs(files) do
                local norm = rel:gsub("\\", "/")
                if not norm:find("/") and norm:match("%.c$") then
                    sources[#sources + 1] = util.join(srcSub, norm)
                end
            end
            assert(#sources > 0, "curl/cli: resolved 0 src/*.c files")

            -- Provide empty tool_hugehelp.c if absent (without requiring perl/nroff manual generation)
            local hasHuge = false
            for _, s in ipairs(sources) do if s:match("tool_hugehelp%.c$") then hasHuge = true; break end end
            if not hasHuge then
                local stub = util.join(ctx.build_dir, "tool_hugehelp.c")
                fs.write(stub, '#include "tool_setup.h"\n#include "tool_hugehelp.h"\nvoid hugehelp(void) {}\n')
                sources[#sources + 1] = stub
            end

            local linkLibs, rpathDeps = {}, {}
            local libcurlPath = assert(atomic.find_dep_lib(libDep, { "curl" }, { fs = ctx.fs }), "curl/cli: missing libcurl")
            local curlxPath = assert(atomic.find_dep_lib(curlxDep, { "curl_curlx" }, { static_only = true, fs = ctx.fs }), "curl/cli: missing curlx")
            linkLibs[#linkLibs + 1] = libcurlPath
            linkLibs[#linkLibs + 1] = curlxPath
            if libDep.scope ~= "system" and libDep.key then rpathDeps[#rpathDeps + 1] = libDep.key end
            for _, dm in ipairs(atomic.collect_link_closure(ctx, { libDep })) do
                if dm.key ~= libDep.key and dm.key ~= curlxDep.key and dm.exports_link_artifacts ~= false and #(dm.libs or {}) > 0 then
                    local lp = atomic.find_dep_lib(dm, dm.libs, { fs = ctx.fs })
                    if lp then linkLibs[#linkLibs + 1] = lp end
                    if dm.scope ~= "system" and dm.key then rpathDeps[#rpathDeps + 1] = dm.key end
                end
            end
            if prof.posix and prof.os ~= "macos" then
                linkLibs[#linkLibs + 1] = "pthread"
                linkLibs[#linkLibs + 1] = "dl"
            elseif prof.os == "windows" then
                linkLibs[#linkLibs + 1] = "ws2_32"
                linkLibs[#linkLibs + 1] = "crypt32"
            end

            local defs = { "HAVE_CONFIG_H" }
            if libDep.linkage ~= "shared" then defs[#defs + 1] = "CURL_STATICLIB" end

            atomic.build_atomic_exe(ctx, {
                exe_name = "curl",
                version = ver,
                sources = sources,
                include_dirs = {
                    util.join(cfgDep.prefix, "share", "curl-internal"),
                    util.join(cfgDep.prefix, "include"),
                    util.join(srcDir, "src"),
                    util.join(srcDir, "lib"),
                    util.join(srcDir, "include"),
                },
                defines = defs,
                link_libs = linkLibs,
                dep_keys = util.uniq(rpathDeps),
            })
            return { binaries = { util.join(ctx.prefix, "bin") }, exports_link_artifacts = false }
        end,
        formal_install = function(ctx)
            local vfs = ctx.fs
            local ver = tostring(ctx.version or "8.13.0")
            local mode = tostring(ctx.mode or "source")
            local fprefix = ctx.final_prefix or ctx.prefix
            local isWin = ((ctx.target_facts and ctx.target_facts.os) == "windows")
            local exeName = isWin and "curl.exe" or "curl"
            local stageBin = util.join(ctx.prefix, "bin")
            local finalBin = util.join(fprefix, "bin")
            vfs.mkdirs(stageBin)
            if mode == "external" then
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_EXTERNAL_TOOL_MISSING: virtual external curl binary missing on host")
                end
                ctx.intent.record("probe_external", ctx.name, { binary = "curl", resolved = "/__gcpkg_sim__/bin/curl" }, "ok")
                vfs.write(util.join(stageBin, exeName), "#!/bin/sh\nexec '/__gcpkg_sim__/bin/curl' \"$@\"\n")
                return { scope = "system", portable = false, binaries = { finalBin }, bin_map = { curl = util.join(finalBin, exeName) }, exports_link_artifacts = false }
            end
            if mode ~= "source" and ctx.mode_def and ctx.mode_def.channel then
                local pkg = ctx.mode_def.channel.package or "curl"
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkg) .. "' drifted")
                end
                if ctx.mode_def.mutates_host == true and ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkg) .. "' via " .. tostring(mode) .. " requires --allow-host-install")
                end
                ctx.intent.record("channel_install", ctx.name, { mode = mode, package = pkg }, "ok")
                vfs.write(util.join(stageBin, exeName), "FORMAL-CHANNEL-CURL-" .. ver)
                return { scope = "system", portable = false, binaries = { finalBin }, bin_map = { curl = util.join(finalBin, exeName) }, exports_link_artifacts = false }
            end
            local src = ctx.mode_def and ctx.mode_def.source
            if src and src.url then
                ctx.sim:fetch_source(src.url, src.sha256, { cached = (src.sha256 ~= nil and src.sha256 ~= "" and not (ctx.faults and ctx.faults.network_down)) })
            end
            assert(ctx.dep("ports/curl/config"), "formal curl/cli: missing config")
            assert(ctx.dep("ports/curl/curlx"), "formal curl/cli: missing curlx")
            assert(ctx.dep("ports/curl/libcurl"), "formal curl/cli: missing libcurl")
            vfs.write(util.join(stageBin, exeName), "FORMAL-CURL-CLI-" .. ver .. "\n")
            ctx.intent.record("build_cli", ctx.name, { exe = exeName, version = ver, links = { "curl_curlx", "libcurl" } }, "ok")
            return { binaries = { finalBin }, bin_map = { curl = util.join(finalBin, exeName) }, exports_link_artifacts = false }
        end,
    }
end

return M
