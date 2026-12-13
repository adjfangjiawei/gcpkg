-- Atomic `ports/openssl/cli` (Boundary #48 — links atomic ssl + crypto).
local common = load_local("../_common.lua")
return common.component {
    kind = "executable",
    lib_name = "openssl",
    target_key = "cli",
}
