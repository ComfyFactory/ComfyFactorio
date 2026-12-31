local Global = require 'utils.global'
local Event = require 'utils.event'
local Utils = require 'utils.utils'
local Server = require 'utils.server'
local Gui = require 'utils.gui'
local Task = require 'utils.task_token'
local shuffle = table.shuffle_table
local WD = require 'modules.wave_defense.table'
local format_number = require 'util'.format_number
local ICWT = require 'maps.mountain_fortress_v3.icw.table'
local Core = require 'utils.core'
local Public = require 'maps.mountain_fortress_v3.table'
local Alert = require 'utils.alert'
local RPG = require 'modules.rpg.table'
local Beam = require 'modules.render_beam'
local Discord = require 'utils.discord'
local Difficulty = require 'modules.difficulty_vote_by_amount'
local Math = require 'utils.math.math'
local BiterHealthBooster = require 'modules.biter_health_booster_v2'

local this =
{
    enabled = false,
    rounds_survived = 0,
    current_streak = 0,
    best_streak = 0,
    season = 1,
    buffs = {},
    permanent_buffs = {},
    reset_after = 60,
    time_to_reset = 60
}

local deep_copy = table.deep_copy
local dataset = 'scenario_settings'
local season_keys =
{
    official = { current = 'mtn_v3', previous = 'mtn_v3_previous' },
    official_modded = { current = 'mtn_v3_modded', previous = 'mtn_v3_modded_previous' },
    development = { current = 'mtn_v3_dev', previous = 'mtn_v3_previous_dev' },
    development_modded = { current = 'mtn_v3_dev_modded', previous = 'mtn_v3_modded_previous_dev' }
}
local season_load_timeout = 300
local objectives_version = 4
local max_relaxed_losses = 3
local relaxed_fields = { expected = true, required = true, count = true, groups = true, load = true, players = true }
local extra_objectives = {}
local extra_objectives_by_name = {}
local send_ping_to_channel = Discord.channel_names.mtn_channel
local minerals_lookup_table = {}
local enemies_lookup_table = {}
local apply_buffs
local apply_permanent_buffs

Global.register(
    this,
    function (tbl)
        this = tbl
    end
)

Global.register(
    minerals_lookup_table,
    function (tbl)
        minerals_lookup_table = tbl
    end
)

Global.register(
    enemies_lookup_table,
    function (tbl)
        enemies_lookup_table = tbl
    end
)

local damage_types = { 'physical', 'explosion', 'laser' }

local buff_to_string =
{
    ['starting_items'] = 'Starting items',
    ['character_running_speed_modifier'] = 'Movement',
    ['manual_mining_speed_modifier'] = 'Mining',
    ['character_resource_reach_distance_bonus'] = 'Resource reach',
    ['character_item_pickup_distance_bonus'] = 'Item pickup',
    ['character_loot_pickup_distance_bonus'] = 'Loot pickup',
    ['laboratory_speed_modifier'] = 'Laboratory speed',
    ['laboratory_productivity_bonus'] = 'Laboratory productivity',
    ['worker_robots_storage_bonus'] = 'Robot storage',
    ['worker_robots_battery_modifier'] = 'Robot battery',
    ['worker_robots_speed_modifier'] = 'Robot speed',
    ['mining_drill_productivity_bonus'] = 'Mining drill speed',
    ['character_health_bonus'] = 'Character health',
    ['character_inventory_slots_bonus'] = 'Inventory slots',
    ['character_build_distance_bonus'] = 'Build distance',
    ['character_reach_distance_bonus'] = 'Reach',
    ['distance'] = 'All distance modifiers',
    ['manual_crafting_speed_modifier'] = 'Crafting',
    ['xp_bonus'] = 'XP Points',
    ['xp_level'] = 'XP Level'
}

local shutdown_scenario_token =
    Task.register(
        function ()
            Server.stop_scenario()
        end
    )

local start_scenario_token =
    Task.register(
        function ()
            Server.start_scenario('Mountain_Fortress_v3')
        end
    )

local function upperCase(str)
    return (str:gsub('^%l', string.upper))
end

local function notify_season_over_to_discord(perm_buff)
    local server_name_matches = Server.check_server_name(Public.discord_name)

    local stateful = Public.get_stateful()

    if not stateful.buffs_collected then
        apply_buffs()
    end
    if not stateful.permanent_buffs_collected then
        apply_permanent_buffs()
    end
    local buffs = ''
    if stateful.buffs and next(stateful.buffs) then
        if stateful.buffs_collected and next(stateful.buffs_collected) then
            if stateful.buffs_collected.starting_items then
                buffs = buffs .. 'Starting items:\n'
                for item_name, item_data in pairs(stateful.buffs_collected.starting_items) do
                    if item_data.quality then
                        buffs = buffs .. upperCase(item_name) .. ': ' .. upperCase(item_data.quality)
                    else
                        buffs = buffs .. upperCase(item_name) .. ': ' .. item_data.count
                    end
                    buffs = buffs .. '\n'
                end
                buffs = buffs .. '\n'
            end

            buffs = buffs .. 'Force buffs:\n'
            for name, buff_data in pairs(stateful.buffs_collected) do
                if type(buff_data.amount) ~= 'table' and name ~= 'starting_items' then
                    if name == 'xp_level' or name == 'xp_bonus' or name == 'character_health_bonus'
                        or name == 'character_inventory_slots_bonus' or name == 'character_build_distance_bonus' then
                        if buff_data.count and buff_to_string[name] then
                            buffs = buffs .. buff_to_string[name] .. ': ' .. buff_data.count
                        else
                            buffs = buffs .. upperCase(name) .. ': Active' .. '\n'
                        end
                    else
                        if buff_data.count and buff_to_string[name] then
                            buffs = buffs .. buff_to_string[name] .. ': ' .. (buff_data.count * 100) .. '%'
                        elseif type(buff_data) == 'table' then
                            for _, t_data in pairs(buff_data) do
                                if t_data and type(t_data) == 'table' then
                                    buffs = buffs .. upperCase(t_data.name) .. ': Active' .. '\n'
                                end
                            end
                        elseif buff_data.name then
                            buffs = buffs .. upperCase(buff_data.name) .. ': Active' .. '\n'
                        else
                            buffs = buffs .. upperCase(name) .. ': Active' .. '\n'
                        end
                    end
                    buffs = buffs .. '\n'
                end
            end
        end
    end

    local text =
    {
        title = 'Season: ' .. stateful.season .. ' is over!',
        description = 'Game statistics from the season is below',
        color = 'success',
        fields =
        {
            {
                title = 'Rounds survived:',
                description = stateful.rounds_survived,
                inline = 'false'
            },
            {
                title = 'Best win streak:',
                description = stateful.best_streak or 'None',
                inline = 'false'
            },
            {
                title = 'Buffs granted:',
                description = buffs,
                inline = 'false'
            },
            {
                title = 'Permanent buffs granted:',
                description = perm_buff.discord,
                inline = 'false'
            }
        }

    }
    if server_name_matches then
        Server.to_discord_named_parsed_embed(send_ping_to_channel, text)
    else
        Server.to_discord_embed_parsed(text)
    end

    stateful.buffs_collected = {}
    stateful.permanent_buffs_collected = {}
end

local function get_item_produced_count(item_name, quality)
    local force = game.forces.player
    local statistics = Public.get('statistics')

    if not Public.get('is_quality_from_production_enabled') then
        quality = 'normal'
    end

    if not statistics.surface_production then
        statistics.surface_production = {}
    end

    if not statistics.surface_production[item_name] then
        statistics.surface_production[item_name] = {}
    end

    local total_production = 0

    for surface_name, _ in pairs(statistics.surface_production[item_name]) do
        local surface_exists = game.get_surface(surface_name) and game.get_surface(surface_name).valid
        if not surface_exists then
            statistics.surface_production[item_name][surface_name] = nil
        end
    end

    for _, surface in pairs(game.surfaces) do
        if surface.valid then
            local surface_name = surface.name
            local current_production = force.get_item_production_statistics(surface_name).get_input_count({ name = item_name, quality = quality }) or 0

            if not statistics.surface_production[item_name][surface_name] then
                statistics.surface_production[item_name][surface_name] = current_production
            else
                local previous_production = statistics.surface_production[item_name][surface_name]
                local production_difference = current_production - previous_production
                if production_difference > 0 then
                    total_production = total_production + production_difference
                end
                statistics.surface_production[item_name][surface_name] = current_production
            end
        end
    end

    if not statistics.running_total then
        statistics.running_total = {}
    end

    if not statistics.running_total[item_name] then
        statistics.running_total[item_name] = 0
    end

    statistics.running_total[item_name] = statistics.running_total[item_name] + total_production

    return statistics.running_total[item_name]
end

local function get_entity_mined_count(_, item_name)
    local force = game.forces.player
    local starting_planet = Public.get_planet()

    local count = 0
    for name, entity_count in pairs(force.get_entity_build_count_statistics(starting_planet).output_counts) do
        if name:find(item_name) then
            count = count + entity_count
        end
    end

    return count
end

local function get_killed_enemies_count(primary, secondary)
    local force = game.forces.player
    local starting_planet = Public.get_planet()

    local count = 0
    for name, entity_count in pairs(force.get_kill_count_statistics(starting_planet).input_counts) do
        if name:find(primary) or name:find(secondary) then
            count = count + entity_count
        end
    end

    return count
end

local move_all_players_token =
    Task.register(
        function ()
            Public.move_all_players()
        end
    )

local search_corpse_token =
    Task.register(
        function (event)
            local player_index = event.player_index
            if not player_index then return end
            local player = game.get_player(player_index)

            if not player or not player.valid then
                return
            end

            local pos = player.physical_position
            local entities =
                player.surface.find_entities_filtered
                {
                    area = { { pos.x - 0.5, pos.y - 0.5 }, { pos.x + 0.5, pos.y + 0.5 } },
                    name = 'character-corpse'
                }

            local entity
            for _, e in ipairs(entities) do
                if e.character_corpse_tick_of_death then
                    entity = e
                    break
                end
            end

            if not entity or not entity.valid then
                return
            end

            entity.destroy()

            local text = { 'mtn_v3_round.corpse_consumed', player.name }

            game.print(text)
        end
    )

local function on_pre_player_died(event)
    local player_index = event.player_index
    local player = game.get_player(player_index)

    if not player or not player.valid then
        return
    end

    local surface = player.surface

    local corpse_removal_disabled = Public.get('corpse_removal_disabled')
    if corpse_removal_disabled then
        return
    end

    local starting_planet = Public.get_planet()

    if string.sub(surface.name, 0, #starting_planet) ~= starting_planet then
        return
    end

    -- player.ticks_to_respawn = 1800 * (this.rounds_survived + 1)

    Task.set_timeout_in_ticks(5, search_corpse_token, { player_index = player.index })
end

local function get_random_quality()
    if not Public.is_modded_pt2 then
        return 'normal'
    end

    if not Public.get('is_quality_from_production_enabled') then
        return 'normal'
    end

    local rounds = this.rounds_survived
    local quality_per_level = Public.quality_per_level_objectives
    local best_key = 1

    for level, _ in pairs(quality_per_level) do
        if rounds >= level then
            if level > best_key then
                best_key = level
            end
        end
    end

    local quality_list = quality_per_level[best_key]
    return quality_list[Math.random(1, #quality_list)]
end

local function on_market_item_purchased(event)
    if not event.cost then
        return
    end

    local coins = this.objectives.locomotive_market_coins_spent
    if not coins then
        return
    end

    coins.spent = coins.spent + event.cost
end

local empty_token =
    Task.register(
        function ()
            return false
        end
    )

-- Shared by the objective and its 25/50/75 % steps, so both count the same things.
function Public.get_objective_kill_count()
    if not enemies_lookup_table or not next(enemies_lookup_table) then
        Public.create_enemies_lookup_table()
    end

    local count = 0
    for name, entity_count in pairs(game.forces.player.get_kill_count_statistics(Public.get_planet()).input_counts) do
        if enemies_lookup_table[name] then
            count = count + entity_count
        end
    end
    return count
end

function Public.get_objective_minerals_count()
    if not minerals_lookup_table or not next(minerals_lookup_table) then
        Public.create_minerals_lookup_table()
    end

    local count = 0
    for name, entity_count in pairs(game.forces.player.get_entity_build_count_statistics(Public.get_planet()).output_counts) do
        if minerals_lookup_table[name] then
            count = count + entity_count
        end
    end
    return count
end

local killed_enemies_token =
    Task.register(
        function ()
            local actual = Public.get_objective_kill_count()
            local expected = this.objectives.killed_enemies
            if actual >= expected then
                return true, { 'stateful.enemies_killed' }, { 'stateful.done', format_number(expected, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_completed' }
            end

            return false, { 'stateful.enemies_killed' }, { 'stateful.not_done', format_number(actual, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_not_completed' }
        end
    )

local damage_dealt_type_token =
    Task.register(
        function ()
            local actual = BiterHealthBooster.get_damage_dealt(this.objectives.damage_dealt_type.damage_type)
            local expected = this.objectives.damage_dealt_type.expected
            if actual >= expected then
                return true, { 'stateful.damage_dealt_type', this.objectives.damage_dealt_type.damage_type }, { 'stateful.done', format_number(expected, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_completed' }
            end

            return false, { 'stateful.damage_dealt_type', this.objectives.damage_dealt_type.damage_type }, { 'stateful.not_done', format_number(actual, true), format_number(expected, true) }, { 'stateful.generic_tooltip' },
                {
                    'stateful.tooltip_not_completed'
                }
        end
    )

local handcrafted_items_token =
    Task.register(
        function ()
            local actual = this.objectives.handcrafted_items.actual
            local expected = this.objectives.handcrafted_items.expected
            if actual >= expected then
                return true, { 'stateful.crafted_items', this.objectives.handcrafted_items.name }, { 'stateful.done', format_number(expected, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_completed' }
            end

            return false, { 'stateful.crafted_items', this.objectives.handcrafted_items.name }, { 'stateful.not_done', format_number(actual, true), format_number(expected, true) }, { 'stateful.generic_tooltip' },
                {
                    'stateful.tooltip_not_completed'
                }
        end
    )

local handcrafted_items_any_token =
    Task.register(
        function ()
            local actual = this.objectives.handcrafted_items_any.actual
            local expected = this.objectives.handcrafted_items_any.expected
            if actual >= expected then
                return true, { 'stateful.crafted_items', this.objectives.handcrafted_items_any.name }, { 'stateful.done', format_number(expected, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_completed' }
            end

            return false, { 'stateful.crafted_items', this.objectives.handcrafted_items_any.name }, { 'stateful.not_done', format_number(actual, true), format_number(expected, true) }, { 'stateful.generic_tooltip' },
                {
                    'stateful.tooltip_not_completed'
                }
        end
    )

local launch_item_token =
    Task.register(
        function ()
            local actual = this.objectives.launch_item.actual
            local expected = this.objectives.launch_item.expected
            if actual >= expected then
                return true, { 'stateful.launch_item', this.objectives.launch_item.name }, { 'stateful.done', format_number(expected, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_completed' }
            end

            return false, { 'stateful.launch_item', this.objectives.launch_item.name }, { 'stateful.not_done', format_number(actual, true), format_number(expected, true) }, { 'stateful.generic_tooltip' },
                {
                    'stateful.tooltip_not_completed'
                }
        end
    )

local cast_spell_token =
    Task.register(
        function ()
            local actual = this.objectives.cast_spell.actual
            local expected = this.objectives.cast_spell.expected
            if actual >= expected then
                return true, { 'stateful.cast_spell', this.objectives.cast_spell.name }, { 'stateful.done', format_number(expected, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_completed' }
            end

            return false, { 'stateful.cast_spell', this.objectives.cast_spell.name }, { 'stateful.not_done', format_number(actual, true), format_number(expected, true) }, { 'stateful.generic_tooltip' },
                {
                    'stateful.tooltip_not_completed'
                }
        end
    )

local cast_spell_any_token =
    Task.register(
        function ()
            local actual = this.objectives.cast_spell_any.actual
            local expected = this.objectives.cast_spell_any.expected
            if actual >= expected then
                return true, { 'stateful.cast_spell', this.objectives.cast_spell_any.name }, { 'stateful.done', format_number(expected, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_completed' }
            end

            return false, { 'stateful.cast_spell', this.objectives.cast_spell_any.name }, { 'stateful.not_done', format_number(actual, true), format_number(expected, true) }, { 'stateful.generic_tooltip' },
                {
                    'stateful.tooltip_not_completed'
                }
        end
    )

local research_level_selection_token =
    Task.register(
        function ()
            local actual = this.objectives.research_level_selection.research_count
            local expected = this.objectives.research_level_selection.count
            if actual >= expected then
                return true, { 'stateful.research', this.objectives.research_level_selection.name }, { 'stateful.done', expected, expected }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_completed' }
            end
            return false, { 'stateful.research', this.objectives.research_level_selection.name }, { 'stateful.not_done', actual, expected }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_not_completed' }
        end
    )

local locomotive_market_coins_spent_token =
    Task.register(
        function ()
            local coins = this.objectives.locomotive_market_coins_spent
            local actual = coins.spent
            local expected = coins.required
            if actual >= expected then
                return true, { 'stateful.market_spent' }, { 'stateful.done', format_number(expected, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_completed' }
            end
            return false, { 'stateful.market_spent' }, { 'stateful.not_done', format_number(actual, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_not_completed' }
        end
    )

local minerals_farmed_token =
    Task.register(
        function ()
            local actual = Public.get_objective_minerals_count()
            local expected = this.objectives.minerals_farmed
            if actual >= expected then
                return true, { 'stateful.minerals_mined' }, { 'stateful.done', format_number(expected, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_completed' }
            end
            return false, { 'stateful.minerals_mined' }, { 'stateful.not_done', format_number(actual, true), format_number(expected, true) }, { 'stateful.mined_entities_tooltip' }, { 'stateful.tooltip_not_completed_entities' }
        end
    )

local rockets_launched_token =
    Task.register(
        function ()
            local actual = game.forces.player.rockets_launched
            local expected = this.objectives.rockets_launched
            if actual >= expected then
                return true, { 'stateful.launch_rockets' }, { 'stateful.done', format_number(expected, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_completed' }
            end
            return false, { 'stateful.launch_rockets' }, { 'stateful.not_done', format_number(actual, true), format_number(expected, true) }, { 'stateful.generic_tooltip' }, { 'stateful.tooltip_not_completed' }
        end
    )

local ctf_token =
    Task.register(
        function ()
            local objective = this.objectives.ctf
            local completed = objective.actual >= objective.expected
            return completed, { 'stateful.ctf', objective.expected },
                { completed and 'stateful.done' or 'stateful.not_done', objective.actual, objective.expected },
                { 'stateful.ctf_tooltip' },
                { completed and 'stateful.tooltip_completed' or 'stateful.tooltip_not_completed' }
        end
    )

local function scale(setting, limit, factor)
    factor = factor or 1.05
    local scale_value = Math.floor(setting * (factor ^ this.rounds_survived))
    if limit and scale_value >= limit then
        return limit
    end
    return Math.floor(scale_value)
end

local function scale_lin(setting, limit, factor)
    factor = factor or 1.05
    local scale_value = Math.floor(setting + (factor * this.rounds_survived))
    if limit and scale_value >= limit then
        return limit
    end
    return Math.floor(scale_value)
end

local function make_entry(item)
    local quality_multiplier =
    {
        normal = 1.0,
        uncommon = 0.75,
        rare = 0.5,
        epic = 0.25,
        legendary = 0.1
    }

    local quality = get_random_quality()
    local multiplier = quality_multiplier[quality] or 1
    local count = Math.floor(item[2] * multiplier)

    return
    {
        name = item[1],
        count = Math.max(1, count),
        quality = quality
    }
end

local function get_random_items()
    local basic =
    {
        { 'copper-cable', scale(2000000, 40000000) },
        { 'copper-plate', scale(1500000, 30000000) },
        { 'electronic-circuit', scale(500000, 10000000) },
        { 'iron-gear-wheel', scale(500000, 10000000) },
        { 'iron-plate', scale(1500000, 30000000) },
        { 'iron-stick', scale(1000000, 20000000) },
        { 'steel-plate', scale(200000, 4000000) }
    }
    local supplies =
    {
        { 'explosives', scale(200000, 4000000) },
        { 'rocket', scale(60000, 1200000) },
        { 'explosive-rocket', scale(40000, 800000) },
        { 'slowdown-capsule', scale(10000, 200000) },
        { 'laser-turret', scale(1200, 24000) },
        { 'stone-wall', scale(20000, 400000) },
        { 'uranium-rounds-magazine', scale(8000, 160000) },
        { 'explosive-uranium-cannon-shell', scale(6000, 120000) },
        { 'distractor-capsule', scale(1200, 24000) },
        { 'cluster-grenade', scale(1500, 30000) },
        { 'repair-pack', scale(25000, 500000) },
        { 'piercing-rounds-magazine', scale(25000, 500000) },
        { 'transport-belt', scale(120000, 2400000) },
        { 'inserter', scale(35000, 700000) },
        { 'small-lamp', scale(35000, 700000) }
    }
    local advanced =
    {
        { 'advanced-circuit', scale(70000, 1400000) },
        { 'electric-engine-unit', scale(30000, 600000) },
        { 'engine-unit', scale(50000, 1000000) },
        { 'processing-unit', scale(10000, 200000) },
        { 'accumulator', scale(30000, 600000) },
        { 'refined-concrete', scale(150000, 3000000) },
        { 'uranium-fuel-cell', scale(10000, 200000) }
    }

    if Public.is_modded_pt2 then
        table.insert(basic, { 'lithium', scale(5000, 100000) })
        table.insert(basic, { 'lithium-plate', scale(5000, 100000) })
        table.insert(basic, { 'carbon', scale(20000, 400000) })
        table.insert(advanced, { 'carbon-fiber', scale(1000, 20000) })
        table.insert(advanced, { 'tungsten-carbide', scale(3000, 60000) })
        table.insert(advanced, { 'tungsten-plate', scale(2000, 40000) })
        table.insert(advanced, { 'holmium-plate', scale(10000, 200000) })
        table.insert(advanced, { 'supercapacitor', scale(1500, 30000) })
        table.insert(advanced, { 'superconductor', scale(4000, 80000) })
        table.insert(supplies, { 'turbo-splitter', scale(150, 3000) })
        table.insert(supplies, { 'turbo-transport-belt', scale(400, 8000) })
        table.insert(supplies, { 'turbo-underground-belt', scale(100, 2000) })
    end

    local container = {}
    for index, category in ipairs({ basic, supplies, advanced }) do
        shuffle(category)
        local entry = make_entry(category[1])
        if this.test_mode then
            entry.count = 1
        end
        container[index] = entry
    end

    return container
end


local function get_random_item()
    local items =
    {
        { 'efficiency-module', scale(7500, 150000) },
        { 'productivity-module', scale(7500, 150000) },
        { 'speed-module', scale(7500, 150000) },
        { 'efficiency-module-2', scale(600, 12000) },
        { 'productivity-module-2', scale(600, 12000) },
        { 'speed-module-2', scale(600, 12000) },
        { 'efficiency-module-3', scale(150, 3000) },
        { 'productivity-module-3', scale(150, 3000) },
        { 'speed-module-3', scale(150, 3000) },
        { 'automation-science-pack', scale(50000, 1000000) },
        { 'logistic-science-pack', scale(22000, 440000) },
        { 'military-science-pack', scale(7500, 150000) },
        { 'chemical-science-pack', scale(7500, 150000) },
        { 'production-science-pack', scale(2000, 40000) },
        { 'utility-science-pack', scale(2000, 40000) },
    }

    if Public.is_modded_pt2 then
        table.insert(items, { 'quality-module', scale(7500, 150000) })
        table.insert(items, { 'quality-module-2', scale(600, 12000) })
        table.insert(items, { 'quality-module-3', scale(150, 3000) })
        table.insert(items, { 'space-science-pack', scale(1000, 20000) })
        table.insert(items, { 'metallurgic-science-pack', scale(1000, 20000) })
        table.insert(items, { 'agricultural-science-pack', scale(1000, 20000) })
        table.insert(items, { 'electromagnetic-science-pack', scale(1000, 20000) })
        table.insert(items, { 'cryogenic-science-pack', scale(500, 10000) })
    end

    if this.rounds_survived > 100 then
        table.insert(items, { 'promethium-science-pack', scale(50, 1000) })
    end

    shuffle(items)
    shuffle(items)
    shuffle(items)
    shuffle(items)

    return make_entry(items[1])
end

local function get_random_handcrafted_item()
    local growth = 1.02
    local items =
    {
        { 'advanced-circuit', scale(150, 600, growth) },
        { 'copper-cable', scale(4000, 16000, growth) },
        { 'electronic-circuit', scale(1000, 4000, growth) },
        { 'iron-gear-wheel', scale(1500, 6000, growth) },
        { 'iron-stick', scale(4000, 16000, growth) },
        { 'rocket', scale(200, 800, growth) },
        { 'explosive-rocket', scale(100, 400, growth) },
        { 'slowdown-capsule', scale(100, 400, growth) },
        { 'laser-turret', scale(50, 200, growth) },
        { 'stone-wall', scale(1000, 4000, growth) },
        { 'accumulator', scale(100, 400, growth) },
        { 'uranium-rounds-magazine', scale(100, 400, growth) },
        { 'explosive-uranium-cannon-shell', scale(50, 200, growth) },
        { 'distractor-capsule', scale(30, 120, growth) },
        { 'grenade', scale(100, 400, growth) },
        { 'cluster-grenade', scale(30, 120, growth) },
        { 'small-lamp', scale(300, 1200, growth) },
        { 'rail', scale(1000, 4000, growth) },
        { 'small-electric-pole', scale(1000, 4000, growth) },
        { 'medium-electric-pole', scale(300, 1200, growth) },
        { 'big-electric-pole', scale(150, 600, growth) },
        { 'transport-belt', scale(2000, 8000, growth) },
        { 'fast-transport-belt', scale(500, 2000, growth) },
        { 'repair-pack', scale(500, 2000, growth) },
        { 'splitter', scale(150, 600, growth) },
        { 'fast-splitter', scale(100, 400, growth) },
        { 'inserter', scale(500, 2000, growth) },
        { 'firearm-magazine', scale(1000, 4000, growth) },
        { 'piercing-rounds-magazine', scale(300, 1200, growth) },
        { 'pipe', scale(1500, 6000, growth) },
        { 'pipe-to-ground', scale(200, 800, growth) },
        { 'efficiency-module', scale(50, 200, growth) },
        { 'productivity-module', scale(50, 200, growth) },
        { 'speed-module', scale(50, 200, growth) },
    }

    if Public.is_modded_pt2 then
        table.insert(items, { 'quality-module', scale(50, 200, growth) })
    end

    shuffle(items)
    shuffle(items)
    shuffle(items)
    shuffle(items)

    return { name = items[1][1], count = items[1][2] }
end


local function get_random_spell()
    local growth = 1.02
    local items =
    {
        { 'small-biter', scale(250, 1000, growth) },
        { 'small-spitter', scale(250, 1000, growth) },
        { 'medium-biter', scale(200, 800, growth) },
        { 'medium-spitter', scale(200, 800, growth) },
        { 'shotgun-shell', scale(200, 800, growth) },
        { 'grenade', scale(200, 800, growth) },
        { 'cluster-grenade', scale(100, 400, growth) },
        { 'cannon-shell', scale(150, 600, growth) },
        { 'explosive-cannon-shell', scale(150, 600, growth) },
        { 'uranium-cannon-shell', scale(75, 300, growth) },
        { 'rocket', scale(150, 600, growth) },
        { 'acid-stream-spitter-big', scale(40, 160, growth) },
        { 'explosives', scale(150, 600, growth) },
        { 'distractor-capsule', scale(100, 400, growth) },
        { 'defender-capsule', scale(100, 400, growth) },
        { 'destroyer-capsule', scale(75, 300, growth) },
        { 'warp-gate', scale(50, 200, growth) },
        { 'haste', scale(200, 800, growth) }
    }

    shuffle(items)
    shuffle(items)
    shuffle(items)
    shuffle(items)

    return { name = items[1][1], count = items[1][2] }
end


local function get_random_research_recipe()
    -- scale(10, 20)
    local research_level_list =
    {
        'laser-weapons-damage-7',
        'stronger-explosives-7',
        'mining-productivity-4',
        'worker-robots-speed-6',
        'follower-robot-count-5'
    }

    if Public.get('space_age') then
        research_level_list =
        {
            'laser-weapons-damage-7',
            'stronger-explosives-7',
            'mining-productivity-3',
            'worker-robots-speed-7',
            'follower-robot-count-5'
        }
    end

    shuffle(research_level_list)

    if this.test_mode then
        return { name = research_level_list[1], count = 1, research_count = 0 }
    end

    return { name = research_level_list[1], count = scale(2, 5, 1.03), research_count = 0 }
end

local function get_random_objectives()
    local items =
    {
        {
            name = 'single_item',
            category = 'production',
            token = empty_token,
            discord = 'Produce item'
        },
        {
            name = 'killed_enemies',
            category = 'combat',
            token = killed_enemies_token,
            discord = 'Kill enemies'
        },
        {
            name = 'damage_dealt_type',
            category = 'combat',
            token = damage_dealt_type_token,
            discord = 'Deal damage of a specific type'
        },
        {
            name = 'handcrafted_items',
            category = 'production',
            token = handcrafted_items_token,
            discord = 'Craft items'
        },
        {
            name = 'handcrafted_items_any',
            category = 'production',
            token = handcrafted_items_any_token,
            discord = 'Craft any items'
        },
        {
            name = 'cast_spell',
            category = 'combat',
            token = cast_spell_token,
            discord = 'Cast a spell'
        },
        {
            name = 'launch_item',
            category = 'production',
            token = launch_item_token,
            discord = 'Launch an item'
        },
        {
            name = 'cast_spell_any',
            category = 'combat',
            token = cast_spell_any_token,
            discord = 'Cast any spell'
        },
        {
            name = 'research_level_selection',
            category = 'production',
            token = research_level_selection_token,
            discord = 'Research a specific technology'
        },
        {
            name = 'locomotive_market_coins_spent',
            category = 'team',
            token = locomotive_market_coins_spent_token,
            discord = 'Spend coins at the market'
        },
        {
            name = 'minerals_farmed',
            category = 'team',
            token = minerals_farmed_token,
            discord = 'Mine minerals'
        },
        {
            name = 'rockets_launched',
            category = 'production',
            token = rockets_launched_token,
            discord = 'Launch rockets'
        }
    }

    if prototypes and prototypes.entity and prototypes.entity['mtn-addon-mission-flag-post-medium'] then
        items[#items + 1] = { name = 'ctf', category = 'team', token = ctf_token, discord = 'Capture the flag' }
    end

    for index = 1, #extra_objectives do
        local definition = extra_objectives[index]
        if not definition.available or definition.available() then
            items[#items + 1] = { name = definition.name, category = definition.category, token = definition.token, discord = definition.discord }
        end
    end

    shuffle(items)
    shuffle(items)
    shuffle(items)
    shuffle(items)

    if _DEBUG then
        items[#items + 1] =
        {
            name = 'supplies',
            token = empty_token
        }
        return items
    end

    local avoid = {}
    for _, name in pairs(this.last_selected_names or {}) do
        avoid[name] = true
    end

    local selected =
    {
        {
            name = 'supplies',
            token = empty_token
        }
    }
    local vote_options = {}
    for _, category in ipairs({ 'combat', 'production', 'team', 'team' }) do
        local position
        for index = 1, #items do
            local item = items[index]
            if item.category == category then
                if not avoid[item.name] then
                    position = index
                    break
                end
                if not position then
                    position = index
                end
            end
        end
        if position then
            local objective = table.remove(items, position)
            if category == 'team' then
                vote_options[#vote_options + 1] = objective
            else
                selected[#selected + 1] = objective
            end
        end
    end

    return selected, vote_options
end

local function clear_all_stats()
    this.buffs_collected = {}
    this.permanent_buffs_collected = {}
    this.extra_wagons = 0
    this.quality_buildings = 'normal'
    local rpg_extra = RPG.get('rpg_extra')
    rpg_extra.difficulty = 0
    rpg_extra.grant_xp_level = 0
end

local function migrate_buffs_generic(saved_buffs)
    local static_buffs = Public.get_random_buff(true)
    -- Keep already earned start kits, but do not offer them in future votes.
    local retired_startup_buffs = { fluid_startup = true, steam_power_startup = true, railway_startup = true }

    local static_buffs_by_name = {}
    for _, static_buff in pairs(static_buffs) do
        static_buffs_by_name[static_buff.name] = static_buff
    end

    for index, saved_buff in pairs(saved_buffs) do
        if saved_buffs[index].modifier == 'starting_items_1' then
            saved_buffs[index].modifier = 'starting_items'
        end


        local static_buff = static_buffs_by_name[saved_buff.name]

        if static_buff then
            if not Public.is_modded_pt2 and static_buff.dlc then
                saved_buffs[index] = nil
            else
                local collected_count = saved_buff.count or 0
                saved_buffs[index] = {}

                for key, value in pairs(static_buff) do
                    saved_buffs[index][key] = value
                end

                saved_buffs[index].count = collected_count

                saved_buffs[index].replaces = nil

                if saved_buffs[index].items == 0 then
                    saved_buffs[index] = nil
                end
            end
        elseif not retired_startup_buffs[saved_buff.name] then
            saved_buffs[index] = nil
        end
    end
end

local function migrate_buffs()
    migrate_buffs_generic(this.buffs)
end

local function migrate_permanent_buffs()
    migrate_buffs_generic(this.permanent_buffs)
end

local function update_collected_entry(collected_table, key, name, count, discord, force_flag)
    if not collected_table[key] then
        collected_table[key] =
        {
            name = name,
            count = count,
            discord = discord,
            force = force_flag
        }
    else
        collected_table[key].count = collected_table[key].count + count
    end
end

local function check_limit(limit_types, key, buff, increment)
    increment = increment or 1
    limit_types[key] = (limit_types[key] or 0) + increment
    return buff.limit and limit_types[key] > buff.limit
end

local function get_buff_limit_key(buff)
    if buff.modifier == 'locomotive' or buff.modifier == 'rpg_distance' then
        return buff.modifier
    end
    return buff.name
end

local function apply_force_buff(buff, collected_table, limit_types)
    if check_limit(limit_types, buff.name, buff) then
        return true -- signal to skip
    end

    local force = game.forces.player
    force[buff.name] = force[buff.name] + buff.state
    update_collected_entry(collected_table, buff.name, nil, buff.state, buff.discord, true)
end

local function apply_rpg_distance_buff(buff, collected_table, limit_types)
    if check_limit(limit_types, buff.modifier, buff) then
        return true -- signal to skip
    end

    local force = game.forces.player
    for _, buff_name in pairs(buff.modifiers) do
        if buff_name == 'character_reach_distance_bonus' then
            buff.state = 1
        end
        force[buff_name] = force[buff_name] + buff.state
        update_collected_entry(collected_table, buff_name, 'Extra Reach', buff.state, buff.discord, true)
    end
end

local function apply_locomotive_buff(buff, collected_table, limit_types)
    if check_limit(limit_types, buff.modifier, buff, buff.state) then
        return true -- signal to skip this buff
    end

    this.extra_wagons = (this.extra_wagons or 0) + buff.state

    update_collected_entry(collected_table, 'locomotive', 'Extra Wagons', buff.state, buff.discord)
    return false
end

local quality_rank =
{
    normal = 0,
    common = 1,
    uncommon = 2,
    rare = 3,
    epic = 4,
    legendary = 5
}

local function is_higher_quality(new, old)
    if not old then return true end
    return (quality_rank[new] or 0) > (quality_rank[old] or 0)
end

local quality_ladder = Public.qualities

local function is_quality_mod_active()
    return script.active_mods.quality and true or false
end

local function next_quality(current)
    for i = 1, #quality_ladder - 1 do
        if quality_ladder[i] == current then
            return quality_ladder[i + 1]
        end
    end
end

local function is_starting_item_buff_maxed(buff, starting_items)
    if buff.quality_item then
        local item_data = starting_items[buff.quality_item]
        if not item_data then
            return false
        end
        if is_quality_mod_active() then
            return item_data.quality == 'legendary'
        end
        return true
    end

    if not buff.items then
        return false
    end

    for _, item in pairs(buff.items) do
        if item and starting_items[item.name] then
            local item_data = starting_items[item.name]
            if item_data.item_limit and buff.limit and item_data.item_limit >= buff.limit then
                return true
            end
        end
    end
    return false
end

local function is_starting_item_buff_available(buff, starting_items, techs)
    if buff.requires_tech and not techs[buff.requires_tech] then
        return false
    end
    if buff.requires_item_quality then
        local req = buff.requires_item_quality
        local item_data = starting_items[req.name]
        if not item_data or item_data.quality ~= req.quality then
            return false
        end
    end
    return true
end

local function get_buff_grant_count(buff_name)
    local count = 0

    if this.buffs then
        for _, buff in pairs(this.buffs) do
            if buff and buff.name == buff_name then
                count = count + 1
            end
        end
    end

    if this.permanent_buffs then
        for _, buff in pairs(this.permanent_buffs) do
            if buff and buff.name == buff_name then
                count = count + 1
            end
        end
    end

    return count
end

local function is_quality_tier_buff_obsolete(buff)
    if not buff.quality then
        return false
    end

    local current
    if buff.name:find('quality_buildings') then
        current = this.quality_buildings or 'normal'
    else
        return false
    end

    return (quality_rank[buff.quality] or 0) <= (quality_rank[current] or 0)
end

local function is_buff_unavailable_for_vote(buff, starting_items, techs, limit_types)
    if is_quality_tier_buff_obsolete(buff) then
        return true
    end

    if buff.quality_item then
        if is_starting_item_buff_maxed(buff, starting_items) then
            return true
        end
    else
        for _, item_data in pairs(starting_items) do
            if item_data.buff_type == buff.name
                and item_data.item_limit
                and buff.limit
                and item_data.item_limit >= buff.limit then
                return true
            end
        end
    end

    if not is_starting_item_buff_available(buff, starting_items, techs) then
        return true
    end

    if buff.modifier == 'tech' and buff.techs then
        for _, tech in pairs(buff.techs) do
            if tech and techs[tech.name] then
                return true
            end
        end
    end

    if buff.modifier == 'locomotive' and buff.limit and (this.extra_wagons or 0) >= buff.limit then
        return true
    end

    local limit_key = get_buff_limit_key(buff)
    local limit_count = limit_types[limit_key]
    if limit_count then
        if type(limit_count) == 'boolean' then
            return true
        end
        if buff.limit and limit_count >= buff.limit then
            return true
        end
    end

    return false
end

local function resolve_buff_poll_name(buff)
    if not buff.quality_item then
        return buff.poll_name
    end
    local starting_items = Public.get_func('starting_items')
    local item_data = starting_items[buff.quality_item]
    local quality = (item_data and item_data.quality) or 'normal'
    return '[item=' .. buff.quality_item .. ',quality=' .. quality .. '] ' .. buff.poll_name
end

function Public.localised_buff_name(buff, fallback)
    local name = { '?', { 'mtn_v3_buffs.' .. buff.name }, fallback or buff.poll_name or buff.name }
    if not buff.quality_item then
        return name
    end
    local starting_items = Public.get_func('starting_items')
    local item_data = starting_items[buff.quality_item]
    return { 'mtn_v3_buffs.quality_name', buff.quality_item, item_data and item_data.quality or 'normal', name }
end

local function copy_buff_with_display(buff)
    local copy = {}
    for key, value in pairs(buff) do
        copy[key] = value
    end
    copy.display_name = resolve_buff_poll_name(buff)
    return copy
end

local function update_collected_starting_item(collected_table, item_name, item_data, buff)
    if collected_table['starting_items'][item_name] then
        local entry = collected_table['starting_items'][item_name]
        if item_data.quality then
            entry.quality = item_data.quality
            entry.count = 1
        else
            entry.count = (entry.count or 0) + (item_data.count or 0)
        end
        entry.buff_type = buff.name
    else
        collected_table['starting_items'][item_name] =
        {
            buff_type = buff.name,
            count = item_data.quality and 1 or item_data.count,
            quality = item_data.quality,
            discord = buff.discord
        }
    end
end

local function apply_quality_buff(buff, collected_table, limit_types)
    if check_limit(limit_types, buff.name, buff) then
        return true -- signal to skip
    end

    local function update_if_higher(current, new)
        if is_higher_quality(new, current) then
            return new
        else
            return current
        end
    end

    if buff.name:find('quality_buildings') then
        this.quality_buildings = update_if_higher(this.quality_buildings, buff.quality)
        Server.output_script_data('Setting wild buildings quality to ' .. this.quality_buildings)
    end


    collected_table[buff.name] =
    {
        name = 'Quality trains' .. ' (' .. buff.quality .. ')',
        discord = buff.discord
    }
end


local function apply_fish_buff(buff, collected_table, limit_types)
    limit_types[buff.name] = true
    Public.set('all_the_fish', true)
    update_collected_entry(collected_table, 'fish', 'A thousand fishes', nil, buff.discord)
end

local function apply_tech_buff(buff, collected_table, limit_types)
    if check_limit(limit_types, buff.name, buff) then
        return true -- signal to skip
    end

    local techs = Public.get_func('techs')

    if not collected_table['techs'] then
        collected_table['techs'] = {}
    end

    if type(buff.techs) ~= 'table' then
        return true
    end

    for _, tech in pairs(buff.techs) do
        if tech and not techs[tech.name] then
            techs[tech.name] = { name = buff.name }

            collected_table['techs'][tech.name] =
            {
                name = tech.name,
                buff_type = buff.name,
                discord = buff.discord
            }

            this.delayed_tech = this.delayed_tech or {}
            this.delayed_tech[tech.name] = tech
        end
    end
    return false
end

local function apply_rpg_buff(buff, collected_table, limit_types)
    local rpg_extra = RPG.get('rpg_extra')

    if check_limit(limit_types, buff.name, buff) then
        return true -- signal to skip
    end

    if buff.name == 'xp_bonus' then
        rpg_extra.difficulty = (rpg_extra.difficulty or 0) + buff.state
        update_collected_entry(collected_table, 'xp_bonus', 'XP Bonus', buff.state, buff.discord)
    elseif buff.name == 'xp_level' then
        rpg_extra.grant_xp_level = (rpg_extra.grant_xp_level or 0) + buff.state
        update_collected_entry(collected_table, 'xp_level', 'XP Level Bonus', buff.state, buff.discord)
    end
    return false
end

local function apply_starting_items_buff(buff, collected_table, limit_types)
    if check_limit(limit_types, buff.name, buff) then
        return true -- signal to skip
    end

    local starting_items = Public.get_func('starting_items')

    if not collected_table['starting_items'] then
        collected_table['starting_items'] = {}
    end

    if type(buff.items) ~= 'table' then
        return true -- signal to skip
    end

    if buff.quality_item then
        local primary_name = buff.quality_item
        local primary_item_data = starting_items[primary_name]
        local quality_mode = is_quality_mod_active()

        if quality_mode and primary_item_data and primary_item_data.quality == 'legendary' then
            primary_item_data.limit_reached = true
            return true
        end

        if not quality_mode and primary_item_data then
            primary_item_data.limit_reached = true
            return true
        end

        if primary_item_data then
            if quality_mode then
                local new_quality = next_quality(primary_item_data.quality or 'normal')
                if new_quality then
                    primary_item_data.quality = new_quality
                end
            else
                primary_item_data.count = primary_item_data.count + 1
            end
            primary_item_data.item_limit = (primary_item_data.item_limit or 0) + (buff.add_per_buff or 1)
            primary_item_data.buff_type = buff.name
            update_collected_starting_item(collected_table, primary_name, primary_item_data, buff)
        else
            for _, item in pairs(buff.items) do
                if item then
                    if item.name == primary_name then
                        starting_items[item.name] =
                        {
                            buff_type = buff.name,
                            count = 1,
                            quality = quality_mode and 'normal' or nil,
                            item_limit = buff.add_per_buff or 1
                        }
                        update_collected_starting_item(collected_table, item.name, starting_items[item.name], buff)
                    elseif not starting_items[item.name] then
                        starting_items[item.name] =
                        {
                            buff_type = buff.name,
                            count = item.count,
                            item_limit = buff.add_per_buff
                        }
                        update_collected_starting_item(collected_table, item.name, starting_items[item.name], buff)
                    end
                end
            end
        end
        return false
    end

    for _, item in pairs(buff.items) do
        if item then
            if starting_items[item.name] and buff.limit and
                starting_items[item.name].item_limit and
                starting_items[item.name].item_limit >= buff.limit then
                starting_items[item.name].limit_reached = true
                return true -- skip this buff
            end

            if starting_items[item.name] then
                starting_items[item.name].count = starting_items[item.name].count + item.count
                starting_items[item.name].item_limit = (starting_items[item.name].item_limit or 0) + (buff.add_per_buff or 0)
                starting_items[item.name].buff_type = buff.name
            else
                starting_items[item.name] =
                {
                    buff_type = buff.name,
                    count = item.count,
                    item_limit = buff.add_per_buff
                }
            end

            if collected_table['starting_items'][item.name] then
                collected_table['starting_items'][item.name].count =
                    collected_table['starting_items'][item.name].count + item.count
                collected_table['starting_items'][item.name].buff_type = buff.name
            else
                collected_table['starting_items'][item.name] =
                {
                    buff_type = buff.name,
                    count = item.count,
                    discord = buff.discord
                }
            end
        end
    end
    return false
end

local function apply_buffs_generic(buffs_table, collected_table, is_permanent)
    if not buffs_table or not next(buffs_table) then
        return
    end

    -- Run migration
    if is_permanent then
        migrate_permanent_buffs()
    else
        migrate_buffs()
    end

    local total_buffs = 0
    local limit_types = Public.get_func('limit_types')


    for _, buff in pairs(buffs_table) do
        if buff then
            local skip_buff = false

            if buff.name and buff.quality then
                skip_buff = apply_quality_buff(buff, collected_table, limit_types)
            elseif buff.modifier == 'rpg_distance' then
                skip_buff = apply_rpg_distance_buff(buff, collected_table, limit_types)
            elseif buff.modifier == 'locomotive' then
                skip_buff = apply_locomotive_buff(buff, collected_table, limit_types)
            elseif buff.modifier == 'force' then
                skip_buff = apply_force_buff(buff, collected_table, limit_types)
            elseif buff.modifier == 'fish' then
                skip_buff = apply_fish_buff(buff, collected_table, limit_types)
            elseif buff.modifier == 'tech' then
                skip_buff = apply_tech_buff(buff, collected_table, limit_types)
            elseif buff.modifier == 'rpg' then
                skip_buff = apply_rpg_buff(buff, collected_table, limit_types)
            elseif buff.modifier == 'starting_items' then
                skip_buff = apply_starting_items_buff(buff, collected_table, limit_types)
            end

            if skip_buff then
                goto continue
            end
            total_buffs = total_buffs + 1
        end
        ::continue::
    end

    this.total_buffs = total_buffs
    local log_message = is_permanent and 'Applied all permanent buffs. Total buffs: ' .. total_buffs
        or 'Applied all buffs. Total buffs: ' .. total_buffs
    Server.output_script_data(log_message)
    Server.output_script_data('Total wagons this round: ' .. (this.extra_wagons or 0))
end

apply_buffs = function ()
    this.buffs_collected = this.buffs_collected or {}
    apply_buffs_generic(this.buffs, this.buffs_collected, false)
end

apply_permanent_buffs = function ()
    this.permanent_buffs_collected = this.permanent_buffs_collected or {}
    apply_buffs_generic(this.permanent_buffs, this.permanent_buffs_collected, true)
end

-- Returns one or more buffs that have not hit their limit.
-- If count is nil or 1, behaves like before (single buff).
-- If count > 1, returns up to count unique buffs.
local function grant_non_limit_reached_buff(count)
    local all_buffs = Public.get_random_buff(true)
    local starting_items = Public.get_func('starting_items')
    local techs = Public.get_func('techs')
    local limit_types = Public.get_func('limit_types')

    local valid_buffs = {}

    for _, data in pairs(all_buffs) do
        if (not Public.is_modded_pt2 and data.dlc) then
            goto continue
        end

        if not is_buff_unavailable_for_vote(data, starting_items, techs, limit_types) then
            table.insert(valid_buffs, copy_buff_with_display(data))
        end

        ::continue::
    end

    for _ = 1, 5 do
        shuffle(valid_buffs)
    end

    if #valid_buffs == 0 then
        Server.output_script_data('No valid buffs available for vote - all buffs at limit')
        if not count or count == 1 then
            return nil
        end
        return {}
    end

    if not count or count == 1 then
        return valid_buffs[1]
    end

    local result = {}
    for i = 1, Math.min(count, #valid_buffs) do
        result[i] = valid_buffs[i]
    end
    return result
end



local function grant_non_limit_reached_buff_permanent()
    local all_buffs = Public.get_random_buff(true)
    local starting_items = Public.get_func('starting_items')
    local techs = Public.get_func('techs')

    local keepers = {}
    for _, data in pairs(all_buffs) do
        local should_remove = false

        if not Public.is_modded_pt2 and data.dlc then
            should_remove = true
        end

        if not should_remove and data.limit and get_buff_grant_count(data.name) >= data.limit then
            should_remove = true
        end

        if not should_remove and is_quality_tier_buff_obsolete(data) then
            should_remove = true
        end

        if not should_remove and data.modifier == 'locomotive' and data.limit and (this.extra_wagons or 0) >= data.limit then
            should_remove = true
        end

        if not should_remove and data.modifier == 'tech' and data.techs then
            for _, tech in pairs(data.techs) do
                if tech and techs[tech.name] then
                    should_remove = true
                    break
                end
            end
        end

        if not should_remove and data.modifier == 'starting_items' and data.limit then
            if data.quality_item then
                if is_starting_item_buff_maxed(data, starting_items) then
                    should_remove = true
                end
            else
                for _, item in pairs(data.items or {}) do
                    if item and starting_items[item.name] then
                        local current_limit = starting_items[item.name].item_limit or 0
                        if current_limit >= data.limit then
                            should_remove = true
                            break
                        end
                    end
                end
            end
        end

        if not should_remove and not is_starting_item_buff_available(data, starting_items, techs) then
            should_remove = true
        end

        if not should_remove then
            keepers[#keepers + 1] = data
        end
    end

    if not keepers[1] then
        return Public.get_random_buff(nil, true)
    end

    for _ = 1, 5 do
        shuffle(keepers)
    end

    return copy_buff_with_display(keepers[1])
end

local function get_season_keys()
    if Server.check_server_name(Public.discord_name) then
        return Public.is_modded and season_keys.official_modded or season_keys.official
    end
    return Public.is_modded and season_keys.development_modded or season_keys.development
end

local function season_backend_available()
    if not game.is_multiplayer() then
        return false
    end
    local server_name = Server.get_server_name()
    return server_name and server_name ~= '' and Server.get_current_time()
end

local function legacy_season_loaded()
    return this.settings_applied and this.current_date ~= nil
end

local function can_save_season(keys)
    if not season_backend_available() then
        return false
    end
    local load = this.season_load
    if load then
        return load.status == 'ready' and load.key == keys.current
    end
    return legacy_season_loaded()
end

local function season_snapshot()
    local current_streak = this.current_streak or 0
    local best_streak = this.best_streak or 0
    if current_streak > best_streak then
        best_streak = current_streak
        Server.output_script_data('New best win streak: ' .. best_streak)
    end
    this.best_streak = best_streak
    return
    {
        rounds_survived = this.rounds_survived,
        current_streak = current_streak,
        best_streak = best_streak,
        season = this.season,
        test_mode = this.test_mode,
        buffs = this.buffs,
        permanent_buffs = this.permanent_buffs,
        objectives_time_spent = this.season_objective_times,
        current_date = this.current_date,
        disable_shutdown = this.disable_shutdown,
        restart_scenario = this.restart_scenario
    }
end

local function save_season_snapshot(snapshot, archive)
    local keys = get_season_keys()
    if not can_save_season(keys) then
        return
    end
    local value = deep_copy(snapshot)
    if not archive and this.season_load then
        this.season_load.last_saved = value
    end
    Server.set_data(dataset, archive and keys.previous or keys.current, value)
end

local function apply_season_snapshot(settings, current_time, keep_state)
    local season = tonumber(settings.season) or (keep_state and this.season) or 1
    local same_season = keep_state and season == this.season
    this.current_streak = tonumber(settings.current_streak) or (same_season and this.current_streak) or 0
    this.best_streak = Math.max(this.current_streak, tonumber(settings.best_streak) or (same_season and this.best_streak) or 0)
    this.season = season
    this.rounds_survived = tonumber(settings.rounds_survived) or (same_season and this.rounds_survived) or 0
    this.current_date = tonumber(settings.current_date) or (same_season and this.current_date) or current_time
    this.buffs = type(settings.buffs) == 'table' and settings.buffs or (same_season and this.buffs) or {}
    this.permanent_buffs = type(settings.permanent_buffs) == 'table' and settings.permanent_buffs or (same_season and this.permanent_buffs) or {}
    if not same_season or settings.objectives_time_spent ~= nil then
        this.season_objective_times = settings.objectives_time_spent
    end
    if not same_season or settings.test_mode ~= nil then
        this.test_mode = settings.test_mode == true
    end
    if not same_season or settings.disable_shutdown ~= nil then
        this.disable_shutdown = settings.disable_shutdown
    end
    if not same_season or settings.restart_scenario ~= nil then
        this.restart_scenario = settings.restart_scenario
    end
end

local function apply_startup_settings()
    if not this.current_date or not can_save_season(get_season_keys()) then
        return
    end

    local current_time = Server.get_current_time()
    local current_date = Server.get_current_date(false, true, current_time)
    local stored_date = Server.get_current_date(false, true, this.current_date)
    if not current_date or not stored_date then
        return
    end

    local current_day = Math.round(Utils.convert_date(current_date.year, current_date.month, current_date.day))
    local stored_day = Math.round(Utils.convert_date(stored_date.year, stored_date.month, stored_date.day))
    local elapsed_days = current_day - stored_day
    this.time_to_reset = this.reset_after - elapsed_days
    if elapsed_days < this.reset_after then
        return
    end

    local perm_buff = grant_non_limit_reached_buff_permanent()
    this.permanent_buffs[#this.permanent_buffs + 1] = perm_buff
    Public.save_settings_before_reset()
    Public.set_season_scores()
    game.server_save('Season_' .. this.season .. '_Mtn_v3_' .. tostring(current_time))
    notify_season_over_to_discord(perm_buff)

    this.test_mode = false
    this.buffs = {}
    this.buffs_collected = {}
    this.permanent_buffs_collected = {}
    this.rounds_survived = 0
    this.current_streak = 0
    this.best_streak = 0
    this.season_objective_times = nil
    this.season = this.season + 1
    this.current_date = current_time
    this.time_to_reset = this.reset_after
    save_season_snapshot(season_snapshot())

    game.print({ 'stateful.reset' })
    Server.to_discord_embed({ 'stateful.reset_discord' }, true)

    if not this.disable_shutdown then
        game.print({ 'entity.notify_shutdown' }, { color = { r = 0.22, g = 0.88, b = 0.22 } })
        Server.to_discord_bold({ 'entity.shutdown_game' }, true)
        Task.set_timeout_in_ticks(10, shutdown_scenario_token)
    end

    if this.restart_scenario then
        game.print({ 'entity.notify_restart' }, { color = { r = 0.22, g = 0.88, b = 0.22 } })
        Server.to_discord_bold({ 'entity.notify_restart' }, true)
        Task.set_timeout_in_ticks(10, start_scenario_token)
    end
end

local function use_local_season(load, reason)
    load.status = 'local'
    Server.output_script_data('Mtn season settings ' .. reason .. '. Using the save file for this scenario run.')
end

-- Keep the callback in its original token registration slot for older saves.
local apply_settings_token =
    Task.register(function (data)
        local load = this.season_load
        if not load or load.status ~= 'reading' or not data or data.data_set ~= dataset or data.key ~= load.key then
            return
        end
        if data.cancelled or game.tick >= load.deadline then
            use_local_season(load, 'timed out')
            return
        end
        if Public.is_task_done() then
            use_local_season(load, 'arrived after the round started')
            return
        end
        if not season_backend_available() or get_season_keys().current ~= load.key then
            use_local_season(load, 'could not be matched to the active server')
            return
        end

        local settings = data.value
        if type(settings) ~= 'table' and (settings ~= nil or load.refreshing) then
            use_local_season(load, 'were unavailable or invalid')
            return
        end

        apply_season_snapshot(settings or {}, Server.get_current_time(), load.refreshing)
        load.status = 'ready'
        load.refreshing = nil
        load.last_saved = nil
        this.settings_applied = true
        if not settings then
            save_season_snapshot(season_snapshot())
        end
        apply_startup_settings()
        local current_season = Public.get('current_season')
        if current_season and current_season.valid then
            ---@diagnostic disable-next-line: param-type-mismatch
            current_season.text = { 'mtn_v3_map.season', this.season }
        end
    end
    )

-- Activates delayed techs
function Public.activate_delayed_techs(force)
    local techs = this.delayed_tech
    if not techs then
        return
    end
    if not next(techs) then
        return
    end
    for tech_name, tech_data in pairs(techs) do
        if tech_data then
            force.technologies[tech_name].researched = true
            this.delayed_tech[tech_name] = nil
        end
    end
end

function Public.save_settings(buff)
    local granted_buff = buff or grant_non_limit_reached_buff()
    this.buffs[#this.buffs + 1] = granted_buff

    this.season_objective_times = this.objectives_time_spent
    save_season_snapshot(season_snapshot())
    return granted_buff
end

function Public.reset_win_streak()
    if (this.current_streak or 0) == 0 then
        return
    end
    this.current_streak = 0
    save_season_snapshot(season_snapshot())
end

function Public.record_round_loss()
    this.round_lost = true
end

function Public.scale_objective(setting, limit, factor)
    return scale(setting, limit, factor)
end

function Public.register_objective(definition)
    extra_objectives[#extra_objectives + 1] = definition
    extra_objectives_by_name[definition.name] = definition
end

function Public.get_objective_definition(name)
    return extra_objectives_by_name[name]
end

function Public.close_objective_vote(index)
    local vote = this.objective_vote
    if not vote then
        return
    end

    local winner = vote.options[index]
    this.objective_vote = nil
    for option_index, option in pairs(vote.options) do
        if option_index ~= index then
            this.objectives[option.name] = nil
            this.objective_base[option.name] = nil
            this.objective_losses[option.name] = nil
        end
    end
    this.selected_objectives[#this.selected_objectives + 1] = winner
    this.last_selected_names[#this.last_selected_names + 1] = winner.name
    return winner
end

function Public.save_settings_before_reset()
    save_season_snapshot(season_snapshot(), true)
end

function Public.record_flag_delivery(run_id, mission_id, generation)
    if not this.flag_deliveries then
        this.flag_deliveries = this.bonus_objectives and this.bonus_objectives.ctf or { actual = 0, deliveries = {} }
    end
    local ledger = this.flag_deliveries
    local identity = tostring(run_id) .. ':' .. tostring(mission_id) .. ':' .. tostring(generation)
    if ledger.deliveries[identity] then return false end
    ledger.deliveries[identity] = true
    ledger.actual = ledger.actual + 1
    if this.objectives and this.objectives.ctf then
        this.objectives.ctf.actual = ledger.actual
    end
    return true
end

function Public.reset_stateful(refresh_gui, clear_buffs)
    this.test_mode = false

    this.final_battle = false
    this.extra_wagons = 0
    this.quality_buildings = 'normal'
    if clear_buffs then
        this.buffs_collected = {}
        this.permanent_buffs_collected = {}
    end
    this.enemies_boosted = false
    this.tasks_required_to_win = 5
    this.zone1_steps =
    {
        mined = false,
        pickaxe = false,
        chest = false,
        wave = false
    }
    this.zone1_all_done = false
    this.zone1_mined = 0
    this.wave_200_told = false
    this.objective_steps = {}
    this.last_zone_chapter = 1

    if not this.previous_objectives_time_spent then
        this.previous_objectives_time_spent = {}
    end

    if this.test_mode then
        this.objectives =
        {
            randomized_zone = 2,
            supplies = get_random_items(),
            single_item = get_random_item(),
            killed_enemies = 10,
            damage_dealt_type =
            {
                expected = 1000,
                damage_type = damage_types[Math.random(1, #damage_types)]
            },
            handcrafted_items =
            {
                actual = 0,
                expected = 10,
                name = 'rail'
            },
            handcrafted_items_any =
            {
                actual = 0,
                expected = 10,
                name = 'Any'
            },
            cast_spell =
            {
                actual = 0,
                expected = 10,
                name = 'pipe'
            },
            cast_spell_any =
            {
                actual = 0,
                expected = 10,
                name = 'Any'
            },
            launch_item =
            {
                actual = 0,
                expected = 10,
                name = 'raw-fish'
            },
            research_level_selection = get_random_research_recipe(),
            locomotive_market_coins_spent = 0,
            locomotive_market_coins_spent_required = 1,
            trees_farmed = 10,
            minerals_farmed = 10,
            rockets_launched = 1
        }
    else
        if this.objectives_version ~= objectives_version then
            this.objectives = nil
            this.selected_objectives = nil
            this.objective_vote = nil
            this.objective_base = nil
            this.objective_losses = nil
            this.objectives_version = objectives_version
        end

        if not this.objectives then
            this.objectives = {}
        end

        this.objective_losses = this.objective_losses or {}
        this.objective_base = this.objective_base or {}
        local completed = this.objectives_completed or {}
        local undecided = {}
        if this.objective_vote then
            for _, option in pairs(this.objective_vote.options) do
                undecided[option.name] = true
            end
        end

        for name in pairs(this.objectives) do
            if completed[name] or not this.objective_base[name] then
                this.objectives[name] = nil
                this.objective_base[name] = nil
                this.objective_losses[name] = nil
            elseif this.round_lost and not undecided[name] then
                this.objective_losses[name] = Math.min(max_relaxed_losses, (this.objective_losses[name] or 0) + 1)
            end
        end
        this.round_lost = nil

        if not this.selected_objectives then
            local vote_options
            this.selected_objectives, vote_options = get_random_objectives()
            this.objective_vote = vote_options and { options = vote_options } or nil
            this.last_selected_names = {}
            for index = 1, #this.selected_objectives do
                this.last_selected_names[index] = this.selected_objectives[index].name
            end
        end

        if this.objective_vote then
            this.objective_vote.votes = {}
            this.objective_vote.opens_tick = nil
            this.objective_vote.closes_tick = nil
        end
        this.objective_relief_told = false

        if not this.objectives.randomized_zone or (this.objectives_completed ~= nil and this.objectives_completed.randomized_zone) then
            this.objectives.randomized_zone = scale(4, 15, 1.013)
        end
        if not this.objectives.supplies or (this.objectives_completed ~= nil and this.objectives_completed.supplies) then
            this.objectives.supplies = get_random_items()
        end
        if not this.objectives.single_item or (this.objectives_completed ~= nil and this.objectives_completed.single_item) then
            this.objectives.single_item = get_random_item()
        end
        if not this.objectives.killed_enemies or (this.objectives_completed ~= nil and this.objectives_completed.killed_enemies) then
            this.objectives.killed_enemies = scale(25000, 100000, 1.02)
        end
        if not this.objectives.damage_dealt_type or (this.objectives_completed ~= nil and this.objectives_completed.damage_dealt_type) then
            local damage_type = damage_types[Math.random(1, #damage_types)]
            local scale_value = scale(10000000, 400000000, 1.03)
            if damage_type == 'explosion' then
                scale_value = scale(10000000, 50000000, 1.03)
            end

            this.objectives.damage_dealt_type =
            {
                expected = scale_value,
                damage_type = damage_type
            }
        end
        if not this.objectives.handcrafted_items or (this.objectives_completed ~= nil and this.objectives_completed.handcrafted_items) then
            local item = get_random_handcrafted_item()
            this.objectives.handcrafted_items =
            {
                actual = 0,
                expected = item.count,
                name = item.name,
                quality = item.quality
            }
        end
        if not this.objectives.handcrafted_items_any or (this.objectives_completed ~= nil and this.objectives_completed.handcrafted_items_any) then
            this.objectives.handcrafted_items_any =
            {
                actual = 0,
                expected = scale(50000, 200000, 1.02),
                name = 'Any',
                quality = 'normal'
            }
        end
        if not this.objectives.cast_spell or (this.objectives_completed ~= nil and this.objectives_completed.cast_spell) then
            local item = get_random_spell()
            this.objectives.cast_spell =
            {
                actual = 0,
                expected = item.count,
                name = item.name,
            }
        end
        if not this.objectives.cast_spell_any or (this.objectives_completed ~= nil and this.objectives_completed.cast_spell_any) then
            this.objectives.cast_spell_any =
            {
                actual = 0,
                expected = scale(250, 1000, 1.02),
                name = 'Any'
            }
        end
        if not this.objectives.launch_item or (this.objectives_completed ~= nil and this.objectives_completed.launch_item) then
            this.objectives.launch_item =
            {
                actual = 0,
                expected = scale(5, 20, 1.02),
                name = 'raw-fish'
            }
        end
        if not this.objectives.research_level_selection or (this.objectives_completed ~= nil and this.objectives_completed.research_level_selection) then
            this.objectives.research_level_selection = get_random_research_recipe()
        end
        if not this.objectives.locomotive_market_coins_spent or (this.objectives_completed ~= nil and this.objectives_completed.locomotive_market_coins_spent) then
            this.objectives.locomotive_market_coins_spent =
            {
                spent = 0,
                required = scale(50000, 200000, 1.02)
            }
        end
        if not this.objectives.minerals_farmed or (this.objectives_completed ~= nil and this.objectives_completed.minerals_farmed) then
            this.objectives.minerals_farmed = scale(25000, 100000, 1.02)
        end
        if not this.objectives.rockets_launched or (this.objectives_completed ~= nil and this.objectives_completed.rockets_launched) then
            this.objectives.rockets_launched = scale(10, 40, 1.02)
        end
        if not this.objectives.ctf then
            this.objectives.ctf =
            {
                actual = 0,
                expected = Math.min(10, 3 + Math.max(0, Math.floor(tonumber(this.rounds_survived) or 0)))
            }
        end
        for index = 1, #extra_objectives do
            local definition = extra_objectives[index]
            if not this.objectives[definition.name] then
                this.objectives[definition.name] = definition.create()
            end
        end

        for name, objective in pairs(this.objectives) do
            if not this.objective_base[name] then
                this.objective_base[name] = deep_copy(objective)
            end
            local relaxed = this.objective_base[name]
            if type(relaxed) == 'table' then
                relaxed = deep_copy(relaxed)
            end

            local losses = this.objective_losses[name] or 0
            local percent = 100 - Math.min(losses, max_relaxed_losses) * 10
            if percent < 100 then
                if type(relaxed) == 'number' then
                    relaxed = Math.max(1, Math.ceil(relaxed * percent / 100))
                else
                    local remaining = { relaxed }
                    while #remaining > 0 do
                        local fields = table.remove(remaining)
                        for key, value in pairs(fields) do
                            if type(value) == 'table' then
                                remaining[#remaining + 1] = value
                            elseif type(value) == 'number' and relaxed_fields[key] then
                                fields[key] = Math.max(1, Math.ceil(value * percent / 100))
                            end
                        end
                    end
                end
            end
            this.objectives[name] = relaxed
        end
    end

    local supplies = this.objectives.supplies
    for _, supply in pairs(supplies) do
        if supply and supply.total then
            supply.count = supply.total
        end
    end

    if supplies.single_item and supplies.single_item.total then
        supplies.single_item.count = supplies.single_item.total
    end

    WD.set_es_unit_limit(scale_lin(100, 1000, 5.819))

    this.objectives.handcrafted_items.actual = 0
    this.objectives.handcrafted_items_any.actual = 0
    this.objectives.cast_spell.actual = 0
    this.objectives.cast_spell_any.actual = 0
    this.objectives.launch_item.actual = 0
    this.objectives.research_level_selection.research_count = 0
    this.objectives.locomotive_market_coins_spent.spent = 0

    this.objectives_completed = {}
    if this.objectives_time_spent and next(this.objectives_time_spent) then
        this.previous_objectives_time_spent[#this.previous_objectives_time_spent + 1] = this.objectives_time_spent
    end

    this.objectives_time_spent = {}
    this.objectives_completed_count = 0
    this.bonus_objectives = nil
    this.flag_deliveries = { actual = 0, deliveries = {} }
    this.collection =
    {
        clear_rocks = nil,
        survive_for = nil,
        survive_for_timer = nil,
        final_arena_disabled = false
    }
    this.stateful_locomotive_migrated = false
    this.moved_all_players = false
    this.force_chunk = true

    local Diff = Difficulty.get()
    Diff.index = scale(1, 3, 1.009)

    if Diff.index == 3 then
        local message = ({ 'stateful.difficulty_step' })
        local delay = 25
        Alert.set_timeout_in_ticks_alert(delay, { text = message, category = 'global' })
    end

    Public.set('coin_amount', Diff.index)

    local t =
    {
        ['randomized_zone'] = this.objectives.randomized_zone
    }
    for index = 1, #this.selected_objectives do
        local objective = this.selected_objectives[index]
        if not t[objective.name] then
            t[objective.name] = this.objectives[objective.name]
        end
    end
    if this.objective_vote then
        for _, option in pairs(this.objective_vote.options) do
            t[option.name] = this.objectives[option.name]
        end
    end

    for name in pairs(this.objective_base or {}) do
        if not t[name] then
            this.objective_base[name] = nil
            this.objective_losses[name] = nil
        end
    end

    this.objectives = t
    clear_all_stats()

    apply_permanent_buffs()
    apply_buffs()
    if refresh_gui then
        Public.refresh_frames()
    end
end

function Public.move_all_players()
    local active_surface_index = Public.get('active_surface_index')
    local surface = game.surfaces[active_surface_index]
    if not (surface and surface.valid) then
        return
    end

    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    -- ICWF.disable_auto_minimap()

    local message = ({ 'stateful.final_boss_message_start' })
    Alert.alert_all_players(50, message, nil, nil, 1, 'global')
    Core.iter_connected_players(
    ---@param player LuaPlayer
        function (player)
            local pos = surface.find_non_colliding_position('character', locomotive.position, 32, 1)

            Public.stateful_gui.boss_frame(player, true)

            if pos then
                Public.teleport_player(player, pos, surface)
            else
                Public.teleport_player(player, locomotive.position, surface)
                Public.unstuck_player(player.index)
            end
        end
    )
end

function Public.create_minerals_lookup_table()
    local entities = prototypes.entity
    for name, entity in pairs(entities) do
        if entity.type == 'tree' or entity.type == 'simple-entity' or entity.type == 'simple-entity-with-owner' then
            minerals_lookup_table[entity.name] = name
        end
    end
end

function Public.create_enemies_lookup_table()
    local entities = prototypes.entity
    for name, entity in pairs(entities) do
        if entity.type == 'unit' then
            enemies_lookup_table[entity.name] = name
        end
    end
end

function Public.allocate()
    local moved_all_players = Public.get_stateful('moved_all_players')
    if not moved_all_players then
        Task.set_timeout_in_ticks(10, move_all_players_token, {})

        Beam.new_valid_targets({ 'wall', 'ammo-turret', 'electric-turret', 'fluid-turret', 'artillery-turret', 'furnace', 'gate' })

        Public.set_stateful('moved_all_players', true)

        ICWT.set('speed', 0.3)
        ICWT.set('final_battle', true)

        local collection = Public.get_stateful('collection')
        if not collection then
            return
        end

        Server.to_discord_embed('Final boss wave is occuring soon!')

        WD.set('final_battle', true)

        if Gui.get_mod_gui_top_frame() then
            Core.iter_players(
                function (player)
                    local g = Gui.get_button_flow(player)['wave_defense']
                    if g and g.valid then
                        g.destroy()
                    end
                end
            )
        else
            Core.iter_connected_players(
                function (player)
                    local wd = player.gui.top['wave_defense']
                    if wd and wd.valid then
                        wd.destroy()
                    end
                end
            )
        end
    end
end

function Public.increase_enemy_damage_and_health()
    if this.enemies_boosted then
        return
    end
    this.enemies_boosted = true


    if this.rounds_survived > 1 then
        for _ = 1, this.rounds_survived do
            Event.raise(ServerCommands.events.on_biters_evolved, { force = game.forces.enemy, health_increase = true })
            Event.raise(ServerCommands.events.on_biters_evolved, { force = game.forces.aggressors })
            Event.raise(ServerCommands.events.on_biters_evolved, { force = game.forces.aggressors_frenzy })
        end
    end
end

function Public.get_stateful(key)
    if key then
        return this[key]
    else
        return this
    end
end

function Public.set_stateful(key, value)
    if key and (value or value == false) then
        this[key] = value
        return this[key]
    elseif key then
        return this[key]
    else
        return this
    end
end

function Public.remove_stateful(key, sub_key)
    if key and sub_key then
        if this[key] and this[key][sub_key] then
            this[key][sub_key] = nil
        end
    elseif key then
        if this[key] then
            this[key] = nil
        end
    end
end

function Public.enable(state)
    this.enabled = state or false
end

local function get_season_load(key)
    local load = this.season_load
    if load and (not key or not load.key or key == load.key) then
        return load
    end
    if not load and key and legacy_season_loaded() then
        load = { status = 'ready', key = key }
    else
        load = { status = 'waiting', key = key or nil, deadline = game.tick + season_load_timeout }
    end
    this.season_load = load
    return load
end

local function advance_season_load(refresh)
    local key = season_backend_available() and get_season_keys().current
    local load = get_season_load(key)
    if refresh and key and load.status == 'ready' and load.refresh_requested then
        load.status = 'waiting'
        load.refreshing = true
        load.refresh_requested = nil
        load.deadline = game.tick + season_load_timeout
    end

    if load.status == 'waiting' or load.status == 'reading' then
        local time_left = load.deadline - game.tick
        if time_left <= 0 then
            local reading = load.status == 'reading'
            use_local_season(load, 'timed out')
            if reading then
                Server.cancel_try_get_data(dataset, load.key, apply_settings_token)
            end
        elseif load.status == 'waiting' and key then
            load.status = 'reading'
            load.key = key
            Server.try_get_data_timeout(dataset, key, apply_settings_token, time_left)
        end
    end
    return load.status == 'ready' or load.status == 'local'
end

function Public.season_settings_ready()
    if not game.is_multiplayer() then
        return true
    end
    return advance_season_load(true)
end

function Public.stateful_on_server_started()
    if game.is_multiplayer() and not Public.is_task_done() then
        advance_season_load(false)
    end
end

Event.add(ServerCommands.events.on_server_started, Public.stateful_on_server_started)

Server.on_data_set_changed(dataset, function (data)
    if type(data.value) ~= 'table' or not season_backend_available() or data.key ~= get_season_keys().current then
        return
    end

    local load = get_season_load(data.key)
    if load.status ~= 'ready' or (load.last_saved and table.equals(load.last_saved, data.value)) then
        return
    end
    -- Read the latest snapshot when the next round is initialized.
    load.refresh_requested = true
end)

Public.buff_to_string = buff_to_string
Public.get_item_produced_count = get_item_produced_count
Public.get_entity_mined_count = get_entity_mined_count
Public.get_killed_enemies_count = get_killed_enemies_count
Public.apply_startup_settings = apply_startup_settings
Public.scale = scale
Public.on_pre_player_died = on_pre_player_died
Public.on_market_item_purchased = on_market_item_purchased
Public.grant_non_limit_reached_buff = grant_non_limit_reached_buff
Public.resolve_buff_poll_name = resolve_buff_poll_name
Public.apply_buffs = apply_buffs
Public.apply_permanent_buffs = apply_permanent_buffs

if _DEBUG then
    local settings = require 'maps.mountain_fortress_v3.stateful._stateful_debug'
    Event.on_init(
        function ()
            storage.tokens.utils_server.admins['Gerkiz'] = true
            storage.tokens.utils_server.server_time.secs = 1187954
            apply_season_snapshot(settings.value, Server.get_current_time(), false)
        end
    )
end


return Public
