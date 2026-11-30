return function(modules)
    local geometry = modules.geometry
    local module = modules.histogramValues

    function module.calculateHistogram(noteSelection, options, randomHistogramValues, noteInScale, noteIndexInScale)
        local max = 128
        local min = 0
        local val = 0
        local oldval
        local maxVal = 0
        local midVal
        local minVal = 99999
        local values = {}
        local notevalue = {}
        local newnotevalue = {}
        local index
        local groupsmember = {}
        local groupindex
        local groups = {}
        --fill values with empty
        for i = 1, 100 do
            values[i] = 0
        end
        if #noteSelection > 0 then
            --fill value table
            for i = 1, #noteSelection do
                if options.mode == 1 then
                    val = noteSelection[i].vel
                    max = 0x80
                    min = 1
                    if val == 255 then
                        val = max
                    end
                elseif options.mode == 2 then
                    val = noteSelection[i].pan
                    if val == 255 then
                        val = 0x40
                    end
                    max = 0x80
                elseif options.mode == 3 then
                    val = noteSelection[i].dly
                    max = 0xff
                elseif options.mode == 4 then
                    val = noteSelection[i].note
                    max = 119
                end
                notevalue[i] = val
                --only calculate min / max, when value is in range
                if val >= min and val <= max then
                    maxVal = math.max(maxVal, val)
                    minVal = math.min(minVal, val)
                end
            end
            midVal = (minVal + maxVal) / 2
            for i = 1, #noteSelection do
                if options.asctype == 2 then
                    groupindex = noteSelection[i].line
                else
                    groupindex = noteSelection[i].note
                end
                if groups[groupindex] == nil then
                    groups[groupindex] = 1
                    groupsmember[groupindex] = 0
                else
                    groups[groupindex] = groups[groupindex] + 1
                end
            end
            --change values by scale
            for i = 1, #noteSelection do
                val = notevalue[i]
                if options.mode >= 3 or (val >= min and val <= max) then
                    oldval = val
                    --apply ascending
                    if options.ascgroup then
                        if options.asctype == 2 then
                            groupindex = noteSelection[i].line
                        else
                            groupindex = noteSelection[i].note
                        end
                        groupsmember[groupindex] = groupsmember[groupindex] + 1
                        if groupsmember[groupindex] > 1 then
                            val = val +
                                (max / (groups[groupindex] - 1) * (groupsmember[groupindex] - 1)) *
                                options.asc
                        end
                    else
                        if i > 1 then
                            val = val + (max / (#noteSelection - 1) * (i - 1)) * options.asc
                        end
                    end
                    --apply chaos
                    val = val + (
                        randomHistogramValues[i] *
                        max *
                        options.chaos
                    )
                    --apply scale
                    val = val + ((options.scale - 1) * (val - midVal))
                    --apply offset
                    val = val + (max * options.offset)
                    --round value
                    val = math.floor(val + 0.5)
                    --pitch correction
                    if options.mode == 4 and options.pitchmode > 1 then
                        --force in scale
                        if not noteInScale(val) then
                            if val > oldval then
                                val = val + 1
                            else
                                val = val - 1
                            end
                        end
                        --force in pentatonic
                        if options.pitchmode == 3 then
                            if noteIndexInScale(val) == 5 then
                                val = val - 1
                            elseif noteIndexInScale(val) == 11 then
                                val = val + 1
                            end
                        end
                    end
                    --clamp value
                    val = geometry.clamp(val, min, max)
                    index = geometry.clamp(math.floor(#values / max * val), 1, #values)
                    values[index] = values[index] + 1
                    if options.mode == 1 and val == 0x80 or options.mode == 2 and val == 0x40 then
                        val = 255
                    end
                    newnotevalue[i] = val
                else
                    newnotevalue[i] = val
                end
            end
        end
        return values, newnotevalue, min, max
    end
end
