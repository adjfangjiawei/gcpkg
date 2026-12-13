-- gcpkg.compat -- Pure microkernel two-gate ABI / version / compiler conflict
-- detector with structured diagnostics.
--
-- Contains ZERO hardcoded compiler names, libc names, C++ stdlib names,
-- build-system flags, or vendor driver names. All concrete runtime & compiler
-- policies come from `core-ports/abi/rules.yaml` and toolchain driver plugins.
local abi = require("gcpkg.abi")
local cxxRules = require("gcpkg.cxx_abi_rules")
local util = require("gcpkg.util")
local M = {}

local function add_diag(list, item)
    list[#list + 1] = item
end

local function path_str(path)
    if type(path) == "table" and #path > 0 then
        return table.concat(path, " -> ")
    end
    return tostring(path or "(root)")
end

local function list_contains(list, val)
    for _, v in ipairs(list or {}) do
        if v == val then return true end
    end
    return false
end

local function load_toolchain()
    local ok, tc = pcall(require, "gcpkg.toolchain")
    return ok and tc or nil
end

local function infer_node_compiler(node, nAbi, audit)
    local c = cxxRules.compiler_abi_family(node.compiler_family or nAbi.backend)
    if c then return c end
    local forced = type(node.compiler_policy) == "string" and node.compiler_policy:match("^([%w_%-]+)%-only$") or nil
    if forced then return cxxRules.compiler_abi_family(forced) or forced end
    local arComps = (audit and audit.archive_compilers) or {}
    if #arComps == 1 then return cxxRules.compiler_abi_family(arComps[1]) end
    local comps = (audit and audit.compilers) or {}
    if #comps == 1 then return cxxRules.compiler_abi_family(comps[1]) end
    local tc = load_toolchain()
    local defBackend = (tc and type(tc.default_backend) == "function") and tc.default_backend() or "default"
    return cxxRules.compiler_abi_family(defBackend) or defBackend
end

local function infer_node_linkage(node, audit, surface)
    if surface == "header" or surface == "tool" then return surface end
    if node.meta == true then return "meta" end
    local declared = cxxRules.normalize_linkage(node.linkage)
    if declared then return declared end
    local feats = type(node.features) == "table" and node.features or {}
    local hasSharedFeat = list_contains(feats, "shared")
    local hasStaticFeat = list_contains(feats, "static")
    if hasSharedFeat and not hasStaticFeat then return "shared" end
    if hasStaticFeat and not hasSharedFeat then return "static" end
    if type(audit) == "table" then
        if audit.detected_linkage == "shared" then return "shared" end
        if audit.detected_linkage == "static" then return "static" end
        if audit.has_shared_libs and (audit.archive_count or 0) == 0 then return "shared" end
        if (audit.archive_count or 0) > 0 and not audit.has_shared_libs then return "static" end
    end
    if type(node.libs) == "table" and #node.libs == 0 then return "none" end
    return "static"
end

--- Gate 1: Check a list of resolved dependency manifests/nodes belonging to ONE
--- link closure BEFORE linking / migrating.
function M.check_graph(nodes, targetAbi, hostFacts, opts)
    opts = opts or {}
    targetAbi = abi.normalize(targetAbi or {}, hostFacts)
    local rules = cxxRules.rules()
    local tc = load_toolchain()
    local errors = {}
    local warnings = {}

    local byName = {}
    local seenLibc = {}
    local seenStdlib = {}
    local seenSubAbi = {}
    local staticByFamily = {}

    for _, node in ipairs(nodes or {}) do
        local name = tostring(node.name or node.key or "?")
        local ver = tostring(node.version or "?")
        local surface = abi.normalize_surface(node.abi_surface)
        local nAbi = type(node.abi) == "table" and node.abi or {}
        local audit = type(node.binary_audit) == "table" and node.binary_audit
                  or (type(node.elf_audit) == "table" and node.elf_audit or {})
        local ring = tonumber(node.compat_ring) or tonumber(audit.highest_ring) or 0
        local dpath = node.dep_path or { opts.consumer_name or opts.project_name or "project", name }
        local compPolicy = node.compiler_policy or "any"
        local polInfo = (tc and type(tc.policy_info) == "function") and tc.policy_info(compPolicy) or {}
        local nodeCompiler = infer_node_compiler(node, nAbi, audit)
        local nodeLinkage = infer_node_linkage(node, audit, surface)

        if surface == "tool" then
            goto continue
        end

        -- 1. Diamond version / slot conflict within the same link closure
        local prev = byName[name]
        if prev then
            if prev.version ~= ver or (prev.key and node.key and prev.key ~= node.key) then
                add_diag(errors, {
                    code = "E_DIAMOND_VERSION_CONFLICT",
                    offender = name .. "@" .. ver,
                    path = path_str(dpath),
                    reason = string.format(
                        "conflicting instances of '%s' in the same link closure: %s (%s) vs %s (%s)",
                        name, tostring(prev.version), tostring(prev.key or prev.version),
                        ver, tostring(node.key or ver)
                    ),
                    hints = {
                        "pin a single version/configuration for `" .. name .. "` in `gcpkg.yaml` under `options:` or `dependencies:`",
                        "if two incompatible variants must coexist, run them in separate processes (`abi_surface: tool`)",
                    },
                })
            end
        else
            byName[name] = { version = ver, key = node.key, path = dpath }
        end

        -- 2. Explicit or driver-implied stdlib support constraint
        local stdlibSupp = node.stdlib_support
        if surface == "cxx" and (type(stdlibSupp) ~= "table" or #stdlibSupp == 0)
           and type(polInfo.stdlib_support) == "table" and #polInfo.stdlib_support > 0 then
            stdlibSupp = polInfo.stdlib_support
        end
        if surface == "cxx" and type(stdlibSupp) == "table" and #stdlibSupp > 0 then
            if not list_contains(stdlibSupp, targetAbi.cxx_stdlib) then
                add_diag(errors, {
                    code = "E_STDLIB_UNSUPPORTED",
                    offender = name .. "@" .. ver,
                    path = path_str(dpath),
                    reason = string.format(
                        "port '%s'%s supports cxx_stdlib=[%s], which excludes target '%s'",
                        name,
                        compPolicy ~= "any" and (" (" .. compPolicy .. ")") or "",
                        table.concat(stdlibSupp, ", "),
                        tostring(targetAbi.cxx_stdlib)
                    ),
                    hints = {
                        "switch project `abi.cxx_stdlib` to one of: " .. table.concat(stdlibSupp, ", "),
                        "or expose a C ABI shared boundary (`abi_surface: c`, `shared`) or add a compatibility patch for `" .. name .. "`",
                    },
                })
            end
        end

        -- Track static-archive compiler ABI families generically
        if surface ~= "header" and nodeLinkage == "static" and nodeCompiler then
            staticByFamily[nodeCompiler] = staticByFamily[nodeCompiler] or {}
            staticByFamily[nodeCompiler][#staticByFamily[nodeCompiler] + 1] = {
                name = name,
                version = ver,
                policy = compPolicy,
                path = dpath,
            }
        end

        if surface == "header" then
            goto continue
        end

        -- 3. libc runtime consistency across the link closure
        local nodeLibc = nAbi.libc or (audit.libc_flavors and audit.libc_flavors[1])
        if nodeLibc and nodeLibc ~= "" then
            if targetAbi.libc and nodeLibc ~= targetAbi.libc then
                add_diag(errors, {
                    code = "E_LIBC_CONFLICT",
                    offender = name .. "@" .. ver,
                    path = path_str(dpath),
                    reason = string.format(
                        "dependency uses libc='%s' but project targets libc='%s'",
                        nodeLibc, targetAbi.libc
                    ),
                    hints = {
                        "rebuild `" .. name .. "` under target `abi.libc: " .. targetAbi.libc .. "`",
                        "or isolate host-driver-coupled components behind a process boundary (`abi_surface: tool`)",
                    },
                })
            end
            for otherLibc, otherNode in pairs(seenLibc) do
                if otherLibc ~= nodeLibc then
                    add_diag(errors, {
                        code = "E_LIBC_CONFLICT",
                        offender = name .. "@" .. ver,
                        path = path_str(dpath),
                        reason = string.format(
                            "link closure mixes libc='%s' (%s) and libc='%s' (%s)",
                            otherLibc, otherNode.name, nodeLibc, name
                        ),
                        hints = {
                            "unify all linked dependencies under a single `abi.libc`",
                        },
                    })
                end
            end
            if not seenLibc[nodeLibc] then
                seenLibc[nodeLibc] = { name = name .. "@" .. ver, path = dpath }
            end
        end

        -- Ring-3 driver compatibility with target libc (data-driven via abi/rules.yaml)
        local tgtLibcRt = targetAbi.libc and (rules.libc_runtimes or {})[targetAbi.libc] or nil
        if ring >= abi.RING.KERNEL_DRIVER and tgtLibcRt and tgtLibcRt.supports_ring3_drivers == false
           and node.driver_binding ~= "dlopen-stub" then
            add_diag(errors, {
                code = "E_DRIVER_ABI_MISMATCH",
                offender = name .. "@" .. ver,
                path = path_str(dpath),
                reason = string.format(
                    "Ring-3 driver-coupled dependency '%s' cannot be linked into a '%s' target",
                    name, tostring(targetAbi.libc)
                ),
                hints = {
                    "switch project `abi.libc` to a runtime supporting Ring-3 host drivers",
                    "or isolate the driver-coupled worker as a separate process tool",
                },
            })
        end

        -- 4. C++ stdlib & sub-ABI consistency (ONLY on `cxx` surface)
        if surface == "cxx" then
            local nodeStd = nAbi.cxx_stdlib
            if not nodeStd and audit.cxx_runtimes and #audit.cxx_runtimes == 1 then
                nodeStd = audit.cxx_runtimes[1]
            end
            if nodeStd and nodeStd ~= "" and nodeStd ~= "c" then
                if targetAbi.cxx_stdlib and nodeStd ~= targetAbi.cxx_stdlib then
                    add_diag(errors, {
                        code = "E_CXX_STDLIB_CONFLICT",
                        offender = name .. "@" .. ver,
                        path = path_str(dpath),
                        reason = string.format(
                            "C++ library '%s' built with '%s' cannot link into a '%s' closure",
                            name, nodeStd, targetAbi.cxx_stdlib
                        ),
                        hints = {
                            "rebuild `" .. name .. "` with `abi.cxx_stdlib: " .. targetAbi.cxx_stdlib .. "`",
                            "or change project `abi.cxx_stdlib` to `" .. nodeStd .. "`",
                        },
                    })
                end
                for otherStd, otherNode in pairs(seenStdlib) do
                    if otherStd ~= nodeStd then
                        add_diag(errors, {
                            code = "E_CXX_STDLIB_CONFLICT",
                            offender = name .. "@" .. ver,
                            path = path_str(dpath),
                            reason = string.format(
                                "C++ link closure mixes '%s' (%s) and '%s' (%s)",
                                otherStd, otherNode.name, nodeStd, name
                            ),
                            hints = {
                                "align all C++ dependencies on one `abi.cxx_stdlib`",
                                "note: pure-C libraries (`abi_surface: c`) are automatically shared across C++ stdlibs",
                            },
                        })
                    end
                end
                if not seenStdlib[nodeStd] then
                    seenStdlib[nodeStd] = { name = name .. "@" .. ver, path = dpath }
                end
            end

            local activeStd = nodeStd or targetAbi.cxx_stdlib
            local stdRt = activeStd and (rules.stdlib_runtimes or {})[activeStd] or nil
            if stdRt and stdRt.has_sub_abi == true and nAbi.cxx11_abi ~= nil then
                if targetAbi.cxx11_abi ~= nil and nAbi.cxx11_abi ~= targetAbi.cxx11_abi then
                    add_diag(errors, {
                        code = "E_CXX_STDLIB_CONFLICT",
                        offender = name .. "@" .. ver,
                        path = path_str(dpath),
                        reason = string.format(
                            "C++ library '%s' built with cxx11_abi=%s != target %s",
                            name, tostring(nAbi.cxx11_abi), tostring(targetAbi.cxx11_abi)
                        ),
                        hints = {
                            "set consistent `abi.cxx11_abi` across all dependencies using " .. tostring(activeStd),
                        },
                    })
                end
                for otherAbi, otherNode in pairs(seenSubAbi) do
                    if otherAbi ~= nAbi.cxx11_abi then
                        add_diag(errors, {
                            code = "E_CXX_STDLIB_CONFLICT",
                            offender = name .. "@" .. ver,
                            path = path_str(dpath),
                            reason = string.format(
                                "link closure mixes cxx11_abi=%s (%s) and %s (%s)",
                                tostring(otherAbi), otherNode.name, tostring(nAbi.cxx11_abi), name
                            ),
                            hints = { "rebuild with uniform `abi.cxx11_abi`" },
                        })
                    end
                end
                if not seenSubAbi[nAbi.cxx11_abi] then
                    seenSubAbi[nAbi.cxx11_abi] = { name = name .. "@" .. ver }
                end
            end
        end

        -- 5. libc version floor check (data-driven via abi/rules.yaml)
        if tgtLibcRt and tgtLibcRt.version_floor == true and targetAbi.libc_version then
            local reqVer = (audit.max_libc_versions and audit.max_libc_versions[targetAbi.libc])
            if reqVer and abi.cmp_version(reqVer, targetAbi.libc_version) > 0 then
                local symPfx = tgtLibcRt.symbol_prefix or (tostring(targetAbi.libc):upper() .. "_")
                add_diag(errors, {
                    code = "E_LIBC_TOO_NEW",
                    offender = name .. "@" .. ver,
                    path = path_str(dpath),
                    reason = string.format(
                        "artifact requires %s%s which exceeds target %s floor %s",
                        symPfx, reqVer, tostring(targetAbi.libc), targetAbi.libc_version
                    ),
                    hints = {
                        "rebuild `" .. name .. "` targeting `abi.libc: " .. tostring(targetAbi.libc) .. "@" .. targetAbi.libc_version .. "`",
                        "or raise project `abi.libc_version` to at least `" .. reqVer .. "`",
                    },
                })
            end
        end

        -- 6. CPU ISA compatibility against target profile / host
        local reqIsa = nAbi.isa or "baseline"
        for _, l in ipairs(audit.isa_levels or {}) do
            if cxxRules.isa_rank(l, targetAbi.arch) > cxxRules.isa_rank(reqIsa, targetAbi.arch) then
                reqIsa = l
            end
        end
        local sameArchHost = (hostFacts and hostFacts.arch == targetAbi.arch)
        local archSpec = (rules.isa_arches or {})[tostring(targetAbi.arch or ""):lower()]
        local defaultArchCap = (archSpec and archSpec.default_level) or "baseline"
        local capLevel, capFlags
        if targetAbi.isa and targetAbi.isa ~= "native" and targetAbi.isa ~= "baseline" then
            capLevel = targetAbi.isa
            capFlags = nil
        else
            capLevel = sameArchHost and (hostFacts.cpu_level or defaultArchCap) or defaultArchCap
            capFlags = sameArchHost and hostFacts.cpu_flags or nil
        end
        local isaOk, isaErr = cxxRules.isa_compatible(reqIsa, nAbi.cpu_flags, capLevel, capFlags, targetAbi.arch)
        if not isaOk then
            add_diag(errors, {
                code = "E_ISA_INCOMPATIBLE",
                offender = name .. "@" .. ver,
                path = path_str(dpath),
                reason = string.format("CPU ISA incompatibility: %s", isaErr),
                hints = {
                    "rebuild `" .. name .. "` with `abi.isa: " .. capLevel .. "` (or `baseline` + runtime CPUID dispatch)",
                },
            })
        end

        ::continue::
    end

    -- 7. Generic cross-compiler static-archive mixing guard (works for ANY driver ABI families)
    local families = util.keys(staticByFamily)
    local consumerName = tostring(opts.consumer_name or opts.project_name or "project")
    local defBackend = (tc and type(tc.default_backend) == "function") and tc.default_backend() or "default"
    local consumerCompiler = cxxRules.compiler_abi_family(opts.consumer_compiler or targetAbi.backend or defBackend) or defBackend

    if #families > 1 then
        for _, fam in ipairs(families) do
            if fam ~= consumerCompiler then
                local others = {}
                for _, oFam in ipairs(families) do
                    if oFam ~= fam then
                        for _, on in ipairs(staticByFamily[oFam]) do
                            others[#others + 1] = on.name .. "@" .. on.version .. " (" .. oFam .. ")"
                        end
                    end
                end
                for _, gn in ipairs(staticByFamily[fam]) do
                    add_diag(errors, {
                        code = "E_COMPILER_STATIC_MIX",
                        offender = gn.name .. "@" .. gn.version,
                        path = path_str(gn.path),
                        reason = string.format(
                            "compiler family '%s' static library '%s@%s' cannot be statically linked together with incompatible static archives [%s] in '%s'",
                            fam, gn.name, gn.version, table.concat(others, ", "), consumerName
                        ),
                        hints = {
                            "build `" .. gn.name .. "` as a shared library (`" .. gn.name .. "[shared]`) for cross-compiler dynamic boundary interoperability",
                            "or unify the entire link closure and consumer `" .. consumerName .. "` onto compiler family `" .. fam .. "` (`abi.backend: " .. fam .. "`)",
                        },
                    })
                end
            end
        end
    elseif #families == 1 and families[1] ~= consumerCompiler and opts.is_meta_consumer ~= true then
        local fam = families[1]
        for _, gn in ipairs(staticByFamily[fam]) do
            add_diag(errors, {
                code = "E_COMPILER_STATIC_MIX",
                offender = gn.name .. "@" .. gn.version,
                path = path_str(gn.path),
                reason = string.format(
                    "compiler family '%s' static library '%s@%s' cannot be statically linked into '%s'-compiled consumer '%s'",
                    fam, gn.name, gn.version, consumerCompiler, consumerName
                ),
                hints = {
                    "use `" .. gn.name .. "` as a shared library (`" .. gn.name .. "[shared]`) instead of forcing `[static]`",
                    "or compile `" .. consumerName .. "` with compiler family `" .. fam .. "` (`abi.backend: " .. fam .. "`)",
                },
            })
        end
    end

    return {
        ok = (#errors == 0),
        errors = errors,
        warnings = warnings,
    }
end

--- Gate 2: Post-install binary & archive closure audit.
function M.verify_artifact(manifest, expectedAbi, opts)
    opts = opts or {}
    local errors = {}
    local warnings = {}
    local audit = type(manifest.binary_audit) == "table" and manifest.binary_audit
                  or (type(manifest.elf_audit) == "table" and manifest.elf_audit or {})
    local surface = abi.normalize_surface(manifest.abi_surface)
    local name = tostring(manifest.name or manifest.key or "?")
    local ver = tostring(manifest.version or "?")
    local rules = cxxRules.rules()
    local tc = load_toolchain()

    if surface == "header" or surface == "tool" then
        return { ok = true, errors = errors, warnings = warnings }
    end

    -- 1. Mixed libc runtimes inside the same package
    if audit.libc_flavors and #audit.libc_flavors > 1 then
        add_diag(errors, {
            code = "E_LIBC_LEAK",
            offender = name .. "@" .. ver,
            path = name,
            reason = "installed binaries mix multiple libc runtimes: [" .. table.concat(audit.libc_flavors, ", ") .. "]",
            hints = {
                "check upstream build script for hardcoded host library directories or linker flags",
            },
        })
    elseif expectedAbi and expectedAbi.libc and audit.libc_flavors and #audit.libc_flavors == 1 then
        local actual = audit.libc_flavors[1]
        if actual ~= expectedAbi.libc then
            add_diag(errors, {
                code = "E_LIBC_LEAK",
                offender = name .. "@" .. ver,
                path = name,
                reason = string.format(
                    "requested libc='%s' but built binary links '%s' (needed=[%s])",
                    expectedAbi.libc, actual, table.concat(audit.needed or {}, ", ")
                ),
                hints = {
                    "ensure upstream build respects CC/CXX/LDFLAGS and does not invoke host compiler/linker directly",
                },
            })
        end
    end

    -- 2. Mixed or wrong C++ stdlib linked
    if audit.cxx_runtimes and #audit.cxx_runtimes > 1 then
        add_diag(errors, {
            code = "E_CXX_STDLIB_LEAK",
            offender = name .. "@" .. ver,
            path = name,
            reason = "installed binaries/archives link multiple C++ standard libraries: [" .. table.concat(audit.cxx_runtimes, ", ") .. "]",
            hints = {
                "patch upstream build script to stop hardcoding a specific C++ runtime library flag",
            },
        })
    elseif surface == "cxx" and expectedAbi and expectedAbi.cxx_stdlib and
           audit.cxx_runtimes and #audit.cxx_runtimes == 1 then
        local actual = audit.cxx_runtimes[1]
        if actual ~= expectedAbi.cxx_stdlib then
            add_diag(errors, {
                code = "E_CXX_STDLIB_LEAK",
                offender = name .. "@" .. ver,
                path = name,
                reason = string.format(
                    "requested cxx_stdlib='%s' but installed binary/archive references '%s'",
                    expectedAbi.cxx_stdlib, actual
                ),
                hints = {
                    "check whether upstream build dropped CXXFLAGS or hardcoded a different C++ stdlib",
                },
            })
        end
    end

    -- 3. libc version floor exceeded
    local expLibcRt = expectedAbi and expectedAbi.libc and (rules.libc_runtimes or {})[expectedAbi.libc] or nil
    if expLibcRt and expLibcRt.version_floor == true and expectedAbi.libc_version then
        local reqVer = (audit.max_libc_versions and audit.max_libc_versions[expectedAbi.libc])
        if reqVer and abi.cmp_version(reqVer, expectedAbi.libc_version) > 0 then
            local symPfx = expLibcRt.symbol_prefix or (tostring(expectedAbi.libc):upper() .. "_")
            add_diag(errors, {
                code = "E_LIBC_TOO_NEW",
                offender = name .. "@" .. ver,
                path = name,
                reason = string.format(
                    "built binary requires %s%s which exceeds requested floor %s",
                    symPfx, reqVer, expectedAbi.libc_version
                ),
                hints = {
                    "ensure the hermetic libc-floor compiler backend was used for all translation units",
                },
            })
        end
    end

    -- 4. Warn if pure-C declared port pulled in a C++ runtime
    if surface == "c" and audit.cxx_runtimes and #audit.cxx_runtimes > 0 then
        add_diag(warnings, {
            code = "W_C_SURFACE_LINKS_CXX",
            offender = name .. "@" .. ver,
            path = name,
            reason = "port declared `abi_surface: c` but references C++ runtime [" .. table.concat(audit.cxx_runtimes, ", ") .. "]",
            hints = {
                "change `abi_surface` to `cxx` so different C++ standard library builds stay isolated",
            },
        })
    end

    -- 5. Detect mixed compiler families inside static archives
    if audit.archive_compilers and #audit.archive_compilers > 1 then
        add_diag(errors, {
            code = "E_COMPILER_STATIC_MIX",
            offender = name .. "@" .. ver,
            path = name,
            reason = "installed static archive(s) mix object files from multiple compilers: [" .. table.concat(audit.archive_compilers, ", ") .. "]",
            hints = {
                "ensure all translation units in `" .. name .. "` are compiled with one compiler family, or isolate foreign-compiler components as shared libraries",
            },
        })
    end

    -- 6. Warn if a policy expecting shared linkage silently produced static archives only
    local polInfo = (tc and type(tc.policy_info) == "function") and tc.policy_info(manifest.compiler_policy) or {}
    if polInfo.default_linkage == "shared" and manifest.requested_linkage == "shared"
       and audit.detected_linkage == "static" then
        add_diag(warnings, {
            code = "W_DRIVER_EXPECTED_SHARED",
            offender = name .. "@" .. ver,
            path = name,
            reason = "port with compiler policy '" .. tostring(manifest.compiler_policy) .. "' defaulted to shared linkage for ABI interoperability, but upstream only installed static archives",
            hints = {
                "configure `" .. name .. "`'s build procedure to emit shared libraries when `shared` linkage is requested",
            },
        })
    end

    return {
        ok = (#errors == 0),
        errors = errors,
        warnings = warnings,
    }
end

function M.format_report(report, context)
    local lines = {}
    if context and context ~= "" then
        lines[#lines + 1] = "[gcpkg:compat] " .. context
    end
    for _, e in ipairs((report and report.errors) or {}) do
        lines[#lines + 1] = string.format("[gcpkg:error] %s: %s", tostring(e.code), tostring(e.reason))
        if e.offender then lines[#lines + 1] = "  offender  : " .. tostring(e.offender) end
        if e.path then     lines[#lines + 1] = "  dep path  : " .. tostring(e.path) end
        if type(e.hints) == "table" and #e.hints > 0 then
            lines[#lines + 1] = "  fix hints :"
            for i, h in ipairs(e.hints) do
                lines[#lines + 1] = string.format("    %d) %s", i, tostring(h))
            end
        end
    end
    for _, w in ipairs((report and report.warnings) or {}) do
        lines[#lines + 1] = string.format("[gcpkg:warn]  %s: %s", tostring(w.code), tostring(w.reason))
        if w.offender then lines[#lines + 1] = "  offender  : " .. tostring(w.offender) end
    end
    return table.concat(lines, "\n")
end

return M
