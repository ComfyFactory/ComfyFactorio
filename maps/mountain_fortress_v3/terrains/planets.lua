local Public = require 'maps.mountain_fortress_v3.table'
local Biters = require 'modules.wave_defense.biter_rolls'
local Math = require 'utils.math.math'
local Constants = require 'maps.mountain_fortress_v3.terrains.constants'
local Common = require 'maps.mountain_fortress_v3.terrains.common'

local worm_level_modifier = Constants.worm_level_modifier
local rock_raffle = Constants.rock_raffle
local size_of_rock_raffle = Constants.size_of_rock_raffle
local aquilo_rock_raffle = Constants.aquilo_rock_raffle
local size_of_aquilo_rock_raffle = Constants.size_of_aquilo_rock_raffle
local vulcanus_rock_raffle = Constants.vulcanus_rock_raffle
local size_of_vulcanus_rock_raffle = Constants.size_of_vulcanus_rock_raffle
local gleba_tree_raffle = Constants.gleba_tree_raffle
local size_of_gleba_tree_raffle = Constants.size_of_gleba_tree_raffle
local gleba_harvest_tiles = Constants.gleba_harvest_tiles
local size_of_gleba_harvest_tiles = Constants.size_of_gleba_harvest_tiles
local water_tiles = Constants.water_tiles
local gleba_tiles = Constants.gleba_tiles
local size_of_gleba_tiles = Constants.size_of_gleba_tiles
local gleba_required_trees = Constants.gleba_required_trees
local size_of_gleba_required_trees = Constants.size_of_gleba_required_trees
local gleba_water_tiles = Constants.gleba_water_tiles
local size_of_gleba_water_tiles = Constants.size_of_gleba_water_tiles
local scrap_entities_friendly = Constants.scrap_entities_friendly
local scrap_entities_friendly_index = Constants.scrap_entities_friendly_index
local rand_chests = Constants.rand_chests

local get_gleba_harvest_tile_index = Common.get_gleba_harvest_tile_index
local get_water_tile_index = Common.get_water_tile_index
local seasonal_noise = Common.seasonal_noise
local place_wagon = Common.place_wagon
local get_oil_amount = Common.get_oil_amount
local spawn_turret = Common.spawn_turret
local spawn_treasure = Common.spawn_treasure
local spawn_zone_worm = Common.spawn_zone_worm
local add_tile = Common.add_tile
local add_entity = Common.add_entity
local spawn_toxic_worm = Common.spawn_toxic_worm
local place_trail = Common.place_trail

local function zone_fulgora_tech_1(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    if not data.fulgora_zone then
        data.fulgora_zone = true
        data.tech_zone = true
        return
    end

    local tech_ruins = seasonal_noise('scrapyard', p, seed, 111111)

    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local small_caves = seasonal_noise('small_caves', p, seed, 0)
    if noise_cave_ponds < 0.15 and noise_cave_ponds > -0.15 then
        if small_caves > 0.35 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            -- spawn some random grilled fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'grilled-fish', position = p }
            end
            return
        end

        if small_caves < -0.35 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            -- spawn some random cooked fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'cooked-fish', position = p }
            end
            return
        end
    end

    if tech_ruins < -0.25 or tech_ruins > 0.25 then
        if Math.random(1, 256) == 1 then
            if Math.random(1, 8) == 1 then
                spawn_turret(entities, p, 3)
            else
                spawn_turret(entities, p, 4)
            end
            if Math.random(1, 2048) == 1 then
                spawn_treasure(data, p, 'steel-chest')
            end
        end
        tiles[#tiles + 1] = { name = 'fulgoran-dust', position = p }
        if tech_ruins < -0.55 or tech_ruins > 0.55 then
            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
            end
            return
        end
        if tech_ruins < -0.28 or tech_ruins > 0.28 then
            local success = place_wagon(data, adjusted_zones)
            if success then
                return
            end
            if Math.random(1, 128) == 1 then
                Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
                entities[#entities + 1] =
                {
                    name = Biters.wave_defense_roll_worm_name(),
                    position = p,
                    force = 'enemy',
                    note = true
                }
            end
            if Math.random(1, 96) == 1 then
                entities[#entities + 1] =
                {
                    name = 'fulgoran-ruin-small',
                    position = p,
                    force = 'enemy'
                }
            end
            if Math.random(1, 96) == 1 then
                entities[#entities + 1] =
                {
                    name = scrap_entities_friendly[Math.random(1, scrap_entities_friendly_index)],
                    position = p,
                    force = 'neutral'
                }
            end

            if Math.random(1, 5) > 1 then
                entities[#entities + 1] =
                {
                    name = 'fulgoran-ruin-small',
                    position = p,
                    force = 'neutral'
                }
            end

            if Math.random(1, 128) == 1 then
                entities[#entities + 1] = { name = 'land-mine', position = p, force = 'enemy' }
            end
            return
        end
        return
    end

    local cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    if cave_ponds < -0.6 and tech_ruins > -0.2 and tech_ruins < 0.2 then
        tiles[#tiles + 1] = { name = 'deepwater-green', position = p }
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    tiles[#tiles + 1] = { name = 'fulgoran-conduit', position = p }
    if Math.random(1, 128) == 1 then
        entities[#entities + 1] = { name = rand_chests[Math.random(1, #rand_chests)], position = p, force = 'enemy', active = false }
    end
end

local function zone_gleba_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local buildings = data.buildings
    local tiles = data.tiles
    local entities = data.entities
    local markets = data.markets
    data.gleba_zone = true
    local zone_data = adjusted_zones.gleba[data.index]
    if not zone_data then
        adjusted_zones.gleba[data.index] =
        {
            main_tile = gleba_tiles[Math.random(1, size_of_gleba_tiles)],
            secondary_tile = gleba_harvest_tiles[Math.random(1, size_of_gleba_harvest_tiles)],
            water_tile = gleba_water_tiles[Math.random(1, size_of_gleba_water_tiles)],
            tree_raffle = gleba_tree_raffle,
            size_of_tree_raffle = size_of_gleba_tree_raffle
        }
        zone_data = adjusted_zones.gleba[data.index]
    end

    local small_caves = seasonal_noise('dungeons', p, seed, 333333)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 444444)
    local smol_areas = seasonal_noise('smol_areas', p, seed, 555555)
    local cave_rivers = seasonal_noise('cave_rivers', p, seed, 666666)

    if smol_areas < 0.055 and smol_areas > -0.025 then
        tiles[#tiles + 1] = { name = zone_data.water_tile, position = p }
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

    if noise_cave_ponds > 0.670 then
        if noise_cave_ponds > 0.750 then
            tiles[#tiles + 1] = { name = gleba_harvest_tiles[get_gleba_harvest_tile_index(p, seed)], position = p }
            if Math.random(1, 4) == 1 then
                markets[#markets + 1] = p
            end
            if Math.random(1, 4) == 1 then
                entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
            end
            if Math.random(1, 4) == 1 then
                entities[#entities + 1] = { name = gleba_required_trees[Math.random(1, size_of_gleba_required_trees)], position = p, tick_grown = Math.random(1, 999) }
            end
            return
        end
        tiles[#tiles + 1] = { name = zone_data.water_tile, position = p }
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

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
        tiles[#tiles + 1] = { name = gleba_harvest_tiles[get_gleba_harvest_tile_index(p, seed)], position = p }
        if cave_rivers < -0.502 then
            tiles[#tiles + 1] = { name = 'refined-hazard-concrete-right', position = p }
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = gleba_required_trees[Math.random(1, size_of_gleba_required_trees)], position = p, tick_grown = Math.random(1, 999) }
        end
        if Math.random(1, 64) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        return
    end

    local no_rocks = seasonal_noise('no_rocks', p, seed, 777777)
    if -Math.abs(p.y) < -64 + noise_cave_ponds * 10 then
        if no_rocks < 0.11 and no_rocks > -0.11 then
            if small_caves > 0.21 then
                tiles[#tiles + 1] = { name = gleba_harvest_tiles[get_gleba_harvest_tile_index(p, seed)], position = p }
                if Math.random(1, 450) == 1 then
                    entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
                end
                if Math.random(1, 96) == 1 then
                    Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
                    entities[#entities + 1] =
                    {
                        name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
                        position = p,
                        force = 'enemy'
                    }
                end
                return
            end
        end
    end

    local maze_p = { x = Math.floor(p.x - p.x % 10), y = Math.floor(p.y - p.y % 10) }
    local maze_noise = seasonal_noise('no_rocks_2', maze_p, seed, 0)
    if maze_noise > -0.35 and maze_noise < 0.35 then
        local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, 0)
        if Math.random(1, 2) == 1 and no_rocks_2 > -0.5 then
            entities[#entities + 1] = { name = rock_raffle[Math.random(1, size_of_rock_raffle)], position = p }
        end
        if Math.random(1, 1024) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        if Math.random(1, 256) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end
    end

    tiles[#tiles + 1] = { name = zone_data.main_tile, position = p }
    if Math.random(1, 128) == 1 then
        entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
    end
    if Math.random(1, 256) == 1 then
        entities[#entities + 1] = { name = gleba_required_trees[Math.random(1, size_of_gleba_required_trees)], position = p, tick_grown = Math.random(1, 999) }
    end
end

local function zone_gleba_2(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local buildings = data.buildings
    local tiles = data.tiles
    local entities = data.entities
    local markets = data.markets
    data.gleba_zone = true
    local zone_data = adjusted_zones.gleba[data.index]
    if not zone_data then
        adjusted_zones.gleba[data.index] =
        {
            main_tile = gleba_tiles[Math.random(1, size_of_gleba_tiles)],
            secondary_tile = gleba_harvest_tiles[Math.random(1, size_of_gleba_harvest_tiles)],
            water_tile = gleba_water_tiles[Math.random(1, size_of_gleba_water_tiles)],
            tree_raffle = gleba_tree_raffle,
            size_of_tree_raffle = size_of_gleba_tree_raffle
        }
        zone_data = adjusted_zones.gleba[data.index]
    end

    local small_caves = seasonal_noise('dungeons', p, seed, 0)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, 0)
    local cave_rivers = seasonal_noise('cave_rivers', p, seed, 0)
    local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, 1922)

    if smol_areas < 0.055 and smol_areas > -0.025 then
        tiles[#tiles + 1] = { name = zone_data.water_tile, position = p }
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

    if noise_cave_ponds > 0.670 then
        if noise_cave_ponds > 0.750 then
            tiles[#tiles + 1] = { name = gleba_harvest_tiles[get_gleba_harvest_tile_index(p, seed)], position = p }
            if Math.random(1, 4) == 1 then
                markets[#markets + 1] = p
            end
            if Math.random(1, 4) == 1 then
                entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
            end
            if Math.random(1, 4) == 1 then
                entities[#entities + 1] = { name = gleba_required_trees[Math.random(1, size_of_gleba_required_trees)], position = p, tick_grown = Math.random(1, 999) }
            end
            return
        elseif noise_cave_ponds > 0.850 then
            tiles[#tiles + 1] = { name = gleba_harvest_tiles[get_gleba_harvest_tile_index(p, seed)], position = p }
            if Math.random(1, 4) == 1 then
                markets[#markets + 1] = p
            end
            if Math.random(1, 4) == 1 then
                entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
            end
            if Math.random(1, 4) == 1 then
                entities[#entities + 1] = { name = gleba_required_trees[Math.random(1, size_of_gleba_required_trees)], position = p, tick_grown = Math.random(1, 999) }
            end
            return
        end
        tiles[#tiles + 1] = { name = zone_data.water_tile, position = p }
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    if cave_rivers < 0.041 and cave_rivers > -0.042 then
        if noise_cave_ponds > 0 then
            tiles[#tiles + 1] = { name = zone_data.water_tile, position = p }
            if Math.random(1, 64) == 1 then
                entities[#entities + 1] = { name = 'fish', position = p }
            end
            return
        end
    end

    if noise_cave_ponds > 0.74 then
        if noise_cave_ponds > 0.850 then
            tiles[#tiles + 1] = { name = zone_data.main_tile, position = p }
        else
            tiles[#tiles + 1] = { name = gleba_harvest_tiles[get_gleba_harvest_tile_index(p, seed)], position = p }
        end
        if cave_rivers < -0.502 then
            tiles[#tiles + 1] = { name = gleba_harvest_tiles[get_gleba_harvest_tile_index(p, seed)], position = p }
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = gleba_required_trees[Math.random(1, size_of_gleba_required_trees)], position = p, tick_grown = Math.random(1, 999) }
        end
        return
    end

    local no_rocks = seasonal_noise('no_rocks', p, seed, 777777)
    if -Math.abs(p.y) < -64 + noise_cave_ponds * 10 then
        if no_rocks < 0.11 and no_rocks > -0.11 then
            if small_caves > 0.21 then
                tiles[#tiles + 1] = { name = gleba_harvest_tiles[get_gleba_harvest_tile_index(p, seed)], position = p }
                if Math.random(1, 450) == 1 then
                    entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
                end
                if Math.random(1, 96) == 1 then
                    Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
                    entities[#entities + 1] =
                    {
                        name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
                        position = p,
                        force = 'enemy'
                    }
                end
                return
            end
        end
    end

    if no_rocks_2 > 0.434 and no_rocks_2 < 0.544 then
        local success = place_wagon(data, adjusted_zones)
        if success then
            return
        end
        tiles[#tiles + 1] = { name = zone_data.main_tile, position = p }
        if Math.random(1, 18) == 1 then
            entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
        end
        if Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = gleba_required_trees[Math.random(1, size_of_gleba_required_trees)], position = p, tick_grown = Math.random(1, 999) }
        end

        if Math.random(1, 64) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end

        if Math.random(1, 512) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        end
        return
    end

    if Math.random(1, 2048) == 1 then
        spawn_treasure(data, p, 'iron-chest')
    end
    tiles[#tiles + 1] = { name = gleba_harvest_tiles[get_gleba_harvest_tile_index(p, seed)], position = p }
    if Math.random(1, 125) > 25 then
        entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
    end
    if Math.random(1, 128) == 1 then
        entities[#entities + 1] = { name = zone_data.tree_raffle[Math.random(1, zone_data.size_of_tree_raffle)], position = p }
    end
    if Math.random(1, 128) == 1 then
        entities[#entities + 1] = { name = gleba_required_trees[Math.random(1, size_of_gleba_required_trees)], position = p, tick_grown = Math.random(1, 999) }
    end
end

local function zone_vulcanus_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets

    if not data.vulcanus_zone then
        data.vulcanus_zone = true
        return
    end

    local zone_data = adjusted_zones.vulcanus[data.index]
    if not zone_data then
        error('No zone data found for index: ' .. data.index)
        return
    end

    local noise_large_caves = seasonal_noise('large_caves', p, seed, 0)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local small_caves = seasonal_noise('dungeons', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    if Math.abs(noise_large_caves) > 0.7 then
        tiles[#tiles + 1] = { name = water_tiles[get_water_tile_index(p, seed)], position = p }
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end
    if Math.abs(noise_large_caves) > 0.6 then
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'tree-02', position = p }
        end
        if Math.random(1, 32) == 1 then
            markets[#markets + 1] = p
        end
    end
    if Math.abs(noise_large_caves) > 0.5 then
        tiles[#tiles + 1] = { name = 'volcanic-smooth-stone-warm', position = p }
        if Math.random(1, 620) == 1 then
            entities[#entities + 1] = { name = 'sulfuric-acid-geyser', position = p, amount = get_oil_amount(p) }
        end
        if Math.random(1, 64) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        local success = place_wagon(data, adjusted_zones)
        if success then
            return
        end
        if Math.random(1, 1024) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        return
    end
    if Math.abs(noise_large_caves) > 0.475 then
        tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7'), position = p }
        if Math.random(1, 2) == 1 then
            entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
        end
        if Math.random(1, 2048) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        if Math.random(1, 64) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        tiles[#tiles + 1] = { name = 'volcanic-cracks-hot', position = p }
        return
    end

    --Chasms
    if noise_cave_ponds < 0.15 and noise_cave_ponds > -0.15 then
        if small_caves > 0.75 then
            tiles[#tiles + 1] = { name = 'lava-hot', position = p }
            -- spawn some random grilled fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'grilled-fish', position = p }
            end
            return
        end

        if small_caves < -0.75 then
            tiles[#tiles + 1] = { name = 'lava-hot', position = p }
            -- spawn some random cooked fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'cooked-fish', position = p }
            end
            return
        end
    end

    if small_caves > -0.15 and small_caves < 0.15 then
        tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7'), position = p }
        if Math.random(1, 2) == 1 then
            entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
        end
        if Math.random(1, 1024) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        if Math.random(1, 64) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        tiles[#tiles + 1] = { name = 'volcanic-cracks-hot', position = p }
        return
    end

    --Resource Spots
    if smol_areas < 0.055 and smol_areas > -0.025 then
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
        if Math.random(1, 128) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        tiles[#tiles + 1] = { name = 'volcanic-smooth-stone-warm', position = p }
        return
    end

    if noise_large_caves > -0.2 and noise_large_caves < 0.2 then
        --Main Rock Terrain
        local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, seed)
        if no_rocks_2 > 0.80 or no_rocks_2 < -0.80 then
            tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or ('dirt-' .. Math.floor(no_rocks_2 * 8) % 2 + 5), position = p }
            if Math.random(1, 512) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
            return
        end

        if Math.random(1, 2048) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end

        if Math.random(1, 64) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end

        tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7'), position = p }
        if Math.random(1, 100) > 30 then
            entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
        end
        return
    end

    tiles[#tiles + 1] = { name = 'lava-hot', position = p }
    -- spawn some random grilled fishes
    if Math.random(1, 64) == 1 then
        entities[#entities + 1] = { name = 'grilled-fish', position = p }
    end
end

local function zone_aquilo_1(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets

    if not data.aquilo_zone then
        data.aquilo_zone = true
        return
    end

    local zone_data = adjusted_zones.aquilo[data.index]
    if not zone_data then
        error('No zone data found for index: ' .. data.index)
        return
    end

    local noise_large_caves = seasonal_noise('large_caves', p, seed, 0)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local small_caves = seasonal_noise('dungeons', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    if Math.abs(noise_large_caves) > 0.7 then
        tiles[#tiles + 1] = { name = 'brash-ice', position = p }
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end
    if Math.abs(noise_large_caves) > 0.6 then
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'tree-02', position = p }
        end
        if Math.random(1, 32) == 1 then
            markets[#markets + 1] = p
        end
    end
    if Math.abs(noise_large_caves) > 0.5 then
        tiles[#tiles + 1] = { name = 'ice-rough', position = p }
        if Math.random(1, 620) == 1 then
            entities[#entities + 1] = { name = 'lithium-brine', position = p, amount = get_oil_amount(p) }
        end
        if Math.random(1, 850) == 1 then
            entities[#entities + 1] = { name = 'fluorine-vent', position = p, amount = get_oil_amount(p) }
        end
        if Math.random(1, 64) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        local success = place_wagon(data, adjusted_zones)
        if success then
            return
        end
        if Math.random(1, 1024) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        return
    end
    if Math.abs(noise_large_caves) > 0.475 then
        tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7'), position = p }
        if Math.random(1, 2) == 1 then
            entities[#entities + 1] = { name = aquilo_rock_raffle[Math.random(1, #aquilo_rock_raffle)], position = p }
        end
        if Math.random(1, 2048) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        if Math.random(1, 64) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        tiles[#tiles + 1] = { name = 'ice-rough', position = p }
        return
    end

    --Chasms
    if noise_cave_ponds < 0.15 and noise_cave_ponds > -0.15 then
        if small_caves > 0.75 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            return
        end

        if small_caves < -0.75 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            return
        end
    end

    if small_caves > -0.15 and small_caves < 0.15 then
        tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7'), position = p }
        if Math.random(1, 2) == 1 then
            entities[#entities + 1] = { name = aquilo_rock_raffle[Math.random(1, #aquilo_rock_raffle)], position = p }
        end
        if Math.random(1, 1024) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        if Math.random(1, 64) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        tiles[#tiles + 1] = { name = 'snow-lumpy', position = p }
        return
    end

    --Resource Spots
    if smol_areas < 0.055 and smol_areas > -0.025 then
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
        if Math.random(1, 128) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        tiles[#tiles + 1] = { name = 'snow-patchy', position = p }
        return
    end

    if noise_large_caves > -0.2 and noise_large_caves < 0.2 then
        --Main Rock Terrain
        local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, seed)
        if no_rocks_2 > 0.80 or no_rocks_2 < -0.80 then
            tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or ('dirt-' .. Math.floor(no_rocks_2 * 8) % 2 + 5), position = p }
            if Math.random(1, 512) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
            return
        end

        if Math.random(1, 2048) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end

        if Math.random(1, 64) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end

        tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7'), position = p }
        if Math.random(1, 100) > 30 then
            entities[#entities + 1] = { name = aquilo_rock_raffle[Math.random(1, #aquilo_rock_raffle)], position = p }
        end
        return
    end

    tiles[#tiles + 1] = { name = 'frozen-concrete', position = p }
end

local function zone_cinder_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities

    if place_trail(p, data, adjusted_zones, 9, 'volcanic-ash-flats') then
        return
    end

    local fissure = Math.abs(seasonal_noise('cave_rivers', p, seed, 95001))
    if fissure < 0.022 then
        add_tile(data, p, fissure < 0.012 and 'lava-hot' or 'lava')
        return
    end
    if fissure < 0.045 then
        add_tile(data, p, fissure < 0.032 and 'volcanic-cracks-hot' or 'volcanic-cracks-warm')
        if Math.random(1, 170) == 1 then
            entities[#entities + 1] = { name = 'sulfuric-acid-geyser', position = p, amount = get_oil_amount(p) }
        end
        return
    end

    local outcrop = seasonal_noise('no_rocks', p, seed, 95002)
    if outcrop > 0.12 and outcrop < 0.42 then
        add_tile(data, p, 'volcanic-pumice-stones')
        if Math.random(1, 100) <= 62 then
            add_entity(data, p, vulcanus_rock_raffle[Math.random(1, size_of_vulcanus_rock_raffle)])
        elseif Math.random(1, 500) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        end
        return
    end

    local drift = (p.y + seasonal_noise('large_caves', p, seed, 95003) * 60) % 30
    add_tile(data, p, drift < 11 and 'volcanic-ash-light' or (drift < 21 and 'volcanic-ash-flats' or 'volcanic-ash-dark'))
    if Math.random(1, 230) == 1 then
        spawn_toxic_worm(data, p)
    elseif Math.random(1, 28) == 1 then
        add_entity(data, p, 'ashland-lichen-tree')
    elseif Math.random(1, 900) == 1 then
        spawn_turret(entities, p, 4)
    elseif Math.random(1, 1300) == 1 then
        Public.spawn_random_buildings(data.buildings, p)
    elseif Math.random(1, 1900) == 1 then
        data.markets[#data.markets + 1] = p
    end
end

local function zone_glacier_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities

    if place_trail(p, data, adjusted_zones, 9, 'snow-flat') then
        return
    end

    local lake = seasonal_noise('no_rocks_2', p, seed, 96001) * 0.4 + seasonal_noise('dungeons', p, seed, 96002) * 0.6
    if lake > 0.42 then
        add_tile(data, p, lake > 0.5 and 'ammoniacal-ocean' or 'brash-ice')
        return
    end
    if lake > 0.26 then
        add_tile(data, p, lake > 0.34 and 'ice-smooth' or 'ice-rough')
        if Math.random(1, 260) == 1 then
            entities[#entities + 1] = { name = 'lithium-brine', position = p, amount = get_oil_amount(p) }
        elseif Math.random(1, 380) == 1 then
            entities[#entities + 1] = { name = 'fluorine-vent', position = p, amount = get_oil_amount(p) }
        elseif Math.random(1, 140) == 1 then
            spawn_zone_worm(entities, p)
        end
        return
    end

    local ridge = seasonal_noise('cave_miner_02', p, seed, 96003)
    if ridge > -0.12 and ridge < 0.16 then
        add_tile(data, p, 'snow-crests')
        if Math.random(1, 100) <= 60 then
            add_entity(data, p, aquilo_rock_raffle[Math.random(1, size_of_aquilo_rock_raffle)])
        elseif Math.random(1, 500) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        end
        return
    end

    add_tile(data, p, ridge > 0.4 and 'snow-lumpy' or (ridge < -0.4 and 'snow-patchy' or 'snow-flat'))
    if Math.random(1, 240) == 1 then
        spawn_zone_worm(entities, p)
    elseif Math.random(1, 45) == 1 then
        add_entity(data, p, aquilo_rock_raffle[Math.random(1, size_of_aquilo_rock_raffle)])
    elseif Math.random(1, 900) == 1 then
        spawn_turret(entities, p, 4)
    elseif Math.random(1, 1300) == 1 then
        Public.spawn_random_buildings(data.buildings, p)
    elseif Math.random(1, 1900) == 1 then
        data.markets[#data.markets + 1] = p
    end
end

local function fulgora_callback(x, y, data)
    local p = { x = x, y = y }
    local seed = data.seed + 10000
    local entities = data.entities
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, seed)

    if noise_cave_ponds > 0.65 then
        if noise_cave_ponds > 0.80 then
            return
        end
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'fulgoran-ruin-small', position = p }
            return
        end
        if Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = 'fulgoran-ruin-medium', position = p }
            return
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = 'fulgoran-ruin-huge', position = p }
            return
        end
        return
    end
end

local function vulcanus_callback(x, y, data)
    local p = { x = x, y = y }
    local seed = data.seed + 10000
    local entities = data.entities
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, seed)

    if noise_cave_ponds > 0.65 then
        if noise_cave_ponds > 0.80 then
            return
        end
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'big-volcanic-rock', position = p }
            return
        end
    end
end

local function gleba_callback(x, y, data)
    local p = { x = x, y = y }
    local seed = data.seed + 10000
    local entities = data.entities
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, seed)

    if noise_cave_ponds > 0.65 then
        if noise_cave_ponds > 0.80 then
            return
        end
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'fulgoran-ruin-small', position = p }
            return
        end
        if Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = 'fulgoran-ruin-medium', position = p }
            return
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = 'fulgoran-ruin-huge', position = p }
            return
        end
        return
    end
end

local function aquilo_callback(x, y, data)
    local p = { x = x, y = y }
    local seed = data.seed + 10000
    local entities = data.entities
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, seed)

    if noise_cave_ponds > 0.65 then
        if noise_cave_ponds > 0.80 then
            return
        end
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'lithium-iceberg-big', position = p }
            return
        end
        if Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = 'lithium-iceberg-huge', position = p }
            return
        end
    end
end

local function fortress_callback(x, y, data)
    local p = { x = x, y = y }
    local seed = data.seed + 10000
    local entities = data.entities
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, seed)
    if not Public.is_modded_pt2 then
        return
    end

    if noise_cave_ponds > 0.65 then
        if noise_cave_ponds > 0.80 then
            return
        end
        if Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = 'fulgoran-ruin-small', position = p }
            return
        end
    end
end

local function nauvis_callback(x, y, data)
    local p = { x = x, y = y }
    local seed = data.seed + 10000
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, seed)
    if noise_cave_ponds > 0.65 then
        if noise_cave_ponds > 0.80 then
            return
        end
        if Math.random(1, 32) == 1 then
            spawn_treasure(data, p, 'iron-chest')
            return
        end
    end
end

return
{
    zone_fulgora_tech_1 = zone_fulgora_tech_1,
    zone_gleba_1 = zone_gleba_1,
    zone_gleba_2 = zone_gleba_2,
    zone_vulcanus_1 = zone_vulcanus_1,
    zone_aquilo_1 = zone_aquilo_1,
    zone_cinder_1 = zone_cinder_1,
    zone_glacier_1 = zone_glacier_1,
    fulgora_callback = fulgora_callback,
    vulcanus_callback = vulcanus_callback,
    gleba_callback = gleba_callback,
    aquilo_callback = aquilo_callback,
    fortress_callback = fortress_callback,
    nauvis_callback = nauvis_callback
}
