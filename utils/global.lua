local Event = require 'utils.event_core'
local Global = {
    names = {},
    index = 0,
    filepath = {}
}

storage.tokens = {}

local concat = table.concat
local registered = {}

--- Validates if a global table exists
--- Returns a new table index if original table exists.
---@param filepath string
---@return string
local function validate_entry(filepath)
    if storage.tokens[filepath] then
        if not storage.tokens[filepath].token_index then
            storage.tokens[filepath].token_index = 1
        else
            storage.tokens[filepath].token_index = storage.tokens[filepath].token_index + 1
        end
        local index = storage.tokens[filepath].token_index
        filepath = filepath .. '_' .. index
    end
    return filepath
end

--- Sets a new global
---@param tbl any
---@return integer
---@return string
function Global.set_global(tbl)
    local filepath = debug.getinfo(3, 'S').source:match('^@__level__/(.+)$'):sub(1, -5):gsub('/', '_')
    filepath = validate_entry(filepath)

    Global.index = Global.index + 1
    Global.filepath[filepath] = Global.index
    Global.names[filepath] = concat { Global.filepath[filepath], ' - ', filepath }

    storage.tokens[filepath] = tbl

    return Global.index, filepath
end

--- Gets a global from global
---@param token number|string
---@return any|nil
function Global.get_global(token)
    if storage.tokens[token] then
        return storage.tokens[token]
    end
end

function Global.register(tbl, callback)
    local token, filepath = Global.set_global(tbl)
    registered[#registered + 1] = { token = token, filepath = filepath, tbl = tbl, callback = callback }

    Event.on_load(
        function ()
            local saved = Global.get_global(token) or Global.get_global(filepath) or tbl
            callback(saved)
        end
    )

    return filepath
end

function Global.register_init(tbl, init_handler, callback)
    local token, filepath = Global.set_global(tbl)
    registered[#registered + 1] = { token = token, filepath = filepath, tbl = tbl, init_handler = init_handler, callback = callback }

    Event.on_init(
        function ()
            init_handler(tbl)
            callback(tbl)
        end
    )

    Event.on_load(
        function ()
            local saved = Global.get_global(token) or Global.get_global(filepath)
            if saved then
                callback(saved)
            end
        end
    )
    return filepath
end

Event.on_init(
    function ()
        for i = 1, #registered do
            local entry = registered[i]
            local defaults = {}
            for key, value in pairs(entry.tbl) do
                defaults[key] = value
            end
            entry.defaults = defaults
        end
    end
)

-- Register all known variables so that the backend can compare these
Event.on_first_event(
    function ()
        local known_fields = storage.known_fields
        if not known_fields then
            known_fields = {}
            storage.known_fields = known_fields
        end

        for i = 1, #registered do
            local entry = registered[i]
            local filepath = entry.filepath
            local saved = Global.get_global(entry.token) or Global.get_global(filepath)
            if not saved then
                saved = entry.tbl
                storage.tokens[filepath] = saved
                if entry.init_handler then
                    entry.init_handler(saved)
                    entry.callback(saved)
                end
            end

            local known = known_fields[filepath]
            local is_tracked = known ~= nil
            if not known then
                known = {}
                known_fields[filepath] = known
            end

            local has_new_fields = false
            local defaults = entry.defaults or entry.tbl
            for key, value in pairs(defaults) do
                if type(key) == 'string' and not known[key] then
                    known[key] = true
                    if is_tracked and saved[key] == nil then
                        saved[key] = value
                        has_new_fields = true
                    end
                end
            end

            if has_new_fields then
                entry.callback(saved)
            end
        end
    end
)

return Global
