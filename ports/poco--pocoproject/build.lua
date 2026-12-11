-- poco 1.14.1 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "poco--pocoproject",
    version = "1.14.1",
    license = "BSL-1.0",
    homepage = "https://pocoproject.org",
    description = "Umbrella bundle for Poco C++ Libraries (select Foundation/XML/JSON/Util/Net/Crypto/NetSSL/Zip)",
    dependencies = { "poco--pocoproject/foundation" },
}
