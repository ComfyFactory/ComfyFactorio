-- by gerkiz for Comfy
local Event = require 'utils.event'
local Global = require 'utils.global'
local Gui = require 'utils.gui'
local Style = require 'utils.gui_style'
local Task = require 'utils.task_token'
local Server = require 'utils.server'
local Session = require 'utils.datastore.session_data'
local Commands = require 'utils.commands'
local Color = require 'utils.color_presets'
local Collapse = require 'modules.collapse'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local Public = require 'maps.mountain_fortress_v3.table'

local dataset = 'mtn_v3_cutscene'

local frame_name = Gui.uid_name()
local back_button_name = Gui.uid_name()
local next_button_name = Gui.uid_name()
local skip_button_name = Gui.uid_name()

local frame_width = 620
local start_delay = 120
local give_up_ticks = 30 * 60
local terrain_ticks = 30 * 60
local view_distance = 64
local collapse_view_offset = 10
local view_size = { x = 50, y = 30 }
local market_view_size = { x = 8, y = 8 }
local title_ticks = 5 * 60
local wait_ticks = 9 * 60
local move_ticks = 2 * 60
local end_ticks = 90
local map_view_zoom = 0.2

Gui.screen_to_bypass(frame_name)

local steps =
{
    { name = 'title', view = 'locomotive', zoom = 0.8, wait = title_ticks, move = 1 },
    { name = 'train', view = 'locomotive', zoom = 1.5, circle = 5 },
    { name = 'wagon', view = 'locomotive_cargo', zoom = 2, circle = 5 },
    { name = 'market', view = 'market', zoom = 2, move = 1, circle = 4 },
    { name = 'mountain', view = 'ahead', zoom = 0.5, move = 1 },
    { name = 'collapse', view = 'behind', zoom = 0.8 },
    { name = 'goals', view = 'locomotive', zoom = 1.2 }
}

local this =
{
    waiting = {},
    running = {},
    seen = {}
}

Global.register(
    this,
    function (tbl)
        this = tbl
    end
)

local function prepare_spots(player)
    local task_done = Public.is_task_done()
    local game_lost = Public.get('game_lost')
    local pre_final_battle = Public.get('pre_final_battle')
    local final_battle = Public.get('final_battle')
    if not task_done or game_lost or pre_final_battle or final_battle or this.running[player.index] then
        return
    end

    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end
    if player.controller_type ~= defines.controllers.character or player.driving or player.in_combat then
        return
    end

    local character = player.character
    if not character or not character.valid or character.surface ~= locomotive.surface then
        return
    end
    local around_train = Public.is_around_train(character)
    if not around_train then
        return
    end

    local surface = locomotive.surface
    local position = locomotive.position
    local pending = Public.get_pending_chunks(surface)
    local adjusted_zones = Public.get('adjusted_zones')
    local sign = -1
    if adjusted_zones.reversed then
        sign = 1
    end

    local spots = { collapsing = false }
    local behind = Orient.offset(position, 0, -sign * view_distance)
    local edge = Collapse.is_collapsing() and Collapse.get_position()
    if edge then
        spots.collapsing = true
        behind = Orient.world(Orient.lateral(position), Orient.progression(edge) + sign * collapse_view_offset)
    end

    local views =
    {
        { position = position, size = view_size },
        { position = Orient.offset(position, 0, sign * view_distance), size = view_size, spot = 'ahead' },
        { position = behind, size = view_size, spot = 'behind' }
    }

    local ready = false
    local market = Public.get('market')
    if market and market.valid and market.surface == surface and market ~= locomotive then
        ready = true
        views[#views + 1] = { position = market.position, size = market_view_size }
    end

    for _, view in ipairs(views) do
        local area =
        {
            left_top = { x = view.position.x - view.size.x, y = view.position.y - view.size.y },
            right_bottom = { x = view.position.x + view.size.x, y = view.position.y + view.size.y }
        }
        local view_ready = Public.prepare_view(surface, area, pending)
        if not view_ready then
            ready = false
        elseif view.spot then
            spots[view.spot] = view.position
        end
    end
    return spots, ready
end

local function show_step(player, data, index)
    if data.index == index then
        return
    end
    data.index = index

    for _, drawing in pairs(data.drawings) do
        if drawing.valid then
            drawing.destroy()
        end
    end
    data.drawings = {}

    local step = steps[index]
    local drawings = data.drawings
    local locomotive = Public.get('locomotive')
    if locomotive and locomotive.valid then
        if step.name == 'title' then
            local surface = locomotive.surface
            local players = { player }
            drawings[#drawings + 1] = rendering.draw_rectangle(
                {
                    color = { 0, 0, 0 },
                    filled = true,
                    left_top = { entity = locomotive, offset = { -300, -300 } },
                    right_bottom = { entity = locomotive, offset = { 300, 300 } },
                    surface = surface,
                    players = players
                })

            local lines =
            {
                { text = { 'mtn_v3_cutscene.title' }, y = -4, scale = 7, color = { 0.98, 0.66, 0.22 } },
                { text = { 'mtn_v3_cutscene.title_text' }, y = 1, scale = 3, color = { 1, 1, 1 } }
            }
            for _, line in ipairs(lines) do
                drawings[#drawings + 1] = rendering.draw_text(
                    {
                        text = line.text,
                        color = line.color,
                        target = { entity = locomotive, offset = { 0, line.y } },
                        surface = surface,
                        players = players,
                        scale = line.scale,
                        alignment = 'center',
                        scale_with_zoom = true
                    })
            end
        elseif step.circle then
            local entity = Public.get(step.view)
            if not entity or not entity.valid or entity.surface ~= locomotive.surface then
                entity = locomotive
            end
            drawings[#drawings + 1] = rendering.draw_circle(
                {
                    color = { 0.98, 0.66, 0.22 },
                    radius = step.circle,
                    width = 4,
                    filled = false,
                    target = entity,
                    surface = entity.surface,
                    players = { player }
                })
        end
    end

    local screen = player.gui.screen
    if screen[frame_name] then
        screen[frame_name].destroy()
    end

    local frame = screen.add({ type = 'frame', name = frame_name, direction = 'vertical' })
    frame.style.width = frame_width

    if step.name ~= 'title' then
        local text_width = frame_width - 40
        local heading = Style.text(frame, { 'mtn_v3_cutscene.' .. step.name }, text_width, Style.colors.heading)
        heading.style.font = 'heading-1'

        local caption = { 'mtn_v3_cutscene.' .. step.name .. '_text' }
        if step.name == 'mountain' then
            caption = { 'mtn_v3_cutscene.mountain_text', { 'mtn_v3_cutscene.' .. Orient.collapse_direction() } }
        elseif step.name == 'collapse' and data.collapsing then
            caption = { 'mtn_v3_cutscene.collapse_active_text' }
        end
        local text = Style.text(frame, caption, text_width)
        text.style.font = 'default-large'
    end

    local toolbar = frame.add({ type = 'flow', direction = 'horizontal' })
    toolbar.style.top_margin = Style.spacing.sm
    toolbar.style.vertical_align = 'center'

    local back_button = toolbar.add({ type = 'button', name = back_button_name, caption = { 'mtn_v3_cutscene.back' }, enabled = index > 2, mouse_button_filter = { 'left' } })
    Style.button(back_button)
    local next_button = toolbar.add({ type = 'button', name = next_button_name, caption = { 'mtn_v3_cutscene.next' }, enabled = index < #steps, mouse_button_filter = { 'left' } })
    Style.button(next_button)
    toolbar.add({ type = 'label', caption = index .. ' / ' .. #steps })
    local space = toolbar.add({ type = 'empty-widget' })
    space.style.horizontally_stretchable = true
    local skip_caption = { 'mtn_v3_cutscene.done' }
    if index < #steps then
        skip_caption = { 'mtn_v3_cutscene.skip' }
    end
    local skip_button = toolbar.add({ type = 'button', name = skip_button_name, caption = skip_caption, enabled = true, mouse_button_filter = { 'left' } })
    Style.button(skip_button)

    local resolution = player.display_resolution
    frame.location =
    {
        x = math.max(0, math.floor((resolution.width - frame_width * player.display_scale) / 2)),
        y = math.floor(resolution.height * 0.7)
    }
end

local after_end_token =
    Task.register(
        function (event)
            local player = game.get_player(event.player_index)
            if not player or not player.valid or not player.connected or this.running[event.player_index] then
                return
            end
            local task_done = Public.is_task_done()
            if not task_done then
                return
            end

            local controller = player.controller_type
            local character = event.character
            if character and character.valid and not player.character and (controller == defines.controllers.god or controller == defines.controllers.ghost) then
                player.set_controller({ type = defines.controllers.character, character = character })
            end
            if event.first_time then
                player.print({ 'mtn_v3_cutscene.replay_hint' }, { color = Color.warning })
                Gui.call_existing_tab(player, 'Map Info')
            end
        end
    )

local function stop(player_index)
    local data = this.running[player_index]
    if not data then
        return
    end
    this.running[player_index] = nil

    for _, drawing in pairs(data.drawings) do
        if drawing.valid then
            drawing.destroy()
        end
    end
    data.drawings = {}

    for _, element in pairs(data.hidden) do
        if element.valid then
            element.visible = true
        end
    end
    data.hidden = {}

    local character = data.character
    if character and character.valid then
        character.destructible = data.destructible
    end

    local player = game.get_player(player_index)
    if not player or not player.valid then
        return
    end
    local frame = player.gui.screen[frame_name]
    if frame then
        frame.destroy()
    end
    if player.controller_type == defines.controllers.cutscene then
        player.exit_cutscene()
    end
    Task.set_timeout_in_ticks(1, after_end_token, { player_index = player_index, character = character, first_time = data.first_time })
end

local function start(player, first_time, spots)
    local locomotive = Public.get('locomotive')
    local character = player.character
    local data =
    {
        character = character,
        destructible = character.destructible,
        first_time = first_time,
        collapsing = spots.collapsing,
        drawings = {},
        hidden = {}
    }
    this.running[player.index] = data

    Gui.clear_all_active_frames(player)
    player.opened = nil
    character.destructible = false

    local waypoints = {}
    for i, step in ipairs(steps) do
        local position = spots[step.view]
        local target
        if not position then
            target = Public.get(step.view)
            if not target or not target.valid or target.surface ~= locomotive.surface then
                target = locomotive
            end
        end

        local move = step.move or move_ticks
        if spots.collapsing and (step.name == 'collapse' or step.name == 'goals') then
            move = 1
        end
        waypoints[i] =
        {
            position = position,
            target = target,
            transition_time = move,
            time_to_wait = step.wait or wait_ticks,
            zoom = step.zoom
        }
    end
    player.set_controller(
        {
            type = defines.controllers.cutscene,
            waypoints = waypoints,
            start_position = locomotive.position,
            start_zoom = steps[1].zoom,
            final_transition_time = end_ticks,
            chart_mode_cutoff = map_view_zoom
        })

    local gui = player.gui
    for _, root in pairs({ gui.top, gui.left, gui.screen }) do
        for _, child in pairs(root.children) do
            if child.visible and child.name ~= frame_name then
                child.visible = false
                data.hidden[#data.hidden + 1] = child
            end
        end
    end
    show_step(player, data, 1)
end

function Public.is_in_cutscene(player)
    return this.running[player.index] ~= nil
end

function Public.stop_all_cutscenes()
    for player_index in pairs(this.running) do
        stop(player_index)
    end
end

local seen_token =
    Task.register(
        function (event)
            local player = game.get_player(event.key)
            if not player or not player.valid then
                return
            end
            if event.value then
                this.seen[player.name] = true
            elseif player.connected then
                this.waiting[player.index] = { start_tick = game.tick + start_delay, first_time = true }
            end
        end
    )

local function check_waiting()
    local task_done = Public.is_task_done()
    for player_index, data in pairs(this.waiting) do
        local player = game.get_player(player_index)
        if not player or not player.valid or not player.connected or (data.first_time and Session.get_trusted_player(player)) then
            this.waiting[player_index] = nil
        elseif task_done and game.tick >= data.start_tick then
            data.give_up_tick = data.give_up_tick or game.tick + give_up_ticks
            local spots, ready = prepare_spots(player)
            if spots then
                data.terrain_tick = data.terrain_tick or game.tick + terrain_ticks
                if ready or game.tick > data.terrain_tick then
                    this.waiting[player_index] = nil
                    if data.first_time then
                        this.seen[player.name] = true
                        local current_time = Server.get_current_time()
                        if current_time then
                            Server.set_data(dataset, player.name, true)
                        end
                    end
                    start(player, data.first_time, spots)
                end
            elseif game.tick > data.give_up_tick then
                this.waiting[player_index] = nil
            end
        end
    end
end

local function check_running()
    local task_done = Public.is_task_done()
    local game_lost = Public.get('game_lost')
    for player_index, data in pairs(this.running) do
        local player = game.get_player(player_index)
        local character = data.character
        if not task_done
            or game_lost
            or not player
            or not player.valid
            or player.controller_type ~= defines.controllers.cutscene
            or not character
            or not character.valid then
            stop(player_index)
        else
            local gui = player.gui
            for _, root in pairs({ gui.top, gui.left, gui.screen }) do
                for _, child in pairs(root.children) do
                    if child.visible and child.name ~= frame_name then
                        child.visible = false
                        data.hidden[#data.hidden + 1] = child
                    end
                end
            end
        end
    end
end

Commands.new('intro', { 'mtn_v3_cutscene.command_help' })
    :callback(
        function (player)
            if not player or not player.valid then
                return false
            end
            if this.running[player.index] then
                return false
            end
            local spots, ready = prepare_spots(player)
            if not spots then
                player.print({ 'mtn_v3_cutscene.cannot_start' }, { color = Color.warning })
                return false
            end
            if not ready then
                this.waiting[player.index] = { start_tick = game.tick, first_time = false }
                player.print({ 'mtn_v3_cutscene.loading' }, { color = Color.warning })
                return
            end
            this.waiting[player.index] = nil
            start(player, false, spots)
        end
    )

Gui.on_click(back_button_name, function (event)
    local player = event.player
    local data = this.running[player.index]
    if not data or player.controller_type ~= defines.controllers.cutscene then
        return
    end
    local index = data.index - 1
    if index < 2 then
        return
    end
    player.jump_to_cutscene_waypoint(index - 1)
    show_step(player, data, index)
end)

Gui.on_click(next_button_name, function (event)
    local player = event.player
    local data = this.running[player.index]
    if not data or player.controller_type ~= defines.controllers.cutscene then
        return
    end
    local index = data.index + 1
    if index > #steps then
        return
    end
    player.jump_to_cutscene_waypoint(index - 1)
    show_step(player, data, index)
end)

Gui.on_click(skip_button_name, function (event) stop(event.player.index) end)

Event.add(defines.events.on_player_joined_game, function (event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid or this.seen[player.name] then
        return
    end
    local current_time = Server.get_current_time()
    if current_time then
        Server.try_get_data(dataset, player.name, seen_token)
    else
        this.waiting[player.index] = { start_tick = game.tick + start_delay, first_time = true }
    end
end)

Event.add(defines.events.on_cutscene_waypoint_reached, function (event)
    local data = this.running[event.player_index]
    local index = event.waypoint_index + 1
    if data and steps[index] then
        show_step(game.get_player(event.player_index), data, index)
    end
end)

Event.add(defines.events.on_cutscene_cancelled, function (event)
    stop(event.player_index)
end)

Event.add(defines.events.on_pre_player_left_game, function (event)
    this.waiting[event.player_index] = nil
    stop(event.player_index)
end)

Event.add(defines.events.on_player_removed, function (event)
    this.waiting[event.player_index] = nil
    this.running[event.player_index] = nil
end)

Event.on_nth_tick(15, check_running)
Event.on_nth_tick(60, check_waiting)

return Public
