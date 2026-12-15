-- C/C++ Toolchain Coordinator Plugin (Red Lines 3 & 4, Boundaries #4, #9, #39, #60, #78).
-- Architectural guarantees:
--   - ZERO `"host"` tool fallback! Every binary comes strictly from active `@c-driver` & `ports/*`.
--   - Delegates all compiler/linker/bintool/ABI flag logic to the scope's `@c-driver` and `@profile`.
--   - Enforces Gate 1/2 `E_COMPILER_STATIC_MIX` (prevents mixing static `.a` archives from
--     incompatible compiler families in one link closure while allowing GCC-only `.so` shared libs!).
--   - Registers `post_build` hook for compdb conversion + `toolchain`/`triplet`/`compdb`/`doctor` CLI!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local abi = require("gcpkg.abi")
local version = require("gcpkg.version")
local log = require("gcpkg.log")

-- Domain C/C++ Runtime ABI & Link-Closure Verifiers (supplied to gcpkg.sim_env via formal hooks;
-- keeps microkernel lua/gcpkg/{formal,sim_env}.lua 100% domain-pure per Red Line 1!).
local function verify_cxx_host_abi(artAbi, targetHost)
    local diags = {}
    if type(artAbi) ~= "table" or not targetHost then return diags end
    local rt = targetHost.runtime or {}
    if artAbi.os and rt.os and artAbi.os ~= rt.os then
        diags[#diags + 1] = { code = "E_OS_MISMATCH", message = "artifact os=" .. tostring(artAbi.os) .. " != host os=" .. tostring(rt.os) }
    end
    if artAbi.arch and rt.arch and artAbi.arch ~= rt.arch then
        diags[#diags + 1] = { code = "E_ARCH_MISMATCH", message = "artifact arch=" .. tostring(artAbi.arch) .. " != host arch=" .. tostring(rt.arch) }
    end
    if artAbi.libc and rt.libc and artAbi.libc ~= rt.libc then
        diags[#diags + 1] = { code = "E_LIBC_MISMATCH", message = "artifact libc=" .. tostring(artAbi.libc) .. " != host libc=" .. tostring(rt.libc) }
    elseif artAbi.libc == "glibc" and artAbi.min_glibc and rt.max_glibc then
        if version.compare(artAbi.min_glibc, rt.max_glibc) > 0 then
            diags[#diags + 1] = {
                code = "E_GLIBC_TOO_OLD",
                message = "artifact requires GLIBC_" .. tostring(artAbi.min_glibc) .. " > host max GLIBC_" .. tostring(rt.max_glibc),
            }
        end
    end
    if artAbi.stdlib then
        local storeStd = rt.store_runtimes and rt.store_runtimes[artAbi.stdlib] or nil
        if artAbi.stdlib == "libstdc++" then
            if rt.stdlib ~= "libstdc++" and not storeStd then
                diags[#diags + 1] = {
                    code = "E_CXX_STDLIB_MISMATCH",
                    message = "artifact requires libstdc++ but host '" .. tostring(targetHost.name) .. "' provides " .. tostring(rt.stdlib) .. " (and no store libstdc++ deployed)",
                }
            else
                local effMaxGlibcxx = (storeStd and storeStd.max_glibcxx) or rt.max_glibcxx
                local effMaxCxxabi = (storeStd and storeStd.max_cxxabi) or rt.max_cxxabi
                local effCxx11 = (storeStd and storeStd.cxx11_abi ~= nil) and storeStd.cxx11_abi or rt.cxx11_abi
                if artAbi.min_glibcxx and effMaxGlibcxx and version.compare(artAbi.min_glibcxx, effMaxGlibcxx) > 0 then
                    diags[#diags + 1] = {
                        code = "E_GLIBCXX_TOO_OLD",
                        message = "artifact requires GLIBCXX_" .. tostring(artAbi.min_glibcxx)
                                  .. " > host '" .. tostring(targetHost.name) .. "' max GLIBCXX_" .. tostring(effMaxGlibcxx),
                    }
                end
                if artAbi.min_cxxabi and effMaxCxxabi and version.compare(artAbi.min_cxxabi, effMaxCxxabi) > 0 then
                    diags[#diags + 1] = {
                        code = "E_GLIBCXX_TOO_OLD",
                        message = "artifact requires CXXABI_" .. tostring(artAbi.min_cxxabi)
                                  .. " > host max CXXABI_" .. tostring(effMaxCxxabi),
                    }
                end
                if artAbi.cxx11_abi ~= nil and effCxx11 ~= nil and tonumber(artAbi.cxx11_abi) ~= tonumber(effCxx11) then
                    diags[#diags + 1] = {
                        code = "E_CXX11_ABI_MISMATCH",
                        message = "artifact _GLIBCXX_USE_CXX11_ABI=" .. tostring(artAbi.cxx11_abi)
                                  .. " != host " .. tostring(effCxx11),
                    }
                end
            end
        elseif artAbi.stdlib == "libc++" then
            if rt.stdlib ~= "libc++" and not storeStd then
                diags[#diags + 1] = {
                    code = "E_CXX_STDLIB_MISMATCH",
                    message = "artifact requires libc++ but host '" .. tostring(targetHost.name) .. "' has " .. tostring(rt.stdlib) .. " and no store libc++ deployed",
                }
            end
        elseif artAbi.stdlib == "msvc-stl" then
            if rt.stdlib ~= "msvc-stl" then
                diags[#diags + 1] = {
                    code = "E_CXX_STDLIB_MISMATCH",
                    message = "artifact requires msvc-stl != host " .. tostring(rt.stdlib),
                }
            elseif artAbi.crt_linkage and rt.crt_linkage and artAbi.crt_linkage ~= rt.crt_linkage then
                diags[#diags + 1] = {
                    code = "E_MSVC_CRT_MIX",
                    message = "artifact MSVC CRT /" .. tostring(artAbi.crt_linkage) .. " != host /" .. tostring(rt.crt_linkage),
                }
            end
        end
    end
    return diags
end

local function verify_cxx_link_closure(abiList)
    local diags = {}
    local seenStdlib, seenCxx11, seenCrt = nil, nil, nil
    for _, item in ipairs(abiList or {}) do
        local a = (type(item) == "table" and item.abi) or item
        if type(a) == "table" and a.stdlib then
            if seenStdlib and seenStdlib ~= a.stdlib then
                diags[#diags + 1] = {
                    code = "E_CXX_STDLIB_MISMATCH",
                    message = "link closure mixes C++ stdlib '" .. tostring(seenStdlib) .. "' and '" .. tostring(a.stdlib) .. "' (" .. tostring(item.port_id or "?") .. ")",
                }
            end
            seenStdlib = a.stdlib
            if a.stdlib == "libstdc++" and a.cxx11_abi ~= nil then
                if seenCxx11 ~= nil and seenCxx11 ~= tonumber(a.cxx11_abi) then
                    diags[#diags + 1] = {
                        code = "E_CXX11_ABI_MISMATCH",
                        message = "link closure mixes _GLIBCXX_USE_CXX11_ABI=0 and 1",
                    }
                end
                seenCxx11 = tonumber(a.cxx11_abi)
            end
            if a.stdlib == "msvc-stl" and a.crt_linkage then
                if seenCrt and seenCrt ~= a.crt_linkage then
                    diags[#diags + 1] = {
                        code = "E_MSVC_CRT_MIX",
                        message = "link closure mixes MSVC /" .. tostring(seenCrt) .. " and /" .. tostring(a.crt_linkage),
                    }
                end
                seenCrt = a.crt_linkage
            end
        end
    end
    return diags
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local profileApi = scope:use("@profile")
        local driver = scope:use("@c-driver")
        local compdbApi = scope:use("plugins/toolchain/compdb")
        local pkgconfigApi = scope:has("plugins/toolchain/pkgconfig") and scope:use("plugins/toolchain/pkgconfig") or nil

        local function build_env(ctx, opts)
            opts = opts or {}
            local prof = profileApi.compose(opts.profile or ctx.target_facts)
            local realCc, realCxx
            if driver.prepare_shims and ctx.build_dir then
                local shims = driver.prepare_shims(ctx.build_dir, prof, opts)
                realCc, realCxx = shims.cc, shims.cxx
            else
                realCc = driver.compiler("cc")
                realCxx = driver.compiler("cxx")
            end

            local buildDir = ctx.build_dir or util.join(ctx.store.build, tostring(ctx.key or "tmp"))
            local ccWrap, cxxWrap, pcEnv
            if opts.lightweight == true then
                ccWrap, cxxWrap = realCc, realCxx
                pcEnv = {}
            else
                ccWrap, cxxWrap = compdbApi.setup_wrappers(buildDir, realCc, realCxx, opts)
                pcEnv = pkgconfigApi and pkgconfigApi.prepare_env(buildDir, ctx.deps(), ctx.fs) or {}
            end
            local cFlags = driver.compile_flags(prof, opts)
            local cxxFlags = util.concat(cFlags, driver.cxx_abi_flags(prof, opts))
            local ldFlags = util.concat(driver.linker_flags(), driver.abi_link_flags(prof, opts))

            local targetProfId = prof and prof.id
            local incs, libdirs = {}, {}
            for _, m in ipairs(ctx.deps()) do
                -- When cross-compiling, never mix host-only tool includes/libdirs into target CPPFLAGS/LDFLAGS!
                local isHostOnlyDep = opts.cross and targetProfId and m.profile_id
                    and m.profile_id ~= "none" and m.profile_id ~= targetProfId
                    and m.exports_link_artifacts == false
                if not isHostOnlyDep then
                    for _, d in ipairs(m.includes or {}) do incs[#incs + 1] = d end
                    for _, d in ipairs(m.libdirs or {}) do libdirs[#libdirs + 1] = d end
                end
            end
            local cppFlags = {}
            for _, inc in ipairs(util.uniq(incs)) do cppFlags[#cppFlags + 1] = "-I" .. inc end
            for _, ld in ipairs(util.uniq(libdirs)) do ldFlags[#ldFlags + 1] = "-L" .. ld end

            local compdbLog = util.join(ctx.store.compdb, tostring(ctx.key) .. ".jsonl")
            local env = util.merge(pcEnv, driver.extra_env and driver.extra_env() or {}, {
                CC = ccWrap,
                CXX = cxxWrap,
                HOSTCC = realCc,
                HOSTCXX = realCxx,
                GCPKG_CC_REAL = realCc,
                GCPKG_CXX_REAL = realCxx,
                GCPKG_HOST_CC_REAL = realCc,
                GCPKG_HOST_CXX_REAL = realCxx,
                GCPKG_COMPILER_FLAGS = table.concat(cFlags, " "),
                GCPKG_INTERCEPT_LOG = compdbLog,
                GCPKG_INTERCEPT_TAG = tostring(ctx.key),
                CPPFLAGS = table.concat(cppFlags, " "),
                CFLAGS = table.concat(cFlags, " "),
                CXXFLAGS = table.concat(cxxFlags, " "),
                LDFLAGS = table.concat(ldFlags, " "),
            })
            local ar = driver.bintool("ar")
            local ranlib = driver.bintool("ranlib")
            local nm = driver.bintool("nm")
            local strip = driver.bintool("strip")
            if ar then env.AR = ar end
            if ranlib then env.RANLIB = ranlib end
            if nm then env.NM = nm end
            if strip then env.STRIP = strip end
            return env, {
                profile = prof,
                driver = driver,
                cc = ccWrap,
                cxx = cxxWrap,
                real_cc = realCc,
                real_cxx = realCxx,
                compdb_jsonl = compdbLog,
            }
        end

        -- Gate 1/2 Compiler Static-Archive Mix Check (Boundary #9 & #78).
        local function check_graph(nodes)
            local graphRes = abi.compare_graph(scope, nodes)
            local errors = util.deepcopy(graphRes.errors or {})
            local staticFamilies = {}
            for _, m in ipairs(nodes or {}) do
                if m.exports_link_artifacts ~= false and m.linkage ~= "shared" then
                    local fam = m.compiler_family
                    if not fam and m.abi and m.abi.axes and m.abi.axes.os and type(m.abi.axes.os.comments) == "table" then
                        for _, c in ipairs(m.abi.axes.os.comments) do
                            if tostring(c):find("clang", 1, true) then fam = "clang"; break
                            elseif tostring(c):find("GCC:", 1, true) then fam = "gcc"; break end
                        end
                    end
                    if fam then
                        staticFamilies[fam] = staticFamilies[fam] or {}
                        staticFamilies[fam][#staticFamilies[fam] + 1] = m.name or m.key
                    end
                end
            end
            local famKeys = util.keys(staticFamilies)
            table.sort(famKeys)
            if #famKeys > 1 then
                errors[#errors + 1] = "E_COMPILER_STATIC_MIX: link closure mixes static archives from incompatible compiler families ("
                    .. table.concat(famKeys, " vs ") .. "); build non-default compiler ports as [shared] (.so)"
            end
            -- Cross-port link/symbol/SONAME conflict check (§8.11 Contract 7 / AC-049).
            -- Reads link-group table from facts.yaml (zero static data in Lua).
            local knownLinkGroups = facts.known_link_groups or {}
            local seenIdentity = {}
            for _, m in ipairs(nodes or {}) do
                if type(m) == "table" and m.exports_link_artifacts ~= false then
                    local pname = tostring(m.name or m.port_id or "")
                    local fam = pname:match("^([^/]+/[^/]+)") or pname
                    local ids = {}
                    if m.link_identity then ids[#ids + 1] = "link:" .. tostring(m.link_identity) end
                    if m.soname_identity then ids[#ids + 1] = "soname:" .. tostring(m.soname_identity) end
                    if m.exported_namespace then ids[#ids + 1] = "ns:" .. tostring(m.exported_namespace) end
                    if m.include_namespace then ids[#ids + 1] = "inc:" .. tostring(m.include_namespace) end
                    if knownLinkGroups[fam] then
                        ids[#ids + 1] = "link:" .. knownLinkGroups[fam]
                    end
                    for _, lid in ipairs(ids) do
                        local prev = seenIdentity[lid]
                        if prev and prev.fam ~= fam then
                            errors[#errors + 1] = string.format(
                                "E_DIAMOND_VERSION_CONFLICT: incompatible link identity '%s' mixed in one link closure (%s vs %s)",
                                lid, prev.name, pname
                            )
                        elseif not prev then
                            seenIdentity[lid] = { fam = fam, name = pname }
                        end
                    end
                end
            end
            return { compatible = (#errors == 0), errors = errors, warnings = graphRes.warnings or {} }
        end

        local function post_build(ctx, m)
            if not ctx or not ctx.store or not ctx.key then return end
            local jsonl = util.join(ctx.store.compdb, tostring(ctx.key) .. ".jsonl")
            local entries = compdbApi.read_jsonl(jsonl)
            if #entries > 0 then
                local outJson = util.join(ctx.store.compdb, tostring(ctx.key) .. ".json")
                compdbApi.write(entries, outJson)
                m.compdb = outJson
                m.compdb_jsonl = jsonl
            end
            m.compiler_family = driver.abi_family or driver.name
        end

        local function target_profile(opts)
            return profileApi.compose(opts)
        end

        local function is_cross(prof, hostFacts)
            if not prof then return false end
            if type(hostFacts) == "table" and (hostFacts.os or hostFacts.arch) then
                if hostFacts.os and prof.os and prof.os ~= hostFacts.os then return true end
                if hostFacts.arch and prof.arch and prof.arch ~= hostFacts.arch then return true end
                if hostFacts.libc and prof.libc and prof.libc ~= hostFacts.libc then return true end
                return false
            end
            local okHost, hostProf = pcall(profileApi.compose)
            if not okHost or not hostProf then return false end
            if prof.os ~= hostProf.os or prof.arch ~= hostProf.arch or prof.libc ~= hostProf.libc then
                return true
            end
            return false
        end

        local api = {
            driver = driver,
            profile = profileApi,
            compdb = compdbApi,
            pkgconfig = pkgconfigApi,
            compiler_family = function() return driver.abi_family or driver.name end,
            compiler = function(kind) return driver.compiler(kind) end,
            linker = function() return driver.linker() end,
            linker_flags = function() return driver.linker_flags() end,
            compile_flags = function(prof, opts) return driver.compile_flags(prof or target_profile(opts), opts) end,
            cxx_abi_flags = function(prof, opts) return driver.cxx_abi_flags(prof or target_profile(opts), opts) end,
            abi_link_flags = function(prof, opts) return driver.abi_link_flags(prof or target_profile(opts), opts) end,
            bintool = function(name) return driver.bintool(name) end,
            target_profile = target_profile,
            is_cross = is_cross,
            build_env = build_env,
            check_graph = check_graph,
            compile_shared_plugin = function(opts) return driver.compile_shared_plugin(opts) end,
            compile = function(ctxOrScope, spec) return driver.compile(ctxOrScope, spec) end,
        }

        local function cmd_toolchain()
            local prof = profileApi.compose()
            log.step("active C/C++ toolchain:")
            log.info("  driver      : " .. tostring(driver.name) .. " (abi_family=" .. tostring(driver.abi_family) .. ")")
            log.info("  profile     : " .. tostring(prof.id) .. " (" .. tostring(prof.llvm_triple) .. ")")
            log.info("  cc          : " .. tostring(driver.compiler("cc")))
            log.info("  cxx         : " .. tostring(driver.compiler("cxx")))
            log.info("  linker      : " .. tostring(driver.linker() or "(default)"))
            log.info("  pkgconf     : " .. tostring(pkgconfigApi and pkgconfigApi.pkgconf_bin() or "(bootstrap/disabled)"))
            return 0
        end

        local function cmd_triplet()
            local res = profileApi.probe_host()
            log.step("composed target profile: " .. tostring(res.profile.id))
            log.info("  llvm_triple : " .. tostring(res.profile.llvm_triple))
            log.info("  gnu_triple  : " .. tostring(res.profile.gnu_triple))
            log.info("  cmake       : " .. tostring(res.profile.cmake_system_name) .. " / " .. tostring(res.profile.cmake_system_processor))
            return 0
        end

        local function cmd_compdb(args, cliCtx)
            local st = cliCtx and cliCtx.store
            if not st then error("compdb: no store available") end
            local outPath = args[1] or "compile_commands.json"
            local fs = scope:fs()
            local all = {}
            if fs.isdir(st.compdb) then
                for _, fn in ipairs(fs.listdir(st.compdb) or {}) do
                    if fn:match("%.json$") then
                        for _, e in ipairs(compdbApi.read_json(util.join(st.compdb, fn))) do
                            all[#all + 1] = e
                        end
                    end
                end
            end
            local merged = compdbApi.write(all, outPath)
            log.step("wrote " .. tostring(#merged) .. " compile commands -> " .. outPath)
            return 0
        end

        local function cmd_doctor()
            log.step("gcpkg toolchain doctor:")
            local okCc, cc = pcall(driver.compiler, "cc")
            local okCxx, cxx = pcall(driver.compiler, "cxx")
            local okPc, pc = false, "(bootstrap/disabled)"
            if pkgconfigApi then okPc, pc = pcall(pkgconfigApi.pkgconf_bin) else okPc = true end
            log.info("  cc          : " .. (okCc and cc or ("MISSING: " .. tostring(cc))))
            log.info("  cxx         : " .. (okCxx and cxx or ("MISSING: " .. tostring(cxx))))
            log.info("  pkgconf     : " .. (okPc and pc or ("MISSING: " .. tostring(pc))))
            return (okCc and okCxx and okPc) and 0 or 1
        end

        local driftSpec = (type(facts.formal_faults) == "table" and facts.formal_faults.cpp_stdlib_drift) or {}
        local formalFaultHandlers = {
            cpp_stdlib_drift = function(world, fctx)
                local rootFm = fctx.root_manifest
                local probeAbi = rootFm and rootFm.abi_requirements or nil
                if not probeAbi then
                    if fctx.doc and fctx.doc.abi_surface == "cxx" and rootFm and rootFm.formal_hook == "port.formal_install" then
                        return {
                            failed = true,
                            code = "E_FORMAL_MISSING_ABI_SPEC",
                            message = "C++ port '" .. tostring(fctx.port_id) .. "' formal_install(ctx) omitted abi_requirements",
                        }
                    end
                    probeAbi = driftSpec.default_probe_abi
                end
                local targetRem = world:remote(driftSpec.target_remote)
                if not targetRem or not probeAbi then return { failed = true, code = "E_FAULT_NOT_CAUGHT", message = "cpp_stdlib_drift remote/probe_abi missing" } end
                local okC, cDiags = fctx.sim_env.check_host_abi_compat(probeAbi, targetRem, { verify_cxx_host_abi })
                if not okC and cDiags[1] then
                    return { handled = true, code = cDiags[1].code, message = cDiags[1].message, invariant = driftSpec.expected_invariant }
                end
                return { failed = true, code = "E_FAULT_NOT_CAUGHT", message = "cpp_stdlib_drift was not caught against " .. tostring(driftSpec.target_remote) }
            end,
        }

        return {
            api = api,
            formal_env_policy = facts.formal_env_policy,
            formal_remotes = facts.formal_remotes,
            formal_abi_verifier = verify_cxx_host_abi,
            formal_closure_verifier = verify_cxx_link_closure,
            formal_fault_handlers = formalFaultHandlers,
            hooks = {
                post_build = { fn = post_build, priority = 30 },
            },
            services = {
                c_toolchain = { default = { name = "c-toolchain", impl = api, priority = 10 } },
                native_plugin_builder = { default = { name = "c-toolchain", impl = api, priority = 10 } },
            },
            commands = {
                toolchain = { handler = cmd_toolchain, summary = "Display active C/C++ compiler driver & tools" },
                triplet = { handler = cmd_triplet, summary = "Display composed orthogonal target profile & host ABI" },
                compdb = { handler = cmd_compdb, summary = "Merge Store compile_commands.json databases" },
                doctor = { handler = cmd_doctor, summary = "Verify installed C/C++ toolchain health" },
            },
        }
    end,
}
