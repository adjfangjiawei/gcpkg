-- WebSocket (ws://, wss://) Remote Store Transport Plugin (Boundaries #1, #74, #77).
-- Pure JSON-RPC 2.0 transport over `libwebsockets` native `.so` plugin (ZERO relocate dep!).
-- Authenticates via `scope:secret("WS_TOKEN")` (never in URL/argv/logs).
local json = require("gcpkg.json")
local safety = require("gcpkg.safety")
local util = require("gcpkg.util")

return {
    init = function(scope, manifest)
        local native = nil
        local rpcSeq = 0
        local function get_native()
            if not native then native = scope:plugin(manifest.key) end
            return native
        end

        local function parse_target(raw)
            local s = tostring(raw or "")
            local scheme, host, port, path = s:match("^(wss?)://([^/:]+):(%d+)(/.*)$")
            if not scheme then
                scheme, host, port = s:match("^(wss?)://([^/:]+):(%d+)$")
                path = "/"
            end
            if not scheme then
                scheme, host, path = s:match("^(wss?)://([^/:]+)(/.*)$")
                port = (scheme == "wss") and "443" or "80"
            end
            if not scheme then
                scheme, host = s:match("^(wss?)://([^/:]+)$")
                port = (scheme == "wss") and "443" or "80"
                path = "/"
            end
            local portNum = tonumber(port)
            if scheme and host and host ~= "" and portNum and portNum >= 1 and portNum <= 65535 and path then
                local normPath = path:gsub("/+$", "")
                if normPath == "" then normPath = "/" end
                return {
                    kind = "remote",
                    scheme = scheme,
                    host = host,
                    advertise_host = host,
                    port = portNum,
                    tls = (scheme == "wss"),
                    path = normPath,
                    raw = s,
                }
            end
            return nil
        end

        local function call_rpc(target, method, params)
            local okS, token = pcall(function() return scope:secret("WS_TOKEN") end)
            local rawTok = (okS and type(token) == "table" and type(token.reveal) == "function") and token:reveal() or (okS and type(token) == "string" and token or nil)
            rpcSeq = rpcSeq + 1
            local req = json.encode({
                jsonrpc = "2.0",
                id = rpcSeq,
                method = method,
                params = params or {},
            })
            local respRaw = get_native().rpc(target.host, target.port, target.path, target.tls, req, rawTok)
            local resp = json.decode(respRaw or "")
            if type(resp) ~= "table" then error("websocket store: invalid JSON-RPC response") end
            if resp.error then
                error("websocket store RPC error: " .. tostring(resp.error.message or resp.error))
            end
            return resp.result
        end

        local function probe_host(target)
            safety.guard_remote_op("probe_host", target, { allow_rpc_root = true })
            return call_rpc(target, "store.host_probe", { store = target.path })
        end

        local function inspect_manifest(target, pkgSpec)
            safety.guard_remote_op("inspect_manifest", target, { allow_rpc_root = true })
            return call_rpc(target, "store.inspect_manifest", { store = target.path, pkg = pkgSpec })
        end

        local function push(stageDir, dstTarget, opts)
            safety.guard_remote_op("push", dstTarget, util.merge({ allow_rpc_root = true }, opts or {}))
            return call_rpc(dstTarget, "store.push_begin", {
                store = dstTarget.path,
                stage = stageDir,
                force = (opts and (opts.force == true or opts.force_overwrite == true)) or false,
            })
        end

        local function pull(srcTarget, dstRoot, opts)
            safety.guard_remote_op("pull", srcTarget, util.merge({ allow_rpc_root = true }, opts or {}))
            return call_rpc(srcTarget, "store.pull", { store = srcTarget.path, dst = dstRoot })
        end

        local api = {
            name = "websocket",
            scheme = "ws",
            parse_target = parse_target,
            probe_host = probe_host,
            inspect_manifest = inspect_manifest,
            push = push,
            pull = pull,
        }
        return {
            api = api,
            services = {
                store_protocol = {
                    ws = { name = "ws", impl = api, priority = 10 },
                    wss = { name = "wss", impl = api, priority = 10 },
                },
            },
        }
    end,
}
