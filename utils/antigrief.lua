--antigrief things made by mewmew
--rewritten by gerkiz--
--as an admin, write either /trust or /untrust and the players name in the chat to grant/revoke immunity from protection

local Event = require 'utils.event'
local Session = require 'utils.datastore.session_data'
local Global = require 'utils.global'
local Utils = require 'utils.core'
local Color = require 'utils.color_presets'
local Server = require 'utils.server'
local Jail = require 'utils.datastore.jail_data'
local FancyTime = require 'utils.tools.fancy_time'
local Task = require 'utils.task_token'
local Token = require 'utils.token'
local Discord = require 'utils.discord_handler'
local Config = require 'utils.gui.config'

local Public = {}
local match = string.match
local de = defines.events
local sub = string.sub
local format = string.format
local floor = math.floor
local random = math.random
local abs = math.abs

local this =
{
    enabled = true,
    max_count_decon = 1500,
    landfill_history = {},
    capsule_history = {},
    friendly_fire_history = {},
    mining_history = {},
    whitelist_mining_history = {},
    corpse_history = {},
    message_history = {},
    cancel_crafting_history = {},
    deconstruct_history = {},
    scenario_history = {},
    whisper_history = {},
    whitelist_types = {},
    permission_group_editing = {},
    players_warned = {},
    damage_history = {},
    punish_cancel_craft = false,
    do_not_check_trusted = false,
    enable_autokick = false,
    enable_autoban = false,
    enable_jail = true,
    enable_capsule_warning = false,
    enable_capsule_cursor_warning = true,
    required_playtime = 2592000,
    capsule_bomb_threshold = 8,
    damage_entity_threshold = 20,
    enable_jail_when_decon = true,
    enable_jail_on_long_texts = true,
    filtered_types_on_decon = {},
    decon_surface_blacklist = 'nauvis',
    players_warn_when_decon = {},
    players_warn_on_long_texts = {},
    on_cancelled_deconstruction = { tick = 0, count = 0 },
    limit = 2000,
    admin_button_validation = {},
    robot_mining_pending = {},
    temporarily_trusted = {},
}
local ammo_names =
{
    ['artillery-targeting-remote'] = true,
    ['poison-capsule'] = true,
    ['cluster-grenade'] = true,
    ['grenade'] = true,
    ['atomic-bomb'] = true,
    ['cliff-explosives'] = true,
    ['rocket'] = true,
    ['artillery-shell'] = true,
    ['cannon-shell'] = true,
    ['explosive-cannon-shell'] = true,
    ['explosive-rocket'] = true,
    ['explosive-uranium-cannon-shell'] = true,
    ['flamethrower-ammo'] = true,
    ['railgun-ammo'] = true,
    ['tesla-ammo'] = true,
    ['uranium-cannon-shell'] = true,
}

local chests =
{
    ['container'] = true,
    ['logistic-container'] = true
}

local covered_tiles =
{
    ['ammoniacal-ocean'] = true,
    ['ammoniacal-ocean-2'] = true,
    ['deepwater'] = true,
    ['deepwater-green'] = true,
    ['gleba-deep-lake'] = true,
    ['lava'] = true,
    ['lava-hot'] = true,
    ['oil-ocean-deep'] = true,
    ['oil-ocean-shallow'] = true,
    ['water'] = true,
    ['water-green'] = true,
    ['water-mud'] = true,
    ['water-shallow'] = true,
}

local vehicles =
{
    ['artillery-wagon'] = true,
    ['car'] = true,
    ['cargo-wagon'] = true,
    ['fluid-wagon'] = true,
    ['locomotive'] = true,
    ['spider-vehicle'] = true,
}

local suppress_reorder = false

local create_proxy_token =
    Token.register(
        function (event)
            local target = event.target
            if not (target and target.valid) or target.item_request_proxy then
                return
            end

            target.surface.create_entity(
                {
                    name = 'item-request-proxy',
                    position = target.position,
                    force = event.force,
                    target = target,
                    modules = event.insert_plan,
                    removal_plan = event.removal_plan
                })
        end
    )

local create_ghost_token =
    Token.register(
        function (event)
            local ghost = event.ghost
            if not ghost or not ghost.valid then
                return
            end

            local surface = event.surface
            if not surface and event.player_index then
                local player = game.get_player(event.player_index)
                if player and player.valid then
                    surface = player.surface
                end
            end
            if surface and surface.valid then
                ghost.clone({
                    position = event.position,
                    force = ghost.force,
                    surface = surface,
                    create_build_effect_smoke = false
                })
            end
            if ghost.valid then
                ghost.destroy()
            end
        end,
        true
    )

local check_verified_player_token =
    Task.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end

            if player.admin then
                return
            end

            if not Session.get_trusted_player(player) then
                Task.set_timeout_in_ticks_text_to_player(150,
                    {
                        player = player,
                        text = 'Antigrief protection is active.',
                        color = Color.warning
                    })

                Task.set_timeout_in_ticks_text_to_player(200,
                    {
                        player = player,
                        text = 'Some actions are restricted until you verify on our Discord via /verify command or reach trusted status automatically after 24 hours of total playtime.',
                        color = Color.warning
                    })

                Task.set_timeout_in_ticks_text_to_player(250,
                    {
                        player = player,
                        text = 'Thanks for helping us keep the community safe!',
                        color = Color.warning
                    })
            end
        end
    )

-- Clears the player from players_warn_when_decon tbl.
local clear_player_decon_warnings =
    Token.register(
        function (event)
            local player_index = event.player_index
            if this.players_warn_when_decon[player_index] then
                this.players_warn_when_decon[player_index] = nil
            end
        end
    )

-- Clears the player from players_warn_on_long_texts tbl.
local clear_players_warn_on_long_texts =
    Token.register(
        function (event)
            local player_index = event.player_index
            if this.players_warn_on_long_texts[player_index] then
                this.players_warn_on_long_texts[player_index] = nil
            end
        end
    )

Global.register(
    this,
    function (t)
        this = t
    end
)

local function trust_connected_players()
    local trust = Session.get_trusted_table()
    local players = game.connected_players
    if not this.enabled then
        this.temporarily_trusted = this.temporarily_trusted or {}
        for _, p in pairs(players) do
            if not Session.get_trusted_player(p) then
                this.temporarily_trusted[p.name] = true
                trust[p.name] = true
            end
        end
    else
        for name in pairs(this.temporarily_trusted or {}) do
            trust[name] = false
        end
        this.temporarily_trusted = {}
    end
end

Config.register_scenario_module(
    {
        id = "antigrief",
        admin_only = true,
        gui_rows = Config.register_token(
            function (_, frame)
                local switch_state = 'right'
                if this.enabled then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'disable_antigrief', 'Antigrief', 'Toggle antigrief function.')
            end),
        handlers =
        {
            ['disable_antigrief'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        this.enabled = true
                        Config.get_actor(event, '[Antigrief]', 'has enabled the antigrief function.', true)
                    else
                        this.enabled = false
                        Config.get_actor(event, '[Antigrief]', 'has disabled the antigrief function.', true)
                    end
                    trust_connected_players()
                end)
        }
    })

local function increment(t, v)
    t[#t + 1] = (v or 1)
end

-- Removes the first 100 entries of a table
local function overflow(t)
    table.remove(t, 1)
end

local function get_entities(item_name, entities)
    local set = {}
    for i = 1, #entities do
        local e = entities[i]
        local name = e.name

        if name ~= item_name and name ~= 'entity-ghost' then
            local count = set[name]
            if count then
                set[name] = count + 1
            else
                set[name] = 1
            end
        end
    end

    local list = {}
    local i = 1
    for k, v in pairs(set) do
        list[i] = v
        i = i + 1
        list[i] = ' '
        i = i + 1
        list[i] = k
        i = i + 1
        list[i] = ', '
        i = i + 1
    end
    list[i - 1] = nil

    return table.concat(list)
end

local function damage_player(player, kill, print_to_all)
    local msg = ' tried to destroy our base, but it backfired!'
    if player.character then
        if kill then
            player.character.die('enemy')
            if print_to_all then
                game.print(player.name .. msg, { color = Color.yellow })
            end
            return
        end
        player.character.health = player.character.health - random(50, 100)
        player.character.surface.create_entity({ name = 'water-splash', position = player.position })
        local messages =
        {
            'Ouch.. That hurt! Better be careful now.',
            'Just a fleshwound.',
            'Better keep those hands to yourself or you might loose them.'
        }
        player.print(messages[random(1, #messages)], { color = Color.yellow })
        if player.character.health <= 0 then
            player.character.die('enemy')
            game.print(player.name .. msg, { color = Color.yellow })
            return
        end
    end
end

local function do_action(player, prefix, msg, ban_msg, kill)
    if not prefix or not msg or not ban_msg then
        return
    end
    kill = kill or false

    damage_player(player, kill)
    Utils.action_warning(prefix, msg)

    if this.players_warned[player.index] == 2 then
        if this.enable_autoban then
            Server.ban_sync(player.name, ban_msg, '<script>')
        end
    elseif this.players_warned[player.index] == 1 then
        this.players_warned[player.index] = 2
        if this.enable_jail then
            Jail.try_ul_data(player, true, 'script')
        elseif this.enable_autokick then
            game.kick_player(player, msg)
        end
    else
        this.players_warned[player.index] = 1
    end
end

local function get_restricted_player(player_index, exempt_admin)
    if not this.enabled or this.do_not_check_trusted or not player_index then
        return
    end

    local player = game.get_player(player_index)
    if not player or not player.valid or (exempt_admin and player.admin) or Session.get_trusted_player(player) then
        return
    end

    local session_time = tonumber(Session.get_session_player(player)) or 0
    if player.online_time + session_time < this.required_playtime then
        return player
    end
end

local function on_marked_for_deconstruction(event)
    local entity = event.entity
    if not (entity and entity.valid) then
        return
    end

    local player = get_restricted_player(event.player_index)
    if player then
        entity.cancel_deconstruction(player.force, player)
        player.print('You are not accustomed to deconstructing yet.', { color = { r = 0.22, g = 0.99, b = 0.99 } })
    end
end

local function on_pre_ghost_deconstructed(event)
    local ghost = event.ghost
    if not (ghost and ghost.valid) then
        return
    end

    local player = get_restricted_player(event.player_index)
    if not player then
        return
    end

    if ghost.type == 'item-request-proxy' then
        local target = ghost.proxy_target
        if target and target.valid then
            Task.set_timeout_in_ticks(5, create_proxy_token,
                {
                    target = target,
                    force = ghost.force,
                    insert_plan = ghost.insert_plan,
                    removal_plan = ghost.removal_plan
                })
            player.print('You are not accustomed to deconstructing yet.', { color = { r = 0.22, g = 0.99, b = 0.99 } })
        end
        return
    end

    local staging_surface = game.surfaces.gulag
    if not (staging_surface and staging_surface.valid) then
        return
    end

    local surface, position = ghost.surface, ghost.position
    local backup = ghost.clone({ position = { x = 0, y = 0 }, surface = staging_surface, create_build_effect_smoke = false })
    if backup and backup.valid then
        Task.set_timeout_in_ticks(5, create_ghost_token, { ghost = backup, surface = surface, position = position })
        player.print('You are not accustomed to deconstructing yet.', { color = { r = 0.22, g = 0.99, b = 0.99 } })
    end
end

local function on_player_ammo_inventory_changed(event)
    if not this.enabled then
        return
    end

    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    if player.admin then
        return
    end
    if Session.get_trusted_player(player) or this.do_not_check_trusted then
        return
    end

    local playtime = player.online_time
    if Session.get_session_player(player) then
        playtime = player.online_time + Session.get_session_player(player)
    end
    if playtime < this.required_playtime then
        if this.enable_capsule_cursor_warning then
            local nukes = 0
            for quality in pairs(prototypes.quality) do
                nukes = nukes + player.remove_item({ name = 'atomic-bomb', count = 1000, quality = quality })
            end
            if nukes > 0 then
                Utils.action_warning('[Nuke]', player.name .. ' tried to equip nukes but was not trusted.')
                damage_player(player)
            end
        end
    end
end

local function on_player_joined_game(event)
    local player = game.get_player(event.player_index)
    if not player then
        return
    end

    if not this.enabled then
        if not Session.get_trusted_player(player) then
            this.temporarily_trusted = this.temporarily_trusted or {}
            this.temporarily_trusted[player.name] = true
            Session.set_trusted_player(player)
        end
        return
    end

    if match(player.name, '^[Ili1|]+$') then
        Server.ban_sync(player.name, '', '<script>') -- No reason given, to not give them any hints to change their name
    end
end

local function on_player_created(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local secs = Server.get_current_time()
    if secs == nil or secs == false then
        return
    end

    if not this.enabled then
        return
    end

    Task.set_timeout_in_ticks(200, check_verified_player_token, { player_index = player.index })
end

local function on_player_built_tile(event)
    if not this.enabled then
        return
    end
    local player = game.get_player(event.player_index)
    if not (player and player.valid) then
        return
    end

    local first_tile
    local count = 0
    for _, tile in pairs(event.tiles) do
        if covered_tiles[tile.old_tile.name] then
            first_tile = first_tile or tile
            count = count + 1
        end
    end
    if not first_tile then
        return
    end

    if not this.landfill_history then
        this.landfill_history = {}
    end
    if this.limit > 0 and #this.landfill_history > this.limit then
        overflow(this.landfill_history)
    end

    local t = abs(floor((game.tick) / 60))
    local formatted = FancyTime.short_fancy_time(t)
    local str = '[' .. formatted .. '] '
    str = str .. player.name .. ' covered ' .. count .. 'x ' .. first_tile.old_tile.name .. ' with ' .. event.tile.name
    str = str .. ' at X:'
    str = str .. floor(first_tile.position.x)
    str = str .. ' Y:'
    str = str .. floor(first_tile.position.y)
    str = str .. ' '
    str = str .. 'surface:' .. event.surface_index
    increment(this.landfill_history, str)
    Server.log_antigrief_data('landfill', str)
end

local function on_built_entity(event)
    local entity = event.entity
    if not (entity and entity.valid and (entity.type == 'entity-ghost' or entity.type == 'tile-ghost')) then
        return
    end

    local player = get_restricted_player(event.player_index, true)
    if not player then
        return
    end

    entity.destroy()
    this.blueprint_warning_ticks = this.blueprint_warning_ticks or {}
    if this.blueprint_warning_ticks[player.index] ~= event.tick then
        this.blueprint_warning_ticks[player.index] = event.tick
        player.print('You are not accustomed to building blueprints yet.', { color = { r = 0.22, g = 0.99, b = 0.99 } })
    end
end

--Capsule History and Antigrief
local function on_player_used_capsule(event)
    if not this.enabled then
        return
    end

    local player = game.get_player(event.player_index)

    if this.do_not_check_trusted then
        return
    end

    local item = event.item

    if not item then
        return
    end

    local name = item.name

    local position = event.position
    local x, y = position.x, position.y
    local surface = player.surface

    if ammo_names[name] then
        local msg
        if this.enable_capsule_warning then
            if surface.count_entities_filtered({ force = 'enemy', area = { { x - 10, y - 10 }, { x + 10, y + 10 } }, limit = 1 }) > 0 then
                return
            end
            local count = 0
            local entities = player.surface.find_entities_filtered { force = player.force, area = { { x - 5, y - 5 }, { x + 5, y + 5 } } }

            for i = 1, #entities do
                local e = entities[i]
                local entity_name = e.name
                if entity_name ~= name and entity_name ~= 'entity-ghost' then
                    count = count + 1
                end
            end

            if count <= this.capsule_bomb_threshold then
                return
            end

            local prefix = '[Capsule]'
            msg = format(player.name .. ' damaged: %s with: %s', get_entities(name, entities), name)
            local ban_msg = format('Damaged: %s with: %s. This action was performed automatically. Visit getcomfy.eu/discord for forgiveness', get_entities(name, entities), name)

            do_action(player, prefix, msg, ban_msg, true)
        else
            msg = player.name .. ' used ' .. name
        end

        if not this.capsule_history then
            this.capsule_history = {}
        end
        if this.limit > 0 and #this.capsule_history > this.limit then
            overflow(this.capsule_history)
        end

        local t = abs(floor((game.tick) / 60))
        local formatted = FancyTime.short_fancy_time(t)
        local str = '[' .. formatted .. '] '
        str = str .. msg
        str = str .. ' at X:'
        str = str .. floor(position.x)
        str = str .. ' Y:'
        str = str .. floor(position.y)
        str = str .. ' '
        str = str .. 'surface:' .. player.surface.index
        increment(this.capsule_history, str)
        Server.log_antigrief_data('capsule', str)
    end
end

--Friendly Fire History
local function on_entity_died(event)
    if not this.enabled then
        return
    end

    local cause = event.cause
    local name
    local same_force = cause and cause.valid and cause.force.name == event.entity.force.name
    local whitelisted = this.whitelist_types[event.entity.type]
    local player
    if (same_force or whitelisted) and cause and cause.valid then
        local character
        if cause.type == 'character' then
            character = cause
        elseif vehicles[cause.type] then
            local driver = cause.get_driver()
            if driver and driver.object_name == 'LuaPlayer' then
                player = driver
            else
                character = driver
            end
        end
        if character then
            player = character.player or character.associated_player
        end
    end

    if same_force and player then
        name = player.name
        if cause.type ~= 'character' then
            name = name .. ' (' .. cause.name .. ')'
        end

        if not this.friendly_fire_history then
            this.friendly_fire_history = {}
        end

        if this.limit > 0 and #this.friendly_fire_history > this.limit then
            overflow(this.friendly_fire_history)
        end

        local chest
        if chests[event.entity.type] then
            local entity = event.entity
            local inv = entity.get_inventory(1)
            local contents = inv.get_contents()
            local item_types = ''

            for _, item in pairs(contents) do
                if item.name == 'explosives' then
                    item_types = item_types .. item.name .. ' count: ' .. item.count .. ' '
                end
            end

            if string.len(item_types) > 0 then
                chest = event.entity.name .. ' with content ' .. item_types
            else
                chest = event.entity.name
            end
        else
            chest = event.entity.name
        end

        local t = abs(floor((game.tick) / 60))
        local formatted = FancyTime.short_fancy_time(t)
        local str = '[' .. formatted .. '] '
        str = str .. name .. ' destroyed '
        str = str .. chest
        str = str .. ' at X:'
        str = str .. floor(event.entity.position.x)
        str = str .. ' Y:'
        str = str .. floor(event.entity.position.y)
        str = str .. ' '
        str = str .. 'surface:' .. event.entity.surface.index
        increment(this.friendly_fire_history, str)
        Server.log_antigrief_data('friendly_fire', str)
    elseif whitelisted then
        if cause then
            if cause.force.name ~= 'player' then
                return
            end
        end
        if not this.friendly_fire_history then
            this.friendly_fire_history = {}
        end

        if this.limit > 0 and #this.friendly_fire_history > this.limit then
            overflow(this.friendly_fire_history)
        end
        local t = abs(floor((game.tick) / 60))
        local formatted = FancyTime.short_fancy_time(t)
        local str = '[' .. formatted .. '] '
        if player then
            str = str .. player.name .. ' destroyed '
        else
            str = str .. 'someone destroyed '
        end
        str = str .. event.entity.name
        str = str .. ' at X:'
        str = str .. floor(event.entity.position.x)
        str = str .. ' Y:'
        str = str .. floor(event.entity.position.y)
        str = str .. ' '
        str = str .. 'surface:' .. event.entity.surface.index

        if player then
            increment(this.friendly_fire_history, str)
            Server.log_antigrief_data('friendly_fire', str)
        else
            increment(this.friendly_fire_history, str)
            Server.log_antigrief_data('friendly_fire', str)
        end
    end
end

--Mining Thieves History
local function on_player_mined_entity(event)
    if not this.enabled then
        return
    end
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local entity = event.entity
    if not entity or not entity.valid then
        return
    end

    if this.whitelist_types[entity.type] then
        if not this.whitelist_mining_history then
            this.whitelist_mining_history = {}
        end
        if this.limit > 0 and #this.whitelist_mining_history > this.limit then
            overflow(this.whitelist_mining_history)
        end
        local t = abs(floor((game.tick) / 60))
        local formatted = FancyTime.short_fancy_time(t)
        local str = '[' .. formatted .. '] '
        str = str .. player.name .. ' mined '
        str = str .. entity.name
        str = str .. ' at X:'
        str = str .. floor(entity.position.x)
        str = str .. ' Y:'
        str = str .. floor(entity.position.y)
        str = str .. ' '
        str = str .. 'surface:' .. entity.surface.index
        increment(this.whitelist_mining_history, str)
        Server.log_antigrief_data('whitelist_mining', str)
        return
    end

    if not entity.last_user then
        return
    end
    if entity.last_user.name == player.name then
        return
    end
    if entity.force.name ~= player.force.name then
        return
    end
    if not this.mining_history then
        this.mining_history = {}
    end

    if this.limit > 0 and #this.mining_history > this.limit then
        overflow(this.mining_history)
    end

    local t = abs(floor((game.tick) / 60))
    local formatted = FancyTime.short_fancy_time(t)
    local str = '[' .. formatted .. '] '
    str = str .. player.name .. ' mined '
    str = str .. event.entity.name
    str = str .. ' at X:'
    str = str .. floor(event.entity.position.x)
    str = str .. ' Y:'
    str = str .. floor(event.entity.position.y)
    str = str .. ' '
    str = str .. 'surface:' .. event.entity.surface.index
    increment(this.mining_history, str)
    Server.log_antigrief_data('mining', str)
end

local function on_gui_opened(event)
    if not this.enabled then
        return
    end
    if not event.entity then
        return
    end
    if event.entity.name ~= 'character-corpse' then
        return
    end
    local player = game.get_player(event.player_index)
    local corpse_owner = game.get_player(event.entity.character_corpse_player_index)
    if not corpse_owner then
        return
    end

    if corpse_owner.force.name ~= player.force.name then
        return
    end

    if player.controller_type == defines.controllers.spectator then
        return
    end

    local corpse_inventory = event.entity.get_inventory(defines.inventory.character_corpse)
    if not corpse_inventory or corpse_inventory.is_empty() then
        return
    end

    if player.name ~= corpse_owner.name then
        Utils.action_warning('[Corpse]', player.name .. ' is looting ' .. corpse_owner.name .. '´s body.')
        if not this.corpse_history then
            this.corpse_history = {}
        end
        if this.limit > 0 and #this.corpse_history > this.limit then
            overflow(this.corpse_history)
        end

        local t = abs(floor((game.tick) / 60))
        local formatted = FancyTime.short_fancy_time(t)
        local str = '[' .. formatted .. '] '
        str = str .. player.name .. ' opened '
        str = str .. corpse_owner.name .. ' body'
        str = str .. ' at X:'
        str = str .. floor(event.entity.position.x)
        str = str .. ' Y:'
        str = str .. floor(event.entity.position.y)
        str = str .. ' '
        str = str .. 'surface:' .. event.entity.surface.index
        increment(this.corpse_history, str)
        Server.log_antigrief_data('corpse', str)
    end
end

local function on_pre_player_mined_item(event)
    if not this.enabled then
        return
    end
    local player = game.get_player(event.player_index)

    if not player or not player.valid then
        return
    end

    local entity = event.entity
    if not entity or not entity.valid then
        return
    end

    if entity.name ~= 'character-corpse' then
        return
    end

    local corpse_owner = game.get_player(entity.character_corpse_player_index)
    if not corpse_owner then
        return
    end

    local corpse_inventory = entity.get_inventory(defines.inventory.character_corpse)
    if not corpse_inventory or corpse_inventory.is_empty() then
        return
    end
    if corpse_owner.force.name ~= player.force.name then
        return
    end
    if player.name ~= corpse_owner.name then
        Utils.action_warning('[Corpse]', player.name .. ' has looted ' .. corpse_owner.name .. '´s body.')
        if not this.corpse_history then
            this.corpse_history = {}
        end
        if this.limit > 0 and #this.corpse_history > this.limit then
            overflow(this.corpse_history)
        end

        local t = abs(floor((game.tick) / 60))
        local formatted = FancyTime.short_fancy_time(t)
        local str = '[' .. formatted .. '] '
        str = str .. player.name .. ' mined '
        str = str .. corpse_owner.name .. ' body'
        str = str .. ' at X:'
        str = str .. floor(entity.position.x)
        str = str .. ' Y:'
        str = str .. floor(entity.position.y)
        str = str .. ' '
        str = str .. 'surface:' .. entity.surface.index
        increment(this.corpse_history, str)
        Server.log_antigrief_data('corpse', str)
    end
end

local function on_console_command(event)
    if not event.player_index then
        return
    end

    local valid_commands =
    {
        ['r'] = true,
        ['reply'] = true,
        ['w'] = true,
        ['whisper'] = true
    }

    if not valid_commands[event.command] then
        return
    end

    local player = game.get_player(event.player_index)

    if not this.whisper_history then
        this.whisper_history = {}
    end
    if this.limit > 0 and #this.whisper_history > this.limit then
        overflow(this.whisper_history)
    end

    local parameters = event.parameters

    local is_reply = event.command == 'r' or event.command == 'reply'
    local name, message = parameters:match('^(%S+)%s+(.+)$')
    if not message and not is_reply then
        return
    end

    local chat_message

    if is_reply then
        chat_message = ' replied: "' .. parameters .. '"'
    else
        chat_message = ' whispered: "' .. name .. ' ' .. message .. '"'
    end

    if chat_message:len() == 0 then
        return
    end

    local t = abs(floor((game.tick) / 60))
    local formatted = FancyTime.short_fancy_time(t)
    local str = '[' .. formatted .. '] '
    str = str .. player.name .. chat_message
    increment(this.whisper_history, str)
    Server.log_antigrief_data('whisper', str)
end

local function on_console_chat(event)
    if not event.player_index then
        return
    end
    local player = game.get_player(event.player_index)

    if not this.message_history then
        this.message_history = {}
    end
    if this.limit > 0 and #this.message_history > this.limit then
        overflow(this.message_history)
    end

    local t = abs(floor((game.tick) / 60))
    local formatted = FancyTime.short_fancy_time(t)
    local str = '[' .. formatted .. '] '
    local message = event.message
    str = str .. player.name .. ': ' .. message
    increment(this.message_history, str)

    local message_length = string.len(message) >= 500
    if message_length then
        if this.enable_jail_on_long_texts and not player.admin then
            if not this.players_warn_on_long_texts[player.index] then
                this.players_warn_on_long_texts[player.index] = 1
                Task.set_timeout_in_ticks(108000, clear_players_warn_on_long_texts, { player_index = player.index })
            end
            local warnings = this.players_warn_on_long_texts[player.index]
            if warnings then
                if warnings == 1 or warnings == 2 then
                    Utils.print_to(player, '[Spam] Warning! Do not type long sentences!')
                    this.players_warn_on_long_texts[player.index] = this.players_warn_on_long_texts[player.index] + 1
                elseif warnings == 3 then
                    Utils.print_to(player, '[Spam] Warning! Do not type long sentences! This is your final warning!')
                    this.players_warn_on_long_texts[player.index] = this.players_warn_on_long_texts[player.index] + 1
                else
                    Jail.try_ul_data(player, true, 'script', 'Spammed ' .. this.players_warn_on_long_texts[player.index] .. ' times. Has been warned multiple times before getting jailed and muted.', true)
                    this.players_warn_on_long_texts[player.index] = nil
                end
            end
        end
    end
end

local function on_player_cursor_stack_changed(event)
    if not this.enabled then
        return
    end

    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    if player.admin then
        return
    end
    if Session.get_trusted_player(player) or this.do_not_check_trusted then
        return
    end

    local item = player.cursor_stack

    if not item then
        return
    end

    if not item.valid_for_read then
        return
    end

    local name = item.name

    local playtime = player.online_time
    if Session.get_session_player(player) then
        playtime = player.online_time + Session.get_session_player(player)
    end

    if playtime < this.required_playtime then
        if this.enable_capsule_cursor_warning then
            if ammo_names[name] then
                local item_to_remove = 0
                for quality in pairs(prototypes.quality) do
                    item_to_remove = item_to_remove + player.remove_item({ name = name, count = 1000, quality = quality })
                end
                if item_to_remove > 0 then
                    Utils.action_warning('[Capsule]', player.name .. ' equipped ' .. name .. ' but was not trusted.')
                    damage_player(player)
                end
            end
        end
    end
end

local function on_player_cancelled_crafting(event)
    if not this.enabled then
        return
    end
    local player = game.get_player(event.player_index)

    local crafting_queue_item_count = event.items.get_item_count()
    local free_slots = player.get_main_inventory().count_empty_stacks()
    local crafted_items = #event.items

    if crafted_items > free_slots then
        if this.punish_cancel_craft then
            player.character.character_inventory_slots_bonus = crafted_items + #player.get_main_inventory()
            for i = 1, crafted_items do
                player.character.get_main_inventory().insert(event.items[i])
            end

            player.character.die('player')

            Utils.action_warning('[Crafting]', player.name .. ' canceled their craft of item ' .. event.recipe.name .. ' of total count ' .. crafting_queue_item_count .. ' in raw items (' .. crafted_items .. ' slots) but had no inventory left.')
        end

        if not this.cancel_crafting_history then
            this.cancel_crafting_history = {}
        end
        if this.limit > 0 and #this.cancel_crafting_history > this.limit then
            overflow(this.cancel_crafting_history)
        end

        local t = abs(floor((game.tick) / 60))
        local formatted = FancyTime.short_fancy_time(t)
        local str = '[' .. formatted .. '] '
        str = str .. player.name .. ' canceled item ' .. event.recipe.name
        str = str .. ' count was a total of: ' .. crafting_queue_item_count
        str = str .. ' at X:'
        str = str .. floor(player.position.x)
        str = str .. ' Y:'
        str = str .. floor(player.position.y)
        str = str .. ' '
        str = str .. 'surface:' .. player.surface.index
        increment(this.cancel_crafting_history, str)
        Server.log_antigrief_data('cancel_crafting', str)
    end
end

local function on_init()
    if not this.enabled then
        return
    end
    local default = game.permissions.get_group('Default')
    default.set_allows_action(defines.input_action.flush_opened_entity_fluid, false)
    default.set_allows_action(defines.input_action.flush_opened_entity_specific_fluid, false)
    default.set_allows_action(defines.input_action.flush_opened_entity_fluid_system, false)
end

local function on_permission_group_added(event)
    if not this.enabled then
        return
    end
    local player = event.player_index and game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local group = event.group

    if group then
        Utils.log_msg('[Permission_Group]', player.name .. ' added ' .. group.name)
    end
end

local function on_permission_group_deleted(event)
    if not this.enabled then
        return
    end
    local player = event.player_index and game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local name = event.group_name
    local id = event.id
    if name then
        Utils.log_msg('[Permission_Group]', player.name .. ' deleted ' .. name .. ' with ID: ' .. id)
    end
end

local function on_player_deconstructed_area(event)
    if not this.enabled then
        return
    end

    if not game.is_multiplayer() then
        return
    end

    if event.alt or event.selection_mode == defines.selection_mode.alt_select or event.selection_mode == defines.selection_mode.alt_reverse_select then
        return
    end

    local surface = event.surface

    local surface_name = this.decon_surface_blacklist
    if sub(surface.name, 0, #surface_name) ~= surface_name then
        return
    end

    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local area = event.area
    local count
    local max_count = 1
    local is_trusted = Session.get_trusted_player(player)
    if is_trusted then
        count = surface.count_entities_filtered({ area = area, to_be_deconstructed = true })
        max_count = this.max_count_decon
    else
        count = surface.count_entities_filtered({ area = area, type = 'resource', invert = true })
    end

    if next(this.filtered_types_on_decon) then
        local filtered_count = surface.count_entities_filtered({ area = area, type = this.filtered_types_on_decon })
        if filtered_count and filtered_count > 0 then
            surface.cancel_deconstruct_area
            {
                area = area,
                force = player.force
            }
        end
    end

    if not is_trusted or count >= max_count then
        suppress_reorder = is_trusted and true or false
        surface.cancel_deconstruct_area
        {
            area = area,
            force = player.force
        }
        suppress_reorder = false
    end

    if count >= max_count then
        local msg = '[Deconstruct] ' .. player.name .. ' tried to deconstruct: ' .. count .. ' entities!'
        Utils.print_to(nil, msg)
        Server.to_discord_embed(msg)

        if not this.deconstruct_history then
            this.deconstruct_history = {}
        end
        if this.limit > 0 and #this.deconstruct_history > this.limit then
            overflow(this.deconstruct_history)
        end

        local t = abs(floor((game.tick) / 60))
        local formatted = FancyTime.short_fancy_time(t)
        local str = '[' .. formatted .. '] '
        str = str .. msg
        str = str .. ' at lt_x:'
        str = str .. floor(area.left_top.x)
        str = str .. ' at lt_y:'
        str = str .. floor(area.left_top.y)
        str = str .. ' at rb_x:'
        str = str .. floor(area.right_bottom.x)
        str = str .. ' at rb_y:'
        str = str .. floor(area.right_bottom.y)
        str = str .. ' '
        str = str .. 'surface:' .. player.surface.index
        increment(this.deconstruct_history, str)
        Server.log_antigrief_data('deconstruct', str)

        if this.enable_jail_when_decon and not player.admin then
            if not this.players_warn_when_decon[player.index] then
                this.players_warn_when_decon[player.index] = 1
                local r = random(7200, 18000)
                Task.set_timeout_in_ticks(r, clear_player_decon_warnings, { player_index = player.index })
            end
            local warnings = this.players_warn_when_decon[player.index]
            if warnings then
                if warnings == 1 or warnings == 2 then
                    Utils.print_to(player, '[Deconstruct] Warning! Do not deconstruct that many entities at once!')
                    this.players_warn_when_decon[player.index] = this.players_warn_when_decon[player.index] + 1
                elseif warnings == 3 then
                    Utils.print_to(player, '[Deconstruct] Warning! Do not deconstruct that many entities at once! This is your final warning!')
                    this.players_warn_when_decon[player.index] = this.players_warn_when_decon[player.index] + 1
                else
                    Jail.try_ul_data(player, true, 'script', 'Deconstructed ' .. count .. ' entities. Has been warned 3 times before getting jailed.')
                    this.players_warn_when_decon[player.index] = nil
                end
            end
        end
    end
end

local function on_marked_for_upgrade(event)
    local entity = event.entity
    if not (entity and entity.valid) then
        return
    end
    local player = event.player_index and game.get_player(event.player_index)
    if not (player and player.valid) then
        return
    end

    local target = event.target
    if not target then return end

    if get_restricted_player(event.player_index, true) then
        local previous_target, previous_quality = event.previous_target, event.previous_quality
        entity.cancel_upgrade(player.force, player)
        if previous_target and entity.valid then
            entity.order_upgrade({ force = entity.force, target = { name = previous_target.name, quality = previous_quality and previous_quality.name } })
        end
        player.print('You are not accustomed to upgrading yet.', { color = { r = 0.22, g = 0.99, b = 0.99 } })
        return
    end

    Public.append_scenario_history(player, entity, player.name .. ' upgraded entity (' .. entity.name .. ') to target (' .. target.name .. ')')
end

local function on_cancelled_deconstruction(event)
    if suppress_reorder or not this.enabled or event.player_index then
        return
    end

    local tick = event.tick
    local entity = event.entity
    if not entity or not entity.valid then
        return
    end

    this.on_cancelled_deconstruction = this.on_cancelled_deconstruction or { tick = tick, count = 0 }
    local handler = this.on_cancelled_deconstruction

    if tick ~= handler.tick then
        handler.tick = tick
        handler.count = 0
        handler.reordering = nil
    end
    if handler.reordering then
        return
    end

    handler.count = handler.count + 1

    local player = entity.last_user
    if player and player.valid and player.connected then
        local is_trusted = Session.get_trusted_player(player)
        if not is_trusted then
            return
        end
    end

    if entity.force.name == 'neutral' then
        return
    end

    if handler.count >= this.max_count_decon then
        return
    end

    -- recursion prevention
    handler.reordering = true
    entity.order_deconstruction(entity.force)
    handler.reordering = nil
end

local function on_permission_group_edited(event)
    if not this.enabled then
        return
    end

    local player = event.player_index and game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local group = event.group
    if group then
        local action = ''
        for k, v in pairs(defines.input_action) do
            if event.action == v then
                action = k
            end
        end
        Utils.log_msg('[Permission_Group]', player.name .. ' edited ' .. group.name .. ' with type: ' .. event.type .. ' with action: ' .. action)
    end
    if event.other_player_index then
        local other_player = game.get_player(event.other_player_index)
        if other_player and other_player.valid then
            Utils.log_msg('[Permission_Group]', player.name .. ' moved ' .. other_player.name .. ' with type: ' .. event.type .. ' to group: ' .. group.name)
        end
    end
    local old_name = event.old_name
    local new_name = event.new_name
    if old_name and new_name then
        Utils.log_msg('[Permission_Group]', player.name .. ' renamed ' .. group.name .. '. New name: ' .. new_name .. '. Old Name: ' .. old_name)
    end
end

local function on_permission_string_imported(event)
    if not this.enabled then
        return
    end
    local player = event.player_index and game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    Utils.log_msg('[Permission_Group]', player.name .. ' imported a permission string')
end

local function on_player_muted(event)
    if not this.enabled then
        return
    end

    local player = game.get_player(event.player_index)

    local message =
    {
        title = 'Muted :mute:',
        description = 'A player was muted.',
        color = 'failure',
        fields =
        {
            {
                title = 'Player:',
                description = player.name,
                inline = 'false'
            }
        }
    }
    Discord.send_notification(message)
end

local function on_player_unmuted(event)
    if not this.enabled then
        return
    end

    local player = game.get_player(event.player_index)

    local message =
    {
        title = 'Unmuted :speaker:',
        description = 'A player was unmuted.',
        color = 'success',
        fields =
        {
            {
                title = 'Player:',
                description = player.name,
                inline = 'false'
            }
        }
    }
    Discord.send_notification(message)
end

local function get_distance(pos1, pos2)
    local dx = pos1.x - pos2.x
    local dy = pos1.y - pos2.y
    return math.sqrt(dx * dx + dy * dy)
end

local function flush_robot_mining_logs()
    if not this.enabled then
        return
    end

    local current_tick = game.tick
    local time_threshold = 60

    for player_index, clusters in pairs(this.robot_mining_pending) do
        local player = game.get_player(player_index)
        if not player or not player.valid then
            this.robot_mining_pending[player_index] = nil
        else
            local clusters_to_remove = {}
            local clusters_to_process = {}

            for cluster_id, cluster in pairs(clusters) do
                if current_tick - cluster.last_tick >= time_threshold or cluster.total_count >= 100 then
                    table.insert(clusters_to_process, cluster_id)
                end
            end

            for _, cluster_id in pairs(clusters_to_process) do
                local cluster = clusters[cluster_id]
                local action = cluster.action or '(robot) mined'
                local history_key = cluster.history_key or 'mining_history'
                local category = cluster.category or 'mining'
                local batch_size = 100
                local processed = 0
                local entities_to_remove = {}

                for entity_name, count in pairs(cluster.entities) do
                    if processed >= batch_size then
                        break
                    end

                    if not this[history_key] then
                        this[history_key] = {}
                    end
                    if this.limit > 0 and #this[history_key] > this.limit then
                        overflow(this[history_key])
                    end

                    local t = abs(floor((game.tick) / 60))
                    local formatted = FancyTime.short_fancy_time(t)
                    local str = '[' .. formatted .. '] '
                    str = str .. player.name .. ' ' .. action .. ' '
                    if count > 1 then
                        str = str .. count .. 'x '
                    end
                    str = str .. entity_name
                    str = str .. ' at X:'
                    str = str .. floor(cluster.position.x)
                    str = str .. ' Y:'
                    str = str .. floor(cluster.position.y)
                    str = str .. ' '
                    str = str .. 'surface:' .. cluster.surface_index
                    increment(this[history_key], str)
                    Server.log_antigrief_data(category, str)

                    entities_to_remove[entity_name] = true
                    processed = processed + 1
                end

                for entity_name in pairs(entities_to_remove) do
                    local count = cluster.entities[entity_name]
                    cluster.total_count = cluster.total_count - count
                    cluster.entities[entity_name] = nil
                end

                if cluster.total_count == 0 or not next(cluster.entities) then
                    table.insert(clusters_to_remove, cluster_id)
                end
            end

            for _, cluster_id in pairs(clusters_to_remove) do
                clusters[cluster_id] = nil
            end

            if not next(clusters) then
                this.robot_mining_pending[player_index] = nil
            end
        end
    end
end

-- This is used to track robot mining activity and flush logs when a cluster is complete.
local function on_player_activity(event)
    if not this.enabled then
        return
    end

    local player
    local action
    local history_key = 'mining_history'
    local category = 'mining'
    local surface_index = event.surface_index
    local activities = {}

    if event.name == de.on_player_mined_tile then
        action = 'mined tile'
        for _, tile in pairs(event.tiles) do
            activities[#activities + 1] = { name = tile.old_tile.name, position = tile.position, count = 1 }
        end
    elseif event.name == de.on_robot_built_tile then
        action = '(robot) covered water with'
        history_key = 'landfill_history'
        category = 'landfill'
        local first_tile
        local count = 0
        for _, tile in pairs(event.tiles) do
            if covered_tiles[tile.old_tile.name] then
                first_tile = first_tile or tile
                count = count + 1
            end
        end
        if not first_tile then
            return
        end
        activities[1] = { name = event.tile.name, position = first_tile.position, count = count }
    else
        local entity = event.entity
        if not entity or not entity.valid then
            return
        end
        action = '(robot) mined'
        if event.name == de.on_blueprint_settings_pasted then
            if entity.type == 'entity-ghost' then
                return
            end
            action = 'pasted blueprint settings over'
            history_key = 'scenario_history'
            category = 'scenario'
        end
        surface_index = entity.surface.index
        activities[1] = { name = entity.name, position = entity.position, count = 1 }
    end

    if event.player_index then
        player = game.get_player(event.player_index)
    elseif event.robot and event.robot.valid then
        local network = event.robot.logistic_network
        if network and network.storage_points then
            for _, point in pairs(network.storage_points) do
                local owner = point and point.owner
                if owner and owner.valid and owner.type == 'character' then
                    player = owner.player or owner.associated_player
                    break
                end
            end
        end
    end
    if not player or not player.valid then
        return
    end

    local current_tick = game.tick
    local distance_threshold = 50
    local time_threshold = 60

    for _, activity in pairs(activities) do
        if not this.robot_mining_pending[player.index] then
            this.robot_mining_pending[player.index] = {}
        end

        local clusters = this.robot_mining_pending[player.index]
        local found_cluster = nil
        for _, cluster in pairs(clusters) do
            if cluster.action == action and cluster.surface_index == surface_index then
                local distance = get_distance(cluster.position, activity.position)
                local time_diff = current_tick - cluster.last_tick
                if distance <= distance_threshold and time_diff <= time_threshold then
                    found_cluster = cluster
                    break
                end
            end
        end

        if not found_cluster then
            found_cluster =
            {
                action = action,
                history_key = history_key,
                category = category,
                entities = {},
                total_count = 0,
                position = { x = activity.position.x, y = activity.position.y },
                surface_index = surface_index,
                first_tick = current_tick,
                last_tick = current_tick
            }
            clusters[#clusters + 1] = found_cluster
        end

        if not found_cluster.entities[activity.name] then
            found_cluster.entities[activity.name] = 0
        end
        found_cluster.entities[activity.name] = found_cluster.entities[activity.name] + activity.count
        found_cluster.total_count = found_cluster.total_count + activity.count
        found_cluster.last_tick = current_tick

        if found_cluster.total_count >= 100 then
            flush_robot_mining_logs()
        end
    end
end

local function on_player_flushed_fluid(event)
    if not this.enabled then
        return
    end

    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local entity = event.entity
    if not entity or not entity.valid then
        return
    end

    if not this.scenario_history then
        this.scenario_history = {}
    end
    if this.limit > 0 and #this.scenario_history > this.limit then
        overflow(this.scenario_history)
    end

    local t = abs(floor((game.tick) / 60))
    local formatted = FancyTime.short_fancy_time(t)
    local str = '[' .. formatted .. '] '
    str = str .. player.name .. ' flushed ' .. floor(event.amount) .. ' ' .. event.fluid .. ' from ' .. entity.name
    str = str .. ' at X:'
    str = str .. floor(entity.position.x)
    str = str .. ' Y:'
    str = str .. floor(entity.position.y)
    str = str .. ' '
    str = str .. 'surface:' .. entity.surface.index
    increment(this.scenario_history, str)
    Server.log_antigrief_data('scenario', str)
end

local function on_player_moderated(event)
    if not this.enabled then
        return
    end

    local name = event.player_name
    local action = 'banned'
    if event.name == de.on_player_unbanned then
        action = 'unbanned'
    elseif event.name == de.on_player_kicked then
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end
        name = player.name
        action = 'kicked'
    end

    if not this.scenario_history then
        this.scenario_history = {}
    end
    if this.limit > 0 and #this.scenario_history > this.limit then
        overflow(this.scenario_history)
    end

    local t = abs(floor((game.tick) / 60))
    local formatted = FancyTime.short_fancy_time(t)
    local str = '[' .. formatted .. '] '
    str = str .. name .. ' was ' .. action
    if event.by_player then
        local by_player = game.get_player(event.by_player)
        if by_player and by_player.valid then
            str = str .. ' by ' .. by_player.name
        end
    end
    if event.reason and event.reason ~= '' then
        str = str .. ' (' .. event.reason .. ')'
    end
    increment(this.scenario_history, str)
    Server.log_antigrief_data('scenario', str)
end

local function on_player_action(event)
    if not this.enabled or not event.player_index then
        return
    end

    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local action
    if event.name == de.on_player_promoted then
        action = 'was promoted to admin'
    elseif event.name == de.on_player_demoted then
        action = 'was demoted from admin'
    elseif event.name == de.on_research_cancelled then
        local names = {}
        for name in pairs(event.research) do
            names[#names + 1] = name
        end
        action = 'cancelled research ' .. table.concat(names, ', ')
    else
        if #event.actions == 0 then
            return
        end
        action = 'used undo on ' .. #event.actions .. ' actions'
        if event.name == de.on_redo_applied then
            action = 'used redo on ' .. #event.actions .. ' actions'
        end
    end

    if not this.scenario_history then
        this.scenario_history = {}
    end
    if this.limit > 0 and #this.scenario_history > this.limit then
        overflow(this.scenario_history)
    end

    local t = abs(floor((game.tick) / 60))
    local formatted = FancyTime.short_fancy_time(t)
    local str = '[' .. formatted .. '] '
    str = str .. player.name .. ' ' .. action
    str = str .. ' at X:'
    str = str .. floor(player.position.x)
    str = str .. ' Y:'
    str = str .. floor(player.position.y)
    str = str .. ' '
    str = str .. 'surface:' .. player.surface.index
    increment(this.scenario_history, str)
    Server.log_antigrief_data('scenario', str)
end

--- This is used for the RPG module, when casting capsules.
---@param player LuaPlayer
---@param position table
---@param msg string
function Public.insert_into_capsule_history(player, position, msg)
    if not this.capsule_history then
        this.capsule_history = {}
    end
    if this.limit > 0 and #this.capsule_history > this.limit then
        overflow(this.capsule_history)
    end
    local t = abs(floor((game.tick) / 60))
    local formatted = FancyTime.short_fancy_time(t)
    local str = '[' .. formatted .. '] ' .. msg
    str = str .. ' at X:'
    str = str .. floor(position.x)
    str = str .. ' Y:'
    str = str .. floor(position.y)
    str = str .. ' '
    str = str .. 'surface:' .. player.surface.index
    increment(this.capsule_history, str)
    Server.log_antigrief_data('capsule', str)
end

--- This will reset the table of antigrief
function Public.reset_tables()
    this.landfill_history = {}
    this.capsule_history = {}
    this.friendly_fire_history = {}
    this.mining_history = {}
    this.whitelist_mining_history = {}
    this.corpse_history = {}
    this.message_history = {}
    this.cancel_crafting_history = {}
    this.deconstruct_history = {}
    this.scenario_history = {}
    this.whisper_history = {}
end

--- Add entity type to the whitelist so it gets logged.
---@param key string
---@param value string|boolean
function Public.whitelist_types(key, value)
    if key and value then
        this.whitelist_types[key] = value
    end

    return this.whitelist_types[key]
end

--- If the event should also check trusted players.
---@param value boolean
function Public.do_not_check_trusted(value)
    this.do_not_check_trusted = value or false
    return this.do_not_check_trusted
end

--- Sets the capsuled bomb threshold for the script to take action
---@param value number
function Public.set_capsule_bomb_threshold(value)
    this.capsule_bomb_threshold = value or 1500
    return this.capsule_bomb_threshold
end

--- Sets the max count of entities that can be deconstructed at once.
---@param value number
function Public.set_max_count_decon(value)
    this.max_count_decon = value or 1500
    return this.max_count_decon
end

--- If ANY actions should be performed when a player misbehaves.
---@param value boolean
function Public.enable_capsule_warning(value)
    this.enable_capsule_warning = value or false
    return this.enable_capsule_warning
end

--- If ANY actions should be performed when a player misbehaves.
---@param value boolean
function Public.enable_capsule_cursor_warning(value)
    this.enable_capsule_cursor_warning = value or false
    return this.enable_capsule_cursor_warning
end

--- If the script should jail a person instead of kicking them
---@param value boolean
function Public.enable_jail(value)
    this.enable_jail = value or false
    return this.enable_jail
end

--- If the script should jail a person whenever they deconstruct multiple times.
---@param value boolean
function Public.enable_jail_when_decon(value)
    this.enable_jail_when_decon = value or false
    return this.enable_jail_when_decon
end

--- If the script should jail a person whenever they type long texts multiple times.
---@param value boolean
function Public.enable_jail_on_long_texts(value)
    this.enable_jail_on_long_texts = value or false
    return this.enable_jail_on_long_texts
end

--- If the script should jail a person whenever they deconstruct multiple times.
---@param value string
function Public.decon_surface_blacklist(value)
    this.decon_surface_blacklist = value or 'nauvis'
    return this.decon_surface_blacklist
end

--- Defines if on_player_deconstructed_area should also check for other types.
---@param tbl table
function Public.filtered_types_on_decon(tbl)
    if tbl then
        this.filtered_types_on_decon = tbl
    end
end

--- Defines what the threshold for amount of times before the script should take action.
---@param value number
function Public.damage_entity_threshold(value)
    if value then
        this.damage_entity_threshold = value
    end

    return this.damage_entity_threshold
end

--- Defines what the limit should be set for each table before resetting it.
---@param value number
function Public.set_limit_per_table(value)
    if value then
        if value == 0 then
            this.limit = 0
        elseif value > 10 then
            this.limit = value
        end
    end

    return this.limit
end

--- Appends a new message to the scenario history tab in the admin panel.
---@param message string
function Public.append_scenario_history(player, entity, message)
    if not this.scenario_history then
        this.scenario_history = {}
    end
    if this.limit > 0 and #this.scenario_history > this.limit + 8000 then
        overflow(this.scenario_history)
    end
    local t = abs(floor((game.tick) / 60))
    local formatted = FancyTime.short_fancy_time(t)
    local str = '[' .. formatted .. '] ' .. message
    str = str .. ' at X:'
    str = str .. floor(entity.position.x)
    str = str .. ' Y:'
    str = str .. floor(entity.position.y)
    str = str .. ' '
    str = str .. 'surface:' .. player.surface.index
    increment(this.scenario_history, str)
    Server.log_antigrief_data('scenario', str)
end

--- Returns the table.
---@param key string|nil
function Public.get(key)
    if key then
        return this[key]
    else
        return this
    end
end

--- Change or add a value
---@param key any
---@param value any
---@return boolean|string|integer|table
function Public.set(key, value)
    if key and (value or value == false) then
        this[key] = value
        return this[key]
    elseif key then
        return this[key]
    else
        return this
    end
end

Event.on_init(on_init)
Event.on_nth_tick(60, flush_robot_mining_logs)
Event.add(de.on_player_mined_entity, on_player_mined_entity)
Event.add(de.on_entity_died, on_entity_died)
Event.add(de.on_built_entity, on_built_entity)
Event.add(de.on_gui_opened, on_gui_opened)
Event.add(de.on_marked_for_deconstruction, on_marked_for_deconstruction)
Event.add(de.on_pre_ghost_deconstructed, on_pre_ghost_deconstructed)
Event.add(de.on_player_deconstructed_area, on_player_deconstructed_area)
Event.add(de.on_marked_for_upgrade, on_marked_for_upgrade)
Event.add(de.on_cancelled_deconstruction, on_cancelled_deconstruction)
Event.add(de.on_player_ammo_inventory_changed, on_player_ammo_inventory_changed)
Event.add(de.on_player_built_tile, on_player_built_tile)
Event.add(de.on_pre_player_mined_item, on_pre_player_mined_item)
Event.add(de.on_player_used_capsule, on_player_used_capsule)
Event.add(de.on_player_cursor_stack_changed, on_player_cursor_stack_changed)
Event.add(de.on_player_cancelled_crafting, on_player_cancelled_crafting)
Event.add(de.on_player_joined_game, on_player_joined_game)
Event.add(de.on_permission_group_added, on_permission_group_added)
Event.add(de.on_permission_group_deleted, on_permission_group_deleted)
Event.add(de.on_permission_group_edited, on_permission_group_edited)
Event.add(de.on_permission_string_imported, on_permission_string_imported)
Event.add(de.on_console_command, on_console_command)
Event.add(de.on_console_chat, on_console_chat)
Event.add(de.on_player_muted, on_player_muted)
Event.add(de.on_player_unmuted, on_player_unmuted)
Event.add(de.on_robot_mined_entity, on_player_activity)
Event.add(de.on_robot_built_tile, on_player_activity)
Event.add(de.on_player_mined_tile, on_player_activity)
Event.add(de.on_blueprint_settings_pasted, on_player_activity)
Event.add(de.on_player_flushed_fluid, on_player_flushed_fluid)
Event.add(de.on_player_kicked, on_player_moderated)
Event.add(de.on_player_banned, on_player_moderated)
Event.add(de.on_player_unbanned, on_player_moderated)
Event.add(de.on_player_promoted, on_player_action)
Event.add(de.on_player_demoted, on_player_action)
Event.add(de.on_undo_applied, on_player_action)
Event.add(de.on_redo_applied, on_player_action)
Event.add(de.on_research_cancelled, on_player_action)
Event.add(de.on_player_created, on_player_created)
return Public
