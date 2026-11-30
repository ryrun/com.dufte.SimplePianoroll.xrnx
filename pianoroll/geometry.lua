return function(modules)
    local module = modules.geometry
    local host = modules.host
    local preferences = modules.settings.preferences
    local dialog = modules.dialog

    module.stepOffset = 0

    --force value between and inclusive min/max values, return lowerBound when value is nan
    function module.clamp(value, lowerBound, upperBound)
        if value ~= value then -- NaN check
            value = lowerBound
        end
        if lowerBound > upperBound then
            lowerBound, upperBound = upperBound, lowerBound
        end
        return math.max(lowerBound, math.min(upperBound, value))
    end

    --force value to be a multiple of y
    function module.snapDown(x, y)
        return math.floor(x / y) * y
    end

    --calc distance
    function module.calcDistance(x1, y1, x2, y2)
        return math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    end

    function module.maxHorizontalZoom(numberOfLines, gridWidth)
        gridWidth = gridWidth or module.gridWidth
        return math.min(math.max(1, numberOfLines / gridWidth), modules.settings.defaultPreferences.gridXZoomMax)
    end

    --calculate x-skip value for grid when zoom out, also align x value to grid when parameter is passsed
    function module.computeAlignedGridSkipX(x)
        local gW = math.ceil(module.gridWidth * preferences.gridXZoom.value)
        local w = dialog.vbw["canvas"].width / gW
        local lpb = host.noteTarget().lpb
        local minPx = module.gridStepSizeW * 0.8
        local skipX = 1

        while (w * skipX) < minPx do
            skipX = skipX * 2
        end

        local chosen = lpb
        for d = 1, lpb do
            if (lpb % d == 0) and (d >= skipX) then
                chosen = d
                break
            end
        end

        if x ~= nil then
            local xi = x - 1
            xi = xi - (xi % chosen)
            return xi + 1
        end
        return chosen
    end

    --convert note positon data into microsteps
    function module.getMicroStepValue(line, dly, len, end_dly)
        local v = line * 0x100
        if type(dly) == "number" then
            v = v + dly
        end
        if type(len) == "number" then
            local l = (len - 1 + line) * 0x100
            if type(end_dly) == "number" then
                l = l + end_dly
            end
            return l - v
        end
        return v
    end

    --find nearest values
    function module.findNearestMicroStepValue(currentval, add, array)
        local v
        local val = currentval + add
        local steps = math.floor((currentval + add) / 0x100)
        val = val - (steps * 0x100)
        for key in pairs(array) do
            if not v then
                v = array[key]
            else
                if math.abs(val - array[key]) < math.abs(val - v) then
                    v = array[key]
                end
                if math.abs(val - -(array[key])) < math.abs(val - v) then
                    v = -array[key]
                end
            end
        end
        v = v - currentval
        v = v + (steps * 0x100)
        return v
    end

    --for the line index calculate the correct bar index
    function module.calculateBarBeat(line, returnbeat, lpb)
        local math_ceil = math.ceil
        if not lpb then
            lpb = host.noteTarget().lpb
        end
        if returnbeat == true then
            return math_ceil((line - lpb) / lpb) % 4 + 1
        end
        return math_ceil((line - (lpb * 4)) / (lpb * 4)) + 1
    end

    --convert the note value to a grid y position
    function module.noteValue2GridRowOffset(noteValue, allowOutside)
        noteValue = noteValue + (-module.noteOffset) + 1
        if (noteValue >= 1 and noteValue <= module.gridHeight) or allowOutside then
            return noteValue
        end
        return nil
    end

    --convert grid y value to note value
    function module.gridOffset2NoteValue(y)
        return y + module.noteOffset - 1
    end
end
