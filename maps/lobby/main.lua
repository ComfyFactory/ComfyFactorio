-- created by Gerkiz for Comfy ^_^
local Autostash = require 'modules.autostash'
local Commands = require 'utils.commands'
local Event = require 'utils.event'
local Gui = require 'utils.gui'
local Lobby = require 'maps.lobby.table'
local MapInfo = require 'modules.map_info'
local Misc = require 'utils.commands.misc'
local Poll = require 'utils.gui.poll'
local ScenarioRegistry = require 'utils.scenario_registry'
local Server = require 'utils.server'
local Simplex = require 'utils.math.simplex_noise'
local SpamProtection = require 'utils.spam_protection'

local frame_name = Gui.uid_name()
local travel_button_name = Gui.uid_name()
local notice_frame_name = Gui.uid_name()
local notice_close_button_name = Gui.uid_name()
local save_frame_name = Gui.uid_name()
local load_save_button_name = Gui.uid_name()
local new_map_button_name = Gui.uid_name()

local has_space = script.active_mods['space-age'] ~= nil
local void_tile = has_space and 'empty-space' or 'out-of-map'
local big_rock = has_space and 'big-volcanic-rock' or 'big-rock'
local huge_rock = has_space and 'huge-volcanic-rock' or 'huge-rock'
local tunnel_half_width = 5.5
local open_sound = 'utility/console_platform_created'
local closed_sound = 'utility/cannot_build'
local blocked_actions =
{
    defines.input_action.build,
    defines.input_action.build_rail,
    defines.input_action.build_terrain,
    defines.input_action.undo,
    defines.input_action.drop_item,
    defines.input_action.drop_blueprint_record,
    defines.input_action.grab_blueprint_record,
    defines.input_action.import_blueprint,
    defines.input_action.import_blueprint_string,
    defines.input_action.import_blueprints_filtered,
    defines.input_action.open_blueprint_library_gui,
}

ScenarioRegistry.set_scenario(ScenarioRegistry.lobby_scenario)
Autostash.set_enabled(false)
Misc.set_enabled(false)
Poll.set_enabled(false)
Gui.set_disabled_tab('Groups', true)
Gui.set_disabled_tab('Scoreboard', true)
Gui.set_disabled_tab('Config', true)

-- create the holy surface
local function create_surface()
    local surface = game.create_surface(
        Lobby.surface_name,
        {
            width = has_space and 0 or Lobby.map_size,
            height = has_space and 0 or Lobby.map_size,
            default_enable_all_autoplace_controls = false,
            cliff_settings = { cliff_elevation_0 = 1024, richness = 0 },
            autoplace_settings =
            {
                entity = { treat_missing_as_default = false },
                decorative = { treat_missing_as_default = false },
                tile = { treat_missing_as_default = false, settings = has_space and { [void_tile] = {} } or {} }
            }
        }
    )
    surface.freeze_daytime = true
    surface.daytime = 0
    surface.show_clouds = false
    surface.request_to_generate_chunks({ 0, 0 }, math.ceil(Lobby.map_size / 64))
    surface.force_generate_chunk_requests()

    local half = Lobby.map_size / 2
    local seed = surface.map_gen_settings.seed
    local floor, tiles = {}, {}
    for x = -half, half - 1 do
        floor[x] = {}
        for y = -half, half - 1 do
            local center_x, center_y = x + 0.5, y + 0.5
            local is_floor = false
            for _, circle in ipairs(Lobby.circles) do
                local dx, dy = center_x - circle.center.x, center_y - circle.center.y
                local squared = dx * dx + dy * dy
                if not is_floor and squared < (circle.radius + circle.strength * 2) ^ 2 then
                    local angle = math.atan2(dy, dx)
                    local wobble = math.sin(angle * 3 + 1) + math.sin(angle * 7 + 2) * 0.6 + math.sin(angle * 13) * 0.4
                    is_floor = squared < (circle.radius + wobble * circle.strength) ^ 2
                end
            end
            for _, tunnel in ipairs(Lobby.tunnels) do
                if not is_floor then
                    local from, to = tunnel[1], tunnel[2]
                    local length_x, length_y = to.x - from.x, to.y - from.y
                    local length = math.sqrt(length_x * length_x + length_y * length_y)
                    local along = ((center_x - from.x) * length_x + (center_y - from.y) * length_y) / length
                    local across = math.abs((center_x - from.x) * length_y - (center_y - from.y) * length_x) / length
                    is_floor = along > 0 and along < length and across < tunnel_half_width + math.sin(center_x * 0.5) + math.sin(center_y * 0.6)
                end
            end
            floor[x][y] = is_floor
            local name = void_tile
            if is_floor then
                name = has_space and 'space-platform-foundation' or 'dirt-' .. math.min(7, math.floor((Simplex.d2(x * 0.03, y * 0.03, seed) + 1) * 3.5) + 1)
            end
            tiles[#tiles + 1] = { name = name, position = { x, y } }
        end
    end
    surface.set_tiles(tiles, true)
    surface.destroy_decoratives({})

    for x = -half + 1, half - 2 do
        for y = -half + 1, half - 2 do
            local is_edge = floor[x][y] and not (floor[x - 1][y] and floor[x + 1][y] and floor[x][y - 1] and floor[x][y + 1])
            if is_edge and math.random() < 0.3 then
                local name = math.random(1, 4) == 1 and huge_rock or big_rock
                local rock = surface.create_entity({ name = name, position = { x + 0.5, y + 0.5 }, force = 'neutral' })
                if rock then
                    rock.destructible = false
                    rock.minable_flag = false
                end
            end
        end
    end
    game.forces.player.set_spawn_position({ 0, 0 }, surface)
    game.forces.player.chart(surface, { { -half, -half }, { half - 1, half - 1 } })
end

local function update_world()
    local this = Lobby.get()
    local values = Lobby.get_values()
    local minimum_votes = Lobby.get_minimum_votes()
    local seconds = math.max(0, math.ceil(((this.deadline or game.tick) - game.tick) / 60))
    if this.phase == 'voting' then
        this.status = { 'lobby.status_voting', seconds }
    elseif this.phase == 'departing' then
        this.status = { 'lobby.status_departing', { 'lobby.name_' .. this.winner_key }, seconds }
    elseif this.is_full then
        this.status = { 'lobby.no_server' }
    else
        this.status = { 'lobby.status_gathering', this.voters or 0, this.quorum or minimum_votes }
    end
    if this.status_text then
        this.status_text.text = this.status
    end

    for index, display in pairs(this.displays) do
        local slot = this.slots[index]
        local count = this.counts[index]
        if slot.maintenance then
            slot.status = { 'lobby.maintenance' }
        elseif slot.server then
            slot.status = { slot.can_join and 'lobby.occupied_joinable' or 'lobby.occupied' }
        elseif slot.cooldown then
            slot.status = { 'lobby.cooldown', math.ceil(slot.cooldown / 60) }
        elseif slot.closed then
            slot.status = { 'lobby.closed' }
        else
            slot.status = { 'lobby.votes', count or 0 }
        end
        display.votes.text = slot.status

        if slot.available then
            local level = values.idle_glow
            if this.winner then
                level = this.winner == index and 1 or 0
            elseif count then
                local needed = math.max(this.active, minimum_votes) * values.rush_share
                level = 0.5 + 0.5 * math.min(1, count / needed)
            end
            display.plate.color = { r = slot.color[1] * level, g = slot.color[2] * level, b = slot.color[3] * level, a = 255 }
        else
            display.plate.color = { r = 30, g = 30, b = 30, a = 255 }
        end
    end
end

local function draw_world()
    local this = Lobby.get()
    local values = Lobby.get_values()
    this.drawn_settings = Lobby.get_settings()
    local surface = game.get_surface(Lobby.surface_name)
    for _, display in pairs(this.displays or {}) do
        for _, object in pairs(display) do
            object.destroy()
        end
    end
    this.displays = {}
    for index = 1, Lobby.plate_count do
        local key = this.slots[index].key
        local destination = Lobby.scenarios[key]
        local plate = Lobby.plates[index]
        local x, y = plate.center.x, plate.left_top.y
        local color = values.colors[((plate.group or index) - 1) % #values.colors + 1]
        this.slots[index].color = color
        local display = {}
        if plate.sign and values.show_center_text then
            display.sign = rendering.draw_text(
                {
                    text = { 'lobby.name_' .. key },
                    surface = surface,
                    target = plate.sign,
                    color = color,
                    scale = 1.75,
                    font = 'count-font',
                    alignment = 'center',
                    vertical_alignment = 'middle'
                }
            )
        end
        display.plate = rendering.draw_rectangle(
            {
                surface = surface,
                left_top = plate.left_top,
                right_bottom = plate.right_bottom,
                color = { r = 30, g = 30, b = 30, a = 255 },
                filled = true,
                draw_on_ground = true
            }
        )
        display.border = rendering.draw_rectangle(
            {
                surface = surface,
                left_top = plate.left_top,
                right_bottom = plate.right_bottom,
                color = { r = 100, g = 100, b = 100, a = 255 },
                width = 8,
                filled = false,
                draw_on_ground = true
            }
        )
        display.icon = rendering.draw_sprite(
            {
                sprite = destination and destination.icon or Lobby.mystery_icon,
                surface = surface,
                target = { x, y - 4.9 }
            }
        )
        display.chart_icon = rendering.draw_sprite(
            {
                sprite = destination and destination.icon or Lobby.mystery_icon,
                surface = surface,
                target = plate.center,
                sprite_width = values.chart_icon_size,
                sprite_height = values.chart_icon_size,
                render_mode = 'chart'
            }
        )
        display.title = rendering.draw_text(
            {
                text = { 'lobby.name_' .. key },
                surface = surface,
                target = { x, y - 3.5 },
                color = color,
                scale = 2.1,
                font = 'count-font',
                alignment = 'center',
                vertical_alignment = 'middle'
            }
        )
        display.description = rendering.draw_text(
            {
                text = { 'lobby.desc_' .. key },
                surface = surface,
                target = { x, y - 2.4 },
                color = { 255, 255, 255 },
                font = 'default-game',
                alignment = 'center',
                vertical_alignment = 'middle'
            }
        )
        display.votes = rendering.draw_text(
            {
                text = '',
                surface = surface,
                target = { x, y - 1.3 },
                color = { 255, 230, 90 },
                scale = 1.25,
                font = 'default-game',
                alignment = 'center',
                vertical_alignment = 'middle'
            }
        )
        this.displays[index] = display
    end
    if this.chart_text and this.chart_text.valid then
        this.chart_text.destroy()
    end
    this.chart_text = rendering.draw_text(
        {
            text = { 'lobby.chart_text' },
            surface = surface,
            target = { 0, 10 - Lobby.map_size / 2 },
            color = { 255, 255, 255 },
            scale = values.chart_text_scale,
            font = 'count-font',
            alignment = 'center',
            vertical_alignment = 'middle',
            render_mode = 'chart'
        }
    )
    if this.status_text and this.status_text.valid then
        this.status_text.destroy()
    end
    this.status_text = nil
    if values.show_center_text then
        this.status_text = rendering.draw_text(
            {
                text = '',
                surface = surface,
                target = { 0, -3 },
                color = { 255, 255, 255 },
                scale = 2.8,
                font = 'count-font',
                alignment = 'center',
                vertical_alignment = 'middle'
            }
        )
    end
    update_world()
end

local function update_player(player)
    local this = Lobby.get()
    local save_frame = player.gui.left[save_frame_name]
    if this.phase == 'departing' and this.saved_at then
        if not save_frame then
            save_frame = player.gui.left.add({ type = 'frame', name = save_frame_name, direction = 'vertical', caption = { 'lobby.name_' .. this.winner_key } })
            local age = { 'lobby.save_age_unknown' }
            local now = Server.get_current_time()
            if now then
                local minutes = math.max(math.floor((now - this.saved_at) / 60), 0)
                age = { 'lobby.save_age_minutes', minutes }
                if minutes >= 60 then
                    age = { 'lobby.save_age_hours', math.floor(minutes / 60) }
                end
            end
            local label = save_frame.add({ type = 'label', name = 'message', caption = { 'lobby.save_found', age } })
            label.style.single_line = false
            label.style.maximal_width = 300
            local buttons = save_frame.add({ type = 'flow', name = 'buttons', direction = 'horizontal' })
            buttons.add({ type = 'button', name = load_save_button_name })
            buttons.add({ type = 'button', name = new_map_button_name })
        end
        local load_votes, new_votes = 0, 0
        for _, voter in pairs(game.connected_players) do
            local vote = this.save_votes[voter.index]
            if vote == 'load' then
                load_votes = load_votes + 1
            elseif vote == 'new' then
                new_votes = new_votes + 1
            end
        end
        local own_vote = this.save_votes[player.index]
        local load_button = save_frame.buttons[load_save_button_name]
        load_button.caption = { 'lobby.save_load', load_votes }
        load_button.toggled = own_vote == 'load'
        local new_button = save_frame.buttons[new_map_button_name]
        new_button.caption = { 'lobby.save_new', new_votes }
        new_button.toggled = own_vote == 'new'
    elseif save_frame then
        save_frame.destroy()
    end
    local frame = player.gui.left[frame_name]
    if this.phase ~= 'voting' then
        if frame then
            frame.destroy()
        end
        return
    end
    if not frame then
        frame = player.gui.left.add({ type = 'frame', name = frame_name, direction = 'vertical', caption = { 'lobby.frame_title' } })
        local status = frame.add({ type = 'label', name = 'status' })
        status.style.single_line = false
        status.style.maximal_width = 300
        status.style.font = 'default-bold'
        local scroll = frame.add({ type = 'scroll-pane', name = 'scroll', horizontal_scroll_policy = 'never' })
        scroll.style.maximal_height = 280
        local new_grid = scroll.add({ type = 'table', name = 'grid', column_count = 3 })
        for index = 1, Lobby.plate_count do
            local key = this.slots[index].key
            local button = new_grid.add({ type = 'button', name = travel_button_name .. index, caption = { 'lobby.name_' .. key }, tags = { lobby_plate = index } })
            button.style.width = 170
            local bar = new_grid.add({ type = 'progressbar', name = 'bar_' .. index, value = 0 })
            bar.style.width = 90
            bar.style.color = this.slots[index].color
            new_grid.add({ type = 'label', name = 'votes_' .. index, caption = '0' })
        end
    end
    frame.status.caption = this.status
    local grid = frame.scroll.grid
    for index = 1, Lobby.plate_count do
        local count = this.counts[index] or 0
        local slot = this.slots[index]
        local button = grid[travel_button_name .. index]
        button.enabled = slot.available or slot.maintenance or slot.can_join or false
        button.tooltip = slot.available and { 'lobby.travel_tooltip', { 'lobby.desc_' .. slot.key } } or slot.status
        grid['bar_' .. index].value = this.voters > 0 and count / this.voters or 0
        grid['votes_' .. index].caption = tostring(count)
    end
end

local function prompt_player(player, slot)
    if slot.maintenance then
        local settings = Lobby.get_settings()
        local entry = settings.maintenance[slot.key]
        local message = type(entry) == 'table' and entry.message
        if type(message) ~= 'string' or message == '' then
            message = { 'lobby.maintenance_default' }
        end

        local old_frame = player.gui.screen[notice_frame_name]
        if old_frame then
            old_frame.destroy()
        end
        local frame = player.gui.screen.add({ type = 'frame', name = notice_frame_name, direction = 'vertical', caption = { 'lobby.name_' .. slot.key } })
        local label = frame.add({ type = 'label', name = 'message', caption = message })
        label.style.single_line = false
        label.style.maximal_width = 400
        label.style.minimal_width = 220
        label.style.bottom_margin = 8
        frame.add({ type = 'button', name = notice_close_button_name, caption = { 'lobby.notice_close' } })
        frame.auto_center = true
        player.opened = frame
        return true
    end

    local instance = ScenarioRegistry.get_joinable_instance(slot.server_id)
    if not instance then
        return false
    end
    player.connect_to_server(
        {
            address = instance.public_address .. ':' .. instance.game_port,
            name = instance.name,
            description = { 'lobby.join_description', { 'lobby.name_' .. slot.key } }
        }
    )
    return true
end

local function new_round()
    local this = Lobby.get()
    local surface = game.get_surface(Lobby.surface_name)
    local keys = {}
    for key in pairs(Lobby.scenarios) do
        keys[#keys + 1] = key
    end
    table.sort(keys)
    for i = #keys, 2, -1 do
        local j = math.random(i)
        keys[i], keys[j] = keys[j], keys[i]
    end
    this.slots = {}
    for i, key in ipairs(keys) do
        this.slots[i] = { key = key, available = true }
    end
    this.slots[Lobby.plate_count] = { key = Lobby.mystery, available = true }
    this.phase = 'gathering'
    this.departures = this.departures or {}
    this.deadline = nil
    this.winner = nil
    this.winner_key = nil
    this.saved_at = nil
    this.save_votes = {}
    this.counts = {}
    this.voters = 0
    this.quorum = Lobby.get_minimum_votes()
    for _, player in pairs(game.connected_players) do
        if player.physical_surface_index == surface.index then
            local position = player.physical_position
            for _, plate in ipairs(Lobby.plates) do
                if position.x >= plate.left_top.x and position.x <= plate.right_bottom.x and position.y >= plate.left_top.y and position.y <= plate.right_bottom.y then
                    local center = surface.find_non_colliding_position('character', { 0, 0 }, 10, 0.5)
                    player.teleport(center or { 0, 0 }, surface)
                    break
                end
            end
        end
    end
    for _, player in pairs(game.players) do
        local frame = player.gui.left[frame_name]
        if frame then
            frame.destroy()
        end
        local save_frame = player.gui.left[save_frame_name]
        if save_frame then
            save_frame.destroy()
        end
    end
    draw_world()
end

local function close_vote()
    local this = Lobby.get()
    local values = Lobby.get_values()
    local best, tied = 0, {}
    for index = 1, Lobby.plate_count do
        local count = this.counts[index] or 0
        if count > best then
            best, tied = count, { index }
        elseif count == best and count > 0 then
            tied[#tied + 1] = index
        end
    end
    if best == 0 then
        return false
    end
    local winner = tied[math.random(#tied)]
    local key = this.slots[winner].key
    if key == Lobby.mystery then
        local free = {}
        for _, slot in ipairs(this.slots) do
            if slot.key ~= Lobby.mystery and slot.available then
                free[#free + 1] = slot.key
            end
        end
        if #free == 0 then
            return false
        end
        key = free[math.random(#free)]
        game.print({ 'lobby.mystery_revealed', { 'lobby.name_' .. key } })
    else
        game.print({ 'lobby.vote_won', { 'lobby.name_' .. key }, this.counts[winner], this.voters })
    end
    this.winner = winner
    this.winner_key = key
    this.phase = 'departing'
    this.deadline = game.tick + values.departure_seconds * 60
    local saves = Server.get_scenario_saves()
    this.saved_at = saves[Lobby.scenarios[key].scenario]
    this.save_votes = {}
    if this.saved_at then
        this.deadline = game.tick + values.save_choice_seconds * 60
        game.print({ 'lobby.save_available', { 'lobby.name_' .. key }, values.save_choice_seconds })
    end
    return true
end

local function on_step_tick()
    local this = Lobby.get()
    if this.restart_at and game.tick >= this.restart_at then
        this.restart_at = nil
        Server.start_scenario(ScenarioRegistry.lobby_scenario)
        return
    end
    if not this.phase then
        return
    end
    local surface = game.get_surface(Lobby.surface_name)
    local settings = Lobby.get_settings()
    local values = Lobby.get_values()
    local maintenance = settings.maintenance
    local minimum_votes = Lobby.get_minimum_votes()
    local preset_servers = Lobby.get_servers()
    local previous_phase = this.phase

    if this.drawn_settings ~= settings then
        draw_world()
    end

    local instances = Server.get_instances()
    local server_id = Server.get_server_id()
    local servers, busy = {}, {}
    for id, instance in pairs(instances) do
        if instance.number then
            busy[instance.number] = true
        end
        if id ~= server_id and instance.scenario then
            servers[instance.scenario] = { id = id, name = instance.name }
        end
    end
    local free_servers = 0
    for _, number in pairs(preset_servers) do
        if not busy[number] then
            free_servers = free_servers + 1
        end
    end
    for key in pairs(this.departures) do
        if not servers[Lobby.scenarios[key].scenario] then
            free_servers = free_servers - 1
        end
    end

    if this.phase == 'departing' and game.tick >= this.deadline then
        local key = this.winner_key
        local scenario = Lobby.scenarios[key].scenario
        local entry = maintenance[key]
        if type(entry) == 'table' and entry.active == true then
            game.print({ 'lobby.maintenance_cancelled', { 'lobby.name_' .. key } })
        elseif servers[scenario] then
            game.print({ 'lobby.already_running', { 'lobby.name_' .. key }, servers[scenario].name })
        elseif free_servers <= 0 then
            game.print({ 'lobby.no_server' })
        else
            this.departures[key] = game.tick + values.launch_timeout_seconds * 60
            free_servers = free_servers - 1
            local load_votes, new_votes = 0, 0
            if this.saved_at then
                for _, player in pairs(game.connected_players) do
                    local vote = this.save_votes[player.index]
                    if vote == 'load' then
                        load_votes = load_votes + 1
                    elseif vote == 'new' then
                        new_votes = new_votes + 1
                    end
                end
            end
            local load_save = load_votes > new_votes
            if load_save then
                game.print({ 'lobby.save_loading', { 'lobby.name_' .. key } })
                Server.to_discord_embed('The lobby has voted! Continuing the latest save of: ' .. scenario)
            else
                game.print({ 'lobby.map_starting', { 'lobby.name_' .. key } })
                Server.to_discord_embed('The lobby has voted! Next map: ' .. scenario)
            end
            Server.start_preset(scenario, preset_servers, load_save)
        end
        new_round()
    end

    local standing = {}
    for _, player in pairs(game.connected_players) do
        if player.character and player.physical_surface_index == surface.index then
            local position = player.physical_position
            for index, plate in ipairs(Lobby.plates) do
                if position.x >= plate.left_top.x and position.x <= plate.right_bottom.x and position.y >= plate.left_top.y and position.y <= plate.right_bottom.y then
                    standing[player.index] = index
                    break
                end
            end
        end
    end

    if this.phase ~= 'departing' then
        local now = Server.get_current_time()
        local recent = Server.get_recent_scenarios()
        local cooldown = values.cooldown_minutes * 60
        local available, resting = 0, {}
        for _, slot in ipairs(this.slots) do
            if slot.key ~= Lobby.mystery then
                local scenario = Lobby.scenarios[slot.key].scenario
                local server = servers[scenario]
                local entry = maintenance[slot.key]
                slot.server = server and server.name
                slot.server_id = server and server.id
                slot.maintenance = type(entry) == 'table' and entry.active == true
                slot.can_join = not slot.maintenance and ScenarioRegistry.get_joinable_instance(slot.server_id) ~= nil
                slot.cooldown = nil
                if not slot.server and not slot.maintenance then
                    local ended_at = recent[scenario]
                    if now and ended_at and cooldown > 0 and ended_at + cooldown > now then
                        slot.cooldown = math.min(ended_at + cooldown - now, cooldown)
                        resting[#resting + 1] = slot
                    else
                        available = available + 1
                    end
                end
            end
        end
        table.sort(
            resting,
            function (a, b)
                if a.cooldown == b.cooldown then
                    return a.key < b.key
                end
                return a.cooldown < b.cooldown
            end
        )
        for i = 1, math.min(#resting, values.minimum_choices - available) do
            resting[i].cooldown = nil
        end
        this.slots[Lobby.plate_count].closed = available == 0 and #resting == 0
        for _, slot in ipairs(this.slots) do
            slot.available = not slot.server and not slot.closed and not slot.maintenance and not slot.cooldown
        end

        local counts, voters, active, best = {}, 0, 0, 0
        for _, player in pairs(game.connected_players) do
            if player.character and player.afk_time < values.afk_seconds * 60 and player.physical_surface_index == surface.index then
                active = active + 1
                local index = standing[player.index]
                if index and this.slots[index].available then
                    counts[index] = (counts[index] or 0) + 1
                    best = math.max(best, counts[index])
                    voters = voters + 1
                end
            end
        end
        this.counts = counts
        this.voters = voters
        this.active = active
        this.quorum = math.max(minimum_votes, math.ceil(active * values.quorum_share))

        if this.phase == 'gathering' then
            this.is_full = free_servers <= 0
            if voters >= this.quorum and not this.is_full then
                this.phase = 'voting'
                this.deadline = game.tick + values.voting_seconds * 60
                game.print({ 'lobby.vote_started', values.voting_seconds })
            end
        elseif voters == 0 then
            this.phase = 'gathering'
            this.deadline = nil
        else
            local rush_deadline = game.tick + values.rush_seconds * 60
            local has_minimum = voters >= minimum_votes
            if has_minimum and best >= active * values.rush_share and this.deadline > rush_deadline then
                this.deadline = rush_deadline
                game.print({ 'lobby.vote_rushed', values.rush_seconds })
            end
            if game.tick >= this.deadline then
                if has_minimum then
                    close_vote()
                else
                    this.phase = 'gathering'
                    this.deadline = nil
                    game.print({ 'lobby.too_few_votes', minimum_votes })
                end
            end
        end
    end

    for key, deadline in pairs(this.departures) do
        local server = servers[Lobby.scenarios[key].scenario]
        local instance = ScenarioRegistry.get_joinable_instance(server and server.id)
        if instance then
            this.prompted = this.prompted or {}
            for _, player in pairs(game.connected_players) do
                this.prompted[player.index] = server.id
                player.connect_to_server(
                    {
                        address = instance.public_address .. ':' .. instance.game_port,
                        name = instance.name,
                        description = { 'lobby.travel_description', { 'lobby.name_' .. key } }
                    }
                )
            end
            this.departures[key] = nil
            game.print({ 'lobby.map_ready', { 'lobby.name_' .. key } })
        elseif game.tick >= deadline then
            this.departures[key] = nil
            game.print({ 'lobby.launch_failed', { 'lobby.name_' .. key } })
        end
    end

    local was_prompted, was_standing = this.prompted or {}, this.standing or {}
    this.prompted = {}
    this.standing = standing
    for _, player in pairs(game.connected_players) do
        if player.character and player.physical_surface_index == surface.index then
            local index = standing[player.index]
            local slot = index and this.slots[index]
            local reason = slot and (slot.maintenance and 'maintenance' or slot.server_id)
            local last_reason = was_prompted[player.index]
            if last_reason == 'maintenance' and reason ~= 'maintenance' then
                local notice_frame = player.gui.screen[notice_frame_name]
                if notice_frame then
                    notice_frame.destroy()
                end
            end
            if reason and (last_reason == reason or prompt_player(player, slot)) then
                this.prompted[player.index] = reason
            end
            if slot and was_standing[player.index] ~= index then
                player.play_sound({ path = (slot.available or slot.can_join) and open_sound or closed_sound })
                if this.phase == 'gathering' and slot.available then
                    local missing_votes = this.quorum - this.voters
                    if missing_votes > 0 then
                        player.print({ 'lobby.players_needed', missing_votes, { 'lobby.name_' .. slot.key } })
                    end
                end
            end
        end
    end

    update_world()
    if this.phase ~= previous_phase or game.tick % 60 == 0 then
        for _, player in pairs(game.connected_players) do
            update_player(player)
        end
    end
end

local function on_init()
    local info = MapInfo.get_map_information()
    info.localised_category = 'lobby'
    info.main_caption_color = { r = 255, g = 190, b = 90 }
    info.sub_caption_color = { r = 170, g = 170, b = 170 }

    local default_group = game.permissions.get_group('Default')
    for _, action in ipairs(blocked_actions) do
        default_group.set_allows_action(action, false)
    end

    game.forces.player.character_running_speed_modifier = 0.5
    create_surface()
    new_round()
end

local function on_player_joined_game(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end
    if player.physical_surface.name ~= Lobby.surface_name then
        local surface = game.get_surface(Lobby.surface_name)
        local position = surface.find_non_colliding_position('character', { 0, 0 }, 10, 0.5)
        player.teleport(position or { 0, 0 }, surface)
    end
    update_player(player)
end

local function on_player_left_game()
    local this = Lobby.get()
    if this.restart_at and #game.connected_players == 0 then
        this.restart_at = nil
        Server.start_scenario(ScenarioRegistry.lobby_scenario)
    end
end

local function on_player_respawned(event)
    local player = game.get_player(event.player_index)
    if player and player.valid and player.physical_surface.name ~= Lobby.surface_name then
        local surface = game.get_surface(Lobby.surface_name)
        local position = surface.find_non_colliding_position('character', { 0, 0 }, 10, 0.5)
        player.teleport(position or { 0, 0 }, surface)
    end
end

local function on_chart_tick()
    local surface = game.get_surface(Lobby.surface_name)
    if not surface or #game.connected_players == 0 then
        return
    end
    local half = Lobby.map_size / 2
    game.forces.player.chart(surface, { { -half, -half }, { half - 1, half - 1 } })
end

local function on_start_scenario_refused(event)
    local this = Lobby.get()
    for key in pairs(this.departures) do
        if Lobby.scenarios[key].scenario == event.scenario then
            this.departures[key] = nil
            if event.server_name then
                game.print({ 'lobby.already_running', { 'lobby.name_' .. key }, event.server_name })
            elseif event.no_server then
                game.print({ 'lobby.no_server' })
            else
                game.print({ 'lobby.launch_failed', { 'lobby.name_' .. key } })
            end
            return
        end
    end
end

local function on_gui_click(event)
    local element = event.element
    if not element or not element.valid or not element.tags.lobby_plate then
        return
    end
    local player = game.get_player(event.player_index)
    if not player or not player.valid or not player.character then
        return
    end
    if SpamProtection.is_spamming(player, nil, 'Lobby Travel') then
        return
    end
    local this = Lobby.get()
    if this.phase ~= 'voting' then
        return
    end
    local slot = this.slots[element.tags.lobby_plate]
    if slot.maintenance or slot.server then
        prompt_player(player, slot)
    elseif slot.available then
        local surface = game.get_surface(Lobby.surface_name)
        local plate = Lobby.plates[element.tags.lobby_plate]
        local position = surface.find_non_colliding_position('character', plate.center, 2.5, 0.5)
        if position then
            player.teleport(position, surface)
        end
    end
end

local function on_gui_closed(event)
    local element = event.element
    if element and element.valid and element.name == notice_frame_name then
        element.destroy()
    end
end

Commands.new('lobby_reroll', 'Shuffle and restart.')
    :require_admin()
    :callback(
        function (player)
            local this = Lobby.get()
            if this.phase ~= 'gathering' and this.phase ~= 'voting' then
                player.print('The vote is already over.')
                return
            end
            new_round()
            game.print({ 'lobby.rerolled' })
        end
    )

Commands.new('lobby_close_vote', 'Closes the vote so players can join early.')
    :require_admin()
    :callback(
        function (player)
            local this = Lobby.get()
            if this.phase ~= 'gathering' and this.phase ~= 'voting' then
                player.print('The vote is already over.')
                return
            end
            local closed = close_vote()
            if not closed then
                player.print('Nobody is standing on a plate.')
            end
        end
    )

Commands.new('lobby_maintenance', 'Enable or disable map with a message!')
    :require_admin()
    :add_parameter('map', false, 'any')
    :add_parameter('message/off', true, 'any')
    :skip_param_validation()
    :callback(
        function (player, parameter)
            local name, message = parameter:match('^%s*(%S+)%s*(.-)%s*$')
            local key
            for destination_key, destination in pairs(Lobby.scenarios) do
                if name and (destination_key == name:lower() or destination.scenario:lower() == name:lower()) then
                    key = destination_key
                end
            end
            if not key then
                local keys = {}
                for destination in pairs(Lobby.scenarios) do
                    keys[#keys + 1] = destination
                end
                table.sort(keys)
                player.print('Unknown map. Choose one of: ' .. table.concat(keys, ', '))
                return
            end
            local settings = Lobby.get_settings()
            if message:lower() == 'off' then
                settings.maintenance[key] = { active = false, message = '' }
                Lobby.save_settings()
                player.print(key .. ' is open again.')
                return
            end
            settings.maintenance[key] = { active = true, message = message }
            Lobby.save_settings()
            player.print(key .. ' is now under maintenance.')
        end
    )

Gui.on_click(
    notice_close_button_name,
    function (event)
        local frame = event.player.gui.screen[notice_frame_name]
        if frame then
            frame.destroy()
        end
    end
)

Gui.on_click(
    load_save_button_name,
    function (event)
        local this = Lobby.get()
        if this.phase ~= 'departing' or not this.saved_at then
            return
        end
        this.save_votes[event.player.index] = 'load'
        update_player(event.player)
    end
)

Gui.on_click(
    new_map_button_name,
    function (event)
        local this = Lobby.get()
        if this.phase ~= 'departing' or not this.saved_at then
            return
        end
        this.save_votes[event.player.index] = 'new'
        update_player(event.player)
    end
)

Server.on_scenario_changed(
    ScenarioRegistry.lobby_scenario,
    function (data)
        local scenario = data.scenario
        if scenario ~= ScenarioRegistry.lobby_scenario then
            return
        end
        local this = Lobby.get()
        if this.restart_at then
            return
        end
        Server.output_script_data('Received new changes from backend.')
        if #game.connected_players == 0 then
            Server.start_scenario(scenario)
            return
        end
        local values = Lobby.get_values()
        this.restart_at = game.tick + values.restart_seconds * 60
        game.print({ 'lobby.restarting', values.restart_seconds })
    end
)

Event.on_init(on_init)
Event.on_nth_tick(Lobby.step_ticks, on_step_tick)
Event.on_nth_tick(Lobby.chart_ticks, on_chart_tick)
Event.add(ServerCommands.events.on_server_started, Lobby.load_settings)
Event.add(ServerCommands.events.on_start_scenario_refused, on_start_scenario_refused)
Event.add(defines.events.on_player_joined_game, on_player_joined_game)
Event.add(defines.events.on_player_left_game, on_player_left_game)
Event.add(defines.events.on_player_respawned, on_player_respawned)
Event.add(defines.events.on_gui_click, on_gui_click)
Event.add(defines.events.on_gui_closed, on_gui_closed)
