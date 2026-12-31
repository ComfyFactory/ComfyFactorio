local Public = require 'maps.mountain_fortress_v3.table'
local Biters = require 'modules.wave_defense.biter_rolls'
local Math = require 'utils.math.math'
local Constants = require 'maps.mountain_fortress_v3.terrains.constants'
local Common = require 'maps.mountain_fortress_v3.terrains.common'

local worm_level_modifier = Constants.worm_level_modifier
local custom_stone_wall = Constants.custom_stone_wall
local tree_raffle = Constants.tree_raffle
local size_of_tree_raffle = Constants.size_of_tree_raffle
local gleba_harvest_tiles = Constants.gleba_harvest_tiles
local wildwood_trees = Constants.wildwood_trees
local plantation_x = Constants.plantation_x
local plantation_y = Constants.plantation_y
local plantation_trees = Constants.plantation_trees
local burnt_trees = Constants.burnt_trees
local thicket_plot = Constants.thicket_plot
local thicket_trees = Constants.thicket_trees

local get_gleba_harvest_tile_index = Common.get_gleba_harvest_tile_index
local seasonal_noise = Common.seasonal_noise
local place_wagon = Common.place_wagon
local get_oil_amount = Common.get_oil_amount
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
local place_trail = Common.place_trail

local function zone_gleba_forest_1(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local buildings = data.buildings
    local tiles = data.tiles
    local entities = data.entities
    local markets = data.markets
    if not data.gleba_zone then
        data.gleba_zone = true
        data.forest_zone = true
        return
    end

    local zone_data = adjusted_zones.gleba[data.index]
    if not zone_data then
        error('No zone data found for index: ' .. data.index)
        return
    end

    local small_caves = seasonal_noise('dungeons', p, seed, seed)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    --Resource Spots
    if smol_areas < 0.055 and smol_areas > -0.025 then
        tiles[#tiles + 1] = { name = 'deepwater-green', position = p }
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
        if Math.random(1, 128) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        return
    end

    --Chasms
    if noise_cave_ponds < 0.101 and noise_cave_ponds > -0.102 then
        if small_caves > 0.52 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            -- spawn some random grilled fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'grilled-fish', position = p }
            end
            return
        end
        if small_caves < -0.52 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            -- spawn some random cooked fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'cooked-fish', position = p }
            end
            return
        end
    end

    --Water Ponds
    if noise_cave_ponds > 0.670 then
        if noise_cave_ponds > 0.750 then
            tiles[#tiles + 1] = { name = zone_data.main_tile, position = p }
            if Math.random(1, 4) == 1 then
                markets[#markets + 1] = p
            end
            if Math.random(1, 4) == 1 then
                entities[#entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
            end
            return
        end
        tiles[#tiles + 1] = { name = 'deepwater', position = p }
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    --Rivers
    local cave_rivers = seasonal_noise('cave_rivers', p, seed, seed)
    if cave_rivers < 0.041 and cave_rivers > -0.042 then
        if noise_cave_ponds > 0 then
            tiles[#tiles + 1] = { name = 'water-shallow', position = p }
            if Math.random(1, 64) == 1 then
                entities[#entities + 1] = { name = 'fish', position = p }
            end
            return
        end
    end

    if noise_cave_ponds > 0.74 then
        tiles[#tiles + 1] = { name = zone_data.main_tile, position = p }
        if cave_rivers < -0.502 then
            tiles[#tiles + 1] = { name = zone_data.secondary_tile, position = p }
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
        end
        return
    end

    local no_rocks = seasonal_noise('no_rocks', p, seed, seed)
    --Worm oil Zones
    if -Math.abs(p.y) < -64 + noise_cave_ponds * 10 then
        if no_rocks < 0.11 and no_rocks > -0.11 then
            if small_caves > 0.31 then
                tiles[#tiles + 1] = { name = 'brown-refined-concrete', position = p }
                if Math.random(1, 450) == 1 then
                    if Math.random(1, 30) == 1 then
                        entities[#entities + 1] = { name = 'fluorine-vent', position = p, amount = get_oil_amount(p) }
                    elseif Math.random(1, 15) == 1 then
                        entities[#entities + 1] = { name = 'lithium-brine', position = p, amount = get_oil_amount(p) }
                    elseif Math.random(1, 10) == 1 then
                        entities[#entities + 1] = { name = 'sulfuric-acid-geyser', position = p, amount = get_oil_amount(p) }
                    else
                        entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
                    end
                end
                if Math.random(1, 96) == 1 then
                    Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
                    entities[#entities + 1] =
                    {
                        name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
                        position = p,
                        force = 'enemy',
                        note = true
                    }
                end

                if Math.random(1, 1024) == 1 then
                    spawn_treasure(data, p, 'iron-chest')
                end
                if Math.random(1, 64) == 1 then
                    entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
                end
                return
            end
        end
    end

    --Main Rock Terrain
    local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, seed)
    if no_rocks_2 > 0.64 or no_rocks_2 < -0.64 then
        local success = place_wagon(data, adjusted_zones)
        if success then
            return
        end
        tiles[#tiles + 1] = { name = zone_data.main_tile, position = p }
        if Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
        end

        if Math.random(1, 512) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        end
        return
    end

    if Math.random(1, 2048) == 1 then
        spawn_treasure(data, p, 'iron-chest')
    end
    tiles[#tiles + 1] = { name = 'nuclear-ground', position = p }
    local noise_forest_location = seasonal_noise('forest_location', p, seed, 0)
    if noise_forest_location > 0.095 then
        if Math.random(1, 256) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        if noise_forest_location > 0.3 then
            if Math.random(1, 100) > 20 then
                entities[#entities + 1] = { name = 'hairyclubnub', position = p }
            end
        else
            if Math.random(1, 100) > 42 then
                entities[#entities + 1] = { name = 'water-cane', position = p }
            end
        end
        return
    end

    if noise_forest_location < -0.095 then
        if Math.random(1, 256) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        if noise_forest_location < -0.3 then
            if Math.random(1, 100) > 20 then
                entities[#entities + 1] = { name = 'lickmaw', position = p }
            end
        else
            if Math.random(1, 100) > 42 then
                entities[#entities + 1] = { name = 'slipstack', position = p }
            end
        end
        return
    end
end

local function zone_gleba_forest_2(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local buildings = data.buildings
    local tiles = data.tiles
    local entities = data.entities
    local markets = data.markets
    if not data.gleba_zone then
        data.gleba_zone = true
        data.forest_zone = true
        return
    end

    local zone_data = adjusted_zones.gleba[data.index]
    if not zone_data then
        error('No zone data found for index: ' .. data.index)
        return
    end

    local small_caves = seasonal_noise('dungeons', p, seed, seed)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    --Resource Spots
    if smol_areas < 0.055 and smol_areas > -0.025 then
        tiles[#tiles + 1] = { name = 'deepwater-green', position = p }
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
        if Math.random(1, 128) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        return
    end

    --Chasms
    if noise_cave_ponds < 0.101 and noise_cave_ponds > -0.102 then
        if small_caves > 0.52 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            -- spawn some random grilled fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'grilled-fish', position = p }
            end
            return
        end
        if small_caves < -0.52 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            -- spawn some random cooked fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'cooked-fish', position = p }
            end
            return
        end
    end

    --Water Ponds
    if noise_cave_ponds > 0.670 then
        if noise_cave_ponds > 0.750 then
            tiles[#tiles + 1] = { name = zone_data.main_tile, position = p }
            if Math.random(1, 4) == 1 then
                markets[#markets + 1] = p
            end
            if Math.random(1, 4) == 1 then
                entities[#entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
            end
            return
        end
        tiles[#tiles + 1] = { name = 'deepwater', position = p }
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    --Rivers
    local cave_rivers = seasonal_noise('cave_rivers', p, seed, seed)
    if cave_rivers < 0.041 and cave_rivers > -0.042 then
        if noise_cave_ponds > 0 then
            tiles[#tiles + 1] = { name = 'water-shallow', position = p }
            if Math.random(1, 64) == 1 then
                entities[#entities + 1] = { name = 'fish', position = p }
            end
            return
        end
    end

    if noise_cave_ponds > 0.74 then
        tiles[#tiles + 1] = { name = zone_data.main_tile, position = p }
        if cave_rivers < -0.502 then
            tiles[#tiles + 1] = { name = gleba_harvest_tiles[get_gleba_harvest_tile_index(p, seed)], position = p }
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
        end
        return
    end

    local no_rocks = seasonal_noise('no_rocks', p, seed, seed)
    --Worm oil Zones
    if -Math.abs(p.y) < -64 + noise_cave_ponds * 10 then
        if no_rocks < 0.11 and no_rocks > -0.11 then
            if small_caves > 0.31 then
                tiles[#tiles + 1] = { name = 'brown-refined-concrete', position = p }
                if Math.random(1, 450) == 1 then
                    if Math.random(1, 30) == 1 then
                        entities[#entities + 1] = { name = 'fluorine-vent', position = p, amount = get_oil_amount(p) }
                    elseif Math.random(1, 15) == 1 then
                        entities[#entities + 1] = { name = 'lithium-brine', position = p, amount = get_oil_amount(p) }
                    elseif Math.random(1, 10) == 1 then
                        entities[#entities + 1] = { name = 'sulfuric-acid-geyser', position = p, amount = get_oil_amount(p) }
                    else
                        entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
                    end
                end
                if Math.random(1, 96) == 1 then
                    Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
                    entities[#entities + 1] =
                    {
                        name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
                        position = p,
                        force = 'enemy',
                        note = true
                    }
                end

                if Math.random(1, 1024) == 1 then
                    spawn_treasure(data, p, 'iron-chest')
                end
                if Math.random(1, 64) == 1 then
                    entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
                end
                return
            end
        end
    end

    --Main Rock Terrain
    local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, seed)
    if no_rocks_2 > 0.64 or no_rocks_2 < -0.64 then
        local success = place_wagon(data, adjusted_zones)
        if success then
            return
        end
        tiles[#tiles + 1] = { name = zone_data.main_tile, position = p }
        if Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
        end

        if Math.random(1, 512) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        end
        return
    end

    if Math.random(1, 2048) == 1 then
        spawn_treasure(data, p, 'iron-chest')
    end
    tiles[#tiles + 1] = { name = 'nuclear-ground', position = p }
    local noise_forest_location = seasonal_noise('forest_location', p, seed, 0)
    if noise_forest_location > 0.095 then
        if Math.random(1, 256) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        if noise_forest_location > 0.3 then
            if Math.random(1, 100) > 20 then
                entities[#entities + 1] = { name = 'stingfrond', position = p }
            end
        else
            if Math.random(1, 100) > 42 then
                entities[#entities + 1] = { name = 'teflilly', position = p }
            end
        end
        return
    end

    if noise_forest_location < -0.095 then
        if Math.random(1, 256) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        if noise_forest_location < -0.3 then
            if Math.random(1, 100) > 20 then
                entities[#entities + 1] = { name = 'cuttlepop', position = p }
            end
        else
            if Math.random(1, 100) > 42 then
                entities[#entities + 1] = { name = 'sunnycomb', position = p }
            end
        end
        return
    end
end

local function zone_wildwood_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities
    data.forest_zone = true

    local path = Math.abs(seasonal_noise('cave_rivers', p, seed, 70001))
    if path < 0.03 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-2'))
        if not place_wagon(data, adjusted_zones) and Math.random(1, 150) == 1 then
            spawn_zone_worm(entities, p)
        end
        return
    end

    local glade = seasonal_noise('cave_ponds', p, seed, 70002)
    if glade > 0.66 then
        if glade > 0.76 then
            add_water(data, p, 'water')
            return
        end
        add_tile(data, p, get_ground_tile(adjusted_zones, 'grass-1'))
        if Math.random(1, 200) == 1 then
            data.markets[#data.markets + 1] = p
        end
        return
    end
    if glade < -0.68 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-6'))
        if Math.random(1, 60) == 1 then
            spawn_toxic_worm(data, p)
        elseif Math.random(1, 130) == 1 then
            add_oil(data, p)
        elseif Math.random(1, 150) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        end
        return
    end

    local species = Math.floor((seasonal_noise('dungeons', p, seed, 70003) + 1) * 5 + glade * 0.5) % #wildwood_trees + 1
    add_tile(data, p, get_ground_tile(adjusted_zones, 'grass-' .. species % 4 + 1))
    if Math.random(1, 100) <= 48 then
        add_entity(data, p, wildwood_trees[species])
    elseif Math.random(1, 170) == 1 then
        spawn_toxic_worm(data, p)
    elseif Math.random(1, 1500) == 1 then
        Public.spawn_random_buildings(data.buildings, p)
    end
end

local function zone_swamp_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    data.forest_zone = true

    if place_trail(p, data, adjusted_zones, 8, 'dirt-2') then
        return
    end

    local mud = seasonal_noise('no_rocks_2', p, seed, 71001) * 0.6 + seasonal_noise('dungeons', p, seed, 71002) * 0.6
    if mud > 0.34 then
        add_water(data, p, mud > 0.42 and 'deepwater-green' or 'water-green')
        return
    end
    if mud > 0.14 then
        add_tile(data, p, 'water-mud')
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, mud > 0 and 'dirt-5' or 'grass-4'))
    if mud > 0.04 then
        if Math.random(1, 100) == 1 then
            spawn_toxic_worm(data, p)
        elseif Math.random(1, 700) == 1 then
            add_oil(data, p)
        elseif Math.random(1, 12) == 1 then
            add_entity(data, p, 'dry-hairy-tree')
        end
        return
    end

    if Math.random(1, 100) <= 38 then
        add_entity(data, p, tree_raffle[Math.random(1, size_of_tree_raffle)])
    elseif Math.random(1, 220) == 1 then
        spawn_toxic_worm(data, p)
    elseif Math.random(1, 700) == 1 then
        spawn_treasure(data, p, 'wooden-chest')
    elseif Math.random(1, 1600) == 1 then
        data.markets[#data.markets + 1] = p
    elseif Math.random(1, 1600) == 1 then
        Public.spawn_random_buildings(data.buildings, p)
    end
end

local function zone_plantation_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local entities = data.entities
    data.forest_zone = true

    local bend = seasonal_noise('dungeons', p, data.seed, 72001) * 30
    local px = Math.floor(p.x + bend)
    local py = Math.floor(p.y + bend)
    local local_x = px % plantation_x
    local local_y = py % plantation_y

    if local_x < 7 or local_y < 7 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-3'))
        if place_wagon(data, adjusted_zones) then
            return
        end
        if Math.random(1, 200) == 1 then
            spawn_zone_worm(entities, p)
        elseif Math.random(1, 900) == 1 then
            spawn_turret(entities, p, 4)
        end
        return
    end

    local next_random = get_cell_random(Math.floor(px / plantation_x), Math.floor(py / plantation_y), data.seed)
    local kind = next_random()
    if kind < 0.12 then
        if local_x > 16 and local_x < 48 and local_y > 14 and local_y < 36 then
            add_water(data, p, 'water')
            return
        end
        add_tile(data, p, get_ground_tile(adjusted_zones, 'grass-1'))
        return
    end
    if kind < 0.27 then
        local edge = local_x == 9 or local_x == plantation_x - 3 or local_y == 9 or local_y == plantation_y - 3
        add_tile(data, p, get_ground_tile(adjusted_zones, 'stone-path'))
        if edge and Math.random(1, 4) > 1 then
            entities[#entities + 1] = { name = custom_stone_wall, position = p, force = 'neutral' }
        elseif Math.random(1, 50) == 1 then
            spawn_zone_worm(entities, p)
        elseif Math.random(1, 160) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        elseif Math.random(1, 180) == 1 then
            Public.spawn_random_buildings(data.buildings, p)
        elseif Math.random(1, 400) == 1 then
            data.markets[#data.markets + 1] = p
        end
        return
    end
    if kind < 0.36 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dry-dirt'))
        if Math.random(1, 160) == 1 then
            add_oil(data, p)
        elseif Math.random(1, 80) == 1 then
            spawn_toxic_worm(data, p)
        end
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, 'grass-3'))
    if local_x % 3 ~= 0 and Math.random(1, 10) <= 8 then
        add_entity(data, p, plantation_trees[Math.floor(next_random() * #plantation_trees) + 1])
    elseif Math.random(1, 160) == 1 then
        spawn_toxic_worm(data, p)
    end
end

local function zone_burnt_forest_1(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities
    data.forest_zone = true

    if place_trail(p, data, adjusted_zones, 8, 'dirt-7') then
        return
    end

    local burn = seasonal_noise('large_caves', p, seed, 73001)
    if burn > 0.3 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'grass-2'))
        if Math.random(1, 100) <= 45 then
            add_entity(data, p, tree_raffle[Math.random(1, size_of_tree_raffle)])
        elseif Math.random(1, 180) == 1 then
            spawn_zone_worm(entities, p)
        elseif Math.random(1, 1400) == 1 then
            data.markets[#data.markets + 1] = p
        end
        return
    end

    if burn > 0.24 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-4'))
        if Math.random(1, 90) == 1 then
            spawn_turret(entities, p, Math.random(1, 6) == 1 and 3 or 4)
        end
        return
    end

    local embers = seasonal_noise('cave_ponds', p, seed, 73002)
    if embers > 0.7 then
        add_tile(data, p, embers > 0.8 and void_or_lab or get_ground_tile(adjusted_zones, 'red-desert-3'))
        return
    end
    if embers < -0.72 then
        add_water(data, p, 'water')
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, 'nuclear-ground'))
    if embers > 0.35 then
        if Math.random(1, 3) > 1 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
        return
    end
    if Math.random(1, 6) == 1 then
        add_entity(data, p, burnt_trees[Math.random(1, #burnt_trees)])
    elseif Math.random(1, 230) == 1 then
        spawn_toxic_worm(data, p)
    elseif Math.random(1, 1000) == 1 then
        add_oil(data, p)
    elseif Math.random(1, 1100) == 1 then
        spawn_treasure(data, p, 'iron-chest')
    elseif Math.random(1, 1600) == 1 then
        Public.spawn_random_buildings(data.buildings, p)
    end
end

local function zone_thicket_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities
    data.forest_zone = true

    if place_trail(p, data, adjusted_zones, 6, 'dirt-1') then
        return
    end

    local cell_x = Math.floor(p.x / thicket_plot)
    local cell_y = Math.floor(p.y / thicket_plot)
    local next_random = get_cell_random(cell_x, cell_y, seed + 93001)
    if next_random() < 0.4 then
        local half = 8 + Math.floor(next_random() * 9)
        local dx = Math.abs(p.x % thicket_plot - thicket_plot / 2)
        local dy = Math.abs(p.y % thicket_plot - thicket_plot / 2)
        local from_center = Math.max(dx, dy)
        if from_center <= half then
            add_tile(data, p, get_ground_tile(adjusted_zones, Math.random(1, 3) == 1 and 'grass-3' or 'stone-path'))
            if from_center > half - 1 then
                if Math.random(1, 5) > 2 then
                    entities[#entities + 1] = { name = custom_stone_wall, position = p, force = 'neutral' }
                end
            elseif Math.random(1, 5) == 1 then
                add_entity(data, p, thicket_trees[Math.random(1, #thicket_trees)])
            elseif Math.random(1, 110) == 1 then
                spawn_treasure(data, p, 'iron-chest')
            elseif Math.random(1, 130) == 1 then
                spawn_turret(entities, p, 4)
            elseif Math.random(1, 260) == 1 then
                data.markets[#data.markets + 1] = p
            end
            return
        end
    end

    local pond = seasonal_noise('cave_ponds', p, seed, 93002)
    if pond > 0.72 then
        add_water(data, p, 'water-green')
        return
    end

    local species = Math.floor((seasonal_noise('dungeons', p, seed, 93003) + 1) * 6) % #thicket_trees + 1
    add_tile(data, p, get_ground_tile(adjusted_zones, 'grass-' .. species % 3 + 1))
    if Math.random(1, 100) <= 66 then
        add_entity(data, p, thicket_trees[species])
    elseif Math.random(1, 90) == 1 then
        spawn_toxic_worm(data, p)
    elseif Math.random(1, 40) == 1 then
        spawn_zone_rock(entities, p, adjusted_zones)
    elseif Math.random(1, 600) == 1 then
        add_oil(data, p)
    end
end

return
{
    zone_gleba_forest_1 = zone_gleba_forest_1,
    zone_gleba_forest_2 = zone_gleba_forest_2,
    zone_wildwood_1 = zone_wildwood_1,
    zone_swamp_1 = zone_swamp_1,
    zone_plantation_1 = zone_plantation_1,
    zone_burnt_forest_1 = zone_burnt_forest_1,
    zone_thicket_1 = zone_thicket_1
}
