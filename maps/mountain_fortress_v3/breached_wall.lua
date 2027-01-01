local Event = require 'utils.event'
local Public = require 'maps.mountain_fortress_v3.table'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local Collapse = require 'modules.collapse'
local RPG = require 'modules.rpg.main'
local WD = require 'modules.wave_defense.table'
local Alert = require 'utils.alert'
local Task = require 'utils.task_token'
local Color = require 'utils.color_presets'
local Session = require 'utils.datastore.session_data'
local Modifiers = require 'utils.player_modifiers'
local RocksYieldOreVeins = require 'maps.mountain_fortress_v3.rocks_yield_ore_veins'
local Math = require 'utils.math.math'
local Stateful = require 'maps.mountain_fortress_v3.stateful.table'

local sub = string.sub
local zone_settings = Public.zone_settings

local disabled_controllers =
{
    [defines.controllers.editor] = true,
    [defines.controllers.remote] = true,
    [defines.controllers.spectator] = true,
    [defines.controllers.cutscene] = true,
}

local clear_breach_text_and_render = function ()
    local beam1 = Public.get('zone1_beam1')
    if beam1 and beam1.valid then
        beam1.destroy()
    end
    local beam2 = Public.get('zone1_beam2')
    if beam2 and beam2.valid then
        beam2.destroy()
    end
    local beam3 = Public.get('zone1_beam3')
    if beam3 and beam3.valid then
        beam3.destroy()
    end
    local enforce_wave_200_before_collapse = Public.get('enforce_wave_200_before_collapse')
    if enforce_wave_200_before_collapse then
        return
    end

    local zone1_text1 = Public.get('zone1_text1')
    if zone1_text1 and zone1_text1.valid then
        Public.get('zone1_text1').text = { 'mtn_v3_breach.collapse_has_begun' }
    end
    local zone1_text2 = Public.get('zone1_text2')
    if zone1_text2 and zone1_text2.valid then
        zone1_text2.text = { 'mtn_v3_breach.collapse_has_begun' }
    end
    local zone1_text3 = Public.get('zone1_text3')
    if zone1_text3 and zone1_text3.valid then
        zone1_text3.text = { 'mtn_v3_breach.collapse_has_begun' }
    end
end

local damage_indicator_token =
    Task.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end
            if player.character then
                player.character.surface.create_entity({ name = 'water-splash', position = player.character.position })
            end
            return true
        end, true
    )

local increase_movement_speed_token =
    Task.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end
            Modifiers.remove_single_modifier(player, 'character_running_speed_modifier', 'breached_wall')
        end, true
    )

local collapse_message =
    Task.register(
        function (data)
            local pos = data.position
            local message = ({ 'breached_wall.collapse_start' })
            local collapse_position =
            {
                position = pos
            }
            Alert.alert_all_players_location(collapse_position, message, nil, nil, 'global')
        end
    )

local driving_state_changed_token =
    Task.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end

            local entity = event.entity
            if not (entity and entity.valid) then
                return
            end

            local s = Public.get('validate_spider')
            if entity.name == 'spidertron' then
                if player.driving then
                    if not s[player.index] then
                        s[player.index] = entity
                    end
                else
                    if s[player.index] then
                        s[player.index] = nil
                    end
                end
            end
        end
    )

local spidertron_unlocked =
    Task.register(
        function (event)
            if event then
                local message = ({ 'breached_wall.spidertron_unlocked' })
                if event.bw then
                    message = ({ 'breached_wall.spidertron_unlocked_bw' })
                end
                Alert.alert_all_players(30, message, nil, 'achievement/tech-maniac', 0.1, 'global')
            end
        end
    )

local first_player_to_zone =
    Task.register(
        function (data)
            local player = data.player
            if not player or not player.valid then
                return
            end
            local breached_wall = data.breached_wall
            local message = ({ 'breached_wall.first_to_reach', player.name, breached_wall })
            Alert.alert_all_players(10, message, nil, nil, nil, 'global')
            Public.shuffle_prices()
        end
    )

local artillery_warning =
    Task.register(
        function ()
            local message = ({ 'breached_wall.artillery_warning' })
            Alert.alert_all_players(10, message, nil, nil, nil, 'global')
        end
    )

local breach_wall_warning_teleport = function (player, check_trusted)
    if not player or not player.valid then
        return
    end

    local wave_number = WD.get('wave_number')
    if wave_number >= 200 then
        return false
    end

    if not check_trusted then
        local message = ({ 'breached_wall.warning_teleport', player.name })
        Alert.alert_all_players(40, message, nil, nil, nil, 'global')
    else
        local message = ({ 'breached_wall.warning_not_trusted_teleport', player.name })
        Alert.alert_all_players(40, message, nil, nil, nil, 'global')
    end
    local pos = player.physical_surface.find_non_colliding_position('character', player.force.get_spawn_position(player.physical_surface), 3, 0)
    if pos then
        Public.teleport_player(player, pos, player.physical_surface)
    else
        pos = game.forces.player.get_spawn_position(player.physical_surface)
        Public.teleport_player(player, pos, player.physical_surface)
    end
    return true
end

local breach_wall_enforced = function (player, boundary)
    if not player or not player.valid then
        return
    end

    local wave_number = WD.get('wave_number')
    if wave_number >= 200 then
        return false
    end

    local surface = player.physical_surface
    local position = player.physical_position
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    if player.driving then
        player.driving = false
    end

    local sign = Orient.progression(position) < 0 and -1 or 1
    local target = Orient.world(Orient.lateral(position), sign * Math.max(0, boundary - 10))
    local safe_position = surface.find_non_colliding_position('character', target, 8, 0.5) or target
    if not Public.teleport_player(player, safe_position, surface) then
        local spawn = player.force.get_spawn_position(surface)
        if Math.abs(Orient.progression(spawn)) >= boundary or not Public.teleport_player(player, spawn, surface) then
            return false
        end
    end

    local message = ({ 'breached_wall.warning_teleport_enforced', player.name })
    Alert.alert_all_players(40, message, nil, nil, nil, 'global')
    Modifiers.update_single_modifier(player, 'character_running_speed_modifier', 'breached_wall', -0.85)
    Task.set_duration_task(15, 200, damage_indicator_token, { player_index = player.index })
    if player.character then
        player.character.health = player.character.health - (player.character.max_health * 0.50)
        player.character.surface.create_entity({ name = 'water-splash', position = position })
        if player.character.health <= 0 then
            player.character.die('enemy')
        end
    end
    Task.set_timeout_in_ticks(200, increase_movement_speed_token, { player_index = player.index })
    return true
end

local spidertron_too_far =
    Task.register(
        function (data)
            local player = data.player
            local message = ({ 'breached_wall.cheating_through', player.name })
            Alert.alert_all_players(30, message, nil, nil, nil, 'global')
        end
    )

local function block_vehicles_before_wave_200()
    local enforce_wave_200_before_collapse = Public.get('enforce_wave_200_before_collapse')
    if not enforce_wave_200_before_collapse then
        return
    end

    local wave_number = WD.get('wave_number')
    if wave_number >= 200 then
        return
    end

    local final_battle = Public.get('final_battle')
    if final_battle then
        return
    end

    local current_task = Public.get('current_task')
    if not current_task.done then
        return
    end

    local active_surface_index = Public.get('active_surface_index')
    local surface = game.get_surface(active_surface_index)
    if not surface or not surface.valid then
        return
    end

    local adjusted_zones = Public.get('adjusted_zones')
    local zone_depth_bound = zone_settings.zone_depth
    if adjusted_zones.reversed then
        zone_depth_bound = zone_depth_bound + 32
    end

    local vehicles = game.get_vehicles({ surface = surface, force = 'player' })
    for _, vehicle in pairs(vehicles) do
        local position = vehicle.position
        local progression = Orient.progression(position)
        local is_vehicle = vehicle.type == 'car' or vehicle.type == 'spider-vehicle'
        if is_vehicle and Orient.in_map_width(position) and Math.abs(progression) >= zone_depth_bound then
            local sign = 1
            if progression < 0 then
                sign = -1
            end
            local target = Orient.world(Orient.lateral(position), sign * (zone_depth_bound - 10))
            local safe_position = surface.find_non_colliding_position(vehicle.name, target, 16, 0.5) or target
            if vehicle.type == 'car' then
                vehicle.speed = 0
            else
                vehicle.autopilot_destination = nil -- looking at you spider
            end
            vehicle.teleport(safe_position, surface)
        end
    end
end

local function update_locomotive_barrier()
    local this = Public.get()
    local locomotive = this.locomotive
    local surface = locomotive and locomotive.valid and locomotive.surface
    local active = this.current_task.done and not this.final_battle and not this.game_lost and surface
    local barrier = this.locomotive_barrier
    if barrier and (not active or barrier.surface ~= surface) then
        for _, line in pairs(barrier.lines) do
            if line.valid then
                line.destroy()
            end
        end
        this.locomotive_barrier = nil
        barrier = nil
    end

    if not active then
        return
    end

    if not barrier then
        barrier = { surface = surface, lines = {} }
        this.locomotive_barrier = barrier
    end

    local gap = this.gap_between_locomotive
    local boundary = Math.max(300, Math.abs(Orient.progression(locomotive.position)) + gap.neg_gap)
    local half_width = Orient.zone_width() / 2
    local horizontal = Orient.is_horizontal()
    local moved = barrier.boundary ~= boundary or barrier.half_width ~= half_width or barrier.horizontal ~= horizontal
    for sign = -1, 1, 2 do
        local line = barrier.lines[sign]
        if not line or not line.valid then
            barrier.lines[sign] = rendering.draw_line
                {
                    surface = surface,
                    from = Orient.world(-half_width, boundary * sign),
                    to = Orient.world(half_width, boundary * sign),
                    color = { r = 0.35, g = 0.75, b = 1, a = 0.85 },
                    width = 3,
                    dash_length = 2,
                    gap_length = 0.5
                }
        elseif moved then
            line.from = Orient.world(-half_width, boundary * sign)
            line.to = Orient.world(half_width, boundary * sign)
        end
    end
    barrier.boundary = boundary
    barrier.half_width = half_width
    barrier.horizontal = horizontal
end

local check_distance_between_player_and_locomotive = function (player)
    local surface = player.physical_surface
    local position = player.physical_position
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    local adjusted_zones = Public.get('adjusted_zones')

    local gap_between_locomotive = Public.get('gap_between_locomotive')
    gap_between_locomotive.highest_pos = locomotive.position
    gap_between_locomotive = Public.get('gap_between_locomotive')

    local p_y = Math.abs(Orient.progression(position))
    if p_y < 300 then
        return
    end
    local t_y = Math.abs(Orient.progression(gap_between_locomotive.highest_pos))

    local locomotive_distance_too_far = p_y - t_y > gap_between_locomotive.neg_gap

    if locomotive_distance_too_far then
        local dest_prog = t_y + gap_between_locomotive.neg_gap - 4
        if adjusted_zones.reversed then
            Public.teleport_player(player, Orient.world(Orient.lateral(position), dest_prog), surface)
        else
            Public.teleport_player(player, Orient.world(Orient.lateral(position), dest_prog * -1), surface)
        end

        player.print(({ 'breached_wall.hinder' }), { color = Color.warning })
        if player.driving then
            player.driving = false
        end
        if player.character then
            player.character.health = player.character.health - (player.character.max_health * 0.15)
            player.character.surface.create_entity({ name = 'water-splash', position = position })
            if player.character.health <= 0 then
                player.character.die('enemy')
            end
        end
    end
end

local check_tiles = function (player)
    local p = player.physical_position
    local tile = player.physical_surface.get_tile(p.x, p.y)
    if tile and tile.name == 'red-refined-concrete' then
        local rpg_t = RPG.get_value_from_player(player.index)
        if rpg_t and rpg_t.volcanic_zone then
            if Math.random(1, 32) == 1 then
                Public.buried_enemies.buried_biter(player.physical_surface, p)
            end
        end
    end
    if tile and tile.name == 'hazard-concrete-right' then
        local rpg_t = RPG.get_value_from_player(player.index)
        if rpg_t and rpg_t.tech_zone then
            if Math.random(1, 32) == 1 then
                Public.buried_enemies.buried_tech(player.physical_surface, p)
            end
        end
    end
end

local compare_player_pos = function (player)
    local p = player.physical_position
    local index = player.index
    local adjusted_zones = Public.get('adjusted_zones')
    if not adjusted_zones.size then
        return
    end

    local zone = Math.floor((Math.abs(Orient.progression(p) / zone_settings.zone_depth)) % adjusted_zones.size) + 1
    local rpg_t = RPG.get_value_from_player(index)

    local max_zone = RPG.get_value_from_player(index, 'max_zone')
    if not max_zone then
        RPG.set_value_to_player(index, 'max_zone', zone)
        max_zone = zone
    end

    if zone > max_zone then
        max_zone = zone
        RPG.set_value_to_player(index, 'max_zone', max_zone)
    end

    RPG.set_value_to_player(index, 'current_zone', zone)

    if adjusted_zones.scrap[zone] then
        if rpg_t and not rpg_t.scrap_zone then
            rpg_t.scrap_zone = true
        end
    else
        if rpg_t and rpg_t.scrap_zone then
            rpg_t.scrap_zone = false
        end
    end

    if adjusted_zones.forest[zone] then
        if rpg_t and not rpg_t.forest_zone then
            rpg_t.forest_zone = true
        end
    else
        if rpg_t and rpg_t.forest_zone then
            rpg_t.forest_zone = false
        end
    end

    if adjusted_zones.crystal[zone] then
        if rpg_t and not rpg_t.crystal_zone then
            rpg_t.crystal_zone = true
        end
    else
        if rpg_t and rpg_t.crystal_zone then
            rpg_t.crystal_zone = false
        end
    end

    if adjusted_zones.frostbite[zone] then
        if rpg_t and not rpg_t.frostbite_zone then
            rpg_t.frostbite_zone = true
        end
    else
        if rpg_t and rpg_t.frostbite_zone then
            rpg_t.frostbite_zone = false
        end
    end

    if adjusted_zones.volcanic[zone] then
        if rpg_t and not rpg_t.volcanic_zone then
            rpg_t.volcanic_zone = true
        end
    else
        if rpg_t and rpg_t.volcanic_zone then
            rpg_t.volcanic_zone = false
        end
    end

    if adjusted_zones.tech[zone] then
        if rpg_t and not rpg_t.tech_zone then
            rpg_t.tech_zone = true
        end
    else
        if rpg_t and rpg_t.tech_zone then
            rpg_t.tech_zone = false
        end
    end
end

local compare_player_and_train = function (player, entity)
    if not player.driving then
        return
    end

    if not (entity and entity.valid) then
        return
    end

    local position = player.physical_position
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    local gap_between_zones = Public.get('gap_between_zones')
    gap_between_zones.highest_pos = locomotive.position
    gap_between_zones = Public.get('gap_between_zones')

    local c_y = Math.abs(Orient.progression(position))
    local t_y = Math.abs(Orient.progression(gap_between_zones.highest_pos))

    local spidertron_warning_position = gap_between_zones.neg_gap + 50
    local locomotive_distance_too_far = c_y - t_y > spidertron_warning_position
    local spidertron_warning_position_pre_warning = spidertron_warning_position - 100
    local locomotive_distance_too_far_pre_warning = c_y - t_y > spidertron_warning_position_pre_warning

    local color = Color.yellow
    if locomotive_distance_too_far_pre_warning and not locomotive_distance_too_far then
        local msg = { 'mtn_v3_breach.train_distance_warning' }
        player.create_local_flying_text(
            {
                position = position,
                text = msg,
                color = color,
            }
        )
        player.print(msg, { color = color })
    elseif locomotive_distance_too_far then
        local msg = { 'mtn_v3_breach.train_distance_limit' }
        player.create_local_flying_text(
            {
                position = position,
                text = msg,
                color = color,
            }
        )
        player.print(msg, { color = color })
        if entity.health then
            entity.health = entity.health - 500
            if entity.health <= 0 then
                entity.die('enemy')
                Task.set_timeout_in_ticks(30, spidertron_too_far, { player = player })
                return
            end
        end
    end
end

local function distance(player)
    local index = player.index
    local bonus = RPG.get_value_from_player(index, 'bonus') or 1
    local rpg_extra = RPG.get('rpg_extra')
    local breached_wall = Public.get('breached_wall')
    local bonus_xp_on_join = Public.get('bonus_xp_on_join')
    local enable_arties = Public.get('enable_arties')

    local p = player.physical_position

    local validate_spider = Public.get('validate_spider')
    if validate_spider[index] then
        local e = validate_spider[index]
        if not (e and e.valid) then
            validate_spider[index] = nil
        end
        compare_player_and_train(player, validate_spider[index])
    end

    compare_player_pos(player)

    check_tiles(player)

    local distance_to_center = Math.floor(Math.abs(Orient.progression(p)))
    local adjusted_zones = Public.get('adjusted_zones')
    if adjusted_zones.reversed then
        if distance_to_center < zone_settings.zone_depth * bonus + 32 then
            return
        end
    else
        if distance_to_center < zone_settings.zone_depth * bonus - 20 then
            return
        end
    end

    local breach_wall_warning = Public.get('breach_wall_warning')
    local collapse_started = Public.get('collapse_started')
    local block_non_trusted_trigger_collapse = Public.get('block_non_trusted_trigger_collapse')
    local better_loot_from_zone = Public.get('better_loot_from_zone')

    local max = zone_settings.zone_depth * bonus
    local breach_max = zone_settings.zone_depth * breached_wall
    local breach_max_times = distance_to_center >= breach_max
    local max_times = distance_to_center >= max

    if max_times then
        local wave_number = WD.get('wave_number')
        local enforce_wave_200_before_collapse = Public.get('enforce_wave_200_before_collapse')
        if enforce_wave_200_before_collapse then
            if wave_number < 200 then
                breach_wall_enforced(player, max + (adjusted_zones.reversed and 32 or 0))
                return
            end
        else
            if block_non_trusted_trigger_collapse and not Session.get_trusted_player(player) and not collapse_started then
                if breach_wall_warning_teleport(player, true) then
                    return
                end
            end
            if not breach_wall_warning then
                Public.set('breach_wall_warning', true)
                breach_wall_warning_teleport(player)
                return
            end
        end
        local pre_final_battle = Public.get('pre_final_battle')
        if breach_max_times and not pre_final_battle then
            local placed_trains_in_zone = Public.get('placed_trains_in_zone')
            local biters = Public.get('biters')
            if breached_wall == better_loot_from_zone - 2 then
                RocksYieldOreVeins.add_to_raffle({ { 'tungsten-ore', 30 }, { 'calcite', 22 } })
                RocksYieldOreVeins.add_to_mixed_ores({ 'tungsten-ore', 'calcite' })
            end
            rpg_extra.breached_walls = rpg_extra.breached_walls + 1
            rpg_extra.reward_new_players = bonus_xp_on_join * rpg_extra.breached_walls
            Public.set('breached_wall', breached_wall + 1)
            WD.on_wall_breached()
            local new_zone = breached_wall + 1
            local chapter_coins = 1000 + new_zone * 150
            Public.give_team_coins(chapter_coins, 'zone_breach')
            local chapter_key = 'mtn_v3_round.zone_chapter_open'
            if new_zone == 2 then
                chapter_key = 'mtn_v3_round.zone_chapter_2'
            elseif new_zone == 3 then
                chapter_key = 'mtn_v3_round.zone_chapter_3'
            elseif new_zone >= 4 and new_zone <= 6 then
                chapter_key = 'mtn_v3_round.zone_chapter_loot'
            elseif new_zone >= 7 and new_zone <= 9 then
                chapter_key = 'mtn_v3_round.zone_chapter_deep'
            elseif new_zone >= 10 then
                chapter_key = 'mtn_v3_round.zone_chapter_late'
            end
            Alert.alert_all_players(80, { chapter_key, new_zone, chapter_coins }, nil, nil, nil, 'global')
            local stateful = Public.get_stateful()
            if stateful then
                stateful.last_zone_chapter = new_zone
            end
            if Stateful.refresh_frames then
                Stateful.refresh_frames()
            end
            biters.amount = 0
            -- local random_seed = Public.get('random_seed')
            -- Public.set('random_seed', random_seed + (breached_wall + 1 * 2))
            placed_trains_in_zone.randomized = false
            Public.enemy_weapon_damage()
            local spidertron_unlocked_enabled = Public.get('spidertron_unlocked_enabled')
            if Public.get('breached_wall') >= Public.get('spidertron_unlocked_at_zone') and not spidertron_unlocked_enabled then
                local get_player_data = Public.get_player_data(player)
                Public.set('spidertron_unlocked_enabled', true)
                local main_market_items = Public.get('main_market_items')
                if not main_market_items['spidertron'] then
                    local bw = Public.get('bw')
                    local spider_tooltip = { 'mtn_v3_breach.spider_tooltip' }
                    local rng
                    if bw then
                        rng = Math.random(30000, 80000)
                        spider_tooltip = spider_tooltip .. ' (Exclusive sale!)'
                    else
                        rng = Math.random(70000, 120000)
                    end
                    main_market_items['spidertron'] =
                    {
                        stack = 1,
                        value = 'coin',
                        price = rng * (get_player_data and get_player_data.quality or 1),
                        tooltip = spider_tooltip,
                        upgrade = false,
                        static = true
                    }
                    Task.set_timeout_in_ticks(150, spidertron_unlocked, { bw = bw })
                end
            end

            local data =
            {
                player = player,
                breached_wall = breached_wall
            }
            Task.set_timeout_in_ticks(360, first_player_to_zone, data)
            if breached_wall == 5 then
                if enable_arties == 6 then
                    Task.set_timeout_in_ticks(360, artillery_warning)
                end
            end
        end

        if not Collapse.has_collapse_started() then
            clear_breach_text_and_render()
            Public.set('collapse_started', true)
            Collapse.start_now(true)
            local data =
            {
                position = Collapse.get_position()
            }
            Task.set_timeout_in_ticks(550, collapse_message, data)
        end

        if Collapse.has_collapse_started() then
            clear_breach_text_and_render()
        end

        RPG.set_value_to_player(index, 'bonus', bonus + 1)

        RPG.gain_xp(player, bonus_xp_on_join * bonus, false, false, 'zone_breach')
        return
    end
end

local function on_player_changed_position(event)
    local player_index = event.player_index
    local checks = Public.get('breach_position_checks')
    if checks and checks[player_index] == event.tick then
        return
    end

    local final_battle = Public.get('final_battle')
    if final_battle then
        return
    end

    local current_task = Public.get('current_task')
    if not current_task.done then
        return
    end

    local player = game.get_player(player_index)
    if not player or not player.valid then
        return
    end

    if disabled_controllers[player.controller_type] then
        return
    end

    local surface_name = player.physical_surface.name

    if sub(surface_name, 0, #current_task.starting_planet) ~= current_task.starting_planet then
        return
    end

    local position = player.physical_position

    if not Orient.in_map_width(position) then
        return
    end

    if Orient.progression(position) > -100 and Orient.progression(position) < -100 then
        return
    end

    if Orient.progression(position) > 100 and Orient.progression(position) < 100 then
        return
    end

    checks[player_index] = event.tick
    check_distance_between_player_and_locomotive(player)
    distance(player)
    checks[player_index] = nil
end

local function on_player_driving_changed_state(event)
    local final_battle = Public.get('final_battle')
    if final_battle then
        return
    end

    local current_task = Public.get('current_task')
    if not current_task.done then
        return
    end

    local player = game.get_player(event.player_index)
    if not (player and player.valid) then
        return
    end

    local entity = event.entity
    if not (entity and entity.valid) then
        return
    end

    Task.set_timeout_in_ticks(15, driving_state_changed_token, { player_index = player.index, entity = entity })
end

Event.on_nth_tick(100, block_vehicles_before_wave_200)
Event.on_nth_tick(30, update_locomotive_barrier)
Event.add(defines.events.on_player_changed_position, on_player_changed_position)
Event.add(defines.events.on_player_driving_changed_state, on_player_driving_changed_state)

return Public
