-- libevent/openssl -- L1 atomic libevent OpenSSL TLS bufferevent library.
local util = require("gcpkg.util")
local ev = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return ev.module_port { mod = "openssl", lib_name = "event_openssl" }
