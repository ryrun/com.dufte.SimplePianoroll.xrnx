return function(modules)
    local editor = modules.editor
    local geometry = modules.geometry
    local host = modules.host
    local input = modules.input
    local preferences = modules.settings.preferences
    local preview = modules.preview
    local selection = modules.selection
    local session = modules.session
    local colors = modules.colors
    local dialog = modules.dialog
    local grid = modules.grid
    local module = modules.timeline

    --table with all current playing notes on step
    module.notesOnStep = {}

    module.notesPlaying = {}

    module.notesPlayingLine = {}

    local cachedLayout, paintedBar, paintedCanvas, paintedColor, pressedCell
    local editColor, playColor, editMarkerAtEnd, editMarkerBase

    local function positionLayout()
        local songView = geometry.songView
        if not (songView and songView.enabled()) then songView = nil end
        local target = host.noteTarget()
        local start = songView and songView.start or geometry.stepOffset
        local slots = songView and songView.slots
        local total = songView and songView.total or target.numberOfLines
        local count = math.ceil(geometry.gridWidth * preferences.gridXZoom.value)
        local width = geometry.gridStepSizeW * geometry.gridWidth / count
        local canvasWidth = dialog.vbw.canvas.width
        if cachedLayout and cachedLayout.songView == songView and cachedLayout.slots == slots
            and cachedLayout.start == start and cachedLayout.total == total and cachedLayout.count == count
            and cachedLayout.width == width and cachedLayout.canvasWidth == canvasWidth
            and cachedLayout.stepWidth == geometry.gridStepSizeW and cachedLayout.lpb == target.lpb then
            return cachedLayout
        end
        cachedLayout = {
            songView = songView,
            start = start,
            slots = slots,
            total = total,
            count = count,
            skip = geometry.computeAlignedGridSkipX(),
            width = width,
            canvasWidth = canvasWidth,
            stepWidth = geometry.gridStepSizeW,
            lpb = target.lpb,
            cells = {},
        }
        return cachedLayout
    end

    local function positionCell(layout, step)
        local pos = layout.start + step - 1
        if step < 1 or step > layout.count or pos < 0 or pos >= layout.total then return end
        local cell = layout.cells[step]
        if cell then return cell.left, cell.right, cell.first, cell.finish end
        local slot = layout.songView and layout.songView.slotAt(pos)
        if layout.songView and not slot then return end
        local start = slot and slot.start or 0
        local limit = slot and slot.start + slot.length or layout.total
        local aligned = pos - (pos - start) % layout.skip
        local first = math.max(aligned, layout.start) - layout.start
        local finish = math.min(aligned + layout.skip, limit, layout.start + layout.count) - layout.start
        local left = math.floor(first * layout.width + 0.5)
        local right = math.floor(finish * layout.width + 0.5)
        cell = {left = left, right = right, first = first + 1, finish = finish}
        for index = first + 1, finish do layout.cells[index] = cell end
        return left, right, first + 1, finish
    end

    function module.refreshPositionSteps()
        local canvas = dialog.vbw.position_steps
        if not canvas then return end
        local layout = positionLayout()
        canvas.visible = true
        if paintedBar == layout and paintedCanvas == canvas and paintedColor == colors.colorStepOff then return end
        paintedBar, paintedCanvas, paintedColor = layout, canvas, colors.colorStepOff
        canvas:update()
    end

    function module.positionStepGeometry(height)
        local stepHeight = 6
        return math.floor((height - stepHeight) / 2), stepHeight
    end

    local function stepBounds(left, right)
        if not left then return end
        local inset = math.min(2, math.max(0, math.floor((right - left - 1) / 2)))
        return left + inset, right - inset
    end

    function module.renderPositionSteps(context)
        local layout = paintedBar
        if not layout then return end
        context.fill_color = paintedColor
        local y, height = module.positionStepGeometry(geometry.gridStepSizeH)
        local step = 1
        while step <= layout.count do
            local left, right, _, finish = positionCell(layout, step)
            if not left then break end
            left, right = stepBounds(left, right)
            if right > left then
                context:fill_rect(left, y, right - left, height)
            end
            step = finish + 1
        end
    end

    function module.renderPositionEdit(context)
        context.fill_color = editColor
        context:fill_rect(0, 0, context.size.width, 1)
        context:fill_rect(0, context.size.height - 1, context.size.width, 1)
    end

    local function setPositionMarker(view, left, right, redraw)
        local visible = left ~= nil and right > left
        if not visible then
            if view.visible then view.visible = false end
            return
        end
        if view.origin.x ~= left then view.origin = {x = left, y = view.origin.y} end
        local width = right - left
        if view.width ~= width then
            view.width = width
            redraw = true
        end
        if (redraw or not view.visible) and view.update then view:update() end
        if not view.visible then view.visible = true end
    end

    local function showPlayPosition(layout, step)
        local left, right
        if step then left, right = positionCell(layout, step) end
        left, right = stepBounds(left, right)
        local changed = playColor ~= colors.colorStepOn
        playColor = colors.colorStepOn
        setPositionMarker(dialog.vbw.sp, left, right, changed)
    end

    function module.handlePositionBarMouse(event)
        if event.type == "double" then
            pressedCell = nil
            return
        end
        local button = event.button
        local buttons = event.button_flags
        if not button and buttons then
            if buttons.left then button = "left"
            elseif buttons.right then button = "right"
            elseif buttons.middle then button = "middle" end
        end
        local modifiers = event.modifier_flags
        if button == "right" and modifiers and (modifiers.meta or modifiers.super)
            and os.platform and os.platform() == "MACINTOSH" then
            button = "left"
        end
        if not host.canEditNotes() or (button ~= "left" and not (event.type == "up" and not button)) then
            if event.type == "up" or event.type == "down" then pressedCell = nil end
            return event
        end
        local layout = positionLayout()
        local x, y = event.position.x, event.position.y
        local step
        if x >= 0 and x < layout.count * layout.width and y >= 4 and y < math.max(5, geometry.gridStepSizeH - 3) then
            local pixelStep = math.ceil((math.floor(x) + 0.5) / layout.width)
            local _, _, hit = positionCell(layout, pixelStep)
            step = hit
        end
        if event.type == "down" then
            pressedCell = step and {step = step, canvas = dialog.vbw.position_steps,
                target = host.song.selected_sequence_index, track = host.song.selected_track_index,
                start = layout.start, count = layout.count, slots = layout.slots, skip = layout.skip}
        elseif event.type == "up" then
            local pressed = pressedCell
            pressedCell = nil
            if pressed and step == pressed.step and pressed.canvas == dialog.vbw.position_steps
                and pressed.target == host.song.selected_sequence_index and pressed.track == host.song.selected_track_index
                and pressed.start == layout.start and pressed.count == layout.count
                and pressed.slots == layout.slots and pressed.skip == layout.skip then
                if modifiers then input.updatePointerModifiers(modifiers) end
                module.setPlaybackPos(step)
            end
        end
    end

    function module.cancelPositionBarClick()
        pressedCell = nil
    end

    function module.getPhraseEditLine()
        local context = host.phraseContext
        if host.isPinnedPhraseSelected() and context.song.selected_phrase_line_index > 0 then
            context.editLine = context.song.selected_phrase_line_index
        end
        context.editLine = geometry.clamp(context.editLine, 1, context.phrase.number_of_lines)
        return context.editLine
    end

    --refresh edit pos
    function module.refreshEditPosIndicator()
        local layout = positionLayout()
        local line, atPatternEnd
        if host.isPhraseMode() then
            line = module.getPhraseEditLine()
        else
            local edit = host.song.transport.edit_pos
            if not layout.songView or edit.sequence == host.song.selected_sequence_index then line = edit.line end
            local patternEnd = host.song.selected_pattern.number_of_lines + 1
            if module.currentEditPos ~= patternEnd and module.currentEditPos ~= edit.line then
                module.currentEditPos = edit.line
            end
            atPatternEnd = module.currentEditPos == patternEnd
        end
        local step = line and line - geometry.stepOffset
        local left, right, first
        if step then left, right, first = positionCell(layout, step) end
        local nextColor = colors.colorStepOn
        if atPatternEnd then
            if not editColor or not editMarkerAtEnd or editMarkerBase ~= colors.colorStepOn then
                nextColor = colors.shadeColor(colors.colorStepOn, 0.5)
            else
                nextColor = editColor
            end
        end
        editMarkerAtEnd, editMarkerBase = atPatternEnd, colors.colorStepOn
        local changed = nextColor ~= editColor
        editColor = nextColor
        module.lastEditPos = first
        if not first and not host.isPhraseMode() and not layout.songView then
            module.lastEditPos = geometry.computeAlignedGridSkipX(step + layout.start % layout.skip)
        end
        left, right = stepBounds(left, right)
        setPositionMarker(dialog.vbw.se, left, right, changed)
    end

    --refresh timeline
    function module.fillTimeline()
        local target = host.noteTarget()
        local lpb, steps = target.lpb, target.numberOfLines
        local gW = math.ceil(geometry.gridWidth * preferences.gridXZoom.value)
        local gridStepSizeWScaled = geometry.gridStepSizeW / (gW / geometry.gridWidth)
        local stepsCount = math.min(steps, gW)
        local songView = geometry.songView
        local songMode = songView and songView.enabled()
        if songMode then stepsCount = math.min(gW, songView.total - songView.start) end
        local math_ceil = math.ceil
        --setup timeline
        local timestep = 1
        local lastbeat
        local timeslot
        local start_i = 1
        module.refreshPositionSteps()

        --refresh timeline
        local showOdd = true
        local showHalf = true
        local timelineWidth = gridStepSizeWScaled * lpb

        --when timeline slot too large, hide odd markers
        if timelineWidth < 32 then
            showOdd = false
            timelineWidth = timelineWidth * 2
        end
        --when timeline slot still too large, hide half markers
        if timelineWidth < 32 then
            showHalf = false
            timelineWidth = timelineWidth * 2
        end

        for i = start_i, stepsCount do
            local line = i + geometry.stepOffset
            local boundary, sequence
            if songMode then
                local position = songView.start + i - 1
                local slot = songView.slotAt(position)
                line = position - slot.start + 1
                boundary = line == 1
                sequence = slot.index
            end
            local beat = math_ceil((line - lpb) / lpb) % 4 + 1
            local bar = geometry.calculateBarBeat(line, false, lpb)

            if boundary or lastbeat ~= beat then
                timeslot = dialog.vbw["timeline" .. timestep]
                timeslot.origin = { (gridStepSizeWScaled * (i - 1)) - 4, 0 }
                timeslot.text = ""
                if boundary then
                    timeslot.text = tostring(sequence)
                elseif line % lpb == 1 then
                    if beat == 1 or
                        ((beat == 2 or beat == 4) and showOdd) or
                        (beat == 3 and showHalf)
                    then
                        timeslot.text = "│ " .. bar .. "." .. beat
                    end
                end
                if beat == 1 then
                    if preferences.timelineEven.value == 2 then
                        timeslot.style = "strong"
                    elseif preferences.timelineEven.value == 3 then
                        timeslot.style = "disabled"
                    else
                        timeslot.style = "normal"
                    end
                else
                    if preferences.timelineOdd.value == 2 then
                        timeslot.style = "strong"
                    elseif preferences.timelineOdd.value == 3 then
                        timeslot.style = "disabled"
                    else
                        timeslot.style = "normal"
                    end
                end
                if timeslot.text ~= "" then
                    timeslot.visible = true
                    timestep = timestep + 1
                end
                timeslot.width = timelineWidth
                lastbeat = beat
            end
        end
        while dialog.vbw["timeline" .. timestep] do
            dialog.vbw["timeline" .. timestep].visible = false
            timestep = timestep + 1
        end
        if target.isPhrase then
            dialog.vbw.blockloop.visible = false
            dialog.vbw.blockloopspc.width = 1
            session.refreshStates.refreshTimeline = false
            return
        end
        -- Set block loop indicator visibility
        local hide_block_loop = false
        -- Check if the block loop is disabled
        local transport = host.song.transport
        if module.loopingrange == nil or (transport.loop_start_beats == 0 and transport.loop_end_beats == host.song.transport.song_length_beats) then
            hide_block_loop = true
        else
            -- Extract loop range values
            local loop_start = transport.loop_range[1].line
            local loop_end = transport.loop_range[2].line
            local loop_length = loop_end - loop_start
            -- Adjust loop length if the edit position is within the loop range
            if transport.edit_pos.sequence >= transport.loop_start.sequence and transport.edit_pos.sequence < transport.loop_end.sequence then
                loop_length = host.song.selected_pattern.number_of_lines + 1 - loop_start
            end
            local start_pos = loop_start - geometry.stepOffset
            if songMode then
                local startSlot = songView.slots[transport.loop_range[1].sequence]
                local endSlot = songView.slots[transport.loop_range[2].sequence]
                if startSlot and endSlot then
                    start_pos = startSlot.start + loop_start - songView.start
                    loop_length = endSlot.start + loop_end - startSlot.start - loop_start
                else
                    loop_length = 0
                end
            end
            if start_pos < 1 then
                loop_length = loop_length + (start_pos - 1)
                start_pos = 1
            end
            -- Ensure loop length does not exceed gridWidth
            loop_length = math.max(math.min(loop_length, gW - start_pos + 1), 0)
            -- Check if the block loop indicator should be hidden
            if loop_length < 1 or start_pos > gW then
                hide_block_loop = true
            else
                -- Update block loop UI elements
                dialog.vbw.blockloop.width = gridStepSizeWScaled * loop_length + 4
                dialog.vbw.blockloopspc.visible = start_pos > 1
                dialog.vbw.blockloopspc.width = dialog.vbw.blockloopspc.visible and (gridStepSizeWScaled * (start_pos - 1)) or 1
                dialog.vbw.blockloop.color = colors.colorLoopSelection
                dialog.vbw.blockloop.visible = true
            end
        end
        -- Hide block loop indicator if needed
        if hide_block_loop then
            dialog.vbw.blockloop.visible = false
            dialog.vbw.blockloopspc.width = 1
        end
        session.refreshStates.refreshTimeline = false
    end

    --highlight each note on the current playback pos
    local function highlightNotesOnStep(step, highlight)
        local rows = {}
        local n = 0
        module.notesOnStep = {}
        local notes = grid.noteOnStep[step]
        if notes then
            for _, note in pairs(notes) do
                if grid.noteData[note.index] == note.data then
                    local button = grid.getNoteButtons(note.index)
                    if highlight then
                        n = n + 1
                        module.notesOnStep[n] = note.note
                    end
                    rows[note.row] = note.note
                    if button then
                        if highlight then
                            if not grid.noteData[note.index] or not selection.noteInSelection(grid.noteData[note.index]) then
                                if preferences.useTrackColorFor.value == 2 then
                                    button.color = dialog.vbw["trackcolor"].color
                                else
                                    button.color = colors.colorNoteHighlight
                                end
                            end
                        else
                            if not grid.noteData[note.index] or not selection.noteInSelection(grid.noteData[note.index]) then
                                button.color = colors.colorNoteVelocity(note.vel, nil, nil, note.ins)
                            end
                        end
                    end
                end
            end
        end
        --color rows and keyboard
        for key in pairs(rows) do
            colors.setKeyboardKeyColor(key, false, highlight)
        end
        session.refreshStates.refreshChordDetection = true
    end

    --refresh playback pos indicator
    function module.refreshPlaybackPosIndicator(follow)
        if host.isPhraseMode() then
            dialog.vbw.sp.visible = false
            return
        end
        local navigating = modules.mouse and modules.mouse.timelineNavigationActive
            and modules.mouse.timelineNavigationActive()
        local songView = geometry.songView
        if songView and songView.enabled() then
            local transport = host.song.transport
            local playback = transport.playback_pos
            local slot = songView.slots[playback.sequence]
            local gW = songView.visibleLines()
            local step, activeStep
            if transport.playing and slot then
                local position = slot.start + playback.line - 1
                step = position - songView.start + 1
                if follow ~= false and not navigating and (step < 1 or step > gW)
                    and preferences.followPlayCursor.value and transport.follow_player then
                    dialog.setScrollbarValue(math.min(position, math.max(0, songView.total - gW)), dialog.stepSlider)
                    module.refreshPositionSteps()
                    step = position - songView.start + 1
                end
                if slot.index == host.song.selected_sequence_index and step >= 1 and step <= gW then
                    activeStep = step
                end
            end
            if module.lastStepOn ~= activeStep then
                if module.lastStepOn then highlightNotesOnStep(module.lastStepOn, false) end
                module.lastStepOn = activeStep
                if activeStep then highlightNotesOnStep(activeStep, true) end
            end
            showPlayPosition(positionLayout(), step)
            return
        end
        local line = host.song.transport.playback_pos.line
        local seq = host.song.sequencer:pattern(host.song.transport.playback_pos.sequence)
        local gW = math.ceil(geometry.gridWidth * preferences.gridXZoom.value)
        if host.song.selected_pattern_index == seq and host.song.transport.playing then
            local step = line - geometry.stepOffset
            if not navigating and preferences.followPlayCursor.value and host.song.transport.follow_player
                and (step > gW or step < 0) then
                local v = geometry.computeAlignedGridSkipX(dialog.stepSlider.value + step) - 1
                dialog.setScrollbarValue(v, dialog.stepSlider)
                module.refreshPositionSteps()
                step = line - geometry.stepOffset
            end
            if module.lastStepOn ~= step then
                if module.lastStepOn then highlightNotesOnStep(module.lastStepOn, false) end
                module.lastStepOn = step
                highlightNotesOnStep(step, true)
            end
            showPlayPosition(positionLayout(), step)

        else
            setPositionMarker(dialog.vbw.sp)
            if #module.notesOnStep > 0 then
                module.notesOnStep = {}
                session.refreshStates.refreshChordDetection = true
            end
            if module.lastStepOn then
                highlightNotesOnStep(module.lastStepOn, false)
                module.lastStepOn = nil
            end
        end
    end

    --set playback pos via playback pos indicator
    function module.setPlaybackPos(pos)
        if not host.canEditNotes() then return end
        local songView = geometry.songView
        if songView and songView.enabled() then
            local position = songView.start + pos - 1
            local slot = songView.slotAt(position)
            if not slot or songView.activateAt(position) then return end
        end
        --select all note events which are on specific pos
        if input.modifier.keyControl then
            local newNotes = {}
            local line = pos + geometry.stepOffset
            for key in pairs(grid.noteData) do
                local note_data = grid.noteData[key]
                if line >= note_data.line and line < note_data.line + note_data.len then
                    table.insert(newNotes, note_data)
                end
            end
            selection.updateNoteSelection(newNotes, not input.modifier.keyShift)
        elseif host.isPhraseMode() then
            editor.jumpToNoteInPattern(pos + geometry.stepOffset, true)
        else
            preview.playPatternFromLine(host.song, pos + geometry.stepOffset)
        end
    end
end
