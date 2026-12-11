-- docker 29.10.2 -- umbrella meta-port.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "docker",
    version = "29.10.2",
    license = "Apache-2.0",
    homepage = "https://www.docker.com",
    description = "Docker & OCI container tooling umbrella (cli, compose, buildx, containerd, runc)",
    dependencies = { "docker/cli", "docker/compose", "docker/buildx", "docker/containerd", "docker/runc" },
}
