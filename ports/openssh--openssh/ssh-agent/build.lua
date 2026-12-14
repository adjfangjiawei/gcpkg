return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").tool({
    executables = {
        { name = "ssh-agent", sources = { "ssh-agent.c", "ssh-pkcs11-client.c" } },
        { name = "ssh-add",   sources = { "ssh-add.c" } },
    },
})
