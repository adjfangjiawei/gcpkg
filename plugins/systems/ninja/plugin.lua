-- Ninja Direct Build-System & Two-Phase Dependency-Graph Meta-Build Generator Plugin
-- (Boundaries #7 & #88 / AC-146).
--   - Provides `@build-system:ninja` (execute `build.ninja`, export `-t compdb`)
--   - Provides `@build-generator:ninja` (directly generate `<build_dir>/build.ninja` AND
--     configure-time `compile_commands.json` + `.clangd` from a Unified Workspace x Port DAG
--     with ZERO compilation required during Phase 1 `configure`!).
--   - All rule templates, extensions, and naming conventions live in `facts.yaml` (Red Line 5).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function find_dep_bin(fs, dep, names)
    if not dep then return nil end
    if type(dep.bin_map) == "table" then
        for _, n in ipairs(names) do
            if dep.bin_map[n] and fs.isfile(dep.bin_map[n]) then return dep.bin_map[n] end
        end
    end
    if dep.prefix then
        for _, n in ipairs(names) do
            local cand = util.join(dep.prefix, "bin", n)
            if fs.isfile(cand) then return cand end
        end
    end
    return nil
end

local function ninja_escape(s)
    local str = tostring(s or "")
    str = str:gsub("%$", "$$")
    str = str:gsub(" ", "$ ")
    str = str:gsub(":", "$:")
    str = str:gsub("\n", "$\n")
    return str
end

local function shell_quote(s, isWin)
    local str = tostring(s or "")
    if str == "" then return isWin and '""' or "''" end
    if not str:find("[%s\"'\\$`!;&|<>%(%)%*%?%[%]{}#~]") then
        return str
    end
    if isWin then
        return '"' .. str:gsub('"', '\\"') .. '"'
    end
    return "'" .. str:gsub("'", "'\\''") .. "'"
end

local function join_args(args, isWin)
    local out = {}
    for _, a in ipairs(args or {}) do
        local s = tostring(a or "")
        if s ~= "" then out[#out + 1] = shell_quote(s, isWin) end
    end
    return table.concat(out, " ")
end

local function sanitize_id(s)
    return (tostring(s or "target"):gsub("[^%w%._%-]", "_"))
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local factsPath = util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")
        local facts = fs.isfile(factsPath) and (yaml.parse(fs.read(factsPath) or "") or {}) or {}
        local isWinHost = (util.path_sep() == ";")
        local ninjaPort = facts.ninja_port
        local tcPort = facts.c_toolchain_port
        local compdbPort = facts.compdb_port

        local cxxExtSet = {}
        for _, ext in ipairs(facts.cxx_extensions or {}) do cxxExtSet[tostring(ext)] = true end

        local function is_cxx_source(path)
            local ext = tostring(path or ""):match("(%.[^/%.\\]+)$")
            return ext ~= nil and cxxExtSet[ext] == true
        end

        local function target_naming(targetOs)
            local nm = facts.artifact_naming or {}
            if targetOs == "windows" and nm.windows then return nm.windows end
            if targetOs == "macos" and nm.macos then return nm.macos end
            return nm.unix or {}
        end

        local function resolve_ninja(o)
            if o and type(o.ninja) == "string" and o.ninja ~= "" then return o.ninja end
            local binNames = (facts.ninja_bin_names and (isWinHost and facts.ninja_bin_names.windows or facts.ninja_bin_names.unix)) or {}
            local dep = ninjaPort and scope:dep(ninjaPort) or nil
            local bin = find_dep_bin(fs, dep, binNames)
            if bin then return bin end
            if o and type(o.ctx_dep) == "function" and ninjaPort then
                local cdep = o.ctx_dep(ninjaPort)
                local cbin = find_dep_bin(fs, cdep, binNames)
                if cbin then return cbin end
            end
            error("E_HOST_TOOL_FORBIDDEN: ninja binary not found in installed " .. tostring(ninjaPort))
        end

        local function artifact_rel_path(t, naming)
            local baseName = tostring(t.output_name or t.name or sanitize_id(t.id))
            if t.kind == "static_lib" then
                return "lib/" .. tostring(naming.static_prefix or "") .. baseName .. tostring(naming.static_ext or "")
            elseif t.kind == "shared_lib" then
                return "lib/" .. tostring(naming.shared_prefix or "") .. baseName .. tostring(naming.shared_ext or "")
            elseif t.kind == "executable" then
                return "bin/" .. baseName .. tostring(naming.exe_ext or "")
            elseif t.kind == "custom" and t.output then
                return tostring(t.output)
            end
            return nil
        end

        -- Phase 1 Meta-Build Generator: Unified Workspace x Port DAG -> `build.ninja` + upfront `compile_commands.json` + `.clangd`
        local function generate_ninja(graphPlan, opts)
            opts = opts or {}
            assert(type(graphPlan) == "table", "ninja.generate_ninja: graphPlan table required")
            local buildDir = assert(graphPlan.build_dir or opts.build_dir, "ninja.generate_ninja: missing build_dir")
            local rootDir = graphPlan.root_dir or opts.root_dir or buildDir
            local installPrefix = graphPlan.install_prefix or opts.install_prefix or util.join(buildDir, "install")
            local tgtFacts = graphPlan.target_facts or opts.target_facts or {}
            local targetOs = tostring(tgtFacts.os or (isWinHost and "windows" or "linux"))
            local isWinTarget = (targetOs == "windows")
            local naming = target_naming(targetOs)

            local tc = opts.toolchain or (tcPort and scope:has(tcPort) and scope:use(tcPort)) or nil
            local compdbApi = opts.compdb or (compdbPort and scope:has(compdbPort) and scope:use(compdbPort)) or (tc and tc.compdb) or nil

            local ccBin = opts.cc or (tc and tc.compiler("cc")) or ""
            local cxxBin = opts.cxx or (tc and tc.compiler("cxx")) or ccBin
            local arBin = opts.ar or (tc and tc.bintool("ar")) or ""
            if ccBin == "" then
                error("E_HOST_TOOL_FORBIDDEN: ninja.generate_ninja requires a grounded C compiler from @c-driver")
            end
            local isMsvcStyle = isWinTarget and (ccBin:lower():find("cl.exe", 1, true) ~= nil)

            local prof = opts.profile
            if not prof and tc and type(tc.target_profile) == "function" then
                local okP, pRes = pcall(tc.target_profile, tgtFacts)
                if okP and type(pRes) == "table" then prof = pRes end
            end
            local baseCFlags = util.deepcopy(opts.base_cflags or ((tc and prof and tc.compile_flags(prof, opts)) or {}))
            local baseCxxFlags = util.deepcopy(opts.base_cxxflags or ((tc and prof and util.concat(baseCFlags, tc.cxx_abi_flags(prof, opts))) or baseCFlags))
            local baseLdFlags = util.deepcopy(opts.base_ldflags or ((tc and prof and util.concat(tc.linker_flags(), tc.abi_link_flags(prof, opts))) or {}))

            fs.mkdirs(buildDir)
            fs.mkdirs(util.join(buildDir, "obj"))
            fs.mkdirs(util.join(buildDir, "lib"))
            fs.mkdirs(util.join(buildDir, "bin"))

            local lines = {
                "# Generated by gcpkg plugins/systems/ninja (Two-Phase Meta-Build, Boundary #88)",
                "ninja_required_version = " .. tostring(facts.ninja_required_version or "1.5"),
                "",
                "cc = " .. shell_quote(ccBin, isWinTarget),
                "cxx = " .. shell_quote(cxxBin, isWinTarget),
                "ar = " .. shell_quote(arBin ~= "" and arBin or "ar", isWinTarget),
                "",
            }
            lines[#lines + 1] = util.trim(isMsvcStyle and (facts.rules_windows_msvc or "") or (facts.rules_unix or ""))
            lines[#lines + 1] = ""

            local targets = graphPlan.targets or {}
            local targetById = {}
            local outputById = {}
            for _, t in ipairs(targets) do
                targetById[t.id] = t
                local relArt = artifact_rel_path(t, naming)
                if relArt then
                    outputById[t.id] = util.isabs(relArt) and relArt or util.join(buildDir, relArt)
                end
            end

            local compdbEntries = {}
            local allIncludes = {}
            local allArtifactOutputs = {}
            local installOutputs = {}
            local wsTargets = {} -- workspace_id -> list of target phony/outputs

            for _, t in ipairs(targets) do
                local tid = tostring(t.id)
                local safeId = sanitize_id(tid)
                local tDir = t.dir or rootDir
                local wsId = tostring(t.workspace or "root")
                wsTargets[wsId] = wsTargets[wsId] or {}

                -- Collect transitive order-only & link inputs from resolved target metadata
                local depOutputs = {}
                local depOrderOnly = {}
                local linkLibs = {}
                local rpathDirs = {}
                for _, depId in ipairs(t.dep_targets or {}) do
                    local depT = targetById[depId]
                    local depOut = outputById[depId]
                    if depOut then
                        depOrderOnly[#depOrderOnly + 1] = depOut
                        if depT and (depT.kind == "static_lib" or depT.kind == "shared_lib") then
                            depOutputs[#depOutputs + 1] = depOut
                            if depT.kind == "shared_lib" and not isWinTarget then
                                rpathDirs[#rpathDirs + 1] = util.dirname(depOut)
                            end
                        end
                    end
                end
                for _, ld in ipairs(t.libdirs or {}) do
                    if not isWinTarget and t.rpath_external ~= false then
                        rpathDirs[#rpathDirs + 1] = tostring(ld)
                    end
                end
                for _, rp in ipairs(t.rpaths or {}) do
                    rpathDirs[#rpathDirs + 1] = tostring(rp)
                end
                rpathDirs = util.uniq(rpathDirs)

                local incs = util.uniq(t.includes or {})
                for _, inc in ipairs(incs) do allIncludes[#allIncludes + 1] = inc end

                local hasCxx = (t.cxx == true)
                local objPaths = {}

                if t.kind == "header_only" then
                    lines[#lines + 1] = "# Target: " .. tid .. " (header_only)"
                    local phonyDeps = {}
                    for _, d in ipairs(depOrderOnly) do phonyDeps[#phonyDeps + 1] = ninja_escape(d) end
                    lines[#lines + 1] = "build " .. ninja_escape(tid) .. ": phony"
                        .. (#phonyDeps > 0 and (" " .. table.concat(phonyDeps, " ")) or "")
                    wsTargets[wsId][#wsTargets[wsId] + 1] = tid
                elseif t.kind == "custom" then
                    local outPath = outputById[tid] or util.join(buildDir, "custom", safeId .. ".stamp")
                    outputById[tid] = outPath
                    local ins = {}
                    for _, srcRel in ipairs(t.inputs or t.sources or {}) do
                        local absIn = util.isabs(srcRel) and srcRel or util.join(tDir, srcRel)
                        ins[#ins + 1] = ninja_escape(absIn)
                    end
                    local oo = {}
                    for _, d in ipairs(depOrderOnly) do oo[#oo + 1] = ninja_escape(d) end
                    lines[#lines + 1] = "# Target: " .. tid .. " (custom)"
                    lines[#lines + 1] = "build " .. ninja_escape(outPath) .. ": custom"
                        .. (#ins > 0 and (" " .. table.concat(ins, " ")) or "")
                        .. (#oo > 0 and (" || " .. table.concat(oo, " ")) or "")
                    lines[#lines + 1] = "  cmd = " .. tostring(t.command or "true")
                    lines[#lines + 1] = "build " .. ninja_escape(tid) .. ": phony " .. ninja_escape(outPath)
                    allArtifactOutputs[#allArtifactOutputs + 1] = outPath
                    wsTargets[wsId][#wsTargets[wsId] + 1] = outPath
                else
                    lines[#lines + 1] = "# Target: " .. tid .. " (" .. tostring(t.kind) .. ")"
                    local targetObjDir = util.join(buildDir, "obj", safeId)
                    fs.mkdirs(targetObjDir)

                    local commonFlags = {}
                    for _, inc in ipairs(incs) do
                        commonFlags[#commonFlags + 1] = isMsvcStyle and ("/I" .. inc) or ("-I" .. inc)
                    end
                    for _, def in ipairs(util.uniq(t.defines or {})) do
                        commonFlags[#commonFlags + 1] = isMsvcStyle and ("/D" .. def) or ("-D" .. def)
                    end
                    if not isMsvcStyle and (t.kind == "shared_lib" or t.pic == true) then
                        commonFlags[#commonFlags + 1] = "-fPIC"
                    end
                    for _, fl in ipairs(t.compile_flags or {}) do
                        commonFlags[#commonFlags + 1] = tostring(fl)
                    end

                    local orderOnlySuffix = ""
                    if #depOrderOnly > 0 then
                        local ooEsc = {}
                        for _, d in ipairs(depOrderOnly) do ooEsc[#ooEsc + 1] = ninja_escape(d) end
                        orderOnlySuffix = " || " .. table.concat(ooEsc, " ")
                    end

                    for srcIdx, srcRel in ipairs(t.sources or {}) do
                        local absSrc = util.isabs(srcRel) and srcRel or util.join(tDir, srcRel)
                        local isCxx = is_cxx_source(absSrc)
                        if isCxx then hasCxx = true end
                        local objName = string.format("%03d_%s%s", srcIdx, sanitize_id(srcRel), tostring(naming.obj_ext or ".o"))
                        local absObj = util.join(targetObjDir, objName)
                        objPaths[#objPaths + 1] = absObj

                        local tuFlags = util.deepcopy(isCxx and baseCxxFlags or baseCFlags)
                        if t.std and tostring(t.std) ~= "" then
                            local stdStr = tostring(t.std)
                            local isCStd = stdStr:match("^c%d") or stdStr:match("^gnu%d")
                            local isCxxStd = stdStr:match("^c%+%+") or stdStr:match("^gnu%+%+")
                            if (isCxx and isCxxStd) or ((not isCxx) and isCStd) then
                                tuFlags[#tuFlags + 1] = isMsvcStyle and ("/std:" .. stdStr) or ("-std=" .. stdStr)
                            end
                        end
                        for _, fl in ipairs(commonFlags) do tuFlags[#tuFlags + 1] = fl end

                        local ruleName = isCxx and "cxx" or "cc"
                        local flagVar = isCxx and "cxxflags" or "cflags"
                        lines[#lines + 1] = "build " .. ninja_escape(absObj) .. ": " .. ruleName .. " "
                            .. ninja_escape(absSrc) .. orderOnlySuffix
                        lines[#lines + 1] = "  " .. flagVar .. " = " .. join_args(tuFlags, isWinTarget)

                        -- Upfront Phase 1 configure-time `compile_commands.json` entry (0 compilation!)
                        local compArgs = { isCxx and cxxBin or ccBin }
                        for _, fl in ipairs(tuFlags) do compArgs[#compArgs + 1] = fl end
                        if isMsvcStyle then
                            compArgs[#compArgs + 1] = "/c"
                            compArgs[#compArgs + 1] = absSrc
                            compArgs[#compArgs + 1] = "/Fo" .. absObj
                        else
                            compArgs[#compArgs + 1] = "-c"
                            compArgs[#compArgs + 1] = absSrc
                            compArgs[#compArgs + 1] = "-o"
                            compArgs[#compArgs + 1] = absObj
                        end
                        compdbEntries[#compdbEntries + 1] = {
                            directory = buildDir,
                            file = absSrc,
                            output = absObj,
                            arguments = compArgs,
                        }
                    end

                    local outPath = outputById[tid]
                    local objEsc = {}
                    for _, o in ipairs(objPaths) do objEsc[#objEsc + 1] = ninja_escape(o) end

                    if t.kind == "static_lib" then
                        lines[#lines + 1] = "build " .. ninja_escape(outPath) .. ": ar " .. table.concat(objEsc, " ")
                    else
                        local linkRule = (t.kind == "shared_lib") and "link_shared" or "link_exe"
                        local linkDriver = hasCxx and cxxBin or ccBin
                        local ldFlags = util.deepcopy(baseLdFlags)
                        if t.kind == "shared_lib" and not isMsvcStyle then
                            if targetOs == "macos" then
                                ldFlags[#ldFlags + 1] = "-Wl,-install_name,@rpath/" .. util.basename(outPath)
                            else
                                ldFlags[#ldFlags + 1] = "-Wl,-soname," .. util.basename(outPath)
                            end
                        end
                        for _, ld in ipairs(util.uniq(t.libdirs or {})) do
                            ldFlags[#ldFlags + 1] = isMsvcStyle and ("/LIBPATH:" .. ld) or ("-L" .. ld)
                        end
                        if not isMsvcStyle then
                            for _, rp in ipairs(rpathDirs) do
                                ldFlags[#ldFlags + 1] = "-Wl,-rpath," .. rp
                            end
                        end
                        for _, fl in ipairs(t.link_flags or {}) do
                            ldFlags[#ldFlags + 1] = tostring(fl)
                        end
                        -- Consumer-before-provider link order: internal workspace dep artifacts first (in reverse topo order),
                        -- then external Store dep libs.
                        for _, dOut in ipairs(depOutputs) do
                            linkLibs[#linkLibs + 1] = dOut
                        end
                        for _, extL in ipairs(t.libs or {}) do
                            local s = tostring(extL)
                            if isMsvcStyle then
                                linkLibs[#linkLibs + 1] = s:match("%.lib$") and s or (s .. ".lib")
                            elseif s:sub(1, 1) == "-" or s:find("/", 1, true) then
                                linkLibs[#linkLibs + 1] = s
                            else
                                linkLibs[#linkLibs + 1] = "-l" .. s
                            end
                        end
                        local implDepEsc = {}
                        for _, dOut in ipairs(depOutputs) do implDepEsc[#implDepEsc + 1] = ninja_escape(dOut) end
                        lines[#lines + 1] = "build " .. ninja_escape(outPath) .. ": " .. linkRule .. " "
                            .. table.concat(objEsc, " ")
                            .. (#implDepEsc > 0 and (" | " .. table.concat(implDepEsc, " ")) or "")
                        lines[#lines + 1] = "  link_driver = " .. shell_quote(linkDriver, isWinTarget)
                        lines[#lines + 1] = "  ldflags = " .. join_args(ldFlags, isWinTarget)
                        lines[#lines + 1] = "  libs = " .. join_args(linkLibs, isWinTarget)
                    end

                    lines[#lines + 1] = "build " .. ninja_escape(tid) .. ": phony " .. ninja_escape(outPath)
                    if t.name and t.name ~= tid and not targetById[t.name] then
                        lines[#lines + 1] = "build " .. ninja_escape(t.name) .. ": phony " .. ninja_escape(outPath)
                    end
                    allArtifactOutputs[#allArtifactOutputs + 1] = outPath
                    wsTargets[wsId][#wsTargets[wsId] + 1] = outPath

                    -- Install edges for built library / executable
                    if t.install ~= false then
                        local dstSub = (t.kind == "executable") and "bin" or "lib"
                        local dstFile = util.join(installPrefix, dstSub, util.basename(outPath))
                        lines[#lines + 1] = "build " .. ninja_escape(dstFile) .. ": install_file " .. ninja_escape(outPath)
                        lines[#lines + 1] = "  dst_dir = " .. shell_quote(util.dirname(dstFile), isWinTarget)
                        installOutputs[#installOutputs + 1] = dstFile
                    end
                end

                -- Install edges for exported public headers
                for _, hdrItem in ipairs(t.install_headers or {}) do
                    local hSrc = type(hdrItem) == "table" and hdrItem.src or tostring(hdrItem)
                    local hRel = type(hdrItem) == "table" and (hdrItem.rel or util.basename(hSrc)) or util.basename(hSrc)
                    local absH = util.isabs(hSrc) and hSrc or util.join(tDir, hSrc)
                    local dstH = util.join(installPrefix, "include", hRel)
                    lines[#lines + 1] = "build " .. ninja_escape(dstH) .. ": install_file " .. ninja_escape(absH)
                    lines[#lines + 1] = "  dst_dir = " .. shell_quote(util.dirname(dstH), isWinTarget)
                    installOutputs[#installOutputs + 1] = dstH
                end
                lines[#lines + 1] = ""
            end

            -- Per-workspace phony groupings
            for _, wsId in ipairs(util.keys(wsTargets)) do
                local outs = util.uniq(wsTargets[wsId])
                if #outs > 0 then
                    local esc = {}
                    for _, o in ipairs(outs) do esc[#esc + 1] = ninja_escape(o) end
                    lines[#lines + 1] = "build " .. ninja_escape("ws/" .. wsId) .. ": phony " .. table.concat(esc, " ")
                end
            end

            local allEsc = {}
            for _, o in ipairs(util.uniq(allArtifactOutputs)) do allEsc[#allEsc + 1] = ninja_escape(o) end
            lines[#lines + 1] = "build all: phony" .. (#allEsc > 0 and (" " .. table.concat(allEsc, " ")) or "")
            local instEsc = {}
            for _, o in ipairs(util.uniq(installOutputs)) do instEsc[#instEsc + 1] = ninja_escape(o) end
            lines[#lines + 1] = "build install: phony" .. (#instEsc > 0 and (" " .. table.concat(instEsc, " ")) or "")
            lines[#lines + 1] = "default all"
            lines[#lines + 1] = ""

            local ninjaPath = util.join(buildDir, "build.ninja")
            fs.write(ninjaPath, table.concat(lines, "\n"))

            -- Merge external Store dependency compdb files (if any) and write configure-time compile_commands.json + .clangd!
            local allCompdb = util.deepcopy(compdbEntries)
            if compdbApi then
                for _, extFile in ipairs(opts.external_compdb_files or graphPlan.external_compdb_files or {}) do
                    if type(extFile) == "string" and fs.isfile(extFile) then
                        for _, e in ipairs(compdbApi.read_json(extFile)) do
                            allCompdb[#allCompdb + 1] = e
                        end
                    end
                end
            end
            local buildCompdbPath = util.join(buildDir, "compile_commands.json")
            local merged
            if compdbApi then
                merged = compdbApi.write(allCompdb, buildCompdbPath)
            else
                local json = require("gcpkg.json")
                fs.write(buildCompdbPath, json.encode(allCompdb, true) .. "\n")
                merged = allCompdb
            end
            local rootCompdbPath = nil
            if opts.write_root_compdb ~= false and rootDir and rootDir ~= buildDir then
                rootCompdbPath = util.join(rootDir, "compile_commands.json")
                if compdbApi then
                    compdbApi.write(merged, rootCompdbPath)
                else
                    local json = require("gcpkg.json")
                    fs.write(rootCompdbPath, json.encode(merged, true) .. "\n")
                end
            end
            local clangdPath = nil
            if opts.write_clangd ~= false and compdbApi and type(compdbApi.write_clangd) == "function" then
                clangdPath = compdbApi.write_clangd(rootDir, util.uniq(allIncludes), {})
            end

            return {
                build_ninja = ninjaPath,
                compdb = buildCompdbPath,
                root_compdb = rootCompdbPath,
                clangd = clangdPath,
                compdb_count = #merged,
                target_outputs = outputById,
                install_prefix = installPrefix,
            }
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local capture = o.capture or function(cmd, opts) return scope:capture(cmd, opts) end
            local cwd = assert(o.cwd or o.build_dir or o.src, "ninja.all: missing cwd/build_dir/src")
            local ninjaBin = resolve_ninja(o)
            local cmd = { ninjaBin, "-C", cwd }
            if o.jobs then
                cmd[#cmd + 1] = "-j"
                cmd[#cmd + 1] = tostring(o.jobs)
            end
            for _, a in ipairs(o.args or {}) do cmd[#cmd + 1] = tostring(a) end
            for _, t in ipairs(o.targets or {}) do cmd[#cmd + 1] = tostring(t) end
            exec(cmd, { cwd = cwd, log = o.log, env = o.env })

            local compdbFiles = {}
            local compdbPath = util.join(cwd, "compile_commands.json")
            if o.export_compdb ~= false and not fs.isfile(compdbPath) then
                local out, code = capture({ ninjaBin, "-C", cwd, "-t", "compdb" }, { env = o.env })
                if code == 0 and type(out) == "string" and out ~= "" then
                    fs.write(compdbPath, out)
                    compdbFiles[#compdbFiles + 1] = compdbPath
                end
            elseif fs.isfile(compdbPath) then
                compdbFiles[#compdbFiles + 1] = compdbPath
            end
            return { compdb_files = compdbFiles }
        end

        local function run_recipe(spec, ctx, h)
            local opt = ctx.options or {}
            local cfg = spec.ninja or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
            local args = h.apply_args(util.concat(util.deepcopy(cfg.args or {}), h.feature_args or {}), opt)
            return all({
                cwd = srcDir,
                exec = ctx.exec,
                capture = ctx.capture,
                ctx_dep = ctx.dep,
                log = ctx.log,
                jobs = opt.jobs or cfg.jobs or ctx.jobs,
                env = ctx.env,
                args = args,
                targets = opt.targets or cfg.targets,
                ninja = cfg.ninja,
            })
        end

        local function run_inner(ctx, opts, compdb, h)
            local res = all({
                cwd = (opts and opts.build_dir and fs.isfile(util.join(opts.build_dir, "build.ninja"))) and opts.build_dir or ctx.project_dir,
                exec = ctx.exec,
                capture = ctx.capture,
                ctx_dep = ctx.dep,
                log = ctx.log,
                jobs = ctx.jobs,
                env = ctx.env,
            })
            for _, p in ipairs(res.compdb_files or {}) do compdb[#compdb + 1] = p end
            if h and h.collect_compdb then h.collect_compdb(ctx, opts, compdb) end
        end

        local api = {
            name = "ninja",
            priority = 215,
            markers = { "build.ninja" },
            resolve_ninja = resolve_ninja,
            generate_ninja = generate_ninja,
            all = all,
            run_recipe = run_recipe,
            run_inner = run_inner,
        }
        return {
            api = api,
            services = {
                build_systems = {
                    ninja = { name = "ninja", impl = api, priority = 215 },
                },
                build_generators = {
                    ninja = { name = "ninja", impl = api, priority = 10 },
                },
            },
        }
    end,
}
