-- libevent/core -- L0 atomic libevent core event loop and bufferevent library.
local util = require("gcpkg.util")
local ev = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return ev.module_port { mod = "core", lib_name = "event_core" }
