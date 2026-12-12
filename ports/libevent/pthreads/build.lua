-- libevent/pthreads -- L1 atomic libevent POSIX threads locking support library.
-- Supported upstream range: libevent 2.1.8 .. 2.2.99 (default 2.1.12).
local util = require("gcpkg.util")
local ev = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return ev.module_port {
    mod = "pthreads",
    lib_name = "event_pthreads",
    description = "libevent atomic POSIX threads locking and condition variable library",
    dependencies = { "libevent/core" },
}
