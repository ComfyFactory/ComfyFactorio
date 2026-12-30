local Event = require 'utils.event'
local Server = require 'utils.server'
local ScenarioRegistry = require 'utils.scenario_registry'
local Alert = require 'utils.alert'
local ScenarioTable = require 'maps.scrap_towny_ffa.table'
local Nauvis = require 'maps.scrap_towny_ffa.nauvis'
local Team = require 'maps.scrap_towny_ffa.team'
local Player = require 'maps.scrap_towny_ffa.player'
local Info = require 'maps.scrap_towny_ffa.info'
local MapLayout = require 'maps.scrap_towny_ffa.map_layout'
local Color = require 'utils.color_presets'
local table_insert = table.insert

local Public = {}

local game_duration = 36288000
local armageddon_duration = 3600
local warning_duration = 600
local mapkeeper = '[color=blue]Mapkeeper:[/color]'

local function on_rocket_launched(event)
    local this = ScenarioTable.get()
    local rocket = event.rocket
    local tick = event.tick
    local force_index = rocket.force.index
    table_insert(this.rocket_launches, { force_index = force_index, tick = tick })
end

local function get_victorious_force()
    local this = ScenarioTable.get_table()
    if this.rocket_launches then
        for _, launch in pairs(this.rocket_launches) do
            local force = game.forces[launch.force_index]
            if force.valid then
                return force.name
            end
        end
    end
    return nil
end

local function warning()
    Alert.alert_all_players(5, 'The world is ending!', Color.white, 'warning-white', 1.0)
end

local function do_soft_reset()
    local this = ScenarioTable.get_table()
    for _, player in pairs(game.players) do
        local frame = this.score_gui_frame[player.index]
        if frame and frame.valid then
            frame.destroy()
        end
    end
    this.game_reset_tick = nil
    this.game_won = false
    game.reset_time_played()
    game.reset_game_state()
    game.remove_offline_players()
    ScenarioTable.reset_table()
    local surface = game.get_surface(this.active_surface_index)
    if not surface or not surface.valid then
        return
    end
    if get_victorious_force() then
        surface.play_sound({ path = 'utility/game_won', volume_modifier = 1 })
    else
        surface.play_sound({ path = 'utility/game_lost', volume_modifier = 1 })
    end

    for _, player in pairs(game.players) do
        player.teleport({ 0, 0 }, game.surfaces['limbo'])
    end
    Nauvis.initialize()
    Team.initialize()
    if game.forces['rogue'] == nil then
        log('rogue force is missing!')
    end
    for _, player in pairs(game.players) do
        if player.gui.left['mvps'] then
            player.gui.left['mvps'].destroy()
        end
        Player.increment()
        Player.initialize(player)
        Team.set_player_color(player)
        Player.spawn(player)
        Player.load_buffs(player)
        Player.requests(player)
    end

    Alert.alert_all_players(5, 'The world has been reset!', Color.white, 'restart_required', 1.0)
    game.print('The world has been reset!', { r = 0.22, g = 0.88, b = 0.22 })

    Server.to_discord_embed('*** The world has been reset! ***')
end

ScenarioRegistry.set_scenario('Towny')

local function has_the_game_ended()
    local game_reset_tick = ScenarioTable.get('game_reset_tick')
    if game_reset_tick then
        if game_reset_tick < 0 then
            return
        end

        local this = ScenarioTable.get_table()

        this.game_reset_tick = this.game_reset_tick - 30
        if this.game_reset_tick % 1800 == 0 then
            if this.game_reset_tick > 0 then
                local cause_msg
                if this.restart then
                    cause_msg = 'restart'
                elseif this.shutdown then
                    cause_msg = 'shutdown'
                elseif this.soft_reset then
                    cause_msg = 'soft-reset'
                end

                game.print(({ 'main.reset_in', cause_msg, this.game_reset_tick / 60 }), { r = 0.22, g = 0.88, b = 0.22 })
            end

            if not this.shutdown and this.game_reset_tick == 0 and ScenarioRegistry.return_to_lobby() then
                return
            end
            if this.soft_reset and this.game_reset_tick == 0 then
                do_soft_reset()
                return
            end

            if this.restart and this.game_reset_tick == 0 then
                if not this.announced_message then
                    game.print(({ 'entity.notify_restart' }), { r = 0.22, g = 0.88, b = 0.22 })
                    local message = 'Soft-reset is disabled! Server will restart from scenario to load new changes.'
                    Server.to_discord_bold(table.concat { '*** ', message, ' ***' })
                    Server.start_scenario('Towny')
                    this.announced_message = true
                    return
                end
            end
            if this.shutdown and this.game_reset_tick == 0 then
                if not this.announced_message then
                    game.print(({ 'entity.notify_shutdown' }), { r = 0.22, g = 0.88, b = 0.22 })
                    local message = 'Soft-reset is disabled! Server will shutdown. Most likely because of updates.'
                    Server.to_discord_bold(table.concat { '*** ', message, ' ***' })
                    Server.stop_scenario()
                    this.announced_message = true
                    return
                end
            end
        end
    end
end

local function on_tick()
    local tick = game.tick
    if tick > 0 then
        if tick % 40 == 0 then
            local game_won = ScenarioTable.get('game_won')
            if game_won then
                has_the_game_ended()
                return
            end
        end

        if (tick + armageddon_duration + warning_duration) % game_duration == 0 then
            warning()
        end

        if (tick + 1) % game_duration == 0 then
            Nauvis.clear_nuke_schedule()
            Team.reset_all_forces()
        end
        if tick % game_duration == 0 then
            has_the_game_ended()
        end
    end
end

function Public.show_mvps(player)
    if player.gui.left['mvps'] then
        return
    end
    local frame = player.gui.left.add({ type = 'frame', name = 'mvps', direction = 'vertical' })
    local l = frame.add({ type = 'label', caption = 'MVPs:' })
    l.style.font = 'default-listbox'
    l.style.font_color = { r = 0.55, g = 0.55, b = 0.99 }

    local t = frame.add({ type = 'table', column_count = 2 })
    local this = ScenarioTable.get()
    if this.winner then
        local town_won = t.add({ type = 'label', caption = 'Town won >> ' })
        town_won.style.font = 'default-listbox'
        town_won.style.font_color = { r = 0.22, g = 0.77, b = 0.44 }
        local town_won_text = t.add({ type = 'label', caption = this.winner.name })
        town_won_text.style.font = 'default-bold'
        town_won_text.style.font_color = { r = 0.33, g = 0.66, b = 0.9 }

        local town_researched = t.add({ type = 'label', caption = 'Town researched >> ' })
        town_researched.style.font = 'default-listbox'
        town_researched.style.font_color = { r = 0.22, g = 0.77, b = 0.44 }
        local town_researched_text = t.add({ type = 'label', caption = this.winner.research_counter .. ' techs!' })
        town_researched_text.style.font = 'default-bold'
        town_researched_text.style.font_color = { r = 0.33, g = 0.66, b = 0.9 }

        local town_upgrades = t.add({ type = 'label', caption = 'Town upgrades >> ' })
        town_upgrades.style.font = 'default-listbox'
        town_upgrades.style.font_color = { r = 0.22, g = 0.77, b = 0.44 }
        local town_upgrades_text = t.add({ type = 'label', caption = 'Crafting speed: ' .. this.winner.upgrades.crafting_speed .. '\nMining speed: ' .. this.winner.upgrades.mining_speed })
        town_upgrades_text.style.font = 'default-bold'
        town_upgrades_text.style.font_color = { r = 0.33, g = 0.66, b = 0.9 }

        local town_health = t.add({ type = 'label', caption = 'Town health >> ' })
        town_health.style.font = 'default-listbox'
        town_health.style.font_color = { r = 0.22, g = 0.77, b = 0.44 }
        local town_health_text = t.add({ type = 'label', caption = this.winner.health .. 'hp left!' })
        town_health_text.style.font = 'default-bold'
        town_health_text.style.font_color = { r = 0.33, g = 0.66, b = 0.9 }

        local town_coins = t.add({ type = 'label', caption = 'Town coins >> ' })
        town_coins.style.font = 'default-listbox'
        town_coins.style.font_color = { r = 0.22, g = 0.77, b = 0.44 }
        local town_coins_text = t.add({ type = 'label', caption = this.winner.coin_balance .. ' coins stashed!' })
        town_coins_text.style.font = 'default-bold'
        town_coins_text.style.font_color = { r = 0.33, g = 0.66, b = 0.9 }

        if not this.game_won then
            this.game_won = true
            this.game_reset_tick = 5400
            Alert.alert_all_players(900, 'Winner winner chicken dinner!\n[color=red]' .. this.winner.name .. '[/color] has won the game!', nil, 'restart_required', 1.0)
            for _, p in pairs(game.connected_players) do
                p.play_sound { path = 'utility/game_won', volume_modifier = 0.75 }
            end
            local message =
            {
                title = 'Game over',
                description = 'Town statistics is below',
                color = 'success',
                fields =
                {
                    {
                        title = 'Town won:',
                        description = this.winner.name,
                        inline = 'false'
                    },
                    {
                        title = 'Town researched:',
                        description = this.winner.research_counter .. ' techs!',
                        inline = 'false'
                    },
                    {
                        title = 'Town upgrades:',
                        description = 'Crafting speed:' .. this.winner.upgrades.crafting_speed .. '\nMining speed:' .. this.winner.upgrades.mining_speed,
                        inline = 'false'
                    },
                    {
                        title = 'Town health:',
                        description = this.winner.health .. 'hp left!',
                        inline = 'false'
                    },
                    {
                        title = 'Town coins:',
                        description = this.winner.coin_balance .. ' coins stashed!',
                        inline = 'false'
                    }
                }

            }
            Server.to_discord_embed_parsed(message)
            this.sent_to_discord = true
        end
    end
end

commands.add_command(
    'scenario',
    'Usable only for admins - controls the scenario!',
    function (cmd)
        local p
        local player = game.player

        if not player or not player.valid then
            p = log
        else
            p = player.print
            if not player.admin then
                return
            end
        end

        local this = ScenarioTable.get_table()
        local param = cmd.parameter

        if param == 'restart' or param == 'shutdown' or param == 'reset' or param == 'restartscenario' then
            goto continue
        else
            p('[ERROR] Arguments are:\nrestart\nshutdown\nreset\nrestartscenario')
            return
        end

        ::continue::

        if not this.reset_are_you_sure then
            this.reset_are_you_sure = true
            p('[WARNING] This command will disable the soft-reset feature, run this command again if you really want to do this!')
            return
        end

        if param == 'restart' then
            if this.restart then
                this.reset_are_you_sure = nil
                this.restart = false
                this.soft_reset = true
                p('[SUCCESS] Soft-reset is enabled.')
                return
            else
                this.reset_are_you_sure = nil
                this.restart = true
                this.soft_reset = false
                if this.shutdown then
                    this.shutdown = false
                end
                p('[WARNING] Soft-reset is disabled! Server will restart from scenario to load new changes.')
                return
            end
        elseif param == 'restartscenario' then
            this.reset_are_you_sure = nil
            Server.start_scenario('Towny')
            return
        elseif param == 'shutdown' then
            if this.shutdown then
                this.reset_are_you_sure = nil
                this.shutdown = false
                this.soft_reset = true
                p('[SUCCESS] Soft-reset is enabled.')
                return
            else
                this.reset_are_you_sure = nil
                this.shutdown = true
                this.soft_reset = false
                if this.restart then
                    this.restart = false
                end
                p('[WARNING] Soft-reset is disabled! Server will shutdown. Most likely because of updates.')
                return
            end
        elseif param == 'reset' then
            this.reset_are_you_sure = nil
            if player and player.valid then
                game.print(mapkeeper .. ' ' .. player.name .. ', has reset the game!', { r = 0.98, g = 0.66, b = 0.22 })
            else
                game.print(mapkeeper .. ' server, has reset the game!', { r = 0.98, g = 0.66, b = 0.22 })
            end
            do_soft_reset()
            p('[WARNING] Game has been reset!')
            return
        end
    end
)

Event.on_nth_tick(10, on_tick)
Event.add(defines.events.on_rocket_launched, on_rocket_launched)

local function reset_map_part_1()
    ScenarioTable.reset_table()
    if ScenarioTable.mode('map_mode') == 'fixed' then
        MapLayout.init()
    end
    game.reset_time_played()
    game.reset_game_state()
    for _, player in pairs(game.players) do
        player.teleport({ 0, 0 }, game.surfaces['limbo'])
    end
end

local function reset_map_part_2()
    Nauvis.initialize()
end

local function reset_map_part_3()
    Team.initialize()
    for _, player in pairs(game.players) do
        if player.connected then
            Player.initialize(player)
            Player.spawn(player)
        else
            player.force = game.forces.neutral
        end
        Team.set_player_color(player)
        Player.load_buffs(player)
        if ScenarioTable.enabled('hud_last_winner') and ScenarioTable.enabled('persist_last_winner') then
            Info.update_last_winner_name(player)
        end
    end
    Alert.alert_all_players(10, 'The world has been reset!', Color.white, 'restart_required', 1.0)
end

local function on_auto_reset_tick()
    if not storage.game_end_sequence_start then
        return
    end
    local tick = game.tick
    if tick == storage.game_end_sequence_start then
        Alert.alert_all_players(60, 'The world is about to reset!', Color.white, 'warning-white', 1.0)
    elseif tick == storage.game_end_sequence_start + 60 * 60 then
        if ScenarioRegistry.return_to_lobby() then
            storage.game_end_sequence_start = nil
            return
        end
        game.print('The world will now reset. This can cause the game to hang for a while....', { 255, 255, 0 })
        Team.reset_all_forces()
    elseif tick == storage.game_end_sequence_start + 60 * 60 + 1 then
        reset_map_part_1()
    elseif tick == storage.game_end_sequence_start + 60 * 60 + 31 then
        reset_map_part_2()
    elseif tick == storage.game_end_sequence_start + 60 * 60 + 61 then
        reset_map_part_3()
        storage.game_end_sequence_start = nil
    end
end

if ScenarioTable.enabled('auto_reset_on_win') then
    Event.on_nth_tick(1, on_auto_reset_tick)
end

return Public
