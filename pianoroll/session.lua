return function(modules)
    local editor = modules.editor
    local geometry = modules.geometry
    local histogram = modules.histogram
    local host = modules.host
    local input = modules.input
    local mouse = modules.mouse
    local preferences = modules.settings.preferences
    local defaultPreferences = modules.settings.defaultPreferences
    local preview = modules.preview
    local scale = modules.scale
    local selection = modules.selection
    local module = modules.session
    local auxiliaryUi = modules.auxiliaryUi
    local colors = modules.colors
    local controls = modules.controls
    local dialog = modules.dialog
    local grid = modules.grid
    local timeline = modules.timeline

    --main flag for refreshing piano roll grid, timeline and toolbars
    module.refreshStates = {
        rebuildWindowDialog = true,
        refreshPianoRollNeeded = false,
        blockLineModifier = false,
        refreshControls = false,
        refreshTimeline = false,
        refreshChordDetection = false,
        refreshHistogram = false,
        updateGridCanvas = true,
        updateGhostTrackCanvas = false,
        refreshAfterPreferencesClose = false
    }

    --function to pause follow player for editing
    function module.pauseFollowPlayerWhileEditing()
        if preferences.pauseFollowPlayerWhileEditing.value then
            module.wasFollowPlayer = host.song.transport.follow_player
            host.song.transport.follow_player = false
        end
    end

    local dragRefreshPending = false

    function module.editDraggedNotes(edit, ...)
        local refreshPending = module.refreshStates.refreshPianoRollNeeded
        local ok, result = pcall(edit, ...)
        dragRefreshPending = true
        if not ok then
            module.finishNoteDrag()
            error(result, 0)
        end
        -- Renoise notifies synchronously while the editor writes the pattern.
        -- Keep refreshes already requested by work outside this drag event.
        module.refreshStates.refreshPianoRollNeeded = refreshPending
        return result
    end

    function module.finishNoteDrag()
        if dragRefreshPending then
            dragRefreshPending = false
            module.refreshStates.refreshPianoRollNeeded = true
            if editor.afterEditProcessTime ~= nil then
                editor.afterEditProcessTime = -math.huge
            end
        end
    end

    local function cancelNoteDrag()
        if dragRefreshPending then
            dragRefreshPending = false
            editor.afterEditProcessTime = nil
        end
        grid.cancelDragMeasurement()
    end

    local dirtyPatternLines = {}

    function module.takePatternLineChanges()
        local changes = dirtyPatternLines
        dirtyPatternLines = {}
        return changes
    end

    --refresh notifier for observers
    local function obsPianoRefresh()
        --clear note selection
        selection.noteSelection = {}
        selection.resetPatternSnapshot()
        dirtyPatternLines = {}
        --set refresh flags
        module.refreshStates.refreshPianoRollNeeded = true
    end

    --will be called when the visibility of columns will be changed
    local function obsColumnRefresh()
        module.refreshStates.refreshControls = true
        module.refreshStates.refreshPianoRollNeeded = true
        module.refreshStates.refreshChordDetection = true
    end

    local function observeColumnRefresh(observable)
        if not observable:has_notifier(obsColumnRefresh) then
            observable:add_notifier(obsColumnRefresh)
        end
    end

    local function observeTrack(track)
        observeColumnRefresh(track.volume_column_visible_observable)
        observeColumnRefresh(track.panning_column_visible_observable)
        observeColumnRefresh(track.delay_column_visible_observable)
        observeColumnRefresh(track.name_observable)
        observeColumnRefresh(track.color_observable)
        observeColumnRefresh(track.mute_state_observable)
        observeColumnRefresh(track.solo_state_observable)
        for column = 1, track.max_note_columns do
            observeColumnRefresh(track:column_is_muted_observable(column))
        end
    end

    local function observeInstruments(instruments)
        for index = 1, #instruments do
            local instrument = instruments[index]
            observeColumnRefresh(instrument.name_observable)
            observeColumnRefresh(instrument.plugin_properties.plugin_device_observable)
        end
    end

    --will be called when something in the pattern will be changed
    local function lineNotifier(pos)
        if pos.pattern == host.song.selected_pattern_index and pos.track == host.song.selected_track_index then
            dirtyPatternLines[pos.line] = true
        end
        --when global flag is set, then piano roll refresh on specific events will be blocked
        if not module.refreshStates.blockLineModifier then
            module.refreshStates.refreshPianoRollNeeded = true
        end
    end

    --number of lines refresh, fix missing note off, when pattern length get increased
    local function numberOfLinesNotifier()
        if not host.canEditNotes() then return end
        --fix missing note off
        local lineValues = host.song.selected_pattern_track.lines
        for key in pairs(grid.noteData) do
            local note_data = grid.noteData[key]
            if not note_data.noteoff then
                local linVal = lineValues[note_data.line + note_data.len]
                if linVal then
                    local note_column = linVal:note_column(note_data.column)
                    if note_column.note_value == 121 then
                        note_column.note_value = 120
                        note_data.noteoff = true
                    end
                end
            end
        end
        module.refreshStates.refreshTimeline = true
        module.refreshStates.updateGridCanvas = true
        obsPianoRefresh()
    end

    local function suspendNoteEditing()
        editor.afterEditProcessTime = nil
        module.refreshStates.blockLineModifier = false
        module.refreshStates.refreshHistogram = false
        module.refreshStates.refreshChordDetection = false
        module.refreshStates.updateGhostTrackCanvas = false
        mouse.cancelNoteInteraction()
        input.clearHeldNotes()
        preview.stopPreviewNotes(host.song)
        timeline.notesPlaying = {}
        timeline.notesPlayingLine = {}
        timeline.notesOnStep = {}
        timeline.lastStepOn = nil
        timeline.lastEditPos = nil
        for _, window in pairs({histogram.histogramObj, auxiliaryUi.dialogVars.setScaleObj, auxiliaryUi.dialogVars.penSettingsObj}) do
            if window.visible then window:close() end
        end
        if module.wasFollowPlayer ~= nil then
            host.song.transport.follow_player = module.wasFollowPlayer
            module.wasFollowPlayer = nil
        end
    end

    --on each new song, reset piano roll and setup locals
    local function appNewDoc()
        cancelNoteDrag()
        --close window, when a new song was opened
        if dialog.windowObj and dialog.windowObj.visible then
            dialog.windowObj:close()
        end

        host.song = renoise.song()
        --reset zoom state
        preferences.gridXZoom.value = geometry.clamp(
            math.max(host.song.selected_pattern.number_of_lines, preferences.gridWidth.value) /
            preferences.gridWidth.value,
            defaultPreferences.gridXZoomMin,
            defaultPreferences.gridXZoomMax)
        --reset vars
        grid.lastTrackIndex = nil
        controls.currentNoteVelocity = 255
        controls.currentNotePan = 255
        controls.currentNoteDelay = 0
        controls.currentNoteEndDelay = 0
        preview.currentNoteVelocityPreview = 127
        controls.currentNoteEndVelocity = 255
        timeline.currentEditPos = 0
        module.refreshStates.updateGridCanvas = true
        --set new observers
        host.song.transport.lpb_observable:add_notifier(function()
            module.refreshStates.updateGridCanvas = true
            module.refreshStates.refreshPianoRollNeeded = true
            module.refreshStates.refreshTimeline = true
        end)
        host.song.instruments_observable:add_notifier(function()
            observeInstruments(host.song.instruments)
            obsColumnRefresh()
        end)
        observeInstruments(host.song.instruments)
        host.song.selected_pattern_track_observable:add_notifier(obsPianoRefresh)
        host.song.selected_pattern_observable:add_notifier(function()
            cancelNoteDrag()
            obsPianoRefresh()
            if not host.song.selected_pattern:has_line_notifier(lineNotifier) then
                host.song.selected_pattern:add_line_notifier(lineNotifier)
            end
            if not host.song.selected_pattern.number_of_lines_observable:has_notifier(numberOfLinesNotifier) then
                host.song.selected_pattern.number_of_lines_observable:add_notifier(numberOfLinesNotifier)
            end
            editor.pasteCursor = {}
            dialog.stepSlider.value = 0
            module.refreshStates.updateGridCanvas = true
            module.refreshStates.refreshPianoRollNeeded = true
            module.refreshStates.refreshTimeline = true
        end)
        host.song.selected_pattern:add_line_notifier(lineNotifier)
        if not host.song.selected_pattern.number_of_lines_observable:has_notifier(numberOfLinesNotifier) then
            host.song.selected_pattern.number_of_lines_observable:add_notifier(numberOfLinesNotifier)
        end
        host.song.selected_track_observable:add_notifier(function()
            cancelNoteDrag()
            obsPianoRefresh()
            if not host.canEditNotes() then
                suspendNoteEditing()
            end
            module.refreshStates.refreshTimeline = true
            observeTrack(host.song.selected_track)
            editor.pasteCursor = {}
            controls.currentInstrument = nil
            grid.patternInstrument = nil
            module.refreshStates.refreshControls = true
        end)
        observeTrack(host.song.selected_track)
        --transport observable
        host.song.transport.playing_observable:add_notifier(obsColumnRefresh)
        --clear selection and refresh piano roll
        obsPianoRefresh()
        obsColumnRefresh()
        module.refreshStates.refreshTimeline = true
    end

    local function refreshLoopState()
        --check loop stats
        local currentloopingrange
        local transport = host.song.transport
        local loopstart = (transport.loop_start.line / 1000) + transport.loop_start.sequence
        local loopend = (transport.loop_end.line / 1000) + transport.loop_end.sequence - 0.001
        local editpos = (transport.edit_pos.line / 1000) + transport.edit_pos.sequence
        if editpos >= math.floor(loopstart) and editpos <= math.ceil(loopend) and not (transport.loop_start_beats == 0 and transport.loop_end_beats == transport.song_length_beats) then
            currentloopingrange = tostring(transport.loop_start) ..
                "-" .. tostring(transport.loop_end) .. "-" .. tostring(transport.edit_pos)
        end
        if timeline.loopingrange ~= currentloopingrange then
            timeline.loopingrange = currentloopingrange
            module.refreshStates.refreshTimeline = true
            module.refreshStates.refreshControls = true
        end
    end

    --app idle
    local function appIdleEvent()
        --only process when window is created and visible
        if dialog.windowObj and dialog.windowObj.visible then
            if not host.canEditNotes() then
                refreshLoopState()
                if auxiliaryUi.dialogVars.preferencesWasShown and auxiliaryUi.dialogVars.preferencesObj
                    and not auxiliaryUi.dialogVars.preferencesObj.visible then
                    colors.initColors()
                    dialog.vbw.canvas:update()
                    auxiliaryUi.dialogVars.preferencesWasShown = false
                    module.refreshStates.refreshAfterPreferencesClose = false
                    dialog.restoreFocus()
                end
                if module.refreshStates.refreshPianoRollNeeded then grid.fillPianoRoll() end
                if module.refreshStates.refreshControls then controls.refreshNoteControls() end
                return
            end
            local now = os.clock()
            --refresh modifier states, when keys are pressed outside focus
            local keyState = host.app.key_modifier_states
            --swap alt and control?
            if preferences.swapCtrlAlt.value then
                if (keyState["alt"] == "pressed" and input.modifier.keyControl == false) or (keyState["alt"] == "released" and input.modifier.keyControl == true) then
                    input.modifier.keyControl = not input.modifier.keyControl
                    module.refreshStates.refreshControls = true
                end
                if (keyState["control"] == "pressed" and input.modifier.keyAlt == false) or (keyState["control"] == "released" and input.modifier.keyAlt == true) then
                    input.modifier.keyAlt = not input.modifier.keyAlt
                    --reset loop mini slider state
                    if input.modifier.keyAlt == false then
                        mouse.xypadpos.loopslider = nil
                    end
                    module.refreshStates.refreshControls = true
                end
            else
                if (keyState["alt"] == "pressed" and input.modifier.keyAlt == false) or (keyState["alt"] == "released" and input.modifier.keyAlt == true) then
                    input.modifier.keyAlt = not input.modifier.keyAlt
                    module.refreshStates.refreshControls = true
                end
                if (keyState["control"] == "pressed" and input.modifier.keyControl == false) or (keyState["control"] == "released" and input.modifier.keyControl == true) then
                    input.modifier.keyControl = not input.modifier.keyControl
                    --reset loop mini slider state
                    if input.modifier.keyControl == false then
                        mouse.xypadpos.loopslider = nil
                    end
                    module.refreshStates.refreshControls = true
                end
            end

            if (keyState["shift"] == "pressed" and input.modifier.keyShift == false) or (keyState["shift"] == "released" and input.modifier.keyShift == true) then
                input.modifier.keyShift = not input.modifier.keyShift
                --reset loop mini slider state
                if input.modifier.keyShift == false then
                    mouse.xypadpos.loopslider = nil
                end
                module.refreshStates.refreshControls = true
            end
            --refresh when preferences is closed
            if (not auxiliaryUi.dialogVars.preferencesObj or (auxiliaryUi.dialogVars.preferencesObj and not auxiliaryUi.dialogVars.preferencesObj.visible)) and module.refreshStates.refreshAfterPreferencesClose then
                module.refreshStates.refreshAfterPreferencesClose = false
                module.refreshStates.refreshPianoRollNeeded = true
                module.refreshStates.updateGridCanvas = true
                module.refreshStates.refreshTimeline = true
            end
            --process eraser mode, when there is still a selection
            if mouse.xypadpos.leftClick == true and mouse.xypadpos.removemode == true and #selection.noteSelection > 0 then
                module.refreshStates.blockLineModifier = true
                editor.removeNoteInPattern(host.song, selection.noteSelection[1].column, selection.noteSelection[1].line, selection.noteSelection[1].len)
                preview.stopInstrumentNoteIfPlaying(host.song, selection.noteSelection[1])
                selection.noteSelection = {}
                module.refreshStates.refreshPianoRollNeeded = true
            end
            --process after edit features
            if not dragRefreshPending and editor.afterEditProcessTime ~= nil and editor.afterEditProcessTime < now - 0.1 then
                editor.afterEditProcess()
            end
            --refresh control, when needed
            if module.refreshStates.refreshControls then
                controls.refreshNoteControls()
            end
            --refresh pianoroll, when needed
            if module.refreshStates.refreshPianoRollNeeded then
                grid.fillPianoRoll()
            end
            --refresh timeline, when needed
            if module.refreshStates.refreshTimeline then
                timeline.fillTimeline()
            end
            --refresh chord states
            if module.refreshStates.refreshChordDetection and preferences.chordDetection.value then
                scale.refreshDetectedChord()
            end
            --if needed refresh histogram
            if module.refreshStates.refreshHistogram then
                module.refreshStates.refreshHistogram = false
                if histogram.histogramObj and histogram.histogramObj.visible then
                    histogram.refreshHistogramWindow()
                end
            end
            --key info state
            if input.lastKeyInfoTime and input.lastKeyInfoTime + preferences.keyInfoTime.value < now then
                dialog.vbw["key_state"].text = ""
            end
            --refresh playback pos indicator
            timeline.refreshPlaybackPosIndicator()
            --edit pos render
            timeline.refreshEditPosIndicator()

            refreshLoopState()
            --instrument scale obs
            if preferences.scaleHighlightingType.value == 4 and controls.currentInstrument and host.song.instruments[controls.currentInstrument + 1] then
                local temp = tostring(host.song.instruments[controls.currentInstrument + 1].trigger_options.scale_key) ..
                    tostring(host.song.instruments[controls.currentInstrument + 1].trigger_options.scale_mode)
                if temp ~= scale.instrumentScaleMode then
                    scale.instrumentScaleMode = temp
                    module.refreshStates.refreshPianoRollNeeded = true
                end
            end
            --midi in init handling
            if preferences.midiIn.value and not module.midiDevice and preferences.midiDevice.value ~= "" then
                --check if the device is present
                local temp = renoise.Midi.available_input_devices()
                for i = 1, #temp do
                    if temp[i] == preferences.midiDevice.value then
                        --init device
                        module.midiDevice = renoise.Midi.create_input_device(preferences.midiDevice.value, input.midiInCallback)
                        break
                    end
                end
                if not module.midiDevice then
                    controls.showStatus("Error: Cant initialize midi in device: " .. preferences.midiDevice.value)
                    --disable midi in
                    preferences.midiIn.value = false
                    module.midiDevice = nil
                end
            elseif not preferences.midiIn.value and module.midiDevice then
                if module.midiDevice.is_open then
                    module.midiDevice:close()
                end
                module.midiDevice = nil
            end
            --
            preview.expirePreviewNotes(host.song, now)
            --refresh after prefernces changes
            if auxiliaryUi.dialogVars.preferencesWasShown and auxiliaryUi.dialogVars.preferencesObj and not auxiliaryUi.dialogVars.preferencesObj.visible then
                dialog.restoreFocus()
                module.refreshStates.refreshControls = true
                module.refreshStates.refreshPianoRollNeeded = true
                --apply new highlighting colors
                colors.initColors()
                module.refreshStates.refreshPianoRollNeeded = true
                auxiliaryUi.dialogVars.preferencesWasShown = false
            end
        else
            cancelNoteDrag()
            --set follow player back
            if module.wasFollowPlayer ~= nil then
                host.song.transport.follow_player = module.wasFollowPlayer
                module.wasFollowPlayer = nil
            end
            --close editing windows
            if auxiliaryUi.dialogVars.setScaleObj and auxiliaryUi.dialogVars.setScaleObj.visible then
                auxiliaryUi.dialogVars.setScaleObj:close()
            end
            --allow histogram be open without piano roll main dialog
            --if histogramObj and histogramObj.visible then
            --    histogramObj:close()
            --end
            if auxiliaryUi.dialogVars.penSettingsObj and auxiliaryUi.dialogVars.penSettingsObj.visible then
                auxiliaryUi.dialogVars.penSettingsObj:close()
            end
        end
    end

    --edit in pianoroll main function
    function module.main_function(hidden)
        --setup observers
        if not host.tool.app_new_document_observable:has_notifier(appNewDoc) then
            host.tool.app_new_document_observable:add_notifier(appNewDoc)
            appNewDoc()
        end

        if not host.tool.app_idle_observable:has_notifier(appIdleEvent) then
            host.tool.app_idle_observable:add_notifier(appIdleEvent)
        end

        --only create pianoroll grid, when window is not created and not visible
        if not dialog.windowObj or not dialog.windowObj.visible then
            cancelNoteDrag()
            timeline.lastStepOn = nil
            --reset lowest / highest note for center view
            grid.lowestNote = nil
            grid.highestNote = nil
            controls.currentInstrument = nil
            --reset ghost track
            grid.currentGhostTrack = nil
            --reset note selection
            selection.noteSelection = {}
            --reset note playing
            timeline.notesPlaying = {}
            timeline.notesPlayingLine = {}
            --pen mode is default
            input.penMode = not preferences.forceSelectMode.value
            --create main dialog
            if not dialog.windowContent or module.refreshStates.rebuildWindowDialog then
                --init colors
                colors.initColors()
                --setup grid settings
                geometry.gridStepSizeW = defaultPreferences.gridStepSizeW
                geometry.gridStepSizeH = defaultPreferences.gridStepSizeH
                geometry.gridSpacing = preferences.gridSpacing.value
                geometry.gridWidth = preferences.gridWidth.value
                geometry.pianoKeyWidth = geometry.gridStepSizeW * 4
                --reset zoom state
                preferences.gridXZoom.value = geometry.clamp(
                    math.max(host.song.selected_pattern.number_of_lines, preferences.gridWidth.value) /
                    preferences.gridWidth.value,
                    defaultPreferences.gridXZoomMin,
                    defaultPreferences.gridXZoomMax)
                --limit gridHeight
                preferences.gridHeight.value = geometry.clamp(preferences.gridHeight.value, 16, 64)
                geometry.gridHeight = preferences.gridHeight.value
                geometry.stepOffset = 0
                -- default offset
                geometry.noteOffset = geometry.clamp(28, 0, 119 - geometry.gridHeight)
                --reset note btn table
                grid.noteButtons = {}
                dialog.vb = renoise.ViewBuilder()
                dialog.vbw = dialog.vb.views
                dialog.createPianoRollDialog(geometry.gridWidth, geometry.gridHeight, geometry.gridStepSizeW, geometry.gridStepSizeH)
            end
            --fill new created pianoroll, timeline and refresh controls
            controls.refreshNoteControls()
            if host.canEditNotes() then timeline.fillTimeline() end
            grid.fillPianoRoll()
            --center note view
            if grid.lowestNote ~= nil and preferences.centerViewOnOpen.value then
                geometry.noteOffset = geometry.clamp(math.floor(((grid.lowestNote + grid.highestNote) / 2) - (geometry.gridHeight / 2)), 0,
                    dialog.noteSlider.max - dialog.noteSlider.pagestep)
            end
            dialog.setScrollbarValue(dialog.noteSlider.max - dialog.noteSlider.pagestep - geometry.noteOffset, dialog.noteSlider)

            module.refreshStates.refreshPianoRollNeeded = true
            --reset rebuild flag
            module.refreshStates.rebuildWindowDialog = false
            --show dialog
            dialog.windowObj = host.app:show_custom_dialog("Simple Pianoroll v" .. host.manifest:property("Version").value, dialog.windowContent,
                function(_, key)
                    local handled
                    if not host.canEditNotes() then return key end
                    --always disable edit mode because of side effects
                    host.song.transport.edit_mode = false
                    --process key shortcuts
                    handled = input.handleKeyEvent(key)
                    --return key to host
                    if not handled then
                        return key
                    end
                end, {
                    send_key_repeat = true,
                    send_key_release = true,
                })
            --stay hidden, if needed
            if hidden then
                dialog.windowObj:close()
            end
        else
            --reset ghost track
            grid.currentGhostTrack = nil
            --refresh pianoroll
            module.refreshStates.refreshPianoRollNeeded = true
            dialog.restoreFocus()
        end
    end
end
