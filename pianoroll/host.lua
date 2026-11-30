local targets = require("pianoroll.note_target")

return function(modules)
    local module = modules.host

    --some basic renoise vars for reuse
    module.app = renoise.app()

    module.tool = renoise.tool()

    function module.isPhraseMode()
        return module.phraseContext ~= nil
    end

    function module.canEditNotes(song)
        song = song or module.song
        local context = module.phraseContext
        if context then return context.valid and not context.isScript end
        return song ~= nil and song.selected_track.type == renoise.Track.TRACK_TYPE_SEQUENCER
    end

    function module.noteTarget(song)
        song = song or module.song
        local context = module.phraseContext
        if context then
            if context.valid and not context.isScript then
                return targets.forPhrase(context.song, context.instrument, context.phrase)
            end
            return nil
        end
        return targets.forSong(song)
    end

    function module.songEditingLabel()
        local song = module.song
        return string.format("Pattern %02d - %s", song.selected_pattern_index - 1, song.selected_track.name)
    end

    function module.isPinnedPhraseSelected()
        local context = module.phraseContext
        return context and context.valid and context.song.selected_instrument_index == context.instrumentIndex
            and context.song.selected_phrase_index == context.phraseIndex
    end

    --load manifest for fetching versionnumber
    module.manifest = renoise.Document.create("RenoiseScriptingTool") {
        Version = "",
        BuildInfo = ""
    }

    module.manifest:load_from("manifest.xml")
end
