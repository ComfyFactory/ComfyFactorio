-- one table to rule them all, for Comfy by Gerkiz
local Global = require 'utils.global'
local Server = require 'utils.server'
local Token = require 'utils.token'

local this = {}
local state = { settings = { maintenance = {} }, loaded = false }

Global.register(
    { this = this, state = state },
    function (tbl)
        this = tbl.this
        state = tbl.state
    end
)

local Public = {
    scenarios =
    {
        mountain_fortress = { scenario = 'Mountain_Fortress_v3', icon = 'item/locomotive' },
        journey = { scenario = 'Journey', icon = 'item/rocket-silo' },
        chronosphere = { scenario = 'Chronosphere', icon = 'item/accumulator' },
        expanse = { scenario = 'Expanse', icon = 'item/steel-chest' },
        fish_defender = { scenario = 'Fish_Defender', icon = 'item/raw-fish' },
        crab_defender = { scenario = 'Crab_Defender', icon = 'item/spidertron' },
        infestation_islands = { scenario = 'Infestation_Islands', icon = 'entity/biter-spawner' },
        labyrinth = { scenario = 'Labyrinth', icon = 'item/stone-wall' },
        planet_prison = { scenario = 'Planet_Prison', icon = 'item/submachine-gun' },
        towny = { scenario = 'Towny', icon = 'entity/market' },
        oarc = { scenario = 'Oarc', icon = 'item/radar' },
        dungeons = { scenario = 'Dungeons', icon = 'item/heavy-armor' },
        pirates = { scenario = 'Pirate_Ship', icon = 'item/cannon-shell' },
        biter_hatchery = { scenario = 'Biter_Hatchery', icon = 'item/automation-science-pack' },
        choppy = { scenario = 'Choppy', icon = 'item/wood' },
        minesweeper = { scenario = 'Minesweeper', icon = 'item/land-mine' },
        cave_miner = { scenario = 'Cave_Miner', icon = 'item/iron-ore' },
        spiral_troopers = { scenario = 'Spiral_Troopers', icon = 'item/burner-inserter' }
    },
    surface_name = 'lobby',
    mystery = 'mystery',
    mystery_icon = 'virtual-signal/signal-question-mark',
    plate_width = 6,
    plate_height = 8,
    step_ticks = 15,
    chart_ticks = 60 * 5,
    default_minimum_votes = 6
}

Public.plate_count = table_size(Public.scenarios) + 1

local direct_limit = 8
local group_size = 4
local chamber_radius = 10.5
local sub_cavern_radius = 9
local chamber_gap = 23
local plate_offset = 2

local groups = Public.plate_count > direct_limit and math.ceil(Public.plate_count / group_size) or 0
local main_radius = groups > 0 and 17 + math.max(0, groups - 4) * 2 or 14
local distance = main_radius + sub_cavern_radius + 6
local origin = { x = 0, y = 0 }
local cavern, fits
repeat
    cavern =
    {
        chambers = {},
        sub_caverns = {},
        tunnels = {},
        circles = { { center = origin, radius = main_radius, strength = 1.2 } }
    }
    if groups == 0 then
        for index = 1, Public.plate_count do
            local angle = (index - 1) / Public.plate_count * math.pi * 2 - math.pi / 2
            local length = distance + math.sin(index * 2.4) * 2
            local chamber = { x = math.floor(math.cos(angle) * length + 0.5), y = math.floor(math.sin(angle) * length + 0.5) }
            cavern.chambers[index] = chamber
            cavern.tunnels[#cavern.tunnels + 1] = { origin, chamber }
            cavern.circles[#cavern.circles + 1] = { center = chamber, radius = chamber_radius, strength = 0.8 }
        end
    end
    local index = 0
    for group = 1, groups do
        local angle = (group - 1) / groups * math.pi * 2 - math.pi / 2
        local position = { x = math.floor(math.cos(angle) * distance + 0.5), y = math.floor(math.sin(angle) * distance + 0.5) }
        local size = math.floor(Public.plate_count / groups) + (group <= Public.plate_count % groups and 1 or 0)
        local step = math.pi / (size == group_size and 3.4 or 2.8)
        cavern.sub_caverns[group] =
        {
            position = position,
            sign = { x = math.floor(math.cos(angle) * (main_radius - 1) + 0.5), y = math.floor(math.sin(angle) * (main_radius - 1) + 0.5) },
            first = index + 1,
            last = index + size
        }
        cavern.tunnels[#cavern.tunnels + 1] = { origin, position }
        cavern.circles[#cavern.circles + 1] = { center = position, radius = sub_cavern_radius, strength = 0.8 }
        for slot = 1, size do
            index = index + 1
            local chamber_angle = angle + (slot - (size + 1) / 2) * step
            local length = 28.5 + math.abs(math.sin(index * 2.4)) * 1.5
            local chamber = { x = math.floor(position.x + math.cos(chamber_angle) * length + 0.5), y = math.floor(position.y + math.sin(chamber_angle) * length + 0.5) }
            cavern.chambers[index] = chamber
            cavern.tunnels[#cavern.tunnels + 1] = { position, chamber }
            cavern.circles[#cavern.circles + 1] = { center = chamber, radius = chamber_radius, strength = 0.8 }
        end
    end

    fits = true
    for chamber_index, chamber in ipairs(cavern.chambers) do
        if math.sqrt(chamber.x ^ 2 + chamber.y ^ 2) < main_radius + chamber_radius + 3 then
            fits = false
        end
        for other_index = chamber_index + 1, #cavern.chambers do
            local other = cavern.chambers[other_index]
            if math.sqrt((chamber.x - other.x) ^ 2 + (chamber.y - other.y) ^ 2) < chamber_gap then
                fits = false
            end
        end
        for _, sub_cavern in ipairs(cavern.sub_caverns) do
            local position = sub_cavern.position
            if math.sqrt((chamber.x - position.x) ^ 2 + (chamber.y - position.y) ^ 2) < chamber_radius + sub_cavern_radius + 2 then
                fits = false
            end
        end
    end
    distance = distance + 1
until fits

local reach = main_radius
Public.plates = {}
for index, chamber in ipairs(cavern.chambers) do
    reach = math.max(reach, math.abs(chamber.x), math.abs(chamber.y))
    local center = { x = chamber.x, y = chamber.y + plate_offset }
    Public.plates[index] =
    {
        center = center,
        left_top = { x = center.x - Public.plate_width / 2, y = center.y - Public.plate_height / 2 },
        right_bottom = { x = center.x + Public.plate_width / 2, y = center.y + Public.plate_height / 2 }
    }
end
for group, sub_cavern in ipairs(cavern.sub_caverns) do
    local middle = (sub_cavern.first + sub_cavern.last) / 2
    for index = sub_cavern.first, sub_cavern.last do
        Public.plates[index].group = group
        Public.plates[index].sign = { x = sub_cavern.sign.x, y = sub_cavern.sign.y + (index - middle) * 1.2 }
    end
end
Public.map_size = math.ceil((reach + 18) / 16) * 32
Public.circles = cavern.circles
Public.tunnels = cavern.tunnels

local dataset = 'scenario_settings'
local dataset_key = 'lobby'
local default_servers = { '4', '5', '6', '7' }
local default_show_center_text = false
local default_colors =
{
    { 225, 155, 85 },
    { 120, 170, 220 },
    { 130, 185, 120 },
    { 215, 115, 105 },
    { 215, 200, 150 },
    { 105, 185, 180 },
    { 200, 200, 200 }
}
local number_settings =
{
    cooldown_minutes = { default = 30, minimum = 0, maximum = 1440 },
    minimum_choices = { default = 3, minimum = 0, maximum = 100 },
    voting_seconds = { default = 90, minimum = 5, maximum = 3600 },
    rush_seconds = { default = 15, minimum = 1, maximum = 3600 },
    rush_share = { default = 0.66, minimum = 0.01, maximum = 1 },
    quorum_share = { default = 0.33, minimum = 0, maximum = 1 },
    afk_seconds = { default = 120, minimum = 10, maximum = 86400 },
    departure_seconds = { default = 10, minimum = 1, maximum = 600 },
    save_choice_seconds = { default = 20, minimum = 5, maximum = 600 },
    launch_timeout_seconds = { default = 180, minimum = 30, maximum = 3600 },
    empty_map_minutes = { default = 360, minimum = 5, maximum = 10080 },
    restart_seconds = { default = 60, minimum = 1, maximum = 3600 },
    idle_glow = { default = 0.2, minimum = 0, maximum = 1 },
    chart_icon_size = { default = 12, minimum = 1, maximum = 100 },
    chart_text_scale = { default = 8, minimum = 0.1, maximum = 50 }
}

--- Returns the lobby table
---@return table
function Public.get()
    return this
end

function Public.get_settings()
    return state.settings
end

function Public.save_settings()
    if state.loaded then
        Server.set_data(dataset, dataset_key, state.settings)
    end
end

function Public.get_values()
    local settings = state.settings
    local values = {}
    for key, setting in pairs(number_settings) do
        local value = tonumber(settings[key]) or setting.default
        values[key] = math.min(math.max(value, setting.minimum), setting.maximum)
    end

    values.show_center_text = default_show_center_text
    if type(settings.show_center_text) == 'boolean' then
        values.show_center_text = settings.show_center_text
    end

    values.colors = {}
    if type(settings.colors) == 'table' then
        for _, color in ipairs(settings.colors) do
            if type(color) == 'table' then
                local red = tonumber(color[1])
                local green = tonumber(color[2])
                local blue = tonumber(color[3])
                if red and green and blue then
                    values.colors[#values.colors + 1] = { red, green, blue }
                end
            end
        end
    end
    if #values.colors == 0 then
        values.colors = default_colors
    end
    return values
end

function Public.get_minimum_votes()
    local minimum_votes = tonumber(state.settings.minimum_votes)
    if not minimum_votes then
        return Public.default_minimum_votes
    end
    return math.max(1, math.floor(minimum_votes))
end

function Public.get_servers()
    local servers = {}
    local configured = state.settings.servers
    for _, number in ipairs(type(configured) == 'table' and configured or default_servers) do
        servers[#servers + 1] = tostring(number)
    end
    return servers
end

local load_settings_token =
    Token.register(
        function (data)
            if data.cancelled then
                return
            end
            local settings = type(data.value) == 'table' and data.value or {}
            settings.maintenance = type(settings.maintenance) == 'table' and settings.maintenance or {}
            state.settings = settings
            state.loaded = true
            local has_missing = false
            for key, setting in pairs(number_settings) do
                if settings[key] == nil then
                    settings[key] = setting.default
                    has_missing = true
                end
            end
            if settings.show_center_text == nil then
                settings.show_center_text = default_show_center_text
                has_missing = true
            end
            if settings.colors == nil then
                settings.colors = default_colors
                has_missing = true
            end
            if settings.minimum_votes == nil then
                settings.minimum_votes = Public.default_minimum_votes
                has_missing = true
            end
            if settings.servers == nil then
                settings.servers = Public.get_servers()
                has_missing = true
            end
            for key in pairs(Public.scenarios) do
                if settings.maintenance[key] == nil then
                    settings.maintenance[key] = { active = false, message = '' }
                    has_missing = true
                end
            end
            if has_missing then
                Public.save_settings()
            end
        end
    )

function Public.load_settings()
    Server.try_get_data(dataset, dataset_key, load_settings_token)
end

--- Tracks the dataset from the backend if a scenario gets changed
Server.on_data_set_changed(
    dataset,
    function (data)
        if data.key == dataset_key then
            local settings = type(data.value) == 'table' and data.value or {}
            settings.maintenance = type(settings.maintenance) == 'table' and settings.maintenance or {}
            state.settings = settings
            state.loaded = true
        end
    end
)

return Public
