--!strict
-- Stigma, the suite's screenshot editor (docs/plan.md).
--
--   stigma <file>        (the launcher; each file its own window)
local g = require("@genoma")
g.icon_dir(g.dir)
local look = require("ui/look")
local doc = require("core/doc")
local canvas = require("ui/canvas")
local tools = require("ui/tools")
local settings = require("ui/settings")
local config = require("core/config")
local clipboard = require("@genoma/clipboard")

local source = g.env("STIGMA_OPEN") or ""
local name = string.match(source, "[^/]*$") or source
local picture = g.picture { src = source }
canvas.set_picture(picture)

-- The file written: beside the original, which is never touched. A name
-- taken by an earlier edit is left to it.
local folder = g.folder { path = string.match(source, "^(.*)/[^/]*$") or ".", hidden = true }
local target: string? = nil
local function target_path(): string
    if target then return target end
    local taken: { [string]: boolean } = {}
    for _, e in g.untracked(function() return folder.entries end) do taken[e.name] = true end
    local stem = string.gsub(name, "%.[^.]*$", "")
    local file, n = stem .. "-edited.png", 1
    while taken[file] do
        n += 1
        file = stem .. "-edited-" .. n .. ".png"
    end
    target = (string.match(source, "^(.*/)[^/]*$") or "") .. file
    return target :: string
end

local function ready(): boolean return g.untracked(function() return picture.width > 0 end) end
local function leave()
    config.flush()
    g.quit()
end
local function save()
    if not ready() then return end
    local path = target_path()
    canvas.render(path, function(e: string?, state: doc.State)
        if e then
            tools.say("Not saved: " .. e)
            return
        end
        doc.mark_saved(state)
        tools.say("Saved as " .. (string.match(path, "[^/]*$") or path))
        if g.untracked(function() return config.get("close_saved") end) and doc.is_saved() then leave() end
    end)
end
-- Private to the user, and gone with the session.
local copied = (g.env("XDG_RUNTIME_DIR") or "/tmp") .. "/stigma-copy-" .. string.format("%d", os.time()) .. ".png"
local function copy()
    if not ready() then return end
    canvas.render(copied, function(e: string?)
        if e then
            tools.say("Not copied: " .. e)
            return
        end
        -- By wl-copy, which goes on offering it once this window is gone:
        -- a copy of the window's own went with it.
        g.process {
            command = { "sh", "-c", 'setsid wl-copy --type image/png < "$1"', "copy", copied },
            on_exit = function(code: number)
                if code ~= 0 then
                    local ok = pcall(function() clipboard:set("image/png", copied) end)
                    tools.say(if ok then "Picture copied, while this window is open" else "Not copied")
                    return
                end
                tools.say("Picture copied")
                if g.untracked(function() return config.get("close_copied") end) then leave() end
            end,
        }
    end)
end

local function key(k: string, _: string?, mods: any)
    if mods.logo then return end
    local low = string.lower(k)
    if mods.ctrl then
        if low == "z" then
            if mods.shift then doc.redo() else doc.undo() end
        elseif low == "y" then doc.redo()
        elseif low == "s" then save()
        elseif low == "c" then copy()
        end
        return
    end
    if k == "Escape" then
        if g.untracked(function() return settings.open.value end) then
            settings.close()
            return
        end
        if canvas.drop_text() then return end
        if g.untracked(function() return doc.selected.value end) ~= 0 then doc.selected.value = 0 else canvas.fit() end
        return
    end
    -- A field has the keys while a text is typed.
    if g.untracked(function() return canvas.typing.value end) then return end
    if k == "Delete" or k == "BackSpace" then
        local id = g.untracked(function() return doc.selected.value end)
        if id ~= 0 then doc.remove(id) end
    elseif k == "plus" or k == "equal" or k == "KP_Add" then canvas.zoom_by(1.25)
    elseif k == "minus" or k == "KP_Subtract" then canvas.zoom_by(1 / 1.25)
    elseif k == "0" or k == "KP_0" then canvas.fit()
    else
        for _, t in tools.TOOLS do
            if t.letter == low then canvas.choose_tool(t.key) end
        end
    end
end

g.ipc("stigma", {
    save = function(): string save() return "ok" end,
    copy = function(): string copy() return "ok" end,
})

-- Work not saved is not lost to one press: the second one closes.
local warned = false
local function close()
    canvas.finish_text()
    if doc.is_saved() or warned then
        leave()
        return
    end
    warned = true
    tools.say("Not saved. Close again to leave it.")
    g.after(look.NOTE, function() warned = false end)
end

local settings_cell, settings_button = settings.new()

return g.window {
    title = if name ~= "" then name else "Stigma",
    app_id = "dev.akusen.stigma",
    width = 1100,
    height = 750,
    min = { 480, 360 },
    on_close = close,
    g.capsule {
        id = "window",
        grow = 1,
        radius = 0,
        fill = look.background,
        rim_top = look.CLEAR,
        rim_bottom = look.CLEAR,
        catch = true,
        on_key = key,
        on_size = canvas.set_area,
        canvas.new(),
        g.box {
            overlay = true,
            present = function() return picture.width == 0 and picture.state ~= "loading" end,
            g.text {
                text = function() return if source == "" then "Open a picture: stigma FILE" else "This picture cannot be read" end,
                color = look.text_muted,
                font = look.expressive,
                size = look.font_label,
            },
        },
        tools.head { on_copy = copy, on_save = save },
        tools.foot(),
        settings_button,
        settings_cell,
        tools.notice(),
    },
}
