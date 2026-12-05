return function(modules)
    local module = modules.geometry
    local host = modules.host
    local preferences = modules.settings.preferences

    module.stepOffset = 0
    module.horizontalPhase = 0
    module.selectionOutlineWidth = 2
    module.songView = require("pianoroll.song_view")(modules)
    local pitchCount = 120
    local foldedPitches, foldedIndices

    function module.foldedRows()
        return foldedPitches ~= nil
    end

    function module.shiftFoldedPitch(pitch, rows)
        local index = foldedIndices[pitch]
        if index then return foldedPitches[index + rows + 1] end
    end

    function module.foldedTransposeTarget(pitch, semitones, acceptsPitch)
        local direction = semitones > 0 and 1 or -1
        local limit = semitones > 0 and pitchCount - 1 or 0
        for candidate = pitch + semitones, limit, direction do
            if foldedIndices[candidate] and (not acceptsPitch or acceptsPitch(candidate)) then
                return candidate
            end
        end
    end

    function module.noteRowCount()
        return foldedPitches and #foldedPitches or pitchCount
    end

    function module.visibleNoteRows()
        return math.min(module.gridHeight, module.noteRowCount())
    end

    function module.noteRowTop(row)
        return (module.visibleNoteRows() - row) * module.gridStepSizeH
    end

    function module.pianoKeyRowTop(row)
        return module.noteRowTop(row) - 2
    end

    function module.pianoKeyRowAtY(y)
        local rows = module.visibleNoteRows()
        local offset = y - module.pianoKeyRowTop(rows)
        local row = rows - math.floor(offset / module.gridStepSizeH)
        if y < 0 then return math.max(row, rows + 1) end
        return row
    end

    function module.noteRowAtY(y)
        return module.visibleNoteRows() - y / module.gridStepSizeH + 1
    end

    function module.centerNoteViewport(pitch)
        local index = pitch
        if foldedPitches then
            index = 0
            for i = 2, #foldedPitches do
                if math.abs(foldedPitches[i] - pitch) >= math.abs(foldedPitches[index + 1] - pitch) then break end
                index = i - 1
            end
        end
        module.noteOffset = module.clamp(index - math.floor((module.visibleNoteRows() - 1) / 2),
            0, module.noteRowCount() - module.visibleNoteRows())
    end

    function module.setFoldPitches(pitches)
        if pitches == foldedPitches then return false end
        if pitches and foldedPitches and #pitches == #foldedPitches then
            local identical = true
            for i = 1, #pitches do
                if pitches[i] ~= foldedPitches[i] then
                    identical = false
                    break
                end
            end
            if identical then return false end
        end
        local center = module.gridOffset2NoteValue(math.ceil(module.visibleNoteRows() / 2))
        local indices
        if pitches then
            indices = {}
            for index, pitch in ipairs(pitches) do indices[pitch] = index - 1 end
        end
        foldedPitches, foldedIndices = pitches, indices
        module.centerNoteViewport(center)
        return true
    end

    function module.setFoldClasses(classes, extraPitches)
        local pitches
        if classes and next(classes) then
            pitches = {}
            for pitch = 0, pitchCount - 1 do
                if classes[pitch % 12] or (extraPitches and extraPitches[pitch]) then
                    pitches[#pitches + 1] = pitch
                end
            end
            if #pitches == pitchCount then pitches = nil end
        end
        return module.setFoldPitches(pitches)
    end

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

    function module.horizontalSpan()
        local span = module.gridWidth * preferences.gridXZoom.value
        return module.continuousHorizontalZoom and span or math.ceil(span)
    end

    function module.horizontalColumns()
        return math.ceil(module.horizontalPhase + module.horizontalSpan() - 1e-9)
    end

    function module.pixelsPerLine(width)
        return width / module.horizontalSpan()
    end

    -- Coordinates inside the viewport use zero-based lines relative to the integer step offset.
    function module.lineToX(line, pixelsPerLine, phase)
        return (line - (phase or module.horizontalPhase)) * pixelsPerLine
    end

    -- Native canvas origins are whole pixels. Snap both rasters to the same viewport pixel.
    function module.gridViewportPixel(pixelsPerLine)
        return math.floor((module.stepOffset + module.horizontalPhase) * pixelsPerLine + 0.5)
    end

    function module.gridRasterWindow(width, pixelsPerLine, viewport, direction, forwardReserve)
        local buffer = math.ceil(width / (4 * pixelsPerLine))
        local normalLines = 2 * buffer + 2
        local reserveLines = math.max(normalLines, forwardReserve and math.ceil(forwardReserve / pixelsPerLine) + 2 or 0)
        local left = direction == 1 and 1 or direction == -1 and reserveLines - 1 or buffer
        local offset = math.floor(viewport / pixelsPerLine) - left
        local pixel = math.floor(offset * pixelsPerLine + 0.5)
        local canvasWidth = width + math.ceil(reserveLines * pixelsPerLine)
        return {
            offset = offset, phase = pixel / pixelsPerLine - offset,
            pixel = pixel, lastPixel = pixel + canvasWidth, canvasWidth = canvasWidth,
            normalReserve = math.ceil(normalLines * pixelsPerLine),
        }
    end

    function module.noteStartDelay(volume, pan, delay, target)
        local columns = target.columns
        local tickDelay = 0
        if columns.volume_column_visible and volume >= 416 and volume <= 431 then
            tickDelay = volume - 416
        end
        if columns.panning_column_visible and pan >= 416 and pan <= 431 then
            tickDelay = pan - 416
        end
        local tickOffset = tickDelay > 0 and tickDelay < target.tpl
            and math.floor(256 / target.tpl * tickDelay) or 0
        return math.max(tickOffset, columns.delay_column_visible and delay or 0), tickOffset > 0
    end

    function module.xToLine(x, pixelsPerLine)
        return x / pixelsPerLine + module.horizontalPhase
    end

    function module.splitHorizontalStart(start, length)
        start = module.clamp(start, 0, math.max(0, length - module.horizontalSpan()))
        if not module.continuousHorizontalZoom then start = math.floor(start) end
        local whole = math.floor(start)
        module.horizontalPhase = start - whole
        return whole
    end

    function module.setHorizontalStart(start, length)
        module.stepOffset = module.splitHorizontalStart(start, length)
    end

    function module.resetHorizontalViewport()
        module.continuousHorizontalZoom = false
        module.horizontalPhase = 0
    end

    --calculate x-skip value for grid when zoom out, also align x value to grid when parameter is passsed
    function module.computeAlignedGridSkipX(x, lpb)
        local w = module.pixelsPerLine(module.gridStepSizeW * module.gridWidth)
        lpb = lpb or host.noteTarget().lpb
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
        local index = noteValue
        if foldedIndices then index = foldedIndices[noteValue] end
        if index == nil then return nil end
        local row = index - module.noteOffset + 1
        if (row >= 1 and row <= module.gridHeight) or allowOutside then
            return row
        end
        return nil
    end

    --convert grid y value to note value
    function module.gridOffset2NoteValue(y)
        local index = y + module.noteOffset - 1
        if foldedPitches then return foldedPitches[index + 1] end
        return index
    end
end
