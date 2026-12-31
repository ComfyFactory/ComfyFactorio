--this adds a button that stashes/sorts your inventory into nearby chests in some kind of intelligent way - mewmew
-- modified by gerkiz

local Global = require 'utils.global'
local Core = require 'utils.core'
local SpamProtection = require 'utils.spam_protection'
local Color = require 'utils.color_presets'
local Event = require 'utils.event'
local BottomFrame = require 'utils.gui.bottom_frame'
local Gui = require 'utils.gui'
local Task = require 'utils.task_token'

local function get_quick_bar_slot(player, index)
    local width = player.quick_bar_width
    if not width or width < 1 then width = 10 end
    local page = math.floor((index - 1) / width) + 1
    local slot = (index - 1) % width + 1
    local value = player.get_quick_bar_slot(page, slot)
    if value and value.type == 'filter' and value.filter and value.filter.name then
        return value
    end
end

local auto_stash_button_name = Gui.uid_name()
local floor = math.floor
local module_name = '[color=blue][Autostash][/color] '

local this =
{
    floating_text_y_offsets = {},
    whitelist = {},
    furnace_fuel = {},
    insert_to_neutral_chests = false,
    insert_into_furnace = false,
    insert_into_wagon = false,
    bottom_button = false,
    small_radius = 2,
    limit_containers = 50,
    enabled = true
}

local Public =
{
}

Global.register(
    this,
    function (t)
        this = t
    end
)

local bps_blacklist =
{
    ['blueprint-book'] = true,
    ['blueprint'] = true
}

local on_init_token =
    Task.register(
        function ()
            local tooltip
            if this.insert_into_furnace and this.insert_into_wagon then
                tooltip = { "modules_auto_stash.furnace_and_wagon_tooltip" }
            elseif this.insert_into_furnace then
                tooltip = { "modules_auto_stash.furnace_tooltip" }
            elseif this.insert_into_wagon then
                tooltip = { "modules_auto_stash.wagon_tooltip" }
            else
                tooltip = { "modules_auto_stash.other_tooltip" }
            end

            this.tooltip = tooltip
        end
    )

local delay_tooltip_token =
    Task.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end

            if Gui.get_mod_gui_top_frame() then
                local frame = Gui.get_button_flow(player)[auto_stash_button_name]
                if frame and frame.valid then
                    frame.tooltip = this.tooltip
                end
            else
                local frame = player.gui.top[auto_stash_button_name]
                if frame and frame.valid then
                    frame.tooltip = this.tooltip
                end
            end
            BottomFrame.add_inner_frame({ player = player, element_name = auto_stash_button_name, tooltip = this.tooltip, sprite = 'item/wooden-chest' })
        end
    )

local function create_floaty_text(surface, position, name, count)
    if this.floating_text_y_offsets[position.x .. '_' .. position.y] then
        this.floating_text_y_offsets[position.x .. '_' .. position.y] = this.floating_text_y_offsets[position.x .. '_' .. position.y] - 0.5
    else
        this.floating_text_y_offsets[position.x .. '_' .. position.y] = 0
    end

    if not surface.valid then return end

    for _, player in pairs(game.connected_players) do
        if player.surface_index == surface.index then
            player.create_local_flying_text(
                {
                    position =
                    {
                        position.x,
                        position.y + this.floating_text_y_offsets[position.x .. '_' .. position.y]
                    },
                    text = { '', '-', count, ' ', prototypes.item[name].localised_name },
                    color = { r = 255, g = 255, b = 255 }
                }
            )
        end
    end
end

local function prepare_floaty_text(list, surface, position, name, count)
    local str = surface.index .. ',' .. position.x .. ',' .. position.y
    if not list[str] then
        list[str] = {}
    end
    if not list[str][name] then
        list[str][name] = { surface = surface, position = position, count = 0 }
    end
    list[str][name].count = list[str][name].count + count
end

local function chest_is_valid(chest)
    if this.dungeons_initial_level ~= nil then
        -- transport chests always are valid targets
        if chest.name == 'blue-chest' or chest.name == 'red-chest' then
            return true
        end
    end
    for _, e in pairs(
        chest.surface.find_entities_filtered(
            {
                type = { 'inserter', 'loader' },
                area = { { chest.position.x - 1, chest.position.y - 1 }, { chest.position.x + 1, chest.position.y + 1 } }
            }
        )
    ) do
        if e.name ~= 'long-handed-inserter' then
            if e.position.x == chest.position.x then
                if e.direction == 0 or e.direction == 8 then
                    return false
                end
            end
            if e.position.y == chest.position.y then
                if e.direction == 4 or e.direction == 12 then
                    return false
                end
            end
        end
    end

    local i1 = chest.surface.find_entity('long-handed-inserter', { chest.position.x - 2, chest.position.y })
    if i1 then
        if i1.direction == 4 or i1.direction == 12 then
            return false
        end
    end
    local i2 = chest.surface.find_entity('long-handed-inserter', { chest.position.x + 2, chest.position.y })
    if i2 then
        if i2.direction == 4 or i2.direction == 12 then
            return false
        end
    end

    local i3 = chest.surface.find_entity('long-handed-inserter', { chest.position.x, chest.position.y - 2 })
    if i3 then
        if i3.direction == 0 or i3.direction == 8 then
            return false
        end
    end
    local i4 = chest.surface.find_entity('long-handed-inserter', { chest.position.x, chest.position.y + 2 })
    if i4 then
        if i4.direction == 0 or i4.direction == 8 then
            return false
        end
    end

    return true
end

local function sort_entities_by_distance(position, entities)
    local t = {}
    local distance
    local index
    local size_of_entities = #entities
    if size_of_entities < 2 then
        return entities
    end

    for _, entity in pairs(entities) do
        distance = (entity.position.x - position.x) ^ 2 + (entity.position.y - position.y) ^ 2
        index = floor(distance) + 1
        if not t[index] then
            t[index] = {}
        end
        table.insert(t[index], entity)
    end

    local i = 0
    local containers = {}
    for _, range in pairs(t) do
        for _, entity in pairs(range) do
            i = i + 1
            if i >= (this.limit_containers or 50) then
                return containers
            end
            containers[i] = entity
        end
    end

    return containers
end

local function get_nearby_chests(player, a, furnace, wagon)
    local r = player.force.character_reach_distance_bonus + 10
    local r_square = r * r
    local chests, inventories = {}, {}
    local size_of_chests = 0
    local area = { { player.position.x - r, player.position.y - r }, { player.position.x + r, player.position.y + r } }

    area = a or area

    local container_type = { 'container', 'logistic-container', 'linked-container' }
    local inventory_type = defines.inventory.chest
    local containers = {}
    local i = 0

    if furnace then
        container_type = { 'furnace' }
        inventory_type = defines.inventory.crafter_input
    end
    if wagon then
        container_type = { 'cargo-wagon', 'logistic-container' }
        inventory_type = defines.inventory.cargo_wagon
    end

    local forces = player.force
    if this.insert_to_neutral_chests then
        forces = { player.force, 'neutral' }
    end

    for _, e in pairs(player.surface.find_entities_filtered({ type = container_type, area = area, force = forces })) do
        if ((player.position.x - e.position.x) ^ 2 + (player.position.y - e.position.y) ^ 2) <= r_square then
            i = i + 1
            containers[i] = e
        end
    end

    containers = sort_entities_by_distance(player.position, containers)
    for _, entity in pairs(containers) do
        size_of_chests = size_of_chests + 1
        chests[size_of_chests] = entity
        inventories[size_of_chests] = entity.get_inventory(inventory_type)
    end
    return { chest = chests, inventory = inventories }
end

local function insert_to_furnace(inventory, stack, chests, floaty_text_list)
    local name = stack.name
    local quality = stack.quality
    local total_count = stack.count

    if total_count <= 0 then
        return
    end

    local chest_list = chests.chest
    if not chest_list or #chest_list == 0 then
        return
    end

    local chest_count = #chest_list
    local try = 0
    local max_tries = chest_count

    local function apply_and_remove(inserted, chest)
        if inserted <= 0 then return 0 end

        if not inventory then return 0 end

        local removed = inventory.remove(
            {
                name = name,
                count = inserted,
                quality = quality
            })

        if removed <= 0 then return 0 end

        total_count = total_count - removed

        prepare_floaty_text(floaty_text_list, chest.surface, chest.position, name, removed)

        return removed
    end

    local function check_weight()
        if chest_count <= 0 then return 0, 0 end
        local base = math.floor(total_count / chest_count)
        local var = total_count % chest_count
        return base, var
    end

    local to_insert, variate = check_weight()

    ::retry::

    for chest_index, chest in pairs(chest_list) do --burnable
        if total_count <= 0 then return end

        local chest_inventory = chests.inventory[chest_index]
        if not chest_inventory then
            goto continue
        end

        if chest.type ~= "furnace" and chest.type ~= "assembling-machine" then
            goto continue
        end

        local amount = to_insert
        if variate > 0 then
            amount = amount + 1
            variate = variate - 1
        end

        if amount <= 0 then
            return
        end

        if amount > total_count then
            amount = total_count
        end

        if name == "stone" then
            if amount % 2 ~= 0 then
                try = try + 1
                if try <= max_tries then
                    chest_count = chest_count - 1
                    if chest_count <= 0 then return end
                    to_insert, variate = check_weight()
                    goto retry
                else
                    return
                end
            end
        end

        if chest_inventory.can_insert({ name = name, count = amount, quality = quality }) then
            local inserted = chest_inventory.insert(
                {
                    name = name,
                    count = amount,
                    quality = quality
                })

            apply_and_remove(inserted, chest)
        end

        ::continue::
    end

    to_insert, variate = check_weight()

    for _, chest in pairs(chest_list) do --fuel
        if total_count <= 0 then return end

        if chest.type ~= "furnace" and chest.type ~= "assembling-machine" then
            goto end_func
        end

        local amount = to_insert
        if variate > 0 then
            amount = amount + 1
            variate = variate - 1
        end

        if amount <= 0 then
            return
        end

        if amount > total_count then
            amount = total_count
        end

        local inv = chest.get_inventory(defines.inventory.chest)
        if inv and inv.can_insert({ name = name, count = amount, quality = quality }) then
            local inserted = inv.insert(
                {
                    name = name,
                    count = amount,
                    quality = quality
                })

            apply_and_remove(inserted, chest)
        end

        ::end_func::
    end
end
local function insert_into_wagon(stack, chests, name, floaty_text_list)
    -- Attempt to load filtered cargo wagon
    for chestnr, chest in pairs(chests.chest) do
        if chest.type == 'cargo-wagon' then
            local chest_inventory = chests.inventory[chestnr]
            if chest_inventory.can_insert(stack) then
                local inserted_count = chest_inventory.insert(stack)
                stack.count = stack.count - inserted_count
                prepare_floaty_text(floaty_text_list, chest.surface, chest.position, name, inserted_count)
                if stack.count <= 0 then
                    return chestnr
                end
            end
        end
    end
end

local function insert_into_wagon_filtered(stack, chests, name, floaty_text_list)
    -- Attempt to load filtered cargo wagon
    for chestnr, chest in pairs(chests.chest) do
        if chest.type == 'cargo-wagon' then
            local chest_inventory = chests.inventory[chestnr]
            for index = 1, 40 do
                if chest_inventory.can_insert(stack) then
                    if chest_inventory.get_filter(index) ~= nil then
                        local n = chest_inventory.get_filter(index)
                        if n.name == name then
                            local inserted_count = chest_inventory.insert(stack)
                            stack.count = stack.count - inserted_count
                            prepare_floaty_text(floaty_text_list, chest.surface, chest.position, name, inserted_count)
                            if stack.count <= 0 then
                                return chestnr
                            end
                        end
                    end
                end
            end
        end
    end

    -- Attempt to load filtered slots
    for chestnr, chest in pairs(chests.chest) do
        if chest.type == 'logistic-container' then
            local chest_inventory = chests.inventory[chestnr]
            local logistics = chest.get_logistic_point(defines.logistic_member_index.logistic_container)
            local filters = Core.get_filters(logistics)
            for _, filter in pairs(filters) do
                if filter.value.name == name then
                    local inserted_count = chest_inventory.insert(stack)
                    stack.count = stack.count - inserted_count
                    prepare_floaty_text(floaty_text_list, chest.surface, chest.position, name, inserted_count)
                    if stack.count <= 0 then
                        return chestnr
                    end
                end
            end
        end
    end
end

local container_types =
{
    ['container'] = true,
    ['logistic-container'] = true,
    ['linked-container'] = true
}

local function insert_item_into_chest(stack, states, name, floaty_text_list, session)
    local key = name .. ':' .. stack.quality.name
    if stack.health < 1 then
        key = key .. ':' .. stack.health
    end
    if session.no_room[key] then
        return
    end

    local first_pass = 2
    if session.previous_name == name and session.previous then
        first_pass = 1
    end
    session.previous_name = name

    for pass = first_pass, 5 do
        for _, state in ipairs(states) do
            local usable = false
            if not state.full[key] and (state.has_empty_slot or state.contents[name]) then
                if pass == 1 then
                    usable = state == session.previous
                elseif pass == 2 then
                    usable = state.requests and state.requests[name]
                elseif pass == 3 then
                    usable = state.storage and state.contents[name]
                elseif state.storage and (pass == 5 or not next(state.contents)) then
                    if state.free == nil then
                        state.free = chest_is_valid(state.chest)
                    end
                    usable = state.free
                end
            end

            if usable then
                local count = stack.count
                local inserted_count = state.inventory.insert(stack)
                if inserted_count > 0 then
                    state.contents[name] = true
                    prepare_floaty_text(floaty_text_list, state.surface, state.position, name, inserted_count)
                end
                if inserted_count >= count then
                    stack.clear()
                else
                    stack.count = count - inserted_count
                    state.full[key] = true
                end
                state.has_empty_slot = state.has_empty_slot and state.inventory.count_empty_stacks(true, false) > 0
                if inserted_count >= count then
                    session.previous = state
                    return
                end
            end
        end
    end

    session.previous = nil
    session.no_room[key] = true
end

local function auto_stash(player, event)
    local button = event.button
    local ctrl = event.control
    local shift = event.shift
    if not player.character then
        player.print(module_name .. 'It seems that you are not in the realm of the living.', { color = Color.warning })
        return
    end
    if not player.character.valid then
        player.print(module_name .. 'It seems that you are not in the realm of the living.', { color = Color.warning })
        return
    end
    local inventory = player.get_main_inventory()
    if not inventory then return end
    if inventory.is_empty() then
        player.print({ "modules_auto_stash.empty_inventory", module_name }, { color = Color.warning })
        return
    end

    local floaty_text_list = {}
    local chests = { chest = {}, inventory = {} }
    local r = this.small_radius
    local area = { { player.position.x - r, player.position.y - r }, { player.position.x + r, player.position.y + r } }
    if ctrl then
        if button == defines.mouse_button_type.right and this.insert_into_furnace then
            chests = get_nearby_chests(player, nil, true, false)
        end
    elseif shift then
        if button == defines.mouse_button_type.right and this.insert_into_wagon or button == defines.mouse_button_type.left and this.insert_into_wagon then
            chests = get_nearby_chests(player, area, false, true)
        end
    else
        chests = get_nearby_chests(player)
    end

    if not chests.chest or not chests.chest[1] then
        player.print({ "modules_auto_stash.no_chest_found", module_name }, { color = Color.warning })
        return
    end

    local states = {}
    if not ctrl and not shift then
        for chestnr, chest in pairs(chests.chest) do
            local requests
            if chest.type == 'logistic-container' then
                local logistics = chest.get_logistic_point(defines.logistic_member_index.logistic_container)
                if logistics then
                    for _, filter in pairs(Core.get_filters(logistics)) do
                        requests = requests or {}
                        requests[filter.value.name] = true
                    end
                end
            end

            local chest_inventory = chests.inventory[chestnr]
            local contents = {}
            if chest_inventory then
                for _, item in pairs(chest_inventory.get_contents()) do
                    contents[item.name] = true
                end
            end

            states[#states + 1] =
            {
                chest = chest,
                surface = chest.surface,
                position = chest.position,
                inventory = chest_inventory,
                requests = requests,
                contents = contents,
                full = {},
                has_empty_slot = chest_inventory and chest_inventory.count_empty_stacks(true, false) > 0,
                storage = container_types[chest.type] and chest_inventory and not requests
            }
        end
    end

    local session = { no_room = {} }

    this.floating_text_y_offsets = {}

    local hotbar_items = {}
    for i = 1, 100, 1 do
        local slot = get_quick_bar_slot(player, i)
        if slot then
            hotbar_items[slot.filter.name] = true
        end
    end

    local furnace_fuels =
    {
        ['coal'] = {},
        ['iron-ore'] = {},
        ['copper-ore'] = {},
        ['stone'] = {}
    }

    for i = #inventory, 1, -1 do
        if not inventory[i].valid_for_read then
            goto continue
        end
        local name = inventory[i].name
        local is_resource = this.whitelist[name]
        local is_furnace_fuel = this.furnace_fuel[name]
        if not hotbar_items[name] and not bps_blacklist[name] then
            if ctrl and this.insert_into_furnace then
                if button == defines.mouse_button_type.right then
                    if is_furnace_fuel or is_resource then
                        local quality = inventory[i].quality.name
                        furnace_fuels[name] = furnace_fuels[name] or {}
                        furnace_fuels[name][quality] = (furnace_fuels[name][quality] or 0) + inventory[i].count
                    end
                end
            elseif shift and this.insert_into_wagon then -- insert into wagon
                if button == defines.mouse_button_type.right then -- insert all ores into wagon
                    if is_resource then
                        insert_into_wagon(inventory[i], chests, name, floaty_text_list)
                    end
                end
                if button == defines.mouse_button_type.left then -- insert all filtered into wagon
                    insert_into_wagon_filtered(inventory[i], chests, name, floaty_text_list)
                end
            elseif button == defines.mouse_button_type.right then -- only ores to nearby chests
                if is_resource then
                    insert_item_into_chest(inventory[i], states, name, floaty_text_list, session)
                end
            elseif button == defines.mouse_button_type.left then -- all items to nearby chests
                insert_item_into_chest(inventory[i], states, name, floaty_text_list, session)
            end
        end
        ::continue::
    end
    for item_name, qualities in pairs(furnace_fuels) do
        for quality, count in pairs(qualities) do
            local stack = { name = item_name, count = count, quality = quality }
            insert_to_furnace(inventory, stack, chests, floaty_text_list)
        end
    end

    for _, texts in pairs(floaty_text_list) do
        for name, text in pairs(texts) do
            create_floaty_text(text.surface, text.position, name, text.count)
        end
    end

    local c = this.floating_text_y_offsets
    for k, _ in pairs(c) do
        this.floating_text_y_offsets[k] = nil
    end
end

local function create_gui_button(player, bottom_frame_data)
    local tooltip = this.tooltip
    local button

    bottom_frame_data = bottom_frame_data or BottomFrame.get_player_data(player)

    if Gui.get_mod_gui_top_frame() then
        button =
            Gui.add_mod_button(
                player,
                {
                    type = 'sprite-button',
                    name = auto_stash_button_name,
                    sprite = 'item/wooden-chest',
                    tooltip = tooltip,
                    style = Gui.button_style
                }
            )
        if button then
            button.style.font_color = { 165, 165, 165 }
            button.style.font = 'default-semibold'
            button.style.minimal_height = 36
            button.style.maximal_height = 36
            button.style.minimal_width = 40
            button.style.padding = -2
        end
    else
        button =
            player.gui.top[auto_stash_button_name] or
            player.gui.top.add(
                {
                    type = 'sprite-button',
                    sprite = 'item/wooden-chest',
                    name = auto_stash_button_name,
                    tooltip = tooltip,
                    style = Gui.button_style
                }
            )
        button.style.font_color = { r = 0.11, g = 0.8, b = 0.44 }
        button.style.font = 'heading-1'
        button.style.minimal_height = 40
        button.style.maximal_width = 40
        button.style.minimal_width = 38
        button.style.maximal_height = 38
        button.style.padding = 1
        button.style.margin = 0
    end

    if this.bottom_button then
        if bottom_frame_data ~= nil and not bottom_frame_data.top then
            if button and button.valid then
                button.destroy()
            end
        end
    end
end

local function do_whitelist()
    if not this.enabled then
        return
    end
    local callback = Task.get(on_init_token)
    if callback then
        callback({})
    end
    local resources = prototypes.entity
    this.whitelist = {}
    for k, _ in pairs(resources) do
        if resources[k] and resources[k].type == 'resource' and resources[k].mineable_properties then
            if resources[k].mineable_properties.products and resources[k].mineable_properties.products[1] then
                local r = resources[k].mineable_properties.products[1].name
                this.whitelist[r] = true
            elseif resources[k].mineable_properties.products and resources[k].mineable_properties.products[2] then
                local r = resources[k].mineable_properties.products[2].name
                this.whitelist[r] = true
            end
        end
    end

    local items = prototypes.item
    for k, _ in pairs(items) do
        if items[k] and items[k].group.name == 'resource-refining' then
            local r = items[k].name
            this.whitelist[r] = true
        end
        if items[k] and items[k].fuel_categories and items[k].fuel_value then
            local r = items[k].name
            this.furnace_fuel[r] = 0
        end
        if items[k] and items[k].name:find('%f[%a][Oo]re%f[%A]') then
            this.whitelist[k] = true
        end
    end
end

local function on_player_joined_game(event)
    if not this.enabled then
        return
    end

    local player = game.get_player(event.player_index)
    create_gui_button(player)
    if this.bottom_button then
        Task.delay(delay_tooltip_token, { player_index = player.index })
    end
end

Gui.on_click(
    auto_stash_button_name,
    function (event)
        local is_spamming = SpamProtection.is_spamming(event.player, nil, 'Autostash click')
        if is_spamming then
            return
        end
        local player = event.player
        if not player or not player.valid or not player.character then
            return player.print(module_name .. 'It seems that you are not in the realm of living.', { color = Color.warning })
        end



        if player.controller_type == defines.controllers.remote then
            return player.print(module_name .. 'It seems that you are not in the realm of living.', { color = Color.warning })
        end

        auto_stash(event.player, event)
    end
)

if script.active_mods['MtnFortressAddons'] then
    Event.add(defines.events["mtn-shift-autostash-all"], function (event)
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end

        local is_spamming = SpamProtection.is_spamming(player, nil, 'Autostash click')
        if is_spamming then
            return
        end

        if not player.character then
            return player.print(module_name .. 'It seems that you are not in the realm of living.',
                { color = Color.warning })
        end

        if player.controller_type == defines.controllers.remote then
            return player.print(module_name .. 'It seems that you are not in the realm of living.',
                { color = Color.warning })
        end

        event.button = defines.mouse_button_type.left

        auto_stash(player, event)
    end)

    Event.add(defines.events["mtn-shift-autostash-ores"], function (event)
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end

        local is_spamming = SpamProtection.is_spamming(player, nil, 'Autostash click')
        if is_spamming then
            return
        end

        if not player.character then
            return player.print(module_name .. 'It seems that you are not in the realm of living.',
                { color = Color.warning })
        end

        if player.controller_type == defines.controllers.remote then
            return player.print(module_name .. 'It seems that you are not in the realm of living.',
                { color = Color.warning })
        end

        event.button = defines.mouse_button_type.right

        auto_stash(player, event)
    end)

    Event.add(defines.events["mtn-shift-autostash-furnaces"], function (event)
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end

        local is_spamming = SpamProtection.is_spamming(player, nil, 'Autostash click')
        if is_spamming then
            return
        end

        if not player.character then
            return player.print(module_name .. 'It seems that you are not in the realm of living.',
                { color = Color.warning })
        end

        if player.controller_type == defines.controllers.remote then
            return player.print(module_name .. 'It seems that you are not in the realm of living.',
                { color = Color.warning })
        end

        event.control = true
        event.button = defines.mouse_button_type.right

        auto_stash(player, event)
    end)

    Event.add(defines.events["mtn-shift-autostash-filtered"], function (event)
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end

        local is_spamming = SpamProtection.is_spamming(player, nil, 'Autostash click')
        if is_spamming then
            return
        end

        if not player.character then
            return player.print(module_name .. 'It seems that you are not in the realm of living.',
                { color = Color.warning })
        end

        if player.controller_type == defines.controllers.remote then
            return player.print(module_name .. 'It seems that you are not in the realm of living.',
                { color = Color.warning })
        end

        event.shift = true
        event.button = defines.mouse_button_type.left

        auto_stash(player, event)
    end)

    Event.add(defines.events["mtn-shift-autostash-wagon"], function (event)
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end

        local is_spamming = SpamProtection.is_spamming(player, nil, 'Autostash click')
        if is_spamming then
            return
        end

        if not player.character then
            return player.print(module_name .. 'It seems that you are not in the realm of living.',
                { color = Color.warning })
        end

        if player.controller_type == defines.controllers.remote then
            return player.print(module_name .. 'It seems that you are not in the realm of living.',
                { color = Color.warning })
        end

        event.shift = true
        event.button = defines.mouse_button_type.right

        auto_stash(player, event)
    end)
end


function Public.insert_into_furnace(value)
    this.insert_into_furnace = value or false
    local callback = Task.get(on_init_token)
    if callback then
        callback({})
    end
end

function Public.insert_into_wagon(value)
    this.insert_into_wagon = value or false
    local callback = Task.get(on_init_token)
    if callback then
        callback({})
    end
end

function Public.bottom_button(value)
    this.bottom_button = value or false
end

function Public.limit_containers(value)
    this.limit_containers = value or 50
end

function Public.insert_to_neutral_chests(value)
    this.insert_to_neutral_chests = value or false
end

function Public.set_dungeons_initial_level(value)
    this.dungeons_initial_level = value
end

function Public.set_enabled(value)
    this.enabled = value or false
end

Event.on_configuration_changed(do_whitelist)

Event.on_init(do_whitelist)
Event.add(defines.events.on_player_joined_game, on_player_joined_game)

Event.add(
    ServerCommands.events.bottom_quickbar_location_changed,
    function (event)
        if not this.enabled then
            return
        end
        local player_index = event.player_index
        if not player_index then
            return
        end
        local player = game.get_player(player_index)
        if not player or not player.valid then
            return
        end

        local bottom_frame_data = event.data
        create_gui_button(player, bottom_frame_data)
    end
)

return Public
