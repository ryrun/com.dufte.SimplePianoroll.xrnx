return function(modules)
    local editor = modules.editor
    local geometry = modules.geometry
    local host = modules.host
    local input = modules.input
    local mouse = modules.mouse
    local pattern = modules.pattern
    local preferences = modules.settings.preferences
    local preview = modules.preview
    local module = modules.selection
    local session = modules.session
    local colors = modules.colors
    local controls = modules.controls
    local dialog = modules.dialog
    local grid = modules.grid

    module.noteSelection = {}

    local previousPatternNotes = {}

    local function noteSignature(note)
        return table.concat({
            note.note, note.ins or 255, note.len, note.vel or 255, note.end_vel or 255,
            note.pan or 255, note.dly or 0, note.end_dly or 0, note.noteoff and 1 or 0,
            note.sampleEffect or 0, note.sampleEffectAmount or 0,
        }, ":")
    end

    function module.resetPatternSnapshot()
        previousPatternNotes = {}
    end

    function module.syncPatternNotes(notes, reconcile)
        local current = {}
        for _, note in ipairs(notes) do
            local row = current[note.line]
            if not row then
                row = {}
                current[note.line] = row
            end
            row[note.column] = {pitch = note.note, signature = noteSignature(note)}
        end

        if reconcile and #module.noteSelection > 0 then
            local matches, pending, used = {}, {}, {}
            local oldAnchor = mouse.xypadpos.selection_key
            for index, note in ipairs(module.noteSelection) do
                local oldRow = previousPatternNotes[note.line] or {}
                local newRow = current[note.line] or {}
                local signature = noteSignature(note)
                local column = note.column
                if not used[note.line] then
                    used[note.line] = {}
                end
                -- An editor operation can already have updated the live selection's location or values.
                local previous = oldRow[column]
                local candidate = newRow[column]
                local editorUpdated = not previous or previous.signature ~= signature
                if candidate and not used[note.line][column] and
                    (candidate.signature == signature or (editorUpdated and candidate.pitch == note.note)) then
                    matches[index] = column
                    used[note.line][column] = true
                elseif not editorUpdated then
                    pending[index] = signature
                end
            end

            local kept = {}
            local anchor
            for index, note in ipairs(module.noteSelection) do
                local column = matches[index]
                local signature = pending[index]
                if signature then
                    local oldCount, newCount = 0, 0
                    for _, value in pairs(previousPatternNotes[note.line]) do
                        if value.signature == signature then oldCount = oldCount + 1 end
                    end
                    for candidate, value in pairs(current[note.line] or {}) do
                        if value.signature == signature then
                            newCount = newCount + 1
                            column = candidate
                        end
                    end
                    if oldCount ~= 1 or newCount ~= 1 or used[note.line][column] then
                        column = nil
                    else
                        used[note.line][column] = true
                    end
                end
                if column then
                    note.column = column
                    kept[#kept + 1] = note
                    if index == oldAnchor then anchor = #kept end
                end
            end
            module.noteSelection = kept
            mouse.xypadpos.selection_key = anchor
        end
        previousPatternNotes = current
    end

    --default sort functions
    module.sortFunc = {
        sortNoteLeftOneFirst = function(a, b)
            local x, y
            x = a.note
            y = b.note
            if x == y then
                x = a.line + a.dly / 0x100
                y = b.line + b.dly / 0x100
            end
            return x < y
        end,
        sortLeftOneFirst = function(a, b)
            local x, y
            x = a.line + (a.dly or 0) / 0x100
            y = b.line + (b.dly or 0) / 0x100
            if x == y then
                x = a.column
                y = b.column
            end
            return x < y
        end,
        sortLeftOneFirstFromLowToTop = function(a, b)
            local x, y
            x = a.line + a.dly / 0x100
            y = b.line + b.dly / 0x100
            if x == y then
                x = a.note
                y = b.note
            end
            return x < y
        end,
        sortRightOneFirst = function(a, b)
            local x, y
            x = a.line + a.len + a.end_dly / 0x100
            y = b.line + b.len + b.end_dly / 0x100
            if x == y then
                --flip x and y, because column order shouldn't changed
                y = a.column
                x = b.column
            end
            return x > y
        end,
        sortFromLowToTop = function(a, b)
            return a.note < b.note
        end,
        sortFirstColumnFirst = function(a, b)
            return a.column < b.column
        end
    }

    -- sort noteSelection and keep xypadpos.selection_key pointing to the same note after sorting
    function module.sortNoteSelection(sortFn)
        if #module.noteSelection > 1 then
            local old_key = mouse.xypadpos.selection_key
            local anchor_idx = nil

            -- remember currently selected note id (if valid)
            if old_key and module.noteSelection[old_key] then
                anchor_idx = module.noteSelection[old_key].idx
            end

            --sort table
            table.sort(module.noteSelection, sortFn)

            -- anchor_idx, find correct selection key, when possible
            if anchor_idx then
                for i = 1, #module.noteSelection do
                    if module.noteSelection[i].idx == anchor_idx then
                        mouse.xypadpos.selection_key = i
                        return
                    end
                end
            end
        end
    end

    --check if x is in range of note
    function module.posInNoteRange(pos, note_data, strictTarget)
        local target = strictTarget or host.noteTarget()
        local columns = target.columns
        local posn = math.floor(pos * 0x100)
        local posx1 = note_data.line * 0x100
        local posx2 = (note_data.line + note_data.len) * 0x100
        local cut
        local endcut
        local dly

        --when on the right side, sub -1 so the last note is still plaing
        if not strictTarget and posn == (math.min(target.numberOfLines, geometry.gridWidth) + 1) * 0x100 then
            posn = posn - 1
        end

        if columns.volume_column_visible then
            local velocity = note_data.vel or 255
            local endVelocity = note_data.end_vel or 255
            if velocity >= pattern.fromRenoiseHex("C0") and velocity <= pattern.fromRenoiseHex("CF") then
                cut = velocity - pattern.fromRenoiseHex("C0")
            end
            if endVelocity >= pattern.fromRenoiseHex("C0") and endVelocity <= pattern.fromRenoiseHex("CF") then
                endcut = endVelocity - pattern.fromRenoiseHex("C0")
            end
            if velocity >= pattern.fromRenoiseHex("Q0") and velocity <= pattern.fromRenoiseHex("QF") then
                dly = velocity - pattern.fromRenoiseHex("Q0")
            end
        end
        if columns.panning_column_visible then
            local pan = note_data.pan or 255
            if pan >= pattern.fromRenoiseHex("C0") and pan <= pattern.fromRenoiseHex("CF") and cut == nil then
                cut = pan - 0xc0
            end
            if pan >= pattern.fromRenoiseHex("Q0") and pan <= pattern.fromRenoiseHex("QF") and dly == nil then
                dly = pan - pattern.fromRenoiseHex("Q0")
            end
        end

        if columns.delay_column_visible then
            posx1 = posx1 + (note_data.dly or 0)
            if endcut and endcut > 0 then
                endcut = 0x100 / target.tpl * math.min(endcut, target.tpl)
                posx2 = posx2 - endcut
            else
                posx2 = posx2 + (note_data.end_dly or 0)
            end
        elseif endcut and endcut > 0 then
            endcut = 0x100 - 0x100 / target.tpl * math.min(endcut, target.tpl)
            posx2 = posx2 - endcut
        end

        if dly and dly > 0 then
            dly = 0x100 / target.tpl * math.min(dly, target.tpl)
            posx1 = note_data.line * 0x100 + dly
        end

        if cut and cut > 0 then
            cut = 0x100 / target.tpl * math.min(cut, target.tpl)
            posx2 = posx1 + cut
        end

        if posn >= posx1 and posn < posx2 then
            return true, posx1, posx2
        end
        return false
    end

    --return index, when note is in selection
    function module.noteInSelection(notedata, otherTable)
        if otherTable == nil then
            otherTable = module.noteSelection
        end
        local n = #otherTable
        for i = 1, n do
            --just search for line in pattern and column
            if otherTable[i].column == notedata.column and otherTable[i].line == notedata.line then
                return i
            end
        end
        return nil
    end

    --clear selection and set note colors back
    function module.updateNoteSelection(note_data, clear, noNoteReadOut)
        local newNotes = {}
        local wasInSelection = {}
        local selection = host.song.selection_in_pattern
        local old_key = mouse.xypadpos.selection_key
        local anchor_idx = nil

        -- remember currently selected note id (if valid)
        if old_key and module.noteSelection[old_key] then
            anchor_idx = module.noteSelection[old_key].idx
        end

        if note_data ~= nil then
            --no selection in renoise, force all
            if selection == nil and note_data == "renoise_selection" then
                note_data = "all"
            end
            if note_data == "all" then
                for k in pairs(grid.noteData) do
                    table.insert(newNotes, grid.noteData[k])
                end
            elseif note_data == "topmost" then
                --search for the topmost notes and select them
                for k in pairs(grid.noteData) do
                    local isTopMost = true
                    for k2 in pairs(grid.noteData) do
                        if
                            k ~= k2
                            and grid.noteData[k2].note > grid.noteData[k].note
                            and not (grid.noteData[k].line + grid.noteData[k].len - 1 < grid.noteData[k2].line
                                or grid.noteData[k2].line + grid.noteData[k2].len - 1 < grid.noteData[k].line)
                        then
                            isTopMost = false
                            break
                        end
                    end
                    if isTopMost then
                        table.insert(newNotes, grid.noteData[k])
                    end
                end
            elseif note_data == "bottommost" then
                --search for the bottommost notes and select them
                for k in pairs(grid.noteData) do
                    local isBottomMost = true
                    for k2 in pairs(grid.noteData) do
                        if
                            k ~= k2
                            and grid.noteData[k2].note < grid.noteData[k].note
                            and not (grid.noteData[k].line + grid.noteData[k].len - 1 < grid.noteData[k2].line
                                or grid.noteData[k2].line + grid.noteData[k2].len - 1 < grid.noteData[k].line)
                        then
                            isBottomMost = false
                            break
                        end
                    end
                    if isBottomMost then
                        table.insert(newNotes, grid.noteData[k])
                    end
                end
            elseif note_data == "renoise_selection" then
                for k in pairs(grid.noteData) do
                    --check if note is in renoise selection
                    if
                        host.song.selected_track_index >= selection.start_track and
                        host.song.selected_track_index <= selection.end_track and
                        grid.noteData[k].column >= selection.start_column and
                        grid.noteData[k].column <= selection.end_column and
                        grid.noteData[k].line >= selection.start_line and
                        grid.noteData[k].line <= selection.end_line
                    then
                        table.insert(newNotes, grid.noteData[k])
                    end
                end
            elseif #note_data == 0 and note_data.idx then
                table.insert(newNotes, note_data)
            elseif #note_data > 0 then
                newNotes = note_data
            end
        end
        if clear ~= nil then
            if #module.noteSelection > 0 then
                if type(clear) == "table" then
                    local idx = module.noteInSelection(clear)
                    local nidx = module.noteInSelection(clear, newNotes)
                    if idx then
                        wasInSelection[module.noteSelection[idx].idx] = 1
                        table.remove(module.noteSelection, idx)
                        --also remove note, when its in new note table
                        if nidx then
                            table.remove(newNotes, nidx)
                        end
                    end
                elseif clear == "note" then
                    local idx = module.noteInSelection(note_data)
                    if idx then
                        wasInSelection[module.noteSelection[idx].idx] = 1
                        table.remove(module.noteSelection, idx)
                    else
                        for i = 1, #module.noteSelection do
                            wasInSelection[module.noteSelection[i].idx] = 1
                        end
                        module.noteSelection = {}
                    end
                elseif clear == true then
                    for i = 1, #module.noteSelection do
                        wasInSelection[module.noteSelection[i].idx] = 1
                    end
                    module.noteSelection = {}
                end
            end
        end
        --add new notes to selection
        for i = 1, #newNotes do
            --pre check, if note is a note and not already in selection
            if newNotes[i].idx and not module.noteInSelection(newNotes[i]) then
                table.insert(module.noteSelection, newNotes[i])
                if wasInSelection[newNotes[i].idx] == 1 then
                    wasInSelection[newNotes[i].idx] = 0
                else
                    colors.setNoteColor(newNotes[i], nil, true)
                end
            end
        end
        --change color of old notes back
        for key, val in pairs(wasInSelection) do
            if val == 1 and grid.noteData[key] then
                colors.setNoteColor(grid.noteData[key], nil, false)
            end
        end
        --jump sel start
        if host.isPhraseMode() and (note_data ~= nil or clear) then
            session.refreshStates.refreshChordDetection = true
        end
        if #module.noteSelection > 0 and noNoteReadOut ~= true then
            --only jump to note, when piano roll main window is visible
            if dialog.windowObj.visible and (note_data ~= nil or not host.isPhraseMode()) then
                editor.jumpToNoteInPattern("sel")
            end
            --set control values
            if preferences.setVelPanDlyLenFromLastNote.value then
                --set note length
                if note_data and note_data.idx then
                    controls.currentNoteLength = note_data.len
                    session.refreshStates.refreshControls = true
                end

                local vel, end_vel, pan, dly, end_dly, ins, len
                for i = 1, #module.noteSelection do
                    if len == nil then
                        len = module.noteSelection[i].len
                    elseif len ~= module.noteSelection[i].len then
                        len = "mixed"
                    end
                    if ins == nil then
                        ins = module.noteSelection[i].ins
                    elseif ins ~= module.noteSelection[i].ins then
                        ins = "mixed"
                    end
                    if vel == nil then
                        vel = module.noteSelection[i].vel
                    elseif type(vel) == "number" and vel ~= module.noteSelection[i].vel and module.noteSelection[i].vel < 129 then
                        vel = math.max(vel, module.noteSelection[i].vel)
                    elseif vel ~= module.noteSelection[i].vel then
                        vel = "mixed"
                    end
                    if module.noteSelection[i].len > 1 then
                        if end_vel == nil then
                            end_vel = module.noteSelection[i].end_vel
                        elseif type(end_vel) == "number" and end_vel ~= module.noteSelection[i].end_vel and module.noteSelection[i].end_vel < 129 then
                            end_vel = math.max(end_vel, module.noteSelection[i].end_vel)
                        elseif end_vel ~= module.noteSelection[i].end_vel then
                            end_vel = "mixed"
                        end
                    end
                    if pan == nil then
                        pan = module.noteSelection[i].pan
                    elseif type(pan) == "number" and pan ~= module.noteSelection[i].pan and module.noteSelection[i].pan < 129 then
                        pan = math.max(pan, module.noteSelection[i].pan)
                    elseif pan ~= module.noteSelection[i].pan then
                        pan = "mixed"
                    end
                    if dly == nil then
                        dly = module.noteSelection[i].dly
                    elseif dly ~= module.noteSelection[i].dly then
                        dly = math.max(dly, module.noteSelection[i].dly)
                    end
                    if end_dly == nil then
                        end_dly = module.noteSelection[i].end_dly
                    elseif end_dly ~= module.noteSelection[i].end_dly then
                        end_dly = math.max(end_dly, module.noteSelection[i].end_dly)
                    end
                end

                if vel == "mixed" and controls.currentNoteVelocity ~= 255 then
                    controls.currentNoteVelocity = 255
                    preview.currentNoteVelocityPreview = 127
                    session.refreshStates.refreshControls = true
                elseif type(vel) == "number" and vel ~= controls.currentNoteVelocity then
                    controls.currentNoteVelocity = vel
                    if controls.currentNoteVelocity > 0 and controls.currentNoteVelocity < 128 then
                        preview.currentNoteVelocityPreview = controls.currentNoteVelocity
                    else
                        preview.currentNoteVelocityPreview = 127
                    end
                    session.refreshStates.refreshControls = true
                end

                if type(ins) == "number" then
                    local context = host.phraseContext
                    if context then
                        if context.phrase.instrument_column_visible and context.sample ~= ins then
                            context.sample = ins
                            session.refreshStates.refreshControls = true
                        end
                    elseif ins ~= controls.currentInstrument then
                        controls.currentInstrument = ins
                        session.refreshStates.refreshControls = true
                    end
                end

                if type(len) == "number" and len ~= controls.currentNoteLength then
                    controls.currentNoteLength = len
                    session.refreshStates.refreshControls = true
                end

                if end_vel == "mixed" and controls.currentNoteEndVelocity ~= 255 then
                    controls.currentNoteEndVelocity = 255
                    session.refreshStates.refreshControls = true
                elseif type(end_vel) == "number" and end_vel ~= controls.currentNoteEndVelocity then
                    controls.currentNoteEndVelocity = end_vel
                    session.refreshStates.refreshControls = true
                end

                if pan == "mixed" and controls.currentNotePan ~= 255 then
                    controls.currentNotePan = 255
                    session.refreshStates.refreshControls = true
                elseif type(pan) == "number" and pan ~= controls.currentNotePan then
                    controls.currentNotePan = pan
                    session.refreshStates.refreshControls = true
                end

                if dly == "mixed" and controls.currentNoteDelay ~= 0 then
                    controls.currentNoteDelay = 0
                    session.refreshStates.refreshControls = true
                elseif type(dly) == "number" and dly ~= controls.currentNoteDelay then
                    controls.currentNoteDelay = dly
                    session.refreshStates.refreshControls = true
                end

                if end_dly == "mixed" and controls.currentNoteEndDelay ~= 0 then
                    controls.currentNoteEndDelay = 0
                    session.refreshStates.refreshControls = true
                elseif type(end_dly) == "number" and end_dly ~= controls.currentNoteEndDelay then
                    controls.currentNoteEndDelay = end_dly
                    session.refreshStates.refreshControls = true
                end
            end
            session.refreshStates.refreshHistogram = true
        else
            --refresh chord detection
            session.refreshStates.refreshChordDetection = true
            session.refreshStates.refreshHistogram = true
        end

        -- anchor_idx is valid, find correct selection key, when possible
        if anchor_idx then
            for i = 1, #module.noteSelection do
                if module.noteSelection[i].idx == anchor_idx then
                    mouse.xypadpos.selection_key = i
                    return
                end
            end
        end
    end

    --move the current seleciton to the next desired note
    function module.moveSelectionThroughNotes(dx, dy, addToSelection)
        local note_data
        local distance = 99999
        local x1, y1
        local folded = geometry.foldedRows()
        local function rowForPitch(pitch)
            if folded then return geometry.noteValue2GridRowOffset(pitch, true) end
            return pitch
        end
        local function selectNote(note)
            module.updateNoteSelection(note, not addToSelection)
            if folded then grid.revealNotePitch(note.note) end
            return true
        end

        if #module.noteSelection > 0 then
            if #module.noteSelection > 1 and not (input.modifier.keyShift or input.modifier.keyRShift) then
                return selectNote(module.noteSelection[#module.noteSelection])
            end
            for _, note in ipairs(module.noteSelection) do
                local row = rowForPitch(note.note)
                if row then
                    local step = note.step + (note.len - 1) / 2
                    x1 = x1 and (x1 + step) / 2 or step
                    y1 = y1 and (y1 + row) / 2 or row
                end
            end
        end
        if not x1 then
            local editLine = host.isPhraseMode() and modules.timeline.getPhraseEditLine() or host.song.transport.edit_pos.line
            x1 = editLine - geometry.stepOffset
            if folded then
                y1 = (dy < 0 and geometry.noteRowCount() + 1 or 0) - geometry.noteOffset
            else
                y1 = dy < 0 and 120 or 0
            end
        end

        x1 = math.floor(x1 + geometry.clamp(dx, -1, 1))
        y1 = math.floor(y1 + geometry.clamp(dy, -1, 1))

        for _, note in pairs(grid.noteData) do
            local y2 = rowForPitch(note.note)
            if y2 and not module.noteInSelection(note) then
                local x2 = note.step
                if dy ~= 0 then
                    x2 = x2 + (note.len - 1) / 2
                elseif dx < 0 then
                    x2 = x2 + (note.len - 1)
                end
                if
                    (dx < 0 and x2 <= x1) or
                    (dx > 0 and x1 <= x2) or
                    (dy < 0 and y2 <= y1) or
                    (dy > 0 and y1 <= y2)
                then
                    local newDistance = geometry.calcDistance(x1, y1, x2, y2)
                    if newDistance < distance then
                        note_data = note
                        distance = newDistance
                    end
                end
            end
        end

        if note_data then return selectNote(note_data) end
        return false
    end

    --add notes from a rectangle to the selection
    function module.selectRectangle(x, y, x2, y2, addToSelection)
        local smin = math.min(x, x2)
        local smax = math.max(x, x2)
        local ymin, ymax = math.min(y, y2), math.max(y, y2)
        if geometry.foldedRows() then
            ymin, ymax = math.max(1, ymin), math.min(geometry.visibleNoteRows(), ymax)
            if ymin > ymax then
                if not addToSelection and #module.noteSelection > 0 then module.updateNoteSelection({}, true) end
                return
            end
        end
        local note_data
        local newNoteSelection = {}
        local n = 0
        local dummyNote
        --loop through all notes
        for key in pairs(grid.noteData) do
            note_data = grid.noteData[key]
            local row = geometry.noteValue2GridRowOffset(note_data.note, true)
            if row and ymin <= row and ymax >= row and
                (
                    (smin >= note_data.step and smin <= note_data.step + note_data.len - 1) or
                    (smax >= note_data.step and smax <= note_data.step + note_data.len - 1) or
                    (note_data.step >= smin and note_data.step + note_data.len - 1 <= smax)
                )
            then
                --check if the note is already in the selection table
                dummyNote = nil
                for k2 in pairs(newNoteSelection) do
                    if newNoteSelection[k2].step == note_data.step
                        and newNoteSelection[k2].len == note_data.len
                        and newNoteSelection[k2].dly == note_data.dly
                        and newNoteSelection[k2].note == note_data.note then
                        dummyNote = k2
                        break
                    end
                end
                --add to selection table
                if dummyNote then
                    if newNoteSelection[dummyNote].column < note_data.column then
                        newNoteSelection[dummyNote] = note_data
                    end
                else
                    n = n + 1
                    newNoteSelection[n] = note_data
                end
            end
        end
        module.updateNoteSelection(newNoteSelection, not addToSelection)
    end

    --selection via invisible lasso
    function module.handleInvisibleLasso(event, addToSelection)
        local pianorollColumns = dialog.vbw["pianorollColumns"]
        local newNoteSelection = {}
        local n = 0

        -- stop tracking when the mouse stops moving
        if event.type ~= "move" or (geometry.foldedRows() and event.position.y >= geometry.noteRowTop(0)) then
            mouse.xypadpos.pointSet = {}
            mouse.xypadpos.lval_x = -1
            mouse.xypadpos.lval_y = -1
            return
        end

        -- convert mouse position to integer grid coordinates
        local cval_x = math.floor(geometry.xToLine(event.position.x, geometry.pixelsPerLine(pianorollColumns.width))) + 1
        local cval_y = math.floor(geometry.noteRowAtY(event.position.y))
        if geometry.foldedRows() then
            cval_y = geometry.clamp(cval_y, 1, geometry.visibleNoteRows())
        end

        local now_ms = os.clock() * 1000

        -- ignore if the cursor stayed within the same grid cell
        if cval_x == mouse.xypadpos.lval_x and cval_y == mouse.xypadpos.lval_y then
            return
        end

        -- if there was a long pause, start a fresh stroke
        if #mouse.xypadpos.pointSet > 0 then
            local last_time = mouse.xypadpos.pointSet[#mouse.xypadpos.pointSet].time or now_ms
            if (now_ms - last_time) > 500 then
                mouse.xypadpos.pointSet = {}
            end
        end

        -- small inliner: push a point (FIFO-bounded, unique consecutive points)
        local function push_point(ix, iy)
            -- bound the FIFO to keep self-intersection checks fast
            if #mouse.xypadpos.pointSet > 500 then
                table.remove(mouse.xypadpos.pointSet, 1)
            end
            -- avoid duplicates when the cursor hovers on the same cell
            local lp = mouse.xypadpos.pointSet[#mouse.xypadpos.pointSet]
            if not lp or lp.x ~= ix or lp.y ~= iy then
                table.insert(mouse.xypadpos.pointSet, { x = ix, y = iy, time = now_ms })
            end
        end

        -- draw integer-connected samples between last and current cell (Bresenham-like)
        local last = mouse.xypadpos.pointSet[#mouse.xypadpos.pointSet]
        if not last then
            -- first point of the stroke
            push_point(cval_x, cval_y)
        else
            local x0, y0 = last.x, last.y
            local x1, y1 = cval_x, cval_y
            local dx = math.abs(x1 - x0)
            local dy = -math.abs(y1 - y0)
            local sx = (x0 < x1) and 1 or -1
            local sy = (y0 < y1) and 1 or -1
            local err = dx + dy
            local x, y = x0, y0

            -- step along the grid until we reach the current cell
            while not (x == x1 and y == y1) do
                local e2 = 2 * err
                if e2 >= dy then
                    err = err + dy; x = x + sx
                end
                if e2 <= dx then
                    err = err + dx; y = y + sy
                end

                -- record current raster cell
                push_point(x, y)

                -- loop detection: isolate the most recently closed loop
                -- because we move on a 4-connected grid, a loop is detected when the
                -- newly added point equals any earlier point (not one of the last two).
                local loop_start_index = nil
                for k = 1, #mouse.xypadpos.pointSet - 2 do
                    local p = mouse.xypadpos.pointSet[k]
                    if p.x == x and p.y == y then
                        loop_start_index = k
                        break
                    end
                end

                if loop_start_index ~= nil then
                    -- build loop polygon from the intersection point to the end of the path
                    local loop = {}
                    for k = loop_start_index, #mouse.xypadpos.pointSet do
                        loop[#loop + 1] = { x = mouse.xypadpos.pointSet[k].x, y = mouse.xypadpos.pointSet[k].y }
                    end
                    -- explicitly close the polygon by repeating the first vertex
                    loop[#loop + 1] = { x = loop[1].x, y = loop[1].y }

                    -- use only this loop polygon for hit-testing
                    local poly = loop

                    -- ray casting against notes (even–odd rule)
                    for _, note_data in pairs(grid.noteData) do
                        local noteStart  = note_data.step
                        local noteEnd    = note_data.step + note_data.len - 1
                        local noteY      = geometry.noteValue2GridRowOffset(note_data.note)
                        local noteInside = false
                        if not noteY then goto continue end

                        -- sweep along the note's time span to test inclusion
                        for nx = noteStart, noteEnd do
                            local intersections = 0
                            local j = #poly
                            for i = 1, #poly do
                                local xi, yi = poly[i].x, poly[i].y
                                local xj, yj = poly[j].x, poly[j].y

                                -- standard even–odd test: edge crosses the horizontal ray at noteY
                                if ((yi > noteY) ~= (yj > noteY)) then
                                    local x_int = (xj - xi) * (noteY - yi) / (yj - yi) + xi
                                    if nx < x_int then
                                        intersections = intersections + 1
                                    end
                                end
                                j = i
                            end
                            if intersections % 2 == 1 then
                                noteInside = true
                                break
                            end
                        end

                        if noteInside then
                            -- merge duplicates according to your original criteria
                            local dup_idx = nil
                            for k, selectedNote in pairs(newNoteSelection) do
                                if selectedNote.step == note_data.step and
                                    selectedNote.len == note_data.len and
                                    selectedNote.dly == note_data.dly and
                                    selectedNote.note == note_data.note then
                                    dup_idx = k
                                    break
                                end
                            end
                            if dup_idx then
                                if newNoteSelection[dup_idx].column < note_data.column then
                                    newNoteSelection[dup_idx] = note_data
                                end
                            else
                                n = n + 1
                                newNoteSelection[n] = note_data
                            end
                        end
                        ::continue::
                    end

                    -- apply selection: either add single notes in add-mode or multiple notes
                    if (n > 0 and addToSelection) or n > 1 then
                        module.updateNoteSelection(newNoteSelection, not addToSelection)
                    end

                    -- after processing a loop, clear the stroke so only the latest loop counts
                    mouse.xypadpos.pointSet = {}
                    break -- exit the raster-walk loop; this move has been consumed
                end
            end
        end

        -- remember last grid position
        mouse.xypadpos.lval_x = cval_x
        mouse.xypadpos.lval_y = cval_y
    end
end
