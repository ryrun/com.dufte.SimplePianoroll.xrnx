return function(modules)
    local geometry = modules.geometry
    local pattern = modules.pattern
    local preferences = modules.settings.preferences
    local defaultPreferences = modules.settings.defaultPreferences
    local module = modules.colors
    local dialog = modules.dialog
    local grid = modules.grid
    local timeline = modules.timeline

    --colors
    module.colorDefault = { 0, 0, 0 }

    --calculated colors
    module.colorWhiteKey = {}

    module.colorBlackKey = {}

    --temp table to backup colors
    module.defaultColor = {}

    --shade color
    function module.shadeColor(color, shade)
        if shade == 0 then
            return color
        end
        shade = math.min(1, shade)
        local math_ceil = math.ceil
        local math_max = math.max
        return {
            math_ceil(math_max(color[1] * (1 - shade), 1)),
            math_ceil(math_max(color[2] * (1 - shade), 1)),
            math_ceil(math_max(color[3] * (1 - shade), 1))
        }
    end

    --alpha blend colors
    function module.alphablendColors(color1, color2, alphablend)
        if alphablend == 0 then
            return color1
        end
        local math_ceil = math.ceil
        local math_max = math.max
        return {
            math_ceil(math_max(color1[1] * (1 - alphablend) + color2[1] * alphablend, 1)),
            math_ceil(math_max(color1[2] * (1 - alphablend) + color2[2] * alphablend, 1)),
            math_ceil(math_max(color1[3] * (1 - alphablend) + color2[3] * alphablend, 1))
        }
    end

    --shift hue value
    local function shiftHueColor(col, degree)
        local m = {
            { 1, 0, 0 },
            { 0, 1, 0 },
            { 0, 0, 1 }
        }
        local rad = math.rad(degree)
        local sinA = math.sin(rad)
        local cosA = math.cos(rad)
        m[1][1] = cosA + (1 - cosA) / 3
        m[1][2] = 1 / 3 * (1 - cosA) - math.sqrt(1 / 3) * sinA
        m[1][3] = 1 / 3 * (1 - cosA) + math.sqrt(1 / 3) * sinA
        m[2][1] = 1 / 3 * (1 - cosA) + math.sqrt(1 / 3) * sinA
        m[2][2] = cosA + 1 / 3 * (1 - cosA)
        m[2][3] = 1 / 3 * (1 - cosA) - math.sqrt(1 / 3) * sinA
        m[3][1] = 1 / 3 * (1 - cosA) - math.sqrt(1 / 3) * sinA
        m[3][2] = 1 / 3 * (1 - cosA) + math.sqrt(1 / 3) * sinA
        m[3][3] = cosA + 1 / 3 * (1 - cosA)
        return {
            geometry.clamp(math.floor((col[1] * m[1][1] + col[2] * m[1][2] + col[3] * m[1][3]) + 0.5), 1, 254),
            geometry.clamp(math.floor((col[1] * m[2][1] + col[2] * m[2][2] + col[3] * m[2][3]) + 0.5), 1, 254),
            geometry.clamp(math.floor((col[1] * m[3][1] + col[2] * m[3][2] + col[3] * m[3][3]) + 0.5), 1, 254)
        }
    end

    --simple function for coloring velocity
    function module.colorNoteVelocity(vel, isOnStep, isInSelection, ins)
        local color
        local noteColor = module.colorNote
        if preferences.useTrackColorFor.value == 3 then
            noteColor = dialog.vbw["trackcolor"].color
        end
        if ins ~= nil and grid.patternInstrument ~= nil and grid.patternInstrument ~= ins then
            noteColor = shiftHueColor(noteColor, (ins - grid.patternInstrument) * preferences.noteColorShiftDegree.value)
        end
        if isInSelection then
            noteColor = module.colorNoteSelected
        elseif isOnStep == true then
            if preferences.useTrackColorFor.value == 2 then
                return dialog.vbw["trackcolor"].color
            else
                return module.colorNoteHighlight
            end
        elseif vel == 0 then
            return module.colorNoteMuted
        end
        if vel < 0x7f and preferences.applyVelocityColorShading.value then
            if preferences.shadingType.value == 2 then
                color = module.alphablendColors(noteColor, module.colorBaseGridColor,
                    preferences.velocityColorShadingAmount.value / 0x7f * (0x7f - vel))
            else
                color = module.shadeColor(noteColor, preferences.velocityColorShadingAmount.value / 0x7f * (0x7f - vel))
            end
        else
            color = noteColor
        end
        return color
    end

    --converts a color string to a table
    local function convertStringToColorValue(val, default)
        local ret
        local red, green, blue = string.match(val,
            '^#*([0-9a-fA-F][0-9a-fA-F])([0-9a-fA-F][0-9a-fA-F])([0-9a-fA-F][0-9a-fA-F])$')
        if red and green and blue then
            ret = {
                pattern.fromRenoiseHex(red),
                pattern.fromRenoiseHex(green),
                pattern.fromRenoiseHex(blue),
            }
        else
            red, green, blue = string.match(val, '^#*([0-9a-fA-F])([0-9a-fA-F])([0-9a-fA-F])$')
            if red and green and blue then
                ret = {
                    pattern.fromRenoiseHex(red .. red),
                    pattern.fromRenoiseHex(green .. green),
                    pattern.fromRenoiseHex(blue .. blue),
                }
            else
                red, green, blue = string.match(val, '^ *([0-9]+) *[,; ] *([0-9]+) *[,; ] *([0-9]+) *$')
                if red and green and blue then
                    ret = {
                        geometry.clamp(tonumber(red), 0, 255),
                        geometry.clamp(tonumber(green), 0, 255),
                        geometry.clamp(tonumber(blue), 0, 255),
                    }
                end
            end
        end
        if not ret then
            if default then
                ret = convertStringToColorValue(default)
            else
                ret = { 0, 0, 0 }
            end
        end
        return ret
    end

    --convert table to string
    function module.convertColorValueToString(val)
        local ret
        if #val == 3 then
            ret = "#" .. pattern.toRenoiseHex(val[1]) .. pattern.toRenoiseHex(val[2]) .. pattern.toRenoiseHex(val[3])
        end
        return ret
    end

    --init dynamic calculated colors
    function module.initColors()
        --load colors from preferences
        module.colorBaseGridColor = convertStringToColorValue(preferences.colorBaseGridColor.value,
            defaultPreferences.colorBaseGridColor)
        module.colorNote = convertStringToColorValue(preferences.colorNote.value, defaultPreferences.colorNote)
        module.colorNoteHighlight = convertStringToColorValue(preferences.colorNoteHighlight.value,
            defaultPreferences.colorNoteHighlight)
        module.colorNoteHighlight2 = convertStringToColorValue(preferences.colorNoteHighlight2.value,
            defaultPreferences.colorNoteHighlight2)
        module.colorNoteMuted = convertStringToColorValue(preferences.colorNoteMuted.value, defaultPreferences.colorNoteMuted)
        module.colorNoteSelected = convertStringToColorValue(preferences.colorNoteSelected.value,
            defaultPreferences.colorNoteSelected)
        module.colorStepOn = convertStringToColorValue(preferences.colorStepOn.value, defaultPreferences.colorStepOn)
        module.colorStepOff = convertStringToColorValue(preferences.colorStepOff.value, defaultPreferences.colorStepOff)
        module.colorList = convertStringToColorValue(preferences.colorList.value, defaultPreferences.colorList)
        module.colorKeyWhite = convertStringToColorValue(preferences.colorKeyWhite.value, defaultPreferences.colorKeyWhite)
        module.colorKeyBlack = convertStringToColorValue(preferences.colorKeyBlack.value, defaultPreferences.colorKeyBlack)
        module.colorVelocity = convertStringToColorValue(preferences.colorVelocity.value, defaultPreferences.colorVelocity)
        module.colorPan = convertStringToColorValue(preferences.colorPan.value, defaultPreferences.colorPan)
        module.colorDelay = convertStringToColorValue(preferences.colorDelay.value, defaultPreferences.colorDelay)
        module.colorLoopSelection = convertStringToColorValue(preferences.colorLoopSelection.value,
            defaultPreferences.colorLoopSelection)
        --prepare shading colors
        module.colorWhiteKey = {
            module.colorBaseGridColor,
            module.shadeColor(module.colorBaseGridColor, preferences.oddBeatShadingAmount.value),
            module.colorBaseGridColor,
            module.shadeColor(module.colorBaseGridColor, preferences.oddBeatShadingAmount.value),
            module.shadeColor(module.colorBaseGridColor, preferences.oddBarsShadingAmount.value),
            module.shadeColor(module.shadeColor(module.colorBaseGridColor, preferences.oddBarsShadingAmount.value),
                preferences.oddBeatShadingAmount.value),
            module.shadeColor(module.colorBaseGridColor, preferences.oddBarsShadingAmount.value),
            module.shadeColor(module.shadeColor(module.colorBaseGridColor, preferences.oddBarsShadingAmount.value),
                preferences.oddBeatShadingAmount.value),
        }
        module.colorBlackKey = {
            module.shadeColor(module.colorWhiteKey[1], preferences.outOfNoteScaleShadingAmount.value),
            module.shadeColor(module.shadeColor(module.colorWhiteKey[1], preferences.outOfNoteScaleShadingAmount.value),
                preferences.oddBeatShadingAmount.value),
            module.shadeColor(module.colorWhiteKey[1], preferences.outOfNoteScaleShadingAmount.value),
            module.shadeColor(module.shadeColor(module.colorWhiteKey[1], preferences.outOfNoteScaleShadingAmount.value),
                preferences.oddBeatShadingAmount.value),
            module.shadeColor(module.colorWhiteKey[5], preferences.outOfNoteScaleShadingAmount.value),
            module.shadeColor(module.shadeColor(module.colorWhiteKey[5], preferences.outOfNoteScaleShadingAmount.value),
                preferences.oddBeatShadingAmount.value),
            module.shadeColor(module.colorWhiteKey[5], preferences.outOfNoteScaleShadingAmount.value),
            module.shadeColor(module.shadeColor(module.colorWhiteKey[5], preferences.outOfNoteScaleShadingAmount.value),
                preferences.oddBeatShadingAmount.value),
        }
    end

    --function set set note button colors
    function module.setNoteColor(note_data, isOnStep, isInSelection)
        local nB = dialog.vbw["b" .. note_data.idx]
        if nB then
            nB.color = module.colorNoteVelocity(note_data.vel, isOnStep, isInSelection, note_data.ins)
            if dialog.vbw["bs" .. note_data.idx] then
                dialog.vbw["bs" .. note_data.idx].color = module.shadeColor(nB.color, preferences.scaleBtnShadingAmount.value)
            end
        end
    end

    --color keyboard key
    function module.setKeyboardKeyColor(row, pressed, highlighted)
        local idx = "k" .. row
        --key outside visible keyboard, do nothing
        if not dialog.vbw[idx] then
            return
        end
        if timeline.notesPlaying[geometry.gridOffset2NoteValue(row)] then
            dialog.vbw[idx].color = module.colorStepOn
        elseif highlighted then
            if preferences.useTrackColorFor.value == 2 then
                dialog.vbw[idx].color = dialog.vbw["trackcolor"].color
            else
                dialog.vbw[idx].color = module.colorNoteHighlight
            end
        elseif not pressed then
            dialog.vbw[idx].color = module.defaultColor[idx]
        else
            dialog.vbw[idx].color = module.colorStepOn
        end
    end
end
