local Public = require 'maps.mountain_fortress_v3.table'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local Math = require 'utils.math.math'
local Constants = require 'maps.mountain_fortress_v3.terrains.constants'
local Common = require 'maps.mountain_fortress_v3.terrains.common'

local zone_settings = Constants.zone_settings
local nauvis_rock_raffle = Constants.nauvis_rock_raffle
local size_of_nauvis_rock_raffle = Constants.size_of_nauvis_rock_raffle
local tree_raffle = Constants.tree_raffle
local size_of_tree_raffle = Constants.size_of_tree_raffle
local scrap_entities_friendly = Constants.scrap_entities_friendly
local scrap_entities_friendly_index = Constants.scrap_entities_friendly_index

local seasonal_noise = Common.seasonal_noise
local noise_shift = Common.noise_shift
local place_wagon = Common.place_wagon
local get_oil_amount = Common.get_oil_amount
local spawn_treasure = Common.spawn_treasure
local get_ground_tile = Common.get_ground_tile
local get_path_center = Common.get_path_center
local get_cell_random = Common.get_cell_random

local function start_view_valley(p, data, adjusted_zones)
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local markets = data.markets

    local noise_cave_ponds = seasonal_noise('cave_rivers_2', p, seed, 128939)
    local smol_areas = seasonal_noise('smol_areas', p, seed, 13992)
    local no_rocks = seasonal_noise('no_rocks_3', p, seed, 122314)
    local no_rocks_2 = seasonal_noise('no_rocks_2', p, seed, 11922)
    local rough = seasonal_noise('cave_ponds', p, seed, 131922)

    local depth = Math.abs(p.y)

    local from_trail = p.x - get_path_center(p, seed) * Math.min(1, depth / 250)
    if Math.abs(from_trail) < 8 + rough * 3 then
        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'dirt-4'), position = p }
        if place_wagon(data, adjusted_zones) then
            return
        end
        if Math.random(1, 40) == 1 then
            entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
        elseif Math.random(1, 512) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        end
        return
    end

    local wmin = noise_shift(0.62, 0) + Math.max(0, 160 - depth) * 0.01
    if noise_cave_ponds > wmin then
        if noise_cave_ponds < wmin + 0.06 then
            tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'sand-1'), position = p }
            if Math.random(1, 256) == 1 then
                markets[#markets + 1] = p
            end
            if Math.random(1, 14) == 1 then
                entities[#entities + 1] = { name = 'tree-04', position = p }
            end
            return
        end
        tiles[#tiles + 1] = { name = noise_cave_ponds < wmin + 0.12 and 'water' or 'deepwater', position = p }
        if Math.random(1, 16) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    local river = Math.abs(from_trail - 34 - noise_cave_ponds * 24)
    if river < 6 + rough * 2 then
        local ford = no_rocks_2 > 0.3
        tiles[#tiles + 1] = { name = ford and 'water-shallow' or (river < 3 and 'deepwater' or 'water'), position = p }
        if Math.random(1, 24) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
        return
    end

    local gmin, gmax = noise_shift(-0.02, 0.03)
    if smol_areas > gmin and smol_areas < gmax then
        return 'gallery'
    end

    if no_rocks > 0.62 then
        return 'oil'
    end

    if no_rocks < -0.62 then
        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'grass-3'), position = p }
        if Math.random(1, 9) == 1 then
            entities[#entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
        end
        return
    end

    return 'mountain', no_rocks_2 < -0.2 and 'dirt-6' or 'nuclear-ground'
end

local function start_view_coast(p, data, adjusted_zones)
    local seed = data.seed
    local side = seed % 2 == 0 and 1 or -1
    local rough = seasonal_noise('cave_ponds', p, seed, 80001)
    local coves = seasonal_noise('cave_rivers', p, seed, 80002)
    local from_coast = p.x * side - Orient.zone_width() * (0.27 + coves * 0.2) + rough * 5

    if from_coast > 0 then
        if seasonal_noise('no_rocks', p, seed, 80003) > 0.55 then
            data.tiles[#data.tiles + 1] = { name = get_ground_tile(adjusted_zones, 'sand-2'), position = p }
            if Math.random(1, 10) == 1 then
                data.entities[#data.entities + 1] = { name = 'tree-04', position = p }
            elseif Math.random(1, 160) == 1 then
                spawn_treasure(data, p, 'iron-chest')
            end
            return
        end
        return 'water', from_coast < 7 and 'water-shallow' or (from_coast < 22 and 'water' or 'deepwater')
    end

    if from_coast > -13 then
        return 'beach', from_coast > -6 and 'sand-1' or 'sand-3'
    end

    local brook = seasonal_noise('cave_rivers_2', p, seed, 80004)
    if brook > -0.012 and brook < 0.022 then
        return 'water', rough > 0.1 and 'water-shallow' or 'water'
    end

    local gallery = seasonal_noise('smol_areas', p, seed, 80005)
    if gallery > -0.03 and gallery < 0.04 then
        return 'gallery'
    end

    local clearing = seasonal_noise('no_rocks_3', p, seed, 80006)
    if clearing > 0.62 then
        return 'oil'
    end
    if clearing < -0.62 then
        data.tiles[#data.tiles + 1] = { name = get_ground_tile(adjusted_zones, 'grass-4'), position = p }
        if Math.random(1, 8) == 1 then
            data.entities[#data.entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
        end
        return
    end

    return 'mountain', from_coast > -45 and 'red-desert-1' or 'dirt-6'
end

local function start_view_highland(p, data, adjusted_zones)
    local seed = data.seed
    local depth = Math.abs(p.y)
    local height = seasonal_noise('dungeons', p, seed, 81001) * 5 + seasonal_noise('cave_ponds', p, seed, 81002) * 0.15
    local step = Math.floor(height)
    local slope = height - step
    local pass = Math.abs(p.x - get_path_center(p, seed) * Math.min(1, depth / 250))

    if pass < 7 then
        return 'road', 'dirt-2'
    end

    local tarn = seasonal_noise('no_rocks', p, seed, 81003)
    if tarn > 0.6 then
        if tarn > 0.68 then
            return 'water', tarn > 0.76 and 'deepwater' or 'water'
        end
        data.tiles[#data.tiles + 1] = { name = get_ground_tile(adjusted_zones, 'grass-1'), position = p }
        if Math.random(1, 180) == 1 then
            data.markets[#data.markets + 1] = p
        elseif Math.random(1, 12) == 1 then
            data.entities[#data.entities + 1] = { name = 'tree-04', position = p }
        end
        return
    end

    if slope < 0.24 then
        data.tiles[#data.tiles + 1] = { name = get_ground_tile(adjusted_zones, 'grass-' .. step % 3 + 1), position = p }
        if Math.random(1, 100) <= 22 then
            data.entities[#data.entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
        elseif adjusted_zones.starting_planet ~= 'nauvis' and Math.random(1, 900) == 1 then
            data.entities[#data.entities + 1] = { name = 'small-worm-turret', position = p, force = 'enemy' }
        end
        return
    end

    local clearing = seasonal_noise('no_rocks_3', p, seed, 81004)
    if clearing > 0.62 then
        return 'oil'
    end
    if clearing < -0.6 then
        return 'gallery'
    end

    return 'mountain', slope > 0.6 and 'dirt-7' or 'dirt-5'
end

local function start_view_mining_town(p, data, adjusted_zones)
    local seed = data.seed
    local size_x = 84
    local size_y = 68
    local bend = seasonal_noise('dungeons', p, seed, 82001) * 22
    local px = Math.floor(p.x + bend + size_x / 2)
    local py = Math.floor(p.y + bend)
    local local_x = px % size_x
    local local_y = py % size_y

    if local_x < 8 or local_y < 7 then
        local worn = seasonal_noise('small_caves_2', p, seed, 82002) > 0.1
        return 'road', worn and 'dirt-4' or 'stone-path'
    end

    local kind = get_cell_random(Math.floor(px / size_x), Math.floor(py / size_y), seed)()
    local dx = (local_x - 8 - (size_x - 8) / 2) / ((size_x - 8) / 2)
    local dy = (local_y - 7 - (size_y - 7) / 2) / ((size_y - 7) / 2)
    local from_center = dx * dx + dy * dy + seasonal_noise('cave_ponds', p, seed, 82003) * 0.12

    if from_center < 0.42 then
        if kind < 0.2 then
            if from_center < 0.3 then
                return 'water', from_center < 0.18 and 'deepwater' or 'water'
            end
            data.tiles[#data.tiles + 1] = { name = get_ground_tile(adjusted_zones, 'sand-1'), position = p }
            if Math.random(1, 90) == 1 then
                data.markets[#data.markets + 1] = p
            end
            return
        end
        if kind < 0.36 then
            data.tiles[#data.tiles + 1] = { name = get_ground_tile(adjusted_zones, 'concrete'), position = p }
            if Math.random(1, 90) == 1 then
                Public.spawn_random_buildings(data.buildings, p, zone_settings.zone_depth)
            elseif Math.random(1, 260) == 1 then
                spawn_treasure(data, p, 'iron-chest')
            elseif Math.random(1, 160) == 1 then
                data.entities[#data.entities + 1] = { name = scrap_entities_friendly[Math.random(1, scrap_entities_friendly_index)], position = p, force = 'neutral' }
            end
            return
        end
        if kind < 0.46 then
            return 'oil'
        end
        if kind < 0.56 then
            data.tiles[#data.tiles + 1] = { name = get_ground_tile(adjusted_zones, 'grass-2'), position = p }
            if Math.random(1, 8) == 1 then
                data.entities[#data.entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
            end
            return
        end
    end

    local gallery = seasonal_noise('smol_areas', p, seed, 82004)
    if gallery > -0.015 and gallery < 0.02 then
        return 'gallery'
    end

    return 'mountain', kind < 0.75 and 'nuclear-ground' or 'dirt-7'
end

local start_views = { start_view_valley, start_view_coast, start_view_highland, start_view_mining_town }

local function zone_1(x, y, data, _, adjusted_zones)
    local view = 1
    if adjusted_zones.start_view then
        view = (adjusted_zones.start_view + (data.index or 1) - 2) % #start_views + 1
    end

    local p = { x = x, y = y }
    local tiles = data.tiles
    local entities = data.entities
    local area, tile = start_views[view](p, data, adjusted_zones)

    if area == 'gallery' then
        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'dirt-7'), position = p }
        if Math.random(1, 3) == 1 then
            entities[#entities + 1] = { name = nauvis_rock_raffle[Math.random(1, size_of_nauvis_rock_raffle)], position = p }
        end
        if Math.random(1, 32) == 1 then
            Public.spawn_random_buildings(data.buildings, p, zone_settings.zone_depth)
        end
        if adjusted_zones.starting_planet ~= 'nauvis' and Math.random(1, 512) == 1 then
            entities[#entities + 1] = { name = 'small-worm-turret', position = p, force = 'enemy' }
        end
    elseif area == 'oil' then
        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'sand-3'), position = p }
        if Math.random(1, 50) == 1 then
            entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) * 5 }
        elseif Math.random(1, 384) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        elseif adjusted_zones.starting_planet ~= 'nauvis' and Math.random(1, 600) == 1 then
            entities[#entities + 1] = { name = 'small-worm-turret', position = p, force = 'enemy' }
        end
    elseif area == 'mountain' then
        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, tile), position = p }
        if Math.random(1, Math.max(512, 2048 - (adjusted_zones.season or 0) * 20)) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        end
        if Math.random(1, 10) <= 7 then
            entities[#entities + 1] = { name = nauvis_rock_raffle[Math.random(1, size_of_nauvis_rock_raffle)], position = p }
        end
    elseif area == 'road' or area == 'beach' then
        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, tile), position = p }
        local wagon_placed = place_wagon(data, adjusted_zones)
        if not wagon_placed then
            if Math.random(1, 48) == 1 then
                entities[#entities + 1] = { name = 'tree-0' .. Math.random(1, 9), position = p }
            elseif Math.random(1, 512) == 1 then
                spawn_treasure(data, p, 'iron-chest')
            end
        end
        if area == 'beach' and Math.random(1, 700) == 1 then
            data.markets[#data.markets + 1] = p
        end
    elseif area == 'water' then
        tiles[#tiles + 1] = { name = tile, position = p }
        if Math.random(1, 24) == 1 then
            entities[#entities + 1] = { name = 'fish', position = p }
        end
    end
end

return
{
    start_views = start_views,
    zone_1 = zone_1
}
