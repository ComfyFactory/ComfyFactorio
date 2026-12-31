local Public = require 'maps.mountain_fortress_v3.table'
local Math = require 'utils.math.math'
local Constants = require 'maps.mountain_fortress_v3.terrains.constants'
local Common = require 'maps.mountain_fortress_v3.terrains.common'

local tree_raffle = Constants.tree_raffle
local size_of_tree_raffle = Constants.size_of_tree_raffle
local spawner_raffle = Constants.spawner_raffle
local canyon_layers = Constants.canyon_layers
local crater_size = Constants.crater_size
local hive_size = Constants.hive_size
local hive_row = Constants.hive_row
local maze_cell = Constants.maze_cell
local maze_wall = Constants.maze_wall
local vortex_size = Constants.vortex_size
local pillar_size = Constants.pillar_size
local drift_gap = Constants.drift_gap
local shaft_gap = Constants.shaft_gap

local seasonal_noise = Common.seasonal_noise
local place_wagon = Common.place_wagon
local get_oil_amount = Common.get_oil_amount
local spawn_turret = Common.spawn_turret
local spawn_treasure = Common.spawn_treasure
local get_ground_tile = Common.get_ground_tile
local spawn_zone_worm = Common.spawn_zone_worm
local spawn_zone_rock = Common.spawn_zone_rock
local get_path_center = Common.get_path_center
local get_cell_random = Common.get_cell_random
local add_tile = Common.add_tile
local add_entity = Common.add_entity
local add_oil = Common.add_oil
local add_water = Common.add_water
local spawn_toxic_worm = Common.spawn_toxic_worm
local spawn_scrap = Common.spawn_scrap
local place_trail = Common.place_trail

local function zone_archipelago_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local markets = data.markets

    local islands = seasonal_noise('no_rocks', p, seed, 51001)
    local from_path = Math.abs(p.x - get_path_center(p, seed))
    local edge = seasonal_noise('cave_ponds', p, seed, 51002) * 3

    if from_path < 9 + edge then
        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'sand-2'), position = p }
        if place_wagon(data, adjusted_zones) then
            return
        end
        if Math.random(1, 24) == 1 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
        return
    end

    if islands > 0.12 then
        if islands > 0.62 then
            tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'grass-2'), position = p }
            if Math.random(1, 96) == 1 then
                markets[#markets + 1] = p
            end
            if Math.random(1, 6) == 1 then
                entities[#entities + 1] = { name = 'tree-04', position = p }
            elseif Math.random(1, 256) == 1 then
                spawn_treasure(data, p, 'iron-chest')
            end
            return
        end

        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, islands > 0.2 and 'grass-1' or 'sand-3'), position = p }
        if islands > 0.2 then
            if Math.random(1, 10) <= 7 then
                spawn_zone_rock(entities, p, adjusted_zones)
            end
            if Math.random(1, 320) == 1 then
                spawn_zone_worm(entities, p)
            end
            if Math.random(1, 1024) == 1 then
                spawn_treasure(data, p, 'wooden-chest')
            end
        elseif Math.random(1, 40) == 1 then
            entities[#entities + 1] = { name = tree_raffle[Math.random(1, size_of_tree_raffle)], position = p }
        end
        return
    end

    if islands > 0.04 or from_path < 13 + edge then
        tiles[#tiles + 1] = { name = 'water-shallow', position = p }
    else
        tiles[#tiles + 1] = { name = islands > -0.15 and 'water' or 'deepwater', position = p }
    end
    if Math.random(1, 64) == 1 then
        entities[#entities + 1] = { name = 'fish', position = p }
    end
end

local function zone_canyon_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets

    local from_center = Math.abs(p.x - get_path_center(p, seed))
    local canyon_width = 18 + seasonal_noise('small_caves', p, seed, 52001) * 12
    local side_canyon = seasonal_noise('cave_rivers', p, seed, 52002)

    if from_center < canyon_width or (side_canyon > -0.045 and side_canyon < 0.045) then
        local ponds = seasonal_noise('cave_ponds', p, seed, 52003)
        if ponds > 0.68 and from_center > 7 then
            tiles[#tiles + 1] = { name = 'water', position = p }
            if Math.random(1, 24) == 1 then
                entities[#entities + 1] = { name = 'fish', position = p }
            end
            return
        end

        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'sand-3'), position = p }
        if place_wagon(data, adjusted_zones) then
            return
        end
        if Math.random(1, 2048) == 1 then
            markets[#markets + 1] = p
        end
        if Math.random(1, 512) == 1 then
            spawn_zone_worm(entities, p)
        elseif Math.random(1, 40) == 1 then
            entities[#entities + 1] = { name = 'dry-tree', position = p }
        end
        if Math.random(1, 1024) == 1 then
            Public.spawn_random_buildings(buildings, p)
        end
        return
    end

    local height = p.y + seasonal_noise('large_caves', p, seed, 52004) * 60
    local layer = Math.floor(height / 12)
    tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, canyon_layers[layer % #canyon_layers + 1]), position = p }

    if Math.random(1, 10) <= (layer % 3 == 0 and 8 or 5) then
        spawn_zone_rock(entities, p, adjusted_zones)
    elseif Math.random(1, 800) == 1 then
        spawn_treasure(data, p, 'wooden-chest')
    end
end

local function zone_craters_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local tiles = data.tiles
    local entities = data.entities
    local buildings = data.buildings
    local markets = data.markets

    local cell_x = Math.floor(p.x / crater_size)
    local cell_y = Math.floor(p.y / crater_size)
    local next_random = get_cell_random(cell_x, cell_y, seed)
    local radius = 15 + next_random() * 20
    local space = crater_size / 2 - radius * 1.15 - 1
    local dx = p.x - (cell_x + 0.5) * crater_size - (next_random() * 2 - 1) * space
    local dy = p.y - (cell_y + 0.5) * crater_size - (next_random() * 2 - 1) * space
    local content = next_random()
    local rough = 1 + seasonal_noise('cave_ponds', p, seed, 53001) * 0.13
    local distance = Math.sqrt(dx * dx + dy * dy) / (radius * rough)

    if distance < 1 then
        if distance > 0.78 then
            tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'dirt-7'), position = p }
            if Math.random(1, 4) > 1 then
                spawn_zone_rock(entities, p, adjusted_zones)
            end
            return
        end

        if content > 0.8 and distance < 0.55 then
            tiles[#tiles + 1] = { name = distance < 0.4 and 'deepwater' or 'water', position = p }
            if Math.random(1, 16) == 1 then
                entities[#entities + 1] = { name = 'fish', position = p }
            end
            return
        end

        tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, 'nuclear-ground'), position = p }
        if distance < 0.42 then
            if content < 0.5 then
                if Math.random(1, 10) <= 8 then
                    spawn_zone_rock(entities, p, adjusted_zones)
                end
                return
            elseif content < 0.65 then
                if Math.random(1, 48) == 1 then
                    entities[#entities + 1] = { name = 'crude-oil', position = p, amount = get_oil_amount(p) }
                end
                return
            elseif Math.random(1, 128) == 1 then
                spawn_treasure(data, p, 'iron-chest')
                return
            end
        end
        if Math.random(1, 160) == 1 then
            spawn_zone_worm(entities, p)
        end
        return
    end

    local ridges = seasonal_noise('no_rocks', p, seed, 53002)
    tiles[#tiles + 1] = { name = get_ground_tile(adjusted_zones, ridges > 0 and 'dirt-6' or 'dirt-4'), position = p }
    if ridges > -0.3 and ridges < 0.3 then
        if Math.random(1, 2) == 1 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
        if Math.random(1, 2048) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        return
    end

    if place_wagon(data, adjusted_zones) then
        return
    end
    if Math.random(1, 4096) == 1 then
        markets[#markets + 1] = p
    end
    if Math.random(1, 1024) == 1 then
        Public.spawn_random_buildings(buildings, p)
    end
    if Math.random(1, 48) == 1 then
        entities[#entities + 1] = { name = 'dead-tree-desert', position = p }
    end
end

local function zone_honeycomb_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local entities = data.entities
    local cell_x, cell_y = 0, 0
    local from_center, second_distance = 1000000, 1000000
    local row = Math.floor(p.y / hive_row + 0.5)
    for r = row - 1, row + 1 do
        local offset = (r % 2) * hive_size * 0.5
        local column = Math.floor((p.x - offset) / hive_size)
        for c = column, column + 1 do
            local dx = p.x - (c * hive_size + offset)
            local dy = p.y - r * hive_row
            local distance = Math.sqrt(dx * dx + dy * dy)
            if distance < from_center then
                second_distance = from_center
                from_center = distance
                cell_x, cell_y = c, r
            elseif distance < second_distance then
                second_distance = distance
            end
        end
    end
    local to_wall = second_distance - from_center

    if to_wall < 9 + seasonal_noise('cave_ponds', p, data.seed, 61001) * 4 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-7'))
        if Math.random(1, 10) <= 8 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
        return
    end

    local kind = get_cell_random(cell_x, cell_y, data.seed)()
    if kind < 0.16 then
        if from_center < 13 then
            add_water(data, p, from_center < 9 and 'deepwater' or 'water')
            return
        end
        add_tile(data, p, get_ground_tile(adjusted_zones, 'grass-1'))
        if Math.random(1, 9) == 1 then
            add_entity(data, p, 'tree-04')
        end
        return
    end

    if kind < 0.24 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'sand-1'))
        if from_center < 8 and Math.random(1, 24) == 1 then
            data.markets[#data.markets + 1] = p
        end
        return
    end

    if kind < 0.36 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'sand-3'))
        if Math.random(1, 110) == 1 then
            add_oil(data, p)
        elseif Math.random(1, 90) == 1 then
            spawn_toxic_worm(data, p)
        end
        return
    end

    if kind < 0.62 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-5'))
        if Math.random(1, 55) == 1 then
            spawn_zone_worm(entities, p)
        elseif from_center < 6 and Math.random(1, 30) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        end
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-4'))
    if place_wagon(data, adjusted_zones) then
        return
    end
    if Math.random(1, 3) == 1 then
        spawn_zone_rock(entities, p, adjusted_zones)
    elseif Math.random(1, 500) == 1 then
        Public.spawn_random_buildings(data.buildings, p)
    end
end

local function zone_terraces_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local entities = data.entities

    if place_trail(p, data, adjusted_zones, 8, 'dirt-3') then
        return
    end

    local height = seasonal_noise('dungeons', p, data.seed, 62001) * 7 + seasonal_noise('cave_ponds', p, data.seed, 62002) * 0.12
    local step = Math.floor(height)
    local slope = height - step

    if slope > 0.62 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-6'))
        if Math.random(1, 10) <= 7 then
            spawn_zone_rock(entities, p, adjusted_zones)
        elseif Math.random(1, 700) == 1 then
            spawn_treasure(data, p, 'wooden-chest')
        end
        return
    end

    if step % 2 == 0 and slope > 0.12 and slope < 0.42 then
        add_water(data, p, slope > 0.2 and slope < 0.34 and 'water' or 'water-shallow')
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, 'grass-' .. step % 3 + 1))
    if Math.random(1, 230) == 1 then
        spawn_zone_worm(entities, p)
    elseif Math.random(1, 24) == 1 then
        add_entity(data, p, tree_raffle[Math.random(1, size_of_tree_raffle)])
    elseif Math.random(1, 1600) == 1 then
        data.markets[#data.markets + 1] = p
    elseif Math.random(1, 1600) == 1 then
        Public.spawn_random_buildings(data.buildings, p)
    end
end

local function zone_labyrinth_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities
    local cell_x = Math.floor(p.x / maze_cell)
    local cell_y = Math.floor(p.y / maze_cell)
    local in_wall_x = p.x % maze_cell < maze_wall
    local in_wall_y = p.y % maze_cell < maze_wall

    local wall_1 = in_wall_x and in_wall_y
    if not wall_1 and in_wall_x then
        wall_1 = get_cell_random(cell_x - 1, cell_y, seed)() < 0.5
    elseif not wall_1 and in_wall_y then
        wall_1 = get_cell_random(cell_x, cell_y, seed)() >= 0.5
    end

    if wall_1 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-7'))
        if Math.random(1, 10) <= 9 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
        return
    end

    local next_random = get_cell_random(cell_x, cell_y, seed + 63001)
    local kind = next_random()
    if kind < 0.07 and not in_wall_x and not in_wall_y then
        local center = maze_wall + (maze_cell - maze_wall) / 2
        local dx = p.x % maze_cell - center
        local dy = p.y % maze_cell - center
        if dx * dx + dy * dy < 20 then
            add_water(data, p, 'water')
            return
        end
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, 'stone-path'))
    if place_wagon(data, adjusted_zones) then
        return
    end
    if kind > 0.9 and Math.random(1, 60) == 1 then
        spawn_treasure(data, p, 'iron-chest')
    elseif kind > 0.7 and kind < 0.85 and Math.random(1, 80) == 1 then
        spawn_turret(entities, p, Math.random(1, 8) == 1 and 3 or 4)
    elseif Math.random(1, 380) == 1 then
        spawn_zone_worm(entities, p)
    elseif Math.random(1, 2400) == 1 then
        data.markets[#data.markets + 1] = p
    elseif Math.random(1, 700) == 1 then
        add_oil(data, p)
    end
end

local function zone_fractures_1(x, y, data, void_or_lab, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities

    if place_trail(p, data, adjusted_zones, 10, 'dry-dirt') then
        return
    end

    local crack = Math.abs(seasonal_noise('small_caves', p, seed, 64001))
    local branch = Math.abs(seasonal_noise('cave_rivers', p, seed, 64002))
    local bridge = seasonal_noise('no_rocks_2', p, seed, 64003) > 0.25
    if (crack < 0.035 or branch < 0.022) and not bridge then
        add_tile(data, p, void_or_lab)
        return
    end

    if crack < 0.14 or branch < 0.075 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'nuclear-ground'))
        if Math.random(1, 170) == 1 then
            spawn_zone_worm(entities, p)
        elseif Math.random(1, 600) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        elseif Math.random(1, 700) == 1 then
            add_oil(data, p)
        end
        return
    end

    if seasonal_noise('cave_ponds', p, seed, 64004) > 0.72 then
        add_water(data, p, 'water')
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, 'red-desert-1'))
    if Math.random(1, 10) <= 5 then
        spawn_zone_rock(entities, p, adjusted_zones)
    elseif Math.random(1, 500) == 1 then
        spawn_zone_worm(entities, p)
    elseif Math.random(1, 3000) == 1 then
        data.markets[#data.markets + 1] = p
    end
end

local function zone_vortex_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local entities = data.entities
    local cell_x = Math.floor(p.x / vortex_size)
    local cell_y = Math.floor(p.y / vortex_size)
    local next_random = get_cell_random(cell_x, cell_y, data.seed)
    local dx = p.x - (cell_x + 0.5) * vortex_size
    local dy = p.y - (cell_y + 0.5) * vortex_size
    local distance = Math.sqrt(dx * dx + dy * dy) + seasonal_noise('cave_ponds', p, data.seed, 65001) * 2

    if distance < 12 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'refined-concrete'))
        if next_random() < 0.5 then
            if Math.random(1, 24) == 1 then
                data.markets[#data.markets + 1] = p
            end
        elseif Math.random(1, 40) == 1 then
            spawn_treasure(data, p, 'steel-chest')
        elseif Math.random(1, 40) == 1 then
            spawn_turret(entities, p, 4)
        end
        return
    end

    if distance > vortex_size * 0.49 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'sand-3'))
        if Math.random(1, 3) == 1 then
            spawn_zone_rock(entities, p, adjusted_zones)
        elseif Math.random(1, 300) == 1 then
            spawn_zone_worm(entities, p)
        end
        return
    end

    next_random()
    local arms = Math.floor(next_random() * 3) + 2
    local direction = next_random() < 0.5 and 1 or -1
    local arm = (math.atan2(dy, dx) / (2 * Math.pi) * arms * direction + distance / 52) % 1

    if arm < 0.42 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-7'))
        if Math.random(1, 4) > 1 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
        return
    end

    if arm > 0.6 and arm < 0.74 and distance < vortex_size * 0.44 then
        add_water(data, p, arm > 0.64 and arm < 0.7 and 'water' or 'water-shallow')
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, 'sand-2'))
    if place_wagon(data, adjusted_zones) then
        return
    end
    if Math.random(1, 230) == 1 then
        spawn_zone_worm(entities, p)
    elseif Math.random(1, 1500) == 1 then
        add_oil(data, p)
    elseif Math.random(1, 40) == 1 then
        add_entity(data, p, 'dry-tree')
    end
end

local function zone_pillars_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local entities = data.entities
    local cell_x = Math.floor(p.x / pillar_size)
    local cell_y = Math.floor(p.y / pillar_size)
    local next_random = get_cell_random(cell_x, cell_y, data.seed)
    local radius = 5 + next_random() * 6
    local space = pillar_size / 2 - radius - 1
    local dx = p.x - (cell_x + 0.5) * pillar_size - (next_random() * 2 - 1) * space
    local dy = p.y - (cell_y + 0.5) * pillar_size - (next_random() * 2 - 1) * space
    local distance = Math.sqrt(dx * dx + dy * dy)

    if distance < radius then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-7'))
        if next_random() > 0.93 and distance < radius - 3 then
            if Math.random(1, 24) == 1 then
                spawn_treasure(data, p, 'steel-chest')
            end
            return
        end
        spawn_zone_rock(entities, p, adjusted_zones)
        return
    end

    local floor = seasonal_noise('cave_rivers_2', p, data.seed, 66001)
    if floor > 0.45 then
        add_water(data, p, 'water-shallow')
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, floor > 0 and 'red-desert-0' or 'dirt-5'))
    if place_wagon(data, adjusted_zones) then
        return
    end
    if Math.random(1, 240) == 1 then
        spawn_zone_worm(entities, p)
    elseif Math.random(1, 1800) == 1 then
        spawn_turret(entities, p, 4)
    elseif Math.random(1, 2600) == 1 then
        data.markets[#data.markets + 1] = p
    elseif Math.random(1, 2000) == 1 then
        add_oil(data, p)
    elseif Math.random(1, 2000) == 1 then
        Public.spawn_random_buildings(data.buildings, p)
    end
end

local function zone_delta_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities

    if place_trail(p, data, adjusted_zones, 8, 'sand-1') then
        return
    end

    local bend = seasonal_noise('dungeons', p, seed, 67001) * 70
    local stretched = { x = (p.x + bend) * 1.7, y = p.y * 0.45 }
    local channel = Math.abs(seasonal_noise('small_caves', stretched, seed, 67002))

    if channel < 0.055 then
        add_water(data, p, 'deepwater')
        return
    end
    if channel < 0.1 then
        add_water(data, p, 'water-shallow')
        return
    end
    if channel < 0.2 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'sand-3'))
        if Math.random(1, 130) == 1 then
            spawn_zone_worm(entities, p)
        elseif Math.random(1, 1200) == 1 then
            data.markets[#data.markets + 1] = p
        elseif Math.random(1, 30) == 1 then
            add_entity(data, p, 'tree-04')
        end
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, 'grass-2'))
    if Math.random(1, 10) <= 5 then
        spawn_zone_rock(entities, p, adjusted_zones)
    elseif Math.random(1, 700) == 1 then
        spawn_treasure(data, p, 'wooden-chest')
    elseif Math.random(1, 450) == 1 then
        spawn_zone_worm(entities, p)
    elseif Math.random(1, 2500) == 1 then
        add_oil(data, p)
    end
end

local function zone_mines_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities
    local wobble = seasonal_noise('large_caves', p, seed, 68001) * 14
    local py = p.y + wobble
    local row = Math.floor(py / drift_gap)
    local in_row = py % drift_gap
    local shift = get_cell_random(row, 7, seed)() * shaft_gap
    local px = p.x + wobble + shift
    local column = Math.floor(px / shaft_gap)
    local in_column = px % shaft_gap

    local dx = in_column - 4
    local dy = in_row - 4
    local kind = get_cell_random(column, row, seed + 68002)()
    if kind < 0.45 and dx > -4 and dx < 26 and dy > 4 and dy < 24 then
        add_tile(data, p, get_ground_tile(adjusted_zones, kind < 0.12 and 'refined-concrete' or 'dirt-4'))
        if kind < 0.12 then
            if Math.random(1, 60) == 1 then
                spawn_turret(entities, p, 4)
            elseif Math.random(1, 110) == 1 then
                spawn_treasure(data, p, 'steel-chest')
            end
        elseif kind < 0.2 then
            if dx > 6 and dx < 18 and dy > 9 and dy < 19 then
                add_water(data, p, 'water')
            end
        elseif kind < 0.27 then
            if Math.random(1, 80) == 1 then
                add_oil(data, p)
            end
        elseif kind < 0.32 then
            if Math.random(1, 60) == 1 then
                data.markets[#data.markets + 1] = p
            end
        elseif Math.random(1, 28) == 1 then
            spawn_zone_worm(entities, p)
        end
        return
    end

    if in_row < 9 or in_column < 8 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-3'))
        if place_wagon(data, adjusted_zones) then
            return
        end
        if Math.random(1, 260) == 1 then
            spawn_zone_worm(entities, p)
        elseif Math.random(1, 700) == 1 then
            Public.spawn_random_buildings(data.buildings, p)
        elseif Math.random(1, 14) == 1 then
            spawn_zone_rock(entities, p, adjusted_zones)
        end
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-7'))
    if Math.random(1, 10) <= 7 then
        spawn_zone_rock(entities, p, adjusted_zones)
    end
end

local function zone_desert_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities
    local oasis = seasonal_noise('no_rocks', p, seed, 69001)

    if oasis > 0.5 then
        if oasis > 0.66 then
            add_water(data, p, oasis > 0.72 and 'deepwater' or 'water')
            return
        end
        add_tile(data, p, get_ground_tile(adjusted_zones, 'grass-4'))
        if Math.random(1, 7) == 1 then
            add_entity(data, p, 'tree-04')
        elseif Math.random(1, 260) == 1 then
            data.markets[#data.markets + 1] = p
        end
        return
    end

    local outcrop = seasonal_noise('cave_miner_02', p, seed, 69002)
    if outcrop > 0.28 or outcrop < -0.42 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'red-desert-2'))
        if Math.random(1, 4) > 1 then
            spawn_zone_rock(entities, p, adjusted_zones)
        elseif Math.random(1, 500) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        end
        return
    end

    local dune = (p.y + seasonal_noise('large_caves', p, seed, 69003) * 45) % 22
    add_tile(data, p, get_ground_tile(adjusted_zones, dune < 8 and 'sand-1' or (dune < 15 and 'sand-2' or 'sand-3')))
    if place_wagon(data, adjusted_zones) then
        return
    end
    if Math.random(1, 270) == 1 then
        spawn_zone_worm(entities, p)
    elseif Math.random(1, 2000) == 1 then
        add_oil(data, p)
    elseif Math.random(1, 2600) == 1 then
        spawn_turret(entities, p, 4)
    elseif Math.random(1, 1800) == 1 then
        Public.spawn_random_buildings(data.buildings, p)
    elseif Math.random(1, 110) == 1 then
        add_entity(data, p, 'dead-tree-desert')
    end
end

local function zone_broodlands_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities

    if place_trail(p, data, adjusted_zones, 9, 'dirt-5') then
        return
    end

    local colony = seasonal_noise('no_rocks_3', p, seed, 91001)
    if colony > 0.48 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'red-desert-3'))
        if Math.random(1, 110) == 1 then
            entities[#entities + 1] =
            {
                name = spawner_raffle[Math.random(1, #spawner_raffle)],
                position = p,
                force = 'enemy',
                active = false,
                collision = true
            }
        elseif Math.random(1, 65) == 1 then
            spawn_zone_worm(entities, p)
        elseif colony > 0.65 and Math.random(1, 130) == 1 then
            spawn_treasure(data, p, 'steel-chest')
        end
        return
    end

    if colony > 0.36 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-6'))
        if Math.random(1, 80) == 1 then
            spawn_toxic_worm(data, p)
        elseif Math.random(1, 14) == 1 then
            add_entity(data, p, 'dead-dry-hairy-tree')
        end
        return
    end

    if colony < -0.62 then
        add_water(data, p, colony < -0.7 and 'deepwater-green' or 'water-green')
        return
    end

    local burrow = Math.abs(seasonal_noise('cave_rivers', p, seed, 91002))
    if burrow < 0.05 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-4'))
        if Math.random(1, 130) == 1 then
            spawn_zone_worm(entities, p)
        elseif Math.random(1, 900) == 1 then
            add_oil(data, p)
        end
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-7'))
    if Math.random(1, 100) <= 58 then
        spawn_zone_rock(entities, p, adjusted_zones)
    elseif Math.random(1, 1100) == 1 then
        data.markets[#data.markets + 1] = p
    elseif Math.random(1, 700) == 1 then
        Public.spawn_random_buildings(data.buildings, p)
    end
end

local function zone_badlands_1(x, y, data, _, adjusted_zones)
    local p = { x = x, y = y }
    local seed = data.seed
    local entities = data.entities

    if place_trail(p, data, adjusted_zones, 9, 'dry-dirt') then
        return
    end

    local sludge = seasonal_noise('cave_ponds', p, seed, 92001)
    if sludge > 0.62 then
        add_tile(data, p, sludge > 0.72 and 'deepwater-green' or 'water-green')
        return
    end
    if sludge > 0.5 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'nuclear-ground'))
        if Math.random(1, 45) == 1 then
            spawn_toxic_worm(data, p)
        elseif Math.random(1, 110) == 1 then
            add_oil(data, p)
        end
        return
    end

    local ridge = seasonal_noise('no_rocks', p, seed, 92002)
    if ridge > -0.1 and ridge < 0.13 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-7'))
        if Math.random(1, 100) <= 62 then
            spawn_zone_rock(entities, p, adjusted_zones)
        elseif Math.random(1, 600) == 1 then
            spawn_treasure(data, p, 'iron-chest')
        end
        return
    end

    if ridge < -0.5 then
        add_tile(data, p, get_ground_tile(adjusted_zones, 'dirt-5'))
        if Math.random(1, 5) == 1 then
            spawn_scrap(data, p)
        elseif Math.random(1, 150) == 1 then
            spawn_turret(entities, p, 4)
        elseif Math.random(1, 350) == 1 then
            Public.spawn_random_buildings(data.buildings, p)
        end
        return
    end

    add_tile(data, p, get_ground_tile(adjusted_zones, ridge > 0.4 and 'red-desert-3' or 'dry-dirt'))
    if Math.random(1, 240) == 1 then
        spawn_zone_worm(entities, p)
    elseif Math.random(1, 60) == 1 then
        add_entity(data, p, 'dead-tree-desert')
    elseif Math.random(1, 25) == 1 then
        spawn_zone_rock(entities, p, adjusted_zones)
    elseif Math.random(1, 2200) == 1 then
        data.markets[#data.markets + 1] = p
    end
end

return
{
    zone_archipelago_1 = zone_archipelago_1,
    zone_canyon_1 = zone_canyon_1,
    zone_craters_1 = zone_craters_1,
    zone_honeycomb_1 = zone_honeycomb_1,
    zone_terraces_1 = zone_terraces_1,
    zone_labyrinth_1 = zone_labyrinth_1,
    zone_fractures_1 = zone_fractures_1,
    zone_vortex_1 = zone_vortex_1,
    zone_pillars_1 = zone_pillars_1,
    zone_delta_1 = zone_delta_1,
    zone_mines_1 = zone_mines_1,
    zone_desert_1 = zone_desert_1,
    zone_broodlands_1 = zone_broodlands_1,
    zone_badlands_1 = zone_badlands_1
}
