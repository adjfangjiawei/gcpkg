-- Active `use.lua` for `ports/ca-certificates` (Boundary #73 & #76):
-- Configures TLS root CA bundle env vars strictly inside this dependency's active closure (microkernel knows ZERO env names!).
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(_, env, m)
        if not m or not m.prefix then return end
        local pem = util.join(m.prefix, m.ca_bundle or util.join("share", "ca-certificates", "cacert.pem"))
        env.SSL_CERT_FILE = pem
        env.CURL_CA_BUNDLE = pem
        env.REQUESTS_CA_BUNDLE = pem
        env.NODE_EXTRA_CA_CERTS = pem
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
