return function(modules)
    local actions = modules.actions
    local module = modules.commands
    local editor = modules.editor
    local histogram = modules.histogram
    local host = modules.host
    local selection = modules.selection
    local session = modules.session
    local controls = modules.controls
    local dialog = modules.dialog
    local preferencesDialog = modules.preferencesDialog

    function module.registerCommands()
        host.tool:add_menu_entry {
            name = "Phrase Editor:Edit Phrase with Simple Pianoroll ...",
            invoke = session.openPhrase,
        }
        host.tool:add_menu_entry {
            name = "Phrase Grid:Edit Phrase with Simple Pianoroll ...",
            invoke = session.openPhrase,
        }
        host.tool:add_menu_entry {
            name = "Main Menu:Tools:Simple Pianoroll:Edit Selected Phrase ...",
            invoke = session.openPhrase,
        }

        --add histogram to context menu of pattern editor
        host.tool:add_menu_entry {
            name = "Pattern Editor:Edit with Histogram ...",
            invoke = function()
                if host.isPhraseMode() then session.main_function(true) end
                if not host.canEditNotes(renoise.song()) then return end
                --init piano roll, refresh noteData if needed
                session.main_function(true)
                selection.updateNoteSelection("renoise_selection", true)
                histogram.showHistogram()
            end
        }

        --add main function to context menu of pattern editor
        host.tool:add_menu_entry {
            name = "Pattern Editor:Edit with Simple Pianoroll ...",
            invoke = function()
                session.main_function()
            end
        }

        --add main function to context menu of mixer
        host.tool:add_menu_entry {
            name = "Mixer:Edit with Simple Pianoroll ...",
            invoke = function()
                --focus pattern editor
                --app.window.active_middle_frame = renoise.ApplicationWindow.MIDDLE_FRAME_PATTERN_EDITOR
                session.main_function()
            end
        }

        --add main function to context menu of instruments
        host.tool:add_menu_entry {
            name = "Instrument Box:Edit Pattern with Simple Pianoroll ...",
            invoke = function()
                --search track for current instrument
                host.song = renoise.song()
                local l_song = host.song
                local patterns = l_song.patterns
                local tracks
                local maxColumns
                local patternTrack
                local lineValues
                local note_column
                local instrumentsTable = {}
                local trackidx
                --push current instrument into search table
                table.insert(instrumentsTable, host.song.selected_instrument_index - 1)
                --search for midi targets to the current instrument
                for i = 1, #host.song.instruments do
                    if host.song.instruments[i].plugin_properties and host.song.instruments[i].plugin_properties.midi_output_routing_index == host.song.selected_instrument_index then
                        table.insert(instrumentsTable, i - 1)
                    end
                end
                --search for track
                for x = 1, #instrumentsTable do
                    for i = 1, #patterns do
                        tracks = patterns[i].tracks
                        for j = 1, #tracks do
                            patternTrack = patterns[i]:track(j)
                            maxColumns = host.song.tracks[j].visible_note_columns
                            for c = 1, maxColumns do
                                lineValues = patternTrack.lines
                                for line = 1, #lineValues do
                                    note_column = lineValues[line]:note_column(c)
                                    if note_column.instrument_value == instrumentsTable[x] then
                                        trackidx = j
                                        break
                                    elseif note_column.instrument_value ~= 255 then
                                        break
                                    end
                                end
                                if trackidx ~= nil then
                                    break
                                end
                            end
                            if trackidx ~= nil then
                                break
                            end
                        end
                        if trackidx ~= nil then
                            break
                        end
                    end
                    if trackidx ~= nil then
                        break
                    end
                end
                --focus pattern editor
                if trackidx then
                    host.song.selected_track_index = trackidx
                    host.app.window.active_middle_frame = renoise.ApplicationWindow.MIDDLE_FRAME_PATTERN_EDITOR
                    session.main_function()
                else
                    controls.showStatus("No pattern found, which is using the selected instrument.")
                end
            end
        }

        --add main function to context menu of pattern matrix
        host.tool:add_menu_entry {
            name = "Pattern Matrix:Edit with Simple Pianoroll ...",
            invoke = function()
                if actions.executeToolAction("select_track_sequence_slot") then
                    return session.main_function()
                end
            end
        }

        host.tool:add_menu_entry {
            name = "Pattern Matrix:Simple Pianoroll:Cut Notes",
            invoke = function()
                if actions.executeToolAction("select_track_sequence_slot") then
                    if not dialog.vb then
                        session.main_function(true)
                    else
                        actions.executeToolAction("force_refresh_pianoroll")
                    end
                    actions.executeToolAction("select_none")
                    actions.executeToolAction("cut", true)
                end
            end
        }

        host.tool:add_menu_entry {
            name = "Pattern Matrix:Simple Pianoroll:Copy Notes",
            invoke = function()
                if actions.executeToolAction("select_track_sequence_slot") then
                    if not dialog.vb then
                        session.main_function(true)
                    else
                        actions.executeToolAction("force_refresh_pianoroll")
                    end
                    actions.executeToolAction("select_none")
                    actions.executeToolAction("copy", true)
                end
            end
        }

        host.tool:add_menu_entry {
            name = "Pattern Matrix:Simple Pianoroll:Paste Notes",
            invoke = function()
                if actions.executeToolAction("select_track_sequence_slot") then
                    if not dialog.vb then
                        session.main_function(true)
                    end
                    if #editor.clipboard > 0 then
                        editor.pasteCursor = {}
                        actions.executeToolAction("paste", true)
                    end
                end
            end
        }

        host.tool:add_menu_entry {
            name = "Pattern Matrix:Simple Pianoroll:Paste Notes (Cur. Inst.)",
            invoke = function()
                if actions.executeToolAction("select_track_sequence_slot") then
                    if not dialog.vb then
                        session.main_function(true)
                    end
                    if #editor.clipboard > 0 then
                        editor.pasteCursor = {}
                        actions.executeToolAction("paste_with_current_instrument", true)
                    end
                end
            end
        }

        --add key shortcut
        host.tool:add_keybinding {
            name = "Pattern Editor:Tools:Edit with Simple Pianoroll ...",
            invoke = function()
                if dialog.windowObj and dialog.windowObj.visible then
                    dialog.windowObj:close()
                else
                    session.main_function()
                end
            end
        }

        --add key shortcut for histogram
        host.tool:add_keybinding {
            name = "Pattern Editor:Tools:Edit with Histogram ...",
            invoke = function()
                if host.isPhraseMode() then session.main_function(true) end
                if not host.canEditNotes(renoise.song()) then return end
                if not dialog.vb then
                    session.main_function(true)
                end
                selection.updateNoteSelection("renoise_selection", true)
                histogram.showHistogram()
            end
        }

        --add global key shortcut
        host.tool:add_keybinding {
            name = "Global:Simple Pianoroll:Edit with Simple Pianoroll ...",
            invoke = function()
                if dialog.windowObj and dialog.windowObj.visible then
                    dialog.windowObj:close()
                else
                    --focus pattern editor
                    host.app.window.active_middle_frame = renoise.ApplicationWindow.MIDDLE_FRAME_PATTERN_EDITOR
                    --create window
                    session.main_function()
                end
            end
        }

        host.tool:add_keybinding {
            name = "Global:Simple Pianoroll:Open/Close current plugin instrument editor ...",
            invoke = function()
                if not host.song then
                    host.song = renoise.song()
                end
                if not controls.currentInstrument or not (dialog.windowObj and dialog.windowObj.visible) then
                    controls.currentInstrument = host.song.selected_instrument_index - 1
                end
                if controls.currentInstrument and host.song.instruments[controls.currentInstrument + 1] then
                    local plugin = host.song.instruments[controls.currentInstrument + 1].plugin_properties
                    if plugin and plugin.plugin_device and plugin.plugin_device.external_editor_available then
                        plugin.plugin_device.external_editor_visible = not plugin.plugin_device.external_editor_visible
                        if not plugin.plugin_device.external_editor_visible then
                            --restore focus back to piano roll
                            dialog.restoreFocus()
                        end
                    else
                        controls.showStatus("Current instrument doesn't have an editor window.")
                    end
                end
            end
        }

        host.tool:add_keybinding {
            name = "Global:Simple Pianoroll:Close piano roll and switch to mixer view ...",
            invoke = function()
                if dialog.windowObj and dialog.windowObj.visible then
                    dialog.windowObj:close()
                end
                host.app.window.active_middle_frame = renoise.ApplicationWindow.MIDDLE_FRAME_MIXER
            end
        }

        host.tool:add_menu_entry {
            name = "Main Menu:Tools:Simple Pianoroll:Open Simple Pianoroll ...",
            invoke = function()
                if host.isPhraseMode() or not dialog.windowObj or not dialog.windowObj.visible then
                    session.main_function()
                end
            end
        }

        host.tool:add_menu_entry {
            name = "Main Menu:Tools:Simple Pianoroll:Preferences ...",
            invoke = function()
                preferencesDialog.showPreferences()
            end
        }
    end
end
