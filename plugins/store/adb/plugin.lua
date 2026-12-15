-- Android ADB Remote Store Transport Plugin (Boundary #68).
-- Enables Linux/Windows x86_64 hosts to maintain, push, audit, and run pure
-- `runtime_dependencies` closures directly on Android devices via `adb://<serial>/path`!
local util = require("gcpkg.util")
local json = require("gcpkg.json")
local safety = require("gcpkg.safety")
local shquote = util.shquote

return {
    init = function(scope, _)
        local fs = scope:fs()
        local adbDep = scope:dep("ports/android-platform-tools")
        local txSeq = 0

        local function adb_bin()
            if adbDep and type(adbDep.bin_map) == "table" and adbDep.bin_map.adb then
                return adbDep.bin_map.adb
            end
            if adbDep and adbDep.prefix then
                for _, name in ipairs({ "adb", "adb.exe", "adb.cmd" }) do
                    local cand = util.join(adbDep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: adb executable missing from installed ports/android-platform-tools")
        end

        local function parse_target(raw)
            local s = tostring(raw or "")
            local serial, path = s:match("^adb://([^/]+)(/.*)$")
            if serial and path then
                if serial:sub(1, 1) == "-" then return nil end
                return {
                    kind = "remote", scheme = "adb",
                    serial = serial, host = serial,
                    path = path:gsub("/+$", ""), raw = s,
                }
            end
            return nil
        end

        local function adb_argv(target, rest)
            local cmd = { adb_bin() }
            if target.serial and target.serial ~= "default" then
                if target.serial:sub(1, 1) == "-" then
                    error("E_INVALID_ADB_SERIAL: flag-like ADB serial '" .. tostring(target.serial) .. "'")
                end
                cmd[#cmd + 1] = "-s"
                cmd[#cmd + 1] = target.serial
            end
            for _, a in ipairs(rest or {}) do cmd[#cmd + 1] = tostring(a) end
            return cmd
        end

        local function probe_host(target)
            safety.guard_remote_op("probe_host", target)
            local script = 'echo "abi=$(getprop ro.product.cpu.abi)"; '
                .. 'echo "sdk=$(getprop ro.build.version.sdk)"; '
                .. 'echo "pagesz=$(getconf PAGESIZE 2>/dev/null || echo 4096)"'
            local out, code, err = scope:capture(adb_argv(target, { "shell", script }), { clean_env = true })
            if code ~= 0 then
                return nil, "adb host probe failed (exit " .. tostring(code) .. "): " .. tostring(err or "")
            end
            local abiMap = { ["arm64-v8a"] = "aarch64", ["armeabi-v7a"] = "armv7", ["x86_64"] = "x86_64" }
            local arch, sdk, pagesz = "aarch64", 29, 4096
            for _, line in ipairs(util.lines(out or "")) do
                local k, v = line:match("^([%w_]+)=(.+)$")
                if k == "abi" then arch = abiMap[util.trim(v)] or util.trim(v)
                elseif k == "sdk" then sdk = tonumber(util.trim(v)) or 29
                elseif k == "pagesz" then pagesz = tonumber(util.trim(v)) or 4096 end
            end
            return {
                schema = 2,
                remote = target.raw,
                axes = {
                    os = { os = "android", kernel = "linux", api_level = sdk, page_size = pagesz },
                    arch = { arch = arch },
                    libc = { libc = "bionic", interp = (arch == "armv7" and "/system/bin/linker" or "/system/bin/linker64") },
                    stdlib = { stdlib = "libc++" },
                },
            }
        end

        local function inspect_manifest(target, pkgSpec)
            safety.guard_remote_op("inspect_manifest", target)
            local key = tostring(pkgSpec or "")
            if key == "" or key:find("/", 1, true) or key:find("\\", 1, true) or key:find("..", 1, true) then
                error("E_ADB_INVALID_KEY: invalid manifest key '" .. key .. "'")
            end
            local p = target.path .. "/manifest/" .. key .. ".json"
            local out, code = scope:capture(adb_argv(target, { "shell", "cat " .. shquote(p) .. " 2>/dev/null" }), { clean_env = true })
            if code ~= 0 or not out or out == "" then return nil end
            local ok, doc = pcall(json.decode, out)
            return (ok and type(doc) == "table") and doc or nil
        end

        local function push(stageDir, dstTarget, opts)
            opts = opts or {}
            safety.guard_remote_op("push", dstTarget, opts)
            txSeq = txSeq + 1
            local tx = "tx-" .. tostring(os.time()) .. "-" .. tostring(txSeq) .. "-" .. tostring(math.random(100000, 999999))
            local incoming = dstTarget.path .. "/.gcpkg/incoming/" .. tx
            local guardParts = {}
            local forceOverwrite = (opts.force == true or opts.force_overwrite == true)
            local stageManDir = util.join(stageDir, "manifest")
            if fs.isdir(stageManDir) then
                for _, fn in ipairs(fs.listdir(stageManDir) or {}) do
                    local k = fn:match("^(.+)%.json$")
                    if k then
                        guardParts[#guardParts + 1] =
                            "if [ -d " .. shquote(dstTarget.path .. "/.gcpkg/leases") .. " ]; then "
                            .. "for lf in " .. shquote(dstTarget.path .. "/.gcpkg/leases") .. "/*.json; do [ -f \"$lf\" ] || continue; "
                            .. "if grep -Fq " .. shquote('"' .. k .. '"') .. " \"$lf\"; then "
                            .. "echo " .. shquote("E_PORT_IN_USE: remote ADB artifact '" .. k .. "' has an active lease") .. " >&2; exit 1; fi; done; fi"
                        if not forceOverwrite then
                            local okJ, m = pcall(json.decode, fs.read(util.join(stageManDir, fn)) or "")
                            if okJ and type(m) == "table" and type(m.content_digest) == "string" and m.content_digest ~= "" then
                                local remMan = dstTarget.path .. "/manifest/" .. k .. ".json"
                                guardParts[#guardParts + 1] =
                                    "if [ -f " .. shquote(remMan) .. " ] && grep -Fq '\"content_digest\"' " .. shquote(remMan) .. " "
                                    .. "&& ! grep -Fq " .. shquote(m.content_digest) .. " " .. shquote(remMan) .. "; then "
                                    .. "echo " .. shquote("E_ARTIFACT_CONTENT_CONFLICT: remote ADB store already contains '" .. k .. "' with different content_digest") .. " >&2; exit 1; fi"
                            end
                        end
                    end
                end
            end
            scope:exec(adb_argv(dstTarget, {
                "shell", "mkdir -p " .. shquote(incoming) .. " " .. shquote(dstTarget.path .. "/pkg") .. " " .. shquote(dstTarget.path .. "/manifest"),
            }), { clean_env = true })
            local okPush, errPush = pcall(function()
                for _, sub in ipairs({ "pkg", "manifest" }) do
                    local loc = util.join(stageDir, sub)
                    if fs.isdir(loc) then
                        scope:exec(adb_argv(dstTarget, { "push", loc, incoming .. "/" }), { log = opts.log, clean_env = true })
                    end
                end
                local steps = { "set -e" }
                for _, gp in ipairs(guardParts) do steps[#steps + 1] = gp end
                steps[#steps + 1] =
                    "for p in " .. shquote(incoming .. "/pkg") .. "/*; do [ -e \"$p\" ] || continue; "
                    .. "k=$(basename \"$p\"); dstp=" .. shquote(dstTarget.path .. "/pkg/") .. "\"$k\"; "
                    .. "bakp=" .. shquote(dstTarget.path .. "/pkg/.old-") .. "\"$k-" .. tx .. "\"; "
                    .. "if [ -e \"$dstp\" ]; then mv \"$dstp\" \"$bakp\"; fi; "
                    .. "if ! mv \"$p\" \"$dstp\"; then [ -e \"$bakp\" ] && mv \"$bakp\" \"$dstp\"; exit 1; fi; done"
                steps[#steps + 1] =
                    "for m in " .. shquote(incoming .. "/manifest") .. "/*.json; do [ -f \"$m\" ] || continue; "
                    .. "mv \"$m\" " .. shquote(dstTarget.path .. "/manifest/") .. "\"$(basename \"$m\")\"; done"
                steps[#steps + 1] = "rm -rf " .. shquote(dstTarget.path .. "/pkg/.old-*") .. "-" .. shquote(tx) .. " " .. shquote(incoming)
                scope:exec(adb_argv(dstTarget, { "shell", table.concat(steps, "; ") }), { clean_env = true })
            end)
            if not okPush then
                pcall(function()
                    scope:exec(adb_argv(dstTarget, { "shell", "rm -rf " .. shquote(incoming) }), { check = false, clean_env = true })
                end)
                error(errPush)
            end
            return true
        end

        local function pull(srcTarget, dstRoot, opts)
            safety.guard_remote_op("pull", srcTarget, opts)
            fs.mkdirs(dstRoot)
            for _, sub in ipairs({ "pkg", "manifest" }) do
                local remoteSub = srcTarget.path .. "/" .. sub
                local _, chkCode = scope:capture(adb_argv(srcTarget, { "shell", "[ -d " .. shquote(remoteSub) .. " ]" }), { clean_env = true })
                if chkCode == 0 then
                    scope:exec(adb_argv(srcTarget, { "pull", remoteSub, dstRoot }),
                               { log = opts and opts.log, check = true, clean_env = true })
                end
            end
            return true
        end

        local function build_remote_run_cmd(target, childArgs, opts)
            opts = opts or {}
            safety.validate_remote_store_path(target.path)
            local bin = (opts.remote_gcpkg and opts.remote_gcpkg ~= "") and opts.remote_gcpkg or (target.path .. "/bin/gcpkg")
            local parts = { shquote(bin) }
            for _, a in ipairs(childArgs or {}) do
                local s = tostring(a)
                if not s:match("^%-%-ports=") and not s:match("^%-%-share=") then
                    parts[#parts + 1] = shquote(s)
                end
            end
            return adb_argv(target, { "shell", table.concat(parts, " ") })
        end

        local api = {
            name = "adb",
            scheme = "adb",
            parse_target = parse_target,
            probe_host = probe_host,
            inspect_manifest = inspect_manifest,
            push = push,
            pull = pull,
            build_remote_run_cmd = build_remote_run_cmd,
        }
        return {
            api = api,
            services = {
                store_protocol = { adb = { name = "adb", impl = api, priority = 10 } },
            },
        }
    end,
}
