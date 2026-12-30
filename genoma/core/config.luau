--!strict
-- What the person chose: ~/.config/stigma/config.json, each key a signal a
-- binding follows. Keys it does not know (a newer Stigma's) stay in the file.
local g = require("@genoma")

local M = {}

local dir = (g.env("XDG_CONFIG_HOME") or ((g.env("HOME") or "") .. "/.config")) .. "/stigma"
M.path = dir .. "/config.json"

M.defaults = {
    -- The tool, the colour and the size last used: where it starts again.
    tool = "arrow",
    colour = "red",
    size = 2,
    -- The window goes once the picture is copied, or saved.
    close_copied = false,
    close_saved = false,
} :: { [string]: any }

local CHOICES: { [string]: { any } } = {
    tool = { "select", "crop", "arrow", "rect", "pen", "marker", "text", "step", "blur", "redact" },
    colour = { "red", "yellow", "green", "white", "black", "theme" },
    size = { 1, 2, 3 },
}

local file = g.file { path = M.path, watch = false }

local function valid(key: string, value: any): boolean
    if type(value) ~= type(M.defaults[key]) then return false end
    local choices = CHOICES[key]
    return choices == nil or table.find(choices, value) ~= nil
end

local kept: { [string]: any } = {}
local signals: { [string]: any } = {}
do
    if file.text then
        local ok, parsed = pcall(g.json.decode, file.text)
        if ok and type(parsed) == "table" then kept = parsed end
    end
    for key, default in M.defaults do
        local value = kept[key]
        if not valid(key, value) then value = default end
        signals[key] = g.signal(value)
    end
end

function M.get(key: string): any return signals[key].value end

local saving: any = nil
-- Written now, if it waits to be: before the window goes.
function M.flush()
    if not saving then return end
    saving:stop()
    saving = nil
    local out = table.clone(kept)
    for k, s in signals do out[k] = g.untracked(function() return s.value end) end
    file:write(g.json.encode(out, true))
end
function M.set(key: string, value: any)
    if not valid(key, value) or g.untracked(function() return signals[key].value end) == value then return end
    signals[key].value = value
    if saving then saving:stop() end
    saving = g.after(0.4, M.flush)
end

return M
