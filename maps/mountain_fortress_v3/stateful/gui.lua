local Event = require 'utils.event'
local SpamProtection = require 'utils.spam_protection'
local Public = require 'maps.mountain_fortress_v3.table'
local Alert = require 'utils.alert'
local Stateful = require 'maps.mountain_fortress_v3.stateful.table'
local Gui = require 'utils.gui'
local WD = require 'modules.wave_defense.table'
local Collapse = require 'modules.collapse'
local Task = require 'utils.task_token'
local Core = require 'utils.core'
local Server = require 'utils.server'
local LinkedChests = require 'maps.mountain_fortress_v3.icw.linked_chests'
local Discord = require 'utils.discord'
local format_number = require 'util'.format_number
local Explosives = require 'modules.explosives'
local StatefulFunctions = require 'maps.mountain_fortress_v3.stateful.functions'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local BiterHealthBooster = require 'modules.biter_health_booster_v2'
local Math = require 'utils.math.math'

local zone_settings = Public.zone_settings
local send_ping_to_channel = Discord.channel_names.mtn_channel
local main_button_name = Gui.uid_name()
local main_frame_name = Gui.uid_name()
local boss_frame_name = Gui.uid_name()
local close_button = Gui.uid_name()
local close_buffs_window_name = Gui.uid_name()
local buffs_window_name = Gui.uid_name()
local on_click_buff_name = Gui.uid_name()
local on_click_permanent_buff_name = Gui.uid_name()
local close_permanent_buffs_window_name = Gui.uid_name()
local permanent_buff_window_name = Gui.uid_name()

local main_frame

Public.stateful_main_button_name = main_button_name

local function create_particles(surface, name, position, amount, cause_position)
    local d1 = (-100 + Math.random(0, 200)) * 0.0004
    local d2 = (-100 + Math.random(0, 200)) * 0.0004

    name = name or 'leaf-particle'

    if cause_position then
        d1 = (cause_position.x - position.x) * 0.025
        d2 = (cause_position.y - position.y) * 0.025
    end

    for _ = 1, amount, 1 do
        local m = Math.random(4, 10)
        local m2 = m * 0.005

        surface.create_particle(
            {
                name = name,
                position = position,
                frame_speed = 1,
                vertical_speed = 0.130,
                height = 0,
                movement =
                {
                    (m2 - (Math.random(0, m) * 0.01)) + d1,
                    (m2 - (Math.random(0, m) * 0.01)) + d2
                }
            }
        )
    end
end

local spread_particles_token =
    Task.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end
            local particle = event.particle

            create_particles(player.physical_surface, particle, player.physical_position, 128)
        end
    )

local function pretty_format(input)
    local action = string.gsub(input, '-', ' ')
    local result = string.upper(string.sub(action, 1, 1)) .. string.sub(action, 2)
    return result
end

local function notify_won_to_discord(buff)
    if not buff then
        return error('Buff is required when sending message to discord.', 2)
    end
    local server_name_matches = Server.check_server_name(Public.discord_name)

    local stateful = Public.get_stateful()

    local wave = WD.get_wave()
    local threat = WD.get('threat')
    local collapse_speed = Collapse.get_speed()
    local collapse_amount = Collapse.get_amount()
    local date = Server.get_start_time()
    game.server_save('Complete_Mtn_v3_' .. tostring(date) .. '_wave' .. tostring(wave))

    local time_played = Core.format_time(game.ticks_played)
    local total_players = #game.players
    local total_connected_players = #game.connected_players
    local pickaxe_upgrades = Public.pickaxe_upgrades
    local upgrades = Public.get('upgrades')
    local pick_tier = pickaxe_upgrades[upgrades.pickaxe_tier]


    local text =
    {
        title = 'Game won!',
        description = 'Game statistics from the game is below',
        color = 'success',
        fields =
        {
            {
                title = 'Time played:',
                description = time_played,
                inline = 'false'
            },
            {
                title = 'Current season:',
                description = stateful.season,
                inline = 'false'
            },
            {
                title = 'Rounds survived:',
                description = stateful.rounds_survived,
                inline = 'false'
            },
            {
                title = 'Current winning streak:',
                description = stateful.current_streak,
                inline = 'false'
            },
            {
                title = 'Highest wave:',
                description = format_number(wave, true),
                inline = 'false'
            },
            {
                title = 'Total connected players:',
                description = total_players,
                inline = 'false'
            },
            {
                title = 'Threat:',
                description = format_number(threat, true),
                inline = 'false'
            },
            {
                title = 'Pickaxe Upgrade:',
                description = pick_tier .. ' (' .. upgrades.pickaxe_tier .. ')',
                inline = 'false'
            },
            {
                title = 'Collapse Speed:',
                description = collapse_speed,
                inline = 'false'
            },
            {
                title = 'Collapse Amount:',
                description = collapse_amount,
                inline = 'false'
            },
            {
                title = 'Connected players:',
                description = total_connected_players,
                inline = 'false'
            },
            {
                title = 'Buff granted:',
                description = buff.discord,
                inline = 'false'
            }
        }
    }
    if server_name_matches then
        Server.to_discord_named_parsed_embed(send_ping_to_channel, text)
    else
        Server.to_discord_embed_parsed(text)
    end

    Public.save_round_mvps()

    Alert.alert_all_players(100, { 'mtn_v3_round.buff_granted', { '?', { 'mtn_v3_buffs.' .. buff.name .. '_description' }, buff.discord } }, nil, nil, nil, 'global')
    Alert.alert_all_players(100, { 'mtn_v3_round.buff_granted', { '?', { 'mtn_v3_buffs.' .. buff.name .. '_description' }, buff.discord } }, nil, nil, nil, 'global')
    Alert.alert_all_players(100, { 'mtn_v3_round.buff_granted', { '?', { 'mtn_v3_buffs.' .. buff.name .. '_description' }, buff.discord } }, nil, nil, nil, 'global')
end

local function clear_all_frames()
    Core.iter_players(
        function (player)
            local b_frame = player.gui.left[boss_frame_name]
            if b_frame then
                Gui.remove_data_recursively(b_frame)
                b_frame.destroy()
            end

            local frame = player.gui.left[main_frame_name]
            if frame then
                Gui.remove_data_recursively(frame)
                frame.destroy()
            end
        end
    )
end

local function refresh_frames()
    Core.iter_connected_players(
        function (player)
            local frame = player.gui.left[main_frame_name]
            if frame and frame.valid then
                Gui.remove_data_recursively(frame)
                frame.destroy()
                main_frame(player)
            else
                main_frame(player)
            end
        end
    )
end

local warn_player_sound_token =
    Task.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end
            local particle = event.particle

            player.play_sound { path = 'utility/scenario_message', volume_modifier = 0.75 }

            create_particles(player.physical_surface, particle, player.physical_position, 128)
        end
    )

local function create_button(player)
    if Gui.get_mod_gui_top_frame() then
        local b =
            Gui.add_mod_button(
                player,
                {
                    type = 'sprite-button',
                    name = main_button_name,
                    sprite = 'utility/custom_tag_icon',
                    tooltip = { 'mtn_v3_round.objectives_tooltip' },
                    style = Gui.button_style
                }
            )
        if b then
            b.style.font_color = { 165, 165, 165 }
            b.style.font = 'default-semibold'
            b.style.minimal_height = 36
            b.style.maximal_height = 36
            b.style.minimal_width = 40
            b.style.padding = -2
        end
    else
        local b =
            player.gui.top.add(
                {
                    type = 'sprite-button',
                    name = main_button_name,
                    sprite = 'utility/custom_tag_icon',
                    tooltip = { 'mtn_v3_round.objectives_tooltip' },
                    style = Gui.button_style
                }
            )
        b.style.minimal_height = 38
        b.style.maximal_height = 38
    end
end

local function create_input_element(frame, type, value, items, index, tooltip, custom_space)
    if type == 'slider' then
        return frame.add({ type = 'slider', value = value, minimum_value = 0, maximum_value = 1 })
    end
    if type == 'boolean' then
        return frame.add({ type = 'checkbox', state = value })
    end
    if type == 'label' then
        local label = frame.add({ type = 'label', caption = value })
        label.style.font = 'default-listbox'
        label.tooltip = tooltip or ''
        if custom_space then
            label.style.minimal_height = custom_space
        end
        return label
    end
    if type == 'dropdown' then
        return frame.add({ type = 'drop-down', items = items, selected_index = index })
    end
    return frame.add({ type = 'text-box', text = value })
end

local function play_game_won()
    Explosives.disable(false)
    Core.iter_connected_players(
        function (player)
            Explosives.detonate_entity(player)
            player.play_sound { path = 'utility/game_won', volume_modifier = 0.75 }
            Task.set_timeout_in_ticks(10, spread_particles_token, { player_index = player.index, particle = 'iron-ore-particle' })
            Task.set_timeout_in_ticks(15, spread_particles_token, { player_index = player.index, particle = 'branch-particle' })
            Task.set_timeout_in_ticks(20, spread_particles_token, { player_index = player.index, particle = 'copper-ore-particle' })
            Task.set_timeout_in_ticks(25, spread_particles_token, { player_index = player.index, particle = 'branch-particle' })
            Task.set_timeout_in_ticks(30, spread_particles_token, { player_index = player.index, particle = 'stone-particle' })
            Task.set_timeout_in_ticks(35, spread_particles_token, { player_index = player.index, particle = 'branch-particle' })
            Task.set_timeout_in_ticks(40, spread_particles_token, { player_index = player.index, particle = 'coal-particle' })
            Task.set_timeout_in_ticks(45, spread_particles_token, { player_index = player.index, particle = 'branch-particle' })
        end
    )
end

local function play_achievement_unlocked()
    Core.iter_connected_players(
        function (player)
            player.play_sound { path = 'utility/tutorial_notice', volume_modifier = 0.75 }
            Task.set_timeout_in_ticks(10, spread_particles_token, { player_index = player.index, particle = 'iron-ore-particle' })
            Task.set_timeout_in_ticks(15, spread_particles_token, { player_index = player.index, particle = 'branch-particle' })
            Task.set_timeout_in_ticks(20, spread_particles_token, { player_index = player.index, particle = 'copper-ore-particle' })
            Task.set_timeout_in_ticks(25, spread_particles_token, { player_index = player.index, particle = 'branch-particle' })
            Task.set_timeout_in_ticks(30, spread_particles_token, { player_index = player.index, particle = 'stone-particle' })
            Task.set_timeout_in_ticks(35, spread_particles_token, { player_index = player.index, particle = 'branch-particle' })
            Task.set_timeout_in_ticks(40, spread_particles_token, { player_index = player.index, particle = 'coal-particle' })
            Task.set_timeout_in_ticks(45, spread_particles_token, { player_index = player.index, particle = 'branch-particle' })
        end
    )
end

local function alert_players_sound()
    Core.iter_connected_players(
        function (player)
            Task.set_timeout_in_ticks(10, warn_player_sound_token, { player_index = player.index, particle = 'iron-ore-particle' })
            Task.set_timeout_in_ticks(20, warn_player_sound_token, { player_index = player.index, particle = 'branch-particle' })
            Task.set_timeout_in_ticks(30, warn_player_sound_token, { player_index = player.index, particle = 'copper-ore-particle' })
            Task.set_timeout_in_ticks(40, warn_player_sound_token, { player_index = player.index, particle = 'branch-particle' })
            Task.set_timeout_in_ticks(50, warn_player_sound_token, { player_index = player.index, particle = 'stone-particle' })
            Task.set_timeout_in_ticks(60, warn_player_sound_token, { player_index = player.index, particle = 'branch-particle' })
            Task.set_timeout_in_ticks(70, warn_player_sound_token, { player_index = player.index, particle = 'coal-particle' })
            Task.set_timeout_in_ticks(80, warn_player_sound_token, { player_index = player.index, particle = 'branch-particle' })
        end
    )
end

local function spacer(frame)
    local flow = frame.add({ type = 'flow' })
    flow.style.minimal_height = 2
end

local function objective_frames(player, stateful, player_frame, objective, data)
    local objective_name = objective.name
    if objective_name == 'supplies' or objective_name == 'single_item' then
        local supplies = stateful.objectives.supplies
        local tbl = player_frame.add { type = 'table', column_count = 2 }
        tbl.style.horizontally_stretchable = true
        local left_flow = tbl.add({ type = 'flow' })
        left_flow.style.horizontal_align = 'left'
        left_flow.style.horizontally_stretchable = true

        if objective_name == 'single_item' then
            left_flow.add({ type = 'label', caption = { 'stateful.production_single' }, tooltip = { 'stateful.production_tooltip' } })
        else
            left_flow.add({ type = 'label', caption = { 'stateful.production' }, tooltip = { 'stateful.production_tooltip' } })
        end
        player_frame.add({ type = 'line', direction = 'vertical' })
        local right_flow = tbl.add({ type = 'flow' })
        right_flow.style.horizontal_align = 'right'
        right_flow.style.horizontally_stretchable = true

        if objective_name == 'single_item' then
            if stateful.objectives_completed.single_item then
                data.single_item_complete = right_flow.add({ type = 'label', caption = ' [img=utility/check_mark_green]', tooltip = { 'stateful.tooltip_completed' } })
            else
                data.single_item_complete = right_flow.add({ type = 'label', caption = ' [img=utility/not_available]', tooltip = { 'stateful.tooltip_not_completed' } })
            end
        else
            if stateful.objectives_completed.supplies then
                data.supply_completed = right_flow.add({ type = 'label', caption = ' [img=utility/check_mark_green]', tooltip = { 'stateful.tooltip_completed' } })
            else
                data.supply_completed = right_flow.add({ type = 'label', caption = ' [img=utility/not_available]', tooltip = { 'stateful.tooltip_not_completed' } })
            end
        end

        if not data.supply then
            data.supply = {}
        end

        local flow = player_frame.add({ type = 'flow' })
        local item_table = flow.add({ type = 'table', name = 'item_table', column_count = 3 })
        if objective_name ~= 'single_item' then
            local c1 = item_table.add({ type = 'sprite-button', name = supplies[1].name, sprite = 'item/' .. supplies[1].name, enabled = false, number = supplies[1].count, quality = supplies[1].quality })
            c1.quality = supplies[1].quality
            local c2 = item_table.add({ type = 'sprite-button', name = supplies[2].name, sprite = 'item/' .. supplies[2].name, enabled = false, number = supplies[2].count, quality = supplies[2].quality })
            c2.quality = supplies[2].quality
            local c3 = item_table.add({ type = 'sprite-button', name = supplies[3].name, sprite = 'item/' .. supplies[3].name, enabled = false, number = supplies[3].count, quality = supplies[3].quality })
            c3.quality = supplies[3].quality
            data.supply[#data.supply + 1] = c1
            data.supply[#data.supply + 1] = c2
            data.supply[#data.supply + 1] = c3
        else
            local single_item = stateful.objectives.single_item
            local c = item_table.add({ type = 'sprite-button', name = single_item.name, sprite = 'item/' .. single_item.name, enabled = false, number = single_item.count, quality = single_item.quality })
            c.quality = single_item.quality

            data.single_item = c
        end

        return
    end

    local callback = Task.get(objective.token)

    local _, objective_locale_left, objective_locale_right, tooltip_left, tooltip_right = callback(player)

    local tbl = player_frame.add { type = 'table', column_count = 2 }
    tbl.style.horizontally_stretchable = true
    local left_flow = tbl.add({ type = 'flow' })
    left_flow.style.horizontal_align = 'left'
    left_flow.style.horizontally_stretchable = true

    left_flow.add({ type = 'label', caption = objective_locale_left, tooltip = tooltip_left })
    local right_flow = tbl.add({ type = 'flow' })
    right_flow.style.horizontal_align = 'right'
    right_flow.style.horizontally_stretchable = true

    local objective_locale_right_label = right_flow.add({ type = 'label', caption = objective_locale_right, tooltip = tooltip_right })
    data.random_objectives[#data.random_objectives + 1] = { name = objective_name, frame = objective_locale_right_label }
end

local function render_buff_collection(parent_pane, buffs_source, buffs_collected_source)
    local function create_section_header(parent, caption)
        local label = parent.add({ type = 'label', caption = caption })
        local style = label.style
        style.font = 'default-semibold'
        style.padding = 0
        style.horizontal_align = 'left'
        style.font_color = { 0.55, 0.55, 0.99 }
        return label
    end

    local function format_force_buff_text(name, count)
        local display_name = { '?', { 'mtn_v3_buffs.' .. name .. '_stat' }, Stateful.buff_to_string[name] or name }
        local flat_value_buffs =
        {
            xp_level = true,
            xp_bonus = true,
            character_health_bonus = true,
            character_inventory_slots_bonus = true,
            character_build_distance_bonus = true
        }

        if flat_value_buffs[name] then
            return { 'mtn_v3_buffs.stat_value', display_name, count }
        else
            return { 'mtn_v3_buffs.stat_percent', display_name, count * 100 }
        end
    end

    local function format_starting_item_text(item_name, count, quality)
        if quality then
            return { '', '[font=default-large] [item=' .. item_name .. ',quality=' .. quality .. '][/font]: [font=default-bold]', { 'quality-name.' .. quality }, '[/font]\n' }
        end
        return '[font=default-large] [item=' .. item_name .. '][/font]: [font=default-bold]' .. count .. '[/font]\n'
    end

    local function format_custom_buff_text(name, count)
        local text_to_place = count or { 'mtn_v3_buffs.unlocked' }
        return { 'mtn_v3_buffs.stat_value', name, text_to_place }
    end

    create_section_header(parent_pane, { 'mtn_v3_round.starting_items' })
    local starting_grid = parent_pane.add({ type = 'table', column_count = 8 })
    parent_pane.add({ type = 'line' })

    create_section_header(parent_pane, { 'mtn_v3_round.force_buffs' })
    local force_grid = parent_pane.add({ type = 'table', column_count = 2 })
    parent_pane.add({ type = 'line' })

    create_section_header(parent_pane, { 'mtn_v3_round.custom_buffs' })
    local custom_grid = parent_pane.add({ type = 'table', column_count = 2 })

    if not (buffs_source and next(buffs_source) and buffs_collected_source and next(buffs_collected_source)) then
        return
    end

    if buffs_collected_source.starting_items then
        for item_name, item_data in pairs(buffs_collected_source.starting_items) do
            local text = format_starting_item_text(item_name, item_data.count, item_data.quality)
            create_input_element(starting_grid, 'label', text, nil, nil, { '?', { 'mtn_v3_buffs.' .. (item_data.buff_type or '') .. '_description' }, item_data.discord or '' }, 30)
        end
    end

    for name, buff_data in pairs(buffs_collected_source) do
        if name == 'starting_items' then
            goto continue
        end

        if type(buff_data.amount) ~= 'table' and buff_data.force then
            local text = format_force_buff_text(name, buff_data.count)
            create_input_element(force_grid, 'label', text, nil, nil, { '?', { 'mtn_v3_buffs.' .. name .. '_description' }, buff_data.discord or '' })
        elseif not buff_data.force then
            if buff_data.name then
                local text = format_custom_buff_text({ '?', { 'mtn_v3_buffs.' .. name }, buff_data.name }, buff_data.count)
                create_input_element(custom_grid, 'label', text, nil, nil, { '?', { 'mtn_v3_buffs.' .. name .. '_description' }, buff_data.discord or '' })
            else
                for _, buff in pairs(buff_data) do
                    local text = format_custom_buff_text(Stateful.localised_buff_name(buff, pretty_format(buff.name)), buff.count)
                    create_input_element(custom_grid, 'label', text, nil, nil, { '?', { 'mtn_v3_buffs.' .. buff.name .. '_description' }, buff.discord or '' })
                end
            end
        end

        ::continue::
    end
end

local function buff_window(player)
    local buff_frame_name, inside_table = Gui.add_main_frame_with_toolbar(player, 'center', buffs_window_name, nil, close_buffs_window_name, { 'mtn_v3_round.buffs_gathered' })
    if not buff_frame_name then
        return
    end
    if not inside_table then
        return
    end

    local stateful = Public.get_stateful()

    local inside_table_style = inside_table.style
    inside_table_style.width = 530

    local info_text = inside_table.add({ type = 'label', caption = { 'mtn_v3_round.round_buffs_description' } })
    local info_text_style = info_text.style
    info_text_style.font = 'heading-2'
    info_text_style.padding = 0
    info_text_style.left_padding = 10
    info_text_style.horizontal_align = 'left'
    info_text_style.vertical_align = 'bottom'
    info_text_style.font_color = { 0.55, 0.55, 0.99 }

    local buff_pane = inside_table.add({ type = 'scroll-pane' })
    local ns = buff_pane.style
    ns.vertically_squashable = true
    ns.bottom_padding = 5
    ns.left_padding = 5
    ns.right_padding = 5
    ns.top_padding = 5

    render_buff_collection(buff_pane, stateful.buffs, stateful.buffs_collected)

    player.opened = buff_frame_name
end

local function permanent_buff_window(player)
    local main_player_frame, inside_table = Gui.add_main_frame_with_toolbar(player, 'center', permanent_buff_window_name, nil, close_permanent_buffs_window_name, { 'mtn_v3_round.permanent_buffs' })
    if not main_player_frame then
        return
    end
    if not inside_table then
        return
    end

    local stateful = Public.get_stateful()

    local inside_table_style = inside_table.style
    inside_table_style.width = 530

    local info_text = inside_table.add({ type = 'label', caption = { 'mtn_v3_round.season_buffs_description' } })
    local info_text_style = info_text.style
    info_text_style.font = 'heading-2'
    info_text_style.padding = 0
    info_text_style.left_padding = 10
    info_text_style.horizontal_align = 'left'
    info_text_style.vertical_align = 'bottom'
    info_text_style.font_color = { 0.55, 0.55, 0.99 }

    local info_extra_text = inside_table.add({ type = 'label', caption = { 'mtn_v3_round.permanent_buffs_description' } })
    local info_extra_text_style = info_extra_text.style
    info_extra_text_style.font = 'heading-2'
    info_extra_text_style.padding = 0
    info_extra_text_style.left_padding = 10
    info_extra_text_style.horizontal_align = 'left'
    info_extra_text_style.vertical_align = 'bottom'
    info_extra_text_style.font_color = { 0.55, 0.55, 0.99 }

    local buff_pane = inside_table.add({ type = 'scroll-pane' })
    local ns = buff_pane.style
    ns.vertically_squashable = true
    ns.bottom_padding = 5
    ns.left_padding = 5
    ns.right_padding = 5
    ns.top_padding = 5

    render_buff_collection(buff_pane, stateful.permanent_buffs, stateful.permanent_buffs_collected)

    player.opened = main_player_frame
end


local function boss_frame(player, alert)
    local main_winning_frame = player.gui.left[main_frame_name]
    if main_winning_frame then
        Gui.remove_data_recursively(main_winning_frame)
        main_winning_frame.destroy()
    end
    local main_player_boss_frame = player.gui.left[boss_frame_name]
    if main_player_boss_frame then
        Gui.remove_data_recursively(main_player_boss_frame)
        main_player_boss_frame.destroy()
    end

    local data = {}

    local stateful = Public.get_stateful()
    local collection = stateful.collection
    if not collection then return end

    local frame = player.gui.left.add { type = 'frame', name = boss_frame_name, caption = { 'stateful.win_conditions' }, direction = 'vertical' }
    if not alert then
        frame.location = { x = 1, y = 45 }
    else
        frame.location = { x = 1, y = 123 }
    end
    frame.style.maximal_height = 500
    frame.style.minimal_width = 200
    frame.style.maximal_width = 400
    local season_tbl = frame.add { type = 'table', column_count = 2 }
    season_tbl.style.horizontally_stretchable = true

    local season_left_flow = season_tbl.add({ type = 'flow' })
    season_left_flow.style.horizontal_align = 'left'
    season_left_flow.style.horizontally_stretchable = true

    season_left_flow.add({ type = 'label', caption = { 'stateful.season' }, tooltip = { 'stateful.season_tooltip', stateful.time_to_reset } })
    frame.add({ type = 'line', direction = 'vertical' })
    local season_right_flow = season_tbl.add({ type = 'flow' })
    season_right_flow.style.horizontal_align = 'right'
    season_right_flow.style.horizontally_stretchable = true

    data.season_label = season_right_flow.add({ type = 'label', caption = stateful.season })

    spacer(frame)

    local rounds_survived_tbl = frame.add { type = 'table', column_count = 2 }
    rounds_survived_tbl.style.horizontally_stretchable = true

    local rounds_survived_left_flow = rounds_survived_tbl.add({ type = 'flow' })
    rounds_survived_left_flow.style.horizontal_align = 'left'
    rounds_survived_left_flow.style.horizontally_stretchable = true

    rounds_survived_left_flow.add({ type = 'label', caption = { 'stateful.rounds_survived' }, tooltip = { 'stateful.rounds_survived_tooltip' } })
    frame.add({ type = 'line', direction = 'vertical' })
    local rounds_survived_right_flow = rounds_survived_tbl.add({ type = 'flow' })
    rounds_survived_right_flow.style.horizontal_align = 'right'
    rounds_survived_right_flow.style.horizontally_stretchable = true

    data.rounds_survived_label = rounds_survived_right_flow.add({ type = 'label', caption = stateful.rounds_survived })
    spacer(frame)

    local current_streak_tbl = frame.add { type = 'table', column_count = 2 }
    current_streak_tbl.style.horizontally_stretchable = true

    local current_streak_flow = current_streak_tbl.add({ type = 'flow' })
    current_streak_flow.style.horizontal_align = 'left'
    current_streak_flow.style.horizontally_stretchable = true

    current_streak_flow.add({ type = 'label', caption = { 'stateful.current_streak' }, tooltip = { 'stateful.current_streak_tooltip' } })
    frame.add({ type = 'line', direction = 'vertical' })
    local current_streak_right_flow = current_streak_tbl.add({ type = 'flow' })
    current_streak_right_flow.style.horizontal_align = 'right'
    current_streak_right_flow.style.horizontally_stretchable = true

    data.current_streak_label = current_streak_right_flow.add({ type = 'label', caption = stateful.current_streak })
    spacer(frame)

    frame.add({ type = 'line' })

    spacer(frame)

    if not collection.game_won then
        local objective_tbl = frame.add { type = 'table', column_count = 2 }
        objective_tbl.style.horizontally_stretchable = true

        if collection.gather_time and collection.gather_time <= 0 then
            local survive_for_left_flow = objective_tbl.add({ type = 'flow' })
            survive_for_left_flow.style.horizontal_align = 'left'
            survive_for_left_flow.style.horizontally_stretchable = true

            survive_for_left_flow.add({ type = 'label', caption = { 'stateful.survive_for' } })
            frame.add({ type = 'line', direction = 'vertical' })
            local survive_for_right_flow = objective_tbl.add({ type = 'flow' })
            survive_for_right_flow.style.horizontal_align = 'right'
            survive_for_right_flow.style.horizontally_stretchable = true

            local survive_for_timer = Math.floor(collection.survive_for / 60 / 60) .. 'm'

            if collection.survive_for / 60 / 60 <= 1 then
                survive_for_timer = Math.floor(collection.survive_for / 60) .. 's'
            end

            if collection.survive_for <= 0 then
                data.survive_for = survive_for_right_flow.add({ type = 'label', caption = { 'stateful.won' } })
            else
                data.survive_for = survive_for_right_flow.add({ type = 'label', caption = survive_for_timer })
            end
        end
        -- new frame
        local biter_sprites_tbl = objective_tbl.add({ type = 'flow' })
        biter_sprites_tbl.style.horizontal_align = 'left'
        biter_sprites_tbl.style.horizontally_stretchable = true

        biter_sprites_tbl.add({ type = 'label', caption = { 'stateful.biter_sprites' } })
    else
        local objective_tbl = frame.add { type = 'table', column_count = 2 }
        objective_tbl.style.horizontally_stretchable = true

        local game_won_left_flow = objective_tbl.add({ type = 'flow' })
        game_won_left_flow.style.horizontal_align = 'left'
        game_won_left_flow.style.horizontally_stretchable = true

        game_won_left_flow.add({ type = 'label', caption = { 'stateful.game_won' } })
    end

    local close = frame.add({ type = 'button', name = close_button, caption = { 'mtn_v3_round.close' } })
    close.style.horizontally_stretchable = true
    Gui.set_data(frame, data)
end

local function refresh_boss_frame()
    Core.iter_connected_players(
        function (player)
            boss_frame(player)
        end
    )
end

main_frame = function (player)
    local main_player_frame = player.gui.left[main_frame_name]
    if main_player_frame then
        Gui.remove_data_recursively(main_player_frame)
        main_player_frame.destroy()
    end

    local data = {}

    local stateful = Public.get_stateful()
    local breached_wall = Public.get('breached_wall')
    breached_wall = breached_wall - 1

    local frame = player.gui.left.add { type = 'frame', name = main_frame_name, caption = { 'stateful.win_conditions' }, direction = 'vertical', tooltip = { 'stateful.win_conditions_tooltip' } }
    local top_offset = Gui.get_mod_gui_top_frame() and 67 or 45
    local viewport_height = player.display_resolution.height / player.display_scale
    frame.style.maximal_height = Math.min(700, Math.max(100, viewport_height - top_offset - 32))
    frame.style.minimal_width = 200
    frame.style.maximal_width = 400
    local outer_frame = frame
    frame = outer_frame.add { type = 'scroll-pane', direction = 'vertical', horizontal_scroll_policy = 'never', vertical_scroll_policy = 'auto' }
    frame.style.vertically_squashable = true
    frame.style.horizontally_stretchable = true
    local season_tbl = frame.add { type = 'table', column_count = 2 }
    season_tbl.style.horizontally_stretchable = true

    local season_left_flow = season_tbl.add({ type = 'flow' })
    season_left_flow.style.horizontal_align = 'left'
    season_left_flow.style.horizontally_stretchable = true

    season_left_flow.add({ type = 'label', caption = { 'stateful.season' }, tooltip = { 'stateful.season_tooltip', stateful.time_to_reset } })
    frame.add({ type = 'line', direction = 'vertical' })
    local season_right_flow = season_tbl.add({ type = 'flow' })
    season_right_flow.style.horizontal_align = 'right'
    season_right_flow.style.horizontally_stretchable = true

    data.season_label = season_right_flow.add({ type = 'label', caption = stateful.season })

    spacer(frame)

    local rounds_survived_tbl = frame.add { type = 'table', column_count = 2 }
    rounds_survived_tbl.style.horizontally_stretchable = true

    local rounds_survived_left_flow = rounds_survived_tbl.add({ type = 'flow' })
    rounds_survived_left_flow.style.horizontal_align = 'left'
    rounds_survived_left_flow.style.horizontally_stretchable = true

    rounds_survived_left_flow.add({ type = 'label', caption = { 'stateful.rounds_survived' }, tooltip = { 'stateful.rounds_survived_tooltip' } })
    frame.add({ type = 'line', direction = 'vertical' })
    local rounds_survived_right_flow = rounds_survived_tbl.add({ type = 'flow' })
    rounds_survived_right_flow.style.horizontal_align = 'right'
    rounds_survived_right_flow.style.horizontally_stretchable = true

    data.rounds_survived_label = rounds_survived_right_flow.add({ type = 'label', caption = stateful.rounds_survived })
    spacer(frame)

    local current_streak_tbl = frame.add { type = 'table', column_count = 2 }
    current_streak_tbl.style.horizontally_stretchable = true

    local current_streak_flow = current_streak_tbl.add({ type = 'flow' })
    current_streak_flow.style.horizontal_align = 'left'
    current_streak_flow.style.horizontally_stretchable = true

    current_streak_flow.add({ type = 'label', caption = { 'stateful.current_streak' }, tooltip = { 'stateful.current_streak_tooltip' } })
    frame.add({ type = 'line', direction = 'vertical' })
    local current_streak_right_flow = current_streak_tbl.add({ type = 'flow' })
    current_streak_right_flow.style.horizontal_align = 'right'
    current_streak_right_flow.style.horizontally_stretchable = true

    data.current_streak_label = current_streak_right_flow.add({ type = 'label', caption = stateful.current_streak })
    spacer(frame)

    frame.add({ type = 'line' })

    spacer(frame)

    if stateful.buffs and next(stateful.buffs) then
        local buff_tbl = frame.add { type = 'table', column_count = 2 }
        buff_tbl.style.horizontally_stretchable = true

        local buff_left_flow = buff_tbl.add({ type = 'flow' })
        buff_left_flow.style.horizontal_align = 'left'
        buff_left_flow.style.horizontally_stretchable = true

        local buff_right_flow = buff_tbl.add({ type = 'flow' })
        buff_right_flow.style.horizontal_align = 'right'
        buff_right_flow.style.horizontally_stretchable = true

        buff_right_flow.add({ name = on_click_buff_name, type = 'label', caption = '[img=utility/center]', tooltip = { 'stateful.buff_tooltip_click' } })

        local buff_label = buff_left_flow.add({ type = 'label', caption = { 'stateful.buffs' }, tooltip = { 'stateful.buff_tooltip' } })
        buff_label.style.single_line = false
        frame.add({ type = 'line', direction = 'vertical' })

        spacer(frame)

        frame.add({ type = 'line' })
    end

    spacer(frame)
    if stateful.permanent_buffs and next(stateful.permanent_buffs) then
        local permanent_buff_tbl = frame.add { type = 'table', column_count = 2 }
        permanent_buff_tbl.style.horizontally_stretchable = true

        local permanent_buff_left_flow = permanent_buff_tbl.add({ type = 'flow' })
        permanent_buff_left_flow.style.horizontal_align = 'left'
        permanent_buff_left_flow.style.horizontally_stretchable = true

        local permanent_buff_right_flow = permanent_buff_tbl.add({ type = 'flow' })
        permanent_buff_right_flow.style.horizontal_align = 'right'
        permanent_buff_right_flow.style.horizontally_stretchable = true

        permanent_buff_right_flow.add({ name = on_click_permanent_buff_name, type = 'label', caption = '[img=utility/center]', tooltip = { 'stateful.permanent_buff_tooltip_click' } })

        local permanent_buff_label = permanent_buff_left_flow.add({ type = 'label', caption = { 'stateful.permanent_buffs' }, tooltip = { 'stateful.permanent_buff_tooltip' } })
        permanent_buff_label.style.single_line = false
        frame.add({ type = 'line', direction = 'vertical' })

        spacer(frame)

        frame.add({ type = 'line' })
    end

    spacer(frame)

    if not stateful.zone1_all_done then
        local zone1_tbl = frame.add { type = 'table', column_count = 2 }
        zone1_tbl.style.horizontally_stretchable = true
        local zone1_left = zone1_tbl.add({ type = 'flow' })
        zone1_left.style.horizontal_align = 'left'
        zone1_left.style.horizontally_stretchable = true
        zone1_left.add({ type = 'label', caption = { 'stateful.zone1_steps' }, tooltip = { 'stateful.zone1_steps_tooltip' } })
        frame.add({ type = 'line', direction = 'vertical' })
        local zone1_right = zone1_tbl.add({ type = 'flow' })
        zone1_right.style.horizontal_align = 'right'
        zone1_right.style.horizontally_stretchable = true
        local zone1_done = 0
        if stateful.zone1_steps then
            if stateful.zone1_steps.mined then zone1_done = zone1_done + 1 end
            if stateful.zone1_steps.pickaxe then zone1_done = zone1_done + 1 end
            if stateful.zone1_steps.chest then zone1_done = zone1_done + 1 end
            if stateful.zone1_steps.wave then zone1_done = zone1_done + 1 end
        end
        data.zone1_label = zone1_right.add({ type = 'label', caption = zone1_done .. '/4 [img=utility/not_available]' })
        spacer(frame)

        local mined_tbl = frame.add { type = 'table', column_count = 2 }
        mined_tbl.style.horizontally_stretchable = true
        local mined_left = mined_tbl.add({ type = 'flow' })
        mined_left.style.horizontally_stretchable = true
        mined_left.add({ type = 'label', caption = { 'stateful.zone1_mined' } })
        frame.add({ type = 'line', direction = 'vertical' })
        local mined_right = mined_tbl.add({ type = 'flow' })
        mined_right.style.horizontal_align = 'right'
        mined_right.style.horizontally_stretchable = true
        local mined_now = stateful.zone1_mined or 0
        if stateful.zone1_steps and stateful.zone1_steps.mined then
            data.zone1_mined_label = mined_right.add({ type = 'label', caption = '2000/2000 [img=utility/check_mark_green]' })
        else
            data.zone1_mined_label = mined_right.add({ type = 'label', caption = mined_now .. '/2000 [img=utility/not_available]' })
        end

        local pick_tbl = frame.add { type = 'table', column_count = 2 }
        pick_tbl.style.horizontally_stretchable = true
        local pick_left = pick_tbl.add({ type = 'flow' })
        pick_left.style.horizontally_stretchable = true
        pick_left.add({ type = 'label', caption = { 'stateful.zone1_pickaxe' } })
        frame.add({ type = 'line', direction = 'vertical' })
        local pick_right = pick_tbl.add({ type = 'flow' })
        pick_right.style.horizontal_align = 'right'
        pick_right.style.horizontally_stretchable = true
        local pick_now = Public.get('upgrades') and Public.get('upgrades').pickaxe_tier or 1
        if stateful.zone1_steps and stateful.zone1_steps.pickaxe then
            data.zone1_pickaxe_label = pick_right.add({ type = 'label', caption = '2/2 [img=utility/check_mark_green]' })
        else
            data.zone1_pickaxe_label = pick_right.add({ type = 'label', caption = pick_now .. '/2 [img=utility/not_available]' })
        end

        local chest_tbl = frame.add { type = 'table', column_count = 2 }
        chest_tbl.style.horizontally_stretchable = true
        local chest_left = chest_tbl.add({ type = 'flow' })
        chest_left.style.horizontally_stretchable = true
        chest_left.add({ type = 'label', caption = { 'stateful.zone1_chest' } })
        frame.add({ type = 'line', direction = 'vertical' })
        local chest_right = chest_tbl.add({ type = 'flow' })
        chest_right.style.horizontal_align = 'right'
        chest_right.style.horizontally_stretchable = true
        local chest_now = Public.get('mystical_chest_completed') or 0
        if chest_now > 1 then
            chest_now = 1
        end
        if stateful.zone1_steps and stateful.zone1_steps.chest then
            data.zone1_chest_label = chest_right.add({ type = 'label', caption = '1/1 [img=utility/check_mark_green]' })
        else
            data.zone1_chest_label = chest_right.add({ type = 'label', caption = chest_now .. '/1 [img=utility/not_available]' })
        end

        local wave_tbl = frame.add { type = 'table', column_count = 2 }
        wave_tbl.style.horizontally_stretchable = true
        local wave_left = wave_tbl.add({ type = 'flow' })
        wave_left.style.horizontally_stretchable = true
        wave_left.add({ type = 'label', caption = { 'stateful.zone1_wave' } })
        frame.add({ type = 'line', direction = 'vertical' })
        local wave_right = wave_tbl.add({ type = 'flow' })
        wave_right.style.horizontal_align = 'right'
        wave_right.style.horizontally_stretchable = true
        local wave_now = WD.get_wave() or 0
        if wave_now > 100 then
            wave_now = 100
        end
        if stateful.zone1_steps and stateful.zone1_steps.wave then
            data.zone1_wave_label = wave_right.add({ type = 'label', caption = '100/100 [img=utility/check_mark_green]' })
        else
            data.zone1_wave_label = wave_right.add({ type = 'label', caption = wave_now .. '/100 [img=utility/not_available]' })
        end

        spacer(frame)
        frame.add({ type = 'line' })
        spacer(frame)
    end

    if stateful.last_zone_chapter and stateful.last_zone_chapter > 1 then
        local chapter_tbl = frame.add { type = 'table', column_count = 2 }
        chapter_tbl.style.horizontally_stretchable = true
        local chapter_left = chapter_tbl.add({ type = 'flow' })
        chapter_left.style.horizontally_stretchable = true
        chapter_left.add({ type = 'label', caption = { 'stateful.zone_chapter' }, tooltip = { 'stateful.zone_chapter_tooltip' } })
        frame.add({ type = 'line', direction = 'vertical' })
        local chapter_right = chapter_tbl.add({ type = 'flow' })
        chapter_right.style.horizontal_align = 'right'
        chapter_right.style.horizontally_stretchable = true
        data.zone_chapter_label = chapter_right.add({ type = 'label', caption = tostring(stateful.last_zone_chapter) })
        spacer(frame)
    end

    if stateful.objectives_completed.boss_time then
        local gather_objective_tbl = frame.add { type = 'table', column_count = 2 }
        gather_objective_tbl.style.horizontally_stretchable = true

        local gather_warning_flow = gather_objective_tbl.add({ type = 'flow' })
        gather_warning_flow.style.horizontal_align = 'left'
        gather_warning_flow.style.horizontally_stretchable = true

        gather_warning_flow.add({ type = 'label', caption = { 'stateful.gather' } })
        frame.add({ type = 'line', direction = 'vertical' })

        local objective_tbl = frame.add { type = 'table', column_count = 2 }
        objective_tbl.style.horizontally_stretchable = true

        local warn_timer_flow_left = objective_tbl.add({ type = 'flow' })
        warn_timer_flow_left.style.horizontal_align = 'left'
        warn_timer_flow_left.style.horizontally_stretchable = true

        warn_timer_flow_left.add({ type = 'label', caption = { 'stateful.warp' }, tooltip = { 'stateful.warp_tooltip' } })
        frame.add({ type = 'line', direction = 'vertical' })

        local warn_timer_flow_right = objective_tbl.add({ type = 'flow' })
        warn_timer_flow_right.style.horizontal_align = 'right'
        warn_timer_flow_right.style.horizontally_stretchable = true

        local time_left = { 'mtn_v3_round.minutes', Math.floor(stateful.collection.gather_time / 60 / 60) }

        if stateful.collection.gather_time / 60 / 60 <= 1 then
            time_left = { 'mtn_v3_round.seconds', Math.floor(stateful.collection.gather_time / 60) }
        end

        data.gather_time_label = warn_timer_flow_right.add({ type = 'label', caption = time_left })
    else
        local objective_tbl = frame.add { type = 'table', column_count = 2 }
        objective_tbl.style.horizontally_stretchable = true

        local zone_left_flow = objective_tbl.add({ type = 'flow' })
        zone_left_flow.style.horizontal_align = 'left'
        zone_left_flow.style.horizontally_stretchable = true

        zone_left_flow.add({ type = 'label', caption = { 'stateful.zone' }, tooltip = { 'stateful.zone_tooltip' } })
        frame.add({ type = 'line', direction = 'vertical' })
        local zone_right_flow = objective_tbl.add({ type = 'flow' })
        zone_right_flow.style.horizontal_align = 'right'
        zone_right_flow.style.horizontally_stretchable = true

        if breached_wall >= stateful.objectives.randomized_zone then
            data.randomized_zone_label = zone_right_flow.add({ type = 'label', caption = breached_wall .. '/' .. stateful.objectives.randomized_zone .. ' [img=utility/check_mark_green]', tooltip = { 'stateful.tooltip_completed' } })
        else
            data.randomized_zone_label = zone_right_flow.add({ type = 'label', caption = breached_wall .. '/' .. stateful.objectives.randomized_zone .. ' [img=utility/not_available]', tooltip = { 'stateful.tooltip_not_completed' } })
        end

        --dynamic conditions
        data.random_objectives = {}

        for index = 1, #stateful.selected_objectives do
            local objective = stateful.selected_objectives[index]
            objective_frames(player, stateful, frame, objective, data)
        end
    end


    -- warn players
    spacer(frame)
    frame.add({ type = 'line' })
    spacer(frame)

    local close = frame.add({ type = 'button', name = close_button, caption = { 'mtn_v3_round.close' } })
    close.style.horizontally_stretchable = true
    Gui.set_data(outer_frame, data)
end

local function update_data()
    if not Public.is_task_done() then return end

    local players = game.connected_players
    local stateful = Public.get_stateful()
    local breached_wall = Public.get('breached_wall')
    if not breached_wall then
        return
    end

    breached_wall = breached_wall - 1
    local collection = stateful.collection

    for i = 1, #players do
        local player = players[i]
        local f = player.gui.left[main_frame_name]
        local b = player.gui.left[boss_frame_name]
        local data = Gui.get_data(f)
        local data_boss = Gui.get_data(b)

        if data then
            if data.season_label and data.season_label.valid then
                data.season_label.caption = stateful.season
            end
            if data.rounds_survived_label and data.rounds_survived_label.valid then
                data.rounds_survived_label.caption = stateful.rounds_survived
            end

            if data.current_streak_label and data.current_streak_label.valid then
                data.current_streak_label.caption = stateful.current_streak
            end
            if data.zone1_label and data.zone1_label.valid then
                local zone1_done = 0
                if stateful.zone1_steps then
                    if stateful.zone1_steps.mined then zone1_done = zone1_done + 1 end
                    if stateful.zone1_steps.pickaxe then zone1_done = zone1_done + 1 end
                    if stateful.zone1_steps.chest then zone1_done = zone1_done + 1 end
                    if stateful.zone1_steps.wave then zone1_done = zone1_done + 1 end
                end
                if stateful.zone1_all_done then
                    data.zone1_label.caption = '4/4 [img=utility/check_mark_green]'
                else
                    data.zone1_label.caption = zone1_done .. '/4 [img=utility/not_available]'
                end
            end
            if data.zone1_mined_label and data.zone1_mined_label.valid then
                if stateful.zone1_steps and stateful.zone1_steps.mined then
                    data.zone1_mined_label.caption = '2000/2000 [img=utility/check_mark_green]'
                else
                    data.zone1_mined_label.caption = (stateful.zone1_mined or 0) .. '/2000 [img=utility/not_available]'
                end
            end
            if data.zone1_pickaxe_label and data.zone1_pickaxe_label.valid then
                local pick_now = Public.get('upgrades') and Public.get('upgrades').pickaxe_tier or 1
                if stateful.zone1_steps and stateful.zone1_steps.pickaxe then
                    data.zone1_pickaxe_label.caption = '2/2 [img=utility/check_mark_green]'
                else
                    data.zone1_pickaxe_label.caption = pick_now .. '/2 [img=utility/not_available]'
                end
            end
            if data.zone1_chest_label and data.zone1_chest_label.valid then
                local chest_now = Public.get('mystical_chest_completed') or 0
                if chest_now > 1 then
                    chest_now = 1
                end
                if stateful.zone1_steps and stateful.zone1_steps.chest then
                    data.zone1_chest_label.caption = '1/1 [img=utility/check_mark_green]'
                else
                    data.zone1_chest_label.caption = chest_now .. '/1 [img=utility/not_available]'
                end
            end
            if data.zone1_wave_label and data.zone1_wave_label.valid then
                local wave_now = WD.get_wave() or 0
                if wave_now > 100 then
                    wave_now = 100
                end
                if stateful.zone1_steps and stateful.zone1_steps.wave then
                    data.zone1_wave_label.caption = '100/100 [img=utility/check_mark_green]'
                else
                    data.zone1_wave_label.caption = wave_now .. '/100 [img=utility/not_available]'
                end
            end
            if data.zone_chapter_label and data.zone_chapter_label.valid then
                data.zone_chapter_label.caption = tostring(stateful.last_zone_chapter or 1)
            end

            if data.randomized_zone_label and data.randomized_zone_label.valid and stateful.objectives.randomized_zone then
                if breached_wall >= stateful.objectives.randomized_zone then
                    data.randomized_zone_label.caption = breached_wall .. '/' .. stateful.objectives.randomized_zone .. ' [img=utility/check_mark_green]'
                    data.randomized_zone_label.tooltip = { 'stateful.tooltip_completed' }
                else
                    data.randomized_zone_label.caption = breached_wall .. '/' .. stateful.objectives.randomized_zone .. ' [img=utility/not_available]'
                end
            end

            if data.supply and next(data.supply) then
                local items_done = 0
                local supplies = stateful.objectives.supplies
                if supplies then
                    for index = 1, #data.supply do
                        local frame = data.supply[index]
                        if frame and frame.valid then
                            local supplies_data = supplies[index]
                            local count = Stateful.get_item_produced_count(supplies_data.name, supplies_data.quality)
                            if count then
                                if not supplies_data.total then
                                    supplies_data.total = supplies_data.count
                                end
                                supplies_data.count = supplies_data.total - count
                                if supplies_data.count <= 0 then
                                    supplies_data.count = 0
                                    items_done = items_done + 1
                                    frame.number = nil
                                    frame.sprite = 'utility/check_mark_green'
                                else
                                    frame.number = supplies_data.count
                                    frame.tooltip = { 'mtn_v3_round.crafting_progress', { 'item-name.' .. supplies_data.name }, { 'quality-name.' .. supplies_data.quality }, count, supplies_data.total or 0 }
                                end
                                if items_done == 3 then
                                    if data.supply_completed and data.supply_completed.valid then
                                        data.supply_completed.caption = ' [img=utility/check_mark_green]'
                                    end
                                end
                            else
                                frame.number = supplies_data.count
                                frame.tooltip = { 'mtn_v3_round.crafting_progress', { 'item-name.' .. supplies_data.name }, { 'quality-name.' .. supplies_data.quality }, 0, supplies_data.total or 0 }
                            end
                        end
                    end
                end
            end

            if data.single_item and data.single_item.valid then
                local single_item = stateful.objectives.single_item
                if single_item then
                    local frame = data.single_item
                    local count = Stateful.get_item_produced_count(single_item.name, single_item.quality)
                    if count then
                        if not single_item.total then
                            single_item.total = single_item.count
                        end
                        single_item.count = single_item.total - count
                        if single_item.count <= 0 then
                            single_item.count = 0
                            frame.number = nil
                            frame.sprite = 'utility/check_mark_green'
                            if data.single_item_complete and data.single_item_complete.valid then
                                data.single_item_complete.caption = ' [img=utility/check_mark_green]'
                            end
                        else
                            frame.number = single_item.count
                            frame.tooltip = count .. ' / ' .. single_item.total
                            frame.tooltip = { 'mtn_v3_round.crafting_progress', { 'item-name.' .. single_item.name }, { 'quality-name.' .. single_item.quality }, count, single_item.total or 0 }
                        end
                    else
                        frame.number = single_item.count
                        frame.tooltip = { 'mtn_v3_round.crafting_progress', { 'item-name.' .. single_item.name }, { 'quality-name.' .. single_item.quality }, 0, single_item.total or 0 }
                    end
                end
            end

            if stateful.collection.gather_time and data.gather_time_label and data.gather_time_label.valid then
                local time_left = { 'mtn_v3_round.minutes', Math.floor(stateful.collection.gather_time / 60 / 60) }

                if stateful.collection.gather_time / 60 / 60 <= 1 then
                    time_left = { 'mtn_v3_round.seconds', Math.floor(stateful.collection.gather_time / 60) }
                end
                data.gather_time_label.caption = time_left
            end


            if data.random_objectives and next(data.random_objectives) then
                for index = 1, #data.random_objectives do
                    local frame_data = data.random_objectives[index]
                    local name = frame_data.name
                    local frame = frame_data.frame
                    for objective_index = 1, #stateful.selected_objectives do
                        local objective = stateful.selected_objectives[objective_index]
                        local objective_name = objective.name
                        local callback = Task.get(objective.token)
                        local _, _, objective_locale_right, _, objective_tooltip_right = callback(player)
                        if name == objective_name and frame and frame.valid then
                            frame.caption = objective_locale_right
                            frame.tooltip = objective_tooltip_right
                        end
                    end
                end
            end
        end
        if data_boss then
            if data_boss.season_label and data_boss.season_label.valid then
                data_boss.season_label.caption = stateful.season
            end
            if data_boss.rounds_survived_label and data_boss.rounds_survived_label.valid then
                data_boss.rounds_survived_label.caption = stateful.rounds_survived
            end

            if data_boss.current_streak_label and data_boss.current_streak_label.valid then
                data_boss.current_streak_label.caption = stateful.current_streak
            end

            if collection.survive_for and data_boss.survive_for and data_boss.survive_for.valid then
                if not stateful.objectives_completed.warn_players then
                    stateful.objectives_completed.warn_players = true
                    alert_players_sound()
                end

                local survive_for_timer = Math.floor(collection.survive_for / 60 / 60) .. 'm'

                if collection.survive_for / 60 / 60 <= 1 then
                    survive_for_timer = Math.floor(collection.survive_for / 60) .. 's'
                end

                if collection.survive_for <= 0 then
                    data_boss.survive_for.caption = { 'stateful.won' }
                else
                    data_boss.survive_for.caption = survive_for_timer
                end
            end
        end
    end
end

local function update_raw()
    local game_lost = Public.get('game_lost')
    local game_won = Public.get('game_won')
    if game_lost then
        clear_all_frames()
        return
    end

    if game_won then
        return
    end

    if not Public.is_task_done() then return end

    local stateful = Public.get_stateful()
    if not stateful or not stateful.objectives then
        return
    end
    local breached_wall = Public.get('breached_wall')
    if not breached_wall then
        return
    end
    local collection = stateful.collection
    local tick = game.tick

    local active_surface_index = Public.get('active_surface_index')
    local surface = game.get_surface(active_surface_index)

    local player =
    {
        surface = surface
    }

    breached_wall = breached_wall - 1
    if stateful.objectives.randomized_zone then
        if breached_wall >= stateful.objectives.randomized_zone then
            if not stateful.objectives_completed.randomized_zone then
                stateful.objectives_completed.randomized_zone = true
                stateful.objectives_time_spent.randomized_zone = tick
                play_achievement_unlocked()
                local reward, discord_reward = Public.reward_goal_completion()
                Alert.alert_all_players(100, { 'mtn_v3_round.objective_breach_zone_has_been_completed', reward or '' }, nil, nil, nil, 'global')
                Server.to_discord_embed('Objective: **Breach zone** has been completed! ' .. (discord_reward or '') .. '!')
                stateful.objectives_completed_count = stateful.objectives_completed_count + 1
            end
        end
    end

    if stateful.objectives.supplies and next(stateful.objectives.supplies) then
        local items_done = 0
        for index = 1, #stateful.objectives.supplies do
            local supplies_data = stateful.objectives.supplies[index]
            local count = Stateful.get_item_produced_count(supplies_data.name, supplies_data.quality)
            if count then
                if not supplies_data.total then
                    supplies_data.total = supplies_data.count
                end
                supplies_data.count = supplies_data.total - count
                if supplies_data.count <= 0 then
                    supplies_data.count = 0
                    items_done = items_done + 1
                end
                if items_done == 3 then
                    if not stateful.objectives_completed.supplies then
                        stateful.objectives_completed.supplies = true
                        stateful.objectives_time_spent.supplies = tick
                        local reward, discord_reward = Public.reward_goal_completion()
                        Alert.alert_all_players(100, { 'mtn_v3_round.objective_produce_items_has_been_completed', reward or '' }, nil, nil, nil, 'global')
                        Server.to_discord_embed('Objective: **Produce items** has been completed! ' .. (discord_reward or '') .. '!')
                        play_achievement_unlocked()
                        stateful.objectives_completed_count = stateful.objectives_completed_count + 1
                    end
                end
            else
                if not supplies_data.total then
                    supplies_data.total = supplies_data.count
                end
                supplies_data.count = supplies_data.total
            end
        end
    end

    if stateful.objectives.single_item then
        local count = Stateful.get_item_produced_count(stateful.objectives.single_item.name, stateful.objectives.single_item.quality)
        if count then
            if not stateful.objectives.single_item.total then
                stateful.objectives.single_item.total = stateful.objectives.single_item.count
            end
            stateful.objectives.single_item.count = stateful.objectives.single_item.total - count
            if stateful.objectives.single_item.count <= 0 then
                stateful.objectives.single_item.count = 0
                if not stateful.objectives_completed.single_item then
                    stateful.objectives_completed.single_item = true
                    stateful.objectives_time_spent.single_item = tick
                    play_achievement_unlocked()
                    local reward, discord_reward = Public.reward_goal_completion()
                    Alert.alert_all_players(100, { 'mtn_v3_round.objective_produce_item_has_been_completed', reward or '' }, nil, nil, nil, 'global')
                    Server.to_discord_embed('Objective: **Produce item** has been completed! ' .. (discord_reward or '') .. '!')
                    stateful.objectives_completed_count = stateful.objectives_completed_count + 1
                end
            end
        else
            if not stateful.objectives.single_item.total then
                stateful.objectives.single_item.total = stateful.objectives.single_item.count
            end

            stateful.objectives.single_item.count = stateful.objectives.single_item.total
        end
    end

    if collection.gather_time and not collection.final_arena_disabled then
        collection.gather_time = collection.gather_time_timer - tick
        if collection.gather_time > 0 then
            collection.gather_time = collection.gather_time
        elseif collection.gather_time and collection.gather_time <= 0 then
            collection.gather_time = 0
            if not collection.gather_time_done then
                collection.gather_time_done = true
                if not collection.clear_rocks then
                    Public.find_rocks_and_slowly_remove()
                    collection.clear_rocks = true
                end
                LinkedChests.clear_linked_frames()
                stateful.final_battle = true
                Public.set('final_battle', true)
                WD.set('final_battle', true)
                WD.set_es_enabled(false)
                BiterHealthBooster.set_module_state(false)
                Public.clear_platforms()
                collection.survive_for = game.tick + Stateful.scale((5 * 3600), (15 * 3600))
                collection.survive_for_timer = collection.survive_for
                WD.disable_spawning_biters(false)
                Public.allocate()
                Public.set_final_battle()
                Server.to_discord_embed('Final battle starts now!')
                refresh_boss_frame()
            end
        end
    end

    if collection.survive_for and collection.survive_for_timer then
        collection.survive_for = collection.survive_for_timer - tick
        if not collection.survive_for_alerted and collection.gather_time <= 0 then
            collection.survive_for_alerted = true
            refresh_boss_frame()
        end

        if collection.survive_for and collection.survive_for < 0 then
            collection.survive_for = 0
            if collection.game_won and not collection.game_won_notified then
                game.print({ 'mtn_v3_round.game_won' })
                collection.game_won = true
                stateful.collection.gather_time = 0
                stateful.collection.gather_time_timer = 0
                collection.survive_for = 0
                collection.survive_for_timer = 0
                refresh_frames()

                local random_planet_enabled = Public.get('random_planet_enabled')

                if Public.is_modded_pt2 and random_planet_enabled then
                    local current_planet = Public.get_stateful_settings('current_planet')
                    Public.set_stateful_settings('last_won_planet', current_planet)
                    local next_planet = Public.get_new_random_planet()
                    Public.set_stateful_settings('next_planet', next_planet)
                end

                local directions = { 'north', 'south', 'east', 'west' }
                local next_direction = directions[Math.random(1, #directions)]
                Public.set_stateful_settings('direction', next_direction)
                Server.output_script_data('Next map direction: ' .. next_direction)

                local darkness = Public.get_stateful_settings('darkness')
                if darkness then
                    Public.set_stateful_settings('darkness', false)
                    Public.set('darkness', false)
                    Server.output_script_data('Darkness is now disabled')
                    surface.brightness_visual_weights = { a = 1, b = 0, g = 0, r = 0 }
                    local message = { 'mtn_v3_round.darkness_the_nights_seem_to_be_lighter' }
                    Alert.alert_all_players(100, message, nil, nil, nil, 'global')
                else
                    Server.output_script_data('Darkness is now enabled')
                    surface.brightness_visual_weights = { a = 1, b = 0.7, g = 0.7, r = 0.7 }
                    Public.set_stateful_settings('darkness', true)
                    Public.set('darkness', true)
                    local message = { 'mtn_v3_round.darkness_the_nights_seem_to_be_darker' }
                    Alert.alert_all_players(100, message, nil, nil, nil, 'global')
                end

                game.forces.enemy.set_friend('player', true)
                game.forces.aggressors.set_friend('player', true)
                game.forces.aggressors_frenzy.set_friend('player', true)

                game.forces.player.set_friend('enemy', true)
                game.forces.player.set_friend('aggressors', true)
                game.forces.player.set_friend('aggressors_frenzy', true)

                collection.game_won_notified = true
                refresh_boss_frame()
                play_game_won()
                WD.disable_spawning_biters(true)
                Collapse.start_now(false, true)
                Collapse.reverse_start_now(false, true)
                WD.nuke_wave_gui()
                Server.to_discord_embed('Game won!')
                stateful.rounds_survived = stateful.rounds_survived + 1
                stateful.current_streak = (stateful.current_streak and stateful.current_streak + 1) or 1
                stateful.selected_objectives = nil

                Public.set('game_won', true)

                game.forces.player.friendly_fire = false

                local buff_selection = Public.get('buff_selection')
                if buff_selection then
                    if buff_selection.votes_enabled then
                        local b = Stateful.grant_non_limit_reached_buff(3)
                        StatefulFunctions.init_buff_selection(b)

                        buff_selection.voting_started = true
                        Core.iter_connected_players(function (p)
                            if p and p.valid then
                                StatefulFunctions.buff_main_frame(p)
                            end
                        end)
                    else
                        local buff = Stateful.save_settings()
                        notify_won_to_discord(buff)
                        local locomotive = Public.get('locomotive')
                        if locomotive and locomotive.valid then
                            locomotive.surface.spill_item_stack({ position = locomotive.position, stack = { name = 'coin', count = 512, quality = 'normal' } })
                        end
                        Public.set('game_reset_tick', 5400)
                    end
                end
                return
            end
        end
    end

    if stateful.selected_objectives and next(stateful.selected_objectives) then
        for objective_index = 1, #stateful.selected_objectives do
            local objective = stateful.selected_objectives[objective_index]
            local objective_name = objective.name
            local callback = Task.get(objective.token)
            local completed, _, _ = callback(player)
            if completed and completed == true and not stateful.objectives_completed[objective_name] then
                stateful.objectives_completed[objective_name] = true
                stateful.objectives_time_spent[objective_name] = tick
                local reward, discord_reward = Public.reward_goal_completion()
                Alert.alert_all_players(100, { 'mtn_v3_round.objective_has_been_completed', { '?', { 'mtn_v3_round.objective_' .. objective_name }, objective.discord }, reward or '' }, nil, nil, nil, 'global')
                Server.to_discord_embed('Objective: **' .. objective.discord .. '** has been completed! ' .. (discord_reward or '') .. '!')
                play_achievement_unlocked()
                stateful.objectives_completed_count = stateful.objectives_completed_count + 1
            end
        end
    end

    if stateful.objectives_completed_count == stateful.tasks_required_to_win and not stateful.objectives_completed.boss_time then
        stateful.objectives_completed.boss_time = true

        Server.to_discord_embed('All objectives has been completed! Take your time to prepare for the final push!')
        Alert.alert_all_players(300, { 'mtn_v3_round.all_objectives_has_been_completed' }, nil, nil, nil, 'global')
        Alert.alert_all_players(300, { 'mtn_v3_round.take_your_time_to_prepare_for_the_final' }, nil, nil, nil, 'global')

        stateful.collection.gather_time = tick + (10 * 3600)
        stateful.collection.gather_time_timer = tick + (10 * 3600)
        game.forces.enemy.set_evolution_factor(1, player.surface.name)
        play_achievement_unlocked()
        local reverse_prog = (zone_settings.zone_depth + 20) * (breached_wall + 1)
        local reversed = Public.get_stateful_settings('reversed')
        if not reversed then
            reverse_prog = reverse_prog * -1
        end
        Explosives.disable(true)
        WD.disable_spawning_biters(true)
        WD.set_track_bosses_only(false)
        Collapse.set_reverse_position(Orient.world(0, reverse_prog))
        Collapse.set_reverse_direction()
        Collapse.reverse_start_now(true)
        Alert.alert_all_players(200, { 'mtn_v3_round.reverse_collapse_has_been_initiated' }, nil, nil, nil, 'global')
        Server.to_discord_embed('Reverse collapse has been initiated!')
        -- Public.stateful_blueprints.blueprint()
        WD.nuke_wave_gui()
        WD.set('final_battle', true)
        Public.set('pre_final_battle', true)

        refresh_frames()
    end
end

local function on_player_joined_game(event)
    local player = game.players[event.player_index]
    if not player then
        return
    end

    if not player.gui.top[main_button_name] then
        create_button(player)
    end
end

Gui.on_click(
    main_button_name,
    function (event)
        local is_spamming = SpamProtection.is_spamming(event.player, nil, 'Mtn v3 open stateful Button')
        if is_spamming then
            return
        end

        local game_lost = Public.get('game_lost')
        if game_lost then
            clear_all_frames()
            return
        end

        local player = event.player
        if not player or not player.valid then
            return
        end

        local final_battle = Public.get_stateful('final_battle')

        if final_battle then
            local frame = player.gui.left[boss_frame_name]
            if frame then
                Gui.remove_data_recursively(frame)
                frame.destroy()
            else
                Gui.clear_all_active_frames(player)
                boss_frame(player)
            end
        else
            local frame = player.gui.left[main_frame_name]
            if frame then
                Gui.remove_data_recursively(frame)
                frame.destroy()
            else
                Gui.clear_all_active_frames(player)
                main_frame(player)
            end
        end
    end
)

Gui.on_click(
    close_button,
    function (event)
        local is_spamming = SpamProtection.is_spamming(event.player, nil, 'Mtn v3 close stateful Button')
        if is_spamming then
            return
        end

        local player = event.player
        if not player or not player.valid then
            return
        end

        local frame = player.gui.left[main_frame_name]

        if frame then
            Gui.remove_data_recursively(frame)
            frame.destroy()
        end

        local frame_boss = player.gui.left[boss_frame_name]

        if frame_boss then
            Gui.remove_data_recursively(frame_boss)
            frame_boss.destroy()
        end
    end
)

Gui.on_click(
    close_buffs_window_name,
    function (event)
        local is_spamming = SpamProtection.is_spamming(event.player, nil, 'Buff Close Button')
        if is_spamming then
            return
        end
        local player = event.player
        local center = player.gui.center
        if not player or not player.valid or not player.character then
            return
        end

        local frame_buff = center[buffs_window_name]
        if frame_buff and frame_buff.valid then
            Gui.remove_data_recursively(frame_buff)
            frame_buff.destroy()
        end
    end
)

Gui.on_click(
    close_permanent_buffs_window_name,
    function (event)
        local is_spamming = SpamProtection.is_spamming(event.player, nil, 'Permanent Buff Close Button')
        if is_spamming then
            return
        end
        local player = event.player
        local center = player.gui.center
        if not player or not player.valid or not player.character then
            return
        end

        local frame_buff = center[permanent_buff_window_name]
        if frame_buff and frame_buff.valid then
            Gui.remove_data_recursively(frame_buff)
            frame_buff.destroy()
        end
    end
)

Gui.on_custom_close(
    buffs_window_name,
    function (event)
        local is_spamming = SpamProtection.is_spamming(event.player, nil, 'Buff Custom Close')
        if is_spamming then
            return
        end
        local player = event.player
        local center = player.gui.center
        if not player or not player.valid or not player.character then
            return
        end

        local frame_buff = center[buffs_window_name]
        if frame_buff and frame_buff.valid then
            Gui.remove_data_recursively(frame_buff)
            frame_buff.destroy()
        end
    end
)

Gui.on_custom_close(
    permanent_buff_window_name,
    function (event)
        local is_spamming = SpamProtection.is_spamming(event.player, nil, 'Permanent Buff Custom Close')
        if is_spamming then
            return
        end
        local player = event.player
        local center = player.gui.center
        if not player or not player.valid or not player.character then
            return
        end

        local frame_buff = center[permanent_buff_window_name]
        if frame_buff and frame_buff.valid then
            Gui.remove_data_recursively(frame_buff)
            frame_buff.destroy()
        end
    end
)

Gui.on_click(
    on_click_buff_name,
    function (event)
        local is_spamming = SpamProtection.is_spamming(event.player, nil, 'Buff Open Button')
        if is_spamming then
            return
        end
        local player = event.player
        local center = player.gui.center
        if not player or not player.valid or not player.character then
            return
        end

        local frame_buff = center[buffs_window_name]
        if frame_buff and frame_buff.valid then
            Gui.remove_data_recursively(frame_buff)
            frame_buff.destroy()
        else
            buff_window(player)
        end
    end
)

Gui.on_click(
    on_click_permanent_buff_name,
    function (event)
        local is_spamming = SpamProtection.is_spamming(event.player, nil, 'Permanent Buff Open Button')
        if is_spamming then
            return
        end
        local player = event.player
        local center = player.gui.center
        if not player or not player.valid or not player.character then
            return
        end

        local frame_buff = center[permanent_buff_window_name]
        if frame_buff and frame_buff.valid then
            Gui.remove_data_recursively(frame_buff)
            frame_buff.destroy()
        else
            permanent_buff_window(player)
        end
    end
)

local function update_round_steps()
    local game_lost = Public.get('game_lost')
    local game_won = Public.get('game_won')
    if game_lost or game_won then
        return
    end

    if not Public.is_task_done() then return end

    local stateful = Public.get_stateful()
    if not stateful or not stateful.objectives then
        return
    end
    local breached_wall = Public.get('breached_wall')
    if not breached_wall then
        return
    end

    if not stateful.zone1_steps then
        stateful.zone1_steps =
        {
            mined = false,
            pickaxe = false,
            chest = false,
            wave = false
        }
        stateful.zone1_all_done = false
        stateful.zone1_mined = 0
        stateful.wave_200_told = false
        stateful.objective_steps = {}
        local current_wall = Public.get('breached_wall')
        stateful.last_zone_chapter = current_wall and (current_wall - 1) or 1
        if stateful.last_zone_chapter < 1 then
            stateful.last_zone_chapter = 1
        end
    end

    local force = game.forces.player
    local starting_planet = Public.get_planet()
    local mined = 0
    if force and starting_planet then
        for name, entity_count in pairs(force.get_entity_build_count_statistics(starting_planet).output_counts) do
            if name:find('rock') or name:find('tree') or name:find('scrap') then
                mined = mined + entity_count
            end
        end
    end
    stateful.zone1_mined = mined

    local upgrades = Public.get('upgrades')
    local pickaxe_tier = upgrades and upgrades.pickaxe_tier or 1
    local chest_done = Public.get('mystical_chest_completed') or 0
    local wave_number = WD.get_wave() or 0

    if not stateful.zone1_steps.mined and mined >= 2000 then
        stateful.zone1_steps.mined = true
        Public.give_team_coins(800)
        Alert.alert_all_players(80, { 'mtn_v3_round.zone1_step_mined', 800 }, nil, nil, nil, 'global')
        play_achievement_unlocked()
    end
    if not stateful.zone1_steps.pickaxe and pickaxe_tier >= 2 then
        stateful.zone1_steps.pickaxe = true
        Public.give_team_coins(800)
        Alert.alert_all_players(80, { 'mtn_v3_round.zone1_step_pickaxe', 800 }, nil, nil, nil, 'global')
        play_achievement_unlocked()
    end
    if not stateful.zone1_steps.chest and chest_done >= 1 then
        stateful.zone1_steps.chest = true
        Public.give_team_coins(800)
        Alert.alert_all_players(80, { 'mtn_v3_round.zone1_step_chest', 800 }, nil, nil, nil, 'global')
        play_achievement_unlocked()
    end
    if not stateful.zone1_steps.wave and wave_number >= 100 then
        stateful.zone1_steps.wave = true
        Public.give_team_coins(800)
        Alert.alert_all_players(80, { 'mtn_v3_round.zone1_step_wave', 800 }, nil, nil, nil, 'global')
        play_achievement_unlocked()
    end
    if not stateful.zone1_all_done and stateful.zone1_steps.mined and stateful.zone1_steps.pickaxe and stateful.zone1_steps.chest and stateful.zone1_steps.wave then
        stateful.zone1_all_done = true
        Public.give_team_coins(2000)
        Alert.alert_all_players(100, { 'mtn_v3_round.zone1_all_done', 2000 }, nil, nil, nil, 'global')
        play_achievement_unlocked()
        refresh_frames()
    end
    if not stateful.wave_200_told and wave_number >= 200 then
        stateful.wave_200_told = true
        Public.give_team_coins(2500)
        Alert.alert_all_players(120, { 'mtn_v3_round.wave_200_open', 2500 }, nil, nil, nil, 'global')
        play_achievement_unlocked()
    end

    if stateful.selected_objectives and stateful.objectives_completed then
        if not stateful.objective_steps then
            stateful.objective_steps = {}
        end
        local zone_progress = (breached_wall - 1) / (stateful.objectives.randomized_zone or 1)
        local zone_step = stateful.objective_steps.randomized_zone or 0
        if not stateful.objectives_completed.randomized_zone then
            if zone_progress >= 0.75 and zone_step < 3 then
                stateful.objective_steps.randomized_zone = 3
                Public.give_team_coins(400)
                Alert.alert_all_players(60, { 'mtn_v3_round.objective_step', { 'mtn_v3_round.objective_zone' }, 75, 400 }, nil, nil, nil, 'global')
            elseif zone_progress >= 0.50 and zone_step < 2 then
                stateful.objective_steps.randomized_zone = 2
                Public.give_team_coins(400)
                Alert.alert_all_players(60, { 'mtn_v3_round.objective_step', { 'mtn_v3_round.objective_zone' }, 50, 400 }, nil, nil, nil, 'global')
            elseif zone_progress >= 0.25 and zone_step < 1 then
                stateful.objective_steps.randomized_zone = 1
                Public.give_team_coins(400)
                Alert.alert_all_players(60, { 'mtn_v3_round.objective_step', { 'mtn_v3_round.objective_zone' }, 25, 400 }, nil, nil, nil, 'global')
            end
        end
        if stateful.objectives.supplies and not stateful.objectives_completed.supplies then
            local supply_done = 0
            local supply_need = 0
            for index = 1, #stateful.objectives.supplies do
                local supplies_data = stateful.objectives.supplies[index]
                local need = supplies_data.total or supplies_data.count or 0
                local produced = Stateful.get_item_produced_count(supplies_data.name, supplies_data.quality) or 0
                if produced > need then
                    produced = need
                end
                supply_done = supply_done + produced
                supply_need = supply_need + need
            end
            local supply_progress = 0
            if supply_need > 0 then
                supply_progress = supply_done / supply_need
            end
            local supply_step = stateful.objective_steps.supplies or 0
            if supply_progress >= 0.75 and supply_step < 3 then
                stateful.objective_steps.supplies = 3
                Public.give_team_coins(400)
                Alert.alert_all_players(60, { 'mtn_v3_round.objective_step', { 'mtn_v3_round.objective_supplies' }, 75, 400 }, nil, nil, nil, 'global')
            elseif supply_progress >= 0.50 and supply_step < 2 then
                stateful.objective_steps.supplies = 2
                Public.give_team_coins(400)
                Alert.alert_all_players(60, { 'mtn_v3_round.objective_step', { 'mtn_v3_round.objective_supplies' }, 50, 400 }, nil, nil, nil, 'global')
            elseif supply_progress >= 0.25 and supply_step < 1 then
                stateful.objective_steps.supplies = 1
                Public.give_team_coins(400)
                Alert.alert_all_players(60, { 'mtn_v3_round.objective_step', { 'mtn_v3_round.objective_supplies' }, 25, 400 }, nil, nil, nil, 'global')
            end
        end
        for objective_index = 1, #stateful.selected_objectives do
            local objective = stateful.selected_objectives[objective_index]
            local objective_name = objective.name
            if objective_name ~= 'supplies' and not stateful.objectives_completed[objective_name] then
                local actual = 0
                local expected = 1
                if objective_name == 'single_item' and stateful.objectives.single_item then
                    expected = stateful.objectives.single_item.total or stateful.objectives.single_item.count or 1
                    actual = Stateful.get_item_produced_count(stateful.objectives.single_item.name, stateful.objectives.single_item.quality) or 0
                elseif objective_name == 'killed_enemies' then
                    expected = stateful.objectives.killed_enemies or 1
                    actual = 0
                    local kill_planet = Public.get_planet()
                    if kill_planet then
                        for _, entity_count in pairs(game.forces.player.get_kill_count_statistics(kill_planet).input_counts) do
                            actual = actual + entity_count
                        end
                    end
                elseif objective_name == 'killed_enemies_type' and stateful.objectives.killed_enemies_type then
                    expected = stateful.objectives.killed_enemies_type.expected or 1
                    actual = stateful.objectives.killed_enemies_type.actual or 0
                elseif objective_name == 'handcrafted_items' and stateful.objectives.handcrafted_items then
                    expected = stateful.objectives.handcrafted_items.expected or 1
                    actual = stateful.objectives.handcrafted_items.actual or 0
                elseif objective_name == 'handcrafted_items_any' and stateful.objectives.handcrafted_items_any then
                    expected = stateful.objectives.handcrafted_items_any.expected or 1
                    actual = stateful.objectives.handcrafted_items_any.actual or 0
                elseif objective_name == 'cast_spell' and stateful.objectives.cast_spell then
                    expected = stateful.objectives.cast_spell.expected or 1
                    actual = stateful.objectives.cast_spell.actual or 0
                elseif objective_name == 'cast_spell_any' and stateful.objectives.cast_spell_any then
                    expected = stateful.objectives.cast_spell_any.expected or 1
                    actual = stateful.objectives.cast_spell_any.actual or 0
                elseif objective_name == 'launch_item' and stateful.objectives.launch_item then
                    expected = stateful.objectives.launch_item.expected or 1
                    actual = stateful.objectives.launch_item.actual or 0
                elseif objective_name == 'research_level_selection' and stateful.objectives.research_level_selection then
                    expected = stateful.objectives.research_level_selection.count or 1
                    actual = stateful.objectives.research_level_selection.research_count or 0
                elseif objective_name == 'locomotive_market_coins_spent' and stateful.objectives.locomotive_market_coins_spent then
                    expected = stateful.objectives.locomotive_market_coins_spent.required or 1
                    actual = stateful.objectives.locomotive_market_coins_spent.spent or 0
                elseif objective_name == 'minerals_farmed' then
                    expected = stateful.objectives.minerals_farmed or 1
                    actual = mined
                elseif objective_name == 'rockets_launched' then
                    expected = stateful.objectives.rockets_launched or 1
                    actual = game.forces.player.rockets_launched or 0
                elseif objective_name == 'ctf' and stateful.objectives.ctf then
                    expected = stateful.objectives.ctf.expected or 1
                    actual = stateful.objectives.ctf.actual or 0
                end
                local progress = actual / expected
                local step = stateful.objective_steps[objective_name] or 0
                local caption = { 'mtn_v3_round.objective_' .. objective_name }
                if progress >= 0.75 and step < 3 then
                    stateful.objective_steps[objective_name] = 3
                    Public.give_team_coins(400)
                    Alert.alert_all_players(60, { 'mtn_v3_round.objective_step', caption, 75, 400 }, nil, nil, nil, 'global')
                elseif progress >= 0.50 and step < 2 then
                    stateful.objective_steps[objective_name] = 2
                    Public.give_team_coins(400)
                    Alert.alert_all_players(60, { 'mtn_v3_round.objective_step', caption, 50, 400 }, nil, nil, nil, 'global')
                elseif progress >= 0.25 and step < 1 then
                    stateful.objective_steps[objective_name] = 1
                    Public.give_team_coins(400)
                    Alert.alert_all_players(60, { 'mtn_v3_round.objective_step', caption, 25, 400 }, nil, nil, nil, 'global')
                end
            end
        end
    end
end

Event.add(defines.events.on_player_joined_game, on_player_joined_game)
Event.on_nth_tick(100, update_data)
Event.on_nth_tick(20, update_raw)
Event.on_nth_tick(20, update_round_steps)

Public.boss_frame = boss_frame
Public.clear_all_frames = clear_all_frames
Public.notify_won_to_discord = notify_won_to_discord
Stateful.refresh_frames = refresh_frames

return Public
