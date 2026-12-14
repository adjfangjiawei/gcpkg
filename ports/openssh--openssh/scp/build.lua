return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").tool({
    executables = {
        {
            name = "scp",
            sources = { "scp.c", "sftp-common.c", "sftp-client.c", "sftp-glob.c" },
        },
    },
})
