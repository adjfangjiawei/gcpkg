-- Tier-0 Zero-Dependency SHA-256 Verifier Plugin (Boundary #75).
-- Wraps the microkernel's sandboxed `fs.sha256_file` primitive (30-line pure C++ SHA-256, ZERO OpenSSL!).
return {
    init = function(scope, _)
        local fs = scope:fs()
        local function sha256(path)
            if not path or not fs.isfile(path) then return nil end
            return fs.sha256_file(path)
        end
        local function verify(path, expected)
            if not expected or expected == "" then return true end
            local got = sha256(path)
            if not got or got:lower() ~= tostring(expected):lower() then
                return false, got
            end
            return true, got
        end
        local api = { name = "sha256-core", sha256 = sha256, verify = verify }
        return {
            api = api,
            services = { hasher = { ["sha256-core"] = { name = "sha256-core", impl = api, priority = 10 } } },
        }
    end,
}
