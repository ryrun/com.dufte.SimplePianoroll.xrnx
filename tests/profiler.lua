local originalRenoise = renoise
renoise = {RENOISE_VERSION = "test"}
local tick, reads = 0, 0
local modules = {
    profiler = {},
    host = {canEditNotes = function() return false end, manifest = {property = function() return {value = "Dev"} end}},
    dialog = {}, geometry = {}, grid = {},
    settings = {preferences = {showNoteLane = {value = false}}},
}
require("pianoroll.profiler")(modules, function()
    reads = reads + 1
    return tick
end)
local profiler = modules.profiler
local callback = profiler.wrap("lua.read_notes", function(ms, arg)
    tick = tick + ms / 1000
    return arg, nil, ms, false
end)
local a, b, c, d = callback(9, "notes")
assert(a == "notes" and b == nil and c == 9 and d == false and reads == 0)
profiler.count("ignored")
assert(profiler.stop() == nil)
profiler.start()
callback(1)
callback(2)
callback(6)
profiler.start() -- An active recording cannot be accidentally replaced.
profiler.count("canvas.update.grid")
profiler.count("canvas.move.grid")
profiler.count("canvas.move.grid")
profiler.wrap("canvas.render.grid", function() end)()
assert(not pcall(profiler.wrap("failed", function() error("simulated callback failure") end)))
local report = profiler.stop()
assert(not profiler.active and reads == 9)
assert(report:find("Renoise=test; build=Dev", 1, true))
assert(report:find("lua.read_notes: n=3 total=9.000 median=2.000 p95=6.000 max=6.000 sampled=3", 1, true))
assert(report:find("canvas.render.grid: n=1", 1, true))
assert(report:find("canvas.move.grid: 2", 1, true) and report:find("canvas.update.grid: 1", 1, true))
assert(report:find("canvas.update.grid: 1", 1, true) < report:find("Section durations", 1, true))
assert(not report:find("ignored", 1, true))
assert(not report:find("failed", 1, true))

profiler.start()
for index = 1, 2050 do callback(index == 1 and 9 or 1) end
report = profiler.stop()
assert(report:find("lua.read_notes: n=2050 total=2058.000 median=1.000 p95=1.000 max=9.000 sampled=2048", 1, true))
assert(not report:find("canvas.move.grid", 1, true))
renoise = originalRenoise
