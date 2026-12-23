--!strict
-- What was done to the picture: the marks over it and the part kept, in the
-- picture's own pixels. A mark is never changed in place: each change is a
-- new list, so undo is the list before.
local g = require("@genoma")

local M = {}

export type Mark = {
    id: number,
    kind: string, -- arrow, rect, pen, marker, text, step, blur, redact
    -- From a corner (or an arrow's tail) to the other (its head).
    x1: number, y1: number, x2: number, y2: number,
    points: { number }?, -- pen, marker: x, y in turn
    text: string?,
    number: number?,
    colour: string, -- a key of COLOURS
    size: number, -- 1, 2, 3
}
export type Crop = { x: number, y: number, w: number, h: number }
export type State = { marks: { Mark }, crop: Crop? }

M.state = g.signal({ marks = {}, crop = nil } :: State)
-- A mark being drawn, not in the list yet.
M.drawing = g.signal(nil :: Mark?)
M.selected = g.signal(0)
-- The state last written to a file.
local saved: State = g.untracked(function() return M.state.value end)

local before: { State } = {}
local after: { State } = {}
M.can_undo = g.signal(false)
M.can_redo = g.signal(false)

local function now(): State return g.untracked(function() return M.state.value end) end
local function told()
    M.can_undo.value = #before > 0
    M.can_redo.value = #after > 0
end

local function set(state: State)
    table.insert(before, now())
    after = {}
    M.state.value = state
    told()
end

function M.undo()
    local s = table.remove(before)
    if not s then return end
    table.insert(after, now())
    M.state.value = s
    M.selected.value = 0
    told()
end
function M.redo()
    local s = table.remove(after)
    if not s then return end
    table.insert(before, now())
    M.state.value = s
    M.selected.value = 0
    told()
end

local ids = 0
function M.new_id(): number
    ids += 1
    return ids
end

function M.add(mark: Mark)
    local s = now()
    local marks = table.clone(s.marks)
    table.insert(marks, mark)
    set({ marks = marks, crop = s.crop })
end

function M.find(id: number): Mark?
    for _, m in M.state.value.marks do
        if m.id == id then return m end
    end
    return nil
end

local function with(id: number, change: (Mark) -> Mark?): State
    local s = now()
    local marks = {}
    for _, m in s.marks do
        local kept: Mark? = if m.id == id then change(m) else m
        if kept then table.insert(marks, kept) end
    end
    return { marks = marks, crop = s.crop }
end
function M.change(id: number, change: (Mark) -> Mark?) set(with(id, change)) end
function M.remove(id: number)
    M.selected.value = 0
    set(with(id, function() return nil end))
end

function M.moved(m: Mark, dx: number, dy: number): Mark
    local out = table.clone(m)
    out.x1 += dx
    out.y1 += dy
    out.x2 += dx
    out.y2 += dy
    if m.points then
        local p = {}
        for i, v in m.points do p[i] = v + (if i % 2 == 1 then dx else dy) end
        out.points = p
    end
    return out
end

-- A drag of a mark: shown as it goes, one step to undo when it ends.
local held: State? = nil
function M.hold() held = now() end
-- `change` from the mark as it was when it was taken.
function M.change_held(id: number, change: (Mark) -> Mark)
    local from = held
    if not from then return end
    local marks = {}
    for i, m in from.marks do marks[i] = if m.id == id then change(m) else m end
    M.state.value = { marks = marks, crop = from.crop }
end
function M.release()
    local from = held
    held = nil
    if from and from ~= now() then
        table.insert(before, from)
        after = {}
        told()
    end
end

-- Everything as it is now, to be put back whole: a press that turns out to
-- be the first finger of a pinch was no mark, and leaves no step to undo.
export type Kept = { state: State, before: { State }, after: { State }, selected: number }
function M.keep(): Kept
    return { state = now(), before = table.clone(before), after = table.clone(after), selected = g.untracked(function() return M.selected.value end) }
end
function M.put_back(k: Kept)
    held = nil
    before, after = k.before, k.after
    M.drawing.value = nil
    M.state.value = k.state
    M.selected.value = k.selected
    told()
end

function M.crop(c: Crop?) set({ marks = now().marks, crop = c }) end

-- The next number a step takes.
function M.next_step(): number
    local n = 0
    for _, m in now().marks do n = math.max(n, m.number or 0) end
    return n + 1
end

function M.is_saved(): boolean return now() == saved end
function M.mark_saved(state: State) saved = state end

return M
