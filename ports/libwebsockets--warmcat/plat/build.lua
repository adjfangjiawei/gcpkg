return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "plat",
    lib_name = "lws_plat",
    sources = function(_, prof)
        if prof.os == "windows" then
            return {
                "lib/event-libs/poll/poll.c",
                "lib/plat/windows/windows-fds.c",
                "lib/plat/windows/windows-file.c",
                "lib/plat/windows/windows-init.c",
                "lib/plat/windows/windows-misc.c",
                "lib/plat/windows/windows-pipe.c",
                "lib/plat/windows/windows-plugins.c",
                "lib/plat/windows/windows-service.c",
                "lib/plat/windows/windows-sockets.c",
                "win32port/win32helpers/gettimeofday.c",
            }
        end
        return {
            "lib/event-libs/poll/poll.c",
            "lib/plat/unix/unix-caps.c",
            "lib/plat/unix/unix-misc.c",
            "lib/plat/unix/unix-init.c",
            "lib/plat/unix/unix-file.c",
            "lib/plat/unix/unix-pipe.c",
            "lib/plat/unix/unix-service.c",
            "lib/plat/unix/unix-sockets.c",
            "lib/plat/unix/unix-fds.c",
        }
    end,
})
