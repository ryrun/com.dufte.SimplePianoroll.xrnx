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

    local cachedLayout, paintedSteps, paintedCanvas, paintedColor, paintedWidth, paintedHeight, pressedCell
    local editColor, playColor, editMarkerAtEnd, editMarkerBase

    local function positionLayout()
        local songView = geometry.songView
        if not (songView and songView.enabled()) then songView = nil end
        local target = host.noteTarget()
        local start = songView and songView.start or geometry.stepOffset
        local slots = songView and songView.slots
        local total = songView and songView.total or target.numberOfLines
        local count, phase = geometry.horizontalColumns(), geometry.horizontalPhase
        local barWidth = geometry.gridStepSizeW * geometry.gridWidth
        local width = geometry.pixelsPerLine(barWidth)
        local canvasWidth = dialog.vbw.canvas.width
        if cachedLayout and cachedLayout.songView == songView and cachedLayout.slots == slots
            and cachedLayout.start == start and cachedLayout.total == total and cachedLayout.count == count
            and cachedLayout.width == width and cachedLayout.phase == phase and cachedLayout.canvasWidth == canvasWidth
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
            barWidth = barWidth,
            phase = phase,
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
        local left = math.floor(math.max(0, geometry.lineToX(first, layout.width, layout.phase)) + 0.5)
        local right = math.floor(math.min(layout.barWidth, geometry.lineToX(finish, layout.width, layout.phase)) + 0.5)
        cell = {left = left, right = right, first = first + 1, finish = finish}
        for index = first + 1, finish do layout.cells[index] = cell end
        return left, right, first + 1, finish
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

    local function positionRectangles(layout)
        if layout.rectangles then return layout.rectangles end
        local rectangles = {}
        local step = 1
        while step <= layout.count do
            local left, right, _, finish = positionCell(layout, step)
            if not left then break end
            left, right = stepBounds(left, right)
            if right > left then
                rectangles[#rectangles + 1] = left
                rectangles[#rectangles + 1] = right - left
            end
            step = finish + 1
        end
        layout.rectangles = rectangles
        return rectangles
    end

    local function samePositionRectangles(previous, current)
        if previous == current then return true end
        if not previous or #previous ~= #current then return false end
        for index, value in ipairs(current) do
            if previous[index] ~= value then return false end
        end
        return true
    end

    function module.refreshPositionSteps()
        local canvas = dialog.vbw.position_steps
        if not canvas then return end
        local rectangles = positionRectangles(positionLayout())
        local width, height, color = canvas.width, geometry.gridStepSizeH, colors.colorStepOff
        local redraw = not rawequal(paintedCanvas, canvas) or paintedColor ~= color
            or paintedWidth ~= width or paintedHeight ~= height
            or not samePositionRectangles(paintedSteps, rectangles)
        paintedSteps, paintedCanvas, paintedColor = rectangles, canvas, color
        paintedWidth, paintedHeight = width, height
        canvas.visible = true
        if redraw then canvas:update() end
    end

    function module.renderPositionSteps(context)
        if not paintedSteps then return end
        context.fill_color = paintedColor
        local y, height = module.positionStepGeometry(paintedHeight)
        for index = 1, #paintedSteps, 2 do
            context:fill_rect(paintedSteps[index], y, paintedSteps[index + 1], height)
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
        if x >= 0 and x < layout.barWidth and y >= 4 and y < math.max(5, geometry.gridStepSizeH - 3) then
            local pixelStep = math.ceil(geometry.xToLine(math.floor(x) + 0.5, layout.width))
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
            if pressed and step == pressed.step and rawequal(pressed.canvas, dialog.vbw.position_steps)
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

    local labelRuler
    local labelCells = {}
    local visibleLabelCount = 0
    local loopColor
    local labelStyles = {"normal", "strong", "disabled"}
    local numberedSlots, numberedLPB, barOffsets

    local function timelineBarOffsets(slots, lpb)
        if numberedSlots ~= slots or numberedLPB ~= lpb then
            numberedSlots, numberedLPB = slots, lpb
            barOffsets = {}
            local bars = 0
            for index, slot in ipairs(slots) do
                barOffsets[index] = bars
                bars = bars + math.ceil(slot.length / (4 * lpb))
            end
        end
        return barOffsets
    end

    function module.renderTimelineBackground(context)
        local height = context.size.height
        context.fill_color = {0, 0, 0, 255}
        context:fill_rect(0, 0, context.size.width, 1)
        if visibleLabelCount == 0 then return end

        context:set_fill_linear_gradient(0, 1, 0, height)
        context:add_fill_color_stop(0, {28, 28, 28, 255})
        context:add_fill_color_stop(1, {16, 16, 16, 255})
        context:begin_path()
        for index = 1, visibleLabelCount do
            local cell = labelCells[index]
            context:rect(cell.left, 1, cell.width, height - 1)
        end
        context:fill()
    end

    local function fillTimelineLabels(ruler, songView, steps, pixelsPerLine, lpb)
        local backgroundChanged = not rawequal(labelRuler, ruler)
        if backgroundChanged then
            labelRuler, labelCells = ruler, {}
            visibleLabelCount = 0
        end

        local stride = lpb
        if stride * pixelsPerLine < 40 then stride = stride * 2 end
        if stride * pixelsPerLine < 32 then stride = stride * 2 end

        local start = (songView and songView.start or geometry.stepOffset) + geometry.horizontalPhase
        local finish = math.min(start + geometry.horizontalSpan(), songView and songView.total or steps)
        local evenStyle = labelStyles[preferences.timelineEven.value] or "normal"
        local oddStyle = labelStyles[preferences.timelineOdd.value] or "normal"
        local height = ruler.height - 2  -- Reserve space for the loop strip.
        local used = 0

        local function fillPattern(patternStart, patternEnd, barOffset)
            local first = math.max(start, patternStart)
            local last = math.min(finish, patternEnd)
            local aligned = patternStart + math.floor((first - patternStart) / stride) * stride
            for position = aligned, math.ceil(last) - 1, stride do
                local cellLeft = math.floor((position - start) * pixelsPerLine + 0.5)
                local left = math.max(0, cellLeft)
                local endPosition = math.min(last, position + stride)
                local right = math.floor((endPosition - start) * pixelsPerLine + 0.5)
                local width = right - left
                if width > 0 then
                    if endPosition < finish and width > 1 then width = width - 1 end
                    local line = position - patternStart + 1
                    local beat = geometry.calculateBarBeat(line, true, lpb)
                    local bar = barOffset + geometry.calculateBarBeat(line, false, lpb)
                    local text = bar .. "." .. beat
                    used = used + 1
                    local cell = labelCells[used]
                    if not cell then
                        local label = dialog.vb:text {align = "left", width = 1, height = height, origin = {x = 2, y = 0}}
                        local view = dialog.vb:stack {
                            width = 1,
                            height = height,
                            autosize = false,
                            visible = false,
                            label,
                        }
                        ruler:add_child(view)
                        cell = {view = view, label = label}
                        labelCells[used] = cell
                    end
                    if cell.left ~= left or cell.width ~= width then
                        cell.left, cell.width = left, width
                        backgroundChanged = true
                    end
                    local label, view = cell.label, cell.view
                    local style = beat == 1 and evenStyle or oddStyle
                    if label.text ~= text then label.text = text end
                    if label.style ~= style then label.style = style end
                    -- Keep the text anchored to the beat and let the ruler clip its left edge.
                    local viewWidth = width + left - cellLeft
                    label.visible = viewWidth > 2
                    view.origin = {x = cellLeft, y = 1}
                    label.size = {width = math.max(1, viewWidth - 2), height = height}
                    view.size = {width = viewWidth, height = height}
                    view.visible = true
                end
            end
        end

        if songView then
            local offsets = timelineBarOffsets(songView.slots, lpb)
            for _, slot in ipairs(songView.visibleSlots()) do
                fillPattern(slot.start, slot.start + slot.length, offsets[slot.index])
            end
        elseif start < finish then
            fillPattern(0, steps, 0)
        end
        for index = used + 1, #labelCells do labelCells[index].view.visible = false end
        if backgroundChanged or used ~= visibleLabelCount then
            visibleLabelCount = used
            dialog.vbw.timeline_background:update()
        end
    end

    local function refreshTimelineLoop(target, songView, rulerWidth, pixelsPerLine)
        local strip = dialog.vbw.blockloop
        local transport = host.song.transport
        if target.isPhrase or not module.loopingrange
            or (transport.loop_start_beats == 0 and transport.loop_end_beats == transport.song_length_beats) then
            strip.visible = false
            return
        end
        local loop = transport.loop_range
        local first, last = loop[1].line, loop[2].line
        if songView then
            local firstSlot, lastSlot = songView.slots[loop[1].sequence], songView.slots[loop[2].sequence]
            if not firstSlot or not lastSlot then
                strip.visible = false
                return
            end
            first = first + firstSlot.start - songView.start
            last = last + lastSlot.start - songView.start
        else
            if transport.edit_pos.sequence >= transport.loop_start.sequence
                and transport.edit_pos.sequence < transport.loop_end.sequence then
                last = target.numberOfLines + 1
            end
            first, last = first - geometry.stepOffset, last - geometry.stepOffset
        end

        local left = math.floor(math.max(0, geometry.lineToX(first - 1, pixelsPerLine)) + 0.5)
        local right = math.floor(math.min(rulerWidth, geometry.lineToX(last - 1, pixelsPerLine)) + 0.5)
        if right <= left then
            strip.visible = false
            return
        end
        if strip.origin.x ~= left then strip.origin = {x = left, y = strip.origin.y} end
        local width = right - left
        local redraw = not strip.visible or strip.width ~= width or loopColor ~= colors.colorLoopSelection
        if strip.width ~= width then strip.width = width end
        loopColor = colors.colorLoopSelection
        if redraw then strip:update() end
        if not strip.visible then strip.visible = true end
    end

    function module.fillTimeline()
        local target = host.noteTarget()
        local ruler = dialog.vbw.timelinemousecontrol
        local pixelsPerLine = geometry.pixelsPerLine(ruler.width)
        local songView = geometry.songView
        if not (songView and songView.enabled()) then songView = nil end
        module.refreshPositionSteps()
        fillTimelineLabels(ruler, songView, target.numberOfLines, pixelsPerLine, target.lpb)
        refreshTimelineLoop(target, songView, ruler.width, pixelsPerLine)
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
                    dialog.setScrollbarValue(position, dialog.stepSlider)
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
        local gW = geometry.horizontalColumns()
        if host.song.selected_pattern_index == seq and host.song.transport.playing then
            local step = line - geometry.stepOffset
            if not navigating and preferences.followPlayCursor.value and host.song.transport.follow_player
                and (step > gW or step < (geometry.continuousHorizontalZoom and 1 or 0)) then
                local v = geometry.computeAlignedGridSkipX(geometry.stepOffset + step) - 1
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
