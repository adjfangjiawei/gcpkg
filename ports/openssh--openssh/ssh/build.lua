return load_local("../_common.lua").tool({
    executables = {
        {
            name = "ssh",
            sources = { "ssh.c", "readconf.c", "clientloop.c", "sshtty.c", "sshconnect.c", "sshconnect2.c", "mux.c" },
        },
    },
})
