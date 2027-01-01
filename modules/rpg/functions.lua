local Public = require 'modules.rpg.table'
local Task = require 'utils.task'
local Gui = require 'utils.gui'
local Color = require 'utils.color_presets'
local BiterHealthBooster = require 'modules.biter_health_booster_v2'
local Modifiers = require 'utils.player_modifiers'
local Token = require 'utils.token'
local Alert = require 'utils.alert'
local Math2D = require 'math2d'
local Server = require 'utils.server'
local Math = require 'utils.math.math'

local level_up_floating_text_color = { 0, 205, 0 }
local visuals_delay = Public.visuals_delay
local xp_floating_text_color = Public.xp_floating_text_color
local experience_levels = Public.experience_levels
local points_per_level = Public.points_per_level
local settings_level = Public.gui_settings_levels

local sub = string.sub
local angle_multipler = 2 * Math.pi
local start_angle = -angle_multipler / 4
local update_rate = 4
local update_rate_progressbar = 2
local time_to_live = update_rate + 1

local draw_arc = rendering.draw_arc

--RPG Frames
local main_frame_name = Public.main_frame_name
local spell_gui_frame_name = Public.spell_gui_frame_name
local cooldown_indicator_name = Public.cooldown_indicator_name

local restore_crafting_boost_token =
    Token.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end

            Public.restore_crafting_boost(player)
        end
    )

local create_level_text_token =
    Token.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end

            Public.draw_level_text(player)
        end
    )

local function create_healthbar(player, size)
    return rendering.draw_sprite(
        {
            sprite = 'virtual-signal/signal-white',
            tint = Color.green,
            x_scale = size * 8,
            y_scale = size - 0.2,
            render_layer = 'light-effect',
            target =
            {
                entity = player.character,
                offset = { 0, -2.5 },
            },
            surface = player.physical_surface
        }
    )
end

local function create_manabar(player, size)
    return rendering.draw_sprite(
        {
            sprite = 'virtual-signal/signal-white',
            tint = Color.blue,
            x_scale = size * 8,
            y_scale = size - 0.2,
            render_layer = 'light-effect',
            target =
            {
                entity = player.character,
                offset = { 0, -2.0 },
            },
            surface = player.physical_surface
        }
    )
end

local function set_bar(min, max, render_object, mana)
    if not render_object or not render_object.valid then
        return
    end
    local m = 0
    if max > 0 then
        m = math.max(0, math.min(1, min / max))
    end
    local x_scale = render_object.y_scale * 8
    render_object.x_scale = x_scale * m
    if not mana then
        render_object.color = { math.floor(255 - 255 * m), math.floor(200 * m), 0 }
    end
end

local function level_up(player)
    local rpg_t = Public.get_value_from_player(player.index)
    local names = Public.auto_allocate_nodes_func

    local distribute_points_gain = 0
    for i = rpg_t.level + 1, #experience_levels, 1 do
        if rpg_t.xp > experience_levels[i] then
            rpg_t.level = i
            distribute_points_gain = distribute_points_gain + points_per_level
        else
            break
        end
    end
    if distribute_points_gain == 0 then
        return
    end

    -- automatically enable aoe_punch and stone_path,
    -- but do so only once.
    if rpg_t.level >= settings_level['aoe_punch_label'] then
        if not rpg_t.auto_toggle_features.aoe_punch then
            rpg_t.auto_toggle_features.aoe_punch = true
            rpg_t.aoe_punch = true
        end
    end
    if rpg_t.level >= settings_level['stone_path_label'] then
        if not rpg_t.auto_toggle_features.stone_path then
            rpg_t.auto_toggle_features.stone_path = true
            rpg_t.stone_path = true
        end
    end

    Public.draw_level_text(player)
    rpg_t.points_left = rpg_t.points_left + distribute_points_gain
    if rpg_t.allocate_index ~= 1 then
        local node = rpg_t.allocate_index
        local index = names[node]:lower()
        rpg_t[index] = rpg_t[index] + distribute_points_gain
        rpg_t.points_left = rpg_t.points_left - distribute_points_gain
        rpg_t.total = rpg_t.total + distribute_points_gain
        Public.update_player_stats(player)
    else
        Public.update_char_button(player)
    end
    if player.gui.screen[main_frame_name] then
        Public.toggle(player, true)
    end

    Public.level_up_effects(player)
end

local function has_health_boost(entity, damage, final_damage_amount, cause)
    local biter_health_boost = BiterHealthBooster.get('biter_health_boost')
    local biter_health_boost_units = BiterHealthBooster.get('biter_health_boost_units')

    local get_health_pool

    if not entity.valid then
        return
    end

    --Handle the custom health pool of the biter health booster, if it is used in the map.
    if biter_health_boost then
        local health_pool = biter_health_boost_units[entity.unit_number]
        if health_pool then
            get_health_pool = health_pool[1]
            --Set entity health relative to health pool
            local max_health = health_pool[3].max_health
            local m = health_pool[1] / max_health
            local final_health = Math.round(entity.max_health * m)

            health_pool[1] = Math.round(health_pool[1] + final_damage_amount)
            BiterHealthBooster.add_damage_dealt(entity, cause and cause.force, 'physical', damage - final_damage_amount, health_pool[1] - final_damage_amount)
            health_pool[1] = Math.round(health_pool[1] - damage)

            --Set entity health relative to health pool
            entity.health = final_health

            if health_pool[1] <= 0 then
                local entity_number = entity.unit_number
                entity.die(entity.force.name, cause)

                if biter_health_boost_units[entity_number] then
                    biter_health_boost_units[entity_number] = nil
                end
            end
        else
            entity.health = entity.health + final_damage_amount
            entity.health = entity.health - damage
            if entity.health <= 0 then
                entity.die(cause.force.name, cause)
            end
        end
    else
        --Handle vanilla damage.
        entity.health = entity.health + final_damage_amount
        entity.health = entity.health - damage
        if entity.health <= 0 then
            entity.die(cause.force.name, cause)
        end
    end

    return get_health_pool
end

local function set_health_boost(entity, damage, cause)
    local biter_health_boost = BiterHealthBooster.get('biter_health_boost')
    local biter_health_boost_units = BiterHealthBooster.get('biter_health_boost_units')

    local get_health_pool

    if not entity.valid then
        return
    end

    --Handle the custom health pool of the biter health booster, if it is used in the map.
    if biter_health_boost then
        local health_pool = biter_health_boost_units[entity.unit_number]
        if health_pool then
            get_health_pool = health_pool[1]
            --Set entity health relative to health pool
            local max_health = health_pool[3].max_health
            local m = health_pool[1] / max_health
            local final_health = Math.round(entity.max_health * m)

            BiterHealthBooster.add_damage_dealt(entity, cause and cause.force, 'physical', damage, health_pool[1])
            health_pool[1] = Math.round(health_pool[1] - damage)

            --Set entity health relative to health pool
            entity.health = final_health

            if health_pool[1] <= 0 then
                local entity_number = entity.unit_number
                entity.die(entity.force.name, cause)

                if biter_health_boost_units[entity_number] then
                    biter_health_boost_units[entity_number] = nil
                end
            end
        end
    end

    return get_health_pool
end

local function add_to_global_pool(amount, personal_tax, source)
    local rpg_extra = Public.get('rpg_extra')

    if not rpg_extra.global_pool then
        return
    end
    local fee
    if personal_tax then
        fee = amount * rpg_extra.personal_tax_rate
    else
        fee = amount * 0.3
    end

    rpg_extra.global_pool = Math.round(rpg_extra.global_pool + fee, 8)

    if source ~= 'pool' then
        source = source or 'other'
        rpg_extra.pool_sources = rpg_extra.pool_sources or {}
        rpg_extra.pool_sources[source] = (rpg_extra.pool_sources[source] or 0) + fee
    end
    return amount - fee
end

local repair_buildings =
    Token.register(
        function (data)
            local entity = data.entity
            if entity and entity.valid then
                local rng = 0.1
                if Math.random(1, 5) == 1 then
                    rng = 0.2
                elseif Math.random(1, 8) == 1 then
                    rng = 0.4
                end
                local to_heal = entity.max_health * rng
                if entity.health and to_heal then
                    entity.health = entity.health + to_heal
                end
            end
        end
    )

function Public.repair_aoe(player, position)
    local entities = player.surface.find_entities_filtered { force = player.force, area = { { position.x - 8, position.y - 8 }, { position.x + 8, position.y + 8 } } }
    local count = 0
    for i = 1, #entities do
        local e = entities[i]
        if e.max_health ~= e.health then
            count = count + 1
            Task.set_timeout_in_ticks(10, repair_buildings, { entity = e })
        end
    end
    return count
end

function Public.validate_player(player)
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
    if not game.players[player.index] then
        return false
    end
    return true
end

function Public.set_last_spell_cast(player, position)
    if not player or not player.valid then
        return false
    end
    if not position then
        return false
    end

    if not type(position) == 'table' then
        return false
    end

    local rpg_t = Public.get_value_from_player(player.index)

    rpg_t.last_spell_cast = position

    return true
end

function Public.get_last_spell_cast(player)
    if not player or not player.valid then
        return false
    end

    local rpg_t = Public.get_value_from_player(player.index)

    if not rpg_t then
        return
    end

    if not rpg_t.last_spell_cast then
        return false
    end

    local position = player.physical_position
    local cast_radius = 1
    local cast_area =
    {
        left_top = { x = rpg_t.last_spell_cast.x - cast_radius, y = rpg_t.last_spell_cast.y - cast_radius },
        right_bottom = { x = rpg_t.last_spell_cast.x + cast_radius, y = rpg_t.last_spell_cast.y + cast_radius }
    }

    if rpg_t.last_spell_cast then
        if Math2D.bounding_box.contains_point(cast_area, position) then
            return true
        else
            return false
        end
    end
end

function Public.remove_mana(player, mana_to_remove)
    local rpg_extra = Public.get('rpg_extra')
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_extra.enable_mana then
        return
    end

    if not Public.check_is_surface_valid(player) then
        return
    end

    if not mana_to_remove then
        return
    end

    mana_to_remove = Math.floor(mana_to_remove)

    if not rpg_t then
        return
    end

    if rpg_t.debug_mode then
        rpg_t.mana = 9999
        return
    end

    if player.gui.screen[main_frame_name] then
        local f = player.gui.screen[main_frame_name]
        local data = Gui.get_data(f)
        if data and data.mana and data.mana.valid then
            data.mana.caption = rpg_t.mana
        end
    end

    rpg_t.mana = rpg_t.mana - mana_to_remove

    if rpg_t.mana < 0 then
        rpg_t.mana = 0
        return
    end

    if player.gui.screen[spell_gui_frame_name] then
        local f = player.gui.screen[spell_gui_frame_name]
        if f['spell_table'] then
            if f['spell_table']['mana'] then
                f['spell_table']['mana'].caption = math.floor(rpg_t.mana)
            end
            if f['spell_table']['maxmana'] then
                f['spell_table']['maxmana'].caption = math.floor(rpg_t.mana_max)
            end
        end
    end
end

function Public.update_mana(player)
    local rpg_extra = Public.get('rpg_extra')
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_extra.enable_mana then
        return
    end

    if not Public.check_is_surface_valid(player) then
        return
    end

    if not rpg_t then
        return
    end

    if player.gui.screen[main_frame_name] then
        local f = player.gui.screen[main_frame_name]
        local data = Gui.get_data(f)
        if data and data.mana and data.mana.valid then
            data.mana.caption = rpg_t.mana
        end
    end
    if player.gui.screen[spell_gui_frame_name] then
        local f = player.gui.screen[spell_gui_frame_name]
        if f['spell_table'] then
            if f['spell_table']['mana'] then
                f['spell_table']['mana'].caption = math.floor(rpg_t.mana)
            end
            if f['spell_table']['maxmana'] then
                f['spell_table']['maxmana'].caption = math.floor(rpg_t.mana_max)
            end
        end
    end

    if rpg_t.mana < 1 then
        return
    end
    if rpg_extra.enable_health_and_mana_bars then
        if rpg_t.show_bars then
            if player.character and player.character.valid then
                if not rpg_t.mana_bar or not rpg_t.mana_bar.valid then
                    rpg_t.mana_bar = create_manabar(player, 0.5)
                end
                set_bar(rpg_t.mana, rpg_t.mana_max, rpg_t.mana_bar, true)
            end
        else
            if rpg_t.mana_bar and rpg_t.mana_bar.valid then
                rpg_t.mana_bar.destroy()
            end
        end
    end
end

function Public.reward_mana(player, mana_to_add)
    local rpg_extra = Public.get('rpg_extra')
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_extra.enable_mana then
        return
    end

    if not mana_to_add then
        return
    end

    if not rpg_t then
        return
    end

    if player.gui.screen[main_frame_name] then
        local f = player.gui.screen[main_frame_name]
        local data = Gui.get_data(f)
        if data and data.mana and data.mana.valid then
            data.mana.caption = rpg_t.mana
        end
    end
    if player.gui.screen[spell_gui_frame_name] then
        local f = player.gui.screen[spell_gui_frame_name]
        if f['spell_table'] then
            if f['spell_table']['mana'] then
                f['spell_table']['mana'].caption = math.floor(rpg_t.mana)
            end
            if f['spell_table']['maxmana'] then
                f['spell_table']['maxmana'].caption = math.floor(rpg_t.mana_max)
            end
        end
    end

    if rpg_t.mana_max < 1 then
        return
    end

    if rpg_t.mana >= rpg_t.mana_max then
        rpg_t.mana = rpg_t.mana_max
        return
    end

    rpg_t.mana = Math.min(rpg_t.mana_max, Math.round((rpg_t.mana + mana_to_add) * 10) / 10)
end

function Public.update_health(player)
    local rpg_extra = Public.get('rpg_extra')
    local rpg_t = Public.get_value_from_player(player.index)

    if not player or not player.valid then
        return
    end

    if not player.character or not player.character.valid then
        return
    end

    if not Public.check_is_surface_valid(player) then
        return
    end

    if not rpg_t then
        return
    end

    if player.gui.screen[main_frame_name] then
        local f = player.gui.screen[main_frame_name]
        local data = Gui.get_data(f)
        if data and data.health and data.health.valid then
            data.health.caption = (Math.round(player.character.health * 10) / 10)
        end
        local shield_gui = player.character.get_inventory(defines.inventory.character_armor)
        if not shield_gui.is_empty() then
            if shield_gui[1].grid then
                local shield = math.floor(shield_gui[1].grid.shield)
                local shield_max = math.floor(shield_gui[1].grid.max_shield)
                if data and data.shield and data.shield.valid then
                    data.shield.caption = shield
                end
                if data and data.shield_max and data.shield_max.valid then
                    data.shield_max.caption = shield_max
                end
            end
        end
    end

    if rpg_extra.enable_health_and_mana_bars then
        if rpg_t.show_bars then
            local proto_char = prototypes.entity.character.get_max_health('normal')
            local max_life = math.floor(proto_char + player.character_health_bonus + player.force.character_health_bonus)
            if not rpg_t.health_bar or not rpg_t.health_bar.valid then
                rpg_t.health_bar = create_healthbar(player, 0.5)
            end
            set_bar(player.character.health, max_life, rpg_t.health_bar)
        else
            if rpg_t.health_bar and rpg_t.health_bar.valid then
                rpg_t.health_bar.destroy()
            end
        end
    end
end

function Public.update_cooldown(players)
    for i = 1, #players do
        local player = players[i]
        local rpg_t = Public.get_value_from_player(player.index)

        if player and player.valid and player.character and player.character.valid and Public.check_is_surface_valid(player) and rpg_t then
            if player.gui.screen[spell_gui_frame_name] then
                local f = player.gui.screen[spell_gui_frame_name]
                local data = Gui.get_data(f)
                if data and data.cooldown and data.cooldown.valid then
                    local active_spell = Public.get_spell_by_name(rpg_t, rpg_t.dropdown_select_name)
                    local spell_name = active_spell and rpg_t.cooldowns and rpg_t.cooldowns[active_spell.entityName]
                    if spell_name then
                        if type(spell_name) == 'table' then
                            local end_tick = spell_name and spell_name.cooldown or 0
                            if not end_tick then
                                end_tick = 0
                            end

                            local ticks_left = end_tick and (end_tick - game.tick) or 0
                            if ticks_left < 0 then
                                ticks_left = 0
                            end
                            local seconds_left = math.ceil(ticks_left / 60)
                            if seconds_left == 0 then
                                data.cooldown.tooltip = 'Shows the cooldown of the active spell.'
                            else
                                data.cooldown.tooltip = 'Shows the cooldown of the active spell. Time remaining: ' .. seconds_left .. ' second' .. (seconds_left == 1 and '' or 's')
                            end
                        else
                            Server.output_script_data('End tick for player ' .. player.name .. ' is not a table. Setting cooldown to nil for spell ' .. active_spell.entityName .. '.')
                            rpg_t.cooldowns[active_spell.entityName] = nil
                        end
                    end
                end
            end
        end
    end
end

function Public.log_aoe_punch(callback)
    local debug = Public.get('rpg_extra').debug_aoe_punch
    if not debug then
        return
    end
    callback()
end

--Melee damage modifier
function Public.aoe_punch(cause, entity, damage, final_damage_amount)
    if not (entity and entity.valid) then
        return
    end
    if not (cause and cause.valid) then
        return
    end

    local ent_position = entity.position

    local get_health_pool = has_health_boost(entity, damage, final_damage_amount, cause)

    local base_vector = { ent_position.x - cause.position.x, ent_position.y - cause.position.y }

    local vector = { base_vector[1], base_vector[2] }
    vector[1] = vector[1] * 1000
    vector[2] = vector[2] * 1000

    cause.surface.create_entity({ name = 'blood-explosion-huge', position = ent_position })

    if Math.abs(vector[1]) > Math.abs(vector[2]) then
        local d = Math.abs(vector[1])
        if Math.abs(vector[1]) > 0 then
            vector[1] = vector[1] / d
        end
        if Math.abs(vector[2]) > 0 then
            vector[2] = vector[2] / d
        end
    else
        local d = Math.abs(vector[2])
        if Math.abs(vector[2]) > 0 then
            vector[2] = vector[2] / d
        end
        if Math.abs(vector[1]) > 0 and d > 0 then
            vector[1] = vector[1] / d
        end
    end

    vector[1] = vector[1] * 1.5
    vector[2] = vector[2] * 1.5

    local a = 0.20

    local cs = cause.surface
    local cp = cause.position

    for i = 1, 16, 1 do
        for x = i * -1 * a, i * a, 1 do
            for y = i * -1 * a, i * a, 1 do
                local p = { cp.x + x + vector[1] * i, cp.y + y + vector[2] * i }
                cs.create_trivial_smoke({ name = 'train-smoke', position = p })
                for _, e in pairs(cs.find_entities({ { p[1] - a, p[2] - a }, { p[1] + a, p[2] + a } })) do
                    if e.valid then
                        if e.health then
                            if e.destructible and e.minable and e.force.index ~= 3 then
                                if e.force.index ~= cause.force.index then
                                    if get_health_pool then
                                        local max_unit_health = Math.floor(get_health_pool * 0.00015)
                                        if max_unit_health <= 0 then
                                            max_unit_health = 4
                                        end
                                        if max_unit_health >= 10 then
                                            max_unit_health = 10
                                        end
                                        local final = Math.floor(damage * max_unit_health)
                                        set_health_boost(e, final, cause)
                                    else
                                        if e.valid then
                                            e.health = e.health - damage * 0.05
                                            if e.health <= 0 then
                                                e.die(e.force.name, cause)
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

function Public.add_tidal_wave(cause, ent_position, shape, length, max_spread)
    local rpg_extra = Public.get('rpg_extra')

    if not cause or not cause.valid then
        return
    end

    local wave =
    {
        cause = cause,
        start_position = cause.position,
        direction = { ent_position.x - cause.position.x, ent_position.y - cause.position.y },
        length = length or 18,
        base_spread = 0.5,
        max_spread = max_spread or 4,
        shape = shape or false,
        tick = 0
    }
    local vector_length = math.sqrt(wave.direction[1] ^ 2 + wave.direction[2] ^ 2)
    wave.direction = { wave.direction[1] / vector_length, wave.direction[2] / vector_length }

    rpg_extra.tidal_waves = rpg_extra.tidal_waves or {}
    rpg_extra.tidal_waves[#rpg_extra.tidal_waves + 1] = wave
end

--Melee damage modifier
function Public.update_tidal_wave()
    local rpg_extra = Public.get('rpg_extra')

    if not rpg_extra.tidal_waves or not next(rpg_extra.tidal_waves) then
        return
    end

    for id, wave in pairs(rpg_extra.tidal_waves) do
        if not wave then
            break
        end

        local cone = wave.shape and wave.shape == 'cone' or false

        local wave_player = wave.cause
        if not wave_player or not wave_player.valid then
            rpg_extra.tidal_waves[id] = nil
            return
        end

        if wave.tick < wave.length then
            local surface = wave.cause.surface
            local cause_position = wave.start_position
            local i = wave.tick + 1

            local current_spread = wave.base_spread + (wave.max_spread - wave.base_spread) * (i / wave.length)

            if not cone then
                for j = -wave.max_spread, wave.max_spread do
                    local offset_x = cause_position.x + wave.direction[1] * i + j * wave.direction[2]
                    local offset_y = cause_position.y + wave.direction[2] * i - j * wave.direction[1]
                    local position = { offset_x, offset_y }

                    local next_offset_x = cause_position.x + wave.direction[1] * (i + 1) + j * wave.direction[2]
                    local next_offset_y = cause_position.y + wave.direction[2] * (i + 1) - j * wave.direction[1]
                    local next_position = { next_offset_x, next_offset_y }

                    -- surface.create_entity({ name = 'big-demolisher-fissure', position = position })
                    surface.create_entity({ name = 'water-splash', position = position })
                    -- surface.create_trivial_smoke({name = 'poison-capsule-smoke', position = position})
                    local sound = 'utility/build_small'
                    wave_player.play_sound { path = sound, volume_modifier = 1 }

                    for _, entity in pairs(surface.find_entities({ { position[1] - 1, position[2] - 1 }, { position[1] + 1, position[2] + 1 } })) do
                        if entity.valid and entity.name ~= 'character' and entity.destructible and entity.type == 'unit' and entity.force.index ~= 3 then
                            local new_pos = surface.find_non_colliding_position('character', next_position, 3, 0.5)
                            if new_pos then
                                entity.teleport(new_pos)
                            end
                        end
                    end
                end
            else
                for j = -current_spread, current_spread, wave.base_spread do
                    local offset_x = cause_position.x + wave.direction[1] * i + j * wave.direction[2]
                    local offset_y = cause_position.y + wave.direction[2] * i - j * wave.direction[1]
                    local position = { offset_x, offset_y }

                    local next_offset_x = cause_position.x + wave.direction[1] * (i + 1) + j * wave.direction[2]
                    local next_offset_y = cause_position.y + wave.direction[2] * (i + 1) - j * wave.direction[1]
                    local next_position = { next_offset_x, next_offset_y }
                    -- surface.create_trivial_smoke({name = 'poison-capsule-smoke', position = position})
                    surface.create_entity({ name = 'water-splash', position = position })
                    -- surface.create_entity({ name = 'big-demolisher-fissure', position = position })
                    local sound = 'utility/build_small'
                    wave_player.play_sound { path = sound, volume_modifier = 1 }

                    for _, entity in pairs(surface.find_entities({ { position[1] - 1, position[2] - 1 }, { position[1] + 1, position[2] + 1 } })) do
                        if entity.valid and entity.name ~= 'character' and entity.destructible and entity.type == 'unit' and entity.force.index ~= 3 then
                            local new_pos = surface.find_non_colliding_position('character', next_position, 3, 0.5)
                            if new_pos then
                                entity.teleport(new_pos)
                            end
                        end
                    end
                end
            end

            wave.tick = wave.tick + 1
        else
            rpg_extra.tidal_waves[id] = nil
        end
    end
end

function Public.level_limit_exceeded(player, value)
    local rpg_extra = Public.get('rpg_extra')
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_extra.level_limit_enabled then
        return false
    end

    local limits =
    {
        [1] = 30,
        [2] = 50,
        [3] = 70,
        [4] = 90,
        [5] = 110,
        [6] = 130,
        [7] = 150,
        [8] = 170,
        [9] = 190,
        [10] = 210
    }

    local level = rpg_t.level
    local zone = rpg_extra.breached_walls
    if zone >= 11 then
        zone = 10
    end
    if value then
        return limits[zone]
    end

    if level >= limits[zone] then
        return true
    end
    return false
end

function Public.update_player_stats(player)
    local rpg_extra = Public.get('rpg_extra')
    local rpg_t = Public.get_value_from_player(player.index)
    local strength = rpg_t.strength - 10
    Modifiers.update_single_modifier(player, 'character_inventory_slots_bonus', 'rpg', Math.round(strength * 0.2, 3))
    Modifiers.update_single_modifier(player, 'character_mining_speed_modifier', 'rpg', Math.round(strength * 0.006, 3))
    Modifiers.update_single_modifier(player, 'character_maximum_following_robot_count_bonus', 'rpg', Math.round(strength / 2 * 0.03, 3))

    local magic = rpg_t.magicka - 10
    local v = magic * 0.22
    Modifiers.update_single_modifier(player, 'character_build_distance_bonus', 'rpg', math.min(60, Math.round(v * 0.12, 3)))
    Modifiers.update_single_modifier(player, 'character_item_drop_distance_bonus', 'rpg', math.min(60, Math.round(v * 0.05, 3)))
    Modifiers.update_single_modifier(player, 'character_reach_distance_bonus', 'rpg', math.min(60, Math.round(v * 0.12, 3)))
    Modifiers.update_single_modifier(player, 'character_loot_pickup_distance_bonus', 'rpg', math.min(20, Math.round(v * 0.12, 3)))
    Modifiers.update_single_modifier(player, 'character_item_pickup_distance_bonus', 'rpg', math.min(20, Math.round(v * 0.12, 3)))
    Modifiers.update_single_modifier(player, 'character_resource_reach_distance_bonus', 'rpg', math.min(20, Math.round(v * 0.05, 3)))
    if rpg_t.mana_max >= rpg_extra.mana_limit then
        rpg_t.mana_max = rpg_extra.mana_limit
    else
        rpg_t.mana_max = Math.round((magic) * 2, 3)
    end

    local dexterity = rpg_t.dexterity - 10
    Modifiers.update_single_modifier(player, 'character_running_speed_modifier', 'rpg', Math.round(dexterity * 0.0010, 3)) -- reduced since too high speed kills UPS.
    Modifiers.update_single_modifier(player, 'character_crafting_speed_modifier', 'rpg', Math.round(dexterity * 0.015, 3))
    Modifiers.update_single_modifier(player, 'character_health_bonus', 'rpg', Math.round((rpg_t.vitality - 10) * 6, 3))
    Modifiers.update_player_modifiers(player)
end

function Public.level_up_effects(player)
    local position = { x = player.physical_position.x - 0.75, y = player.physical_position.y - 1 }
    player.create_local_flying_text(
        {
            position = position,
            text = '+LVL',
            color = level_up_floating_text_color,
        }
    )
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
                text = '✚',
                color = { 255, Math.random(0, 100), 0 },
            }
        )
    end
    player.play_sound { path = 'utility/achievement_unlocked', volume_modifier = 0.50 }
end

function Public.cast_spell(player, failed)
    local position = { x = player.physical_position.x - 0.75, y = player.physical_position.y - 1 }
    local b = 0.75
    if not failed then
        for _ = 1, 3, 1 do
            local p =
            {
                (position.x + 0.4) + (b * -1 + Math.random(0, b * 20) * 0.1),
                position.y + (b * -1 + Math.random(0, b * 20) * 0.1)
            }
            player.create_local_flying_text(
                {
                    position = p,
                    text = '✔️',
                    color = { 255, Math.random(0, 100), 0 },
                }
            )
        end
        player.play_sound { path = 'utility/scenario_message', volume_modifier = 1 }
    else
        for _ = 1, 3, 1 do
            local p =
            {
                (position.x + 0.4) + (b * -1 + Math.random(0, b * 20) * 0.1),
                position.y + (b * -1 + Math.random(0, b * 20) * 0.1)
            }
            player.create_local_flying_text(
                {
                    position = p,
                    text = '✖',
                    color = { 255, Math.random(0, 100), 0 },
                }
            )
        end
        player.play_sound { path = 'utility/cannot_build', volume_modifier = 1 }
    end
end

function Public.xp_effects(player)
    local position = { x = player.physical_position.x - 0.75, y = player.physical_position.y - 1 }
    player.create_local_flying_text(
        {
            position = position,
            text = '+XP',
            color = level_up_floating_text_color,
        }
    )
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
                text = '✚',
                color = { 255, Math.random(0, 100), 0 },
                speed = 100
            }
        )
    end
    player.play_sound { path = 'utility/achievement_unlocked', volume_modifier = 0.50 }
end

function Public.boost_effects(player)
    local position = { x = player.physical_position.x - 0.75, y = player.physical_position.y - 1 }
    local b = 0.75
    for _ = 1, 10, 1 do
        local p =
        {
            (position.x + 0.4) + (b * -1 + Math.random(0, b * 20) * 0.1),
            position.y + (b * -1 + Math.random(0, b * 20) * 0.1)
        }
        player.create_local_flying_text(
            {
                position = p,
                text = '♻️',
                color = { Math.random(0, 100), Math.random(0, 100), 0 },
            }
        )
    end
end

function Public.set_crafting_boost(player, get_dex_modifier)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return false
    end

    if rpg_t.crafting_boost then
        return
    end

    Public.boost_effects(player)

    rpg_t.crafting_boost = get_dex_modifier * 0.03
    local bonus_length = 3600 * get_dex_modifier * 0.003
    rpg_t.old_character_crafting_speed_modifier = player.character_crafting_speed_modifier
    Modifiers.update_single_modifier(player, 'character_crafting_speed_modifier', 'crafting_boost', rpg_t.crafting_boost)
    Modifiers.update_player_modifiers(player)
    Task.set_timeout_in_ticks(bonus_length, restore_crafting_boost_token, { player_index = player.index })
end

function Public.increment_duped_crafted_items(player)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return false
    end

    if not rpg_t.duped_items then
        rpg_t.duped_items = 0
    end

    rpg_t.duped_items = rpg_t.duped_items + 1
end

function Public.restore_crafting_boost(player)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return false
    end

    if not rpg_t.crafting_boost then
        return
    end

    rpg_t.crafting_boost = nil
    rpg_t.old_character_crafting_speed_modifier = nil
    Modifiers.update_single_modifier(player, 'character_crafting_speed_modifier', 'crafting_boost')
end

function Public.get_range_modifier(player)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return false
    end
    local total = (rpg_t.strength - 10) * 0.010
    if total > 5 then -- limit it to 5 for now, until we've tested it enough
        total = 5
    end
    return Math.round(total, 3)
end

function Public.get_melee_modifier(player)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return false
    end
    local total = (rpg_t.strength - 10) * 0.10
    return total
end

function Public.get_dex_modifier(player)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return false
    end

    if rpg_t.dexterity < 100 then
        return 0
    end

    local total = (rpg_t.dexterity - 10) * 0.10
    return total
end

function Public.get_player_level(player)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return false
    end
    return rpg_t.level
end

function Public.get_area_of_effect_range(player)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return false
    end
    local total = (rpg_t.level - 10) * 0.05

    if rpg_t.level < 10 then
        total = 1
    end
    return total
end

function Public.get_final_damage_modifier(player)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return false
    end
    local rng = Math.random(10, 35) * 0.01
    return (rpg_t.strength - 10) * rng
end

function Public.get_final_damage(player, entity, original_damage_amount)
    local modifier = Public.get_final_damage_modifier(player)
    if not modifier then
        return false
    end
    local damage = original_damage_amount + original_damage_amount * modifier
    if entity.prototype.resistances then
        if entity.prototype.resistances.physical then
            damage = damage - entity.prototype.resistances.physical.decrease
            damage = damage - damage * entity.prototype.resistances.physical.percent
        end
    end
    damage = Math.round(damage, 3)
    if damage < 1 then
        damage = 1
    end
    return damage
end

function Public.get_heal_modifier(player)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return false
    end
    local callback = Public.get_vitality_custom_callback()
    if callback then
        callback({ player = player, rpg_t = rpg_t })
    end
    return (rpg_t.vitality - 10) * 0.06
end

function Public.get_heal_modifier_from_using_fish(player)
    local rpg_extra = Public.get('rpg_extra')
    if rpg_extra.disable_get_heal_modifier_from_using_fish then
        return
    end

    local base_amount = 80
    local rng = Math.random(base_amount, base_amount * rpg_extra.heal_modifier)
    local char = player.character
    local position = player.physical_position
    if char and char.valid then
        local health = player.character_health_bonus + 250
        local color
        if char.health > (health * 0.50) then
            color = { b = 0.2, r = 0.1, g = 1, a = 0.8 }
        elseif char.health > (health * 0.25) then
            color = { r = 1, g = 1, b = 0 }
        else
            color = { b = 0.1, r = 1, g = 0, a = 0.8 }
        end
        player.create_local_flying_text(
            {
                position = { position.x, position.y + 0.6 },
                text = '+' .. rng,
                color = color,
            }
        )
        char.health = char.health + rng
    end
end

function Public.get_mana_modifier_from_using_fish(player, item)
    local rpg_extra = Public.get('rpg_extra')
    if rpg_extra.disable_get_heal_modifier_from_using_fish then
        return
    end

    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then return end

    if rpg_t.mana_max < 1 then
        return
    end

    if rpg_t.mana >= rpg_t.mana_max then
        rpg_t.mana = rpg_t.mana_max
        return
    end

    if player.character == nil then return end


    local base_amount = item == 'cooked-fish' and 40 or item == 'grilled-fish' and 80 or 0
    local rng = Math.random(base_amount, base_amount * rpg_extra.mana_modifier)
    local position = player.physical_position
    local mana_max = rpg_t.mana_max
    local color
    if rpg_t.mana > (mana_max * 0.50) then
        color = { b = 0.2, r = 0.1, g = 1, a = 0.8 }
    elseif rpg_t.mana > (mana_max * 0.25) then
        color = { r = 1, g = 1, b = 0 }
    else
        color = { b = 0.1, r = 1, g = 0, a = 0.8 }
    end
    player.create_local_flying_text(
        {
            position = { position.x, position.y + 0.6 },
            text = '+' .. rng,
            color = color,
        }
    )
    rpg_t.mana = rpg_t.mana + rng
    if rpg_t.mana >= rpg_t.mana_max then
        rpg_t.mana = rpg_t.mana_max
    end
end

function Public.get_mana_modifier(player)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then return end
    local callback = Public.get_magicka_custom_callback()
    if callback then
        callback({ player = player, rpg_t = rpg_t })
    end
    if rpg_t.level <= 40 then
        return (rpg_t.magicka - 10) * 0.02000
    elseif rpg_t.level <= 80 then
        return (rpg_t.magicka - 10) * 0.01800
    else
        return (rpg_t.magicka - 10) * 0.01400
    end
end

function Public.get_life_on_hit(player)
    local rpg_t = Public.get_value_from_player(player.index)
    local callback = Public.get_vitality_custom_callback()
    if callback then
        callback({ player = player, rpg_t = rpg_t })
    end
    return (rpg_t.vitality - 10) * 0.4
end

function Public.get_aoe_punch_chance(player)
    local rpg_t = Public.get_value_from_player(player.index)
    local callback = Public.get_strength_custom_callback()
    if callback then
        callback({ player = player, rpg_t = rpg_t })
    end
    if rpg_t.strength < 100 then
        return 0
    end
    local chance = Math.round(rpg_t.strength * 0.007, 1)
    if chance > 100 then
        chance = 100
    end
    return chance
end

function Public.get_crafting_bonus_chance(player)
    local rpg_t = Public.get_value_from_player(player.index)
    local callback = Public.get_dexterity_custom_callback()
    if callback then
        callback({ player = player, rpg_t = rpg_t })
    end
    if rpg_t.dexterity < 100 then
        return 0
    end
    local chance = Math.round(rpg_t.dexterity * 0.007, 1)
    if chance > 100 then
        chance = 100
    end
    return chance
end

function Public.get_extra_following_robots(player)
    local rpg_t = Public.get_value_from_player(player.index)
    local strength = rpg_t.strength
    local count = Math.round(strength / 2 * 0.03, 3)
    return count
end

function Public.get_magicka(player)
    local rpg_t = Public.get_value_from_player(player.index)
    local callback = Public.get_magicka_custom_callback()
    if callback then
        callback({ player = player, rpg_t = rpg_t })
    end
    return (rpg_t.magicka - 10) * 0.080
end

function Public.register_cooldown_for_spell(player)
    local rpg_t = Public.get_value_from_player(player.index)

    local active_spell = Public.get_spell_by_name(rpg_t, rpg_t.dropdown_select_name)

    if not active_spell then
        return
    end

    if not rpg_t.cooldowns then
        rpg_t.cooldowns = {}
    end

    if rpg_t.special_cooldown then
        rpg_t.cooldowns[active_spell.entityName] =
        {
            cooldown = game.tick + rpg_t.special_cooldown,
            delay = rpg_t.special_cooldown
        }
        rpg_t.special_cooldown = nil
        return
    end

    rpg_t.cooldowns[active_spell.entityName] =
    {
        cooldown = game.tick + active_spell.cooldown,
        delay = active_spell.cooldown
    }
end

function Public.is_cooldown_active_for_player(player)
    local rpg_t = Public.get_value_from_player(player.index)
    local active_spell = Public.get_spell_by_name(rpg_t, rpg_t.dropdown_select_name)
    local cooldowns = rpg_t and rpg_t.cooldowns

    if not active_spell or not cooldowns then
        return false
    end

    local cd = cooldowns[active_spell.entityName]
    if not cd or not cd.cooldown then
        cooldowns[active_spell.entityName] = nil
        return false
    end

    return cd.cooldown > game.tick or false
end

function Public.get_cooldown_progressbar_for_player(player)
    local f = player.gui.screen[spell_gui_frame_name]
    if not f then
        return
    end
    local element = f[cooldown_indicator_name]
    if not element or not element.valid then
        return
    end

    return element
end

local show_cooldown_progressbar
show_cooldown_progressbar =
    Token.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end

            local tick = event.tick
            local now = game.tick
            local name = event.name

            local rpg_t = Public.get_value_from_player(player.index)
            if not rpg_t then
                return
            end

            local cooldowns = rpg_t.cooldowns
            if not cooldowns then
                return
            end

            if not cooldowns[name] then
                return
            end

            local element = Public.get_cooldown_progressbar_for_player(player)
            if not element or not element.valid then
                if now >= tick then
                    return
                else
                    Task.set_timeout_in_ticks(update_rate_progressbar, show_cooldown_progressbar, event)
                end
                return
            end

            if now >= tick then
                element.value = 0
                return
            end

            local active_spell = Public.get_spell_by_name(rpg_t, rpg_t.dropdown_select_name)
            if not active_spell then
                return
            end
            if event.name ~= active_spell.entityName then
                Task.set_timeout_in_ticks(update_rate_progressbar, show_cooldown_progressbar, event)
                return
            end

            local fade = ((tick - now) / event.delay)
            element.value = fade

            Task.set_timeout_in_ticks(update_rate_progressbar, show_cooldown_progressbar, event)
        end
    )
Public.show_cooldown_progressbar = show_cooldown_progressbar

local show_cooldown
show_cooldown =
    Token.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end

            local tick = event.tick
            local now = game.tick
            if now >= tick then
                local rpg_t = Public.get_value_from_player(player.index)
                if not rpg_t then
                    Server.output_script_data('No rpg_t found for player: ' .. tostring(player.name))
                    return
                end
                rpg_t.cooldown_enabled = nil
                return
            end

            local fade = ((now - tick) / event.delay) + 1

            if not player.character then
                Task.set_timeout_in_ticks(update_rate, show_cooldown, event)
                return
            end

            if player.physical_surface.name ~= player.character.surface.name then
                Task.set_timeout_in_ticks(update_rate, show_cooldown, event)
                return
            end

            draw_arc(
                {
                    color = { 1 - fade, fade, 0 },
                    max_radius = 0.5,
                    min_radius = 0.4,
                    start_angle = start_angle,
                    angle = fade * angle_multipler,
                    target =
                    {
                        entity = player.character,
                        offset = { x = 0, y = -2 },
                    },
                    surface = player.surface,
                    time_to_live = time_to_live
                }
            )

            Task.set_timeout_in_ticks(update_rate, show_cooldown, event)
        end
    )
Public.show_cooldown = show_cooldown

function Public.register_cooldown_for_player(player, spell)
    local rpg_t = Public.get_value_from_player(player.index)
    if rpg_t.cooldown_enabled then
        return
    end

    local player_spell = rpg_t.cooldowns and rpg_t.cooldowns[spell.entityName]
    if not player_spell then
        return
    end

    rpg_t.cooldown_enabled = true

    local delay = player_spell.delay
    if not delay then
        delay = spell.cooldown
    end

    Task.set_timeout_in_ticks(update_rate, show_cooldown, { player_index = player.index, tick = game.tick + delay, delay = delay })
end

function Public.register_cooldown_for_player_progressbar(player, spell)
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return
    end

    local player_spell = rpg_t.cooldowns and rpg_t.cooldowns[spell.entityName]
    if not player_spell or not type(player_spell) == 'table' then
        rpg_t.cooldowns[spell.entityName] = nil
        return
    end

    local delay = player_spell.delay
    if not delay then
        delay = spell.cooldown
    end

    Task.set_timeout_in_ticks(update_rate, show_cooldown_progressbar, { player_index = player.index, tick = game.tick + delay, delay = delay, name = spell.entityName })
end

--- Gives connected player some bonus xp if the map was preemptively shut down.
-- amount (integer) -- 10 levels
-- local Public = require 'modules.rpg.table' Public.give_xp(512)
function Public.give_xp(amount)
    for _, player in pairs(game.connected_players) do
        if not Public.validate_player(player) then
            return
        end
        Public.gain_xp(player, amount)
    end
end

-- Checks if the player is on the correct surface.
function Public.check_is_surface_valid(player)
    local is_surface_valid = false

    local callback = Public.get_surface_validation_token()
    if callback ~= nil then
        local stat = callback({ player_index = player.index })
        if stat then
            return true
        else
            return false
        end
    end

    local surface_name = Public.get('rpg_extra').surface_name
    if type(surface_name) == 'table' then
        for _, tbl_surface in pairs(surface_name) do
            if sub(player.physical_surface.name, 0, #tbl_surface) == tbl_surface then
                is_surface_valid = true
            end
        end
    else
        if sub(player.physical_surface.name, 0, #surface_name) ~= surface_name then
            return false
        else
            return true
        end
    end

    if not is_surface_valid then
        return false
    end

    return true
end

function Public.rpg_reset_player(player, one_time_reset)
    if not player.character then
        player.set_controller({ type = defines.controllers.god })
        player.create_character()
    end

    local rpg_t = Public.get_value_from_player(player.index)

    if one_time_reset and rpg_t and rpg_t.points_left > 0 then
        Server.output_script_data('RPG - ' .. player.name .. ' has points left on one time reset.')
        return false
    end

    local rpg_extra = Public.get('rpg_extra')

    local old_values = {}
    if one_time_reset then
        old_values =
        {
            total = rpg_t.total or 0,
            level = rpg_t.level,
            points_left = rpg_t.points_left,
            xp = rpg_t.xp,
            health_bar = rpg_t.health_bar,
            mana_bar = rpg_t.mana_bar,
            xp_sources = rpg_t.xp_sources,
            coin_sources = rpg_t.coin_sources
        }

        if rpg_t.text and rpg_t.text.valid then
            rpg_t.text.destroy()
            rpg_t.text = nil
        end
    end

    local base_reset_values =
    {
        level = 1,
        xp = 0,
        strength = 10,
        magicka = 10,
        dexterity = 10,
        vitality = 10,
        mana = 0,
        mana_max = 0,
        cooldowns = {},
        dropdown_select_index = 1,
        dropdown_select_name = Public.all_spells[1].name[1],
        spell_slot_count = 3,
        allocate_index = 1,
        amount = 0,
        explosive_bullets = false,
        enable_entity_spawn = false,
        last_floaty_text = visuals_delay,
        xp_since_last_floaty_text = 0,
        reset = one_time_reset,
        capped = false,
        rotated_entity_delay = 0,
        repaired_entity_delay = 0,
        last_mined_entity_position = { x = 0, y = 0 },
        last_spell_cast = { x = 0, y = 0 },
        show_bars = false,
        stone_path = false,
        aoe_punch = false,
        auto_toggle_features =
        {
            stone_path = false,
            aoe_punch = false
        },
        show_lvl_txt = true,
        crafting_chance = true,
        quality_crafting_chance = true,
        show_notification = true,
        has_been_notified_about_notification = false,
    }

    if one_time_reset then
        base_reset_values.health_bar = old_values.health_bar
        base_reset_values.mana_bar = old_values.mana_bar
        base_reset_values.points_left = 0
        base_reset_values.bonus = rpg_extra.breached_walls or 1
    else
        base_reset_values.points_left = 0
        base_reset_values.total = 0
        base_reset_values.bonus = 1
    end


    rpg_t = Public.set_new_player_tbl(player.index, base_reset_values)

    local filtered_spells = Public.get_all_spells_filtered(rpg_t)
    for i = 1, 8 do
        if i == 9 then break end
        local spell = filtered_spells[i]
        base_reset_values['dropdown_select_name_' .. i] = spell.name[1]
        base_reset_values['dropdown_select_index_' .. i] = i
    end

    if one_time_reset then
        rpg_t.points_left = old_values.points_left + old_values.total
        rpg_t.total = old_values.total
        rpg_t.xp = Math.round(old_values.xp)
        rpg_t.level = old_values.level
        rpg_t.xp_sources = old_values.xp_sources
        rpg_t.coin_sources = old_values.coin_sources
    else
        if rpg_t and rpg_extra.grant_xp_level and not rpg_t.granted_xp_level then
            rpg_t.granted_xp_level = true
            local to_grant = Public.experience_levels[rpg_t.level + rpg_extra.grant_xp_level]
            Public.gain_xp(player, to_grant, true, false, 'start_level')
        end
    end

    Modifiers.reset_player_modifiers(player)
    Public.draw_gui_char_button(player)
    Public.draw_level_text(player)
    Task.set_timeout_in_ticks(5, create_level_text_token, { player_index = player.index })
    Public.update_char_button(player)
    Public.update_player_stats(player)
    return true
end

function Public.rpg_reset_all_players()
    local rpg_t = Public.get('rpg_t')
    local rpg_extra = Public.get('rpg_extra')
    for k, _ in pairs(rpg_t) do
        rpg_t[k] = nil
    end
    for _, p in pairs(game.connected_players) do
        Public.rpg_reset_player(p)
    end
    rpg_extra.breached_walls = 1
    rpg_extra.reward_new_players = 0
    rpg_extra.global_pool = 0
    rpg_extra.pool_sources = {}
    rpg_extra.team_coin_sources = {}
end

function Public.count_coins(source, amount, player)
    if not player then
        local rpg_extra = Public.get('rpg_extra')
        rpg_extra.team_coin_sources = rpg_extra.team_coin_sources or {}
        rpg_extra.team_coin_sources[source] = (rpg_extra.team_coin_sources[source] or 0) + amount
        return
    end

    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return
    end

    rpg_t.coin_sources = rpg_t.coin_sources or {}
    rpg_t.coin_sources[source] = (rpg_t.coin_sources[source] or 0) + amount
end

-- local Public = require 'modules.rpg.table' Public.gain_xp(game.players['Gerkiz'], 5012, true)
function Public.gain_xp(player, amount, added_to_pool, text, source)
    if not Public.validate_player(player) then
        return
    end

    local rpg_extra = Public.get('rpg_extra')
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return
    end

    if Public.level_limit_exceeded(player) then
        add_to_global_pool(amount, false, source)
        if not rpg_t.capped then
            rpg_t.capped = true
            local message = ({ 'rpg_functions.max_level' })
            Alert.alert_player_warning(player, 10, message)
        end
        return
    end

    if rpg_t.capped then
        rpg_t.capped = false
    end

    local final_amount = amount

    if not added_to_pool then
        Public.debug_log('RPG - ' .. player.name .. ' got org xp: ' .. amount)
        local fee = amount - add_to_global_pool(amount, true, source)
        Public.debug_log('RPG - ' .. player.name .. ' got fee: ' .. fee)
        final_amount = Math.round(amount, 3) - fee

        if rpg_extra.difficulty then
            final_amount = final_amount + rpg_extra.difficulty
        end

        Public.debug_log('RPG - ' .. player.name .. ' got after fee: ' .. final_amount)
    else
        Public.debug_log('RPG - ' .. player.name .. ' got org xp: ' .. amount)
    end

    source = source or 'other'
    rpg_t.xp_sources = rpg_t.xp_sources or {}
    rpg_t.xp_sources[source] = (rpg_t.xp_sources[source] or 0) + final_amount

    rpg_t.xp = Math.round(rpg_t.xp + final_amount, 3)
    rpg_t.xp_since_last_floaty_text = Math.round(rpg_t.xp_since_last_floaty_text + final_amount)

    if not experience_levels[rpg_t.level + 1] then
        return
    end

    local f = player.gui.screen[main_frame_name]
    if f and f.valid then
        local d = Gui.get_data(f)
        if d.exp_gui and d.exp_gui.valid then
            d.exp_gui.caption = math.floor(rpg_t.xp)
        end
    end

    if rpg_t.xp >= experience_levels[rpg_t.level + 1] then
        level_up(player)
    end

    if rpg_t.last_floaty_text > game.tick then
        if not text then
            return
        end
    end

    local text_to_draw
    if text then
        text_to_draw = '+' .. math.floor(final_amount) .. ' xp'
    else
        text_to_draw = '+' .. math.floor(rpg_t.xp_since_last_floaty_text) .. ' xp'
    end

    player.create_local_flying_text(
        {
            text = text_to_draw,
            position = player.physical_position,
            color = xp_floating_text_color,
        })

    rpg_t.xp_since_last_floaty_text = 0
    rpg_t.last_floaty_text = game.tick + visuals_delay
end

function Public.global_pool(players, count)
    local rpg_extra = Public.get('rpg_extra')

    if not rpg_extra.global_pool or count < 1 then
        return
    end

    local pool = math.floor(rpg_extra.global_pool)

    local random_amount = Math.random(5000, 10000)

    if pool <= random_amount then
        return
    end

    if pool >= 20000 then
        pool = 20000
    end

    local share = pool / count
    local leftover = share / 10

    Public.debug_log('RPG - Share per player:' .. share)

    for i = 1, #players do
        local p = players[i]
        if p.afk_time < 5000 then
            if not Public.level_limit_exceeded(p) then
                Public.gain_xp(p, share, false, true, 'pool')
                Public.xp_effects(p)
            else
                rpg_extra.leftover_pool = rpg_extra.leftover_pool + leftover
                Public.debug_log('RPG - player capped: ' .. p.name .. '. Amount to pool:' .. leftover)
            end
        else
            local message = ({ 'rpg_functions.pool_reward', p.name })
            Alert.alert_player_warning(p, 10, message)
            rpg_extra.leftover_pool = rpg_extra.leftover_pool + leftover
            Public.debug_log('RPG - player AFK: ' .. p.name .. '. Amount to pool:' .. leftover)
        end
    end

    rpg_extra.global_pool = Math.round(rpg_extra.leftover_pool or 0, 8)
    rpg_extra.leftover_pool = 0
end

local damage_player_over_time_token =
    Token.register(
        function (data)
            local player = data.player
            if not player.character or not player.character.valid then
                return
            end
            player.character.health = player.character.health - (player.character.health * 0.05)
            player.character.surface.create_entity({ name = 'water-splash', position = player.physical_position })
        end
    )

--- Damages a player over time.
function Public.damage_player_over_time(player, amount)
    if not player or not player.valid then
        return
    end

    amount = amount or 10
    local tick = 20
    for _ = 1, amount, 1 do
        Task.set_timeout_in_ticks(tick, damage_player_over_time_token, { player = player })
        tick = tick + 15
    end
end

--- Distributes the global xp pool to every connected player.
function Public.distribute_pool()
    local count = #game.connected_players
    local players = game.connected_players
    Public.global_pool(players, count)
    print('Distributed the global XP pool')
end

--- Shows a notification to a player.
--- @param player LuaPlayer
--- @param message string
--- @param color table
function Public.display_notification(player, message, color)
    if not player or not player.valid then
        return
    end
    local rpg_t = Public.get_value_from_player(player.index)
    if not rpg_t then
        return
    end
    if not rpg_t.show_notification then
        return
    end
    color = color or Color.white
    player.print('[color=yellow][RPG][/color] ' .. message, { color = color })
end

Public.has_health_boost = has_health_boost
Public.set_health_boost = set_health_boost

Public.add_to_global_pool = add_to_global_pool
