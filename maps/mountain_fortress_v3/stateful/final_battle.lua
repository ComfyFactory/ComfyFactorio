-- by gerkiz for Comfy
local Public = require 'maps.mountain_fortress_v3.table'
local Event = require 'utils.event'
local Gui = require 'utils.gui'
local SpamProtection = require 'utils.spam_protection'
local Alert = require 'utils.alert'
local Server = require 'utils.server'
local Math = require 'utils.math.math'
local WD = require 'modules.wave_defense.table'
local BiterHealthBooster = require 'modules.biter_health_booster_v2'
local Collapse = require 'modules.collapse'
local RPG = require 'modules.rpg.table'
local Orient = require 'maps.mountain_fortress_v3.orientation'


-- consts
local boss_names = { 'IDLE1G', 'evilhaloman', 'Naluvajko', 'Vytas69', 'Gradus1781', 'digitalrenaissance', 'Anonymity' } -- mvp
local enemy_forces = { 'enemy', 'aggressors', 'aggressors_frenzy' }
local group_unit_types = { ['unit'] = true, ['spider-unit'] = true }
local station_names = { 'mtn-addon-abandoned-relay-station-medium', 'beacon' }
local modes = { 'boss', 'hive', 'signal', 'rocket' }
local station_layout = { { -110, -70 }, { 110, 0 }, { -110, 70 } }
local station_colors = { held = { 0.2, 0.9, 0.3 }, free = { 0.9, 0.25, 0.2 } }
local train_types =
{
    ['locomotive'] = true,
    ['cargo-wagon'] = true,
    ['fluid-wagon'] = true,
    ['artillery-wagon'] = true
}

local silo_colors = { ready = { 0.2, 0.9, 0.3 }, offline = { 0.9, 0.25, 0.2 }, launch = { 1, 0.75, 0.2 } }
local minute = 3600
local update_ticks = 30
local max_alive = 250
local group_size = 30
local spawn_lateral = 200
local spawn_spread = 140
local siege_share = 0.4
local nests_share = 0.75
local wave_warning = 600
local siege_interval = 1800
local late_interval = 2700
local late_wave_share = 0.5
local reinforcement_interval = 1200
local reinforcement_size = 15
local nest_guards = 5
local nest_coins = 500
local nest_xp = 2048
local healthy_train_share = 0.75
local healthy_train_coins = 1500
local boss_radius = 40
local boss_summon_interval = 900
local boss_summon_size = 10
local boss_command_interval = 1200
local addon_boss_health = 10
local boss_base_health = 3000
local max_rage = 10
local max_volley = 20
local boss_rescale_delay = 2 * minute
local hive_nest_coins = 250
local hive_nest_xp = 1024
local hive_nest_delay = 600
local hive_max_nests = 14
local signal_share = 0.6
local signal_interval = 1200
local station_radius = 20
local station_capture_ticks = 600
local station_loss_ticks = 1800
local station_hold_ticks = 1800
local max_mode_rage = 5
local rocket_share = 0.6
local rocket_retry = 600
local elite_supply_share = 0.06
local early_start_delay = 1800
local early_start_coins = 300

local vote_duration = 5 * minute
local objectives_before_end = 2
local silo_name = 'rocket-silo'
local recipe_name = 'rocket-part'
local place_attempts = 12
local clear_radius = 14
local max_train_distance = 180
local bank_ticks = 1800
local knockout_loss = 0.05
local repair_ticks = 1200
local countdown_ticks = 4500
local power_after_launch = 1800

local vote_button_name = Gui.uid_name()
local ready_button_name = Gui.uid_name()

local function log_fight(fight, message)
    local max_health = Public.get('locomotive_max_health') or 0
    local health = Public.get('locomotive_health') or 0
    local train_share = 0
    if max_health > 0 then
        train_share = health / max_health
    end
    Server.output_script_data(
        'Final battle: ' .. message ..
        ' | mode=' .. (fight.mode or 'boss') ..
        ', time=' .. Math.floor((game.tick - fight.start_tick) / 60) .. 's' ..
        ', players=' .. #game.connected_players ..
        ', train=' .. Math.floor(train_share * 100) .. '%' ..
        ', lowest_train=' .. Math.floor(fight.lowest_train * 100) .. '%' ..
        ', deaths=' .. fight.deaths ..
        ', nests_destroyed=' .. fight.nests_destroyed ..
        ', rage=' .. fight.rage
    )
end

local function process_queue(fight, surface, locomotive)
    local entry = fight.queue[1]
    if not entry then
        return
    end

    local alive = surface.count_entities_filtered({ type = { 'unit', 'spider-unit' }, force = enemy_forces, limit = max_alive })
    local size = Math.min(entry.size, max_alive - alive)
    table.remove(fight.queue, 1)
    if size <= 0 then
        return
    end

    local wave_number = WD.get('wave_number') or 0
    WD.wave_defense_set_unit_raffle(wave_number)
    local group = surface.create_unit_group({ position = entry.position, force = 'enemy' })
    local spawned = 0

    for index = 1, size do
        local is_elite = index <= entry.elites
        local name
        if is_elite then
            name = WD.wave_defense_roll_boss_name()
        end
        local prototype = name and prototypes.entity[name]
        if not prototype or not group_unit_types[prototype.type] then
            if Math.random(1, 4) == 1 then
                name = WD.wave_defense_roll_spitter_name()
            else
                name = WD.wave_defense_roll_biter_name()
            end
            prototype = name and prototypes.entity[name]
            if not prototype or not group_unit_types[prototype.type] then
                name = 'behemoth-biter'
            end
        end

        local wanted = { x = entry.position.x + Math.random(-8, 8), y = entry.position.y + Math.random(-8, 8) }
        local position = surface.find_non_colliding_position(name, wanted, 16, 1)
        local unit = position and surface.create_entity({ name = name, position = position, force = 'enemy' })
        if unit and unit.valid then
            unit.ai_settings.allow_destroy_when_commands_fail = true
            unit.ai_settings.allow_try_return_to_spawner = false
            unit.ai_settings.do_separation = true
            if is_elite then
                local health = addon_boss_health
                if not name:find('mtn-addon-boss-', 1, true) then
                    local modified_boss_unit_health = WD.get('modified_boss_unit_health')
                    health = Math.clamp(modified_boss_unit_health.current_value, 2, 500)
                end
                BiterHealthBooster.add_boss_unit(unit, health, 0.55)
                if fight.elites then
                    fight.elites[unit.unit_number] = true
                end
            end
            group.add_member(unit)
            spawned = spawned + 1
        end
    end

    if spawned == 0 then
        group.destroy()
        return
    end

    if entry.station then
        group.set_command(
            {
                type = defines.command.compound,
                structure_type = defines.compound_command.return_last,
                commands =
                {
                    { type = defines.command.attack_area, destination = entry.station, radius = 12, distraction = defines.distraction.by_enemy },
                    { type = defines.command.wander, radius = 10, ticks_to_wait = station_hold_ticks, distraction = defines.distraction.by_enemy },
                    { type = defines.command.attack, target = locomotive, distraction = defines.distraction.by_anything }
                }
            }
        )
    else
        local generated_units = WD.get('generated_units')
        local unit_groups_size = WD.get('unit_groups_size')
        local id = group.unique_id
        generated_units.unit_groups[id] = group
        generated_units.unit_group_pos.positions[id] = { position = { x = group.position.x, y = group.position.y }, index = 0 }
        WD.set('unit_groups_size', unit_groups_size + 1)
        group.set_command({ type = defines.command.attack, target = locomotive, distraction = defines.distraction.by_anything })
    end
    group.start_moving()
end

local function update_waves(fight, surface, locomotive)
    local tick = game.tick
    local wave = fight.wave
    if wave then
        if tick < wave.tick then
            return
        end
        fight.wave = nil

        local players = #game.connected_players
        local rounds = Public.get_stateful('rounds_survived') or 0
        local size = Math.min(120, Math.min(15 + players * 4.5, 40 + players * 2) + rounds)
        if fight.phase == 'siege' then
            size = Math.floor(size * Math.min(1.2, 0.6 + 0.1 * fight.waves))
        else
            local rage = 0
            if not fight.boss then
                rage = Math.min(max_mode_rage, fight.rage)
            end
            size = Math.floor(size * late_wave_share * (1 + 0.1 * rage))
        end

        local elites = 2
        if players < 4 then
            elites = 1
        end
        elites = Math.min(8, elites + Math.floor(players / 5) + Math.floor(rounds / 10))

        local groups = Math.max(1, Math.ceil(size / group_size))
        for _ = 1, groups do
            fight.queue[#fight.queue + 1] = { position = wave.position, size = Math.ceil(size / groups), elites = Math.ceil(elites / groups) }
        end

        if not Public.is_modded_pt2 or players < 3 or Math.random(1, 2) ~= 1 then
            return
        end

        local limit = Math.min(5, 1 + Math.floor(rounds / 8), Math.max(1, Math.ceil(players / 5)))
        local demolishers = surface.count_entities_filtered({ name = { 'small-demolisher', 'medium-demolisher' }, limit = limit })
        if demolishers >= limit then
            return
        end

        local wave_number = WD.get('wave_number') or 0
        local name = 'small-demolisher'
        if wave_number >= 800 and Math.random(1, 4) ~= 1 then
            name = 'medium-demolisher'
        end
        local spawn = surface.find_non_colliding_position(name, wave.position, 32, 2)
        if spawn then
            surface.create_segmented_unit({ name = name, position = spawn, force = 'aggressors_frenzy' })
        end
        return
    end

    if tick < fight.next_wave then
        return
    end

    local side = Math.random(1, 2) == 1 and -1 or 1
    local offset = Math.random(-spawn_spread, spawn_spread)
    local wanted = Orient.world(side * spawn_lateral, Orient.progression(locomotive.position) + offset)
    local position = surface.find_non_colliding_position('behemoth-biter', wanted, 64, 2)
    if not position then
        return
    end

    fight.waves = fight.waves + 1
    fight.wave = { position = position, tick = tick + wave_warning }
    fight.next_wave = tick + (fight.phase == 'siege' and siege_interval or late_interval)

    local direction = side < 0 and 'west' or 'east'
    local is_horizontal = Orient.is_horizontal()
    if is_horizontal then
        direction = side < 0 and 'north' or 'south'
    end
    Alert.alert_all_players_location({ position = position }, { 'stateful.final_wave_incoming', { 'stateful.direction_' .. direction }, wave_warning / 60 }, nil, 10, 'minor')
end

local function place_nest(fight, surface, locomotive, index, offset)
    local side = index % 2 == 0 and 1 or -1
    local wanted = Orient.world(side * Math.random(110, 170), Orient.progression(locomotive.position) + offset)
    local name = index % 3 == 0 and 'spitter-spawner' or 'biter-spawner'
    local position = surface.find_non_colliding_position(name, wanted, 48, 1) or surface.find_non_colliding_position(name, wanted, 128, 2)
    local entity = position and surface.create_entity({ name = name, position = position, force = 'enemy' })
    if not entity or not entity.valid then
        return
    end

    local players = #game.connected_players
    local modified_boss_unit_health = WD.get('modified_boss_unit_health')
    local health = Math.clamp(modified_boss_unit_health.current_value, 20, 500)
    BiterHealthBooster.add_boss_unit(entity, health * (1 + 0.05 * players), 0.8)

    local wave_number = WD.get('wave_number') or 0
    WD.wave_defense_set_worm_raffle(wave_number)
    local guards = Math.min(nest_guards, 1 + players)
    for guard = 1, guards do
        local angle = guard / guards * 2 * Math.pi
        local guard_wanted = { x = position.x + Math.cos(angle) * 12, y = position.y + Math.sin(angle) * 12 }
        local worm_name = WD.wave_defense_roll_worm_name()
        local worm_position = worm_name and surface.find_non_colliding_position(worm_name, guard_wanted, 8, 1)
        if worm_position then
            surface.create_entity({ name = worm_name, position = worm_position, force = 'enemy' })
        end
    end

    local force = game.forces.player
    force.chart(surface, { { position.x - 32, position.y - 32 }, { position.x + 32, position.y + 32 } })
    local tag = force.add_chart_tag(surface, { icon = { type = 'virtual', name = 'signal-red' }, position = position, text = 'Nest' })
    fight.nests[#fight.nests + 1] = { entity = entity, position = position, tag = tag }
end

local function update_nests(fight)
    for index = #fight.nests, 1, -1 do
        local nest = fight.nests[index]
        if not nest.entity.valid then
            if nest.tag and nest.tag.valid then
                nest.tag.destroy()
            end
            table.remove(fight.nests, index)
            fight.nests_destroyed = fight.nests_destroyed + 1
            if fight.mode == 'hive' then
                Public.give_team_coins(hive_nest_coins, 'final_battle')
                RPG.add_to_global_pool(hive_nest_xp, false, 'final_battle')
                fight.next_nest = game.tick + hive_nest_delay
                Alert.alert_all_players(20, { 'stateful.final_hive_nest_destroyed', fight.nests_destroyed, fight.nest_target, hive_nest_coins }, nil, nil, nil, 'global')
            else
                Public.give_team_coins(nest_coins, 'final_battle')
                RPG.add_to_global_pool(nest_xp, false, 'final_battle')
                Alert.alert_all_players(20, { 'stateful.final_nest_destroyed', #fight.nests, nest_coins }, nil, nil, nil, 'global')
            end
        end
    end

    if #fight.nests == 0 or game.tick < fight.next_reinforcement then
        return
    end

    fight.next_reinforcement = game.tick + reinforcement_interval
    local nest = fight.nests[Math.random(1, #fight.nests)]
    local size = Math.min(reinforcement_size, 4 + #game.connected_players)
    if not fight.boss then
        size = size + Math.min(max_mode_rage, fight.rage)
    end
    fight.queue[#fight.queue + 1] = { position = nest.position, size = size, elites = 0 }
end

local function start_boss(fight, surface, locomotive, train_share)
    local side = Math.random(1, 2) == 1 and -1 or 1
    local offset = Math.random(-spawn_spread, spawn_spread)
    local wanted = Orient.world(side * spawn_lateral, Orient.progression(locomotive.position) + offset)
    local position = surface.find_non_colliding_position('behemoth-biter', wanted, 64, 2)
        or surface.find_non_colliding_position('behemoth-biter', locomotive.position, 200, 4)

    local wave_number = WD.get('wave_number') or 0
    WD.wave_defense_set_unit_raffle(wave_number)
    local boss_raffle = WD.get('boss_raffle') or {}
    local names = {}
    local highest = 0
    for raffle_name, weight in pairs(boss_raffle) do
        local prototype = prototypes.entity[raffle_name]
        local tier
        if raffle_name:find('mtn-addon-boss-', 1, true) then
            tier = tonumber(raffle_name:match('%-t(%d+)$'))
        end
        if tier and weight > 0 and tier >= highest and prototype and group_unit_types[prototype.type] then
            if tier > highest then
                names = {}
                highest = tier
            end
            names[#names + 1] = raffle_name
        end
    end

    local name = 'mtn-addon-boss-piercing-biter-t1'
    if #names > 0 then
        table.sort(names)
        name = names[Math.random(1, #names)]
    else
        local prototype = prototypes.entity[name]
        if not prototype or not group_unit_types[prototype.type] then
            name = 'behemoth-biter'
        end
    end

    position = position and surface.find_non_colliding_position(name, position, 64, 2)
    local boss = position and surface.create_entity({ name = name, position = position, force = 'enemy' })
    if not boss or not boss.valid then
        return
    end

    local tick = game.tick
    fight.phase = 'boss'
    fight.boss = boss
    fight.boss_name = boss_names[Math.random(1, #boss_names)]
    fight.boss_stream = 'acid-stream-spitter-behemoth'
    local element = name:match('^mtn%-addon%-boss%-(%a+)%-')
    if element and prototypes.entity['mtn-addon-' .. element .. '-stream'] then
        fight.boss_stream = 'mtn-addon-' .. element .. '-stream'
    end
    fight.boss_attack = tick + 240
    fight.boss_summon = tick + boss_summon_interval

    boss.ai_settings.allow_destroy_when_commands_fail = false
    boss.ai_settings.allow_try_return_to_spawner = false
    local modified_boss_unit_health = WD.get('modified_boss_unit_health')
    local health = boss_base_health * Math.clamp(modified_boss_unit_health.current_value, 50, 500) / boss.max_health
    if name:find('mtn-addon-boss-', 1, true) then
        health = Math.max(addon_boss_health, health)
    end
    local players = #game.connected_players
    local rounds = Public.get_stateful('rounds_survived') or 0
    local player_factor = Math.min(7, 1 + 0.3 * players, 2 + 0.2 * players)
    fight.boss_players = players
    BiterHealthBooster.add_boss_unit(boss, health * player_factor * (1 + 0.02 * rounds), 1.2)
    rendering.draw_text(
        {
            text = fight.boss_name,
            surface = surface,
            target = { entity = boss, offset = { 0, -5 } },
            color = { 1, 0.3, 0.2 },
            scale = 2.5,
            alignment = 'center'
        }
    )
    fight.boss_command = tick + boss_command_interval
    boss.commandable.set_command({ type = defines.command.attack, target = locomotive, distraction = defines.distraction.by_anything })
    fight.queue[#fight.queue + 1] = { position = position, size = Math.min(20, 5 + players * 2), elites = Math.min(4, Math.ceil(players / 3)) }

    Alert.alert_all_players_location({ position = position }, { 'stateful.final_boss_start', fight.boss_name }, nil, 30, 'global')
    Server.to_discord_embed('Final battle: ' .. fight.boss_name .. ' has arrived!')
    if train_share >= healthy_train_share then
        Public.give_team_coins(healthy_train_coins, 'final_battle')
        Alert.alert_all_players(20, { 'stateful.final_healthy_train', healthy_train_coins }, nil, nil, nil, 'global')
    end
    local units = BiterHealthBooster.get('biter_health_boost_units')
    log_fight(fight, 'boss phase started, boss=' .. fight.boss_name .. ', unit=' .. name .. ', health=' .. Math.floor(units[boss.unit_number][1]))
end

local function update_boss(fight, surface, locomotive)
    local tick = game.tick
    local boss = fight.boss
    local players = #game.connected_players
    if players == 0 or players >= fight.boss_players then
        fight.rescale_tick = nil
    elseif not fight.rescale_tick then
        fight.rescale_tick = tick + boss_rescale_delay
    elseif tick >= fight.rescale_tick then
        local new_factor = Math.min(7, 1 + 0.3 * players, 2 + 0.2 * players)
        local old_factor = Math.min(7, 1 + 0.3 * fight.boss_players, 2 + 0.2 * fight.boss_players)
        local ratio = new_factor / old_factor
        fight.boss_players = players
        fight.rescale_tick = nil
        local boosted_units = BiterHealthBooster.get('biter_health_boost_units')
        local boosted = boosted_units[boss.unit_number]
        if boosted then
            boosted[1] = Math.max(1, Math.floor(boosted[1] * ratio))
            boosted[3].max_health = Math.max(1, Math.floor(boosted[3].max_health * ratio))
            log_fight(fight, 'boss health lowered, max_health=' .. boosted[3].max_health)
        end
    end

    if tick >= fight.boss_command then
        fight.boss_command = tick + boss_command_interval
        boss.commandable.set_command({ type = defines.command.attack, target = locomotive, distraction = defines.distraction.by_anything })
    end
    if tick >= fight.boss_summon then
        fight.boss_summon = tick + boss_summon_interval
        fight.queue[#fight.queue + 1] = { position = { x = boss.position.x, y = boss.position.y }, size = Math.min(boss_summon_size, 3 + players), elites = 0 }
    end
    if tick < fight.boss_attack then
        return
    end

    local units = BiterHealthBooster.get('biter_health_boost_units')
    local pool = units and units[boss.unit_number]
    local boss_share = boss.health / boss.max_health
    if pool then
        boss_share = Math.clamp(pool[1] / pool[3].max_health, 0, 1)
    end

    local interval = 240
    if fight.rage > 0 then
        interval = 120
    elseif boss_share <= 0.5 then
        interval = 180
    end
    fight.boss_attack = tick + interval

    local targets = {}
    local entities = surface.find_entities_filtered({ position = boss.position, radius = boss_radius, force = 'player', limit = 200 })
    for _, entity in pairs(entities) do
        if entity.health and entity.destructible and not train_types[entity.type] then
            targets[#targets + 1] = entity
        end
    end
    if #targets == 0 then
        return
    end

    local shots = 3 + Math.floor(players / 5) + fight.rage * 2
    if boss_share <= 0.5 then
        shots = shots + 2
    end
    for index = 1, Math.min(max_volley, 5 + players, shots) do
        local target = targets[Math.random(1, #targets)]
        if target.valid then
            if index % 2 == 0 then
                surface.create_entity({ name = 'explosive-rocket', position = boss.position, force = boss.force, source = boss.position, target = target, max_range = 64, speed = 0.4 })
            else
                surface.create_entity({ name = fight.boss_stream, position = boss.position, force = boss.force, source = boss.position, target = target.position })
            end
        end
    end
end

local function update_hive(fight, surface, locomotive)
    if game.tick < fight.next_nest then
        return
    end

    local players = #game.connected_players
    local rounds = Public.get_stateful('rounds_survived') or 0
    local count = 3
    if players < 3 then
        count = 1
    elseif players < 5 then
        count = 2
    end
    count = Math.min(6, count + Math.floor(players / 10) + Math.floor(rounds / 15))

    local wanted = Math.min(count, fight.nest_target - fight.nests_destroyed)
    while #fight.nests < wanted do
        local before = #fight.nests
        fight.nests_placed = fight.nests_placed + 1
        place_nest(fight, surface, locomotive, fight.nests_placed, Math.random(-110, 110))
        if #fight.nests == before then
            fight.next_nest = game.tick + hive_nest_delay
            return
        end
        Alert.alert_all_players_location({ position = fight.nests[#fight.nests].position }, { 'stateful.final_hive_nest_appeared' }, nil, 10, 'minor')
    end
end

local function start_signal(fight, surface, locomotive)
    fight.phase = 'signal'
    fight.stations = {}
    fight.signal = 0
    fight.signal_goal = Math.floor(fight.duration * signal_share)
    fight.next_station_attack = game.tick + signal_interval

    local mirror = Math.random(1, 2) == 1 and -1 or 1
    local name
    for _, station_name in ipairs(station_names) do
        if prototypes.entity[station_name] then
            name = station_name
            break
        end
    end
    if not name then
        return false
    end

    local force = game.forces.player
    for index, spot in ipairs(station_layout) do
        local letter = string.char(64 + index)
        local lateral = spot[1] * mirror
        local offset = spot[2]
        local wanted = Orient.world(lateral, Orient.progression(locomotive.position) + offset)
        local position = surface.find_non_colliding_position(name, wanted, 48, 1) or surface.find_non_colliding_position(name, wanted, 128, 2)
        local entity = position and surface.create_entity({ name = name, position = position, force = 'neutral' })
        if entity and entity.valid then
            entity.destructible = false
            entity.minable_flag = false
            entity.operable = false

            force.chart(surface, { { position.x - 32, position.y - 32 }, { position.x + 32, position.y + 32 } })
            fight.stations[#fight.stations + 1] =
            {
                entity = entity,
                position = position,
                letter = letter,
                lateral = lateral,
                offset = offset,
                control = 0,
                held = false,
                inside = 0,
                circle = rendering.draw_circle({ color = station_colors.free, radius = station_radius, width = 4, filled = false, target = position, surface = surface, draw_on_ground = true }),
                label = rendering.draw_text({ text = letter .. ' 0%', surface = surface, target = { x = position.x, y = position.y - 5 }, color = station_colors.free, scale = 3, alignment = 'center' }),
                tag = force.add_chart_tag(surface, { icon = { type = 'virtual', name = 'signal-red' }, position = position, text = letter })
            }
        end
    end
    if #fight.stations == 0 then
        return false
    end

    local players = #game.connected_players
    local needed = 3
    if players < 3 then
        needed = 1
    elseif players < 5 then
        needed = 2
    end
    needed = Math.min(#fight.stations, needed)

    Alert.alert_all_players(30, { 'stateful.final_signal_start', needed }, nil, nil, nil, 'global')
    Server.to_discord_embed('Final battle: hold the stations until the signal is sent!')
    log_fight(fight, 'signal started, stations=' .. #fight.stations .. ', goal=' .. Math.floor(fight.signal_goal / 60) .. 's')
    return true
end

local function count_players_inside(surface, position)
    local count = 0
    for _, player in pairs(game.connected_players) do
        local character = player.character
        if character and character.valid and character.surface.index == surface.index then
            local x = character.position.x - position.x
            local y = character.position.y - position.y
            if x * x + y * y <= station_radius * station_radius then
                count = count + 1
            end
        end
    end
    return count
end

local function update_signal(fight, surface)
    local held = 0
    local held_inside = 0
    for _, station in pairs(fight.stations) do
        local inside = count_players_inside(surface, station.position)
        local allowed = inside * 2
        local enemies = surface.count_entities_filtered({ type = { 'unit', 'spider-unit' }, force = enemy_forces, position = station.position, radius = station_radius, limit = allowed + 1 })
        local before = station.control
        station.inside = inside

        if inside > 0 and enemies <= allowed then
            station.control = Math.min(1, before + update_ticks / station_capture_ticks * Math.min(3, inside))
        elseif inside == 0 and enemies > 0 then
            station.control = Math.max(0, before - update_ticks / station_loss_ticks)
        end

        if station.control ~= before then
            if not station.held and station.control >= 1 then
                station.held = true
                Alert.alert_all_players_location({ position = station.position }, { 'stateful.final_station_taken', station.letter }, nil, 10, 'minor')
            elseif station.held and station.control <= 0 then
                station.held = false
                Alert.alert_all_players_location({ position = station.position }, { 'stateful.final_station_lost', station.letter }, nil, 15, 'global')
            end

            local color = station.held and station_colors.held or station_colors.free
            if station.circle.valid then
                station.circle.color = color
            end
            if station.label.valid then
                station.label.color = color
                station.label.text = station.letter .. ' ' .. Math.floor(station.control * 100) .. '%'
            end
            if station.tag and station.tag.valid then
                station.tag.icon = { type = 'virtual', name = station.held and 'signal-green' or 'signal-red' }
            end
        end

        if station.held then
            held = held + 1
            held_inside = held_inside + inside
        end
    end

    local players = #game.connected_players
    local needed = 3
    if players < 3 then
        needed = 1
    elseif players < 5 then
        needed = 2
    end
    needed = Math.min(#fight.stations, needed)

    local bonus = 1 + Math.min(0.5, 0.1 * Math.max(0, held_inside - 1))
    fight.signal = Math.min(fight.signal_goal, fight.signal + update_ticks * Math.min(1, held / needed) * bonus)
end

local function attack_station(fight, surface, locomotive)
    if game.tick < fight.next_station_attack then
        return
    end
    fight.next_station_attack = game.tick + signal_interval

    local targets = {}
    for _, station in pairs(fight.stations) do
        if station.held then
            targets[#targets + 1] = station
        end
    end
    if #targets == 0 then
        targets = fight.stations
    end

    local station = targets[Math.random(1, #targets)]
    local side = station.lateral < 0 and -1 or 1
    local wanted = Orient.world(side * spawn_lateral, Orient.progression(locomotive.position) + station.offset)
    local position = surface.find_non_colliding_position('behemoth-biter', wanted, 64, 2)
    if position then
        local size = Math.min(reinforcement_size, 4 + #game.connected_players) + Math.min(max_mode_rage, fight.rage)
        fight.queue[#fight.queue + 1] = { position = position, size = size, elites = 0, station = station.position }
    end
end

local function place_silo(rocket, surface, locomotive)
    local progression = Orient.progression(locomotive.position)
    local position
    for _ = 1, place_attempts do
        local side = 1
        if Math.random(1, 2) == 1 then
            side = -1
        end
        local wanted = Orient.world(side * Math.random(60, 120), progression + Math.random(-80, 80))
        position = surface.find_non_colliding_position(silo_name, wanted, 24, 1)
        if position then
            local water_tiles = surface.count_tiles_filtered({ position = position, radius = clear_radius, collision_mask = 'water_tile', limit = 1 })
            if water_tiles == 0 then
                break
            end
            position = nil
        end
        local wanted_water_tiles = surface.count_tiles_filtered({ position = wanted, radius = clear_radius, collision_mask = 'water_tile', limit = 1 })
        if wanted_water_tiles == 0 then
            for _, entity in pairs(surface.find_entities_filtered({ position = wanted, radius = clear_radius, type = { 'simple-entity', 'tree', 'cliff' } })) do
                if entity.valid then
                    entity.destroy()
                end
            end
            position = surface.find_non_colliding_position(silo_name, wanted, 6, 1)
            if position then
                break
            end
        end
    end
    if not position then
        position = surface.find_non_colliding_position(silo_name, Orient.world(60, progression), 160, 2)
    end
    if not position then
        return false
    end

    local silo = surface.create_entity({ name = silo_name, position = position, force = 'player', quality = prototypes.quality.legendary and 'legendary' or nil })
    if not silo or not silo.valid then
        return false
    end
    silo.disabled_by_script = true
    silo.minable_flag = false

    for _, entity in pairs(surface.find_entities_filtered({ position = position, radius = clear_radius, type = { 'simple-entity' } })) do
        if entity.valid then
            entity.destroy()
        end
    end
    for _, mark in pairs({ rocket.label, rocket.tag }) do
        if mark.valid then
            mark.destroy()
        end
    end
    if rocket.entity and rocket.entity.valid then
        rocket.entity.destroy()
    end

    local force = game.forces.player
    force.chart(surface, { { position.x - 32, position.y - 32 }, { position.x + 32, position.y + 32 } })
    rocket.entity = silo
    rocket.position = position
    rocket.offline = false
    rocket.label = rendering.draw_text({ text = '', surface = surface, target = { x = position.x, y = position.y - 7 }, color = silo_colors.ready, scale = 2, alignment = 'center', use_rich_text = true })
    rocket.tag = force.add_chart_tag(surface, { icon = { type = 'item', name = silo_name }, position = position, text = '0%' })
    return true
end

local function place_rocket(collection, surface, locomotive)
    local goal = Math.min(1000, 100 + 60 * Math.max(1, #game.connected_players))
    local rocket = { ingredients = {}, goal = goal, stock = {}, done = 0, bank = 0, offline = false, repair = 0 }
    local recipe = prototypes.recipe[recipe_name]
    if not recipe then
        return false
    end

    local supplies = {}
    for _, ingredient in pairs(recipe.ingredients or {}) do
        if ingredient.type == 'item' then
            rocket.ingredients[#rocket.ingredients + 1] = ingredient.name
            rocket.stock[ingredient.name] = 0
            supplies[#supplies + 1] = '[item=' .. ingredient.name .. '] 0/' .. goal
        end
    end
    if #rocket.ingredients == 0 then
        return false
    end

    local placed = place_silo(rocket, surface, locomotive)
    if not placed then
        return false
    end
    collection.rocket = rocket
    rocket.label.text = '0%  ' .. table.concat(supplies, '  ')
    return true
end

local function update_silo(rocket, surface, ticks, fill_ticks)
    local event
    local silo = rocket.entity
    if not silo or not silo.valid then
        for _, ghost in pairs(surface.find_entities_filtered({ ghost_name = silo_name, position = rocket.position, radius = 3 })) do
            ghost.destroy()
        end
        rocket.entity = nil
        silo = surface.create_entity({ name = silo_name, position = rocket.position, force = 'player', quality = prototypes.quality.legendary and 'legendary' or nil })
        if silo and silo.valid then
            silo.disabled_by_script = true
            silo.minable_flag = false
            silo.destructible = false
            rocket.entity = silo
            if not rocket.offline then
                rocket.offline = true
                rocket.repair = 0
                rocket.launch_tick = nil
                rocket.powered_until = nil
                rocket.bank = 0
                rocket.done = Math.max(0, rocket.done - Math.ceil(rocket.goal * knockout_loss))
                event = 'offline'
            end
        end
    elseif rocket.launch_tick then
        if game.tick >= rocket.launch_tick then
            silo.destructible = false
            silo.launch_rocket()
            event = 'launched'
        end
    else
        local inventory = silo.get_inventory(defines.inventory.crafter_input)
        for _, name in pairs(rocket.ingredients) do
            local missing = rocket.goal - rocket.done - rocket.stock[name]
            if missing > 0 then
                local count = Math.min(missing, inventory.get_item_count(name))
                if count > 0 then
                    rocket.stock[name] = rocket.stock[name] + inventory.remove({ name = name, count = count })
                end
            end
        end

        if rocket.offline then
            local inside = count_players_inside(surface, rocket.position)
            if inside > 0 then
                rocket.repair = rocket.repair + ticks * Math.min(3, inside)
                if rocket.repair >= repair_ticks then
                    rocket.offline = false
                    silo.destructible = true
                    event = 'online'
                end
            end
        elseif fill_ticks then
            local speed = rocket.goal / fill_ticks
            rocket.bank = Math.min(rocket.bank + speed * ticks, Math.max(1, speed * bank_ticks))
            local amount = Math.min(rocket.goal - rocket.done, Math.floor(rocket.bank))
            for _, name in pairs(rocket.ingredients) do
                amount = Math.min(amount, rocket.stock[name])
            end
            if amount > 0 then
                for _, name in pairs(rocket.ingredients) do
                    rocket.stock[name] = rocket.stock[name] - amount
                end
                rocket.bank = rocket.bank - amount
                rocket.done = rocket.done + amount
            end
            if rocket.done >= rocket.goal then
                rocket.launch_tick = game.tick + countdown_ticks
                rocket.powered_until = rocket.launch_tick + power_after_launch
                silo.operable = false
                silo.disabled_by_script = false
                silo.rocket_parts = silo.prototype.rocket_parts_required
                event = 'countdown'
            end
        end
    end

    local progress = Math.floor(rocket.done / rocket.goal * 100) .. '%'
    local label = rocket.label
    if label.valid then
        if rocket.offline then
            label.text = { 'stateful.final_rocket_label_offline', Math.floor(rocket.repair / repair_ticks * 100) }
            label.color = silo_colors.offline
        elseif rocket.launch_tick then
            label.text = { 'stateful.final_rocket_label_launch', Math.max(0, Math.ceil((rocket.launch_tick - game.tick) / 60)) }
            label.color = silo_colors.launch
        else
            local supplies = {}
            for _, name in pairs(rocket.ingredients) do
                supplies[#supplies + 1] = '[item=' .. name .. '] ' .. Math.min(rocket.goal, rocket.done + rocket.stock[name]) .. '/' .. rocket.goal
            end
            label.text = progress .. '  ' .. table.concat(supplies, '  ')
            label.color = silo_colors.ready
        end
    end
    local tag = rocket.tag
    if tag and tag.valid and tag.text ~= progress then
        tag.text = progress
    end
    return event
end

local function update_rocket(fight, rocket, surface, locomotive)
    local event = update_silo(rocket, surface, update_ticks, fight.duration * rocket_share)
    if event == 'offline' then
        Alert.alert_all_players_location({ position = rocket.position }, { 'stateful.final_rocket_offline' }, nil, 20, 'global')
        log_fight(fight, 'silo knocked out')
    elseif event == 'online' then
        Alert.alert_all_players_location({ position = rocket.position }, { 'stateful.final_rocket_online' }, nil, 10, 'minor')
    elseif event == 'countdown' then
        Alert.alert_all_players_location({ position = rocket.position }, { 'stateful.final_rocket_countdown', Math.ceil((rocket.launch_tick - game.tick) / 60) }, nil, 30, 'global')
        Server.to_discord_embed('Final battle: the rocket is ready, the countdown has started!')
        log_fight(fight, 'countdown started')

        local players = #game.connected_players
        local rounds = Public.get_stateful('rounds_survived') or 0
        local size = Math.min(120, Math.min(15 + players * 4.5, 40 + players * 2) + rounds)
        size = Math.floor(size * late_wave_share * (1 + 0.1 * Math.min(max_mode_rage, fight.rage)))
        local progression = Orient.progression(locomotive.position)
        local offset = Orient.progression(rocket.position) - progression
        for side = -1, 1, 2 do
            local wanted = Orient.world(side * spawn_lateral, progression + offset)
            local position = surface.find_non_colliding_position('behemoth-biter', wanted, 64, 2)
            if position then
                fight.queue[#fight.queue + 1] = { position = position, size = size, elites = 0, station = rocket.position }
            end
        end
    end
    return event
end

local function attack_rocket(fight, rocket, surface, locomotive)
    if rocket.offline then
        return
    end

    local players = #game.connected_players
    local size = Math.floor(Math.min(reinforcement_size, 4 + players) * (1 + 0.25 * fight.rocket_stage)) + Math.min(max_mode_rage, fight.rage)
    local progress = rocket.done / rocket.goal
    local stage = Math.min(3, Math.floor(progress * 4))
    local sides = { -1, 1 }
    if stage > fight.rocket_stage then
        fight.rocket_stage = stage
        Alert.alert_all_players_location({ position = rocket.position }, { 'stateful.final_rocket_stage', stage * 25 }, nil, 15, 'global')
    else
        if game.tick < fight.next_rocket_attack then
            return
        end
        fight.next_rocket_attack = game.tick + Math.max(signal_interval, 2700 - 500 * players)
        local lateral = Orient.lateral(rocket.position)
        sides = { lateral < 0 and -1 or 1 }
    end

    local progression = Orient.progression(locomotive.position)
    local offset = Orient.progression(rocket.position) - progression
    for _, side in ipairs(sides) do
        local wanted = Orient.world(side * spawn_lateral, progression + offset)
        local position = surface.find_non_colliding_position('behemoth-biter', wanted, 64, 2)
        if position then
            fight.queue[#fight.queue + 1] = { position = position, size = size, elites = 0, station = rocket.position }
        end
    end
end

local function prepare_rocket()
    local collection = Public.get_stateful('collection')
    if not collection or collection.final_mode ~= 'rocket' or collection.final_arena_disabled or collection.game_won then
        return
    end

    local pre_final_battle = Public.get('pre_final_battle')
    local final_battle = Public.get('final_battle')
    local game_lost = Public.get('game_lost')
    if not pre_final_battle or final_battle or game_lost then
        return
    end

    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    local rocket = collection.rocket
    if rocket then
        local event = update_silo(rocket, locomotive.surface, 60)
        if event == 'offline' then
            Alert.alert_all_players_location({ position = rocket.position }, { 'stateful.final_rocket_offline' }, nil, 20, 'global')
        end
        return
    end
    if game.tick < (collection.rocket_retry_tick or 0) then
        return
    end

    collection.rocket_retry_tick = game.tick + rocket_retry
    local placed = place_rocket(collection, locomotive.surface, locomotive)
    if placed then
        Alert.alert_all_players_location({ position = collection.rocket.position }, { 'stateful.final_rocket_placed', collection.rocket.goal }, nil, 30, 'global')
        Public.refresh_frames()
    end
end

local function resolve_final_mode(collection)
    if collection.final_mode then
        return collection.final_mode
    end

    local vote = collection.mode_vote
    if not vote then
        local last_mode = Public.get_stateful('last_final_mode')
        local options = {}
        for _, mode in ipairs(modes) do
            if mode ~= last_mode then
                options[#options + 1] = mode
            end
        end
        while #options > 2 do
            table.remove(options, Math.random(1, #options))
        end
        vote = { options = options, votes = {} }
    end

    local counts = { 0, 0 }
    for _, option in pairs(vote.votes) do
        counts[option] = counts[option] + 1
    end

    local index = 2
    if counts[1] == counts[2] then
        index = Math.random(1, 2)
    elseif counts[1] > counts[2] then
        index = 1
    end
    collection.final_mode = vote.options[index]
    collection.mode_vote = nil
    return collection.final_mode
end

local function start_fight(collection, surface, locomotive, train_share)
    local tick = game.tick
    local mode = resolve_final_mode(collection)
    Public.set_stateful('last_final_mode', mode)
    collection.fight =
    {
        mode = mode,
        phase = 'siege',
        start_tick = tick,
        duration = Math.max(minute, collection.survive_for_timer - tick),
        queue = {},
        nests = {},
        nests_destroyed = 0,
        waves = 0,
        next_wave = tick,
        rage = 0,
        deaths = 0,
        lowest_train = train_share
    }
    local fight = collection.fight
    if mode == 'hive' then
        local rounds = Public.get_stateful('rounds_survived') or 0
        fight.phase = 'hive'
        fight.nest_target = Math.min(hive_max_nests, 3 + Math.ceil(#game.connected_players / 2) + Math.floor(rounds / 10))
        fight.nests_placed = 0
        fight.next_nest = tick
        fight.next_reinforcement = tick + reinforcement_interval
        Alert.alert_all_players(30, { 'stateful.final_hive_start', fight.nest_target }, nil, nil, nil, 'global')
        Server.to_discord_embed('Final battle: destroy ' .. fight.nest_target .. ' nests to win!')
        log_fight(fight, 'hive started, target=' .. fight.nest_target)
        return
    end

    if mode == 'signal' then
        local started = start_signal(fight, surface, locomotive)
        if started then
            return
        end
    end

    if mode == 'rocket' then
        local rocket = collection.rocket
        local started = true
        if rocket then
            rocket.goal = Math.min(rocket.goal, 1000, 100 + 60 * Math.max(1, #game.connected_players))
            local x = rocket.position.x - locomotive.position.x
            local y = rocket.position.y - locomotive.position.y
            if x * x + y * y > max_train_distance * max_train_distance then
                started = place_silo(rocket, surface, locomotive)
            end
        else
            started = place_rocket(collection, surface, locomotive)
            rocket = collection.rocket
        end
        if started then
            fight.phase = 'rocket'
            fight.elites = {}
            fight.rocket_stage = 0
            fight.next_rocket_attack = tick + signal_interval
            Alert.alert_all_players_location({ position = rocket.position }, { 'stateful.final_rocket_start', rocket.goal }, nil, 30, 'global')
            Server.to_discord_embed('Final battle: supply and defend the rocket silo until the rocket launches!')
            log_fight(fight, 'rocket started, goal=' .. rocket.goal)
            return
        end
    end

    fight.mode = 'boss'
    fight.phase = 'siege'
    collection.final_mode = 'boss'
    Alert.alert_all_players(30, { 'stateful.final_siege_start' }, nil, nil, nil, 'global')
    log_fight(fight, 'siege phase started')
end

local function update_fight()
    local final_battle = Public.get_stateful('final_battle')
    if not final_battle then
        return
    end

    local collection = Public.get_stateful('collection')
    if not collection or collection.final_arena_disabled or collection.game_won then
        return
    end

    local fight = collection.fight
    local game_lost = Public.get('game_lost')
    if game_lost then
        if fight and not fight.lost then
            fight.lost = true
            log_fight(fight, 'lost in phase ' .. fight.phase)
        end
        return
    end

    if not collection.survive_for_timer or not collection.gather_time or collection.gather_time > 0 then
        return
    end

    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    local max_health = Public.get('locomotive_max_health') or 0
    local health = Public.get('locomotive_health') or 0
    local train_share = 0
    if max_health > 0 then
        train_share = health / max_health
    end

    local surface = locomotive.surface
    if not fight then
        start_fight(collection, surface, locomotive, train_share)
        fight = collection.fight
    end

    local tick = game.tick
    local elapsed = tick - fight.start_tick
    fight.lowest_train = Math.min(fight.lowest_train, train_share)

    if fight.phase == 'siege' and elapsed >= fight.duration * siege_share then
        fight.phase = 'nests'
        fight.next_reinforcement = tick + reinforcement_interval

        local players = #game.connected_players
        local rounds = Public.get_stateful('rounds_survived') or 0
        local count = 3
        if players < 3 then
            count = 1
        elseif players < 5 then
            count = 2
        end
        count = Math.min(6, count + Math.floor(players / 10) + Math.floor(rounds / 15))
        for index = 1, count do
            place_nest(fight, surface, locomotive, index, (index - (count + 1) / 2) * 240 / count + Math.random(-15, 15))
        end

        Alert.alert_all_players(30, { 'stateful.final_nests_start', #fight.nests }, nil, nil, nil, 'global')
        Server.to_discord_embed('Final battle: enemy nests have appeared around the train!')
        log_fight(fight, 'nests phase started, nests=' .. #fight.nests)
    end

    update_nests(fight)

    if fight.phase == 'nests' and (#fight.nests == 0 or elapsed >= fight.duration * nests_share) then
        start_boss(fight, surface, locomotive, train_share)
    end

    local won_caption
    local won_text
    if fight.phase == 'boss' then
        if not fight.boss.valid then
            won_caption = { 'stateful.final_boss_defeated', fight.boss_name }
            won_text = 'Final battle: ' .. fight.boss_name .. ' has been defeated!'
        end
    elseif fight.phase == 'hive' then
        if fight.nests_destroyed >= fight.nest_target then
            won_caption = { 'stateful.final_hive_won' }
            won_text = 'Final battle: all nests have been destroyed!'
        end
    elseif fight.phase == 'signal' then
        update_signal(fight, surface)
        if fight.signal >= fight.signal_goal then
            won_caption = { 'stateful.final_signal_won' }
            won_text = 'Final battle: the signal has been sent!'
        end
    elseif fight.phase == 'rocket' then
        local event = update_rocket(fight, collection.rocket, surface, locomotive)
        if event == 'launched' then
            won_caption = { 'stateful.final_rocket_won' }
            won_text = 'Final battle: the rocket has been launched!'
        end
    end

    if won_caption then
        if fight.phase ~= 'boss' and train_share >= healthy_train_share then
            Public.give_team_coins(healthy_train_coins, 'final_battle')
            Alert.alert_all_players(20, { 'stateful.final_healthy_train', healthy_train_coins }, nil, nil, nil, 'global')
        end
        Alert.alert_all_players(30, won_caption, nil, nil, nil, 'global')
        Server.to_discord_embed(won_text)
        collection.game_won = true
        log_fight(fight, 'won')
        return
    end

    if fight.phase ~= 'siege' and fight.phase ~= 'nests' and collection.survive_for and collection.survive_for <= 0 then
        if fight.rage == 0 then
            fight.rage = 1
            fight.next_rage = tick + minute
            if fight.boss then
                Alert.alert_all_players(30, { 'stateful.final_boss_enraged', fight.boss_name }, nil, nil, nil, 'global')
                Server.to_discord_embed('Final battle: ' .. fight.boss_name .. ' is enraged!')
            else
                Alert.alert_all_players(30, { 'stateful.final_mode_enraged' }, nil, nil, nil, 'global')
                Server.to_discord_embed('Final battle: time is up, the attacks are getting stronger!')
            end
            log_fight(fight, 'enraged')
        elseif tick >= fight.next_rage then
            fight.rage = Math.min(max_rage, fight.rage + 1)
            fight.next_rage = tick + minute
        end
    end

    if fight.phase == 'boss' then
        update_boss(fight, surface, locomotive)
    elseif fight.phase == 'hive' then
        update_hive(fight, surface, locomotive)
    elseif fight.phase == 'signal' then
        attack_station(fight, surface, locomotive)
    elseif fight.phase == 'rocket' then
        attack_rocket(fight, collection.rocket, surface, locomotive)
    end

    update_waves(fight, surface, locomotive)
    process_queue(fight, surface, locomotive)
end

local function update_early_start()
    local pre_final_battle = Public.get('pre_final_battle')
    local final_battle = Public.get('final_battle')
    local game_lost = Public.get('game_lost')
    if not pre_final_battle or final_battle or game_lost then
        return
    end

    local collection = Public.get_stateful('collection')
    if not collection or not collection.gather_time_timer or collection.early_start or not collection.ready_votes then
        return
    end

    local remaining = collection.gather_time_timer - game.tick
    local is_collapsing = Collapse.is_collapsing()
    local reverse_collapse_started = Collapse.has_reverse_collapse_started()
    if remaining <= early_start_delay or is_collapsing or reverse_collapse_started then
        return
    end

    local ready = 0
    local players = game.connected_players
    for _, player in pairs(players) do
        if collection.ready_votes[player.index] then
            ready = ready + 1
        end
    end
    if ready < Math.floor(#players / 2) + 1 then
        return
    end

    collection.early_start = true
    collection.gather_time_timer = game.tick + early_start_delay
    local coins = Math.floor((remaining - early_start_delay) / minute * early_start_coins)
    if coins > 0 then
        Public.give_team_coins(coins, 'final_battle')
    end
    Alert.alert_all_players(30, { 'stateful.final_early_start', early_start_delay / 60, coins }, nil, nil, nil, 'global')
end

local function update_vote()
    local collection = Public.get_stateful('collection')
    if not collection or collection.final_mode or collection.game_won then
        return
    end

    local game_lost = Public.get('game_lost')
    local game_won = Public.get('game_won')
    local final_battle = Public.get('final_battle')
    if game_lost or game_won or final_battle then
        return
    end

    local completed = Public.get_stateful('objectives_completed_count') or 0
    local required = Public.get_stateful('tasks_required_to_win') or 5
    if completed < required - objectives_before_end or #game.connected_players == 0 then
        return
    end

    local vote = collection.mode_vote
    if not vote then
        local last_mode = Public.get_stateful('last_final_mode')
        local options = {}
        for _, mode in ipairs(modes) do
            if mode ~= last_mode then
                options[#options + 1] = mode
            end
        end
        while #options > 2 do
            table.remove(options, Math.random(1, #options))
        end
        collection.mode_vote = { options = options, votes = {}, closes_tick = game.tick + vote_duration }
        Alert.alert_all_players(30, { 'stateful.final_mode_vote_open', vote_duration / minute }, nil, nil, nil, 'global')
        Public.refresh_frames()
        return
    end

    if game.tick < vote.closes_tick then
        for _, player in pairs(game.connected_players) do
            if not vote.votes[player.index] then
                return
            end
        end
    end

    local mode = resolve_final_mode(collection)
    Alert.alert_all_players(30, { 'stateful.final_mode_result', { 'stateful.final_mode_' .. mode }, { 'stateful.final_mode_' .. mode .. '_tooltip' } }, nil, nil, nil, 'global')
    local mode_name = 'The final boss'
    if mode == 'hive' then
        mode_name = 'The nest war'
    elseif mode == 'signal' then
        mode_name = 'The signal'
    elseif mode == 'rocket' then
        mode_name = 'The rocket'
    end
    Server.to_discord_embed('Vote result: the final battle is **' .. mode_name .. '**!')
    Public.refresh_frames()
end

local function get_rocket_caption(rocket)
    if rocket.offline then
        return { 'stateful.final_rocket_hint_offline', Math.floor(rocket.repair / repair_ticks * 100) }
    end
    if rocket.launch_tick then
        return { 'stateful.final_rocket_hint_launch', Math.max(0, Math.ceil((rocket.launch_tick - game.tick) / 60)) }
    end

    local supplies = {}
    for _, name in pairs(rocket.ingredients) do
        supplies[#supplies + 1] = '[item=' .. name .. '] ' .. Math.min(rocket.goal, rocket.done + rocket.stock[name]) .. '/' .. rocket.goal
    end
    return { 'stateful.final_rocket_hint', Math.floor(rocket.done / rocket.goal * 100), table.concat(supplies, '  ') }
end

function Public.final_mode_frame(frame, data)
    local collection = Public.get_stateful('collection')
    if not collection then
        return
    end

    local mode = collection.final_mode
    if mode then
        frame.add({ type = 'line' })
        frame.add({ type = 'label', caption = { 'stateful.final_mode', { 'stateful.final_mode_' .. mode } }, tooltip = { 'stateful.final_mode_' .. mode .. '_tooltip' } })
        if collection.rocket then
            data.rocket_label = frame.add({ type = 'label', caption = get_rocket_caption(collection.rocket), tooltip = { 'stateful.final_mode_rocket_tooltip' } })
            data.rocket_label.style.single_line = false
        end
        return
    end

    local vote = collection.mode_vote
    if not vote then
        return
    end

    local counts = { 0, 0 }
    for _, option in pairs(vote.votes) do
        counts[option] = counts[option] + 1
    end
    local minutes_left = Math.max(1, Math.ceil((vote.closes_tick - game.tick) / minute))

    frame.add({ type = 'line' })
    data.mode_label = frame.add({ type = 'label', caption = { 'stateful.final_mode_vote', minutes_left }, tooltip = { 'stateful.final_mode_vote_tooltip' } })
    data.mode_buttons = {}
    for index = 1, #vote.options do
        local flow = frame.add({ type = 'flow', name = 'final_mode_vote_' .. index })
        local button = flow.add({ type = 'button', name = vote_button_name, caption = { 'stateful.objective_vote_option', { 'stateful.final_mode_' .. vote.options[index] }, counts[index] }, tooltip = { 'stateful.final_mode_' .. vote.options[index] .. '_tooltip' }, tags = { option = index } })
        button.style.horizontally_stretchable = true
        data.mode_buttons[index] = button
    end
end

function Public.update_final_mode_frame(data)
    local collection = Public.get_stateful('collection')
    if collection and collection.rocket and data.rocket_label and data.rocket_label.valid then
        data.rocket_label.caption = get_rocket_caption(collection.rocket)
    end

    local vote = collection and collection.mode_vote
    if not vote or not data.mode_buttons then
        return
    end

    local counts = { 0, 0 }
    for _, option in pairs(vote.votes) do
        counts[option] = counts[option] + 1
    end
    local minutes_left = Math.max(1, Math.ceil((vote.closes_tick - game.tick) / minute))
    if data.mode_label.valid then
        data.mode_label.caption = { 'stateful.final_mode_vote', minutes_left }
    end
    for index, button in pairs(data.mode_buttons) do
        if button.valid then
            button.caption = { 'stateful.objective_vote_option', { 'stateful.final_mode_' .. vote.options[index] }, counts[index] }
        end
    end
end

function Public.final_battle_time_caption(collection)
    if collection.game_won then
        return { 'stateful.won' }
    end
    if collection.survive_for <= 0 then
        return { 'stateful.final_time_up' }
    end
    if collection.survive_for <= minute then
        return Math.floor(collection.survive_for / 60) .. 's'
    end
    return Math.floor(collection.survive_for / minute) .. 'm'
end

function Public.update_final_battle_frame(data)
    if not data.phase_label or not data.phase_label.valid then
        return
    end

    local collection = Public.get_stateful('collection')
    local fight = collection and collection.fight
    local phase = fight and fight.phase or 'siege'
    local caption
    local hint
    local progress
    if phase == 'hive' then
        caption = { 'stateful.final_mode_hive' }
        hint = { 'stateful.final_hive_hint', fight.nests_destroyed, fight.nest_target }
        progress = Math.min(1, fight.nests_destroyed / fight.nest_target)
    elseif phase == 'signal' then
        local held = 0
        for _, station in pairs(fight.stations) do
            if station.held then
                held = held + 1
            end
        end
        local players = #game.connected_players
        local needed = 3
        if players < 3 then
            needed = 1
        elseif players < 5 then
            needed = 2
        end
        needed = Math.min(#fight.stations, needed)

        progress = fight.signal / fight.signal_goal
        caption = { 'stateful.final_mode_signal' }
        hint = { 'stateful.final_signal_hint', held, needed, Math.floor(progress * 100) }
    elseif phase == 'rocket' then
        caption = { 'stateful.final_mode_rocket' }
        hint = get_rocket_caption(collection.rocket)
        progress = collection.rocket.done / collection.rocket.goal
    elseif phase == 'siege' then
        caption = { 'stateful.final_phase_siege' }
        hint = { 'stateful.final_phase_siege_hint' }
    elseif phase == 'nests' then
        caption = { 'stateful.final_phase_nests' }
        hint = { 'stateful.final_phase_nests_hint', #fight.nests }
    else
        local boss = fight.boss
        progress = 0
        if boss and boss.valid then
            local units = BiterHealthBooster.get('biter_health_boost_units')
            local pool = units and units[boss.unit_number]
            if pool then
                progress = Math.clamp(pool[1] / pool[3].max_health, 0, 1)
            else
                progress = boss.health / boss.max_health
            end
        end
        local hint_name = fight.rage > 0 and 'stateful.final_phase_boss_enraged' or 'stateful.final_phase_boss_hint'
        caption = { 'stateful.final_phase_boss', fight.boss_name }
        hint = { hint_name, Math.ceil(progress * 100) }
    end

    data.phase_label.caption = caption
    data.phase_hint.caption = hint
    data.boss_bar.visible = progress ~= nil
    if progress then
        data.boss_bar.value = progress
        data.boss_bar.style.color = phase == 'boss' and { 0.8, 0.1, 0.1 } or { 0.2, 0.8, 0.3 }
    end
end

function Public.final_battle_frame(frame, data)
    data.phase_label = frame.add({ type = 'label' })
    data.phase_label.style.font = 'default-bold'
    data.phase_hint = frame.add({ type = 'label' })
    data.phase_hint.style.single_line = false
    data.boss_bar = frame.add({ type = 'progressbar', value = 1 })
    data.boss_bar.style.horizontally_stretchable = true
    Public.update_final_battle_frame(data)
end

function Public.update_ready_frame(data)
    local button = data.ready_button
    if not button or not button.valid then
        return
    end

    local pre_final_battle = Public.get('pre_final_battle')
    local final_battle = Public.get('final_battle')
    local game_lost = Public.get('game_lost')
    local collection = Public.get_stateful('collection')
    local enabled = false
    if pre_final_battle and not final_battle and not game_lost then
        if collection and collection.gather_time_timer and not collection.early_start then
            enabled = true
        end
    end
    button.enabled = enabled

    local ready = 0
    local players = game.connected_players
    for _, player in pairs(players) do
        if collection.ready_votes and collection.ready_votes[player.index] then
            ready = ready + 1
        end
    end
    button.caption = { 'stateful.final_ready', ready, Math.floor(#players / 2) + 1 }
end

function Public.ready_frame(frame, data)
    data.ready_button = frame.add({ type = 'button', name = ready_button_name, tooltip = { 'stateful.final_ready_tooltip', early_start_delay / 60, early_start_coins } })
    data.ready_button.style.horizontally_stretchable = true
    Public.update_ready_frame(data)
end

Gui.on_click(
    vote_button_name,
    function (event)
        local player = event.player
        if SpamProtection.is_spamming(player, nil, 'Mtn v3 final mode vote') then
            return
        end

        local collection = Public.get_stateful('collection')
        local vote = collection and collection.mode_vote
        local index = event.element.tags.option
        if not vote or not vote.options[index] then
            return
        end

        vote.votes[player.index] = index
        player.print({ 'stateful.objective_vote_cast', { 'stateful.final_mode_' .. vote.options[index] } })
    end
)

Gui.on_click(
    ready_button_name,
    function (event)
        local player = event.player
        local is_spamming = SpamProtection.is_spamming(player, nil, 'Mtn v3 final battle ready')
        if is_spamming then
            return
        end

        local pre_final_battle = Public.get('pre_final_battle')
        local final_battle = Public.get('final_battle')
        local game_lost = Public.get('game_lost')
        if not pre_final_battle or final_battle or game_lost then
            return
        end

        local collection = Public.get_stateful('collection')
        if not collection or not collection.gather_time_timer or collection.early_start then
            return
        end

        collection.ready_votes = collection.ready_votes or {}
        collection.ready_votes[player.index] = not collection.ready_votes[player.index] or nil

        local ready = 0
        local players = game.connected_players
        for _, connected_player in pairs(players) do
            if collection.ready_votes[connected_player.index] then
                ready = ready + 1
            end
        end
        event.element.caption = { 'stateful.final_ready', ready, Math.floor(#players / 2) + 1 }
    end
)

local function on_player_died()
    local collection = Public.get_stateful('collection')
    local fight = collection and collection.fight
    if fight and not fight.lost and not collection.game_won then
        fight.deaths = fight.deaths + 1
    end
end

local function on_entity_died(event)
    local collection = Public.get_stateful('collection')
    local fight = collection and collection.fight
    local elites = fight and fight.elites
    local entity = event.entity
    if not elites or not entity.valid or not entity.unit_number or not elites[entity.unit_number] then
        return
    end

    elites[entity.unit_number] = nil
    local rocket = collection.rocket
    if fight.lost or collection.game_won or rocket.launch_tick then
        return
    end

    local players = #game.connected_players
    local rounds = Public.get_stateful('rounds_survived') or 0
    local elite_count = 2
    if players < 4 then
        elite_count = 1
    end
    elite_count = Math.min(8, elite_count + Math.floor(players / 5) + Math.floor(rounds / 10))
    local amount = Math.max(1, Math.ceil(rocket.goal * (elite_supply_share / elite_count)))
    for _, name in pairs(rocket.ingredients) do
        rocket.stock[name] = Math.max(rocket.stock[name], Math.min(rocket.goal - rocket.done, rocket.stock[name] + amount))
    end
    for _, player in pairs(game.connected_players) do
        if player.surface.index == entity.surface.index then
            player.create_local_flying_text({ text = { 'stateful.final_rocket_supplies', amount }, position = entity.position, surface = entity.surface, color = station_colors.held })
        end
    end
end

local function power_silo()
    local collection = Public.get_stateful('collection')
    local rocket = collection and collection.rocket
    if not rocket or not rocket.powered_until then
        return
    end
    if game.tick > rocket.powered_until or not rocket.entity or not rocket.entity.valid then
        rocket.powered_until = nil
        return
    end
    rocket.entity.energy = rocket.entity.electric_buffer_size
end

local function update_gathering()
    update_early_start()
    prepare_rocket()
end

Event.on_nth_tick(60, update_vote)
Event.on_nth_tick(1, power_silo)
Event.on_nth_tick(update_ticks, update_fight)
Event.on_nth_tick(60, update_gathering)
Event.add(defines.events.on_entity_died, on_entity_died)
Event.add(defines.events.on_player_died, on_player_died)

return Public
