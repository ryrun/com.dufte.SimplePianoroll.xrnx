local targets = require("pianoroll.note_target")

return function(modules)
    local module = modules.sequencer
    local host = modules.host
    local pattern = modules.pattern
    local scale = modules.scale
    local controls = modules.controls
    local editor = modules.editor
    local selection = modules.selection
    local session = modules.session

    function module.buildNotes(settings, numberOfLines)
        local count, stepLength = #settings.steps, settings.stepLength
        local cycleLength = count * stepLength
        if count == 0 or stepLength < 1 or cycleLength > numberOfLines then
            return nil, "The sequence must fit once in the current pattern or phrase."
        end

        local basePitch = settings.rootOctave * 12
        local rangeInSemitones = settings.octaveRange * 12
        local topPitch = math.min(119, basePitch + rangeInSemitones)
        local allowed = {}
        for pitch = basePitch, topPitch do
            if scale.noteInScale(pitch, settings.scaleIndex, settings.key) then
                allowed[#allowed + 1] = pitch
            end
        end
        if #allowed == 0 then return nil, "No notes in the selected voltage range and scale." end

        local pitches = {}
        for i, position in ipairs(settings.steps) do
            local rawPitch = basePitch + position * rangeInSemitones
            local closest, distance = allowed[1], math.huge
            for _, pitch in ipairs(allowed) do
                local difference = math.abs(rawPitch - pitch)
                if difference < distance then
                    closest, distance = pitch, difference
                end
            end
            pitches[i] = closest
        end

        local lastLine = settings.loop and numberOfLines or cycleLength
        local notes = {}
        for line = 1, lastLine, stepLength do
            local index = #notes % count + 1
            notes[#notes + 1] = {
                line = line,
                note = pitches[index],
                len = math.min(stepLength, lastLine - line + 1),
                vel = 255,
                end_vel = 255,
                pan = 255,
                dly = 0,
                end_dly = 0,
            }
        end
        return notes
    end

    local function collectEdits(song, destination)
        if destination.isPhrase then
            return {{target = destination, notes = pattern.readPatternNotes(song, 0, {}, nil, destination)}}
        end
        local edits = {}
        local patternIndex = song.selected_pattern_index
        for index, track in ipairs(song.tracks) do
            if track.visible_note_columns > 0 then
                local target = index == song.selected_track_index and destination or targets.forSong(song, index)
                local notes = pattern.readPatternNotes(song, 0, {}, nil, target)
                if #notes > 0 or target == destination then
                    if target.sequence.alias_pattern_index ~= 0 then
                        return nil, "The current pattern has a linked alias on a track the sequencer would edit."
                    end
                    for otherIndex, other in ipairs(song.patterns) do
                        if otherIndex ~= patternIndex and other:track(index).alias_pattern_index == patternIndex then
                            return nil, "Another pattern uses a track the sequencer would edit as an alias."
                        end
                    end
                    edits[#edits + 1] = {target = target, notes = notes}
                end
            end
        end
        return edits
    end

    function module.generate(settings)
        if not host.canEditNotes() then return false, "No editable pattern or phrase is selected." end
        local song = host.song
        local destination = host.noteTarget(song)
        if not destination then return false, "No editable pattern or phrase is selected." end

        local notes, errorMessage = module.buildNotes(settings, destination.numberOfLines)
        if not notes then return false, errorMessage end
        local visibleColumns = destination.columns.visible_note_columns
        local hasColumn = false
        for column = 1, visibleColumns do
            if not destination.columns:column_is_muted(column) then
                hasColumn = true
                break
            end
        end
        if not hasColumn then return false, "The destination has no visible, unmuted note column." end

        -- Limit the shared allocator to columns the sequencer is allowed to edit.
        destination.maxNoteColumns = visibleColumns
        local edits, editError = collectEdits(song, destination)
        if not edits then return false, editError end
        local instrument = controls.currentInstrument
        if destination.isPhrase then
            instrument = destination.columns.instrument_column_visible and host.phraseContext.sample or 255
        elseif instrument == nil or instrument == 255 or not song.instruments[instrument + 1] then
            instrument = song.selected_instrument_index - 1
        end

        local rememberDestination
        for _, edit in ipairs(edits) do
            edit.remember, edit.rollback = pattern.journalNoteWrites(song, edit.target)
            if edit.target == destination then rememberDestination = edit.remember end
        end

        local refresh = session.refreshStates
        editor.setUndoDescription("Generate sequence")
        local previousBlock = refresh.blockLineModifier
        refresh.blockLineModifier = true
        local ok, written = pcall(function()
            for _, edit in ipairs(edits) do
                for i = #edit.notes, 1, -1 do
                    local note = edit.notes[i]
                    if not pattern.removeNoteInPattern(song, note.column, note.line, note.len, edit.remember, edit.target) then
                        return false
                    end
                end
            end
            for _, note in ipairs(notes) do
                note.column = pattern.returnColumnWhenEnoughSpaceForNote(
                    song, note.line, note.len, 0, 0, true, destination)
                if not note.column then return false end
                note.ins = instrument
                pattern.writeNote(song, note, nil, rememberDestination, destination)
            end
            return true
        end)

        if not ok or not written then
            for i = #edits, 1, -1 do edits[i].rollback() end
        end
        refresh.blockLineModifier = previousBlock
        refresh.refreshPianoRollNeeded = true
        if not ok then error(written, 0) end
        if not written then return false, "The sequence does not fit in the available note columns." end

        selection.updateNoteSelection(nil, true, true)
        return true, #notes
    end
end
