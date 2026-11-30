local modules = {geometry = {}, histogramValues = {}, settings = {}, dialog = {}, host = {}}
require("pianoroll.geometry")(modules)
require("pianoroll.histogram_values")(modules)

local notes = {
    {line = 1, vel = 255, pan = 255, dly = 0, note = 60},
    {line = 2, vel = 64, pan = 32, dly = 255, note = 67},
}
local options = {mode = 1, pitchmode = 1, asctype = 1, ascgroup = false, asc = 0, chaos = 0, scale = 1, offset = 0}
local random = {-0.25, 0.25}
local calculate = modules.histogramValues.calculateHistogram
local expected = {{255, 64}, {255, 32}, {0, 255}, {60, 67}}
for mode, values in ipairs(expected) do
    options.mode = mode
    local bars, result = calculate(notes, options, random)
    assert(result[1] == values[1] and result[2] == values[2])
    local count = 0
    for _, bar in ipairs(bars) do count = count + bar end
    assert(count == #notes)
end
options.mode = 4
options.chaos = 0.2
local _, first = calculate(notes, options, random)
local _, second = calculate(notes, options, random)
assert(first[1] < 60 and first[2] > 67)
assert(first[1] == second[1] and first[2] == second[2])
