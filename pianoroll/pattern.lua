return function(modules)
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

    --return true, when a note off was set
    function module.addNoteToPattern(song, column, line, len, note, vel, end_vel, pan, dly, end_dly, ins)
        local noteoff = false
        local lineValues = song.selected_pattern_track.lines

        lineValues[line]:note_column(column).note_value = note
        lineValues[line]:note_column(column).volume_string = module.toRenoiseHex(vel)
        lineValues[line]:note_column(column).panning_string = module.toRenoiseHex(pan)
        lineValues[line]:note_column(column).delay_string = module.toRenoiseHex(dly)
        lineValues[line]:note_column(column).instrument_value = ins
        if len > 1 then
            lineValues[line + len - 1]:note_column(column).volume_string = module.toRenoiseHex(end_vel)
        elseif end_vel > 0 and end_vel ~= 255 then
            lineValues[line]:note_column(column).volume_string = module.toRenoiseHex(end_vel)
        end
        --set note off?
        if line + len <= song.selected_pattern.number_of_lines then
            if lineValues[line + len]:note_column(column).note_value >= 120 then
                noteoff = true
                lineValues[line + len]:note_column(column).note_value = 120
                lineValues[line + len]:note_column(column).delay_string = module.toRenoiseHex(end_dly)
            end
        elseif line + len - 1 == song.selected_pattern.number_of_lines then
            --set note off to the beginning of a pattern for looping purpose
            if lineValues[1]:note_column(column).note_value >= 120 then
                --noteoff = true
                lineValues[1]:note_column(column).note_value = 120
            end
        end
        --show note column if hidden
        if column > song.selected_track.visible_note_columns then
            song.selected_track.visible_note_columns = column
        end
        return noteoff
    end

    --search for a column, which have enough space for the line and length of a new note
    function module.returnColumnWhenEnoughSpaceForNote(song, line, len, dly, end_dly)
        local sT = song.selected_pattern_track
        local number_of_lines = song.selected_pattern.number_of_lines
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
        maxColumns = song.selected_track.visible_note_columns
        if preferences.addNoteColumnsIfNeeded.value then
            maxColumns = song.selected_track.max_note_columns
        end
        for c = 1, maxColumns do
            validSpace = true
            --check if column is muted
            if song.selected_track:column_is_muted(c) then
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
                        if i == line and line > 1 and dly and dly > 0 and lVnC.note_value == 120 then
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
                        end
                    end
                    --found valid space, break the loop
                    if validSpace then
                        column = c
                        break
                    end
                end
            end
        end
        return column
    end

    --remove note
    function module.removeNoteInPattern(song, column, line, len)
        local lineValues = song.selected_pattern_track.lines
        local note_column = lineValues[line]:note_column(column)
        local steps = song.selected_pattern.number_of_lines
        if note_column ~= nil then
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
                note_column:clear()
            end
            --remove note off, when needed
            if line + len <= song.selected_pattern.number_of_lines then
                note_column = lineValues[line + len]:note_column(column)
                if note_column.note_value == 120 then
                    note_column:clear()
                end
            end
            --remove note off in the beginning, when note off was added for looping purpose
            if line + len - 1 == song.selected_pattern.number_of_lines then
                note_column = lineValues[1]:note_column(column)
                if note_column.note_value == 120 then
                    note_column:clear()
                end
            end
            return true
        end
        return false
    end

    function module.readPatternNotes(song, stepOffset, rowForNote, usedNoteIndices, currentInstrument)
        local track = song.selected_track
        local columns = track.visible_note_columns
        local steps = song.selected_pattern.number_of_lines
        local lineValues = song.selected_pattern_track.lines
        local newNotes = {}
        local newNotes_length = 0
        local usedInstruments = {}
        for c = 1, columns do
            local current_note
            local current_note_string
            local current_note_ins = 0
            local current_note_len = 0
            local current_note_vel = 255
            local current_note_end_vel = 255
            local current_note_pan = 255
            local current_note_dly = 0
            local current_note_end_dly = 0
            local current_note_step
            local current_note_line
            local current_note_rowIndex
            local column_is_muted = track:column_is_muted(c)

            for line = 1, steps do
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
                            if usedInstruments[current_note_ins] then
                                usedInstruments[current_note_ins] = usedInstruments[current_note_ins] + 1
                            else
                                usedInstruments[current_note_ins] = 1
                            end
                            newNotes_length = newNotes_length + 1
                            newNotes[newNotes_length] = { c,
                                current_note_line,
                                current_note_step,
                                current_note_rowIndex,
                                current_note,
                                current_note_len,
                                current_note_string,
                                current_note_vel,
                                current_note_end_vel,
                                current_note_pan,
                                current_note_dly,
                                current_note_end_dly,
                                current_note_ins,
                                false --note off
                            }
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
                        current_note_rowIndex = rowForNote(current_note, true)
                        --add current note to note index table for scale detection
                        usedNoteIndices[line .. "_" .. c] = note % 12
                    elseif note == 120 and current_note ~= nil then
                        --note off delay
                        current_note_end_dly = module.fromRenoiseHex(delay_string)
                        if not current_note_step and s then
                            current_note_step = current_note_line - stepOffset
                        end
                        if usedInstruments[current_note_ins] then
                            usedInstruments[current_note_ins] = usedInstruments[current_note_ins] + 1
                        else
                            usedInstruments[current_note_ins] = 1
                        end
                        newNotes_length = newNotes_length + 1
                        newNotes[newNotes_length] = { c,
                            current_note_line,
                            current_note_step,
                            current_note_rowIndex,
                            current_note,
                            current_note_len,
                            current_note_string,
                            current_note_vel,
                            current_note_end_vel,
                            current_note_pan,
                            current_note_dly,
                            current_note_end_dly,
                            current_note_ins,
                            true --note off
                        }
                        current_note = nil
                        current_note_len = 0
                        current_note_rowIndex = nil
                        current_note_ins = 0
                    else
                        current_note_end_vel = module.fromRenoiseHex(volume_string)
                    end

                    if current_note_rowIndex ~= nil then
                        current_note_len = current_note_len + 1
                    end
                end
            end

            --pattern end, no note off, enable last note
            if current_note ~= nil then
                if usedInstruments[current_note_ins] then
                    usedInstruments[current_note_ins] = usedInstruments[current_note_ins] + 1
                else
                    usedInstruments[current_note_ins] = 1
                end
                newNotes_length = newNotes_length + 1
                newNotes[newNotes_length] = { c,
                    current_note_line,
                    current_note_step,
                    current_note_rowIndex,
                    current_note,
                    current_note_len,
                    current_note_string,
                    current_note_vel,
                    current_note_end_vel,
                    current_note_pan,
                    current_note_dly,
                    current_note_end_dly,
                    current_note_ins,
                    false --note off
                }
            end
        end
        return newNotes, newNotes_length, usedInstruments, currentInstrument
    end

    function module.cleanupNoteColumns(song)
        local patterns = song.patterns
        local maxColumns = song.selected_track.visible_note_columns
        local patternTrack
        local lineValues
        local note_column
        local empty
        --go through active columns on all patterns, remove column if needed
        if maxColumns > 1 and preferences.addNoteColumnsIfNeeded.value then
            for c = maxColumns, 2, -1 do
                empty = true
                for i = 1, #patterns do
                    patternTrack = patterns[i]:track(song.selected_track_index)
                    lineValues = patternTrack.lines
                    for line = 1, #patternTrack.lines do
                        note_column = lineValues[line]:note_column(c)
                        if song.selected_track:column_is_muted(c) then
                            empty = false
                            break
                        end
                        if not note_column.is_empty then
                            if not (line == 1 and note_column.note_value == 120) then
                                empty = false
                                break
                            end
                        end
                    end
                    if not empty then
                        break
                    end
                end
                if not empty then
                    break
                else
                    song.selected_track.visible_note_columns = c - 1
                end
            end
        end
        --add missing note off for current track
        if preferences.addNoteOffToEmptyNoteColumns.value then
            maxColumns = song.selected_track.visible_note_columns
            patternTrack = patterns[song.selected_pattern_index]:track(song.selected_track_index)
            lineValues = patternTrack.lines
            for c = 1, maxColumns do
                note_column = lineValues[1]:note_column(c)
                if not song.selected_track:column_is_muted(c) and note_column.note_value == 121 then
                    note_column.note_value = 120
                end
            end
        end
    end

end
