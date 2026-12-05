return function(modules)
    local geometry = modules.geometry
    local host = modules.host
    local music = modules.music
    local pattern = modules.pattern
    local preferences = modules.settings.preferences
    local scale = modules.scale
    local selection = modules.selection
    local session = modules.session
    local colors = modules.colors
    local controls = modules.controls
    local dialog = modules.dialog
    local module = modules.grid
    local profiler = modules.profiler
    local timeline = modules.timeline
    local noteLane = modules.noteLane
    local ghostLayer = require("pianoroll.ui.ghost_layer")(modules)

    module.noteOnStep = {}
    local playbackEntries = {}

    local function removePlaybackEntry(key)
        local entry = playbackEntries[key]
        if entry then
            for step = entry.firstStep, entry.lastStep do
                local notes = module.noteOnStep[step]
                notes[key] = nil
                if next(notes) == nil then module.noteOnStep[step] = nil end
            end
            playbackEntries[key] = nil
        end
    end

    --table for save used notes
    module.noteButtons = {}

    module.noteData = {}
    module.neutralFold = false
    local foldMode, foldRefreshPending = "off", false
    local foldClasses
    local automaticFoldScaleLocked = false
    local foldSong, foldPhrase, foldTrackIndex, foldPatternIndex
    local pitchToReveal
    local availableKit, activeKit
    local getDrumKit = require("pianoroll.drum_kit")(function()
        session.refreshStates.refreshPianoRollNeeded = true
    end)

    local foldIcons = {
        off = "Icons/Transport_PatternJumpOn.bmp",
        used = "Icons/Transport_PatternJumpOn.bmp",
        scale = "Icons/Transport_ChordModeOn.bmp",
        drum = "Icons/Library.bmp",
    }
    local foldTooltips = {
        off = "Fold: Off",
        used = "Fold: Used Notes",
        scale = "Fold: Scale",
        drum = "",
    }

    local function hasActiveScale()
        return scale.currentScale == 2 or scale.currentScale == 3
    end

    function module.revealNotePitch(pitch)
        pitchToReveal = pitch
        session.refreshStates.refreshPianoRollNeeded = true
    end

    function module.toggleFold(turnOff)
        if turnOff then
            if foldMode == "off" then return end
            foldMode = "off"
        elseif foldMode == "off" and availableKit then
            foldMode = "drum"
        elseif (foldMode == "off" or foldMode == "drum") and next(module.noteData or {}) then
            foldMode = "used"
        elseif foldMode ~= "scale" and hasActiveScale() then
            foldMode = "scale"
        else
            foldMode = "off"
        end
        foldClasses = nil
        automaticFoldScaleLocked = foldMode == "scale" and preferences.scaleHighlightingType.value == 5
        session.refreshStates.refreshPianoRollNeeded = true
    end

    function module.resetDrumKit()
        getDrumKit(nil)
        availableKit, activeKit = nil, nil
    end

    function module.finishFoldGesture()
        if foldRefreshPending then session.refreshStates.refreshPianoRollNeeded = true end
    end

    local function refreshFold(target, notes, usedNoteIndices, opening)
        local song, phrase = host.song, host.phraseContext
        local trackIndex = not phrase and song.selected_track_index
        local patternIndex = not phrase and song.selected_pattern_index
        local patternChanged = patternIndex ~= foldPatternIndex
        foldPatternIndex = patternIndex
        local targetChanged = not rawequal(song, foldSong) or not rawequal(phrase, foldPhrase)
            or trackIndex ~= foldTrackIndex
        if targetChanged then
            foldSong, foldPhrase, foldTrackIndex = song, phrase, trackIndex
            foldClasses = nil
            automaticFoldScaleLocked = false
            pitchToReveal = nil
        end
        local instrumentIndex, instrument
        local editingPhrase = target and target.isPhrase
        if editingPhrase then
            instrument = target.instrument
        elseif target then
            instrumentIndex = controls.currentInstrument
            if instrumentIndex == nil then
                instrumentIndex = song.selected_instrument_index and song.selected_instrument_index - 1
            end
            local instruments = song.instruments
            instrument = instrumentIndex and instruments and instruments[instrumentIndex + 1]
        end
        availableKit = getDrumKit(instrument, editingPhrase)
        if availableKit and not editingPhrase then
            for _, note in ipairs(notes) do
                if note.ins ~= instrumentIndex or not availableKit.labels[note.note] then
                    availableKit = nil
                    break
                end
            end
        end
        local drumInvalidated = foldMode == "drum" and not availableKit
        if opening and availableKit then
            foldMode = "drum"
        elseif drumInvalidated then
            foldMode = "off"
        end
        if target and not targetChanged and not patternChanged and not drumInvalidated
            and (foldMode ~= "off" or geometry.foldedRows())
            and modules.mouse.noteGestureActive() then
            foldRefreshPending = true
            return false
        end
        foldRefreshPending = false
        local classes, extraPitches, scaleChanged
        if target and foldMode == "used" then
            foldClasses = foldClasses or {}
            classes = foldClasses
            for _, note in ipairs(notes) do classes[note.note % 12] = true end
        elseif target and foldMode == "scale" then
            local scaleType = preferences.scaleHighlightingType.value
            if scaleType ~= 5 then automaticFoldScaleLocked = false end
            if not automaticFoldScaleLocked then
                scale.usedNoteIndices = usedNoteIndices
                scaleChanged = scale.setScaleHighlighting(true)
                automaticFoldScaleLocked = scaleType == 5 and hasActiveScale()
            elseif dialog.vbw.currentscale.text == "" then
                scale.refreshScaleLabel()
            end
            if hasActiveScale() then
                classes, extraPitches = {}, {}
                for pitchClass = 0, 11 do
                    if scale.noteInScale(pitchClass) then classes[pitchClass] = true end
                end
                for _, note in ipairs(notes) do extraPitches[note.note] = true end
            elseif scaleType ~= 5 then
                foldMode = "off"
            end
        end
        local button = dialog.vbw.foldnotes
        if button then
            button.color = foldMode == "off" and colors.colorDefault or colors.colorStepOn
            if button.bitmap ~= foldIcons[foldMode] then button.bitmap = foldIcons[foldMode] end
            if button.tooltip ~= foldTooltips[foldMode] then button.tooltip = foldTooltips[foldMode] end
        end
        local drumKit = foldMode == "drum" and availableKit or nil
        local labelsChanged = activeKit ~= drumKit
        activeKit = drumKit
        local neutralFold = target ~= nil and foldMode ~= "off"
        local appearanceChanged = module.neutralFold ~= neutralFold
        module.neutralFold = neutralFold
        local foldChanged
        if activeKit then
            local pitches = activeKit.pitches
            if editingPhrase then
                local extra
                for _, note in ipairs(notes) do
                    local pitch = note.note
                    if not activeKit.labels[pitch] then
                        if not extra then
                            extra = {}
                            pitches = {unpack(pitches)}
                        end
                        if not extra[pitch] then
                            pitches[#pitches + 1] = pitch
                            extra[pitch] = true
                        end
                    end
                end
                if extra then table.sort(pitches) end
            end
            foldChanged = geometry.setFoldPitches(pitches)
        else
            foldChanged = geometry.setFoldClasses(classes, extraPitches)
        end
        local changed = foldChanged
        if foldMode ~= "off" and target and pitchToReveal then
            local row = geometry.noteValue2GridRowOffset(pitchToReveal, true)
            if row then
                local offset = geometry.noteOffset + row - geometry.clamp(row, 1, geometry.visibleNoteRows())
                if offset ~= geometry.noteOffset then
                    geometry.noteOffset = offset
                    changed = true
                end
            end
        end
        pitchToReveal = nil
        if changed or scaleChanged then
            session.refreshStates.updateGridCanvas = true
            if foldChanged and target and not target.isPhrase then session.refreshStates.updateGhostTrackCanvas = true end
            if changed then dialog.syncNoteScrollbar() end
        end
        return changed or scaleChanged or labelsChanged or appearanceChanged
    end

    local hiddenNoteRow = -120
    local minCutButtonWidth = 8

    function module.noteRowForIndex(note)
        -- Keep a note in the data model if its new pitch is hidden during a drag.
        return geometry.noteValue2GridRowOffset(note, true) or hiddenNoteRow
    end

    function module.noteKey(step, row, column)
        return tostring(step) .. "_" .. tostring(row) .. "_" .. tostring(column)
    end

    function module.findNoteAt(step, row, column)
        return module.noteData[module.noteKey(step, row, column)]
    end

    function module.reindexNotes(notes)
        -- Clear old keys before moving any note into a reused slot.
        for _, note in ipairs(notes) do
            if module.noteData[note.idx] == note then
                module.noteData[note.idx] = nil
            end
        end
        for _, note in ipairs(notes) do
            local row = module.noteRowForIndex(note.note)
            note.idx = module.noteKey(note.step, row, note.column)
            module.noteData[note.idx] = note
        end
    end

    local viewsByNoteKey = {}
    local notesByViewId = {}
    local nextViewId = 0

    function module.findNoteByButtonId(id)
        local entry = notesByViewId[id]
        if entry and entry.button.visible then
            return entry.views.note, entry.isRetrigger
        end
    end

    function module.getNoteButtons(key)
        local views = viewsByNoteKey[key]
        if views then
            return views.button
        end
    end

    local dragMeasurement, canvasMeasurement

    local function newCanvasMeasurement()
        return {background = 0, ghost = 0, selection = 0, position = 0, ruler = 0, noteLane = 0}
    end

    local function formatCanvasMeasurement(result)
        return string.format("%d background renders, %d ghost renders, %d selection renders, %d position bar renders, %d timeline ruler renders, %d note lane renders",
            result.background, result.ghost, result.selection, result.position, result.ruler, result.noteLane)
    end

    function module.recordCanvasRender(layer)
        if not host.isDevelopmentBuild or (profiler and profiler.active) then return end
        local counters = dragMeasurement and dragMeasurement.canvas
        if not counters then
            canvasMeasurement = canvasMeasurement or newCanvasMeasurement()
            canvasMeasurement.lastRender = os.clock()
            counters = canvasMeasurement
        end
        counters[layer] = counters[layer] + 1
    end

    function module.flushCanvasMeasurement(now)
        if profiler and profiler.active then return end
        if canvasMeasurement and now - canvasMeasurement.lastRender >= 0.25 then
            print("Simple Pianoroll canvas: " .. formatCanvasMeasurement(canvasMeasurement))
            canvasMeasurement = nil
        end
    end

    function module.startDragMeasurement()
        if host.isDevelopmentBuild and not dragMeasurement and not (profiler and profiler.active) then
            dragMeasurement = {quick = 0, full = 0, buttons = 0, retriggers = 0, canvas = newCanvasMeasurement()}
        end
    end

    function module.cancelDragMeasurement()
        dragMeasurement = nil
    end

    function module.finishDragMeasurement()
        local result = dragMeasurement
        dragMeasurement = nil
        if result and not (profiler and profiler.active) then
            print(string.format(
                "Simple Pianoroll drag: %d quick redraws, %d full refreshes, %d new note buttons, %d new retrigger segments, %s",
                result.quick, result.full, result.buttons, result.retriggers, formatCanvasMeasurement(result.canvas)
            ))
        end
    end

    local function createNoteButton(views, properties, isRetrigger)
        nextViewId = nextViewId + 1
        local id = "note_" .. nextViewId
        properties.id = id
        local button = dialog.vb:button(properties)
        if profiler and profiler.active then
            profiler.count(isRetrigger and "buttons.retrigger.created" or "buttons.note.created")
        end
        if dragMeasurement then
            local counter = isRetrigger and "retriggers" or "buttons"
            dragMeasurement[counter] = dragMeasurement[counter] + 1
        end
        notesByViewId[id] = {views = views, button = button, isRetrigger = isRetrigger}
        table.insert(module.noteButtons, button)
        dialog.vbw.pianorollColumns:add_child(button)
        return button
    end

    function module.clearNoteButtons()
        for _, button in ipairs(module.noteButtons) do
            dialog.vbw.pianorollColumns:remove_child(button)
        end
        for id in pairs(notesByViewId) do
            dialog.vbw[id] = nil
        end
        module.noteButtons = {}
        viewsByNoteKey = {}
        notesByViewId = {}
        nextViewId = 0
    end

    --enable a note button, when its visible, set correct length of the button
    function module.drawNotesToGrid(allNotes, reusableViews)
        local target = host.noteTarget()
        local ticksPerLine = target.tpl
        local l_song_st = target.columns
        local phraseSampleLabels = activeKit and target.isPhrase and l_song_st.instrument_column_visible and activeKit.sampleLabels
        local l_vbw = dialog.vbw
        local l_math_min = math.min
        local l_math_max = math.max
        local l_math_floor = math.floor
        local l_table_insert = table.insert
        local allNotes_length = #allNotes
        local isInSelection
        local isPlaying
        local column
        local current_note_line
        local current_note_step
        local current_note_rowIndex
        local current_note
        local current_note_len
        local current_note_string
        local current_note_vel
        local current_note_end_vel
        local current_note_pan
        local current_note_dly
        local current_note_end_dly
        local current_note_ins
        local noteoff
        local buttonWidth
        local retriggerWidth
        local delayWidth
        local addWidth
        local cutValue
        local gW = geometry.horizontalColumns()
        local gridWidthPx = geometry.gridWidth * geometry.gridStepSizeW
        local gridStepSizeWScaled = geometry.pixelsPerLine(gridWidthPx)


        --resort, left ones first, higest column
        if allNotes_length > 1 then
            table.sort(allNotes, function(a, b)
                local v1 = a.line
                local v2 = b.line
                if a.dly then
                    v1 = v1 + a.dly / 0x100
                end
                if b.dly then
                    v2 = v2 + b.dly / 0x100
                end
                if v1 == v2 then
                    v2 = a.len
                    v1 = b.len
                end
                if v1 == v2 then
                    v1 = a.column
                    v2 = b.column
                end
                return v1 < v2
            end)
        end

        for j = 1, allNotes_length do
            local noteData = allNotes[j]
            isInSelection = false
            isPlaying = false

            column = noteData.column
            current_note_line = noteData.line
            current_note_step = noteData.step
            current_note_rowIndex = noteData.rowIndex
            current_note = noteData.note
            current_note_len = noteData.len
            current_note_string = (phraseSampleLabels and phraseSampleLabels[noteData.ins])
                or (activeKit and activeKit.labels[noteData.note]) or noteData.noteString
            current_note_vel = noteData.vel
            current_note_end_vel = noteData.end_vel
            current_note_pan = noteData.pan
            current_note_dly = noteData.dly
            current_note_end_dly = noteData.end_dly
            current_note_ins = noteData.ins
            noteoff = noteData.noteoff

            --save highest and lowest note
            if module.lowestNote == nil then
                module.lowestNote = current_note
            end
            if module.highestNote == nil then
                module.highestNote = current_note
            end

            module.lowestNote = l_math_min(module.lowestNote, current_note)
            module.highestNote = l_math_max(module.highestNote, current_note)

            if current_note_rowIndex ~= nil then
                local noteOnStepIndex = current_note_step
                local current_note_index = module.noteKey(current_note_step, current_note_rowIndex, column)
                if current_note_vel == nil then
                    current_note_vel = 255
                end
                if current_note_end_vel == nil then
                    current_note_end_vel = 255
                end
                if current_note_pan == nil then
                    current_note_pan = 255
                end
                if current_note_dly == nil then
                    current_note_dly = 0
                end
                if current_note_end_dly == nil then
                    current_note_end_dly = 0
                end
                module.noteData[current_note_index] = {
                    ins = current_note_ins,
                    idx = current_note_index,
                    line = current_note_line,
                    step = current_note_step,
                    note = current_note,
                    vel = current_note_vel,
                    end_vel = current_note_end_vel,
                    dly = current_note_dly,
                    end_dly = current_note_end_dly,
                    pan = current_note_pan,
                    len = current_note_len,
                    noteoff = noteoff,
                    column = column,
                    sampleEffect = noteData.sampleEffect,
                    sampleEffectAmount = noteData.sampleEffectAmount,
                }
                local views = reusableViews and reusableViews[noteData]
                local buttonShown, segmentsShown = false, 0
                if views then
                    views.note = module.noteData[current_note_index]
                    viewsByNoteKey[current_note_index] = views
                end
                --check if note is in selection and refresh noteData
                if #selection.noteSelection > 0 then
                    local key = selection.noteInSelection(module.noteData[current_note_index])
                    if key then
                        selection.noteSelection[key] = module.noteData[current_note_index]
                        isInSelection = true
                    end
                end

                -- Track the note across its full duration, except muted and cut notes.
                if current_note_vel > 0 then
                    local lastStep = noteOnStepIndex + current_note_len - 1
                    if (l_song_st.volume_column_visible and current_note_vel >= 192 and current_note_vel <= 207) or
                        (l_song_st.panning_column_visible and current_note_pan >= 192 and current_note_pan <= 207) then
                        lastStep = noteOnStepIndex
                    end
                    local entry = {
                        index = current_note_index,
                        data = module.noteData[current_note_index],
                        firstStep = noteOnStepIndex,
                        lastStep = lastStep,
                        row = current_note_rowIndex,
                        note = current_note,
                        vel = current_note_vel,
                        ins = current_note_ins,
                    }
                    playbackEntries[current_note_index] = entry
                    for step = noteOnStepIndex, lastStep do
                        local notes = module.noteOnStep[step]
                        if not notes then
                            notes = {}
                            module.noteOnStep[step] = notes
                        end
                        notes[current_note_index] = entry
                    end
                    isPlaying = timeline.lastStepOn ~= nil and
                        timeline.lastStepOn >= noteOnStepIndex and timeline.lastStepOn <= lastStep
                end

                --only process notes on steps and visibility, when there is a valid row
                if current_note_rowIndex >= 1 and current_note_rowIndex <= geometry.gridHeight then
                    if current_note_step <= gW and current_note_len > 0 then
                        retriggerWidth = 0
                        addWidth = 0
                        cutValue = nil
                        local cutOnNoteLine = false

                        if l_song_st.volume_column_visible and current_note_end_vel >= 192 and current_note_end_vel <= 207 then
                            cutValue = current_note_end_vel
                        end

                        if l_song_st.volume_column_visible then
                            if current_note_vel >= 192 and current_note_vel <= 207 then
                                current_note_len = 1
                                cutValue = current_note_vel
                                cutOnNoteLine = true
                                --wenn note is cut and outside, dont render it
                                if geometry.stepOffset >= current_note_line then
                                    goto continue
                                end
                            elseif current_note_vel >= 432 and current_note_vel <= 447 then
                                retriggerWidth = current_note_vel
                            end
                        end

                        if l_song_st.panning_column_visible then
                            if current_note_pan >= 192 and current_note_pan <= 207 then
                                current_note_len = 1
                                cutOnNoteLine = true
                                if not cutValue or (cutValue > 0 and current_note_pan < cutValue) then
                                    cutValue = current_note_pan
                                end
                            elseif current_note_pan >= 432 and current_note_pan <= 447 then
                                retriggerWidth = current_note_pan
                            end
                        end

                        local hasTickDelay
                        delayWidth, hasTickDelay = geometry.noteStartDelay(
                            current_note_vel, current_note_pan, current_note_dly, target)
                        local endStep = current_note_step - 1 + current_note_len
                        local cutTicks = cutValue and cutValue - 192
                        if cutTicks and cutTicks < ticksPerLine then
                            endStep = endStep - 1 + cutTicks / ticksPerLine
                        end
                        if l_song_st.delay_column_visible then
                            addWidth = current_note_end_dly
                        end
                        if cutOnNoteLine and hasTickDelay and cutTicks < ticksPerLine then
                            endStep = endStep + delayWidth / 0x100
                        end

                        local noteStartX = l_math_max(0,
                            geometry.lineToX(current_note_step - 1 + delayWidth / 0x100, gridStepSizeWScaled))
                        local endX = l_math_min(gridWidthPx,
                            geometry.lineToX(endStep + addWidth / 0x100, gridStepSizeWScaled))
                        if endX <= noteStartX then goto continue end
                        -- Snap shared endpoints before sizing the native button. Rounding its
                        -- origin and width separately can split notes with the same end.
                        local buttonEndX = l_math_max(1, l_math_floor(endX + 0.5))
                        local snappedStartX = l_math_floor(noteStartX + 0.5)
                        if cutTicks and cutTicks > 0 and cutTicks < ticksPerLine and current_note_step >= 1
                            and buttonEndX - snappedStartX < minCutButtonWidth then
                            local lineEndX = l_math_floor(geometry.lineToX(current_note_step, gridStepSizeWScaled) + 0.5)
                            local minEndX = snappedStartX + minCutButtonWidth
                            if minEndX <= l_math_min(lineEndX, gridWidthPx) then buttonEndX = minEndX end
                        end
                        local startX = l_math_min(snappedStartX, buttonEndX - 1)
                        buttonWidth = buttonEndX - startX

                        --recalc retrigger value, reset it to 0, when greater than tpl
                        if retriggerWidth > 0 then
                            retriggerWidth = retriggerWidth - 432
                            if retriggerWidth >= ticksPerLine then
                                retriggerWidth = 0
                            end
                        end

                        --remove button text, when button width is smaller than 18
                        if buttonWidth < 18 then
                            current_note_string = ""
                        end

                        if not views then
                            views = {note = module.noteData[current_note_index], retriggers = {}}
                            viewsByNoteKey[current_note_index] = views
                        end
                        local origin = {
                            x = startX,
                            y = geometry.noteRowTop(current_note_rowIndex) - 1,
                        }
                        local size = {width = buttonWidth, height = geometry.gridStepSizeH + 2}
                        local btn = views.button
                        if btn then
                            if btn.text ~= current_note_string then btn.text = current_note_string end
                            if not btn.visible then btn.visible = true end
                        else
                            btn = createNoteButton(views, {text = current_note_string}, false)
                            views.button = btn
                        end
                        -- Renoise can resize a native button when it lays out a new label.
                        if profiler and profiler.active then profiler.count("buttons.note.layout") end
                        btn.origin = origin
                        btn.size = size

                        buttonShown = true
                        colors.setNoteColor(views.note, isPlaying, isInSelection)

                        if retriggerWidth > 0 and geometry.stepOffset < current_note_line then
                            local tickWidth = gridStepSizeWScaled / ticksPerLine
                            local markerWidth = l_math_max(1, l_math_min(3, retriggerWidth * tickWidth))
                            local rightEdge = l_math_min(startX + buttonWidth, endX,
                                geometry.lineToX(current_note_step, gridStepSizeWScaled))
                            for tick = retriggerWidth, ticksPerLine - 1, retriggerWidth do
                                local x = noteStartX + tick * tickWidth
                                local width = l_math_min(markerWidth, rightEdge - x)
                                if width < 1 then break end
                                local index = segmentsShown + 1
                                local segmentOrigin = {x = x, y = origin.y}
                                local retrigger = views.retriggers[index]
                                if retrigger then
                                    if profiler and profiler.active then profiler.count("buttons.retrigger.layout") end
                                    retrigger.origin = segmentOrigin
                                    retrigger.width = width
                                    if not retrigger.visible then retrigger.visible = true end
                                else
                                    views.retriggers[index] = createNoteButton(views, {
                                        origin = segmentOrigin,
                                        height = size.height,
                                        width = width,
                                        active = false,
                                    }, true)
                                end
                                segmentsShown = index
                            end
                        end
                    end
                end
                ::continue::
                if views then
                    -- Renoise reports children as invisible while the grid is hidden.
                    if not buttonShown then
                        views.button.visible = false
                    end
                    for segment = segmentsShown + 1, #views.retriggers do
                        views.retriggers[segment].visible = false
                    end
                end
            end
        end
    end

    -- Redraw moved notes in place during the gesture.
    function module.redrawNotes(notes)
        if dragMeasurement then dragMeasurement.quick = dragMeasurement.quick + 1 end
        local views = dialog.vbw
        local lines = host.noteTarget().sequence.lines
        local renderNotes, reusableViews = {}, {}
        for index, note in ipairs(notes) do
            local oldKey = note.idx
            local noteViews = viewsByNoteKey[oldKey]
            if noteViews and noteViews.note == note then
                viewsByNoteKey[oldKey] = nil
            else
                noteViews = nil
            end
            if module.noteData[oldKey] == note then
                removePlaybackEntry(oldKey)
                module.noteData[oldKey] = nil
            end

            local row = module.noteRowForIndex(note.note)
            note.idx = module.noteKey(note.step, row, note.column)
            renderNotes[index] = {
                column = note.column,
                line = note.line,
                step = note.step,
                rowIndex = row,
                note = note.note,
                len = note.len,
                noteString = lines[note.line]:note_column(note.column).note_string,
                vel = note.vel,
                end_vel = note.end_vel,
                pan = note.pan,
                dly = note.dly,
                end_dly = note.end_dly,
                ins = note.ins,
                noteoff = note.noteoff,
                sampleEffect = note.sampleEffect,
                sampleEffectAmount = note.sampleEffectAmount,
            }
            reusableViews[renderNotes[index]] = noteViews
        end
        if #renderNotes > 0 then
            module.drawNotesToGrid(renderNotes, reusableViews)
        end
        if noteLane then noteLane.refresh() end
    end

    --switch to current selected ghost if possible
    function module.switchGhostTrack()
        if module.currentGhostTrack and module.currentGhostTrack ~= host.song.selected_track_index then
            local temp = module.currentGhostTrack
            dialog.vbw.ghosttracks.value = host.song.selected_track_index
            host.song.selected_track_index = temp
        else
            controls.showStatus("Info: Can't switch to ghost track, please select a ghost track first.")
        end
    end

    module.resetGhostLayer = ghostLayer.reset
    module.renderGhostLayer = ghostLayer.render

    function module.refreshGhostLayer()
        local trackIndex = not host.phraseContext and module.currentGhostTrack
        local track
        if trackIndex and trackIndex ~= host.song.selected_track_index then
            track = host.song.tracks[trackIndex]
            if not track or track.type ~= renoise.Track.TRACK_TYPE_SEQUENCER then
                module.currentGhostTrack = host.song.selected_track_index
                dialog.vbw.ghosttracks.value = module.currentGhostTrack
                controls.showStatus("Current selected track cant be a ghost track.")
                track = nil
            end
        end
        ghostLayer.refresh(trackIndex, track)
    end

    --update canvas, set new offsets
    local function updateCanvas()
        module.refreshGhostLayer()
        dialog.refreshGridBackground(session.refreshStates.updateGridCanvas)
        if session.refreshStates.updateGridCanvas then
            session.refreshStates.updateGridCanvas = false
            --refresh grid resolution value
            local lpb = host.noteTarget().lpb
            local skipX = geometry.computeAlignedGridSkipX()
            if lpb > 0 and skipX > 0 then
                dialog.vbw["gridresolution"].text = "1/" .. tostring(lpb * 4 / skipX)
                dialog.vbw["gridresolutiontooltip"].tooltip =
                    string.format("Grid resolution: 1/%d\n", lpb * 4 / skipX) ..
                    string.format("Zoom: %.2fx", 1 / preferences.gridXZoom.value)
            end
        end
    end

    --reset pianoroll and enable notes
    local function refreshPianoKeys()
        local showAllLabels = foldMode ~= "off" and host.canEditNotes()
        local useListStyle = activeKit ~= nil or preferences.keyboardStyle.value == 2
        local shadedOctaveColor = module.neutralFold and not useListStyle
            and colors.shadeColor(colors.colorKeyWhite, preferences.foldOctaveShadingAmount.value)
        for y = 1, geometry.gridHeight do
            local idx = "k" .. y
            local key = dialog.vbw[idx]
            local pitch = geometry.gridOffset2NoteValue(y)
            key.visible = pitch ~= nil
            if pitch == nil then goto continue end
            local keyTop = geometry.pianoKeyRowTop(y)
            if not key.origin or key.origin.y ~= keyTop then key.origin = { x = -1, y = keyTop } end
            local pitchClass = pitch % 12
            local isRootKey = false
            if useListStyle then
                colors.defaultColor[idx] = colors.colorList
            elseif module.neutralFold then
                colors.defaultColor[idx] = pitch % 24 < 12 and colors.colorKeyWhite or shadedOctaveColor
            elseif scale.noteInScale(pitchClass, true) then
                colors.defaultColor[idx] = colors.colorKeyWhite
            else
                colors.defaultColor[idx] = colors.colorKeyBlack
            end
            if not module.neutralFold then
                local automaticScale = preferences.scaleHighlightingType.value == 5
                local noteIndex = (not automaticScale or scale.currentScale == 2) and scale.noteIndexInScale(pitchClass)
                isRootKey = (scale.currentScale == 2 and noteIndex == 0)
                    or (not automaticScale and scale.currentScale == 3 and noteIndex == 9)
                if isRootKey then
                    colors.defaultColor[idx] = colors.shadeColor(colors.defaultColor[idx], preferences.rootKeyShadingAmount.value)
                elseif not automaticScale and (noteIndex == 5 or noteIndex == 11) then
                    colors.defaultColor[idx] = colors.alphablendColors(colors.defaultColor[idx], colors.colorNoteHighlight2,
                        preferences.outOfPentatonicScaleHighlightingAmount.value)
                end
            end
            colors.setKeyboardKeyColor(y, false, false)
            --set root label
            if activeKit then
                key.text = activeKit.labels[pitch] or ""
                key.align = "left"
            elseif showAllLabels or preferences.keyLabels.value == 4 or
                (preferences.keyLabels.value == 2 and (
                    ((scale.currentScale == 1 or (preferences.scaleHighlightingType.value == 5 and scale.currentScale == 1)) and scale.noteIndexInScale(pitchClass, true) == 0) or
                    isRootKey))
                or
                (preferences.keyLabels.value == 3 and
                    scale.noteInScale(pitchClass))
            then
                local note = music.notesTable[pitchClass + 1]
                if string.len(note) == 1 then
                    note = note .. "-"
                end
                key.text = note .. tostring(math.floor(pitch / 12))
                if useListStyle then
                    key.align = "left"
                else
                    key.align = "right"
                end
            else
                key.text = ""
            end
            key.width = geometry.pianoKeyWidth
            ::continue::
        end
    end

    function module.showLockedTrack(track)
        if refreshFold(nil) then
            dialog.refreshGridBackground(true)
        end
        local views = dialog.vbw
        local label = views.locked_track_label
        local trackType = track.type
        if host.isPhraseMode() then
            local context = host.phraseContext
            module.lockedTrackText = context.valid and context.isScript and "PHRASE SCRIPT" or "NO PHRASE"
        elseif trackType == renoise.Track.TRACK_TYPE_MASTER then
            module.lockedTrackText = "MASTER TRACK"
        elseif trackType == renoise.Track.TRACK_TYPE_SEND then
            module.lockedTrackText = "SEND TRACK"
        else
            module.lockedTrackText = "GROUP TRACK"
        end
        label.visible = true
        if profiler and profiler.active then profiler.count("canvas.update.locked_track") end
        label:update()
        scale.usedNoteIndices = {}
        scale.setScaleHighlighting(true)
        refreshPianoKeys()
        views.pianorollColumns.cursor = "default"
        views.canvas_selection.visible = false
        module.resetGhostLayer()
        if views.position_steps then views.position_steps.visible = false end
        views.se.visible = false
        views.sp.visible = false
        module.clearNoteButtons()
        module.noteData = {}
        module.noteOnStep = {}
        playbackEntries = {}
        if noteLane then noteLane.refresh() end
        session.takePatternLineChanges()
        session.refreshStates.refreshPianoRollNeeded = false
    end

    local function fitHorizontalViewport(steps)
        local songView = geometry.songView
        if songView and songView.enabled() then
            songView.sync()
            dialog.syncStepScrollbar(songView.total, geometry.horizontalSpan(), songView.viewportStart())
            modules.mouse.updateCursor()
            return
        end
        if songView and songView.total > 0 then songView.reset() end
        local zoom = math.min(preferences.gridXZoom.value, geometry.maxHorizontalZoom(steps))
        local oldZoom = preferences.gridXZoom.value
        local start = geometry.stepOffset + geometry.horizontalPhase
        preferences.gridXZoom.value = zoom
        geometry.setHorizontalStart(start, steps)
        local offset = geometry.stepOffset + geometry.horizontalPhase
        if zoom ~= oldZoom or offset ~= start then
            session.refreshStates.updateGridCanvas = true
            session.refreshStates.refreshTimeline = true
        end
        dialog.syncStepScrollbar(steps, geometry.horizontalSpan(), offset)
    end

    function module.fillPianoRoll(quickRefresh, opening)
        if not host.canEditNotes() then
            module.showLockedTrack(host.song.selected_track)
            return
        end
        if dragMeasurement then dragMeasurement.full = dragMeasurement.full + 1 end
        if dialog.vbw.locked_track_label.visible then
            dialog.vbw.locked_track_label.visible = false
        end
        local l_vbw = dialog.vbw
        local l_song = host.song
        local target = host.noteTarget()
        local steps = target.numberOfLines
        fitHorizontalViewport(steps)
        local temp

        --hide all elements, so renoise doesn't render it instant
        l_vbw["pianoKeys"].visible = false

        --set auto ghost track
        if not target.isPhrase and preferences.setLastEditedTrackAsGhost.value and module.lastTrackIndex and module.lastTrackIndex ~= l_song.selected_track_index and module.lastTrackIndex <= host.song.sequencer_track_count then
            l_vbw.ghosttracks.value = module.lastTrackIndex
        end

        --set track index
        if not target.isPhrase then module.lastTrackIndex = l_song.selected_track_index end

        --disable line modifier block and force a quick refresh
        if session.refreshStates.blockLineModifier then
            quickRefresh = true
            session.refreshStates.blockLineModifier = false
        end

        module.clearNoteButtons()

        --reset vars
        module.noteOnStep = {}
        playbackEntries = {}
        module.noteData = {}

        local usedNoteIndices = {}
        local noteContentRevision = session.noteContentRevision
        local newNotes, newNotes_length, usedInstruments, firstInstrument =
            pattern.readPatternNotes(l_song, geometry.stepOffset, usedNoteIndices, controls.currentInstrument)
        if not target.isPhrase and controls.currentInstrument ~= firstInstrument then
            controls.currentInstrument = firstInstrument
            session.refreshStates.refreshControls = true
        end
        if refreshFold(target, newNotes, usedNoteIndices, opening) then quickRefresh = false end
        for _, note in ipairs(newNotes) do note.rowIndex = module.noteRowForIndex(note.note) end

        if not quickRefresh then
            scale.usedNoteIndices = {}
            colors.defaultColor = {}
            timeline.lastStepOn = nil
            timeline.lastEditPos = nil
            session.refreshStates.refreshPianoRollNeeded = false
            --show keyboard info bar
            l_vbw["key_state_panel"].visible = preferences.enableKeyInfo.value
            --set scale for piano roll
            if foldMode ~= "scale" then scale.setScaleHighlighting() end
            refreshPianoKeys()
        end

        scale.usedNoteIndices = usedNoteIndices
        --search for the most used instrument in pattern
        if module.patternInstrument == nil or not usedInstruments[module.patternInstrument] then
            temp = 0
            for key, value in pairs(usedInstruments) do
                if value > temp then
                    module.patternInstrument = key
                    temp = value
                end
            end
            --no notes? try to set pattern instrument via current instrument
            if module.patternInstrument == nil then
                module.patternInstrument = controls.currentInstrument
            end
        end

        local changedLines = session.takePatternLineChanges()
        selection.syncPatternNotes(newNotes, next(changedLines) ~= nil)

        --add note buttons
        if newNotes_length > 0 then
            module.drawNotesToGrid(newNotes)
        end
        if noteLane then noteLane.refresh(next(changedLines) == nil, target, noteContentRevision) end

        if not target.isPhrase then session.markPatternNotesCurrent() end

        --nothing else to do in quick refresh
        if quickRefresh then
            --show all with one call
            updateCanvas()
            l_vbw["pianoKeys"].visible = true
            return
        end

        --set current instrument, when no instrument is used
        if not target.isPhrase and controls.currentInstrument == nil then
            controls.currentInstrument = l_song.selected_instrument_index - 1
            session.refreshStates.refreshControls = true
        end

        --for automatic mode or empty patterns, set scale highlighting again, if needed
        if foldMode ~= "scale" and scale.setScaleHighlighting(true) then
            if profiler and profiler.active then profiler.count("grid.invalidate.scale_highlight") end
            session.refreshStates.updateGridCanvas = true
            session.refreshStates.refreshPianoRollNeeded = true
        else
            --just refresh selection also values of controls, when enabled
            selection.updateNoteSelection()
        end

        --refresh playback pos indicator
        if not target.isPhrase then timeline.refreshPlaybackPosIndicator(false) end

        --refresh histogram if needed
        session.refreshStates.refreshHistogram = true

        --show all with one call
        updateCanvas()
        l_vbw["pianoKeys"].visible = true
    end
end
