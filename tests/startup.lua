local function checkStartup(enableExtras)
    local menus, keys = {}, {}
    local tool = {}
    function tool:add_menu_entry(entry)
        assert(not menus[entry.name], entry.name)
        assert(type(entry.invoke) == "function")
        menus[entry.name] = entry
    end
    function tool:add_keybinding(entry)
        assert(not keys[entry.name], entry.name)
        assert(type(entry.invoke) == "function")
        keys[entry.name] = entry
    end
    local app = {}
    renoise = {
        app = function() return app end,
        tool = function() return tool end,
        ViewBuilder = function() return {views = {}} end,
        Document = {create = function(name)
            return function(fields)
                local properties = {}
                for key, value in pairs(fields) do properties[key] = {value = value} end
                if name == "ScriptingToolPreferences" then
                    properties.enableAdditionalSampleToolsContextMenu.value = enableExtras
                end
                properties.load_from = function(_, path) assert(path == "manifest.xml") end
                return properties
            end
        end},
    }

    dofile("main.lua")
    assert(tool.preferences.notePreview.value)
    assert(menus["Pattern Editor:Edit with Simple Pianoroll ..."])
    assert(menus["Pattern Editor:Edit with Histogram ..."])
    assert(menus["Main Menu:Tools:Simple Pianoroll:Preferences ..."])
    local count = 0
    for _ in pairs(menus) do count = count + 1 end
    for _ in pairs(keys) do count = count + 1 end
    assert(count == (enableExtras and 26 or 21))
end

checkStartup(false)
checkStartup(true)
