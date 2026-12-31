local Public = require 'maps.mountain_fortress_v3.table'
local Biters = require 'modules.wave_defense.biter_rolls'
local Math = require 'utils.math.math'
local Constants = require 'maps.mountain_fortress_v3.terrains.constants'
local Common = require 'maps.mountain_fortress_v3.terrains.common'

local zone_settings = Constants.zone_settings
local worm_level_modifier = Constants.worm_level_modifier
local snowy_rock_raffle = Constants.snowy_rock_raffle
local size_of_snowy_rock_raffle = Constants.size_of_snowy_rock_raffle
local tree_raffle = Constants.tree_raffle
local size_of_tree_raffle = Constants.size_of_tree_raffle
local water_tiles = Constants.water_tiles
local scrap_entities = Constants.scrap_entities
local scrap_entities_index = Constants.scrap_entities_index
local scrap_entities_friendly = Constants.scrap_entities_friendly
local scrap_entities_friendly_index = Constants.scrap_entities_friendly_index
local rand_chests = Constants.rand_chests

local get_water_tile_index = Common.get_water_tile_index
local seasonal_noise = Common.seasonal_noise
local noise_shift = Common.noise_shift
local get_scrap_mineable_entities = Common.get_scrap_mineable_entities
local place_wagon = Common.place_wagon
local get_oil_amount = Common.get_oil_amount
local spawn_turret = Common.spawn_turret
local spawn_treasure = Common.spawn_treasure

local function zone_crystal_1(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local buildings = data.buildings
    local tiles = data.tiles
    local entities = data.entities
    local markets = data.markets
    if not data.crystal_zone then
        data.crystal_zone = true
        return
    end

    local small_caves = seasonal_noise('dungeons', p, seed, 12345)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 67890)
    local smol_areas = seasonal_noise('smol_areas', p, seed, 11111)
    local cave_rivers = seasonal_noise('cave_rivers', p, seed, 22222)
    local no_rocks = seasonal_noise('no_rocks', p, seed, 33333)
    if smol_areas < 0.055 and smol_areas > -0.025 then
        tiles[#tiles + 1] = { name = 'blue-refined-concrete', position = p }
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p, zone_settings.zone_depth)
        end
        if Math.random(1, 128) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy'
            }
        end
        return
    end

    local scrap_mineable_entities, scrap_mineable_entities_index = get_scrap_mineable_entities(p)

    if noise_cave_ponds < 0.505 and noise_cave_ponds > -0.112 then
        if small_caves > 0.52 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            return
        end
        if small_caves < -0.52 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            return
        end
    end

    if noise_cave_ponds > 0.64 then
        if noise_cave_ponds > 0.74 then
            tiles[#tiles + 1] = { name = 'cyan-refined-concrete', position = p }
            if Math.random(1, 4) == 1 then
                markets[#markets + 1] = p
            end
            if Math.random(1, 8) == 1 then
                entities[#entities + 1] =
                {
                    name = scrap_mineable_entities[Math.random(1, scrap_mineable_entities_index)],
                    position = p,
                    force = 'neutral'
                }
            end
            return
        end
        tiles[#tiles + 1] = { name = 'deepwater', position = p }
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    if cave_rivers < 0.042 and cave_rivers > -0.062 then
        if noise_cave_ponds > 0.1 then
            tiles[#tiles + 1] = { name = 'water-shallow', position = p }
            if Math.random(1, 64) == 1 then
                entities[#entities + 1] = { name = 'fish', position = p }
            end
            return
        end
    end

    if noise_cave_ponds > 0.322 then
        if noise_cave_ponds > 0.542 then
            if cave_rivers > -0.302 then
                tiles[#tiles + 1] = { name = void_or_lab, position = p }
            end
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] =
            {
                name = scrap_mineable_entities[Math.random(1, scrap_mineable_entities_index)],
                position = p,
                force = 'neutral'
            }
        end
        return
    end

    if no_rocks < 0.035 and no_rocks > -0.145 then
        if small_caves > 0.081 then
            tiles[#tiles + 1] = { name = 'blue-refined-concrete', position = p }
            if Math.random(1, 250) == 1 then
                entities[#entities + 1] =
                {
                    name = scrap_mineable_entities[Math.random(1, scrap_mineable_entities_index)],
                    position = p,
                    force = 'neutral'
                }
            end
            if Math.random(1, 96) == 1 then
                Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
                entities[#entities + 1] =
                {
                    name = Biters.wave_defense_roll_worm_name(),
                    position = p,
                    force = 'enemy'
                }
            end
            return
        end
    end

    local maze_p = { x = Math.floor(p.x - p.x % 10), y = Math.floor(p.y - p.y % 10) }
    local maze_noise = seasonal_noise('no_rocks_2', maze_p, seed, 0)
    if maze_noise > -0.35 and maze_noise < 0.35 then
        tiles[#tiles + 1] = { name = 'dirt-7', position = p }
        local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, 0)
        if Math.random(1, 2) == 1 and no_rocks_2 > -0.5 then
            entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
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
        return
    end

    tiles[#tiles + 1] = { name = void_or_lab, position = p }
    if Math.random(1, 128) == 1 then
        entities[#entities + 1] =
        {
            name = scrap_mineable_entities[Math.random(1, scrap_mineable_entities_index)],
            position = p,
            force = 'neutral'
        }
    end
end

local function zone_volcanic_1(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local buildings = data.buildings
    local entities = data.entities
    local markets = data.markets
    if not data.volcanic_zone then
        data.volcanic_zone = true
        return
    end

    local small_caves = seasonal_noise('dungeons', p, seed, 44444)
    local noise_large_caves = seasonal_noise('large_caves', p, seed, 55555)
    local smol_areas = seasonal_noise('smol_areas', p, seed, 66666)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 77777)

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

    if noise_large_caves > -0.75 and noise_large_caves < 0.75 then
        if noise_cave_ponds < 0.15 and noise_cave_ponds > -0.15 then
            if small_caves > 0.32 then
                tiles[#tiles + 1] = { name = void_or_lab, position = p }
                -- spawn some random grilled fishes
                if Math.random(1, 32) == 1 then
                    entities[#entities + 1] = { name = 'grilled-fish', position = p }
                end
                return
            end
            if small_caves < -0.32 then
                tiles[#tiles + 1] = { name = void_or_lab, position = p }
                -- spawn some random cooked fishes
                if Math.random(1, 32) == 1 then
                    entities[#entities + 1] = { name = 'cooked-fish', position = p }
                end
                return
            end
        end

        if noise_cave_ponds > 0.80 then
            tiles[#tiles + 1] = { name = 'deepwater-green', position = p }
            if Math.random(1, 16) == 1 then
                entities[#entities + 1] = { name = 'fish', position = p }
            end
            return
        end

        local cave_rivers = seasonal_noise('cave_rivers', p, seed, 88888)
        if cave_rivers < 0.037 and cave_rivers > -0.037 then
            if noise_cave_ponds < 0.1 then
                tiles[#tiles + 1] = { name = 'water-shallow', position = p }
                if Math.random(1, 64) == 1 then
                    entities[#entities + 1] = { name = 'fish', position = p }
                end
                return
            end
        end

        if noise_cave_ponds > 0.66 then
            tiles[#tiles + 1] = { name = 'dirt-' .. Math.random(4, 6), position = p }
            return
        end

        if noise_cave_ponds < -0.80 then
            tiles[#tiles + 1] = { name = 'grass-' .. Math.floor(noise_cave_ponds * 32) % 3 + 1, position = p }
            if Math.random(1, 32) == 1 then
                markets[#markets + 1] = p
            end
            if Math.random(1, 16) == 1 then
                entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
            end
            return
        end

        local no_rocks = seasonal_noise('no_rocks', p, seed, 99999)
        if no_rocks < 0.20 and no_rocks > -0.20 then
            if small_caves > 0.30 then
                tiles[#tiles + 1] = { name = 'dirt-' .. Math.floor(noise_cave_ponds * 32) % 7 + 1, position = p }
                if Math.random(1, 450) == 1 then
                    entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
                end
                if Math.random(1, 64) == 1 then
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

    local noise_1 = seasonal_noise('small_caves', p, seed, 0)
    if noise_1 > -0.30 and noise_1 < 0.30 then
        if noise_1 > -0.14 and noise_1 < 0.14 then
            tiles[#tiles + 1] = { name = 'dirt-7', position = p }
            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
            end
            if Math.random(1, 256) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
        else
            tiles[#tiles + 1] = { name = 'water-shallow', position = p }
        end
        return
    end

    local iron_noise = seasonal_noise('ore', p, seed, 5000)
    if iron_noise > 0.75 then
        entities[#entities + 1] = { name = 'iron-ore', position = p, amount = 1000 + Math.abs(iron_noise * 1000) }
    end
    local copper_noise = seasonal_noise('ore', p, seed, 10000)
    if copper_noise > 0.75 then
        entities[#entities + 1] = { name = 'copper-ore', position = p, amount = 1000 + Math.abs(copper_noise * 1000) }
    end
    local coal_noise = seasonal_noise('ore', p, seed, 15000)
    if coal_noise > 0.75 then
        entities[#entities + 1] = { name = 'coal', position = p, amount = 1000 + Math.abs(coal_noise * 1000) }
    end
    local stone_noise = seasonal_noise('ore', p, seed, 20000)
    if stone_noise > 0.75 then
        entities[#entities + 1] = { name = 'stone', position = p, amount = 1000 + Math.abs(stone_noise * 1000) }
    end

    tiles[#tiles + 1] = { name = 'red-refined-concrete', position = p }
    if Math.random(1, 128) == 1 then
        entities[#entities + 1] = { name = 'land-mine', position = p, force = 'enemy' }
    end
end

local function zone_tech_1(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    if not data.tech_zone then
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
        tiles[#tiles + 1] = { name = 'hazard-concrete-right', position = p }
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
                    name = scrap_entities[Math.random(1, scrap_entities_index)],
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

            local scrap_mineable_entities, scrap_mineable_entities_index = get_scrap_mineable_entities(p)

            if Math.random(1, 5) > 1 then
                entities[#entities + 1] =
                {
                    name = scrap_mineable_entities[Math.random(1, scrap_mineable_entities_index)],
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

    tiles[#tiles + 1] = { name = 'hazard-concrete-right', position = p }
    if Math.random(1, 128) == 1 then
        entities[#entities + 1] = { name = rand_chests[Math.random(1, #rand_chests)], position = p, force = 'enemy' }
    end
end

local function zone_frostbite_1(x, y, data, void_or_lab)
    local p = { x = x, y = y }
    local seed = data.seed
    local buildings = data.buildings
    local tiles = data.tiles
    local entities = data.entities
    local markets = data.markets
    if not data.frostbite_zone then
        data.frostbite_zone = true
        return
    end

    local small_caves = seasonal_noise('dungeons', p, seed, 333333)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 444444)
    local smol_areas = seasonal_noise('smol_areas', p, seed, 555555)
    local cave_rivers = seasonal_noise('cave_rivers', p, seed, 666666)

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

    if noise_cave_ponds < 0.101 and noise_cave_ponds > -0.102 then
        if small_caves > 0.52 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            return
        end
        if small_caves < -0.52 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            return
        end
    end

    if noise_cave_ponds > 0.670 then
        if noise_cave_ponds > 0.750 then
            tiles[#tiles + 1] = { name = 'snow-tile', position = p }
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
        tiles[#tiles + 1] = { name = 'snow-tile', position = p }
        if cave_rivers < -0.502 then
            tiles[#tiles + 1] = { name = 'refined-hazard-concrete-right', position = p }
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
        end
        return
    end

    local no_rocks = seasonal_noise('no_rocks', p, seed, 777777)
    if p.y < -64 + noise_cave_ponds * 10 then
        if no_rocks < 0.11 and no_rocks > -0.11 then
            if small_caves > 0.31 then
                tiles[#tiles + 1] = { name = 'snow-tile', position = p }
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
            entities[#entities + 1] = { name = snowy_rock_raffle[Math.random(1, size_of_snowy_rock_raffle)], position = p }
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

    tiles[#tiles + 1] = { name = 'ice-tile', position = p }
    if Math.random(1, 128) == 1 then
        entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
    end
end

local function zone_frostbite_2(x, y, data, void_or_lab)
    local p = { x = x, y = y }
    local seed = data.seed
    local buildings = data.buildings
    local tiles = data.tiles
    local entities = data.entities
    local markets = data.markets
    if not data.frostbite_zone then
        data.frostbite_zone = true
        return
    end

    local small_caves = seasonal_noise('dungeons', p, seed, 0)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, 0)
    local cave_rivers = seasonal_noise('cave_rivers', p, seed, 0)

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

    if noise_cave_ponds < 0.101 and noise_cave_ponds > -0.102 then
        if small_caves > 0.52 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            return
        end
        if small_caves < -0.52 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            return
        end
    end

    if noise_cave_ponds > 0.670 then
        if noise_cave_ponds > 0.750 then
            tiles[#tiles + 1] = { name = 'snow-tile', position = p }
            if Math.random(1, 4) == 1 then
                markets[#markets + 1] = p
            end
            if Math.random(1, 4) == 1 then
                entities[#entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
            end
            return
        elseif noise_cave_ponds > 0.850 then
            tiles[#tiles + 1] = { name = 'ice-tile', position = p }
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
        if noise_cave_ponds > 0.850 then
            tiles[#tiles + 1] = { name = 'ice-tile', position = p }
        else
            tiles[#tiles + 1] = { name = 'snow-tile', position = p }
        end
        if cave_rivers < -0.502 then
            tiles[#tiles + 1] = { name = 'refined-hazard-concrete-right', position = p }
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
        end
        return
    end

    local no_rocks = seasonal_noise('no_rocks', p, seed, 777777)
    if p.y < -64 + noise_cave_ponds * 10 then
        if no_rocks < 0.11 and no_rocks > -0.11 then
            if small_caves > 0.31 then
                tiles[#tiles + 1] = { name = 'snow-tile', position = p }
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
            entities[#entities + 1] = { name = snowy_rock_raffle[Math.random(1, size_of_snowy_rock_raffle)], position = p }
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

    if noise_cave_ponds > 0.75 then
        tiles[#tiles + 1] = { name = 'ice-tile', position = p }
    else
        tiles[#tiles + 1] = { name = 'snow-tile', position = p }
    end
    if Math.random(1, 128) == 1 then
        entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
    end
end

local function zone_14(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    if not data.forest_zone then
        data.forest_zone = true
        return
    end

    local small_caves = seasonal_noise('small_caves', p, seed, 0)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    --Resource Spots
    if smol_areas < -0.71 then
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
    end

    if small_caves > -0.21 and small_caves < 0.21 then
        tiles[#tiles + 1] = { name = 'grass-3', position = p }
        if Math.random(1, 768) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        if Math.random(1, 2) == 1 then
            entities[#entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
        end
        return
    end

    if small_caves < -0.34 or small_caves > 0.34 then
        tiles[#tiles + 1] = { name = water_tiles[get_water_tile_index(p, seed)], position = p }
        if Math.random(1, 128) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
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
        if Math.random(1, 256) == 1 then
            spawn_turret(entities, p, 4)
        end
        return
    end

    if small_caves > -0.41 and small_caves < 0.41 then
        if noise_cave_ponds > 0.35 then
            local success = place_wagon(data, adjusted_zones)
            if success then
                return
            end
            tiles[#tiles + 1] = { name = 'grass-' .. Math.random(1, 4), position = p }
            if Math.random(1, 256) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
            if Math.random(1, 256) == 1 then
                entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
            end
            return
        end
        if noise_cave_ponds > 0.23 then
            tiles[#tiles + 1] = { name = 'grass-4', position = p }
            if Math.random(1, 512) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
            end
            return
        end
    end

    tiles[#tiles + 1] = { name = 'water-shallow', position = p }
end

local function zone_13(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings

    local small_caves = seasonal_noise('small_caves', p, seed, 0)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    --Resource Spots
    if smol_areas < -0.72 then
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
    end

    if small_caves > -0.22 and small_caves < 0.22 then
        tiles[#tiles + 1] = { name = 'dirt-3', position = p }
        if Math.random(1, 768) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        if Math.random(1, 2) == 1 then
            entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
        end
        return
    end

    if small_caves < -0.35 or small_caves > 0.35 then
        tiles[#tiles + 1] = { name = 'deepwater-green', position = p }
        if Math.random(1, 128) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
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
        if Math.random(1, 256) == 1 then
            spawn_turret(entities, p, 4)
        end
        return
    end

    if small_caves > -0.40 and small_caves < 0.40 then
        if noise_cave_ponds > 0.35 then
            local success = place_wagon(data, adjusted_zones)
            if success then
                return
            end
            tiles[#tiles + 1] = { name = 'dirt-' .. Math.random(1, 4), position = p }
            if Math.random(1, 256) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
            if Math.random(1, 256) == 1 then
                entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
            end
            return
        end
        if noise_cave_ponds > 0.25 then
            tiles[#tiles + 1] = { name = 'dirt-7', position = p }
            if Math.random(1, 512) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
            end
            return
        end
    end

    tiles[#tiles + 1] = { name = 'water-shallow', position = p }
end

local function zone_12(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets

    local noise_1 = seasonal_noise('small_caves', p, seed, 0)
    local noise_2 = seasonal_noise('no_rocks_2', p, seed, seed)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    --Resource Spots
    if smol_areas < -0.72 then
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
    end

    if noise_1 > 0.65 then
        if Math.random(1, 100) > 88 then
            entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
        else
            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
            end
        end
        if Math.random(1, 48) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    if noise_1 < -0.72 then
        local success = place_wagon(data, adjusted_zones)
        if success then
            return
        end
        tiles[#tiles + 1] = { name = void_or_lab, position = p }
        if Math.random(1, 100) > 88 then
            entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
        end
        return
    end

    if noise_1 > -0.30 and noise_1 < 0.30 then
        if noise_1 > -0.14 and noise_1 < 0.14 then
            tiles[#tiles + 1] = { name = 'dirt-7', position = p }
            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
            end
            if Math.random(1, 256) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
        else
            tiles[#tiles + 1] = { name = 'water-shallow', position = p }
        end
        return
    end

    if Math.random(1, 64) == 1 and noise_2 > 0.65 then
        if Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = 'stone', position = p, amount = Math.abs(p.y) + 1 }
        elseif Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = 'iron-ore', position = p, amount = Math.abs(p.y) + 1 }
        elseif Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = 'copper-ore', position = p, amount = Math.abs(p.y) + 1 }
        elseif Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = 'coal', position = p, amount = Math.abs(p.y) + 1 }
        end
    end
    if Math.random(1, 8192) == 1 then
        markets[#markets + 1] = p
    end
    if Math.random(1, 1024) == 1 then
        entities[#entities + 1] =
        {
            name = 'crash-site-chest-' .. Math.random(1, 2),
            position = p,
            force = 'neutral'
        }
    end

    tiles[#tiles + 1] = { name = 'tutorial-grid', position = p }
end

local function zone_11(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets

    local noise_1 = seasonal_noise('small_caves', p, seed, 0)
    local noise_2 = seasonal_noise('no_rocks_2', p, seed, seed)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    if noise_1 > 0.7 then
        tiles[#tiles + 1] = { name = water_tiles[get_water_tile_index(p, seed)], position = p }
        if Math.random(1, 48) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    --Resource Spots
    if smol_areas < -0.72 then
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
    end

    if noise_1 < -0.72 then
        tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'lab-dark-1', position = p }
        entities[#entities + 1] = { name = 'uranium-ore', position = p, amount = Math.abs(p.y) + 1 * 3 }
        return
    end

    if adjusted_zones.starting_planet == 'fulgora' then
        if noise_1 < -0.5 then
            entities[#entities + 1] = { name = 'scrap', position = p, amount = Math.abs(p.y) + 1 * 3 }
            return
        end
    end

    if noise_1 > -0.30 and noise_1 < 0.30 then
        if noise_1 > -0.14 and noise_1 < 0.14 then
            tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7', position = p }
            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
            end
            if Math.random(1, 256) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
        else
            tiles[#tiles + 1] = { name = 'water-shallow', position = p }
        end
        return
    end

    if Math.random(1, 64) == 1 and noise_2 > 0.65 then
        entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
    end
    if Math.random(1, 8192) == 1 then
        markets[#markets + 1] = p
    end
    if Math.random(1, 1024) == 1 then
        entities[#entities + 1] =
        {
            name = 'crash-site-chest-' .. Math.random(1, 2),
            position = p,
            force = 'neutral'
        }
    end

    local success = place_wagon(data, adjusted_zones)
    if success then
        return
    end

    local noise_forest_location = seasonal_noise('forest_location', p, seed, 0)
    if noise_forest_location > 0.095 then
        if noise_forest_location > 0.6 then
            if Math.random(1, 100) > 42 then
                tiles[#tiles + 1] = { name = 'red-refined-concrete', position = p }
            end
        else
            if Math.random(1, 100) > 42 then
                tiles[#tiles + 1] = { name = 'green-refined-concrete', position = p }
            end
        end
        return
    end

    if noise_forest_location < -0.095 then
        if noise_forest_location < -0.6 then
            if Math.random(1, 100) > 42 then
                tiles[#tiles + 1] = { name = 'blue-refined-concrete', position = p }
            end
        else
            if Math.random(1, 100) > 42 then
                tiles[#tiles + 1] = { name = 'red-refined-concrete', position = p }
            end
        end
        return
    end
end

local function zone_10(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    if not data.forest_zone then
        data.forest_zone = true
        return
    end

    local scrapyard = seasonal_noise('scrapyard', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    if scrapyard < -0.70 or scrapyard > 0.70 then
        tiles[#tiles + 1] = { name = 'grass-3', position = p }
        if Math.random(1, 40) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        return
    end

    if scrapyard < -0.65 or scrapyard > 0.65 then
        tiles[#tiles + 1] = { name = 'water-green', position = p }
        return
    end
    --Resource Spots
    if smol_areas < -0.72 then
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
    end

    if Math.abs(scrapyard) > 0.40 and Math.abs(scrapyard) < 0.65 then
        if Math.random(1, 64) == 1 then
            Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
            entities[#entities + 1] =
            {
                name = Biters.wave_defense_roll_worm_name({ 'fire', 'poison' }),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        tiles[#tiles + 1] = { name = 'water-mud', position = p }
        return
    end
    if Math.abs(scrapyard) > 0.25 and Math.abs(scrapyard) < 0.40 then
        local success = place_wagon(data, adjusted_zones)
        if success then
            return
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
        if Math.random(1, 256) == 1 then
            spawn_turret(entities, p, 4)
        end
        tiles[#tiles + 1] = { name = 'water-shallow', position = p }
        return
    end
    local noise_forest_location = seasonal_noise('forest_location', p, seed, 0)
    if scrapyard > -0.15 and scrapyard < 0.15 then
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
            if noise_forest_location > 0.6 then
                if Math.random(1, 100) > 42 then
                    entities[#entities + 1] = { name = 'tree-03', position = p }
                end
            else
                if Math.random(1, 100) > 42 then
                    entities[#entities + 1] = { name = 'tree-01', position = p }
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
            if noise_forest_location < -0.6 then
                if Math.random(1, 100) > 42 then
                    entities[#entities + 1] = { name = 'dry-tree', position = p }
                end
            else
                if Math.random(1, 100) > 42 then
                    entities[#entities + 1] = { name = 'tree-02-red', position = p }
                end
            end
            return
        end
        tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-6'), position = p }
        return
    end
    tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'grass-2'), position = p }
end

local function zone_9(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets

    local maze_p = { x = Math.floor(p.x - p.x % 10), y = Math.floor(p.y - p.y % 10) }
    local maze_noise = seasonal_noise('no_rocks_2', maze_p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    if maze_noise > -0.35 and maze_noise < 0.35 then
        tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7'), position = p }
        local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, 0)
        if Math.random(1, 2) == 1 and no_rocks_2 > -0.5 then
            entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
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
        return
    end

    if maze_noise > 0 and maze_noise < 0.45 then
        local success = place_wagon(data, adjusted_zones)
        if success then
            return
        end
        if Math.random(1, 512) == 1 then
            markets[#markets + 1] = p
        end
        if Math.random(1, 256) == 1 then
            entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
        end
        if Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
        end
        return
    end

    --Resource Spots
    if smol_areas < -0.72 then
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
    end

    if maze_noise < -0.5 or maze_noise > 0.5 then
        tiles[#tiles + 1] = { name = 'deepwater', position = p }
        if Math.random(1, 96) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    tiles[#tiles + 1] = { name = water_tiles[get_water_tile_index(p, seed)], position = p }
    if Math.random(1, 96) == 1 then
        entities[#entities + 1] = { name = 'fish', position = p }
    end
end

--SCRAPYARD
local function zone_scrap_2(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    if not data.scrap_zone then
        data.scrap_zone = true
        return
    end

    local scrapyard_modified = seasonal_noise('scrapyard_modified', p, seed, 0)
    local cave_rivers = seasonal_noise('cave_rivers', p, seed, seed)

    --Chasms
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

    if scrapyard_modified < -0.25 or scrapyard_modified > 0.25 then
        if Math.random(1, 256) == 1 then
            if Math.random(1, 8) == 1 then
                spawn_turret(entities, p, 3)
            else
                spawn_turret(entities, p, 4)
            end
            if Math.random(1, 2048) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
        end
        tiles[#tiles + 1] = { name = 'dirt-7', position = p }
        if scrapyard_modified < -0.55 or scrapyard_modified > 0.55 then
            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
            end
            return
        end
        if scrapyard_modified < -0.28 or scrapyard_modified > 0.28 then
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
                    name = scrap_entities[Math.random(1, scrap_entities_index)],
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

            local scrap_mineable_entities, scrap_mineable_entities_index = get_scrap_mineable_entities(p)

            if Math.random(1, 5) > 1 then
                entities[#entities + 1] =
                {
                    name = scrap_mineable_entities[Math.random(1, scrap_mineable_entities_index)],
                    position = p,
                    force = 'neutral'
                }
            end

            if Math.random(1, 256) == 1 then
                entities[#entities + 1] = { name = 'land-mine', position = p, force = 'enemy' }
            end
            return
        end
        return
    end

    local cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    if cave_ponds < -0.6 and scrapyard_modified > -0.2 and scrapyard_modified < 0.2 then
        tiles[#tiles + 1] = { name = 'deepwater-green', position = p }
        if Math.random(1, 128) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    --Resource Spots
    if cave_rivers < -0.72 then
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
    end

    local large_caves = seasonal_noise('large_caves', p, seed, 0)
    if scrapyard_modified > -0.15 and scrapyard_modified < 0.15 then
        if Math.floor(large_caves * 10) % 4 < 3 then
            tiles[#tiles + 1] = { name = 'dirt-7', position = p }
            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
            end
            if Math.random(1, 2048) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
            return
        end
    end

    if Math.random(1, 64) == 1 and cave_ponds > 0.6 then
        entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
    end

    tiles[#tiles + 1] = { name = adjusted_zones.starting_tile, position = p }
    if Math.random(1, 256) == 1 then
        entities[#entities + 1] = { name = 'land-mine', position = p, force = 'enemy' }
    end
end

--SCRAPYARD
local function zone_scrap_1(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    if not data.scrap_zone then
        data.scrap_zone = true
        return
    end

    local scrapyard = seasonal_noise('scrapyard', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    --Chasms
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

    if scrapyard < -0.25 or scrapyard > 0.25 then
        if Math.random(1, 256) == 1 then
            if Math.random(1, 8) == 1 then
                spawn_turret(entities, p, 3)
            else
                spawn_turret(entities, p, 4)
            end
            if Math.random(1, 2048) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
        end
        tiles[#tiles + 1] = { name = 'dirt-7', position = p }
        if scrapyard < -0.55 or scrapyard > 0.55 then
            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
            end
            return
        end
        if scrapyard < -0.28 or scrapyard > 0.28 then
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
                    name = scrap_entities[Math.random(1, scrap_entities_index)],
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

            local scrap_mineable_entities, scrap_mineable_entities_index = get_scrap_mineable_entities(p)

            if Math.random(1, 5) > 1 then
                entities[#entities + 1] =
                {
                    name = scrap_mineable_entities[Math.random(1, scrap_mineable_entities_index)],
                    position = p,
                    force = 'neutral'
                }
            end

            if Math.random(1, 256) == 1 then
                entities[#entities + 1] = { name = 'land-mine', position = p, force = 'enemy' }
            end
            return
        end
        return
    end

    local cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    if cave_ponds < -0.6 and scrapyard > -0.2 and scrapyard < 0.2 then
        tiles[#tiles + 1] = { name = 'deepwater-green', position = p }
        if Math.random(1, 128) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    --Resource Spots
    if smol_areas < -0.72 then
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
    end

    local large_caves = seasonal_noise('large_caves', p, seed, 0)
    if scrapyard > -0.15 and scrapyard < 0.15 then
        if Math.floor(large_caves * 10) % 4 < 3 then
            tiles[#tiles + 1] = { name = 'dirt-7', position = p }
            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
            end
            if Math.random(1, 2048) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
            return
        end
    end

    if Math.random(1, 64) == 1 and cave_ponds > 0.6 then
        entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
    end

    tiles[#tiles + 1] = { name = 'red-refined-concrete', position = p }
    if Math.random(1, 256) == 1 then
        entities[#entities + 1] = { name = 'land-mine', position = p, force = 'enemy' }
    end
end

local function zone_7_garden(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets

    local cave_rivers_3 = seasonal_noise('cave_rivers_2', p, seed, 0)
    local cave_rivers_4 = seasonal_noise('cave_rivers_2', p, seed, seed)
    local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)
    local season = adjusted_zones.season or 0

    local rv1_min, rv1_max = noise_shift(-0.025, 0.025)
    if cave_rivers_3 > rv1_min and cave_rivers_3 < rv1_max and no_rocks_2 > -0.6 then
        tiles[#tiles + 1] = { name = water_tiles[get_water_tile_index(p, seed)], position = p }
        if Math.random(1, Math.max(48, 128 - season * 2)) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    if cave_rivers_4 > rv1_min and cave_rivers_4 < rv1_max and no_rocks_2 > -0.6 then
        tiles[#tiles + 1] = { name = water_tiles[get_water_tile_index(p, seed)], position = p }
        if Math.random(1, Math.max(48, 128 - season * 2)) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    local noise_ores = seasonal_noise('no_rocks_2', p, seed, seed)

    if cave_rivers_3 > -0.20 and cave_rivers_3 < 0.20 then
        tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or ('grass-' .. Math.floor(cave_rivers_3 * 32) % 3 + 1), position = p }
        if cave_rivers_3 > -0.10 and cave_rivers_3 < 0.10 then
            if Math.random(1, 8) == 1 and no_rocks_2 > -0.25 then
                entities[#entities + 1] = { name = 'tree-01', position = p }
            end
            if Math.random(1, 2048) == 1 then
                markets[#markets + 1] = p
            end
            if noise_ores < -0.5 and no_rocks_2 > -0.6 then
                if cave_rivers_3 > 0 and cave_rivers_3 < 0.07 then
                    entities[#entities + 1] = { name = 'iron-ore', position = p, amount = Math.abs(p.y) + 1 }
                end
            end
        end
        if Math.random(1, 64) == 1 and no_rocks_2 > 0.7 then
            entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
        end

        if Math.random(1, 2048) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        return
    end

    if cave_rivers_4 > -0.20 and cave_rivers_4 < 0.20 then
        tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or ('grass-' .. Math.floor(cave_rivers_4 * 32) % 3 + 1), position = p }
        if cave_rivers_4 > -0.10 and cave_rivers_4 < 0.10 then
            local success = place_wagon(data, adjusted_zones)
            if success then
                return
            end
            if Math.random(1, 8) == 1 and no_rocks_2 > -0.25 then
                entities[#entities + 1] = { name = 'tree-02', position = p }
            end
            if Math.random(1, 2048) == 1 then
                markets[#markets + 1] = p
            end
            if noise_ores < -0.5 and no_rocks_2 > -0.6 then
                if cave_rivers_4 > 0 and cave_rivers_4 < 0.07 then
                    entities[#entities + 1] = { name = 'copper-ore', position = p, amount = Math.abs(p.y) + 1 }
                end
            end
        end
        if Math.random(1, 64) == 1 and no_rocks_2 > 0.7 then
            entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
        end
        if Math.random(1, 2048) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        return
    end

    --Chasms
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local small_caves = seasonal_noise('small_caves', p, seed, 0)
    local chasm_min, chasm_max = noise_shift(-0.25, 0.25)
    if noise_cave_ponds < chasm_max and noise_cave_ponds > chasm_min then
        if small_caves > 0.55 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            -- spawn some random grilled fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'grilled-fish', position = p }
            end
            return
        end

        if small_caves < -0.55 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            -- spawn some random cooked fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'cooked-fish', position = p }
            end
            return
        end
    end

    --Resource Spots
    if smol_areas < -0.72 then
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
    end

    tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7'), position = p }
    if Math.random(1, 100) > 15 then
        entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
    end
    if Math.random(1, 256) == 1 then
        spawn_treasure(data, p, 'wooden-chest')
    end
end

local function zone_forest_2(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets
    if not data.forest_zone then
        data.forest_zone = true
        return
    end

    local large_caves = seasonal_noise('large_caves', p, seed, 0)
    local cave_rivers = seasonal_noise('cave_rivers', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    --Chasms
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local small_caves = seasonal_noise('small_caves', p, seed, 0)
    if noise_cave_ponds < 0.45 and noise_cave_ponds > -0.45 then
        if small_caves > 0.45 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            -- spawn some random grilled fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'grilled-fish', position = p }
            end
            return
        end

        if small_caves < -0.45 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            -- spawn some random cooked fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'cooked-fish', position = p }
            end
            return
        end
    end

    if large_caves > -0.03 and large_caves < 0.03 and cave_rivers < 0.25 then
        tiles[#tiles + 1] = { name = 'water-green', position = p }
        if Math.random(1, 128) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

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
    local noise_forest_location = seasonal_noise('forest_location', p, seed, 0)
    if cave_rivers > -0.1 and cave_rivers < 0.1 then
        local success = place_wagon(data, adjusted_zones)
        if success then
            return
        end
        if Math.random(1, 36) == 1 then
            entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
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
        if Math.random(1, 256) == 1 then
            spawn_turret(entities, p, 4)
        end
    else
        tiles[#tiles + 1] = { name = 'dirt-7', position = p }
        if Math.random(1, 100) > 15 then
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
                if noise_forest_location > 0.6 then
                    if Math.random(1, 100) > 42 then
                        entities[#entities + 1] = { name = 'tree-08-brown', position = p }
                    end
                else
                    if Math.random(1, 100) > 42 then
                        entities[#entities + 1] = { name = 'tree-01', position = p }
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
                if noise_forest_location < -0.6 then
                    if Math.random(1, 100) > 42 then
                        entities[#entities + 1] = { name = 'tree-04', position = p }
                    end
                else
                    if Math.random(1, 100) > 42 then
                        entities[#entities + 1] = { name = 'tree-02-red', position = p }
                    end
                end

                return
            end
        end
        if Math.random(1, 512) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        if Math.random(1, 4096) == 1 then
            entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
        end
        if Math.random(1, 8096) == 1 then
            markets[#markets + 1] = p
        end
    end
end

local function zone_5(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings

    local small_caves = seasonal_noise('small_caves', p, seed, 0)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    if small_caves > -0.24 and small_caves < 0.24 then
        tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7'), position = p }
        if Math.random(1, 768) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        if Math.random(1, 2) == 1 then
            entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
        end
        return
    end

    if small_caves < -0.50 or small_caves > 0.50 then
        tiles[#tiles + 1] = { name = 'deepwater-green', position = p }
        if Math.random(1, 128) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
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
        if Math.random(1, 256) == 1 then
            spawn_turret(entities, p, 4)
        end
        return
    end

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
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end

        return
    end

    if small_caves > -0.40 and small_caves < 0.40 then
        if noise_cave_ponds > 0.35 then
            local success = place_wagon(data, adjusted_zones)
            if success then
                return
            end
            tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or ('dirt-' .. Math.random(1, 4)), position = p }
            if Math.random(1, 256) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
            if Math.random(1, 256) == 1 then
                entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
            end
            return
        end
        if noise_cave_ponds > 0.25 then
            tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7', position = p }
            if Math.random(1, 512) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end

            if Math.random(1, 2) == 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
            end
        end
    end

    tiles[#tiles + 1] = { name = void_or_lab, position = p }
    -- spawn some random grilled fishes
    if Math.random(1, 64) == 1 then
        entities[#entities + 1] = { name = 'grilled-fish', position = p }
    end
end

local function zone_4(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets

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
        tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'grass-2', position = p }
        if Math.random(1, 620) == 1 then
            entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
        end
        if Math.random(1, 384) == 1 then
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
        tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7', position = p }
        if Math.random(1, 2) == 1 then
            entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
        end
        if Math.random(1, 2048) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        return
    end

    --Chasms
    if noise_cave_ponds < 0.15 and noise_cave_ponds > -0.15 then
        if small_caves > 0.75 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
            -- spawn some random grilled fishes
            if Math.random(1, 32) == 1 then
                entities[#entities + 1] = { name = 'grilled-fish', position = p }
            end
            return
        end

        if small_caves < -0.75 then
            tiles[#tiles + 1] = { name = void_or_lab, position = p }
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
        return
    end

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
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end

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

        tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7'), position = p }
        if Math.random(1, 100) > 30 then
            entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
        end
        return
    end

    tiles[#tiles + 1] = { name = void_or_lab, position = p }
    -- spawn some random grilled fishes
    if Math.random(1, 64) == 1 then
        entities[#entities + 1] = { name = 'grilled-fish', position = p }
    end
end

local function zone_3(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets

    local small_caves = seasonal_noise('dungeons', p, seed, seed)
    local small_caves_2 = seasonal_noise('small_caves_2', p, seed, seed)
    local noise_large_caves = seasonal_noise('large_caves', p, seed, seed)
    local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)
    local cave_miner = seasonal_noise('cave_miner_01', p, seed, 0)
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
                name = Biters.wave_defense_roll_worm_name(),
                position = p,
                force = 'enemy',
                note = true
            }
        end
        return
    end

    --Market Spots
    if noise_cave_ponds < -0.77 then
        if noise_cave_ponds > -0.79 then
            tiles[#tiles + 1] = { name = (adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7'), position = p }
            entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
        else
            tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or ('grass-' .. Math.floor(noise_cave_ponds * 32) % 3 + 1), position = p }
            if Math.random(1, 32) == 1 then
                markets[#markets + 1] = p
            end
            if Math.random(1, 16) == 1 then
                entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
            end
        end
        return
    end

    if noise_large_caves > -0.15 and noise_large_caves < 0.15 or small_caves_2 > 0 then
        --Green Water Ponds
        if noise_cave_ponds > 0.80 then
            tiles[#tiles + 1] = { name = 'deepwater-green', position = p }
            if Math.random(1, 16) == 1 then
                entities[#entities + 1] = { name = 'fish', position = p }
            end
            return
        end

        --Chasms
        if noise_cave_ponds < 0.12 and noise_cave_ponds > -0.12 then
            if small_caves > 0.85 then
                tiles[#tiles + 1] = { name = void_or_lab, position = p }
                -- spawn some random grilled fishes
                if Math.random(1, 32) == 1 then
                    entities[#entities + 1] = { name = 'grilled-fish', position = p }
                end

                return
            end

            if small_caves < -0.85 then
                tiles[#tiles + 1] = { name = void_or_lab, position = p }
                -- spawn some random cooked fishes
                if Math.random(1, 32) == 1 then
                    entities[#entities + 1] = { name = 'cooked-fish', position = p }
                end
                return
            end
        end

        --Rivers
        local cave_rivers = seasonal_noise('cave_rivers', p, seed, seed)
        if cave_rivers < 0.024 and cave_rivers > -0.024 then
            if noise_cave_ponds > 0.2 then
                tiles[#tiles + 1] = { name = 'water-shallow', position = p }
                if Math.random(1, 64) == 1 then
                    entities[#entities + 1] = { name = 'fish', position = p }
                end
                return
            end
        end
        local cave_rivers_2 = seasonal_noise('cave_rivers_2', p, seed, 0)
        if cave_rivers_2 < 0.024 and cave_rivers_2 > -0.024 then
            if noise_cave_ponds < 0.4 then
                tiles[#tiles + 1] = { name = 'water-shallow', position = p }
                if Math.random(1, 64) == 1 then
                    entities[#entities + 1] = { name = 'fish', position = p }
                end
                return
            end
        end

        if noise_cave_ponds > 0.725 then
            tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or ('dirt-' .. Math.random(4, 6)), position = p }
            return
        end

        local no_rocks = seasonal_noise('no_rocks', p, seed, seed)
        --Worm oil Zones
        if no_rocks < 0.20 and no_rocks > -0.20 then
            if small_caves > 0.35 then
                tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or ('dirt-' .. Math.floor(noise_cave_ponds * 32) % 7 + 1), position = p }
                if Math.random(1, 320) == 1 then
                    entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
                end
                if Math.random(1, 50) == 1 then
                    Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
                    entities[#entities + 1] =
                    {
                        name = Biters.wave_defense_roll_worm_name(),
                        position = p,
                        force = 'enemy',
                        note = true
                    }
                end

                if Math.random(1, 256) == 1 then
                    spawn_turret(entities, p, 3)
                end
                if Math.random(1, 512) == 1 then
                    spawn_treasure(data, p, 'wooden-chest')
                end
                if Math.random(1, 64) == 1 then
                    entities[#entities + 1] = { name = 'dead-tree-desert', position = p }
                end
                return
            end
        end

        --Main Rock Terrain
        local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, seed)
        if no_rocks_2 > 0.80 or no_rocks_2 < -0.80 then
            local success = place_wagon(data, adjusted_zones)
            if success then
                return
            end
            tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or ('dirt-' .. Math.floor(no_rocks_2 * 8) % 2 + 5), position = p }
            if Math.random(1, 512) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end

            return
        end

        if Math.random(1, 2048) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        tiles[#tiles + 1] = { name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or 'dirt-7', position = p }
        if Math.random(1, 100) > 30 then
            entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
        end
        return
    end

    if cave_miner < 0.32 and cave_miner > -0.32 then
        tiles[#tiles + 1] = { name = void_or_lab, position = p }
        -- spawn some random grilled fishes
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = 'grilled-fish', position = p }
        end
    else
        tiles[#tiles + 1] = { name = 'deepwater-green', position = p }
    end
end

local function zone_2(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local buildings = data.buildings
    local entities = data.entities
    local markets = data.markets
    local season = adjusted_zones.season or 0

    local small_caves = seasonal_noise('dungeons', p, seed, 0)
    local noise_large_caves = seasonal_noise('large_caves', p, seed, 0)
    local smol_areas = seasonal_noise('smol_areas', p, seed, seed)

    local smin, smax = noise_shift(-0.025, 0.055)
    if smol_areas < smax and smol_areas > smin then
        tiles[#tiles + 1] = { name = 'deepwater-green', position = p }

        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end

        if Math.random(1, Math.max(16, 128 - season * 3)) == 1 then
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

    local lmin, lmax = noise_shift(-0.75, 0.75)
    if noise_large_caves > lmin and noise_large_caves < lmax then
        local noise_cave_ponds = seasonal_noise('cave_ponds', p, seed, 0)

        -- Chasms
        local cmin, cmax = noise_shift(-0.15, 0.15)
        if noise_cave_ponds < cmax and noise_cave_ponds > cmin then
            if small_caves > (0.32 - season * 0.01) then
                tiles[#tiles + 1] = { name = void_or_lab, position = p }
                -- spawn some random grilled fishes
                if Math.random(1, 32) == 1 then
                    entities[#entities + 1] = { name = 'grilled-fish', position = p }
                end
                return
            end
            if small_caves < (-0.32 + season * 0.01) then
                tiles[#tiles + 1] = { name = void_or_lab, position = p }
                -- spawn some random cooked fishes
                if Math.random(1, 32) == 1 then
                    entities[#entities + 1] = { name = 'cooked-fish', position = p }
                end
                return
            end
        end

        -- Green Water Ponds
        if noise_cave_ponds > (0.80 - season * 0.01) then
            tiles[#tiles + 1] = { name = 'deepwater-green', position = p }

            if Math.random(1, 16) == 1 then
                entities[#entities + 1] = { name = 'fish', position = p }
            end
            return
        end

        -- Rivers
        local cave_rivers = seasonal_noise('cave_rivers', p, seed, seed)
        local rmin, rmax = noise_shift(-0.037, 0.037)

        if cave_rivers < rmax and cave_rivers > rmin then
            if noise_cave_ponds < 0.1 then
                tiles[#tiles + 1] = { name = 'water-shallow', position = p }

                if Math.random(1, 64) == 1 then
                    entities[#entities + 1] = { name = 'fish', position = p }
                end
                return
            end
        end

        if noise_cave_ponds > (0.66 - season * 0.01) then
            tiles[#tiles + 1] =
            {
                name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)] or ('dirt-' .. Math.random(4, 6)),
                position = p
            }
            return
        end

        if noise_cave_ponds < (-0.80 + season * 0.01) then
            tiles[#tiles + 1] =
            {
                name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)]
                    or ('grass-' .. Math.floor(noise_cave_ponds * 32) % 3 + 1),
                position = p
            }

            if Math.random(1, 32) == 1 then
                markets[#markets + 1] = p
            end

            if Math.random(1, 16) == 1 then
                entities[#entities + 1] =
                {
                    name = 'tree-0' .. Math.random(1, 9),
                    position = p
                }
            end

            return
        end

        local no_rocks = seasonal_noise('no_rocks', p, seed, seed)

        -- Worm oil Zones
        local nmin, nmax = noise_shift(-0.20, 0.20)
        if no_rocks < nmax and no_rocks > nmin then
            if small_caves > (0.30 - season * 0.01) then
                tiles[#tiles + 1] =
                {
                    name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)]
                        or ('dirt-' .. Math.floor(noise_cave_ponds * 32) % 7 + 1),
                    position = p
                }

                if Math.random(1, 450) == 1 then
                    entities[#entities + 1] =
                    {
                        name = 'crude-oil',
                        position = p,
                        amount = get_oil_amount(p) * (1 - season * 0.01)
                    }
                end

                if Math.random(1, Math.max(16, 64 - season * 2)) == 1 then
                    Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
                    entities[#entities + 1] =
                    {
                        name = Biters.wave_defense_roll_worm_name(),
                        position = p,
                        force = 'enemy',
                        note = true
                    }
                end

                if Math.random(1, 256) == 1 then
                    spawn_turret(entities, p, 2)
                end

                if Math.random(1, Math.max(256, 1024 - season * 20)) == 1 then
                    spawn_treasure(data, p, 'wooden-chest')
                end

                if Math.random(1, Math.max(16, 64 - season)) == 1 then
                    entities[#entities + 1] = { name = 'dead-tree-desert', position = p }
                end
                return
            end
        end

        -- Main Rock Terrain
        local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, seed)

        if no_rocks_2 > (0.80 - season * 0.01) or no_rocks_2 < (-0.80 + season * 0.01) then
            local success = place_wagon(data, adjusted_zones)
            if success then
                return
            end

            tiles[#tiles + 1] =
            {
                name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)]
                    or ('grass-' .. Math.random(1, 4)),
                position = p
            }

            if Math.random(1, Math.max(256, 512 - season * 10)) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end

            return
        end

        if Math.random(1, Math.max(512, 2048 - season * 20)) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end

        tiles[#tiles + 1] =
        {
            name = adjusted_zones.tiles_raffle and adjusted_zones.tiles_raffle[Math.random(1, #adjusted_zones.tiles_raffle)]
                or ('grass-' .. Math.random(1, 4)),
            position = p
        }

        if Math.random(1, Math.max(25, 100 - season * 2)) > 25 then
            entities[#entities + 1] =
            {
                name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)],
                position = p
            }
        end

        return
    end

    tiles[#tiles + 1] = { name = void_or_lab, position = p }
    -- spawn some random grilled fishes
    if Math.random(1, 64) == 1 then
        entities[#entities + 1] = { name = 'grilled-fish', position = p }
    end
end

local function zone_forest_1(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local buildings = data.buildings
    local tiles = data.tiles
    local entities = data.entities
    local markets = data.markets
    if not data.forest_zone then
        data.forest_zone = true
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
            tiles[#tiles + 1] = { name = 'nuclear-ground', position = p }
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
        tiles[#tiles + 1] = { name = 'nuclear-ground', position = p }
        if cave_rivers < -0.502 then
            tiles[#tiles + 1] = { name = 'refined-hazard-concrete-right', position = p }
        end
        if Math.random(1, 64) == 1 then
            entities[#entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
        end
        return
    end

    local no_rocks = seasonal_noise('no_rocks', p, seed, seed)
    --Worm oil Zones
    if p.y < -64 + noise_cave_ponds * 10 then
        if no_rocks < 0.11 and no_rocks > -0.11 then
            if small_caves > 0.31 then
                tiles[#tiles + 1] = { name = 'brown-refined-concrete', position = p }
                if Math.random(1, 450) == 1 then
                    entities[#entities + 1] = { name = 'crude-oil', position = p, amount = (get_oil_amount(p) * 5) }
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
                    entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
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
        tiles[#tiles + 1] = { name = adjusted_zones.starting_tile, position = p }
        if Math.random(1, 32) == 1 then
            entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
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
        if noise_forest_location > 0.6 then
            if Math.random(1, 100) > 42 then
                entities[#entities + 1] = { name = 'tree-08-brown', position = p }
            end
        else
            if Math.random(1, 100) > 42 then
                entities[#entities + 1] = { name = 'tree-01', position = p }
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
        if noise_forest_location < -0.6 then
            if Math.random(1, 100) > 42 then
                entities[#entities + 1] = { name = 'tree-04', position = p }
            end
        else
            if Math.random(1, 100) > 42 then
                entities[#entities + 1] = { name = 'tree-02-red', position = p }
            end
        end
        return
    end
end

return
{
    zone_crystal_1 = zone_crystal_1,
    zone_volcanic_1 = zone_volcanic_1,
    zone_tech_1 = zone_tech_1,
    zone_frostbite_1 = zone_frostbite_1,
    zone_frostbite_2 = zone_frostbite_2,
    zone_14 = zone_14,
    zone_13 = zone_13,
    zone_12 = zone_12,
    zone_11 = zone_11,
    zone_10 = zone_10,
    zone_9 = zone_9,
    zone_scrap_2 = zone_scrap_2,
    zone_scrap_1 = zone_scrap_1,
    zone_7_garden = zone_7_garden,
    zone_forest_2 = zone_forest_2,
    zone_5 = zone_5,
    zone_4 = zone_4,
    zone_3 = zone_3,
    zone_2 = zone_2,
    zone_forest_1 = zone_forest_1
}
