local Public = require 'modules.wave_defense.core'
local Event = require 'utils.event'
local BiterHealthBooster = require 'modules.biter_health_booster_v2'
local Difficulty = require 'modules.difficulty_vote_by_amount'
local Alert = require 'utils.alert'
local Server = require 'utils.server'
local Collapse = require 'modules.collapse'
local Math = require 'utils.math.math'
local Tactics = require 'modules.wave_defense.tactics'
local Task = require 'utils.task_token'

Collapse.read_tables_only = true
require 'modules.wave_defense.wave_lanes'

local raise = Event.raise
local check_if_near_target
local chase_distance = 40
local chase_cooldown = 900

local function valid(userdata)
    if not (userdata and userdata.valid) then
        return false
    end
    return true
end

local function normalize_spawn_position()
    local collapse_spawn_position = Collapse.get_position()
    local inverted = Public.get('inverted')
    local spawn_along_x = Public.get('spawn_along_x')
    local new_pos
    if spawn_along_x then
        new_pos = { x = collapse_spawn_position.x, y = 0 }
        if inverted then
            new_pos.x = new_pos.x + 40
        end
    else
        new_pos = { x = 0, y = collapse_spawn_position.y }
        if inverted then
            new_pos.y = new_pos.y + 40
        end
    end
    Public.set_spawn_position(new_pos)
    return new_pos
end

local function find_initial_spot(surface, position)
    local pos = surface.find_non_colliding_position('boiler', position, 128, 1)
    if not pos then
        pos = surface.find_non_colliding_position('boiler', position, 148, 1)
    end
    if not pos then
        pos = surface.find_non_colliding_position('boiler', position, 164, 1)
    end
    if not pos then
        pos = surface.find_non_colliding_position('boiler', position, 200, 1)
    end
    if not pos then
        pos = position
    end

    if not pos then
        pos = position
    end

    Public.set('spot', pos)
    return pos
end

local function is_closer(pos1, pos2, pos)
    return ((pos1.x - pos.x) ^ 2 + (pos1.y - pos.y) ^ 2) < ((pos2.x - pos.x) ^ 2 + (pos2.y - pos.y) ^ 2)
end

local function shuffle_distance(tbl, position)
    local size = #tbl
    for i = size, 1, -1 do
        local rand = Math.random(size)
        if is_closer(tbl[i].position, tbl[rand].position, position) and i > rand then
            tbl[i], tbl[rand] = tbl[rand], tbl[i]
        end
    end
    return tbl
end

local function remove_trees(entity)
    if not valid(entity) then
        return
    end
    local surface = entity.surface
    local radius = 10
    local pos = entity.position
    local area = { { pos.x - radius, pos.y - radius }, { pos.x + radius, pos.y + radius } }

    -- Find all trees within the bounding rectangle
    local trees = surface.find_entities_filtered { area = area, type = 'tree' }
    if #trees > 0 then
        for _, tree in pairs(trees) do
            if tree and tree.valid then
                local dx = tree.position.x - pos.x
                local dy = tree.position.y - pos.y
                local distance_squared = dx * dx + dy * dy

                if distance_squared <= radius * radius then
                    tree.destroy()
                end
            end
        end
    end
end

local function remove_rocks(entity)
    if not valid(entity) then
        return
    end
    local surface = entity.surface
    local radius = 10
    local pos = entity.position
    local area = { { pos.x - radius, pos.y - radius }, { pos.x + radius, pos.y + radius } }
    local rocks = surface.find_entities_filtered { area = area, type = 'simple-entity' }
    if #rocks > 0 then
        for _, rock in pairs(rocks) do
            if rock and rock.valid then
                local dx = rock.position.x - pos.x
                local dy = rock.position.y - pos.y
                local distance_squared = dx * dx + dy * dy

                if distance_squared <= radius * radius then
                    rock.destroy()
                end
            end
        end
    end
end

local function fill_tiles(entity, size)
    if not valid(entity) then
        return
    end
    local surface = entity.surface
    local radius = size or 10
    local pos = entity.position
    local t =
    {
        'water',
        'water-green',
        'water-mud',
        'water-shallow',
        'deepwater',
        'deepwater-green'
    }
    local area = { { pos.x - radius, pos.y - radius }, { pos.x + radius, pos.y + radius } }
    local tiles = surface.find_tiles_filtered { area = area, name = t }
    if #tiles > 0 then
        for _, tile in pairs(tiles) do
            local dx = tile.position.x - pos.x
            local dy = tile.position.y - pos.y
            local distance_squared = dx * dx + dy * dy

            if distance_squared <= radius * radius then
                surface.set_tiles({ { name = 'sand-1', position = tile.position } }, true)
            end
        end
    end
    Public.debug_print('fill_tiles - filled tiles cause we found non-placable tiles.')
end

local function get_spawn_pos(spawner)
    local surface_index = Public.get('surface_index')
    local surface = game.surfaces[surface_index]
    if not surface then
        return Public.debug_print('get_spawn_pos - surface was not valid?')
    end

    local c = 0

    ::retry::

    local initial_position = Public.get('spawn_position')
    local target = Public.get('target')

    local inverted = Public.get('inverted')
    if not spawner then
        if inverted then
            if initial_position.y - target.position.y < -10 then
                initial_position = { x = initial_position.x, y = initial_position.y + 50 }
            end
            if initial_position.y - target.position.y > 10 then
                initial_position = { x = initial_position.x, y = initial_position.y - 10 }
            end
        end
    end

    local located_position
    if not spawner then
        located_position = find_initial_spot(surface, initial_position)
    else
        located_position = initial_position
    end
    local valid_position = surface.find_non_colliding_position('stone-furnace', located_position, 32, 1)
    local debug = Public.get('debug')
    if debug then
        if valid_position then
            local x = valid_position.x
            local y = valid_position.y
            game.print(string.format('[gps=%.1f,%.1f,%s]', x, y, surface.name))
        end
    end

    if not valid_position then
        local remove_entities = Public.get('remove_entities')
        if remove_entities then
            c = c + 1
            valid_position = Public.get('spawn_position')
            Public.debug_print(serpent.block('valid_position - x:' .. valid_position.x .. ' y:' .. valid_position.y))
            remove_trees({ surface = surface, position = valid_position, valid = true })
            remove_rocks({ surface = surface, position = valid_position, valid = true })
            fill_tiles({ surface = surface, position = valid_position, valid = true })
            Public.set('spot', 'nil')
            if c == 5 then
                return Public.debug_print('get_spawn_pos - we could not find a spawning pos?')
            end
            goto retry
        else
            return Public.debug_print('get_spawn_pos - we could not find a spawning pos?')
        end
    end

    Public.debug_print(serpent.block('valid_position - x:' .. valid_position.x .. ' y:' .. valid_position.y))

    return valid_position
end

local function is_unit_valid(biter, max_biter_age, tick)
    if not biter.entity then
        Public.debug_print('is_unit_valid - unit destroyed - does no longer exist')
        return false
    end
    if not biter.entity.valid then
        Public.debug_print('is_unit_valid - unit destroyed - invalid')
        return false
    end
    if biter.spawn_tick + max_biter_age < tick then
        Public.debug_print('is_unit_valid - unit destroyed - timed out')
        return false
    end
    return true
end

local function refresh_active_unit_threat()
    local threat_values = Public.get('threat_values')
    local active_biter_threat = Public.get('active_biter_threat')
    local generated_units = Public.get('generated_units')
    Public.debug_print('refresh_active_unit_threat - current value ' .. active_biter_threat)
    local biter_health_boost = BiterHealthBooster.get('biter_health_boost')
    local biter_threat = 0
    local biter_count = 0
    for k, biter in pairs(generated_units.active_biters) do
        if valid(biter.entity) then
            biter_threat = biter_threat + (biter.threat or (threat_values[biter.entity.name] or 1) * biter_health_boost)
            biter_count = biter_count + 1
        else
            generated_units.active_biters[k] = nil
        end
    end
    Public.set('active_biter_count', biter_count)
    Public.set('active_biter_threat', Math.round(biter_threat, 2))
    Public.debug_print('refresh_active_unit_threat - new value ' .. active_biter_threat)
    if generated_units.unit_group_pos.index > 500 then
        generated_units.unit_group_pos.positions = {}
        generated_units.unit_group_pos.index = 0
    end
end

local function destroy_tracked_entity(entity)
    if not (entity and entity.valid) then
        return
    end
    local ok, segmented = pcall(function ()
        return entity.segmented_unit
    end)

    if ok and segmented and segmented.valid then
        segmented.destroy()
        return
    end
    entity.destroy()
end

local function time_out_biters()
    local generated_units = Public.get('generated_units')
    local active_biter_count = Public.get('active_biter_count')
    local max_active_biters = Public.get('max_active_biters')
    local valid_enemy_forces = Public.get('valid_enemy_forces')
    local threat_values = Public.get('threat_values')

    if active_biter_count < 0 then
        Public.set('active_biter_count', 0)
        Public.debug_print('Resetting active_biter_count')
    elseif active_biter_count > max_active_biters then
        Public.set('active_biter_count', max_active_biters)
        Public.debug_print('Resetting active_biter_count')
    end

    local biter_health_boost = BiterHealthBooster.get('biter_health_boost')
    local max_biter_age = Public.get('max_biter_age')
    local tick = game.tick
    local removed_count = 0
    local removed_threat = 0

    for k, biter in pairs(generated_units.active_biters) do
        if not is_unit_valid(biter, max_biter_age, tick) then
            removed_count = removed_count + 1
            removed_threat = removed_threat + (biter.threat or 0)
            local entity = biter.entity
            if entity and entity.valid then
                if not biter.threat then
                    removed_threat = removed_threat + (threat_values[entity.name] or 1) * biter_health_boost
                end
                if valid_enemy_forces[entity.force.name] then
                    destroy_tracked_entity(entity)
                end
            end
            Public.debug_print('time_out_biters: ' .. k .. ' got deleted.')
            generated_units.active_biters[k] = nil
        end
    end

    if removed_count > 0 then
        local biter_count = Public.get('active_biter_count')
        local biter_threat = Public.get('active_biter_threat')
        Public.set('active_biter_count', Math.max(0, biter_count - removed_count))
        Public.set('active_biter_threat', Math.max(0, Math.round(biter_threat - removed_threat, 2)))
    end
end

local function get_random_close_spawner()
    local generated_units = Public.get('generated_units')
    local target = Public.get('target')
    local get_random_close_spawner_attempts = Public.get('get_random_close_spawner_attempts')
    local center = target.position
    local compacted = {}
    for _, nest in pairs(generated_units.nests) do
        if nest and nest.valid then
            compacted[#compacted + 1] = nest
        end
    end
    generated_units.nests = compacted
    if not compacted[1] then
        return false
    end
    local spawner
    for _ = 1, get_random_close_spawner_attempts, 1 do
        local spawner_2 = compacted[Math.random(1, #compacted)]
        if spawner_2 and spawner_2.valid then
            if not spawner or (center.x - spawner_2.position.x) ^ 2 + (center.y - spawner_2.position.y) ^ 2 < (center.x - spawner.position.x) ^ 2 + (center.y - spawner.position.y) ^ 2 then
                spawner = spawner_2
                if spawner and spawner.position then
                    Public.debug_print('get_random_close_spawner - Found at x' .. spawner.position.x .. ' y' .. spawner.position.y)
                end
            end
        end
    end
    return spawner
end

local function get_random_character()
    local characters = {}
    local surface_index = Public.get('surface_index')
    local p = game.connected_players
    for _, player in pairs(p) do
        if player.character then
            if player.character.valid then
                if player.character.surface.index == surface_index then
                    characters[#characters + 1] = player.character
                end
            end
        end
    end
    if not characters[1] then
        return
    end
    return characters[Math.random(1, #characters)]
end

local function set_main_target()
    local target = Public.get('target')
    if target then
        if target.valid then
            return
        end
    end

    local unit_groups_size = Public.get('unit_groups_size')
    if unit_groups_size < 0 then
        unit_groups_size = 0
    end
    Public.set('unit_groups_size', unit_groups_size)

    local sec_target = Public.get_side_target()
    if not sec_target then
        sec_target = get_random_character()
    end
    if not sec_target then
        return
    end

    Public.set('target', sec_target)
    raise(ServerCommands.events.on_target_aquired, { target = target })
    Public.debug_print('set_main_target -- New main target ' .. sec_target.name .. ' at position x' .. sec_target.position.x .. ' y' .. sec_target.position.y .. ' selected.')
end

local function set_group_spawn_position(surface)
    local spawner = get_random_close_spawner()
    if not spawner then
        return
    end
    local position = surface.find_non_colliding_position('behemoth-biter', spawner.position, 128, 1)
    if not position then
        return
    end
    Public.set('spawn_position', { x = position.x, y = position.y })
    local spawn_position = get_spawn_pos(true)
    if spawn_position then
        Public.debug_print('set_group_spawn_position -- Changed position to x' .. spawn_position.x .. ' y' .. spawn_position.y .. '.')
    end
end

local function set_enemy_evolution()
    local wave_number = Public.get('wave_number')
    local generated_units = Public.get('generated_units')
    local threat = Public.get('threat')
    local evolution_factor = wave_number * 0.0012
    local enemy = game.forces.enemy

    local biter_health_boost = 1

    if evolution_factor > 1 then
        evolution_factor = 1
    end

    if not next(generated_units.active_biters) then
        Public.set('active_biter_count', 0)
    end

    if threat > 50000 then
        biter_health_boost = Math.round(biter_health_boost + (threat - 50000) * 0.000033, 3)
    end

    BiterHealthBooster.set('biter_health_boost', biter_health_boost)

    local surface_index = Public.get('surface_index')

    if enemy.get_evolution_factor(surface_index) == 1 and evolution_factor == 1 then
        return
    end

    enemy.set_evolution_factor(evolution_factor, surface_index)

    raise(ServerCommands.events.on_evolution_factor_changed, { evolution_factor = evolution_factor })
end

local function can_units_spawn()
    local threat = Public.get('threat')

    if threat <= 0 then
        Public.debug_print('can_units_spawn - threat too low')
        time_out_biters()
        return false
    end

    local active_biter_count = Public.get('active_biter_count')
    local max_active_biters = Public.get('max_active_biters')
    if active_biter_count >= max_active_biters then
        Public.debug_print('can_units_spawn - active biter count too high')
        time_out_biters()
        return false
    end

    local active_biter_threat = Public.get('active_biter_threat')
    if active_biter_threat >= threat then
        Public.debug_print('can_units_spawn - active biter threat too high (' .. active_biter_threat .. ')')
        time_out_biters()
        return false
    end
    return true
end

local function get_active_unit_groups_count()
    local generated_units = Public.get('generated_units')
    local count = 0

    for k, g in pairs(generated_units.unit_groups) do
        if g.valid then
            if #g.members > 0 then
                count = count + 1
            else
                g.destroy()
                generated_units.unit_groups[k] = nil
                local unit_groups_size = Public.get('unit_groups_size')
                Public.set('unit_groups_size', unit_groups_size - 1)
            end
        else
            generated_units.unit_groups[k] = nil
            generated_units.unit_group_pos.positions[k] = nil
            local unit_groups_size = Public.get('unit_groups_size')
            Public.set('unit_groups_size', unit_groups_size - 1)
            if generated_units.unit_group_last_command[k] then
                generated_units.unit_group_last_command[k] = nil
            end
            if generated_units.group_path_cooldown then
                generated_units.group_path_cooldown[k] = nil
            end
        end
    end
    Public.debug_print('Active unit group count: ' .. count)
    return count
end

local track_segmented_unit_token
track_segmented_unit_token =
    Task.register(
        function (event)
            local unit = event.unit
            if not (unit and unit.valid) then
                return
            end

            local segment = unit.segments[1]
            local head = segment and segment.entity
            if not (head and head.valid) then
                if event.tries < 10 then
                    event.tries = event.tries + 1
                    Task.set_timeout_in_ticks(10, track_segmented_unit_token, event)
                else
                    unit.destroy()
                end
                return
            end

            local generated_units = Public.get('generated_units')
            if event.is_boss then
                generated_units.boss_units = generated_units.boss_units or {}
                table.insert(generated_units.boss_units, head)
            end
            generated_units.active_biters[head.unit_number] = { entity = head, spawn_tick = game.tick, threat = event.threat }

            Public.set('active_biter_count', Public.get('active_biter_count') + 1)
            Public.set('active_biter_threat', Public.get('active_biter_threat') + event.threat)
        end
    )

local function spawn_biter(surface, position, fs, is_boss_biter, unit_settings, only_spitters, spawn_context, block_segmented)
    if not (fs and fs.bypass) and not is_boss_biter and not can_units_spawn() then
        return false
    end

    local wave_number = spawn_context and spawn_context.wave_number or Public.get('wave_number')

    local final_battle = Public.get('final_battle')
    local boosted_health = BiterHealthBooster.get('biter_health_boost')
    local threat_values = Public.get('threat_values')

    local function get_biter_name()
        local name
        local roll_boss = (fs and fs.random_bosses or is_boss_biter and wave_number > 1000)
        local roll_spitter = (only_spitters or Math.random(1, 100) > 73)

        if roll_boss then
            name = Public.wave_defense_roll_boss_name()
        end

        if not name then
            if roll_spitter then
                name = Public.wave_defense_roll_spitter_name(spawn_context and spawn_context.spitter_raffle)
            else
                name = Public.wave_defense_roll_biter_name(spawn_context and spawn_context.biter_raffle)
            end
        end

        return name
    end

    local name = get_biter_name()
    if not name or name == '' then
        Server.output_script_data('spawn_biter - name was nil?')
        return false
    end

    local old_position = position
    if Public.get('enable_random_spawn_positions') then
        local offset_x = Math.random(1, 10)
        local offset_y = Math.random(1, 10)
        position = { x = position.x + offset_x, y = position.y + offset_y }
    end

    position = surface.find_non_colliding_position('steel-chest', position, 3, 1) or old_position

    local es_settings = Public.get_es('settings')
    local force = spawn_context and spawn_context.force or (es_settings.enabled and es_settings.force_name) or 'enemy'

    local entity_data = { name = name, position = position, force = force }
    if not surface.can_place_entity(entity_data) then return false, 'blocked' end

    local proto = prototypes.entity[name]
    local biter
    if proto and proto.type == 'segmented-unit' then
        if block_segmented then return false, 'blocked' end
        local unit = surface.create_segmented_unit({ name = name, position = position, force = force })
        if not (unit and unit.valid) then return false, 'blocked' end
        Task.set_timeout_in_ticks(1, track_segmented_unit_token, {
            unit = unit,
            is_boss = is_boss_biter,
            threat = Math.round((threat_values[name] or 1) * boosted_health, 2),
            tries = 0
        })
        return false, 'segmented'
    else
        biter = surface.create_entity(entity_data)
    end
    if not (biter and biter.valid) then return false, 'blocked' end

    if biter.type == 'unit' or biter.type == 'spider-unit' then
        biter.ai_settings.allow_destroy_when_commands_fail = true
        biter.ai_settings.allow_try_return_to_spawner = false
        biter.ai_settings.do_separation = true
    end

    local function apply_unit_health_boost()
        local increase = Public.get('increase_health_per_wave')
        local threshold = Public.get('boost_units_when_wave_is_above')

        if not (increase and wave_number >= threshold) or is_boss_biter then return end

        local modified = Public.get('modified_unit_health')
        local scale = unit_settings.scale_units_by_health[biter.name] or 1
        local final_health = Math.max(1, Math.round(modified.current_value * scale, 3))

        Public.debug_print_health('final_health - unit: ' .. biter.name .. ' with h-m: ' .. final_health)
        BiterHealthBooster.add_unit(biter, final_health)
    end

    local function apply_boss_health_boost()
        if not is_boss_biter then return end

        local boss_threshold = Public.get('boost_bosses_when_wave_is_above')
        local increase_boss = Public.get('increase_boss_health_per_wave')
        local modified_boss = Public.get('modified_boss_unit_health')

        local boss_health = modified_boss.current_value

        if biter.name:find('boss') then
            boss_health = 10
        end

        if wave_number >= boss_threshold then
            if final_battle then
                local add_value = modified_boss.current_value * 0.5
                BiterHealthBooster.add_boss_unit(biter, boss_health + add_value, 0.55)
            elseif increase_boss then
                BiterHealthBooster.add_boss_unit(biter, boss_health, 0.55)
            else
                BiterHealthBooster.add_boss_unit(biter, boosted_health * 5, 0.55)
            end
        else
            BiterHealthBooster.add_boss_unit(biter, boosted_health * 5, 0.55)
        end
    end

    apply_unit_health_boost()
    apply_boss_health_boost()

    local generated_units = Public.get('generated_units')
    if is_boss_biter then
        generated_units.boss_units = generated_units.boss_units or {}
        table.insert(generated_units.boss_units, biter)
    end

    local threat = Math.round((threat_values[name] or 1) * boosted_health, 2)
    generated_units.active_biters[biter.unit_number] = { entity = biter, spawn_tick = game.tick, threat = threat }

    Public.set('active_biter_count', Public.get('active_biter_count') + 1)
    Public.set('active_biter_threat', Public.get('active_biter_threat') + threat)

    return biter
end


local function spawn_worm(surface, position, is_boss_worm)
    local boosted_health = BiterHealthBooster.get('biter_health_boost')

    local name = Public.wave_defense_roll_worm_name()
    if not name then
        return false
    end

    local old_position = position

    local enable_random_spawn_positions = Public.get('enable_random_spawn_positions')

    if enable_random_spawn_positions then
        if Public.get('spawn_along_x') then
            if Math.random(1, 3) == 1 then
                position = { x = (position.x + Math.random(1, 10)), y = (-1 * (position.y + Math.random(1, 10))) }
            else
                position = { x = (position.x + Math.random(1, 10)), y = (position.y + Math.random(1, 10)) }
            end
        else
            if Math.random(1, 3) == 1 then
                position = { x = (-1 * (position.x + Math.random(1, 10))), y = (position.y + Math.random(1, 10)) }
            else
                position = { x = (position.x + Math.random(1, 10)), y = (position.y + Math.random(1, 10)) }
            end
        end
    end

    position = surface.find_non_colliding_position('steel-chest', position, 3, 1)
    if not position then
        position = old_position
    end

    local force = 'enemy'
    local es_settings = Public.get_es('settings')

    if es_settings.enabled then
        force = es_settings.force_name
    end

    local worm = surface.create_entity({ name = name, position = position, force = force })
    local increase_health_per_wave = Public.get('increase_health_per_wave')
    local boost_units_when_wave_is_above = Public.get('boost_units_when_wave_is_above')
    local boost_bosses_when_wave_is_above = Public.get('boost_bosses_when_wave_is_above')
    local wave_number = Public.get('wave_number')

    if (increase_health_per_wave and (wave_number >= boost_units_when_wave_is_above)) and not is_boss_worm then
        local modified_unit_health = Public.get('modified_unit_health')
        local unit_settings = Public.get('unit_settings')
        local final_health = Math.round(modified_unit_health.current_value * (unit_settings.scale_worms_by_health[worm.name] and unit_settings.scale_worms_by_health[worm.name] or 1), 3)
        if final_health < 1 then
            final_health = 1
        end
        Public.debug_print_health('final_health - unit: ' .. worm.name .. ' with h-m: ' .. final_health)
        BiterHealthBooster.add_unit(worm, final_health)
    end

    if is_boss_worm then
        if (wave_number >= boost_bosses_when_wave_is_above) then
            local increase_boss_health_per_wave = Public.get('increase_boss_health_per_wave')
            if increase_boss_health_per_wave then
                local modified_boss_unit_health = Public.get('modified_boss_unit_health')
                BiterHealthBooster.add_boss_unit(worm, modified_boss_unit_health.current_value, 0.55)
            else
                local sum = boosted_health * 5
                BiterHealthBooster.add_boss_unit(worm, sum, 0.55)
            end
        else
            local sum = boosted_health * 5
            BiterHealthBooster.add_boss_unit(worm, sum, 0.55)
        end
    end

    return worm
end

local function increase_biter_damage(force)
    local increase_damage_per_wave = Public.get('increase_damage_per_wave')
    if not increase_damage_per_wave then
        return
    end

    local e = force or game.forces.enemy
    local new = Difficulty.get('value') * 0.04
    local melee = new
    local bio = new - 0.02
    local e_old_melee = e.get_ammo_damage_modifier('melee')
    local e_old_biological = e.get_ammo_damage_modifier('biological')
    local e_old_speed_melee = e.get_gun_speed_modifier('melee')
    local e_old_speed_biological = e.get_gun_speed_modifier('biological')

    Public.debug_print('Melee damage: ' .. melee + e_old_melee)
    Public.debug_print('Biological damage: ' .. bio + e_old_biological)

    Public.debug_print('Melee speed: ' .. melee + e_old_speed_melee)
    Public.debug_print('Biological speed: ' .. bio + e_old_speed_biological)

    e.set_ammo_damage_modifier('melee', melee + e_old_melee)
    e.set_ammo_damage_modifier('biological', bio + e_old_biological)

    e.set_gun_speed_modifier('melee', melee + e_old_speed_melee)
    e.set_gun_speed_modifier('biological', bio + e_old_speed_biological)
end

local function increase_biters_health()
    local increase_health_per_wave = Public.get('increase_health_per_wave')
    if not increase_health_per_wave then
        return
    end

    -- this sets normal units health
    local modified_unit_health = Public.get('modified_unit_health')
    if modified_unit_health.current_value > modified_unit_health.limit_value then
        modified_unit_health.current_value = modified_unit_health.limit_value
    end
    Public.debug_print_health('modified_unit_health.current_value: ' .. modified_unit_health.current_value)
    Public.set('modified_unit_health').current_value = modified_unit_health.current_value + modified_unit_health.health_increase_per_boss_wave

    -- this sets boss units health
    local modified_boss_unit_health = Public.get('modified_boss_unit_health')
    if modified_boss_unit_health.current_value > modified_boss_unit_health.limit_value then
        modified_boss_unit_health.current_value = modified_boss_unit_health.limit_value
    end
    Public.debug_print_health('modified_boss_unit_health.current_value: ' .. modified_boss_unit_health.current_value)
    Public.set('modified_boss_unit_health').current_value = modified_boss_unit_health.current_value + modified_boss_unit_health.health_increase_per_boss_wave
end

local function increase_unit_group_size()
    local increase_average_unit_group_size = Public.get('increase_average_unit_group_size')
    if not increase_average_unit_group_size then
        return
    end

    local boost_spawner_sizes_wave_is_above = Public.get('boost_spawner_sizes_wave_is_above')
    local wave_number = Public.get('wave_number')

    if (wave_number >= boost_spawner_sizes_wave_is_above) then
        local average_unit_group_size = Public.get('average_unit_group_size')
        local new_average_unit_group_size = average_unit_group_size + 1

        if new_average_unit_group_size > 128 then
            new_average_unit_group_size = 128
        end

        Public.set('average_unit_group_size', new_average_unit_group_size)
        Public.debug_print_health('average_unit_group_size - ' .. new_average_unit_group_size)
    end
end

local function set_multi_command()
    local surface_index = Public.get('surface_index')
    local surface = game.get_surface(surface_index)
    if not surface or not surface.valid then
        return
    end

    local target = Public.get('target')
    if not valid(target) then
        Event.raise(ServerCommands.events.on_primary_target_missing)
        return
    end

    local es_settings = Public.get_es('settings')

    local force = es_settings.enabled and es_settings.force_name or 'enemy'

    local ok, err = pcall(function ()
        surface.set_multi_command(
            {
                command =
                {
                    type = defines.command.attack,
                    target = target,
                    distraction = defines.distraction.none
                },
                unit_count = 256,
                force = force,
                unit_search_distance = 1024
            }
        )
    end)

    if not ok then
        Server.output_script_data('[WaveDefense] set_multi_command failed - surface: ' .. surface.name .. ' (index: ' .. surface_index .. ') force: ' .. force .. ' target: ' .. target.name .. ' x:' .. target.position.x .. ' y:' .. target.position.y .. ' error: ' .. tostring(err))
    end
end

local function increase_max_active_unit_groups()
    local _increase_max_active_unit_groups = Public.get('increase_max_active_unit_groups')
    if not _increase_max_active_unit_groups then
        return
    end

    local boost_spawner_sizes_wave_is_above = Public.get('boost_spawner_sizes_wave_is_above')
    local wave_number = Public.get('wave_number')

    if (wave_number >= boost_spawner_sizes_wave_is_above) then
        local max_active_unit_groups = Public.get('max_active_unit_groups')
        local new_max_active_unit_groups = max_active_unit_groups + 1

        if new_max_active_unit_groups > 64 then
            new_max_active_unit_groups = 64
        end

        Public.set('max_active_unit_groups', new_max_active_unit_groups)
        Public.debug_print_health('max_active_unit_groups - ' .. new_max_active_unit_groups)
    end
end

local function set_next_wave()
    local wave_number = Public.get('wave_number')
    Public.set('wave_number', wave_number + 1)
    wave_number = Public.get('wave_number')

    local event_data = {}

    local threat_gain_multiplier = Public.get('threat_gain_multiplier')
    local threat_gain = wave_number * threat_gain_multiplier

    if wave_number > 1000 then
        threat_gain = threat_gain * (wave_number * 0.001)
    end
    if wave_number % 50 == 0 then
        increase_unit_group_size()
    end
    if wave_number % 200 == 0 then
        increase_max_active_unit_groups()
    end

    event_data.wave_number = wave_number

    if wave_number % 50 == 0 then
        increase_biter_damage()
        increase_biters_health()
        Public.set('boss_wave', true)
        event_data.boss_wave = true
        Public.set('boss_wave_warning', true)
        local alert_boss_wave = Public.get('alert_boss_wave')
        local wave_lanes = Public.get('wave_lanes')
        local spawn_position = wave_lanes and wave_lanes.position
        if not spawn_position or Public.hides_wave_plan() then
            spawn_position = get_spawn_pos()
        end
        if alert_boss_wave then
            local msg = 'Boss Wave: ' .. wave_number
            local pos =
            {
                position = spawn_position
            }
            Alert.alert_all_players_location(pos, msg, { r = 0.8, g = 0.1, b = 0.1 })
        end
        threat_gain = threat_gain * 2
    else
        local boss_wave_warning = Public.get('boss_wave_warning')
        if boss_wave_warning then
            Public.set('boss_wave_warning', false)
        end
    end

    local log_wave_to_discord = Public.get('log_wave_to_discord')

    if wave_number % 100 == 0 and log_wave_to_discord then
        Server.to_discord_embed('Current wave: ' .. wave_number)
    end

    local threat = Public.get('threat')
    Public.set('threat', threat + Math.floor(threat_gain))

    local wave_enforced = Public.get('wave_enforced')
    local next_wave = Public.get('next_wave')
    local wave_interval = Public.get('wave_interval')
    event_data.next_wave = next_wave
    event_data.wave_interval = wave_interval
    event_data.threat_gain = threat_gain
    if not wave_enforced then
        Public.set('last_wave', next_wave)
        Public.set('next_wave', game.tick + wave_interval)
    end

    local wave_pulse = Public.get('wave_pulse')
    if wave_pulse then
        Public.set('wave_pulse_groups', Math.clamp(2 + Math.floor(wave_number / 300), 2, 4))
    end

    Public.update_wave_lane()
    raise(ServerCommands.events.on_wave_created, event_data)
end

local function reform_group(group)
    local unit_group_command_step_length = Public.get('unit_group_command_step_length')
    local group_position = { x = group.position.x, y = group.position.y }
    local step_length = unit_group_command_step_length
    local generated_units = Public.get('generated_units')
    local position = group.surface.find_non_colliding_position('biter-spawner', group_position, step_length, 4)
    if position then
        local new_group = group.surface.create_unit_group { position = position, force = group.force }
        for _, biter in pairs(group.members) do
            if string.find(biter.name, 'demolisher') then
                Public.debug_print('reform_group - demolisher was added to new group but cannot be controlled')
            else
                new_group.add_member(biter)
                local state = Public.get_unit and Public.get_unit(biter.unit_number)
                if state and state.group == group then state.group = new_group end
            end
        end
        Public.debug_print('Creating new unit group, because old one was stuck.')
        generated_units.unit_groups[new_group.unique_id] = new_group
        generated_units.unit_group_pos.positions[new_group.unique_id] = { position = { x = new_group.position.x, y = new_group.position.y }, index = 0 }
        local unit_groups_size = Public.get('unit_groups_size')
        Public.set('unit_groups_size', unit_groups_size + 1)

        local tactics = generated_units.group_tactics
        if tactics and tactics[group.unique_id] then
            tactics[new_group.unique_id] = tactics[group.unique_id]
            tactics[group.unique_id] = nil
        end
        local pending = generated_units.pending_spawns
        local stream = pending and pending[group.unique_id]
        if stream then
            pending[group.unique_id] = nil
            stream.unit_group = new_group
            stream.event_data.unit_group = new_group
            pending[new_group.unique_id] = stream
        end

        return new_group
    else
        Public.debug_print('Destroying stuck group.')
        if generated_units.unit_groups[group.unique_id] then
            if generated_units.unit_group_last_command[group.unique_id] then
                generated_units.unit_group_last_command[group.unique_id] = nil
            end
            local positions = generated_units.unit_group_pos.positions
            if positions[group.unique_id] then
                positions[group.unique_id] = nil
            end
            generated_units.unit_groups[group.unique_id] = nil
            if generated_units.group_path_cooldown then
                generated_units.group_path_cooldown[group.unique_id] = nil
            end
            local unit_groups_size = Public.get('unit_groups_size')
            Public.set('unit_groups_size', unit_groups_size - 1)
        end
        group.destroy()
    end
    return nil
end

local function get_side_targets(group)
    if not group then
        return
    end
    local unit_group_command_step_length = Public.get('unit_group_command_step_length')
    local search_side_targets = Public.get('search_side_targets')

    local commands = {}
    local group_position = { x = group.position.x, y = group.position.y }
    local step_length = unit_group_command_step_length

    local side_target = Public.get_side_target()
    if not side_target then
        return
    end
    local target_position = side_target.position
    local distance_to_target = Math.floor(Math.sqrt((target_position.x - group_position.x) ^ 2 + (target_position.y - group_position.y) ^ 2))
    local steps = Math.floor(distance_to_target / step_length) + 1

    for _ = 1, steps, 1 do
        local old_position = group_position
        local obstacles =
            group.surface.find_entities_filtered
            {
                position = old_position,
                radius = step_length * 2,
                type = search_side_targets,
                limit = 100
            }
        if obstacles then
            for v = 1, #obstacles, 1 do
                if obstacles[v].valid then
                    commands[#commands + 1] =
                    {
                        type = defines.command.attack,
                        target = obstacles[v],
                        distraction = defines.distraction.by_anything
                    }
                end
            end
        end

        commands[#commands + 1] =
        {
            type = defines.command.attack,
            target = side_target,
            distraction = defines.distraction.by_anything
        }
    end

    return commands
end

local function get_main_command(group)
    local unit_group_command_step_length = Public.get('unit_group_command_step_length')
    local commands = {}
    local group_position = { x = group.position.x, y = group.position.y }
    local step_length = unit_group_command_step_length

    local target = Public.get('target')
    if not valid(target) then
        Event.raise(ServerCommands.events.on_primary_target_missing)
        return
    end

    Public.debug_print('get_main_command - starting')

    local target_position = Public.get_attack_destination(group.surface, target.position)
    local distance_to_target = Math.floor(Math.sqrt((target_position.x - group_position.x) ^ 2 + (target_position.y - group_position.y) ^ 2))
    local steps = Math.floor(distance_to_target / step_length) + 1
    local vector =
    {
        Math.round((target_position.x - group_position.x) / steps, 3),
        Math.round((target_position.y - group_position.y) / steps, 3)
    }

    Public.debug_print('get_commmands - to main target x' .. target_position.x .. ' y' .. target_position.y)
    Public.debug_print('get_commmands - distance_to_target:' .. distance_to_target .. ' steps:' .. steps)
    Public.debug_print('get_commmands - vector ' .. vector[1] .. '_' .. vector[2])

    if not Public.add_wave_lane_arc(commands, group, target_position) then
        Tactics.add_tactical_waypoint(commands, group, target_position)
    end
    local flanking = #commands > 0
    -- A flank replaces straight approach probes, which would otherwise lead backwards.
    if not flanking then
        Public.add_approach_waypoints(commands, group, target_position)
    end

    if Public.get('enable_side_target') and not flanking then
        for _ = 1, steps, 1 do
            local old_position = group_position
            group_position.x = group_position.x + vector[1]
            group_position.y = group_position.y + vector[2]
            local obstacles =
                group.surface.find_entities_filtered
                {
                    position = old_position,
                    radius = step_length / 2,
                    type = { 'simple-entity', 'tree' },
                    limit = 50
                }
            if obstacles then
                shuffle_distance(obstacles, old_position)
                for ii = 1, #obstacles, 1 do
                    if obstacles[ii].valid then
                        commands[#commands + 1] =
                        {
                            type = defines.command.attack,
                            target = obstacles[ii],
                            distraction = defines.distraction.by_anything
                        }
                    end
                end
            end
            local position = group.surface.find_non_colliding_position('behemoth-biter', group_position, step_length, 1)
            if position then
                commands[#commands + 1] =
                {
                    type = defines.command.attack_area,
                    destination = { x = position.x, y = position.y },
                    radius = 16,
                    distraction = defines.distraction.by_anything
                }
            end
        end
    end

    commands[#commands + 1] =
    {
        type = defines.command.attack_area,
        destination = { x = target_position.x, y = target_position.y },
        radius = 20,
        distraction = defines.distraction.by_anything
    }

    commands[#commands + 1] =
    {
        type = defines.command.attack,
        target = target,
        distraction = defines.distraction.by_anything
    }

    return commands
end

local function command_to_main_target(group, bypass)
    if not valid(group) then
        return
    end
    local generated_units = Public.get('generated_units')
    local unit_group_command_delay = Public.get('unit_group_command_delay')
    if not bypass then
        if not generated_units.unit_group_last_command[group.unique_id] then
            generated_units.unit_group_last_command[group.unique_id] = game.tick - (unit_group_command_delay + 1)
        end

        if generated_units.unit_group_last_command[group.unique_id] then
            if generated_units.unit_group_last_command[group.unique_id] + unit_group_command_delay > game.tick then
                return
            end
        end
    end

    local fill_tiles_so_biter_can_path = Public.get('fill_tiles_so_biter_can_path')
    if fill_tiles_so_biter_can_path then
        fill_tiles(group, 10)
    end

    local tile = group.surface.get_tile(group.position)
    if tile.valid and tile.collides_with('player') then
        group = reform_group(group)
    end
    if not valid(group) then
        return
    end

    local commands = get_main_command(group)
    if not commands then
        return
    end

    Public.debug_print('get_main_command - got commands')

    local surface_index = Public.get('surface_index')

    if group.surface.index ~= surface_index then
        return
    end

    group.set_command(
        {
            type = defines.command.compound,
            structure_type = defines.compound_command.return_last,
            commands = commands
        }
    )
    Public.debug_print('get_main_command - sent commands')
    if valid(group) then
        group.start_moving()
        generated_units.unit_group_last_command[group.unique_id] = game.tick
        local target = Public.get('target')
        if valid(target) then
            generated_units.unit_group_targets = generated_units.unit_group_targets or {}
            generated_units.unit_group_targets[group.unique_id] = { x = target.position.x, y = target.position.y }
        end
    end
end

local function command_to_side_target(group)
    local generated_units = Public.get('generated_units')
    local unit_group_command_delay = Public.get('unit_group_command_delay')
    if not generated_units.unit_group_last_command[group.unique_id] then
        generated_units.unit_group_last_command[group.unique_id] = game.tick - (unit_group_command_delay + 1)
    end

    if generated_units.unit_group_last_command[group.unique_id] then
        if generated_units.unit_group_last_command[group.unique_id] + unit_group_command_delay > game.tick then
            return
        end
    end

    local tile = group.surface.get_tile(group.position)
    if tile.valid and tile.collides_with('player') then
        group = reform_group(group)
    end

    local commands = get_side_targets(group)
    if not commands then
        return
    end

    group.set_command(
        {
            type = defines.command.compound,
            structure_type = defines.compound_command.return_last,
            commands = commands
        }
    )

    generated_units.unit_group_last_command[group.unique_id] = game.tick
end

local function give_side_commands_to_group()
    local enable_side_target = Public.get('enable_side_target')
    if not enable_side_target then
        return
    end

    local target = Public.get('target')
    if not valid(target) then
        Event.raise(ServerCommands.events.on_primary_target_missing)
        return
    end

    local generated_units = Public.get('generated_units')
    for _, group in pairs(generated_units.unit_groups) do
        if type(group) ~= 'number' then
            if group.valid then
                command_to_side_target(group)
            else
                get_active_unit_groups_count()
            end
        end
    end
end

local function give_main_command_to_group()
    if Public.get('game_lost') then
        return
    end
    local target = Public.get('target')
    if not valid(target) then
        Event.raise(ServerCommands.events.on_primary_target_missing)
        Server.output_script_data('give_main_command_to_group failed - target is not valid')
        return
    end

    -- This is called even if the target is valid
    Event.raise(ServerCommands.events.on_primary_target_missing)

    local generated_units = Public.get('generated_units')
    for _, group in pairs(generated_units.unit_groups) do
        if type(group) ~= 'number' then
            if group.valid then
                if group.surface.index == target.surface.index then
                    command_to_main_target(group)
                else
                    Server.output_script_data('give_main_command_to_group failed - group is on a different surface than the target')
                end
            else
                get_active_unit_groups_count()
            end
        end
    end
end

local function process_group_tactics()
    local generated_units = Public.get('generated_units')
    local groups = generated_units.unit_groups
    local ids = {}
    for id, group in pairs(groups) do
        if valid(group) and group.surface.index == Public.get('surface_index') then
            ids[#ids + 1] = id
        end
    end
    if generated_units.group_tactics then
        for id in pairs(generated_units.group_tactics) do
            if not valid(groups[id]) then generated_units.group_tactics[id] = nil end
        end
    end
    if generated_units.unit_group_targets then
        for id in pairs(generated_units.unit_group_targets) do
            if not valid(groups[id]) then generated_units.unit_group_targets[id] = nil end
        end
    end
    if #ids == 0 then return end
    table.sort(ids)

    local cursor = generated_units.tactics_cursor or 0
    local target = Public.get('target')
    for _ = 1, Math.min(4, #ids) do
        cursor = cursor % #ids + 1
        local group = groups[ids[cursor]]
        local retry = Tactics.update_group_tactics(group, target, game.tick)
        if not retry and valid(group) and valid(target) then
            local id = group.unique_id
            local last_target = generated_units.unit_group_targets and generated_units.unit_group_targets[id]
            local last_command = generated_units.unit_group_last_command[id]
            local tactics = generated_units.group_tactics and generated_units.group_tactics[id]
            if last_target and not (last_command and last_command + chase_cooldown > game.tick) and not (tactics and tactics.target) then
                local dx = target.position.x - last_target.x
                local dy = target.position.y - last_target.y
                retry = dx * dx + dy * dy >= chase_distance * chase_distance
            end
        end
        if retry then
            command_to_main_target(group, true)
        end
    end
    generated_units.tactics_cursor = cursor
end

local function spawn_group_members(group, surface, position, count, fs, boss, unit_settings, only_spitters, spawn_context)
    local spawned = 0
    local segmented = spawn_context and spawn_context.segmented or false
    for _ = 1, count * 3 do
        if spawned >= count then break end
        if not valid(group) then return spawned, true end
        local biter, reason = spawn_biter(surface, position, fs, boss, unit_settings, only_spitters, spawn_context, segmented)
        if biter then
            if string.find(biter.name, 'demolisher') then
                Public.debug_print('spawn_group_members - demolisher was spawned but cannot be controlled')
            else
                group.add_member(biter)
            end
            spawned = spawned + 1
            raise(ServerCommands.events.on_entity_created,
                { entity = biter, boss_unit = boss, unit_group = spawn_context and group or nil })
        elseif reason == 'segmented' then
            spawned = spawned + 1
            segmented = true
            if spawn_context then
                spawn_context.segmented = true
            end
        elseif reason ~= 'blocked' then
            return spawned, true
        end
    end
    return spawned, false
end

local function finish_spawn_stream(generated_units, id, stream)
    generated_units.pending_spawns[id] = nil
    if valid(stream.unit_group) then
        raise(ServerCommands.events.on_unit_group_created, stream.event_data)
    end
end

local function process_pending_spawns()
    local generated_units = Public.get('generated_units')
    local pending = generated_units.pending_spawns
    if not pending then return end

    local target = Public.get('target')
    for id, stream in pairs(pending) do
        local group = stream.unit_group
        if not valid(group) or generated_units.unit_groups[id] ~= group or not valid(stream.surface)
            or stream.surface.index ~= Public.get('surface_index') then
            pending[id] = nil
        elseif not valid(target) or target.surface.index ~= stream.surface.index
            or check_if_near_target(stream.position) then
            finish_spawn_stream(generated_units, id, stream)
        elseif game.tick >= stream.next_spawn_tick then
            local count = Math.min(stream.batch_size, stream.remaining)
            local _, stopped = spawn_group_members(group, stream.surface, stream.position, count, nil, false,
                stream.unit_settings, nil, stream.context)
            stream.remaining = stream.remaining - count
            if valid(group) and #group.members > 0 then group.start_moving() end
            if stopped or stream.remaining <= 0 then
                finish_spawn_stream(generated_units, id, stream)
            else
                stream.next_spawn_tick = game.tick + Math.random(60, 120)
            end
        end
    end
end

local function spawn_unit_group(fs, only_bosses)
    local function debug(msg)
        Public.debug_print('spawn_unit_group - ' .. msg)
    end

    if fs then
        debug('forcing new biters')
    elseif not can_units_spawn() then
        debug('Cant spawn units?')
        return
    end

    local target = Public.get('target')
    if not valid(target) then
        debug('Target was not valid?')
        Event.raise(ServerCommands.events.on_primary_target_missing)
        return
    end

    local max_active = Public.get('max_active_unit_groups')
    if not fs and get_active_unit_groups_count() >= max_active then
        debug('unit_groups at max')
        return
    end

    local surface = game.surfaces[Public.get('surface_index')]
    local remove_entities = Public.get('remove_entities')

    local spawn_position = not fs and Public.pick_wave_lane_position(surface)
    if not spawn_position then
        set_group_spawn_position(surface)
        spawn_position = get_spawn_pos()
        if not spawn_position then return end

        if check_if_near_target(spawn_position) then
            spawn_position = normalize_spawn_position()
            debug('cannot spawn unit group near target')
            if not spawn_position then
                debug('spawn_position was invalid')
                return
            end
        end

        local enable_random_spawn_positions = Public.get('enable_random_spawn_positions')
        if not fs and enable_random_spawn_positions and Math.random(1, 3) == 1 then
            local spawn_along_x = Public.get('spawn_along_x')
            local mirrored = { x = -spawn_position.x, y = spawn_position.y }
            if spawn_along_x then
                mirrored = { x = spawn_position.x, y = -spawn_position.y }
            end
            if surface.is_chunk_generated({ Math.floor(mirrored.x / 32), Math.floor(mirrored.y / 32) }) then
                mirrored = surface.find_non_colliding_position('stone-furnace', mirrored, 32, 1)
                if mirrored and not check_if_near_target(mirrored) then
                    spawn_position = mirrored
                end
            end
        end
    end

    local area =
    {
        left_top = { x = spawn_position.x - 10, y = spawn_position.y - 10 },
        right_bottom = { x = spawn_position.x + 10, y = spawn_position.y + 10 }
    }

    for _, v in pairs(surface.find_entities_filtered { area = area, name = 'land-mine' }) do
        if v.valid then
            debug('found land-mines')
            v.die()
        end
    end

    if remove_entities and not (fs and fs.bypass) then
        remove_trees({ surface = surface, position = spawn_position, valid = true })
        remove_rocks({ surface = surface, position = spawn_position, valid = true })
        fill_tiles({ surface = surface, position = spawn_position, valid = true })
    end

    local wave_number = Public.get('wave_number')
    Public.wave_defense_set_unit_raffle(wave_number)

    debug('Spawning unit group at x' .. spawn_position.x .. ' y' .. spawn_position.y)

    local es_settings = Public.get_es('settings')
    local force = es_settings.enabled and es_settings.force_name or 'enemy'

    local generated_units = Public.get('generated_units')
    local unit_group = surface.create_unit_group({ position = spawn_position, force = force }) --[[@as LuaCommandable]]

    local event_data =
    {
        unit_group = unit_group,
        unit_settings = Public.get('unit_settings'),
        boss_wave = false
    }

    generated_units.unit_group_pos.index = generated_units.unit_group_pos.index + 1
    generated_units.unit_group_pos.positions[unit_group.unique_id] = { position = unit_group.position, index = 0 }

    local avg_size = Public.get('average_unit_group_size')
    local group_size = Math.floor(avg_size * Public.group_size_modifier_raffle[Math.random(1, Public.group_size_modifier_raffle_size)])
    event_data.group_size = group_size

    local function spawn_units(count, boss, only_spitters)
        return spawn_group_members(unit_group, surface, spawn_position, count, fs, boss, event_data.unit_settings, only_spitters)
    end

    local stream
    local boss_wave = Public.get('boss_wave')
    if not fs or not fs.random_bosses then
        if fs and not boss_wave and not only_bosses then
            spawn_units(group_size, false)
        end

        if boss_wave or only_bosses then
            event_data.boss_wave = true
            local count = Math.clamp(Math.random(1, Math.floor(wave_number * 0.01) + 2), 4, 16)
            event_data.spawn_count = count

            local only_spitters = (Math.random(1, 2) == 1)
            es_settings.only_spitters = only_spitters and true or nil
            es_settings.wave_number = wave_number

            spawn_units(count, true, es_settings.only_spitters)
            Public.set('boss_wave', false)
        end

        local wave_pulse = Public.get('wave_pulse')
        if not fs and (not event_data.boss_wave or wave_pulse) then
            local biter_raffle = Public.get('biter_raffle')
            local spitter_raffle = Public.get('spitter_raffle')
            local batch_size = Math.max(1, Math.ceil(group_size / Math.random(4, 8)))
            local context =
            {
                wave_number = wave_number,
                force = force,
                biter_raffle = table.deep_copy(biter_raffle),
                spitter_raffle = table.deep_copy(spitter_raffle)
            }
            local unit_settings = table.deep_copy(event_data.unit_settings)
            local count = Math.min(batch_size, group_size)
            event_data.incremental = true
            local _, stopped = spawn_group_members(unit_group, surface, spawn_position, count, nil, false, unit_settings, nil, context)
            if not stopped and count < group_size then
                stream =
                {
                    unit_group = unit_group,
                    surface = surface,
                    position = { x = spawn_position.x, y = spawn_position.y },
                    context = context,
                    unit_settings = unit_settings,
                    event_data = event_data,
                    batch_size = batch_size,
                    remaining = group_size - count,
                    next_spawn_tick = game.tick + Math.random(60, 120)
                }
            end
        end
    else
        es_settings.generated_units = (es_settings.generated_units or 0)
        if es_settings.generated_units > 100 then return end

        local count = fs.scale or 1
        event_data.spawn_count = count
        spawn_units(count, true)
    end

    generated_units.unit_groups[unit_group.unique_id] = unit_group
    Public.set('unit_groups_size', Public.get('unit_groups_size') + 1)

    if Math.random(1, 2) == 1 then
        Public.set('random_group', unit_group)
    end

    Public.set('spot', 'nil')
    if stream then
        generated_units.pending_spawns = generated_units.pending_spawns or {}
        generated_units.pending_spawns[unit_group.unique_id] = stream
        command_to_main_target(unit_group, true)
    else
        if not fs then
            command_to_main_target(unit_group, true)
        end
        raise(ServerCommands.events.on_unit_group_created, event_data)
    end

    return true
end


local function spawn_unit_group_simple(fs)
    local target = Public.get('target')
    if not valid(target) then
        Public.debug_print('spawn_unit_group_simple - Target was not valid?')
        Event.raise(ServerCommands.events.on_primary_target_missing)
        return
    end

    local surface_index = Public.get('surface_index')

    local surface = game.surfaces[surface_index]
    local spawn_position = Public.get('spawn_position')
    if not spawn_position then
        return
    end

    local wave_number = Public.get('wave_number')
    Public.wave_defense_set_unit_raffle(wave_number)


    local es_settings = Public.get_es('settings')

    local force = 'enemy'
    if es_settings.enabled then
        force = es_settings.force_name
    end

    local generated_units = Public.get('generated_units')

    local unit_group = surface.create_unit_group({ position = spawn_position, force = force })


    generated_units.unit_group_pos.index = generated_units.unit_group_pos.index + 1
    generated_units.unit_group_pos.positions[unit_group.unique_id] = { position = unit_group.position, index = 0 }
    local unit_settings = Public.get('unit_settings')

    if not es_settings.generated_units then
        es_settings.generated_units = 0
    end
    if es_settings.generated_units > 100 then
        return
    end

    local count = fs.scale or 1
    local s = 0
    for i = 1, count, 1 do
        local is_boss = i % 4 == 0
        local biter = spawn_biter(surface, spawn_position, fs, is_boss, unit_settings)
        if biter then
            s = s + 1
            if string.find(biter.name, 'demolisher') then
                Public.debug_print('spawn_unit_group_simple - demolisher was spawned but cannot be controlled')
            else
                unit_group.add_member(biter)
            end
            raise(ServerCommands.events.on_entity_created, { entity = biter, boss_unit = is_boss })
        end
    end

    if s == 0 then
        Public.debug_print('spawn_unit_group - No biter was spawned?')
        return
    end

    generated_units.unit_groups[unit_group.unique_id] = unit_group
    local unit_groups_size = Public.get('unit_groups_size')
    Public.set('unit_groups_size', unit_groups_size + 1)
    if Math.random(1, 2) == 1 then
        Public.set('random_group', unit_group)
    end
    return true
end

local function check_group_positions()
    local resolve_pathing = Public.get('resolve_pathing')
    if not resolve_pathing then
        return
    end

    local generated_units = Public.get('generated_units')
    local target = Public.get('target')
    if not valid(target) then
        Event.raise(ServerCommands.events.on_primary_target_missing)
        return
    end

    for _, group in pairs(generated_units.unit_groups) do
        if type(group) ~= 'number' and group.valid then
            local ugp = generated_units.unit_group_pos.positions
            if group.state == defines.group_state.finished then
                command_to_main_target(group, true)
            end
            if not valid(group) then
                goto next_group
            end
            local id = group.unique_id
            if not ugp[id] then
                ugp[id] = { position = { x = group.position.x, y = group.position.y }, index = 0 }
            end
            if Public.is_group_stalled(ugp[id].position, group.position) then
                ugp[id].index = ugp[id].index + 1
                Public.debug_print('check_group_positions - stalled group ' .. id .. ' index ' .. ugp[id].index)
                if ugp[id].index >= 2 then
                    fill_tiles(group, 30)
                    remove_rocks(group)
                    remove_trees(group)
                    command_to_main_target(group, true)
                    if valid(group) then
                        Public.begin_path_recovery(group)
                    end
                    if valid(group) and ugp[id] and ugp[id].index >= 4 then
                        generated_units.unit_group_pos.positions[id] = nil
                        Public.debug_print('check_group_positions - reforming group ' .. id)
                        local new_group = reform_group(group)
                        if new_group and new_group.valid then
                            command_to_main_target(new_group, true)
                        end
                    end
                end
            else
                ugp[id].position = { x = group.position.x, y = group.position.y }
                ugp[id].index = 0
            end
        end
        ::next_group::
    end
end

local function log_threat()
    local enable_threat_log = Public.get('enable_threat_log')
    if not enable_threat_log then
        return
    end

    local threat_log_index = Public.get('threat_log_index')
    Public.set('threat_log_index', threat_log_index + 1)
    local threat_log = Public.get('threat_log')
    local threat = Public.get('threat')
    threat_log_index = Public.get('threat_log_index')
    threat_log[threat_log_index] = threat
    if threat_log_index > 900 then
        threat_log[threat_log_index - 901] = nil
    end
end

if ServerCommands.is_loaded_bool('maps.mountain_fortress_v3.table') then
    local Core = require 'maps.mountain_fortress_v3.core'

    check_if_near_target = function (position)
        local entity =
        {
            valid = true,
            position = position
        }
        local disable_spawn_near_target = Public.get('disable_spawn_near_target')

        if Core.is_around_train(entity) and disable_spawn_near_target then
            Public.debug_print('check_if_near_target  - cannot spawn inside locomotive aura')
            return true
        end

        return false
    end
else
    check_if_near_target = function ()
        return false
    end
end

Public.spawn_unit_group = spawn_unit_group

Event.on_nth_tick(
    500,
    function ()
        if game.tick < 2000 then
            return
        end
        give_main_command_to_group()
    end
)

Event.on_nth_tick(
    2000,
    function ()
        if game.tick < 2000 then
            return
        end
        set_main_target()
        set_enemy_evolution()
        check_group_positions()
        log_threat()
        Public.build_worm()
        Public.build_nest()
        set_multi_command()
    end
)

Event.on_nth_tick(
    18000,
    function ()
        if game.tick < 2000 then
            return
        end
        give_side_commands_to_group()
        time_out_biters()
        refresh_active_unit_threat()
    end
)

Event.on_nth_tick(30,
    function ()
        local tick = game.tick

        if tick < 2000 then return end

        local game_lost = Public.get('game_lost')
        local final_battle = Public.get('final_battle')
        if game_lost or final_battle then
            Public.get('generated_units').pending_spawns = {}
            return
        end

        local paused = Public.get('paused')
        if paused then
            local players = game.connected_players
            for _, player in pairs(players) do
                Public.update_gui(player)
            end
            return
        end

        local enable_grace_time = Public.get('enable_grace_time')
        if enable_grace_time and (not enable_grace_time.enabled) then
            if not enable_grace_time.set then
                Public.set('next_wave', game.tick + 100)
                enable_grace_time.set = true
            end
        end

        local next_wave = Public.get('next_wave')
        if tick > next_wave then
            set_next_wave()
        end

        process_pending_spawns()

        local wave_pulse_groups = Public.get('wave_pulse_groups')
        if wave_pulse_groups and wave_pulse_groups > 0 then
            if Public.is_wave_resting() then
                Public.set('wave_pulse_groups', 0)
            else
                Public.set('wave_pulse_groups', wave_pulse_groups - 1)
                spawn_unit_group()
            end
        end

        process_group_tactics()

        local players = game.connected_players
        for _, player in pairs(players) do
            Public.update_gui(player)
        end
    end
)

Event.add(
    ServerCommands.events.on_biters_evolved,
    function (event)
        if not event then
            event = { force = game.forces.enemy }
        end

        increase_biter_damage(event.force)

        if event.health_increase then
            increase_biters_health()
        end
    end
)

Event.add(ServerCommands.events.on_spawn_unit_group, spawn_unit_group)
Event.add(ServerCommands.events.on_spawn_unit_group_simple, spawn_unit_group_simple)

Event.on_nth_tick(
    200,
    function ()
        local final_battle = Public.get('final_battle')
        if final_battle then
            return
        end

        local tick = game.tick
        if tick < 2000 then return end

        local tick_to_spawn_unit_groups = Public.get('tick_to_spawn_unit_groups')

        local will_not_spawn = tick % tick_to_spawn_unit_groups ~= 0
        if will_not_spawn then
            return
        end

        local game_lost = Public.get('game_lost')
        if game_lost then
            return
        end

        local paused = Public.get('paused')
        if paused then
            return
        end

        if Public.is_wave_resting() then
            return
        end

        Public.spawn_wave_groups(spawn_unit_group)
    end
)

Public.set_next_wave = set_next_wave
Public.normalize_spawn_position = normalize_spawn_position
Public.check_if_near_target = check_if_near_target
Public.spawn_worm = spawn_worm
Public.set_main_target = set_main_target

return Public
