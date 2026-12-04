return function(modules)
    local host = modules.host
    local dialog = modules.dialog
    local geometry = modules.geometry
    local preferences = modules.settings.preferences
    local session = modules.session
    local module = {}
    local profiler = modules.profiler
    local binding, rendered

    local function clearBinding()
        if not binding then return end
        local previous = binding
        binding = nil
        for _, detach in ipairs(previous.detach) do pcall(detach) end
    end

    local function collectSegments(patternTrack, track, stepOffset, stepCount, mirror)
        local segments, rows = {}, {}
        local bottom, top
        local firstVisibleStep = math.max(0, -stepOffset)
        if patternTrack.is_empty or firstVisibleStep >= stepCount then return segments end

        local function addSegment(pitch, first, last)
            local row = rows[pitch]
            if row == nil then
                local offset = geometry.noteValue2GridRowOffset(pitch, true)
                row = offset and offset + geometry.noteOffset or false
                rows[pitch] = row
            end
            if not row then return end
            segments[#segments + 1] = {row = row, first = first, last = last}
            bottom = bottom and math.min(bottom, row) or row
            top = top and math.max(top, row) or row
        end

        local function addPitch(pitch, first, last)
            if not pitch or first == last then return end
            if mirror then
                for octavePitch = pitch % 12, 119, 12 do addSegment(octavePitch, first, last) end
            else
                addSegment(pitch, first, last)
            end
        end

        local lines = patternTrack.lines
        for column = 1, track.visible_note_columns do
            if not track:column_is_muted(column) then
                local activePitch
                for line = stepOffset, 1, -1 do
                    local pitch = lines[line]:note_column(column).note_value
                    if pitch < 120 then activePitch = pitch end
                    if pitch <= 120 then break end
                end

                local first = firstVisibleStep
                for step = firstVisibleStep, stepCount - 1 do
                    local pitch = lines[stepOffset + step + 1]:note_column(column).note_value
                    if pitch <= 120 and pitch ~= activePitch then
                        addPitch(activePitch, first, step)
                        activePitch = pitch < 120 and pitch or nil
                        first = step
                    end
                end
                addPitch(activePitch, first, stepCount)
            end
        end
        return segments, bottom, top
    end

    function module.reset()
        clearBinding()
        local canvas = dialog.vbw and dialog.vbw.canvas_ghosttrack
        if canvas and (rendered or canvas.visible) then canvas.visible = false end
        rendered = nil
        session.refreshStates.updateGhostTrackCanvas = false
    end

    local function bind(song, patternIndex, trackIndex, track)
        clearBinding()
        local current = {song = song, patternIndex = patternIndex, trackIndex = trackIndex, detach = {}}
        binding = current

        local function invalidate()
            if binding == current then session.refreshStates.updateGhostTrackCanvas = true end
        end

        local function invalidateBinding()
            if binding ~= current then return end
            current.stale = true
            invalidate()
        end

        local function observe(observable, callback)
            observable:add_notifier(callback)
            current.detach[#current.detach + 1] = function() observable:remove_notifier(callback) end
        end

        observe(song.tracks_observable, invalidateBinding)
        observe(song.patterns_observable, invalidateBinding)
        observe(track.visible_note_columns_observable, invalidate)
        for column = 1, track.max_note_columns do observe(track:column_is_muted_observable(column), invalidate) end

        local index, visited = patternIndex, {}
        while index > 0 and not visited[index] do
            local pattern = song.patterns[index]
            if not pattern then break end
            visited[index] = true
            local patternTrack = pattern:track(trackIndex)
            observe(patternTrack.alias_pattern_index_observable, invalidateBinding)
            if index ~= patternIndex then
                local function onSourceLine(pos)
                    if pos.track == trackIndex then invalidate() end
                end
                pattern:add_line_notifier(onSourceLine)
                current.detach[#current.detach + 1] = function() pattern:remove_line_notifier(onSourceLine) end
                observe(pattern.number_of_lines_observable, invalidate)
            end
            index = patternTrack.alias_pattern_index
        end
    end

    function module.refresh(trackIndex, track)
        if not track then
            module.reset()
            return
        end
        local song = host.song
        local patternIndex = song.selected_pattern_index
        if not binding or binding.stale or not rawequal(binding.song, song)
            or binding.patternIndex ~= patternIndex or binding.trackIndex ~= trackIndex then
            bind(song, patternIndex, trackIndex, track)
        end

        local canvas = dialog.vbw.canvas_ghosttrack
        local steps = song.selected_pattern.number_of_lines
        local noteOffset = geometry.noteOffset
        local visibleTop = noteOffset + geometry.visibleNoteRows()
        local width = geometry.gridWidth * geometry.gridStepSizeW
        local pixelsPerLine = geometry.pixelsPerLine(width)
        local viewport = geometry.gridViewportPixel(pixelsPerLine)
        local mirror = preferences.mirroringGhostTrack.value
        local redraw = session.refreshStates.updateGhostTrackCanvas or not (rendered and rendered.binding == binding
            and rawequal(rendered.canvas, canvas) and rendered.steps == steps and rendered.width == width
            and rendered.scale == pixelsPerLine and rendered.mirror == mirror
            and viewport >= rendered.pixel and viewport + width <= rendered.lastPixel)
        if redraw then
            local window = geometry.gridRasterWindow(width, pixelsPerLine, viewport)
            local gridColumns = math.ceil(window.phase + window.canvasWidth / pixelsPerLine)
            local stepCount = math.max(0, math.min(steps - window.offset, gridColumns))
            local segments, bottom, top = collectSegments(song.selected_pattern:track(trackIndex), track,
                window.offset, stepCount, mirror)
            local shown = rendered and rawequal(rendered.canvas, canvas) and rendered.shown or false
            rendered = window
            rendered.binding, rendered.canvas, rendered.steps = binding, canvas, steps
            rendered.width, rendered.scale, rendered.mirror = width, pixelsPerLine, mirror
            rendered.segments, rendered.bottom, rendered.top, rendered.shown = segments, bottom, top, shown
            session.refreshStates.updateGhostTrackCanvas = false
        end

        local visible = rendered.top ~= nil and noteOffset < rendered.top and visibleTop >= rendered.bottom
        if not visible and rendered.shown then
            canvas.visible = false
            rendered.shown = false
        end
        if rendered.top then
            local y = (visibleTop - rendered.top) * geometry.gridStepSizeH
            local x = rendered.pixel - viewport
            if not canvas.origin or canvas.origin.y ~= y or canvas.origin.x ~= x then
                canvas.origin = {x = x, y = y}
                if profiler and profiler.active then profiler.count("canvas.move.ghost") end
            end
            if redraw then
                local height = (rendered.top - rendered.bottom + 1) * geometry.gridStepSizeH
                if canvas.width ~= rendered.canvasWidth then canvas.width = rendered.canvasWidth end
                if canvas.height ~= height then canvas.height = height end
                if profiler and profiler.active then profiler.count("canvas.update.ghost") end
                canvas:update()
            end
        end
        if visible and not rendered.shown then
            canvas.visible = true
            rendered.shown = true
        end
    end

    function module.render(context)
        if not rendered or not rendered.top then return end
        local width = rendered.scale
        local height = geometry.gridStepSizeH
        context.fill_color = {255, 255, 255, 100}
        context:begin_path()
        for _, segment in ipairs(rendered.segments) do
            local xStart = geometry.lineToX(segment.first, width, rendered.phase)
            local xEnd = geometry.lineToX(segment.last, width, rendered.phase)
            local y = (rendered.top - segment.row) * height
            context:move_to(xStart, y)
            context:line_to(xEnd, y)
            context:line_to(xEnd, y + height)
            context:line_to(xStart, y + height)
        end
        context:fill()
    end

    return module
end
