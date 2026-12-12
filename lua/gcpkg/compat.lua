-- gcpkg.compat -- Two-gate ABI / version / hardware conflict detector with
-- structured, actionable diagnostics for both humans and AI agents.
--
-- Gate 1 (`M.check_graph`): runs over a resolved dependency graph (manifests or
--   planned nodes) BEFORE linking / migrating to catch:
--     * E_LIBC_CONFLICT            (glibc + musl in one link closure)
--     * E_CXX_STDLIB_CONFLICT      (libc++ + libstdc++ or cxx11_abi mismatch on cxx edges)
--     * E_STDLIB_UNSUPPORTED       (port declares stdlib_support excluding requested stdlib)
--     * E_DIAMOND_VERSION_CONFLICT (two conflicting versions/ABIs of same library in one closure)
--     * E_ISA_INCOMPATIBLE         (artifact requires CPU ISA flags unsupported by target)
--     * E_GLIBC_TOO_NEW            (artifact requires GLIBC_x.y > target libc version)
--     * E_DRIVER_ABI_MISMATCH      (Ring-3 proprietary glibc driver inside musl closure, etc.)
--     * E_COMPILER_STATIC_MIX      (gcc-only static `.a` mixed with clang static `.a` or clang consumer)
--
-- Gate 2 (`M.verify_artifact`): runs post-install against `elf_audit` to catch
--   upstream build scripts that silently leaked host glibc into a musl build,
--   libstdc++ into a libc++ build, or mixed gcc/clang objects in one `.a`.
local abi = require("gcpkg.abi")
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

local function infer_node_compiler(node, nAbi, audit)
    local c = abi.compiler_abi_family(node.compiler_family or nAbi.backend)
    if c then return c end
    if node.compiler_policy == "gcc-only" then return "gcc" end
    if node.compiler_policy == "clang-only" then return "clang" end
    local arComps = (audit and audit.archive_compilers) or {}
    if #arComps == 1 then return abi.compiler_abi_family(arComps[1]) end
    local comps = (audit and audit.compilers) or {}
    if #comps == 1 then return abi.compiler_abi_family(comps[1]) end
    return "clang"
end

local function infer_node_linkage(node, audit, surface)
    if surface == "header" or surface == "tool" then return surface end
    if node.meta == true then return "meta" end
    local declared = abi.normalize_linkage(node.linkage)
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
    -- Meta or library-less nodes do not link static archives.
    if type(node.libs) == "table" and #node.libs == 0 then return "none" end
    return "static"
end

--- Gate 1: Check a list of resolved dependency manifests/nodes belonging to ONE
--- link closure (e.g. a project's transitive dependencies).
---
--- Each entry in `nodes` is a manifest (or plan table) with optional fields:
---   `name`, `version`, `key`, `abi`, `abi_surface`, `compat_ring`,
---   `elf_audit`, `stdlib_support`, `dep_path`, `driver_binding`.
function M.check_graph(nodes, targetAbi, hostFacts, opts)
    opts = opts or {}
    targetAbi = abi.normalize(targetAbi or {}, hostFacts)
    local errors = {}
    local warnings = {}

    local byName = {}       -- name -> first non-tool node
    local seenLibc = {}     -- libc -> first non-tool node
    local seenStdlib = {}   -- cxx_stdlib -> first cxx node
    local seenCxx11 = {}    -- cxx11_abi -> first cxx node
    local gccStaticNodes = {}
    local clangStaticNodes = {}

    for _, node in ipairs(nodes or {}) do
        local name = tostring(node.name or node.key or "?")
        local ver = tostring(node.version or "?")
        local surface = abi.normalize_surface(node.abi_surface)
        local nAbi = type(node.abi) == "table" and node.abi or {}
        local audit = type(node.elf_audit) == "table" and node.elf_audit or {}
        local ring = tonumber(node.compat_ring) or tonumber(audit.highest_ring) or 0
        local dpath = node.dep_path or { opts.consumer_name or opts.project_name or "project", name }
        local compPolicy = node.compiler_policy or "any"
        local nodeCompiler = infer_node_compiler(node, nAbi, audit)
        local nodeLinkage = infer_node_linkage(node, audit, surface)

        -- Build-time tools cross a process boundary: never participate in the
        -- link closure's libc / C++ stdlib / diamond library conflict checks.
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

        -- 2. Explicit port stdlib support constraint (gcc-only C++ ports only support libstdc++)
        local stdlibSupp = node.stdlib_support
        if surface == "cxx" and compPolicy == "gcc-only" and (type(stdlibSupp) ~= "table" or #stdlibSupp == 0) then
            stdlibSupp = { "libstdc++" }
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
                        compPolicy == "gcc-only" and " (gcc-only)" or "",
                        table.concat(stdlibSupp, ", "),
                        targetAbi.cxx_stdlib
                    ),
                    hints = {
                        "switch project `abi.cxx_stdlib` to one of: " .. table.concat(stdlibSupp, ", "),
                        compPolicy == "gcc-only"
                            and ("or expose a pure-C shared library boundary (`abi_surface: c`, default `shared`) for `" .. name .. "` so it links cleanly into libc++ Clang builds")
                            or ("or add a dual-stdlib compatibility patch in `ports/" .. name .. "/patches/`"),
                    },
                })
            end
        end

        -- Track static-archive compiler families (skip header/meta/shared/tool)
        if surface ~= "header" and nodeLinkage == "static" then
            if nodeCompiler == "gcc" or compPolicy == "gcc-only" then
                gccStaticNodes[#gccStaticNodes + 1] = {
                    name = name,
                    version = ver,
                    policy = compPolicy,
                    path = dpath,
                }
            elseif nodeCompiler == "clang" then
                clangStaticNodes[#clangStaticNodes + 1] = {
                    name = name,
                    version = ver,
                    policy = compPolicy,
                    path = dpath,
                }
            end
        end

        -- Skip purely header-only nodes for binary libc/stdlib runtime checks
        if surface == "header" then
            goto continue
        end

        -- 3. libc consistency across the link closure (glibc vs musl)
        local nodeLibc = nAbi.libc or (audit.libc_flavors and audit.libc_flavors[1])
        if nodeLibc and nodeLibc ~= "" then
            if targetAbi.libc and nodeLibc ~= targetAbi.libc then
                add_diag(errors, {
                    code = "E_LIBC_CONFLICT",
                    offender = name .. "@" .. ver,
                    path = path_str(dpath),
                    reason = string.format(
                        "dependency uses libc='%s' but project targets libc='%s' (glibc and musl cannot be linked together)",
                        nodeLibc, targetAbi.libc
                    ),
                    hints = {
                        "rebuild `" .. name .. "` under target `abi.libc: " .. targetAbi.libc .. "` (gcpkg will isolate it in its own store slot)",
                        "if `" .. name .. "` wraps a proprietary glibc-only driver (e.g. CUDA/NVML), switch project `abi.libc` to `glibc` (or `glibc@2.28` via zig cc) or isolate it behind a process boundary",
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
                            "unify all linked dependencies under a single `abi.libc` (`glibc` or `musl`)",
                        },
                    })
                end
            end
            if not seenLibc[nodeLibc] then
                seenLibc[nodeLibc] = { name = name .. "@" .. ver, path = dpath }
            end
        end

        -- Ring-3 proprietary glibc driver pulled into a musl link closure
        if ring >= abi.RING.KERNEL_DRIVER and targetAbi.libc == "musl"
           and node.driver_binding ~= "dlopen-stub" then
            add_diag(errors, {
                code = "E_DRIVER_ABI_MISMATCH",
                offender = name .. "@" .. ver,
                path = path_str(dpath),
                reason = string.format(
                    "Ring-3 driver-coupled dependency '%s' cannot be linked into a `musl` target (vendor drivers require glibc dynamic loader)",
                    name
                ),
                hints = {
                    "switch project to `abi.libc: glibc` (optionally `glibc@2.28` via zig cc for cross-distro portability)",
                    "or isolate the GPU/driver worker as a separate process tool",
                },
            })
        end

        -- 4. C++ stdlib consistency (ONLY on `cxx` surface! `c` surface is shared!)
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
                            "rebuild `" .. name .. "` with `abi.cxx_stdlib: " .. targetAbi.cxx_stdlib .. "` (coexists in its own store slot)",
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
                                "align all C++ dependencies on one `abi.cxx_stdlib` (`libc++` or `libstdc++`)",
                                "note: pure-C libraries (`abi_surface: c`) are automatically shared across both",
                            },
                        })
                    end
                end
                if not seenStdlib[nodeStd] then
                    seenStdlib[nodeStd] = { name = name .. "@" .. ver, path = dpath }
                end
            end

            -- _GLIBCXX_USE_CXX11_ABI consistency for libstdc++
            if (nodeStd or targetAbi.cxx_stdlib) == "libstdc++" and nAbi.cxx11_abi ~= nil then
                if targetAbi.cxx11_abi ~= nil and nAbi.cxx11_abi ~= targetAbi.cxx11_abi then
                    add_diag(errors, {
                        code = "E_CXX_STDLIB_CONFLICT",
                        offender = name .. "@" .. ver,
                        path = path_str(dpath),
                        reason = string.format(
                            "C++ library '%s' built with _GLIBCXX_USE_CXX11_ABI=%s != target %s",
                            name, tostring(nAbi.cxx11_abi), tostring(targetAbi.cxx11_abi)
                        ),
                        hints = {
                            "set consistent `abi.cxx11_abi` (`1` or `0`) across all libstdc++ dependencies",
                        },
                    })
                end
                for otherAbi, otherNode in pairs(seenCxx11) do
                    if otherAbi ~= nAbi.cxx11_abi then
                        add_diag(errors, {
                            code = "E_CXX_STDLIB_CONFLICT",
                            offender = name .. "@" .. ver,
                            path = path_str(dpath),
                            reason = string.format(
                                "link closure mixes _GLIBCXX_USE_CXX11_ABI=%s (%s) and %s (%s)",
                                tostring(otherAbi), otherNode.name, tostring(nAbi.cxx11_abi), name
                            ),
                            hints = {
                                "rebuild with uniform `abi.cxx11_abi`",
                            },
                        })
                    end
                end
                if not seenCxx11[nAbi.cxx11_abi] then
                    seenCxx11[nAbi.cxx11_abi] = { name = name .. "@" .. ver }
                end
            end
        end

        -- 5. glibc floor check (when target specifies a glibc floor version)
        if targetAbi.libc == "glibc" and targetAbi.libc_version and audit.max_glibc then
            if abi.cmp_version(audit.max_glibc, targetAbi.libc_version) > 0 then
                add_diag(errors, {
                    code = "E_GLIBC_TOO_NEW",
                    offender = name .. "@" .. ver,
                    path = path_str(dpath),
                    reason = string.format(
                        "artifact requires GLIBC_%s which exceeds target glibc floor %s",
                        audit.max_glibc, targetAbi.libc_version
                    ),
                    hints = {
                        "rebuild `" .. name .. "` with `abi.libc: glibc@" .. targetAbi.libc_version .. "` (uses zig cc hermetic glibc targeting)",
                        "or raise project `abi.libc_version` to at least `" .. audit.max_glibc .. "`",
                    },
                })
            end
        end

        -- 6. CPU ISA compatibility against target profile / host
        local reqIsa = nAbi.isa or "baseline"
        for _, l in ipairs(audit.isa_levels or {}) do
            if abi.isa_rank(l, targetAbi.arch) > abi.isa_rank(reqIsa, targetAbi.arch) then
                reqIsa = l
            end
        end
        local sameArchHost = (hostFacts and hostFacts.arch == targetAbi.arch)
        local defaultArchCap = (targetAbi.arch == "aarch64" or targetAbi.arch == "arm64") and "armv8-a" or "x86-64-v1"
        local capLevel, capFlags
        if targetAbi.isa and targetAbi.isa ~= "native" and targetAbi.isa ~= "baseline" then
            capLevel = targetAbi.isa
            capFlags = nil
        elseif targetAbi.isa == "baseline" then
            capLevel = sameArchHost and (hostFacts.cpu_level or defaultArchCap) or defaultArchCap
            capFlags = sameArchHost and hostFacts.cpu_flags or nil
        else
            capLevel = sameArchHost and (hostFacts.cpu_level or defaultArchCap) or defaultArchCap
            capFlags = sameArchHost and hostFacts.cpu_flags or nil
        end
        local isaOk, isaErr = abi.isa_compatible(reqIsa, nAbi.cpu_flags, capLevel, capFlags, targetAbi.arch)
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

    -- 7. Cross-compiler static-archive mixing guard (Clang vs GCC ABI safety):
    --    GCC-only ports default to `.so` shared libraries so Clang remains a
    --    1st-class citizen and multi-compiler linking works cleanly across the
    --    ELF dynamic boundary. Forcing a `gcc-only` (or GCC-built) library to
    --    `static` (`.a`) and linking it alongside Clang `.a` static libraries
    --    or inside a Clang consumer is rejected with an exact diagnostic.
    if #gccStaticNodes > 0 then
        local consumerName = tostring(opts.consumer_name or opts.project_name or "project")
        local consumerCompiler = abi.compiler_abi_family(opts.consumer_compiler or targetAbi.backend or "clang") or "clang"
        if #clangStaticNodes > 0 then
            local clangNames = {}
            for _, cn in ipairs(clangStaticNodes) do
                clangNames[#clangNames + 1] = cn.name .. "@" .. cn.version
            end
            for _, gn in ipairs(gccStaticNodes) do
                add_diag(errors, {
                    code = "E_COMPILER_STATIC_MIX",
                    offender = gn.name .. "@" .. gn.version,
                    path = path_str(gn.path),
                    reason = string.format(
                        "GCC%s static library '%s@%s' cannot be statically linked together with Clang static %s [%s] in '%s' (incompatible compiler runtimes/LTO/ABI across static archives)",
                        gn.policy == "gcc-only" and "-only" or "",
                        gn.name, gn.version,
                        #clangNames == 1 and "library" or "libraries",
                        table.concat(clangNames, ", "),
                        consumerName
                    ),
                    hints = {
                        "remove `[static]` on `" .. gn.name .. "` so it builds as its default `.so` shared library (`" .. gn.name .. "[shared]`), which links cleanly with Clang",
                        "or switch the entire link closure and consumer `" .. consumerName .. "` to GCC (`--cc gcc --cxx g++` / `abi.backend: gcc`) if all static dependencies support GCC",
                    },
                })
            end
        elseif consumerCompiler == "clang" and opts.is_meta_consumer ~= true then
            for _, gn in ipairs(gccStaticNodes) do
                add_diag(errors, {
                    code = "E_COMPILER_STATIC_MIX",
                    offender = gn.name .. "@" .. gn.version,
                    path = path_str(gn.path),
                    reason = string.format(
                        "GCC%s static library '%s@%s' cannot be statically linked into Clang-compiled consumer '%s'",
                        gn.policy == "gcc-only" and "-only" or "",
                        gn.name, gn.version, consumerName
                    ),
                    hints = {
                        "use `" .. gn.name .. "` as a shared library (the default for gcc-only ports) instead of forcing `[static]`",
                        "or compile `" .. consumerName .. "` with GCC (`--cc gcc --cxx g++` / `abi.backend: gcc`)",
                    },
                })
            end
        end
    end

    return {
        ok = (#errors == 0),
        errors = errors,
        warnings = warnings,
    }
end

--- Gate 2: Post-install ELF & archive closure audit.
--- Catches rogue upstream build scripts that ignored CFLAGS/CXXFLAGS/LDFLAGS
--- and silently linked glibc into a musl build or libstdc++ into a libc++ build.
function M.verify_artifact(manifest, expectedAbi, opts)
    opts = opts or {}
    local errors = {}
    local warnings = {}
    local audit = type(manifest.elf_audit) == "table" and manifest.elf_audit or {}
    local surface = abi.normalize_surface(manifest.abi_surface)
    local name = tostring(manifest.name or manifest.key or "?")
    local ver = tostring(manifest.version or "?")

    if surface == "header" or surface == "tool" then
        return { ok = true, errors = errors, warnings = warnings }
    end

    -- 1. Mixed glibc + musl inside the same package's binaries/libraries
    if audit.libc_flavors and #audit.libc_flavors > 1 then
        add_diag(errors, {
            code = "E_LIBC_LEAK",
            offender = name .. "@" .. ver,
            path = name,
            reason = "installed ELFs mix multiple libc runtimes: [" .. table.concat(audit.libc_flavors, ", ") .. "]",
            hints = {
                "check upstream build script for hardcoded `/lib/x86_64-linux-gnu` or host ldflags",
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
                    "requested libc='%s' but built ELF links '%s' (needed=[%s])",
                    expectedAbi.libc, actual, table.concat(audit.needed or {}, ", ")
                ),
                hints = {
                    "ensure upstream build respects CC/CXX/LDFLAGS and does not invoke host gcc/ld directly",
                },
            })
        end
    end

    -- 2. Mixed libc++ + libstdc++ or wrong C++ stdlib linked
    if audit.cxx_runtimes and #audit.cxx_runtimes > 1 then
        add_diag(errors, {
            code = "E_CXX_STDLIB_LEAK",
            offender = name .. "@" .. ver,
            path = name,
            reason = "installed binaries/archives link BOTH C++ standard libraries: [" .. table.concat(audit.cxx_runtimes, ", ") .. "]",
            hints = {
                "patch upstream CMakeLists/Makefile to stop hardcoding `-lstdc++` when `-stdlib=libc++` is active",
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
                    "check whether upstream build dropped CXXFLAGS (`-stdlib=" .. expectedAbi.cxx_stdlib .. "`) or hardcoded `-lstdc++`",
                },
            })
        end
    end

    -- 3. glibc floor exceeded
    if expectedAbi and expectedAbi.libc == "glibc" and expectedAbi.libc_version and audit.max_glibc then
        if abi.cmp_version(audit.max_glibc, expectedAbi.libc_version) > 0 then
            add_diag(errors, {
                code = "E_GLIBC_TOO_NEW",
                offender = name .. "@" .. ver,
                path = name,
                reason = string.format(
                    "built ELF requires GLIBC_%s which exceeds requested floor %s",
                    audit.max_glibc, expectedAbi.libc_version
                ),
                hints = {
                    "ensure `zig cc -target <arch>-linux-gnu." .. expectedAbi.libc_version .. "` was used for all translation units",
                },
            })
        end
    end

    -- 4. Warn if pure-C declared port actually pulled in a C++ runtime
    if surface == "c" and audit.cxx_runtimes and #audit.cxx_runtimes > 0 then
        add_diag(warnings, {
            code = "W_C_SURFACE_LINKS_CXX",
            offender = name .. "@" .. ver,
            path = name,
            reason = "port declared `abi_surface: c` but references C++ runtime [" .. table.concat(audit.cxx_runtimes, ", ") .. "]",
            hints = {
                "change `abi_surface` to `cxx` so libc++ and libstdc++ builds stay isolated",
            },
        })
    end

    -- 5. Detect mixed GCC + Clang objects inside the same package's static `.a` archives
    if audit.archive_compilers and #audit.archive_compilers > 1 then
        add_diag(errors, {
            code = "E_COMPILER_STATIC_MIX",
            offender = name .. "@" .. ver,
            path = name,
            reason = "installed static archive(s) mix object files from multiple compilers: [" .. table.concat(audit.archive_compilers, ", ") .. "]",
            hints = {
                "ensure all translation units in `" .. name .. "` are compiled with one compiler family, or isolate GCC-only components as `.so` shared libraries",
            },
        })
    end

    -- 6. Warn if a `gcc-only` port expected to build as `.so` silently produced static `.a` only
    if manifest.compiler_policy == "gcc-only" and manifest.requested_linkage == "shared"
       and audit.detected_linkage == "static" then
        add_diag(warnings, {
            code = "W_GCC_ONLY_EXPECTED_SHARED",
            offender = name .. "@" .. ver,
            path = name,
            reason = "gcc-only port defaulted to `shared` (`.so`) for Clang interoperability, but upstream only installed static `.a` archives",
            hints = {
                "patch `ports/" .. name .. "/build.lua` to produce a `.so` shared library (`-DBUILD_SHARED_LIBS=ON` or `--enable-shared --disable-static`)",
            },
        })
    end

    return {
        ok = (#errors == 0),
        errors = errors,
        warnings = warnings,
    }
end

--- Render a clear, structured, actionable diagnostic report for stderr / logs.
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
