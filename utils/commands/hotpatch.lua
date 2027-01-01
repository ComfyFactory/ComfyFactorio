local Commands = require 'utils.commands'
local Server = require 'utils.server'
local Task = require 'utils.task_token'
local Global = require 'utils.global'
local Math = require 'utils.math.math'
local Event = require 'utils.event'
local ServerCommands = require 'utils.server_commands'
local patch_version = require 'utils.patch_version'

local hotpatch = '[color=yellow]Hotpatch:[/color] '

local this = {}

Global.register(
    this,
    function (tbl)
        this = tbl
    end
)

local save_hot_patch_token = Task.register(
    function (event)
        if event and event.patch_id ~= this.patch_id then
            return
        end
        if not this.halt_after then
            return
        end
        this.halt_after = nil

        Server.save_hot_patch()
    end
)

local save_hot_patch_notify_token =
    Task.register(
        function (event)
            if not this.halt_after or event.patch_id ~= this.patch_id then
                event.exit = true
                return
            end

            local time_left = Math.round((this.halt_after - game.tick) / 60, 0)

            if game.tick % 500 == 0 then
                if time_left < 0 then
                    event.exit = true
                    return
                end

                game.print(hotpatch .. 'The server will be stopped in ' .. time_left .. ' seconds.')
                game.print(hotpatch .. 'To abort the hotpatch, use the command /abort-patch-save.')
                Server.output_script_data(hotpatch .. 'The server will be stopped in ' .. time_left .. ' seconds.')
            end
        end
    )

local recheck_token = Task.register(
    function (event)
        local check = this.check
        if not check or event.patch_id ~= check.patch_id then
            return
        end

        Server.check_hot_patch(patch_version)
    end
)

local check_timeout_token

local function on_hot_patch_checked(event)
    local check = this.check
    if not check then
        return
    end

    local patch_id = event.patch_id
    if patch_id and patch_id ~= check.patch_id then
        return
    end

    local player = game.get_player(check.player_name)
    local attempts = check.attempts or 0

    if event.needs_save and attempts < 6 then
        if attempts == 0 then
            game.auto_save('hotpatch')
            if player then
                player.print(hotpatch .. 'There is no recent save to compare with, saving the game first.')
            end
        end

        this.patch_id = this.patch_id + 1
        check.patch_id = this.patch_id
        check.attempts = attempts + 1
        Task.set_timeout_in_ticks(60 * 5, recheck_token, { patch_id = check.patch_id })
        Task.set_timeout_in_ticks(60 * 20, check_timeout_token, { patch_id = check.patch_id, error = 'The panel did not answer.' })
        return
    end

    this.check = nil

    local check_error = event.error
    local changed = event.changed

    if check_error then
        local message = hotpatch .. 'Could not check the files, so nothing will be patched. ' .. check_error
        Server.output_script_data(message)
        if player then
            player.print(message)
            player.print(hotpatch .. 'To patch without checking the files, use the command /patch-save 1 force.')
        end
        return
    end

    if changed == 0 then
        local message = hotpatch .. 'All files are up to date, there is nothing to patch.'
        Server.output_script_data(message)
        if player then
            player.print(message)
        end
        return
    end

    if not event.is_forced then
        game.print(hotpatch .. changed .. ' file(s) will be patched.')
        if player then
            for _, file in pairs(event.files) do
                player.print('- ' .. file)
            end
            local files_left = changed - #event.files
            if files_left > 0 then
                player.print('- and ' .. files_left .. ' more.')
            end
        end
    end

    local halt_after_timer = check.halt_after_timer
    this.halt_after = game.tick + halt_after_timer
    game.print(hotpatch .. 'Save hot-patching has been initiated by ' .. check.player_name .. '.')
    game.print(hotpatch .. 'The server will be stopped, hotpatched and resumed in ' .. Math.round(halt_after_timer / 60, 0) .. ' seconds.')
    Task.set_duration_task(500, halt_after_timer, save_hot_patch_notify_token, { patch_id = check.patch_id })
    Task.set_timeout_in_ticks(halt_after_timer, save_hot_patch_token, { patch_id = check.patch_id })
end

check_timeout_token = Task.register(on_hot_patch_checked)

Commands.new('patch-save', 'Tries to hotpatch the current save from the panel if possible.')
    :require_admin()
    :add_alias('ps')
    :add_alias('hot-patch')
    :require_backend()
    :add_parameter('halt_after', true, 'number')
    :add_parameter('force', true, 'string')
    :require_validation('Running this will stop the server and hotpatch, only run this if you really want to!')
    :callback(
        function (player, halt_after, force)
            local halt_after_timer = 60 * 60
            if halt_after then
                if halt_after == 0 then
                    halt_after_timer = 60
                elseif halt_after < 1 then
                    player.print(hotpatch .. 'Halt after time cannot be less than 1 minute.')
                    return false
                elseif halt_after > 60 then
                    player.print(hotpatch .. 'Halt after time cannot be greater than 60 minutes.')
                    return false
                else
                    halt_after_timer = 60 * 60 * halt_after
                end
            end

            if force and force ~= 'force' then
                player.print(hotpatch .. 'The second parameter can only be force.')
                return false
            end

            if not this.halt_after and not this.check then
                this.patch_id = (this.patch_id or 0) + 1
                this.check = { patch_id = this.patch_id, halt_after_timer = halt_after_timer, player_name = player.name }
                if force then
                    on_hot_patch_checked({ is_forced = true })
                    return
                end

                player.print(hotpatch .. 'Checking if there are any files to patch.')
                Server.check_hot_patch(patch_version)
                Task.set_timeout_in_ticks(60 * 15, check_timeout_token, { patch_id = this.patch_id, error = 'The panel did not answer.' })
            else
                player.print(hotpatch .. 'A hotpatch is already in progress.')
                return false
            end
        end
    )

Commands.new('abort-patch-save', 'Aborts the hotpatch if it is in progress.')
    :require_admin()
    :require_backend()
    :add_alias('aps')
    :add_alias('hot-patch-abort')
    :callback(
        function (player)
            if this.halt_after or this.check then
                this.check = nil
                game.print(hotpatch .. 'Hotpatch has been aborted by ' .. player.name .. '.')
                this.halt_after = nil
                return true
            end

            player.print(hotpatch .. 'No hotpatch is in progress.')
            return false
        end
    )

Event.add(ServerCommands.events.on_hot_patch_checked, on_hot_patch_checked)
