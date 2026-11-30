return function(modules)
    local module = modules.host

    --some basic renoise vars for reuse
    module.app = renoise.app()

    module.tool = renoise.tool()

    --load manifest for fetching versionnumber
    module.manifest = renoise.Document.create("RenoiseScriptingTool") {
        Version = "",
        BuildInfo = ""
    }

    module.manifest:load_from("manifest.xml")
end
