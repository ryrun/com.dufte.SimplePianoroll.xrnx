return function(modules)
    local module = modules.host

    --some basic renoise vars for reuse
    module.app = renoise.app()

    module.tool = renoise.tool()

    function module.canEditNotes(song)
        song = song or module.song
        return song ~= nil and song.selected_track.type == renoise.Track.TRACK_TYPE_SEQUENCER
    end

    --load manifest for fetching versionnumber
    module.manifest = renoise.Document.create("RenoiseScriptingTool") {
        Version = "",
        BuildInfo = ""
    }

    module.manifest:load_from("manifest.xml")
end
