return function(modules)
    local module = modules.chordStamping
    local auxiliaryUi = modules.auxiliaryUi

    module.singleNote = { 0 }
    module.defaultPreset = 3
    module.chordPainterForceInScale = true

    module.chordPainterUpperNoteLimit = 120

    module.chordPainterPresets = {
        inbuild = {
            name = {
                "None",
                "---",
                "Major",
                "Major 3rd",
                "Major7",
                "Major9",
                "---",
                "Minor",
                "Minor 3rd",
                "Minor7",
                "Minor9",
                "---",
                "Sus2",
                "Sus4",
                "7",
                "Diminished",
                "Augmented",
            },
            notes = {
                { 0 },
                nil,
                { 0, 4, 7 },
                { 0, 4 },
                { 0, 4, 7, 11 },
                { 0, 4, 7, 11, 14 },
                nil,
                { 0, 3, 7 },
                { 0, 3 },
                { 0, 3, 7, 10 },
                { 0, 3, 7, 10, 14 },
                nil,
                { 0, 2, 7 },
                { 0, 5, 7 },
                { 0, 4, 7, 10 },
                { 0, 3, 6 },
                { 0, 4, 8 },
            }
        },
        chordgun = {
            name = {},
            notes = {}
        }
    }

    module.chordPainter = module.chordPainterPresets.inbuild.notes[module.defaultPreset]

    --init chord painter table
    function module.setupChordPainter()
        local idx = auxiliaryUi.vbwp.chordpreset.value
        local presettable = module.chordPainterPresets.inbuild
        local chord = {}
        local hash = {}
        --switch table
        if auxiliaryUi.vbwp.chordpresettbl.value == 2 then
            presettable = module.chordPainterPresets.chordgun
        end
        --defaul chord presets
        if not presettable.notes[idx] then
            chord = { 0 }
            auxiliaryUi.vbwp.chordpreset.value = 1
        else
            for i = 1, #presettable.notes[idx] do
                table.insert(chord, presettable.notes[idx][i])
            end
        end
        --do chord inversion
        table.sort(chord, function(a, b)
            return a < b
        end)
        if auxiliaryUi.vbwp.chrdinvers.value > 0 then
            for i = 1, auxiliaryUi.vbwp.chrdinvers.value do
                chord[((i - 1) % #chord) + 1] = chord[((i - 1) % #chord) + 1] + 12
            end
        elseif auxiliaryUi.vbwp.chrdinvers.value < 0 then
            for i = math.abs(auxiliaryUi.vbwp.chrdinvers.value), 1, -1 do
                chord[#chord - ((i - 1) % #chord)] = chord[#chord - ((i - 1) % #chord)] - 12
            end
        end
        --double chord
        if auxiliaryUi.vbwp.dupchrdup.color[1] ~= 0 then
            for i = 1, #chord do
                table.insert(chord, chord[i] + 12)
            end
        end
        if auxiliaryUi.vbwp.dupchrddown.color[1] ~= 0 then
            for i = 1, #chord do
                table.insert(chord, chord[i] - 12)
            end
        end
        --add more notes
        if auxiliaryUi.vbwp.octsub1.color[1] ~= 0 then
            table.insert(chord, -12)
        end
        if auxiliaryUi.vbwp.octsub2.color[1] ~= 0 then
            table.insert(chord, -24)
        end
        if auxiliaryUi.vbwp.octadd1.color[1] ~= 0 then
            table.insert(chord, 12)
        end
        if auxiliaryUi.vbwp.octadd2.color[1] ~= 0 then
            table.insert(chord, 24)
        end
        if auxiliaryUi.vbwp.p5sub1.color[1] ~= 0 then
            table.insert(chord, -5)
        end
        if auxiliaryUi.vbwp.p5sub2.color[1] ~= 0 then
            table.insert(chord, -17)
        end
        if auxiliaryUi.vbwp.p5add1.color[1] ~= 0 then
            table.insert(chord, 7)
        end
        if auxiliaryUi.vbwp.p5add2.color[1] ~= 0 then
            table.insert(chord, 19)
        end
        --setup chord painter table and prevent duplicate notes
        module.chordPainter = {}
        for i = 1, #chord do
            if hash[chord[i]] == nil then
                table.insert(module.chordPainter, chord[i])
                hash[chord[i]] = true
            end
        end
        --empty chord? add root note
        if #module.chordPainter == 0 then
            module.chordPainter = { 0 }
        else
            --resort chord table
            table.sort(module.chordPainter, function(a, b)
                return a < b
            end)
        end
    end
end
