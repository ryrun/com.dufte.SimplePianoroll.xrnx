return function(modules)
    local brush = modules.noteBrush
    local pattern = modules.pattern
    local geometry = modules.geometry
    local resolution = 256

    local function snapshotMatches(entry)
        local current = pattern.readNoteColumn(entry.cell)
        for index = 1, #entry.after do
            if current[index] ~= entry.after[index] then return false end
        end
        return true
    end

    local function addNote(stroke, startTime)
        local target, settings = stroke.target, stroke.settings
        local endTime = startTime + stroke.duration
        if endTime > target.numberOfLines * resolution then return false end
        for _, interval in ipairs(stroke.occupied) do
            if startTime < interval[2] and endTime > interval[1] then return false end
        end

        local line = math.floor(startTime / resolution) + 1
        local offLine = math.floor(endTime / resolution) + 1
        local length = offLine - line
        -- A delayed Note-Off requires its own tracker line in the same column.
        if length == 0 then return false end
        local delay, endDelay = startTime % resolution, endTime % resolution
        local lines = target.sequence.lines
        local previous = stroke.notes[#stroke.notes]

        local function preservesExistingCells(column)
            local startCell = lines[line]:note_column(column)
            local replacesOwnOff = previous and previous.column == column
                and previous.offLine == line and previous.wroteOff
                and delay == 0 and startCell.note_value == 120 and startCell.delay_value == 0
                and snapshotMatches(previous.entries[#previous.entries])
            if not startCell.is_empty and not replacesOwnOff then return false end
            if length > 1 and not lines[offLine - 1]:note_column(column).is_empty then return false end
            local offCell = lines[offLine <= target.numberOfLines and offLine or 1]:note_column(column)
            return offCell.note_value < 120 or offCell.is_empty
        end

        local column = pattern.returnColumnWhenEnoughSpaceForNote(stroke.song, line, length, delay, endDelay,
            true, target, preservesExistingCells)
        if not column then return false end

        if not previous then stroke.beforeFirstWrite() end
        local entries = {}
        local visibleColumns = target.columns.visible_note_columns
        local wroteOff = pattern.writeNote(stroke.song, {
            column = column, line = line, len = length, note = settings.pitch,
            dly = delay, end_dly = endDelay, vel = settings.velocity, end_vel = settings.endVelocity,
            pan = settings.pan, ins = settings.instrument,
        }, nil, function(_, _, cell)
            entries[#entries + 1] = {cell = cell, before = pattern.readNoteColumn(cell)}
        end, target)
        for _, entry in ipairs(entries) do entry.after = pattern.readNoteColumn(entry.cell) end
        stroke.notes[#stroke.notes + 1] = {
            entries = entries, column = column, offLine = offLine, wroteOff = wroteOff,
            visibleColumns = visibleColumns,
        }
        return true
    end

    function brush.start(song, target, line, settings, beforeFirstWrite)
        local useDelay = target.columns.delay_column_visible
        local startTime = (line - 1) * resolution + (useDelay and settings.delay or 0)
        local duration = settings.length * resolution
            + (useDelay and settings.endDelay - settings.delay or 0)
        if line < 1 or line > target.numberOfLines or duration <= 0 then return end

        local stroke = {
            song = song, target = target, settings = settings, notes = {},
            startTime = startTime, duration = duration, occupied = {}, beforeFirstWrite = beforeFirstWrite,
        }
        for _, note in ipairs(pattern.readPatternNotes(song, 0, {}, nil, target)) do
            if note.note == settings.pitch then
                local startDelay = geometry.noteStartDelay(note.vel or 255, note.pan or 255, note.dly or 0, target)
                stroke.occupied[#stroke.occupied + 1] = {
                    (note.line - 1) * resolution + startDelay,
                    (note.line - 1 + note.len) * resolution
                        + (useDelay and (note.end_dly or 0) or 0),
                }
            end
        end
        if addNote(stroke, startTime) then return stroke end
    end

    function brush.update(stroke, pointerLine)
        local pointerTime = math.floor((pointerLine - 1) * resolution + 0.000001)
        local wanted = math.max(1, math.floor((pointerTime - stroke.startTime) / stroke.duration) + 1)
        local notes = stroke.notes
        local changed = false
        while #notes > wanted do
            local note = notes[#notes]
            for _, entry in ipairs(note.entries) do
                -- An external edit owns this cell now. End the stroke before restoring anything.
                if not snapshotMatches(entry) then return changed, false end
            end
            for index = #note.entries, 1, -1 do
                local entry = note.entries[index]
                pattern.writeNoteColumn(entry.cell, entry.before)
            end
            local columns = stroke.target.columns
            if columns.visible_note_columns == note.column and note.column > note.visibleColumns then
                columns.visible_note_columns = note.visibleColumns
            end
            notes[#notes] = nil
            changed = true
        end
        while #notes < wanted do
            if not addNote(stroke, stroke.startTime + #notes * stroke.duration) then break end
            changed = true
        end
        return changed, true
    end
end
