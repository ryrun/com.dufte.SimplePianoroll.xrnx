return function(modules)
    local host = modules.host
    local module = modules.pattern
    local preferences = modules.settings.preferences

    --return special "hex" value which allow values like ZF
    function module.toRenoiseHex(val)
        local t = string.format("%X", val)
        t = string.upper(t)
        if string.len(t) == 1 then
            t = "0" .. t
        end
        if string.len(t) > 2 then
            local tend = string.sub(t, -1)
            local tstart = string.sub(t, 0, string.len(t) - 1)
            tstart = tonumber(tstart, 16)
            tstart = string.char(string.byte("G") - 16 + tstart)
            return tstart .. tend
        else
            return t
        end
    end

    --converts special "hex" value like ZF to a number
    function module.fromRenoiseHex(val)
        if val == ".." then
            return nil
        end
        val = string.upper(val)
        if string.len(val) > 2 then
            return -1
        end
        if string.len(val) < 2 then
            val = "0" .. val
        end
        local tend = string.sub(val, -1)
        local tstart = string.sub(val, 0, 1)
        if string.byte(tstart) >= string.byte("G") then
            tstart = 16 + string.byte(tstart) - string.byte("G")
            tstart = string.format("%X", tstart)
        end
        return tonumber(tstart .. tend, 16)
    end

    local noteColumnProperties = {
        "note_value", "instrument_value", "volume_string", "panning_string", "delay_string",
        "effect_number_value", "effect_amount_value",
    }

    function module.readNoteColumn(cell)
        local values = {}
        for index, property in ipairs(noteColumnProperties) do values[index] = cell[property] end
        return values
    end

    function module.writeNoteColumn(cell, values)
        for index, property in ipairs(noteColumnProperties) do
            local value = values[index]
            if cell[property] ~= value then cell[property] = value end
        end
    end

    function module.journalNoteWrites(song, target)
        target = target or host.noteTarget(song)
        local visibleColumns = target.columns.visible_note_columns
        local entries, seen = {}, {}

        local function remember(line, column, cell)
            local key = (line - 1) * target.maxNoteColumns + column
            if seen[key] then return end
            seen[key] = true
            entries[#entries + 1] = {cell = cell, values = module.readNoteColumn(cell)}
        end

        local function rollback()
            for _, entry in ipairs(entries) do
                module.writeNoteColumn(entry.cell, entry.values)
            end
            if target.columns.visible_note_columns ~= visibleColumns then
                target.columns.visible_note_columns = visibleColumns
            end
        end

        return remember, rollback
    end

    -- Return true when a Note-Off was written after the note.
    function module.writeNote(song, note, instrumentOverride, remember, target)
        target = target or host.noteTarget(song)
        if not target then return false end
        local column, line, len = note.column, note.line, note.len
        local pitch, vel, end_vel = note.note, note.vel, note.end_vel
        local pan, dly, end_dly = note.pan, note.dly, note.end_dly
        local ins = instrumentOverride or note.ins
        local noteoff = false
        local lineValues = target.sequence.lines

        local cell = lineValues[line]:note_column(column)
        if remember then remember(line, column, cell) end
        cell.note_value = pitch
        cell.volume_string = module.toRenoiseHex(vel)
        cell.panning_string = module.toRenoiseHex(pan)
        cell.delay_string = module.toRenoiseHex(dly)
        cell.instrument_value = ins
        if target.isPhrase then
            cell.effect_number_value = note.sampleEffect or 0
            cell.effect_amount_value = note.sampleEffectAmount or 0
        end
        if len > 1 then
            local endLine = line + len - 1
            local endCell = lineValues[endLine]:note_column(column)
            if remember then remember(endLine, column, endCell) end
            endCell.volume_string = module.toRenoiseHex(end_vel)
        elseif end_vel > 0 and end_vel ~= 255 then
            cell.volume_string = module.toRenoiseHex(end_vel)
        end
        local offLine = line + len
        if offLine <= target.numberOfLines then
            local offCell = lineValues[offLine]:note_column(column)
            if offCell.note_value >= 120 then
                if remember then remember(offLine, column, offCell) end
                noteoff = true
                offCell.note_value = 120
                offCell.delay_string = module.toRenoiseHex(end_dly)
            end
        elseif offLine - 1 == target.numberOfLines then
            -- Stop the note at the beginning of the next loop.
            local offCell = lineValues[1]:note_column(column)
            if offCell.note_value >= 120 then
                if remember then remember(1, column, offCell) end
                offCell.note_value = 120
            end
        end
        --show note column if hidden
        if column > target.columns.visible_note_columns then
            target.columns.visible_note_columns = column
        end
        return noteoff
    end

    --search for a column, which have enough space for the line and length of a new note
    function module.returnColumnWhenEnoughSpaceForNote(song, line, len, dly, end_dly, preserveEnd, target, acceptColumn)
        target = target or host.noteTarget(song)
        if not target then return nil end
        local sT = target.sequence
        local number_of_lines = target.numberOfLines
        local lineLen = line + len
        local column, validSpace, maxColumns, lV, lVnC
        --check if lineLen outside limits, reduce by one, because we dont need a note off at the end
        if lineLen == number_of_lines + 1 then
            lineLen = lineLen - 1
        end
        --note outside the grid?
        if line < 1 or lineLen - 1 > number_of_lines then
            return nil
        end
        --note with end dly outside the grid?
        if end_dly and end_dly > 0 and lineLen - 1 > number_of_lines - 1 then
            return nil
        end
        --check if enough space for a new note
        maxColumns = target.columns.visible_note_columns
        if preferences.addNoteColumnsIfNeeded.value then
            maxColumns = target.maxNoteColumns
        end
        for c = 1, maxColumns do
            validSpace = true
            --check if column is muted
            if target.columns:column_is_muted(c) then
                validSpace = false
            end
            --check for note on before
            if line > 1 then
                for i = line, 1, -1 do
                    lV = sT:line(i)
                    if not lV.is_empty then
                        lVnC = lV:note_column(c)
                        if lVnC.note_value < 120 then
                            validSpace = false
                            break
                        elseif lVnC.note_value == 120 then
                            --note off with a delay value?
                            if lVnC.delay_value > 0 and line == i then
                                validSpace = false
                            end
                            break
                        end
                    end
                end
            end
            --check for note on in
            if validSpace then
                for i = line, lineLen - 1 do
                    lV = sT:line(i)
                    if not lV.is_empty then
                        lVnC = lV:note_column(c)
                        --no note off allowed to overwrite, when delay is set and the note off is not on line 1
                        if target.isPhrase and i == line and (lVnC.effect_number_value ~= 0 or lVnC.effect_amount_value ~= 0) then
                            validSpace = false
                            break
                        elseif i == line and line > 1 and dly and dly > 0 and lVnC.note_value == 120 then
                            validSpace = false
                            break
                        elseif preserveEnd and i > line and lVnC.note_value == 120 then
                            validSpace = false
                            break
                        elseif lVnC.note_value < 120 then
                            validSpace = false
                            break
                        end
                    end
                end
                --check for note on with delay, note off is needed
                if validSpace then
                    lV = sT:line(lineLen)
                    if lV then
                        if not lV.is_empty then
                            lVnC = lV:note_column(c)
                            if lVnC.note_value < 120
                                and lVnC.delay_value > 0 then
                                validSpace = false
                            end
                            --check if there is enough space for note off with delay
                            if end_dly and end_dly > 0
                                and lVnC.note_value < 121 then
                                validSpace = false
                            end
                            if preserveEnd and lVnC.note_value == 120 and lVnC.delay_value > 0 then
                                validSpace = false
                            end
                        end
                    end
                    --found valid space, break the loop
                    if validSpace and (not acceptColumn or acceptColumn(c)) then
                        column = c
                        break
                    end
                end
            end
        end
        return column
    end

    --remove note
    function module.removeNoteInPattern(song, column, line, len, remember, target)
        target = target or host.noteTarget(song)
        if not target then return false end
        local lineValues = target.sequence.lines
        local note_column = lineValues[line]:note_column(column)
        local steps = target.numberOfLines
        if note_column ~= nil then
            if remember then remember(line, column, note_column) end
            note_column:clear()
            if line == 1 then
                --check for note on before this note, set note off when needed
                for i = steps, 1, -1 do
                    local temp = lineValues[i]:note_column(column)
                    if temp.note_value < 120 then
                        note_column.note_value = 120
                        break
                    elseif temp.note_value == 120 then
                        break
                    end
                end
            else
                --check for note on before this note, set note off when needed
                for i = line, 1, -1 do
                    local temp = lineValues[i]:note_column(column)
                    if temp.note_value < 120 then
                        note_column.note_value = 120
                        break
                    elseif temp.note_value == 120 then
                        break
                    end
                end
            end
            --remove end note vel
            if len > 1 then
                note_column = lineValues[line + len - 1]:note_column(column)
                if remember then remember(line + len - 1, column, note_column) end
                if target.isPhrase then
                    note_column.volume_value = 255
                else
                    note_column:clear()
                end
            end
            --remove note off, when needed
            if line + len <= target.numberOfLines then
                note_column = lineValues[line + len]:note_column(column)
                if note_column.note_value == 120 then
                    if remember then remember(line + len, column, note_column) end
                    if target.isPhrase then
                        note_column.note_value = 121
                        note_column.delay_value = 0
                    else
                        note_column:clear()
                    end
                end
            end
            --remove note off in the beginning, when note off was added for looping purpose
            if line + len - 1 == target.numberOfLines then
                note_column = lineValues[1]:note_column(column)
                if note_column.note_value == 120 then
                    if remember then remember(1, column, note_column) end
                    if target.isPhrase then
                        note_column.note_value = 121
                        note_column.delay_value = 0
                    else
                        note_column:clear()
                    end
                end
            end
            return true
        end
        return false
    end

    function module.readPatternNotes(song, stepOffset, usedNoteIndices, currentInstrument, target, range)
        target = target or host.noteTarget(song)
        if not target then return {}, 0, {}, currentInstrument end
        local track = target.columns
        local columns = track.visible_note_columns
        local steps = range and range.last or target.numberOfLines
        local lineValues = target.sequence.lines
        local newNotes = {}
        local newNotes_length = 0
        local usedInstruments = {}
        for c = 1, columns do
            local current_note
            local current_note_string
            local sampleEffect, sampleEffectAmount
            local current_note_ins = 0
            local current_note_len = 0
            local current_note_vel = 255
            local current_note_end_vel = 255
            local current_note_pan = 255
            local current_note_dly = 0
            local current_note_end_dly = 0
            local current_note_step
            local current_note_line
            local column_is_muted = track:column_is_muted(c)

            local function finishNote(noteoff)
                usedInstruments[current_note_ins] = (usedInstruments[current_note_ins] or 0) + 1
                newNotes_length = newNotes_length + 1
                newNotes[newNotes_length] = {
                    column = c,
                    line = current_note_line,
                    step = current_note_step,
                    note = current_note,
                    len = current_note_len,
                    noteString = current_note_string,
                    vel = current_note_vel,
                    end_vel = current_note_end_vel,
                    pan = current_note_pan,
                    dly = current_note_dly,
                    end_dly = current_note_end_dly,
                    ins = current_note_ins,
                    noteoff = noteoff,
                    sampleEffect = sampleEffect,
                    sampleEffectAmount = sampleEffectAmount,
                }
            end

            local first = range and range.first or 1
            if first > 1 and not column_is_muted and lineValues[first]:note_column(c).note_value >= 120 then
                -- A held note can begin before the preview. Stop searching at the most recent note-off.
                for line = first - 1, 1, -1 do
                    local pitch = lineValues[line]:note_column(c).note_value
                    if pitch <= 120 then
                        if pitch < 120 then first = line end
                        break
                    end
                end
            end
            for line = first, steps do
                local s = line - stepOffset
                --skip muted columns
                if not column_is_muted then
                    --render notes
                    local note_column = lineValues[line]:note_column(c)
                    local note = note_column.note_value
                    local note_string = note_column.note_string
                    local volume_string = note_column.volume_string
                    local panning_string = note_column.panning_string
                    local delay_string = note_column.delay_string
                    local instrument = note_column.instrument_value

                    if note < 120 then
                        if currentInstrument == nil and note_column.instrument_value < 255 then
                            currentInstrument = note_column.instrument_value
                        end
                        if current_note ~= nil then
                            finishNote(false)
                        end
                        if target.isPhrase then
                            sampleEffect = note_column.effect_number_value
                            sampleEffectAmount = note_column.effect_amount_value
                        end
                        current_note = note
                        current_note_string = note_string
                        current_note_len = 0
                        current_note_end_vel = nil
                        current_note_step = s
                        current_note_line = line
                        current_note_ins = instrument
                        current_note_vel = module.fromRenoiseHex(volume_string)
                        current_note_pan = module.fromRenoiseHex(panning_string)
                        current_note_dly = module.fromRenoiseHex(delay_string)
                        current_note_end_dly = 0
                        --add current note to note index table for scale detection
                        usedNoteIndices[line .. "_" .. c] = note % 12
                    elseif note == 120 and current_note ~= nil then
                        --note off delay
                        current_note_end_dly = module.fromRenoiseHex(delay_string)
                        if not current_note_step and s then
                            current_note_step = current_note_line - stepOffset
                        end
                        finishNote(true)
                        current_note = nil
                        current_note_len = 0
                        current_note_ins = 0
                    else
                        current_note_end_vel = module.fromRenoiseHex(volume_string)
                    end

                    if current_note ~= nil then
                        current_note_len = current_note_len + 1
                    end
                end
            end

            --pattern end, no note off, enable last note
            if current_note ~= nil then
                finishNote(false)
            end
        end
        return newNotes, newNotes_length, usedInstruments, currentInstrument
    end

    function module.hasNoteColumnContent(sequence, column)
        for line, row in ipairs(sequence.lines) do
            local cell = row:note_column(column)
            if not cell.is_empty then
                -- A standalone, unmodified loop Note-Off at line 1 does not occupy a column.
                if line ~= 1 or cell.note_value ~= 120 or cell.delay_value ~= 0
                    or cell.instrument_value ~= 255 or cell.volume_value ~= 255 or cell.panning_value ~= 255
                    or cell.effect_number_value ~= 0 or cell.effect_amount_value ~= 0 then
                    return true
                end
            end
        end
        return false
    end

    function module.trimEmptyNoteColumns(song, target)
        if not preferences.addNoteColumnsIfNeeded.value then return end
        local columns = target.columns
        local lastVisible = columns.visible_note_columns
        if lastVisible <= 1 then return end

        local sequences = {target.sequence}
        if not target.isPhrase then
            for index, pattern in ipairs(song.patterns) do
                sequences[index] = pattern:track(song.selected_track_index)
            end
        end
        local function occupied(column)
            if columns:column_is_muted(column) then return true end
            for _, sequence in ipairs(sequences) do
                if module.hasNoteColumnContent(sequence, column) then return true end
            end
            return false
        end
        local visible = lastVisible
        for column = lastVisible, 2, -1 do
            if occupied(column) then break end
            visible = column - 1
        end
        if visible ~= lastVisible then columns.visible_note_columns = visible end
    end

    function module.cleanupNoteColumns(song)
        local target = host.noteTarget(song)
        if not target then return end
        module.trimEmptyNoteColumns(song, target)
        --add missing note off for current track
        if not target.isPhrase and preferences.addNoteOffToEmptyNoteColumns.value then
            for c = 1, target.columns.visible_note_columns do
                local note_column = target.sequence.lines[1]:note_column(c)
                if not target.columns:column_is_muted(c) and note_column.note_value == 121 then
                    note_column.note_value = 120
                end
            end
        end
    end

end
