local function checkStartup(enableExtras, buildInfo, autoReload, savedPreferences, expectedMethod, expectedScale)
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
                    for key, value in pairs(savedPreferences or {}) do properties[key].value = value end
                end
                properties.load_from = function(_, path)
                    assert(path == "manifest.xml")
                    properties.BuildInfo.value = buildInfo
                end
                properties.property = function(_, key) return properties[key] end
                return properties
            end
        end},
    }

    dofile("main.lua")
    assert(_AUTO_RELOAD_DEBUG == autoReload, buildInfo)
    assert(tool.preferences.notePreview.value)
    assert(tool.preferences.phraseNotePreview.value)
    assert(tool.preferences.noNotePreviewDuringSongPlayback.value
        == (savedPreferences and savedPreferences.noNotePreviewDuringSongPlayback == true or false))
    assert(tool.preferences.resizeNotesFromLeftEdge.value == false)
    assert(tool.preferences.dragNewNoteMode.value == (savedPreferences and savedPreferences.dragNewNoteMode or 1))
    assert(tool.preferences.scaleHighlightingMethod.value == (expectedMethod or 1))
    assert(tool.preferences.manualScale.value == (expectedScale or 2))
    assert(menus["Pattern Editor:Edit with Simple Pianoroll ..."])
    assert(menus["Pattern Editor:Edit with Histogram ..."])
    assert(menus["Phrase Editor:Edit Phrase with Simple Pianoroll ..."])
    assert(menus["Phrase Grid:Edit Phrase with Simple Pianoroll ..."])
    assert(menus["Main Menu:Tools:Simple Pianoroll:Edit Selected Phrase ..."])
    assert(menus["Main Menu:Tools:Simple Pianoroll:Preferences ..."])
    local count = 0
    for _ in pairs(menus) do count = count + 1 end
    for _ in pairs(keys) do count = count + 1 end
    assert(count == (enableExtras and 29 or 24) + (autoReload and 1 or 0))
    assert((menus["Main Menu:Tools:Simple Pianoroll:Toggle Performance Recording"] ~= nil) == (autoReload == true))
end

checkStartup(false, "Dev", true)
checkStartup(true, "Dev · Installed: 2026-11-30 18:42:13 UTC", true)
checkStartup(false, "Dev · Build date: 2026-11-30 18:42 UTC, Commit: a123456", true)
checkStartup(false, "Beta · Build date: 2026-11-30 18:42 UTC, Commit: a123456", nil)
checkStartup(false, "Stable", nil)
checkStartup(false, "Stable", nil, {noNotePreviewDuringSongPlayback = true})
checkStartup(false, "Stable", nil, {dragNewNoteMode = 2})
checkStartup(false, "", nil)
checkStartup(false, "Stable", nil, {scaleHighlightingType = 4}, 2, 2)
checkStartup(false, "Stable", nil, {scaleHighlightingType = 5}, 3, 2)
checkStartup(false, "Stable", nil, {scaleHighlightingType = 7}, 1, 5)
checkStartup(false, "Stable", nil, {scaleHighlightingType = 5, scaleHighlightingMethod = 2, manualScale = 6}, 2, 6)
