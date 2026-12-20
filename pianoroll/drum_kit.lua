return function(requestRefresh)
    local instrument, cachedEditingPhrase, kit, dirty
    local observers = {}

    local function invalidate()
        dirty = true
        requestRefresh()
    end

    local function observe(observable)
        if observable and observable.add_notifier and not observers[observable] then
            observable:add_notifier(invalidate)
            observers[observable] = true
        end
    end

    local function detach()
        for observable in pairs(observers) do
            pcall(function() observable:remove_notifier(invalidate) end)
        end
        observers = {}
    end

    local function readKit(current, editingPhrase)
        if not editingPhrase then
            observe(current.phrase_playback_mode_observable)
            observe(current.phrases_observable)
            if current.phrase_playback_mode ~= renoise.Instrument.PHRASES_OFF and #current.phrases > 0 then return end
        end

        local mappings = current.sample_mappings
        if not mappings then return end
        local mappingChanges = current.sample_mappings_observable
        if type(mappingChanges) == "table" and not mappingChanges.add_notifier then
            for _, layerChanges in pairs(mappingChanges) do observe(layerChanges) end
        else
            observe(mappingChanges)
        end
        observe(current.samples_observable)
        local samples = current.samples or {}
        local sampleIndices = {}
        local sampleLabels = editingPhrase and {} or nil
        for index, sample in ipairs(samples) do
            sampleIndices[sample] = index
            if sampleLabels then
                observe(sample.name_observable)
                local name = sample.name
                sampleLabels[index - 1] = name and name ~= "" and name or ("Sample " .. index)
            end
        end
        local pitches, namesByPitch, usedSamples = {}, {}, {}
        local valid = true
        for _, mapping in ipairs(mappings[renoise.Instrument.LAYER_NOTE_ON] or {}) do
            observe(mapping.note_range_observable)
            observe(mapping.layer_observable)
            local sample = mapping.sample
            local range = mapping.note_range
            local pitch = range[1]
            if mapping.read_only or pitch ~= range[2] or not sample or usedSamples[sample] then
                valid = false
            else
                usedSamples[sample] = true
                if not sampleLabels then observe(sample.name_observable) end
                local pad = namesByPitch[pitch]
                if not pad then
                    pad = {names = {}, seen = {}}
                    namesByPitch[pitch] = pad
                    pitches[#pitches + 1] = pitch
                end
                local name = sample.name
                if not name or name == "" then
                    name = "Sample " .. (sampleIndices[sample] or pitch + 1)
                end
                if not pad.seen[name] then
                    pad.seen[name] = true
                    pad.names[#pad.names + 1] = name
                end
            end
        end
        if not valid or #pitches < 2 then return end
        table.sort(pitches)
        local labels = {}
        for pitch, pad in pairs(namesByPitch) do labels[pitch] = table.concat(pad.names, " / ") end
        return {pitches = pitches, labels = labels, sampleLabels = sampleLabels}
    end

    return function(current, editingPhrase)
        editingPhrase = editingPhrase == true
        if rawequal(current, instrument) and editingPhrase == cachedEditingPhrase and not dirty then return kit end
        detach()
        instrument, cachedEditingPhrase, dirty = current, editingPhrase, false
        kit = current and readKit(current, editingPhrase)
        return kit
    end
end
