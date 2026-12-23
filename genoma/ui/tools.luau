--!strict
-- The cells over the picture: the tools at the foot, what is done with the
-- result at the top right, and what is said.
local g = require("@genoma")
local look = require("ui/look")
local ui = require("ui/controls")
local doc = require("core/doc")
local marks = require("ui/marks")
local canvas = require("ui/canvas")

local M = {}

M.TOOLS = {
    { key = "select", name = "Select and move", letter = "v" },
    { key = "crop", name = "Crop", letter = "c" },
    { key = "arrow", name = "Arrow", letter = "a" },
    { key = "rect", name = "Rectangle", letter = "r" },
    { key = "pen", name = "Pen", letter = "p" },
    { key = "marker", name = "Highlighter", letter = "h" },
    { key = "text", name = "Text", letter = "t" },
    { key = "step", name = "Numbered step", letter = "n" },
    { key = "blur", name = "Blur, for looks", letter = "b" },
    { key = "redact", name = "Redact, for secrets", letter = "x" },
}

local BUTTON = 32
local INSET = 6

local function flat(t: { [string]: any }): any
    local over = g.signal(false)
    return g.capsule {
        id = t.id,
        role = "button",
        name = t.name,
        width = BUTTON,
        height = BUTTON,
        radius = look.within(INSET),
        align = "center",
        justify = "center",
        fill = function() return if t.lit() then look.chosen() elseif over.value then look.hovered() else look.CLEAR end,
        rim_top = look.CLEAR,
        rim_bottom = look.CLEAR,
        transition = { fill = "ui_change" },
        on_hover = function(on: boolean) over.value = on end,
        on_press = function() end,
        on_click = function(button: number) if button == 272 then t.on_click() end end,
        t.child,
    }
end

local function divider(): any
    return g.capsule { width = look.thread, height = 20, radius = 0, fill = look.line, rim_top = look.CLEAR, rim_bottom = look.CLEAR }
end

function M.foot(): any
    local first: { [any]: any } = { direction = "row", align = "center", gap = 2 }
    local row: { [any]: any } = { direction = "row", align = "center", gap = 2 }
    local function wide(): boolean return not canvas.narrow() end
    local cell: { [any]: any } = {
        id = "tools",
        direction = function() return if wide() then "row" else "column" end,
        align = "center",
        justify = "center",
        gap = 2,
        padding_x = INSET,
        height = function() return if wide() then BUTTON + INSET * 2 else BUTTON * 2 + 2 + INSET * 2 end,
        radius = look.round(look.radius_panel),
        fill = look.glass_over,
        rim_top = look.rim,
        rim_bottom = look.line,
        backdrop_blur = look.glass_blur,
        on_press = function() end,
    }
    for _, t in M.TOOLS do
        local function lit(): boolean return canvas.tool.value == t.key end
        table.insert(first, flat { id = "tool-" .. t.key, name = t.name, lit = lit, on_click = function() canvas.choose_tool(t.key) end, child = ui.glyph(t.key, 18, lit) })
    end
    for _, c in marks.COLOURS do
        local function lit(): boolean return canvas.colour.value == c.key end
        table.insert(row, flat {
            id = "colour-" .. c.key, name = c.name, lit = lit, on_click = function() canvas.choose_colour(c.key) end,
            child = g.capsule {
                width = 16, height = 16, radius = look.round(8),
                fill = function() return marks.hex(c.key) end,
                rim_top = look.node, rim_bottom = look.node,
            },
        })
    end
    table.insert(row, divider())
    for i, d in { 5, 9, 14 } do
        local function lit(): boolean return canvas.size.value == i end
        table.insert(row, flat {
            id = "size-" .. i, name = ({ "Thin", "Medium", "Thick" })[i], lit = lit, on_click = function() canvas.choose_size(i) end,
            child = g.capsule {
                width = d, height = d, radius = d / 2,
                fill = function() return if lit() then look.primary() else look.text_muted() end,
                rim_top = look.CLEAR, rim_bottom = look.CLEAR,
            },
        })
    end
    table.insert(cell, g.box(first))
    table.insert(cell, g.box { present = wide, divider() })
    table.insert(cell, g.box(row))
    return g.box {
        overlay = true,
        attach = "corner",
        offset_y = function() return canvas.area().h - canvas.foot() + 12 end,
        width = function() return canvas.area().w end,
        direction = "row",
        justify = "center",
        g.capsule(cell),
    }
end

-- t: on_copy, on_save.
function M.head(t: { [string]: any }): any
    return g.box {
        overlay = true,
        attach = "corner",
        offset_y = look.margin_edge * 1.5,
        width = function() return canvas.area().w end,
        padding_x = look.margin_edge * 1.5,
        direction = "row",
        justify = "between",
        g.box {
            direction = "row",
            gap = 8,
            ui.round { id = "undo", name = "Undo", glyph = "undo", disabled = function() return not doc.can_undo.value end, on_click = doc.undo },
            ui.round { id = "redo", name = "Redo", glyph = "redo", disabled = function() return not doc.can_redo.value end, on_click = doc.redo },
        },
        g.box {
            direction = "row",
            gap = 8,
            ui.round { id = "copy", name = "Copy the picture", glyph = "copy", on_click = t.on_copy },
            ui.round { id = "save", name = "Save beside the original", glyph = "save", on_click = t.on_save },
        },
    }
end

local said = g.signal("")
local going: any = nil
function M.say(text: string)
    said.value = text
    if going then going:stop() end
    going = g.after(look.NOTE, function()
        going = nil
        said.value = ""
    end)
end

function M.notice(): any
    return g.box {
        overlay = true,
        attach = "corner",
        offset_y = look.margin_edge * 1.5,
        width = function() return canvas.area().w end,
        direction = "row",
        justify = "center",
        present = function() return said.value ~= "" end,
        g.capsule {
            id = "notice",
            height = look.cell_height,
            direction = "row",
            align = "center",
            padding_x = 18,
            radius = look.round(look.cell_height / 2),
            fill = look.glass_over,
            rim_top = look.rim,
            rim_bottom = look.line,
            backdrop_blur = look.glass_blur,
            g.text {
                text = function() return said.value end,
                max_width = function() return math.max(80, canvas.area().w - 240) end,
                color = look.text,
                font = look.expressive,
                size = look.font_text,
            },
        },
    }
end

return M
