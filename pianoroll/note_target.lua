local targets = {}

function targets.forSong(song, trackIndex)
    local pattern = song.selected_pattern
    local columns = trackIndex and song.tracks[trackIndex] or song.selected_track
    return {
        sequence = trackIndex and pattern:track(trackIndex) or song.selected_pattern_track,
        columns = columns,
        numberOfLines = pattern and pattern.number_of_lines,
        maxNoteColumns = columns.max_note_columns,
        lpb = song.transport.lpb,
        tpl = song.transport.tpl,
    }
end

function targets.forPhrase(song, instrument, phrase)
    return {
        sequence = phrase,
        columns = phrase,
        numberOfLines = phrase.number_of_lines,
        maxNoteColumns = renoise.InstrumentPhrase.MAX_NUMBER_OF_NOTE_COLUMNS,
        lpb = phrase.lpb,
        tpl = song.transport.tpl,
        instrument = instrument,
        isPhrase = true,
    }
end

return targets
