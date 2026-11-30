return function(modules)
    local host = modules.host
    local mouse = modules.mouse
    local preferences = modules.settings.preferences
    local module = modules.preview
    local selection = modules.selection
    local session = modules.session
    local controls = modules.controls
    local grid = modules.grid
    local timeline = modules.timeline

    local phraseNotes = {}

    local phraseBypass
    local phraseBypassMilliseconds = 75

    local function restorePhraseBypass(discard, force)
        if not phraseBypass then return end
        local bypass = phraseBypass
        phraseBypass = nil
        if host.tool:has_timer(restorePhraseBypass) then
            host.tool:remove_timer(restorePhraseBypass)
        end
        local instrument = bypass.instrument
        if not discard and (force or (instrument.phrase_playback_mode == renoise.Instrument.PHRASES_OFF
            and instrument.phrase_program == 0)) then
            instrument.phrase_program = bypass.program
            instrument.phrase_playback_mode = bypass.mode
        end
    end

    local function finishPhraseBypass()
        restorePhraseBypass(false)
    end

    if host.tool and host.tool.app_release_document_observable then
        host.tool.app_release_document_observable:add_notifier(finishPhraseBypass)
    end
    if host.tool and host.tool.tool_will_unload_observable then
        host.tool.tool_will_unload_observable:add_notifier(finishPhraseBypass)
    end

    local function stopPhraseNote(note)
        local context = note.context
        if note.sample then
            if note.sample <= #context.instrument.samples then
                context.song:trigger_sample_note_off(context.instrumentIndex, note.sample, note.track, note.pitch)
            end
        else
            context.song:trigger_instrument_note_off(context.instrumentIndex, note.track, note.pitch)
        end
    end

    --note trigger vars
    local lastTriggerNote = {}
    local heldNotes = {}

    function module.stopPhraseNotePreviews()
        for _, note in pairs(phraseNotes) do stopPhraseNote(note) end
        phraseNotes = {}
    end

    function module.stopPreviewNotes(song)
        for _, note in pairs(heldNotes) do
            song:trigger_instrument_note_off(note.instrument, note.track, note.pitch)
        end
        for _, note in ipairs(lastTriggerNote) do
            song:trigger_instrument_note_off(note.instrument_index, note.track_index, note.note)
        end
        module.stopPhraseNotePreviews()
        restorePhraseBypass(false)
        heldNotes = {}
        lastTriggerNote = {}
    end

    local phrasePlayback

    function module.clearPhrasePlayback()
        restorePhraseBypass(true)
        phrasePlayback = nil
        phraseNotes = {}
    end

    local function previewTrack(song)
        if song.selected_track.type == renoise.Track.TRACK_TYPE_SEQUENCER then
            return song.selected_track_index
        end
        for index = 1, song.sequencer_track_count do
            if song.tracks[index].type == renoise.Track.TRACK_TYPE_SEQUENCER then return index end
        end
    end

    function module.stopPhrase()
        local playback = phrasePlayback
        if not playback then return end
        phrasePlayback = nil
        local context = playback.context
        context.song:trigger_instrument_note_off(context.instrumentIndex, playback.trackIndex, playback.pitch)
    end

    function module.playPhrase()
        local context = host.phraseContext
        if not context or not context.valid then return end
        module.stopPhrase()
        module.stopPhraseNotePreviews()
        restorePhraseBypass(false)
        local song, instrument = context.song, context.instrument
        local trackIndex = previewTrack(song)
        if not trackIndex or context.phraseIndex < 1 or context.phraseIndex > 126 then
            controls.showStatus("This phrase could not be previewed.")
            return
        end

        local program, playbackMode = instrument.phrase_program, instrument.phrase_playback_mode
        local pitch = context.phrase.base_note
        -- The API triggers instruments. Select the pinned phrase for this note-on only.
        local ok, err = pcall(function()
            instrument.phrase_playback_mode = renoise.Instrument.PHRASES_PLAY_SELECTIVE
            instrument.phrase_program = context.phraseIndex
            song:trigger_instrument_note_on(context.instrumentIndex, trackIndex, pitch, 1)
        end)
        instrument.phrase_program = program
        instrument.phrase_playback_mode = playbackMode
        if not ok then
            controls.showStatus("Phrase preview failed: " .. tostring(err))
            return
        end
        phrasePlayback = {context = context, trackIndex = trackIndex, pitch = pitch, startedAt = os.clock()}
    end

    function module.phrasePlaybackLine(now)
        local playback = phrasePlayback
        if not playback or playback.context.isScript then return end
        local context = playback.context
        local phrase = context.phrase
        local line = math.floor((now - playback.startedAt) * context.song.transport.bpm * phrase.lpb / 60) + 1
        if phrase.looping and line > phrase.loop_end then
            local length = phrase.loop_end - phrase.loop_start + 1
            return phrase.loop_start + (line - phrase.loop_start) % length
        end
        if line <= phrase.number_of_lines then return line end
    end

    function module.isPhrasePlaying()
        return module.phrasePlaybackLine(os.clock()) ~= nil
    end

    local function triggerPhraseNote(pitch, pressed, velocity, sample)
        local context = host.phraseContext
        local key = pitch .. ":" .. (sample or "current")
        if phraseNotes[key] then
            stopPhraseNote(phraseNotes[key])
            phraseNotes[key] = nil
        end
        if pressed == false then return end
        sample = sample or context.sample
        if context.phrase.instrument_column_visible and sample < 255 and context.instrument.samples[sample + 1] then
            sample = sample + 1
        else
            sample = nil
        end
        local song, instrument = context.song, context.instrument
        local track = previewTrack(song)
        if not track then return end
        local volume = math.min(velocity or module.currentNoteVelocityPreview, 127) / 127
        if sample then
            song:trigger_sample_note_on(context.instrumentIndex, sample, track, pitch, volume)
        else
            if phrasePlayback and phrasePlayback.pitch == pitch and phrasePlayback.trackIndex == track then
                module.stopPhrase()
            end
            local off = renoise.Instrument.PHRASES_OFF
            if phraseBypass and (phraseBypass.context ~= context or instrument.phrase_playback_mode ~= off
                or instrument.phrase_program ~= 0) then
                restorePhraseBypass(false)
            end
            local ok, err = pcall(function()
                if not phraseBypass and (instrument.phrase_playback_mode ~= off or instrument.phrase_program ~= 0) then
                    phraseBypass = {context = context, instrument = instrument, mode = instrument.phrase_playback_mode,
                        program = instrument.phrase_program}
                    instrument.phrase_playback_mode = off
                    instrument.phrase_program = 0
                end
                song:trigger_instrument_note_on(context.instrumentIndex, track, pitch, volume)
            end)
            if not ok then
                restorePhraseBypass(false, true)
                controls.showStatus("Note preview failed: " .. tostring(err))
                return
            end
            if phraseBypass then
                -- Keep Off in effect while Renoise processes the queued preview note.
                if host.tool:has_timer(restorePhraseBypass) then host.tool:remove_timer(restorePhraseBypass) end
                host.tool:add_timer(restorePhraseBypass, phraseBypassMilliseconds)
            end
        end
        phraseNotes[key] = {context = context, sample = sample, track = track, pitch = pitch,
            expires = pressed == nil and (os.clock() + preferences.triggerTime.value / 1000) or nil}
    end

    module.currentNoteVelocityPreview = 127

    --function to trigger a note on an instrument
    function module.triggerNoteOfCurrentInstrument(song, note_value, pressed, velocity, newOrChanged, instrument, special)
        if not host.canEditNotes(song) then return end
        local phraseMode = host.isPhraseMode()
        if pressed ~= false and (song.transport.playing or (phraseMode and not preferences.phraseNotePreview.value)) then
            return
        end
        --special trigger for selection
        if type(note_value) == "string" and note_value == "sel" then
            local triggered = {}
            for i = 1, #selection.noteSelection do
                local note = selection.noteSelection[i]
                local key = tostring(note.ins) .. ":" .. tostring(note.note)
                if not triggered[key] then
                    triggered[key] = true
                    module.triggerNoteOfCurrentInstrument(song, note.note, pressed, note.vel, true,
                        note.ins, "mousepreview")
                end
            end
            mouse.xypadpos.mousepreview = pressed
            if mouse.xypadpos.mousepreview then
                mouse.xypadpos.lastmousepreviewtime = os.clock()
            end
            return
        end
        --special handling of preview notes, on new notes or changed notes (transpose)
        if newOrChanged and (pressed == true or pressed == nil) then
            if not preferences.notePreview.value then
                return
            end
        end
        if phraseMode then
            triggerPhraseNote(note_value, pressed, velocity, instrument)
            return
        end
        --when no instrument is set, use the current selected one
        if instrument == nil then
            if controls.currentInstrument == nil then
                controls.currentInstrument = song.selected_instrument_index - 1
            end
            instrument = controls.currentInstrument
        end
        --valid instrument?
        if not song.instruments[instrument + 1] and instrument ~= 255 then
            return
        end
        --ghost note are not possible with the new api
        if instrument == 255 then
            if grid.patternInstrument ~= nil and grid.patternInstrument ~= 255 then
                instrument = grid.patternInstrument
            else
                instrument = song.selected_instrument_index - 1
            end
        end
        --disable record mode, when enabled
        song.transport.edit_mode = false
        if not velocity then
            velocity = module.currentNoteVelocityPreview
        elseif velocity > 127 then
            velocity = 127
        end
        local track = song.selected_track_index
        local heldKey = instrument .. ":" .. track .. ":" .. note_value
        if pressed == true then
            if not (type(special) == "string" and special == "mousepreview") then
                timeline.notesPlaying[note_value] = 1
                timeline.notesPlayingLine[note_value] = nil
            end
            heldNotes[heldKey] = {instrument = instrument + 1, track = track, pitch = note_value}
            song:trigger_instrument_note_on(instrument + 1, track, note_value, velocity / 127.0)
            session.refreshStates.refreshChordDetection = true
        elseif pressed == false then
            if not (type(special) == "string" and special == "mousepreview") then
                timeline.notesPlaying[note_value] = nil
                timeline.notesPlayingLine[note_value] = nil
            end
            if heldNotes[heldKey] then
                song:trigger_instrument_note_off(instrument + 1, track, note_value)
                heldNotes[heldKey] = nil
            end
            session.refreshStates.refreshChordDetection = true
        else
            local polyLimit = preferences.previewPolyphony.value
            --check if the current note already playing
            for i = 1, #lastTriggerNote do
                if lastTriggerNote[i] and lastTriggerNote[i].note == note_value then
                    return
                end
            end
            --reduce preview polyphony to just the count of selected notes
            if #selection.noteSelection > 0 and preferences.limitPreviewBySelectionSize.value then
                polyLimit = math.min(#selection.noteSelection, polyLimit)
            end
            --check if previewPolyphony limit was hit
            if #lastTriggerNote > (polyLimit - 1) then
                local newLastTriggerNote = {}
                --stop playing older notes
                table.sort(lastTriggerNote, function(a, b)
                    return a.time < b.time
                end)
                --just send note off's directly
                for i = 1, #lastTriggerNote do
                    if i <= math.max(1, #lastTriggerNote - preferences.previewPolyphony.value) then
                        song:trigger_instrument_note_off(lastTriggerNote[i].instrument_index,
                            lastTriggerNote[i].track_index, lastTriggerNote[i].note)
                    else
                        table.insert(newLastTriggerNote, lastTriggerNote[i])
                    end
                end
                lastTriggerNote = newLastTriggerNote
            end
            local noteEvent = {
                time = os.clock(),
                instrument_index = instrument + 1,
                track_index = song.selected_track_index,
                note = note_value,
                volume = velocity / 127.0
            }
            song:trigger_instrument_note_on(noteEvent.instrument_index, noteEvent.track_index, noteEvent.note,
                noteEvent.volume)
            table.insert(lastTriggerNote, noteEvent)
        end
    end

    --stop if note is playing, only when song is playing and instrument is a plugin
    function module.stopInstrumentNoteIfPlaying(song, note_data)
        if host.isPhraseMode() then return end
        if song.transport.playing and
            song.transport.edit_pos.sequence == song.transport.playback_pos.sequence and
            note_data.line <= song.transport.playback_pos.line and
            note_data.line + note_data.len > song.transport.playback_pos.line
        then
            local instrument = note_data.ins
            if instrument == 255 then
                if grid.patternInstrument ~= nil and grid.patternInstrument ~= 255 then
                    instrument = grid.patternInstrument
                else
                    instrument = song.selected_instrument_index - 1
                end
            end
            local plugin = song.instruments[instrument + 1].plugin_properties
            if plugin and plugin.plugin_device then
                --send note on with velocity 0 for a note_off event
                song:trigger_instrument_note_on(
                    instrument + 1,
                    song.selected_track_index,
                    note_data.note,
                    0)
            end
        end
    end

    --start playing from specific line in pattern
    function module.playPatternFromLine(song, line)
        if host.isPhraseMode() then return end
        if line == nil then
            if song.transport.edit_pos.sequence == song.transport.loop_start.sequence
                and song.transport.loop_start.line < song.selected_pattern.number_of_lines + 1 then
                line = song.transport.loop_start.line
            else
                line = 1
            end
        end
        if line <= song.selected_pattern.number_of_lines then
            --stop all preview notes to prevent new notes not being played
            if #lastTriggerNote > 0 then
                for i = 1, #lastTriggerNote do
                    song:trigger_instrument_note_off(lastTriggerNote[i].instrument_index, lastTriggerNote[i].track_index,
                        lastTriggerNote[i].note)
                end
                table.clear(lastTriggerNote)
            end
            song.transport:start_at(line)
        end
    end

    function module.expirePreviewNotes(song, now)
        for key, note in pairs(phraseNotes) do
            if note.expires and note.expires <= now then
                stopPhraseNote(note)
                phraseNotes[key] = nil
            end
        end
        if #lastTriggerNote > 0 then
            local newLastTriggerNote = {}
            for i = 1, #lastTriggerNote do
                if lastTriggerNote[i].time < now - (preferences.triggerTime.value / 1000) then
                    song:trigger_instrument_note_off(lastTriggerNote[i].instrument_index, lastTriggerNote[i].track_index,
                        lastTriggerNote[i].note)
                else
                    table.insert(newLastTriggerNote, lastTriggerNote[i])
                end
            end
            lastTriggerNote = newLastTriggerNote
        end
    end
end
