local Public = require 'maps.mountain_fortress_v3.table'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local simplex_noise = require 'utils.math.simplex_noise'.d2
local Biters = require 'modules.wave_defense.biter_rolls'
local Math = require 'utils.math.math'
local Constants = require 'maps.mountain_fortress_v3.terrains.constants'

local is_modded = Constants.is_modded
local zone_settings = Constants.zone_settings
local worm_level_modifier = Constants.worm_level_modifier
local wagon_raffle = Constants.wagon_raffle
local size_of_gleba_harvest_tiles = Constants.size_of_gleba_harvest_tiles
local size_of_water_tiles = Constants.size_of_water_tiles

local function get_gleba_harvest_tile_index(p, seed)
    local noise = simplex_noise(p.x * 0.025, p.y * 0.025, seed + 987)
    local index = Math.floor(((noise + 1) * 0.5) * size_of_gleba_harvest_tiles) + 1
    if index < 1 then index = 1 end
    if index > size_of_gleba_harvest_tiles then index = size_of_gleba_harvest_tiles end
    return index
end

local function get_water_tile_index(p, seed)
    local noise = simplex_noise(p.x * 0.025, p.y * 0.025, seed + 987)
    local index = Math.floor(((noise + 1) * 0.5) * size_of_water_tiles) + 1
    if index < 1 then index = 1 end
    if index > size_of_water_tiles then index = size_of_water_tiles end
    return index
end

local callback =
{
    [1] = { callback = Public.refill_turret_callback, data = Public.firearm_magazine_ammo },
    [2] = { callback = Public.refill_turret_callback, data = Public.piercing_rounds_magazine_ammo },
    [3] = { callback = Public.refill_turret_callback, data = Public.uranium_rounds_magazine_ammo },
    [4] = { callback = Public.refill_turret_callback, data = Public.uranium_rounds_magazine_ammo },
    [5] = { callback = Public.refill_liquid_turret_callback, data = Public.light_oil_ammo },
    [6] = { callback = Public.refill_artillery_turret_callback, data = Public.artillery_shell_ammo }
}

local turret_list = {}

local function make_weights(zones)
    local weights = {}
    for _, entry in ipairs(zones) do
        weights[entry.zone] = { cb = callback[entry.cb], prob = entry.prob }
    end
    return weights
end

local function seasonal_noise(name, p, seed, offset)
    local az = Public.get('adjusted_zones')
    local season = (az and az.season) or 0

    local s = seed + offset + (season * 5000)

    local n = Public.get_noise(name, p, s)

    if name == "cave_rivers" then
        n = n * (1 + season * 0.02)
    elseif name == "cave_rivers_2" then
        n = n * (1 + season * 0.015)
    elseif name == "small_caves" then
        n = n * (1 + season * 0.01)
    elseif name == "no_rocks_3" then
        n = n * (1 - season * 0.01)
    elseif name == "no_rocks_2" then
        n = n * (1 - season * 0.008)
    elseif name == "cave_ponds" then
        n = n * (1 + season * 0.012)
    elseif name == "large_caves" then
        n = n * (1 + season * 0.01)
    elseif name == "dungeons" then
        n = n * (1 + season * 0.008)
    end

    return n
end

local function noise_shift(base_min, base_max)
    local az = Public.get('adjusted_zones')
    local season = (az and az.season) or 1
    local shift = season * 0.005
    return base_min - shift, base_max + shift
end

local function get_gun_weights(unlock_zone)
    local weights = {}
    local probs = { 100, 90, 70, 50, 30, 10 }
    for zone = unlock_zone, #probs do
        weights[#weights + 1] =
        {
            zone = zone,
            cb = Math.min(zone, 4),
            prob = probs[zone]
        }
    end
    return weights
end

local function get_laser_weights(unlock_zone)
    local weights = {}
    local probs = { [2] = 10, [3] = 30, [4] = 50, [5] = 70, [6] = 90 }
    for zone = unlock_zone, 6 do
        if probs[zone] then
            weights[#weights + 1] =
            {
                zone = zone,
                cb = nil,
                prob = probs[zone]
            }
        end
    end
    return weights
end

if is_modded then
    for i = 1, 5 do
        turret_list[#turret_list + 1] =
        {
            name = "mtn-addon-gun-turret-" .. i,
            weights = make_weights(get_gun_weights(i))
        }
    end

    for i = 1, 9 do
        turret_list[#turret_list + 1] =
        {
            name = "mtn-addon-laser-turret-" .. i,
            weights = make_weights(get_laser_weights(i))
        }
    end
else
    turret_list =
    {
        {
            name = "gun-turret",
            weights = make_weights(
                {
                    { zone = 1, cb = 1, prob = 100 },
                    { zone = 2, cb = 2, prob = 90 },
                    { zone = 3, cb = 3, prob = 70 },
                    { zone = 4, cb = 4, prob = 50 },
                })
        }
    }
end

table.insert(turret_list,
    {
        name = "flamethrower-turret",
        weights = make_weights(
            {
                { zone = 0, cb = 5, prob = 0 },
                { zone = 1, cb = 5, prob = 0 },
                { zone = 2, cb = 5, prob = 20 },
                { zone = 3, cb = 5, prob = 25 },
                { zone = 4, cb = 5, prob = 30 },
                { zone = 5, cb = 5, prob = 40 },
                { zone = 6, cb = 5, prob = 60 },
                { zone = 7, cb = 5, prob = 90 },
            })
    })

table.insert(turret_list,
    {
        name = "artillery-turret",
        weights = make_weights(
            {
                { zone = 0, cb = 6, prob = 0 },
                { zone = 1, cb = 6, prob = 0 },
                { zone = 2, cb = 6, prob = 0 },
                { zone = 3, cb = 6, prob = 0 },
                { zone = 4, cb = 6, prob = 0 },
                { zone = 5, cb = 6, prob = 0 },
                { zone = 6, cb = 6, prob = 0 },
                { zone = 7, cb = 6, prob = 20 },
                { zone = 8, cb = 6, prob = 30 },
                { zone = 9, cb = 6, prob = 60 },
                { zone = 10, cb = 6, prob = 100 },
            })
    })

local function get_scrap_mineable_entities(p)
    local default_entities =
    {
        'crash-site-spaceship-wreck-small-1',
        'crash-site-spaceship-wreck-small-1',
        'crash-site-spaceship-wreck-small-2',
        'crash-site-spaceship-wreck-small-2',
        'crash-site-spaceship-wreck-small-3',
        'crash-site-spaceship-wreck-small-3',
        'crash-site-spaceship-wreck-small-4',
        'crash-site-spaceship-wreck-small-4',
        'crash-site-spaceship-wreck-small-5',
        'crash-site-spaceship-wreck-small-5',
        'crash-site-spaceship-wreck-small-6'
    }

    if not is_modded then
        return default_entities, #default_entities
    end

    local depth = Math.abs(p.y)
    local zone_depth = zone_settings.zone_depth

    local thresholds =
    {
        { limit = 1.5, entity = 'mineable-wreckage-1' },
        { limit = 2.5, entity = 'mineable-wreckage-1' },
        { limit = 3.5, entity = 'mineable-wreckage-2' },
        { limit = 4.5, entity = 'mineable-wreckage-2' },
        { limit = 5.5, entity = 'mineable-wreckage-2' },
        { limit = 6.5, entity = 'mineable-wreckage-3' },
        { limit = 7.5, entity = 'mineable-wreckage-3' },
        { limit = 8.5, entity = 'mineable-wreckage-4' },
        { limit = 9.5, entity = 'mineable-wreckage-5' },
        { limit = 10.5, entity = 'mineable-wreckage-6' }
    }

    for _, t in ipairs(thresholds) do
        if depth < zone_depth * t.limit then
            return { t.entity }, 1
        end
    end

    return default_entities, #default_entities
end

local function get_closest_weight(weights, zone)
    local closest = nil
    for z, _ in pairs(weights) do
        if z <= zone and (not closest or z > closest) then
            closest = z
        end
    end
    return closest
end

local function get_weighted_turret(zone)
    local weighted_pool = {}

    for _, turret in ipairs(turret_list) do
        local fallback_zone = get_closest_weight(turret.weights, zone)
        if fallback_zone then
            local entry = turret.weights[fallback_zone]
            if entry and entry.prob > 0 then
                for _ = 1, entry.prob do
                    table.insert(weighted_pool,
                        {
                            name = turret.name,
                            callback = entry.cb
                        })
                end
            end
        end
    end

    if #weighted_pool == 0 then
        return
        {
            name = turret_list[1].name,
            callback = turret_list[1] and turret_list[1].weights and turret_list[1].weights[1] and turret_list[1].weights[1].cb or nil
        }
    end

    return weighted_pool[Math.random(#weighted_pool)]
end

local function is_position_near(area, table_to_check)
    local status = false
    local function inside(pos)
        local lt = area.left_top
        local rb = area.right_bottom

        return pos.x >= lt.x and pos.y >= lt.y and pos.x <= rb.x and pos.y <= rb.y
    end

    for i = 1, #table_to_check do
        if inside(table_to_check[i]) then
            status = true
        end
    end

    return status
end

local function place_wagon(data, adjusted_zones)
    local final_battle = Public.get('final_battle')
    if final_battle then
        return
    end

    local x_min = (-Orient.zone_width() / 2) + 10
    local x_max = (Orient.zone_width() / 2) - 10

    if data.x < x_min then
        return
    end
    if data.x > x_max then
        return
    end

    local placed_trains_in_zone = Public.get('placed_trains_in_zone')
    if not placed_trains_in_zone.randomized then
        placed_trains_in_zone.limit = Math.random(0, 1)
        placed_trains_in_zone.randomized = true
        placed_trains_in_zone = Public.get('placed_trains_in_zone')
    end

    if not data.new_zone then
        data.new_zone = 1
    end

    if data.new_zone == adjusted_zones.size then
        data.new_zone = 1
    end

    if data.current_zone == adjusted_zones.size then
        local new_zone = placed_trains_in_zone.zones[data.new_zone]
        if new_zone then
            new_zone.placed = 0
            new_zone.positions = {}
            data.new_zone = data.new_zone + 1
        end
    end

    local zone = placed_trains_in_zone.zones[data.current_zone]
    if not zone then
        placed_trains_in_zone.zones[data.current_zone] =
        {
            placed = 0,
            positions = {}
        }
        zone = placed_trains_in_zone.zones[data.current_zone]
    end

    if zone.placed >= placed_trains_in_zone.limit then
        return
    end

    local tiles = data.tiles
    local entities = data.entities
    local top_y = Orient.chunk_progression(data.top_x, data.top_y)
    local position = { x = data.x, y = top_y + Math.random(4, 12) * 2 }
    local world_position = Orient.to_world(position)
    local wagon_mineable =
    {
        callback = Public.disable_minable_and_ICW_callback,
        delayed_callback = Public.remove_colliding_entities_callback,
    }

    local rail_mineable =
    {
        callback = Public.disable_destructible_callback
    }

    local radius = 300
    local area =
    {
        left_top = { x = position.x - radius, y = position.y - radius },
        right_bottom = { x = position.x + radius, y = position.y + radius }
    }

    if is_position_near(area, zone.positions) then
        return
    end

    local direction

    local r1 = Math.random(2, 4) * 2
    local r2 = Math.random(2, 4) * 2
    local wx = world_position.x
    local wy = world_position.y
    local x1, y1, x2, y2

    if Math.random(1, 2) == 1 then
        direction = 0
        x1, y1, x2, y2 = wx, wy - r1, wx + 1, wy + r2
    else
        direction = 4
        x1, y1, x2, y2 = wx - r1, wy, wx + r2, wy + 1
    end

    for x = x1, x2 do
        for y = y1, y2 do
            local lp = Orient.to_logical({ x = x, y = y })
            tiles[#tiles + 1] = { name = adjusted_zones.starting_tile, position = lp }
            entities[#entities + 1] =
            {
                name = 'straight-rail',
                position = lp,
                force = 'player',
                direction = direction,
                callback = rail_mineable
            }
        end
    end
    entities[#entities + 1] =
    {
        name = wagon_raffle[Math.random(1, #wagon_raffle)],
        position = position,
        force = 'player',
        callback = wagon_mineable
    }

    zone.placed = zone.placed + 1
    zone.positions[#zone.positions + 1] = position

    return true
end

local function get_oil_amount(p)
    return (Math.abs(p.y) * 200 + 10000) * Math.random(75, 125) * 0.01
end

local function spawn_turret(entities, p, probability)
    local direction = Orient.entity_direction()

    local turret = get_weighted_turret(probability)

    entities[#entities + 1] =
    {
        name = turret.name,
        position = p,
        force = 'enemy',
        callback = turret.callback or nil,
        direction = direction,
        collision = true,
        note = true
    }
end

local function spawn_treasure(data, p, name)
    data.treasure[#data.treasure + 1] = { position = p, chest = name, zone = data.current_zone or 1 }
end

local function get_ground_tile(adjusted_zones, fallback)
    local raffle = adjusted_zones.tiles_raffle
    return raffle and raffle[Math.random(1, #raffle)] or fallback
end

local function spawn_zone_worm(entities, p)
    Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
    entities[#entities + 1] =
    {
        name = Biters.wave_defense_roll_worm_name(),
        position = p,
        force = 'enemy',
        note = true
    }
end

local function spawn_zone_rock(entities, p, adjusted_zones)
    entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
end

local function get_path_center(p, seed)
    return seasonal_noise('cave_rivers', { x = 0, y = p.y * 0.55 }, seed, 77123) * Orient.zone_width() * 0.4
end

local function get_cell_random(cell_x, cell_y, seed)
    local modulus = 67108859
    local state = seed % modulus
    state = (state * state + state * 3 + 7919) % modulus
    state = (state + cell_x * 104729) % modulus
    state = (state * state + state * 3 + 7919) % modulus
    state = (state + cell_y * 130363) % modulus
    state = (state * state + state * 3 + 7919) % modulus
    state = (state * state + state * 3 + 7919) % modulus
    return function ()
        state = (state * state + state * 3 + 7919) % modulus
        return state / modulus
    end
end

local function add_tile(data, p, name)
    data.tiles[#data.tiles + 1] = { name = name, position = p }
end

local function add_entity(data, p, name)
    data.entities[#data.entities + 1] = { name = name, position = p }
end

local function add_oil(data, p)
    data.entities[#data.entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
end

local function add_water(data, p, name)
    add_tile(data, p, name)
    if Math.random(1, 48) == 1 then
        add_entity(data, p, 'fish')
    end
end

local function spawn_toxic_worm(data, p)
    Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
    data.entities[#data.entities + 1] =
    {
        name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
        position = p,
        force = 'enemy',
        note = true
    }
end

local function spawn_scrap(data, p)
    local scrap_mineable_entities, scrap_mineable_entities_index = get_scrap_mineable_entities(p)
    data.entities[#data.entities + 1] =
    {
        name = scrap_mineable_entities[Math.random(1, scrap_mineable_entities_index)],
        position = p,
        force = 'neutral'
    }
end

local function place_trail(p, data, adjusted_zones, half_width, tile)
    local edge = seasonal_noise('cave_ponds', p, data.seed, 60001) * 3
    if Math.abs(p.x - get_path_center(p, data.seed)) >= half_width + edge then
        return false
    end
    add_tile(data, p, get_ground_tile(adjusted_zones, tile))
    if not place_wagon(data, adjusted_zones) then
        if Math.random(1, 400) == 1 then
            spawn_zone_worm(data.entities, p)
        elseif Math.random(1, 48) == 1 then
            spawn_zone_rock(data.entities, p, adjusted_zones)
        end
    end
    return true
end

return
{
    get_gleba_harvest_tile_index = get_gleba_harvest_tile_index,
    get_water_tile_index = get_water_tile_index,
    seasonal_noise = seasonal_noise,
    noise_shift = noise_shift,
    get_scrap_mineable_entities = get_scrap_mineable_entities,
    place_wagon = place_wagon,
    get_oil_amount = get_oil_amount,
    spawn_turret = spawn_turret,
    spawn_treasure = spawn_treasure,
    get_ground_tile = get_ground_tile,
    spawn_zone_worm = spawn_zone_worm,
    spawn_zone_rock = spawn_zone_rock,
    get_path_center = get_path_center,
    get_cell_random = get_cell_random,
    add_tile = add_tile,
    add_entity = add_entity,
    add_oil = add_oil,
    add_water = add_water,
    spawn_toxic_worm = spawn_toxic_worm,
    spawn_scrap = spawn_scrap,
    place_trail = place_trail
}
