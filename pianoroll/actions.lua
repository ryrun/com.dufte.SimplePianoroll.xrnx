return function(modules)
    local module = modules.actions
    local editor = modules.editor
    local histogram = modules.histogram
    local host = modules.host
    local selection = modules.selection
    local sequencing = modules.sequencing
    local session = modules.session
    local controls = modules.controls
    local dialog = modules.dialog
    local grid = modules.grid

    local function executeToolAction(action, allWhenNothingSelected, param1, param2)
        if action ~= "select_track_sequence_slot" and action ~= "force_refresh_pianoroll" and not host.canEditNotes() then
            return false
        end
        local context = host.phraseContext
        if context and action == "paste_with_current_instrument" and not context.phrase.instrument_column_visible then
            return false
        end
        if allWhenNothingSelected == true and #selection.noteSelection == 0 then
            selection.updateNoteSelection("all", true)
        end
        if action == "select_track_sequence_slot" then
            --select track and sequence via pattern matrix slot
            if not host.song then
                host.song = renoise.song()
            end
            for s = 1, #host.song.sequencer.pattern_sequence do
                for t = 1, #host.song.tracks do
                    if host.song.sequencer:track_sequence_slot_is_selected(t, s) then
                        --focus pattern editor
                        host.app.window.active_middle_frame = renoise.ApplicationWindow.MIDDLE_FRAME_PATTERN_EDITOR
                        --when current sequnce not the editing one, disable follow player, when playing
                        if host.song.transport.playing and host.song.transport.follow_player and host.song.selected_sequence_index ~= s then
                            session.wasFollowPlayer = host.song.transport.follow_player
                            host.song.transport.follow_player = false
                        end
                        --switch to sequence and track
                        host.song.selected_sequence_index = s
                        host.song.selected_track_index = t
                        --call default main_function
                        return true
                    end
                end
            end
        elseif action == "force_refresh_pianoroll" then
            return grid.fillPianoRoll()
        elseif action == "undo" then
            host.song:undo()
            session.refreshStates.refreshPianoRollNeeded = true
        elseif action == "redo" then
            host.song:redo()
            session.refreshStates.refreshPianoRollNeeded = true
        elseif action == "delete" then
            if #selection.noteSelection > 0 then
                controls.showStatus(#selection.noteSelection .. " notes deleted.")
                editor.removeSelectedNotes()
            end
        elseif action == "paste" then
            if #editor.clipboard > 0 and editor.pasteNotesFromClipboard() then
                controls.showStatus(#editor.clipboard .. " notes pasted.")
                editor.jumpToNoteInPattern("sel")
                return true
            end
            return false
        elseif action == "paste_with_current_instrument" then
            if #editor.clipboard > 0 then
                local instrument
                if context then
                    instrument = context.sample
                else
                    if not controls.currentInstrument or not (dialog.windowObj and dialog.windowObj.visible) then
                        controls.currentInstrument = host.song.selected_instrument_index - 1
                    end
                    instrument = controls.currentInstrument
                end
                if editor.pasteNotesFromClipboard(instrument) then
                    local source = context and "sample" or "instrument"
                    controls.showStatus(#editor.clipboard .. " notes pasted with current " .. source .. ".")
                    editor.jumpToNoteInPattern("sel")
                    return true
                end
            end
            return false
        elseif action == "cut" then
            if #selection.noteSelection > 0 then
                editor.copyNoteSelectionToClipboard()
                --set paste cursor, to the first note
                table.sort(editor.clipboard, selection.sortFunc.sortLeftOneFirst)
                editor.pasteCursor = { editor.clipboard[1].line, editor.clipboard[1].note }
                --set status
                controls.showStatus(#selection.noteSelection .. " notes cut.")
                --remove selected notes
                editor.removeSelectedNotes(true)
                return true
            end
        elseif action == "copy" then
            if #selection.noteSelection > 0 then
                editor.copyNoteSelectionToClipboard()
                --set paste cursor
                table.sort(editor.clipboard, function(a, b)
                    return a.line > b.line
                end)
                editor.pasteCursor = { editor.clipboard[1].line + editor.clipboard[1].len, 0 }
                table.sort(editor.clipboard, function(a, b)
                    if a.line == b.line then
                        return a.note < b.note
                    end
                    return a.line < b.line
                end)
                editor.pasteCursor = { editor.pasteCursor[1], editor.clipboard[1].note }
                controls.showStatus(#selection.noteSelection .. " notes copied.")
                return true
            end
        elseif action == "arpeggio" then
            if #selection.noteSelection > 0 then
                return sequencing.quickArp(param1, param2)
            end
        elseif action == "histogram" then
            if #selection.noteSelection > 0 then
                histogram.showHistogram()
                return true
            end
        elseif action == "random_deselection" then
            if #selection.noteSelection > 0 then
                controls.showStatus("Randomly deselect halve of the selected notes.")
                selection.sortNoteSelection(selection.sortFunc.sortLeftOneFirst)
                local newSelection = {}
                local skip = 0
                local removed = 0
                math.randomseed(os.clock() * 100000000000)
                for i = 1, #selection.noteSelection do
                    if skip == 2 or (math.random(0, 1) == 1 and removed < 2) then
                        table.insert(newSelection, selection.noteSelection[i])
                        skip = 0
                        removed = removed + 1
                    else
                        skip = skip + 1
                        removed = 0
                    end
                end
                selection.updateNoteSelection(newSelection, true)
                return true
            end
        elseif action == "invert_selection" then
            if #selection.noteSelection > 0 then
                controls.showStatus("Inverted note selection.")
                local newSelection = {}
                for k in pairs(grid.noteData) do
                    if not selection.noteInSelection(grid.noteData[k]) then
                        table.insert(newSelection, grid.noteData[k])
                    end
                end
                selection.updateNoteSelection(newSelection, true)
                return true
            end
        elseif action == "glue_selected_notes" then
            if #selection.noteSelection > 0 then
                local ret = editor.glueSelectedNotes()
                --was not possible then deselect
                if not ret then
                    selection.updateNoteSelection(nil, true)
                    return false
                else
                    controls.showStatus(#selection.noteSelection .. " notes glued.")
                end
                return true
            end
        elseif action == "chop_selected_notes" then
            if #selection.noteSelection > 0 then
                local ret = editor.chopSelectedNotes()
                --was not possible then deselect
                if not ret then
                    selection.updateNoteSelection(nil, true)
                    return false
                else
                    controls.showStatus((#selection.noteSelection / 2) .. " notes chopped.")
                end
                return true
            end
        elseif action == "duplicate_selected_notes" then
            if #selection.noteSelection > 0 then
                local ret = editor.duplicateSelectedNotes()
                --was not possible then deselect
                if not ret then
                    selection.updateNoteSelection(nil, true)
                    return false
                else
                    editor.jumpToNoteInPattern("sel")
                    controls.showStatus(#selection.noteSelection .. " notes duplicated.")
                end
                return true
            end
        elseif action == "reverse_selected_notes" then
            if #selection.noteSelection > 0 then
                if editor.moveSelectedNotesByMicroSteps("reverse") then
                    controls.showStatus(#selection.noteSelection .. " notes were reversed.")
                    return true
                end
            end
        elseif action == "pitchflip_selected_notes" then
            if #selection.noteSelection > 0 then
                if editor.transposeSelectedNotes("flip", nil, true) then
                    controls.showStatus(#selection.noteSelection .. " notes were pitch flipped.")
                    return true
                end
            end
        elseif action == "inversiondown_selected_notes" then
            if #selection.noteSelection > 0 then
                editor.transposeSelectedNotes("invdown", true)
                controls.showStatus("Notes were moved down one chord inversion.")
                return true
            end
        elseif action == "inversionup_selected_notes" then
            if #selection.noteSelection > 0 then
                editor.transposeSelectedNotes("invup", true)
                controls.showStatus("Notes were moved up one chord inversion.")
                return true
            end
        elseif action == "semiinscaledown_selected_notes" then
            if #selection.noteSelection > 0 then
                editor.transposeSelectedNotes(-1, true)
                controls.showStatus(#selection.noteSelection .. " notes were transposed one semitone down in Scale.")
                return true
            end
        elseif action == "semiinscaleup_selected_notes" then
            if #selection.noteSelection > 0 then
                editor.transposeSelectedNotes(1, true)
                controls.showStatus(#selection.noteSelection .. " notes were transposed one semitone up in Scale.")
                return true
            end
        elseif action == "fittoscale_selected_notes" then
            if #selection.noteSelection > 0 then
                editor.transposeSelectedNotes(0, true, true)
                controls.showStatus(#selection.noteSelection .. " notes were transposed to fit to Scale.")
                return true
            end
        elseif action == "octdown_selected_notes" then
            if #selection.noteSelection > 0 then
                editor.transposeSelectedNotes(-12)
                controls.showStatus(#selection.noteSelection .. " notes were transposed one octave down.")
                return true
            end
        elseif action == "octup_selected_notes" then
            if #selection.noteSelection > 0 then
                editor.transposeSelectedNotes(12)
                controls.showStatus(#selection.noteSelection .. " notes were transposed one octave up.")
                return true
            end
        elseif action == "legato_selected_notes" then
            if #selection.noteSelection > 0 and editor.changeSizeSelectedNotesByMicroSteps("legato") then
                controls.showStatus(#selection.noteSelection .. " notes were set to legato.")
                return true
            end
        elseif action == "flatten_selected_notes" then
            if #selection.noteSelection > 0 then
                editor.changePropertiesOfSelectedNotes(nil, nil, nil, nil, nil, nil, nil, "matchingnotes")
                controls.showStatus(#selection.noteSelection .. " notes were flattened.")
                return true
            end
        elseif action == "scale_selected_notes" then
            if #selection.noteSelection > 0 and not editor.scaleNoteSelection(2) and context then return false end
            controls.currentNoteLength = math.min(math.floor(controls.currentNoteLength * 2), 256)
            session.refreshStates.refreshControls = true
            return true
        elseif action == "shrink_selected_notes" then
            if #selection.noteSelection > 0 and not editor.scaleNoteSelection(0.5) and context then return false end
            controls.currentNoteLength = math.max(math.floor(controls.currentNoteLength / 2), 1)
            session.refreshStates.refreshControls = true
            return true
        elseif action == "select_topmost" then
            selection.updateNoteSelection("topmost", true)
            if #selection.noteSelection > 0 then
                return true
            end
        elseif action == "select_bottommost" then
            selection.updateNoteSelection("bottommost", true)
            if #selection.noteSelection > 0 then
                return true
            end
        elseif action == "select_none" then
            selection.updateNoteSelection(nil, true)
            return true
        elseif action == "select_all" then
            selection.updateNoteSelection("all", true)
            return true
        elseif action == "select_all" then
            selection.updateNoteSelection("all", true)
            return true
        elseif action == "odddeselect_selection" or action == "evendeselect_selection" then
            if #selection.noteSelection > 0 then
                if action == "odddeselect_selection" then
                    controls.showStatus("Deselect odd notes of the current selection.")
                else
                    controls.showStatus("Deselect even notes of the current selection.")
                end
                selection.sortNoteSelection(selection.sortFunc.sortLeftOneFirst)
                local newSelection = {}
                for i = 1, #selection.noteSelection do
                    if (i % 2 == 0 and action == "odddeselect_selection")
                        or (i % 2 == 1 and action == "evendeselect_selection")
                    then
                        table.insert(newSelection, selection.noteSelection[i])
                    end
                end
                selection.updateNoteSelection(newSelection, true)
                return true
            end
        end
        return false
    end

    local phrasePlacementActions = {
        paste = true,
        paste_with_current_instrument = true,
        arpeggio = true,
        glue_selected_notes = true,
        chop_selected_notes = true,
        duplicate_selected_notes = true,
        reverse_selected_notes = true,
        legato_selected_notes = true,
        scale_selected_notes = true,
        shrink_selected_notes = true,
    }

    function module.executeToolAction(action, allWhenNothingSelected, param1, param2)
        if host.isPhraseMode() and host.canEditNotes() and phrasePlacementActions[action] then
            return editor.editPhraseWithRollback(function()
                return executeToolAction(action, allWhenNothingSelected, param1, param2)
            end)
        end
        return executeToolAction(action, allWhenNothingSelected, param1, param2)
    end
end
