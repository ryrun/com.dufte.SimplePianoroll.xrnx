return function(modules)
    local chordStamping = modules.chordStamping
    local editor = modules.editor
    local geometry = modules.geometry
    local host = modules.host
    local input = modules.input
    local module = modules.mouse
    local noteBrush = modules.noteBrush
    local profiler = modules.profiler
    local pattern = modules.pattern
    local preferences = modules.settings.preferences
    local defaultPreferences = modules.settings.defaultPreferences
    local previewModule = modules.preview
    local selection = modules.selection
    local session = modules.session
    local colors = modules.colors
    local controls = modules.controls
    local dialog = modules.dialog
    local grid = modules.grid
    local renoiseVersion = renoise and renoise.RENOISE_VERSION or ""
    local revision = tonumber(renoiseVersion:match("^3%.5%.(%d+)"))
    local filterSpuriousModifierMouseEvents = revision ~= nil and revision <= 4

    --mouse handling vars
    local function newMouseState()
        return {
            x = 0,      --click pos x
            y = 0,      --click pos y
            lval_x = 0, --last val_x
            lval_y = 0, --last val_y
            nx = 0,     --note x pos
            ny = 0,     --note y pos
            nc = 0,     --note column
            nlen = 0,   --note len
            nvel = 0,
            time = 0,   --click time
            lastx = 0,
            lastval = nil,
            wasnewnote = false,
            notemode = false,      --when note mode is active
            previewmode = false,   --is scale mode active?
            scalemode = false,     --is scale mode active?
            removemode = false,    --is remove mode active
            scaling = false,       --are we scaling currently?
            duplicate = false,     --for duplicate shortcut state var
            distanceblock = false, --some distance needed before process anything
            editPreview = {},
            lastmousepreviewtime = 0,
            resetscale = false,
            pickuptiming = 0.025, --time before trackpad reacts
            scalethreshold = 0.2,
            selection_key = nil,
            idx = nil,
            leftClick = false,
            disabled = {},
            preview = {},
            loopslider = nil,
            dragging = false,
            pointSet = {},
            mouseCursor = nil,
            keyboardCursor = nil
        }
    end
    module.xypadpos = newMouseState()

    local pianoKeyGesture
    local timelineDrag
    local songScrub
    local noteDragScroll
    local scrollDraggedNotes
    local noteDragScrollInterval = 50

    local function showVerticalLine(x)
        local canvas = dialog.vbw.canvas_selection
        if not canvas.origin or canvas.origin.x ~= x or canvas.origin.y ~= 0 then
            canvas.origin = {x = x, y = 0}
            if profiler and profiler.active then profiler.count("canvas.move.selection") end
        end
        if not canvas.visible then
            if profiler and profiler.active then profiler.count("canvas.update.selection") end
            canvas:update()
            canvas.visible = true
        end
    end

    local function hideAdjacentResize()
        if not module.xypadpos.adjacentResize then return end
        module.xypadpos.adjacentResize = nil
        dialog.vbw.canvas_selection.visible = false
    end

    function module.cancelNoteDragScroll()
        if not noteDragScroll then return end
        noteDragScroll = nil
        host.tool:remove_timer(scrollDraggedNotes)
    end

    function module.timelineNavigationActive()
        return timelineDrag and timelineDrag.moving
    end

    function module.cancelTimelineDrag()
        if not timelineDrag then return end
        timelineDrag = nil
        module.xypadpos.loopslider = nil
    end

    function module.pianoKeyPressed(pitch)
        local gesture = pianoKeyGesture
        if pitch == nil or not gesture then return false end
        if gesture.selectPitch == pitch then return true end
        if gesture.notes then
            for _, note in ipairs(gesture.notes) do
                if note.pitch == pitch then return true end
            end
        end
        return false
    end

    local function refreshPianoKeyColor(pitch)
        if pitch == nil then return end
        local row = geometry.noteValue2GridRowOffset(pitch)
        if row then colors.setKeyboardKeyColor(row, false) end
    end

    local function releasePianoKey(gesture)
        local notes = gesture.notes
        gesture.notes = nil
        gesture.pitch = nil
        if notes then
            for _, note in ipairs(notes) do
                if note.release then note.release() end
                refreshPianoKeyColor(note.pitch)
            end
        end
        refreshPianoKeyColor(gesture.selectPitch)
    end

    function module.cancelPianoKeys()
        local gesture = pianoKeyGesture
        pianoKeyGesture = nil
        if gesture then releasePianoKey(gesture) end
    end

    function module.songScrubActive()
        return songScrub ~= nil
    end

    local function releaseScrubVoice(voice)
        voice.release()
        refreshPianoKeyColor(voice.note.note)
    end

    local function silenceScrub(voices)
        for key, voice in pairs(voices) do
            voices[key] = nil
            releaseScrubVoice(voice)
        end
        dialog.vbw.canvas_selection.visible = false
    end

    function module.cancelSongScrub()
        if not songScrub or songScrub.switchingPattern then return end
        silenceScrub(songScrub.voices)
        songScrub = nil
    end

    local function stopEditPreview()
        local voices = module.xypadpos.editPreview
        for key, release in pairs(voices) do
            voices[key] = nil
            release()
        end
    end

    function module.cancelGridPreview()
        stopEditPreview()
        local state = module.xypadpos
        if state.scrubButton then
            silenceScrub(state.preview)
            state.scrubButton, state.previewmode = nil, false
            session.refreshStates.refreshChordDetection = true
        end
    end

    function module.cancelNoteInteraction()
        module.finishNoteBrush()
        module.cancelNoteDragScroll()
        module.cancelPianoKeys()
        module.cancelTimelineDrag()
        module.cancelSongScrub()
        module.cancelGridPreview()
        if module.xypadpos.selectionRectangle and module.xypadpos.dragging then
            dialog.vbw.canvas_selection.visible = false
        end
        hideAdjacentResize()
        module.xypadpos = newMouseState()
    end

    function module.noteGestureActive()
        return module.xypadpos.gestureActive == true
    end

    function module.finishNoteBrush()
        local state = module.xypadpos
        if not state.brushPress then return end
        state.brushPress, state.brushStroke, state.gestureActive = nil, nil, false
        grid.finishFoldGesture()
    end

    local function refreshBrushNotes()
        session.refreshStates.refreshPianoRollNeeded = true
        session.refreshStates.refreshChordDetection = true
    end

    local function startNoteBrush(x, y)
        local pitch = geometry.gridOffset2NoteValue(y)
        if pitch == nil then return end
        local state = module.xypadpos
        local target = host.noteTarget()
        local context = host.phraseContext
        local instrument = controls.currentInstrument
        if target.isPhrase then
            instrument = context.phrase.instrument_column_visible and context.sample or 255
        end
        local line = geometry.computeAlignedGridSkipX(x + geometry.stepOffset)
        state.brushPress = true
        state.brushStroke = noteBrush.start(host.song, target, line, {
            pitch = pitch, length = controls.currentNoteLength, velocity = controls.currentNoteVelocity,
            endVelocity = controls.currentNoteEndVelocity, pan = controls.currentNotePan,
            delay = controls.currentNoteDelay, endDelay = controls.currentNoteEndDelay,
            instrument = instrument or 255,
        }, function()
            editor.setUndoDescription("Draw notes with Note Brush")
            if not target.isPhrase then
                host.song.transport.edit_mode = false
                session.pauseFollowPlayerWhileEditing()
            end
        end)
        if state.brushStroke then
            editor.pasteCursor = {line, pitch}
            if target.isPhrase then editor.jumpToNoteInPattern(line) end
            refreshBrushNotes()
        end
    end

    local function belowFoldRows(y)
        return y and geometry.foldedRows() and y >= geometry.noteRowTop(0)
    end

    local function foldSelectionRow(y)
        local visible = geometry.visibleNoteRows()
        return geometry.clamp(y, visible - geometry.gridHeight + 1, visible)
    end

    --refresh mouse cursor in pianorollColumns
    function module.updateCursor()
        local pianorollColumns = dialog.vbw["pianorollColumns"]
        local songView = geometry.songView
        local x = module.xypadpos.songPointerX
        local preview = songScrub or controls.checkMode("preview")
        if x and songView and songView.enabled() then
            local position = songView.positionAtX(x, pianorollColumns.width)
            local slot = position and songView.slotAt(position)
            if not slot or (slot.index ~= host.song.selected_sequence_index and not preview) then
                pianorollColumns.cursor = "default"
                return
            end
        end
        if belowFoldRows(module.xypadpos.gridPointerY) then
            pianorollColumns.cursor = (preview or module.xypadpos.previewmode) and "play" or "default"
            return
        end
        local setCursor = nil

        --cursor per mode
        if preview then
            setCursor = "play"
        elseif controls.checkMode("pen") then
            setCursor = "pencil"
        else
            setCursor = "default"
        end

        if not songScrub and module.xypadpos.mouseCursor then
            setCursor = module.xypadpos.mouseCursor
        end

        pianorollColumns.cursor = setCursor
    end

    local function noteResizeEdge(note, button, x, visibleLines, isRetrigger)
        if isRetrigger then return end
        local left = preferences.resizeNotesFromLeftEdge and preferences.resizeNotesFromLeftEdge.value
            and note.step >= 1
        local endDelay = host.noteTarget().columns.delay_column_visible and (note.end_dly or 0) or 0
        local right = note.step + note.len - 1 + endDelay / 0x100 <= visibleLines
        local zone = preferences.clickAreaSizeForScalingPx.value
        if left then zone = math.min(zone, button.width / 3) end
        if left and x <= button.origin.x + zone then return "left" end
        if right and x >= button.origin.x + button.width - zone then return "right" end
    end

    local function snapResizeDelay(position)
        local delay = position % 256
        local snap = math.floor(256 / 100 * preferences.snapToGridSize.value)
        if delay > 256 - snap then return position + 256 - delay end
        if delay < snap then return position - delay end
        return position
    end

    local function leftResizeDelta(drag, pointerLine, minGridStep)
        local movement = math.floor((pointerLine - drag.pointerLine) * 0x100 + 0.5)
        local start = drag.start + movement
        if movement ~= 0 then
            if input.modifier.keyAlt and host.noteTarget().columns.delay_column_visible then
                start = snapResizeDelay(start)
            else
                if drag.length % minGridStep ~= 0 then minGridStep = 1 end
                local step = minGridStep * 0x100
                start = geometry.snapDown(start + step / 2, step)
            end
        end
        return start - drag.start - drag.applied
    end

    local function shouldMoveFromResize(state, pointerRow)
        if state.scaling or state.distanceblock then return false end
        local startRow = math.floor(state.y)
        return startRow > math.floor(pointerRow + 0.5) or startRow < math.floor(pointerRow - 0.5)
    end

    local function boundaryOf(note, edge, delayVisible)
        if edge == "left" then return (note.line - 1) * 256 + (delayVisible and note.dly or 0) end
        return (note.line - 1 + note.len) * 256 + (delayVisible and note.end_dly or 0)
    end

    local function resizeTimingIsEditable(note, target)
        local function cut(value) return value >= 192 and value <= 207 end
        local _, tickDelay = geometry.noteStartDelay(note.vel, note.pan, note.dly, target)
        return not tickDelay
            and not (target.columns.volume_column_visible and (cut(note.vel) or cut(note.end_vel)))
            and not (target.columns.panning_column_visible and cut(note.pan))
    end

    local function beginAdjacentResize(anchor, boundary, pointerLine, target)
        local ends, starts, notes = {}, {}, {}
        local delayVisible = target.columns.delay_column_visible
        local anchorMatched, lower, upper = false, 0, target.numberOfLines * 256
        for _, note in ipairs(selection.noteSelection) do
            local ending = boundaryOf(note, "right", delayVisible) == boundary
            local starting = boundaryOf(note, "left", delayVisible) == boundary
            if (ending or starting) and resizeTimingIsEditable(note, target) then
                if ending then
                    ends[#ends + 1] = note
                    lower = math.max(lower, note.line * 256)
                else
                    starts[#starts + 1] = note
                    upper = math.min(upper, (note.line + note.len - 1) * 256 - 1)
                end
                notes[#notes + 1] = note
                anchorMatched = anchorMatched or note == anchor
            end
        end
        if not anchorMatched or #ends == 0 or #starts == 0 then return end
        return {
            ends = ends, starts = starts, notes = notes, lower = lower, upper = upper, delayVisible = delayVisible,
            boundary = boundary, startBoundary = boundary, pointerLine = pointerLine,
        }
    end

    local function currentGridNote(note)
        return grid.findNoteAt(note.line - geometry.stepOffset, grid.noteRowForIndex(note.note), note.column)
    end

    local function moveAdjacentBoundary(drag, pointerLine, minGridStep)
        local desired = drag.startBoundary + math.floor((pointerLine - drag.pointerLine) * 256 + 0.5)
        if desired == drag.boundary then return end
        if input.modifier.keyAlt and drag.delayVisible then
            desired = geometry.clamp(snapResizeDelay(desired), drag.lower, drag.upper)
        else
            for _, note in ipairs(drag.notes) do
                if note.len % minGridStep ~= 0 then
                    minGridStep = 1
                    break
                end
            end
            local quantum = minGridStep * 256
            local origin = geometry.snapDown(drag.startBoundary, 256)
            local lower = math.ceil((drag.lower - origin) / quantum) * quantum + origin
            local upper = geometry.snapDown(drag.upper - origin, quantum) + origin
            if minGridStep > 1 and lower >= upper then
                quantum = 256
                lower = math.ceil(drag.lower / quantum) * quantum
                upper = geometry.snapDown(drag.upper, quantum)
            end
            if lower > upper then return end
            desired = geometry.clamp(
                geometry.snapDown(desired - origin + quantum / 2, quantum) + origin, lower, upper)
        end
        if desired == drag.boundary or desired == drag.rejectedBoundary then return end
        local notes = {}
        for _, edges in ipairs({drag.ends, drag.starts}) do
            for i, note in ipairs(edges) do
                local current = currentGridNote(note)
                if not current then return end
                edges[i] = current
                notes[#notes + 1] = current
            end
        end
        if not session.editDraggedNotes(editor.resizeAdjacentNotes, drag.ends, drag.starts, desired) then
            drag.rejectedBoundary = desired
            return
        end
        drag.boundary, drag.rejectedBoundary, drag.notes = desired, nil, notes
        return notes
    end

    local function updateAdjacentResize(state, shift, val_x, minGridStep)
        local pointerLine = val_x + geometry.stepOffset
        local lastPointer = state.edgePointer
        state.edgePointer = pointerLine
        local anchor = selection.noteSelection[state.selection_key]
        if not anchor then return end
        local target = host.noteTarget()
        local boundary = boundaryOf(anchor, state.edgeResize, target.columns.delay_column_visible)
        if shift then
            if not state.adjacentResize and state.adjacentBoundaryChecked ~= boundary then
                state.adjacentResize = beginAdjacentResize(anchor, boundary, lastPointer, target)
                state.adjacentBoundaryChecked = boundary
            end
            if state.adjacentResize then
                state.duplicate, state.distanceblock = false, false
                state.scaling, state.mouseCursor = true, "resize_horizontal"
                return true, moveAdjacentBoundary(state.adjacentResize, pointerLine, minGridStep)
            end
        else
            state.adjacentBoundaryChecked = nil
            if state.adjacentResize then
                hideAdjacentResize()
                if state.leftResize then
                    state.leftResize = {pointerLine = lastPointer, start = boundary, length = anchor.len, applied = 0}
                else
                    state.nx = anchor.step
                    state.rightResizeOffset = boundary / 256 - lastPointer + 1
                end
            end
        end
    end

    local function refreshAdjacentResizeLine()
        local drag = module.xypadpos.adjacentResize
        if not drag then return end
        local width = dialog.vbw.pianorollColumns.width
        local x = geometry.lineToX(drag.boundary / 256 - geometry.stepOffset, geometry.pixelsPerLine(width))
        if x >= 0 and x <= width then
            showVerticalLine(x)
        else
            dialog.vbw.canvas_selection.visible = false
        end
    end

    function module.updateResizeShift(shift)
        local state = module.xypadpos
        if not (state.gestureActive and state.scalemode and state.edgeResize) then return end
        updateAdjacentResize(state, shift, state.edgePointer - geometry.stepOffset, geometry.computeAlignedGridSkipX())
        refreshAdjacentResizeLine()
    end

    local function previewEditedNotes(notes, restart)
        local state = module.xypadpos
        if restart then stopEditPreview() end
        local wanted, newVoices = {}, {}
        for _, note in ipairs(notes) do
            local voice = previewModule.resolveVoice(host.song, note.note, note.ins)
            if voice and not wanted[voice.key] then
                wanted[voice.key] = true
                if not state.editPreview[voice.key] then
                    newVoices[#newVoices + 1] = {voice = voice, velocity = note.vel}
                end
            end
        end
        for key, release in pairs(state.editPreview) do
            if not wanted[key] then
                state.editPreview[key] = nil
                release()
            end
        end
        for _, entry in ipairs(newVoices) do
            local release = previewModule.holdVoice(entry.voice, entry.velocity, true)
            if release then
                state.editPreview[entry.voice.key] = release
                state.lastmousepreviewtime = os.clock()
            end
        end
    end

    local function noteClick(note, edge)
        local state = module.xypadpos
        state.disabled = {}
        state.leftClick = true
        state.selection_key = selection.noteInSelection(note)
        state.idx = note.idx
        state.lastx = -1
        state.nx = note.step
        state.ny = geometry.noteValue2GridRowOffset(note.note, true)
        state.nvel = note.vel
        state.nc = note.column
        state.nlen = note.len
        state.previewmode = false
        state.scaling = false
        state.dragging = false
        state.scalemode = edge ~= nil
        state.resetscale = false
        state.wasnewnote = false
        state.notemode = true
        state.lastval = nil
        state.duplicate = (input.modifier.keyShift or input.modifier.keyControl) and not input.modifier.keyAlt
        state.time = os.clock()

        previewEditedNotes({note})
        if #selection.noteSelection > 0 and input.modifier.keyControl and not edge then
            selection.updateNoteSelection(note, note)
        elseif host.isPhraseMode() and input.modifier.keyShift and not edge then
            selection.updateNoteSelection(note, false)
        else
            selection.updateNoteSelection(note, "note")
        end
        state.selection_key = selection.noteInSelection(note)
    end

    --will be called, when an empty grid button was clicked
    local function pianoGridClick(x, y, released)
        local pitch = geometry.gridOffset2NoteValue(y)
        if pitch == nil and (released or controls.checkMode("pen") or controls.checkMode("preview")) then return end
        local outside = false
        local noteDrawn = {}

        --just allow selection, deselect notes, when pos is outside the grid
        if x + geometry.stepOffset < 1 or x + geometry.stepOffset > host.noteTarget().numberOfLines then
            outside = true
        end

        if not released then
            --deselect current notes, when outside was clicked
            if outside and #selection.noteSelection > 0 then
                selection.updateNoteSelection(nil, true)
            end
            module.xypadpos.nx = x
            module.xypadpos.ny = y
            module.xypadpos.nvel = controls.currentNoteVelocity
            module.xypadpos.nc = nil
            module.xypadpos.preview = {}
            module.xypadpos.previewmode = false
            module.xypadpos.removemode = false
            module.xypadpos.scalemode = false
            module.xypadpos.resetscale = false
            module.xypadpos.notemode = false
            module.xypadpos.dragging = false
            module.xypadpos.time = os.clock()
            if controls.checkMode("preview") then
                module.xypadpos.previewmode = true
                module.xypadpos.leftClick = true
                session.refreshStates.refreshChordDetection = true
            elseif controls.checkMode("pen") then
                local state = module.xypadpos
                state.moveNewNote = preferences.dragNewNoteMode and preferences.dragNewNoteMode.value == 2
                state.scalemode = not state.moveNewNote
                state.wasnewnote = true
                state.notemode = state.scalemode
                if state.scalemode then
                    if preferences.resetNoteSizeOnNoteDraw.value then
                        state.resetscale = true
                    else
                        state.nx = state.nx - controls.currentNoteLength
                    end
                end
            else
                module.xypadpos.notemode = false
                module.xypadpos.leftClick = true
            end
            return
        end

        --dont do anything, when position is outside pattern
        if outside then
            return
        end

        if released then
            --set paste cursor
            editor.pasteCursor = { x + geometry.stepOffset, pitch }
            if host.isPhraseMode() then editor.jumpToNoteInPattern(x + geometry.stepOffset) end

            if controls.checkMode("pen") then
                local steps = host.noteTarget().numberOfLines
                local last_note_value
                local column
                local note_value
                local notesOnLine
                local note_data
                local new_note_data
                local drewNote = false
                local moveNewNote = module.xypadpos.moveNewNote
                --move x by stepoffset, aligned to the grid
                x = geometry.computeAlignedGridSkipX(x + geometry.stepOffset)
                --check if current note length is too long for pattern size, reduce len if needed
                if x + controls.currentNoteLength > steps then
                    controls.currentNoteLength = steps - x + 1
                    session.refreshStates.refreshControls = true
                end
                --disable edit mode because of side effects
                if not host.isPhraseMode() then host.song.transport.edit_mode = false end
                --when currentNoteDelay or currentNoteEndDelay is used, recalculate them
                if controls.currentNoteDelay > 0 and controls.currentNoteEndDelay == 0 then
                    controls.currentNoteEndDelay = 0x100 - controls.currentNoteDelay
                    controls.currentNoteLength = controls.currentNoteLength - 1
                    controls.currentNoteDelay = 0
                elseif controls.currentNoteDelay > 0 and controls.currentNoteEndDelay > 0 then
                    controls.currentNoteEndDelay = controls.currentNoteEndDelay - controls.currentNoteDelay
                    controls.currentNoteDelay = 0
                    if controls.currentNoteEndDelay < 0 then
                        controls.currentNoteEndDelay = 0x100 + controls.currentNoteEndDelay
                        controls.currentNoteLength = controls.currentNoteLength - 1
                    end
                end
                --fix, when note gets shorter than one
                if controls.currentNoteLength < 1 then
                    controls.currentNoteLength = 1
                    controls.currentNoteEndDelay = 0
                    controls.currentNoteDelay = 0
                end
                local phraseMode = host.isPhraseMode()
                local context = host.phraseContext
                local sample = context and context.phrase.instrument_column_visible and context.sample or 255
                local useChord = input.isChordPenMode()
                local chord = useChord and chordStamping.chordPainter or chordStamping.singleNote
                for cidx = 1, #chord do
                    notesOnLine = {}
                    note_value = pitch + chord[cidx]
                    if useChord then note_value = editor.modifyNoteValueChord(note_value, last_note_value) end
                    if note_value >= 0 and note_value < 120 and not noteDrawn[note_value] then
                        last_note_value = note_value
                        --prevent duplicate notes
                        noteDrawn[note_value] = true
                        --pre check if there is enough space
                        column = pattern.returnColumnWhenEnoughSpaceForNote(host.song, x, controls.currentNoteLength, controls.currentNoteDelay,
                            controls.currentNoteEndDelay)
                        --no column found
                        if column == nil then
                            if moveNewNote and drewNote then break end
                            return false
                        end
                        --
                        editor.setUndoDescription("Draw a note ...")
                        --new note on first column, only when only 1 note will being drawn
                        if not phraseMode and preferences.sortNewNotesMode.value == 2 and #chord == 1 then
                            --save all notes on current line and remove them
                            for key in pairs(grid.noteData) do
                                note_data = grid.noteData[key]
                                if note_data.line == x then
                                    table.insert(notesOnLine, note_data)
                                    editor.removeNoteInPattern(host.song, note_data.column, note_data.line, note_data.len)
                                end
                            end
                            --sort notes by column
                            table.sort(notesOnLine, function(a, b)
                                return a.column < b.column
                            end)
                        end
                        --add new note, so its the first one on line, better for legato porta
                        column = pattern.returnColumnWhenEnoughSpaceForNote(host.song, x, controls.currentNoteLength, controls.currentNoteDelay,
                            controls.currentNoteEndDelay)
                        --
                        if not module.xypadpos.nc then
                            module.xypadpos.nc = column
                        end
                        --
                        --create note data table
                        new_note_data = {
                            idx = grid.noteKey(x - geometry.stepOffset, grid.noteRowForIndex(note_value), column),
                            line = x,
                            step = x - geometry.stepOffset,
                            note = note_value,
                            vel = controls.currentNoteVelocity,
                            end_vel = controls.currentNoteEndVelocity,
                            dly = controls.currentNoteDelay,
                            end_dly = controls.currentNoteEndDelay,
                            pan = controls.currentNotePan,
                            len = controls.currentNoteLength,
                            column = column,
                            ins = phraseMode and sample or controls.currentInstrument
                        }
                        new_note_data.noteoff = pattern.writeNote(host.song, new_note_data)
                        if not phraseMode and preferences.sortNewNotesMode.value == 3 then
                            --save all notes on current line and remove them
                            for key in pairs(grid.noteData) do
                                note_data = grid.noteData[key]
                                if note_data.line == x then
                                    table.insert(notesOnLine, note_data)
                                    editor.removeNoteInPattern(host.song, note_data.column, note_data.line, note_data.len)
                                end
                            end
                            table.insert(notesOnLine, new_note_data)
                            editor.removeNoteInPattern(host.song, new_note_data.column, new_note_data.line, new_note_data.len)
                            --sort notes by pitch
                            table.sort(notesOnLine, function(a, b)
                                return a.note < b.note
                            end)
                        end
                        --add other notes on this line back
                        for i = 1, #notesOnLine do
                            note_data = notesOnLine[i]
                            column = pattern.returnColumnWhenEnoughSpaceForNote(
                                host.song, note_data.line,
                                note_data.len,
                                note_data.dly,
                                note_data.end_dly
                            )
                            if column then
                                note_data.column = column
                            end
                            note_data.noteoff = pattern.writeNote(host.song, note_data)
                        end
                        if phraseMode or preferences.sortNewNotesMode.value ~= 3 then
                            notesOnLine[#notesOnLine + 1] = new_note_data
                        end
                        grid.reindexNotes(notesOnLine)
                        --clear selection and add new note as new selection
                        selection.updateNoteSelection(new_note_data,
                            (moveNewNote and not drewNote) or cidx == 1)
                        drewNote = true
                    else
                        controls.showStatus(
                            "Some notes are outside the valid range or have already been drawn. These notes were skipped.")
                    end
                end
                if moveNewNote and not drewNote then return false end
                --trigger new notes
                previewEditedNotes(selection.noteSelection)
                session.refreshStates.refreshPianoRollNeeded = true
                session.refreshStates.refreshChordDetection = true
                return drewNote
            else
                --deselect selected notes
                if #selection.noteSelection > 0 then
                    if not input.modifier.keyShift then
                        selection.updateNoteSelection(nil, true)
                        editor.jumpToNoteInPattern(x + geometry.stepOffset)
                    end
                elseif preferences.resetVolPanDlyControlOnClick.value then
                    editor.jumpToNoteInPattern(x + geometry.stepOffset)
                    --nothing selected reset vol, pan and dly
                    controls.currentNoteVelocity = 255
                    controls.currentNotePan = 255
                    controls.currentNoteDelay = 0
                    controls.currentNoteEndDelay = 0
                    previewModule.currentNoteVelocityPreview = 127
                    controls.currentNoteEndVelocity = 255
                    session.refreshStates.refreshControls = true
                else
                    editor.jumpToNoteInPattern(x + geometry.stepOffset)
                end
            end
        end
    end

    local function startTimelineNavigation(button, songMode, position)
        local timeline = dialog.vbw.timelinemousecontrol
        local start = (songMode and geometry.songView.start or geometry.stepOffset) + geometry.horizontalPhase
        local span = geometry.horizontalSpan()
        timelineDrag = {button = button, view = timeline,
            x = position.x, y = position.y, span = span, songMode = songMode,
            anchor = start + position.x / timeline.width * span}
    end

    local function moveTimeline(drag, position)
        local dx, dy = position.x - drag.x, position.y - drag.y
        if not drag.moving then
            if math.max(math.abs(dx), math.abs(dy)) < 3 then return end
            drag.moving = true
        end
        local songView = geometry.songView
        local steps = drag.songMode and songView.total or host.noteTarget().numberOfLines
        local minSpan = math.ceil(geometry.gridWidth * defaultPreferences.gridXZoomMin)
        local maxSpan = math.ceil(geometry.gridWidth * geometry.maxHorizontalZoom(steps))
        local span = geometry.clamp(drag.span * 2 ^ (-dy / 120), minSpan, maxSpan)
        local start = drag.anchor - position.x / drag.view.width * span
        local previousStart = (drag.songMode and songView.start or geometry.stepOffset) + geometry.horizontalPhase
        local previousSpan = geometry.horizontalSpan()
        geometry.continuousHorizontalZoom = true
        preferences.gridXZoom.value = span / geometry.gridWidth
        if drag.songMode then
            songView.setStart(start)
            start = songView.viewportStart()
        else
            geometry.setHorizontalStart(start, steps)
            start = geometry.stepOffset + geometry.horizontalPhase
        end
        local zoomChanged = previousSpan ~= geometry.horizontalSpan()
        if previousStart ~= start or zoomChanged then
            dialog.syncStepScrollbar(steps, span, start)
            session.refreshStates.refreshPianoRollNeeded = true
            if zoomChanged then session.refreshStates.updateGridCanvas = true end
            session.refreshStates.refreshTimeline = true
        end
    end

    local function clickTimeline(x, songMode, loopGesture)
        local timeline = dialog.vbw.timelinemousecontrol
        if songMode then
            local songView = geometry.songView
            local position = songView.positionAtX(x, timeline.width)
            local slot = position and songView.slotAt(position)
            if not slot or songView.activateAt(position) then return end
            if not loopGesture then
                editor.jumpToNoteInPattern(position - slot.start + 1, true)
                return
            end
        end
        if loopGesture then timelineDrag = {button = "left"} end
        dialog.setTimelineSliderPosition(x)
    end

    --handle navigation and loop gestures on the timeline
    function module.handleTimelineMouse(event)
        if not host.canEditNotes() then
            module.cancelTimelineDrag()
            return event
        end
        local transport = host.song.transport
        local songView = geometry.songView
        local songMode = songView and songView.enabled()
        local flags = event.button_flags
        local button = event.button
        if not button and flags then
            if flags.middle then button = "middle"
            elseif flags.left then button = "left" end
        end
        if timelineDrag then
            if event.type == "up" and (event.button == timelineDrag.button or not event.button) then
                local drag = timelineDrag
                module.cancelTimelineDrag()
                if drag.button == "left" and drag.span and not drag.moving and drag.songMode == songMode then
                    clickTimeline(drag.x, songMode, false)
                end
                return
            end
            if (event.type == "move" or event.type == "enter") and flags and not flags[timelineDrag.button] then
                module.cancelTimelineDrag()
            elseif (event.type == "drag" or (event.type == "move" and timelineDrag.span))
                and button == timelineDrag.button then
                if timelineDrag.span then
                    if timelineDrag.songMode ~= songMode then module.cancelTimelineDrag()
                    else moveTimeline(timelineDrag, event.position) end
                else
                    dialog.setTimelineSliderPosition(event.position.x)
                end
                return
            end
        end
        if not timelineDrag and event.type == "drag" and button == "middle" then
            startTimelineNavigation(button, songMode, event.position)
            return
        end
        if event.type == "down" then
            if button ~= "left" and button ~= "middle" then return event end
            module.cancelTimelineDrag()
            if button == "left" and (input.modifier.keyControl or input.modifier.keyShift) then
                clickTimeline(event.position.x, songMode, true)
            else
                startTimelineNavigation(button, songMode, event.position)
            end
            return
        end
        if event.type == "drag" or event.type == "up" then return event end
        if event.type == "double" and event.button and event.button ~= "left" then return event end
        if event.type == "double" then module.cancelTimelineDrag() end
        if songMode and event.type == "double" then
            local slot = songView.activeSlot()
            if not slot then return end
            geometry.resetHorizontalViewport()
            preferences.gridXZoom.value = geometry.maxHorizontalZoom(slot.length)
            songView.setStart(slot.start)
            dialog.syncStepScrollbar(songView.total, songView.visibleLines(), songView.start)
            session.refreshStates.refreshPianoRollNeeded = true
            session.refreshStates.updateGridCanvas = true
            session.refreshStates.refreshTimeline = true
            return
        end
        local steps = songMode and songView.total or host.noteTarget().numberOfLines
        local dynMaxZoom = geometry.maxHorizontalZoom(steps)
        local amount = 0.05
        local oldSpan, oldPhase = geometry.horizontalSpan(), geometry.horizontalPhase
        local previousZoom = preferences.gridXZoom.value
        if event.type == "double" then
            if host.isPhraseMode() then
                geometry.resetHorizontalViewport()
                preferences.gridXZoom.value = previousZoom == 1 and dynMaxZoom or 1
            elseif transport.loop_pattern == true then
                transport.loop_pattern = false
            else
                if not dialog.vbw.blockloop.visible then
                    geometry.resetHorizontalViewport()
                    if preferences.gridXZoom.value ~= 1 then
                        preferences.gridXZoom.value = 1
                    else
                        preferences.gridXZoom.value = dynMaxZoom
                    end
                    session.refreshStates.refreshAfterPreferencesClose = true
                else
                    module.xypadpos.loopslider = nil
                    transport.loop_block_enabled = false
                    if transport.loop_sequence_start > 0 then
                        transport.loop_sequence_range = {}
                    end
                end
            end
        elseif event.direction == "down" or (type(event.direction) == "number" and event.direction > 0) then
            preferences.gridXZoom.value = geometry.clamp(preferences.gridXZoom.value + amount, defaultPreferences.gridXZoomMin,
                dynMaxZoom)
            session.refreshStates.refreshAfterPreferencesClose = true
            --end
        elseif event.direction == "up" or (type(event.direction) == "number" and event.direction < 0) then
            preferences.gridXZoom.value = geometry.clamp(preferences.gridXZoom.value - amount, defaultPreferences.gridXZoomMin,
                dynMaxZoom)
            session.refreshStates.refreshAfterPreferencesClose = true
        end
        local phraseMode = host.isPhraseMode()
        local zoomChanged = preferences.gridXZoom.value ~= previousZoom or geometry.horizontalPhase ~= oldPhase
        if phraseMode or songMode then
            session.refreshStates.refreshAfterPreferencesClose = false
            if zoomChanged then
                session.refreshStates.refreshPianoRollNeeded = true
                session.refreshStates.updateGridCanvas = true
                session.refreshStates.refreshTimeline = true
            end
        end
        --set new max for stepslider
        if zoomChanged or (not phraseMode and session.refreshStates.refreshAfterPreferencesClose) then
            local span = geometry.horizontalSpan()
            local mouseRel = event.position.x / dialog.vbw.timelinemousecontrol.width
            local base = songMode and songView.start or geometry.stepOffset
            if geometry.continuousHorizontalZoom then
                dialog.setHorizontalScrollStart(base + oldPhase + mouseRel * (oldSpan - span))
                return
            end
            local newStepOffset = base + math.floor(oldPhase + mouseRel * oldSpan) - math.floor(mouseRel * span)
            if songMode then
                songView.setStart(newStepOffset)
                dialog.syncStepScrollbar(songView.total, span, songView.start)
            else
                dialog.setScrollbarMax(steps, span, dialog.stepSlider)
                dialog.setScrollbarValue(newStepOffset, dialog.stepSlider)
            end
        end
    end

    --handle scroll wheel value boxes
    function module.handleScrollWheel(event)
        if not host.canEditNotes() then return event end
        local songView = geometry.songView
        if songView and songView.enabled() and (event.direction == "left" or event.direction == "right") then
            local direction = event.direction == "left" and -1 or 1
            dialog.scrollHorizontalLines(direction * preferences.scrollWheelSpeed.value)
            return
        end
        local mouseXPosition
        --when a scroll event has occurred on canvas also send x position of the mouse to key handler for zooming
        if #event.hover_views > 0 then
            for _, hoverView in ipairs(event.hover_views) do
                if hoverView.id == "canvas" then
                    mouseXPosition = event.position.x
                    break
                end
            end
        end
        if host.isPhraseMode() then
            local direction = event.direction
            local horizontal = direction == "left" or direction == "right"
            local delta = (direction == "up" or direction == "left") and -1 or 1
            local modifiers = event.modifier_flags or {}
            local zoomModifier = preferences.swapCtrlAlt.value and modifiers.alt
                or (not preferences.swapCtrlAlt.value and modifiers.control)
            if zoomModifier and mouseXPosition and not horizontal then
                return module.handleTimelineMouse({direction = delta, position = {x = mouseXPosition}})
            end
            if not horizontal and #selection.noteSelection > 0 and not zoomModifier then
                input.updateModifiers(modifiers)
                if input.modifier.keyAlt or input.modifier.keyShift then
                    input.handleKeyEvent({name = delta < 0 and "scrollup" or "scrolldown"}, mouseXPosition)
                    return
                end
            end
            if horizontal or modifiers.shift then
                dialog.scrollHorizontalLines(delta * preferences.scrollWheelSpeed.value)
            else
                local slider = dialog.noteSlider
                dialog.setScrollbarValue(slider.value + delta * preferences.scrollWheelSpeed.value, slider)
            end
            return
        end
        if event.direction == "up" then
            input.handleKeyEvent({ name = "scrollup" }, mouseXPosition)
        elseif event.direction == "down" then
            input.handleKeyEvent({ name = "scrolldown" }, mouseXPosition)
        elseif event.direction == "left" then
            input.handleKeyEvent({ name = "scrollup" }, mouseXPosition)
        elseif event.direction == "right" then
            input.handleKeyEvent({ name = "scrolldown" }, mouseXPosition)
        end
    end

    local function pianoPitchUnderMouse(event)
        for _, view in ipairs(event.hover_views) do
            local row = view.id:match("^k(%d+)$")
            if row then return geometry.gridOffset2NoteValue(tonumber(row)) end
        end
    end

    local function pianoPitchForDrag(y)
        local row = geometry.pianoKeyRowAtY(y)
        local edgeRow = geometry.clamp(row, 1, geometry.visibleNoteRows())
        if row ~= edgeRow then
            local slider = dialog.noteSlider
            local lastValue = slider.max - slider.pagestep
            if lastValue <= slider.min then return end
            local value = geometry.clamp(slider.value + edgeRow - row, slider.min, lastValue)
            if value ~= slider.value then dialog.setScrollbarValue(value, slider) end
        end
        return geometry.gridOffset2NoteValue(edgeRow)
    end

    function module.handlePianoKeys(event)
        if event.type == "wheel" then return module.handleScrollWheel(event) end
        local gesture = pianoKeyGesture
        local leftHeld = event.button_flags and event.button_flags.left
        if not host.canEditNotes()
            or (event.type == "exit" and gesture and gesture.selectPitch ~= nil)
            or ((event.type == "enter" or event.type == "exit") and leftHeld == false) then
            module.cancelPianoKeys()
            return event
        end
        local button = event.button
        if not button and leftHeld then button = "left" end
        if button ~= "left" then return event end

        if event.type == "double" and gesture then return end
        if event.type == "up" then
            if gesture and gesture.selectPitch ~= nil and gesture.selectPitch == pianoPitchUnderMouse(event) then
                input.selectNotesAtPitch(gesture.selectPitch, gesture.additive)
            end
            module.cancelPianoKeys()
            return
        end

        local pitch
        if event.type == "down" or event.type == "double" then
            module.cancelPianoKeys()
            pitch = pianoPitchUnderMouse(event)
            if pitch == nil then return event end
            input.updatePointerModifiers(event.modifier_flags)
            gesture = {}
            pianoKeyGesture = gesture
            if input.modifier.keyControl then
                gesture.selectPitch = pitch
                gesture.additive = input.modifier.keyShift
                refreshPianoKeyColor(pitch)
                return
            end
        elseif event.type == "drag" and gesture and gesture.selectPitch == nil then
            pitch = pianoPitchForDrag(event.position.y)
        else
            return event
        end

        if gesture and gesture.selectPitch == nil and pitch ~= gesture.pitch then
            releasePianoKey(gesture)
            gesture.pitch = pitch
            if pitch ~= nil then
                gesture.notes = {}
                for _, notePitch in ipairs(input.pianoPreviewPitches(pitch, pitch == 0 and 1 or -1)) do
                    local release = previewModule.holdPianoKey(host.song, notePitch)
                    gesture.notes[#gesture.notes + 1] = {pitch = notePitch, release = release}
                    refreshPianoKeyColor(notePitch)
                end
            end
        end
    end

    local function drawSelectionRectangle(x, y, addToSelection)
        local state = module.xypadpos
        if geometry.foldedRows() then
            y = foldSelectionRow(y)
        end
        local canvas = dialog.vbw.canvas_selection
        state.x, state.y = x, y
        if not canvas.visible and (not canvas.origin or canvas.origin.x ~= 0 or canvas.origin.y ~= 0) then
            canvas.origin = {x = 0, y = 0}
            if profiler and profiler.active then profiler.count("canvas.move.selection") end
        end
        if profiler and profiler.active then profiler.count("canvas.update.selection") end
        canvas:update()
        canvas.visible = true
        selection.selectRectangle(x, y, state.nx, state.ny, addToSelection)
        state.dragging = true
    end

    local function transposeDraggedNotes(rowDelta)
        local foldMode = geometry.foldedRows() and "rows" or nil
        return session.editDraggedNotes(editor.transposeSelectedNotes, rowDelta, nil, true, foldMode)
    end

    local function duplicateForDrag()
        local state = module.xypadpos
        local originalSelection, originalKey, originalIdx = selection.noteSelection, state.selection_key, state.idx
        local clickedNote = input.modifier.keyControl and grid.noteData[originalIdx]
        if clickedNote then
            local dragSelection = {}
            if not selection.noteInSelection(clickedNote) then
                for i, note in ipairs(originalSelection) do dragSelection[i] = note end
            end
            dragSelection[#dragSelection + 1] = clickedNote
            selection.noteSelection = dragSelection
            state.idx = nil
        end
        state.duplicate = false
        if editor.duplicateSelectedNotes(0) then return true end
        selection.noteSelection = originalSelection
        state.selection_key, state.idx = originalKey, originalIdx
        state.duplicateFailed = true
        stopEditPreview()
        return false
    end

    local function moveDraggedNotes(val_x, val_y, minGridStep)
        local state = module.xypadpos
        local quickRefresh, forceFullRefresh
        if input.modifier.keyAlt and controls.isDelayColumnActive(host.song, true) then
            local v = math.floor((val_x - state.x) * 0x100)
            if v ~= 0 then
                quickRefresh = true
                v = session.editDraggedNotes(editor.moveSelectedNotesByMicroSteps, v, input.modifier.keyShift)
                if v ~= false then
                    state.x = state.x + (v / 0x100)
                end
            end
        else
            state.x = math.floor(state.x)
            state.y = math.floor(state.y)
            if state.x - math.floor(val_x) > (minGridStep - 1) and math.floor(val_x) ~= state.lastx then
                if state.duplicate then
                    if not duplicateForDrag() then return end
                    forceFullRefresh = true
                end
                for d = geometry.snapDown(math.abs(state.x - math.floor(val_x)), minGridStep), 1, -1 do
                    quickRefresh = true
                    if session.editDraggedNotes(editor.moveSelectedNotes, -d) then
                        state.x = state.x - d
                        break
                    end
                end
                state.lastx = math.floor(val_x)
            elseif state.x - math.floor(val_x) < -(minGridStep - 1) and math.floor(val_x) ~= state.lastx then
                if state.duplicate then
                    if not duplicateForDrag() then return end
                    forceFullRefresh = true
                end
                for d = geometry.snapDown(math.abs(state.x - math.floor(val_x)), minGridStep), 1, -1 do
                    quickRefresh = true
                    if session.editDraggedNotes(editor.moveSelectedNotes, d) then
                        state.x = state.x + d
                        break
                    end
                end
                state.lastx = math.floor(val_x)
            end
        end
        local rowDelta = math.floor(val_y + 0.1) - math.floor(state.y)
        if rowDelta >= 0 then rowDelta = math.max(0, math.floor(val_y - 0.1) - math.floor(state.y)) end
        if rowDelta ~= 0 then
            if state.duplicate then
                if not duplicateForDrag() then return end
                forceFullRefresh = true
            end
            local direction = rowDelta < 0 and -1 or 1
            for d = math.abs(rowDelta), 1, -1 do
                local delta = d * direction
                if transposeDraggedNotes(delta) then
                    state.y = math.floor(state.y) + delta
                    quickRefresh = true
                    previewEditedNotes(selection.noteSelection)
                    break
                end
            end
        end
        return quickRefresh, forceFullRefresh
    end

    local function redrawDraggedNotes(quickRefresh, forceFullRefresh, resizedNeighbors)
        if quickRefresh and #selection.noteSelection > 0 then grid.startDragMeasurement() end
        local state = module.xypadpos
        if forceFullRefresh then
            session.refreshStates.blockLineModifier = false
            grid.fillPianoRoll()
            local dragNote = selection.noteSelection[state.selection_key]
            if dragNote then state.idx = dragNote.idx end
        elseif quickRefresh then
            local dragNote = grid.noteData[state.idx]
            grid.redrawNotes(resizedNeighbors or selection.noteSelection)
            if dragNote then state.idx = dragNote.idx end
        end
    end

    local function dragScrollTargets(xDirection, yDirection)
        local nextX, nextY
        if xDirection ~= 0 then
            local songView = geometry.songView
            if songView and songView.enabled() then
                local width = dialog.vbw.pianorollColumns.width
                nextX = songView.dragScrollStart(xDirection < 0 and -1 or width, width)
            elseif geometry.continuousHorizontalZoom then
                local start = geometry.stepOffset + geometry.horizontalPhase
                local target = host.noteTarget()
                local value = geometry.clamp(start + xDirection, 0,
                    math.max(0, target.numberOfLines - geometry.horizontalSpan()))
                if value ~= start then nextX = value end
            else
                local slider = dialog.stepSlider
                local value = geometry.clamp(slider.value + xDirection, slider.min, slider.max - slider.pagestep)
                if value ~= slider.value then nextX = value end
            end
        end
        if yDirection ~= 0 then
            local slider = dialog.noteSlider
            local value = geometry.clamp(slider.value + yDirection, slider.min, slider.max - slider.pagestep)
            if value ~= slider.value then nextY = value end
        end
        return nextX, nextY
    end

    scrollDraggedNotes = function()
        local scroll = noteDragScroll
        local state = module.xypadpos
        if not scroll or not dialog.windowObj or not dialog.windowObj.visible or not host.canEditNotes()
            or not state.gestureActive or not state.dragging or not state.notemode or state.scalemode
            or state.previewmode or state.removemode or controls.checkMode("preview") or #selection.noteSelection == 0 then
            module.cancelNoteDragScroll()
            return
        end

        local nextX, nextY = dragScrollTargets(scroll.xDirection, scroll.yDirection)
        if not nextX and not nextY then
            module.cancelNoteDragScroll()
            return
        end

        local oldStepOffset, oldNoteOffset = geometry.stepOffset, geometry.noteOffset
        local oldPhase = geometry.horizontalPhase
        if nextX then
            if geometry.continuousHorizontalZoom then
                dialog.setHorizontalScrollStart(nextX)
            else
                dialog.setScrollbarValue(nextX, dialog.stepSlider)
            end
        end
        if nextY then dialog.setScrollbarValue(nextY, dialog.noteSlider) end
        local dx, dy = geometry.stepOffset - oldStepOffset, geometry.noteOffset - oldNoteOffset
        state.x, state.nx, state.lastx = state.x - dx, state.nx - dx, state.lastx - dx
        state.y, state.ny = state.y - dy, state.ny - dy
        if geometry.horizontalPhase ~= oldPhase then
            scroll.x = scroll.xDirection < 0 and 1 or geometry.horizontalColumns()
        end
        local quickRefresh = moveDraggedNotes(scroll.x, scroll.y, geometry.computeAlignedGridSkipX())
        redrawDraggedNotes(quickRefresh, true)
        nextX, nextY = dragScrollTargets(scroll.xDirection, scroll.yDirection)
        if state.duplicateFailed or (not nextX and not nextY) then module.cancelNoteDragScroll() end
    end

    local function updateNoteDragScroll(xDirection, yDirection, x, y)
        local nextX, nextY = dragScrollTargets(xDirection, yDirection)
        if not nextX and not nextY then
            module.cancelNoteDragScroll()
            return
        end
        local wasScrolling = noteDragScroll ~= nil
        noteDragScroll = {xDirection = xDirection, yDirection = yDirection, x = x, y = y}
        if not wasScrolling then host.tool:add_timer(scrollDraggedNotes, noteDragScrollInterval) end
    end

    local function handleSelectionRectangle(event, x, y, startButton, outside)
        local state = module.xypadpos
        if startButton then
            local note
            if not outside then
                for _, view in ipairs(event.hover_views) do
                    note = grid.findNoteByButtonId(view.id)
                    if note then break end
                end
            end
            state.selectionRectangle = {
                button = startButton,
                note = note,
                additive = input.modifier.keyShift,
                startX = event.position.x,
                startY = event.position.y,
                outside = outside,
            }
            if outside then state.gestureActive = true end
            state.nx, state.ny = x, y
            state.previewmode, state.dragging = false, false
            module.updateCursor()
            return true
        end

        local rectangle = state.selectionRectangle
        if not rectangle then return false end
        if rectangle.outside and (event.type == "move" or event.type == "enter")
            and event.button_flags and not event.button_flags[rectangle.button] then
            if state.dragging then dialog.vbw.canvas_selection.visible = false end
            state.selectionRectangle, state.gestureActive, state.dragging = nil, false, false
            module.updateCursor()
            return true
        end
        local moved = math.abs(event.position.x - rectangle.startX) > 3
            or math.abs(event.position.y - rectangle.startY) > 3
        if event.type == "drag" and (event.button == rectangle.button or event.button_flags[rectangle.button]
            or event.button_flags.left) then
            if state.dragging or moved then
                drawSelectionRectangle(x, y, rectangle.additive)
            end
            return true
        end
        if event.type == "up" and (event.button == rectangle.button or event.button == "left"
            or not event.button and not event.button_flags[rectangle.button] and not event.button_flags.left) then
            state.selectionRectangle = nil
            if rectangle.outside then state.gestureActive = false end
            if state.dragging or (rectangle.outside and moved) then
                drawSelectionRectangle(x, y, rectangle.additive)
                dialog.vbw.canvas_selection.visible = false
            elseif rectangle.outside and rectangle.outside.activatePosition then
                geometry.songView.activateAt(rectangle.outside.activatePosition)
            elseif rectangle.note then
                selection.updateNoteSelection(rectangle.note, rectangle.note)
            elseif not rectangle.additive then
                selection.updateNoteSelection(nil, true)
            end
            state.dragging = false
            state.leftClick = false
            module.updateCursor()
            return true
        end
        return false
    end

    local function syncScrubVoices(voices, notes, line, target, instrument)
        local wanted = {}
        local sortNotes = selection.sortFunc.sortLeftOneFirst
        for _, note in pairs(notes) do
            local audible, first, last = selection.posInNoteRange(line, note, target)
            if audible then
                local ins = note.ins
                if ins == 255 and target then ins = instrument or host.song.selected_instrument_index - 1 end
                local targetVoice = previewModule.resolveVoice(host.song, note.note, ins)
                if targetVoice then
                    local key = targetVoice.key
                    local entry = wanted[key]
                    if not entry then
                        wanted[key] = {voice = targetVoice, note = note, first = first, last = last}
                    else
                        if sortNotes(note, entry.note) then entry.note = note end
                        entry.first = math.min(entry.first, first)
                        entry.last = math.max(entry.last, last)
                    end
                end
            end
        end
        for key, active in pairs(voices) do
            local entry = wanted[key]
            -- All ranges grouped at a cursor position overlap there. Keep a voice through
            -- their overlap even if the pointer skips past the overlapping lines.
            if entry and entry.first < active.last and active.first < entry.last then
                entry.release = active.release
                voices[key] = entry
            else
                voices[key] = nil
                releaseScrubVoice(active)
            end
        end
        local newVoices = {}
        for _, entry in pairs(wanted) do
            if not entry.release then newVoices[#newVoices + 1] = entry end
        end
        table.sort(newVoices, function(a, b) return sortNotes(a.note, b.note) end)
        for _, entry in ipairs(newVoices) do
            local note = entry.note
            entry.release = previewModule.holdVoice(entry.voice, note.vel or 255)
            if entry.release then
                voices[entry.voice.key] = entry
                refreshPianoKeyColor(note.note)
            end
        end
    end

    local function scrubSongAt(songView, position)
        local gridView = dialog.vbw.pianorollColumns
        local songPosition = songView.positionAtX(position.x, gridView.width, true)
        local slot = songPosition and songView.slotAt(songPosition)
        if not slot or position.y < 0 or position.y >= gridView.height then
            silenceScrub(songScrub.voices)
            return
        end

        if slot.index ~= host.song.selected_sequence_index then
            silenceScrub(songScrub.voices)
            if host.song.transport.playing then return end
            -- Pattern selection synchronously cancels ordinary editing gestures.
            songScrub.switchingPattern = true
            local ok, err = pcall(songView.activateAt, math.floor(songPosition))
            songScrub.switchingPattern = false
            if not ok then
                module.cancelSongScrub()
                error(err, 0)
            end
        end

        local notes, instrument = songView.scrubNotes(slot)
        local line = songPosition - slot.start + 1
        syncScrubVoices(songScrub.voices, notes, line, host.noteTarget(), instrument)
        showVerticalLine(position.x)
    end

    local function scrubEventButton(event)
        if event.button then return event.button end
        local flags = event.button_flags
        if not flags then return end
        if flags.left then return "left" end
        if flags.middle then return "middle" end
        if flags.right then return "right" end
    end

    local function handleSongScrub(event, songView, button)
        local flags = event.button_flags
        if event.type == "down" and not songScrub
            and (button == "left" or button == "middle" or button == "right") then
            songScrub = {button = button, voices = {}}
        end
        if not songScrub then return end
        if event.type == "up" and (not event.button or event.button == songScrub.button)
            or ((event.type == "move" or event.type == "enter") and flags and not flags[songScrub.button]) then
            module.cancelSongScrub()
        elseif event.type == "exit" then
            silenceScrub(songScrub.voices)
        elseif event.type == "down" or event.type == "drag" or event.type == "move" or event.type == "enter" then
            if button == songScrub.button or (flags and flags[songScrub.button]) then
                songView.sync()
                scrubSongAt(songView, event.position)
            end
        end
    end

    local function clearSelectionForEraser()
        stopEditPreview()
        selection.updateNoteSelection(nil, true)
    end

    --handle mouse events
    function module.handleMouse(event)
        if noteDragScroll then
            local gridView = dialog.vbw.pianorollColumns
            local pos = event.position
            if event.type == "up" or event.type == "down" or event.type == "wheel"
                or ((event.type == "enter" or event.type == "move") and (not (event.button_flags and event.button_flags.left)
                    or (pos.x >= 0 and pos.x < gridView.width and pos.y >= 0 and pos.y < gridView.height))) then
                module.cancelNoteDragScroll()
            end
        end
        if not host.canEditNotes() then
            module.finishNoteBrush()
            hideAdjacentResize()
            module.cancelNoteDragScroll()
            module.cancelSongScrub()
            module.cancelGridPreview()
            return event
        end
        local state = module.xypadpos
        if event.type == "exit" then
            state.gridPointerY = nil
        elseif event.position then
            state.gridPointerY = event.position.y
        end
        local inactiveRow = belowFoldRows(state.gridPointerY)
        local flags = event.modifier_flags or {}
        local phraseMode = host.isPhraseMode()
        if phraseMode or (inactiveRow and event.type == "down") then input.updatePointerModifiers(flags) end
        local button = scrubEventButton(event)
        if state.brushPress then
            local leftHeld = event.button_flags and event.button_flags.left
            if event.type == "down" then
                module.finishNoteBrush()
            elseif (event.type == "up" and (button == "left" or not leftHeld))
                or ((event.type == "move" or event.type == "enter") and not leftHeld) then
                module.finishNoteBrush()
                module.updateCursor()
                return
            elseif event.type == "drag" then
                local stroke = state.brushStroke
                if stroke then
                    local target = host.noteTarget()
                    if not rawequal(target.sequence, stroke.target.sequence)
                        or target.numberOfLines ~= stroke.target.numberOfLines then
                        module.finishNoteBrush()
                        return
                    end
                    local width = dialog.vbw.pianorollColumns.width
                    local line = geometry.xToLine(event.position.x, geometry.pixelsPerLine(width))
                        + geometry.stepOffset + 1
                    local changed, active = noteBrush.update(stroke, line)
                    if changed then refreshBrushNotes() end
                    if not active then module.finishNoteBrush() end
                end
                return
            elseif event.type ~= "exit" then
                return
            end
        end
        if event.type == "down" then
            state.ignoredOutsidePress = nil
            if inactiveRow and not controls.checkMode("preview") then
                local pen = controls.checkMode("pen")
                local control = input.modifier.keyControl or (phraseMode and (flags.meta or flags.super))
                local selecting = (not pen and button == "left")
                    or (control and (button == "left" or button == "right"))
                if not selecting and not (pen and button == "middle") then
                    if button == "right" and #selection.noteSelection > 0 then clearSelectionForEraser() end
                    state.ignoredOutsidePress = true
                    state.gestureActive = false
                    state.mouseCursor = nil
                    module.updateCursor()
                    return
                end
            end
        elseif state.ignoredOutsidePress then
            if event.type == "up" then state.ignoredOutsidePress = nil end
            if event.type == "up" or event.type == "drag" then
                module.updateCursor()
                return
            end
        end
        local songView = geometry.songView
        local songMode = songView and songView.enabled()
        local position, slot
        if songMode then
            if event.type == "exit" then
                state.songPointerX = nil
            else
                state.songPointerX = event.position.x
            end
            local penScrub = event.type == "down" and button == "middle" and controls.checkMode("pen")
            if songScrub or penScrub or controls.checkMode("preview") then
                if event.type == "wheel" then
                    if songScrub then silenceScrub(songScrub.voices) end
                    return module.handleScrollWheel(event)
                end
                handleSongScrub(event, songView, button)
                module.xypadpos.songPointerX = state.songPointerX
                module.xypadpos.gridPointerY = state.gridPointerY
                module.updateCursor()
                return
            end
            position = songView.positionAtX(event.position.x, dialog.vbw.pianorollColumns.width)
            slot = position and songView.slotAt(position)
        end
        local rectangle = state.selectionRectangle
        if event.type == "down" or (rectangle and rectangle.outside and event.position) then
            local width = dialog.vbw.pianorollColumns.width
            local x = math.floor(geometry.xToLine(event.position.x, geometry.pixelsPerLine(width))) + 1
            local outside
            if rectangle and rectangle.outside and event.type ~= "down" then
                outside = rectangle.outside
            elseif event.type == "down" and not controls.checkMode("preview") then
                local outsideTarget
                if songMode then
                    outsideTarget = not slot or slot.index ~= host.song.selected_sequence_index
                else
                    local line = x + geometry.stepOffset
                    outsideTarget = line < 1 or line > host.noteTarget().numberOfLines
                end
                if outsideTarget then
                    input.updatePointerModifiers(flags)
                    local control = input.modifier.keyControl or (phraseMode and (flags.meta or flags.super))
                    if (button == "left" and (control or not controls.checkMode("pen"))) or (control and button == "right") then
                        outside = {
                            activatePosition = songMode and slot and not inactiveRow and button == "left"
                                and not control and not input.modifier.keyShift and position or nil,
                        }
                    elseif not songMode and button == "left" then
                        state.ignoredOutsidePress = true
                        state.gestureActive = false
                        return
                    end
                end
            end
            if outside then
                local y = math.floor(geometry.noteRowAtY(event.position.y))
                y = geometry.foldedRows() and foldSelectionRow(y) or math.min(geometry.visibleNoteRows(), y)
                local startButton = event.type == "down" and button or nil
                if startButton then
                    module.cancelGridPreview()
                    hideAdjacentResize()
                    state.activatingSongSlot = nil
                end
                if handleSelectionRectangle(event, x, y, startButton, outside) then return end
            end
        end
        if songMode then
            if event.type == "double" then return end
            if state.activatingSongSlot then
                if event.type == "up" or event.type == "down" then state.activatingSongSlot = nil end
                if event.type == "up" or event.type == "drag" then return end
            end
            if not slot or slot.index ~= host.song.selected_sequence_index then
                if event.type == "down" then
                    if slot and not inactiveRow then
                        if event.button == "left" and songView.activateAt(position) then
                            module.xypadpos.gestureActive = false
                        elseif button == "right" and controls.checkMode("pen") then
                            clearSelectionForEraser()
                        end
                    end
                    module.xypadpos.activatingSongSlot = true
                    return
                elseif event.type == "move" or event.type == "enter" then
                    module.updateCursor()
                    return
                end
            end
            if event.type == "drag" and not state.gestureActive then return end
        elseif event.type == "double" then
            return event
        end
        if event.type == "down" then
            module.cancelGridPreview()
            hideAdjacentResize()
            module.xypadpos.gestureActive = true
            module.xypadpos.duplicateFailed = false
            module.xypadpos.moveNewNote = nil
            module.xypadpos.leftResize = nil
            module.xypadpos.edgeResize = nil
            module.xypadpos.rightResizeOffset = nil
            module.xypadpos.adjacentBoundaryChecked = nil
        elseif event.type == "drag" and module.xypadpos.duplicateFailed then
            return
        elseif event.type == "up" and state.scrubButton and button and state.scrubButton ~= button then
            return
        elseif event.type == "up" or (module.noteGestureActive() and (event.type == "enter" or event.type == "move")
            and event.button_flags and not (event.button_flags.left or event.button_flags.right or event.button_flags.middle)) then
            if event.type ~= "up" and (state.adjacentResize or (state.moveNewNote and state.dragging)) then
                state.dragging, state.scalemode = false, false
                grid.finishDragMeasurement()
                session.finishNoteDrag()
            end
            module.cancelGridPreview()
            module.xypadpos.gestureActive = false
            if state.moveNewNote then
                state.moveNewNote, state.notemode = nil, false
            end
            module.xypadpos.leftResize = nil
            module.xypadpos.edgeResize = nil
            hideAdjacentResize()
            grid.finishFoldGesture()
        end
        if event.type == "wheel" and (phraseMode or inactiveRow) then return module.handleScrollWheel(event) end
        local pianorollColumns = dialog.vbw["pianorollColumns"]
        local x, y, clickedNote, hitGrid, forceScaling, val_x, val_y, quickRefresh, forceFullRefresh, resizedNeighbors
        local gridWidthScaled = geometry.horizontalColumns()
        local visibleLineEnd = geometry.horizontalSpan() + geometry.horizontalPhase
        local pixelsPerLine = geometry.pixelsPerLine(pianorollColumns.width)
        local minGridStep = geometry.computeAlignedGridSkipX()
        local visibleRows = geometry.visibleNoteRows()

        if phraseMode then
            local startButton
            if event.type == "down" then
                local button = event.button or (event.button_flags.left and "left") or (event.button_flags.right and "right")
                if (button == "left" or button == "right") and input.modifier.keyControl then
                    startButton = button
                elseif button == "right" and (flags.meta or flags.super) then
                    startButton = button
                end
            end
            if startButton or module.xypadpos.selectionRectangle then
                local column = math.floor(geometry.xToLine(event.position.x, pixelsPerLine)) + 1
                local row = math.floor(geometry.noteRowAtY(event.position.y))
                column = geometry.clamp(column, 1, gridWidthScaled)
                row = geometry.foldedRows() and foldSelectionRow(inactiveRow and math.min(0, row) or row)
                    or geometry.clamp(row, 1, visibleRows)
                if handleSelectionRectangle(event, column, row, startButton) then return end
            end
        end

        -- Filter spurious modifier mouse events in Renoise 3.5.0 through 3.5.4.
        if filterSpuriousModifierMouseEvents and module.xypadpos.last_x
            and (event.type == "move" or event.type == "drag")
            and not flags.control
            and not flags.shift
            and not (flags.meta or flags.super)
            and not flags.alt
        then
            local dist = math.sqrt((module.xypadpos.last_x - event.position.x) ^ 2 + (module.xypadpos.last_y - event.position.y) ^ 2)
            if dist > 100 then
                module.xypadpos.last_x = event.position.x
                module.xypadpos.last_y = event.position.y
                return
            end
        end
        module.xypadpos.last_x = event.position.x
        module.xypadpos.last_y = event.position.y

        --no special cursor
        module.xypadpos.mouseCursor = nil

        --change macos specific mouse handling with control key
        local controlClick = input.modifier.keyControl
        if controlClick and event.button == "right" then
            event.button = "left"
        end
        if controlClick and not event.button_flags["left"] and event.button_flags["right"] then
            event.button_flags["left"] = true
            event.button_flags["right"] = false
        end

        local buttonReleased = event.type == "up" and (event.button == "left" or event.button == "right" or event.button == "middle")
        if buttonReleased then
            if host.isPhraseMode() then
                module.xypadpos.leftClick = false
            end
            grid.finishDragMeasurement()
            session.finishNoteDrag()
        end

        --when in dragmode reset
        if module.xypadpos.dragging and buttonReleased then
            module.xypadpos.dragging = false
            module.xypadpos.wasnewnote = false
            dialog.vbw["canvas_selection"].visible = false
            --stop removemode
            module.xypadpos.removemode = false
            module.xypadpos.scalemode = false
            session.refreshStates.refreshControls = true
            session.refreshStates.refreshChordDetection = true
            module.xypadpos.previewmode = false
            --refresh cursor via just recall itself in a different type
            event.type = "move"
            return module.handleMouse(event)
        else
            --calculate grid pos
            val_x = geometry.xToLine(event.position.x, pixelsPerLine) + 1
            if songMode and event.type == "drag" then
                local first = math.max(geometry.horizontalPhase + 1, 1 - geometry.stepOffset)
                local last = math.min(visibleLineEnd + 1, host.noteTarget().numberOfLines + 1 - geometry.stepOffset)
                if val_x < first or val_x > last then
                    val_x = geometry.clamp(val_x, first, last)
                end
            end
            val_y = geometry.noteRowAtY(event.position.y)
            if inactiveRow then val_y = math.min(0, val_y) end

            --special note selection method via invisible lasso
            if preferences.enableInvisibleLasso.value then
                selection.handleInvisibleLasso(event, input.modifier.keyShift)
            end

            if event.type == "drag" and (event.button_flags["left"] or event.button_flags["right"] or event.button_flags["middle"]) then
                if inactiveRow and (module.xypadpos.removemode
                    or (event.button_flags.right and not event.button_flags.left and not event.button_flags.middle
                        and controls.checkMode("pen"))) then
                    module.updateCursor()
                    return
                end
                if event.button_flags["right"] and
                    not event.button_flags["left"] and
                    not event.button_flags["middle"] then
                    if controls.checkMode("pen") then
                        if not module.xypadpos.removemode then
                            module.xypadpos.removemode = true
                            clearSelectionForEraser()
                        end
                    else
                        module.xypadpos.previewmode = true
                    end
                elseif event.button_flags["middle"] and
                    not event.button_flags["left"] and
                    not event.button_flags["right"] then
                    if controls.checkMode("pen") and not module.xypadpos.previewmode then
                        module.xypadpos.previewmode = true
                    end
                end
                if module.xypadpos.removemode then
                    --check which notes are hit
                    for key in pairs(grid.noteData) do
                        local note_data = grid.noteData[key]
                        if not inactiveRow and selection.posInNoteRange(val_x + geometry.stepOffset, note_data) and #selection.noteSelection == 0
                            and note_data.note == geometry.gridOffset2NoteValue(math.min(visibleRows, math.floor(val_y)))
                            and not selection.noteInSelection(note_data) then
                            if host.isPhraseMode() then
                                editor.setUndoDescription("Delete phrase note ...")
                                editor.removeNoteInPattern(host.song, note_data.column, note_data.line, note_data.len)
                                forceFullRefresh = true
                            else
                                selection.updateNoteSelection(note_data, true, true)
                            end
                            break
                        elseif selection.noteInSelection(note_data) then
                            session.refreshStates.blockLineModifier = true
                            editor.removeNoteInPattern(host.song, note_data.column, note_data.line, note_data.len)
                            previewModule.stopInstrumentNoteIfPlaying(host.song, note_data)
                            selection.noteSelection = {}
                            forceFullRefresh = true
                            break
                        end
                    end
                    module.xypadpos.dragging = true
                    module.xypadpos.mouseCursor = "erase"
                elseif module.xypadpos.previewmode then
                    if phraseMode and not state.dragging then session.refreshStates.refreshChordDetection = true end
                    state.scrubButton = state.scrubButton or button
                    stopEditPreview()
                    syncScrubVoices(state.preview, grid.noteData, val_x + geometry.stepOffset)
                    showVerticalLine(event.position.x)
                    module.xypadpos.dragging = true
                    module.xypadpos.mouseCursor = "play"
                elseif module.xypadpos.notemode then
                    local state = module.xypadpos
                    local pos = event.position
                    local gridHeight = pianorollColumns.height
                    local xDirection = pos.x < 0 and -1 or (pos.x >= pianorollColumns.width and 1 or 0)
                    local yDirection = pos.y < 0 and -1 or (pos.y >= gridHeight and 1 or 0)
                    if not module.xypadpos.dragging then
                        module.xypadpos.dragging = true
                        module.xypadpos.distanceblock = true
                        if not state.moveNewNote then
                            state.x = xDirection ~= 0 and not state.scalemode and state.nx or val_x
                            if not state.leftResize then
                                state.y = (geometry.foldedRows() or (yDirection ~= 0 and not state.scalemode)) and state.ny or val_y
                            end
                        end
                    end

                    --disable distant block
                    if module.xypadpos.distanceblock then
                        --some distance is needed
                        if math.max(math.abs(module.xypadpos.x - val_x), math.abs(module.xypadpos.y - val_y)) > 0.69 then
                            module.xypadpos.distanceblock = false
                        end
                    end

                    --mouse dragging and scaling
                    local max = math.min(host.noteTarget().numberOfLines - geometry.stepOffset, visibleLineEnd) + 1

                    --prevent moving and scaling outside the grid
                    if val_x > max then
                        val_x = max
                    end
                    local linked
                    if state.edgeResize and state.scalemode and (event.button == "left" or event.button_flags.left) then
                        local shift = flags.shift
                        if shift == nil then shift = input.modifier.keyShift or input.modifier.keyRShift end
                        linked, resizedNeighbors = updateAdjacentResize(state, shift, val_x, minGridStep)
                    end
                    if linked then
                        quickRefresh = resizedNeighbors ~= nil
                    elseif state.leftResize then
                        state.mouseCursor = "resize_horizontal"
                        local drag = state.leftResize
                        local delta = leftResizeDelta(drag, val_x + geometry.stepOffset, minGridStep)
                        if delta ~= 0 then
                            quickRefresh = session.editDraggedNotes(editor.resizeSelectedNoteStarts, delta)
                            if quickRefresh then
                                drag.applied = drag.applied + delta
                                state.scaling = true
                            end
                        elseif shouldMoveFromResize(state, val_y) then
                            state.scalemode, state.leftResize, state.edgeResize = false, nil, nil
                            state.x = val_x
                        end
                    elseif module.xypadpos.scalemode then
                        if module.xypadpos.wasnewnote then
                            module.xypadpos.mouseCursor = "pencil"
                        else
                            module.xypadpos.mouseCursor = "resize_horizontal"
                        end
                        if not module.xypadpos.distanceblock then
                            if #selection.noteSelection == 1 and module.xypadpos.resetscale then
                                --when a new len will be drawn, then reset len to 1
                                editor.changeSizeSelectedNotes(minGridStep)
                                --and remove delay
                                editor.changePropertiesOfSelectedNotes(nil, nil, 0, 0, nil, nil, nil, "removecut")
                                --switch to scale mode, when note was resettet
                                module.xypadpos.scaling = true
                                module.xypadpos.resetscale = false
                            end
                            local v = 0
                            local note_data = selection.noteSelection[module.xypadpos.selection_key]
                            if not note_data and selection.noteSelection[1] then
                                note_data = selection.noteSelection[1]
                            end
                            if note_data then
                                local resizeX = val_x + (state.rightResizeOffset or 0)
                                if input.modifier.keyAlt and controls.isDelayColumnActive(host.song) then
                                    v = math.floor((resizeX - (module.xypadpos.nx + note_data.len + (note_data.end_dly / 0x100))) *
                                        0x100)
                                    --calculate snap
                                    local delay = (note_data.end_dly + v) % 0x100
                                    local len = math.floor((note_data.end_dly + v) / 0x100)
                                    local scalesnapsize = math.floor(0x100 / 100 * preferences.snapToGridSize.value)
                                    if delay > 0x100 - scalesnapsize then
                                        v = v - delay + 0x100
                                    elseif delay < scalesnapsize then
                                        v = v - delay
                                    end
                                    --no scaling when target len < 1, then no scaling
                                    if note_data.len + len < minGridStep then
                                        v = 0
                                    end
                                else
                                    --when current note len doesn't fit to grid, then use step size of 1
                                    if note_data.len % minGridStep ~= 0 then
                                        minGridStep = 1
                                    end
                                    v = geometry.snapDown(math.floor((resizeX - (module.xypadpos.nx + note_data.len)) * 0x100 - note_data
                                        .end_dly) / 0x100 + (0.5 * minGridStep), minGridStep) * 0x100
                                    if note_data.len + math.floor((note_data.end_dly + v) / 0x100) < minGridStep then
                                        v = 0
                                    end
                                end
                            end
                            if v ~= 0 then
                                quickRefresh = true
                                if session.editDraggedNotes(editor.changeSizeSelectedNotesByMicroSteps, v) then
                                    module.xypadpos.scaling = true
                                    module.xypadpos.resetscale = false
                                end
                            elseif shouldMoveFromResize(state, val_y) then
                                state.scalemode = false
                            end
                            --set velocity while drawing feature
                            if preferences.setVelocityWhenDrawingNotes.value and module.xypadpos.wasnewnote and not module.xypadpos.resetscale then
                                local newvel = geometry.clamp(
                                    math.floor(math.min(128, module.xypadpos.nvel) + ((val_y - module.xypadpos.ny) * geometry.gridStepSizeH)),
                                    0, 128)
                                if newvel == 128 then
                                    newvel = 255
                                end
                                if note_data.vel ~= newvel then
                                    --for velocity change, reduce trigger note calls
                                    editor.changePropertiesOfSelectedNotes(newvel)
                                    if os.clock() - state.lastmousepreviewtime >= preferences.triggerTime.value / 1000 then
                                        previewEditedNotes(selection.noteSelection, true)
                                    end
                                end
                            end
                        end
                    end
                    --when move note is active, move notes
                    if not module.xypadpos.scalemode then
                        module.xypadpos.mouseCursor = "move"
                        if xDirection ~= 0 then val_x = geometry.clamp(val_x, 1, gridWidthScaled) end
                        if yDirection ~= 0 then val_y = yDirection < 0 and visibleRows + 0.5 or 1.5 end
                        local didMove, didDuplicate = moveDraggedNotes(val_x, val_y, minGridStep)
                        if module.xypadpos.duplicateFailed then
                            module.cancelNoteDragScroll()
                            return
                        end
                        quickRefresh = quickRefresh or didMove
                        forceFullRefresh = forceFullRefresh or didDuplicate
                        if event.button_flags.left then updateNoteDragScroll(xDirection, yDirection, val_x, val_y) end
                    end
                elseif not state.moveNewNote then
                    if module.xypadpos.x ~= math.floor(val_x) or module.xypadpos.y ~= math.floor(val_y) then
                        drawSelectionRectangle(math.floor(val_x), math.floor(val_y), input.modifier.keyShift)
                    end
                end
            else
                if event.direction then
                    return module.handleScrollWheel(event)
                end
                local brushMode = not controlClick and input.isBrushPenMode()
                -- The selection canvas or grid can be listed before the note button.
                for _, view in ipairs(event.hover_views) do
                    local note, isRetrigger = grid.findNoteByButtonId(view.id)
                    if note then
                        clickedNote = note
                        if not brushMode then
                            local button = dialog.vbw[view.id]
                            module.xypadpos.mouseCursor = "move"
                            forceScaling = noteResizeEdge(note, button, event.position.x, visibleLineEnd, isRetrigger)
                            if forceScaling then module.xypadpos.mouseCursor = "resize_horizontal" end
                        end
                        break
                    end
                    if view.id == "canvas" or view.id == "canvas_ghosttrack" or view.id == "canvas_selection" then
                        hitGrid = true
                    end
                end
                if host.isPhraseMode() and val_x >= geometry.horizontalPhase + 1 and val_x < visibleLineEnd + 1
                    and val_y > 1 and val_y <= visibleRows + 1 then
                    hitGrid = true
                end
                x, y = math.floor(val_x), math.min(visibleRows, math.floor(val_y))
                if inactiveRow then
                    clickedNote, forceScaling = nil, nil
                    hitGrid = event.type == "down" and not controls.checkMode("pen")
                    y = foldSelectionRow(y)
                elseif geometry.foldedRows() and not clickedNote and geometry.gridOffset2NoteValue(y) == nil then
                    module.updateCursor()
                    return
                end

                if event.type == "down" and (
                        (controls.checkMode("pen") and button == "middle") or
                        controls.checkMode("preview")
                    ) then
                    module.xypadpos.previewmode = true
                    event.type = "drag"
                    return module.handleMouse(event)
                else
                    if brushMode and (clickedNote or hitGrid) and event.type == "down" and event.button == "left" then
                        if clickedNote then
                            state.brushPress = true
                        else
                            startNoteBrush(x, y)
                        end
                    elseif clickedNote and event.type == "down" and event.button == "left" then
                        noteClick(clickedNote, forceScaling)
                        if forceScaling then
                            state.edgeResize = forceScaling
                            state.edgePointer = val_x + geometry.stepOffset
                        end
                        if forceScaling == "left" then
                            state.y = val_y
                            state.leftResize = {
                                pointerLine = val_x + geometry.stepOffset,
                                start = (clickedNote.line - 1) * 0x100 + clickedNote.dly,
                                length = clickedNote.len,
                                applied = 0,
                            }
                        end
                    elseif (clickedNote or hitGrid) and controls.checkMode("pen")
                        and event.type == "down" and event.button == "right" then
                        event.type = "drag"
                        return module.handleMouse(event)
                    elseif hitGrid and event.type == "down" and event.button == "left" then
                        pianoGridClick(x, y, false)
                        local drewNote = pianoGridClick(x, y, true)
                        if state.moveNewNote and drewNote then
                            state.notemode = true
                            state.x, state.y, state.lastx = val_x, y, -1
                            state.duplicate = false
                        end
                    end
                end
            end
        end
        if songMode and event.type == "drag" and module.xypadpos.notemode and module.xypadpos.scalemode then
            local nextStart = songView.dragScrollStart(event.position.x, pianorollColumns.width)
            if nextStart then
                local previousOffset = geometry.stepOffset
                if geometry.continuousHorizontalZoom then
                    dialog.setHorizontalScrollStart(nextStart)
                else
                    dialog.setScrollbarValue(nextStart, dialog.stepSlider)
                end
                local delta = geometry.stepOffset - previousOffset
                local state = module.xypadpos
                state.x, state.nx, state.lastx = state.x - delta, state.nx - delta, state.lastx - delta
                forceFullRefresh = true
            end
        end
        module.updateCursor()
        redrawDraggedNotes(quickRefresh, forceFullRefresh, resizedNeighbors)
        refreshAdjacentResizeLine()
    end
end
