-- Android ADB Remote Store Transport Plugin (Boundary #68).
-- Enables Linux/Windows x86_64 hosts to maintain, push, audit, and run pure
-- `runtime_dependencies` closures directly on Android devices via `adb://<serial>/path`!
local util = require("gcpkg.util")
local json = require("gcpkg.json")

local function shquote(s)
    return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local adbDep = scope:dep("ports/android-platform-tools")

        local function adb_bin()
            if adbDep and type(adbDep.bin_map) == "table" and adbDep.bin_map.adb then
                return adbDep.bin_map.adb
            end
            if adbDep and adbDep.prefix then
                for _, name in ipairs({ "adb", "adb.exe" }) do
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
                cmd[#cmd + 1] = "-s"
                cmd[#cmd + 1] = target.serial
            end
            for _, a in ipairs(rest or {}) do cmd[#cmd + 1] = tostring(a) end
            return cmd
        end

        local function probe_host(target)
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
            local p = target.path .. "/manifest/" .. tostring(pkgSpec) .. ".json"
            local out, code = scope:capture(adb_argv(target, { "shell", "cat " .. shquote(p) .. " 2>/dev/null" }), { clean_env = true })
            if code ~= 0 or not out or out == "" then return nil end
            local ok, doc = pcall(json.decode, out)
            return (ok and type(doc) == "table") and doc or nil
        end

        local function push(stageDir, dstTarget, opts)
            opts = opts or {}
            local tx = "tx-" .. tostring(os.time())
            local incoming = dstTarget.path .. "/.gcpkg/incoming/" .. tx
            scope:exec(adb_argv(dstTarget, {
                "shell", "mkdir -p " .. shquote(incoming) .. " " .. shquote(dstTarget.path .. "/pkg") .. " " .. shquote(dstTarget.path .. "/manifest"),
            }), { clean_env = true })
            for _, sub in ipairs({ "pkg", "manifest" }) do
                local loc = util.join(stageDir, sub)
                if fs.isdir(loc) then
                    scope:exec(adb_argv(dstTarget, { "push", loc, incoming .. "/" }), { log = opts.log, clean_env = true })
                end
            end
            scope:exec(adb_argv(dstTarget, {
                "shell",
                "for p in " .. shquote(incoming .. "/pkg") .. "/*; do [ -e \"$p\" ] || continue; "
                .. "k=$(basename \"$p\"); rm -rf " .. shquote(dstTarget.path .. "/pkg/") .. "\"$k\"; "
                .. "mv \"$p\" " .. shquote(dstTarget.path .. "/pkg/") .. "\"$k\"; done; "
                .. "for m in " .. shquote(incoming .. "/manifest") .. "/*.json; do [ -f \"$m\" ] || continue; "
                .. "mv \"$m\" " .. shquote(dstTarget.path .. "/manifest/") .. "\"$(basename \"$m\")\"; done; "
                .. "rm -rf " .. shquote(incoming),
            }), { clean_env = true })
            return true
        end

        local function pull(srcTarget, dstRoot, opts)
            fs.mkdirs(dstRoot)
            for _, sub in ipairs({ "pkg", "manifest" }) do
                scope:exec(adb_argv(srcTarget, { "pull", srcTarget.path .. "/" .. sub, dstRoot }),
                           { log = opts and opts.log, check = false, clean_env = true })
            end
            return true
        end

        local function build_remote_run_cmd(target, childArgs, opts)
            opts = opts or {}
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
