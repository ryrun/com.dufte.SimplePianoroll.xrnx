return function(modules)
    local module = modules.sequencer
    local host = modules.host
    local pattern = modules.pattern
    local scale = modules.scale
    local controls = modules.controls
    local editor = modules.editor
    local selection = modules.selection
    local session = modules.session
    local preferences = modules.settings.preferences
    local slideOverlap = 0x20

    function module.randomizeSteps(steps, options)
        local changed = false
        local function setValue(step, field, value)
            if step[field] == value then return end
            step[field] = value
            changed = true
        end
        if options.kind then
            local holding = false
            for _, step in ipairs(steps) do
                if not step.locked then
                    local roll = math.random()
                    if roll < 0.70 then
                        setValue(step, "kind", "note")
                    elseif roll < 0.85 and holding then
                        setValue(step, "kind", "tie")
                    else
                        setValue(step, "kind", "rest")
                    end
                end
                holding = step.kind == "note" or (step.kind == "tie" and holding)
            end
        end
        for _, step in ipairs(steps) do
            if options.pitch and not step.locked then setValue(step, "pitch", math.random()) end
            if options.accent and step.kind == "note" and not step.locked then
                setValue(step, "accent", math.random() < 0.25)
            end
            if options.slide and step.kind == "note" and not step.locked then
                setValue(step, "slide", math.random() < 0.25)
            end
        end
        return changed
    end

    function module.buildNotes(settings, numberOfLines, slidesEnabled)
        local count, stepLength = #settings.steps, settings.stepLength
        local cycleLength = count * stepLength
        if count == 0 or stepLength < 1 or cycleLength > numberOfLines then
            return nil, "The sequence must fit once in the current pattern or phrase."
        end

        local pitches, stepOptions = {}, settings.stepOptions or {}
        local hasNotes, hasAccent = false, false
        for index = 1, count do
            local step = stepOptions[index]
            if not step or step.kind == "note" then
                hasNotes = true
                if step and step.accent then hasAccent = true end
            end
        end
        if not hasNotes then return {} end

        local basePitch = settings.rootOctave * 12 + (settings.transpose or 0)
        local rangeInSemitones = settings.octaveRange * 12
        local topPitch = math.min(119, basePitch + rangeInSemitones)
        local allowed = {}
        for pitch = math.max(0, basePitch), topPitch do
            if scale.noteInScale(pitch, settings.scaleIndex, settings.key) then
                allowed[#allowed + 1] = pitch
            end
        end
        if #allowed == 0 then return nil, "No notes in the resulting pitch range and scale." end

        for i, position in ipairs(settings.steps) do
            local rawPitch = basePitch + position * rangeInSemitones
            local closest, distance = allowed[1], math.huge
            for _, pitch in ipairs(allowed) do
                local difference = math.abs(rawPitch - pitch)
                if difference < distance then
                    closest, distance = pitch, difference
                end
            end
            pitches[i] = closest
        end

        local lastLine = settings.loop and numberOfLines or cycleLength
        local notes = {}
        local held, slideFromHeld
        for stepIndex = 0, math.ceil(lastLine / stepLength) - 1 do
            local index = stepIndex % count + 1
            local line = stepIndex * stepLength + 1
            local step = stepOptions[index]
            local length = math.min(stepLength, lastLine - line + 1)
            if index == 1 then held = nil end
            if step and step.kind == "tie" then
                if held then held.len = held.len + length end
            elseif step and step.kind == "rest" then
                held = nil
            else
                if held and slideFromHeld and held.note ~= pitches[index] then
                    held.end_dly = slideOverlap
                end
                local velocity = 255
                if hasAccent then velocity = step and step.accent and 127 or 96 end
                held = {
                    line = line, note = pitches[index], len = length, vel = velocity,
                    end_vel = 255, pan = 255, dly = 0, end_dly = 0,
                }
                notes[#notes + 1] = held
                slideFromHeld = slidesEnabled and step and step.slide
            end
        end
        return notes
    end

    local function patternAliasError(song, patternTrack)
        if patternTrack.alias_pattern_index ~= 0 then
            return "The selected track in this pattern is an alias."
        end
        local patternIndex, trackIndex = song.selected_pattern_index, song.selected_track_index
        for otherIndex, other in ipairs(song.patterns) do
            if otherIndex ~= patternIndex and other:track(trackIndex).alias_pattern_index == patternIndex then
                return "Another pattern uses the selected track as an alias."
            end
        end
    end

    local function vacatedColumn(oldNotes, usedColumns)
        for _, note in ipairs(oldNotes) do
            if not usedColumns[note.column] then return true end
        end
        return false
    end

    function module.generate(settings, live)
        if not host.canEditNotes() then return false, "No editable pattern or phrase is selected." end
        local song = host.song
        local destination = host.noteTarget(song)
        if not destination then return false, "No editable pattern or phrase is selected." end

        local notes, errorMessage = module.buildNotes(settings, destination.numberOfLines,
            destination.columns.delay_column_visible)
        if not notes then return false, errorMessage end
        local hasSlides = false
        for _, note in ipairs(notes) do
            if note.end_dly > 0 then
                hasSlides = true
                break
            end
        end
        local visibleColumns = destination.columns.visible_note_columns
        local expand = hasSlides and preferences.addNoteColumnsIfNeeded.value
        if not expand then destination.maxNoteColumns = visibleColumns end

        -- Only reuse hidden columns that have no existing material in the destination.
        local usable = {}
        local availableColumns = 0
        for column = 1, destination.maxNoteColumns do
            if not destination.columns:column_is_muted(column)
                and (column <= visibleColumns or not pattern.hasNoteColumnContent(destination.sequence, column)) then
                usable[column] = true
                availableColumns = availableColumns + 1
            end
        end
        if hasSlides and availableColumns < 2 then
            if expand then return false, "Slides require two available, unmuted note columns." end
            return false, "Slides require two visible, unmuted note columns."
        end
        if availableColumns == 0 then return false, "The destination has no visible, unmuted note column." end
        local function canUseColumn(column) return usable[column] end

        if not destination.isPhrase then
            local aliasError = patternAliasError(song, destination.sequence)
            if aliasError then return false, aliasError end
        end
        local instrument = controls.currentInstrument
        if destination.isPhrase then
            instrument = destination.columns.instrument_column_visible and host.phraseContext.sample or 255
        elseif instrument == nil or instrument == 255 or not song.instruments[instrument + 1] then
            instrument = song.selected_instrument_index - 1
        end

        local oldNotes = pattern.readPatternNotes(song, 0, {}, nil, destination)
        local remember, rollback = pattern.journalNoteWrites(song, destination)
        local sampleEffects = {}
        local rememberRemoval = remember
        if not destination.isPhrase then
            rememberRemoval = function(line, column, cell)
                remember(line, column, cell)
                local number, amount = cell.effect_number_value, cell.effect_amount_value
                if number ~= 0 or amount ~= 0 then
                    local key = (line - 1) * destination.maxNoteColumns + column
                    if not sampleEffects[key] then
                        sampleEffects[key] = {cell = cell, number = number, amount = amount}
                    end
                end
            end
        end

        local refresh = session.refreshStates
        editor.setUndoDescription("Generate sequence")
        local previousBlock = refresh.blockLineModifier
        refresh.blockLineModifier = true
        local ok, written = pcall(function()
            for i = #oldNotes, 1, -1 do
                local note = oldNotes[i]
                if not pattern.removeNoteInPattern(song, note.column, note.line, note.len, rememberRemoval, destination) then
                    return false
                end
            end
            local usedColumns = {}
            for _, note in ipairs(notes) do
                note.column = pattern.returnColumnWhenEnoughSpaceForNote(
                    song, note.line, note.len, note.dly, note.end_dly, true, destination, canUseColumn)
                if not note.column then return false end
                note.ins = instrument
                pattern.writeNote(song, note, nil, remember, destination)
                usedColumns[note.column] = true
            end
            for _, effect in pairs(sampleEffects) do
                if effect.cell.effect_number_value ~= effect.number then effect.cell.effect_number_value = effect.number end
                if effect.cell.effect_amount_value ~= effect.amount then effect.cell.effect_amount_value = effect.amount end
            end
            if not usedColumns[destination.columns.visible_note_columns]
                and (not live or vacatedColumn(oldNotes, usedColumns)) then
                pattern.trimEmptyNoteColumns(song, destination)
            end
            return true
        end)

        if not ok or not written then rollback() end
        refresh.blockLineModifier = previousBlock
        refresh.refreshPianoRollNeeded = true
        if not ok then error(written, 0) end
        if not written then return false, "The sequence does not fit in the available note columns." end

        selection.updateNoteSelection(nil, true, true)
        return true, #notes
    end
end
