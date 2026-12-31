local Public = {}

local Event = require 'utils.event'
local ICW = require 'maps.mountain_fortress_v3.icw.table'
local WPT = require 'maps.mountain_fortress_v3.table'
local Task = require 'utils.task_token'
local Gui = require 'utils.gui'
local SpamProtection = require 'utils.spam_protection'
local Core = require 'utils.core'
local LinkedChests = require 'maps.mountain_fortress_v3.icw.linked_chests'
local Math = require 'utils.math.math'

local Orient = require 'maps.mountain_fortress_v3.orientation'

local deep_copy = table.deep_copy
local advance_train_reconstruction

local out_of_map_tile = 'out-of-map'

local room_columns_per_step = 10
local room_generation_timeout = 600
local fallout_width = 64
local fallout_debris = {}
local chunk_reveal_token
local reconstruct_all_trains

local construct_train_token =
    Task.register(
        function (event)
            local icw = event.icw
            if icw ~= ICW.get() then
                return
            end
            if event.batch and event.batch == icw.reconstruction then
                advance_train_reconstruction(icw, event)
            end
        end
    )

local clear_old_surfaces_token =
    Task.register(
        function ()
            local icw = ICW.get()
            local surfaces_in_use = {}

            for _, wagon in pairs(icw.wagons) do
                if wagon.surface and wagon.surface.valid then
                    surfaces_in_use[wagon.surface.index] = true
                end
            end

            for _, train in pairs(icw.trains) do
                if train.surface and train.surface.valid then
                    surfaces_in_use[train.surface.index] = true
                end
            end

            local new_surfaces = {}
            for _, surface in pairs(icw.surfaces) do
                if surface and surface.valid then
                    local is_in_use = surfaces_in_use[surface.index]
                    local is_default = icw.default_surface and surface.name == WPT.get_planet()

                    if not is_in_use and not is_default then
                        game.delete_surface(surface)
                    else
                        new_surfaces[#new_surfaces + 1] = surface
                    end
                end
            end
            icw.surfaces = new_surfaces
        end
    )

chunk_reveal_token =
    Task.register(
        function (event)
            local surface_index = event.surface_index
            local surface = game.get_surface(surface_index)
            if not surface or not surface.valid then
                return
            end
            for _, wagon in pairs(ICW.get('wagons')) do
                if wagon.surface == surface then
                    local area = wagon.area
                    game.forces.player.chart(surface, { { area.left_top.x - 80, area.left_top.y - 80 }, { area.right_bottom.x + 80, area.right_bottom.y + 80 } })
                end
            end
        end
    )

for x = fallout_width * -1 - 80, fallout_width + 80, 1 do
    if x < -80 or x > 80 then
        for y = fallout_width * -1 - 80, fallout_width + 80, 1 do
            local position = { x = x, y = y }
            local fallout = Math.sqrt(position.x ^ 2 + position.y ^ 2)
            if fallout > fallout_width then
                fallout_debris[#fallout_debris + 1] = { position.x, position.y }
            end
        end
    end
end
local size_of_debris = #fallout_debris

local function get_offset(icw, surface, offset)
    if not icw.default_surface then
        return { x = 70, y = 0 }
    end
    local position =
    {
        x = 2030 + offset,
        y = 0
    }
    if Orient.is_horizontal() then
        position.y = 2000
    end

    Task.set_timeout_in_ticks(10, chunk_reveal_token, { surface_index = surface.index })

    return position
end

local add_chests_to_wagon_token =
    Task.register(
        function (data)
            local wagon = data.wagon
            local surface = data.surface
            local position1 = { wagon.area.left_top.x + 4, wagon.area.left_top.y + 1 }
            local position2 = { wagon.area.right_bottom.x - 5, wagon.area.left_top.y + 1 }
            local position3 = { wagon.area.left_top.x + 4, wagon.area.right_bottom.y - 2 }
            local position4 = { wagon.area.right_bottom.x - 5, wagon.area.right_bottom.y - 2 }

            if not wagon.entity or not wagon.entity.valid then
                return
            end

            local positions =
            {
                { position1, 0, '_1' },
                { position1, -1, '_2' },
                { position1, -2, '_3' },
                { position1, -3, '_4' },
                { position2, 0, '_5' },
                { position2, 1, '_6' },
                { position2, 2, '_7' },
                { position2, 3, '_8' },
                { position3, 0, '_9' },
                { position3, -1, '_10' },
                { position3, -2, '_11' },
                { position3, -3, '_12' },
                { position4, 0, '_13' },
                { position4, 1, '_14' },
                { position4, 2, '_15' },
                { position4, 3, '_16' }
            }

            for _, pos_data in ipairs(positions) do
                local base_pos, offset, suffix = table.unpack(pos_data)
                local chest = LinkedChests.add(surface, { base_pos[1] + offset, base_pos[2] }, 'player', 'wagon_' .. wagon.entity.unit_number .. suffix, true)
                chest.destructible = false
                chest.minable_flag = false
            end
        end
    )

reconstruct_all_trains =
    Task.register(
        function ()
            local icw = ICW.get()
            if not icw.reconstruction_pending then
                return
            end
            icw.reconstruction_pending = false
            Public.reconstruct_all_trains()
        end
    )

-- local ICW = require 'maps.mountain_fortress_v3.icw.functions'
-- local icw_table = require 'maps.mountain_fortress_v3.icw.table'.get()
-- ICW.reconstruct_all_trains()

local remove_non_migrated_doors_token =
    Task.register(
        function (data)
            local icw = data.icw
            for _, unit_data in pairs(icw.wagons) do
                if not unit_data.migrated then
                    for _, door in pairs(unit_data.doors) do
                        if door and door.valid then
                            door.destroy()
                        end
                    end
                end
            end
        end
    )

local function get_tile_name()
    -- local main_tile_name = 'tutorial-grid'
    -- local main_tile_name = 'stone-path'
    -- local starting_planet = WPT.get_planet()
    -- if starting_planet == 'nauvis' or starting_planet == 'fortress' then
    --     return 'black-refined-concrete'
    -- elseif starting_planet == 'fulgora' then
    --     return 'black-refined-concrete'
    -- end

    return 'refined-concrete'
end

local path_tile_name = 'black-refined-concrete'
local pond_edge_tile_name = 'stone-path'

local function has_wagon_id(carriages, id)
    for _, wagon in pairs(carriages) do
        if wagon.unit_number == id then
            return true
        end
    end
    return false
end

local function clear_saved_carriages(icw, unit_number)
    local layouts = icw.carriages
    if layouts then
        for index = #layouts, 1, -1 do
            if has_wagon_id(layouts[index].carriages, unit_number) then
                table.remove(layouts, index)
            end
        end
    end
end

function Public.request_reconstruction()
    local icw = ICW.get()
    if icw.reconstruction then
        icw.reconstruction_requested = true
        return
    end
    if icw.reconstruction_pending then
        return
    end
    icw.reconstruction_pending = true
    Task.set_timeout_in_ticks(5, reconstruct_all_trains, {})
end

local function validate_entity(entity)
    if not entity then
        return false
    end
    if not entity.valid then
        return false
    end
    return true
end

local function kick_players_from_surface(wagon)
    if not validate_entity(wagon.surface) then
        return print('Surface was not valid.')
    end
    if not wagon.entity or not wagon.entity.valid then
        local main_surface = wagon.surface
        if validate_entity(main_surface) then
            for _, e in pairs(wagon.surface.find_entities_filtered({ area = wagon.area, name = 'character' })) do
                if validate_entity(e) and e.name == 'character' and e.player then
                    local spawn = game.forces.player.get_spawn_position(main_surface)
                    WPT.teleport_player(e.player, main_surface.find_non_colliding_position('character', spawn, 32, 0.5) or spawn, main_surface)
                end
            end
        end
        return print('Wagon entity was not valid.')
    end

    for _, e in pairs(wagon.surface.find_entities_filtered({ area = wagon.area, name = 'character' })) do
        if validate_entity(e) and e.name == 'character' and e.player then
            local p = wagon.entity.surface.find_non_colliding_position('character', wagon.entity.position, 128, 0.5)
            if p then
                WPT.teleport_player(e.player, p, wagon.entity.surface)
            else
                WPT.teleport_player(e.player, wagon.entity.position, wagon.entity.surface)
            end
        end
    end
end

-- This function broke whenever a player tried to connect a wagon - sent them straight to the void and instantly killed them.
--[[
local function kick_players_out_of_vehicles(wagon)
    for _, player in pairs(game.connected_players) do
        local character = player.character
        if character and character.valid and character.driving then
            if wagon.surface == player.physical_surface then
                character.driving = false
            end
        end
    end
end
]]
local function teleport_char(position, destination_area, wagon)
    if not wagon.surface or not wagon.surface.valid then
        return
    end
    for _, e in pairs(wagon.surface.find_entities_filtered({ name = 'character', area = wagon.area })) do
        local player = e.player
        if player then
            position[player.index] =
            {
                player.physical_position.x + (destination_area.left_top.x - wagon.area.left_top.x),
                player.physical_position.y + (destination_area.left_top.y - wagon.area.left_top.y)
            }
            WPT.teleport_player(player, { 0, 0 }, game.surfaces.fortress)
        end
    end
end

local function connect_power_pole(entity, wagon_area_left_top_y)
    local surface = entity.surface
    local max_wire_distance = prototypes.entity[entity.name].get_max_wire_distance()
    local area =
    {
        { entity.position.x - max_wire_distance, entity.position.y - max_wire_distance },
        { entity.position.x + max_wire_distance, entity.position.y - 1 }
    }
    for _, pole in pairs(surface.find_entities_filtered({ area = area, name = entity.name })) do
        if pole.position.y < wagon_area_left_top_y then
            local source_wire = entity.get_wire_connector(defines.wire_connector_id.pole_copper, false)
            local target_wire = pole.get_wire_connector(defines.wire_connector_id.pole_copper, false)
            if source_wire and target_wire then
                source_wire.connect_to(target_wire, false, defines.wire_origin.script)
            end
            return
        end
    end
end

local function equal_fluid(source_tank, target_tank)
    if not source_tank.valid then
        return
    end
    if not target_tank.valid then
        return
    end

    local source_fluid = source_tank.get_fluid(1)
    if not source_fluid then
        return
    end

    local target_fluid = target_tank.get_fluid(1)
    local source_fluid_amount = source_fluid.amount

    local amount
    if target_fluid then
        amount = source_fluid_amount - ((target_fluid.amount + source_fluid_amount) * 0.5)
    else
        amount = source_fluid.amount * 0.5
    end

    if amount <= 1 then
        return
    end

    if amount > 0 then
        local inserted_amount = target_tank.insert_fluid({ name = source_fluid.name, amount = amount, temperature = source_fluid.temperature })
        if inserted_amount > 0 then
            source_tank.remove_fluid(1, inserted_amount)
        end
    end
end

local function exclude_surface(surface)
    for _, force in pairs(game.forces) do
        force.set_surface_hidden(surface, true)
    end
end

local function divide_fluid(wagon, storage_tank)
    if not validate_entity(wagon.entity) then
        return
    end

    local fluid_wagon = wagon.entity
    equal_fluid(fluid_wagon, storage_tank)
    equal_fluid(storage_tank, fluid_wagon)
end

function Public.disable_auto_minimap()
    local icw = ICW.get()

    Core.iter_connected_players(
        function (player)
            local data = Public.get_player_data(icw, player)
            if not data then
                return
            end
            Gui.clear_all_active_frames(player)
            data.auto = false
            Public.kill_minimap(player)
        end
    )
end

function Public.hazardous_debris()
    local locomotive = WPT.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end
    local icw = ICW.get()
    local wagon = icw.wagons[locomotive.unit_number]
    if not wagon then
        return
    end

    local surface = wagon.surface
    local speed = icw.speed
    local final_battle = icw.final_battle

    local hazardous_debris = icw.hazardous_debris
    if not hazardous_debris then
        return
    end

    local create = surface.create_entity

    if final_battle then
        for _ = 1, 16 * speed, 1 do
            local position = deep_copy(fallout_debris[Math.random(1, size_of_debris)])
            position[1] = position[1] + wagon.chunk_position.x
            position[2] = position[2] + wagon.chunk_position.y
            local p = { x = position[1], y = position[2] }
            local get_tile = surface.get_tile(p)
            if get_tile.valid and get_tile.name == out_of_map_tile then
                create({ name = 'slowdown-capsule', position = position, force = 'neutral', target = { position[1], position[2] + fallout_width * 2 }, speed = speed })
            end
        end

        for _ = 1, 6 * speed, 1 do
            local position = deep_copy(fallout_debris[Math.random(1, size_of_debris)])
            position[1] = position[1] + wagon.chunk_position.x
            position[2] = position[2] + wagon.chunk_position.y
            local p = { x = position[1], y = position[2] }
            local get_tile = surface.get_tile(p)
            if get_tile.valid and get_tile.name == out_of_map_tile then
                create({ name = 'slowdown-capsule', position = position, force = 'neutral', target = { position[1], position[2] + fallout_width * 2 }, speed = speed })
            end
        end

        for _ = 1, 4 * speed, 1 do
            local position = deep_copy(fallout_debris[Math.random(1, size_of_debris)])
            position[1] = position[1] + wagon.chunk_position.x
            position[2] = position[2] + wagon.chunk_position.y
            local p = { x = position[1], y = position[2] }
            local get_tile = surface.get_tile(p)
            if get_tile.valid and get_tile.name == out_of_map_tile then
                create(
                    {
                        name = 'atomic-bomb-wave-spawns-nuke-shockwave-explosion',
                        position = position,
                        force = 'neutral',
                        target = { position[1], position[2] + fallout_width * 2 },
                        speed = speed
                    }
                )
            end
        end

        for _ = 1, 6 * speed, 1 do
            local position = deep_copy(fallout_debris[Math.random(1, size_of_debris)])
            position[1] = position[1] + wagon.chunk_position.x
            position[2] = position[2] + wagon.chunk_position.y
            local p = { x = position[1], y = position[2] }
            local get_tile = surface.get_tile(p)
            if get_tile.valid and get_tile.name == out_of_map_tile then
                create(
                    {
                        name = 'slowdown-capsule',
                        position = position,
                        force = 'neutral',
                        target = { position[1], position[2] + fallout_width * 2 },
                        speed = speed
                    }
                )
            end
        end
    else
        for _ = 1, 16 * speed, 1 do
            local position = deep_copy(fallout_debris[Math.random(1, size_of_debris)])
            position[1] = position[1] + wagon.chunk_position.x
            position[2] = position[2] + wagon.chunk_position.y
            local p = { x = position[1], y = position[2] }
            local get_tile = surface.get_tile(p)
            if get_tile.valid and get_tile.name == out_of_map_tile then
                create({ name = 'shotgun-pellet', position = position, force = 'neutral', target = { position[1], position[2] + fallout_width * 2 }, speed = speed })
            end
        end

        for _ = 1, 6 * speed, 1 do
            local position = deep_copy(fallout_debris[Math.random(1, size_of_debris)])
            position[1] = position[1] + wagon.chunk_position.x
            position[2] = position[2] + wagon.chunk_position.y
            local p = { x = position[1], y = position[2] }
            local get_tile = surface.get_tile(p)
            if get_tile.valid and get_tile.name == out_of_map_tile then
                create({ name = 'cannon-projectile', position = position, force = 'neutral', target = { position[1], position[2] + fallout_width * 2 }, speed = speed })
            end
        end

        for _ = 1, 4 * speed, 1 do
            local position = deep_copy(fallout_debris[Math.random(1, size_of_debris)])
            position[1] = position[1] + wagon.chunk_position.x
            position[2] = position[2] + wagon.chunk_position.y
            local p = { x = position[1], y = position[2] }
            local get_tile = surface.get_tile(p)
            if get_tile.valid and get_tile.name == out_of_map_tile then
                create(
                    {
                        name = 'atomic-bomb-wave-spawns-nuke-shockwave-explosion',
                        position = position,
                        force = 'neutral',
                        target = { position[1], position[2] + fallout_width * 2 },
                        speed = speed
                    }
                )
            end
        end

        for _ = 1, 6 * speed, 1 do
            local position = deep_copy(fallout_debris[Math.random(1, size_of_debris)])
            position[1] = position[1] + wagon.chunk_position.x
            position[2] = position[2] + wagon.chunk_position.y
            local p = { x = position[1], y = position[2] }
            local get_tile = surface.get_tile(p)
            if get_tile.valid and get_tile.name == out_of_map_tile then
                create(
                    {
                        name = 'uranium-cannon-projectile',
                        position = position,
                        force = 'neutral',
                        target = { position[1], position[2] + fallout_width * 2 },
                        speed = speed
                    }
                )
            end
        end
    end
end

local transfer_functions =
{
    ['storage-tank'] = divide_fluid
}

local function position_in_wagon_area(position, wagon)
    local area = wagon and wagon.area
    if not area then
        return false
    end
    local left_top = area.left_top
    local right_bottom = area.right_bottom
    return position.x >= left_top.x and position.y >= left_top.y and position.x <= right_bottom.x and position.y <= right_bottom.y
end

local function get_wagon_for_entity(icw, entity)
    if not validate_entity(entity) then
        return
    end

    local position = entity.position
    for _, wagon in pairs(icw.wagons) do
        if wagon and position_in_wagon_area(position, wagon) then
            return wagon
        end
    end
    return false
end

local function kill_wagon_doors(icw, wagon)
    for k, e in pairs(wagon.doors) do
        if e and e.valid then
            local surface = e.surface
            local position = e.position
            local unit_number = e.unit_number
            local get_tile = surface.get_tile(position)
            if get_tile.valid then
                surface.set_tiles({ { name = out_of_map_tile, position = position } }, true)
            end
            icw.doors[unit_number] = nil
            e.destroy()
            wagon.doors[k] = nil
        end
    end
end

local function construct_wagon_doors(icw, wagon)
    local area = wagon.area
    local surface = wagon.surface

    for _, x in pairs({ area.left_top.x - 1.5, area.right_bottom.x + 1.5 }) do
        local p = { x = x, y = area.left_top.y + ((area.right_bottom.y - area.left_top.y) * 0.5) }
        if (p.x - area.left_top.x) < 0 then
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x + 1, y = p.y } } }, true)
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x + 1, y = p.y - 1 } } }, true)
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x, y = p.y - 1 } } }, true)
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x, y = p.y } } }, true)

            surface.set_tiles({ { name = path_tile_name, position = { x = p.x - 1, y = p.y - 1 } } }, true)
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x - 1, y = p.y } } }, true)

            surface.set_tiles({ { name = path_tile_name, position = { x = p.x - 2, y = p.y - 1 } } }, true)
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x - 2, y = p.y } } }, true)
        else
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x - 1, y = p.y - 1 } } }, true)
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x - 1, y = p.y } } }, true)
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x, y = p.y - 1 } } }, true)
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x, y = p.y } } }, true)

            surface.set_tiles({ { name = path_tile_name, position = { x = p.x + 1, y = p.y - 1 } } }, true)
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x + 1, y = p.y } } }, true)

            surface.set_tiles({ { name = path_tile_name, position = { x = p.x + 2, y = p.y - 1 } } }, true)
            surface.set_tiles({ { name = path_tile_name, position = { x = p.x + 2, y = p.y } } }, true)
        end
        local e
        if (x - area.left_top.x) < 0 then
            e =
                surface.create_entity(
                    {
                        name = 'warp',
                        position = { x - 2.0, area.left_top.y + ((area.right_bottom.y - area.left_top.y) * 0.5) },
                        force = 'neutral',
                        create_build_effect_smoke = false,
                        direction = defines.direction.west
                    }
                )
        else
            e =
                surface.create_entity(
                    {
                        name = 'warp',
                        position = { x + 1.5, area.left_top.y + ((area.right_bottom.y - area.left_top.y) * 0.5) },
                        force = 'neutral',
                        create_build_effect_smoke = false,
                        direction = defines.direction.east
                    }
                )
        end
        e.destructible = false
        e.minable_flag = false
        e.operable = false
        icw.doors[e.unit_number] = wagon.entity.unit_number
        wagon.doors[#wagon.doors + 1] = e
    end
end

local function get_player_data(icw, player)
    local player_data = icw.players[player.index]
    if icw.players[player.index] then
        return player_data
    end

    local fallback = WPT.get('active_surface_index')
    if not fallback then
        fallback = 1
    end

    icw.players[player.index] =
    {
        surface = 1,
        fallback_surface = tonumber(fallback),
        zoom = 0.30,
        auto = true,
        map_size = 360
    }
    return icw.players[player.index]
end

function Public.kill_minimap(player)
    local element = player.gui.left.icw_main_frame
    if element then
        element.destroy()
    end
end

function Public.is_minimap_valid(player, surface)
    if validate_entity(player) then
        if player.physical_surface ~= surface then
            Public.kill_minimap(player)
        end
    end
end

local room_side_margin = 10.5

local clear_room_tiles_token
clear_room_tiles_token =
    Task.register(
        function (data)
            local surface = data.surface
            local wagons = ICW.get('wagons')
            if data.wagons ~= wagons then
                return
            end

            local area = data.area
            local surface_valid = validate_entity(surface)
            if surface_valid then
                local last_x = Math.min(data.next_x + room_columns_per_step, area.right_bottom.x)
                local step_area = { left_top = { x = data.next_x, y = area.left_top.y }, right_bottom = { x = last_x, y = area.right_bottom.y } }
                local tiles = {}
                for _, tile in pairs(surface.find_tiles_filtered({ area = step_area, name = out_of_map_tile, invert = true })) do
                    tiles[#tiles + 1] = { name = out_of_map_tile, position = tile.position }
                end
                surface.set_tiles(tiles, true)

                if last_x < area.right_bottom.x then
                    data.next_x = last_x
                    Task.set_timeout_in_ticks(1, clear_room_tiles_token, data)
                    return
                end
            end

            local clearings = ICW.get('room_clearings')
            if clearings and data.clearing then
                clearings[data.clearing] = nil
            end

            if surface_valid then
                game.forces.player.chart(surface, area)
            end
        end
    )

local function clear_room_area(icw, surface, area)
    if not validate_entity(surface) or not area then
        return
    end

    local clear_area = deep_copy(area)
    clear_area.left_top.x = clear_area.left_top.x - room_side_margin
    clear_area.right_bottom.x = clear_area.right_bottom.x + room_side_margin

    for _, entity in pairs(surface.find_entities_filtered({ area = clear_area })) do
        if entity.valid and entity.name ~= 'character' then
            entity.destroy()
        end
    end

    if icw.default_surface then
        icw.room_clearings = icw.room_clearings or {}
        local clearing = #icw.room_clearings + 1
        icw.room_clearings[clearing] = { surface = surface, area = clear_area }
        Task.set_timeout_in_ticks(1, clear_room_tiles_token, { wagons = icw.wagons, surface = surface, area = clear_area, next_x = clear_area.left_top.x, clearing = clearing })
        return
    end

    local tiles = {}
    for _, tile in pairs(surface.find_tiles_filtered({ area = clear_area, name = out_of_map_tile, invert = true })) do
        tiles[#tiles + 1] = { name = out_of_map_tile, position = tile.position }
    end
    surface.set_tiles(tiles, true)
    game.forces.player.chart(surface, clear_area)
end

function Public.kill_wagon(icw, entity)
    if not validate_entity(entity) then
        return
    end

    local wagon_types = ICW.get('wagon_types')
    if not wagon_types[entity.type] then
        return
    end

    local wagon = icw.wagons[entity.unit_number]
    if not wagon then
        return
    end

    if wagon.light and wagon.light.valid then
        wagon.light.destroy()
    end

    clear_saved_carriages(icw, entity.unit_number)

    kick_players_from_surface(wagon)
    -- kick_players_out_of_vehicles(wagon)
    kill_wagon_doors(icw, wagon)
    clear_room_area(icw, wagon.surface, wagon.area)
    icw.wagons[entity.unit_number] = nil
    if icw.current_wagon_index == entity.unit_number then
        icw.current_wagon_index = nil
    end
    Public.request_reconstruction()
end

function Public.create_room_surface(icw, unit_number, position)
    local current_planet = WPT.get_planet()
    if game.surfaces[current_planet] and icw.default_surface then
        return game.surfaces[current_planet]
    end

    if game.surfaces[tostring(unit_number)] then
        return game.surfaces[tostring(unit_number)]
    end
    local map_gen_settings =
    {
        ['width'] = 64,
        ['height'] = 2,
        ['water'] = 0,
        ['starting_area'] = 1,
        ['cliff_settings'] = { cliff_elevation_interval = 0, cliff_elevation_0 = 0 },
        ['default_enable_all_autoplace_controls'] = true,
        ['autoplace_settings'] =
        {
            ['entity'] = { treat_missing_as_default = false },
            ['tile'] = { treat_missing_as_default = true },
            ['decorative'] = { treat_missing_as_default = false }
        }
    }
    position = position or { x = 70, y = 0 }
    local surface = game.create_surface(tostring(unit_number), map_gen_settings)
    surface.no_enemies_mode = true
    surface.freeze_daytime = true
    surface.daytime = 0.1
    surface.request_to_generate_chunks(position, 2)
    surface.force_generate_chunk_requests()

    if ServerCommands.is_dev_server() then
        surface.ignore_surface_conditions = true
    end

    exclude_surface(surface)
    for _, tile in pairs(surface.find_tiles_filtered({ area = { { position.x - 200, position.y - 50 }, { position.x + 50, position.y + 200 } } })) do
        surface.set_tiles({ { name = out_of_map_tile, position = tile.position } }, true)
    end
    icw.surfaces[#icw.surfaces + 1] = surface
    return surface
end

local function get_missing_room_chunks(surface, area)
    local left = Math.floor((area.left_top.x - 6) / 32)
    local right = Math.floor((area.right_bottom.x + 5) / 32)
    local top = Math.floor(area.left_top.y / 32)
    local bottom = Math.floor((area.right_bottom.y - 1) / 32)
    local missing = {}
    for x = left, right do
        for y = top, bottom do
            if not surface.is_chunk_generated({ x = x, y = y }) then
                missing[#missing + 1] = { x * 32 + 16, y * 32 + 16 }
            end
        end
    end
    return missing
end

local function generate_room_chunks(surface, area)
    local missing = get_missing_room_chunks(surface, area)
    for _, position in ipairs(missing) do
        surface.request_to_generate_chunks(position, 0)
    end
    if #missing > 0 then
        surface.force_generate_chunk_requests()
    end
end

local function set_wagon_tiles(wagon, first_x, last_x)
    local area = wagon.area
    local main_tile_name = get_tile_name()
    local floor =
    {
        left = area.left_top.x,
        right = area.right_bottom.x - 1,
        top = area.left_top.y + 2,
        bottom = area.right_bottom.y - 3
    }
    first_x = first_x or floor.left
    last_x = Math.min(last_x or floor.right, floor.right)

    local center_x = (area.left_top.x + area.right_bottom.x) / 2
    local tiles = {}
    for x = center_x - 3, center_x + 2, 1 do
        if x >= first_x and x < last_x + 1 then
            tiles[#tiles + 1] = { name = 'hazard-concrete-right', position = { x, area.left_top.y } }
            tiles[#tiles + 1] = { name = 'hazard-concrete-right', position = { x, area.right_bottom.y - 1 } }
            tiles[#tiles + 1] = { name = path_tile_name, position = { x, area.left_top.y + 1 } }
            tiles[#tiles + 1] = { name = path_tile_name, position = { x, area.right_bottom.y - 2 } }
        end
    end

    local last_dx = (floor.right - floor.left + 1) / 2 - 4
    local last_dy = (floor.bottom - floor.top + 1) / 2 - 3
    for x = first_x, last_x, 1 do
        local dx = Math.min(x - floor.left, floor.right - x)
        for y = floor.top, floor.bottom, 1 do
            local dy = Math.min(y - floor.top, floor.bottom - y)
            local tile_name = main_tile_name
            if dx < 2 or dy < 2 or dx > last_dx or dy > last_dy then
                tile_name = path_tile_name
            end
            tiles[#tiles + 1] = { name = tile_name, position = { x, y } }
        end
    end

    local fishes = {}

    local water_tile = 'water'

    if wagon.entity.type == 'locomotive' then
        for x = center_x - 8, center_x + 7, 1 do
            if x >= first_x and x < last_x + 1 then
                for y = area.left_top.y + 8, area.left_top.y + 14, 1 do
                    tiles[#tiles + 1] = { name = pond_edge_tile_name, position = { x, y } }
                end
            end
        end
        for x = center_x - 6, center_x + 5, 1 do
            if x >= first_x and x < last_x + 1 then
                for y = area.left_top.y + 10, area.left_top.y + 12, 1 do
                    tiles[#tiles + 1] = { name = water_tile, position = { x, y } }
                    fishes[#fishes + 1] = { name = 'fish', position = { x, y } }
                end
            end
        end
    end

    wagon.surface.set_tiles(tiles, true)
    return fishes
end

Public.set_wagon_tiles = set_wagon_tiles

function Public.create_wagon_room(icw, wagon, first_x)
    local surface = wagon.surface
    local area = wagon.area
    wagon.room_build = nil
    generate_room_chunks(surface, area)
    if not first_x or first_x < area.right_bottom.x then
        local fishes = set_wagon_tiles(wagon, first_x)
        for _, fish in pairs(fishes) do
            surface.create_entity(fish)
        end
    end

    construct_wagon_doors(icw, wagon)
    if not icw.default_surface then
        local mgs = surface.map_gen_settings
        mgs.width = area.right_bottom.x * 2
        mgs.height = area.right_bottom.y * 2
        surface.map_gen_settings = mgs
    end

    -- if wagon.entity.type == 'cargo-wagon' then
    local callback = Task.get(add_chests_to_wagon_token)
    callback({ wagon = wagon, surface = surface })
    -- end
    if wagon.entity.type == 'fluid-wagon' then
        local height = area.right_bottom.y - area.left_top.y
        local positions =
        {
            { area.right_bottom.x, area.left_top.y + height * 0.25 },
            { area.right_bottom.x, area.left_top.y + height * 0.75 },
            { area.left_top.x - 1, area.left_top.y + height * 0.25 },
            { area.left_top.x - 1, area.left_top.y + height * 0.75 }
        }
        table.shuffle_table(positions)
        local e =
            surface.create_entity(
                {
                    name = 'storage-tank',
                    position = positions[1],
                    force = 'neutral',
                    create_build_effect_smoke = false
                }
            )
        e.destructible = false
        e.minable_flag = false
        wagon.transfer_entities = { e }
    else
        local center_position =
        {
            x = wagon.area.left_top.x + (wagon.area.right_bottom.x - wagon.area.left_top.x) * 0.5,
            y = wagon.area.left_top.y + (wagon.area.right_bottom.y - wagon.area.left_top.y) * 0.5
        }

        wagon.light =
            rendering.draw_light(
                {
                    sprite = 'utility/light_medium',
                    scale = 55.5,
                    intensity = 1,
                    minimum_darkness = 0,
                    oriented = true,
                    color = { 255, 255, 255 },
                    target = center_position,
                    surface = surface,
                    visible = true,
                    only_in_alt_mode = false
                }
            )
    end

    if first_x then
        game.forces.player.chart(surface, area)

        local train = wagon.entity.train
        if train and #train.carriages > 1 then
            Public.request_reconstruction()
        end
    end
end

local build_wagon_room_token
build_wagon_room_token =
    Task.register(
        function (data)
            local icw = ICW.get()
            local wagon = icw.wagons[data.unit_number]
            local build = wagon and wagon.room_build
            if not build or not validate_entity(wagon.entity) or not validate_entity(wagon.surface) then
                return
            end

            local area = wagon.area
            if not build.generated then
                if game.tick < build.deadline and #get_missing_room_chunks(wagon.surface, area) > 0 then
                    Task.set_timeout_in_ticks(5, build_wagon_room_token, data)
                    return
                end
                generate_room_chunks(wagon.surface, area)
                build.generated = true
            end

            if build.next_x < area.right_bottom.x then
                local fishes = set_wagon_tiles(wagon, build.next_x, build.next_x + room_columns_per_step - 1)
                for _, fish in pairs(fishes) do
                    wagon.surface.create_entity(fish)
                end
                build.next_x = build.next_x + room_columns_per_step
                Task.set_timeout_in_ticks(1, build_wagon_room_token, data)
                return
            end

            Public.create_wagon_room(icw, wagon, build.next_x)
        end
    )

function Public.create_wagon(icw, created_entity, deferred)
    if not validate_entity(created_entity) then
        return
    end

    local unit_number = created_entity.unit_number
    local wagon_type = created_entity.type
    if not unit_number or not icw.wagon_types[wagon_type] then
        return
    end

    local existing = icw.wagons[unit_number]
    if existing then
        local build = existing.room_build
        if build and not deferred then
            Public.create_wagon_room(icw, existing, build.next_x)
        end
        return existing
    end

    local surface_unit_number = tonumber(created_entity.surface.name)
    if icw.trains[surface_unit_number] or icw.wagons[surface_unit_number] then
        return
    end

    local wagon_area = icw.wagon_areas[wagon_type]
    local position = get_offset(icw, created_entity.surface, icw.offsets)

    icw.wagons[created_entity.unit_number] =
    {
        entity = created_entity,
        chunk_position = position,
        offset = icw.offsets,
        unit_number = created_entity.unit_number,
        unit_type = created_entity.type,
        area =
        {
            left_top = { x = wagon_area.left_top.x + position.x, y = wagon_area.left_top.y + position.y },
            right_bottom = { x = wagon_area.right_bottom.x + position.x, y = wagon_area.right_bottom.y + position.y }
        },
        doors = {}
    }
    local wagon = icw.wagons[created_entity.unit_number]
    icw.offsets = icw.offsets + icw.offset_increment

    wagon.surface = Public.create_room_surface(icw, created_entity.unit_number, position)
    if deferred and icw.default_surface then
        wagon.room_build = { next_x = wagon.area.left_top.x, deadline = game.tick + room_generation_timeout }
        for _, chunk_position in ipairs(get_missing_room_chunks(wagon.surface, wagon.area)) do
            wagon.surface.request_to_generate_chunks(chunk_position, 0)
        end
        Task.set_timeout_in_ticks(5, build_wagon_room_token, { unit_number = wagon.unit_number })
    else
        Public.create_wagon_room(icw, wagon)
    end

    Public.request_reconstruction()
    return wagon
end

function Public.migrate_wagon(icw, source, target)
    if not validate_entity(target) then
        return
    end

    target.minable_flag = false

    local target_wagon = target.unit_number
    local source_wagon = source.unit_number

    local wagon = icw.wagons[source_wagon]
    if wagon then
        local build = wagon.room_build
        if build then
            Public.create_wagon_room(icw, wagon, build.next_x)
        end
    end

    for door_id, entity_id in pairs(icw.doors) do
        if entity_id == source_wagon then
            icw.doors[door_id] = target_wagon
        end
    end
    for _, surface_data in pairs(icw.surfaces) do
        if surface_data.name == source_wagon then
            surface_data.name = tostring(target_wagon)
        end
    end

    for unit_number, unit_data in pairs(icw.wagons) do
        if unit_number == source_wagon then
            unit_data.surface.name = tostring(target_wagon)
            unit_data.entity = target
            unit_data.migrated = true
            icw.wagons[target_wagon] = deep_copy(unit_data)
        end
    end

    Task.set_timeout_in_ticks(100, remove_non_migrated_doors_token, { icw = icw })
end

function Public.move_robots_with_player(player, position)
    local move_robots_with_player_enabled = ICW.get('move_robots_with_player_enabled')
    if not move_robots_with_player_enabled then
        return
    end
    local area =
    {
        left_top = { x = player.position.x - 100, y = player.position.y - 100 },
        right_bottom = { x = player.position.x + 100, y = player.position.y + 100 }
    }

    local robots = player.surface.find_entities_filtered({ area = area, type = { 'logistic-robot', 'construction-robot' } })
    for _, robot in pairs(robots) do
        if robot and robot.valid then
            local net_point = robot.logistic_network
            if net_point and net_point.storage_points then
                for _, point in pairs(net_point.storage_points) do
                    if point then
                        if point.owner and point.owner.valid and point.owner.name == 'character' then
                            local robot_owner = point.owner.player
                            if robot_owner and robot_owner.valid and robot_owner.index == player.index then
                                robot.teleport(position)
                            end
                        end
                    end
                end
            end
        end
    end
end

function Public.use_cargo_wagon_door_with_entity(icw, player, door)
    local player_data = get_player_data(icw, player)

    if not door then
        return
    end
    if not door.valid then
        return
    end
    local doors = icw.doors
    local wagons = icw.wagons

    local wagon = false
    if doors[door.unit_number] then
        wagon = wagons[doors[door.unit_number]]
    end
    if wagons[door.unit_number] then
        wagon = wagons[door.unit_number]
    end
    if not wagon then
        return
    end

    if not wagon.entity or not wagon.entity.valid then
        return
    end

    if player and player.valid and player.character == nil then
        return
    end

    local build = wagon.room_build
    if build then
        Public.create_wagon_room(icw, wagon, build.next_x)
    end

    player_data.fallback_surface = wagon.entity.surface.index
    player_data.fallback_position = { wagon.entity.position.x, wagon.entity.position.y }

    Event.raise(ICW.events.on_player_used_door, { player_index = player.index, surface_index = player.physical_surface.index })

    if player.driving and door.type == 'locomotive' then
        player_data.pos = player.physical_position.x
        return
    end

    if icw.default_surface then
        if not Orient.is_interior(player.physical_position, 800) then
            local surface = wagon.surface
            if not (surface and surface.valid) then
                return
            end

            local area = wagon.area

            local pos = player_data and player_data.pos or player.physical_position.x

            local x_vector = door.position.x - pos
            local position
            if x_vector > 0 then
                position = { area.left_top.x + 0.5, area.left_top.y + ((area.right_bottom.y - area.left_top.y) * 0.5) }
            else
                position = { area.right_bottom.x - 0.5, area.left_top.y + ((area.right_bottom.y - area.left_top.y) * 0.5) }
            end
            local p = surface.find_non_colliding_position('character', position, 128, 0.5)
            player.character.driving = false
            if p then
                Public.move_robots_with_player(player, p)
                WPT.teleport_player(player, p)
            else
                Public.move_robots_with_player(player, position)
                WPT.teleport_player(player, position)
            end
            player_data.surface = surface.index
            player_data.pos = nil
        else
            local surface = wagon.entity.surface
            if not (surface and surface.valid) then
                return
            end

            local door_position = door.position.x - wagon.chunk_position.x
            local teleport_position = door_position < 0 and -2 or 2

            local position = { wagon.entity.position.x + teleport_position, wagon.entity.position.y }
            local surface_position = surface.find_non_colliding_position('character', position, 128, 0.5)
            if not position then
                return
            end
            if not surface_position then
                surface.request_to_generate_chunks(Orient.world(-20, 22), 1)
                if player.character and player.character.valid and player.character.driving then
                    if wagon.surface == player.physical_surface then
                        player.character.driving = false
                    end
                end
                return
            end
            player.character.driving = false
            Public.move_robots_with_player(player, surface_position)
            WPT.teleport_player(player, surface_position, surface)
            Public.kill_minimap(player)
            player_data.surface = surface.index
        end
    else
        if wagon.entity.surface.name ~= player.physical_surface.name then
            local surface = wagon.entity.surface
            if not (surface and surface.valid) then
                return
            end
            local x_vector = (door.position.x / Math.abs(door.position.x)) * 2
            local position = { wagon.entity.position.x + x_vector, wagon.entity.position.y }
            local surface_position = surface.find_non_colliding_position('character', position, 128, 0.5)
            if not position then
                return
            end
            if not surface_position then
                surface.request_to_generate_chunks(Orient.world(-20, 22), 1)
                if player.character and player.character.valid and player.character.driving then
                    if wagon.surface == player.physical_surface then
                        player.character.driving = false
                    end
                end
                return
            end
            if wagon.entity.type == 'locomotive' then
                Public.move_robots_with_player(player, surface_position)
                WPT.teleport_player(player, surface_position, surface)
                player_data.state = 2
                player.driving = false
                Public.kill_minimap(player)
            else
                Public.move_robots_with_player(player, surface_position)
                WPT.teleport_player(player, surface_position, surface)
                Public.kill_minimap(player)
            end
            player_data.surface = surface.index
        else
            local surface = wagon.surface
            if not (surface and surface.valid) then
                return
            end
            local area = wagon.area
            local x_vector = door.position.x - player.physical_position.x
            local position
            if x_vector > 0 then
                position = { area.left_top.x + 0.5, area.left_top.y + ((area.right_bottom.y - area.left_top.y) * 0.5) }
            else
                position = { area.right_bottom.x - 0.5, area.left_top.y + ((area.right_bottom.y - area.left_top.y) * 0.5) }
            end
            local p = surface.find_non_colliding_position('character', position, 128, 0.5)
            if p then
                Public.move_robots_with_player(player, p)
                WPT.teleport_player(player, p, surface)
            else
                Public.move_robots_with_player(player, position)
                WPT.teleport_player(player, position, surface)
            end
            player_data.surface = surface.index
        end
    end
end

local function room_floor_count(surface, area)
    return surface.count_tiles_filtered(
        {
            area = { { area.left_top.x, area.left_top.y + 2 }, { area.right_bottom.x, area.right_bottom.y - 2 } },
            name = out_of_map_tile,
            invert = true
        }
    )
end

local function restore_room_floor(wagon)
    local surface = wagon.surface
    local area = wagon.area
    local floor_count = room_floor_count(surface, area)
    if floor_count == 0 then
        generate_room_chunks(surface, area)
        set_wagon_tiles(wagon)
        floor_count = room_floor_count(surface, area)
    end
    return floor_count
end

local function restore_room_access(icw, wagon)
    if restore_room_floor(wagon) == 0 then
        return false
    end

    local doors = 0
    for _, door in pairs(wagon.doors) do
        if validate_entity(door) then
            doors = doors + 1
        end
    end
    if doors ~= 2 then
        kill_wagon_doors(icw, wagon)
        wagon.doors = {}
        construct_wagon_doors(icw, wagon)
    end
    return true
end

local function move_room_to_train(icw, wagon, destination_surface, destination_area)
    local old_surface = wagon.surface
    local old_area = wagon.area
    if not validate_entity(old_surface) or not validate_entity(destination_surface) then
        return false
    end

    local floor_count = restore_room_floor(wagon)
    if floor_count == 0 then
        return false
    end

    generate_room_chunks(destination_surface, destination_area)
    old_surface.clone_area(
        {
            source_area = old_area,
            destination_area = destination_area,
            destination_surface = destination_surface,
            clone_tiles = true,
            clone_entities = false
        }
    )
    if room_floor_count(destination_surface, destination_area) < floor_count then
        return false
    end

    kick_players_from_surface(wagon)
    local player_positions = {}
    teleport_char(player_positions, destination_area, wagon)

    old_surface.clone_area(
        {
            source_area = old_area,
            destination_area = destination_area,
            destination_surface = destination_surface,
            clone_tiles = false,
            clone_entities = true
        }
    )

    if icw.default_surface then
        local robots = old_surface.find_entities_filtered { area = old_area, name = { 'logistic-robot', 'construction-robot' } }
        for _, robot in pairs(robots) do
            robot.destroy()
        end
    end

    kill_wagon_doors(icw, wagon)
    wagon.doors = {}
    wagon.surface = destination_surface
    wagon.area = destination_area
    wagon.chunk_position = { x = (destination_area.left_top.x + destination_area.right_bottom.x) / 2, y = destination_area.left_top.y }
    wagon.transfer_entities = {}

    clear_room_area(icw, old_surface, old_area)
    wagon.entity.force.chart(destination_surface, destination_area)
    construct_wagon_doors(icw, wagon)

    for player_index, position in pairs(player_positions) do
        WPT.teleport_player(game.players[player_index], position, destination_surface)
    end

    local left_top_y = wagon.area.left_top.y
    for _, e in pairs(wagon.surface.find_entities_filtered({ type = 'electric-pole', area = wagon.area })) do
        connect_power_pole(e, left_top_y)
    end

    for _, e in pairs(wagon.surface.find_entities_filtered({ area = wagon.area, force = 'neutral' })) do
        if transfer_functions[e.name] then
            wagon.transfer_entities[#wagon.transfer_entities + 1] = e
        end
    end

    if icw.default_surface then
        if wagon.light and wagon.light.valid then
            wagon.light.destroy()
        end

        local center_position =
        {
            x = wagon.area.left_top.x + (wagon.area.right_bottom.x - wagon.area.left_top.x) * 0.5,
            y = wagon.area.left_top.y + (wagon.area.right_bottom.y - wagon.area.left_top.y) * 0.5
        }

        wagon.light =
            rendering.draw_light(
                {
                    sprite = 'utility/light_medium',
                    scale = 55.5,
                    intensity = 1,
                    minimum_darkness = 0,
                    oriented = true,
                    color = { 255, 255, 255 },
                    target = center_position,
                    surface = wagon.surface,
                    visible = true,
                    only_in_alt_mode = false
                }
            )
    end
    return true
end

function Public.clear_old_area(wagon)
    if wagon.area then
        clear_room_area(ICW.get(), wagon.surface, wagon.area)
    end
end

local function finish_reconstruction(icw, batch)
    if batch.pending > 0 then
        return
    end

    icw.carriages = batch.layouts
    icw.reconstruction = nil
    Task.set_timeout_in_ticks(25, clear_old_surfaces_token)
    if icw.reconstruction_requested then
        Public.request_reconstruction()
    end
end

advance_train_reconstruction = function (icw, event)
    local batch = event.batch
    local train = event.train
    local room = train.rooms[event.index]
    local carriage = room.carriage
    local wagon = validate_entity(carriage) and icw.wagons[carriage.unit_number]
    local rolling_stock_train = wagon and carriage.train
    if not rolling_stock_train or wagon.entity ~= carriage or rolling_stock_train.id ~= train.rolling_stock_train_id then
        icw.reconstruction_requested = true
    elseif event.deadline and game.tick < event.deadline and #get_missing_room_chunks(train.surface, room.area) > 0 then
        Task.set_timeout_in_ticks(5, construct_train_token, event)
        return
    else
        local ok, moved = pcall(move_room_to_train, icw, wagon, train.surface, room.area)
        if ok and moved then
            train.wagons[#train.wagons + 1] = carriage.unit_number
            if event.index < #train.rooms then
                event.index = event.index + 1
                Task.set_timeout_in_ticks(5, construct_train_token, event)
                return
            end

            batch.layouts[#batch.layouts + 1] = train.layout
        else
            log('failed to move wagon ' .. carriage.unit_number .. ': ' .. (ok and 'wagon floor could not be copied' or tostring(moved)))
        end
    end

    train.rooms = nil
    train.layout = nil
    batch.pending = batch.pending - 1
    finish_reconstruction(icw, batch)
end

local function reverse_carriages(carriages)
    for i = 1, Math.floor(#carriages / 2) do
        local opposite = #carriages - i + 1
        carriages[i], carriages[opposite] = carriages[opposite], carriages[i]
    end
end

local function order_carriages(carriages, locomotive)
    if #carriages < 2 then
        return carriages
    end

    if validate_entity(locomotive) then
        for i, carriage in ipairs(carriages) do
            if carriage == locomotive then
                local adjusted_zones = WPT.get('adjusted_zones')
                local direction = adjusted_zones.reversed and defines.rail_direction.back or defines.rail_direction.front
                if locomotive.get_connected_rolling_stock(direction) ~= carriages[i - 1] then
                    reverse_carriages(carriages)
                end
                break
            end
        end
        return carriages
    end

    local oldest_index
    for i, carriage in ipairs(carriages) do
        if carriage.type == 'locomotive' and (not oldest_index or carriage.unit_number < carriages[oldest_index].unit_number) then
            oldest_index = i
        end
    end

    if oldest_index then
        local oldest = carriages[oldest_index]
        local neighbor = carriages[oldest_index - 1] or carriages[oldest_index + 1]
        local oldest_ahead = Orient.progression(oldest.position) > Orient.progression(neighbor.position)
        if oldest_ahead == (oldest_index == 1) then
            reverse_carriages(carriages)
        end
    end
    return carriages
end

local function plan_train_rooms(carriages, icw, center_x, top_y)
    local rooms = {}
    local layout =
    {
        id = carriages[1].unit_number,
        carriages = {},
        position = { x = center_x, y = top_y },
        new_area = { left_top = { x = center_x, y = top_y }, right_bottom = { x = center_x, y = top_y } }
    }
    for index, carriage in ipairs(carriages) do
        local wagon = icw.wagons[carriage.unit_number]
        local width = wagon.area.right_bottom.x - wagon.area.left_top.x
        local height = wagon.area.right_bottom.y - wagon.area.left_top.y
        local area =
        {
            left_top = { x = center_x - width / 2, y = top_y },
            right_bottom = { x = center_x + width / 2, y = top_y + height }
        }
        rooms[index] = { carriage = carriage, area = area }
        layout.carriages[index] = { unit_number = carriage.unit_number }
        layout.new_area.left_top.x = Math.min(layout.new_area.left_top.x, area.left_top.x)
        layout.new_area.right_bottom.x = Math.max(layout.new_area.right_bottom.x, area.right_bottom.x)
        top_y = area.right_bottom.y
    end
    layout.top_y = top_y
    layout.new_area.right_bottom.y = top_y
    return rooms, layout
end

local function train_rooms_match(icw, rooms, surface)
    for _, room in ipairs(rooms) do
        local wagon = icw.wagons[room.carriage.unit_number]
        if wagon.surface ~= surface or wagon.area.left_top.x ~= room.area.left_top.x or wagon.area.left_top.y ~= room.area.left_top.y then
            return false
        end
    end
    return true
end

local function construct_train(icw, batch, carriages, rebuild)
    local unit_number = carriages[1].unit_number
    local wagon = icw.wagons[unit_number]
    local surface = Public.create_room_surface(icw, unit_number, wagon.chunk_position)
    local center_x = (wagon.area.left_top.x + wagon.area.right_bottom.x) / 2
    local rooms, layout = plan_train_rooms(carriages, icw, center_x, wagon.area.left_top.y)

    local train = { surface = surface, wagons = {}, top_y = layout.top_y }
    icw.trains[unit_number] = train
    if not rebuild and train_rooms_match(icw, rooms, surface) then
        for index, carriage in ipairs(carriages) do
            train.wagons[index] = carriage.unit_number
        end
        batch.layouts[#batch.layouts + 1] = layout
        return
    end

    local first_room
    if not rebuild and icw.default_surface then
        local occupied_areas = {}
        for _, existing in pairs(icw.wagons) do
            if existing.surface == surface then
                occupied_areas[#occupied_areas + 1] = existing.area
            end
        end
        for _, clearing in pairs(icw.room_clearings or {}) do
            if clearing.surface == surface then
                occupied_areas[#occupied_areas + 1] = clearing.area
            end
        end

        for index, room in ipairs(rooms) do
            local area = room.area
            local room_wagon = icw.wagons[room.carriage.unit_number]
            if not first_room and (room_wagon.surface ~= surface or room_wagon.area.left_top.x ~= area.left_top.x or room_wagon.area.left_top.y ~= area.left_top.y) then
                first_room = index
            end
            if first_room then
                local area_is_free = true
                for _, occupied in ipairs(occupied_areas) do
                    if occupied.left_top.x < area.right_bottom.x and area.left_top.x < occupied.right_bottom.x and occupied.left_top.y < area.right_bottom.y and area.left_top.y < occupied.right_bottom.y then
                        area_is_free = false
                        break
                    end
                end
                if not area_is_free or surface.count_entities_filtered({ area = area, force = 'player', limit = 1 }) > 0 then
                    first_room = nil
                    break
                end
            end
        end
    end

    if first_room and first_room > 1 then
        for index = 1, first_room - 1 do
            train.wagons[index] = carriages[index].unit_number
        end
        train.rooms = {}
        for index = first_room, #rooms do
            train.rooms[#train.rooms + 1] = rooms[index]
        end
        train.layout = layout
    else
        local position = get_offset(icw, surface, icw.offsets)
        if icw.default_surface then
            icw.offsets = icw.offsets + icw.offset_increment
        else
            local exists = {}
            for _, existing in pairs(icw.wagons) do
                if existing.surface == surface then
                    exists[#exists + 1] = existing.area
                end
            end
            table.sort(exists, function (a, b)
                return a.left_top.y < b.left_top.y
            end)
            local height = layout.top_y - layout.position.y
            for _, area in ipairs(exists) do
                if position.y + height + 2 <= area.left_top.y then
                    break
                end
                position.y = Math.max(position.y, area.right_bottom.y + 2)
            end
        end

        train.rooms, train.layout = plan_train_rooms(carriages, icw, position.x, position.y)
        train.top_y = train.layout.top_y
    end

    train.rolling_stock_train_id = carriages[1].train.id
    batch.pending = batch.pending + 1

    local market = WPT.get('market')
    local deadline
    if icw.default_surface and market and market.valid then
        deadline = game.tick + room_generation_timeout
        for _, room in ipairs(train.rooms) do
            for _, chunk_position in ipairs(get_missing_room_chunks(surface, room.area)) do
                surface.request_to_generate_chunks(chunk_position, 0)
            end
        end
    end
    Task.set_timeout_in_ticks(5, construct_train_token, { icw = icw, batch = batch, train = train, index = 1, deadline = deadline })
end

local function prepare_train(icw, batch, train, locomotive, rebuild)
    if not train.valid then
        icw.reconstruction_requested = true
        return false
    end

    local carriages = order_carriages(train.carriages, locomotive)
    local ready = true
    local building = false
    for _, carriage in ipairs(carriages) do
        local wagon = icw.wagons[carriage.unit_number] or Public.create_wagon(icw, carriage, true)
        if not wagon then
            ready = false
        elseif not validate_entity(wagon.surface) then
            wagon.surface = Public.create_room_surface(icw, carriage.unit_number, wagon.chunk_position)
            Public.create_wagon_room(icw, wagon)
        elseif wagon.room_build then
            building = true
        elseif (rebuild or not icw.layout_migrated) and not restore_room_access(icw, wagon) then
            ready = false
        end
    end
    if ready and not building and #carriages > 1 then
        construct_train(icw, batch, carriages, rebuild)
    end
    return ready
end

function Public.request_layout_migration()
    local icw = ICW.get()
    if not icw.layout_migrated and next(icw.wagons) then
        Public.request_reconstruction()
    end
end

function Public.reconstruct_all_trains(reset_carriages)
    if WPT.get('final_battle') then
        return false
    end

    local icw = ICW.get()
    if icw.reconstruction then
        icw.reconstruction_requested = true
        icw.reconstruction_reset_requested = icw.reconstruction_reset_requested or reset_carriages
        return true
    end

    local rebuild = reset_carriages or icw.reconstruction_reset_requested
    icw.reconstruction_pending = false
    icw.reconstruction_requested = nil
    icw.reconstruction_reset_requested = nil
    local batch = { pending = 0, layouts = {} }
    icw.reconstruction = batch

    local rolling_stock = {}
    for unit_number, wagon in pairs(icw.wagons) do
        if validate_entity(wagon.entity) then
            local train = wagon.entity.train
            if train then
                rolling_stock[train.id] = train
            end
        else
            if wagon.light and wagon.light.valid then
                wagon.light.destroy()
            end
            clear_saved_carriages(icw, unit_number)
            kick_players_from_surface(wagon)
            kill_wagon_doors(icw, wagon)
            clear_room_area(icw, wagon.surface, wagon.area)
            icw.wagons[unit_number] = nil
            if icw.current_wagon_index == unit_number then
                icw.current_wagon_index = nil
            end
        end
    end

    icw.trains = {}
    local locomotive = WPT.get('locomotive')
    local all_ready = true
    for train_id, train in pairs(rolling_stock) do
        local ok, ready = pcall(prepare_train, icw, batch, train, locomotive, rebuild)
        if not ok or not ready then
            all_ready = false
            log('could not prepare train ' .. train_id .. ': ' .. (ok and 'wagon room was unavailable' or tostring(ready)))
        end
    end
    icw.layout_migrated = icw.layout_migrated or all_ready

    finish_reconstruction(icw, batch)
    return true
end

function Public.item_transfer()
    local icw = ICW.get()
    local wagon
    icw.current_wagon_index, wagon = next(icw.wagons, icw.current_wagon_index)
    if not wagon then
        return
    end
    if validate_entity(wagon.entity) and wagon.transfer_entities then
        for _, e in pairs(wagon.transfer_entities) do
            if validate_entity(e) then
                transfer_functions[e.name](wagon, e)
            end
        end
    end
end

function Public.toggle_auto(icw, player)
    local player_data = get_player_data(icw, player)
    local switch = player.gui.left.icw_main_frame['icw_auto_switch']
    if switch.switch_state == 'left' then
        player_data.auto = true
    elseif switch.switch_state == 'right' then
        player_data.auto = false
    end
end

function Public.draw_minimap(icw, player, surface, position)
    if not ICW.get('icw_minimap_enabled') then
        return
    end
    if not (surface and surface.valid) then
        return
    end
    local player_data = get_player_data(icw, player)
    local frame = player.gui.left.icw_main_frame
    if not frame then
        frame = player.gui.left.add({ type = 'frame', direction = 'vertical', name = 'icw_main_frame', caption = { 'mtn_v3_minimap.minimap' } })
    end
    local element = frame['icw_sub_frame']
    -- if not frame.icw_auto_switch then
    --     frame.add({ type = 'switch', name = 'icw_auto_switch', allow_none_state = false, left_label_caption = { 'gui.map_on' }, right_label_caption = { 'gui.map_off' } })
    -- end
    if not element then
        element =
            player.gui.left.icw_main_frame.add(
                {
                    type = 'camera',
                    position = position,
                    name = 'icw_sub_frame',
                    surface_index = surface.index,
                    zoom = player_data.zoom,
                    tooltip = { 'mtn_v3_minimap.controls' }
                }
            )
        element.style.margin = 1
        element.style.minimal_height = player_data.map_size
        element.style.minimal_width = player_data.map_size
        return
    end

    element.position = position
end

function Public.update_minimap()
    local icw = ICW.get()
    for _, player in pairs(game.connected_players) do
        if player and player.valid then
            local player_data = get_player_data(icw, player)
            if player.character and player.character.valid then
                local wagon = get_wagon_for_entity(icw, player.character)
                if wagon and player_data.auto then
                    if wagon and wagon.entity and wagon.entity.valid then
                        Public.draw_minimap(icw, player, wagon.entity.surface, wagon.entity.position)
                    end
                end
            end
        end
    end
end

function Public.toggle_minimap(icw, event)
    local element = event.element
    if not element then
        return
    end
    if not element.valid then
        return
    end
    if element.name ~= 'icw_sub_frame' then
        return
    end
    local player = game.players[event.player_index]
    if player.controller_type == defines.controllers.remote then
        return
    end

    local is_spamming = SpamProtection.is_spamming(player, 5, 'ICW Toggle Minimap')
    if is_spamming then
        return
    end
    local player_data = get_player_data(icw, player)
    if event.button == defines.mouse_button_type.right then
        player_data.zoom = player_data.zoom - 0.07
        if player_data.zoom < 0.07 then
            player_data.zoom = 0.07
        end
        element.zoom = player_data.zoom
        return
    end
    if event.button == defines.mouse_button_type.left then
        player_data.zoom = player_data.zoom + 0.07
        if player_data.zoom > 2 then
            player_data.zoom = 2
        end
        element.zoom = player_data.zoom
        return
    end
    if event.button == defines.mouse_button_type.middle then
        player_data.map_size = player_data.map_size + 50
        if player_data.map_size > 650 then
            player_data.map_size = 250
        end
        element.style.minimal_height = player_data.map_size
        element.style.minimal_width = player_data.map_size
        element.style.maximal_height = player_data.map_size
        element.style.maximal_width = player_data.map_size
        return
    end
end

function Public.on_player_or_robot_built_tile(event)
    local surface = game.surfaces[event.surface_index]
    local starting_planet = WPT.get_planet()
    if string.sub(surface.name, 0, #starting_planet) == starting_planet then
        return
    end

    local tiles = event.tiles
    if not tiles then
        return
    end

    for _, v in pairs(tiles) do
        local old_tile = v.old_tile
        if old_tile.name == 'water' then
            surface.set_tiles({ { name = 'water', position = v.position } }, true)
        end
    end
end

function Public.on_entity_cloned(source, destination)
    LinkedChests.migrate(source, destination)
end

Public.get_player_data = get_player_data

return Public
