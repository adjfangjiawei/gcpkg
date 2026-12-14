return load_local("../_common.lua").tool({
    executables = {
        {
            name = "scp",
            sources = { "scp.c", "sftp-common.c", "sftp-client.c", "sftp-glob.c" },
        },
    },
})
