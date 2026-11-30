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

    --refresh all controls
    function module.refreshNoteControls()
        local track = host.song.selected_track

        local canEditNotes = host.canEditNotes()
        dialog.setNoteControlsEnabled(canEditNotes)
        if not canEditNotes then
            dialog.vbw.trackcolor.text = track.name
            dialog.vbw.trackcolor.color = track.color
            dialog.vbw.trackcolor.tooltip = track.name
            dialog.vbw.chorddetection.visible = false
            dialog.vbw.playbutton.color = host.song.transport.playing and colors.colorStepOn or colors.colorDefault
            dialog.vbw.loopbutton.color = (host.song.transport.loop_pattern or timeline.loopingrange) and colors.colorStepOn or colors.colorDefault
            session.refreshStates.refreshControls = false
            return
        end

        dialog.vbw.note_len.value = module.currentNoteLength

        if host.song.selected_track.volume_column_visible then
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
                if preferences.setComputerKeyboardVelocity.value then
                    host.song.transport.keyboard_velocity_enabled = true
                    host.song.transport.keyboard_velocity = preview.currentNoteVelocityPreview
                end
            else
                preview.currentNoteVelocityPreview = 127
                if preferences.setComputerKeyboardVelocity.value then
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

        if host.song.selected_track.panning_column_visible then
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

        if host.song.selected_track.delay_column_visible then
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

        if dialog.vbw.toolpanel.visible then
            dialog.vbw.toolpanelbtn.color = colors.colorStepOn
        else
            dialog.vbw.toolpanelbtn.color = colors.colorDefault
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
        dialog.vbw.trackcolor.tooltip = track.name .. "\n(Switch to ghost track)"
        dialog.vbw.trackcolor.text = track.name
        dialog.vbw.trackcolor.width = geometry.pianoKeyWidth + dialog.noteSlider.width
        --set hint, when column is muted
        for c = 1, host.song.selected_track.visible_note_columns do
            if host.song.selected_track:column_is_muted(c) then
                dialog.vbw.trackcolor.tooltip = dialog.vbw.trackcolor.tooltip .. "\nSome note columns are muted."
                dialog.vbw.trackcolor.text = "*" .. track.name
                dialog.vbw.trackcolor.width = geometry.pianoKeyWidth + dialog.noteSlider.width
                break
            end
        end
        dialog.vbw.trackcolor.visible = true
        --
        if preferences.notePreview.value then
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
        --auto enable delay column
        if not song.selected_track.delay_column_visible then
            if preferences.autoEnableDelayWhenNeeded.value then
                song.selected_track.delay_column_visible = true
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
