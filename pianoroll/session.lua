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

    local pausedFollowTransport

    --function to pause follow player for editing
    function module.pauseFollowPlayerWhileEditing(force)
        local transport = host.song.transport
        if transport.follow_player and (force or preferences.pauseFollowPlayerWhileEditing.value) then
            pausedFollowTransport = transport
            module.wasFollowPlayer = true
            transport.follow_player = false
        end
    end

    local function restoreFollowPlayer()
        if not pausedFollowTransport then return end
        local transport, previous = pausedFollowTransport, module.wasFollowPlayer
        pausedFollowTransport, module.wasFollowPlayer = nil, nil
        transport.follow_player = previous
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
        mouse.cancelNoteDragScroll()
        if dragRefreshPending then
            dragRefreshPending = false
            module.refreshStates.refreshPianoRollNeeded = true
            if editor.afterEditProcessTime ~= nil then
                editor.afterEditProcessTime = -math.huge
            end
        end
    end

    local function cancelNoteDrag()
        mouse.cancelNoteDragScroll()
        mouse.cancelPianoKeys()
        mouse.cancelTimelineDrag()
        mouse.cancelSongScrub()
        mouse.cancelGridPreview()
        if timeline.cancelPositionBarClick then timeline.cancelPositionBarClick() end
        if dragRefreshPending then
            dragRefreshPending = false
            editor.afterEditProcessTime = nil
        end
        grid.cancelDragMeasurement()
    end

    local dirtyPatternLines = {}
    local patternNotesCurrent = false
    local observedPattern
    module.noteContentRevision = 0

    local function invalidateNoteContent()
        module.noteContentRevision = module.noteContentRevision + 1
    end

    function module.markPatternNotesCurrent()
        patternNotesCurrent = true
    end

    function module.takePatternLineChanges()
        local changes = dirtyPatternLines
        dirtyPatternLines = {}
        return changes
    end

    --refresh notifier for observers
    local function obsPianoRefresh()
        invalidateNoteContent()
        --clear note selection
        selection.noteSelection = {}
        selection.resetPatternSnapshot()
        patternNotesCurrent = false
        dirtyPatternLines = {}
        --set refresh flags
        module.refreshStates.refreshPianoRollNeeded = true
    end

    --will be called when the visibility of columns will be changed
    local function obsColumnRefresh()
        invalidateNoteContent()
        module.refreshStates.refreshControls = true
        module.refreshStates.refreshPianoRollNeeded = true
        module.refreshStates.refreshChordDetection = true
        if geometry.songView and geometry.songView.enabled() then
            if modules.profiler and modules.profiler.active then modules.profiler.count("grid.invalidate.columns") end
            module.refreshStates.updateGridCanvas = true
        end
    end

    local function observeColumnRefresh(observable)
        if not observable:has_notifier(obsColumnRefresh) then
            observable:add_notifier(obsColumnRefresh)
        end
    end

    local function observeTrack(track)
        if track.visible_note_columns_observable then observeColumnRefresh(track.visible_note_columns_observable) end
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
        if host.isPhraseMode() then return end
        if pos.pattern == host.song.selected_pattern_index then
            if pos.track == host.song.selected_track_index then
                dirtyPatternLines[pos.line] = true
                invalidateNoteContent()
            elseif pos.track == grid.currentGhostTrack then
                module.refreshStates.updateGhostTrackCanvas = true
            end
        end
        --when global flag is set, then piano roll refresh on specific events will be blocked
        if not module.refreshStates.blockLineModifier then
            module.refreshStates.refreshPianoRollNeeded = true
        end
    end

    local function numberOfLinesChanged(binding)
        local oldLength = binding.length
        binding.length = binding.pattern.number_of_lines
        if host.isPhraseMode() or not host.canEditNotes() then return end
        if patternNotesCurrent and binding.length > oldLength then
            local lines = host.song.selected_pattern_track.lines
            for _, note in pairs(grid.noteData) do
                local endLine = note.line + note.len
                if not note.noteoff and endLine > oldLength and endLine <= binding.length then
                    local column = lines[endLine]:note_column(note.column)
                    if column.note_value == 121 then column.note_value = 120 end
                end
            end
        end
        module.refreshStates.refreshTimeline = true
        module.refreshStates.updateGridCanvas = true
        module.refreshStates.updateGhostTrackCanvas = true
        obsPianoRefresh()
    end

    local function detachPattern()
        local binding = observedPattern
        observedPattern = nil
        patternNotesCurrent = false
        if binding then
            -- A removed pattern can invalidate its observers before the selection changes.
            pcall(function() binding.pattern:remove_line_notifier(binding.onLine) end)
            pcall(function() binding.lengthObservable:remove_notifier(binding.onLength) end)
        end
    end

    local function observeSelectedPattern()
        detachPattern()
        local pattern = host.song.selected_pattern
        local binding = {pattern = pattern, length = pattern.number_of_lines,
            lengthObservable = pattern.number_of_lines_observable}
        binding.onLine = function(pos)
            if observedPattern == binding then lineNotifier(pos) end
        end
        binding.onLength = function()
            if observedPattern == binding then numberOfLinesChanged(binding) end
        end
        observedPattern = binding
        pattern:add_line_notifier(binding.onLine)
        binding.lengthObservable:add_notifier(binding.onLength)
    end

    local function suspendNoteEditing()
        if modules.noteLane and preferences.showNoteLane.value then modules.noteLane.reset() end
        editor.afterEditProcessTime = nil
        module.refreshStates.blockLineModifier = false
        module.refreshStates.refreshHistogram = false
        module.refreshStates.refreshChordDetection = false
        grid.resetGhostLayer()
        mouse.cancelNoteInteraction()
        input.clearHeldNotes()
        preview.stopPreviewNotes(host.song)
        preview.stopPhrase()
        timeline.notesPlaying = {}
        timeline.notesPlayingLine = {}
        timeline.notesOnStep = {}
        timeline.lastStepOn = nil
        timeline.lastEditPos = nil
        local dialogs = auxiliaryUi.dialogVars
        for _, window in pairs({histogram.histogramObj, dialogs.setScaleObj, dialogs.penSettingsObj, dialogs.sequencerObj}) do
            if window.visible then window:close() end
        end
        restoreFollowPlayer()
    end

    local function detachPhrase()
        local context = host.phraseContext
        if not context then return end
        for _, detach in ipairs(context.detach) do
            -- A removed Renoise object may already have invalidated its observables.
            pcall(detach)
        end
        context.detach = {}
    end

    local function indexAfterListChange(index, change)
        if change.type == "insert" then
            return change.index <= index and index + 1 or index
        elseif change.type == "remove" then
            if change.index == index then return nil end
            return change.index < index and index - 1 or index
        elseif change.type == "swap" then
            if change.index1 == index then return change.index2 end
            if change.index2 == index then return change.index1 end
        end
        return index
    end

    local function observePhrase(context)
        local phrase, instrument, song = context.phrase, context.instrument, context.song
        local function observe(observable, callback)
            observable:add_notifier(callback)
            context.detach[#context.detach + 1] = function() observable:remove_notifier(callback) end
        end
        local function refreshPhrase()
            if host.phraseContext ~= context or not context.valid then return end
            invalidateNoteContent()
            module.refreshStates.refreshPianoRollNeeded = true
            module.refreshStates.refreshTimeline = true
            module.refreshStates.updateGridCanvas = true
            module.refreshStates.refreshControls = true
        end
        local function invalidatePhrase()
            if host.phraseContext ~= context or not context.valid then return end
            context.valid = false
            detachPhrase()
            cancelNoteDrag()
            suspendNoteEditing()
            obsPianoRefresh()
            module.refreshStates.refreshControls = true
        end
        local function followListIndex(field, change)
            if host.phraseContext ~= context or not context.valid then return end
            local index = indexAfterListChange(context[field], change)
            if index then
                context[field] = index
            else
                if field == "instrumentIndex" then preview.clearPhrasePlayback() end
                invalidatePhrase()
            end
        end
        local function phraseLineChanged(pos)
            if host.phraseContext ~= context or not context.valid then return end
            dirtyPatternLines[pos.line] = true
            invalidateNoteContent()
            if not module.refreshStates.blockLineModifier then
                module.refreshStates.refreshPianoRollNeeded = true
            end
        end
        phrase:add_line_notifier(phraseLineChanged)
        context.detach[#context.detach + 1] = function() phrase:remove_line_notifier(phraseLineChanged) end
        observe(song.instruments_observable, function(change) followListIndex("instrumentIndex", change) end)
        observe(instrument.phrases_observable, function(change) followListIndex("phraseIndex", change) end)
        observe(phrase.name_observable, function()
            module.refreshStates.refreshControls = true
        end)
        observe(phrase.playback_mode_observable, function()
            if host.phraseContext ~= context or not context.valid then return end
            context.isScript = phrase.playback_mode == renoise.InstrumentPhrase.PLAY_SCRIPT
            cancelNoteDrag()
            suspendNoteEditing()
            obsPianoRefresh()
            refreshPhrase()
        end)
        observe(phrase.number_of_lines_observable, refreshPhrase)
        observe(phrase.lpb_observable, refreshPhrase)
        observe(phrase.visible_note_columns_observable, refreshPhrase)
        observe(phrase.volume_column_visible_observable, refreshPhrase)
        observe(phrase.panning_column_visible_observable, refreshPhrase)
        observe(phrase.delay_column_visible_observable, refreshPhrase)
        observe(phrase.instrument_column_visible_observable, refreshPhrase)
        observe(instrument.samples_observable, refreshPhrase)
        for column = 1, renoise.InstrumentPhrase.MAX_NUMBER_OF_NOTE_COLUMNS do
            observe(phrase:column_is_muted_observable(column), refreshPhrase)
        end
    end

    local function appReleaseDoc()
        if host.documentChanging then return end
        -- Renoise can still deliver UI events while the next song is loading.
        host.documentChanging = true
        if host.phraseContext then host.phraseContext.valid = false end
        detachPhrase()
        detachPattern()
        grid.resetDrumKit()
        cancelNoteDrag()
        if host.song then suspendNoteEditing() end
        if geometry.songView then geometry.songView.reset() end
        host.phraseContext = nil
        host.song = nil
        if dialog.windowObj and dialog.windowObj.visible then dialog.windowObj:close() end
    end

    --on each new song, reset piano roll and setup locals
    local function appNewDoc()
        if not host.documentChanging then
            restoreFollowPlayer()
            detachPattern()
            if geometry.songView then geometry.songView.reset() end
            grid.resetGhostLayer()
            grid.resetDrumKit()
            cancelNoteDrag()
            detachPhrase()
            if host.isPhraseMode() then preview.clearPhrasePlayback() end
            host.phraseContext = nil
            if dialog.windowObj and dialog.windowObj.visible then dialog.windowObj:close() end
        end

        host.song = renoise.song()
        if not host.song then return end
        host.documentChanging = false
        --reset zoom state
        geometry.resetHorizontalViewport()
        preferences.gridXZoom.value = geometry.maxHorizontalZoom(host.song.selected_pattern.number_of_lines, preferences.gridWidth.value)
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
            if not host.isPhraseMode() then module.refreshStates.refreshControls = true end
        end)
        host.song.instruments_observable:add_notifier(function()
            observeInstruments(host.song.instruments)
            obsColumnRefresh()
        end)
        observeInstruments(host.song.instruments)
        host.song.selected_pattern_track_observable:add_notifier(function()
            if not host.isPhraseMode() then obsPianoRefresh() end
        end)
        host.song.selected_pattern_observable:add_notifier(function()
            observeSelectedPattern()
            if host.isPhraseMode() then return end
            cancelNoteDrag()
            input.clearHeldNotes()
            obsPianoRefresh()
            editor.pasteCursor = {}
            if dialog.stepSlider and not (geometry.songView and geometry.songView.enabled()) then
                geometry.setHorizontalStart(0, host.song.selected_pattern.number_of_lines)
                dialog.stepSlider.value = 0
            end
            if modules.profiler and modules.profiler.active then modules.profiler.count("grid.invalidate.pattern") end
            module.refreshStates.updateGridCanvas = true
            module.refreshStates.refreshPianoRollNeeded = true
            module.refreshStates.refreshTimeline = true
        end)
        if host.song.selected_sequence_index_observable then
            host.song.selected_sequence_index_observable:add_notifier(function()
                if not geometry.songView.enabled() then return end
                mouse.cancelNoteInteraction()
                obsPianoRefresh()
                editor.pasteCursor = {}
                if modules.profiler and modules.profiler.active then modules.profiler.count("grid.invalidate.sequence") end
                module.refreshStates.updateGridCanvas = true
                module.refreshStates.refreshTimeline = true
            end)
        end
        observeSelectedPattern()
        host.song.selected_track_observable:add_notifier(function()
            observeTrack(host.song.selected_track)
            if host.isPhraseMode() then return end
            cancelNoteDrag()
            if geometry.songView and geometry.songView.enabled() then
                mouse.cancelNoteInteraction()
                module.refreshStates.updateGridCanvas = true
            end
            input.clearHeldNotes()
            obsPianoRefresh()
            if not host.canEditNotes() then
                suspendNoteEditing()
            end
            module.refreshStates.refreshTimeline = true
            editor.pasteCursor = {}
            controls.currentInstrument = nil
            grid.patternInstrument = nil
            module.refreshStates.refreshControls = true
        end)
        observeTrack(host.song.selected_track)
        --transport observable
        local song = host.song
        song.transport.playing_observable:add_notifier(function()
            if song.transport.playing then
                mouse.cancelPianoKeys()
                mouse.cancelSongScrub()
                mouse.cancelGridPreview()
                input.clearHeldNotes()
                preview.stopPreviewNotes(song)
            end
            obsColumnRefresh()
        end)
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

    local function refreshMidiInput()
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
    end

    --app idle
    local function appIdleEvent()
        if host.documentChanging or not host.song then return end
        if host.isDevelopmentBuild then grid.flushCanvasMeasurement(os.clock()) end
        --only process when window is created and visible
        if dialog.windowObj and dialog.windowObj.visible then
            if scale.instrumentScaleChanged() then
                module.refreshStates.refreshPianoRollNeeded = true
            end
            if host.isPhraseMode() then
                if auxiliaryUi.dialogVars.preferencesWasShown and auxiliaryUi.dialogVars.preferencesObj
                    and not auxiliaryUi.dialogVars.preferencesObj.visible then
                    colors.initColors()
                    auxiliaryUi.dialogVars.preferencesWasShown = false
                    module.refreshStates.refreshPianoRollNeeded = true
                    module.refreshStates.updateGridCanvas = true
                    module.refreshStates.refreshControls = true
                    dialog.restoreFocus()
                end
                if host.canEditNotes() and input.updatePointerModifiers() then mouse.updateCursor() end
                if module.refreshStates.refreshControls then controls.refreshNoteControls() end
                if module.refreshStates.refreshPianoRollNeeded then grid.fillPianoRoll() end
                if host.canEditNotes() then
                    if module.refreshStates.refreshTimeline then timeline.fillTimeline() end
                    timeline.refreshEditPosIndicator()
                    preview.expirePreviewNotes(host.song, os.clock())
                    if module.refreshStates.refreshChordDetection and preferences.chordDetection.value then
                        scale.refreshDetectedChord()
                    end
                    if module.refreshStates.refreshHistogram then
                        module.refreshStates.refreshHistogram = false
                        if histogram.histogramObj and histogram.histogramObj.visible then histogram.refreshHistogramWindow() end
                    end
                    if input.lastKeyInfoTime and input.lastKeyInfoTime + preferences.keyInfoTime.value < os.clock() then
                        dialog.vbw.key_state.text = ""
                        input.lastKeyInfoTime = nil
                    end
                    refreshMidiInput()
                end
                return
            end
            if not host.canEditNotes() then
                refreshLoopState()
                if auxiliaryUi.dialogVars.preferencesWasShown and auxiliaryUi.dialogVars.preferencesObj
                    and not auxiliaryUi.dialogVars.preferencesObj.visible then
                    colors.initColors()
                    dialog.refreshGridBackground(true)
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
                module.refreshStates.refreshControls = true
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
            elseif module.refreshStates.updateGhostTrackCanvas then
                grid.refreshGhostLayer()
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
            refreshMidiInput()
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
            if geometry.songView and geometry.songView.total > 0 then geometry.songView.reset() end
            grid.resetGhostLayer()
            grid.resetDrumKit()
            input.clearHeldNotes()
            if host.isPhraseMode() then
                preview.stopPhraseNotePreviews()
                preview.stopPhrase()
            end
            restoreFollowPlayer()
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
            if auxiliaryUi.dialogVars.sequencerObj and auxiliaryUi.dialogVars.sequencerObj.visible then
                auxiliaryUi.dialogVars.sequencerObj:close()
            end
        end
    end

    if modules.profiler then appIdleEvent = modules.profiler.wrap("lua.session.idle", appIdleEvent) end

    --edit in pianoroll main function
    local function initializeSession()
        --setup observers
        if not host.tool.app_new_document_observable:has_notifier(appNewDoc) then
            host.tool.app_new_document_observable:add_notifier(appNewDoc)
            if host.tool.app_release_document_observable then
                host.tool.app_release_document_observable:add_notifier(appReleaseDoc)
            end
            if host.tool.tool_will_unload_observable then
                host.tool.tool_will_unload_observable:add_notifier(mouse.cancelNoteDragScroll)
                host.tool.tool_will_unload_observable:add_notifier(mouse.cancelSongScrub)
                host.tool.tool_will_unload_observable:add_notifier(mouse.cancelGridPreview)
            end
            if host.tool.app_resigned_active_observable then
                host.tool.app_resigned_active_observable:add_notifier(mouse.cancelNoteDragScroll)
                host.tool.app_resigned_active_observable:add_notifier(mouse.cancelGridPreview)
            end
            appNewDoc()
        end

        if not host.tool.app_idle_observable:has_notifier(appIdleEvent) then
            host.tool.app_idle_observable:add_notifier(appIdleEvent)
        end

    end

    local function openWindow(hidden)
        --only create pianoroll grid, when window is not created and not visible
        if not dialog.windowObj or not dialog.windowObj.visible then
            if modules.noteLane and preferences.showNoteLane.value then modules.noteLane.reset() end
            cancelNoteDrag()
            input.clearHeldNotes()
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
                geometry.resetHorizontalViewport()
                local steps = host.canEditNotes() and host.noteTarget().numberOfLines or host.song.selected_pattern.number_of_lines
                preferences.gridXZoom.value = geometry.maxHorizontalZoom(steps)
                --limit gridHeight
                preferences.gridHeight.value = geometry.clamp(preferences.gridHeight.value, 16, 64)
                geometry.gridHeight = preferences.gridHeight.value
                geometry.stepOffset = 0
                -- default offset
                geometry.centerNoteViewport(28 + math.floor((geometry.gridHeight - 1) / 2))
                --reset note btn table
                grid.noteButtons = {}
                dialog.vb = renoise.ViewBuilder()
                dialog.vbw = dialog.vb.views
                dialog.createPianoRollDialog(geometry.gridWidth, geometry.gridHeight, geometry.gridStepSizeW, geometry.gridStepSizeH)
            end
            --fill new created pianoroll, timeline and refresh controls
            if host.isPhraseMode() then module.refreshStates.refreshChordDetection = true end
            controls.refreshNoteControls()
            grid.fillPianoRoll(nil, not hidden)
            if host.canEditNotes() then timeline.fillTimeline() end
            --center note view
            if grid.lowestNote ~= nil and preferences.centerViewOnOpen.value then
                geometry.centerNoteViewport(math.floor((grid.lowestNote + grid.highestNote) / 2))
                module.refreshStates.updateGridCanvas = true
            end
            dialog.syncNoteScrollbar()

            module.refreshStates.refreshPianoRollNeeded = true
            --reset rebuild flag
            module.refreshStates.rebuildWindowDialog = false
            --show dialog
            local title = "Simple Pianoroll v" .. host.manifest:property("Version").value
            local buildInfo = host.manifest:property("BuildInfo").value
            if buildInfo == "Beta" or buildInfo:match("^Beta · ") then
                title = title .. " - Beta"
                local commit = buildInfo:match(", Commit: (%x+)$")
                if commit then title = title .. " (" .. commit .. ")" end
            end
            dialog.windowObj = host.app:show_custom_dialog(title, dialog.windowContent,
                function(_, key)
                    if not host.canEditNotes() then return key end
                    if not host.isPhraseMode() then host.song.transport.edit_mode = false end
                    if not input.handleKeyEvent(key) then return key end
                end, {
                    send_key_repeat = true,
                    send_key_release = true,
                })
            --stay hidden, if needed
            if hidden then
                dialog.windowObj:close()
            elseif modules.scaleDialog then
                modules.scaleDialog.refreshControls()
            end
        else
            --reset ghost track
            grid.currentGhostTrack = nil
            --refresh pianoroll
            module.refreshStates.refreshPianoRollNeeded = true
            dialog.restoreFocus()
        end
    end

    local function closeForTargetChange()
        editor.pasteCursor = {}
        cancelNoteDrag()
        suspendNoteEditing()
        if geometry.songView then geometry.songView.reset() end
        if dialog.windowObj and dialog.windowObj.visible then dialog.windowObj:close() end
        module.refreshStates.rebuildWindowDialog = true
    end

    function module.main_function(hidden)
        if host.documentChanging then return end
        initializeSession()
        if not host.song then return end
        if host.isPhraseMode() then
            closeForTargetChange()
            detachPhrase()
            host.phraseContext = nil
            obsPianoRefresh()
        end
        openWindow(hidden)
    end

    function module.openPhrase()
        if host.documentChanging then return end
        local song = renoise.song()
        local phrase = song and song.selected_phrase
        if not phrase then
            controls.showStatus("Select a phrase in the Phrase Editor first.")
            return
        end
        initializeSession()
        closeForTargetChange()
        detachPhrase()
        local instrument = song.selected_instrument
        local context = {
            song = song,
            instrument = instrument,
            phrase = phrase,
            instrumentIndex = song.selected_instrument_index,
            phraseIndex = song.selected_phrase_index,
            instrumentName = instrument.name,
            phraseName = phrase.name,
            valid = true,
            isScript = phrase.playback_mode == renoise.InstrumentPhrase.PLAY_SCRIPT,
            sample = 255,
            editLine = math.max(1, song.selected_phrase_line_index or 1),
            detach = {},
        }
        host.phraseContext = context
        observePhrase(context)
        obsPianoRefresh()
        openWindow()
    end
end
