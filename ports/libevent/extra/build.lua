-- libevent/extra -- L1 atomic libevent HTTP, DNS, RPC, and tagging library.
-- Supported upstream range: libevent 2.1.8 .. 2.2.99 (default 2.1.12).
local util = require("gcpkg.util")
local ev = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return ev.module_port {
    mod = "extra",
    lib_name = "event_extra",
    description = "libevent atomic HTTP, DNS, RPC, and event tagging library",
    dependencies = { "libevent/core" },
}
