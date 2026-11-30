return function(modules)
    local host = modules.host
    local mouse = modules.mouse
    local preferences = modules.settings.preferences
    local module = modules.preview
    local selection = modules.selection
    local session = modules.session
    local controls = modules.controls
    local grid = modules.grid
    local timeline = modules.timeline

    --note trigger vars
    local lastTriggerNote = {}
    local heldNotes = {}

    function module.stopPreviewNotes(song)
        for _, note in pairs(heldNotes) do
            song:trigger_instrument_note_off(note.instrument, note.track, note.pitch)
        end
        for _, note in ipairs(lastTriggerNote) do
            song:trigger_instrument_note_off(note.instrument_index, note.track_index, note.note)
        end
        heldNotes = {}
        lastTriggerNote = {}
    end

    module.currentNoteVelocityPreview = 127

    --function to trigger a note on an instrument
    function module.triggerNoteOfCurrentInstrument(song, note_value, pressed, velocity, newOrChanged, instrument, special)
        if not host.canEditNotes(song) then return end
        --special trigger for selection
        if type(note_value) == "string" and note_value == "sel" then
            local triggered = {}
            for i = 1, #selection.noteSelection do
                local note = selection.noteSelection[i]
                local key = tostring(note.ins) .. ":" .. tostring(note.note)
                if not triggered[key] then
                    triggered[key] = true
                    module.triggerNoteOfCurrentInstrument(song, note.note, pressed, note.vel, true,
                        note.ins, "mousepreview")
                end
            end
            mouse.xypadpos.mousepreview = pressed
            if mouse.xypadpos.mousepreview then
                mouse.xypadpos.lastmousepreviewtime = os.clock()
            end
            return
        end
        --special handling of preview notes, on new notes or changed notes (transpose)
        if newOrChanged and (pressed == true or pressed == nil) then
            if not preferences.notePreview.value then
                return
            end
            if preferences.noNotePreviewDuringSongPlayback.value and song.transport.playing then
                return
            end
        end
        --when no instrument is set, use the current selected one
        if instrument == nil then
            if controls.currentInstrument == nil then
                controls.currentInstrument = song.selected_instrument_index - 1
            end
            instrument = controls.currentInstrument
        end
        --valid instrument?
        if not song.instruments[instrument + 1] and instrument ~= 255 then
            return
        end
        --ghost note are not possible with the new api
        if instrument == 255 then
            if grid.patternInstrument ~= nil and grid.patternInstrument ~= 255 then
                instrument = grid.patternInstrument
            else
                instrument = song.selected_instrument_index - 1
            end
        end
        --disable record mode, when enabled
        song.transport.edit_mode = false
        if not velocity then
            velocity = module.currentNoteVelocityPreview
        elseif velocity > 127 then
            velocity = 127
        end
        local track = song.selected_track_index
        local heldKey = instrument .. ":" .. track .. ":" .. note_value
        if pressed == true then
            if not (type(special) == "string" and special == "mousepreview") then
                timeline.notesPlaying[note_value] = 1
                timeline.notesPlayingLine[note_value] = nil
            end
            heldNotes[heldKey] = {instrument = instrument + 1, track = track, pitch = note_value}
            song:trigger_instrument_note_on(instrument + 1, track, note_value, velocity / 127.0)
            session.refreshStates.refreshChordDetection = true
        elseif pressed == false then
            if not (type(special) == "string" and special == "mousepreview") then
                timeline.notesPlaying[note_value] = nil
                timeline.notesPlayingLine[note_value] = nil
            end
            heldNotes[heldKey] = nil
            song:trigger_instrument_note_off(instrument + 1, track, note_value)
            session.refreshStates.refreshChordDetection = true
        else
            local polyLimit = preferences.previewPolyphony.value
            --check if the current note already playing
            for i = 1, #lastTriggerNote do
                if lastTriggerNote[i] and lastTriggerNote[i].note == note_value then
                    return
                end
            end
            --reduce preview polyphony to just the count of selected notes
            if #selection.noteSelection > 0 and preferences.limitPreviewBySelectionSize.value then
                polyLimit = math.min(#selection.noteSelection, polyLimit)
            end
            --check if previewPolyphony limit was hit
            if #lastTriggerNote > (polyLimit - 1) then
                local newLastTriggerNote = {}
                --stop playing older notes
                table.sort(lastTriggerNote, function(a, b)
                    return a.time < b.time
                end)
                --just send note off's directly
                for i = 1, #lastTriggerNote do
                    if i <= math.max(1, #lastTriggerNote - preferences.previewPolyphony.value) then
                        song:trigger_instrument_note_off(lastTriggerNote[i].instrument_index,
                            lastTriggerNote[i].track_index, lastTriggerNote[i].note)
                    else
                        table.insert(newLastTriggerNote, lastTriggerNote[i])
                    end
                end
                lastTriggerNote = newLastTriggerNote
            end
            local noteEvent = {
                time = os.clock(),
                instrument_index = instrument + 1,
                track_index = song.selected_track_index,
                note = note_value,
                volume = velocity / 127.0
            }
            song:trigger_instrument_note_on(noteEvent.instrument_index, noteEvent.track_index, noteEvent.note,
                noteEvent.volume)
            table.insert(lastTriggerNote, noteEvent)
        end
    end

    --stop if note is playing, only when song is playing and instrument is a plugin
    function module.stopInstrumentNoteIfPlaying(song, note_data)
        if song.transport.playing and
            song.transport.edit_pos.sequence == song.transport.playback_pos.sequence and
            note_data.line <= song.transport.playback_pos.line and
            note_data.line + note_data.len > song.transport.playback_pos.line
        then
            local instrument = note_data.ins
            if instrument == 255 then
                if grid.patternInstrument ~= nil and grid.patternInstrument ~= 255 then
                    instrument = grid.patternInstrument
                else
                    instrument = song.selected_instrument_index - 1
                end
            end
            local plugin = song.instruments[instrument + 1].plugin_properties
            if plugin and plugin.plugin_device then
                --send note on with velocity 0 for a note_off event
                song:trigger_instrument_note_on(
                    instrument + 1,
                    song.selected_track_index,
                    note_data.note,
                    0)
            end
        end
    end

    --start playing from specific line in pattern
    function module.playPatternFromLine(song, line)
        if line == nil then
            if song.transport.edit_pos.sequence == song.transport.loop_start.sequence
                and song.transport.loop_start.line < song.selected_pattern.number_of_lines + 1 then
                line = song.transport.loop_start.line
            else
                line = 1
            end
        end
        if line <= song.selected_pattern.number_of_lines then
            --stop all preview notes to prevent new notes not being played
            if #lastTriggerNote > 0 then
                for i = 1, #lastTriggerNote do
                    song:trigger_instrument_note_off(lastTriggerNote[i].instrument_index, lastTriggerNote[i].track_index,
                        lastTriggerNote[i].note)
                end
                table.clear(lastTriggerNote)
            end
            song.transport:start_at(line)
        end
    end

    function module.expirePreviewNotes(song, now)
        if #lastTriggerNote > 0 then
            local newLastTriggerNote = {}
            for i = 1, #lastTriggerNote do
                if lastTriggerNote[i].time < now - (preferences.triggerTime.value / 1000) then
                    song:trigger_instrument_note_off(lastTriggerNote[i].instrument_index, lastTriggerNote[i].track_index,
                        lastTriggerNote[i].note)
                else
                    table.insert(newLastTriggerNote, lastTriggerNote[i])
                end
            end
            lastTriggerNote = newLastTriggerNote
        end
    end
end
