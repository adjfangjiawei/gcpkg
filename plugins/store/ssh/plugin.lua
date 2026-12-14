-- SSH Remote Store Pure Transport Plugin (Boundaries #1, #19-#27, #55, #74, #77).
-- Architectural guarantees:
--   - ZERO dependency on `plugins/relocate` (strictly orthogonal; combined by `plugins/migrate`).
--   - Strictly resolves `ssh` binary from declared `ports/openssh--openssh` (ZERO bare `"ssh"`!).
--   - Strictly uses `@container:tar` + microkernel `exec.spawn_channel` byte streams (ZERO local `bash -c`!).
--   - Two-phase atomic remote commit via `<remote>/.gcpkg/incoming/<tx-id>/` (Boundary #26).
--   - Never copies or overwrites remote `.gcpkg/installed-plugins.json` (Boundary #25).
--   - Injects `GCPKG_REMOTE_ADVERTISE_HOST` and strips local `--ports`/`--share` (Boundaries #19/#20).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local json = require("gcpkg.json")

local function shquote(s)
    return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
end

local function extract_host_only(userHost)
    local h = tostring(userHost or "")
    local at = h:find("@", 1, true)
    if at then h = h:sub(at + 1) end
    return h
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local sshDep = scope:dep("ports/openssh--openssh")
        local tarApi = scope:use("@container:tar")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local txSeq = 0

        local function ssh_bin()
            if sshDep and type(sshDep.bin_map) == "table" and sshDep.bin_map.ssh then
                return sshDep.bin_map.ssh
            end
            if sshDep and sshDep.prefix then
                for _, name in ipairs({ "ssh", "ssh.exe", "ssh.cmd" }) do
                    local cand = util.join(sshDep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: ssh executable missing from installed ports/openssh--openssh")
        end

        local function parse_target(raw)
            local s = tostring(raw or "")
            -- Boundary #27: NEVER treat Windows drive letters (`C:\...`) as SSH targets!
            if s:match("^[A-Za-z]:[/\\]") then return nil end
            local userHost, port, path = s:match("^ssh://([^/:]+):(%d+)(/.*)$")
            if userHost then
                if userHost:sub(1, 1) == "-" then return nil end
                local portNum = tonumber(port)
                if not portNum or portNum < 1 or portNum > 65535 then return nil end
                return {
                    kind = "remote", scheme = "ssh",
                    host = userHost, advertise_host = extract_host_only(userHost),
                    port = port, path = path:gsub("/+$", ""), raw = s,
                }
            end
            userHost, path = s:match("^ssh://([^/]+)(/.*)$")
            if userHost then
                if userHost:sub(1, 1) == "-" then return nil end
                return {
                    kind = "remote", scheme = "ssh",
                    host = userHost, advertise_host = extract_host_only(userHost),
                    path = path:gsub("/+$", ""), raw = s,
                }
            end
            local userAtHost, p = s:match("^([^@/:]+@[^:/]+):(/.+)$")
            if userAtHost and p then
                if userAtHost:sub(1, 1) == "-" then return nil end
                return {
                    kind = "remote", scheme = "ssh",
                    host = userAtHost, advertise_host = extract_host_only(userAtHost),
                    path = p:gsub("/+$", ""), raw = s,
                }
            end
            return nil
        end

        local function build_ssh_argv(target, opts, remoteCmd)
            opts = opts or {}
            if not target or type(target.host) ~= "string" or target.host == "" or target.host:sub(1, 1) == "-" then
                error("E_INVALID_SSH_HOST: invalid or flag-like SSH host '" .. tostring(target and target.host) .. "'")
            end
            local argv = { ssh_bin() }
            for _, opt in ipairs(facts.ssh_options or { "BatchMode=yes", "StrictHostKeyChecking=accept-new" }) do
                argv[#argv + 1] = "-o"
                argv[#argv + 1] = tostring(opt)
            end
            if opts.control_path and opts.control_path ~= "" then
                argv[#argv + 1] = "-o"; argv[#argv + 1] = "ControlMaster=auto"
                argv[#argv + 1] = "-o"; argv[#argv + 1] = "ControlPath=" .. tostring(opts.control_path)
                argv[#argv + 1] = "-o"; argv[#argv + 1] = "ControlPersist=" .. tostring(facts.control_persist_sec or 60)
            end
            if target.port then
                argv[#argv + 1] = "-p"
                argv[#argv + 1] = tostring(target.port)
            end
            local keyFile = opts.ssh_key
            if not keyFile or keyFile == "" then
                local okS, sec = pcall(function() return scope:secret("SSH_KEY") end)
                local rawSec = (okS and type(sec) == "table" and type(sec.reveal) == "function") and sec:reveal() or (okS and type(sec) == "string" and sec or nil)
                if type(rawSec) == "string" and rawSec ~= "" then keyFile = rawSec end
            end
            if keyFile and keyFile ~= "" then
                argv[#argv + 1] = "-i"
                argv[#argv + 1] = keyFile
            end
            argv[#argv + 1] = "--"
            argv[#argv + 1] = target.host
            argv[#argv + 1] = remoteCmd
            return argv
        end

        local function remote_gcpkg_prefix(target, opts)
            local remoteBin = (opts and opts.remote_gcpkg) or ""
            if remoteBin ~= "" then
                return "GCPKG_BIN=" .. shquote(remoteBin)
            end
            local bundled = target.path .. "/bin/gcpkg"
            return "if [ -x " .. shquote(bundled) .. " ]; then GCPKG_BIN=" .. shquote(bundled)
                   .. "; elif command -v gcpkg >/dev/null 2>&1; then GCPKG_BIN=$(command -v gcpkg)"
                   .. "; else GCPKG_BIN=''; fi"
        end

        -- Dual-path remote host ABI probe (Boundary #23):
        -- 1. If remote `gcpkg` exists, run `gcpkg _host-probe --json` (pure Lua ELF/OS probe);
        -- 2. Otherwise minimal portable POSIX fallback (no GNU awk/ldd/getconf assumptions!).
        local function probe_host(target, opts)
            local cmd = remote_gcpkg_prefix(target, opts) .. "; "
                .. 'if [ -n "$GCPKG_BIN" ]; then "$GCPKG_BIN" _host-probe --store ' .. shquote(target.path)
                .. ' 2>/dev/null && exit 0; fi; '
                .. 'echo "os=$(uname -s | tr A-Z a-z)"; '
                .. 'echo "arch=$(uname -m)"; '
                .. 'echo "kernel=$(uname -r)"; '
                .. 'for i in ' .. table.concat(facts.remote_interps or {}, " ") .. '; do '
                .. '  if [ -e "$i" ]; then echo "interp=$i"; break; fi; done'
            local out, code, err = scope:capture(build_ssh_argv(target, opts, cmd), { clean_env = true })
            if code ~= 0 or not out or out == "" then
                return nil, "remote SSH ABI probe failed (exit " .. tostring(code) .. "): " .. tostring(err or "")
            end
            local trimmed = util.trim(out)
            if trimmed:sub(1, 1) == "{" then
                local okJ, parsed = pcall(json.decode, trimmed)
                if okJ and type(parsed) == "table" then return parsed end
            end
            local probed = { schema = 2, remote = target.raw, axes = { os = {}, arch = {}, libc = {} } }
            for _, line in ipairs(util.lines(out)) do
                local k, v = line:match("^([%w_]+)=(.*)$")
                if k and v and v ~= "" then
                    v = util.trim(v)
                    if k == "os" then
                        if v == "darwin" then v = "macos" end
                        probed.axes.os.os = v
                        probed.os = v
                    elseif k == "arch" then
                        local norm = (facts.arch_aliases or {})[v] or v
                        probed.axes.arch.arch = norm
                        probed.arch = norm
                    elseif k == "kernel" then
                        probed.axes.os.kernel_release = v
                    elseif k == "interp" then
                        probed.interp = v
                        probed.axes.libc.interp = v
                        if v:find("ld%-musl") then probed.axes.libc.libc = "musl"
                        elseif v:find("ld%-linux") or v:find("ld64%.so%.2") then probed.axes.libc.libc = "glibc"
                        elseif v:find("ld%-elf%.so%.1") then probed.axes.libc.libc = "freebsd-libc" end
                    end
                end
            end
            return probed
        end

        -- Boundary #21 + #83/#84: Inspect remote manifest with exact 4-tuple disambiguation
        -- (`@ver`, `[mode=...]`, `[feat]`, `store-active.yaml`, else `E_AMBIGUOUS_VERSION`)!
        local function inspect_manifest(target, pkgSpec, opts)
            local features = require("gcpkg.features")
            local version = require("gcpkg.version")
            local qRaw = tostring(pkgSpec or "")
            local parsed = features.parse_dep_spec(qRaw)
            local qName = parsed.id
            local remoteCmd = "d=" .. shquote(target.path .. "/manifest")
                .. "; act=" .. shquote(target.path .. "/.gcpkg/store-active.yaml")
                .. "; if [ -f \"$d/" .. qRaw:gsub("[^%w%.%-%+_]", "_") .. ".json\" ]; then printf 'EXACT\\n'; cat \"$d/" .. qRaw:gsub("[^%w%.%-%+_]", "_") .. ".json\"; exit 0; fi"
                .. "; if [ -f \"$act\" ]; then printf 'ACTIVE\\n'; cat \"$act\"; printf '\\n---END-ACTIVE---\\n'; fi"
                .. "; for f in \"$d\"/*.json; do [ -f \"$f\" ] || continue; "
                .. "if grep -Fq " .. shquote('"name":"' .. qName .. '"') .. " \"$f\" "
                .. "|| grep -Fq " .. shquote('"name": "' .. qName .. '"') .. " \"$f\" "
                .. "|| grep -Fq " .. shquote('"rel_id":"' .. qName .. '"') .. " \"$f\" "
                .. "|| grep -Fq " .. shquote('"rel_id": "' .. qName .. '"') .. " \"$f\"; then "
                .. "printf '---MANIFEST---\\n'; cat \"$f\"; printf '\\n'; fi; done"
            local out, code = scope:capture(build_ssh_argv(target, opts, remoteCmd), { clean_env = true })
            if code ~= 0 or not out or out == "" then return nil end
            if util.startswith(out, "EXACT\n") then
                local okJ, doc = pcall(json.decode, out:sub(7))
                return (okJ and type(doc) == "table") and doc or nil
            end
            local activeSlots = {}
            local rest = out
            local actBody, afterAct = out:match("^ACTIVE\n(.-)\n%-%-%-END%-ACTIVE%-%-%-\n(.*)$")
            if actBody then
                local okA, ad = pcall(yaml.parse, actBody)
                if okA and type(ad) == "table" then activeSlots = ad end
                rest = afterAct
            end
            local matches = {}
            -- Deterministic split on marker line:
            local marker = "---MANIFEST---\n"
            local pos = 1
            while true do
                local s, e = rest:find(marker, pos, true)
                if not s then break end
                local nextS = rest:find(marker, e + 1, true)
                local rawJson = nextS and rest:sub(e + 1, nextS - 1) or rest:sub(e + 1)
                local okJ, m = pcall(json.decode, rawJson)
                if okJ and type(m) == "table" then
                    local verOk = (not parsed.version_req)
                                  or version.satisfies(m.version or "0", parsed.version_req)
                                  or (m.actual_version and version.satisfies(m.actual_version, parsed.version_req))
                    local modeOk = (not parsed.mode) or (m.mode == parsed.mode)
                    local featOk = true
                    if #(parsed.features or {}) > 0 then
                        local mf = {}
                        for _, f in ipairs(m.features or {}) do mf[f] = true end
                        for _, rf in ipairs(parsed.features) do
                            if rf:sub(1, 1) == "-" then
                                if mf[rf:sub(2)] then featOk = false; break end
                            else
                                local cf = rf:sub(1, 1) == "+" and rf:sub(2) or rf
                                if not mf[cf] then featOk = false; break end
                            end
                        end
                    end
                    if verOk and modeOk and featOk then
                        matches[#matches + 1] = m
                    end
                end
                if not nextS then break end
                pos = nextS
            end
            if #matches == 0 then return nil end
            if #matches == 1 then return matches[1] end
            local pinKey = activeSlots[qName] or activeSlots[matches[1].name]
            if pinKey then
                for _, m in ipairs(matches) do
                    if m.key == pinKey then return m end
                end
            end
            local cands = {}
            for _, m in ipairs(matches) do
                cands[#cands + 1] = string.format("%s (version=%s mode=%s profile=%s)",
                    tostring(m.key), tostring(m.version), tostring(m.mode), tostring(m.profile_id))
            end
            error("E_AMBIGUOUS_VERSION: multiple remote variants match '" .. qRaw .. "' on " .. target.raw
                  .. ":\n  - " .. table.concat(cands, "\n  - "))
        end

        -- Boundary #23 + #26: Two-phase atomic push using byte-stream channel (ZERO `bash -c`!).
        local function push(stageDir, dstTarget, opts)
            opts = opts or {}
            txSeq = txSeq + 1
            local txId = "tx-" .. tostring(os.time()) .. "-" .. tostring(txSeq) .. "-" .. tostring(math.random(100000, 999999))
            local localTar = stageDir .. "." .. txId .. ".tar"
            local entries = {}
            for _, sub in ipairs({ "pkg", "manifest", "compdb", "bin", "lib", "share" }) do
                if fs.isdir(util.join(stageDir, sub)) then entries[#entries + 1] = sub end
            end
            if #entries == 0 then return true end
            if type(tarApi.create) ~= "function" then
                error("E_CAPABILITY_UNRESOLVED: @container:tar provider '" .. tostring(tarApi.name) .. "' does not support create()")
            end
            local tarBytes = ""
            local okPack, errPack = pcall(function()
                tarApi.create(stageDir, entries, localTar, opts)
                tarBytes = fs.read(localTar) or ""
            end)
            pcall(fs.rm, localTar)
            if not okPack then error(errPack) end

            -- Declare incoming directory BEFORE constructing manifest commit commands!
            local incoming = dstTarget.path .. "/.gcpkg/incoming/" .. txId

            -- Monotonic leaf-first manifest commit order (dependencies BEFORE dependents) so remote
            -- readers NEVER observe a partial closure even if the connection drops mid-commit!
            local stageManDir = util.join(stageDir, "manifest")
            local orderedKeys = {}
            if fs.isdir(stageManDir) then
                local stagedMap = {}
                for _, fn in ipairs(fs.listdir(stageManDir) or {}) do
                    local k = fn:match("^(.+)%.json$")
                    if k then
                        local okJ, m = pcall(json.decode, fs.read(util.join(stageManDir, fn)) or "")
                        stagedMap[k] = (okJ and type(m) == "table") and m or {}
                    end
                end
                local vis = {}
                local function visit_k(k)
                    if vis[k] or not stagedMap[k] then return end
                    vis[k] = true
                    for _, dep in ipairs(stagedMap[k].runtime_deps or {}) do
                        -- Support both plain string keys and P0-05 ImmutableOutputRef tables
                        local dk = (type(dep) == "table") and (dep.output_key or dep.key) or dep
                        if type(dk) == "string" and stagedMap[dk] then visit_k(dk) end
                    end
                    orderedKeys[#orderedKeys + 1] = k
                end
                for _, k in ipairs(util.keys(stagedMap)) do visit_k(k) end
            end
            local manifestMoves = {}
            for _, k in ipairs(orderedKeys) do
                manifestMoves[#manifestMoves + 1] = "mv " .. shquote(incoming .. "/manifest/" .. k .. ".json")
                    .. " " .. shquote(dstTarget.path .. "/manifest/" .. k .. ".json")
            end
            local commitManifestCmd = (#manifestMoves > 0)
                and table.concat(manifestMoves, " && ")
                or ("if [ -d " .. shquote(incoming .. "/manifest") .. " ]; then "
                    .. "for m in " .. shquote(incoming .. "/manifest") .. "/*.json; do [ -f \"$m\" ] || continue; "
                    .. "mv \"$m\" " .. shquote(dstTarget.path .. "/manifest/") .. "\"$(basename \"$m\")\"; done; fi")

            local remoteCmd = table.concat({
                "set -e",
                "mkdir -p " .. shquote(incoming) .. " " .. shquote(dstTarget.path .. "/pkg") .. " " .. shquote(dstTarget.path .. "/manifest"),
                "tar -xf - -C " .. shquote(incoming),
                -- Two-phase monotonic commit: all pkg/<key> first, then leaf-first manifest/<key>.json (NEVER touch installed-plugins.json!)
                "if [ -d " .. shquote(incoming .. "/pkg") .. " ]; then "
                    .. "for p in " .. shquote(incoming .. "/pkg") .. "/*; do [ -e \"$p\" ] || continue; "
                    .. "k=$(basename \"$p\"); rm -rf " .. shquote(dstTarget.path .. "/pkg/") .. "\"$k\"; "
                    .. "mv \"$p\" " .. shquote(dstTarget.path .. "/pkg/") .. "\"$k\"; done; fi",
                commitManifestCmd,
                "for extra in compdb bin lib share; do "
                    .. "if [ -d " .. shquote(incoming) .. "/\"$extra\" ]; then "
                    .. "mkdir -p " .. shquote(dstTarget.path) .. "/\"$extra\"; "
                    .. "cp -Rp " .. shquote(incoming) .. "/\"$extra\"/. " .. shquote(dstTarget.path) .. "/\"$extra\"/; fi; done",
                "rm -rf " .. shquote(incoming),
            }, "; ")

            local ch = scope:spawn_channel(build_ssh_argv(dstTarget, opts, remoteCmd), {
                clean_env = true,
            })
            local pos = 1
            local chunkSz = 65536
            while pos <= #tarBytes do
                local chunk = tarBytes:sub(pos, pos + chunkSz - 1)
                local written = scope:channel_write(ch, chunk)
                if not written or written < 0 then break end
                if written == 0 then scope:poll_channels({ ch }, 20)
                else pos = pos + written end
            end
            scope:channel_close_stdin(ch)

            local stderrBuf = {}
            while true do
                local _, errChunk = scope:channel_read(ch, 16384)
                if errChunk and errChunk ~= "" then stderrBuf[#stderrBuf + 1] = errChunk end
                local done, exitCode = scope:poll_pid(ch)
                if done then
                    if exitCode ~= 0 then
                        error("SSH atomic push failed (exit " .. tostring(exitCode) .. "): " .. table.concat(stderrBuf))
                    end
                    break
                end
                scope:poll_channels({ ch }, 25)
            end
            return true
        end

        local function pull(srcTarget, dstRoot, opts)
            opts = opts or {}
            local remoteCmd = "cd " .. shquote(srcTarget.path)
                .. " && dirs=''; for d in pkg manifest compdb; do [ -e \"$d\" ] && dirs=\"$dirs $d\"; done;"
                .. " [ -n \"$dirs\" ] && tar -cf - $dirs"
            local ch = scope:spawn_channel(build_ssh_argv(srcTarget, opts, remoteCmd), {
                clean_env = true,
            })
            scope:channel_close_stdin(ch)
            local chunks, errChunks = {}, {}
            while true do
                local outChunk, errChunk = scope:channel_read(ch, 65536)
                if outChunk and outChunk ~= "" then chunks[#chunks + 1] = outChunk end
                if errChunk and errChunk ~= "" then errChunks[#errChunks + 1] = errChunk end
                local done, exitCode = scope:poll_pid(ch)
                if done then
                    -- Drain remaining buffered bytes
                    repeat
                        local tail = scope:channel_read(ch, 65536)
                        if tail and tail ~= "" then chunks[#chunks + 1] = tail end
                    until not tail or tail == ""
                    if exitCode ~= 0 then
                        error("SSH pull failed (exit " .. tostring(exitCode) .. "): " .. table.concat(errChunks))
                    end
                    break
                end
                scope:poll_channels({ ch }, 25)
            end
            local payload = table.concat(chunks)
            if payload == "" then return true end
            txSeq = txSeq + 1
            local tmpTar = util.join(dstRoot, ".gcpkg-pull-" .. tostring(os.time()) .. "-" .. tostring(txSeq) .. ".tar")
            fs.mkdirs(dstRoot)
            fs.write(tmpTar, payload)
            local okExt, errExt = pcall(function()
                tarApi.extract(tmpTar, dstRoot, 0, opts)
            end)
            pcall(fs.rm, tmpTar)
            if not okExt then error(errExt) end
            return true
        end

        -- Boundaries #19, #20, #55: Build remote `_run-one` command with zero local paths,
        -- advertising target host and tying remote process group lifetime to SSH stdin EOF.
        local function build_remote_run_cmd(target, childArgs, opts)
            opts = opts or {}
            local envParts = {
                "GCPKG_REMOTE_ADVERTISE_HOST=" .. shquote(opts.advertise_host or target.advertise_host or target.host),
                "GCPKG_READY_STDOUT=1",
            }
            for k, v in pairs(opts.env or {}) do
                if type(k) == "string" and k:match("^[%a_][%w_]*$") then
                    envParts[#envParts + 1] = k .. "=" .. shquote(tostring(v))
                end
            end
            table.sort(envParts)
            local quoted = {}
            for _, a in ipairs(childArgs or {}) do
                local s = tostring(a)
                -- Boundary #19: strip any accidental local `--ports`/`--share` args!
                if not s:match("^%-%-ports=") and not s:match("^%-%-share=") then
                    quoted[#quoted + 1] = shquote(s)
                end
            end
            local remoteCmd = remote_gcpkg_prefix(target, opts)
                .. '; [ -n "$GCPKG_BIN" ] || { echo "E_REMOTE_GCPKG_MISSING" >&2; exit 127; }; '
                .. "exec " .. table.concat(envParts, " ") .. ' "$GCPKG_BIN" ' .. table.concat(quoted, " ")
            return build_ssh_argv(target, opts, remoteCmd)
        end

        local function run_remote_cmd(target, remoteShellCmd, opts)
            return scope:capture(build_ssh_argv(target, opts, remoteShellCmd), { clean_env = true })
        end

        -- Forward read-only & maintenance CLI commands (`list`, `artifacts`, `info`, `tree`,
        -- `files`, `why`, `rdeps`, `owns`, `verify`, `gc`, `logs`, `store`) to remote `gcpkg`.
        local function dispatch_cli(cmd, parsedStore, cliOpts, rest)
            local target = parse_target(parsedStore and (parsedStore.raw or parsedStore.uri))
            if not target then
                error("E_INVALID_SSH_TARGET: cannot parse SSH store URI '" .. tostring(parsedStore and (parsedStore.raw or parsedStore.uri)) .. "'")
            end
            local childArgs = { "--store", target.path, cmd }
            for _, a in ipairs(rest or {}) do childArgs[#childArgs + 1] = a end
            if cliOpts then
                if cliOpts.json then childArgs[#childArgs + 1] = "--json" end
                if cliOpts.all then childArgs[#childArgs + 1] = "--all" end
                if cliOpts.tree then childArgs[#childArgs + 1] = "--tree" end
                if cliOpts.files then childArgs[#childArgs + 1] = "--files" end
                if cliOpts.full then childArgs[#childArgs + 1] = "--full" end
                if cliOpts.runtime_only then childArgs[#childArgs + 1] = "--runtime-only" end
                if cliOpts.build_only then childArgs[#childArgs + 1] = "--build-only" end
                if cliOpts.expand_shared then childArgs[#childArgs + 1] = "--expand-shared" end
                if cliOpts.orphans then childArgs[#childArgs + 1] = "--orphans" end
                if cliOpts.broken then childArgs[#childArgs + 1] = "--broken" end
                if cliOpts.dry_run then childArgs[#childArgs + 1] = "--dry-run" end
                if cliOpts.depth then childArgs[#childArgs + 1] = "--depth=" .. tostring(cliOpts.depth) end
                if cliOpts.mode then childArgs[#childArgs + 1] = "--mode=" .. tostring(cliOpts.mode) end
                if cliOpts.profile then childArgs[#childArgs + 1] = "--profile=" .. tostring(cliOpts.profile) end
                if cliOpts.scope_filter then childArgs[#childArgs + 1] = "--scope=" .. tostring(cliOpts.scope_filter) end
            end
            local out, code = scope:capture(build_remote_run_cmd(target, childArgs, {}), { clean_env = true })
            if out and out ~= "" then
                if gcpkg and gcpkg.log and gcpkg.log.raw then
                    gcpkg.log.raw(out)
                else
                    print(out:gsub("\n$", ""))
                end
            end
            return code or 0
        end

        local api = {
            name = "ssh",
            scheme = "ssh",
            parse_target = parse_target,
            probe_host = probe_host,
            inspect_manifest = inspect_manifest,
            push = push,
            pull = pull,
            build_remote_run_cmd = build_remote_run_cmd,
            run_remote_cmd = run_remote_cmd,
            dispatch_cli = dispatch_cli,
        }
        return {
            api = api,
            services = {
                store_protocol = { ssh = { name = "ssh", impl = api, priority = 10 } },
            },
        }
    end,
}
