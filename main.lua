-- Create one set of modules for this tool instance. Callbacks may reference
-- modules whose initialization runs later in this list.
local modules = {}
local initializers = {
    { "host", require("pianoroll.host") },
    { "music", require("pianoroll.music") },
    { "settings", require("pianoroll.preferences") },
    { "auxiliaryUi", require("pianoroll.ui.auxiliary") },
    { "actions", require("pianoroll.actions") },
    { "chordStamping", require("pianoroll.chord_stamping") },
    { "commands", require("pianoroll.commands") },
    { "editor", require("pianoroll.editor") },
    { "extraTools", require("pianoroll.extra_tools") },
    { "geometry", require("pianoroll.geometry") },
    { "histogram", require("pianoroll.histogram") },
    { "histogramValues", require("pianoroll.histogram_values") },
    { "input", require("pianoroll.input") },
    { "mouse", require("pianoroll.mouse") },
    { "noteBrush", require("pianoroll.note_brush") },
    { "pattern", require("pianoroll.pattern") },
    { "preview", require("pianoroll.preview") },
    { "profiler", require("pianoroll.profiler") },
    { "scale", require("pianoroll.scale") },
    { "selection", require("pianoroll.selection") },
    { "sequencer", require("pianoroll.sequencer") },
    { "sequencing", require("pianoroll.sequencing") },
    { "session", require("pianoroll.session") },
    { "colors", require("pianoroll.ui.colors") },
    { "controls", require("pianoroll.ui.controls") },
    { "dialog", require("pianoroll.ui.dialog") },
    { "grid", require("pianoroll.ui.grid") },
    { "penDialog", require("pianoroll.ui.pen_dialog") },
    { "preferencesDialog", require("pianoroll.ui.preferences_dialog") },
    { "scaleDialog", require("pianoroll.ui.scale_dialog") },
    { "sequencerDialog", require("pianoroll.ui.sequencer_dialog") },
    { "timeline", require("pianoroll.ui.timeline") },
    { "toolbar", require("pianoroll.ui.toolbar") },
    { "toolPanel", require("pianoroll.ui.tool_panel") },
    { "noteLane", require("pianoroll.ui.note_lane") },
}
for _, entry in ipairs(initializers) do
    modules[entry[1]] = {}
end
for _, entry in ipairs(initializers) do
    local initialize = entry[2]
    initialize(modules)
end

local buildInfo = modules.host.manifest:property("BuildInfo").value
modules.host.isDevelopmentBuild = buildInfo == "Dev" or buildInfo:match("^Dev · ") ~= nil
_AUTO_RELOAD_DEBUG = modules.host.isDevelopmentBuild or nil

modules.commands.registerCommands()
modules.extraTools.registerExtraTools()
if modules.host.isDevelopmentBuild then modules.profiler.register() end
