-- Run with dofile("/absolute/path/to/tests/canvas_perf_poc.lua") in Renoise's Scripting Terminal.
local vb = renoise.ViewBuilder()
local app, tool = renoise.app(), renoise.tool()
local width, height, viewportWidth, viewportHeight = 1568, 810, 1024, 630
local cases = {"Individual rectangles", "Individual strokes", "Batched strokes", "Batched fills", "Hard-stop gradient"}
local selected, pending, samples, dialog = 1, false, nil, nil
local canvas, overlay
local renders, overlayRenders = 0, 0
local sampleCount = 30
local baseColor, minorColor, majorColor = {43, 48, 54}, {34, 39, 43}, {25, 30, 34}
local clear = {0, 0, 0, 0}

local function finish()
    local values = samples
    samples, pending = nil, false
    if not values or #values ~= sampleCount then return end
    table.sort(values)
    local total = 0
    for _, value in ipairs(values) do total = total + value end
    print(string.format("Canvas PoC | %s | Renoise %s | %s | %dx%d view px | os.clock ms",
        os.platform and os.platform() or "unknown", renoise.RENOISE_VERSION, cases[selected], width, height))
    print(string.format("n=%d total=%.3f median=%.3f p95=%.3f max=%.3f",
        #values, total, (values[15] + values[16]) / 2, values[math.ceil(#values * 0.95)], values[#values]))
end

local function drawLines(context, horizontal, first, step, color)
    local limit = horizontal and height or width
    local length = horizontal and width or height
    local mode = selected
    if mode == 5 then
        context:set_fill_linear_gradient(0, 0, horizontal and 0 or width, horizontal and height or 0)
        for pos = first, limit - 1, step do
            local start, stop = pos / limit, (pos + 1) / limit
            context:add_fill_color_stop(start, clear)
            context:add_fill_color_stop(start, color)
            context:add_fill_color_stop(stop, color)
            context:add_fill_color_stop(stop, clear)
        end
        context:fill_rect(0, 0, width, height)
    elseif mode == 2 or mode == 3 then
        context.stroke_color = color
        if mode == 3 then context:begin_path() end
        for pos = first, limit - 1, step do
            if mode == 2 then context:begin_path() end
            context:move_to(horizontal and 0 or pos, horizontal and pos or 0)
            context:line_to(horizontal and length or pos, horizontal and pos or length)
            if mode == 2 then context:stroke() end
        end
        if mode == 3 then context:stroke() end
    else
        context.fill_color = color
        if mode == 4 then context:begin_path() end
        for pos = first, limit - 1, step do
            local x, y = horizontal and 0 or pos, horizontal and pos or 0
            local w, h = horizontal and width or 1, horizontal and 1 or height
            if mode == 4 then context:rect(x, y, w, h) else context:fill_rect(x, y, w, h) end
        end
        if mode == 4 then context:fill() end
    end
end

local function render(context)
    renders = renders + 1
    local before = samples and pending and os.clock()
    context.fill_color = baseColor
    context:fill_rect(0, 0, width, height)
    drawLines(context, true, 0, 15, minorColor)
    drawLines(context, false, 0, 16, minorColor)
    drawLines(context, false, 0, 64, majorColor)
    context.fill_color = {0, 0, 0, 38}
    for x = 256, width - 1, 512 do context:fill_rect(x, 0, math.min(256, width - x), height) end
    if before then
        pending = false
        samples[#samples + 1] = (os.clock() - before) * 1000
        if #samples == sampleCount then finish() end
    end
end

local function requestFrame()
    if not dialog.visible or not samples then
        tool.app_idle_observable:remove_notifier(requestFrame)
    elseif not pending then
        pending = true
        canvas:update()
    end
end

canvas = vb:canvas {width = width, height = height, mode = "plain", render = render}
overlay = vb:canvas {
    width = width, height = height, mode = "transparent", visible = false,
    render = function(context)
        overlayRenders = overlayRenders + 1
        context.fill_color = {170, 190, 220, 100}
        context:fill_rect(64, 64, width - 128, 2)
    end,
}
local lastMoveRenders, lastMoveOverlayRenders = renders, overlayRenders
dialog = app:show_custom_dialog("Renoise Canvas Performance PoC", vb:column {
    margin = 4,
    vb:row {
        vb:popup {items = cases, value = 1, notifier = function(value)
            if samples then finish() end
            selected = value
            canvas:update()
        end},
        vb:button {text = "Measure 30 renders", notifier = function()
            if samples then return end
            samples, pending = {}, false
            if not tool.app_idle_observable:has_notifier(requestFrame) then
                tool.app_idle_observable:add_notifier(requestFrame)
            end
        end},
        vb:checkbox {value = false, notifier = function(value) overlay.visible = value end},
        vb:text {text = "Transparent overlay"},
    },
    vb:stack {width = viewportWidth, height = viewportHeight, autosize = false, canvas, overlay},
    vb:row {
        vb:slider {width = 600, min = 0, max = width - viewportWidth, value = 0, notifier = function(value)
            if samples then return end
            local x = -math.floor(value + 0.5)
            canvas.origin = {x = x, y = 0}
            overlay.origin = {x = x, y = 0}
        end},
        vb:button {text = "Print render counts", notifier = function()
            print(string.format("Canvas PoC | canvas callbacks since last check: %d; overlay callbacks: %d; overlay visible: %s",
                renders - lastMoveRenders, overlayRenders - lastMoveOverlayRenders, tostring(overlay.visible)))
            lastMoveRenders, lastMoveOverlayRenders = renders, overlayRenders
        end},
    },
})
return dialog
