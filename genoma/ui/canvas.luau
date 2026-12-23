--!strict
-- The picture, what is drawn on it, and the hand: every tool's press, drag
-- and release, in the picture's pixels.
local g = require("@genoma")
local look = require("ui/look")
local doc = require("core/doc")
local marks = require("ui/marks")
local config = require("core/config")

local M = {}

M.tool = g.signal(g.untracked(function() return config.get("tool") end))
M.colour = g.signal(g.untracked(function() return config.get("colour") end))
M.size = g.signal(g.untracked(function() return config.get("size") end))
-- The text being typed: where, what so far, and whose it is when one
-- already there is written again.
M.typing = g.signal(nil :: { x: number, y: number, id: number? }?)
local typed = g.signal("")

local picture: any = nil
local area = g.signal({ w = 0, h = 0 })
-- 1: the whole of what is kept, in the room there is.
local zoom = g.signal(1)
local pan = g.signal({ x = 0, y = 0 })
-- The part being chosen, while the crop tool drags.
local choosing = g.signal(nil :: doc.Crop?)

local EDGE = 24
-- The tools' cell and its margins, under the picture.
-- In a narrow window (a tile) they stand in two rows.
function M.narrow(): boolean return area.value.w < 790 end
function M.foot(): number return if M.narrow() then 106 else 72 end
M.HEAD = 64

function M.set_picture(p: any)
    picture = p
    g.effect(function()
        if p.width > 0 then marks.set_picture(p.width, p.height) end
    end)
end

function M.kept(): doc.Crop
    return doc.state.value.crop or { x = 0, y = 0, w = math.max(1, picture.width), h = math.max(1, picture.height) }
end
local function fitted(): number
    local a, c = area.value, M.kept()
    local w, h = a.w - EDGE * 2, a.h - M.foot() - M.HEAD
    if w <= 0 or h <= 0 then return 0.01 end
    return math.min(1, w / c.w, h / c.h)
end
function M.scale(): number return fitted() * zoom.value end
-- Where what is kept begins, in the area.
local function origin(): (number, number)
    local a, c, s, p = area.value, M.kept(), M.scale(), pan.value
    return (a.w - c.w * s) / 2 + p.x, M.HEAD + (a.h - M.foot() - M.HEAD - c.h * s) / 2 + p.y
end

local function to_picture(x: number, y: number): (number, number)
    return g.untracked(function()
        local ox, oy = origin()
        local c, s = M.kept(), M.scale()
        return (x - ox) / s + c.x, (y - oy) / s + c.y
    end)
end
local function inside(x: number, y: number): (number, number)
    local c = g.untracked(M.kept)
    return math.clamp(x, c.x, c.x + c.w), math.clamp(y, c.y, c.y + c.h)
end

function M.fit()
    zoom.value = 1
    pan.value = { x = 0, y = 0 }
end
-- Zoomed to `to`, the picture's point (`px`, `py`) under (`ax`, `ay`).
local function zoom_to(to: number, ax: number, ay: number, px: number, py: number)
    to = math.clamp(to, 1, 16 / g.untracked(fitted))
    if to <= 1.001 then
        M.fit()
        return
    end
    zoom.value = to
    local ox, oy = g.untracked(origin)
    local c, s = g.untracked(M.kept), g.untracked(M.scale)
    local p = g.untracked(function() return pan.value end)
    pan.value = { x = p.x + ax - (ox + (px - c.x) * s), y = p.y + ay - (oy + (py - c.y) * s) }
end

function M.zoom_by(by: number, x: number?, y: number?)
    local a = g.untracked(function() return area.value end)
    local ax, ay = x or a.w / 2, y or a.h / 2
    -- What was under the pointer stays under it.
    local px, py = to_picture(ax, ay)
    zoom_to(g.untracked(function() return zoom.value end) * by, ax, ay, px, py)
end

function M.choose_tool(name: string)
    M.finish_text()
    M.tool.value = name
    config.set("tool", name)
    if name ~= "select" then doc.selected.value = 0 end
end
-- A colour or a size chosen is the selected mark's too.
local function apply(key: string, value: any)
    local id = g.untracked(function() return doc.selected.value end)
    if id == 0 then return end
    doc.change(id, function(m)
        local out = table.clone(m) :: any
        out[key] = value
        return out
    end)
end
function M.choose_colour(key: string)
    M.colour.value = key
    config.set("colour", key)
    apply("colour", key)
end
function M.choose_size(n: number)
    M.size.value = n
    config.set("size", n)
    apply("size", n)
end

function M.finish_text()
    local at = g.untracked(function() return M.typing.value end)
    if not at then return end
    local text = g.untracked(function() return typed.value end)
    M.typing.value = nil
    typed.value = ""
    local id = at.id
    if id then
        local was = g.untracked(function() return doc.find(id) end)
        if not was or was.text == text then return end
        if string.match(text, "%S") then
            doc.change(id, function(m)
                local out = table.clone(m)
                out.text = text
                return out
            end)
        else
            doc.remove(id)
        end
        return
    end
    if string.match(text, "%S") then
        doc.add({
            id = doc.new_id(), kind = "text", x1 = at.x, y1 = at.y, x2 = at.x, y2 = at.y, text = text,
            colour = g.untracked(function() return M.colour.value end), size = g.untracked(function() return M.size.value end),
        })
    end
end
function M.drop_text(): boolean
    if not g.untracked(function() return M.typing.value end) then return false end
    M.typing.value = nil
    typed.value = ""
    return true
end

-- The colour and the size of the mark taken, shown as the ones in use.
local function take(m: doc.Mark)
    doc.selected.value = m.id
    M.colour.value = m.colour
    M.size.value = m.size
end
local function write_again(m: doc.Mark)
    take(m)
    typed.value = m.text or ""
    M.typing.value = { x = m.x1, y = m.y1, id = m.id }
end
-- The mark under a point, the nearest the eye first.
local function under(px: number, py: number): doc.Mark?
    local reach = 6 / g.untracked(M.scale)
    local list = g.untracked(function() return doc.state.value.marks end)
    for i = #list, 1, -1 do
        if marks.hit(list[i], px, py, reach) then return list[i] end
    end
    return nil
end

-- ---- The hand ---------------------------------------------------------------

local from: { x: number, y: number }? = nil
local grabbed: { x: number, y: number, pan: { x: number, y: number } }? = nil
local moving = 0
local sizing: marks.Handle? = nil

function M.press(x: number, y: number)
    local tool = g.untracked(function() return M.tool.value end)
    local px, py = to_picture(x, y)
    if g.untracked(function() return M.typing.value end) then
        M.finish_text()
        return
    end
    if tool == "select" then
        moving = 0
        sizing = nil
        from = { x = px, y = py }
        -- A handle of the one selected goes before what is under it.
        local now = g.untracked(function() return doc.find(doc.selected.value) end)
        if now then
            local near = 11 / g.untracked(M.scale)
            for _, h in marks.handles(now) do
                if math.abs(h.x - px) <= near and math.abs(h.y - py) <= near then
                    sizing = h
                    moving = now.id
                    doc.hold()
                    return
                end
            end
        end
        local m = under(px, py)
        if m then
            moving = m.id
            take(m)
        else
            doc.selected.value = 0
        end
        if moving ~= 0 then doc.hold() end
        return
    end
    local ix, iy = inside(px, py)
    -- Begun off the picture, nothing is drawn; a crop may begin past its
    -- edge, to take it from the very edge.
    if tool ~= "crop" and (ix ~= px or iy ~= py) then return end
    px, py = ix, iy
    from = { x = px, y = py }
    local colour, size = g.untracked(function() return M.colour.value end), g.untracked(function() return M.size.value end)
    if tool == "text" then
        from = nil
        -- On a text already there, that one is written again.
        local m = under(px, py)
        if m and m.kind == "text" then
            write_again(m)
            return
        end
        M.typing.value = { x = px, y = py - marks.letter(size) * 0.7 }
    elseif tool == "step" then
        doc.add({ id = doc.new_id(), kind = "step", x1 = px, y1 = py, x2 = px, y2 = py, number = doc.next_step(), colour = colour, size = size })
        from = nil
    elseif tool ~= "crop" then
        doc.drawing.value = {
            id = doc.new_id(), kind = tool, x1 = px, y1 = py, x2 = px, y2 = py, colour = colour, size = size,
            points = if tool == "pen" or tool == "marker" then { px, py } else nil,
        }
    end
end

-- A finger down: a mark, or the first of the two of a pinch. Until it is
-- known which, what there was is kept.
local touched: { [string]: any }? = nil
function M.touch(x: number, y: number)
    local typing = g.untracked(function() return M.typing.value ~= nil end)
    touched = nil
    -- A text ended by the touch is ended, whatever comes next.
    if typing then M.finish_text() end
    touched = g.untracked(function()
        return { doc = doc.keep(), zoom = zoom.value, pan = pan.value, colour = M.colour.value, size = M.size.value }
    end)
    if not typing then M.press(x, y) end
end

-- Two fingers, on the screen or the touchpad: closer or further, and moved
-- with them. What was between them stays there.
local pinching: { zoom: number, x: number, y: number }? = nil
function M.pinch(k: number, phase: string, x: number, y: number)
    if phase == "begin" then
        local was = touched
        touched = nil
        if was then
            from, moving, sizing = nil, 0, nil
            choosing.value = nil
            M.typing.value = nil
            typed.value = ""
            doc.put_back(was.doc)
            zoom.value, pan.value = was.zoom, was.pan
            M.colour.value, M.size.value = was.colour, was.size
        end
        local px, py = to_picture(x, y)
        pinching = { zoom = g.untracked(function() return zoom.value end), x = px, y = py }
    elseif phase == "update" and pinching then
        zoom_to(pinching.zoom * k, x, y, pinching.x, pinching.y)
    else
        pinching = nil
    end
end

function M.drag(x: number, y: number)
    local start = from
    if not start then return end
    local px, py = to_picture(x, y)
    if moving ~= 0 then
        local h = sizing
        if h then
            local ix, iy = inside(px, py)
            doc.change_held(moving, function(m)
                local out = table.clone(m) :: any
                out[h.xs], out[h.ys] = ix, iy
                return out
            end)
        else
            doc.change_held(moving, function(m) return doc.moved(m, px - start.x, py - start.y) end)
        end
        return
    end
    px, py = inside(px, py)
    local tool = g.untracked(function() return M.tool.value end)
    if tool == "crop" then
        choosing.value = { x = math.min(start.x, px), y = math.min(start.y, py), w = math.abs(px - start.x), h = math.abs(py - start.y) }
        return
    end
    local m = g.untracked(function() return doc.drawing.value end)
    if not m then return end
    local out = table.clone(m)
    out.x2, out.y2 = px, py
    if m.points then
        local p = table.clone(m.points)
        table.insert(p, px)
        table.insert(p, py)
        out.points = p
    end
    doc.drawing.value = out
end

function M.release()
    -- The second finger's pinch comes with this release, or never.
    if touched then g.after(0, function() touched = nil end) end
    if moving ~= 0 then doc.release() end
    moving = 0
    sizing = nil
    from = nil
    local c = g.untracked(function() return choosing.value end)
    if c then
        choosing.value = nil
        if c.w >= 8 and c.h >= 8 then
            local x, y = math.floor(c.x + 0.5), math.floor(c.y + 0.5)
            M.fit()
            doc.crop({ x = x, y = y, w = math.floor(c.x + c.w + 0.5) - x, h = math.floor(c.y + c.h + 0.5) - y })
        end
        return
    end
    local m = g.untracked(function() return doc.drawing.value end)
    doc.drawing.value = nil
    -- A press that went nowhere leaves nothing behind (a pen's is a dot).
    if m and (m.points or math.abs(m.x2 - m.x1) + math.abs(m.y2 - m.y1) >= 4) then doc.add(m) end
end

-- Pressed twice on a text, selecting: written again.
function M.twice(x: number, y: number)
    if g.untracked(function() return M.tool.value end) ~= "select" then return end
    local m = under(to_picture(x, y))
    if m and m.kind == "text" then write_again(m) end
end

-- ---- Drawn ------------------------------------------------------------------

-- The picture and its marks, `scale()` units a pixel, from its own corner.
local function drawn(state: () -> doc.State, scale: () -> number, live: boolean): any
    local function whole_w(): number return picture.width * scale() end
    local function whole_h(): number return picture.height * scale() end
    local node: { [any]: any } = {
        overlay = true,
        attach = "corner",
        width = whole_w,
        height = whole_h,
        offset_x = function() local c = state().crop return if c then -c.x * scale() else 0 end,
        offset_y = function() local c = state().crop return if c then -c.y * scale() else 0 end,
        g.video { overlay = true, attach = "corner", player = picture, fit = "fill", width = whole_w, height = whole_h, view = function() return { x = 0, y = 0, w = 1, h = 1, scale = scale() } end },
    }
    if live then
        table.insert(node, g.each {
            overlay = true,
            attach = "corner",
            items = function() return state().marks end,
            key = function(m: doc.Mark) return m.id end,
            row = function(item: () -> doc.Mark)
                return g.box {
                    overlay = true,
                    attach = "corner",
                    -- The one being written again is in the field.
                    opacity = function() local t = M.typing.value return if t and t.id == item().id then 0 else 1 end,
                    marks.draw(g.untracked(item).kind, item, scale),
                }
            end,
        })
        for _, kind in { "arrow", "rect", "pen", "marker", "blur", "redact" } do
            table.insert(node, g.box {
                overlay = true,
                attach = "corner",
                present = function() local m = doc.drawing.value return m ~= nil and m.kind == kind end,
                marks.draw(kind, function() return doc.drawing.value end, scale),
            })
        end
    else
        for _, m in state().marks do table.insert(node, marks.draw(m.kind, function() return m end, scale)) end
    end
    return g.box(node)
end

-- What is kept, as a file at `path`; `done(error, state)`.
function M.render(path: string, done: (string?, doc.State) -> ())
    M.finish_text()
    local state = g.untracked(function() return doc.state.value end)
    local c = g.untracked(M.kept)
    g.render {
        path = path, width = c.w, height = c.h,
        g.box {
            width = c.w, height = c.h, clip = true,
            drawn(function() return state end, function() return 1 end, false),
        },
        on_done = function(e: string?) done(e, state) end,
    }
end

-- An outline over the picture: what is selected, what is being cropped.
local function outline(rect: () -> doc.Crop?, id: string): any
    local function r(): doc.Crop return rect() or { x = 0, y = 0, w = 0, h = 0 } end
    return g.capsule {
        id = id,
        overlay = true,
        attach = "corner",
        present = function() return rect() ~= nil end,
        offset_x = function() return (r().x - M.kept().x) * M.scale() end,
        offset_y = function() return (r().y - M.kept().y) * M.scale() end,
        width = function() return r().w * M.scale() end,
        height = function() return r().h * M.scale() end,
        radius = 2,
        fill = look.CLEAR,
        rim_top = look.primary,
        rim_bottom = look.primary,
        stroke = 1.5,
    }
end

-- One of the selected mark's handles: seen on any picture, as big whatever
-- the zoom.
local function handle(i: number): any
    local function h(): marks.Handle?
        local m = doc.find(doc.selected.value)
        return if m then marks.handles(m)[i] else nil
    end
    local SIDE = 12
    return g.capsule {
        id = "handle-" .. i,
        overlay = true,
        attach = "corner",
        present = function() return h() ~= nil end,
        offset_x = function() local at = h() return if at then (at.x - M.kept().x) * M.scale() - SIDE / 2 else 0 end,
        offset_y = function() local at = h() return if at then (at.y - M.kept().y) * M.scale() - SIDE / 2 else 0 end,
        width = SIDE,
        height = SIDE,
        radius = look.round(SIDE / 2),
        fill = look.background,
        rim_top = look.primary,
        rim_bottom = look.primary,
        stroke = 2,
    }
end

function M.new(): any
    local pointer = { x = 0, y = 0 }
    local function shade(side: string): any
        -- Outside what the crop will keep, darkened.
        local function r(): (number, number, number, number)
            local c, k, s = choosing.value, M.kept(), M.scale()
            if not c then return 0, 0, 0, 0 end
            local x, y, w, h = (c.x - k.x) * s, (c.y - k.y) * s, c.w * s, c.h * s
            local W, H = k.w * s, k.h * s
            if side == "top" then return 0, 0, W, y end
            if side == "bottom" then return 0, y + h, W, H - y - h end
            if side == "left" then return 0, y, x, h end
            return x + w, y, W - x - w, h
        end
        return g.capsule {
            overlay = true, attach = "corner", radius = 0,
            present = function() return choosing.value ~= nil end,
            offset_x = function() return (r()) end,
            offset_y = function() return (select(2, r())) end,
            width = function() return math.max(0, (select(3, r()))) end,
            height = function() return math.max(0, (select(4, r()))) end,
            fill = "#00000099", rim_top = look.CLEAR, rim_bottom = look.CLEAR,
        }
    end
    return g.box {
        id = "canvas",
        overlay = true,
        attach = "corner",
        width = function() return area.value.w end,
        height = function() return area.value.h end,
        clip = true,
        cursor = function() return if M.tool.value == "select" then "default" elseif M.tool.value == "text" then "text" else "crosshair" end,
        on_move = function(x: number, y: number) pointer = { x = x, y = y } end,
        on_press = function(button: number, x: number, y: number, touch: boolean)
            if button == 272 and touch then M.touch(x, y)
            elseif button == 272 then M.press(x, y)
            elseif button == 274 then grabbed = { x = x, y = y, pan = g.untracked(function() return pan.value end) } end
        end,
        on_drag = function(x: number, y: number)
            if grabbed then
                if g.untracked(function() return zoom.value end) > 1 then
                    pan.value = { x = grabbed.pan.x + x - grabbed.x, y = grabbed.pan.y + y - grabbed.y }
                end
            else
                M.drag(x, y)
            end
        end,
        on_release = function()
            if grabbed then grabbed = nil else M.release() end
        end,
        on_click = function(button: number, x: number, y: number, count: number)
            if button == 272 and count == 2 then M.twice(x, y) end
        end,
        on_wheel = function(dx: number, dy: number, steps: boolean): boolean?
            if steps then
                if dy ~= 0 then M.zoom_by(if dy > 0 then 1 / 1.2 else 1.2, pointer.x, pointer.y) end
            elseif g.untracked(function() return zoom.value end) > 1 then
                local p = g.untracked(function() return pan.value end)
                pan.value = { x = p.x - dx, y = p.y - dy }
            end
            return true
        end,
        on_pinch = function(k: number, _: number, phase: string, x: number, y: number) M.pinch(k, phase, x, y) end,
        g.box {
            id = "sheet",
            overlay = true,
            attach = "corner",
            present = function() return picture.width > 0 end,
            offset_x = function() return (origin()) end,
            offset_y = function() return (select(2, origin())) end,
            width = function() return M.kept().w * M.scale() end,
            height = function() return M.kept().h * M.scale() end,
            clip = true,
            drawn(function() return doc.state.value end, M.scale, true),
            shade("top"), shade("bottom"), shade("left"), shade("right"),
            outline(function() return choosing.value end, "choosing"),
            outline(function()
                local m = doc.find(doc.selected.value)
                if not m or M.typing.value or #marks.handles(m) > 0 then return nil end
                local x, y, w, h = marks.box(m)
                local by = marks.line(m.size) + 3 / M.scale()
                return { x = x - by, y = y - by, w = w + by * 2, h = h + by * 2 }
            end, "selected"),
            handle(1), handle(2), handle(3), handle(4),
            g.box {
                overlay = true,
                attach = "corner",
                present = function() return M.typing.value ~= nil end,
                offset_x = function() local t = M.typing.value return if t then (t.x - M.kept().x) * M.scale() else 0 end,
                offset_y = function() local t = M.typing.value return if t then (t.y - M.kept().y) * M.scale() else 0 end,
                g.field {
                    id = "typing",
                    width = function()
                        local t = M.typing.value
                        return if t then math.max(40, (M.kept().x + M.kept().w - t.x) * M.scale()) else 40
                    end,
                    font = look.expressive,
                    weight = 600,
                    size = function() return marks.letter(M.size.value) * M.scale() end,
                    color = function() return marks.hex(M.colour.value) end,
                    caret_color = look.primary,
                    selection_color = look.chosen,
                    focused = function() return M.typing.value ~= nil end,
                    text = function() return typed.value end,
                    on_change = function(text: string) typed.value = text end,
                    on_submit = function() M.finish_text() end,
                },
            },
        },
    }
end

function M.set_area(w: number, h: number) area.value = { w = w, h = h } end
function M.area(): { w: number, h: number } return area.value end

return M
