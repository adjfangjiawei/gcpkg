local util = require("gcpkg.util")
-- Pure Lua 5.4 WebAssembly binary parser (Boundary #65).
local function parse_wasm_bytes(buf)
    if type(buf) ~= "string" or #buf < 8 then return nil end
    if buf:sub(1, 4) ~= "\0asm" then return nil end
    local ver = string.unpack("<I4", buf, 5)
    return {
        binfmt = "wasm",
        bits = 32,
        endian = "little",
        arch = "wasm32",
        wasm_version = ver,
        needed = {},
    }
end

return {
    init = function(scope)
        local fs = scope:fs()
        local api = {
            name = "wasm",
            is_match = function(path) return fs.read_head(path, 4) == "\0asm" end,
            parse_bytes = parse_wasm_bytes,
            parse_file = function(path)
                if fs.read_head(path, 4) ~= "\0asm" then return nil end
                return parse_wasm_bytes(fs.read(path))
            end,
            scan_prefix = function(prefix)
                local out = {}
                for _, rel in ipairs(fs.walk_files(prefix) or {}) do
                    local full = util.join(prefix, rel)
                    if fs.read_head(full, 4) == "\0asm" then
                        local info = parse_wasm_bytes(fs.read(full))
                        if info then
                            info.path = full
                            info.rel_path = rel
                            out[#out + 1] = info
                        end
                    end
                end
                return out
            end,
        }
        return {
            api = api,
            services = { binfmt = { wasm = { name = "wasm", impl = api, priority = 40 } } },
        }
    end,
}
