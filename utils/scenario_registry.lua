-- by Gerkiz for Comfy
local Commands = require 'utils.commands'
local Event = require 'utils.event'
local Global = require 'utils.global'
local Server = require 'utils.server'

local Public = {}

Public.lobby_scenario = 'Lobby'

local return_ticks = 60 * 60
local stop_timeout_ticks = 60 * 60
local current_scenario

local this = {}

Global.register(
    this,
    function (tbl)
        this = tbl
    end
)

--- Sets a scenario with a name so that it is tracked by the backend.
--- @param name string
function Public.set_scenario(name)
    current_scenario = name
    Server.on_scenario_changed(name, function () end)
end

function Public.get_joinable_instance(id)
    local instances = Server.get_instances()
    local instance = id and instances[id]
    if not instance or instance.status ~= 'running' or not instance.public_address or not instance.game_port then
        return
    end
    local own = instances[Server.get_server_id()]
    local own_version = own and own.version or script.active_mods.base
    if instance.version == own_version then
        return instance
    end
end

function Public.is_returning()
    return this.stop_at ~= nil or this.restart_at ~= nil
end

function Public.return_to_lobby(player_name)
    if Public.is_returning() then
        return true
    end
    if not Server.is_started_by_lobby() then
        return false
    end
    if player_name then
        game.print({ 'lobby.returning_early', player_name, return_ticks / 60 })
        Server.to_discord_embed(player_name .. ' ended the map early, returning to the lobby!')
    else
        game.print({ 'lobby.returning', return_ticks / 60 })
        Server.to_discord_embed('The round is over, returning to the lobby!')
    end
    if #game.connected_players == 0 then
        this.stop_at = nil
        this.restart_at = game.tick + stop_timeout_ticks
        Server.stop_scenario()
        return true
    end
    this.stop_at = game.tick + return_ticks
    this.invited = {}
    return true
end

Commands.new('return_to_lobby', 'Ends the current map and returns to the lobby, if the lobby started it.')
    :require_admin()
    :require_validation()
    :callback(
        function (player)
            if not Public.return_to_lobby(player.name) then
                player.print('This map was not started by the lobby.')
            end
        end
    )

Event.on_nth_tick(
    60,
    function ()
        if this.stop_at then
            local lobby
            for id, instance in pairs(Server.get_instances()) do
                if not lobby and instance.scenario == Public.lobby_scenario then
                    lobby = Public.get_joinable_instance(id)
                end
            end
            for _, player in pairs(game.connected_players) do
                if lobby and not this.invited[player.index] then
                    this.invited[player.index] = true
                    player.connect_to_server(
                        {
                            address = lobby.public_address .. ':' .. lobby.game_port,
                            name = lobby.name,
                            description = { 'lobby.return_description' }
                        }
                    )
                end
            end
            if game.tick >= this.stop_at then
                this.stop_at = nil
                this.restart_at = game.tick + stop_timeout_ticks
                Server.stop_scenario()
            end
        elseif this.restart_at and game.tick >= this.restart_at then
            this.restart_at = nil
            game.print({ 'lobby.return_failed' })
            Server.start_scenario(current_scenario)
        end
    end
)

Event.add(
    defines.events.on_player_left_game,
    function (event)
        if not this.stop_at then
            return
        end
        this.invited[event.player_index] = nil
        if #game.connected_players == 0 then
            this.stop_at = nil
            this.restart_at = game.tick + stop_timeout_ticks
            Server.stop_scenario()
        end
    end
)

return Public
