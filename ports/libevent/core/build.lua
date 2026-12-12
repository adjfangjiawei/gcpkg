-- libevent/core -- L0 atomic libevent core event loop and bufferevent library.
-- Supported upstream range: libevent 2.1.8 .. 2.2.99 (default 2.1.12).
local util = require("gcpkg.util")
local ev = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return ev.module_port {
    mod = "core",
    lib_name = "event_core",
    description = "libevent atomic core event loop, timers, signals, and bufferevent library",
    dependencies = {},
}
