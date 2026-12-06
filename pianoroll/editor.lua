return function(modules)
    local chordStamping = modules.chordStamping
    local module = modules.editor
    local geometry = modules.geometry
    local host = modules.host
    local patternModule = modules.pattern
    local preferences = modules.settings.preferences
    local preview = modules.preview
    local scale = modules.scale
    local selectionModule = modules.selection
    local session = modules.session
    local controls = modules.controls
    local grid = modules.grid
    local timeline = modules.timeline

    --table for clipboard function
    module.clipboard = {}

    module.pasteCursor = {}

    --set undo description
    function module.setUndoDescription(description)
        host.song:describe_undo("Simple Pianoroll: " .. description)
    end

    local function prepareNoteEdit()
        if host.isPhraseMode() then return end
        host.song.transport.edit_mode = false
        if host.song.transport.follow_player then
            session.pauseFollowPlayerWhileEditing()
        end
    end

    --jump to the note position in pattern
    function module.jumpToNoteInPattern(notedata, force)
        if host.isPhraseMode() then
            local context = host.phraseContext
            local note = notedata == "sel" and selectionModule.noteSelection[1] or notedata
            local line = type(note) == "table" and note.line or note
            if type(line) == "number" then
                context.editLine = geometry.clamp(line, 1, context.phrase.number_of_lines)
                if host.isPinnedPhraseSelected() then
                    context.song.selected_phrase_line_index = context.editLine
                end
            end
            return
        end
        if preferences.setEditPosToSelectedNote.value or force then
            --jump to the first note in selection, when needed
            if type(notedata) == "string" and notedata == "sel" then
                if #selectionModule.noteSelection > 0 then
                    selectionModule.sortNoteSelection(selectionModule.sortFunc.sortLeftOneFirst)
                    notedata = selectionModule.noteSelection[1]
                else
                    --no selection, dont do anything
                    return false
                end
            elseif type(notedata) == "number" then
                notedata = {
                    line = notedata,
                    column = 1
                }
            end
            --only when not playing or follow player
            if not host.song.transport.playing or not host.song.transport.follow_player then
                --only when the edit cursor is in the correct pattern
                local songView = geometry.songView
                local songMode = songView and songView.enabled()
                if songMode or host.song.selected_pattern_index == host.song.sequencer:pattern(host.song.transport.edit_pos.sequence) then
                    local npos = renoise.SongPos()
                    timeline.currentEditPos = geometry.clamp(notedata.line, 1, host.noteTarget().numberOfLines)
                    npos.line = timeline.currentEditPos
                    npos.sequence = songMode and host.song.selected_sequence_index or host.song.transport.edit_pos.sequence
                    host.song.transport.edit_pos = npos
                    --switch to the correct note column
                    if host.song.selected_note_column_index ~= notedata.column then
                        host.song.selected_note_column_index = geometry.clamp(notedata.column, 1, host.song.selected_track.visible_note_columns)
                    end
                end
            end
        end
        session.refreshStates.refreshChordDetection = true
    end

    --remove selected notes, resort all other notes on same line and bring them to free columns
    function module.removeSelectedNotes(cut)
        if host.isPhraseMode() then
            if #selectionModule.noteSelection == 0 then return end
            module.setUndoDescription(cut and "Cut phrase notes ..." or "Delete phrase notes ...")
            for _, note in ipairs(selectionModule.noteSelection) do
                patternModule.removeNoteInPattern(host.song, note.column, note.line, note.len)
            end
            selectionModule.updateNoteSelection(nil, true, true)
            session.refreshStates.refreshPianoRollNeeded = true
            return
        end
        local notesOnLine = {}
        local note_data
        local column
        local lines = {}
        --get all lines
        for i = 1, #selectionModule.noteSelection do
            lines[selectionModule.noteSelection[i].line] = 1
        end
        --different undo description for cut
        if cut then
            module.setUndoDescription("Cut notes ...")
        else
            module.setUndoDescription("Delete notes ...")
        end
        --save all notes on current line and remove them
        for key in pairs(grid.noteData) do
            note_data = grid.noteData[key]
            for x in pairs(lines) do
                if note_data.line == x and not selectionModule.noteInSelection(note_data) then
                    table.insert(notesOnLine, key)
                    module.removeNoteInPattern(host.song, note_data.column, note_data.line, note_data.len)
                    break
                end
            end
        end
        --sort notes by line and column
        table.sort(notesOnLine, function(a, b)
            local x = grid.noteData[a].line
            local y = grid.noteData[b].line
            if x == y then
                x = grid.noteData[a].column
                y = grid.noteData[b].column
            end
            return x < y
        end)
        --loop through selected notes
        for i = 1, #selectionModule.noteSelection do
            module.removeNoteInPattern(host.song, selectionModule.noteSelection[i].column, selectionModule.noteSelection[i].line, selectionModule.noteSelection[i].len)
            preview.stopInstrumentNoteIfPlaying(host.song, selectionModule.noteSelection[i])
        end
        selectionModule.updateNoteSelection(nil, true)
        --add other notes on this line back
        for i = 1, #notesOnLine do
            note_data = grid.noteData[notesOnLine[i]]
            column = patternModule.returnColumnWhenEnoughSpaceForNote(
                host.song, note_data.line,
                note_data.len,
                note_data.dly,
                note_data.end_dly
            )
            if column then
                note_data.column = column
            end
            note_data.noteoff = patternModule.writeNote(host.song, note_data)
            grid.noteData[notesOnLine[i]] = note_data
        end
        session.refreshStates.refreshPianoRollNeeded = true
    end

    local function copyNote(note)
        local result = {}
        for key, value in pairs(note) do result[key] = value end
        return result
    end

    local function editNotesWithRollback(edit, ...)
        local selected = selectionModule.noteSelection
        if #selected == 0 then return false end

        local order, savedNotes = {}, {}
        for index, note in ipairs(selected) do
            order[index] = note
            savedNotes[index] = copyNote(note)
        end
        local anchor = modules.mouse.xypadpos.selection_key
        local cleanupTime = module.afterEditProcessTime
        local remember, rollback = patternModule.journalNoteWrites(host.song)
        local ok, result = pcall(edit, remember, ...)
        if ok and result then return result end

        rollback()
        for index, note in ipairs(order) do
            for key, value in pairs(savedNotes[index]) do note[key] = value end
            note.noteoff = savedNotes[index].noteoff
            selected[index] = note
        end
        module.afterEditProcessTime = cleanupTime
        modules.mouse.xypadpos.selection_key = anchor
        if not ok then error(result, 0) end
        return false
    end

    local function moveNotesByMicroSteps(remember, microsteps, snapSpecialGrid, exact)
        local column
        local steps
        local len
        local delay
        local delta
        local lo, hi = math.huge, -math.huge
        local removeAll = false
        --when nothing is selected, then nothing is to do
        if #selectionModule.noteSelection == 0 or (microsteps == "reverse" and #selectionModule.noteSelection < 2) then
            return false
        end
        if microsteps == "reverse" then
            selectionModule.sortNoteSelection(selectionModule.sortFunc.sortRightOneFirst)
            for i = 1, #selectionModule.noteSelection do
                local s = geometry.getMicroStepValue(selectionModule.noteSelection[i].line, selectionModule.noteSelection[i].dly)
                local L = geometry.getMicroStepValue(
                    selectionModule.noteSelection[i].line,
                    selectionModule.noteSelection[i].dly,
                    selectionModule.noteSelection[i].len,
                    selectionModule.noteSelection[i].end_dly
                )
                if s < lo then lo = s end
                local e = s + (L or 0)
                if e > hi then hi = e end
            end
        else
            --resort note selection table, so when one note in selection cant be moved, the whole move will be ignored
            if #selectionModule.noteSelection > 1 then
                if microsteps < 0 or snapSpecialGrid then
                    --left one notes first
                    selectionModule.sortNoteSelection(selectionModule.sortFunc.sortLeftOneFirst)
                else
                    --right one notes first
                    selectionModule.sortNoteSelection(selectionModule.sortFunc.sortRightOneFirst)
                end
            end

            if not exact then
                --try to snap microsteps to a special grid
                if snapSpecialGrid then
                    microsteps = geometry.findNearestMicroStepValue(selectionModule.noteSelection[1].dly, microsteps, { 0, 0x55, 0x80, 0xaa })
                end

                --reduce microsteps when there is not enough space
                if microsteps < 0 then
                    microsteps = -math.min(math.abs(microsteps), selectionModule.noteSelection[1].dly + ((selectionModule.noteSelection[1].line - 1) * 0x100))
                elseif microsteps > 0 then
                    microsteps = math.min(microsteps, host.noteTarget().numberOfLines * 0x100 -
                        ((selectionModule.noteSelection[1].line + selectionModule.noteSelection[1].len - 1) * 0x100 +
                            selectionModule.noteSelection[1].end_dly))
                end

                --no movement necessary?
                if math.floor(microsteps) == 0 then
                    return false
                end
            end
        end
        --
        if microsteps == "reverse" then
            if lo == hi then
                return false
            end
            module.setUndoDescription("Reverse notes ...")
            --set flag to remove all notes before processing
            removeAll = true
        else
            module.setUndoDescription("Move notes ...")
        end
        --disable edit mode and following to prevent side effects
        prepareNoteEdit()
        --remove all notes before processing
        if removeAll then
            for key = 1, #selectionModule.noteSelection do
                module.removeNoteInPattern(host.song, selectionModule.noteSelection[key].column, selectionModule.noteSelection[key].line, selectionModule.noteSelection[key].len, remember)
            end
        end
        --go through selection
        for key = 1, #selectionModule.noteSelection do
            --remove note
            if not removeAll then
                module.removeNoteInPattern(host.song, selectionModule.noteSelection[key].column, selectionModule.noteSelection[key].line, selectionModule.noteSelection[key].len, remember)
            end
            if microsteps == "reverse" then
                local s = geometry.getMicroStepValue(selectionModule.noteSelection[key].line, selectionModule.noteSelection[key].dly)
                local L = geometry.getMicroStepValue(
                    selectionModule.noteSelection[key].line,
                    selectionModule.noteSelection[key].dly,
                    selectionModule.noteSelection[key].len,
                    selectionModule.noteSelection[key].end_dly
                )
                delta = (lo + hi) - (2 * s + L)
            else
                delta = microsteps
            end
            --calculate step and delay difference
            delay = delta % 0x100
            steps = math.floor((selectionModule.noteSelection[key].dly + delta) / 0x100)
            len = math.floor((selectionModule.noteSelection[key].end_dly + delta) / 0x100)
            --prepare len difference for new delay values
            len = len - steps
            --search for column
            column = patternModule.returnColumnWhenEnoughSpaceForNote(
                host.song, selectionModule.noteSelection[key].line + steps,
                selectionModule.noteSelection[key].len + len,
                (selectionModule.noteSelection[key].dly + delay) % 0x100,
                (selectionModule.noteSelection[key].end_dly + delay) % 0x100
            )
            if not column then return false end
            local note = selectionModule.noteSelection[key]
            note.step = note.step + steps
            note.line = note.line + steps
            note.len = note.len + len
            note.dly = (note.dly + delay) % 0x100
            note.end_dly = (note.end_dly + delay) % 0x100
            note.column = column
            note.noteoff = patternModule.writeNote(host.song, note, nil, remember)
        end
        module.jumpToNoteInPattern("sel")
        return delta
    end

    function module.moveSelectedNotes(steps)
        return editNotesWithRollback(moveNotesByMicroSteps, steps * 0x100, false, true) ~= false
    end

    function module.moveSelectedNotesByMicroSteps(microsteps, snapSpecialGrid)
        return editNotesWithRollback(moveNotesByMicroSteps, microsteps, snapSpecialGrid, false)
    end

    --transpose each selected notes
    function module.transposeSelectedNotes(transpose, keepscale, nopreview, foldMode)
        local lineValues = host.noteTarget().sequence.lines
        local destinations
        if foldMode or (keepscale and type(transpose) == "number") then
            destinations = {}
            for _, note in ipairs(selectionModule.noteSelection) do
                local pitch
                if foldMode == "rows" then
                    pitch = geometry.shiftFoldedPitch(note.note, transpose)
                elseif foldMode then
                    pitch = geometry.foldedTransposeTarget(note.note, transpose, keepscale and scale.noteInScale)
                elseif transpose == 0 then
                    pitch = scale.fitNoteToScale(note.note, 1)
                else
                    local direction = transpose > 0 and 1 or -1
                    pitch = scale.findNoteInScale(note.note + transpose, direction)
                end
                if pitch == nil then return false end
                destinations[note] = pitch
            end
        end
        local ret = true
        local lo, hi = math.huge, -math.huge
        --resort note selection table or check for highest and lowest note
        if transpose == "flip" then
            for i = 1, #selectionModule.noteSelection do
                local n = selectionModule.noteSelection[i].note
                if n < lo then lo = n end
                if n > hi then hi = n end
            end
        elseif type(transpose) == "number" or transpose == "invup" or transpose == "invdown" then
            if transpose == "invdown" or (type(transpose) == "number" and transpose > 0) then
                --higher one notes first
                selectionModule.sortNoteSelection(function(a, b)
                    return a.note > b.note
                end)
            else
                --lower one notes first
                selectionModule.sortNoteSelection(function(a, b)
                    return a.note < b.note
                end)
            end
        end
        --
        if transpose == "flip" then
            if lo == hi then
                return false
            end
            module.setUndoDescription("Pitch flip notes ...")
        elseif transpose == "invup" or transpose == "invdown" then
            module.setUndoDescription("Apply chord inversion ...")
        else
            module.setUndoDescription("Transpose notes ...")
        end
        --disable edit mode and following to prevent side effects
        prepareNoteEdit()
        --go through selection
        for key = 1, #selectionModule.noteSelection do
            local transposeVal = transpose
            --transpose
            local note_column = lineValues[selectionModule.noteSelection[key].line]:note_column(selectionModule.noteSelection[key].column)
            --flip jut flip the note
            if destinations then
                transposeVal = destinations[selectionModule.noteSelection[key]]
            elseif transpose == "invup" then
                transposeVal = selectionModule.noteSelection[key].note + 12
            elseif transpose == "invdown" then
                transposeVal = selectionModule.noteSelection[key].note - 12
            elseif transpose == "flip" then
                transposeVal = hi - selectionModule.noteSelection[key].note + lo
            else
                transposeVal = selectionModule.noteSelection[key].note + transposeVal
            end
            --outside the not range skip the whole tansposing
            if transposeVal < 0 then
                ret = false
                break
            elseif transposeVal >= 120 then
                ret = false
                break
            end
            --check if target note value is not used in selection
            if transpose == "invup" or transpose == "invdown" then
                for key2 = 1, #selectionModule.noteSelection do
                    if selectionModule.noteSelection[key2].note == transposeVal
                        and selectionModule.noteSelection[key].line <= selectionModule.noteSelection[key2].line + selectionModule.noteSelection[key2].len - 1
                        and selectionModule.noteSelection[key2].line <= selectionModule.noteSelection[key].line + selectionModule.noteSelection[key].len - 1
                    then
                        --skip tranpose
                        goto continue
                    end
                end
            end
            --default transpose note
            selectionModule.noteSelection[key].note = transposeVal
            if selectionModule.noteSelection[key].note < 0 then
                selectionModule.noteSelection[key].note = 0
            elseif selectionModule.noteSelection[key].note >= 120 then
                selectionModule.noteSelection[key].note = 119
            end
            note_column.note_value = selectionModule.noteSelection[key].note
            --transpose only one note in chord inversion mode
            if transpose == "invup" or transpose == "invdown" then
                break
            end
            ::continue::
        end
        --trigger notes after transpose
        if nopreview == nil or nopreview == false then
            for key = 1, #selectionModule.noteSelection do
                preview.triggerNoteOfCurrentInstrument(host.song, selectionModule.noteSelection[key].note, nil, nil, true, selectionModule.noteSelection[key].ins)
            end
        end
        module.jumpToNoteInPattern("sel")
        return ret
    end

    -- Bulk tools can remove source notes before they know whether every replacement fits.
    function module.editPhraseWithRollback(edit)
        local target = host.noteTarget()
        local noteColumns = {}
        local properties = {
            "note_value", "instrument_value", "volume_string", "panning_string", "delay_string",
            "effect_number_value", "effect_amount_value",
        }
        local visibleColumns = target.columns.visible_note_columns
        for line = 1, target.numberOfLines do
            local row = target.sequence:line(line)
            for column = 1, target.maxNoteColumns do
                local cell = row:note_column(column)
                if not cell.is_empty then
                    local values = {}
                    for index, property in ipairs(properties) do values[index] = cell[property] end
                    noteColumns[(line - 1) * target.maxNoteColumns + column] = values
                end
            end
        end
        local selected = {}
        for index, note in ipairs(selectionModule.noteSelection) do selected[index] = copyNote(note) end

        local ok, result = pcall(edit)
        if ok and result then return result end
        for line = 1, target.numberOfLines do
            local row = target.sequence:line(line)
            for column = 1, target.maxNoteColumns do
                local cell = row:note_column(column)
                local values = noteColumns[(line - 1) * target.maxNoteColumns + column]
                if values then
                    for index, property in ipairs(properties) do
                        if cell[property] ~= values[index] then cell[property] = values[index] end
                    end
                elseif not cell.is_empty then
                    cell:clear()
                end
            end
        end
        target.columns.visible_note_columns = visibleColumns
        selectionModule.noteSelection = selected
        session.refreshStates.refreshPianoRollNeeded = true
        if not ok then error(result, 0) end
        return result
    end

    function module.copyNoteSelectionToClipboard()
        module.clipboard = {}
        module.clipboardIsPhrase = host.isPhraseMode()
        for index, note in ipairs(selectionModule.noteSelection) do
            module.clipboard[index] = copyNote(note)
        end
    end

    --paste notes from clipboard
    function module.pasteNotesFromClipboard(overwriteInstrument)
        local target = host.noteTarget()
        local lineOffset, noteOffset = 0, 0
        if #module.pasteCursor > 0 then
            table.sort(module.clipboard, function(a, b)
                if a.line == b.line then return a.note < b.note end
                return a.line < b.line
            end)
            lineOffset = module.pasteCursor[1] - module.clipboard[1].line
            if module.pasteCursor[2] then
                noteOffset = module.pasteCursor[2] - module.clipboard[1].note
            end
        end
        prepareNoteEdit()
        module.setUndoDescription("Paste notes from clipboard ...")
        selectionModule.updateNoteSelection(nil, true)
        table.sort(module.clipboard, selectionModule.sortFunc.sortFirstColumnFirst)

        for _, source in ipairs(module.clipboard) do
            local note = copyNote(source)
            note.line = note.line + lineOffset
            note.step = note.line - geometry.stepOffset
            note.note = geometry.clamp(note.note + noteOffset, 0, 119)
            if overwriteInstrument ~= nil then
                note.ins = overwriteInstrument
            elseif (target.isPhrase == true) ~= (module.clipboardIsPhrase == true) then
                note.ins = 255
            end
            note.column = patternModule.returnColumnWhenEnoughSpaceForNote(
                host.song, note.line, note.len, note.dly, note.end_dly
            )
            if not note.column then
                controls.showStatus("Not enough space to paste notes here.")
                session.refreshStates.refreshPianoRollNeeded = true
                return false
            end
            note.noteoff = patternModule.writeNote(host.song, note)
            table.insert(selectionModule.noteSelection, note)
        end
        selectionModule.sortNoteSelection(function(a, b)
            return a.line > b.line
        end)
        local last = selectionModule.noteSelection[1]
        module.pasteCursor = {last.line + last.len, module.pasteCursor[2]}
        session.refreshStates.refreshPianoRollNeeded = true
        return true
    end

    --scale note selection
    function module.scaleNoteSelection(times)
        module.setUndoDescription("Scale note selection ...")
        --get offset
        selectionModule.sortNoteSelection(selectionModule.sortFunc.sortLeftOneFirst)
        local first_line = selectionModule.noteSelection[1].line
        --change note order depends of scaling or shrinking
        if times > 1 then
            selectionModule.sortNoteSelection(selectionModule.sortFunc.sortRightOneFirst)
        end
        --go through selection
        for key = 1, #selectionModule.noteSelection do
            module.removeNoteInPattern(host.song, selectionModule.noteSelection[key].column, selectionModule.noteSelection[key].line, selectionModule.noteSelection[key].len)
            --change len and position
            local len = math.max(math.floor(selectionModule.noteSelection[key].len * times), 1)
            local line = math.floor((selectionModule.noteSelection[key].line - first_line) * times) + first_line
            local column = patternModule.returnColumnWhenEnoughSpaceForNote(host.song, line, len, selectionModule.noteSelection[key].dly, selectionModule.noteSelection[key].end_dly)
            if column then
                if selectionModule.noteSelection[key].len == 1 and len > 1 then
                    if patternModule.toRenoiseHex(selectionModule.noteSelection[key].vel):sub(1, 1) == "C" then
                        selectionModule.noteSelection[key].end_vel = selectionModule.noteSelection[key].vel
                        selectionModule.noteSelection[key].vel = 255
                    end
                elseif selectionModule.noteSelection[key].len > 1 and len == 1 then
                    if patternModule.toRenoiseHex(selectionModule.noteSelection[key].vel):sub(1, 1) == "Q" then
                        selectionModule.noteSelection[key].end_vel = selectionModule.noteSelection[key].vel
                    end
                end
                selectionModule.noteSelection[key].column = column
                selectionModule.noteSelection[key].line = line
                selectionModule.noteSelection[key].len = len
            end
            selectionModule.noteSelection[key].noteoff = patternModule.writeNote(host.song, selectionModule.noteSelection[key])
            if not column then
                controls.showStatus("Not enough space to scale selection.")
                return false
            end
        end
        session.refreshStates.refreshPianoRollNeeded = true
        return true
    end

    --glue selected notes
    function module.glueSelectedNotes()
        -- helper: check if two notes can be glued
        local function canGlue(a, b)
            -- notes must be immediately adjacent in lines and have no transition delays
            -- and must share same pitch, instrument and pan to avoid ambiguous merges
            return (a.line + a.len) == b.line
                and (a.note == b.note)
                and (a.ins == b.ins)
                and (a.pan == b.pan)
        end

        if not selectionModule.noteSelection or #selectionModule.noteSelection == 0 then
            controls.showStatus("Nothing selected to glue.")
            return false
        end

        module.setUndoDescription("Glue notes ...")

        -- ensure processing order is left-to-right
        selectionModule.sortNoteSelection(selectionModule.sortFunc.sortNoteLeftOneFirst)

        local newSelection = {}
        local used = {} -- marks indices already merged into a glued note

        local i = 1
        while i <= #selectionModule.noteSelection do
            if used[i] then
                i = i + 1
            else
                local base = selectionModule.noteSelection[i]
                local glued_len = base.len
                local last_idx = i

                -- attempt to extend 'base' forward while next notes can glue
                local j = i + 1
                while j <= #selectionModule.noteSelection do
                    local nextn = selectionModule.noteSelection[j]
                    if not used[j] and canGlue(selectionModule.noteSelection[last_idx], nextn) then
                        -- extend: keep start params from the first, and carry end params from the latest
                        glued_len = glued_len + nextn.len
                        last_idx = j
                        used[j] = true
                        j = j + 1
                    else
                        -- stop chain when next can't glue
                        break
                    end
                end

                if last_idx ~= i then
                    -- We found a chain i..last_idx worth gluing
                    for r = last_idx, i, -1 do
                        module.removeNoteInPattern(
                            host.song, selectionModule.noteSelection[r].column,
                            selectionModule.noteSelection[r].line,
                            selectionModule.noteSelection[r].len
                        )
                    end

                    -- build final note data:
                    local first         = base
                    local last          = selectionModule.noteSelection[last_idx]

                    -- find a valid column for the glued note (prefer free space)
                    local target_column = patternModule.returnColumnWhenEnoughSpaceForNote(
                        host.song, first.line,
                        glued_len,
                        first.dly,
                        last.end_dly
                    )
                    if not target_column then
                        controls.showStatus("Not enough space to glue notes here.")
                        return false
                    end

                    local glued = {
                        -- carry over identity & start params from first note
                        line    = first.line,
                        note    = first.note,
                        vel     = first.vel,
                        dly     = first.dly,
                        pan     = first.pan,
                        ins     = first.ins,
                        column  = target_column,
                        sampleEffect = first.sampleEffect,
                        sampleEffectAmount = first.sampleEffectAmount,
                        end_vel = first.end_vel,
                        -- carry over end params from last note
                        end_dly = last.end_dly,
                        len     = glued_len,
                    }

                    -- add glued note
                    glued.noteoff = patternModule.writeNote(host.song, glued)

                    table.insert(newSelection, glued)
                    used[i] = true
                    -- advance i to first index after the glued chain
                    i = last_idx + 1
                else
                    -- nothing to glue for this note, keep it
                    table.insert(newSelection, base)
                    used[i] = true
                    i = i + 1
                end
            end
        end

        selectionModule.noteSelection = newSelection
        session.refreshStates.refreshPianoRollNeeded = true
        return true
    end

    --chop selected notes
    function module.chopSelectedNotes()
        local newSelection = {}
        module.setUndoDescription("Chop notes ...")
        --first notes first
        selectionModule.sortNoteSelection(selectionModule.sortFunc.sortLeftOneFirst)
        --go through selection
        for key = 1, #selectionModule.noteSelection do
            if selectionModule.noteSelection[key].len > 1 then
                --remove old note
                module.removeNoteInPattern(host.song, selectionModule.noteSelection[key].column, selectionModule.noteSelection[key].line, selectionModule.noteSelection[key].len)
                --create two new notes (chop chop)
                for _, v in pairs({
                    {
                        line = selectionModule.noteSelection[key].line,
                        len = math.floor(selectionModule.noteSelection[key].len / 2),
                    },
                    {
                        line = selectionModule.noteSelection[key].line + math.floor(selectionModule.noteSelection[key].len / 2),
                        len = selectionModule.noteSelection[key].len - math.floor(selectionModule.noteSelection[key].len / 2),
                    },
                }) do
                    --search for valid column
                    local column = patternModule.returnColumnWhenEnoughSpaceForNote(host.song, v.line, v.len, selectionModule.noteSelection[key].dly,
                        selectionModule.noteSelection[key].end_dly)
                    if not column then
                        controls.showStatus("Not enough space to chop notes here.")
                        return false
                    end
                    local note_data = {
                        line = v.line,
                        note = selectionModule.noteSelection[key].note,
                        vel = selectionModule.noteSelection[key].vel,
                        end_vel = selectionModule.noteSelection[key].end_vel,
                        dly = selectionModule.noteSelection[key].dly,
                        end_dly = selectionModule.noteSelection[key].end_dly,
                        pan = selectionModule.noteSelection[key].pan,
                        len = v.len,
                        noteoff = selectionModule.noteSelection[key].noteoff,
                        column = column,
                        ins = selectionModule.noteSelection[key].ins
                    }
                    if v.line == selectionModule.noteSelection[key].line then
                        note_data.sampleEffect = selectionModule.noteSelection[key].sampleEffect
                        note_data.sampleEffectAmount = selectionModule.noteSelection[key].sampleEffectAmount
                    end
                    note_data.noteoff = patternModule.writeNote(host.song, note_data)
                    table.insert(newSelection, note_data)
                end
            else
                table.insert(newSelection, selectionModule.noteSelection[key])
            end
        end
        selectionModule.noteSelection = newSelection
        session.refreshStates.refreshPianoRollNeeded = true
        return true
    end

    --duplicate content
    local function duplicateSelectedNotes(remember, noOffset)
        local offset
        local column
        --first notes first
        selectionModule.sortNoteSelection(selectionModule.sortFunc.sortLeftOneFirst)
        offset = selectionModule.noteSelection[1].line
        --last notes first
        selectionModule.sortNoteSelection(selectionModule.sortFunc.sortRightOneFirst)
        --get offset
        offset = (selectionModule.noteSelection[1].line + selectionModule.noteSelection[1].len) - offset
        --disable edit mode and following to prevent side effects
        prepareNoteEdit()
        --
        --remove offset to duplicate on same pos
        if noOffset then
            offset = 0
            module.setUndoDescription("Duplicate notes ...")
        else
            module.setUndoDescription("Duplicate notes to right ...")
        end
        --resort so column order stays
        selectionModule.sortNoteSelection(selectionModule.sortFunc.sortFirstColumnFirst)
        --go through selection
        for key = 1, #selectionModule.noteSelection do
            --search for valid column
            column = patternModule.returnColumnWhenEnoughSpaceForNote(
                host.song, selectionModule.noteSelection[key].line + offset,
                selectionModule.noteSelection[key].len,
                selectionModule.noteSelection[key].dly,
                selectionModule.noteSelection[key].end_dly
            )
            if column then
                selectionModule.noteSelection[key].column = column
                selectionModule.noteSelection[key].line = selectionModule.noteSelection[key].line + offset
                selectionModule.noteSelection[key].step = selectionModule.noteSelection[key].step + offset
            else
                controls.showStatus("Not enough space to duplicate notes here.")
                return false
            end
            selectionModule.noteSelection[key].noteoff = patternModule.writeNote(host.song, selectionModule.noteSelection[key], nil, remember)
        end
        session.refreshStates.refreshPianoRollNeeded = true
        return true
    end

    function module.duplicateSelectedNotes(noOffset)
        return editNotesWithRollback(duplicateSelectedNotes, noOffset)
    end

    --change note length by micro steps
    local function resizeSelectedNoteStarts(remember, microsteps)
        local target = host.noteTarget()
        local candidates = {}
        for _, note in ipairs(selectionModule.noteSelection) do
            local start = (note.line - 1) * 0x100 + note.dly + microsteps
            local line, delay = math.floor(start / 0x100) + 1, start % 0x100
            local len = note.line + note.len - line
            if line < 1 or len < 1 or note.line + note.len > target.numberOfLines + 1 then return false end

            -- A Cut on the note-on moves the audible end along with the start.
            -- Qxx can also override the new start delay while it is in effect.
            local columns = target.columns
            local function preventsResize(value)
                if value >= 0xc0 and value <= 0xcf then return true end
                if delay == note.dly or value <= 0x1a0 or value > 0x1af then return false end
                local ticks = value - 0x1a0
                return ticks < target.tpl and math.min(delay, note.dly) < ticks * 0x100 / target.tpl
            end
            if (columns.volume_column_visible and preventsResize(note.vel))
                or (columns.panning_column_visible and preventsResize(note.pan)) then return false end
            if len ~= note.len and (len == 1 or note.len == 1) and note.end_vel ~= 255 then return false end
            candidates[note] = {line = line, len = len, delay = delay}
        end

        prepareNoteEdit()
        module.setUndoDescription("Resize note starts ...")
        selectionModule.sortNoteSelection(selectionModule.sortFunc.sortLeftOneFirst)
        for index = #selectionModule.noteSelection, 1, -1 do
            local note = selectionModule.noteSelection[index]
            module.removeNoteInPattern(host.song, note.column, note.line, note.len, remember)
        end
        for _, note in ipairs(selectionModule.noteSelection) do
            local candidate = candidates[note]
            local column = patternModule.returnColumnWhenEnoughSpaceForNote(
                host.song, candidate.line, candidate.len, candidate.delay, note.end_dly, true)
            if not column then return false end
            note.line, note.len, note.dly, note.column = candidate.line, candidate.len, candidate.delay, column
            note.step = note.line - geometry.stepOffset
            note.noteoff = patternModule.writeNote(host.song, note, nil, remember)
            if note.end_dly > 0 and not note.noteoff then return false end
        end
        if #selectionModule.noteSelection == 1 and preferences.setVelPanDlyLenFromLastNote.value then
            controls.currentNoteLength = selectionModule.noteSelection[1].len
            session.refreshStates.refreshControls = true
        end
        return true
    end

    function module.resizeSelectedNoteStarts(microsteps)
        if microsteps == 0 then return false end
        return editNotesWithRollback(resizeSelectedNoteStarts, microsteps)
    end

    local function isFreeResizeCell(cell)
        if cell.is_empty then return true end
        -- Empty volume/pan and zero delay may also be written as explicit hex defaults.
        return cell.note_value == 121 and cell.instrument_value == 255
            and (cell.volume_string == ".." or cell.volume_string == "FF")
            and (cell.panning_string == ".." or cell.panning_string == "FF")
            and (cell.delay_string == ".." or cell.delay_string == "00")
            and cell.effect_number_value == 0 and cell.effect_amount_value == 0
    end

    local function precedingNoteLine(lines, line, column)
        for row = line - 1, 1, -1 do
            local pitch = lines[row]:note_column(column).note_value
            if pitch == 120 then return end
            if pitch < 120 then return row end
        end
    end

    local function findAdjacentResizeColumn(target, occupied, first, last)
        local columns = target.columns
        local maxColumns = preferences.addNoteColumnsIfNeeded.value and target.maxNoteColumns or columns.visible_note_columns
        for column = 1, maxColumns do
            if not occupied[column] and not columns:column_is_muted(column) then
                local free = true
                for row = first, last do
                    if not isFreeResizeCell(target.sequence.lines[row]:note_column(column)) then
                        free = false
                        break
                    end
                end
                if free and not precedingNoteLine(target.sequence.lines, first, column) then return column end
            end
        end
    end

    local function relocateAdjacentNoteEnd(remember, target, start)
        local right = start.note
        local last = right.line + right.len
        local lines = target.sequence.lines
        local from, to = right.column, start.column
        for row = right.line + 1, last - 1 do
            local source = lines[row]:note_column(from)
            if not source.is_empty then
                local destination = lines[row]:note_column(to)
                remember(row, from, source)
                remember(row, to, destination)
                patternModule.writeNoteColumn(destination, patternModule.readNoteColumn(source))
                source:clear()
            end
        end
        if right.noteoff then
            local source = lines[last]:note_column(from)
            remember(last, from, source)
            source.note_value, source.delay_string = 121, ".."
        end
        local off = lines[last]:note_column(to)
        remember(last, to, off)
        off.note_value, off.delay_string = 120, patternModule.toRenoiseHex(right.end_dly)
    end

    local function writeAdjacentBoundary(remember, target, ends, starts, boundary)
        local line = math.floor(boundary / 256) + 1
        local delay = boundary % 256
        local lines, delayVisible = target.sequence.lines, target.columns.delay_column_visible
        local endingInColumn, startingInColumn, occupied = {}, {}, {}
        for _, note in ipairs(ends) do
            local length = line - note.line
            if length < 1 or (length == 1 and note.len > 1 and note.end_vel ~= 255) then return false end
            endingInColumn[note.column] = note
            occupied[note.column] = true
        end
        for _, note in ipairs(starts) do occupied[note.column] = true end

        local movedStarts = {}
        for i, right in ipairs(starts) do
            local last = right.line + right.len
            local length = last - line
            if length < 1 or (length == 1 and right.len > 1 and right.end_vel ~= 255) then return false end
            local start = {note = right, length = length, column = right.column}
            movedStarts[i] = start
            local ending = endingInColumn[right.column]
            local priorLine = precedingNoteLine(lines, right.line, right.column)
            local keepOff = priorLine and (not ending or priorLine ~= ending.line)
            start.keepOff = keepOff
            -- A delayed Note-Off and Note-On on the same line need separate columns.
            -- An earlier start also needs its own column if the old start stopped another note.
            if (ending and delay ~= 0) or (keepOff and line <= right.line) then
                if (not target.isPhrase or target.columns.instrument_column_visible)
                    and (right.ins == 255 or not priorLine
                        or lines[priorLine]:note_column(right.column).instrument_value ~= right.ins) then return false end
                if last > target.numberOfLines then return false end
                for row = right.line + 1, line do
                    if not isFreeResizeCell(lines[row]:note_column(right.column)) then return false end
                end
                local first = math.min(line, right.line + 1)
                local free = findAdjacentResizeColumn(target, occupied, first, last)
                if not free then return false end
                start.column, occupied[free] = free, true
            end
            startingInColumn[start.column] = true
        end

        prepareNoteEdit()
        module.setUndoDescription("Resize adjacent notes ...")
        for _, start in ipairs(movedStarts) do
            local right = start.note
            local head = lines[right.line]:note_column(right.column)
            start.head = patternModule.readNoteColumn(head)
            local oldDelay = head.delay_string
            remember(right.line, right.column, head)
            head:clear()
            if start.keepOff then head.note_value, head.delay_string = 120, oldDelay end
        end
        for _, left in ipairs(ends) do
            if left.noteoff then
                local oldEnd = left.line + left.len
                local off = lines[oldEnd]:note_column(left.column)
                if off.note_value ~= 120 then return false end
                remember(oldEnd, left.column, off)
                off.note_value, off.delay_string = 121, ".."
            end
            if left.len > 1 and left.end_vel ~= 255 then
                local last = left.line + left.len - 1
                local tail = lines[last]:note_column(left.column)
                if tail.volume_string ~= ".." and patternModule.fromRenoiseHex(tail.volume_string) == left.end_vel then
                    remember(last, left.column, tail)
                    tail.volume_string = ".."
                end
            end
        end

        for _, start in ipairs(movedStarts) do
            local right = start.note
            local destination = lines[line]:note_column(start.column)
            -- A Note-On can replace a Note-Off at the same time and still end the previous note.
            local replaceOff = destination.note_value == 120 and not endingInColumn[start.column]
                and (not delayVisible or (patternModule.fromRenoiseHex(destination.delay_string) or 0) == delay)
            if replaceOff then
                remember(line, start.column, destination)
                destination.note_value, destination.delay_string = 121, ".."
            end
            if not isFreeResizeCell(destination) then return false end
            if start.column == right.column then
                for row = line + 1, right.line - 1 do
                    if lines[row]:note_column(right.column).note_value ~= 121 then return false end
                end
            end
        end
        for _, left in ipairs(ends) do
            for row = left.line + left.len, line - 1 do
                if lines[row]:note_column(left.column).note_value ~= 121 then return false end
            end
            if not startingInColumn[left.column] and not isFreeResizeCell(lines[line]:note_column(left.column)) then
                return false
            end
            if line - left.line > 1 and left.end_vel ~= 255
                and (patternModule.fromRenoiseHex(lines[line - 1]:note_column(left.column).volume_string) or 255) ~= 255 then
                return false
            end
        end

        for _, start in ipairs(movedStarts) do
            local right = start.note
            if start.column ~= right.column then relocateAdjacentNoteEnd(remember, target, start) end
            local head = lines[line]:note_column(start.column)
            remember(line, start.column, head)
            patternModule.writeNoteColumn(head, start.head)
            if delayVisible then head.delay_string = patternModule.toRenoiseHex(delay) end
            if start.column > target.columns.visible_note_columns then
                target.columns.visible_note_columns = start.column
            end
        end
        for _, left in ipairs(ends) do
            if not startingInColumn[left.column] then
                local off = lines[line]:note_column(left.column)
                remember(line, left.column, off)
                off.note_value = 120
                off.delay_string = patternModule.toRenoiseHex(delayVisible and delay or left.end_dly)
            end
            if line - left.line > 1 and left.end_vel ~= 255 then
                local tail = lines[line - 1]:note_column(left.column)
                remember(line - 1, left.column, tail)
                tail.volume_string = patternModule.toRenoiseHex(left.end_vel)
            end
        end
        for _, left in ipairs(ends) do
            left.len, left.noteoff = line - left.line, not startingInColumn[left.column]
            if delayVisible then left.end_dly = delay end
        end
        for _, start in ipairs(movedStarts) do
            local right = start.note
            if start.column ~= right.column then right.column, right.noteoff = start.column, true end
            right.line, right.step = line, line - geometry.stepOffset
            right.len = start.length
            if delayVisible then right.dly = delay end
        end
        return true
    end

    function module.resizeAdjacentNotes(ends, starts, boundary)
        local target = host.noteTarget()
        local remember, rollback = patternModule.journalNoteWrites(host.song)
        local ok, result = pcall(writeAdjacentBoundary, remember, target, ends, starts, boundary)
        if ok and result then return true end
        rollback()
        if not ok then error(result, 0) end
        return false
    end

    function module.changeSizeSelectedNotesByMicroSteps(microsteps)
        local column
        local state = true
        local len
        local delay
        local lpB = host.noteTarget().lpb * 4.0
        local pattern_length = host.noteTarget().numberOfLines
        --no scaling necessary?
        if type(microsteps) == "number" and math.floor(microsteps) == 0 then
            return false
        end
        --first notes first
        selectionModule.sortNoteSelection(selectionModule.sortFunc.sortLeftOneFirst)
        --disable edit mode and following to prevent side effects
        prepareNoteEdit()
        --
        if microsteps == "legato" then
            module.setUndoDescription("Make notes legato ...")
        else
            module.setUndoDescription("Change note lengths ...")
        end
        --go through selection
        for key = 1, #selectionModule.noteSelection do
            --calculate step and delay difference
            if microsteps == "legato" then
                --find next note
                for next = 1, #selectionModule.noteSelection do
                    if selectionModule.noteSelection[key].line < selectionModule.noteSelection[next].line then
                        delay = (selectionModule.noteSelection[next].dly + selectionModule.noteSelection[key].end_dly) % 0x100
                        len = (selectionModule.noteSelection[next].line - selectionModule.noteSelection[key].line) - selectionModule.noteSelection[key].len
                        goto process
                    end
                end
                --no next note, scale it to the end of bar
                delay = 0
                len = math.ceil((selectionModule.noteSelection[key].line + selectionModule.noteSelection[key].len - 1) / lpB) * lpB
                --prevent it goes above pattern length
                len = math.min(len, pattern_length)
                --calculate new len
                len = len - selectionModule.noteSelection[key].line - selectionModule.noteSelection[key].len + 1
            else
                delay = (selectionModule.noteSelection[key].end_dly + microsteps) % 0x100
                len = math.floor((selectionModule.noteSelection[key].end_dly + microsteps) / 0x100)
            end
            ::process::
            --remove note
            module.removeNoteInPattern(host.song, selectionModule.noteSelection[key].column, selectionModule.noteSelection[key].line, selectionModule.noteSelection[key].len)
            --prepare len difference for new delay values
            if selectionModule.noteSelection[key].len + len < 1 then
                len = 0
                delay = 0
            end
            --search for column
            column = patternModule.returnColumnWhenEnoughSpaceForNote(
                host.song, selectionModule.noteSelection[key].line,
                selectionModule.noteSelection[key].len + len,
                selectionModule.noteSelection[key].dly,
                delay
            )
            if column then
                if selectionModule.noteSelection[key].len == 1 and selectionModule.noteSelection[key].len + len > 1 then
                    if patternModule.toRenoiseHex(selectionModule.noteSelection[key].vel):sub(1, 1) == "C" then
                        selectionModule.noteSelection[key].end_vel = selectionModule.noteSelection[key].vel
                        selectionModule.noteSelection[key].vel = 255
                    end
                elseif selectionModule.noteSelection[key].len > 1 and len == 1 then
                    if patternModule.toRenoiseHex(selectionModule.noteSelection[key].vel):sub(1, 1) == "Q" then
                        selectionModule.noteSelection[key].end_vel = selectionModule.noteSelection[key].vel
                    end
                end
                selectionModule.noteSelection[key].step = selectionModule.noteSelection[key].step
                selectionModule.noteSelection[key].line = selectionModule.noteSelection[key].line
                selectionModule.noteSelection[key].len = selectionModule.noteSelection[key].len + len
                selectionModule.noteSelection[key].dly = selectionModule.noteSelection[key].dly
                selectionModule.noteSelection[key].end_dly = delay
                selectionModule.noteSelection[key].column = column
            end
            selectionModule.noteSelection[key].noteoff = patternModule.writeNote(host.song, selectionModule.noteSelection[key])
            if not column then
                state = false
                break
            end
            ::continue::
        end
        if #selectionModule.noteSelection == 1 and preferences.setVelPanDlyLenFromLastNote.value then
            controls.currentNoteLength = selectionModule.noteSelection[1].len
            session.refreshStates.refreshControls = true
        end
        return state
    end

    --change note size
    function module.changeSizeSelectedNotes(len, add)
        local ret = true
        local column
        local newLen = len
        --first notes first
        selectionModule.sortNoteSelection(selectionModule.sortFunc.sortLeftOneFirst)
        --disable edit mode and following to prevent side effects
        prepareNoteEdit()
        --
        module.setUndoDescription("Change note lengths ...")
        --go through selection
        for key = 1, #selectionModule.noteSelection do
            --remove note
            module.removeNoteInPattern(host.song, selectionModule.noteSelection[key].column, selectionModule.noteSelection[key].line, selectionModule.noteSelection[key].len)
            --add mode
            if add then
                newLen = math.max(selectionModule.noteSelection[key].len + len, 1)
            end
            --search for valid column
            column = patternModule.returnColumnWhenEnoughSpaceForNote(host.song, selectionModule.noteSelection[key].line, newLen, selectionModule.noteSelection[key].dly,
                selectionModule.noteSelection[key].end_dly)
            if column then
                if selectionModule.noteSelection[key].len == 1 and newLen > 1 then
                    if patternModule.toRenoiseHex(selectionModule.noteSelection[key].vel):sub(1, 1) == "C" then
                        selectionModule.noteSelection[key].end_vel = selectionModule.noteSelection[key].vel
                        selectionModule.noteSelection[key].vel = 255
                    end
                elseif selectionModule.noteSelection[key].len > 1 and len == 1 then
                    if patternModule.toRenoiseHex(selectionModule.noteSelection[key].vel):sub(1, 1) == "Q" then
                        selectionModule.noteSelection[key].end_vel = selectionModule.noteSelection[key].vel
                    end
                end
                selectionModule.noteSelection[key].len = newLen
                selectionModule.noteSelection[key].column = column
            else
                ret = false
            end
            selectionModule.noteSelection[key].noteoff = patternModule.writeNote(host.song, selectionModule.noteSelection[key])
        end
        --set current scale length as new current length
        if #selectionModule.noteSelection == 1 and preferences.setVelPanDlyLenFromLastNote.value then
            controls.currentNoteLength = newLen
            session.refreshStates.refreshControls = true
        end
        return ret
    end

    --change note properties
    function module.changePropertiesOfSelectedNotes(vel, end_vel, dly, end_dly, pan, ins, pitch, special)
        local lineValues = host.noteTarget().sequence.lines
        local temp
        --randomize seed for humanizing
        math.randomseed(os.clock() * 100000000000)
        --describe for undo
        if tostring(vel) == "mute" then
            module.setUndoDescription("Mute selected notes ...")
        elseif tostring(vel) == "unmute" then
            module.setUndoDescription("Unmute selected notes ...")
        elseif tostring(special) == "matchingnotes" then
            module.setUndoDescription("Matching selected notes ...")
        elseif tostring(special) == "ghost" then
            module.setUndoDescription("Turn selected notes to ghost notes ...")
        elseif tostring(special) == "noghost" then
            module.setUndoDescription("Turn selected notes to normal notes ...")
        elseif tostring(special) == "histogram" then
            module.setUndoDescription("Change note properties via histogram ...")
        else
            module.setUndoDescription("Change note properties ...")
        end
        --disable edit mode and following to prevent side effects
        prepareNoteEdit()
        --go through selection
        local selection
        local note
        local note_end
        local noteoff
        for key = 1, #selectionModule.noteSelection do
            selection = selectionModule.noteSelection[key]
            note = lineValues[selection.line]:note_column(selection.column)
            note_end = lineValues[selection.line + selection.len - 1]:note_column(selection.column)
            if selection.noteoff then
                noteoff = lineValues[selection.line + selection.len]:note_column(selection.column)
            else
                noteoff = nil
            end
            if tostring(special) == "removecut" then
                if selection.vel >= patternModule.fromRenoiseHex("C0") and selection.vel <= patternModule.fromRenoiseHex("CF") then
                    vel = 255
                end
                if selection.end_vel >= patternModule.fromRenoiseHex("C0") and selection.end_vel <= patternModule.fromRenoiseHex("CF") then
                    end_vel = 255
                end
                if selection.pan >= patternModule.fromRenoiseHex("C0") and selection.pan <= patternModule.fromRenoiseHex("CF") then
                    pan = 255
                end
            elseif tostring(special) == "histogram" then
                if vel then
                    if not temp then
                        temp = vel
                    end
                    vel = temp[key]
                elseif pan then
                    if not temp then
                        temp = pan
                    end
                    pan = temp[key]
                elseif dly then
                    if not temp then
                        temp = dly
                    end
                    dly = temp[key]
                elseif pitch then
                    if not temp then
                        temp = pitch
                    end
                    pitch = temp[key]
                end
            end
            if ins ~= nil then
                note.instrument_value = ins
                selection.ins = ins
            end
            if vel ~= nil then
                if tostring(vel) == "mute" then
                    note.volume_value = 0
                    selection.vel = note.volume_value
                elseif tostring(vel) == "unmute" then
                    note.volume_value = 255
                    selection.vel = note.volume_value
                else
                    if tostring(special) == "add" then
                        if selection.vel == 255 and vel < 0 then
                            selection.vel = geometry.clamp(128 + vel, 0, 127)
                            note.volume_string = patternModule.toRenoiseHex(selection.vel)
                        elseif selection.vel >= 0 and selection.vel <= 127 then
                            selection.vel = geometry.clamp(selection.vel + vel, 0, 127)
                            note.volume_string = patternModule.toRenoiseHex(selection.vel)
                        end
                    else
                        note.volume_string = patternModule.toRenoiseHex(vel)
                        selection.vel = vel
                        --set end_vel only for fx commands
                        if selection.len == 1 and vel > 127 and vel ~= 255 then
                            selection.end_vel = vel
                        end
                    end
                end
            end
            if end_vel ~= nil then
                selection.end_vel = end_vel
                if selection.len > 1 then
                    note_end.volume_string = patternModule.toRenoiseHex(selection.end_vel)
                else
                    note.volume_string = patternModule.toRenoiseHex(selection.end_vel)
                    selection.vel = end_vel
                end
            end
            if pan ~= nil then
                note.panning_string = patternModule.toRenoiseHex(pan)
                selection.pan = pan
            end
            if dly ~= nil then
                if dly then
                    --when a note get a delay value, check if an off is before or no notes, otherwise
                    --search for a new column, because the note before will not be played correctly (bleeding over),
                    --when "hidden" note off is not triggered in correct time
                    if selection.dly == 0 and dly > 0 and selection.line > 1 then
                        local newColumnNeeded = false
                        for i = selection.line, 1, -1 do
                            if lineValues[i]:note_column(selection.column).note_value < 120 then
                                newColumnNeeded = true
                                break
                            elseif lineValues[i]:note_column(selection.column).note_value == 120 then
                                break
                            end
                        end
                        --when new column is needed move the note
                        if newColumnNeeded then
                            --remove note
                            module.removeNoteInPattern(host.song, selection.column, selection.line, selection.len)
                            --search for valid column
                            local column = patternModule.returnColumnWhenEnoughSpaceForNote(host.song, selection.line, selection.len, dly,
                                selection.end_dly)
                            if column then
                                selection.line = selection.line
                                selection.column = column
                            end
                            selection.noteoff = patternModule.writeNote(host.song, selection)
                            --refresh note var
                            note = lineValues[selection.line]:note_column(selection.column)
                        end
                    end
                    note.delay_string = patternModule.toRenoiseHex(dly)
                    selection.dly = dly
                end
            end
            if end_dly ~= nil then
                if selection.end_dly == 0 and end_dly > 0 and not selection.noteoff then
                    --remove note
                    module.removeNoteInPattern(host.song, selection.column, selection.line, selection.len)
                    --search for valid column
                    local column = patternModule.returnColumnWhenEnoughSpaceForNote(host.song, selection.line, selection.len, selection.end_dly,
                        end_dly)
                    if column then
                        selection.line = selection.line
                        selection.column = column
                    end
                    selection.noteoff = patternModule.writeNote(host.song, selection)
                    --refresh note var
                    note = lineValues[selection.line]:note_column(selection.column)
                    if selection.noteoff then
                        noteoff = lineValues[selection.line + selection.len]:note_column(selection.column)
                    else
                        noteoff = nil
                    end
                end
                if noteoff then
                    noteoff.delay_string = patternModule.toRenoiseHex(end_dly)
                    selection.end_dly = end_dly
                end
            end
            if pitch ~= nil then
                note.note_value = pitch
                selectionModule.noteSelection[key].note = note.note_value
            elseif special == "matchingnotes" then
                note.note_value = selectionModule.noteSelection[1].note
                selectionModule.noteSelection[key].note = note.note_value
            end
        end
        if tostring(special) ~= "quick" and tostring(special) ~= "removecut" then
            session.refreshStates.refreshPianoRollNeeded = true
        end
        return true
    end

    --change note_value when not in scale or above limit
    function module.modifyNoteValueChord(note_value, last_note_value)
        local upperLimit = chordStamping.chordPainterUpperNoteLimit
        local direction = last_note_value and note_value - last_note_value <= 2 and 1 or -1
        if upperLimit < 120 and note_value > upperLimit then
            note_value = note_value - 12 * math.ceil((note_value - upperLimit) / 12)
        end
        if chordStamping.chordPainterForceInScale and scale.hasActiveScale() then
            note_value = scale.fitNoteToScale(note_value, direction, math.min(upperLimit, 119))
        end
        return note_value
    end

    function module.removeNoteInPattern(song, column, line, len, remember)
        local removed = patternModule.removeNoteInPattern(song, column, line, len, remember)
        if removed and not host.isPhraseMode() then
            module.afterEditProcessTime = os.clock()
        end
        return removed
    end

    function module.afterEditProcess()
        module.afterEditProcessTime = nil
        module.setUndoDescription("Automatically add note offs and reduce note columns ...")
        patternModule.cleanupNoteColumns(host.song)
    end

    function module.applyHistogramValues(mode, values)
        local columns = host.noteTarget().columns
        if mode == 1 then
            if host.isPhraseMode() then columns.volume_column_visible = true end
            module.changePropertiesOfSelectedNotes(values, nil, nil, nil, nil, nil, nil, "histogram")
        elseif mode == 2 then
            columns.panning_column_visible = true
            module.changePropertiesOfSelectedNotes(nil, nil, nil, nil, values, nil, nil, "histogram")
        elseif mode == 3 then
            columns.delay_column_visible = true
            module.changePropertiesOfSelectedNotes(nil, nil, values, nil, nil, nil, nil, "histogram")
        elseif mode == 4 then
            module.changePropertiesOfSelectedNotes(nil, nil, nil, nil, nil, nil, values, "histogram")
        end
    end
end
