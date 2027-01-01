-- by gerkiz for Comfy
local Event = require 'utils.event'
local Task = require 'utils.task_token'
local Gui = require 'utils.gui'
local SpamProtection = require 'utils.spam_protection'
local Session = require 'utils.datastore.session_data'
local Alert = require 'utils.alert'
local Server = require 'utils.server'
local Commands = require 'utils.commands'
local Math = require 'utils.math.math'
local WD = require 'modules.wave_defense.table'
local BiterHealthBooster = require 'modules.biter_health_booster_v2'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local RelayStation = require 'maps.mountain_fortress_v3.relay_station'
local Public = require 'maps.mountain_fortress_v3.table'
local Stateful = require 'maps.mountain_fortress_v3.stateful.table'
local format_number = require 'util'.format_number

local floor = math.floor
local minute = 3600
local update_ticks = 60
local week_seconds = 604800

local vote_button_name = Gui.uid_name()
local onslaught_button_name = Gui.uid_name()
local express_button_name = Gui.uid_name()
local clue_button_name = Gui.uid_name()

local vote_duration = _DEBUG and minute or 5 * minute
local vote_delay = 2 * minute
local flawless_first_wave = 100
local relay_radius = 12
local clue_radius = 20
local clue_spread = 12
local clue_search_radius = 24
local clue_cover_radius = 4
local clue_min_rocks = 4
local clue_step_coins = 500
local clue_final_coins = 5000
local contribution_points = _DEBUG and 10 or 100
local express_duration = (_DEBUG and 2 or 20) * minute
local express_radius = 30
local onslaught =
{
    first_wave = 50,
    vote_duration = (_DEBUG and 1 or 5) * minute,
    countdown = _DEBUG and 600 or minute,
    duration = (_DEBUG and 2 or 10) * minute,
    cooldown = (_DEBUG and 1 or 5) * minute,
    afk_time = 5 * minute,
    remaining_share = 0.1,
    bosses = 4
}

local weekly_weapons =
{
    { key = 'fire', expected = 10000000, limit = 400000000 },
    { key = 'laser', expected = 10000000, limit = 400000000 },
    { key = 'electric', expected = 5000000, limit = 200000000 },
    { key = 'explosion', expected = 10000000, limit = 50000000 },
    { key = 'land-mine', expected = 1000000, limit = 10000000 }
}

local treasure_chests =
{
    ['wooden-chest'] = true,
    ['iron-chest'] = true,
    ['steel-chest'] = true,
    ['crash-site-chest-1'] = true,
    ['crash-site-chest-2'] = true
}

local express_items =
{
    { 'iron-gear-wheel', 800 },
    { 'electronic-circuit', 600 },
    { 'transport-belt', 800 },
    { 'pipe', 600 },
    { 'stone-wall', 400 },
    { 'firearm-magazine', 400 },
    { 'inserter', 200 },
    { 'piercing-rounds-magazine', 300 },
    { 'grenade', 150 },
    { 'steel-plate', 400 },
    { 'repair-pack', 150 },
    { 'medium-electric-pole', 100 },
    { 'advanced-circuit', 200 },
    { 'engine-unit', 150 },
    { 'concrete', 800 },
    { 'rail', 400 }
}

local spawning_onslaught = false

local function get_objective(name)
    local task_done = Public.is_task_done()
    local game_lost = Public.get('game_lost')
    local game_won = Public.get('game_won')
    local pre_final_battle = Public.get('pre_final_battle')
    local final_battle = Public.get('final_battle')
    if not task_done or game_lost or game_won or pre_final_battle or final_battle then
        return
    end

    local objectives = Stateful.get_stateful('objectives')
    local objective = objectives and objectives[name]
    if objective and objective.actual < objective.expected then
        return objective
    end
end

local function register(definition)
    local name = definition.name
    definition.token =
        Task.register(
            function (player)
                local objectives = Stateful.get_stateful('objectives')
                local objective = objectives[name]
                local completed = objective.actual >= objective.expected
                local caption = definition.caption and definition.caption(objective) or { 'stateful.' .. name }
                local actual = Math.min(objective.actual, objective.expected)
                local progress = { completed and 'stateful.done' or 'stateful.not_done', format_number(actual, true), format_number(objective.expected, true) }
                local tooltip = { 'stateful.' .. name .. '_tooltip' }
                local status_tooltip = { completed and 'stateful.tooltip_completed' or 'stateful.tooltip_not_completed' }
                if not completed and definition.status then
                    local status, status_info = definition.status(objective, player)
                    progress = status and { '', status, ' ', progress } or progress
                    status_tooltip = status_info or status_tooltip
                end
                return completed, caption, progress, tooltip, status_tooltip
            end
        )
    Stateful.register_objective(definition)
end

register {
    name = 'boss_hunt',
    category = 'combat',
    discord = 'Kill bosses',
    create = function ()
        return { actual = 0, expected = Stateful.scale_objective(25, 100, 1.02) }
    end
}

register {
    name = 'flawless_waves',
    category = 'combat',
    discord = 'Waves in a row without train damage',
    create = function ()
        return { actual = 0, expected = Stateful.scale_objective(10, 30, 1.02) }
    end
}

register {
    name = 'clear_nests',
    category = 'combat',
    discord = 'Destroy nests',
    create = function ()
        return { actual = 0, expected = Stateful.scale_objective(150, 600, 1.02) }
    end
}

register {
    name = 'onslaught',
    category = 'combat',
    discord = 'Repel the onslaught',
    create = function ()
        return { actual = 0, expected = 1, groups = Stateful.scale_objective(6, 20, 1.02) }
    end,
    status = function (objective)
        local vote = objective.vote
        if vote then
            local count = 0
            local voters = 0
            for _, voter in pairs(game.connected_players) do
                if vote.votes[voter.index] then
                    count = count + 1
                    voters = voters + 1
                elseif voter.afk_time < onslaught.afk_time then
                    voters = voters + 1
                end
            end
            local needed = floor(voters / 2) + 1
            return { 'stateful.onslaught_voting', count, needed, Math.max(0, Math.ceil((vote.closes_tick - game.tick) / minute)) }
        end
        local active = objective.onslaught
        if not active then
            return
        end
        if active.phase == 'fighting' then
            return { 'stateful.onslaught_fighting', active.killed, active.total, Math.max(0, Math.ceil((active.deadline - game.tick) / minute)) }
        end
        return { 'stateful.onslaught_incoming' }
    end,
    button = { name = onslaught_button_name, caption = { 'stateful.onslaught_start' }, tooltip = { 'stateful.onslaught_start_tooltip' } }
}

register {
    name = 'weekly_weapon',
    category = 'combat',
    discord = 'Deal damage with the weapon of the week',
    create = function ()
        local time = Server.get_current_time()
        local index = time and floor(time / week_seconds) % #weekly_weapons + 1 or Math.random(1, #weekly_weapons)
        local weapon = weekly_weapons[index]
        return { actual = 0, expected = Stateful.scale_objective(weapon.expected, weapon.limit, 1.03), weapon = weapon.key }
    end,
    caption = function (objective)
        return { 'stateful.weekly_weapon', { 'stateful.weapon_' .. objective.weapon } }
    end
}

register {
    name = 'relay_stations',
    category = 'team',
    discord = 'Activate relay stations',
    available = RelayStation.is_available,
    create = function ()
        return { actual = 0, expected = Stateful.scale_objective(3, 6, 1.01), activated = {}, hinted = {} }
    end
}

register {
    name = 'treasure_hunt',
    category = 'team',
    discord = 'Open chests in the mountains',
    create = function ()
        return { actual = 0, expected = Stateful.scale_objective(40, 160, 1.02), opened = {} }
    end
}

register {
    name = 'clue_hunt',
    category = 'team',
    discord = 'Follow the clues',
    create = function ()
        return { actual = 0, expected = Stateful.scale_objective(5, 10, 1.02) }
    end,
    status = function (objective)
        local clue = objective.clue
        if clue then
            return nil, { 'stateful.clue_hunt_status', floor(clue.hint.x) .. ', ' .. floor(clue.hint.y) }
        end
    end,
    button = { name = clue_button_name, caption = { 'stateful.clue_hunt_show' }, tooltip = { 'stateful.clue_hunt_show_tooltip' } }
}

register {
    name = 'all_contribute',
    category = 'team',
    discord = 'Everyone contributes',
    create = function ()
        return { actual = 0, expected = 10, players = 10, needed = contribution_points, points = {}, contributors = {} }
    end,
    status = function (objective, player)
        local index = player and player.index
        if index then
            local points = Math.min(objective.needed, objective.points[index] or 0)
            return nil, { 'stateful.all_contribute_status', points, objective.needed }
        end
    end
}

register {
    name = 'feed_chest',
    category = 'team',
    discord = 'Feed the hungry chest',
    create = function ()
        return { actual = 0, expected = Stateful.scale_objective(5, 15, 1.02) }
    end
}

register {
    name = 'express_delivery',
    category = 'team',
    discord = 'Express delivery',
    create = function ()
        return { actual = 0, expected = Stateful.scale_objective(1, 3, 1.03), load = Stateful.scale_objective(100, 300, 1.02) }
    end,
    status = function (objective)
        local order = objective.order
        if order then
            return { 'stateful.express_delivery_status', '[item=' .. order.name .. ']', order.delivered, order.amount, Math.max(0, Math.ceil((order.deadline - game.tick) / minute)) }
        end
    end,
    button = { name = express_button_name, caption = { 'stateful.express_delivery_deliver' }, tooltip = { 'stateful.express_delivery_deliver_tooltip' } }
}

register {
    name = 'fishing_party',
    category = 'team',
    discord = 'Catch fish',
    create = function ()
        return { actual = 0, expected = Stateful.scale_objective(500, 2000, 1.02) }
    end
}

local function update_relay_stations(objective)
    for id, site in pairs(RelayStation.get_sites()) do
        if not objective.activated[id] and objective.actual < objective.expected then
            local respawned = RelayStation.respawn(site)
            if respawned then
                objective.hinted[id] = nil
            end
        end

        local entity = site.entity
        if site.phase == 'placed' and entity and entity.valid and not objective.activated[id] and objective.actual < objective.expected then
            local position = entity.position
            if not objective.hinted[id] then
                objective.hinted[id] = true
                Alert.alert_all_players_location({ position = position }, { 'stateful.relay_stations_signal', floor(position.x) .. ', ' .. floor(position.y) }, nil, 30, 'global')
            end

            for _, player in pairs(game.connected_players) do
                local character = player.character
                if character and character.valid and character.surface.index == entity.surface.index then
                    local distance = (character.position.x - position.x) ^ 2 + (character.position.y - position.y) ^ 2
                    if distance <= relay_radius * relay_radius then
                        objective.activated[id] = true
                        objective.actual = objective.actual + 1
                        Alert.alert_all_players(20, { 'stateful.relay_stations_activated', player.name, objective.actual, objective.expected }, nil, nil, nil, 'global')
                        break
                    end
                end
            end
        end
    end
end

local function update_clue_hunt(objective)
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    local clue = objective.clue
    if clue and clue.surface.valid then
        local removed_rock
        for _, rock in ipairs(clue.rocks) do
            if not rock.entity.valid then
                removed_rock = rock
                break
            end
        end
        if not removed_rock then
            return
        end

        local position = removed_rock.position
        local finder
        for _, player in pairs(game.connected_players) do
            local character = player.character
            if character and character.valid and character.surface.index == clue.surface.index then
                local distance = (character.position.x - position.x) ^ 2 + (character.position.y - position.y) ^ 2
                if distance <= clue_radius * clue_radius then
                    finder = player
                    break
                end
            end
        end

        if finder and clue.surface.get_tile(position.x, position.y).name ~= 'out-of-map' then
            local chest_position = clue.surface.find_non_colliding_position('crash-site-chest-1', position, 8, 0.5)
            local chest = chest_position and clue.surface.create_entity({ name = 'crash-site-chest-1', position = chest_position, force = 'neutral', create_build_effect_smoke = false })
            if chest and chest.valid then
                chest.minable_flag = false
                chest.insert({ name = 'coin', count = clue_step_coins })
                objective.clue = nil
                objective.actual = objective.actual + 1
                Alert.alert_all_players(20, { 'stateful.clue_hunt_found', finder.name, objective.actual, objective.expected }, nil, nil, nil, 'global')
                if objective.actual >= objective.expected then
                    Public.give_team_coins(clue_final_coins, 'objectives')
                    Alert.alert_all_players(20, { 'stateful.clue_hunt_reward', clue_final_coins }, nil, nil, nil, 'global')
                end
                return
            end
        end
    end

    objective.clue = nil

    local surface = locomotive.surface
    local breached_wall = Public.get('breached_wall') or 1
    local depth = -Orient.sign() * Orient.progression(locomotive.position)
    local furthest = breached_wall * Public.zone_settings.zone_depth - 48
    local first = Math.min(depth + 32, furthest - 32)
    local last = Math.min(depth + 256, furthest)
    local half_width = floor(Orient.zone_width() / 2) - 48

    for _ = 1, 10 do
        local side = 1
        if Math.random(1, 2) == 1 then
            side = -1
        end
        local lateral = side * Math.random(32, half_width)
        local target = Orient.world(lateral, -Orient.sign() * Math.random(floor(first), floor(last)))
        if surface.is_chunk_generated({ x = floor(target.x / 32), y = floor(target.y / 32) }) then
            local nearby = {}
            for _, entity in pairs(surface.find_entities_filtered({ type = 'simple-entity', position = target, radius = clue_search_radius })) do
                if entity.minable then
                    nearby[#nearby + 1] = entity
                end
            end

            if #nearby >= clue_min_rocks then
                local center = nearby[Math.random(1, #nearby)].position
                local rocks = {}
                for _, entity in pairs(surface.find_entities_filtered({ type = 'simple-entity', position = center, radius = clue_cover_radius })) do
                    if entity.minable then
                        rocks[#rocks + 1] = { entity = entity, position = entity.position }
                    end
                end

                if #rocks >= clue_min_rocks then
                    local hint = { x = center.x + Math.random(-clue_spread, clue_spread), y = center.y + Math.random(-clue_spread, clue_spread) }
                    objective.clue = { rocks = rocks, surface = surface, hint = hint }
                    Alert.alert_all_players_location({ position = hint }, { 'stateful.clue_hunt_next', objective.actual + 1, objective.expected, floor(hint.x) .. ', ' .. floor(hint.y) }, nil, 30, 'global')
                    return
                end
            end
        end
    end
end

local function update_express_delivery(objective)
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    local order = objective.order
    if order then
        if game.tick < order.deadline then
            return
        end
        Alert.alert_all_players(20, { 'stateful.express_delivery_missed' }, nil, nil, nil, 'global')
        objective.order = nil
    end

    local choices = {}
    local recipes = game.forces.player.recipes
    for _, item in ipairs(express_items) do
        local recipe = recipes[item[1]]
        if recipe and recipe.enabled and item[1] ~= objective.last_item then
            choices[#choices + 1] = item
        end
    end
    if #choices == 0 then
        return
    end

    local item = choices[Math.random(1, #choices)]
    objective.last_item = item[1]
    objective.order =
    {
        name = item[1],
        amount = Math.ceil(item[2] * objective.load / 100),
        delivered = 0,
        deadline = game.tick + express_duration
    }
    Alert.alert_all_players(30, { 'stateful.express_delivery_order', objective.order.amount, '[item=' .. item[1] .. ']', express_duration / minute }, nil, nil, nil, 'global')
end

local function update_onslaught(objective)
    local vote = objective.vote
    if vote then
        local count = 0
        local voters = 0
        for _, player in pairs(game.connected_players) do
            if vote.votes[player.index] then
                count = count + 1
                voters = voters + 1
            elseif player.afk_time < onslaught.afk_time then
                voters = voters + 1
            end
        end

        local needed = floor(voters / 2) + 1
        if count >= needed then
            objective.vote = nil
            objective.onslaught = { phase = 'countdown', start_tick = game.tick + onslaught.countdown, groups_left = objective.groups, units = {}, total = 0, killed = 0 }
            Alert.alert_all_players(30, { 'stateful.onslaught_started', onslaught.countdown / 60 }, nil, nil, nil, 'global')
        elseif game.tick >= vote.closes_tick then
            objective.vote = nil
            objective.retry_tick = game.tick + onslaught.cooldown
            Alert.alert_all_players(20, { 'stateful.onslaught_vote_failed', onslaught.cooldown / minute }, nil, nil, nil, 'global')
        elseif vote.remind_tick and game.tick >= vote.remind_tick then
            vote.remind_tick = game.tick + minute
            local ticks_left = vote.closes_tick - game.tick
            local duration = Math.min(60, Math.ceil(ticks_left / 60))
            local message = { 'stateful.onslaught_vote_open', vote.opened_by, count, needed, Math.ceil(ticks_left / minute) }
            for _, player in pairs(game.connected_players) do
                if not vote.votes[player.index] then
                    Alert.alert_player_template(
                        player,
                        duration,
                        function (container)
                            local flow = container.add({ type = 'flow', direction = 'vertical' })
                            local label = flow.add({ type = 'label', name = Alert.close_alert_name, caption = message })
                            label.style.single_line = false
                            local button = flow.add({ type = 'button', name = onslaught_button_name, caption = { 'stateful.onslaught_start' }, tags = { from_alert = true } })
                            button.style.horizontally_stretchable = true
                        end,
                        nil,
                        nil,
                        'global'
                    )
                end
            end
        end
    end

    local active = objective.onslaught
    if not active then
        return
    end

    if active.phase == 'countdown' then
        if game.tick >= active.start_tick then
            active.phase = 'spawning'
        end
        return
    end

    if active.phase == 'spawning' then
        active.groups_left = active.groups_left - 1
        spawning_onslaught = true
        if active.groups_left == 0 then
            Event.raise(ServerCommands.events.on_spawn_unit_group, { bypass = true, random_bosses = true, scale = onslaught.bosses })
        else
            Event.raise(ServerCommands.events.on_spawn_unit_group, { bypass = true })
        end
        spawning_onslaught = false

        if active.groups_left > 0 then
            return
        end
        if active.total == 0 then
            objective.onslaught = nil
            Alert.alert_all_players(20, { 'stateful.onslaught_cancelled' }, nil, nil, nil, 'global')
            Server.output_script_data('The onslaught was cancelled, no enemies were spawned.')
            return
        end
        active.phase = 'fighting'
        active.deadline = game.tick + onslaught.duration
        Alert.alert_all_players(30, { 'stateful.onslaught_attack', active.total, onslaught.duration / minute }, nil, nil, nil, 'global')
        Server.to_discord_embed('The onslaught has started! ' .. active.total .. ' enemies must be defeated within ' .. onslaught.duration / minute .. ' minutes!')
        return
    end

    local alive = 0
    for unit_number, unit in pairs(active.units) do
        if unit.valid then
            alive = alive + 1
        else
            active.units[unit_number] = nil
        end
    end
    active.killed = active.total - alive

    if alive <= floor(active.total * onslaught.remaining_share) then
        objective.actual = 1
        objective.onslaught = nil
    elseif game.tick >= active.deadline then
        objective.onslaught = nil
        objective.retry_tick = game.tick + onslaught.cooldown
        Alert.alert_all_players(30, { 'stateful.onslaught_failed', onslaught.cooldown / minute }, nil, nil, nil, 'global')
        Server.to_discord_embed('The onslaught was not repelled in time! The team can try again in ' .. onslaught.cooldown / minute .. ' minutes.')
    end
end

local function on_entity_created(event)
    if not spawning_onslaught then
        return
    end

    local entity = event.entity
    local objective = get_objective('onslaught')
    local active = objective and objective.onslaught
    if active and entity and entity.valid and entity.unit_number then
        active.units[entity.unit_number] = entity
        active.total = active.total + 1
    end
end

local function update_vote()
    local vote = Stateful.get_stateful('objective_vote')
    if not vote then
        return
    end

    if not vote.closes_tick then
        if #game.connected_players == 0 then
            return
        end
        vote.opens_tick = vote.opens_tick or game.tick + vote_delay
        if game.tick < vote.opens_tick then
            return
        end
        vote.closes_tick = game.tick + vote_duration
        Alert.alert_all_players(30, { 'stateful.objective_vote_open', vote_duration / minute }, nil, nil, nil, 'global')
        Stateful.refresh_frames()
        return
    end

    if game.tick < vote.closes_tick then
        if not next(vote.votes) then
            return
        end
        for _, player in pairs(game.connected_players) do
            if not vote.votes[player.index] then
                return
            end
        end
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
    local winner = Stateful.close_objective_vote(index)
    Alert.alert_all_players(30, { 'stateful.objective_vote_result', { 'mtn_v3_round.objective_' .. winner.name } }, nil, nil, nil, 'global')
    Server.to_discord_embed('Vote result: the last objective is **' .. winner.discord .. '**!')
    Stateful.refresh_frames()
end

function Public.objective_vote_frame(frame, data)
    local vote = Stateful.get_stateful('objective_vote')
    if not vote or not vote.closes_tick then
        return
    end

    local counts = { 0, 0 }
    for _, option in pairs(vote.votes) do
        counts[option] = counts[option] + 1
    end
    local minutes_left = Math.max(0, Math.ceil((vote.closes_tick - game.tick) / minute))

    frame.add({ type = 'line' })
    data.vote_label = frame.add({ type = 'label', caption = { 'stateful.objective_vote', minutes_left }, tooltip = { 'stateful.objective_vote_tooltip' } })
    data.vote_buttons = {}
    for index = 1, #vote.options do
        local flow = frame.add({ type = 'flow', name = 'objective_vote_' .. index })
        local button = flow.add({ type = 'button', name = vote_button_name, caption = { 'stateful.objective_vote_option', { 'mtn_v3_round.objective_' .. vote.options[index].name }, counts[index] }, tooltip = { 'stateful.' .. vote.options[index].name .. '_tooltip' }, tags = { option = index } })
        button.style.horizontally_stretchable = true
        data.vote_buttons[index] = button
    end
end

function Public.update_objective_vote_frame(data)
    local vote = Stateful.get_stateful('objective_vote')
    if not vote or not vote.closes_tick or not data.vote_buttons then
        return
    end

    local counts = { 0, 0 }
    for _, option in pairs(vote.votes) do
        counts[option] = counts[option] + 1
    end
    local minutes_left = Math.max(0, Math.ceil((vote.closes_tick - game.tick) / minute))
    if data.vote_label.valid then
        data.vote_label.caption = { 'stateful.objective_vote', minutes_left }
    end
    for index, button in pairs(data.vote_buttons) do
        if button.valid then
            button.caption = { 'stateful.objective_vote_option', { 'mtn_v3_round.objective_' .. vote.options[index].name }, counts[index] }
        end
    end
end

function Public.record_train_damage()
    local objective = get_objective('flawless_waves')
    if objective then
        objective.actual = 0
    end
end

Gui.on_click(
    vote_button_name,
    function (event)
        local player = event.player
        if SpamProtection.is_spamming(player, nil, 'Mtn v3 objective vote') then
            return
        end

        local vote = Stateful.get_stateful('objective_vote')
        local index = event.element.tags.option
        if not vote or not vote.closes_tick or not vote.options[index] then
            return
        end

        vote.votes[player.index] = index
        player.print({ 'stateful.objective_vote_cast', { 'mtn_v3_round.objective_' .. vote.options[index].name } })
    end
)

Gui.on_click(
    onslaught_button_name,
    function (event)
        local player = event.player
        if SpamProtection.is_spamming(player, nil, 'Mtn v3 onslaught vote') then
            return
        end

        local from_alert = event.element.tags.from_alert
        if from_alert then
            Alert.close_alert(event.element)
        end

        local selected_objectives = Stateful.get_stateful('selected_objectives') or {}
        local objective
        for _, selected in pairs(selected_objectives) do
            if selected.name == 'onslaught' then
                objective = get_objective('onslaught')
                break
            end
        end
        if not objective then
            return
        end

        local vote = objective.vote
        local already_open = vote ~= nil
        if from_alert and not already_open then
            return
        end
        if already_open then
            if vote.votes[player.index] and not from_alert then
                vote.votes[player.index] = nil
            else
                vote.votes[player.index] = true
            end
        else
            local trusted = Session.get_trusted_player(player)
            if not trusted then
                player.print({ 'stateful.onslaught_trusted' })
                return
            end
            local wave_number = WD.get('wave_number')
            if wave_number < onslaught.first_wave then
                player.print({ 'stateful.onslaught_too_early', onslaught.first_wave })
                return
            end
            if objective.onslaught then
                player.print({ 'stateful.onslaught_running' })
                return
            end
            if objective.retry_tick and game.tick < objective.retry_tick then
                player.print({ 'stateful.onslaught_cooldown', Math.max(0, Math.ceil((objective.retry_tick - game.tick) / minute)) })
                return
            end
            vote = { votes = { [player.index] = true }, closes_tick = game.tick + onslaught.vote_duration, remind_tick = game.tick, opened_by = player.name }
            objective.vote = vote
        end

        local count = 0
        local voters = 0
        for _, voter in pairs(game.connected_players) do
            if vote.votes[voter.index] then
                count = count + 1
                voters = voters + 1
            elseif voter.afk_time < onslaught.afk_time then
                voters = voters + 1
            end
        end
        local needed = floor(voters / 2) + 1
        if count >= needed then
            objective.vote = nil
            objective.onslaught = { phase = 'countdown', start_tick = game.tick + onslaught.countdown, groups_left = objective.groups, units = {}, total = 0, killed = 0 }
            Alert.alert_all_players(30, { 'stateful.onslaught_started', onslaught.countdown / 60 }, nil, nil, nil, 'global')
        elseif vote.votes[player.index] then
            player.print({ 'stateful.onslaught_vote_cast', count, needed })
        else
            player.print({ 'stateful.onslaught_vote_withdrawn', count, needed })
        end
    end
)

Gui.on_click(
    clue_button_name,
    function (event)
        local player = event.player
        if SpamProtection.is_spamming(player, nil, 'Mtn v3 show clue') then
            return
        end

        local selected_objectives = Stateful.get_stateful('selected_objectives') or {}
        local objective
        for _, selected in pairs(selected_objectives) do
            if selected.name == 'clue_hunt' then
                objective = get_objective('clue_hunt')
                break
            end
        end

        local clue = objective and objective.clue
        if not clue or not clue.surface.valid then
            player.print({ 'stateful.clue_hunt_none' })
            return
        end

        local surface = clue.surface
        player.print({ 'stateful.clue_hunt_status', '[gps=' .. floor(clue.hint.x) .. ',' .. floor(clue.hint.y) .. ',' .. surface.name .. ']' })
        if player.character or player.controller_type == defines.controllers.remote then
            player.set_controller({ type = defines.controllers.remote, position = clue.hint, surface = surface, zoom = 0.5 })
        end
    end
)

Gui.on_click(
    express_button_name,
    function (event)
        local player = event.player
        if SpamProtection.is_spamming(player, nil, 'Mtn v3 deliver express') then
            return
        end

        local selected_objectives = Stateful.get_stateful('selected_objectives') or {}
        local objective
        for _, selected in pairs(selected_objectives) do
            if selected.name == 'express_delivery' then
                objective = get_objective('express_delivery')
                break
            end
        end

        local order = objective and objective.order
        if not order then
            player.print({ 'stateful.express_delivery_none' })
            return
        end

        local at_train = false
        local locomotive = Public.get('locomotive')
        local character = player.character
        if locomotive and locomotive.valid and character and character.valid then
            local position = character.position
            if character.surface.index == locomotive.surface.index and not Orient.is_interior(position) then
                local distance = (position.x - locomotive.position.x) ^ 2 + (position.y - locomotive.position.y) ^ 2
                at_train = distance <= express_radius * express_radius
            else
                local interior = Public.get('icw_locomotive')
                if interior and interior.surface and interior.surface.valid then
                    at_train = interior.surface.index == character.surface.index
                end
            end
        end
        if not at_train then
            player.print({ 'stateful.express_delivery_too_far', express_radius })
            return
        end

        local removed = player.remove_item({ name = order.name, count = order.amount - order.delivered })
        if removed == 0 then
            player.print({ 'stateful.express_delivery_missing', '[item=' .. order.name .. ']' })
            return
        end

        order.delivered = order.delivered + removed
        Alert.alert_all_players(10, { 'stateful.express_delivery_progress', player.name, removed, '[item=' .. order.name .. ']', order.delivered, order.amount }, nil, nil, nil, 'global')
        if order.delivered >= order.amount then
            objective.actual = objective.actual + 1
            objective.order = nil
        end
    end
)

local function on_entity_died(event)
    local entity = event.entity
    if not entity or not entity.valid or entity.force.name == 'player' then
        return
    end

    if entity.type == 'unit-spawner' then
        local nests = get_objective('clear_nests')
        if nests then
            nests.actual = nests.actual + 1
        end
    end

    local bosses = entity.unit_number and get_objective('boss_hunt')
    if bosses and BiterHealthBooster.is_boss_unit(entity.unit_number) then
        bosses.actual = bosses.actual + 1
    end
end

local function on_wave_created(event)
    local objective = get_objective('flawless_waves')
    if objective and event.wave_number > flawless_first_wave then
        objective.actual = objective.actual + 1
    end
end

local function on_chest_opened(event)
    local entity = event.entity
    if not entity or not entity.valid or not treasure_chests[entity.name] or entity.force.name ~= 'neutral' or entity.minable_flag then
        return
    end

    local objective = get_objective('treasure_hunt')
    if objective and not objective.opened[entity.unit_number] then
        objective.opened[entity.unit_number] = true
        objective.actual = objective.actual + 1
    end
end

local function on_player_worked(event)
    local player_index = event.player_index
    local objective = get_objective('all_contribute')
    if objective and player_index then
        objective.points[player_index] = (objective.points[player_index] or 0) + 1
    end
end

local function on_player_mined_entity(event)
    on_player_worked(event)

    local entity = event.entity
    if entity and entity.valid and entity.type == 'fish' then
        local objective = get_objective('fishing_party')
        if objective then
            objective.actual = objective.actual + event.buffer.get_item_count('raw-fish')
        end
    end
end

Event.on_nth_tick(
    update_ticks,
    function ()
        local task_done = Public.is_task_done()
        local game_lost = Public.get('game_lost')
        local game_won = Public.get('game_won')
        local pre_final_battle = Public.get('pre_final_battle')
        local final_battle = Public.get('final_battle')
        if not task_done or game_lost or game_won or pre_final_battle or final_battle then
            return
        end

        update_vote()

        local losses = Stateful.get_stateful('objective_losses')
        local relief_told = Stateful.get_stateful('objective_relief_told')
        if losses and not relief_told then
            Stateful.set_stateful('objective_relief_told', true)
            local most = 0
            for _, count in pairs(losses) do
                most = Math.max(most, count)
            end
            if most > 0 then
                Alert.alert_all_players(30, { 'stateful.objectives_relaxed', most * 10 }, nil, nil, nil, 'global')
            end
        end

        local weekly_weapon = get_objective('weekly_weapon')
        if weekly_weapon then
            weekly_weapon.actual = BiterHealthBooster.get_damage_dealt(weekly_weapon.weapon)
        end

        local feed_chest = get_objective('feed_chest')
        if feed_chest then
            local chests_completed = Public.get('mystical_chest_completed')
            feed_chest.actual = chests_completed or 0
        end

        local is_selected = {}
        local selected_objectives = Stateful.get_stateful('selected_objectives') or {}
        for _, selected in pairs(selected_objectives) do
            is_selected[selected.name] = true
        end

        local relay_stations = is_selected.relay_stations and get_objective('relay_stations')
        if relay_stations then
            update_relay_stations(relay_stations)
        end

        local contribute = is_selected.all_contribute and get_objective('all_contribute')
        if contribute then
            contribute.expected = Math.max(1, Math.min(contribute.players, Math.ceil(#game.connected_players * 0.75)))
            contribute.needed = Math.ceil(contribution_points * contribute.players / contribute.expected)
            for index, points in pairs(contribute.points) do
                if points >= contribute.needed and not contribute.contributors[index] then
                    contribute.contributors[index] = true
                    contribute.actual = contribute.actual + 1
                    local player = game.get_player(index)
                    if player then
                        Alert.alert_all_players(10, { 'stateful.all_contribute_done', player.name }, nil, nil, nil, 'global')
                    end
                end
            end
        end

        local clue_hunt = is_selected.clue_hunt and get_objective('clue_hunt')
        if clue_hunt then
            update_clue_hunt(clue_hunt)
        end

        local express_delivery = is_selected.express_delivery and get_objective('express_delivery')
        if express_delivery then
            update_express_delivery(express_delivery)
        end

        local repel_onslaught = get_objective('onslaught')
        if repel_onslaught then
            update_onslaught(repel_onslaught)
        end
    end
)

Event.add(defines.events.on_entity_died, on_entity_died)
Event.add(defines.events.on_gui_opened, on_chest_opened)
Event.add(defines.events.on_player_fast_transferred, on_chest_opened)
Event.add(defines.events.on_player_mined_entity, on_player_mined_entity)
Event.add(defines.events.on_built_entity, on_player_worked)
Event.add(defines.events.on_player_crafted_item, on_player_worked)
Event.add(ServerCommands.events.on_wave_created, on_wave_created)
Event.add(ServerCommands.events.on_entity_created, on_entity_created)

if _DEBUG then
    local vote_names = { 'minerals_farmed', 'locomotive_market_coins_spent' }
    local debug_targets =
    {
        boss_hunt = 1,
        flawless_waves = 3,
        clear_nests = 1,
        onslaught = 1,
        weekly_weapon = 1000,
        relay_stations = 1,
        treasure_hunt = 1,
        clue_hunt = 2,
        all_contribute = 1,
        feed_chest = 1,
        express_delivery = 1,
        fishing_party = 5
    }

    Commands.new('mtn_test_objective', { 'mtn_v3_commands.test_objective_help' })
        :require_admin()
        :add_parameter('name', true, 'string')
        :callback(
            function (player, name)
                if name ~= 'all' and name ~= 'vote' and not debug_targets[name or ''] then
                    local names = {}
                    for target in pairs(debug_targets) do
                        names[#names + 1] = target
                    end
                    table.sort(names)
                    player.print({ 'mtn_v3_commands.test_objective_list', table.concat(names, ', ') })
                    return false
                end

                local task_done = Public.is_task_done()
                local game_lost = Public.get('game_lost')
                local game_won = Public.get('game_won')
                local pre_final_battle = Public.get('pre_final_battle')
                local final_battle = Public.get('final_battle')
                local completed = Stateful.get_stateful('objectives_completed')
                if not task_done or game_lost or game_won or pre_final_battle or final_battle or completed.boss_time then
                    player.print({ 'mtn_v3_commands.test_objective_not_running' })
                    return false
                end

                Stateful.set_stateful('tasks_required_to_win', 100)
                local time_spent = Stateful.get_stateful('objectives_time_spent')
                if name == 'vote' then
                    local selected = Stateful.get_stateful('selected_objectives')
                    local positions, options = {}, {}
                    for option_index, vote_name in ipairs(vote_names) do
                        for index, objective in ipairs(selected) do
                            if objective.name == vote_name then
                                positions[#positions + 1] = index
                                options[option_index] = objective
                            end
                        end
                    end
                    local open_vote = Stateful.get_stateful('objective_vote')
                    if open_vote or #positions ~= #vote_names then
                        player.print({ 'mtn_v3_commands.test_objective_vote_used' })
                        return false
                    end

                    table.sort(positions)
                    for index = #positions, 1, -1 do
                        table.remove(selected, positions[index])
                    end
                    for _, vote_name in ipairs(vote_names) do
                        if completed[vote_name] then
                            completed[vote_name] = nil
                            time_spent[vote_name] = nil
                            local completed_count = Stateful.get_stateful('objectives_completed_count')
                            Stateful.set_stateful('objectives_completed_count', Math.max(0, completed_count - 1))
                        end
                    end
                    Stateful.set_stateful('objective_vote', { options = options, votes = {}, opens_tick = game.tick })
                    Stateful.refresh_frames()
                    return true
                end

                local targets = { [name] = true }
                if name == 'all' then
                    targets = debug_targets
                end
                for target in pairs(targets) do
                    local definition = Stateful.get_objective_definition(target)
                    local objectives = Stateful.get_stateful('objectives')
                    local current = objectives[target]
                    if definition and current then
                        local objective = definition.create()
                        objective.expected = debug_targets[target]
                        if target == 'weekly_weapon' then
                            objective.weapon = current.weapon
                            objective.expected = objective.expected + BiterHealthBooster.get_damage_dealt(current.weapon)
                        elseif target == 'feed_chest' then
                            local chests_completed = Public.get('mystical_chest_completed')
                            objective.expected = objective.expected + (chests_completed or 0)
                        elseif target == 'onslaught' then
                            objective.groups = 1
                        elseif target == 'clue_hunt' then
                            objective.clue = current.clue
                        elseif target == 'all_contribute' then
                            objective.players = Math.max(1, Math.ceil(#game.connected_players * 0.75))
                        elseif target == 'express_delivery' then
                            objective.load = 1
                        end
                        objectives[target] = objective
                        if completed[target] then
                            completed[target] = nil
                            time_spent[target] = nil
                            local completed_count = Stateful.get_stateful('objectives_completed_count')
                            Stateful.set_stateful('objectives_completed_count', Math.max(0, completed_count - 1))
                        end
                        player.print({ 'mtn_v3_commands.test_objective_ready', target })
                    else
                        player.print({ 'mtn_v3_commands.test_objective_missing', target })
                    end
                end
                Stateful.refresh_frames()
                return true
            end
        )
end

return Public
