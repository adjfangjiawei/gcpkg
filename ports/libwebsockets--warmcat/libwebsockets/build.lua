return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").libwebsockets()
