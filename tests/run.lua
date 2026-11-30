local suites = {"startup", "pattern", "render", "histogram", "preview", "session"}
for _, suite in ipairs(suites) do
    io.write("Testing " .. suite .. " ... ")
    io.flush()
    dofile("tests/" .. suite .. ".lua")
    print("ok")
end
