return function(modules)
    local host = modules.host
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

    local function stopVoice(voice)
        session.refreshStates.refreshChordDetection = true
        if voice.sample then
            if voice.sample <= #voice.context.instrument.samples then
                voice.song:trigger_sample_note_off(voice.instrument, voice.sample, voice.track, voice.pitch)
            end
        else
            voice.song:trigger_instrument_note_off(voice.instrument, voice.track, voice.pitch)
        end
    end

    --note trigger vars
    local lastTriggerNote = {}
    local heldNotes = {}
    local visiblePitches = {}

    local function clearVisiblePitch(pitch)
        visiblePitches[pitch] = nil
        timeline.notesPlaying[pitch] = nil
        timeline.notesPlayingLine[pitch] = nil
        session.refreshStates.refreshChordDetection = true
    end

    local function retainNote(notes, key, note, visible)
        local voice = note.voice
        note.holders = note.holders + 1
        if visible then
            visiblePitches[voice.pitch] = (visiblePitches[voice.pitch] or 0) + 1
            timeline.notesPlaying[voice.pitch] = 1
            timeline.notesPlayingLine[voice.pitch] = nil
        end
        local released = false
        return function()
            if released or notes[key] ~= note then return end
            released = true
            note.holders = note.holders - 1
            if visible then
                local remaining = visiblePitches[voice.pitch] - 1
                if remaining == 0 then
                    clearVisiblePitch(voice.pitch)
                else
                    visiblePitches[voice.pitch] = remaining
                end
            end
            if note.holders == 0 then
                notes[key] = nil
                stopVoice(voice)
            end
        end
    end

    local function clearNotes(notes, stop)
        for key, note in pairs(notes) do
            notes[key] = nil
            if stop then stopVoice(note.voice) end
        end
    end

    function module.stopPhraseNotePreviews()
        clearNotes(phraseNotes, true)
    end

    function module.appendPhrasePreviewPitches(pitches)
        local seen = {}
        for _, note in pairs(phraseNotes) do
            local pitch = note.voice.pitch
            if not seen[pitch] then
                pitches[#pitches + 1] = pitch
                seen[pitch] = true
            end
        end
    end

    function module.stopPreviewNotes()
        clearNotes(heldNotes, true)
        for pitch in pairs(visiblePitches) do clearVisiblePitch(pitch) end
        for _, note in ipairs(lastTriggerNote) do
            stopVoice(note.voice)
        end
        module.stopPhraseNotePreviews()
        restorePhraseBypass(false)
        lastTriggerNote = {}
    end

    local phrasePlayback

    function module.clearPhrasePlayback()
        restorePhraseBypass(true)
        phrasePlayback = nil
        clearNotes(phraseNotes)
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
        session.refreshStates.refreshControls = true
        local context = playback.context
        context.song:trigger_instrument_note_off(context.instrumentIndex, playback.trackIndex, playback.pitch)
    end

    function module.playPhrase()
        local context = host.phraseContext
        if not context or not context.valid then return end
        module.stopPhrase()
        modules.mouse.cancelPianoKeys()
        modules.mouse.cancelGridPreview()
        modules.input.clearHeldNotes()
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
        phrasePlayback = {context = context, trackIndex = trackIndex, pitch = pitch}
        session.refreshStates.refreshControls = true
    end

    local function phraseSample(context, instrument)
        local sampleIndex = instrument or context.sample
        if context.phrase.instrument_column_visible and sampleIndex < 255
            and context.instrument.samples[sampleIndex + 1] then
            return sampleIndex + 1
        end
    end

    function module.resolveVoice(song, pitch, instrument)
        local context = host.isPhraseMode() and host.phraseContext
        local track, sample
        if context then
            song = context.song
            track = previewTrack(song)
            if not track then return end
            sample = phraseSample(context, instrument)
            instrument = context.instrumentIndex
        else
            track = song.selected_track_index
            if instrument == nil then
                if controls.currentInstrument == nil then
                    controls.currentInstrument = song.selected_instrument_index - 1
                end
                instrument = controls.currentInstrument
            elseif instrument == 255 then
                local fallback = grid.patternInstrument
                instrument = fallback and fallback ~= 255 and fallback or song.selected_instrument_index - 1
            end
            instrument = instrument + 1
            if not song.instruments[instrument] then return end
        end
        return {key = track .. ":" .. instrument .. ":" .. (sample or 0) .. ":" .. pitch,
            song = song, track = track, instrument = instrument, sample = sample, pitch = pitch, context = context or nil}
    end

    local function startVoice(voice, velocity)
        local song, track, pitch = voice.song, voice.track, voice.pitch
        local context = voice.context
        local volume = math.min(velocity or module.currentNoteVelocityPreview, 127) / 127
        if voice.sample then
            song:trigger_sample_note_on(voice.instrument, voice.sample, track, pitch, volume)
        elseif context then
            local instrument = context.instrument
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
                song:trigger_instrument_note_on(voice.instrument, track, pitch, volume)
            end)
            if not ok then
                restorePhraseBypass(false, true)
                controls.showStatus("Note preview failed: " .. tostring(err))
                return false
            end
            if phraseBypass then
                -- Keep Off in effect while Renoise processes the queued preview note.
                if host.tool:has_timer(restorePhraseBypass) then host.tool:remove_timer(restorePhraseBypass) end
                host.tool:add_timer(restorePhraseBypass, phraseBypassMilliseconds)
            end
        else
            song.transport.edit_mode = false
            song:trigger_instrument_note_on(voice.instrument, track, pitch, volume)
        end
        if context then session.refreshStates.refreshChordDetection = true end
        return true
    end

    module.currentNoteVelocityPreview = 127

    local function editPreviewEnabled(song)
        return preferences.notePreview.value
            and (not song.transport.playing or not preferences.noNotePreviewDuringSongPlayback.value)
    end

    local function phrasePreviewEnabled(context, sample)
        if phrasePlayback or not preferences.phraseNotePreview.value then return false end
        if not context.song.transport.playing or sample then return true end
        -- During song playback an instrument preview cannot borrow the phrase program.
        return not phraseBypass and context.instrument.phrase_playback_mode == renoise.Instrument.PHRASES_OFF
            and context.instrument.phrase_program == 0
    end

    function module.canPreviewEditNotes(song)
        if not host.canEditNotes(song) or not editPreviewEnabled(song) then return false end
        local context = host.phraseContext
        return not context or phrasePreviewEnabled(context, phraseSample(context))
    end

    local function voiceCanStart(voice, editPreview)
        return host.canEditNotes(voice.song)
            and (not editPreview or editPreviewEnabled(voice.song))
            and (not voice.context or phrasePreviewEnabled(voice.context, voice.sample))
    end

    function module.holdVoice(voice, velocity, editPreview)
        if not voice or not voiceCanStart(voice, editPreview) then return end
        local notes = voice.context and phraseNotes or heldNotes
        local key = voice.key
        local note = notes[key]
        if note and note.expires then
            notes[key] = nil
            stopVoice(note.voice)
            note = nil
        end
        if not note then
            if not voice.context then
                for i = #lastTriggerNote, 1, -1 do
                    local timed = lastTriggerNote[i]
                    if timed.voice.key == key then
                        table.remove(lastTriggerNote, i)
                        stopVoice(timed.voice)
                    end
                end
            end
            if not startVoice(voice, velocity) then return end
            note = {voice = voice, holders = 0}
            notes[key] = note
        end
        local release = retainNote(notes, key, note, not voice.context and not editPreview)
        session.refreshStates.refreshChordDetection = true
        return release, note
    end

    function module.holdPianoKey(song, pitch, velocity)
        return module.holdVoice(module.resolveVoice(song, pitch), velocity)
    end

    function module.triggerNoteOfCurrentInstrument(song, pitch, pressed, velocity, newOrChanged, instrument)
        local voice = module.resolveVoice(song, pitch, instrument)
        if not voice then return end
        local notes = voice.context and phraseNotes or heldNotes
        local note = notes[voice.key]
        if pressed ~= nil then
            if pressed and not voiceCanStart(voice, newOrChanged) then return end
            if note and note.releaseDirect then note.releaseDirect() end
            if not pressed then return end
            local release, held = module.holdVoice(voice, velocity, newOrChanged)
            if not release then return end
            local function releaseDirect()
                if held.releaseDirect == releaseDirect then held.releaseDirect = nil end
                release()
            end
            held.releaseDirect = releaseDirect
            return releaseDirect
        end
        if not voiceCanStart(voice, newOrChanged) then return end

        if voice.context then
            if note then
                if not note.expires then return end
                notes[voice.key] = nil
                stopVoice(note.voice)
            end
            if startVoice(voice, velocity) then
                notes[voice.key] = {voice = voice, expires = os.clock() + preferences.triggerTime.value / 1000}
            end
            return
        end

        if note then return end
        for _, timed in ipairs(lastTriggerNote) do
            if timed.voice.key == voice.key then return end
        end
        local polyLimit = preferences.previewPolyphony.value
        if #selection.noteSelection > 0 and preferences.limitPreviewBySelectionSize.value then
            polyLimit = math.min(#selection.noteSelection, polyLimit)
        end
        if #lastTriggerNote >= polyLimit then
            table.sort(lastTriggerNote, function(a, b) return a.time < b.time end)
            for _ = 1, math.max(1, #lastTriggerNote - preferences.previewPolyphony.value) do
                stopVoice(table.remove(lastTriggerNote, 1).voice)
            end
        end
        if startVoice(voice, velocity) then
            lastTriggerNote[#lastTriggerNote + 1] = {voice = voice, time = os.clock()}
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
                for _, note in ipairs(lastTriggerNote) do stopVoice(note.voice) end
                table.clear(lastTriggerNote)
            end
            song.transport:start_at(line)
        end
    end

    function module.expirePreviewNotes(song, now)
        for key, note in pairs(phraseNotes) do
            if note.expires and note.expires <= now then
                stopVoice(note.voice)
                phraseNotes[key] = nil
            end
        end
        if #lastTriggerNote > 0 then
            local newLastTriggerNote = {}
            for i = 1, #lastTriggerNote do
                if lastTriggerNote[i].time < now - (preferences.triggerTime.value / 1000) then
                    stopVoice(lastTriggerNote[i].voice)
                else
                    table.insert(newLastTriggerNote, lastTriggerNote[i])
                end
            end
            lastTriggerNote = newLastTriggerNote
        end
    end
end
