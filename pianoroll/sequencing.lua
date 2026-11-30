return function(modules)
    local editor = modules.editor
    local host = modules.host
    local pattern = modules.pattern
    local preview = modules.preview
    local selection = modules.selection
    local module = modules.sequencing
    local session = modules.session
    local controls = modules.controls
    local grid = modules.grid
    local timeline = modules.timeline

    --simple arp function
    function module.quickArp(mode, len)
        local target = host.noteTarget()
        local heldNotes = {}
        local finalArp = {}
        local noteLen = len
        local arpMode = mode
        local from = nil
        local to = nil
        local lastPan = nil
        local lastVel = nil
        local lastIns = nil
        local idx
        --set undo desc
        editor.setUndoDescription("Arpeggio notes ...")
        --change special up/down arpmodes
        if mode == 3 then
            arpMode = 1
        elseif mode == 4 then
            arpMode = 2
        elseif mode == 5 then
            arpMode = 1
        end
        --sort left from bottom to top
        selection.sortNoteSelection(selection.sortFunc.sortLeftOneFirstFromLowToTop)
        for _, note in ipairs(selection.noteSelection) do
            if not from or note.line < from then
                from = note.line
            end
            if not to or note.line + note.len - 1 > to then
                to = note.line + note.len - 1
            end
        end
        --
        for i = from, to, noteLen do
            local newHeldNotes = {}
            --which notes
            for _, note in ipairs(selection.noteSelection) do
                if note.line <= i and note.line + note.len - 1 >= i then
                    table.insert(newHeldNotes, note)
                    lastIns = note.ins
                    lastVel = note.vel
                    lastPan = note.pan
                end
            end
            --check if any note in heldNotes are in newHeldNotes
            local resetArp = true
            for _, note in ipairs(heldNotes) do
                for _, nnote in ipairs(newHeldNotes) do
                    if note.idx == nnote.idx then
                        resetArp = false
                        break
                    end
                end
                if not resetArp then
                    break
                end
            end
            if resetArp then
                idx = 0
                if mode == 3 then
                    arpMode = 1
                elseif mode == 4 then
                    arpMode = 2
                end
            end
            heldNotes = newHeldNotes
            if #heldNotes == 0 then
                --add a -1 to skip this line in future
                table.insert(finalArp, -1)
            else
                --fill arp table
                if arpMode == 1 then
                    table.insert(finalArp, heldNotes[(idx % #heldNotes) + 1])
                elseif arpMode == 2 then
                    table.insert(finalArp,
                        heldNotes[((#heldNotes - idx - 1) % #heldNotes) + 1])
                elseif arpMode == 6 then
                    table.insert(finalArp, heldNotes[math.random(#heldNotes)])
                end
                --special up/down handling
                if idx % #heldNotes >= #heldNotes - 1 and (mode == 3 or mode == 4) then
                    if arpMode == 1 then
                        arpMode = 2
                    else
                        arpMode = 1
                    end
                    idx = idx + 1
                elseif idx % #heldNotes >= #heldNotes - 1 and mode == 5 then
                    idx = idx - 2
                end
                --
                idx = idx + 1
            end
        end
        --remove selected notes
        for _, note in ipairs(selection.noteSelection) do
            editor.removeNoteInPattern(host.song, note.column, note.line, note.len)
            preview.stopInstrumentNoteIfPlaying(host.song, note)
        end
        selection.noteSelection = {}
        --draw arp
        for _, note in ipairs(finalArp) do
            if note == -1 then
                --no note data here, then there is a gap
            else
                -- The final step of a phrase can be shorter than the requested arp length.
                local stepLength = target.isPhrase and math.min(noteLen, target.numberOfLines - from + 1) or noteLen
                local column = pattern.returnColumnWhenEnoughSpaceForNote(
                    host.song, from,
                    stepLength,
                    0,
                    0
                )
                if not column then
                    controls.showStatus("Not enough space for arp.")
                    return false
                end
                local note_data = {
                    line = from,
                    note = note.note,
                    vel = target.isPhrase and note.vel or lastVel,
                    end_vel = 255,
                    dly = 0,
                    end_dly = 0,
                    pan = target.isPhrase and note.pan or lastPan,
                    len = stepLength,
                    noteoff = false,
                    column = column,
                    ins = target.isPhrase and note.ins or lastIns,
                    sampleEffect = note.sampleEffect,
                    sampleEffectAmount = note.sampleEffectAmount,
                }
                note_data.noteoff = pattern.writeNote(host.song, note_data)
                --add to selection
                table.insert(selection.noteSelection, note_data)
            end
            from = from + noteLen
        end
        --refresh piano roll
        session.refreshStates.refreshPianoRollNeeded = true
        return true
    end

    --step sequencing like in other daws
    function module.stepSequencing(pos, steps)
        local context = host.phraseContext
        local patch = context and context.phrase.instrument_column_visible and context.sample or 255
        local refresh = false
        local column
        local newLen
        local notedata
        editor.setUndoDescription("Step sequencing notes ...")
        --search for notes on negative steps
        for note in pairs(timeline.notesPlaying) do
            --search for a note
            if steps < 0 and not timeline.notesPlayingLine[note] then
                for key in pairs(grid.noteData) do
                    notedata = grid.noteData[key]
                    if note == notedata.note and
                        ((notedata.line <= pos and notedata.line + notedata.len >= pos))
                    then
                        timeline.notesPlayingLine[note] = notedata.line
                        break
                    end
                end
            end
            --no note found? create one
            if not timeline.notesPlayingLine[note] and steps > 0 then
                notedata = {
                    column = 0,
                    line = pos,
                    len = context and steps or 1,
                    note = note,
                    vel = context and timeline.notesPlaying[note] or controls.currentNoteVelocity,
                    end_vel = 0,
                    pan = context and controls.currentNotePan or 0,
                    dly = 0,
                    end_dly = 0,
                    ins = context and patch or controls.currentInstrument
                }
                column = pattern.returnColumnWhenEnoughSpaceForNote(host.song, notedata.line, notedata.len, notedata.dly, notedata.end_dly)
                if column then
                    notedata.column = column
                    notedata.noteoff = pattern.writeNote(host.song, notedata)
                    timeline.notesPlayingLine[note] = notedata.line
                    refresh = true
                end
            elseif timeline.notesPlayingLine[note] then
                for key in pairs(grid.noteData) do
                    notedata = grid.noteData[key]
                    if note == notedata.note and timeline.notesPlayingLine[note] == notedata.line then
                        newLen = pos - notedata.line + steps
                        editor.removeNoteInPattern(host.song, notedata.column, notedata.line, notedata.len)
                        if newLen > 0 then
                            column = pattern.returnColumnWhenEnoughSpaceForNote(host.song, notedata.line, newLen, notedata.dly, notedata
                                .end_dly)
                            if column then
                                notedata.len = newLen
                                notedata.column = column
                            end
                            notedata.noteoff = pattern.writeNote(host.song, notedata)
                        else
                            timeline.notesPlayingLine[note] = nil
                        end
                        refresh = true
                    end
                end
            end
        end
        if refresh then
            session.refreshStates.refreshPianoRollNeeded = true
        end
        return refresh
    end
end
