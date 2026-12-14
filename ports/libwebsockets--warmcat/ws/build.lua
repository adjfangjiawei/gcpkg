return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "ws",
    lib_name = "lws_ws",
    extra_inc_deps = { "ports/zlib--madler/libz" },
    sources = {
        "lib/roles/ws/ops-ws.c",
        "lib/roles/ws/client-ws.c",
        "lib/roles/ws/client-parser-ws.c",
        "lib/roles/ws/server-ws.c",
        "lib/roles/ws/ext/extension.c",
        "lib/roles/ws/ext/extension-permessage-deflate.c",
    },
})
