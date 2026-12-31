return function(modules)
    local geometry = modules.geometry
    local host = modules.host
    local input = modules.input
    local mouse = modules.mouse
    local pattern = modules.pattern
    local preferences = modules.settings.preferences
    local preview = modules.preview
    local session = modules.session
    local colors = modules.colors
    local module = modules.controls
    local dialog = modules.dialog
    local grid = modules.grid
    local timeline = modules.timeline

    module.currentNoteLength = 2
    local displayedLengthLPB
    local displayedLengthMode
    local refreshingLengthFields = false
    local barLabel = "Bar"
    local noteLengthPresets = {barLabel, "1/2", "1/4", "1/8", "1/8T", "1/16", "1/16T", "1/32", "1/32T", "1/64"}

    local function lengthLPB()
        local target = host.noteTarget()
        return target and target.lpb
    end

    local function isPowerOfTwo(value)
        if value < 1 or value % 1 ~= 0 then return false end
        while value % 2 == 0 do value = value / 2 end
        return value == 1
    end

    function module.formatMusicalLength(lines, lpb)
        local wholeNote = 4 * lpb
        if lines == wholeNote then return barLabel end
        local divisor, remainder = wholeNote, lines
        while remainder ~= 0 do
            divisor, remainder = remainder, divisor % remainder
        end
        local numerator, denominator = lines / divisor, wholeNote / divisor
        if numerator == 3 and isPowerOfTwo(denominator / 2) then
            return string.format("1/%dD", denominator / 2)
        end
        local tripletBase = 2 * denominator / (3 * numerator)
        if denominator % 3 == 0 and isPowerOfTwo(tripletBase) then
            return string.format("1/%dT", tripletBase)
        end
        return string.format("%d/%d", numerator, denominator)
    end

    function module.formatNoteLength(lines)
        if preferences.noteLengthDisplay.value == 1 then return tostring(lines) end
        local lpb = lengthLPB()
        return lpb and module.formatMusicalLength(lines, lpb) or tostring(lines)
    end

    local function parseNoteLength(text, lpb)
        local lines = tonumber(text)
        if lpb then
            local unit = text:match("^%s*(%a+)%s*$")
            unit = unit and unit:lower()
            local numerator, denominator, suffix = text:match("^%s*(%d+)%s*/%s*(%d+)([.DdTt]?)%s*$")
            if unit == "bar" then
                lines = 4 * lpb
            elseif unit == "beat" then
                lines = lpb
            elseif denominator and tonumber(denominator) > 0 then
                lines = tonumber(numerator) * (4 * lpb) / tonumber(denominator)
                if suffix ~= "" then
                    if tonumber(numerator) ~= 1 or not isPowerOfTwo(tonumber(denominator)) then return end
                    if suffix:lower() == "t" then
                        lines = lines * 2 / 3
                    else
                        lines = lines * 3 / 2
                    end
                end
            end
        end
        if lines and lines >= 1 and lines <= 512 and lines % 1 == 0 then return lines end
    end

    function module.parseNoteLength(text)
        return parseNoteLength(text, lengthLPB())
    end

    function module.noteLengthField(vb, properties, getWindow, createField)
        local width = properties.width
        properties.width = width and "100%"
        properties.min, properties.max, properties.steps = 1, 512, {1, 2}
        properties.tonumber = module.parseNoteLength
        properties.tostring = module.formatNoteLength
        local field = (createField or vb.valuebox)(vb, properties)

        local function editableTarget()
            if field.active ~= false and field.visible ~= false and host.canEditNotes() then
                return host.noteTarget()
            end
        end

        return vb:row {
            width = width,
            mouse_events = {"down", "up"},
            mouse_handler = function(event)
                if event.button ~= "right" then return event end
                local window = getWindow()
                local target = window and window.visible and editableTarget()
                if not target then return event end
                -- Consume the press so Renoise doesn't step the value. Open on release so it doesn't dismiss the menu.
                if event.type ~= "up" then return end

                local entries = {}
                for _, name in ipairs(noteLengthPresets) do
                    local lines = parseNoteLength(name, target.lpb)
                    if lines and lines <= target.numberOfLines then
                        entries[#entries + 1] = {
                            name = name,
                            selected = field.value == lines,
                            invoke = function()
                                local current = window.visible and editableTarget()
                                if current and current.lpb == target.lpb and lines <= current.numberOfLines then
                                    field.value = lines
                                end
                            end,
                        }
                    end
                end
                if #entries == 0 then return event end
                host.app:show_menu(window, entries)
            end,
            field,
        }
    end

    function module.setNoteLengthFromField(lines)
        if refreshingLengthFields then return end
        if #modules.selection.noteSelection > 0 and module.currentNoteLength ~= lines then
            modules.editor.changeSizeSelectedNotes(lines)
            session.refreshStates.refreshPianoRollNeeded = true
        end
        module.currentNoteLength = lines
        session.refreshStates.refreshControls = true
        dialog.restoreFocus()
    end

    module.currentNoteVelocity = 255

    module.currentNotePan = 255

    module.currentNoteDelay = 0

    module.currentNoteEndDelay = 0

    module.currentNoteEndVelocity = 255

    --show some text in Renoise status bar
    function module.showStatus(status)
        host.app:show_status("Simple Pianoroll: " .. status)
    end

    --check mode
    function module.checkMode(mode)
        if mode == "preview" then
            if input.audioPreviewMode then
                return true
            end
        end
        if mode == "pen" then
            if (input.penMode and not input.modifier.keyControl) or
                (not input.modifier.keyControl and not input.modifier.keyShift and input.modifier.keyAlt and not input.penMode)
            then
                return true
            end
        end
        return false
    end

    local function refreshNoteParameters(columns)
        local length = dialog.vbw.note_len
        local lpb = lengthLPB()
        local lengthMode = preferences.noteLengthDisplay.value
        if lpb ~= displayedLengthLPB or lengthMode ~= displayedLengthMode then
            displayedLengthLPB = lpb
            displayedLengthMode = lengthMode
            -- A ValueBox can keep its formatted text when assigned the same number.
            -- Force it to format again while suppressing the note edit notifier.
            refreshingLengthFields = true
            if length.value == module.currentNoteLength then
                length.value = length.value == 1 and 2 or 1
            end
            local arp = dialog.vbw.arp_notelen
            if arp then
                local value = arp.value
                arp.value = value == 1 and 2 or 1
                arp.value = value
            end
        end
        length.value = module.currentNoteLength
        refreshingLengthFields = false

        if columns.volume_column_visible then
            -- velocity column visible
            dialog.vbw.notecolumn_vel.color = colors.colorVelocity
            dialog.vbw.note_vel.active = true
            dialog.vbw.note_vel_clear.active = true
            if module.currentNoteVelocity == 255 then
                dialog.vbw.note_vel.value = -1
            else
                dialog.vbw.note_vel.value = module.currentNoteVelocity
            end
            if module.currentNoteVelocity > 0 and module.currentNoteVelocity < 128 then
                preview.currentNoteVelocityPreview = module.currentNoteVelocity
                if not host.isPhraseMode() and preferences.setComputerKeyboardVelocity.value then
                    host.song.transport.keyboard_velocity_enabled = true
                    host.song.transport.keyboard_velocity = preview.currentNoteVelocityPreview
                end
            else
                preview.currentNoteVelocityPreview = 127
                if not host.isPhraseMode() and preferences.setComputerKeyboardVelocity.value then
                    host.song.transport.keyboard_velocity_enabled = false
                end
            end
            if module.currentNoteEndVelocity == 255 then
                dialog.vbw.note_end_vel.value = -1
            else
                dialog.vbw.note_end_vel.value = module.currentNoteEndVelocity
            end
            dialog.vbw.note_end_vel.active = true
            dialog.vbw.note_end_vel_clear.active = true
        else
            -- velocity column not visible
            dialog.vbw.notecolumn_vel.color = colors.colorDefault
            preview.currentNoteVelocityPreview = 127
            dialog.vbw.note_vel.value = -1
            dialog.vbw.note_end_vel.value = -1
            dialog.vbw.note_vel.active = false
            dialog.vbw.note_end_vel.active = false
            dialog.vbw.note_vel_clear.active = false
            dialog.vbw.note_end_vel_clear.active = false
        end

        if columns.panning_column_visible then
            dialog.vbw.notecolumn_pan.color = colors.colorPan
            if module.currentNotePan == 255 then
                dialog.vbw.note_pan.value = -1
            else
                dialog.vbw.note_pan.value = module.currentNotePan
            end
            dialog.vbw.note_pan.active = true
            dialog.vbw.note_pan_clear.active = true
        else
            dialog.vbw.notecolumn_pan.color = colors.colorDefault
            dialog.vbw.note_pan.value = -1
            dialog.vbw.note_pan.active = false
            dialog.vbw.note_pan_clear.active = false
        end

        if columns.delay_column_visible then
            dialog.vbw.notecolumn_delay.color = colors.colorDelay
            dialog.vbw.note_dly.value = module.currentNoteDelay
            dialog.vbw.note_dly.active = true
            dialog.vbw.note_dly_clear.active = true
            dialog.vbw.note_end_dly.value = module.currentNoteEndDelay
            dialog.vbw.note_end_dly.active = true
            dialog.vbw.note_end_dly_clear.active = true
        else
            dialog.vbw.notecolumn_delay.color = colors.colorDefault
            dialog.vbw.note_dly.value = 0
            dialog.vbw.note_dly.active = false
            dialog.vbw.note_dly_clear.active = false
            dialog.vbw.note_end_dly.value = 0
            dialog.vbw.note_end_dly.active = false
            dialog.vbw.note_end_dly_clear.active = false
        end
    end

    function module.phrasePluginEditor()
        local context = host.phraseContext
        if not context or not context.valid then return end
        local device = context.instrument.plugin_properties.plugin_device
        if device and device.external_editor_available then return device end
    end

    --refresh all controls
    function module.refreshNoteControls()
        local sequencerDialog = modules.sequencerDialog
        if sequencerDialog and sequencerDialog.refreshTarget then sequencerDialog.refreshTarget() end
        local track = host.song.selected_track

        local canEditNotes = host.canEditNotes()
        dialog.setNoteControlsEnabled(canEditNotes)
        local penButton = dialog.vbw.mode_pen
        local penBitmap = input.penBitmaps[input.penSubmode]
        if penButton.bitmap ~= penBitmap then penButton.bitmap = penBitmap end
        dialog.vbw.toolpanelbtn.color = dialog.vbw.toolpanel.visible and colors.colorStepOn or colors.colorDefault
        local context = host.phraseContext
        dialog.vbw.trackcolor.active = context ~= nil or canEditNotes
        dialog.vbw.instrument_editor.active = not context and canEditNotes or module.phrasePluginEditor() ~= nil
        if context then
            local views = dialog.vbw
            if context.valid then
                context.phraseName = context.phrase.name
                context.instrumentName = context.instrument.name
            end
            views.trackcolor.text = context.phraseName
            views.trackcolor.width = geometry.pianoKeyWidth + dialog.noteSlider.width
            views.trackcolor.tooltip = context.phraseName
            views.ins.active = false
            local sampleColumnVisible = canEditNotes and context.phrase.instrument_column_visible
            views.tool_panel_paste_current.text = "Paste with Cur. Sample"
            views.tool_panel_paste_current.tooltip = "Paste notes with the current phrase sample"
            views.tool_panel_paste_current.active = sampleColumnVisible
            if sampleColumnVisible then
                local suffix = " - " .. context.instrumentName
                local items = {"None [--]" .. suffix}
                for index, sample in ipairs(context.instrument.samples) do
                    local name = sample.name ~= "" and sample.name or "Sample " .. index
                    items[#items + 1] = name .. " [" .. pattern.toRenoiseHex(index - 1) .. "]" .. suffix
                end
                if context.sample ~= 255 and context.sample >= #context.instrument.samples then
                    context.sample = 255
                end
                views.ins.items = items
                views.ins.value = context.sample == 255 and 1 or context.sample + 2
                views.ins.tooltip = items[views.ins.value]
                views.ins.active = true
            else
                views.ins.items = {context.instrumentName}
                views.ins.value = 1
                views.ins.tooltip = context.instrumentName
                if canEditNotes then
                    views.ins.tooltip = views.ins.tooltip .. "\nEnable the sample column in Renoise's Phrase Editor"
                end
            end
            local showChordDetection = canEditNotes and preferences.chordDetection.value
            if showChordDetection and not views.chorddetection.visible then
                session.refreshStates.refreshChordDetection = true
            end
            views.chorddetection.visible = showChordDetection
            dialog.vbw.mode_pen.color = input.penMode and colors.colorStepOn or colors.colorDefault
            dialog.vbw.mode_select.color = (input.penMode or input.audioPreviewMode) and colors.colorDefault or colors.colorStepOn
            dialog.vbw.mode_audiopreview.color = input.audioPreviewMode and colors.colorStepOn or colors.colorDefault
            if canEditNotes then
                local previewActive = preview.canPreviewEditNotes(host.song)
                views.notepreview.color = previewActive and colors.colorStepOn or colors.colorDefault
                refreshNoteParameters(context.phrase)
                mouse.updateCursor()
            end
            session.refreshStates.refreshControls = false
            return
        end
        local label = track.name
        if not canEditNotes then
            dialog.vbw.trackcolor.text = label
            dialog.vbw.trackcolor.width = geometry.pianoKeyWidth + dialog.noteSlider.width
            dialog.vbw.trackcolor.color = track.color
            dialog.vbw.trackcolor.tooltip = label
            dialog.vbw.chorddetection.visible = false
            dialog.vbw.playbutton.color = host.song.transport.playing and colors.colorStepOn or colors.colorDefault
            dialog.vbw.loopbutton.color = (host.song.transport.loop_pattern or timeline.loopingrange) and colors.colorStepOn or colors.colorDefault
            session.refreshStates.refreshControls = false
            return
        end

        dialog.vbw.tool_panel_paste_current.text = "Paste with Cur. Inst."
        dialog.vbw.tool_panel_paste_current.tooltip = "Paste notes from piano roll clipboard with current instrument ..."
        dialog.vbw.tool_panel_paste_current.active = true
        refreshNoteParameters(track)

        local ghostTracks = {}
        for i = 1, host.song.sequencer_track_count do
            if i == host.song.selected_track_index then
                ghostTracks[i] = "---"
            else
                if host.song:track(i).type == renoise.Track.TRACK_TYPE_GROUP then
                    ghostTracks[i] = "Group: " .. host.song:track(i).name
                else
                    ghostTracks[i] = host.song:track(i).name
                end
            end
        end
        dialog.vbw.ghosttracks.items = ghostTracks
        if not grid.currentGhostTrack or grid.currentGhostTrack > host.song.sequencer_track_count then
            grid.currentGhostTrack = host.song.selected_track_index
            dialog.vbw.ghosttracks.value = grid.currentGhostTrack
        end

        local instruments = {}
        dialog.vbw.ins.active = false
        table.insert(instruments, "- Ghost note - [FF]")
        for i = 1, #host.song.instruments do
            if string.len(host.song.instruments[i].name) > 0 then
                table.insert(instruments, host.song.instruments[i].name .. " [" .. pattern.toRenoiseHex(i - 1) .. "]")
            else
                table.insert(instruments, "-- [" .. pattern.toRenoiseHex(i - 1) .. "]")
            end
        end
        dialog.vbw.ins.items = instruments
        dialog.vbw.ins.tooltip = "Instrument"
        if module.currentInstrument ~= nil then
            if module.currentInstrument == 255 then
                dialog.vbw.ins.value = 1
            elseif module.currentInstrument + 2 > #instruments then
                dialog.vbw.ins.value = host.song.selected_instrument_index + 1
            else
                dialog.vbw.ins.value = module.currentInstrument + 2
            end
        end
        dialog.vbw.ins.active = true

        if module.checkMode("pen") then
            dialog.vbw.mode_pen.color = colors.colorStepOn
            dialog.vbw.mode_select.color = colors.colorDefault
            dialog.vbw.mode_audiopreview.color = colors.colorDefault
        elseif module.checkMode("preview") then
            dialog.vbw.mode_pen.color = colors.colorDefault
            dialog.vbw.mode_select.color = colors.colorDefault
            dialog.vbw.mode_audiopreview.color = colors.colorStepOn
        else
            dialog.vbw.mode_pen.color = colors.colorDefault
            dialog.vbw.mode_select.color = colors.colorStepOn
            dialog.vbw.mode_audiopreview.color = colors.colorDefault
        end

        if timeline.loopingrange then
            dialog.vbw.loopbutton.color = colors.colorStepOn
        else
            dialog.vbw.loopbutton.color = colors.colorDefault
        end
        if host.song.transport.playing then
            dialog.vbw.playbutton.color = colors.colorStepOn
        else
            dialog.vbw.playbutton.color = colors.colorDefault
        end

        --set color indicator to current track color and name
        dialog.vbw.trackcolor.visible = false
        dialog.vbw.trackcolor.color = track.color
        dialog.vbw.trackcolor.tooltip = label .. "\n(Switch to ghost track)"
        dialog.vbw.trackcolor.text = label
        dialog.vbw.trackcolor.width = geometry.pianoKeyWidth + dialog.noteSlider.width
        --set hint, when column is muted
        for c = 1, host.song.selected_track.visible_note_columns do
            if host.song.selected_track:column_is_muted(c) then
                dialog.vbw.trackcolor.tooltip = dialog.vbw.trackcolor.tooltip .. "\nSome note columns are muted."
                dialog.vbw.trackcolor.text = "*" .. label
                dialog.vbw.trackcolor.width = geometry.pianoKeyWidth + dialog.noteSlider.width
                break
            end
        end
        dialog.vbw.trackcolor.visible = true
        --
        if preview.canPreviewEditNotes(host.song) then
            dialog.vbw.notepreview.color = colors.colorStepOn
        else
            dialog.vbw.notepreview.color = colors.colorDefault
        end
        --
        if track.solo_state then
            dialog.vbw.solo.color = colors.colorStepOn
        else
            dialog.vbw.solo.color = colors.colorDefault
        end
        if track.mute_state == 3 or track.mute_state == 2 then
            dialog.vbw.mute.color = colors.colorStepOn
        else
            dialog.vbw.mute.color = colors.colorDefault
        end
        dialog.vbw.chorddetection.visible = preferences.chordDetection.value
        --on current track, mirror mode = chord ghost track
        if preferences.mirroringGhostTrack.value then
            dialog.vbw.ghosttrackmirror.color = colors.colorStepOn
        else
            dialog.vbw.ghosttrackmirror.color = colors.colorDefault
        end
        mouse.updateCursor()
        session.refreshStates.refreshControls = false
    end

    --return true if delay column is enabled, check for auto enable
    function module.isDelayColumnActive(song, showHint)
        local columns = host.noteTarget(song).columns
        --auto enable delay column
        if not columns.delay_column_visible then
            if preferences.autoEnableDelayWhenNeeded.value then
                columns.delay_column_visible = true
                return true
            else
                --no microstep movement without delay column
                if showHint then
                    module.showStatus("Please enable delay column for micro steps actions.")
                end
                return false
            end
        end
        return true
    end
end
