local suites = {"startup", "pattern", "scale", "render", "histogram", "preview", "piano_keys", "session", "selection", "phrase", "song_view", "note_lane", "profiler", "sequencer"}
for _, suite in ipairs(suites) do
    io.write("Testing " .. suite .. " ... ")
    io.flush()
    dofile("tests/" .. suite .. ".lua")
    print("ok")
end
