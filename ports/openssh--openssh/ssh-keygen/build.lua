return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").tool({
    executables = {
        {
            name = "ssh-keygen",
            sources = { "ssh-keygen.c", "sshsig.c" },
        },
    },
})
