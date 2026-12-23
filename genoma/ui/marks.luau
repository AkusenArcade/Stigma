--!strict
-- A mark drawn, on the screen and in the file alike: `scale()` is how many
-- units one of the picture's pixels takes (1 in the file).
local g = require("@genoma")
local look = require("ui/look")
local doc = require("core/doc")

local M = {}

-- Fixed, so a mark reads over any picture whatever the theme; and the
-- theme's own.
M.COLOURS = {
    { key = "red", name = "Red", hex = "#ff3b30" },
    { key = "yellow", name = "Yellow", hex = "#ffcc00" },
    { key = "green", name = "Green", hex = "#34c759" },
    { key = "white", name = "White", hex = "#ffffff" },
    { key = "black", name = "Black", hex = "#111111" },
    { key = "theme", name = "The theme's", hex = nil :: string? },
}
function M.hex(key: string): string
    for _, c in M.COLOURS do
        if c.key == key and c.hex then return c.hex end
    end
    return look.primary()
end
-- What is read on that colour.
local function ink(hex: string): string return if g.colour.luma(hex) > 0.55 then "#111111" else "#ffffff" end

-- Lines and letters grow with the picture, so a 4K screen's are as readable
-- as a small region's.
M.grain = g.signal(1)
function M.set_picture(w: number, h: number) M.grain.value = math.clamp(math.max(w, h) / 1600, 0.8, 3) end
local LINE = { 3, 5, 9 }
local LETTER = { 20, 30, 46 }
function M.line(size: number): number return LINE[size] * M.grain.value end
function M.letter(size: number): number return LETTER[size] * M.grain.value end
local function step_radius(size: number): number return M.letter(size) * 0.72 end

local function n(v: number): string return string.format("%.2f", v) end

-- The outline of an arrow: a shaft widening into its head.
local function arrow(m: doc.Mark, s: number): string
    local x1, y1, x2, y2 = m.x1 * s, m.y1 * s, m.x2 * s, m.y2 * s
    local length = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    if length < 0.5 then return "" end
    local ux, uy = (x2 - x1) / length, (y2 - y1) / length
    local w = M.line(m.size) * s
    local head = math.min(w * 4.2, length)
    local function at(along: number, across: number): string
        return n(x1 + ux * along - uy * across) .. " " .. n(y1 + uy * along + ux * across)
    end
    local neck = length - head * 0.86
    return "M" .. at(0, w * 0.22) .. " L" .. at(neck, w * 0.55) .. " L" .. at(length - head, head * 0.46)
        .. " L" .. at(length, 0) .. " L" .. at(length - head, -head * 0.46) .. " L" .. at(neck, -w * 0.55)
        .. " L" .. at(0, -w * 0.22) .. " Z"
end

-- A hand's points as one line, curved through the middles.
local function stroke(points: { number }, s: number): string
    local x, y = points[1] * s, points[2] * s
    local out = { "M" .. n(x) .. " " .. n(y) }
    if #points == 2 then table.insert(out, "L" .. n(x + 0.1) .. " " .. n(y)) end
    for i = 3, #points - 1, 2 do
        local px, py = points[i] * s, points[i + 1] * s
        local last = i + 2 > #points
        local mx = if last then px else (px + points[i + 2] * s) / 2
        local my = if last then py else (py + points[i + 3] * s) / 2
        table.insert(out, "Q" .. n(px) .. " " .. n(py) .. " " .. n(mx) .. " " .. n(my))
    end
    return table.concat(out, " ")
end

function M.box(m: doc.Mark): (number, number, number, number)
    if m.points then
        local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
        for i = 1, #m.points, 2 do
            x1, x2 = math.min(x1, m.points[i]), math.max(x2, m.points[i])
            y1, y2 = math.min(y1, m.points[i + 1]), math.max(y2, m.points[i + 1])
        end
        return x1, y1, x2 - x1, y2 - y1
    end
    if m.kind == "step" then
        local r = step_radius(m.size)
        return m.x1 - r, m.y1 - r, r * 2, r * 2
    end
    if m.kind == "text" then
        local size = M.letter(m.size)
        return m.x1, m.y1, g.text_width { text = m.text or "", font = look.expressive(), size = size, weight = 600 }, size * 1.4
    end
    return math.min(m.x1, m.x2), math.min(m.y1, m.y2), math.abs(m.x2 - m.x1), math.abs(m.y2 - m.y1)
end

-- What it is sized by, each { x, y, the coordinate each way it moves }: an
-- arrow's ends, a frame's corners. The others are sized by their size.
export type Handle = { x: number, y: number, xs: string, ys: string }
function M.handles(m: doc.Mark): { Handle }
    if m.kind == "arrow" then
        return { { x = m.x1, y = m.y1, xs = "x1", ys = "y1" }, { x = m.x2, y = m.y2, xs = "x2", ys = "y2" } }
    elseif m.kind == "rect" or m.kind == "blur" or m.kind == "redact" then
        local out = {}
        for _, xs in { "x1", "x2" } do
            for _, ys in { "y1", "y2" } do table.insert(out, { x = (m :: any)[xs], y = (m :: any)[ys], xs = xs, ys = ys }) end
        end
        return out
    end
    return {}
end

-- Whether a press at x, y takes it; `reach` is how near is enough.
function M.hit(m: doc.Mark, x: number, y: number, reach: number): boolean
    local function near(x1: number, y1: number, x2: number, y2: number, within: number): boolean
        local dx, dy = x2 - x1, y2 - y1
        local l = dx * dx + dy * dy
        local t = if l == 0 then 0 else math.clamp(((x - x1) * dx + (y - y1) * dy) / l, 0, 1)
        return (x - x1 - dx * t) ^ 2 + (y - y1 - dy * t) ^ 2 <= within * within
    end
    local thick = M.line(m.size) + reach
    if m.kind == "arrow" then return near(m.x1, m.y1, m.x2, m.y2, thick * 1.5) end
    if m.points then
        local p = m.points
        local within = if m.kind == "marker" then thick * 2 else thick
        for i = 1, #p - 1, 2 do
            local j = math.min(i + 2, #p - 1)
            if near(p[i], p[i + 1], p[j], p[j + 1], within) then return true end
        end
        return false
    end
    local bx, by, bw, bh = M.box(m)
    local inside = x >= bx - reach and x <= bx + bw + reach and y >= by - reach and y <= by + bh + reach
    if m.kind ~= "rect" then return inside end
    -- A frame is taken by its line: what is in it stays within reach.
    return inside and not (x > bx + thick and x < bx + bw - thick and y > by + thick and y < by + bh - thick)
end

-- `mark()` its mark, followed; nil draws nothing.
function M.draw(kind: string, mark: () -> doc.Mark?, scale: () -> number): any
    local function m(): any return mark() or { x1 = 0, y1 = 0, x2 = 0, y2 = 0, size = 1, colour = "red", points = { 0, 0 } } end
    local function colour(): string return M.hex(m().colour) end
    if kind == "arrow" then
        return g.path { overlay = true, attach = "corner", width = 1, height = 1, d = function() return arrow(m(), scale()) end, fill = colour }
    elseif kind == "pen" or kind == "marker" then
        local wide = if kind == "marker" then 4 else 1
        return g.path {
            overlay = true, attach = "corner", width = 1, height = 1,
            d = function() return stroke(m().points or { 0, 0 }, scale()) end,
            fill = look.CLEAR,
            color = colour,
            stroke = function() return M.line(m().size) * wide * scale() end,
            opacity = if kind == "marker" then 0.42 else 1,
            join = "round",
            cap = "round",
        }
    elseif kind == "rect" then
        return g.path {
            overlay = true, attach = "corner", width = 1, height = 1,
            d = function()
                local s = scale()
                local x, y, w, h = M.box(m())
                x, y, w, h = x * s, y * s, w * s, h * s
                return `M{n(x)} {n(y)} L{n(x + w)} {n(y)} L{n(x + w)} {n(y + h)} L{n(x)} {n(y + h)} Z`
            end,
            fill = look.CLEAR,
            color = colour,
            stroke = function() return M.line(m().size) * scale() end,
            join = "round",
        }
    end
    local function place(of: number): () -> number
        return function(): number return (select(of, M.box(m())) :: number) * scale() end
    end
    if kind == "text" then
        return g.text {
            overlay = true, attach = "corner", offset_x = place(1), offset_y = place(2),
            text = function() return m().text or "" end,
            font = look.expressive,
            size = function() return M.letter(m().size) * scale() end,
            weight = 600,
            color = colour,
            -- Read over what is as light, or as dark, as it is.
            shadow = function() return g.colour.alpha(ink(colour()), 0.55) end,
            shadow_blur = function() return 3 * M.grain.value * scale() end,
        }
    elseif kind == "step" then
        return g.capsule {
            overlay = true, attach = "corner", offset_x = place(1), offset_y = place(2), width = place(3), height = place(4),
            radius = function() return step_radius(m().size) * scale() end,
            fill = colour,
            rim_top = look.CLEAR,
            rim_bottom = look.CLEAR,
            align = "center",
            justify = "center",
            g.text {
                text = function() return tostring(m().number or 1) end,
                font = look.technical,
                size = function() return M.letter(m().size) * 0.72 * scale() end,
                weight = 700,
                color = function() return ink(colour()) end,
            },
        }
    end
    -- What hides: softened for looks, or covered whole. Only the second
    -- takes the pixels away: a blur of letters can be read back.
    local covers = kind == "redact"
    return g.capsule {
        overlay = true, attach = "corner", offset_x = place(1), offset_y = place(2), width = place(3), height = place(4),
        radius = 0,
        fill = if covers then function() return M.hex(if m().colour == "white" then "white" else "black") end else look.CLEAR,
        rim_top = look.CLEAR,
        rim_bottom = look.CLEAR,
        backdrop_blur = if covers then 0 else function() return M.letter(m().size) * 0.6 * scale() end,
    }
end

return M
