-- chromium-gpu-cmdbuf-common -- fine-grained atomic Chromium component (//gpu/command_buffer/common:common).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gpu-cmdbuf-common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic Mailbox, SyncToken, SharedImageUsage, ring buffer",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-memory" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/command_buffer/common:common",
            header_dirs = { "gpu/command_buffer/common" },
            lib_names = { "gles2_cmd_helper" },
        })
    end,
}
