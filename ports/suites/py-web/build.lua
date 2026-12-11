-- py-web-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/py-web",
    version = "1.0.0",
    license = "BSD-3-Clause",
    homepage = "https://flask.palletsprojects.com",
    description = "Python web development umbrella bundle (Flask, Starlette, Uvicorn, HTTPX, Requests, Jinja2)",
    dependencies = {  },
}
