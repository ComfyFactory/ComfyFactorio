local Public = require 'maps.mountain_fortress_v3.stateful.table'
local Event = require 'utils.event'
local WD = require 'modules.wave_defense.table'
local Beam = require 'modules.render_beam'
local Math = require 'utils.math.math'
local Server = require 'utils.server'
local BiterHealthBooster = require 'modules.biter_health_booster_v2'

Public.stateful_buffs = require 'maps.mountain_fortress_v3.stateful.buffs'
Public.stateful_gui = require 'maps.mountain_fortress_v3.stateful.gui'
Public.stateful_blueprints = require 'maps.mountain_fortress_v3.stateful.blueprints'
require 'maps.mountain_fortress_v3.stateful.final_battle'

local damage_log_wave_interval = 25

local function on_wave_created(event)
    if not event or not event.wave_number or event.wave_number % damage_log_wave_interval ~= 0 then
        return
    end

    local damage_dealt = BiterHealthBooster.get('damage_dealt')
    if not damage_dealt then
        return
    end

    local objective = Public.get_stateful('objectives').damage_dealt_type
    local totals = {}
    for name, amount in pairs(damage_dealt) do
        totals[name] = Math.floor(amount)
    end

    Server.output_script_data('Damage dealt: ' .. helpers.table_to_json(
        {
            round = Public.get_stateful('rounds_survived'),
            wave = event.wave_number,
            tick = game.tick,
            players = #game.connected_players,
            kills = Public.get_objective_kill_count(),
            objective_type = objective and objective.damage_type,
            objective_target = objective and objective.expected,
            totals = totals
        }
    ))
end

local final_battle_enemy_forces = { 'enemy', 'aggressors', 'aggressors_frenzy' }
local final_battle_enemy_types = { 'unit', 'turret', 'unit-spawner', 'spider-unit', 'segmented-unit' }
local final_battle_cleanup_batch_size = 128

local function start_final_battle_cleanup()
    local this = Public.get()
    local surface_index = this.active_surface_index
    if not surface_index or this.cleared_biters or this.final_battle_cleanup then
        return
    end

    WD.disable_spawning_biters(true)
    local surface = game.get_surface(surface_index)
    if not surface or not surface.valid then
        this.cleared_biters = true
        return
    end

    local forces = {}
    for _, name in ipairs(final_battle_enemy_forces) do
        local force = game.forces[name]
        if force then
            forces[#forces + 1] = force
        end
    end

    this.final_battle_cleanup =
    {
        surface_index = surface_index,
        entities = surface.find_entities_filtered({ force = forces, type = final_battle_enemy_types })
    }
end

local function continue_final_battle_cleanup()
    local this = Public.get()
    local cleanup = this.final_battle_cleanup
    if not cleanup then
        return
    end

    if cleanup.surface_index ~= this.active_surface_index or not this.game_lost or not Public.get_stateful('final_battle') then
        this.final_battle_cleanup = nil
        return
    end

    local entities = cleanup.entities
    local last = Math.max(1, #entities - final_battle_cleanup_batch_size + 1)
    for i = #entities, last, -1 do
        local entity = entities[i]
        if entity.valid then
            local unit = entity.type == 'segmented-unit' and entity.segmented_unit
            if unit and unit.valid then
                unit.destroy()
            else
                entity.destroy()
            end
        end
        entities[i] = nil
    end

    if #entities == 0 then
        this.final_battle_cleanup = nil
        this.cleared_biters = true
    end
end

Event.add(
    defines.events.on_research_finished,
    function (event)
        local research = event.research
        if not research then
            return
        end

        local name = research.name
        local objectives = Public.get_stateful('objectives')
        if not objectives then
            return
        end
        if not objectives.research_level_selection then
            return
        end

        if name == objectives.research_level_selection.name then
            objectives.research_level_selection.research_count = objectives.research_level_selection.research_count + 1
        end
    end
)

Event.on_nth_tick(
    350,
    function ()
        local final_battle = Public.get_stateful('final_battle')
        local game_lost = Public.get('game_lost')
        if final_battle and game_lost then
            start_final_battle_cleanup()
        end
    end
)

Event.add(
    defines.events.on_player_crafted_item,
    function (event)
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end

        local item = event.item_stack
        if not item or not item.valid_for_read then
            return
        end

        local objectives = Public.get_stateful('objectives')

        local handcrafted_items_any = objectives.handcrafted_items_any
        if handcrafted_items_any then
            handcrafted_items_any.actual = handcrafted_items_any.actual + item.count
        end

        local handcrafted_items = objectives.handcrafted_items
        if handcrafted_items then
            if item.name ~= handcrafted_items.name then
                return
            end

            if handcrafted_items.quality and handcrafted_items.quality ~= item.quality.name then
                return
            end

            handcrafted_items.actual = handcrafted_items.actual + item.count
        end
    end
)

Event.add(
    defines.events.on_rocket_launch_ordered,
    function (event)
        local rocket_inventory = event.rocket.cargo_pod.get_inventory(defines.inventory.cargo_unit)
        local slot = rocket_inventory[1]
        if slot and slot.valid and slot.valid_for_read then
            local objectives = Public.get_stateful('objectives')
            local launch_item = objectives.launch_item
            if launch_item then
                if slot.name ~= launch_item.name then
                    return
                end

                launch_item.actual = launch_item.actual + 1
            end
        end
    end
)

Event.add(
    ServerCommands.events.on_spell_cast_success,
    function (event)
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end

        local spell_name = event.spell_name
        local amount = event.amount

        if not player.character or not player.character.valid then
            return
        end

        local objectives = Public.get_stateful('objectives')

        local cast_spell_any = objectives.cast_spell_any
        if cast_spell_any then
            cast_spell_any.actual = cast_spell_any.actual + amount
        end

        local cast_spell = objectives.cast_spell
        if cast_spell then
            if spell_name ~= cast_spell.name then
                return
            end

            cast_spell.actual = cast_spell.actual + amount
        end
    end
)

Event.on_nth_tick(
    7200,
    function ()
        local final_battle = Public.get_stateful('final_battle')
        if not final_battle then
            return
        end

        local game_lost = Public.get('game_lost')
        if game_lost then
            return
        end

        local collection = Public.get_stateful('collection')
        if not collection then
            return
        end

        if collection.final_arena_disabled then
            return
        end

        local active_surface_index = Public.get('active_surface_index')
        local surface = game.get_surface(active_surface_index)
        if not surface or not surface.valid then
            return
        end

        if collection.gather_time and collection.gather_time <= 0 and not collection.game_won then
            Beam.new_beam(surface, game.tick + 350)
        end
    end
)

Event.add(defines.events.on_pre_player_died, Public.on_pre_player_died)
Event.add(Public.events.on_market_item_purchased, Public.on_market_item_purchased)
Event.add(ServerCommands.events.on_wave_created, on_wave_created)
Event.on_nth_tick(5, continue_final_battle_cleanup)

return Public
