return function(modules)
    local actions = modules.actions
    local chordStamping = modules.chordStamping
    local editor = modules.editor
    local geometry = modules.geometry
    local host = modules.host
    local module = modules.input
    local mouse = modules.mouse
    local preferences = modules.settings.preferences
    local preview = modules.preview
    local scale = modules.scale
    local selection = modules.selection
    local sequencing = modules.sequencing
    local session = modules.session
    local colors = modules.colors
    local controls = modules.controls
    local dialog = modules.dialog
    local grid = modules.grid
    local penDialog = modules.penDialog
    local preferencesDialog = modules.preferencesDialog
    local timeline = modules.timeline
    local lastKeyPress

    --key states
    module.modifier = {
        keyControl = false,
        keyRControl = false,
        keyShift = false,
        keyRShift = false,
        keyAlt = false
    }

    --pen mode
    module.penMode = false
    module.penSubmode = "normal"
    module.penBitmaps = {
        normal = "Icons/SampleEd_DrawTool.bmp",
        brush = "pianoroll/icons/pen-brush.png",
        chord = "pianoroll/icons/pen-chord.png",
    }

    function module.isChordPenMode()
        return module.penMode and module.penSubmode == "chord"
    end

    function module.isBrushPenMode()
        return module.penMode and module.penSubmode == "brush"
    end

    function module.setPenSubmode(submode)
        if module.penSubmode ~= submode and mouse.finishNoteBrush then mouse.finishNoteBrush() end
        module.penSubmode = submode
        module.setNoteEditMode("pen")
    end

    local nextPenSubmode = {normal = "brush", brush = "chord", chord = "normal"}

    function module.pressPenButton()
        if module.penMode then
            module.setPenSubmode(nextPenSubmode[module.penSubmode])
        else
            module.setNoteEditMode("pen")
        end
    end

    module.audioPreviewMode = false

    --table to save last playing note for qwerty playing
    local lastKeyboardNote = {}
    local keyboardPreviews = {}

    local function releaseKeyboardPreview(pitch)
        local held = keyboardPreviews[pitch]
        if not held then return end
        keyboardPreviews[pitch] = nil
        if held.release then held.release() end
        if held.phrase then
            timeline.notesPlaying[pitch] = nil
            timeline.notesPlayingLine[pitch] = nil
        end
        local row = geometry.noteValue2GridRowOffset(pitch)
        if row ~= nil then colors.setKeyboardKeyColor(row, false) end
    end

    function module.clearHeldNotes()
        lastKeyboardNote = {}
        for pitch in pairs(keyboardPreviews) do releaseKeyboardPreview(pitch) end
    end

    function module.setNoteEditMode(mode)
        if module.penMode ~= (mode == "pen") or module.audioPreviewMode ~= (mode == "preview") then
            if mouse.finishNoteBrush then mouse.finishNoteBrush() end
            mouse.cancelSongScrub()
            mouse.cancelGridPreview()
        end
        module.penMode = mode == "pen"
        module.audioPreviewMode = mode == "preview"
        session.refreshStates.refreshControls = true
    end

    function module.pianoPreviewPitches(basePitch, direction)
        local restrict = preferences.restrictNotesToScale.value
        if restrict and not scale.noteInScale(basePitch) then
            basePitch = scale.fitNoteToScale(basePitch, direction)
        end
        local useChord = module.isChordPenMode() and preferences.useChordStampingForNotePreview.value
        if not useChord then return {basePitch} end

        local pitches, seen = {}, {}
        local lastPitch
        for _, offset in ipairs(chordStamping.chordPainter) do
            local pitch = editor.modifyNoteValueChord(basePitch + offset, lastPitch)
            if restrict and not scale.noteInScale(pitch) then
                pitch = scale.fitNoteToScale(pitch, direction, math.min(chordStamping.chordPainterUpperNoteLimit, 119))
            end
            lastPitch = pitch
            if pitch >= 0 and pitch < 120 and not seen[pitch] then
                seen[pitch] = true
                pitches[#pitches + 1] = pitch
            end
        end
        return pitches
    end

    local isMac = os.platform and os.platform() == "MACINTOSH"

    function module.updateModifiers(flags)
        if not flags then return end
        local swap = preferences.swapCtrlAlt.value
        module.modifier.keyControl = (swap and flags.alt or not swap and flags.control) == true
        module.modifier.keyAlt = (swap and flags.control or not swap and flags.alt) == true
        module.modifier.keyShift = flags.shift == true
    end

    local function updateHostModifiers(eventFlags, modifierText, keyboard)
        local flags = eventFlags or {}
        local hostFlags = host.app.key_modifier_flags or {}
        local legacy = host.app.key_modifier_states or {}
        local text = modifierText or ""
        local meta = flags.meta or hostFlags.meta or text:find("meta", 1, true) ~= nil
        -- Renoise reports physical Control separately from Command on macOS.
        local physicalControl = isMac and (meta or flags.super or hostFlags.super
            or text:find("super", 1, true) ~= nil)
        local shift
        if text ~= "" then
            -- Match the Pattern Editor's key-event string when Renoise supplies it.
            shift = text:find("shift", 1, true) ~= nil
        elseif keyboard then
            shift = flags.shift == true
        else
            shift = flags.shift or hostFlags.shift or legacy.shift == "pressed"
        end

        module.updateModifiers({
            control = flags.control or hostFlags.control or physicalControl or legacy.control == "pressed"
                or text:find("control", 1, true) ~= nil or text:find("command", 1, true) ~= nil,
            alt = flags.alt or hostFlags.alt or legacy.alt == "pressed" or legacy.option == "pressed"
                or text:find("alt", 1, true) ~= nil or text:find("option", 1, true) ~= nil,
            shift = shift,
        })
        return meta
    end

    function module.updatePointerModifiers(eventFlags)
        local control, alt, shift = module.modifier.keyControl, module.modifier.keyAlt, module.modifier.keyShift
        updateHostModifiers(eventFlags)
        return control ~= module.modifier.keyControl or alt ~= module.modifier.keyAlt or shift ~= module.modifier.keyShift
    end

    function module.selectNotesAtPitch(pitch, additive)
        if not host.isPhraseMode() then host.song.transport.edit_mode = false end
        local notes = {}
        for _, note in pairs(grid.noteData) do
            if note.note == pitch and (not additive or selection.noteInSelection(note) == nil) then
                notes[#notes + 1] = note
            end
        end
        selection.updateNoteSelection(notes, not additive)
    end

    --convert some keys to qwerty layout
    local function azertyMode(key)
        key = table.copy(key)
        if key.name == "&" then
            key.name = "1"
        elseif key.name == "é" then
            key.name = "2"
        elseif key.name == "\"" then
            key.name = "3"
        elseif key.name == "'" then
            key.name = "4"
        elseif key.name == "(" then
            key.name = "5"
        elseif key.name == "-" then
            key.name = "6"
        elseif key.name == "è" then
            key.name = "7"
        elseif key.name == "_" then
            key.name = "8"
        elseif key.name == "ç" then
            key.name = "9"
        elseif key.name == "à" then
            key.name = "0"
        end
        return key
    end

    --function for all keyboard shortcuts
    function module.handleKeyEvent(keyEvent, mouseXPosition)
        if not host.canEditNotes() then return false end
        local phraseMode = host.isPhraseMode()
        local handled = false
        local keyInfoText
        local isModifierKey = false
        local key
        local gW = geometry.horizontalColumns()

        if preferences.disableKeyHandler.value then
            return false
        end

        --convert number keys from azerty to qwerty
        if preferences.azertyMode.value then
            key = azertyMode(keyEvent)
        else
            key = keyEvent
        end

        local modifiers = key.modifiers or ""
        if preferences.swapCtrlAlt.value then
            if key.name == "lalt" then
                key.name = "lcontrol"
            elseif key.name == "lcontrol" then
                key.name = "lalt"
            end
            if modifiers == "alt" then
                modifiers = "control"
            elseif modifiers == "control" then
                modifiers = "alt"
            end
        end

        local name = key.name
        isModifierKey = name == "lalt" or name == "ralt" or name == "lshift" or name == "rshift"
            or name == "lcontrol" or name == "rcontrol"
        if phraseMode and not isModifierKey and (key.modifier_flags or key.modifiers ~= nil) then
            local meta = updateHostModifiers(key.modifier_flags, key.modifiers, true)
            module.modifier.keyRShift = false
            module.modifier.keyRControl = false
            local held = {}
            if module.modifier.keyShift then held[#held + 1] = "shift" end
            if module.modifier.keyAlt then held[#held + 1] = "alt" end
            if module.modifier.keyControl then held[#held + 1] = "control" end
            if meta and not isMac then held[#held + 1] = "meta" end
            modifiers = table.concat(held, " + ")
        end

        --ignore press events from last key event with modifiers
        if lastKeyPress and lastKeyPress == key.name and key.state == "pressed" and modifiers == "" then
            return false
        end

        --focus pattern editor - https://forum.renoise.com/t/set-focus-from-lua-code/42281/3
        if not phraseMode then
            host.app.window.lock_keyboard_focus = false
            host.app.window.active_middle_frame = renoise.ApplicationWindow.MIDDLE_FRAME_PATTERN_EDITOR
            host.app.window.lock_keyboard_focus = true
        end

        if key.name == "lcontrol" and key.state == "pressed" then
            module.modifier.keyControl = true
            handled = true
            session.refreshStates.refreshControls = true
        elseif key.name == "lcontrol" and key.state == "released" then
            module.modifier.keyControl = false
            --reset loop mini slider state
            mouse.xypadpos.loopslider = nil
            handled = true
            session.refreshStates.refreshControls = true
        end
        if key.name == "rcontrol" and key.state == "pressed" then
            module.modifier.keyRControl = true
            handled = true
            session.refreshStates.refreshControls = true
        elseif key.name == "rcontrol" and key.state == "released" then
            module.modifier.keyRControl = false
            handled = true
            session.refreshStates.refreshControls = true
        end
        if key.name == "lalt" and key.state == "pressed" then
            module.modifier.keyAlt = true
            handled = true
            session.refreshStates.refreshControls = true
        elseif key.name == "lalt" and key.state == "released" then
            module.modifier.keyAlt = false
            handled = true
            session.refreshStates.refreshControls = true
        end
        if key.name == "lshift" and key.state == "pressed" then
            module.modifier.keyShift = true
            handled = true
            session.refreshStates.refreshControls = true
        elseif key.name == "lshift" and key.state == "released" then
            module.modifier.keyShift = false
            handled = true
            --reset loop mini slider state
            mouse.xypadpos.loopslider = nil
            session.refreshStates.refreshControls = true
        end
        if key.name == "rshift" and key.state == "pressed" then
            module.modifier.keyRShift = true
            handled = true
        elseif key.name == "rshift" and key.state == "released" then
            module.modifier.keyRShift = false
            handled = true
        end
        if key.name == "lshift" or key.name == "rshift" then
            mouse.updateResizeShift(module.modifier.keyShift or module.modifier.keyRShift)
        end

        --prepare midi in events
        if key.name == "midi in" then
            key.repeated = false
            modifiers = ""
            key.isMidi = true
            handled = true
            --extend key name
            key.name = key.name .. " - Note " .. tostring(key.note)
        end

        --convert scrollwheel events
        if key.name == "scrollup" or key.name == "scrolldown" then
            key.state = "pressed"
            modifiers = ""
            if module.modifier.keyShift or module.modifier.keyRShift then
                modifiers = "shift"
            end
            if module.modifier.keyAlt then
                if modifiers ~= "" then
                    modifiers = modifiers .. " + "
                end
                modifiers = modifiers .. "alt"
            end
            if module.modifier.keyControl then
                if modifiers ~= "" then
                    modifiers = modifiers .. " + "
                end
                modifiers = modifiers .. "control"
            end
            dialog.restoreFocus()
        end

        if key.name == "del" or key.name == "back" or key.name == "delete" or key.name == "backspace" then
            if key.state == "pressed" then
                if actions.executeToolAction("delete") then
                    keyInfoText = "Delete selected notes"
                end
            end
            handled = true
        end
        if phraseMode and key.name == "z" and (modifiers == "control" or modifiers == "shift + control") then
            if key.state == "pressed" and not key.repeated then
                actions.executeToolAction(modifiers == "control" and "undo" or "redo")
            end
            handled = true
        end
        if key.name == "esc" then
            if key.state == "pressed" then
                keyInfoText = "Deselect current note selection"
                if #selection.noteSelection > 0 then
                    selection.updateNoteSelection(nil, true)
                end
            end
            handled = true
        end
        if key.name == "f1" then
            if key.state == "pressed" then
                if module.modifier.keyControl then
                    keyInfoText = "Open Pen mode settings."
                    penDialog.showPenSettingsDialog()
                else
                    keyInfoText = "Pen mode"
                    module.setNoteEditMode("pen")
                end
            end
            handled = true
        end
        if key.name == "f2" then
            if key.state == "pressed" then
                keyInfoText = "Select mode"
                module.setNoteEditMode("select")
            end
            handled = true
        end
        if key.name == "f3" then
            if key.state == "pressed" then
                keyInfoText = "Audio preview mode"
                module.setNoteEditMode("preview")
            end
            handled = true
        end
        if key.name == "r" and modifiers == "shift + control" then
            if key.state == "pressed" then
                if actions.executeToolAction("random_deselection") then
                    keyInfoText = "Randomly deselect some of the selected notes"
                end
            end
            handled = true
        end
        if key.name == "i" and modifiers == "shift" then
            if key.state == "pressed" then
                if actions.executeToolAction("invert_selection") then
                    keyInfoText = "Invert note selection"
                end
            end
            handled = true
        end
        if modifiers == "control" and (
                key.name == "1" or
                key.name == "2" or
                key.name == "3" or
                key.name == "4" or
                key.name == "5" or
                key.name == "6" or
                key.name == "7" or
                key.name == "8" or
                key.name == "9"
            ) then
            if key.state == "pressed" and not key.repeated then
                keyInfoText = "Change note length to " .. key.name
                if #selection.noteSelection > 0 then
                    controls.currentNoteLength = tonumber(key.name)
                    editor.changeSizeSelectedNotes(controls.currentNoteLength)
                    session.refreshStates.refreshControls = true
                else
                    dialog.vbw.note_len.value = tonumber(key.name)
                end
            end
            handled = true
        end

        if key.name == "0" then
            if key.state == "pressed" then
                if modifiers == "control" then
                    if actions.executeToolAction("scale_selected_notes") then
                        keyInfoText = "Scale selected notes"
                    end
                elseif modifiers == "shift + control" then
                    if actions.executeToolAction("shrink_selected_notes") then
                        keyInfoText = "Shrink selected notes"
                    end
                end
            end
            handled = true
        end
        if key.name == "u" and modifiers == "control" then
            if key.state == "pressed" then
                if actions.executeToolAction("chop_selected_notes", true) then
                    keyInfoText = "Chop selected notes"
                end
            end
            handled = true
        end
        if key.name == "h" and modifiers == "alt" then
            if key.state == "pressed" then
                if actions.executeToolAction("histogram", true) then
                    keyInfoText = "Open histogram ..."
                end
            end
            handled = true
        end
        if key.name == "m" and modifiers == "alt" then
            if key.state == "pressed" then
                local selectall = false
                if #selection.noteSelection == 0 then
                    for k in pairs(grid.noteData) do
                        local note_data = grid.noteData[k]
                        table.insert(selection.noteSelection, note_data)
                    end
                    selectall = true
                end
                if #selection.noteSelection > 0 then
                    if phraseMode then host.noteTarget().columns.volume_column_visible = true end
                    editor.changePropertiesOfSelectedNotes("mute")
                    keyInfoText = "Mute selected notes"
                    controls.showStatus(#selection.noteSelection .. " notes was muted.")
                    --when all was automatically selected, deselect it
                    if selectall then
                        selection.noteSelection = {}
                        keyInfoText = "Mute all notes"
                    end
                end
            end
            handled = true
        end
        if key.name == "n" and modifiers == "alt" then
            if key.state == "pressed" then
                if actions.executeToolAction("flatten_selected_notes") then
                    keyInfoText = "Flatten notes"
                end
            end
            handled = true
        end
        if key.name == "m" and modifiers == "shift + alt" then
            if key.state == "pressed" then
                local selectall = false
                if #selection.noteSelection == 0 then
                    for k in pairs(grid.noteData) do
                        local note_data = grid.noteData[k]
                        table.insert(selection.noteSelection, note_data)
                    end
                    selectall = true
                end
                if #selection.noteSelection > 0 then
                    editor.changePropertiesOfSelectedNotes("unmute")
                    keyInfoText = "Unmute selected notes"
                    controls.showStatus(#selection.noteSelection .. " notes was unmuted.")
                    --when all was automatically selected, deselect it
                    if selectall then
                        selection.noteSelection = {}
                        keyInfoText = "Unmute all notes"
                    end
                end
            end
            handled = true
        end
        if (key.name == "b" or key.name == "d") and modifiers == "control" then
            if key.state == "pressed" then
                if actions.executeToolAction("duplicate_selected_notes", true) then
                    keyInfoText = "Duplicate notes"
                end
            end
            handled = true
        end
        if key.name == "c" and modifiers == "control" then
            if key.state == "pressed" and not key.repeated then
                if actions.executeToolAction("copy", true) then
                    keyInfoText = "Copy selected notes"
                end
            end
            handled = true
        end
        if key.name == "x" and modifiers == "control" then
            if key.state == "pressed" and not key.repeated then
                if actions.executeToolAction("cut", true) then
                    keyInfoText = "Cut selected notes"
                end
            end
            handled = true
        end
        if key.name == "p" and modifiers == "control" then
            if key.state == "pressed" then
                keyInfoText = "Show preferences ..."
                preferencesDialog.showPreferences()
            end
            handled = true
        end
        if key.name == "v" and modifiers == "control" then
            if key.state == "pressed" then
                if actions.executeToolAction("paste") then
                    keyInfoText = "Paste notes"
                end
            end
            handled = true
        end
        if key.name == "a" and modifiers == "control" then
            if key.state == "pressed" then
                if actions.executeToolAction("select_all") then
                    keyInfoText = "Select all notes"
                    controls.showStatus(#selection.noteSelection .. " notes selected.", true)
                end
            end
            handled = true
        end
        if (key.name == "scrollup" or key.name == "scrolldown") then
            if key.state == "pressed" then
                local steps = preferences.scrollWheelSpeed.value
                if key.name == "scrollup" then
                    steps = steps * -1
                end
                if (module.modifier.keyAlt or module.modifier.keyShift or module.modifier.keyRShift) and not module.modifier.keyControl then
                    if #selection.noteSelection > 0 and module.modifier.keyAlt and not module.modifier.keyShift and not module.modifier.keyControl then
                        if steps < 0 then
                            keyInfoText = "Increase velocity of selected notes"
                        else
                            keyInfoText = "Decrease velocity of selected notes"
                        end
                        if phraseMode then host.noteTarget().columns.volume_column_visible = true end
                        editor.changePropertiesOfSelectedNotes(-steps, nil, nil, nil, nil, nil, nil, "add")
                        --play new velocity
                        preview.triggerNoteOfCurrentInstrument(host.song, selection.noteSelection[1].note, nil, selection.noteSelection[1].vel, true,
                            selection.noteSelection[1].ins)
                    elseif #selection.noteSelection > 0 and module.modifier.keyShift and not module.modifier.keyAlt and not module.modifier.keyControl then
                        steps = -steps
                        keyInfoText = "Move notes by " .. steps .. " micro steps"
                        if controls.isDelayColumnActive(host.song, true) then
                            editor.moveSelectedNotesByMicroSteps(steps)
                        end
                    else
                        keyInfoText = "Move through the grid"
                        dialog.scrollHorizontalLines(steps)
                    end
                elseif not module.modifier.keyAlt and module.modifier.keyControl and not module.modifier.keyShift and not module.modifier.keyRShift then
                    --got mouse x position so special we will zoom
                    if mouseXPosition then
                        --fake scroll event on timeline for zoom
                        mouse.handleTimelineMouse({
                            direction = steps,
                            position = {
                                x = mouseXPosition,
                                y = 0
                            }
                        })
                    else
                        keyInfoText = "Move through the grid"
                        dialog.scrollHorizontalLines(steps)
                    end
                elseif not module.modifier.keyAlt and not module.modifier.keyControl and not module.modifier.keyShift and not module.modifier.keyRShift then
                    keyInfoText = "Move through the grid"
                    dialog.setScrollbarValue(dialog.noteSlider.value + steps, dialog.noteSlider)
                end
            end
            handled = true
        end
        if (key.name == "next" or key.name == "prior") then
            if key.state == "pressed" and modifiers == "" then
                local steps = 16
                if key.name == "next" then
                    steps = steps * -1
                end
                keyInfoText = "Move through the grid"
                dialog.setScrollbarValue(dialog.noteSlider.value + steps, dialog.noteSlider)
            end
            handled = true
        end
        if (key.name == "up" or key.name == "down") then
            if key.state == "pressed" then
                local transpose = 1
                if module.modifier.keyShift or module.modifier.keyRShift then
                    transpose = 12
                end
                if (module.modifier.keyShift or module.modifier.keyRShift) and module.modifier.keyControl then
                    transpose = 7
                end
                if key.name == "down" then
                    transpose = transpose * -1
                end
                if #selection.noteSelection > 0 and not module.modifier.keyAlt then
                    local keepScale = (module.modifier.keyControl or module.modifier.keyRControl)
                        and not (module.modifier.keyShift or module.modifier.keyRShift)
                    local folded = geometry.foldedRows()
                    local foldMode
                    if folded then
                        foldMode = (math.abs(transpose) == 1 and not keepScale) and "rows" or "interval"
                    end
                    local anchor = selection.noteSelection[mouse.xypadpos.selection_key] or selection.noteSelection[1]
                    if editor.transposeSelectedNotes(transpose, keepScale, nil, foldMode) and folded then
                        grid.revealNotePitch(anchor.note)
                    end
                    keyInfoText = "Transpose selected notes"
                    if folded then keyInfoText = keyInfoText .. " through folded rows" end
                    if keepScale then
                        keyInfoText = keyInfoText .. ", keep in scale"
                    end
                else
                    if module.modifier.keyAlt then
                        selection.moveSelectionThroughNotes(0, transpose, module.modifier.keyShift)
                        if module.modifier.keyShift then
                            keyInfoText = "Add a note from above/below to selection"
                        else
                            keyInfoText = "Move note selection " .. key.name
                        end
                    else
                        keyInfoText = "Move through the grid"
                        dialog.setScrollbarValue(dialog.noteSlider.value - transpose, dialog.noteSlider)
                    end
                end
            end
            handled = true
        end
        if (key.name == "left" or key.name == "right") then
            if key.state == "pressed" then
                local steps = geometry.computeAlignedGridSkipX()
                if module.modifier.keyShift or module.modifier.keyRShift then
                    steps = steps * 4
                end
                if key.name == "left" then
                    steps = steps * -1
                end
                if #selection.noteSelection > 0 and not module.modifier.keyAlt then
                    if module.modifier.keyControl then
                        steps = steps / math.abs(steps)
                        if module.modifier.keyShift or module.modifier.keyRShift then
                            if controls.isDelayColumnActive(host.song, true) then
                                editor.changeSizeSelectedNotesByMicroSteps(steps)
                            end
                            keyInfoText = "Change note length of selected notes by microsteps"
                        else
                            editor.changeSizeSelectedNotes(steps, true)
                            keyInfoText = "Change note length of selected notes"
                        end
                    else
                        editor.moveSelectedNotes(steps)
                        keyInfoText = "Move selected notes"
                    end
                else
                    if module.modifier.keyAlt then
                        if module.modifier.keyControl then
                            if controls.isDelayColumnActive(host.song, true) then
                                editor.moveSelectedNotesByMicroSteps(steps)
                            end
                            keyInfoText = "Move note selection by microsteps to the " .. key.name
                        else
                            selection.moveSelectionThroughNotes(steps, 0, module.modifier.keyShift)
                            if module.modifier.keyShift then
                                keyInfoText = "Add a note from left/right to selection"
                            else
                                keyInfoText = "Move note selection to the " .. key.name
                            end
                        end
                    else
                        keyInfoText = "Move edit cursor position"
                        --move cursor
                        if phraseMode then
                            local line = timeline.getPhraseEditLine()
                            local nextLine = geometry.clamp(line + steps, 1, host.noteTarget().numberOfLines)
                            if nextLine ~= line then
                                if next(timeline.notesPlaying) and math.abs(steps) == geometry.computeAlignedGridSkipX()
                                    and sequencing.stepSequencing(line, nextLine - line) then
                                    preview.stopPhrase()
                                end
                                editor.jumpToNoteInPattern(nextLine, true)
                                if nextLine > geometry.stepOffset + gW then
                                    dialog.setScrollbarValue(nextLine - gW, dialog.stepSlider)
                                elseif nextLine <= geometry.stepOffset then
                                    dialog.setScrollbarValue(nextLine - 1, dialog.stepSlider)
                                end
                            end
                        elseif timeline.currentEditPos + steps >= 1 and timeline.currentEditPos + steps <= host.song.selected_pattern.number_of_lines + 1 then
                            --do step sequencing
                            if not host.song.transport.playing and math.abs(steps) == geometry.computeAlignedGridSkipX() then
                                if sequencing.stepSequencing(timeline.currentEditPos, steps) then
                                    keyInfoText = keyInfoText .. ", do step sequencing ..."
                                end
                            end
                            --move
                            if timeline.currentEditPos + steps <= host.song.selected_pattern.number_of_lines then
                                local songView = geometry.songView
                                local songMode = songView and songView.enabled()
                                local npos = renoise.SongPos()
                                npos.line = timeline.currentEditPos + steps
                                npos.sequence = songMode and host.song.selected_sequence_index or host.song.transport.edit_pos.sequence
                                host.song.transport.edit_pos = npos
                                if npos.line > gW + geometry.stepOffset or npos.line <= geometry.stepOffset then
                                    if songMode then
                                        local slot = songView.activeSlot()
                                        local shift = npos.line > gW + geometry.stepOffset and gW or 1
                                        dialog.setScrollbarValue(slot.start + npos.line - shift, dialog.stepSlider)
                                    elseif npos.line - gW >= dialog.stepSlider.min then
                                        dialog.setScrollbarValue(npos.line - gW, dialog.stepSlider)
                                    elseif npos.line <= geometry.stepOffset then
                                        dialog.setScrollbarValue(npos.line - 1, dialog.stepSlider)
                                    end
                                end
                            end
                            timeline.currentEditPos = timeline.currentEditPos + steps
                        end
                    end
                end
            end
            handled = true
        end
        --play selection
        if key.name == "space" and (phraseMode or not key.repeated) then
            if phraseMode then
                if key.state == "pressed" and not key.repeated then
                    if modifiers == "shift" then preview.stopPhrase() else preview.playPhrase() end
                end
            elseif (modifiers == "control" or modifiers == "shift") then
                if key.state == "pressed" then
                    if timeline.lastEditPos then
                        if host.song.transport.follow_player then
                            session.pauseFollowPlayerWhileEditing(true)
                        end
                        preview.playPatternFromLine(host.song, host.song.transport.edit_pos.line)
                        keyInfoText = "Start song from cursor position"
                    else
                        preview.playPatternFromLine(host.song)
                    end
                end
            elseif key.state == "pressed" then
                if host.song.transport.playing then
                    host.song.transport:stop()
                else
                    preview.playPatternFromLine(host.song)
                end
            end
            handled = true
        end
        --loving tracker computer keyboard note playing <3 (returning it back to host is buggy, so do your own)
        if key.note then
            local held = lastKeyboardNote[key.name]
            if not key.repeated and key.state == "released" and held then
                lastKeyboardNote[key.name] = nil
                for pitch in pairs(held) do
                    local playing = keyboardPreviews[pitch]
                    playing.count = playing.count - 1
                    if playing.count == 0 then releaseKeyboardPreview(pitch) end
                end
                handled = modifiers == "" or handled
            elseif not held and not key.repeated and key.state == "pressed" and modifiers == "" then
                local direction = key.note == 0 and 1 or -1
                local basePitch = key.note + (key.isMidi and 0 or 12 * host.song.transport.octave)
                local pitches = module.pianoPreviewPitches(basePitch, direction)
                held = {}
                lastKeyboardNote[key.name] = held
                for _, pitch in ipairs(pitches) do
                    held[pitch] = true
                    local playing = keyboardPreviews[pitch]
                    if playing then
                        playing.count = playing.count + 1
                    else
                        if phraseMode then timeline.notesPlaying[pitch] = key.velocity or controls.currentNoteVelocity end
                        keyboardPreviews[pitch] = {
                            count = 1,
                            phrase = phraseMode,
                            release = preview.holdPianoKey(host.song, pitch, key.velocity),
                        }
                    end
                    local row = geometry.noteValue2GridRowOffset(pitch)
                    if row ~= nil then colors.setKeyboardKeyColor(row, true, false) end
                end
                keyInfoText = #pitches > 1 and "Play a chord" or "Play a note"
                handled = true
            end
        end

        if keyEvent.state == "pressed" then
            module.lastKeyInfoTime = nil
            local keystatetext = ""
            if modifiers ~= "" then
                keystatetext = modifiers
            end
            if not isModifierKey then
                if keystatetext ~= "" then
                    keystatetext = keystatetext .. " + "
                end
                keystatetext = keystatetext .. keyEvent.name
                module.lastKeyInfoTime = os.clock()
                --save last key nmame, when modifier was used
                if modifiers ~= "" then
                    lastKeyPress = keyEvent.name
                end
            end
            dialog.vbw["key_state"].text = string.upper(keystatetext)
            if keyInfoText then
                dialog.vbw["key_state"].text = dialog.vbw["key_state"].text .. "   ⵈ   " .. keyInfoText
            end
            if preferences.azertyMode.value then
                dialog.vbw["key_state"].text = dialog.vbw["key_state"].text .. " (AZERTY)"
            end
        elseif keyEvent.state == "released" then
            if lastKeyPress and not isModifierKey then
                --reset last key press, when release event was received
                lastKeyPress = nil
            end
            if not module.lastKeyInfoTime then
                dialog.vbw["key_state"].text = ""
            end
        end
        return handled
    end

    --process incoming midi data
    function module.midiInCallback(message)
        if not host.canEditNotes() then return end
        --only handle note events
        if message[1] >= 0x90 and message[1] <= 0x9f then
            --pass them as key events
            if message[3] > 0 then
                module.handleKeyEvent({
                    name = "midi in",
                    note = message[2],
                    velocity = message[3],
                    state = "pressed",
                })
            else
                module.handleKeyEvent({
                    name = "midi in",
                    note = message[2],
                    velocity = message[3],
                    state = "released",
                })
            end
        elseif message[1] >= 0x80 and message[1] <= 0x8f then
            module.handleKeyEvent({
                name = "midi in",
                note = message[2],
                velocity = message[3],
                state = "released",
            })
        end
    end
end
