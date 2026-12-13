-- libevent/extra -- L1 atomic libevent HTTP, DNS, RPC, and tagging library.
local util = require("gcpkg.util")
local ev = load_local("../_common.lua")
return ev.module_port { mod = "extra", lib_name = "event_extra" }
