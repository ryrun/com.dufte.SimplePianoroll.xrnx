return function(modules)
    local host = modules.host
    local geometry = modules.geometry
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

    function module.hasActiveScale()
        return music.scales[module.currentScale] ~= nil
    end

    function module.isRootPitch(note)
        return module.hasActiveScale() and note % 12 == module.currentScaleOffset - 1
    end

    function module.noteInScale(note, scaleIndex, root)
        local definition = music.scales[scaleIndex or module.currentScale]
        return not definition or definition.pitches[(note - (root or module.currentScaleOffset) + 1) % 12] == true
    end

    function module.hasPentatonicScale()
        local definition = music.scales[module.currentScale]
        return definition ~= nil and (module.currentScale == 2 or module.currentScale == 3 or definition.pentatonic)
    end

    function module.pentatonicAdjustment(note)
        if module.currentScale == 2 then
            local interval = (note - module.currentScaleOffset + 1) % 12
            if interval == 5 then return -1 end
            if interval == 11 then return 1 end
        elseif module.currentScale == 3 then
            local interval = (note - module.currentScaleOffset + 1) % 12
            if interval == 8 then return -1 end
            if interval == 2 then return 1 end
        end
    end

    function module.findNoteInScale(start, direction, upperLimit, pentatonic)
        local last = upperLimit or 119
        local first = direction > 0 and math.max(0, start) or math.min(start, last)
        local boundary = direction > 0 and last or 0
        for note = first, boundary, direction do
            if module.noteInScale(note) and (not pentatonic or not module.pentatonicAdjustment(note)) then
                return note
            end
        end
    end

    function module.fitNoteToScale(note, direction, upperLimit, pentatonic)
        local last = upperLimit or 119
        local start = math.max(0, math.min(note, last))
        local fitted = module.findNoteInScale(start, direction, last)
            or module.findNoteInScale(start, -direction, last)
        local adjustment = pentatonic and fitted and module.pentatonicAdjustment(fitted)
        if adjustment then
            return module.findNoteInScale(fitted + adjustment, adjustment, last, true)
                or module.findNoteInScale(fitted - adjustment, -adjustment, last, true)
        end
        return fitted
    end

    function module.refreshScaleLabel()
        local definition = music.scales[module.currentScale]
        local root = definition and music.notesTable[module.currentScaleOffset]
        local button = dialog.vbw.currentscale
        button.text = definition and (root .. " " .. definition.label) or "None"
        button.width = geometry.pianoKeyWidth
        button.tooltip = "Scale highlighting: " .. (definition and (root .. " " .. definition.name) or "None")
        if module.canSwitchToRelativeScale() then
            button.tooltip = button.tooltip .. "\nCtrl-click to switch to relative major or minor."
        end
        if modules.scaleDialog then modules.scaleDialog.refreshControls() end
    end

    local function instrumentScale()
        local context = host.phraseContext
        local index = controls.currentInstrument
        local instrument = context and context.valid and context.instrument
            or host.song.instruments[index and index + 1 or host.song.selected_instrument_index]
        local options = instrument and instrument.trigger_options
        local mode = options and music.instrumentScales[options.scale_mode]
        if mode == 1 then return 1, 1 end
        if mode then return mode, options.scale_key end
        return 2, 1
    end

    function module.displayScale()
        local method = preferences.scaleHighlightingMethod.value
        if method == music.scaleMethods.manual then
            return preferences.manualScale.value, preferences.keyForSelectedScale.value
        end
        if method == music.scaleMethods.instrument and host.song and not host.documentChanging then
            local mode, root = instrumentScale()
            return mode, mode ~= 1 and root or nil
        end
        if method == music.scaleMethods.automatic and method == module.currentMethod
            and module.hasActiveScale() and dialog.windowObj and dialog.windowObj.visible then
            return module.currentScale, module.currentScaleOffset
        end
        return 1
    end

    function module.instrumentScaleChanged()
        if preferences.scaleHighlightingMethod.value ~= music.scaleMethods.instrument or not host.canEditNotes() then return false end
        local mode, root = instrumentScale()
        return module.currentScale ~= mode or module.currentScaleOffset ~= root
    end

    local function automaticScale()
        if table.count(module.usedNoteIndices) <= 2 then return 1, 1 end
        local foundRoot, minErrors = 1, math.huge
        for root = 0, 11 do
            local errors = 0
            for _, pitchClass in pairs(module.usedNoteIndices) do
                if not music.noteIndexInMajorScale((pitchClass - root) % 12) then errors = errors + 1 end
            end
            if errors < minErrors then
                minErrors, foundRoot = errors, root + 1
                if errors == 0 then break end
            end
        end
        return 2, foundRoot
    end

    function module.setScaleHighlighting(afterPianoRollRefresh)
        local method = preferences.scaleHighlightingMethod.value
        local mode, root = preferences.manualScale.value, 1
        if method == music.scaleMethods.instrument then
            mode, root = instrumentScale()
        elseif method == music.scaleMethods.automatic then
            if not afterPianoRollRefresh then return false end
            mode, root = automaticScale()
        elseif music.scales[mode] then
            root = preferences.keyForSelectedScale.value
        else
            mode = 1
        end
        local changed = module.currentScale ~= mode or module.currentScaleOffset ~= root
        local changedMethod = module.currentMethod ~= method
        module.currentMethod, module.currentScale, module.currentScaleOffset = method, mode, root
        if changed or changedMethod or dialog.vbw.currentscale.text == "" then module.refreshScaleLabel() end
        if changed then
            session.refreshStates.refreshChordDetection = true
            session.refreshStates.refreshHistogram = true
            session.refreshStates.updateGridCanvas = true
        end
        return changed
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
        local phraseMode = host.isPhraseMode()
        if phraseMode then
            modules.preview.appendPhrasePreviewPitches(rawnotes)
        else
            for key in pairs(timeline.notesPlaying) do
                table.insert(rawnotes, key)
            end
        end
        --no notes found? current selected notes?
        if #rawnotes == 0 and #selection.noteSelection > 0
            and (phraseMode or not host.song.transport.playing)
            and not (mouse.xypadpos.previewmode and
                (mouse.xypadpos.leftClick or (phraseMode and mouse.xypadpos.dragging))) then
            for i = 1, #selection.noteSelection do
                table.insert(rawnotes, selection.noteSelection[i].note)
            end
        end
        --no notes found, current notes on step?
        if not phraseMode and #rawnotes == 0 and #timeline.notesOnStep > 0 then
            for index, pitch in ipairs(timeline.notesOnStep) do rawnotes[index] = pitch end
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

    function module.canSwitchToRelativeScale()
        local mode = preferences.manualScale.value
        return preferences.scaleHighlightingMethod.value == music.scaleMethods.manual and (mode == 2 or mode == 3)
    end

    function module.switchToRelativeScale()
        if not module.canSwitchToRelativeScale() then return end
        local mode, root = preferences.manualScale.value, preferences.keyForSelectedScale.value
        preferences.keyForSelectedScale.value = ((root - 1 + (mode == 3 and 3 or -3)) % 12) + 1
        preferences.manualScale.value = mode == 3 and 2 or 3
        session.refreshStates.refreshPianoRollNeeded = true
    end
end
