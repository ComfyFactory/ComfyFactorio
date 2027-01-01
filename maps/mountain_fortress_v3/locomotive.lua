local Event = require 'utils.event'
local Public = require 'maps.mountain_fortress_v3.table'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local ICW = require 'maps.mountain_fortress_v3.icw.main'
local ICFunctions = require 'maps.mountain_fortress_v3.ic.functions'
local Session = require 'utils.datastore.session_data'
local Difficulty = require 'modules.difficulty_vote_by_amount'
local RPG = require 'modules.rpg.main'
local Gui = require 'utils.gui'
local Alert = require 'utils.alert'
local Color = require 'utils.color_presets'
local Modifiers = require 'utils.player_modifiers'
local Core = require 'utils.core'
local Task = require 'utils.task_token'
local Math = require 'utils.math.math'

local zone_settings = Public.zone_settings

local rpg_main_frame = RPG.main_frame_name
local sub = string.sub
local playtime_required_to_drive_train = 108000 --30 minutes

local clear_items_upon_surface_entry =
{
    ['entity-ghost'] = true,
    ['small-electric-pole'] = true,
    ['medium-electric-pole'] = true,
    ['big-electric-pole'] = true,
    ['substation'] = true
}

local valid_armors =
{
    ['modular-armor'] = true,
    ['power-armor'] = true,
    ['power-armor-mk2'] = true,
    ['power-armor-mk3'] = true,
    ['power-armor-mk4'] = true,
    ['power-armor-mk5'] = true

}

local non_valid_vehicles =
{
    ['car'] = true,
    ['spider-vehicle'] = true
}

local denied_train_types =
{
    ['locomotive'] = true,
    ['cargo-wagon'] = true,
    ['artillery-wagon'] = true
}

Public.check_if_spawning_near_train_custom_callback =
    Task.register(
        function (event)
            local entity = event.entity
            local disable_spawn_near_target = event.disable_spawn_near_target

            if Public.is_around_train(entity) and disable_spawn_near_target then
                return true
            end

            return false
        end
    )

local function add_random_loot_to_main_market(rarity)
    local main_market_items = Public.get('main_market_items')
    local items = Public.get_random_item(rarity, true, false)
    if not items then
        return false
    end

    local types = prototypes.item

    for k, v in pairs(main_market_items) do
        if not v.static then
            main_market_items[k] = nil
        end
    end

    for _, v in pairs(items) do
        local price = v.price[1].count + Math.random(1, 15) * rarity
        local value = v.price[1].name
        local stack = 1
        if v.offer.item == 'coin' then
            price = v.price[1].count
            stack = v.offer.count
            if not stack then
                stack = v.price[1].count
            end
        end

        if not main_market_items[v.offer.item] then
            main_market_items[v.offer.item] =
            {
                stack = stack,
                value = value,
                price = price,
                tooltip = types[v.offer.item].localised_name,
                upgrade = false
            }
        end
    end
end

local function death_effects(player)
    local position = { x = player.physical_position.x - 0.75, y = player.physical_position.y - 1 }
    local b = 0.75
    for _ = 1, 5, 1 do
        local p =
        {
            (position.x + 0.4) + (b * -1 + Math.random(0, b * 20) * 0.1),
            position.y + (b * -1 + Math.random(0, b * 20) * 0.1)
        }

        player.create_local_flying_text(
            {
                position = p,
                text = '☠️',
            }
        )
    end
    player.play_sound { path = 'utility/axe_fighting', volume_modifier = 0.9 }
end

local messages =
{
    'mtn_v3_train.lava_death_1',
    'mtn_v3_train.lava_death_2',
    'mtn_v3_train.lava_death_3',
    'mtn_v3_train.lava_death_4',
    'mtn_v3_train.lava_death_5',
    'mtn_v3_train.lava_death_6'
}

local function is_around_train(data)
    local entity = data.entity
    local locomotive_aura_radius = data.locomotive_aura_radius
    local loco = data.locomotive.position
    local position = entity.position
    local inside = ((position.x - loco.x) ^ 2 + (position.y - loco.y) ^ 2) < locomotive_aura_radius ^ 2

    if inside then
        return true
    end
    return false
end

local function is_inside_zone(data)
    local entity = data.entity
    local loco = data.locomotive.position
    local position = entity.position
    local inside = ((Orient.progression(position) - Orient.progression(loco)) ^ 2) < zone_settings.zone_depth ^ 2

    if inside then
        return true
    end
    return false
end

local function hurt_players_outside_of_aura()
    local Diff = Difficulty.get()
    if not Diff then
        return
    end
    local difficulty_set = Public.get('difficulty_set')
    if not difficulty_set then
        return
    end
    local death_mode = false
    if Diff.index == 1 then
        return
    elseif Diff.index == 3 then
        death_mode = true
    end

    local loco_surface = Public.get('loco_surface')
    if not (loco_surface and loco_surface.valid) then
        return
    end
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    local loco = locomotive.position

    local upgrades = Public.get('upgrades')
    local starting_planet = Public.get_planet()

    Core.iter_connected_players(
        function (player)
            if sub(player.physical_surface.name, 0, #starting_planet) == starting_planet then
                local position = player.physical_position
                local inside = ((position.x - loco.x) ^ 2 + (position.y - loco.y) ^ 2) < upgrades.locomotive_aura_radius ^ 2
                if not inside then
                    local entity = player.character
                    if entity and entity.valid then
                        death_effects(player)
                        player.physical_surface.create_entity({ name = 'fire-flame', position = position })
                        if Math.random(1, 3) == 1 then
                            player.physical_surface.create_entity({ name = 'medium-scorchmark', position = position, force = 'neutral' })
                        end
                        local max_health = Math.floor(player.character.max_health + player.character_health_bonus + player.force.character_health_bonus)
                        local vehicle = player.physical_vehicle
                        if vehicle and vehicle.valid and non_valid_vehicles[vehicle.type] then
                            player.driving = false
                        end
                        if death_mode then
                            if entity.name == 'character' then
                                game.print({ messages[Math.random(1, #messages)], player.name }, { color = { r = 200, g = 0, b = 0 } })
                            end
                            if entity.valid then
                                entity.die()
                            end
                        else
                            local armor_inventory = player.get_inventory(defines.inventory.character_armor)
                            if not armor_inventory.valid then
                                goto pre_exit
                            end
                            local armor = armor_inventory[1]
                            if not armor.valid_for_read then
                                goto pre_exit
                            end
                            local grid = armor.grid
                            if not grid or not grid.valid then
                                goto pre_exit
                            end
                            local equip = grid.equipment
                            for _, piece in pairs(equip) do
                                if piece.valid then
                                    piece.energy = 0
                                end
                            end
                            local damage = (max_health / 18)
                            if entity.valid then
                                if entity.health - damage <= 0 then
                                    if entity.name == 'character' then
                                        game.print({ messages[Math.random(1, #messages)], player.name }, { color = { r = 200, g = 0, b = 0 } })
                                    end
                                end
                            end
                            entity.damage(damage, 'enemy')
                        end
                    end
                end
            end
            ::pre_exit::
        end
    )
end
local function give_passive_xp(data)
    local xp_floating_text_color = { r = 188, g = 201, b = 63 }
    local visuals_delay = 1800
    local loco_surface = Public.get('loco_surface')
    if not (loco_surface and loco_surface.valid) then
        return
    end
    local upgrades = Public.get('upgrades')
    local default_surface = Public.get('default_surface')
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end
    local rpg = data.rpg
    local loco = locomotive.position

    Core.iter_connected_players(
        function (player)
            local position = player.physical_position
            local inside = ((position.x - loco.x) ^ 2 + (position.y - loco.y) ^ 2) < upgrades.locomotive_aura_radius ^ 2
            if player.afk_time < 200 and not RPG.get_last_spell_cast(player) then
                if inside or (player.physical_surface.index == loco_surface.index and not default_surface or Orient.is_interior(position)) then
                    if (player.physical_surface.index == loco_surface.index and not default_surface) then
                        Public.add_player_to_permission_group(player, 'limited')
                    elseif ICFunctions.get_player_surface(player) then
                        Public.add_player_to_permission_group(player, 'limited')
                        goto pre_exit
                    else
                        Public.add_player_to_permission_group(player, 'near_locomotive')
                    end

                    if not rpg[player.index] then
                        goto pre_exit
                    end

                    rpg[player.index].inside_aura = true
                    Modifiers.update_single_modifier(player, 'character_crafting_speed_modifier', 'aura', 1)
                    Modifiers.update_player_modifiers(player)

                    local pos = player.physical_position
                    RPG.gain_xp(player, 0.5 * (rpg[player.index].bonus + upgrades.xp_points), false, false, 'train_aura')

                    player.create_local_flying_text
                    {
                        text = '+' .. '',
                        position = { x = pos.x, y = pos.y - 2 },
                        color = xp_floating_text_color,
                    }
                    rpg[player.index].xp_since_last_floaty_text = 0
                    rpg[player.index].last_floaty_text = game.tick + visuals_delay
                    RPG.set_last_spell_cast(player, player.physical_position)
                    if player.gui.screen[rpg_main_frame] then
                        local f = player.gui.screen[rpg_main_frame]
                        local d = Gui.get_data(f)
                        if d and d.exp_gui and d.exp_gui.valid then
                            d.exp_gui.caption = Math.floor(rpg[player.index].xp)
                        end
                    end
                else
                    rpg[player.index].inside_aura = false
                    Modifiers.update_single_modifier(player, 'character_crafting_speed_modifier', 'aura', 0)
                    Modifiers.update_player_modifiers(player)
                    local active_surface_index = Public.get('active_surface_index')
                    local surface = game.surfaces[active_surface_index]
                    if surface and surface.valid then
                        if player.physical_surface.index == surface.index then
                            Public.add_player_to_permission_group(player, 'main_surface')
                        end
                    end
                end
            elseif player.afk_time > 1800 and player.character and (player.physical_surface.index == loco_surface.index or Orient.is_interior(player.physical_position)) and player.get_requester_point() then
                player.get_requester_point().enabled = false
            end
            ::pre_exit::
        end
    )
end

local function apply_aura_effects()
    local locomotive = Public.get('locomotive')
    local loco_surface = Public.get('loco_surface')
    if not (locomotive and locomotive.valid and loco_surface and loco_surface.valid) then
        return
    end

    local upgrades = Public.get('upgrades')
    local default_surface = Public.get('default_surface')
    local loco = locomotive.position
    local loco_index = locomotive.surface.index
    local radius = upgrades.locomotive_aura_radius ^ 2
    local regeneration = upgrades.aura_regeneration * 0.004
    local speed = upgrades.aura_speed * 0.1

    Core.iter_connected_players(
        function (player)
            local character = player.character
            if not (character and character.valid) then
                return
            end

            local position = player.physical_position
            local surface_index = player.physical_surface.index
            local inside
            if surface_index == loco_index then
                inside = ((position.x - loco.x) ^ 2 + (position.y - loco.y) ^ 2) < radius or (default_surface and Orient.is_interior(position))
            else
                inside = surface_index == loco_surface.index
            end

            local new_speed = inside and speed or 0
            local current_speed = Modifiers.get_single_modifier(player, 'character_running_speed_modifier', 'aura') or 0
            if current_speed ~= new_speed then
                Modifiers.update_single_modifier(player, 'character_running_speed_modifier', 'aura', new_speed)
                Modifiers.update_player_modifiers(player)
            end

            if inside and regeneration > 0 and character.health and character.health > 0 then
                local max_health = character.max_health + player.character_health_bonus + player.force.character_health_bonus
                if character.health < max_health then
                    character.health = Math.min(max_health, character.health + max_health * regeneration)
                end
            end
        end
    )
end

local function fish_tag()
    local locomotive_cargo = Public.get('locomotive_cargo')
    if not (locomotive_cargo and locomotive_cargo.valid) then
        return
    end
    if not (locomotive_cargo.surface and locomotive_cargo.surface.valid) then
        return
    end

    local locomotive_tag = Public.get('locomotive_tag')

    if locomotive_tag then
        if locomotive_tag.valid then
            if locomotive_tag.position.x == locomotive_cargo.position.x and locomotive_tag.position.y == locomotive_cargo.position.y then
                return
            end
            locomotive_tag.destroy()
        end
    end
    Public.set(
        'locomotive_tag',
        locomotive_cargo.force.add_chart_tag(
            locomotive_cargo.surface,
            {
                icon = { type = 'item', name = 'raw-fish' },
                position = locomotive_cargo.position,
                text = ' '
            }
        )
    )
end

local function set_player_spawn()
    local locomotive = Public.get('locomotive')
    if not locomotive then
        return
    end
    if not locomotive.valid then
        return
    end

    local position = locomotive.surface.find_non_colliding_position('stone-furnace', locomotive.position, 16, 2)
    if not position then
        return
    end
    game.forces.player.set_spawn_position({ x = position.x, y = position.y }, locomotive.surface)
end

local function refill_fish()
    local locomotive_cargo = Public.get('locomotive_cargo')
    if not locomotive_cargo then
        return
    end
    if not locomotive_cargo.valid then
        return
    end
    locomotive_cargo.get_inventory(defines.inventory.cargo_wagon).insert({ name = 'raw-fish', count = Math.random(2, 5) })
end

local function set_carriages()
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    if not locomotive.train then
        return
    end

    local carriages = locomotive.train.carriages
    local t = {}
    for i = 1, #carriages do
        local e = carriages[i]
        if (e and e.valid) then
            e.destructible = true
            t[e.unit_number] = true
        end
    end

    Public.set('carriages_numbers', t)
    Public.set('carriages', locomotive.train.carriages)
end

local function get_driver_action(entity)
    if not entity or not entity.valid then
        return
    end

    local driver = entity.get_driver()
    if not driver or not driver.valid then
        return
    end

    local player
    if driver and driver.valid and driver.is_player() then
        player = driver
    else
        player = driver.player
    end
    if not player or not player.valid then
        return
    end

    if Session.get_session_player(player) then
        local total_time = player.online_time + Session.get_session_player(player)

        if total_time and total_time < playtime_required_to_drive_train then
            player.print({ 'mtn_v3_train.not_enough_playtime_acquired_to_drive_the_train' })
            driver.driving = false
            return
        end
    end

    if player.cursor_stack and player.cursor_stack.valid_for_read and player.cursor_stack.name == 'raw-fish' then
        player.print({ 'mtn_v3_train.unequip_your_fishy_if_you_want_to_drive' })
        driver.driving = false
        return
    end

    local armor = driver.get_inventory(defines.inventory.character_armor)
    if armor and armor[1] and armor[1].valid_for_read and valid_armors[armor[1].name] then
        player.print({ 'mtn_v3_train.unequip_your_armor_if_you_want_to_drive' })
        driver.driving = false
    end
end


function Public.sync_train_health(health)
    local this = Public.get()
    local max_health = this.locomotive_max_health
    health = Math.max(0, Math.min(health, max_health))
    this.locomotive_health = health
    if health == max_health then
        this.poison_deployed = false
    end

    local health_text = this.health_text
    if health_text and health_text.valid then
        health_text.text = { 'mtn_v3_train.hp', Math.round(health), Math.round(max_health) }
    end

    if this.carriages then
        local ratio = health / max_health
        for _, entity in pairs(this.carriages) do
            if entity.valid then
                entity.health = entity.max_health * ratio
            end
        end
    end
    return health
end

local function set_locomotive_health()
    local this = Public.get()
    local locomotive = this.locomotive
    if not locomotive or not locomotive.valid then
        return
    end

    this.locomotive_position = locomotive.position

    if this.carriages then
        for _, entity in pairs(this.carriages) do
            if entity.valid then
                get_driver_action(entity)
            end
        end
    end

    local health = Public.sync_train_health(this.locomotive_health)
    if health == 0 and not this.notified_game_over and not this.game_won then
        Public.game_is_over('train_destroyed')
    end
end

local function validate_index()
    local locomotive = Public.get('locomotive')
    if not locomotive then
        return
    end
    if not locomotive.valid then
        return
    end

    local icw_table = ICW.get_table()
    local icw_locomotive = Public.get('icw_locomotive')
    if not icw_locomotive then
        Event.raise(Public.events.on_locomotive_cargo_missing)
        return
    end
    local loco_surface = icw_locomotive.surface
    local unit_surface = locomotive.unit_number
    local locomotive_surface = game.surfaces[icw_table.wagons[unit_surface].surface.index]
    if loco_surface.valid then
        Public.set('loco_surface', locomotive_surface)
    end
end

local function on_research_finished(event)
    local research = event.research
    if not research then
        return
    end

    local name = research.name

    if name == 'discharge-defense-equipment' then
        local message = ({ 'locomotive.discharge_unlocked' })
        Alert.alert_all_players(15, message, nil, 'achievement/tech-maniac', 0.1, 'global')
    end

    if name == 'artillery' then
        local message = ({ 'locomotive.artillery_unlocked' })
        Alert.alert_all_players(15, message, nil, 'achievement/tech-maniac', 0.1, 'global')
    end

    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    local market_announce = Public.get('market_announce')
    if market_announce > game.tick then
        return
    end

    local breached_wall = Public.get('breached_wall')
    add_random_loot_to_main_market(breached_wall)
    -- local message = ({ 'locomotive.new_items_at_market' })
    -- Alert.alert_all_players(5, message, nil, 'achievement/tech-maniac', 0.1)
    Public.refresh_gui()
end

local function on_player_changed_surface(event)
    local player = game.players[event.player_index]
    if not player or not player.valid then
        return
    end

    if not Public.is_task_done() then return end

    local active_surface = Public.get('active_surface_index')
    local surface = game.surfaces[active_surface]
    if not surface or not surface.valid then
        return
    end

    local item_ghost = player.cursor_ghost
    if item_ghost then
        player.cursor_ghost = nil
    end

    local item = player.cursor_stack
    if item and item.valid_for_read then
        local name = item.name
        if clear_items_upon_surface_entry[name] then
            player.cursor_stack.clear()
        end
    end

    local locomotive_surface = Public.get('loco_surface')

    if locomotive_surface and locomotive_surface.valid and (player.physical_surface.index == locomotive_surface.index or Orient.is_interior(player.physical_position)) then
        return Public.add_player_to_permission_group(player, 'limited')
    elseif ICFunctions.get_player_surface(player) then
        return Public.add_player_to_permission_group(player, 'limited')
    elseif player.physical_surface.index == surface.index then
        return Public.add_player_to_permission_group(player, 'main_surface')
    end
end

local function on_player_driving_changed_state(event)
    local player = game.players[event.player_index]
    if not player or not player.valid then
        return
    end
    local entity = event.entity
    if not entity or not entity.valid then
        return
    end

    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    if entity.unit_number == locomotive.unit_number then
        if not Session.get_trusted_player(player) then
            if player.character and player.character.valid and player.character.driving then
                player.character.driving = false
            end
        end
    end
end

local function on_gui_opened(event)
    local player = game.players[event.player_index]
    if not player or not player.valid then
        return
    end
    local entity = event.entity
    if not entity or not entity.valid then
        return
    end

    if not denied_train_types[entity.type] then
        return
    end

    local block_non_trusted_opening_trains = Public.get('block_non_trusted_opening_trains')
    if not block_non_trusted_opening_trains then
        return
    end

    local trusted_player = Session.get_trusted_player(player)

    if not trusted_player then
        player.print({ 'mtn_v3_map.technology_restricted' }, { color = Color.warning })
        player.opened = nil
    end
end

function Public.boost_players_around_train()
    if not Public.is_task_done() then return end

    local rpg = RPG.get('rpg_t')
    local active_surface_index = Public.get('active_surface_index')
    if not active_surface_index then
        return
    end
    local locomotive = Public.get('locomotive')
    if not (locomotive and locomotive.valid) then
        return
    end
    local surface = game.surfaces[active_surface_index]
    local icw_table = ICW.get_table()
    local unit_surface = locomotive.unit_number
    local locomotive_surface = game.surfaces[icw_table.wagons[unit_surface].surface.index]

    local data =
    {
        surface = surface,
        locomotive_surface = locomotive_surface,
        rpg = rpg
    }
    give_passive_xp(data)
end

function Public.is_around_train_simple(player)
    if not player or not player.valid then
        return
    end
    local inside_aura = RPG.get_value_from_player(player.index, 'inside_aura')
    return inside_aura
end

function Public.is_around_train(entity)
    local locomotive = Public.get('locomotive')
    local active_surface_index = Public.get('active_surface_index')

    if not active_surface_index then
        return false
    end
    if not locomotive then
        return false
    end
    if not locomotive.valid then
        return false
    end

    if not entity or not entity.valid then
        return false
    end

    local surface = game.surfaces[active_surface_index]
    local upgrades = Public.get('upgrades')

    local data =
    {
        locomotive = locomotive,
        surface = surface,
        entity = entity,
        locomotive_aura_radius = upgrades.locomotive_aura_radius
    }

    local success = is_around_train(data)
    return success
end

function Public.is_inside_zone(entity)
    local locomotive = Public.get('locomotive')
    local active_surface_index = Public.get('active_surface_index')

    if not active_surface_index then
        return false
    end
    if not locomotive then
        return false
    end
    if not locomotive.valid then
        return false
    end

    if not entity or not entity.valid then
        return false
    end

    local surface = game.surfaces[active_surface_index]

    local data =
    {
        locomotive = locomotive,
        surface = surface,
        entity = entity
    }

    local success = is_inside_zone(data)
    return success
end

function Public.render_aura()
    local this = Public.get()
    local aura_render = this.aura_render
    if aura_render then
        for _, group in pairs({ aura_render.layers, aura_render.animated }) do
            for _, object in pairs(group) do
                if object.valid then
                    object.destroy()
                end
            end
        end
        this.aura_render = nil
    end

    local locomotive = this.locomotive
    if not locomotive or not locomotive.valid then
        return
    end

    local radius = this.upgrades.locomotive_aura_radius
    local full_circle = Math.pi * 2
    local dash_count = 12
    local layers = {}
    local animated = {}

    for _, width in ipairs({ 1.5, 4 }) do
        layers[#layers + 1] =
            rendering.draw_arc
            {
                surface = locomotive.surface,
                target = locomotive,
                color = { r = 0.04, g = 0.035, b = 0.025, a = 0.05 },
                min_radius = radius - width,
                max_radius = radius,
                start_angle = 0,
                angle = full_circle,
                draw_on_ground = true,
                only_in_alt_mode = true
            }
    end

    layers[#layers + 1] =
        rendering.draw_circle
        {
            surface = locomotive.surface,
            target = locomotive,
            color = { r = 0.52, g = 0.455, b = 0.325, a = 0.65 },
            filled = false,
            radius = radius,
            width = 3,
            only_in_alt_mode = true
        }

    for index = 1, dash_count do
        animated[index] =
            rendering.draw_arc
            {
                surface = locomotive.surface,
                target = locomotive,
                color = { r = 0.441, g = 0.297, b = 0.099, a = 0.45 },
                min_radius = radius - 1.1,
                max_radius = radius - 0.7,
                start_angle = (game.tick * 0.024 / radius + (index - 1) * full_circle / dash_count) % full_circle,
                angle = full_circle / dash_count * 0.45,
                only_in_alt_mode = true
            }
    end

    this.aura_render = { layers = layers, animated = animated, radius = radius }
end

function Public.render_train_hp()
    local active_surface_index = Public.get('active_surface_index')
    local surface = game.surfaces[active_surface_index]

    local locomotive_health = Public.get('locomotive_health')
    local locomotive_max_health = Public.get('locomotive_max_health')
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end
    local locomotive_cargo = Public.get('locomotive_cargo')
    if not locomotive_cargo or not locomotive_cargo.valid then
        return
    end

    local health_text = Public.get('health_text')
    if health_text and health_text.valid then
        health_text.destroy()
    end

    local caption = Public.get('caption')
    if caption and caption.valid then
        caption.destroy()
    end

    Public.set(
        'caption',
        rendering.draw_text
        {
            text = Public.get_train_caption(),
            use_rich_text = true,
            surface = surface,
            target = { entity = locomotive, offset = { 0, -3.5 } },
            color = { 215, 210, 198 },
            scale = 1.80,
            font = 'default-game',
            alignment = 'center',
            vertical_alignment = 'bottom',
            scale_with_zoom = false
        }
    )

    Public.set(
        'health_text',
        rendering.draw_text
        {
            text = { 'mtn_v3_train.hp', locomotive_health, locomotive_max_health },
            surface = surface,
            target = { entity = locomotive, offset = { 0, -2.0 } },
            color = { 180, 176, 166 },
            scale = 1.40,
            font = 'default-game',
            alignment = 'center',
            vertical_alignment = 'bottom',
            scale_with_zoom = false
        }
    )

    Public.render_aura()
end

function Public.transfer_pollution()
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    local active_surface_index = Public.get('active_surface_index')
    local active_surface = game.surfaces[active_surface_index]
    if not active_surface or not active_surface.valid then
        return
    end

    local icw_locomotive = Public.get('icw_locomotive')
    if not icw_locomotive or not icw_locomotive.valid then
        return
    end
    local surface = icw_locomotive.surface
    if not surface or not surface.valid then
        return
    end

    local total_interior_pollution = surface.get_total_pollution()

    local pollution = surface.get_total_pollution() * (3 / (4 / 3 + 1)) * Difficulty.get().value
    active_surface.pollute(locomotive.position, pollution)
    game.get_pollution_statistics(surface).on_flow('locomotive', pollution - total_interior_pollution)
    surface.clear_pollution()
end

local boost_players = Public.boost_players_around_train
local pollute_area = Public.transfer_pollution

local function is_in_train_area(entity)
    local icw = ICW.get_table()
    if not icw or not icw.wagons then
        return false
    end

    local position = entity.position
    for _, wagon in pairs(icw.wagons) do
        local area = wagon.area
        if area and wagon.surface and wagon.surface.index == entity.surface.index then
            local left_top = area.left_top
            local right_bottom = area.right_bottom
            if position.x >= left_top.x and position.y >= left_top.y and position.x <= right_bottom.x and position.y <= right_bottom.y then
                return true
            end
        end
    end

    return false
end

local function clear_train_area_biters()
    if Public.get('clear_train_area_biters') == false then
        return
    end

    local destroyed = 0
    local max_destroy = 500
    local icw_locomotive = Public.get('icw_locomotive')
    if not icw_locomotive then
        return
    end
    local carriages = ICW.get('carriages')
    if icw_locomotive and carriages then
        for _, carriage in pairs(carriages) do
            local new_area = carriage.new_area
            if new_area and carriage.top_y then
                local area =
                {
                    left_top = { x = new_area.left_top.x, y = new_area.left_top.y },
                    right_bottom = { x = new_area.right_bottom.x, y = carriage.top_y }
                }
                local entities = icw_locomotive.surface.find_entities_filtered
                    {
                        area = { area.left_top, area.right_bottom },
                        force = 'enemy',
                        type = { 'unit', 'spider-unit' }
                    }
                for _, entity in pairs(entities) do
                    if entity.valid then
                        entity.destroy()
                    end
                    destroyed = destroyed + 1
                    if destroyed >= max_destroy then
                        return
                    end
                end
            end
        end
    end

    if not Public.get('default_surface') then
        local icw = ICW.get_table()
        if icw and icw.wagons then
            for _, wagon in pairs(icw.wagons) do
                if wagon.area and wagon.surface and wagon.surface.valid then
                    local entities = wagon.surface.find_entities_filtered
                        {
                            area = { wagon.area.left_top, wagon.area.right_bottom },
                            force = 'enemy',
                            type = { 'unit', 'spider-unit' }
                        }
                    for _, entity in pairs(entities) do
                        if entity.valid then
                            entity.destroy()
                        end
                        destroyed = destroyed + 1
                        if destroyed >= max_destroy then
                            return
                        end
                    end
                end
            end
        end
    end
end

local function tick()
    local ticker = game.tick

    local aura_render = Public.get('aura_render')
    if aura_render then
        local full_circle = Math.pi * 2
        local dash_count = #aura_render.animated
        for index, object in ipairs(aura_render.animated) do
            if object.valid then
                object.start_angle = (ticker * 0.024 / aura_render.radius + (index - 1) * full_circle / dash_count) % full_circle
            end
        end
    end

    if ticker % 30 == 0 then
        -- check_on_player_changed_surface()
        set_locomotive_health()
        validate_index()
        fish_tag()
        hurt_players_outside_of_aura()
    end

    if ticker % 120 == 0 then
        boost_players()
        apply_aura_effects()
        clear_train_area_biters()
    end

    if ticker % 1200 == 0 then
        set_player_spawn()
        refill_fish()
    end

    if ticker % 2500 == 0 then
        pollute_area()
    end
end

local function on_train_area_enemy_created(event)
    if Public.get('clear_train_area_biters') == false then
        return
    end

    local entity = event.entity
    if not entity or not entity.valid then
        return
    end
    if entity.force.name ~= 'enemy' then
        return
    end
    if entity.type ~= 'unit' and entity.type ~= 'spider-unit' then
        return
    end
    if not is_in_train_area(entity) then
        return
    end

    entity.destroy()
end

Event.on_nth_tick(5, tick)
Event.on_nth_tick(150, set_carriages)

Event.add(defines.events.on_entity_spawned, on_train_area_enemy_created)
Event.add(defines.events.on_built_entity, on_train_area_enemy_created)
Event.add(defines.events.script_raised_built, on_train_area_enemy_created)
Event.add(defines.events.on_research_finished, on_research_finished)
Event.add(defines.events.on_player_changed_surface, on_player_changed_surface)
Event.add(defines.events.on_player_driving_changed_state, on_player_driving_changed_state)
Event.add(defines.events.on_train_created, set_carriages)
Event.add(defines.events.on_gui_opened, on_gui_opened)

return Public
