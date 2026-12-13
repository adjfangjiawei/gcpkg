-- libevent/pthreads -- L1 atomic libevent POSIX threads locking support library.
local util = require("gcpkg.util")
local ev = load_local("../_common.lua")
return ev.module_port { mod = "pthreads", lib_name = "event_pthreads" }
