local targets = {}

function targets.forSong(song)
    return {
        sequence = song.selected_pattern_track,
        columns = song.selected_track,
        numberOfLines = song.selected_pattern and song.selected_pattern.number_of_lines,
        maxNoteColumns = song.selected_track.max_note_columns,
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
