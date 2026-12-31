local Public = require 'maps.mountain_fortress_v3.table'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local Math = require 'utils.math.math'
local Constants = require 'maps.mountain_fortress_v3.terrains.constants'
local Common = require 'maps.mountain_fortress_v3.terrains.common'

local zone_settings = Constants.zone_settings
local custom_stone_wall = Constants.custom_stone_wall
local tree_raffle = Constants.tree_raffle
local size_of_tree_raffle = Constants.size_of_tree_raffle
local scrap_entities_friendly = Constants.scrap_entities_friendly
local scrap_entities_friendly_index = Constants.scrap_entities_friendly_index
local ruin_block = Constants.ruin_block
local ruin_street = Constants.ruin_street
local heap_x = Constants.heap_x
local heap_y = Constants.heap_y
local depot_x = Constants.depot_x
local depot_y = Constants.depot_y
local depot_aisle = Constants.depot_aisle

local seasonal_noise = Common.seasonal_noise
local get_scrap_mineable_entities = Common.get_scrap_mineable_entities
local place_wagon = Common.place_wagon
local spawn_turret = Common.spawn_turret
local spawn_treasure = Common.spawn_treasure
local get_ground_tile = Common.get_ground_tile
local spawn_zone_worm = Common.spawn_zone_worm
local spawn_zone_rock = Common.spawn_zone_rock
local get_cell_random = Common.get_cell_random
local add_tile = Common.add_tile
local add_entity = Common.add_entity
local add_oil = Common.add_oil
local add_water = Common.add_water
local spawn_toxic_worm = Common.spawn_toxic_worm
local spawn_scrap = Common.spawn_scrap

local function zone_ruins_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets

    local local_x = p.x % ruin_block
    local local_y = p.y % ruin_block
    local decay = seasonal_noise('small_caves_2', p, seed, 54001)

    if local_x < ruin_street or local_y < ruin_street then
        local street = decay > 0.35 and 'dirt-5' or (decay > 0 and 'stone-path' or 'concrete')
        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, street), position = p }
        if place_wagon(data, adjusted_zones) then
            return
        end
        if decay > 0.35 and Math.random(1, 3) == 1 then
            spawn_zone_rock(entities, p, adjusted_zones)
        elseif Math.random(1, 200) == 1 then
            entities[#entities + 1] = { name = scrap_entities_friendly[Math.random(1, scrap_entities_friendly_index)], position = p, force = 'neutral' }
        elseif Math.random(1, 700) == 1 then
            spawn_zone_worm(entities, p)
        end
        return
    end

    local kind = get_cell_random(Math.floor(p.x / ruin_block), Math.floor(p.y / ruin_block), seed)()

    if kind < 0.35 then
        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'dirt-7'), position = p }
        if Math.random(1, 5) > 2 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
        return
    end

    if kind < 0.55 then
        local dx = local_x - (ruin_block + ruin_street) / 2
        local dy = local_y - (ruin_block + ruin_street) / 2
        if kind < 0.45 and dx * dx + dy * dy < 49 then
            tiles[#tiles + 1] = { name = 'water', position = p }
            if Math.random(1, 16) == 1 then
                entities[#entities + 1] = { name = 'fish', position = p }
            end
            return
        end
        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'grass-1'), position = p }
        if Math.random(1, 7) == 1 then
            entities[#entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
        end
        if Math.random(1, 256) == 1 then
            markets[#markets + 1] = p
        end
        return
    end

    local garrison = kind > 0.85
    tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, garrison and 'red-refined-concrete' or 'refined-concrete'), position = p }
    local inset_x = Math.min(local_x - ruin_street, ruin_block - 1 - local_x)
    local inset_y = Math.min(local_y - ruin_street, ruin_block - 1 - local_y)
    local inset = Math.min(inset_x, inset_y)
    if inset == 2 then
        if decay < 0.3 and Math.random(1, 4) > 1 then
            entities[#entities + 1] = { name = custom_stone_wall, position = p, force = 'neutral' }
        end
        return
    end
    if inset < 2 then
        return
    end

    if garrison then
        if Math.random(1, 96) == 1 then
            spawn_turret(entities, p, Math.random(1, 8) == 1 and 3 or 4)
        elseif Math.random(1, 128) == 1 then
            spawn_treasure(data, p, 'steel-chest')
        end
        return
    end

    if Math.random(1, 12) == 1 then
        local scrap_mineable_entities, scrap_mineable_entities_index = get_scrap_mineable_entities(p)
        entities[#entities + 1] =
        {
            name = scrap_mineable_entities[Math.random(1, scrap_mineable_entities_index)],
            position = p,
            force = 'neutral'
        }
    elseif Math.random(1, 400) == 1 then
        spawn_treasure(data, p, 'wooden-chest')
    elseif Math.random(1, 300) == 1 then
        Public.spawn_random_buildings(buildings, p)
    end
end

local function zone_crash_site_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities
    data.scrap_zone = true

    local next_random = get_cell_random(data.index, 13, seed)
    local wreck_x = (next_random() - 0.5) * Orient.zone_width() * 0.4
    local wreck_depth = 400 + next_random() * 120
    local slant = (next_random() - 0.5) * 0.8
    local depth = Math.abs(p.y) % zone_settings.zone_depth
    local from_wreck_x = p.x - wreck_x
    local from_wreck_y = depth - wreck_depth
    local distance = Math.sqrt(from_wreck_x * from_wreck_x + from_wreck_y * from_wreck_y)
    local rough = seasonal_noise('cave_ponds', p, seed, 74001)

    if distance < 46 + rough * 8 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'nuclear-ground'))
        if distance > 32 then
            if Math.random(1, 4) > 1 then
                spawn_scrap(data, p)
            end
        elseif Math.random(1, 60) == 1 then
            entities[#entities + 1] = { name = scrap_entities_friendly[Math.random(1, scrap_entities_friendly_index)], position = p, force = 'neutral' }
        elseif Math.random(1, 60) == 1 then
            spawn_turret(entities, p, Math.random(1, 6) == 1 and 3 or 4)
        elseif Math.random(1, 90) == 1 then
            spawn_treasure(data, p, 'steel-chest')
        elseif Math.random(1, 60) == 1 then
            add_oil(data, p)
        end
        return
    end

    local from_furrow = Math.abs(from_wreck_x - from_wreck_y * slant)
    if from_wreck_y < 0 and from_furrow < 15 + rough * 5 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-6'))
        if place_wagon(data, adjusted_zones) then
            return
        end
        if Math.random(1, 9) == 1 then
            spawn_scrap(data, p)
        elseif Math.random(1, 180) == 1 then
            spawn_zone_worm(entities, p)
        elseif Math.random(1, 250) == 1 then
            entities[#entities + 1] = { name = 'land-mine', position = p, force = 'enemy' }
        end
        return
    end

    local debris = seasonal_noise('scrapyard', p, seed, 74002)
    if debris > 0.62 then
        add_water(data, p, 'water')
        return
    end
    add_tile(data, p, get_ground_tile(adjusted_zones, debris > 0 and 'dirt-7' or 'dirt-5'))
    if debris > -0.12 and debris < 0.16 then
        if Math.random(1, 2) == 1 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
        return
    end
    if debris > 0.3 or debris < -0.4 then
        if Math.random(1, 5) > 1 then
            spawn_scrap(data, p)
        elseif Math.random(1, 25) == 1 then
            spawn_zone_worm(entities, p)
        end
        return
    end
    if Math.random(1, 200) == 1 then
        spawn_zone_worm(entities, p)
    elseif Math.random(1, 500) == 1 then
        spawn_turret(entities, p, Math.random(1, 8) == 1 and 3 or 4)
    elseif Math.random(1, 1400) == 1 then
        add_oil(data, p)
    elseif Math.random(1, 3000) == 1 then
        data.markets[#data.markets + 1] = p
    end
end

local function zone_junkyard_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities
    data.scrap_zone = true

    local row = Math.floor(p.y / heap_y)
    local px = p.x + (row % 2) * heap_x / 2
    local next_random = get_cell_random(Math.floor(px / heap_x), row, seed)
    local kind = next_random()
    local dx = (px % heap_x - heap_x / 2) / (heap_x / 2 - 4)
    local dy = (p.y % heap_y - heap_y / 2) / (heap_y / 2 - 4)
    local heap = dx * dx * dx * dx + dy * dy * dy * dy + seasonal_noise('cave_ponds', p, seed, 75001) * 0.2

    if heap > 0.85 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'concrete'))
        if place_wagon(data, adjusted_zones) then
            return
        end
        if Math.random(1, 220) == 1 then
            spawn_zone_worm(entities, p)
        elseif Math.random(1, 420) == 1 then
            spawn_turret(entities, p, Math.random(1, 8) == 1 and 3 or 4)
        elseif Math.random(1, 500) == 1 then
            entities[#entities + 1] = { name = 'land-mine', position = p, force = 'enemy' }
        elseif Math.random(1, 3000) == 1 then
            data.markets[#data.markets + 1] = p
        end
        return
    end

    if kind < 0.45 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-7'))
        if Math.random(1, 5) > 1 then
            spawn_scrap(data, p)
        end
    elseif kind < 0.72 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-6'))
        if Math.random(1, 4) > 1 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
    elseif kind < 0.82 then
        add_water(data, p, heap < 0.4 and 'deepwater-green' or 'water-green')
    elseif kind < 0.9 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'red-refined-concrete'))
        if Math.random(1, 60) == 1 then
            add_oil(data, p)
        elseif Math.random(1, 60) == 1 then
            spawn_toxic_worm(data, p)
        end
    else
        add_tile(data, p, get_ground_tile(adjusted_zones, 'refined-concrete'))
        if Math.random(1, 45) == 1 then
            entities[#entities + 1] = { name = scrap_entities_friendly[Math.random(1, scrap_entities_friendly_index)], position = p, force = 'neutral' }
        elseif Math.random(1, 80) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        elseif Math.random(1, 90) == 1 then
            Public.spawn_random_buildings(data.buildings, p)
        end
    end
end

local function zone_depot_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities
    local local_x = p.x % depot_x
    local local_y = p.y % depot_y

    if local_x < depot_aisle or local_y < depot_aisle then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'stone-path'))
        if place_wagon(data, adjusted_zones) then
            return
        end
        if Math.random(1, 300) == 1 then
            spawn_zone_worm(entities, p)
        elseif Math.random(1, 36) == 1 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
        return
    end

    local kind = get_cell_random(Math.floor(p.x / depot_x), Math.floor(p.y / depot_y), seed + 94001)()
    local room_x = local_x - depot_aisle
    local room_y = local_y - depot_aisle
    local collapse = seasonal_noise('small_caves_2', p, seed, 94002)

    if collapse > 0.42 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-7'))
        if Math.random(1, 100) <= 65 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
        return
    end

    if kind < 0.62 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'refined-concrete'))
        local rack_row = room_y % 6
        local rack = rack_row >= 2 and rack_row < 4 and room_x >= 2 and room_x < 46 and room_x % 16 < 13
        if rack then
            if Math.random(1, 100) <= 82 then
                entities[#entities + 1] = { name = custom_stone_wall, position = p, force = 'neutral' }
            elseif Math.random(1, 45) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
        elseif Math.random(1, 600) == 1 then
            spawn_turret(entities, p, 4)
        elseif Math.random(1, 280) == 1 then
            spawn_zone_worm(entities, p)
        end
        return
    end

    if kind < 0.82 then
        local dx = room_x - 24
        local dy = room_y - 19
        local from_center = dx * dx + dy * dy
        if from_center < 36 then
            add_water(data, p, 'water')
            return
        end
        add_tile(data, p, get_ground_tile(adjusted_zones, 'grass-2'))
        if Math.random(1, 14) == 1 then
            add_entity(data, p, tree_raffle[Math.random(1, size_of_tree_raffle)])
        elseif Math.random(1, 420) == 1 then
            data.markets[#data.markets + 1] = p
        elseif Math.random(1, 700) == 1 then
            Public.spawn_random_buildings(data.buildings, p)
        end
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, 'red-refined-concrete'))
    if Math.random(1, 200) == 1 then
        spawn_turret(entities, p, Math.random(1, 8) == 1 and 3 or 4)
    elseif Math.random(1, 220) == 1 then
        spawn_treasure(data, p, 'steel-chest')
    elseif Math.random(1, 260) == 1 then
        add_oil(data, p)
    end
end

return
{
    zone_ruins_1 = zone_ruins_1,
    zone_crash_site_1 = zone_crash_site_1,
    zone_junkyard_1 = zone_junkyard_1,
    zone_depot_1 = zone_depot_1
}
