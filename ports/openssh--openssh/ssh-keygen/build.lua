return load_local("../_common.lua").tool({
    executables = {
        {
            name = "ssh-keygen",
            sources = { "ssh-keygen.c", "sshsig.c" },
        },
    },
})
