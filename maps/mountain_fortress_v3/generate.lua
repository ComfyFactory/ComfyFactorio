local Event = require 'utils.event'
local Public = require 'maps.mountain_fortress_v3.table'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local RelayStation = require 'maps.mountain_fortress_v3.relay_station'
local Task = require 'utils.task_token'
local WD = require 'modules.wave_defense.table'
local BiterHealthBooster = require 'modules.biter_health_booster_v2'
local SimplexNoise = require 'utils.math.simplex_noise'.d2
local Math = require 'utils.math.math'

local queue_task = Task.queue_task
local tiles_per_call = 12
local total_calls = Math.ceil(1024 / tiles_per_call)
local tiles_step_cost = 4
local entities_step_cost = 8
local starting_chunk_radius = 3
local generate_map = Public.heavy_functions

local winter_mode = false
local wintery_type =
{
    -- ['simple-entity'] = true,
    ['tree'] = true,
    -- ['fish'] = true,
    ['market'] = true,
    -- ['locomotive'] = true,
    -- ['cargo-wagon'] = true
}

-- Simple "loop" that is UPS friendly.
local function get_position(data)
    if data.position then
        data.yv = data.yv + 1
        if data.yv == 32 then
            data.yv = 0
            data.xv = data.xv + 1
        end
    end

    data.position = { x = data.top_x + data.xv, y = data.top_y + data.yv }
end

local function execute_callback_data(data, entity)
    local callback
    if data.callback then
        local c = data.callback.callback
        if c then
            local d = { callback_data = data.callback.data }
            if not d then
                callback = Task.get(c)
                callback(entity)
            else
                callback = Task.get(c)
                callback(entity, d)
            end
        end
        local dc = data.callback.delayed_callback
        if dc then
            local delayed_data =
            {
                entity = entity,
                radius = 6,
                type = { 'simple-entity', 'tree' }
            }
            Task.set_timeout_in_ticks(200, dc, delayed_data)
        end
    end
end

local function convert_position(pos)
    if not pos then
        return pos
    end
    return Orient.to_world(pos)
end

local function convert_generation_positions(data)
    if not Orient.is_horizontal() then
        return
    end
    for _, t in pairs(data.tiles) do
        t.position = convert_position(t.position)
    end
    for _, t in pairs(data.hidden_tiles) do
        t.position = convert_position(t.position)
    end
    for _, e in pairs(data.entities) do
        e.position = convert_position(e.position)
    end
    for _, e in pairs(data.rocks) do
        e.position = convert_position(e.position)
    end
    for _, e in pairs(data.buildings) do
        e.position = convert_position(e.position)
    end
    for _, d in pairs(data.decoratives) do
        d.position = convert_position(d.position)
    end
    for i, m in pairs(data.markets) do
        data.markets[i] = convert_position(m)
    end
    for _, t in pairs(data.treasure) do
        t.position = convert_position(t.position)
    end
end

local dirt = { 'brown-hairy-grass', 'brown-carpet-grass', 'brown-asterisk', 'small-rock', 'tiny-rock' }
local sand = { 'green-desert-bush', 'red-desert-bush', 'brown-fluff-dry', 'small-sand-rock' }
local snow = { 'lithium-iceberg-tiny', 'tiny-rock' }
local lichen = { 'white-carpet-grass', 'wispy-lichen', 'green-cup' }

local palettes =
{
    grass = { 'green-hairy-grass', 'green-carpet-grass', 'green-small-grass', 'green-bush-mini', 'green-asterisk' },
    dirt = dirt,
    sand = sand,
    ['dry-dirt'] = dirt,
    ['nuclear-ground'] = { 'small-rock', 'tiny-rock' },
    ['red-desert-0'] = sand,
    ['red-desert-1'] = sand,
    ['red-desert-2'] = sand,
    ['red-desert-3'] = sand,
    snow = snow,
    ice = snow,
    ['ice-platform'] = false,
    volcanic = { 'v-brown-hairy-grass', 'v-brown-carpet-grass', 'small-volcanic-rock', 'tiny-volcanic-rock' },
    fulgoran = { 'fulgoran-ruin-tiny', 'small-fulgoran-gravewort', 'urchin-cactus' },
    lowland = lichen,
    midland = lichen,
    highland = { 'pale-lettuce-lichen-1x1', 'curly-roots-grey', 'tiny-rock' }
}

local function append_ground_decoratives(data)
    local surface = data.surface
    local decoratives = data.decoratives
    local seed = data.seed
    local chunk_x = data.top_x / 32
    local chunk_y = data.top_y / 32
    local random = game.create_random_generator((seed + chunk_x * 73856093 + chunk_y * 19349663) % 4294967296)

    for offset_x = 0, 31, 4 do
        for offset_y = 0, 31, 4 do
            local x = data.top_x + offset_x + random(0, 3)
            local y = data.top_y + offset_y + random(0, 3)
            if SimplexNoise(x * 0.07, y * 0.07, seed) > -0.2 then
                local tile_name = surface.get_tile(x, y).name
                local palette = palettes[tile_name]
                if palette == nil then
                    palette = palettes[tile_name:match('^([^-]+)-')]
                end
                if palette then
                    local name = palette[random(1, #palette)]
                    if prototypes.decorative[name] then
                        decoratives[#decoratives + 1] = { name = name, position = { x = x + 0.5, y = y + 0.5 }, amount = 1 }
                    end
                end
            end
        end
    end
end

local function do_tile_inner(tiles, tile, pos)
    if type(tile) == 'string' then
        tiles[#tiles + 1] = { name = tile, position = pos }
    end
end

local function do_row(row, data, shape)
    local y = data.top_y + row
    local top_x = data.top_x
    local tiles = data.tiles

    data.y = y

    for x = top_x, top_x + 31 do
        data.x = x
        local pos = { data.x, data.y }

        get_position(data)

        -- local coords need to be 'centered' to allow for correct rotation and scaling.
        local tile = shape(data)
        if data.xv == 0 and data.yv == 0 and tile == nil and #data.tiles == 0 and #data.entities == 0 then
            data.position = { x = data.top_x, y = data.top_y }
            tile = shape(data)
        end

        if type(tile) == 'table' then
            do_tile_inner(tiles, tile.tile, pos)

            local hidden_tile = tile.hidden_tile
            if hidden_tile then
                data.hidden_tiles[#data.hidden_tiles + 1] = { tile = hidden_tile, position = pos }
            end

            local entities = tile.entities
            if entities then
                for _, entity in ipairs(entities) do
                    if not entity.position then
                        entity.position = pos
                    end
                    data.entities[#data.entities + 1] = entity
                end
            end

            local buildings = tile.buildings
            if buildings then
                for _, entity in ipairs(buildings) do
                    if not entity.position then
                        entity.position = pos
                    end
                    data.buildings[#data.buildings + 1] = entity
                end
            end

            local decoratives = tile.decoratives
            if decoratives then
                for _, decorative in ipairs(decoratives) do
                    if not decorative.position then
                        decorative.position = pos
                    end
                    data.decoratives[#data.decoratives + 1] = decorative
                end
            end

            local markets = tile.markets
            if markets then
                for _, t in ipairs(markets) do
                    if not t.position then
                        t.position = pos
                    end
                    data.markets[#data.markets + 1] = t
                end
            end

            local treasure = tile.treasure
            if treasure then
                for _, t in ipairs(treasure) do
                    if not t.position then
                        t.position = pos
                    end
                    data.treasure[#data.treasure + 1] = t
                end
            end
        else
            do_tile_inner(tiles, tile, pos)
        end
    end
end

local function do_place_treasure(data)
    local surface = data.surface
    if not surface or not surface.valid then
        return
    end
    local treasure = data.treasure

    if #treasure == 0 then
        return
    end

    for _, e in ipairs(data.treasure) do
        if Math.random(1, 6) == 1 then
            e.chest = 'iron-chest'
        end
        if
            surface.count_entities_filtered
            {
                area = { { e.position.x - 2, e.position.y - 2 }, { e.position.x + 2, e.position.y + 2 } },
                name = 'market',
                limit = 1
            } == 0
        then
            Public.add_loot(surface, e.position, e.chest, nil, e.zone)
        else
            Public.add_loot(surface, e.position, e.chest, true, e.zone)
        end
    end
end

local function do_place_markets(data)
    local markets = data.markets
    local surface = data.surface
    if not surface or not surface.valid then
        return
    end

    local force = game.forces.player

    if #markets == 0 then
        return
    end

    local pos = markets[Math.random(1, #markets)]
    if
        surface.count_entities_filtered
        {
            area = { { pos.x - 96, pos.y - 96 }, { pos.x + 96, pos.y + 96 } },
            name = 'market',
            limit = 1
        } == 0
    then
        local market = Public.mountain_market(surface, pos, Math.abs(Orient.progression(pos)) * 0.004)
        market.destructible = false
        force.add_chart_tag(
            surface,
            {
                icon = { type = 'entity', name = 'market' },
                position = market.position,
                text = ' '
            }
        )
    end
end

local function do_place_tiles(data)
    local surface = data.surface
    if not surface or not surface.valid then
        return
    end

    surface.set_tiles(data.tiles)
end

local function do_place_hidden_tiles(data)
    local surface = data.surface
    if not surface or not surface.valid then
        return
    end
    surface.set_tiles(data.hidden_tiles)
end

local function do_place_decoratives(data)
    local surface = data.surface
    if not surface or not surface.valid then
        return
    end
    if data.seed then
        append_ground_decoratives(data)
    end

    local dec = data.decoratives
    if #dec > 0 then
        surface.create_decoratives({ check_collision = true, decoratives = dec })
    end
end

local function do_place_buildings(data)
    local surface = data.surface
    if not surface or not surface.valid then
        return
    end
    local quality = Public.get_stateful('quality_buildings') or 'normal'
    if not Public.has_correct_quality_unlocked(quality) then
        quality = 'normal'
    end
    -- local force = game.forces.player
    local entity
    for _, e in ipairs(data.buildings) do
        if e.e_type then
            local p = e.position
            if
                surface.count_entities_filtered
                {
                    area = { { p.x - 32, p.y - 32 }, { p.x + 32, p.y + 32 } },
                    type = e.e_type,
                    limit = 1
                } == 0
            then
                e.quality = quality
                e.create_build_effect_smoke = false
                entity = surface.create_entity(e)
                if entity and entity.valid then
                    entity.custom_status = { diode = defines.entity_status_diode.green, label = { 'mtn_v3_map.free_resource_building' } }
                    -- force.add_chart_tag(
                    --     surface,
                    --     {
                    --         icon = { type = 'entity', name = entity.name },
                    --         position = entity.position,
                    --         text = ' '
                    --     }
                    -- )
                    if e.direction then
                        entity.direction = e.direction
                    end
                    if e.force then
                        entity.force = e.force
                    end
                    execute_callback_data(e, entity)
                end
            end
        end
    end
end

local function wintery(ent, extra_lights)
    if not winter_mode then
        return false
    end
    local colors = { { 255, 0, 0 }, { 0, 255, 0 }, { 0, 0, 255 } }
    local function add_light(e)
        local color = colors[Math.random(1, 3)]
        local scale = extra_lights or 1
        rendering.draw_light(
            {
                sprite = 'utility/light_small',
                orientation = 1,
                scale = scale,
                intensity = 1,
                minimum_darkness = 0,
                oriented = false,
                color = color,
                target = { entity = e, offset = { 0, -0.5 } },
                surface = e.surface
            }
        )
    end
    if not (ent and ent.valid) then
        return
    end
    if wintery_type[ent.type] then
        if ent.type == 'simple-entity' then
            if Math.random(1, 64) == 1 then
                return add_light(ent)
            end
        else
            if Math.random(1, 4) == 1 then
                return add_light(ent)
            end
        end
    end
    return true
end
local function do_place_rocks(data)
    local surface = data.surface
    if not surface or not surface.valid then
        return
    end
    for _, e in pairs(data.rocks) do
        surface.create_entity(e)
    end
end

local function place_map_entity(surface, e)
    local proto = prototypes.entity[e.name]
    if proto and proto.type == 'segmented-unit' then
        local unit = surface.create_segmented_unit({ name = e.name, position = e.position, force = e.force })
        if not (unit and unit.valid) then
            return
        end
        local segment = unit.segments[1]
        if segment and segment.entity and segment.entity.valid then
            return segment.entity
        end
        return
    end
    return surface.create_entity(e)
end

local function do_place_entities(data)
    local surface = data.surface
    if not surface or not surface.valid then
        return
    end
    local entity
    for _, e in pairs(data.entities) do
        if e.collision and e.name then
            if surface.can_place_entity(e) then
                e.create_build_effect_smoke = false
                entity = place_map_entity(surface, e)
                if entity then
                    if e.note then -- flamethrower-turret and artillery-turret are at default health, only gun-turret is modified
                        local modified_unit_health = WD.get('modified_unit_health')
                        local final_health = Math.round(modified_unit_health.current_value * 0.5, 3)
                        if final_health < 1 then
                            final_health = 1
                        end
                        BiterHealthBooster.add_unit(entity, final_health)
                    end
                    wintery(entity)
                    if e.direction then
                        entity.direction = e.direction
                    end
                    if e.tick_grown ~= nil then
                        entity.tick_grown = e.tick_grown
                    end
                    if e.corpse_expires ~= nil then
                        entity.corpse_expires = e.corpse_expires
                    end
                    if e.force then
                        entity.force = e.force
                    end
                    if e.amount then
                        entity.amount = e.amount
                    end
                    if e.active ~= nil then
                        entity.disabled_by_script = not e.active
                    end
                    execute_callback_data(e, entity)
                end
            end
        else
            if e.name then
                e.create_build_effect_smoke = false
                entity = place_map_entity(surface, e)
                if entity then
                    if e.note then -- small-worm-turret, medium-worm-turret, big-worm-turret, behemoth-worm-turret
                        local modified_unit_health = WD.get('modified_unit_health')
                        local unit_settings = WD.get('unit_settings')
                        local final_health = Math.round(modified_unit_health.current_value * (unit_settings.scale_worms_by_health[entity.name] or 1), 3)
                        if final_health < 1 then
                            final_health = 1
                        end
                        BiterHealthBooster.add_unit(entity, final_health)
                    end
                    wintery(entity)
                    if e.direction then
                        entity.direction = e.direction
                    end
                    if e.tick_grown ~= nil then
                        entity.tick_grown = e.tick_grown
                    end
                    if e.corpse_expires ~= nil then
                        entity.corpse_expires = e.corpse_expires
                    end
                    if e.force then
                        entity.force = e.force
                    end
                    if e.amount then
                        entity.amount = e.amount
                    end
                    if e.active ~= nil then
                        entity.disabled_by_script = not e.active
                    end
                    execute_callback_data(e, entity)
                end
            end
        end
    end
end

local function run_chart_update(data)
    local x = data.top_x / 32
    local y = data.top_y / 32
    local surface = data.surface
    if not surface or not surface.valid then
        return
    end
    if game.forces.player.is_chunk_charted(surface, { x, y }) then
        -- Don't use full area, otherwise adjacent chunks get charted
        game.forces.player.chart(
            surface,
            {
                { data.top_x, data.top_y },
                { data.top_x + 1, data.top_y + 1 }
            }
        )
    end
end

local function chart_border(data)
    if data.border_chart_area then
        game.forces.player.chart(data.surface, data.border_chart_area)
        data.border_chart_area = nil
    end
end

local function map_gen_action(data)
    if data.relay_generation and data.relay_generation ~= RelayStation.surface_generation(data.surface) then return false end
    local state = data.y

    if state < 32 then
        local shape = generate_map
        if shape == nil then
            return false
        end

        if not data.surface.valid then
            return
        end

        local count = tiles_per_call

        local y = state + data.top_y
        local x = data.x

        local max_x = data.top_x + 32

        data.y = y

        repeat
            count = count - 1
            get_position(data)
            local tile = shape(data)
            if data.xv == 0 and data.yv == 0 and tile == nil and #data.tiles == 0 and #data.entities == 0 then
                data.position = { x = data.top_x, y = data.top_y }
                shape(data)
            end

            x = x + 1

            if x == max_x then
                y = y + 1
                if y == data.top_y + 32 then
                    break
                end
                x = data.top_x
                data.y = y
            end

            data.x = x
        until count == 0

        data.y = y - data.top_y
        return true
    elseif state == 32 then
        chart_border(data)
        convert_generation_positions(data)
        do_place_tiles(data)
        data.y = 33
        return true, tiles_step_cost
    elseif state == 33 then
        data.y = 34
        return true
    elseif state == 34 then
        do_place_hidden_tiles(data)
        data.y = 35
        return true
    elseif state == 35 then
        do_place_rocks(data)
        data.y = 36
        return true
    elseif state == 36 then
        do_place_entities(data)
        data.y = 37
        return true, entities_step_cost
    elseif state == 37 then
        do_place_buildings(data)
        data.y = 38
        return true
    elseif state == 38 then
        do_place_markets(data)
        data.y = 39
        return true
    elseif state == 39 then
        do_place_treasure(data)
        data.y = 40
        return true
    elseif state == 40 then
        do_place_decoratives(data)
        data.y = 41
        return true
    elseif state == 41 then
        run_chart_update(data)
        RelayStation.chunk_ready(data.surface, data.area.left_top, data.relay_generation)
        return false
    end
end

local map_gen_action_token = Task.register(function (data)
    if not data.starting_chunk then
        return map_gen_action(data)
    end
end)

function Public.prepare_starting_chunks(surface, position)
    local radius = starting_chunk_radius
    surface.request_to_generate_chunks(position, radius)
    surface.force_generate_chunk_requests()

    local center_x = Math.floor(position.x / 32)
    local center_y = Math.floor(position.y / 32)
    local generation = RelayStation.surface_generation(surface)
    local chunks = {}
    local queued = {}
    for _, data in ipairs(Task.get_queue_tasks(map_gen_action_token)) do
        if data.surface == surface and Math.abs(data.top_x / 32 - center_x) <= radius and Math.abs(data.top_y / 32 - center_y) <= radius then
            data.starting_chunk = true
            data.relay_generation = generation
            chunks[#chunks + 1] = data
            queued[data.top_x .. ':' .. data.top_y] = true
        end
    end
    for cx = center_x - radius, center_x + radius do
        for cy = center_y - radius, center_y + radius do
            local top_x, top_y = cx * 32, cy * 32
            if not queued[top_x .. ':' .. top_y] and surface.is_chunk_generated({ cx, cy }) then
                chunks[#chunks + 1] =
                {
                    yv = -0,
                    xv = 0,
                    y = 0,
                    starting_chunk = true,
                    relay_generation = generation,
                    x = top_x,
                    area = { left_top = { x = top_x, y = top_y }, right_bottom = { x = top_x + 32, y = top_y + 32 } },
                    top_x = top_x,
                    top_y = top_y,
                    surface = surface,
                    tiles = {},
                    hidden_tiles = {},
                    entities = {},
                    rocks = {},
                    buildings = {},
                    decoratives = {},
                    markets = {},
                    treasure = {}
                }
            end
        end
    end
    return chunks
end

function Public.advance_starting_chunks(chunks)
    if not chunks or #chunks == 0 then
        return true
    end

    local chunk = table.remove(chunks, 1)
    while map_gen_action(chunk) do end
    return #chunks == 0
end

--- Adds generation of a Chunk of the map to the queue
-- @param event <table> the event table from on_chunk_generated
local function schedule_chunk(event)
    local surface = event.surface
    if surface.name == 'init' then return end
    local shape = generate_map

    if event.tick < 1 then
        return
    end

    if not surface.valid then
        return
    end

    if not shape then
        return
    end

    local generation = RelayStation.surface_generation(surface)
    if not generation and surface.index == Public.get('active_surface_index') then
        return
    end

    local area = event.area

    local data =
    {
        yv = -0,
        xv = 0,
        y = 0,
        relay_generation = generation,
        x = area.left_top.x,
        area = area,
        top_x = area.left_top.x,
        top_y = area.left_top.y,
        surface = surface,
        tiles = {},
        hidden_tiles = {},
        entities = {},
        rocks = {},
        buildings = {},
        decoratives = {},
        markets = {},
        treasure = {}
    }

    if not data.surface or not data.surface.valid then
        return
    end

    queue_task(map_gen_action_token, data, total_calls)
end

--- Generates a Chunk of map when called
-- @param event <table> the event table from on_chunk_generated
local function force_do_chunk(event)
    local surface = event.surface
    if surface.name == 'init' then return end
    local shape = generate_map

    if not surface.valid then
        return
    end

    if not shape then
        return
    end

    local generation = RelayStation.surface_generation(surface)
    if not generation and surface.index == Public.get('active_surface_index') then
        return
    end

    local area = event.area

    local data =
    {
        yv = -0,
        xv = 0,
        relay_generation = generation,
        area = area,
        top_x = area.left_top.x,
        top_y = area.left_top.y,
        surface = surface,
        tiles = {},
        hidden_tiles = {},
        entities = {},
        rocks = {},
        buildings = {},
        decoratives = {},
        markets = {},
        treasure = {}
    }

    if not data.surface.valid then
        return
    end

    for row = 0, 31 do
        do_row(row, data, shape)
    end

    chart_border(data)
    convert_generation_positions(data)
    do_place_tiles(data)
    do_place_hidden_tiles(data)
    do_place_rocks(data)
    do_place_entities(data)
    do_place_buildings(data)
    do_place_markets(data)
    do_place_treasure(data)
    do_place_decoratives(data)
    RelayStation.chunk_ready(data.surface, data.area.left_top, data.relay_generation)
end

function Public.recover_relay_chunks(surface, generation, probe)
    if Public.get('stop_chunk') or Public.get('final_battle') then return false end
    if not surface.get_chunks then return false end
    if probe then return true end
    local pending = {}
    for _, data in pairs(Task.get_queue_tasks(map_gen_action_token)) do
        if data.surface and data.surface.index == surface.index then
            local top = data.area.left_top
            pending[Math.floor(top.x / 32) .. ':' .. Math.floor(top.y / 32)] = true
        end
    end
    for chunk in surface.get_chunks() do
        if not pending[chunk.x .. ':' .. chunk.y] and surface.is_chunk_generated(chunk) then
            RelayStation.chunk_ready(surface, { x = chunk.x * 32, y = chunk.y * 32 }, generation)
        end
    end
    return true
end

local function on_chunk(event)
    local final_battle = Public.get('final_battle')
    if final_battle then
        return
    end
    -- local current_task = Public.get('current_task')
    -- if not current_task or not current_task.done then
    --     return
    -- end

    local force_chunk = Public.get('force_chunk')
    local stop_chunk = Public.get('stop_chunk')
    if stop_chunk then
        return
    end

    local surface = event.surface
    local active_surface_index = Public.get('active_surface_index')
    if surface.planet and surface.index ~= active_surface_index then
        return
    end

    local left = event.area.left_top
    local right = event.area.right_bottom
    if not Orient.in_map_width(left)
        and not Orient.in_map_width({ x = right.x - 1, y = left.y })
        and not Orient.in_map_width({ x = left.x, y = right.y - 1 })
        and not Orient.in_map_width({ x = right.x - 1, y = right.y - 1 })
    then
        return
    end

    if force_chunk then
        force_do_chunk(event)
    else
        schedule_chunk(event)
    end
end

function Public.get_pending_chunks(surface)
    local pending = {}
    for _, data in pairs(Task.get_queue_tasks(map_gen_action_token)) do
        if data.surface == surface then
            pending[data.top_x / 32 .. ':' .. data.top_y / 32] = true
        end
    end
    return pending
end

function Public.prepare_view(surface, area, pending)
    local force = game.forces.player
    local stop_chunk = Public.get('stop_chunk')
    local final_battle = Public.get('final_battle')
    local can_request = not stop_chunk and not final_battle
    local ready = true
    for x = Math.floor(area.left_top.x / 32), Math.floor(area.right_bottom.x / 32) do
        for y = Math.floor(area.left_top.y / 32), Math.floor(area.right_bottom.y / 32) do
            if not surface.is_chunk_generated({ x, y }) then
                ready = false
                if can_request then
                    surface.request_to_generate_chunks({ x = x * 32 + 16, y = y * 32 + 16 }, 0)
                end
            elseif pending[x .. ':' .. y] then
                ready = false
            elseif not force.is_chunk_charted(surface, { x, y }) then
                ready = false
                force.chart(surface, { { x * 32, y * 32 }, { x * 32 + 31, y * 32 + 31 } })
            end
        end
    end
    return ready
end

Event.add(defines.events.on_chunk_generated, on_chunk)

Public.wintery = wintery

return Public
