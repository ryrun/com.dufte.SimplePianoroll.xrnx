return function(modules)
    local editor = modules.editor
    local geometry = modules.geometry
    local host = modules.host
    local input = modules.input
    local preferences = modules.settings.preferences
    local defaultPreferences = modules.settings.defaultPreferences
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

    local function drawPhraseCursor(view, line, inset)
        local width = math.ceil(geometry.gridWidth * preferences.gridXZoom.value)
        local step = line and line - geometry.stepOffset
        local visible = step ~= nil and step >= 1 and step <= width
        if view.visible ~= visible then view.visible = visible end
        if not visible then return end
        local pixelsPerLine = geometry.gridStepSizeW * geometry.gridWidth / width
        local skip = geometry.computeAlignedGridSkipX()
        local cell = math.floor((line - 1) / skip) * skip - geometry.stepOffset
        local x = cell * pixelsPerLine + inset
        if view.origin.x ~= x then view.origin = {x = x, y = view.origin.y} end
        local cursorWidth = math.max(skip * pixelsPerLine - 2 * inset, 6)
        if view.width ~= cursorWidth then view.width = cursorWidth end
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
        if host.isPhraseMode() then
            drawPhraseCursor(dialog.vbw.se, module.getPhraseEditLine(), 0)
            return
        end
        local eP = host.song.transport.edit_pos.line
        local pattern_end = host.song.selected_pattern.number_of_lines + 1
        local gW = math.ceil(geometry.gridWidth * preferences.gridXZoom.value)
        local gridStepSizeWScaled = geometry.gridStepSizeW / (gW / geometry.gridWidth)
        local se = dialog.vbw["se"]

        if (module.currentEditPos < pattern_end or module.currentEditPos > pattern_end) and module.currentEditPos ~= eP then
            module.currentEditPos = eP
        end

        if module.currentEditPos == pattern_end then
            se.color = colors.shadeColor(colors.colorStepOn, 0.5)
        else
            se.color = colors.colorStepOn
        end

        local skipX = geometry.computeAlignedGridSkipX()
        local gridPhase = geometry.stepOffset % skipX
        local alignedEditPos = geometry.computeAlignedGridSkipX((eP - geometry.stepOffset) + gridPhase)

        if module.lastEditPos == nil or
            module.lastEditPos ~= alignedEditPos
        then
            module.lastEditPos = alignedEditPos
            se.width = math.max(gridStepSizeWScaled * skipX, 6)
            se.origin = {
                x = (module.lastEditPos - 1 - gridPhase) * gridStepSizeWScaled,
                y = se.origin.y
            }
        end
    end

    --refresh timeline
    function module.fillTimeline()
        local target = host.noteTarget()
        local lpb, steps = target.lpb, target.numberOfLines
        local gW = math.ceil(geometry.gridWidth * preferences.gridXZoom.value)
        local gridStepSizeWScaled = geometry.gridStepSizeW / (gW / geometry.gridWidth)
        local stepsCount = math.min(steps, gW)
        local math_ceil = math.ceil
        --setup timeline
        local timestep = 1
        local lastbeat
        local timeslot
        local start_i = 1
        local skipX = geometry.computeAlignedGridSkipX()
        local startOffset = -gridStepSizeWScaled * (geometry.stepOffset % skipX)

        -- refresh visibility of step indicators
        for i = 1, geometry.gridWidth * math.ceil(defaultPreferences.gridXZoomMax) do
            if i <= steps then
                if (i - 1) % skipX == 0 then
                    dialog.vbw["s" .. i].origin = {
                        x = startOffset + ((i - 1) * gridStepSizeWScaled),
                        y = 4
                    }
                    dialog.vbw["s" .. i].width = math.max(gridStepSizeWScaled * skipX, 6)
                    dialog.vbw["s" .. i].visible = true
                else
                    dialog.vbw["s" .. i].visible = false
                end
            else
                dialog.vbw["s" .. i].visible = false
            end
        end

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
            local beat = math_ceil((line - lpb) / lpb) % 4 + 1
            local bar = geometry.calculateBarBeat(line, false, lpb)

            if lastbeat ~= beat then
                timeslot = dialog.vbw["timeline" .. timestep]
                timeslot.origin = { (gridStepSizeWScaled * (i - 1)) - 4, 0 }
                timeslot.text = ""
                if line % lpb == 1 then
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
            -- Adjust the start position based on stepOffset
            local start_pos = loop_start - geometry.stepOffset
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
                    n = n + 1
                    module.notesOnStep[n] = note.note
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
    function module.refreshPlaybackPosIndicator()
        if host.isPhraseMode() then
            drawPhraseCursor(dialog.vbw.sp, preview.phrasePlaybackLine(os.clock()), 2)
            return
        end
        local line = host.song.transport.playback_pos.line
        local seq = host.song.sequencer:pattern(host.song.transport.playback_pos.sequence)
        local gW = math.ceil(geometry.gridWidth * preferences.gridXZoom.value)
        local sp = dialog.vbw["sp"]

        if host.song.selected_pattern_index == seq and module.lastStepOn ~= line and host.song.transport.playing then
            local gridStepSizeWScaled = geometry.gridStepSizeW / (gW / geometry.gridWidth)
            local skipX = geometry.computeAlignedGridSkipX()
            local gridPhase = geometry.stepOffset % skipX

            if module.lastStepOn then
                highlightNotesOnStep(module.lastStepOn, false)
                module.lastStepOn = nil
            end
            module.lastStepOn = line - geometry.stepOffset
            highlightNotesOnStep(module.lastStepOn, true)

            sp.width = math.max(skipX * gridStepSizeWScaled - 4, 6)
            sp.origin = {
                x = (geometry.computeAlignedGridSkipX(module.lastStepOn + gridPhase) - gridPhase - 1) * gridStepSizeWScaled + 2,
                y = sp.origin.y
            }

            if preferences.followPlayCursor.value and host.song.transport.follow_player and (module.lastStepOn > gW or module.lastStepOn < 0) then
                --follow play cursor, when enabled
                local v = geometry.computeAlignedGridSkipX(dialog.stepSlider.value + (gW * (module.lastStepOn / gW))) - 1
                module.lastStepOn = nil
                dialog.setScrollbarValue(v, dialog.stepSlider)
            end
        elseif (host.song.selected_pattern_index ~= seq or not host.song.transport.playing) then
            sp.origin = {
                x = -999,
                y = sp.origin.y
            }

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
