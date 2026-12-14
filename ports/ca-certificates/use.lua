-- Active dual-contract `use.lua` for `ports/ca-certificates` (§9.2).
local util = require("gcpkg.util")
local function _apply(_, env, m)
        if not m or not m.prefix then return end
        local pem = util.join(m.prefix, m.ca_bundle or util.join("share", "ca-certificates", "cacert.pem"))
        env.SSL_CERT_FILE = pem
        env.CURL_CA_BUNDLE = pem
        env.REQUESTS_CA_BUNDLE = pem
        env.NODE_EXTRA_CA_CERTS = pem
end
return {
    consume = _apply,
    activate = _apply,
}
