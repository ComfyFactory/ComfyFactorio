-- by gerkiz for Comfy
local Event = require 'utils.event'
local Global = require 'utils.global'
local Gui = require 'utils.gui'
local Task = require 'utils.task_token'
local Server = require 'utils.server'
local Alert = require 'utils.alert'
local StatData = require 'utils.datastore.statistics'
local RPG = require 'modules.rpg.main'
local PlayerList = require 'utils.gui.player_list'
local ICW = require 'maps.mountain_fortress_v3.icw.table'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local Public = require 'maps.mountain_fortress_v3.table'

local dataset = 'mtn_v3_first_steps'
local dataset_dev = 'mtn_v3_first_steps_dev'
local old_dataset = 'scenario_settings'
local statistics_dataset = 'statistics'

local frame_name = Gui.uid_name()
local main_button_name = Gui.uid_name()
local close_button_name = Gui.uid_name()

local levels =
{
    { title = 'Rookie', steps = { { 'rocks', 10 }, { 'train', 1 }, { 'market', 1 }, { 'rpg', 1 } } },
    { title = 'Digger', steps = { { 'rocks', 100 }, { 'kills', 25 }, { 'rpg_levels', 15 } } },
    { title = 'Miner', steps = { { 'built', 50 }, { 'spells', 1 }, { 'coins', 1000 } } },
    { title = 'Fighter', steps = { { 'zones', 1 }, { 'kills', 250 } } },
    { title = 'Regular', steps = { { 'rounds', 2 }, { 'rocks', 1000 } }, tell_all = true },
    { title = 'Builder', steps = { { 'rpg_levels', 100 }, { 'built', 500 } } },
    { title = 'Raider', steps = { { 'zones', 5 }, { 'kills', 2500 } } },
    { title = 'Veteran', steps = { { 'rounds', 5 }, { 'rocks', 5000 } } },
    { title = 'Master', steps = { { 'goals', 3 }, { 'kills', 10000 } } },
    { title = 'Legend', steps = { { 'wins', 5 }, { 'rounds', 50 } }, tell_all = true }
}

local step_coins = 100
local step_xp = 200
local level_coins = 500
local round_seconds = 10 * 60
local afk_ticks = 5 * 3600
local save_ticks = 5 * 3600
local frame_width = 250
local new_player_delay = 20 * 60

local always_open = Gui.screen_to_bypass(frame_name)

local title_tags = {}
for _, level in ipairs(levels) do
    title_tags['[' .. level.title .. ']'] = true
end

local this =
{
    players = {},
    session = {},
    loading = {},
    changed = {},
    round = {}
}

Global.register(
    this,
    function (tbl)
        this = tbl
    end
)

local function has_other_window(player)
    if Public.is_objectives_open(player) then
        return true
    end
    local width = frame_width * player.display_scale
    for _, child in pairs(player.gui.screen.children) do
        if child.visible and not always_open[child.name] then
            local location = child.location
            if location and location.x < width then
                return true
            end
        end
    end
    return false
end

local function get_title(name)
    local data = this.players[name]
    local level = data and levels[data.level - 1]
    if level then
        return level.title, data.level - 1
    end
end

local function draw_frame(player, data)
    local session = this.session[player.name]
    session.shown = nil

    local old_frame = player.gui.left[frame_name]
    if old_frame and old_frame.valid then
        Gui.remove_data_recursively(old_frame)
        old_frame.destroy()
    end
    if data.small then
        return
    end

    local level = levels[data.level]
    local caption = { 'mtn_v3_player_ranks.button' }
    if level then
        caption = { 'mtn_v3_player_ranks.title', level.title }
    end
    local frame = player.gui.left.add({ type = 'frame', name = frame_name, caption = caption, direction = 'vertical' })
    frame.visible = not has_other_window(player)
    session.shown = frame.visible or nil
    frame.style.width = frame_width
    frame.style.horizontally_stretchable = false

    if level then
        for _, step in ipairs(level.steps) do
            local name, needed = step[1], step[2]
            local count = data.counts[name] or 0
            local done = count >= needed
            local tooltip = { 'mtn_v3_player_ranks.' .. name .. '_tooltip' }

            local row = frame.add({ type = 'flow', direction = 'horizontal' })
            local label = row.add({ type = 'label', caption = { 'mtn_v3_player_ranks.' .. name }, tooltip = tooltip })
            label.style.font = 'default-bold'
            local filler = row.add({ type = 'empty-widget' })
            filler.style.horizontally_stretchable = true
            local icon = done and '[img=utility/check_mark_green]' or '[img=utility/not_available]'
            local count_label = row.add({ type = 'label', caption = math.min(count, needed) .. '/' .. needed .. ' ' .. icon, tooltip = tooltip })
            if done then
                label.style.font_color = { r = 0.6, g = 0.6, b = 0.6 }
                count_label.style.font_color = { r = 0.6, g = 0.6, b = 0.6 }
            end
        end
        frame.add({ type = 'line' })
        frame.add({ type = 'label', caption = { 'mtn_v3_player_ranks.reward', level_coins } })
    else
        frame.add({ type = 'label', caption = { 'mtn_v3_player_ranks.top' } })
    end

    local close = frame.add({ type = 'button', name = close_button_name, caption = { 'mtn_v3_round.close' } })
    close.style.horizontally_stretchable = true
end

local function level_up(player, data)
    local level = levels[data.level]
    while level do
        for _, step in ipairs(level.steps) do
            local count = data.counts[step[1]] or 0
            if count < step[2] then
                return
            end
        end

        local inserted = player.insert({ name = 'coin', count = level_coins })
        if inserted < level_coins then
            player.physical_surface.spill_item_stack({ position = player.physical_position, stack = { name = 'coin', count = level_coins - inserted }, enable_looted = true })
        end
        StatData.get_data(player):increase('coins', level_coins)
        RPG.count_coins('player_ranks', level_coins, player)

        Alert.alert_player(player, 15, { 'mtn_v3_player_ranks.level_done', data.level, level.title, level_coins }, nil, nil, nil, 'personal')
        if level.tell_all then
            game.print({ 'mtn_v3_player_ranks.level_done_all', player.name, data.level, level.title })
        end
        data.level = data.level + 1

        local title = '[' .. level.title .. ']'
        if player.tag ~= title and (player.tag == '' or title_tags[player.tag]) then
            player.tag = title
        end

        this.save_soon = true
        level = levels[data.level]
        if not level then
            data.small = true
        end
    end
end

local function add_count(player, name, amount)
    local data = this.players[player.name]
    if not data or amount <= 0 then
        return
    end

    local before = data.counts[name] or 0
    local after = before + amount
    data.counts[name] = after
    this.changed[player.name] = true

    local level = levels[data.level]
    if not level then
        return
    end
    for _, step in ipairs(level.steps) do
        if step[1] == name and before < step[2] then
            local session = this.session[player.name]
            session.redraw = true
            if after >= step[2] then
                local inserted = player.insert({ name = 'coin', count = step_coins })
                if inserted < step_coins then
                    player.physical_surface.spill_item_stack({ position = player.physical_position, stack = { name = 'coin', count = step_coins - inserted }, enable_looted = true })
                end
                StatData.get_data(player):increase('coins', step_coins)
                RPG.count_coins('player_ranks', step_coins, player)
                RPG.gain_xp(player, step_xp, false, false, 'player_ranks')
                player.play_sound({ path = 'utility/achievement_unlocked', volume_modifier = 0.6 })
                this.save_soon = true
                level_up(player, data)
            end
            return
        end
    end
end

local function start_player(player, saved, known)
    local name = player.name
    local session = this.session[name]
    session.synced = true

    local data = this.players[name]
    if not data then
        data = { level = known and 2 or 1, counts = {}, small = known or nil }
        if type(saved) == 'table' then
            data.small = saved.small
        end
        this.players[name] = data
    end

    if type(saved) == 'table' then
        data.level = math.max(data.level, tonumber(saved.level) or 1)
        if type(saved.counts) == 'table' then
            for count_name, count in pairs(saved.counts) do
                data.counts[count_name] = math.max(data.counts[count_name] or 0, tonumber(count) or 0)
            end
        end
        data.round = data.round or saved.round
        data.won = data.won or saved.won
    end
    this.loading[name] = nil
    this.changed[name] = true

    session.redraw = true
    session.rpg_level = nil
    session.rpg_spent = nil

    level_up(player, data)

    local level = levels[data.level - 1]
    if level then
        local title = '[' .. level.title .. ']'
        if player.tag ~= title and (player.tag == '' or title_tags[player.tag]) then
            player.tag = title
        end
    end

    if not player.connected then
        this.save_soon = true
    end
end

local statistics_token =
    Task.register(
        function (event_data)
            local name = event_data.key
            local player = game.get_player(name)
            if not player or not player.valid or not this.loading[name] then
                return
            end
            start_player(player, nil, event_data.value ~= nil)
        end
    )

local old_token =
    Task.register(
        function (event_data)
            local all = type(event_data.value) == 'table' and event_data.value or {}
            for name, state in pairs(this.loading) do
                if state == 'old' then
                    local player = game.get_player(name)
                    if not player or not player.valid then
                        this.loading[name] = nil
                    elseif all[name] or this.players[name] then
                        start_player(player, all[name])
                    else
                        this.loading[name] = 'statistics'
                        Server.try_get_data(statistics_dataset, name, statistics_token)
                    end
                end
            end
        end
    )

local load_token =
    Task.register(
        function (event_data)
            local name = event_data.key
            if this.loading[name] ~= 'steps' then
                return
            end
            local player = game.get_player(name)
            if not player or not player.valid then
                this.loading[name] = nil
            elseif type(event_data.value) == 'table' then
                this.session[name].seen_saved = true
                start_player(player, event_data.value)
            else
                this.loading[name] = 'old'
                local server_name_matches = Server.check_server_name(Public.discord_name)
                local ranks_dataset = dataset_dev
                if server_name_matches then
                    ranks_dataset = dataset
                end
                Server.try_get_data(old_dataset, ranks_dataset, old_token)
            end
        end
    )

local save_token =
    Task.register(
        function (event_data)
            local name = event_data.key
            local data = this.players[name]
            local now = Server.get_current_time()
            if not data or not now or not this.changed[name] or this.loading[name] then
                return
            end

            local server_name_matches = Server.check_server_name(Public.discord_name)
            local ranks_dataset = dataset_dev
            if server_name_matches then
                ranks_dataset = dataset
            end
            local session = this.session[name]
            local saved = event_data.value
            if type(saved) == 'table' then
                data.level = math.max(data.level, tonumber(saved.level) or 1)
                if type(saved.counts) == 'table' then
                    for count_name, count in pairs(saved.counts) do
                        data.counts[count_name] = math.max(data.counts[count_name] or 0, tonumber(count) or 0)
                    end
                end
                data.round = data.round or saved.round
                data.won = data.won or saved.won
            elseif not session.synced then
                this.loading[name] = 'steps'
                Server.try_get_data(ranks_dataset, name, load_token)
                return
            elseif session.seen_saved then
                Server.output_script_data('Player ranks: saved data for ' .. name .. ' was empty, skipped the save.')
                return
            end

            session.synced = true
            session.seen_saved = true
            this.changed[name] = nil
            Server.set_data(
                ranks_dataset,
                name,
                {
                    level = data.level,
                    counts = data.counts,
                    round = data.round,
                    won = data.won,
                    small = data.small,
                    seen = now
                }
            )
        end
    )

local function on_player_joined_game(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local name = player.name
    local session = this.session[name]
    if not session then
        session = {}
        this.session[name] = session
    end

    local current_time = Server.get_current_time()
    if not current_time then
        start_player(player)
        session.synced = nil
        return
    end

    session.synced = nil
    this.loading[name] = 'steps'
    local server_name_matches = Server.check_server_name(Public.discord_name)
    if server_name_matches then
        Server.try_get_data(dataset, name, load_token)
    else
        Server.try_get_data(dataset_dev, name, load_token)
    end
end

local function on_player_left_game(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local name = player.name
    if not this.players[name] then
        return
    end

    this.changed[name] = true
    local current_time = Server.get_current_time()
    if not current_time or this.loading[name] then
        return
    end

    local server_name_matches = Server.check_server_name(Public.discord_name)
    if server_name_matches then
        Server.try_get_data(dataset, name, save_token)
    else
        Server.try_get_data(dataset_dev, name, save_token)
    end
end

local function on_pre_player_mined_item(event)
    local player = game.get_player(event.player_index)
    local entity = event.entity
    if not player or not player.valid or not entity or not entity.valid then
        return
    end
    if entity.type == 'simple-entity' or entity.type == 'simple-entity-with-owner' or entity.type == 'tree' then
        add_count(player, 'rocks', 1)
    end
end

local function on_built_entity(event)
    local player = game.get_player(event.player_index)
    local entity = event.entity
    if not player or not player.valid or not entity or not entity.valid then
        return
    end
    if entity.type ~= 'entity-ghost' and entity.type ~= 'tile-ghost' then
        add_count(player, 'built', 1)
    end
end

local function on_entity_died(event)
    local cause = event.cause
    local entity = event.entity
    if not cause or not cause.valid or not entity or not entity.valid then
        return
    end
    if entity.force.name == 'neutral' or entity.force == cause.force then
        return
    end

    local player
    if cause.type == 'character' then
        player = cause.player
    elseif cause.type == 'car' or cause.type == 'spider-vehicle' then
        local driver = cause.get_driver()
        if driver and driver.valid then
            if driver.object_name == 'LuaPlayer' then
                player = driver
            else
                player = driver.player
            end
        end
    end
    if player and player.valid then
        add_count(player, 'kills', 1)
    end
end

local function on_market_item_purchased(event)
    if not event.player_index then
        return
    end
    local player = game.get_player(event.player_index)
    if player and player.valid then
        add_count(player, 'market', 1)
        add_count(player, 'coins', math.floor(event.cost or 0))
    end
end

local function on_spell_cast_success(event)
    local player = game.get_player(event.player_index)
    if player and player.valid then
        add_count(player, 'spells', 1)
    end
end

local function on_game_reset()
    this.round = { id = Server.get_current_time() or game.tick }
    this.save_soon = true
end

local function check_players()
    local task_done = Public.is_task_done()
    if not task_done then
        return
    end

    if not this.round.id then
        this.round = { id = Server.get_current_time() or game.tick }
        this.save_soon = true
    end

    local round = this.round
    local stateful = Public.get_stateful()
    local breached_wall = Public.get('breached_wall')
    local game_won = Public.get('game_won')

    local zone = breached_wall or 1
    local new_zones = 0
    if round.zone and zone > round.zone then
        new_zones = zone - round.zone
    end
    round.zone = zone

    local goals = stateful and stateful.objectives_completed_count or 0
    local new_goals = 0
    if round.goals and goals > round.goals then
        new_goals = goals - round.goals
    end
    round.goals = goals

    for _, player in pairs(game.connected_players) do
        local data = this.players[player.name]
        if not data or this.loading[player.name] then
            goto continue
        end

        local session = this.session[player.name]
        if session.round ~= round.id then
            session.round = round.id
            session.seconds = 0
            session.rpg_level = nil
            session.rpg_spent = nil
        end

        if player.afk_time < afk_ticks then
            session.seconds = session.seconds + 1
            add_count(player, 'seconds', 1)
        end

        if data.round ~= round.id and session.seconds >= round_seconds then
            data.round = round.id
            add_count(player, 'rounds', 1)
        end

        if game_won and data.round == round.id and data.won ~= round.id then
            data.won = round.id
            add_count(player, 'wins', 1)
        end

        local rpg_t = RPG.get_value_from_player(player.index)
        if rpg_t and rpg_t.strength then
            local old_spent = session.rpg_spent
            local spent = rpg_t.strength + rpg_t.magicka + rpg_t.dexterity + rpg_t.vitality
            session.rpg_spent = spent
            if old_spent then
                add_count(player, 'rpg', spent - old_spent)
            end

            local old_level = session.rpg_level
            local rpg_level = rpg_t.level
            session.rpg_level = rpg_level
            if old_level then
                add_count(player, 'rpg_levels', rpg_level - old_level)
            end
        end

        if (data.counts.train or 0) == 0 and player.character then
            local wagons = ICW.get('wagons')
            for _, wagon in pairs(wagons or {}) do
                local inside, entity = wagon.surface, wagon.entity
                if inside and inside.valid and entity and entity.valid and player.physical_surface == inside then
                    if inside ~= entity.surface or Orient.is_interior(player.physical_position) then
                        add_count(player, 'train', 1)
                    end
                    break
                end
            end
        end

        add_count(player, 'zones', new_zones)
        add_count(player, 'goals', new_goals)

        local level = levels[data.level - 1]
        if level then
            local title = '[' .. level.title .. ']'
            if player.tag ~= title and (player.tag == '' or title_tags[player.tag]) then
                player.tag = title
            end
        end

        ::continue::
    end
end

local function update_frames()
    local task_done = Public.is_task_done()
    if not task_done then
        return
    end

    for _, player in pairs(game.connected_players) do
        local data = this.players[player.name]
        if not data then
            goto continue
        end

        local session = this.session[player.name]
        local flow = player.gui.top
        local mod_gui_top_frame = Gui.get_mod_gui_top_frame()
        if mod_gui_top_frame then
            flow = Gui.get_button_flow(player) or flow
        end

        local button = flow[main_button_name]
        if not button or not button.valid then
            local index
            local ghost = flow[Public.spectate_button_name]
            if ghost and ghost.valid then
                index = ghost.get_index_in_parent() + 1
            end
            button =
                flow.add(
                    {
                        type = 'sprite-button',
                        name = main_button_name,
                        sprite = 'utility/bookmark',
                        style = Gui.button_style,
                        index = index
                    }
                )
            button.style.minimal_height = 36
            button.style.maximal_height = 36
            button.style.minimal_width = 40
            button.style.padding = -2
        end

        if session.redraw then
            local now_line = { 'mtn_v3_player_ranks.now_none' }
            local title, rank = get_title(player.name)
            if title then
                now_line = { 'mtn_v3_player_ranks.now', title, rank, #levels }
            end

            local next_line = { 'mtn_v3_player_ranks.top' }
            local level = levels[data.level]
            if level then
                local steps_done = 0
                for _, step in ipairs(level.steps) do
                    local count = data.counts[step[1]] or 0
                    if count >= step[2] then
                        steps_done = steps_done + 1
                    end
                end
                next_line = { 'mtn_v3_player_ranks.next', level.title, steps_done, #level.steps }
            end

            button.number = rank
            button.tooltip = { '', { 'mtn_v3_player_ranks.button' }, '\n', now_line, '\n', next_line, '\n', { 'mtn_v3_player_ranks.click' } }
        end

        local frame = player.gui.left[frame_name]
        if session.redraw or (not data.small and not (frame and frame.valid)) then
            session.redraw = false
            draw_frame(player, data)
            frame = player.gui.left[frame_name]
        end

        if frame and frame.valid then
            local visible = button.visible
            if Public.is_in_cutscene(player) or has_other_window(player) then
                visible = false
            elseif player.online_time < new_player_delay and not session.opened then
                visible = false
            end
            if frame.visible ~= visible then
                frame.visible = visible
            end
            session.shown = visible or nil
        end

        ::continue::
    end
end

local function check_save()
    local last_save = this.last_save or 0
    if not this.save_soon and game.tick - last_save < save_ticks then
        return
    end

    this.save_soon = false
    this.last_save = game.tick
    local current_time = Server.get_current_time()
    if not current_time then
        return
    end

    local server_name_matches = Server.check_server_name(Public.discord_name)
    for name in pairs(this.changed) do
        if not this.players[name] then
            this.changed[name] = nil
        elseif not this.loading[name] then
            if server_name_matches then
                Server.try_get_data(dataset, name, save_token)
            else
                Server.try_get_data(dataset_dev, name, save_token)
            end
        end
    end
end

local function close_for_other_window(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end
    local data = this.players[player.name]
    if not data then
        return
    end

    local session = this.session[player.name]
    if session.shown and has_other_window(player) then
        data.small = true
        session.opened = nil
        this.changed[player.name] = true
        draw_frame(player, data)
    end
end

Gui.on_click(main_button_name,
    function (event)
        local player = event.player
        local data = this.players[player.name]
        if not data or Public.is_in_cutscene(player) then
            return
        end

        local session = this.session[player.name]
        local frame = player.gui.left[frame_name]
        if frame and frame.valid and frame.visible then
            data.small = true
            session.opened = nil
        else
            if has_other_window(player) then
                Gui.clear_all_active_frames(player)
            end
            data.small = nil
            session.opened = true
        end
        this.changed[player.name] = true
        draw_frame(player, data)
    end
)
Gui.on_click(close_button_name,
    function (event)
        local player = event.player
        local data = this.players[player.name]
        if not data then
            return
        end

        data.small = true
        this.session[player.name].opened = nil
        this.changed[player.name] = true
        draw_frame(player, data)
    end
)

PlayerList.set_title_func(get_title)

Event.add(defines.events.on_gui_click, close_for_other_window)
Event.add(defines.events.on_player_joined_game, on_player_joined_game)
Event.add(defines.events.on_player_left_game, on_player_left_game)
Event.add(defines.events.on_pre_player_mined_item, on_pre_player_mined_item)
Event.add(defines.events.on_built_entity, on_built_entity)
Event.add(defines.events.on_entity_died, on_entity_died)
Event.add(Public.events.on_market_item_purchased, on_market_item_purchased)
Event.add(ServerCommands.events.on_spell_cast_success, on_spell_cast_success)
Event.add(ServerCommands.events.on_game_reset, on_game_reset)
Event.on_nth_tick(60, check_players)
Event.on_nth_tick(10, update_frames)
Event.on_nth_tick(600, check_save)

return Public
