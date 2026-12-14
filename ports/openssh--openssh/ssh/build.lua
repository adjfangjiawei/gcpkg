return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").tool({
    executables = {
        {
            name = "ssh",
            sources = { "ssh.c", "readconf.c", "clientloop.c", "sshtty.c", "sshconnect.c", "sshconnect2.c", "mux.c" },
        },
    },
})
