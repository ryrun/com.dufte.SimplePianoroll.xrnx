return function(modules)
    local module = modules.music
    local scaleModule = modules.scale

    --notes table
    module.notesTable = {
        "C",
        "C#",
        "D",
        "D#",
        "E",
        "F",
        "F#",
        "G",
        "G#",
        "A",
        "A#",
        "B",
    }

    module.scaleMethods = {manual = 1, instrument = 2, automatic = 3}
    module.scaleMethodNames = {"Manual", "Instrument", "Automatic"}
    module.manualScaleNames = {
        "None",
        "Major scale",
        "Minor scale",
    }

    module.scales = {}
    module.instrumentScales = {["No scale"] = 1}

    local function addScale(index, name, label, intervals, pentatonic)
        local pitches = {}
        for _, interval in ipairs(intervals) do pitches[interval] = true end
        module.scales[index] = {name = name, label = label, pitches = pitches, pentatonic = pentatonic or false}
        module.instrumentScales[name] = index
    end

    addScale(2, "Natural Major", "Major", {0, 2, 4, 5, 7, 9, 11})
    addScale(3, "Natural Minor", "Minor", {0, 2, 3, 5, 7, 8, 10})
    local additionalScales = {
        {"Blues Major", "Blues Maj", {0, 2, 3, 4, 7, 9}},
        {"Blues Minor", "Blues Min", {0, 3, 5, 6, 7, 10}},
        {"Pentatonic Major", "Penta Maj", {0, 2, 4, 7, 9}, true},
        {"Pentatonic Minor", "Penta Min", {0, 3, 5, 7, 10}, true},
        {"Whole Tone", "Whole Tone", {0, 2, 4, 6, 8, 10}},
        {"Harmonic Minor", "Harm Min", {0, 2, 3, 5, 7, 8, 11}},
        {"Melodic Minor", "Mel Min", {0, 2, 3, 5, 7, 9, 11}},
        {"Dorian", "Dorian", {0, 2, 3, 5, 7, 9, 10}},
        {"Phrygian", "Phrygian", {0, 1, 3, 5, 7, 8, 10}},
        {"Lydian", "Lydian", {0, 2, 4, 6, 7, 9, 11}},
        {"Mixolydian", "Mixolyd.", {0, 2, 4, 5, 7, 9, 10}},
        {"Locrian", "Locrian", {0, 1, 3, 5, 6, 8, 10}},
        {"Pentatonic Egyptian", "Penta Egyp", {0, 2, 5, 7, 10}, true},
        {"Augmented", "Aug.", {0, 3, 4, 7, 8, 11}},
        {"Prometheus", "Prometh.", {0, 2, 4, 6, 9, 10}},
        {"Tritone", "Tritone", {0, 1, 4, 6, 7, 10}},
        {"Harmonic Major", "Harm Maj", {0, 2, 4, 5, 7, 8, 11}},
        {"All Minor", "All Minor", {0, 2, 3, 5, 7, 8, 9, 10, 11}},
        {"Phrygian Dominant", "Phryg Dom", {0, 1, 4, 5, 7, 8, 10}},
        {"Lydian Augmented", "Lyd Aug", {0, 2, 4, 6, 8, 9, 11}},
        {"Locrian Major", "Locr Maj", {0, 2, 4, 5, 6, 8, 10}},
        {"Super Locrian", "Super Locr", {0, 1, 3, 4, 6, 8, 10}},
        {"Neapolitan Major", "Neap Maj", {0, 1, 3, 5, 7, 9, 11}},
        {"Neapolitan Minor", "Neap Min", {0, 1, 3, 5, 7, 8, 11}},
        {"Romanian Minor", "Rom Min", {0, 2, 3, 6, 7, 9, 10}},
        {"Spanish Gypsy", "Span Gypsy", {0, 1, 4, 5, 7, 8, 11}},
        {"Hungarian Gypsy", "Hung Gypsy", {0, 2, 3, 6, 7, 8, 11}},
        {"Enigmatic", "Enigmatic", {0, 1, 4, 6, 8, 10, 11}},
        {"Overtone", "Overtone", {0, 2, 4, 6, 7, 9, 10}},
        {"Diminished Half", "Dim Half", {0, 1, 3, 4, 6, 7, 9, 10}},
        {"Diminished Whole", "Dim Whole", {0, 2, 3, 5, 6, 8, 9, 11}},
        {"Spanish Eight-Tone", "Span 8-Tone", {0, 1, 3, 4, 5, 6, 8, 10}},
        {"Nine-Tone Scale", "Nine-Tone", {0, 2, 3, 4, 6, 7, 8, 9, 11}},
    }
    for _, definition in ipairs(additionalScales) do
        local index = #module.manualScaleNames + 1
        module.manualScaleNames[index] = definition[1]
        addScale(index, unpack(definition))
    end

    module.chordsTable = {
        ["0,1"] = "minor 2nd",
        ["0,2"] = "Major 2nd",
        ["0,3"] = "minor 3rd",
        ["0,4"] = "Major 3rd",
        ["0,5"] = "Perfect 4th",
        ["0,6"] = "Tritone",
        ["0,7"] = "Perfect 5th",
        ["0,8"] = "minor 6th",
        ["0,9"] = "Major 6th",
        ["0,10"] = "minor 7th",
        ["0,11"] = "Major 7th",
        ["0,4,7"] = "Maj",
        ["0,3,7"] = "min",
        ["0,4,7,10"] = "7",
        ["0,4,7,11"] = "Maj7",
        ["0,4,6,7,11"] = "Maj7(#11)",
        ["0,3,7,10"] = "min7",
        ["0,3,7,11"] = "minMaj7",
        ["0,5,7"] = "Sus4",
        ["0,2,7"] = "Sus2",
        ["0,4,8"] = "aug",
        ["0,4,7,9"] = "Maj6",
        ["0,3,7,9"] = "min6",
        ["0,2,4"] = "Maj(add2)",
        ["0,2,3,7,11"] = "min(Maj9)",
        ["0,2,4,5,7,10"] = "11",
        ["0,2,3,5,7,10"] = "min11",
        ["0,2,4,5,7,11"] = "Maj11",
        ["0,2,3,5,7,11"] = "minMaj11",
        ["0,2,4,7,9,10"] = "13",
        ["0,2,3,7,9,10"] = "min13",
        ["0,2,4,7,9,11"] = "Maj13",
        ["0,2,3,7,9,11"] = "minMaj13",
        ["0,2,4,7"] = "Maj(add2)",
        ["0,2,4,7,11"] = "Maj9",
        ["0,2,3,7"] = "minor(add2)",
        ["0,2,4,7,9"] = "Pentatonic",
        ["0,2,3,7,9"] = "min6/9",
        ["0,4,5,7,10"] = "7(add1)",
        ["0,4,5,7,11"] = "SusMaj7(add3)",
        ["0,3,5,7,10"] = "Minor Pentatonic",
        ["0,4,7,9,10"] = "13(no 9)",
        ["0,4,7,9,11"] = "Maj13(no9)",
        ["0,2,3,7,10"] = "min9",
        ["0,3,7,9,10"] = "min7(13)",
        ["0,3,7,9,11"] = "minMaj7(13)",
        ["0,4,6,10"] = "7b5",
        ["0,4,8,10"] = "7#5",
        ["0,1,4,7,10"] = "7(b9)",
        ["0,3,4,7,10"] = "7(#9)",
        ["0,1,4,8,10"] = "7(b9#5)",
        ["0,3,6,10"] = "min7b5",
        ["0,2,4,6,7,10"] = "9(#11)",
        ["0,5,7,9"] = "6sus4",
        ["0,5,7,10"] = "7sus4",
        ["0,5,7,11"] = "Maj7 Sus4",
        ["0,2,5,7,10"] = "9sus4",
        ["0,2,5,7,11"] = "Maj9sus4",
        ["0,2,4,7,10"] = "9",
        ["0,3,6"] = "dim",
        ["0,3,6,9"] = "dim7",
        ["0,7,10"] = "7(no3)",
        --chords with some missing notes
        ["0,7,11"] = "Maj7",
        ["0,4,11"] = "Maj7",
        ["0,2,11"] = "Maj9",
        ["0,2,5"] = "9sus4",
        ["0,3,5,7"] = "min11",
        ["0,4,5,7"] = "Maj11",
    }

    --check if a note index is in major scale
    function module.noteIndexInMajorScale(noteIndex)
        return module.scales[2].pitches[noteIndex] == true
    end

    --returns corresponding numeral and degree
    function module.romanNumeralsAndScaleDegree(scale, note, chordname)
        if scale ~= 2 and scale ~= 3 then return "-" end
        --realign note
        local roman
        local before = ""
        local after = ""
        local secDom = false
        local name
        note = (note - (scaleModule.currentScaleOffset - 1)) % 12
        if scale == 2 then
            if note == 0 then
                roman = "I"
                name = "Tonic"
                if chordname and chordname == "7" then
                    roman = "V7/IV"
                    secDom = true
                end
            elseif note == 2 then
                roman = "ii"
                name = "Supertonic"
                if chordname and (chordname == "Maj" or chordname == "7") then
                    if chordname == "7" then
                        roman = "V7/V"
                    else
                        roman = "V/V"
                    end
                    secDom = true
                end
            elseif note == 3 then
                roman = "III"
                before = "b"
                name = "Flattened Third"
                if chordname and (chordname == "Maj" or chordname == "7") then
                    if chordname == "7" then
                        roman = "V7/bVI"
                    else
                        roman = "V/bVI"
                    end
                    secDom = true
                end
            elseif note == 4 then
                roman = "iii"
                name = "Mediant"
                if chordname and (chordname == "Maj" or chordname == "7") then
                    if chordname == "7" then
                        roman = "V7/vi"
                    else
                        roman = "V/vi"
                    end
                    secDom = true
                end
            elseif note == 5 then
                roman = "IV"
                name = "Subdominant"
                if chordname and chordname == "7" then
                    roman = "V7/bVII"
                    secDom = true
                end
            elseif note == 7 then
                roman = "V"
                name = "Dominant"
            elseif note == 8 then
                roman = "VI"
                before = "b"
                name = "Flattened Sixth"
            elseif note == 9 then
                roman = "vi"
                name = "Submediant"
                if chordname and (chordname == "Maj" or chordname == "7") then
                    if chordname == "7" then
                        roman = "V7/ii"
                    else
                        roman = "V/ii"
                    end
                    secDom = true
                end
            elseif note == 10 then
                roman = "VII"
                before = "b"
                name = "Flattened Seventh"
            elseif note == 11 then
                roman = "vii"
                name = "Leading tone"
                if chordname and (chordname == "Maj" or chordname == "7") then
                    if chordname == "7" then
                        roman = "V7/iii"
                    else
                        roman = "V/iii"
                    end
                    secDom = true
                end
            else
                return "-"
            end
        else
            if note == 0 then
                roman = "i"
                name = "Tonic"
                if chordname and (chordname == "Maj" or chordname == "7") then
                    if chordname == "7" then
                        roman = "V7/iv"
                    else
                        roman = "V/iv"
                    end
                    secDom = true
                end
            elseif note == 2 then
                roman = "ii"
                name = "Supertonic"
                if chordname and (chordname == "Maj" or chordname == "7") then
                    if chordname == "7" then
                        roman = "V7/v"
                    else
                        roman = "V/v"
                    end
                    secDom = true
                end
            elseif note == 3 then
                roman = "III"
                name = "Mediant"
                if chordname and chordname == "7" then
                    roman = "V7/VI"
                    secDom = true
                end
            elseif note == 5 then
                roman = "iv"
                name = "Subdominant"
                if chordname and (chordname == "Maj" or chordname == "7") then
                    if chordname == "7" then
                        roman = "V7/VII"
                    else
                        roman = "V/VII"
                    end
                    secDom = true
                end
            elseif note == 7 then
                roman = "v"
                name = "Dominant"
                if chordname and (chordname == "Maj" or chordname == "7") then
                    if chordname == "7" then
                        roman = "V7/i"
                    else
                        roman = "V/i"
                    end
                    secDom = true
                end
            elseif note == 8 then
                roman = "VI"
                name = "Submediant"
            elseif note == 10 then
                roman = "VII"
                name = "Subtonic"
            else
                return "-"
            end
        end
        if secDom then
            name = " - Secondary Dominant"
        elseif name ~= "" then
            name = " - " .. name
        end
        --change case of numeral, if needed
        if chordname ~= nil and not secDom then
            if string.match(chordname, '^Maj7') or chordname == '7' then
                roman = string.upper(roman)
                after = "7"
            elseif string.match(chordname, '^Maj9') or chordname == '9' then
                roman = string.upper(roman)
                after = "9"
            elseif string.match(chordname, '^min7') then
                roman = string.lower(roman)
                after = "7"
            elseif string.match(chordname, '^min9') then
                roman = string.lower(roman)
                after = "9"
            elseif string.match(chordname, '^Maj') then
                roman = string.upper(roman)
            elseif string.match(chordname, '^min') then
                roman = string.lower(roman)
            elseif string.match(chordname, '^dim') then
                roman = string.lower(roman)
                after = "°"
            elseif string.match(chordname, '^aug') then
                roman = string.upper(roman)
                after = "+"
            elseif string.match(chordname, '^Sus') then
                roman = string.upper(roman)
                after = "sus"
            end
        end
        return before .. roman .. after .. name
    end
end
