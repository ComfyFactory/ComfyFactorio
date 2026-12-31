local Event = require 'utils.event'
local Color = require 'utils.color_presets'
local Global = require 'utils.global'
local Gui = require 'utils.gui'
local Task = require 'utils.task_token'
local Where = require 'utils.commands.where'
local Math2D = require 'math2d'
local WPT = require 'maps.mountain_fortress_v3.table'
local Session = require 'utils.datastore.session_data'
local AG = require 'utils.antigrief'
local Core = require 'utils.core'
local Discord = require 'utils.discord_handler'
local Server = require 'utils.server'
local Collapse = require 'modules.collapse'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local Math = require 'utils.math.math'
local zone_settings = WPT.zone_settings

local this = {}

local player_frame_name = Where.player_frame_name
local chest_converter_frame_for_player_name = Gui.uid_name()
local convert_chest_to_linked = Gui.uid_name()
local item_name_frame_name = Gui.uid_name()
local close_name = Gui.uid_name()

local container_check_interval = 10
local container_check_slots = 12

local deepcopy = table.deepcopy
local insert = table.insert
local pairs = pairs
local Public = {}

Global.register(
    this,
    function (tbl)
        this = tbl
    end
)

local remove_chest

function Public.get(key)
    if key then
        return this[key]
    else
        return this
    end
end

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

local clear_chest_token =
    Task.register(
        function (event)
            local entity = event.entity
            if not entity or not entity.valid then
                return
            end
            local link_id = event.link_id

            if link_id then
                entity.link_id = link_id
            end

            entity.get_inventory(defines.inventory.chest).clear()
            entity.destroy()
        end
    )

local create_clear_chest_token =
    Task.register(
        function (event)
            local surface = game.get_surface('gulag')
            local entity = surface.create_entity { name = 'linked-chest', position = { x = -62, y = -6 }, force = game.forces.player }
            if not entity or not entity.valid then
                return
            end

            local link_id = event.link_id
            if link_id then
                entity.link_id = link_id
            end

            entity.get_inventory(defines.inventory.chest).clear()
            entity.destroy()
        end
    )

local remove_all_linked_items_token =
    Task.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end

            player.remove_item({ name = 'linked-chest', count = 99999 })
        end
    )

local function create_message(player, action, source_position, destination_position)
    if not this.notify_discord then
        return
    end

    local data =
    {
        title = 'Mountain_fortress_v3',
        description = 'Linked chests action was triggered.',
        fields =
        {
            {
                title = player.name,
                description = action
            },
            {
                title = 'Source position:',
                description = '{x = ' .. source_position.x .. ', y = ' .. source_position.y .. '}'
            }
        },

    }
    if destination_position then
        data.fields[#data.fields + 1] =
        {
            title = 'Destination position:',
            description = '{x = ' .. destination_position.x .. ', y = ' .. destination_position.y .. '}'
        }
    end

    Discord.send_notification(data)
end

local function draw_convert_chest_button(parent, entity)
    local frame = parent[chest_converter_frame_for_player_name]
    if frame and frame.valid then
        Gui.destroy(frame)
    end

    local anchor =
    {
        gui = defines.relative_gui_type.container_gui,
        position = defines.relative_gui_position.right
    }
    frame =
        parent.add
        {
            type = 'frame',
            name = chest_converter_frame_for_player_name,
            anchor = anchor,
            direction = 'vertical'
        }

    local button =
        frame.add
        {
            type = 'sprite-button',
            sprite = 'item/' .. entity.name,
            name = convert_chest_to_linked,
            style = Gui.button_style,
            tooltip = { 'mtn_v3_linked_chests.convert_tooltip', this.cost_to_convert }
        }
    Gui.set_data(button, entity)
end

local function uid_counter()
    this.uid_counter = this.uid_counter + 1

    if this.uid_counter > 4294967295 then
        this.uid_counter = 5000
    end

    return this.uid_counter
end

local function validate_player(player)
    if not player then
        return false
    end
    if not player.valid then
        return false
    end
    if not player.character then
        return false
    end
    if not player.connected then
        return false
    end
    return true
end

local function does_exists(unit_number)
    local containers = this.main_containers
    if containers.index == 1 then
        return false
    end

    if containers[unit_number] then
        return true
    else
        return false
    end
end

local function check_link_id(entity)
    local containers = this.main_containers
    for _, container in pairs(containers) do
        if container and container.link_id == entity.link_id then
            return container
        end
    end
end

local function add_object(unit_number, state)
    local containers = this.main_containers

    if not containers[unit_number] then
        containers[unit_number] = state
    end

    return containers[unit_number]
end

local function remove_object(unit_number)
    this.main_containers[unit_number] = nil
end

local function fetch_container(unit_number)
    return this.main_containers[unit_number]
end

local function fetch_share(text)
    local containers = this.main_containers
    for unit_number, container in pairs(containers) do
        if container.share.name == text then
            return true, unit_number, container
        end
    end
    return false
end

local function create_chest(entity, name, mode, icw)
    entity.disabled_by_script = true
    entity.destructible = false
    local unit_number = entity.unit_number

    local previous = check_link_id(entity)

    if not previous then
        entity.link_id = uid_counter()
        entity.get_inventory(defines.inventory.chest).set_bar(1)
    end

    if not does_exists(unit_number) then
        local container =
        {
            chest = entity,
            unit_number = unit_number,
            mode = 2,
            icw = icw or false,
            link_id = entity.link_id,
            share =
            {
                name = name or entity.unit_number
            }
        }

        if previous then
            container.linked_to = previous.unit_number
            container.link_id = previous.link_id
            container.chest.link_id = previous.link_id
            container.mode = 2
            container.chest.minable_flag = false
            container.chest.destructible = false
        end

        if mode then
            container.mode = mode
            entity.get_inventory(defines.inventory.chest).set_bar()
        end

        add_object(unit_number, container)
        return true
    end
    return false
end

local function restore_links(unit_number)
    local containers = this.main_containers
    local source_container = fetch_container(unit_number)
    if not source_container then
        return
    end
    local new_unit_number
    for _, container in pairs(containers) do
        if container.chest and container.chest.valid and container.linked_to == unit_number then
            container.linked_to = nil
            if not new_unit_number then
                container.mode = 1
                new_unit_number = container.unit_number
                container.share.name = source_container.share.name
            elseif new_unit_number and new_unit_number ~= container.unit_number then
                container.linked_to = new_unit_number
            end
            container.link_id = source_container.link_id
            container.chest.link_id = source_container.link_id
        end
    end
end

local function restore_link(unit_number, new_unit_number)
    local containers = this.main_containers
    local source_container = fetch_container(unit_number)
    if not source_container then
        return
    end
    for _, container in pairs(containers) do
        if container.chest and container.chest.valid and container.linked_to == unit_number then
            container.linked_to = new_unit_number
            container.link_id = source_container.link_id
            container.chest.link_id = source_container.link_id
        end
    end
end

remove_chest = function (unit_number)
    restore_links(unit_number)
    remove_object(unit_number)
end

local function refund_player(source_player)
    source_player.insert({ name = 'coin', count = this.cost_to_convert })
    source_player.remove_item({ name = 'linked-chest', count = 99999 })

    Task.set_timeout_in_ticks(10, remove_all_linked_items_token, { player_index = source_player.index })
end

local function on_entity_died(event)
    local entity = event.entity
    if not entity or not entity.valid then
        return
    end
    if not this.valid_chests[entity.name] then
        return
    end

    local unit_number = entity.unit_number
    remove_chest(unit_number)
end

local function on_pre_player_mined_item(event)
    local entity = event.entity
    if not entity or not entity.valid then
        return
    end
    local player = game.get_player(event.player_index)
    if not player then
        return
    end
    if not this.valid_chests[entity.name] then
        return
    end
    if this.disable_normal_placement then
        refund_player(player)
    end
    AG.append_scenario_history(player, entity, player.name .. ' mined chest (' .. entity.unit_number .. ')')
    create_message(player, 'Mined chest', entity.position, nil)
    remove_chest(entity.unit_number)

    local data = this.linked_gui[player.name]
    if not data then
        return
    end
    data.frame.destroy()
end

--- Iterates all chests.
---@return table
local function fetch_carriages_chests()
    local t = {}
    local loco_surface = WPT.get('loco_surface')
    if not loco_surface then
        return t
    end

    local locomotive = WPT.get('locomotive')
    if not locomotive or not locomotive.valid then
        return t
    end
    local carriages = locomotive.train.carriages
    if not carriages or #carriages == 0 then
        return t
    end

    local adjusted_zones = WPT.get('adjusted_zones')



    for index, unit in pairs(carriages) do
        if unit and unit.valid then
            local matched = false

            local chests = {}

            for i = 1, 16 do
                local chest_name = 'wagon_' .. unit.unit_number .. '_' .. i
                local _, _, container = fetch_share(chest_name)
                if container and container.chest and container.chest.valid then
                    matched = true
                    insert(chests, container)
                end
            end

            if matched then
                t[#t + 1] =
                {
                    index = index,
                    name = unit.name,
                    chests = chests,
                }
            else
                t[#t + 1] =
                {
                    index = index,
                    name = unit.name,
                    chests = {}
                }
            end
        end
    end

    if adjusted_zones.reversed then
        local reversed = {}
        for i = #t, 1, -1 do
            t[i].index = #reversed + 1
            reversed[#reversed + 1] = t[i]
        end

        t = reversed
    end

    return t
end

local function refresh_main_frame(data)
    local player = data.player
    local unit_number = data.unit_number

    local container = fetch_container(unit_number)
    if not container then
        return
    end
    local entity = container.chest
    if not entity or not entity.valid then
        return
    end

    local player_gui = this.linked_gui[player.name]
    if not player_gui then
        return
    end

    local trusted_player = Session.get_trusted_player(player)
    local volatile_tbl = player_gui.volatile_tbl

    volatile_tbl.clear()

    local mode = container.mode

    if mode ~= 2 then
        if container and container.linked_to then
            container.linked_to = nil
        end
    end

    if mode == 1 then
        local share_tbl = volatile_tbl.add { type = 'table', column_count = 8, name = 'share_tbl' }
        local share_one_bottom_flow = share_tbl.add { type = 'flow' }
        share_one_bottom_flow.style.minimal_width = 40

        local share_two_label = share_one_bottom_flow.add({ type = 'label', caption = { 'mtn_v3_linked_chests.share_name' } })
        share_two_label.style.font = 'heading-2'
        local share_two_text = share_one_bottom_flow.add({ type = 'textfield', name = 'share_name', text = container.share.name })
        share_two_text.enabled = false
        share_two_text.style.width = 150
        share_two_text.allow_decimal = true
        share_two_text.allow_negative = false
        share_two_text.style.minimal_width = 25
    elseif mode == 2 then
        local linker_tooltip = { 'mtn_v3_linked_chests.link_info' }

        if container then
            local disconnect = volatile_tbl.add { type = 'table', column_count = 2, name = 'disconnect' }
            local linker = volatile_tbl.add { type = 'table', column_count = 1, name = 'linker' }
            local get_all_linked_containers = fetch_carriages_chests()
            local linked_container = fetch_container(container.linked_to)

            if not next(get_all_linked_containers) then
                local link_label = linker.add({ type = 'label', caption = { 'mtn_v3_linked_chests.no_chests_found' } })
                link_label.style.font = 'heading-2'
                local link_info_label = linker.add({ type = 'label', caption = { 'mtn_v3_linked_chests.a_chest_needs_an_unique_share_name' } })
                link_info_label.style.font = 'heading-2'
                return
            end

            if container.linked_to and linked_container then
                local disconnect_label = disconnect.add({ type = 'label', caption = { 'mtn_v3_linked_chests.disconnect_link' } })
                disconnect_label.style.font = 'heading-2'
                local disconnect_button = disconnect.add({ type = 'checkbox', name = 'disconnect_state', state = false })
                disconnect_button.tooltip = { 'mtn_v3_linked_chests.click_to_disconnect_this_link' }
                disconnect_button.style.minimal_height = 25

                if not trusted_player then
                    disconnect_button.enabled = false
                    disconnect_button.tooltip = { 'mtn_v3_map.technology_restricted' }
                end

                local share_tbl = volatile_tbl.add { type = 'table', column_count = 8, name = 'share_tbl' }
                local share_one_bottom_flow = share_tbl.add { type = 'flow' }
                share_one_bottom_flow.style.minimal_width = 40

                local share_two_label = share_one_bottom_flow.add({ type = 'label', caption = { 'mtn_v3_linked_chests.linked_with' } })
                share_two_label.style.font = 'heading-2'
                local share_two_text = share_one_bottom_flow.add({ type = 'textfield', text = linked_container.share.name })
                share_two_text.enabled = false
                share_two_text.style.width = 150
                share_two_text.allow_decimal = true
                share_two_text.allow_negative = false
                share_two_text.style.minimal_width = 25
            else
                local link_chest_label = linker.add({ type = 'label', caption = { 'mtn_v3_linked_chests.link_with_chest' }, tooltip = linker_tooltip })
                link_chest_label.style.font = 'heading-2'
                local chest_scroll_pane =
                    linker.add
                    {
                        type = 'scroll-pane',
                        vertical_scroll_policy = 'auto',
                        horizontal_scroll_policy = 'never'
                    }
                local chest_scroll_style = chest_scroll_pane.style
                chest_scroll_style.maximal_height = 250
                chest_scroll_style.vertically_squashable = true
                chest_scroll_style.bottom_padding = 2
                chest_scroll_style.left_padding = 2
                chest_scroll_style.right_padding = 2
                chest_scroll_style.top_padding = 2

                for c = 1, #get_all_linked_containers do
                    local carriage_container = get_all_linked_containers[c]

                    local carriage_label = chest_scroll_pane.add
                        {
                            type = 'label',
                            caption = { 'mtn_v3_linked_chests.carriage_no', carriage_container.index, carriage_container.name and ' (' .. carriage_container.name .. ')' or '' },
                            alignment = 'center'
                        }
                    carriage_label.style.minimal_width = 400
                    carriage_label.style.horizontal_align = 'center'

                    local chests = carriage_container.chests or {}
                    local total_chests = #chests

                    local chest_index = 1
                    while chest_index <= total_chests do
                        local chest_linker_table = chest_scroll_pane.add { type = 'table', column_count = 9 }

                        local left_start = Math.min(chest_index + 3, total_chests)
                        for i = left_start, chest_index, -1 do
                            if i <= total_chests then
                                local source_chest = chests[i]
                                local chest_linker_flow = chest_linker_table.add { type = 'flow' }
                                chest_linker_flow.style.horizontal_align = 'center'
                                local chest_item_gui = chest_linker_flow.add
                                    {
                                        type = 'sprite-button',
                                        name = item_name_frame_name,
                                        style = 'slot_button',
                                        sprite = 'item/' .. source_chest.chest.name,
                                        tooltip = { 'mtn_v3_linked_chests.chest_location_tooltip', source_chest.share.name }
                                    }
                                if not trusted_player then
                                    chest_item_gui.enabled = false
                                    chest_item_gui.tooltip = { 'mtn_v3_map.technology_restricted' }
                                end
                                Gui.set_data(chest_item_gui, { name = nil, unit_number = unit_number, share = source_chest.share.name })
                            end
                        end
                        chest_index = chest_index + 4

                        local chest_linker_split_flow = chest_linker_table.add { type = 'flow' }
                        chest_linker_split_flow.style.width = 40

                        for _ = 1, 4 do
                            if chest_index <= total_chests then
                                local source_chest = chests[chest_index]
                                local chest_linker_flow = chest_linker_table.add { type = 'flow' }
                                chest_linker_flow.style.horizontal_align = 'center'
                                local chest_item_gui = chest_linker_flow.add
                                    {
                                        type = 'sprite-button',
                                        name = item_name_frame_name,
                                        style = 'slot_button',
                                        sprite = 'item/' .. source_chest.chest.name,
                                        tooltip = { 'mtn_v3_linked_chests.chest_location_tooltip', source_chest.share.name }
                                    }
                                if not trusted_player then
                                    chest_item_gui.enabled = false
                                    chest_item_gui.tooltip = { 'mtn_v3_map.technology_restricted' }
                                end
                                Gui.set_data(chest_item_gui, { name = nil, unit_number = unit_number, share = source_chest.share.name })
                                chest_index = chest_index + 1
                            end
                        end
                    end

                    if c < #get_all_linked_containers then
                        chest_scroll_pane.add { type = 'line' }
                    end
                end
            end
        end
    end
end

local function gui_opened(event)
    if not event.player_index then
        return
    end

    if not event.gui_type == defines.gui_type.entity then
        return
    end
    local entity = event.entity
    if not (entity and entity.valid) then
        return
    end
    if not this.valid_chests[entity.name] then
        return
    end
    local unit_number = entity.unit_number
    local player = game.get_player(event.player_index)

    local container = fetch_container(unit_number)
    if not container then
        player.opened = nil
        return
    end

    local inside_frame, close_button
    local frame = player.gui.center[tostring(unit_number)]
    if not frame or not frame.valid then
        frame, inside_frame, close_button = Gui.add_main_frame_with_toolbar(player, 'center', tostring(unit_number), nil, close_name, { 'mtn_v3_linked_chests.title' })
    end

    if close_button then
        inside_frame.name = 'inside_frame'
        Gui.set_data(close_button, tostring(unit_number))
    end

    local controls = frame.add { type = 'flow', direction = 'horizontal' }
    local controls2 = frame.add { type = 'flow', direction = 'horizontal' }
    local items = frame.add { type = 'flow', direction = 'vertical' }

    local mode = container.mode
    local selected = mode and mode or 1
    local controltbl = controls.add { type = 'table', column_count = 1 }
    local btntbl = controltbl.add { type = 'table', column_count = 2 }
    local volatile_tbl = controls2.add { type = 'table', column_count = 1 }

    local btn =
        btntbl.add
        {
            type = 'sprite-button',
            tooltip = { 'mtn_v3_linked_chests.controls', unit_number },
            sprite = Gui.info_icon
        }
    btn.style.height = 20
    btn.style.width = 20
    btn.enabled = false
    btn.focus()

    this.linked_gui[player.name] =
    {
        item_frame = items,
        frame = frame,
        volatile_tbl = volatile_tbl,
        entity = entity,
        updated = false
    }

    container.mode = selected
    player.opened = frame

    refresh_main_frame({ unit_number = unit_number, player = player })
end

local function on_built_entity(event, mode, bypass)
    if this.disable_normal_placement and not mode then
        return
    end
    local entity = event.entity
    if not entity.valid then
        return
    end

    if not this.valid_chests[entity.name] and not bypass then
        return
    end

    if event.player_index then
        local active_surface_index = WPT.get('active_surface_index')
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end

        local final_battle = WPT.get('final_battle')
        if final_battle then
            entity.destroy()
            player.print({ 'mtn_v3_linked_chests.game_will_reset_shortly' }, { color = Color.warning })
            return
        end

        if player.physical_surface.index ~= active_surface_index then
            if entity.type ~= 'entity-ghost' then
                player.insert({ name = 'linked-chest', count = 1 })
            end
            entity.destroy()
            player.print({ 'mtn_v3_linked_chests.linked_chests_only_work_on_the_main_surface' }, { color = Color.warning })
            return
        end

        if not WPT.locomotive.is_around_train(entity) then
            if entity.type ~= 'entity-ghost' then
                player.insert({ name = 'linked-chest', count = 1 })
            end
            entity.destroy()
            player.print({ 'mtn_v3_linked_chests.linked_chests_only_work_inside_the_locomotive_aura' }, { color = Color.warning })
            return
        end

        local trusted_player = Session.get_trusted_player(player)

        if not trusted_player then
            if entity.type ~= 'entity-ghost' then
                player.insert({ name = 'linked-chest', count = 1 })
            end
            entity.destroy()
            player.print({ 'mtn_v3_map.technology_restricted' }, { color = Color.warning })
            return
        end
    end

    local final_battle = WPT.get('final_battle')
    if final_battle then
        entity.destroy()
        return
    end

    local surface = entity.surface
    local position = entity.position
    if mode and entity.name ~= 'linked-chest' then
        entity.destroy()
        entity = surface.create_entity { name = 'linked-chest', position = position, force = game.forces.player }
        event.entity = entity
    end
    if not entity.valid then
        return
    end

    local s = create_chest(entity, nil, mode)
    if s then
        gui_opened(event)
    end
end

local function built_entity_robot(event)
    if this.disable_normal_placement then
        return
    end
    local entity = event.entity
    if not entity.valid then
        return
    end

    if not this.valid_chests[entity.name] then
        return
    end

    local final_battle = WPT.get('final_battle')
    if final_battle then
        entity.destroy()
        return
    end

    local robot = event.robot
    if not robot or not robot.valid then
        return
    end

    local active_surface_index = WPT.get('active_surface_index')
    local disable_link_chest_cheese_mode = WPT.get('disable_link_chest_cheese_mode')

    local net_point = robot.logistic_network
    if net_point and net_point.storage_points then
        for _, point in pairs(net_point.storage_points) do
            if point then
                if point.owner and point.owner.valid and point.owner.name == 'character' then
                    local player = point.owner.player
                    if not player or not player.valid then
                        return
                    end

                    if player.physical_surface.index ~= active_surface_index then
                        if entity.type ~= 'entity-ghost' then
                            player.insert({ name = 'linked-chest', count = 1 })
                        end
                        entity.destroy()
                        player.print({ 'mtn_v3_linked_chests.linked_chests_only_work_on_the_main_surface' }, { color = Color.warning })
                        return
                    end

                    if not WPT.locomotive.is_around_train(entity) then
                        if entity.type ~= 'entity-ghost' then
                            player.insert({ name = 'linked-chest', count = 1 })
                        end
                        entity.destroy()
                        player.print({ 'mtn_v3_linked_chests.linked_chests_only_work_inside_the_locomotive_aura' }, { color = Color.warning })
                        return
                    end

                    local trusted_player = Session.get_trusted_player(player)

                    if not trusted_player then
                        if entity.type ~= 'entity-ghost' then
                            player.insert({ name = 'linked-chest', count = 1 })
                        end
                        entity.destroy()
                        player.print({ 'mtn_v3_map.technology_restricted' }, { color = Color.warning })
                        return
                    end

                    if entity.link_id == 99999 then
                        if entity.type == 'entity-ghost' then
                            entity.destroy()
                            player.print({ 'mtn_v3_linked_chests.blueprinted_removed_chests_does_not_work' }, { color = Color.warning })
                            return
                        end
                        if entity.type ~= 'entity-ghost' then
                            player.insert({ name = 'linked-chest', count = 1 })
                            entity.destroy()
                            player.print({ 'mtn_v3_linked_chests.blueprinted_removed_chests_does_not_work' }, { color = Color.warning })
                            return
                        end
                    end

                    create_chest(entity)
                    return
                else
                    local created = event.entity
                    if created and created.valid then
                        local inventory = robot.get_inventory(defines.inventory.robot_cargo)
                        inventory.insert({ name = created.name, count = 1 })
                        created.destroy()
                        return
                    end
                end
            end
        end

        if disable_link_chest_cheese_mode then
            local created = event.entity
            if created and created.valid then
                local inventory = robot.get_inventory(defines.inventory.robot_cargo)
                inventory.insert({ name = created.name, count = 1 })
                created.destroy()
            end
        end
    end
end

local function update_gui()
    for _, player in pairs(game.connected_players) do
        local chest_gui_data = this.linked_gui[player.name]
        if not chest_gui_data then
            goto continue
        end
        local frame = chest_gui_data.item_frame
        local entity = chest_gui_data.entity
        if not frame then
            goto continue
        end
        if not entity or not entity.valid then
            goto continue
        end

        local unit_number = entity.unit_number
        local container = fetch_container(unit_number)
        if not container then
            goto continue
        end

        local mode = container.mode

        if not frame or not frame.valid then
            goto continue
        end

        if mode == 2 and not container.linked_to then
            if chest_gui_data.content ~= 'unlinked' then
                chest_gui_data.content = 'unlinked'
                frame.clear()
            end
            goto continue
        end

        local content = container.chest.get_inventory(defines.inventory.chest).get_contents()
        local content_key = {}
        for _, data in pairs(content) do
            content_key[#content_key + 1] = data.name .. '=' .. data.count
        end
        content_key = table.concat(content_key, ';')
        if chest_gui_data.content == content_key then
            goto continue
        end
        chest_gui_data.content = content_key

        frame.clear()

        local tbl = frame.add { type = 'table', column_count = 10, name = 'linked_chest_inventory' }
        local total = 0
        local items = {}

        for _, data in pairs(content) do
            if data.name ~= 'count' then
                if not items[data.name] then
                    total = total + 1
                    items[data.name] = data.count
                else
                    items[data.name] = items[data.name] + data.count
                end
            end
        end

        local btn

        for item_name, item_count in pairs(items) do
            local localized_name = prototypes.item[item_name].localised_name[1]
            if container.requested_item and tbl[container.requested_item] then
                tbl[container.requested_item].number = item_count
            else
                btn =
                    tbl.add
                    {
                        type = 'sprite-button',
                        sprite = 'item/' .. item_name,
                        style = 'slot_button',
                        number = item_count,
                        name = item_name,
                        tooltip = { 'mtn_v3_linked_chests.item_count', { localized_name }, item_count }
                    }
                btn.enabled = false
            end
        end

        while total < 16 do
            local btns = tbl.add { type = 'sprite-button', style = 'slot_button' }
            btns.enabled = false

            total = total + 1
        end

        this.linked_gui[player.name].updated = true
        ::continue::
    end
end

local function gui_closed(event)
    local player = game.get_player(event.player_index)
    local type = event.gui_type

    if type == defines.gui_type.custom then
        local data = this.linked_gui[player.name]
        if not data then
            return
        end
        Where.remove_camera_frame(player)
        Gui.destroy(data.volatile_tbl)
        Gui.destroy(data.frame)
        this.linked_gui[player.name] = nil
    end
end

local function on_gui_checked_state_changed(event)
    local element = event.element
    local player = game.get_player(event.player_index)
    if not validate_player(player) then
        return
    end
    if not element.valid then
        Server.output_script_data('Linked chests: Invalid element for gui checked state changed.')
        return
    end

    local pGui = this.linked_gui[player.name]
    if not pGui then
        Server.output_script_data('Linked chests: No gui data for player ' .. player.name .. ' for gui checked state changed.')
        return
    end

    local entity = pGui.entity
    if not (entity and entity.valid) then
        Server.output_script_data('Linked chests: Invalid entity for gui checked state changed.')
        return
    end

    local unit_number = entity.unit_number
    local container = fetch_container(unit_number)
    if not container then
        Server.output_script_data('Linked chests: No container found for unit number ' .. unit_number .. ' for gui checked state changed.')
        return
    end

    if element.name == 'disconnect_state' then
        container.chest.link_id = uid_counter()
        AG.append_scenario_history(player, container.chest, player.name .. ' disconnected link from chest (' .. container.unit_number .. ') to chest (' .. (container.linked_to and container.linked_to or 'UNKNOWN') .. ')')
        local destination_chest = fetch_container(container.linked_to)
        if destination_chest then
            create_message(player, 'Disconnected link', container.chest.position, destination_chest.chest.position)
        else
            create_message(player, 'Disconnected link', container.chest.position, nil)
        end
        container.mode = 2
        container.linked_to = nil
        container.link_id = container.chest.link_id
        container.chest.minable_flag = true
        container.chest.get_inventory(defines.inventory.chest).set_bar(1)
        refresh_main_frame({ unit_number = unit_number, player = player })
    end

    pGui.updated = false
end

local function state_changed(event)
    local player = game.get_player(event.player_index)
    if not validate_player(player) then
        return
    end

    local element = event.element
    if not element.valid then
        return
    end
    if not element.selected_index then
        return
    end

    local unit_number = tonumber(element.name)
    if unit_number then
        local container = fetch_container(unit_number)
        if not container then
            return
        end
        if not container.mode then
            return
        end
        container.mode = element.selected_index
        local mode = container.mode

        refresh_main_frame({ unit_number = unit_number, player = player })

        if mode >= 2 then
            this.linked_gui[player.name].updated = false
            return
        end
    end
end

local function content_mismatches(source, destination)
    local source_container = fetch_container(source)
    if not source_container then
        return
    end
    local source_content = source_container.get_inventory(defines.inventory.chest)
    local source_inventory = source_content.get_contents()

    local destination_container = fetch_container(destination)
    if not destination_container then
        return
    end
    local destination_content = destination_container.get_inventory(defines.inventory.chest)
    local destination_inventory = destination_content.get_contents()

    local mismatch = false

    for _, source_items in pairs(source_inventory) do
        for _, destination_items in pairs(destination_inventory) do
            if source_items.name ~= destination_items.name then
                mismatch = true
            end
        end
    end
    return mismatch
end

local function on_entity_settings_pasted(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local source = event.source
    if not source or not source.valid then
        return
    end
    if source.name ~= 'linked-chest' then
        return
    end

    local destination = event.destination
    if not destination or not destination.valid then
        return
    end

    local source_link_id = source.link_id
    local destination_link_id = destination.link_id

    local source_container = fetch_container(source.unit_number)
    local destination_container = fetch_container(destination.unit_number)

    if source_link_id == 99999 or destination_link_id == 99999 then
        if destination_container and destination_container.link_id then
            destination.link_id = destination_container.link_id
        end
        player.print({ 'mtn_v3_linked_chests.chests_with_link_id_99999_are_disabled' }, { color = Color.warning })
        return
    end

    if not source_container then
        if destination_container and destination_container.link_id then
            destination.link_id = destination_container.link_id
        end
        player.print({ 'mtn_v3_linked_chests.the_source_container_was_not_found' }, { color = Color.warning })
        return
    end

    if not destination_container then
        if event.name == defines.events.on_entity_settings_pasted then
            destination.link_id = 99999
        end
        return
    end

    local source_share = source_container.share

    if content_mismatches(source_link_id, destination_link_id) then
        player.print({ 'mtn_v3_linked_chests.the_destination_chest_that_you_are_trying_to' }, { color = Color.fail })
        destination_container.chest.link_id = destination_container.link_id
        return
    end

    if source_container.mode == 1 and destination_container.mode == 1 then
        player.print({ 'mtn_v3_linked_chests.destination_chest_cannot_be_linked_since_source_chest' }, { color = Color.fail })
        destination_container.chest.link_id = destination_container.link_id
        return
    end

    if source_container.linked_to and destination_container.linked_to then
        player.print({ 'mtn_v3_linked_chests.the_destination_chest_is_already_linked' }, { color = Color.fail })
        destination_container.chest.link_id = destination_container.link_id
        return
    end

    if source_container.mode == 2 and not source_container.linked_to then
        player.print({ 'mtn_v3_linked_chests.the_source_chest_is_not_linked_to_anything' }, { color = Color.fail })
        destination_container.chest.link_id = destination_container.link_id
        return
    end

    if source_container.share.name == '' and not source_container.linked_to then
        player.print({ 'mtn_v3_linked_chests.the_source_chest_is_not_shared' }, { color = Color.fail })
        destination_container.chest.link_id = destination_container.link_id
        return
    end

    if source_container.chest.unit_number == source_container.share.name and not source_container.linked_to then
        player.print({ 'mtn_v3_linked_chests.the_source_chest_is_not_shared' }, { color = Color.fail })
        destination_container.chest.link_id = destination_container.link_id
        return
    end

    if destination_container.linked_to then
        player.print({ 'mtn_v3_linked_chests.the_destination_chest_is_already_linked' }, { color = Color.fail })
        destination_container.chest.link_id = destination_container.link_id
        return
    end

    if destination_container.mode == 1 then
        player.print({ 'mtn_v3_linked_chests.the_destination_chest_cannot_be_linked' }, { color = Color.fail })
        destination_container.chest.link_id = destination_container.link_id
        return
    end

    if source_share and source_share.name ~= '' then
        AG.append_scenario_history(player, destination_container.chest, player.name .. ' pasted settings from chest (' .. source_container.unit_number .. ') to chest (' .. destination_container.unit_number .. ')')
        create_message(player, 'Pasted settings', source_container.chest.position, destination_container.chest.position)

        destination_container.linked_to = source_container.linked_to or source.unit_number
        destination_container.link_id = source_link_id
        destination_container.chest.link_id = source_link_id
        destination_container.mode = 2
        destination_container.chest.minable_flag = false
        destination_container.chest.destructible = false
        destination_container.chest.get_inventory(defines.inventory.chest).set_bar()
    end

    player.print({ 'mtn_v3_linked_chests.successfully_pasted_settings' }, { color = Color.success })
end

function Public.add(surface, position, force, name, icw)
    if not surface or not surface.valid then
        return
    end

    local entity = surface.create_entity { name = 'linked-chest', position = position, force = force, create_build_effect_smoke = false }
    if not entity.valid then
        return
    end

    local mode = 1

    create_chest(entity, name, mode, icw)
    return entity
end

function Public.migrate(source, destination)
    local source_container = fetch_container(source.unit_number)
    if not source_container then
        return
    end

    local source_data = deepcopy(source_container)
    source_data.chest = destination
    source_data.unit_number = destination.unit_number

    this.main_containers[destination.unit_number] = source_data

    destination.minable_flag = false
    destination.destructible = false
    restore_link(source.unit_number, destination.unit_number)

    this.main_containers[source.unit_number] = nil
end

Event.on_nth_tick(
    5,
    function ()
        if not this.enabled then
            return
        end
        update_gui()
    end
)

Event.on_nth_tick(10000,
    function ()
        local active_surface_index = WPT.get('active_surface_index')
        if not active_surface_index then
            return
        end

        local containers = this.main_containers
        if not containers or not next(containers) then
            return
        end

        if not this.invalid_containers then
            this.invalid_containers = {}
        end

        local collapse_position = Collapse.get_position()
        local breached_wall = WPT.get('breached_wall')

        local reverse_prog = zone_settings.zone_depth * (breached_wall + 1)
        local reversed = WPT.get_stateful_settings('reversed')
        if not reversed then
            reverse_prog = reverse_prog * -1
        end

        local half = Orient.zone_width() / 2
        local area = Orient.aabb(-half, Orient.progression(collapse_position), half, reverse_prog)

        local surface = game.get_surface(active_surface_index)
        if surface and surface.valid then
            local linked_chests = surface.find_entities_filtered
                {
                    area = area,
                    name = 'linked-chest',
                }
            if linked_chests and #linked_chests > 0 then
                for _, chest in pairs(linked_chests) do
                    if chest and chest.valid and not containers[chest.unit_number] and not WPT.locomotive.is_around_train(chest) then
                        if not this.invalid_containers[chest.unit_number] or chest.get_inventory(defines.inventory.chest).get_bar() ~= 1 then
                            this.invalid_containers[chest.unit_number] = true
                            Server.output_script_data('LinkedChests - Found a container that was not linked, disabling it: ' .. chest.unit_number)
                            Server.output_script_data('LinkedChests - Chest name: ' .. chest.name)
                            Server.output_script_data('LinkedChests - Chest position: ' .. serpent.line(chest.position))
                            chest.get_inventory(defines.inventory.chest).set_bar(1)
                        end
                    end
                end
            end
        end
    end
)

Event.on_nth_tick(
    container_check_interval,
    function (event)
        local slot = event.tick / container_check_interval % container_check_slots
        local containers = this.main_containers
        if not containers or not next(containers) then
            return
        end

        local active_surface_index = WPT.get('active_surface_index')

        for index, container in pairs(containers) do
            if container and index % container_check_slots == slot then
                if container.chest and container.chest.valid then
                    if container.chest.surface.index == active_surface_index and not container.icw then
                        if not WPT.locomotive.is_around_train(container.chest) then
                            container.chest.minable_flag = true
                            container.chest.link_id = 99999
                            container.chest.get_inventory(defines.inventory.chest).set_bar(1)
                            remove_chest(container.unit_number)
                            goto continue
                        end
                    end
                    if container.chest.link_id == 99999 and not container.icw then
                        container.chest.minable_flag = true
                        container.chest.get_inventory(defines.inventory.chest).set_bar(1)
                        remove_chest(container.unit_number)
                        goto continue
                    end

                    if container.mode == 1 then
                        container.chest.minable_flag = false
                        container.chest.get_inventory(defines.inventory.chest).set_bar()
                    end
                end
                if not container.chest or not container.chest.valid then
                    remove_chest(index)
                end
            end
            ::continue::
        end
    end
)

Gui.on_click(
    convert_chest_to_linked,
    function (event)
        local player = event.player
        local inventory = player.get_main_inventory()
        local player_item_count = inventory.get_item_count('coin')

        local active_surface_index = WPT.get('active_surface_index')

        local trusted_player = Session.get_trusted_player(player)

        if not trusted_player then
            player.print({ 'mtn_v3_map.technology_restricted' }, { color = Color.warning })
            return
        end

        if player_item_count >= this.cost_to_convert then
            local entity = Gui.get_data(event.element)
            if entity and entity.valid then
                if not WPT.locomotive.is_around_train(entity) or active_surface_index ~= entity.surface.index then
                    player.print({ 'mtn_v3_linked_chests.the_placed_entity_is_not_near_the_locomotive' }, { color = Color.warning })
                    return
                end

                player.remove_item({ name = 'coin', count = this.cost_to_convert })
                player.opened = nil
                event.entity = entity
                event.entity = entity
                event.player_index = player.index
                AG.append_scenario_history(player, entity, player.name .. ' converted chest (' .. entity.unit_number .. ')')
                create_message(player, 'Converted chest', entity.position, nil)

                this.converted_chests = this.converted_chests + 1

                on_built_entity(event, true)
            end
        else
            player.print({ 'mtn_v3_linked_chests.not_enough_coins' }, { color = Color.warning })
        end
    end
)

Event.add(
    defines.events.on_gui_opened,
    function (event)
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end

        local panel = player.gui.relative
        local entity = event.entity

        if this.convert_enabled and entity and entity.valid and this.valid_chests[entity.name] then
            draw_convert_chest_button(panel, entity)
        end

        gui_opened(event)
    end
)

Event.add(
    defines.events.on_gui_closed,
    function (event)
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end

        gui_closed(event)

        local relative = player.gui.relative
        local panel = relative[chest_converter_frame_for_player_name]
        if panel and panel.valid then
            Gui.destroy(panel)
        end
    end
)

Gui.on_click(
    close_name,
    function (event)
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end
        local element = event.element
        local data = Gui.get_data(element)
        if not data then
            return
        end

        local frame = player.gui.center[data]
        if frame and frame.valid then
            Gui.destroy(frame)
        end

        Where.remove_camera_frame(player)
        this.linked_gui[player.name] = nil
    end
)

Gui.on_click(
    item_name_frame_name,
    function (event)
        local player = game.get_player(event.player_index)
        local player_data = this.linked_gui[player.name]
        local element = event.element
        if not element or not element.valid then
            return
        end

        if not player_data then
            Gui.remove_data_recursively(element)
            return
        end

        local data = Gui.get_data(element)
        if not data then
            return
        end

        local button = event.button

        local _, _unit_number, share_container = fetch_share(data.share)
        if _unit_number then
            local container = fetch_container(data.unit_number)
            if not container then
                return
            end

            if button == defines.mouse_button_type.right then
                local camera_frame =
                    Where.create_mini_camera_gui(
                        player,
                        { valid = true, name = share_container.share.name, surface = share_container.chest.surface, position = share_container.chest.position },
                        0.5,
                        true,
                        'SHIFT + LMB to link to this chest.\nLMB or RMB to exit this view.'
                    )
                player_data.camera = camera_frame
                player_data.camera_element = element
                return
            end

            AG.append_scenario_history(player, container.chest, player.name .. ' linked chest (' .. data.unit_number .. ') with: ' .. share_container.share.name)
            create_message(player, 'Linked chest', container.chest.position, share_container.chest.position)
            container.linked_to = _unit_number
            container.chest.link_id = share_container.link_id
            container.link_id = share_container.link_id

            container.chest.minable_flag = false

            this.linked_gui[event.player.name].updated = false
            if element and element.valid then
                Gui.remove_data_recursively(element)
            end
            refresh_main_frame({ unit_number = container.unit_number, player = event.player })
        end
    end
)
Gui.on_click(
    player_frame_name,
    function (event)
        local button = event.button
        local shift = event.shift
        if button == defines.mouse_button_type.left and shift then
            local player = game.get_player(event.player_index)
            local player_data = this.linked_gui[player.name]
            local ev_element = event.element
            if not ev_element or not ev_element.valid or not ev_element.name then
                return
            end
            if not player_data then
                Gui.remove_data_recursively(ev_element)
                return
            end
            if not player_data.camera_element then
                Gui.remove_data_recursively(ev_element)
                return
            end

            local element = player_data.camera_element

            local parent = player_data.volatile_tbl
            if not parent or not parent.valid then
                Gui.remove_data_recursively(element)
                return
            end

            local data = Gui.get_data_parent(parent, element)
            if not data then
                return
            end

            local _, _unit_number, share_container = fetch_share(data.share)
            if _unit_number then
                local container = fetch_container(data.unit_number)
                if not container then
                    return
                end

                AG.append_scenario_history(player, container.chest, player.name .. ' linked chest (' .. data.unit_number .. ') with: ' .. share_container.share.name)
                create_message(player, 'Linked chest', container.chest.position, share_container.chest.position)
                container.linked_to = _unit_number
                container.chest.link_id = share_container.link_id
                container.link_id = share_container.link_id

                container.chest.minable_flag = false

                this.linked_gui[event.player.name].updated = false
                refresh_main_frame({ unit_number = container.unit_number, player = event.player })
                Where.remove_camera_frame(player)
                if element and element.valid then
                    Gui.remove_data_recursively(element)
                end
                if parent and parent.valid then
                    Gui.remove_data_recursively(parent)
                end
            end
        end
    end
)

local function on_player_changed_position(event)
    local player = game.get_player(event.player_index)
    local data = this.linked_gui[player.name]
    if not data then
        return
    end

    if data and data.frame and data.frame.valid then
        if data.entity and data.entity.valid then
            local pos = data.entity.position
            local area =
            {
                left_top = { x = pos.x - 8, y = pos.y - 8 },
                right_bottom = { x = pos.x + 8, y = pos.y + 8 }
            }
            if Math2D.bounding_box.contains_point(area, player.physical_position) then
                return
            end

            Where.remove_camera_frame(player)
            Gui.destroy(data.volatile_tbl)
            Gui.destroy(data.frame)
            this.linked_gui[player.name] = nil
        end
    end
end

function Public.clear_linked_frames()
    Core.iter_connected_players(
        function (player)
            local data = this.linked_gui[player.name]
            if data and data.frame and data.frame.valid then
                data.frame.destroy()
            end
            this.linked_gui[player.name] = nil
        end
    )
end

function Public.pre_reset()
    local surface_index = WPT.get('active_surface_index')
    if not surface_index then
        return
    end

    this.pre_reset_run = true

    local last_link_id = math.max(500, this.uid_counter or 0)
    for i = 1, last_link_id do
        Task.set_timeout_in_ticks(math.ceil(i * 500 / last_link_id), create_clear_chest_token, { link_id = i })
    end

    local surface = game.get_surface(surface_index)
    if surface and surface.valid then
        local ents = surface.find_entities_filtered { name = 'linked-chest' }
        local iter = 1
        if ents and next(ents) then
            for _, e in pairs(ents) do
                Task.set_timeout_in_ticks(iter, clear_chest_token, { entity = e })
                iter = iter + 1
            end
        end
    end

    if this.main_containers and next(this.main_containers) then
        for _, container in pairs(this.main_containers) do
            local chest = container.chest
            if chest and chest.valid then
                chest.get_inventory(defines.inventory.chest).clear()
                chest.destroy()
            end
        end
    end
end

function Public.reset()
    if not this.pre_reset_run then
        Public.pre_reset()
    end
    this.main_containers = {}
    this.invalid_containers = {}
    this.linked_gui = {}
    this.valid_chests =
    {
        ['linked-chest'] = true
    }
    this.enabled = true
    this.uid_counter = 0
    this.disable_normal_placement = false
    this.converted_chests = 0
    this.convert_enabled = false
    this.cost_to_convert = 500
    this.notify_discord = false
    this.pre_reset_run = false
end

Event.on_init(Public.reset)
Event.add(defines.events.on_built_entity, on_built_entity)
Event.add(defines.events.on_robot_built_entity, built_entity_robot)
Event.add(defines.events.on_pre_player_mined_item, on_pre_player_mined_item)
Event.add(defines.events.on_gui_selection_state_changed, state_changed)
Event.add(defines.events.on_entity_died, on_entity_died)
Event.add(defines.events.on_gui_checked_state_changed, on_gui_checked_state_changed)
Event.add(defines.events.on_entity_settings_pasted, on_entity_settings_pasted)
Event.add(defines.events.on_pre_entity_settings_pasted, on_entity_settings_pasted)
Event.add(defines.events.on_player_changed_position, on_player_changed_position)

return Public
