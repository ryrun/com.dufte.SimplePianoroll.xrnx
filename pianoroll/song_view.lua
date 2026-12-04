return function(modules)
    local host, geometry, settings = modules.host, modules.geometry, modules.settings
    local prefs = settings.preferences
    local view = {start = 0, total = 0, slots = {}}
    local song, active, layoutDirty
    local layoutObservers, previews = {}, {}

    function view.enabled()
        return prefs.songSequenceView and prefs.songSequenceView.value and not host.phraseContext
    end

    local function requestRefresh()
        local states = modules.session.refreshStates
        if modules.profiler and modules.profiler.active then modules.profiler.count("grid.invalidate.song_view") end
        states.refreshPianoRollNeeded = true
        states.updateGridCanvas = true
        states.refreshTimeline = true
    end

    local function detach(observers)
        for _, remove in ipairs(observers) do pcall(remove) end
    end

    local function observe(observers, observable, callback)
        observable:add_notifier(callback)
        observers[#observers + 1] = function() observable:remove_notifier(callback) end
    end

    function view.invalidatePreviews()
        for index, preview in pairs(previews) do
            detach(preview.observers)
            previews[index] = nil
        end
    end

    function view.reset()
        detach(layoutObservers)
        layoutObservers = {}
        view.invalidatePreviews()
        view.start, view.total, view.slots = 0, 0, {}
        song, active, layoutDirty = nil, nil, true
    end

    local function invalidateLayout()
        layoutDirty = true
        requestRefresh()
    end

    local function buildLayout()
        detach(layoutObservers)
        layoutObservers = {}
        view.invalidatePreviews()
        local slots, watched, start = {}, {}, 0
        for index, patternIndex in ipairs(song.sequencer.pattern_sequence) do
            local pattern = song.patterns[patternIndex]
            local length = pattern.number_of_lines
            slots[index] = {index = index, patternIndex = patternIndex, start = start, length = length}
            start = start + length
            if not watched[patternIndex] then
                observe(layoutObservers, pattern.number_of_lines_observable, invalidateLayout)
                watched[patternIndex] = true
            end
        end
        observe(layoutObservers, song.sequencer.pattern_sequence_observable, invalidateLayout)
        observe(layoutObservers, song.patterns_observable, invalidateLayout)
        view.slots, view.total = slots, start
        layoutDirty = false
    end

    function view.activeSlot()
        return view.slots[host.song.selected_sequence_index]
    end

    function view.visibleLines()
        return geometry.horizontalColumns()
    end

    function view.viewportStart()
        return view.start + geometry.horizontalPhase
    end

    function view.setStart(start)
        view.start = geometry.splitHorizontalStart(start, view.total)
        local slot = view.activeSlot()
        if slot then geometry.stepOffset = view.start - slot.start end
    end

    function view.sync()
        if not rawequal(song, host.song) then
            view.reset()
            song = host.song
        end
        local oldSlot = active and view.slots[active]
        if layoutDirty then buildLayout() end
        local slot = view.activeSlot()
        if not slot then return end
        local start = view.viewportStart()
        if not oldSlot then
            start = slot.start + math.max(0, geometry.stepOffset)
        elseif slot.index ~= oldSlot.index then
            if slot.start >= start + geometry.horizontalSpan() or slot.start + slot.length <= start then
                start = slot.start
            end
        elseif slot.start ~= oldSlot.start then
            start = start + slot.start - oldSlot.start
        end
        active = slot.index
        view.setStart(start)
    end

    function view.slotAt(position)
        local first, last = 1, #view.slots
        while first <= last do
            local middle = math.floor((first + last) / 2)
            local slot = view.slots[middle]
            if position < slot.start then
                last = middle - 1
            elseif position >= slot.start + slot.length then
                first = middle + 1
            else
                return slot
            end
        end
    end

    function view.activateAt(position)
        local slot = view.slotAt(position)
        if not slot or slot.index == host.song.selected_sequence_index then return false end
        if host.song.transport.playing then modules.session.pauseFollowPlayerWhileEditing(true) end
        host.song.selected_sequence_index = slot.index
        view.sync()
        modules.editor.jumpToNoteInPattern(position - slot.start + 1, true)
        requestRefresh()
        return true
    end

    function view.visibleSlots(start, finish)
        local slots = {}
        local first = view.slotAt(math.max(0, start or view.start))
        if not first then return slots end
        finish = finish or view.viewportStart() + geometry.horizontalSpan()
        for index = first.index, #view.slots do
            local slot = view.slots[index]
            if slot.start >= finish then break end
            slots[#slots + 1] = slot
        end
        return slots
    end

    function view.hasVisibleNeighbors()
        local slot = view.activeSlot()
        local start = view.viewportStart()
        return slot and (start < slot.start
            or math.min(start + geometry.horizontalSpan(), view.total) > slot.start + slot.length)
    end

    function view.positionAtX(x, width, fractional)
        if x < 0 or x >= width then return end
        local position = view.start + geometry.xToLine(x, geometry.pixelsPerLine(width))
        return fractional and position or math.floor(position)
    end

    function view.dragScrollStart(x, width)
        local slot = view.activeSlot()
        if not slot then return end
        local start = view.viewportStart()
        if x < 0 and start > slot.start then return math.max(slot.start, start - 1) end
        local lastStart = slot.start + slot.length - geometry.horizontalSpan()
        if x >= width and start < lastStart then
            return math.min(lastStart, start + 1)
        end
    end

    local function watchPreview(entry, index, trackIndex)
        local visited = {}
        local function invalidate()
            entry.dirty = true
            requestRefresh()
        end
        local function rebind()
            entry.stale = true
            invalidate()
        end
        while index > 0 and not visited[index] do
            visited[index] = true
            local pattern = song.patterns[index]
            if not pattern then break end
            local track = pattern:track(trackIndex)
            local function onLine(pos)
                if pos.track == trackIndex then invalidate() end
            end
            pattern:add_line_notifier(onLine)
            entry.observers[#entry.observers + 1] = function() pattern:remove_line_notifier(onLine) end
            observe(entry.observers, track.alias_pattern_index_observable, rebind)
            observe(entry.observers, pattern.number_of_lines_observable, invalidate)
            index = track.alias_pattern_index
        end
    end

    local function previewColumns()
        local track = song.selected_track
        local columns = track.visible_note_columns
        local muteMask = 0
        for column = 1, columns do
            if track:column_is_muted(column) then muteMask = muteMask + 2 ^ (column - 1) end
        end
        return columns, muteMask
    end

    local function loadPreview(index, range, columns, muteMask)
        local selectedTrack = song.selected_track_index
        local entry = previews[index]
        if entry and (entry.track ~= selectedTrack or entry.stale) then
            detach(entry.observers)
            entry = nil
        end
        if not entry then
            entry = {track = selectedTrack, observers = {}, dirty = true}
            previews[index] = entry
            watchPreview(entry, index, selectedTrack)
        end
        if entry.dirty or entry.columns ~= columns or entry.muteMask ~= muteMask
            or range.first < entry.range.first or range.last > entry.range.last then
            local pattern = song.patterns[index]
            local target = {sequence = pattern:track(selectedTrack), columns = song.selected_track,
                numberOfLines = pattern.number_of_lines}
            local notes, _, _, instrument = modules.pattern.readPatternNotes(song, 0, {}, nil, target, range)
            entry.notes, entry.instrument = notes, instrument
            entry.range = range
            entry.columns, entry.muteMask, entry.dirty = columns, muteMask, false
            modules.session.refreshStates.updateGridCanvas = true
        end
        return entry
    end

    function view.scrubNotes(slot)
        local entry = loadPreview(slot.patternIndex, {first = 1, last = slot.length}, previewColumns())
        return entry.notes, entry.instrument
    end

    function view.refreshPreviews(start, finish, slots)
        local columns, muteMask = previewColumns()
        local visible = {}
        local firstLine = start and math.floor(start) or view.start
        local lastLine = finish and math.ceil(finish) or view.start + view.visibleLines()
        for _, slot in ipairs(slots or view.visibleSlots()) do
            if slot.index ~= active then
                local first = math.max(1, firstLine - slot.start + 1)
                local last = math.min(slot.length, lastLine - slot.start)
                local previous = visible[slot.patternIndex]
                visible[slot.patternIndex] = {first = previous and math.min(first, previous.first) or first,
                    last = previous and math.max(last, previous.last) or last}
            end
        end
        local activeSlot = view.activeSlot()
        local scrubbedPattern = modules.mouse.songScrubActive() and activeSlot and activeSlot.patternIndex
        for index, entry in pairs(previews) do
            if not visible[index] and index ~= scrubbedPattern then
                detach(entry.observers)
                previews[index] = nil
            end
        end
        for index, range in pairs(visible) do
            loadPreview(index, range, columns, muteMask)
        end
    end

    function view.previewNotes(slot)
        local entry = previews[slot.patternIndex]
        return entry and entry.notes or {}
    end

    return view
end
