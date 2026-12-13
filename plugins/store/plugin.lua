-- Store Transport Facade Plugin (Red Line 3 — "depend to use", Section 6).
-- Dispatches store URI targets strictly to protocol plugins present in THIS scope
-- (installed via `plugins/store[ssh]`, `plugins/store[adb]`, `plugins/store[websocket]`, etc.).
return {
    init = function(scope, _)
        local function protocols()
            return scope:services_in("store_protocol") or {}
        end

        local function parse_target(spec)
            local s = tostring(spec or "")
            if s == "" then return { kind = "local", scheme = "local", path = "", raw = "" } end
            -- First check explicit remote schemes (`ssh://`, `adb://`, `ws://`, `wss://`, `cas://`, `user@host:/...`)
            for _, item in ipairs(protocols()) do
                if item.name ~= "local" and item.name ~= "file" and type(item.impl.parse_target) == "function" then
                    local ok, parsed = pcall(item.impl.parse_target, s)
                    if ok and type(parsed) == "table" then
                        parsed._provider = item.impl
                        return parsed
                    end
                end
            end
            -- If it looks like an explicit URI scheme that no installed protocol claimed, hard fail!
            local scheme = s:match("^([a-z][a-z0-9+.-]+)://")
            if scheme and scheme ~= "file" then
                error("E_STORE_PROTOCOL_NOT_INSTALLED: store protocol '" .. scheme
                      .. "://' is not installed (run: gcpkg install plugins/store[" .. scheme .. "])")
            end
            if s:match("^[^@/:]+@[^:/]+:/.+") then
                error("E_STORE_PROTOCOL_NOT_INSTALLED: SSH store protocol is not installed (run: gcpkg install plugins/store[ssh])")
            end
            local localImpl = scope:service("store_protocol", "local")
            if localImpl and localImpl.parse_target then
                local parsed = localImpl.parse_target(s)
                if parsed then parsed._provider = localImpl; return parsed end
            end
            return { kind = "local", scheme = "local", path = s:gsub("[/\\]+$", ""), raw = s }
        end

        local api = {
            parse_target = parse_target,
            is_remote = function(spec) return parse_target(spec).kind ~= "local" end,
            protocols = protocols,
        }
        return { api = api }
    end,
}
