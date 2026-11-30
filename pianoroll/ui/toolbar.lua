return function(modules)
    local actions = modules.actions
    local controls = modules.controls
    local dialog = modules.dialog
    local editor = modules.editor
    local grid = modules.grid
    local host = modules.host
    local input = modules.input
    local mouse = modules.mouse
    local pattern = modules.pattern
    local penDialog = modules.penDialog
    local preferences = modules.settings.preferences
    local preview = modules.preview
    local selection = modules.selection
    local session = modules.session
    local timelineModule = modules.timeline

    function modules.toolbar.createToolbar()
        return dialog.vb:row {
            margin = 3,
            dialog.vb:row {
                margin = 3,
                spacing = -3,
                style = "panel",
                dialog.songControl("button", {
                    id = "playbutton",
                    bitmap = "Icons/Transport_Play.bmp",
                    width = 24,
                    tooltip = "Start playing song or pattern",
                    notifier = function()
                        if host.isPhraseMode() then
                            preview.playPhrase()
                        else
                            preview.playPatternFromLine(host.song)
                        end
                    end
                }, true),
                dialog.songControl("button", {
                    id = "loopbutton",
                    bitmap = "Icons/Transport_LoopPattern.bmp",
                    width = 24,
                    tooltip = "Loop current pattern",
                    notifier = function()
                        if host.song.transport.loop_pattern == true then
                            host.song.transport.loop_pattern = false
                        elseif timelineModule.loopingrange then
                            mouse.xypadpos.loopslider = nil
                            host.song.transport.loop_block_enabled = false
                            if host.song.transport.loop_sequence_start > 0 then
                                host.song.transport.loop_sequence_range = {}
                            end
                        else
                            host.song.transport.loop_pattern = true
                        end
                    end
                }),
                dialog.songControl("button", {
                    bitmap = "Icons/Transport_Stop.bmp",
                    width = 24,
                    tooltip = "Stop playing",
                    notifier = function()
                        if host.isPhraseMode() then
                            preview.stopPhrase()
                            return
                        end
                        if host.song.transport.playing then
                            host.song.transport:stop()
                        else
                            host.song.transport:panic()
                        end
                        timelineModule.notesPlaying = {}
                        timelineModule.notesPlayingLine = {}
                        session.refreshStates.refreshChordDetection = true
                        session.refreshStates.refreshPianoRollNeeded = true
                    end
                }, true),
            },
            dialog.vb:row {
                margin = 3,
                spacing = -3,
                style = "panel",
                dialog.noteControl("button", {
                    bitmap = "Icons/SampleEd_DrawTool.bmp",
                    width = 24,
                    tooltip = "Pen mode (F1)",
                    id = "mode_pen",
                    notifier = function()
                        input.setNoteEditMode("pen")
                    end,
                }, true),
                dialog.noteControl("button", {
                    text = "▾",
                    width = 4,
                    tooltip = "Pen mode settings.",
                    notifier = function()
                        penDialog.showPenSettingsDialog()
                    end,
                }, true),
                dialog.vb:space {
                    width = 10,
                },
                dialog.noteControl("button", {
                    bitmap = "Icons/AutomationList_Empty.bmp",
                    width = 24,
                    tooltip = "Select mode (F2)",
                    id = "mode_select",
                    notifier = function()
                        input.setNoteEditMode("select")
                    end,
                }, true),
                dialog.noteControl("button", {
                    bitmap = "Icons/Browser_AudioFile.bmp",
                    width = 24,
                    tooltip = "Audio preview mode (F3)",
                    id = "mode_audiopreview",
                    notifier = function()
                        input.setNoteEditMode("preview")
                    end,
                }, true),
            },
            dialog.vb:row {
                margin = 3,
                spacing = 1,
                style = "panel",
                dialog.vb:row {
                    spacing = -3,
                    dialog.noteControl("popup", {
                        id = "ins",
                        width = 126,
                        notifier = function(idx)
                            local context = host.phraseContext
                            if context then
                                if dialog.vbw.ins.active and context.phrase.instrument_column_visible then
                                    context.sample = idx == 1 and 255 or idx - 2
                                    dialog.vbw.ins.tooltip = dialog.vbw.ins.items[idx]
                                    if #selection.noteSelection > 0 then
                                        editor.changePropertiesOfSelectedNotes(nil, nil, nil, nil, nil, context.sample)
                                    end
                                end
                                return
                            end
                            local val = string.match(
                                dialog.vbw.ins.items[idx],
                                '%[([0-9A-Z-]+)%]$'
                            )
                            if val and dialog.vbw["ins"].active then
                                controls.currentInstrument = pattern.fromRenoiseHex(val)
                                if controls.currentInstrument >= 0 and controls.currentInstrument <= #host.song.instruments then
                                    host.song.selected_instrument_index = controls.currentInstrument + 1
                                end
                                if #selection.noteSelection > 0 then
                                    editor.changePropertiesOfSelectedNotes(nil, nil, nil, nil, nil, controls.currentInstrument)
                                else
                                    session.refreshStates.refreshPianoRollNeeded = true
                                end
                            end
                        end
                    }, true),
                    dialog.vb:button {
                        id = "instrument_editor",
                        tooltip = host.isPhraseMode() and "Open plugin editor"
                            or "Edit instrument / Open plugin editor ...\n(While holding ctrl, midi out target will be opened)",
                        bitmap = "Icons/Options.bmp",
                        notifier = function()
                            local device
                            if host.isPhraseMode() then
                                device = controls.phrasePluginEditor()
                            elseif host.canEditNotes() and controls.currentInstrument and controls.currentInstrument ~= 255 then
                                local instrument = host.song.instruments[controls.currentInstrument + 1]
                                if not instrument then return end
                                local plugin = instrument.plugin_properties
                                --check if the current instrument have a midi target
                                if input.modifier.keyControl and plugin.midi_output_routing_index > 0 then
                                    plugin = host.song.instruments[plugin.midi_output_routing_index].plugin_properties
                                end
                                device = plugin and plugin.plugin_device
                                if plugin and not device then
                                    --switch to instrument settings
                                    host.app.window.active_middle_frame = renoise.ApplicationWindow
                                        .MIDDLE_FRAME_INSTRUMENT_SAMPLE_EDITOR
                                    --close piano roll
                                    if dialog.windowObj and dialog.windowObj.visible then
                                        dialog.windowObj:close()
                                    end
                                end
                            end
                            if device and device.external_editor_available then
                                device.external_editor_visible = false
                                device.external_editor_visible = true
                            end
                        end,
                    },
                },
                dialog.vb:text {
                    text = "Len",
                },
                dialog.noteControl("valuebox", {
                    id = "note_len",
                    tooltip = "Note length",
                    steps = { 1, 2 },
                    min = 1,
                    max = 512,
                    value = controls.currentNoteLength,
                    notifier = function(number)
                        if #selection.noteSelection > 0 and controls.currentNoteLength ~= number then
                            editor.changeSizeSelectedNotes(number)
                            session.refreshStates.refreshPianoRollNeeded = true
                        end
                        controls.currentNoteLength = number
                        session.refreshStates.refreshControls = true
                        --fix for bad keyevents of key handler, bug
                        dialog.restoreFocus()
                    end,
                    tonumber = function(string)
                        local lpb = host.noteTarget().lpb
                        if string == "bar" then
                            return lpb * 4
                        elseif string == "beat" then
                            return lpb
                        end
                        return tonumber(string)
                    end,
                    tostring = function(number)
                        return tostring(number)
                    end
                }, true),
                dialog.vb:row {
                    spacing = -3,
                    dialog.noteControl("button", {
                        text = ":2",
                        tooltip = "Halve current note length number",
                        notifier = function()
                            if #selection.noteSelection > 0 then
                                actions.executeToolAction("shrink_selected_notes")
                                return
                            end
                            controls.currentNoteLength = math.max(math.floor(controls.currentNoteLength / 2), 1)
                            session.refreshStates.refreshControls = true
                        end,
                    }, true),
                    dialog.noteControl("button", {
                        text = "*2",
                        tooltip = "Double current note length number",
                        notifier = function()
                            if #selection.noteSelection > 0 then
                                if host.isPhraseMode() then
                                    actions.executeToolAction("scale_selected_notes")
                                    return
                                end
                                editor.scaleNoteSelection(2)
                            end
                            controls.currentNoteLength = math.min(math.floor(controls.currentNoteLength * 2), 512)
                            session.refreshStates.refreshControls = true
                        end,
                    }, true),
                },
                dialog.noteControl("button", {
                    id = "notecolumn_vel",
                    bitmap = "Icons/Transport_ViewVolumeColumn.bmp",
                    width = 24,
                    tooltip = "Enable / disable note volume column",
                    notifier = function()
                        local columns = host.noteTarget().columns
                        columns.volume_column_visible = not columns.volume_column_visible
                        session.refreshStates.refreshPianoRollNeeded = true
                    end
                }, true),
                dialog.noteControl("valuebox", {
                    id = "note_vel",
                    tooltip = "Note velocity",
                    steps = { 1, 2 },
                    min = -1,
                    max = 575,
                    value = -1,
                    width = 54,
                    tostring = function(number)
                        if number == -1 then
                            return "--"
                        end
                        return pattern.toRenoiseHex(number)
                    end,
                    tonumber = function(string)
                        if string == "--" then
                            return -1
                        end
                        return pattern.fromRenoiseHex(string)
                    end,
                    notifier = function(number)
                        if number == -1 then
                            controls.currentNoteVelocity = 255
                        else
                            controls.currentNoteVelocity = number
                        end
                        if #selection.noteSelection > 0 and not session.refreshStates.refreshControls then
                            editor.changePropertiesOfSelectedNotes(controls.currentNoteVelocity)
                        end
                        --fix for bad keyevents of key handler, bug
                        dialog.restoreFocus()
                    end,
                }, true),
                dialog.noteControl("button", {
                    id = "note_vel_clear",
                    text = "C",
                    tooltip = "Clear note velocity\n(While holding shift: Clear both velocity values)",
                    notifier = function()
                        controls.currentNoteVelocity = 255
                        if #selection.noteSelection > 0 then
                            editor.changePropertiesOfSelectedNotes(controls.currentNoteVelocity)
                            if input.modifier.keyShift then
                                controls.currentNoteEndVelocity = 255
                                editor.changePropertiesOfSelectedNotes(nil, controls.currentNoteEndVelocity)
                            end
                        end
                        session.refreshStates.refreshControls = true
                    end,
                }, true),
                dialog.noteControl("valuebox", {
                    id = "note_end_vel",
                    tooltip = "End note velocity",
                    steps = { 1, 2 },
                    min = -1,
                    max = 575,
                    value = -1,
                    width = 54,
                    tostring = function(number)
                        if number == -1 then
                            return "--"
                        end
                        return pattern.toRenoiseHex(number)
                    end,
                    tonumber = function(string)
                        if string == "--" then
                            return -1
                        end
                        return pattern.fromRenoiseHex(string)
                    end,
                    notifier = function(number)
                        if number == -1 then
                            controls.currentNoteEndVelocity = 255
                        else
                            controls.currentNoteEndVelocity = number
                        end
                        if #selection.noteSelection > 0 and not session.refreshStates.refreshControls then
                            editor.changePropertiesOfSelectedNotes(nil, controls.currentNoteEndVelocity)
                        end
                        --fix for bad keyevents of key handler, bug
                        dialog.restoreFocus()
                    end,
                }, true),
                dialog.noteControl("button", {
                    id = "note_end_vel_clear",
                    text = "C",
                    tooltip = "Clear end note velocity",
                    notifier = function()
                        controls.currentNoteEndVelocity = 255
                        if #selection.noteSelection > 0 then
                            editor.changePropertiesOfSelectedNotes(nil, controls.currentNoteEndVelocity)
                        end
                        session.refreshStates.refreshControls = true
                    end,
                }, true),
                dialog.noteControl("button", {
                    id = "notecolumn_pan",
                    bitmap = "Icons/Transport_ViewPanColumn.bmp",
                    width = 24,
                    tooltip = "Enable / disable note pan column",
                    notifier = function()
                        local columns = host.noteTarget().columns
                        columns.panning_column_visible = not columns.panning_column_visible
                        session.refreshStates.refreshPianoRollNeeded = true
                    end
                }, true),
                dialog.noteControl("valuebox", {
                    id = "note_pan",
                    tooltip = "Note panning",
                    steps = { 1, 2 },
                    min = -1,
                    max = 575,
                    value = -1,
                    width = 54,
                    tostring = function(number)
                        if number == -1 then
                            return "--"
                        end
                        return pattern.toRenoiseHex(number)
                    end,
                    tonumber = function(string)
                        if string == "--" then
                            return -1
                        end
                        return pattern.fromRenoiseHex(string)
                    end,
                    notifier = function(number)
                        if number == -1 then
                            controls.currentNotePan = 255
                        else
                            controls.currentNotePan = number
                        end
                        if #selection.noteSelection > 0 and not session.refreshStates.refreshControls then
                            editor.changePropertiesOfSelectedNotes(nil, nil, nil, nil, controls.currentNotePan)
                        end
                        --fix for bad keyevents of key handler, bug
                        dialog.restoreFocus()
                    end,
                }, true),
                dialog.noteControl("button", {
                    id = "note_pan_clear",
                    text = "C",
                    tooltip = "Clear note panning",
                    notifier = function()
                        controls.currentNotePan = 255
                        editor.changePropertiesOfSelectedNotes(nil, nil, nil, nil, controls.currentNotePan)
                        session.refreshStates.refreshControls = true
                        session.refreshStates.refreshPianoRollNeeded = true
                    end,
                }, true),
                dialog.noteControl("button", {
                    id = "notecolumn_delay",
                    bitmap = "Icons/Transport_ViewDelayColumn.bmp",
                    width = 24,
                    tooltip = "Enable / disable note delay column",
                    notifier = function()
                        local columns = host.noteTarget().columns
                        columns.delay_column_visible = not columns.delay_column_visible
                        session.refreshStates.refreshPianoRollNeeded = true
                    end,
                }, true),
                dialog.noteControl("valuebox", {
                    id = "note_dly",
                    tooltip = "Note delay",
                    steps = { 1, 2 },
                    min = 0,
                    max = 255,
                    width = 54,
                    value = controls.currentNoteDelay,
                    tostring = function(number)
                        if number == 0 then
                            return "--"
                        end
                        return pattern.toRenoiseHex(number)
                    end,
                    tonumber = function(string)
                        if string == "--" then
                            return 0
                        end
                        return pattern.fromRenoiseHex(string)
                    end,
                    notifier = function(number)
                        controls.currentNoteDelay = number
                        if #selection.noteSelection > 0 and not session.refreshStates.refreshControls then
                            editor.changePropertiesOfSelectedNotes(nil, nil, controls.currentNoteDelay)
                        end
                        --fix for bad keyevents of key handler, bug
                        dialog.restoreFocus()
                    end,
                }, true),
                dialog.noteControl("button", {
                    id = "note_dly_clear",
                    text = "C",
                    tooltip = "Clear note delay\n(While holding shift: Clear both delay values)",
                    notifier = function()
                        controls.currentNoteDelay = 0
                        editor.changePropertiesOfSelectedNotes(nil, nil, controls.currentNoteDelay)
                        if input.modifier.keyShift then
                            controls.currentNoteEndDelay = 0
                            editor.changePropertiesOfSelectedNotes(nil, nil, nil, controls.currentNoteEndDelay)
                        end
                        session.refreshStates.refreshControls = true
                        session.refreshStates.refreshPianoRollNeeded = true
                    end,
                }, true),
                dialog.noteControl("valuebox", {
                    id = "note_end_dly",
                    tooltip = "Note delay for note off",
                    steps = { 1, 2 },
                    min = 0,
                    max = 255,
                    width = 54,
                    value = controls.currentNoteEndDelay,
                    tostring = function(number)
                        if number == 0 then
                            return "--"
                        end
                        return pattern.toRenoiseHex(number)
                    end,
                    tonumber = function(string)
                        if string == "--" then
                            return 0
                        end
                        return pattern.fromRenoiseHex(string)
                    end,
                    notifier = function(number)
                        controls.currentNoteEndDelay = number
                        if #selection.noteSelection > 0 and not session.refreshStates.refreshControls then
                            editor.changePropertiesOfSelectedNotes(nil, nil, nil, controls.currentNoteEndDelay)
                        end
                        --fix for bad keyevents of key handler, bug
                        dialog.restoreFocus()
                    end,
                }, true),
                dialog.noteControl("button", {
                    id = "note_end_dly_clear",
                    text = "C",
                    tooltip = "Clear note off delay",
                    notifier = function()
                        controls.currentNoteEndDelay = 0
                        editor.changePropertiesOfSelectedNotes(nil, nil, nil, controls.currentNoteEndDelay)
                        session.refreshStates.refreshControls = true
                        session.refreshStates.refreshPianoRollNeeded = true
                    end,
                }, true),
                dialog.noteControl("button", {
                    bitmap = "Icons/Instrument_Volume.bmp",
                    tooltip = "Histogram (Alt+H)",
                    width = 24,
                    notifier = function()
                        actions.executeToolAction("histogram", true)
                    end,
                }, true),
            },
            dialog.vb:row {
                margin = 3,
                spacing = 1,
                style = "panel",
                dialog.vb:text {
                    text = "Ghost Track",
                },
                dialog.noteControl("popup", {
                    id = "ghosttracks",
                    width = 70,
                    notifier = function(index)
                        if not grid.currentGhostTrack or grid.currentGhostTrack ~= index then
                            grid.currentGhostTrack = index
                            session.refreshStates.refreshControls = true
                            session.refreshStates.refreshPianoRollNeeded = true
                        end
                    end,
                }),
                dialog.vb:row {
                    spacing = -3,
                    dialog.noteControl("button", {
                        bitmap = "Icons/Browser_Rescan.bmp",
                        width = 24,
                        tooltip = "Switch to selected ghost track",
                        notifier = function()
                            grid.switchGhostTrack()
                        end
                    }),
                    dialog.noteControl("button", {
                        id = "ghosttrackmirror",
                        bitmap = "Icons/Clone.bmp",
                        width = 24,
                        tooltip = "Mirror notes of the current ghost track",
                        notifier = function()
                            preferences.mirroringGhostTrack.value = not preferences.mirroringGhostTrack.value
                            session.refreshStates.refreshPianoRollNeeded = true
                            session.refreshStates.refreshControls = true
                        end
                    }),
                },
            },
        }
    end
end
