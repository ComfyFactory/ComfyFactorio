-- by gerkiz for Comfy
local Public = require 'modules.wave_defense.table'
local Event = require 'utils.event'
local Collapse = require 'modules.collapse'
local Math = require 'utils.math.math'

local sides = { -1, 0, 1 }
local side_offset_min = 90
local side_offset_max = 150
local middle_jitter = 30
local edge_margin = 48
local min_side_offset = 50
local min_depth = 90
local max_depth = 220
local depth_step = 40
local depth_attempts = 3
local collapse_margin = 16
local min_distance_behind = 40
local min_arc_length = 60
local arc_progress = 0.55
local arc_inward = 0.15
local split_from_wave = 100
local split_chance = 4
local nest_chance = 4
local failed_ttl = 60 * 60 * 5

local path_flags =
{
    allow_destroy_friendly_entities = true,
    allow_paths_through_own_entities = true,
    cache = true,
    prefer_straight_paths = false,
    low_priority = true,
    no_break = false
}

function Public.update_wave_lane()
    local wave_lane_width = Public.get('wave_lane_width')
    if not wave_lane_width then
        return
    end

    local surface_index = Public.get('surface_index')
    local surface = game.surfaces[surface_index]
    if not surface or not surface.valid then
        return
    end

    local target = Public.get('target')
    if not target or not target.valid or target.surface.index ~= surface.index then
        return
    end

    local lanes = Public.get('wave_lanes')
    if not lanes then
        lanes = { failed = {} }
        Public.set('wave_lanes', lanes)
    end

    local boss_wave = Public.get('boss_wave')
    local change_side = false
    if not lanes.side or Public.hides_wave_plan() then
        change_side = true
    elseif Public.get_wave_phase() then
        local was_resting = lanes.resting
        lanes.resting = Public.is_wave_resting()
        change_side = lanes.resting and not was_resting
    elseif not boss_wave then
        lanes.waves_left = (lanes.waves_left or Math.random(2, 4)) - 1
        if lanes.waves_left <= 0 then
            lanes.waves_left = nil
            change_side = true
        end
    end

    local order = {}
    for _, side in ipairs(sides) do
        if side ~= lanes.side then
            order[#order + 1] = side
        end
    end
    for i = #order, 2, -1 do
        local j = Math.random(1, i)
        order[i], order[j] = order[j], order[i]
    end
    if lanes.side then
        table.insert(order, change_side and #order + 1 or 1, lanes.side)
    end

    local collapse_position = Collapse.get_position()
    if not collapse_position then
        order = {}
        collapse_position = target.position
    end

    local spawn_along_x = Public.get('spawn_along_x')
    local along, across = 'y', 'x'
    if spawn_along_x then
        along, across = 'x', 'y'
    end
    local target_position = target.position
    local collapse_distance = collapse_position[along] - target_position[along]
    local behind = collapse_distance < 0 and -1 or 1
    collapse_distance = Math.abs(collapse_distance)
    local spawn_position = Public.get('spawn_position')
    local edge = wave_lane_width / 2 - edge_margin
    local depth = Math.clamp((spawn_position[along] - target_position[along]) * behind, min_depth, max_depth)

    local candidates = {}
    for _, side in ipairs(order) do
        local offset
        if side == 0 then
            offset = Math.random(-middle_jitter, middle_jitter)
        else
            offset = side * Math.random(side_offset_min, side_offset_max)
        end
        local lateral = Math.clamp(target_position[across] + offset, -edge, edge)
        if side == 0 or (lateral - target_position[across]) * side >= min_side_offset then
            for i = 0, depth_attempts - 1 do
                local distance = Math.min(depth + i * depth_step, collapse_distance - collapse_margin)
                local probe = { [along] = target_position[along] + distance * behind, [across] = lateral }
                if surface.is_chunk_generated({ Math.floor(probe.x / 32), Math.floor(probe.y / 32) }) then
                    local position = surface.find_non_colliding_position('stone-furnace', probe, 32, 1)
                    if position and (position[along] - target_position[along]) * behind >= min_distance_behind and not Public.check_if_near_target(position) then
                        local position_offset = position[across] - target_position[across]
                        local position_side = 0
                        if Math.abs(position_offset) >= min_side_offset then
                            position_side = position_offset < 0 and -1 or 1
                        end
                        if position_side == side then
                            local direction
                            if along == 'x' then
                                direction = behind > 0 and 'east' or 'west'
                                if side < 0 then
                                    direction = 'north' .. direction
                                elseif side > 0 then
                                    direction = 'south' .. direction
                                end
                            else
                                direction = behind > 0 and 'south' or 'north'
                                if side < 0 then
                                    direction = direction .. 'west'
                                elseif side > 0 then
                                    direction = direction .. 'east'
                                end
                            end
                            candidates[#candidates + 1] = { side = side, position = position, direction = direction }
                            break
                        end
                    end
                end
            end
        end
    end

    if not candidates[1] then
        lanes.side = nil
        lanes.position = nil
        lanes.candidates = nil
        lanes.path_id = nil
        Public.set('wave_direction', 'nil')
        return
    end

    lanes.candidates = candidates
    lanes.index = 1
    local prototype = prototypes.entity['small-biter']
    lanes.path_id =
        surface.request_path(
            {
                bounding_box = prototype.collision_box,
                collision_mask = prototype.collision_mask,
                start = candidates[1].position,
                goal = target.position,
                force = 'enemy',
                radius = 16,
                pathfind_flags = path_flags,
                path_resolution_modifier = -2
            }
        )
end

function Public.pick_wave_lane_position(surface)
    local wave_lane_width = Public.get('wave_lane_width')
    if not wave_lane_width then
        return
    end

    local lanes = Public.get('wave_lanes')
    if not lanes or not lanes.side then
        return
    end

    local target = Public.get('target')
    if not target or not target.valid or target.surface.index ~= surface.index then
        return
    end

    local collapse_position = Collapse.get_position()
    if not collapse_position then
        return
    end

    local spawn_along_x = Public.get('spawn_along_x')
    local along, across = 'y', 'x'
    if spawn_along_x then
        along, across = 'x', 'y'
    end
    local target_position = target.position
    local collapse_distance = collapse_position[along] - target_position[along]
    local behind = collapse_distance < 0 and -1 or 1
    collapse_distance = Math.abs(collapse_distance)
    local spawn_position = Public.get('spawn_position')
    local edge = wave_lane_width / 2 - edge_margin
    local depth = Math.clamp((spawn_position[along] - target_position[along]) * behind, min_depth, max_depth)

    local wave_number = Public.get('wave_number')
    local wave_side = lanes.side
    local hidden = Public.hides_wave_plan()
    if hidden or (wave_number >= split_from_wave and Math.random(1, split_chance) == 1) then
        local choices = {}
        for _, side in ipairs(sides) do
            local failed = lanes.failed[side]
            if (hidden or side ~= lanes.side) and not (failed and failed + failed_ttl > game.tick) then
                choices[#choices + 1] = side
            end
        end
        if choices[1] then
            wave_side = choices[Math.random(1, #choices)]
        end
    end

    if Math.random(1, nest_chance) == 1 then
        local generated_units = Public.get('generated_units')
        local nests = {}
        for _, nest in pairs(generated_units.nests) do
            if nest and nest.valid and nest.surface.index == surface.index then
                local position = nest.position
                local nest_offset = position[across] - target_position[across]
                local nest_side = 0
                if Math.abs(nest_offset) >= min_side_offset then
                    nest_side = nest_offset < 0 and -1 or 1
                end
                if nest_side == wave_side and (position[along] - target_position[along]) * behind >= min_distance_behind and not Public.check_if_near_target(position) then
                    nests[#nests + 1] = nest
                end
            end
        end
        if nests[1] then
            local position = surface.find_non_colliding_position('stone-furnace', nests[Math.random(1, #nests)].position, 32, 1)
            if position and (position[along] - target_position[along]) * behind >= min_distance_behind and not Public.check_if_near_target(position) then
                return position
            end
        end
    end

    local wave_sides = { lanes.side }
    if wave_side ~= lanes.side then
        wave_sides = { wave_side, lanes.side }
    end

    for _, side in ipairs(wave_sides) do
        if side == lanes.side then
            local position = surface.find_non_colliding_position('stone-furnace', lanes.position, 32, 1)
            if position and (position[along] - target_position[along]) * behind >= min_distance_behind and not Public.check_if_near_target(position) then
                return position
            end
        end

        local offset
        if side == 0 then
            offset = Math.random(-middle_jitter, middle_jitter)
        else
            offset = side * Math.random(side_offset_min, side_offset_max)
        end
        local lateral = Math.clamp(target_position[across] + offset, -edge, edge)
        if side == 0 or (lateral - target_position[across]) * side >= min_side_offset then
            for i = 0, depth_attempts - 1 do
                local distance = Math.min(depth + i * depth_step, collapse_distance - collapse_margin)
                local probe = { [along] = target_position[along] + distance * behind, [across] = lateral }
                if surface.is_chunk_generated({ Math.floor(probe.x / 32), Math.floor(probe.y / 32) }) then
                    local position = surface.find_non_colliding_position('stone-furnace', probe, 32, 1)
                    if position and (position[along] - target_position[along]) * behind >= min_distance_behind and not Public.check_if_near_target(position) then
                        local position_offset = position[across] - target_position[across]
                        local position_side = 0
                        if Math.abs(position_offset) >= min_side_offset then
                            position_side = position_offset < 0 and -1 or 1
                        end
                        if position_side == side then
                            return position
                        end
                    end
                end
            end
        end
    end
end

function Public.add_wave_lane_arc(commands, group, destination)
    local wave_lane_width = Public.get('wave_lane_width')
    if not wave_lane_width then
        return false
    end

    local generated_units = Public.get('generated_units')
    generated_units.lane_arcs = generated_units.lane_arcs or {}
    if generated_units.lane_arcs[group.unique_id] then
        return false
    end

    local spawn_along_x = Public.get('spawn_along_x')
    local along, across = 'y', 'x'
    if spawn_along_x then
        along, across = 'x', 'y'
    end
    local start = group.position
    local length = destination[along] - start[along]
    local offset = destination[across] - start[across]
    if Math.abs(length) < min_arc_length or Math.abs(offset) < min_side_offset then
        return false
    end

    local probe = { [along] = start[along] + length * arc_progress, [across] = start[across] + offset * arc_inward }
    local position = group.surface.find_non_colliding_position('behemoth-biter', probe, 16, 1)
    if not position then
        return false
    end

    generated_units.lane_arcs[group.unique_id] = true
    commands[#commands + 1] =
    {
        type = defines.command.go_to_location,
        destination = { x = position.x, y = position.y },
        radius = 8,
        distraction = defines.distraction.by_enemy
    }
    return true
end

local function on_script_path_request_finished(event)
    local lanes = Public.get('wave_lanes')
    if not lanes or not lanes.candidates or lanes.path_id ~= event.id then
        return
    end

    local candidate = lanes.candidates[lanes.index]
    local found = event.path or event.try_again_later
    if event.path then
        lanes.failed[candidate.side] = nil
    end

    if not found then
        lanes.failed[candidate.side] = game.tick
        lanes.index = lanes.index + 1
        candidate = lanes.candidates[lanes.index]
        if not candidate then
            candidate = lanes.candidates[1]
            found = true
        end
    end

    if found then
        lanes.side = candidate.side
        lanes.position = candidate.position
        lanes.candidates = nil
        lanes.path_id = nil
        Public.set('wave_direction', candidate.direction)
        return
    end

    local surface_index = Public.get('surface_index')
    local surface = game.surfaces[surface_index]
    local target = Public.get('target')
    if not surface or not surface.valid or not target or not target.valid or target.surface.index ~= surface.index then
        lanes.candidates = nil
        lanes.path_id = nil
        return
    end

    local prototype = prototypes.entity['small-biter']
    lanes.path_id =
        surface.request_path(
            {
                bounding_box = prototype.collision_box,
                collision_mask = prototype.collision_mask,
                start = candidate.position,
                goal = target.position,
                force = 'enemy',
                radius = 16,
                pathfind_flags = path_flags,
                path_resolution_modifier = -2
            }
        )
end

Event.add(defines.events.on_script_path_request_finished, on_script_path_request_finished)

return Public
