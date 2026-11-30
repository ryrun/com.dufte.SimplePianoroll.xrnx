return function(modules)
    local host = modules.host
    local mouse = modules.mouse
    local music = modules.music
    local preferences = modules.settings.preferences
    local module = modules.scale
    local selection = modules.selection
    local session = modules.session
    local controls = modules.controls
    local dialog = modules.dialog
    local timeline = modules.timeline

    module.usedNoteIndices = {}

    --return note index of scale
    function module.noteIndexInScale(note, forceMajorC)
        if not forceMajorC then
            if module.currentScaleOffset ~= nil then
                note = note - (module.currentScaleOffset - 1)
            end
            if module.currentScale == 1 or module.currentScale == nil then
                --no scale
                return -1
            elseif module.currentScale == 3 then
                --minor
                note = note - 3
            end
        end
        note = note % 12
        return note
    end

    --return true, when note in scale
    function module.noteInScale(note, forceMajorC)
        note = module.noteIndexInScale(note, forceMajorC)
        if note == -1 then
            return true
        end
        if music.noteIndexInMajorScale(note) then
            return true
        end
        return false
    end

    --set scale highlighting, none, manual modes, instrument scale, automatic mode
    function module.setScaleHighlighting(afterPianoRollRefresh)
        local ret = false
        if dialog.vbw["currentscale"].text == "" then
            module.currentScale = nil
            module.currentScaleOffset = nil
        end
        --simple scale highlighting
        if preferences.scaleHighlightingType.value == 1 and
            (module.currentScale ~= 1 or module.currentScaleOffset ~= 1) then
            module.currentScale = 1
            module.currentScaleOffset = 1
            ret = true
        elseif (preferences.scaleHighlightingType.value == 2 or preferences.scaleHighlightingType.value == 3) and
            (module.currentScale ~= preferences.scaleHighlightingType.value or module.currentScaleOffset ~= preferences.keyForSelectedScale.value)
        then
            module.currentScale = preferences.scaleHighlightingType.value
            module.currentScaleOffset = preferences.keyForSelectedScale.value
            ret = true
        elseif preferences.scaleHighlightingType.value == 4 then
            local idx = controls.currentInstrument
            if not idx then
                idx = host.song.selected_instrument_index
            else
                idx = idx + 1
            end
            local scale_key
            local scale_mode
            local context = host.phraseContext
            local instrument = context and context.valid and context.instrument or host.song.instruments[idx]
            if instrument then
                scale_key = instrument.trigger_options.scale_key
                scale_mode = instrument.trigger_options.scale_mode
            end

            if scale_mode == "Natural Major" then
                if module.currentScale ~= 2 or module.currentScaleOffset ~= scale_key then
                    module.currentScale = 2
                    module.currentScaleOffset = scale_key
                    ret = true
                end
            elseif scale_mode == "Natural Minor" then
                if module.currentScale ~= 3 or module.currentScaleOffset ~= scale_key then
                    module.currentScale = 3
                    module.currentScaleOffset = scale_key
                    ret = true
                end
            elseif module.currentScale ~= 2 or module.currentScaleOffset ~= 1 then
                --switch to c major as default, when no scale is set
                module.currentScale = 2
                module.currentScaleOffset = 1
                ret = true
            end
        elseif preferences.scaleHighlightingType.value == 5 then
            --only process, after piano roll refresh
            if afterPianoRollRefresh then
                --loop through scales and choose one
                local keyCount = table.count(module.usedNoteIndices)
                if keyCount > 2 then
                    local foundScaleKey
                    local lowErrorScaleKey
                    local minErrors = 255
                    local errorCount = 0
                    for scaleKey = 0, 12 do
                        local allKeysInKey = true
                        for key in pairs(module.usedNoteIndices) do
                            if not music.noteIndexInMajorScale((module.usedNoteIndices[key] - scaleKey) % 12) then
                                allKeysInKey = false
                                errorCount = errorCount + 1
                            end
                        end
                        if allKeysInKey then
                            foundScaleKey = scaleKey
                            break
                        elseif errorCount > 0 and minErrors > errorCount then
                            minErrors = errorCount
                            lowErrorScaleKey = scaleKey
                        end
                    end
                    if not foundScaleKey then
                        foundScaleKey = lowErrorScaleKey
                    end
                    if foundScaleKey ~= nil then
                        if module.currentScale ~= 2 then
                            module.currentScale = 2
                            ret = true
                        end
                        if module.currentScaleOffset ~= (foundScaleKey + 1) then
                            module.currentScaleOffset = (foundScaleKey + 1)
                            ret = true
                        end
                    end
                else
                    if (module.currentScale ~= 1 or module.currentScaleOffset ~= 1) then
                        module.currentScale = 1
                        module.currentScaleOffset = 1
                        ret = true
                    end
                end
            end
        end
        if ret then
            if module.currentScale == 1 then
                dialog.vbw["currentscale"].text = "None"
            elseif module.currentScale == 2 then
                dialog.vbw["currentscale"].text = music.notesTable[module.currentScaleOffset] .. " Major"
            elseif module.currentScale == 3 then
                dialog.vbw["currentscale"].text = music.notesTable[module.currentScaleOffset] .. " Minor"
            end
        end
        return ret
    end

    --detect chords and progression
    function module.refreshDetectedChord()
        local distance_string = {}
        local notelabels = ""
        local rawnotes = {}
        local notes = {}
        local dummy = {}
        local chord
        local chordprog = ""
        local dis
        --current playing notes?
        for key in pairs(timeline.notesPlaying) do
            table.insert(rawnotes, key)
        end
        --no notes found? current selected notes?
        if #rawnotes == 0 and #selection.noteSelection > 0 and not host.song.transport.playing and not (mouse.xypadpos.previewmode and mouse.xypadpos.leftClick) then
            for i = 1, #selection.noteSelection do
                table.insert(rawnotes, selection.noteSelection[i].note)
            end
        end
        --no notes found, current notes on step?
        if #rawnotes == 0 and #timeline.notesOnStep > 0 then
            rawnotes = timeline.notesOnStep
        end
        --no notes?
        if #rawnotes > 0 then
            --sort notes
            table.sort(rawnotes, function(a, b)
                return a < b
            end)
            --cleaup notes, create notes labels
            for i = 1, #rawnotes do
                --check distance to first note
                if i > 1 then
                    if rawnotes[i] - rawnotes[1] > 12 then
                        rawnotes[i] = rawnotes[1] + (rawnotes[i] - rawnotes[1]) % 12
                    end
                end
                if not dummy[rawnotes[i] % 12] then
                    table.insert(notes, rawnotes[i])
                    if notelabels ~= "" then
                        notelabels = notelabels .. ","
                    end
                    notelabels = notelabels .. music.notesTable[rawnotes[i] % 12 + 1]
                    dummy[rawnotes[i] % 12] = 1
                end
            end
            --sort notes again
            for j = 1, #notes do
                distance_string[j] = {
                    note = 0,
                    key = "0",
                }
                table.sort(notes, function(a, b)
                    return a < b
                end)
                --calc note distance
                for i = 2, #notes do
                    dis = (notes[i] - notes[1]) % 12
                    if dis > 0 then
                        distance_string[j].key = distance_string[j].key .. "," .. dis
                    end
                end
                --
                distance_string[j].note = notes[1]
                notes[#notes] = notes[#notes] - 12
                --
            end
            --search for chord also try inversions
            for i = 1, #distance_string do
                if distance_string ~= "" then
                    if music.chordsTable[distance_string[i].key] then
                        chord = music.notesTable[distance_string[i].note % 12 + 1] .. " " .. music.chordsTable[distance_string[i].key]
                        chordprog = music.romanNumeralsAndScaleDegree(module.currentScale, distance_string[i].note,
                            music.chordsTable[distance_string[i].key])
                        break
                    end
                end
            end
            if not chord and #rawnotes > 0 then
                if #rawnotes == 2 and rawnotes[1] % 12 == rawnotes[2] % 12 then
                    chord = music.notesTable[rawnotes[1] % 12 + 1] .. " Octave"
                elseif #rawnotes == 1 then
                    chord = music.notesTable[rawnotes[1] % 12 + 1] .. " unison"
                end
                chordprog = music.romanNumeralsAndScaleDegree(module.currentScale, rawnotes[1])
            end
        end
        if not notelabels or notelabels == "" then
            dialog.vbw["currentnotes"].text = "-"
        else
            dialog.vbw["currentnotes"].text = notelabels
        end
        if not chord or chord == "" then
            dialog.vbw["currentchord"].text = "-"
        else
            dialog.vbw["currentchord"].text = chord
        end
        if not chordprog or chordprog == "" then
            dialog.vbw["chordprog"].text = "-"
        else
            dialog.vbw["chordprog"].text = chordprog
        end
        session.refreshStates.refreshChordDetection = false
    end

    --function to switch between relative major and minor
    function module.switchToRelativeScale()
        if preferences.scaleHighlightingType.value == 3 then
            preferences.scaleHighlightingType.value = 2
            preferences.keyForSelectedScale.value = ((preferences.keyForSelectedScale.value + 2) % 12) + 1
            session.refreshStates.refreshPianoRollNeeded = true
        elseif preferences.scaleHighlightingType.value == 2 then
            preferences.scaleHighlightingType.value = 3
            preferences.keyForSelectedScale.value = ((preferences.keyForSelectedScale.value - 4) % 12) + 1
            session.refreshStates.refreshPianoRollNeeded = true
        end
    end
end
