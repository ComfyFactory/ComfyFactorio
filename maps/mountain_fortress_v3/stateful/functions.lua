local Public = require 'maps.mountain_fortress_v3.table'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local Gui = require 'utils.gui'
local SpamProtection = require 'utils.spam_protection'
local Stateful = require 'maps.mountain_fortress_v3.stateful.table'
local Server = require 'utils.server'
local Event = require 'utils.event'
local Global = require 'utils.global'
local Core = require 'utils.core'
local StatData = require 'utils.datastore.statistics'
local RPG = require 'modules.rpg.main'
local WD = require 'modules.wave_defense.table'
local Math = require 'utils.math.math'

local ipairs = ipairs
local table = table

local main_frame_name = Gui.uid_name()
local selection_button_name = Gui.uid_name()
local status_ticks = 5 * 3600

local round_log = {}

Global.register(
    round_log,
    function (tbl)
        round_log = tbl
    end
)

local buff_option_colors =
{
    {
        color = { r = 165, g = 42, b = 42 },
        print_color = { r = 0.0, g = 0.55, b = 0.0 }
    },
    {
        color = { r = 124, g = 252, b = 0 },
        print_color = { r = 0.75, g = 0.0, b = 0.0 }
    },
    {
        color = { r = 0, g = 0, b = 128 },
        print_color = { r = 0.0, g = 0.15, b = 0.55 }
    }
}

local function highest_count(tbl)
    if #tbl == 0 then
        return nil
    end

    local highest = 0
    for _, v in ipairs(tbl) do
        if v.count > highest then
            highest = v.count
        end
    end

    if highest == 0 then
        return nil
    end

    local winners = {}
    for _, v in ipairs(tbl) do
        if v.count == highest then
            table.insert(winners, v.index)
        end
    end

    if #winners == 0 then
        return nil
    end

    if #winners == 1 then
        return winners[1]
    end

    return winners[Math.random(#winners)]
end

local function clear_main_frame(player)
    local screen = player.gui.screen
    if screen[main_frame_name] and screen[main_frame_name].valid then
        screen[main_frame_name].destroy()
    end
end

local function buff_main_frame(player, voted_index)
    if player.gui.screen[main_frame_name] then
        clear_main_frame(player)
    end

    local buff_selection = Public.get('buff_selection')
    if not buff_selection or not next(buff_selection) then
        return
    end

    if game.tick > buff_selection.closing_timeout then
        return
    end

    local main_frame, inside_frame = Gui.add_main_frame_with_toolbar(player, 'screen', main_frame_name, nil, nil, { 'mtn_v3_round.buff_selection' })
    if not inside_frame then
        return
    end

    main_frame.force_auto_center()

    for i = 1, #buff_selection.buffs, 1 do
        local buff = buff_selection.buffs[i]
        local button_flow =
            inside_frame.add
            {
                type = 'flow',
                name = tostring(i),
                direction = 'horizontal'
            }
        button_flow.style.horizontal_align = 'center'
        button_flow.style.horizontally_stretchable = true
        local b = button_flow.add({ type = 'button', name = selection_button_name, caption = { 'mtn_v3_round.buff_votes', Stateful.localised_buff_name(buff.raw, buff.name), buff.count } })
        b.style.horizontal_align = 'center'
        b.style.vertical_align = 'center'
        b.style.font_color = buff.color
        b.style.font = 'heading-2'
        b.tooltip = { '?', { 'mtn_v3_buffs.' .. buff.raw.name .. '_tooltip' }, buff.tooltip }
        if voted_index and voted_index == i then
            b.enabled = false
            b.tooltip = { 'mtn_v3_round.buff_already_voted_tooltip', b.tooltip }
        end
    end

    if buff_selection.index and buff_selection.buffs[buff_selection.index] then
        local leader = buff_selection.buffs[buff_selection.index]
        local leader_flow =
            inside_frame.add
            {
                type = 'flow'
            }
        leader_flow.style.horizontal_align = 'center'
        leader_flow.style.horizontally_stretchable = true
        leader_flow.add(
            {
                type = 'label',
                caption = { 'mtn_v3_round.current_leader', leader.name, leader.count }
            }
        )
    end

    inside_frame.add({ type = 'line' })

    local timer_flow =
        inside_frame.add
        {
            type = 'flow'
        }
    timer_flow.style.horizontal_align = 'center'
    timer_flow.style.horizontally_stretchable = true

    local b =
        timer_flow.add(
            {
                type = 'button',
                caption = Math.floor((buff_selection.closing_timeout - game.tick) / 3600) .. ' minutes left until voting closes.'
            }
        )
    b.style.font_color = { r = 0.66, g = 0.0, b = 0.66 }
    b.style.font = 'default-semibold'
    b.style.minimal_width = 96
    b.enabled = false

    Gui.set_data(main_frame, b)

    inside_frame.add({ type = 'line' })
end

local function set_buffs_voting()
    local buff_selection = Public.get('buff_selection')
    if not buff_selection or not next(buff_selection) then
        return
    end

    local index = highest_count(buff_selection.buffs)
    if not index or not buff_selection.buffs[index] then
        return
    end

    local buff = buff_selection.buffs[index]
    if buff.count <= 0 then
        return
    end

    if buff_selection.index ~= index then
        local message = { 'mtn_v3_round.buff_changed', Stateful.localised_buff_name(buff.raw, buff.name) }
        game.print(message, { color = buff.print_color })
    end
    buff_selection.index = index
    buff_selection.name = buff.name
    buff_selection.value = buff.value
end

local function refresh_buff_frames()
    local buff_selection = Public.get('buff_selection')
    if not buff_selection or not next(buff_selection) then
        return
    end

    Core.iter_connected_players(function (player)
        if player and player.valid then
            local frame = player.gui.screen[main_frame_name]
            if frame and frame.valid then
                local voted_index = buff_selection.all_votes[player.name] and buff_selection.all_votes[player.name].index
                buff_main_frame(player, voted_index)
            end
        end
    end)
end

Gui.on_click(
    selection_button_name,
    function (event)
        local is_spamming = SpamProtection.is_spamming(event.player, nil, 'Poll buff selection frame name')
        if is_spamming then
            return
        end
        local element = event.element
        if not element or not element.valid then
            return
        end

        local player = event.player
        if not player or not player.valid then
            return
        end

        local buff_selection = Public.get('buff_selection')
        if not buff_selection or not next(buff_selection) then
            return
        end

        local i = tonumber(element.parent.name)

        if game.tick > buff_selection.closing_timeout then
            clear_main_frame(player)
            return
        end

        if buff_selection.all_votes[player.name] and buff_selection.all_votes[player.name].index == i then
            player.print({ 'mtn_v3_round.you_have_already_voted_for', Stateful.localised_buff_name(buff_selection.buffs[i].raw, buff_selection.buffs[i].name) }, { color = buff_selection.buffs[i].print_color })
            clear_main_frame(player)
            return
        end

        if buff_selection.all_votes[player.name] then
            local index = buff_selection.all_votes[player.name].index
            buff_selection.buffs[index].count = buff_selection.buffs[index].count - 1
            if buff_selection.buffs[index].count <= 0 then
                buff_selection.buffs[index].count = 0
            end
        end

        buff_selection.buffs[i].count = buff_selection.buffs[i].count + 1
        buff_selection.all_votes[player.name] = { voted = true, index = i }

        set_buffs_voting()
        refresh_buff_frames()
        clear_main_frame(player)
        local message = { 'mtn_v3_round.buff_vote', player.name, Stateful.localised_buff_name(buff_selection.buffs[i].raw, buff_selection.buffs[i].name) }
        game.print(message, { color = buff_selection.buffs[i].print_color })
    end
)

function Public.init_buff_selection(buffs)
    local buff_selection = Public.get('buff_selection')
    if not buff_selection then
        Server.output_script_data('buff_selection not found while initing buff selection - check stateful/table.lua')
        return
    end

    if not buffs or #buffs == 0 then
        Server.output_script_data('buffs not found while initing buff selection, buffs equals to zero')
        return
    end

    buff_selection.buffs = {}
    buff_selection.all_votes = {}
    buff_selection.voting_closed = false
    buff_selection.index = nil
    buff_selection.closing_timeout = game.tick + 10800 -- 3 minutes

    for i = 1, #buffs, 1 do
        local buff = buffs[i]
        if not buff or not next(buff) then
            Server.output_script_data('error while iterating buffs while initing buff selection')
            return
        end

        local option_colors = buff_option_colors[i] or buff_option_colors[((i - 1) % #buff_option_colors) + 1]

        buff_selection.buffs[i] =
        {
            name = buff.display_name or Stateful.resolve_buff_poll_name(buff),
            tooltip = buff.tooltip,
            count = 0,
            index = i,
            color = option_colors.color,
            print_color = option_colors.print_color,
            raw = buff
        }
    end
end

function Public.give_team_coins(amount, source)
    local players = game.connected_players
    for i = 1, #players do
        local player = players[i]
        if player and player.valid then
            local inserted = player.insert({ name = 'coin', count = amount })
            if inserted < amount and player.physical_surface then
                player.physical_surface.spill_item_stack({ position = player.physical_position, stack = { name = 'coin', count = amount - inserted }, enable_looted = true })
            end
            if inserted > 0 then
                StatData.get_data(player):increase('coins', inserted)
            end
            RPG.count_coins(source or 'other', amount, player)
        end
    end
end

function Public.reward_goal_completion()
    local adjusted_zones = Public.get('adjusted_zones')
    local locomotive = Public.get('locomotive')
    if not locomotive then
        return
    end
    if not locomotive.valid then
        return
    end

    local zone = Math.floor((Math.abs(Orient.progression(locomotive.position) / Public.zone_settings.zone_depth)) % adjusted_zones.size) + 1

    if Math.random(1, 2) == 1 then
        local players = game.connected_players
        for i = 1, #players do
            local rng = Math.random(2048, 8192)
            local scale_factor = 0.8 + (zone / 20)
            rng = Math.floor(rng * scale_factor)
            local player = players[i]
            if player and player.valid then
                if player.can_insert({ name = 'coin', count = rng }) then
                    player.insert({ name = 'coin', count = rng })
                    StatData.get_data(player):increase('coins', rng)
                    RPG.count_coins('objectives', rng, player)
                end
            end
        end
        return { 'mtn_v3_round.objective_coins' }, 'Coins have been granted to the whole team'
    else
        local rng = Math.random(8192, 16384)
        local scale_factor = 0.8 + (zone / 20)
        rng = Math.floor(rng * scale_factor)
        RPG.add_to_global_pool(rng, false, 'objectives')
        return { 'mtn_v3_round.objective_xp' }, 'XP has been granted to the global pool'
    end
end

Event.on_nth_tick(60, function ()
    local buff_selection = Public.get('buff_selection')
    if not buff_selection or not next(buff_selection) then
        return
    end

    if not buff_selection.voting_started then
        return
    end

    Core.iter_connected_players(function (player)
        if player and player.valid then
            if not buff_selection.voting_closed then
                local frame = player.gui.screen[main_frame_name]
                if not frame or not frame.valid then
                    local voted_index = buff_selection.all_votes[player.name] and buff_selection.all_votes[player.name].index
                    buff_main_frame(player, voted_index)
                else
                    local b = Gui.get_data(frame)
                    if b then
                        local minutes = Math.floor((buff_selection.closing_timeout - game.tick) / 3600)
                        local minutes_str = minutes .. ' minutes left until voting closes.'
                        if minutes == 0 then
                            minutes_str = 'Less than 1 minute left until voting closes!'
                        elseif minutes == 1 then
                            minutes_str = 'Voting closes in 1 minute!'
                        end
                        b.caption = minutes_str
                    end
                end
            else
                clear_main_frame(player)
            end
        end
    end)

    buff_selection.closing_timeout = buff_selection.closing_timeout - 1

    if game.tick > buff_selection.closing_timeout and not buff_selection.voting_closed then
        buff_selection.voting_closed = true
        set_buffs_voting()
        local buff = buff_selection.buffs[buff_selection.index]
        if not buff then
            Server.output_script_data('buff not found while voting closed')

            local buff_fallback = Stateful.save_settings()
            Public.set('game_reset_tick', 5400)
            Public.notify_won_to_discord(buff_fallback)
            local locomotive = Public.get('locomotive')
            if locomotive and locomotive.valid then
                locomotive.surface.spill_item_stack({ position = locomotive.position, stack = { name = 'coin', count = 512, quality = 'normal' } })
            end

            Server.output_script_data('fallback buff granted')
            return
        end

        Stateful.save_settings(buff.raw)
        Public.set('game_reset_tick', 5400)

        local str = { 'mtn_v3_round.buff_voting_closed', Stateful.localised_buff_name(buff.raw, buff.name) }
        game.print(str)
        Server.to_discord_embed(str, true)
        Public.notify_won_to_discord(buff.raw)
        local locomotive = Public.get('locomotive')
        if locomotive and locomotive.valid then
            locomotive.surface.spill_item_stack({ position = locomotive.position, stack = { name = 'coin', count = 512, quality = 'normal' } })
        end

        return
    end
end)

function Public.clear_platforms()
    for _, surface in pairs(game.surfaces) do
        if surface and surface.valid then
            if string.match(surface.name, 'platform-.*') then
                Server.output_script_data('Clearing platform surface: ' .. surface.name)
                game.delete_surface(surface.name)
            end
        end
    end
end

local function check_round()
    local task_done = Public.is_task_done()
    if not task_done then
        return
    end

    local stateful = Public.get_stateful()
    if not stateful then
        return
    end

    local breached_wall = Public.get('breached_wall')
    local zone = breached_wall or 1
    local new_round = false
    if not round_log.round then
        new_round = true
        round_log.round =
        {
            start_tick = game.tick,
            next_status = game.tick + status_ticks,
            zone = zone,
            vote = stateful.objective_vote ~= nil,
            completed = {}
        }
        for name, completed in pairs(stateful.objectives_completed or {}) do
            round_log.round.completed[name] = completed
        end
    end

    local round = round_log.round
    if round.ended then
        return
    end

    local locomotive_health = Public.get('locomotive_health')
    local locomotive_max_health = Public.get('locomotive_max_health')
    local biters = Public.get('biters')
    local wave_number = WD.get('wave_number')
    local threat = WD.get('threat')
    local health = locomotive_health or 0
    local max_health = locomotive_max_health or 0
    local percent = 0
    if max_health > 0 then
        percent = Math.floor(health / max_health * 100)
    end
    local status =
        table.concat(
            {
                ' | time=' .. Math.floor((game.tick - round.start_tick) / 3600) .. 'm',
                'wave=' .. (wave_number or 0),
                'zone=' .. zone,
                'players=' .. #game.connected_players,
                'train=' .. Math.floor(health) .. '/' .. Math.floor(max_health) .. ' (' .. percent .. '%)',
                'threat=' .. Math.floor(threat or 0),
                'biters=' .. (biters and biters.amount or 0)
            },
            ', '
        )

    local objectives = {}
    for _, objective in pairs(stateful.selected_objectives or {}) do
        objectives[#objectives + 1] = objective.name
    end
    if #objectives == 0 then
        objectives[1] = 'none'
    end

    if new_round then
        Server.output_script_data('Round started: season=' .. tostring(stateful.season) .. ', rounds_survived=' .. tostring(stateful.rounds_survived) .. ', streak=' .. tostring(stateful.current_streak) .. status)
        Server.output_script_data('Objectives: ' .. table.concat(objectives, ', '))
        if stateful.objective_vote then
            local options = {}
            for _, option in pairs(stateful.objective_vote.options or {}) do
                options[#options + 1] = option.name
            end
            if #options == 0 then
                options[1] = 'none'
            end
            Server.output_script_data('Objective vote options: ' .. table.concat(options, ', '))
        end
    end

    local game_won = Public.get('game_won')
    if game_won then
        round.ended = true
        Server.output_script_data('Round won' .. status)
        return
    end

    local game_lost = Public.get('game_lost')
    if game_lost then
        local loss_reason = Public.get('loss_reason')
        round.ended = true
        Server.output_script_data('Round lost: reason=' .. tostring(loss_reason) .. status)
        return
    end

    for name, completed in pairs(stateful.objectives_completed or {}) do
        if completed and not round.completed[name] then
            round.completed[name] = true
            if name == 'boss_time' then
                Server.output_script_data('All objectives completed' .. status)
            else
                Server.output_script_data('Objective completed: ' .. name .. status)
            end
        end
    end

    if round.vote and not stateful.objective_vote then
        round.vote = false
        Server.output_script_data('Objective vote closed, objectives: ' .. table.concat(objectives, ', ') .. status)
    end

    if zone > round.zone then
        round.zone = zone
        Server.output_script_data('Zone reached: ' .. zone .. status)
    end

    local final_battle = Public.get('final_battle')
    if final_battle and not round.final_battle then
        round.final_battle = true
        Server.output_script_data('Final battle started' .. status)
    end

    if game.tick >= round.next_status then
        round.next_status = game.tick + status_ticks
        if #game.connected_players > 0 then
            Server.output_script_data('Round status' .. status)
        end
    end
end

local function on_game_reset()
    round_log.round = nil
end

Event.on_nth_tick(60, check_round)
Event.add(ServerCommands.events.on_game_reset, on_game_reset)

Public.buff_main_frame = buff_main_frame

return Public
