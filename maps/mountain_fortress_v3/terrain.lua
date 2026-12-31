local Event = require 'utils.event'
local Public = require 'maps.mountain_fortress_v3.table'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local Biters = require 'modules.wave_defense.biter_rolls'
local Math = require 'utils.math.math'
local Constants = require 'maps.mountain_fortress_v3.terrains.constants'
local Common = require 'maps.mountain_fortress_v3.terrains.common'
local OldZones = require 'maps.mountain_fortress_v3.terrains.oldzones'
local Planets = require 'maps.mountain_fortress_v3.terrains.planets'
local Forest = require 'maps.mountain_fortress_v3.terrains.forest'
local Main = require 'maps.mountain_fortress_v3.terrains.main'
local Scrap = require 'maps.mountain_fortress_v3.terrains.scrap'
local Start = require 'maps.mountain_fortress_v3.terrains.start'

local is_modded_pt2 = Constants.is_modded_pt2
local zone_settings = Constants.zone_settings
local worm_level_modifier = Constants.worm_level_modifier
local base_tile = Constants.base_tile
local start_vulcanus_tiles = Constants.start_vulcanus_tiles
local start_fulgora_tiles = Constants.start_fulgora_tiles
local start_aquilo_tiles = Constants.start_aquilo_tiles
local out_of_map_tile = Constants.out_of_map_tile
local custom_stone_wall = Constants.custom_stone_wall
local nuclear_tiles = Constants.nuclear_tiles
local rock_raffle = Constants.rock_raffle
local size_of_rock_raffle = Constants.size_of_rock_raffle
local aquilo_rock_raffle = Constants.aquilo_rock_raffle
local size_of_aquilo_rock_raffle = Constants.size_of_aquilo_rock_raffle
local gleba_rock_raffle = Constants.gleba_rock_raffle
local size_of_gleba_rock_raffle = Constants.size_of_gleba_rock_raffle
local vulcanus_rock_raffle = Constants.vulcanus_rock_raffle
local size_of_vulcanus_rock_raffle = Constants.size_of_vulcanus_rock_raffle
local fulgora_rock_raffle = Constants.fulgora_rock_raffle
local size_of_fulgora_rock_raffle = Constants.size_of_fulgora_rock_raffle
local tree_raffle = Constants.tree_raffle
local size_of_tree_raffle = Constants.size_of_tree_raffle
local gleba_tree_raffle = Constants.gleba_tree_raffle
local size_of_gleba_tree_raffle = Constants.size_of_gleba_tree_raffle
local gleba_harvest_tiles = Constants.gleba_harvest_tiles
local size_of_gleba_harvest_tiles = Constants.size_of_gleba_harvest_tiles
local water_tiles = Constants.water_tiles
local gleba_tiles = Constants.gleba_tiles
local size_of_gleba_tiles = Constants.size_of_gleba_tiles
local gleba_water_tiles = Constants.gleba_water_tiles
local size_of_gleba_water_tiles = Constants.size_of_gleba_water_tiles
local spawner_raffle = Constants.spawner_raffle
local trees = Constants.trees
local forest_weight = Constants.forest_weight

local get_water_tile_index = Common.get_water_tile_index
local seasonal_noise = Common.seasonal_noise
local spawn_turret = Common.spawn_turret
local spawn_treasure = Common.spawn_treasure

--- Returns a function that will generate the next value each time it is called.
--- It is configured by the list of such elements {value = '...', tags = {}, weight = 100}.
--- It ensures that consecutive values do not have the same tags (if such variants exist).
--- The probability of generating the next value is calculated based on the weight parameter.
local function generate_with_tags_and_weights(variants, first_value, first_tags)
    local prev_tags = first_tags or {}
    local prev_value = first_value

    for _, variant in pairs(variants) do
        variant.inner_weight = variant.weight
    end

    local function intersect(arr1, arr2)
        for _, i1 in pairs(arr1) do
            for _, i2 in pairs(arr2) do
                if i1 == i2 then
                    return true
                end
            end
        end
        return false
    end

    local function next_value_provider()
        local candidates = {}
        local total_weight = 0

        for _, variant in pairs(variants) do
            local valid = true

            -- block same-tag repeats
            if intersect(variant.tags, prev_tags) then
                valid = false
            end

            -- auto-block self repeats
            if prev_value and variant.value == prev_value then
                valid = false
            end

            -- block forbidden_after rules
            if prev_value and variant.forbidden_after then
                for _, bad in ipairs(variant.forbidden_after) do
                    if bad == prev_value then
                        valid = false
                        break
                    end
                end
            end

            if valid then
                table.insert(candidates, variant)
                total_weight = total_weight + variant.inner_weight
            end
        end

        if #candidates == 0 then
            candidates = variants -- fallback to avoid deadlock
        end

        -- weighted random pick
        local chosen = candidates[1]
        local selection = Math.random(0, total_weight)
        for _, candidate in pairs(candidates) do
            selection = selection - candidate.inner_weight
            if selection <= 0 then
                chosen = candidate
                break
            end
        end

        -- regen inner weights
        for _, variant in pairs(variants) do
            if variant.inner_weight < variant.weight then
                variant.inner_weight = Math.min(variant.weight, Math.floor(variant.inner_weight + variant.weight / #variants))
            end
        end

        prev_tags = chosen.tags
        prev_value = chosen.value
        chosen.inner_weight = 0

        return chosen.value
    end

    return next_value_provider
end

local function wall(p, data, adjusted_zones)
    local left_top_y = Orient.progression(data.area.left_top)
    data.current_zone = Math.floor((Math.abs(left_top_y / zone_settings.zone_depth)) % adjusted_zones.size) + 1
    local tiles = data.tiles
    local entities = data.entities
    local surface = data.surface
    local stone_wall = { callback = Public.disable_minable_callback }
    local enable_arties = Public.get('enable_arties')
    local alert_zone_1 = Public.get('alert_zone_1')

    local seed = data.seed
    local y = Orient.in_chunk_progression(data.xv, data.yv) % 32

    local small_caves = seasonal_noise('small_caves', p, seed, seed)
    local cave_ponds = seasonal_noise('cave_rivers', p, seed, seed)
    if y > 9 + cave_ponds * 6 and y < 23 + small_caves * 6 then
        if small_caves > 0.02 or cave_ponds > 0.02 then
            if small_caves > 0.005 then
                tiles[#tiles + 1] = { name = water_tiles[get_water_tile_index(p, seed)], position = p }
            else
                tiles[#tiles + 1] = { name = 'water-shallow', position = p }
                if Math.random(1, 20) == 1 then
                    entities[#entities + 1] =
                    {
                        name = 'land-mine',
                        position = p,
                        force = 'enemy'
                    }
                end
            end
            if Math.random(1, 48) == 1 then
                entities[#entities + 1] = { name = 'fish', position = p }
            end
        else
            local noise = seasonal_noise('dungeon_sewer', p, data.seed, 0)
            local index = Math.floor(noise * 32) % 9 + 1
            tiles[#tiles + 1] = { name = nuclear_tiles[index], position = p }

            if Math.random(1, 4) ~= 1 then
                entities[#entities + 1] = { name = adjusted_zones.rock_raffle[Math.random(1, adjusted_zones.size_of)], position = p }
                if Math.random(1, 26) == 1 then
                    entities[#entities + 1] =
                    {
                        name = 'land-mine',
                        position = p,
                        force = 'enemy'
                    }
                end
            end
        end
    else
        local noise = seasonal_noise('dungeon_sewer', p, data.seed, 0)
        local index = Math.floor(noise * 32) % 9 + 1
        tiles[#tiles + 1] = { name = nuclear_tiles[index], position = p }

        if
            surface.can_place_entity(
                {
                    name = custom_stone_wall,
                    position = Orient.to_world(p),
                    force = 'enemy'
                }
            )
        then
            if Math.random(1, 512) == 1 and y > 3 and y < 28 then
                if Math.random(1, 2) == 1 then
                    spawn_treasure(data, p, 'wooden-chest')
                else
                    spawn_treasure(data, p, 'steel-chest')
                end
            end
            local enforce_wave_200_before_collapse = Public.get('enforce_wave_200_before_collapse')
            if y < 4 or y > 24 then
                if y <= 22 then
                    if Math.random(1, y + 1) == 1 then
                        entities[#entities + 1] =
                        {
                            name = custom_stone_wall,
                            position = p,
                            force = 'neutral',
                            callback = stone_wall
                        }

                        if not alert_zone_1 and data.y >= -zone_settings.zone_depth then
                            local x_min = -Orient.zone_width() / 2
                            local x_max = Orient.zone_width() / 2

                            if adjusted_zones.reversed then
                                local beam_a = Orient.world(x_min, p.y + 30)
                                local beam_b = Orient.world(x_max, p.y + 30)
                                Public.set('zone1_beam1', surface.create_entity({ name = 'electric-beam', position = beam_a, source = beam_a, target = beam_b }))
                                Public.set('zone1_beam2', surface.create_entity({ name = 'electric-beam', position = beam_a, source = beam_a, target = beam_b }))
                                Public.set('zone1_beam3', surface.create_entity({ name = 'electric-beam', position = beam_a, source = beam_a, target = beam_b }))
                                Public.set('alert_zone_1', true)
                                if not enforce_wave_200_before_collapse then
                                    Public.set(
                                        'zone1_text1',
                                        rendering.draw_text
                                        {
                                            text = ({ 'breached_wall.warning' }),
                                            surface = surface,
                                            target = Orient.world(0, p.y - 35),
                                            color = { r = 255, g = 106, b = 0 },
                                            scale = 10,
                                            font = 'heading-1',
                                            alignment = 'center',
                                            scale_with_zoom = false
                                        }
                                    )
                                    Public.set(
                                        'zone1_text2',
                                        rendering.draw_text
                                        {
                                            text = ({ 'breached_wall.warning' }),
                                            surface = surface,
                                            target = Orient.world(-Orient.spawn_len(180), p.y - 35),
                                            color = { r = 255, g = 106, b = 0 },
                                            scale = 10,
                                            font = 'heading-1',
                                            alignment = 'center',
                                            scale_with_zoom = false
                                        }
                                    )
                                    Public.set(
                                        'zone1_text3',
                                        rendering.draw_text
                                        {
                                            text = ({ 'breached_wall.warning' }),
                                            surface = surface,
                                            target = Orient.world(Orient.spawn_len(180), p.y - 35),
                                            color = { r = 255, g = 106, b = 0 },
                                            scale = 10,
                                            font = 'heading-1',
                                            alignment = 'center',
                                            scale_with_zoom = false
                                        }
                                    )
                                end
                            else
                                local beam_a = Orient.world(x_min, p.y)
                                local beam_b = Orient.world(x_max, p.y)
                                Public.set('zone1_beam1', surface.create_entity({ name = 'electric-beam', position = beam_a, source = beam_a, target = beam_b }))
                                Public.set('zone1_beam2', surface.create_entity({ name = 'electric-beam', position = beam_a, source = beam_a, target = beam_b }))
                                Public.set('zone1_beam3', surface.create_entity({ name = 'electric-beam', position = beam_a, source = beam_a, target = beam_b }))
                                Public.set('alert_zone_1', true)
                                if not enforce_wave_200_before_collapse then
                                    Public.set(
                                        'zone1_text1',
                                        rendering.draw_text
                                        {
                                            text = ({ 'breached_wall.warning' }),
                                            surface = surface,
                                            target = Orient.world(0, p.y + 35),
                                            color = { r = 255, g = 106, b = 0 },
                                            scale = 10,
                                            font = 'heading-1',
                                            alignment = 'center',
                                            scale_with_zoom = false
                                        }
                                    )
                                    Public.set(
                                        'zone1_text2',
                                        rendering.draw_text
                                        {
                                            text = ({ 'breached_wall.warning' }),
                                            surface = surface,
                                            target = Orient.world(-Orient.spawn_len(180), p.y + 35),
                                            color = { r = 255, g = 106, b = 0 },
                                            scale = 10,
                                            font = 'heading-1',
                                            alignment = 'center',
                                            scale_with_zoom = false
                                        }
                                    )
                                    Public.set(
                                        'zone1_text3',
                                        rendering.draw_text
                                        {
                                            text = ({ 'breached_wall.warning' }),
                                            surface = surface,
                                            target = Orient.world(Orient.spawn_len(180), p.y + 35),
                                            color = { r = 255, g = 106, b = 0 },
                                            scale = 10,
                                            font = 'heading-1',
                                            alignment = 'center',
                                            scale_with_zoom = false
                                        }
                                    )
                                end
                            end
                        end
                    end
                else
                    if Math.random(1, 32 - y) == 1 then
                        entities[#entities + 1] =
                        {
                            name = custom_stone_wall,
                            position = p,
                            force = 'neutral',
                            callback = stone_wall
                        }
                    end
                end
            end
        end

        if Math.random(1, 40) == 1 then
            if
                surface.can_place_entity(
                    {
                        name = 'medium-worm-turret',
                        position = Orient.to_world(p),
                        force = 'enemy'
                    }
                )
            then
                Biters.wave_defense_set_worm_raffle(Math.abs(p.y) * worm_level_modifier)
                entities[#entities + 1] =
                {
                    name = Biters.wave_defense_roll_worm_name(),
                    position = p,
                    force = 'enemy',
                    note = true
                }
            end
        end

        if Math.random(1, 25) == 1 then
            if Math.abs(p.y) < zone_settings.zone_depth * 1.5 then
                if Math.random(1, 16) == 1 then
                    spawn_turret(entities, p, 1)
                else
                    spawn_turret(entities, p, 2)
                end
            elseif Math.abs(p.y) < zone_settings.zone_depth * 2.5 then
                if Math.random(1, 4) == 1 then
                    spawn_turret(entities, p, 1)
                else
                    spawn_turret(entities, p, 2)
                end
            elseif Math.abs(p.y) < zone_settings.zone_depth * 3.5 then
                if Math.random(1, 4) == 1 then
                    spawn_turret(entities, p, 2)
                else
                    spawn_turret(entities, p, 3)
                end
            elseif Math.abs(p.y) < zone_settings.zone_depth * 4.5 then
                if Math.random(1, 4) == 1 then
                    spawn_turret(entities, p, 4)
                else
                    spawn_turret(entities, p, 5)
                end
            elseif Math.abs(p.y) < zone_settings.zone_depth * 5.5 then
                if Math.random(1, 4) == 1 then
                    spawn_turret(entities, p, 6)
                elseif Math.random(1, 2) == 1 then
                    spawn_turret(entities, p, 7)
                end
            elseif Math.abs(p.y) < zone_settings.zone_depth * 6.5 then
                if Math.random(1, 4) == 1 then
                    spawn_turret(entities, p, 8)
                elseif Math.random(1, 2) == 1 then
                    spawn_turret(entities, p, 9)
                end
            elseif Math.abs(p.y) < zone_settings.zone_depth * 7.5 then
                if Math.random(1, 4) == 1 then
                    spawn_turret(entities, p, 10)
                elseif Math.random(1, 2) == 1 then
                    spawn_turret(entities, p, 11)
                end
            elseif Math.abs(p.y) < zone_settings.zone_depth * 8.5 then
                if Math.random(1, 4) == 1 then
                    spawn_turret(entities, p, 12)
                elseif Math.random(1, 2) == 1 then
                    spawn_turret(entities, p, 13)
                end
            elseif Math.abs(p.y) < zone_settings.zone_depth * 9.5 then
                if Math.random(1, 4) == 1 then
                    spawn_turret(entities, p, 14)
                elseif Math.random(1, 2) == 1 then
                    spawn_turret(entities, p, 15)
                end
            elseif Math.abs(p.y) < zone_settings.zone_depth * 10.5 then
                if Math.random(1, 4) == 1 then
                    spawn_turret(entities, p, 16)
                elseif Math.random(1, 2) == 1 then
                    spawn_turret(entities, p, 17)
                end
            end
        elseif Math.abs(p.y) > zone_settings.zone_depth * 5.5 then
            if Math.random(1, 15) == 1 then
                spawn_turret(entities, p, Math.random(3, enable_arties))
            end
        end
    end
end

local zones =
{
    -- Main zones (grouped under "main")
    zone_1 = { fn = Start.zone_1, weight = 100, tags = { 'main' }, forbidden_after = { "zone_2" } },
    zone_2 = { fn = OldZones.zone_2, weight = 100, tags = { 'main' }, disabled = true },
    zone_3 = { fn = OldZones.zone_3, weight = 100, tags = { 'main' }, disabled = true },
    zone_4 = { fn = OldZones.zone_4, weight = 100, tags = { 'main' }, disabled = true },
    zone_5 = { fn = OldZones.zone_5, weight = 100, tags = { 'main' }, disabled = true },
    zone_7_garden = { fn = OldZones.zone_7_garden, weight = 100, tags = { 'main' }, disabled = true },
    zone_9 = { fn = OldZones.zone_9, weight = 100, tags = { 'main' }, disabled = true },
    zone_11 = { fn = OldZones.zone_11, weight = 100, tags = { 'main' }, disabled = true },
    zone_12 = { fn = OldZones.zone_12, weight = 100, tags = { 'main' }, disabled = true },
    zone_13 = { fn = OldZones.zone_13, weight = 100, tags = { 'main' }, disabled = true },

    -- Forest zones (grouped under "forest")
    zone_gleba_forest_1 = { fn = Forest.zone_gleba_forest_1, weight = 120, tags = { 'forest' }, space_age = true },
    zone_gleba_forest_2 = { fn = Forest.zone_gleba_forest_2, weight = 120, tags = { 'forest' }, space_age = true },

    -- Scrap zones (grouped under "scrap")
    zone_scrap_1 = { fn = OldZones.zone_scrap_1, weight = 100, tags = { 'scrap' }, disabled = true },
    zone_scrap_2 = { fn = OldZones.zone_scrap_2, weight = 100, tags = { 'scrap' }, disabled = true },

    -- Tech zones (grouped under "tech")
    zone_tech_1 = { fn = OldZones.zone_tech_1, weight = 100, tags = { 'tech' }, disabled = true },

    -- Frostbite zones (grouped under "frostbite")
    zone_frostbite_1 = { fn = OldZones.zone_frostbite_1, weight = 100, tags = { 'frostbite' }, disabled = true },
    zone_frostbite_2 = { fn = OldZones.zone_frostbite_2, weight = 100, tags = { 'frostbite' }, disabled = true },

    -- Gleba zones (grouped under "gleba")
    zone_gleba_1 = { fn = Planets.zone_gleba_1, weight = 120, tags = { 'gleba' }, space_age = true },
    zone_gleba_2 = { fn = Planets.zone_gleba_2, weight = 120, tags = { 'gleba' }, space_age = true },

    -- Fulgora tech zones (grouped under "fulgora_tech")
    zone_fulgora_tech_1 = { fn = Planets.zone_fulgora_tech_1, weight = 120, tags = { 'fulgora_tech' }, space_age = true },

    -- Vulcanus zones (grouped under "vulcanus")
    zone_vulcanus_1 = { fn = Planets.zone_vulcanus_1, weight = 120, tags = { 'vulcanus' } },

    -- Aquilo zones (grouped under "aquilo")
    zone_aquilo_1 = { fn = Planets.zone_aquilo_1, weight = 120, tags = { 'aquilo' } },

    zone_archipelago_1 = { fn = Main.zone_archipelago_1, weight = 100, tags = { 'archipelago' } },
    zone_canyon_1 = { fn = Main.zone_canyon_1, weight = 100, tags = { 'canyon' } },
    zone_craters_1 = { fn = Main.zone_craters_1, weight = 100, tags = { 'craters' } },
    zone_ruins_1 = { fn = Scrap.zone_ruins_1, weight = 100, tags = { 'ruins' } },

    zone_honeycomb_1 = { fn = Main.zone_honeycomb_1, weight = 100, tags = { 'main' } },
    zone_terraces_1 = { fn = Main.zone_terraces_1, weight = 100, tags = { 'main' } },
    zone_labyrinth_1 = { fn = Main.zone_labyrinth_1, weight = 100, tags = { 'main' } },
    zone_fractures_1 = { fn = Main.zone_fractures_1, weight = 100, tags = { 'main' } },
    zone_vortex_1 = { fn = Main.zone_vortex_1, weight = 100, tags = { 'main' } },
    zone_pillars_1 = { fn = Main.zone_pillars_1, weight = 100, tags = { 'main' } },
    zone_delta_1 = { fn = Main.zone_delta_1, weight = 100, tags = { 'main' } },
    zone_mines_1 = { fn = Main.zone_mines_1, weight = 100, tags = { 'main' } },
    zone_desert_1 = { fn = Main.zone_desert_1, weight = 100, tags = { 'main' } },

    zone_wildwood_1 = { fn = Forest.zone_wildwood_1, weight = forest_weight, tags = { 'forest' } },
    zone_swamp_1 = { fn = Forest.zone_swamp_1, weight = forest_weight, tags = { 'forest' } },
    zone_plantation_1 = { fn = Forest.zone_plantation_1, weight = forest_weight, tags = { 'forest' } },
    zone_burnt_forest_1 = { fn = Forest.zone_burnt_forest_1, weight = forest_weight, tags = { 'forest' } },

    zone_crash_site_1 = { fn = Scrap.zone_crash_site_1, weight = 100, tags = { 'scrap' } },
    zone_junkyard_1 = { fn = Scrap.zone_junkyard_1, weight = 100, tags = { 'scrap' } },

    zone_broodlands_1 = { fn = Main.zone_broodlands_1, weight = 100, tags = { 'broodlands' } },
    zone_badlands_1 = { fn = Main.zone_badlands_1, weight = 100, tags = { 'main' } },
    zone_thicket_1 = { fn = Forest.zone_thicket_1, weight = forest_weight, tags = { 'forest' } },
    zone_depot_1 = { fn = Scrap.zone_depot_1, weight = 100, tags = { 'ruins' } },
    zone_cinder_1 = { fn = Planets.zone_cinder_1, weight = 120, tags = { 'vulcanus' }, space_age = true },
    zone_glacier_1 = { fn = Planets.zone_glacier_1, weight = 120, tags = { 'aquilo' }, space_age = true },
}

if not Public.is_modded_pt2 then
    -- Crystal zones (grouped under "crystal")
    zones.zone_crystal_1 = { fn = OldZones.zone_crystal_1, weight = 100, tags = { 'crystal' }, disabled = true }

    -- Volcanic zones (grouped under "volcanic")
    zones.zone_volcanic_1 = { fn = OldZones.zone_volcanic_1, weight = 100, tags = { 'volcanic' }, disabled = true }
    zones.zone_forest_1 = { fn = OldZones.zone_forest_1, weight = 100, tags = { 'forest' }, disabled = true }
    zones.zone_forest_2 = { fn = OldZones.zone_forest_2, weight = 100, tags = { 'forest' }, disabled = true }
    zones.zone_10 = { fn = OldZones.zone_10, weight = 100, tags = { 'forest' }, disabled = true }
    zones.zone_14 = { fn = OldZones.zone_14, weight = 100, tags = { 'forest' }, disabled = true }
else
    zones.zone_forest_1 = { fn = OldZones.zone_forest_1, weight = 50, tags = { 'forest' }, disabled = true }
    zones.zone_forest_2 = { fn = OldZones.zone_forest_2, weight = 50, tags = { 'forest' }, disabled = true }
    zones.zone_10 = { fn = OldZones.zone_10, weight = 50, tags = { 'forest' }, disabled = true }
    zones.zone_14 = { fn = OldZones.zone_14, weight = 50, tags = { 'forest' }, disabled = true }
end

local planets =
{
    fulgora = Planets.fulgora_callback,
    vulcanus = Planets.vulcanus_callback,
    gleba = Planets.gleba_callback,
    aquilo = Planets.aquilo_callback,
    fortress = Planets.fortress_callback,
    nauvis = Planets.nauvis_callback
}

local function is_out_of_map(p)
    if Orient.in_map_width(p) then
        return
    end
    return true
end

local function init_terrain(adjusted_zones)
    if adjusted_zones.init_terrain then
        return
    end

    local space_age_enabled = Public.is_modded_pt2

    local zones_to_generate = {}
    for zone_name, zone_data in pairs(zones) do
        if not zone_data.disabled then
            if (space_age_enabled and zone_data.space_age) then
                table.insert(
                    zones_to_generate,
                    {
                        value = zone_name,
                        tags = zone_data.tags,
                        weight = zone_data.weight,
                        forbidden_after = zone_data.forbidden_after or {}
                    }
                )
            elseif not zone_data.space_age then
                table.insert(
                    zones_to_generate,
                    {
                        value = zone_name,
                        tags = zone_data.tags,
                        weight = zone_data.weight,
                        forbidden_after = zone_data.forbidden_after or {}
                    }
                )
            end
        end
    end

    local generated_zones = { 'zone_1' }
    local next_provider = generate_with_tags_and_weights(zones_to_generate, 'zone_1', zones.zone_1.tags)

    local size = 132
    for i = 2, size do
        local next = next_provider()
        generated_zones[i] = next
        -- Server.output_script_data(next)
    end

    adjusted_zones.size = size
    adjusted_zones.shuffled_zones = generated_zones
    adjusted_zones.start_view = Math.random(1, #Start.start_views)
    adjusted_zones.init_terrain = true
    adjusted_zones.season = Public.get_stateful('season')
end

local function process_bits(p, data, adjusted_zones)
    local left_top_y = Orient.progression(data.area.left_top)

    local index = Math.floor((Math.abs(left_top_y / zone_settings.zone_depth)) % adjusted_zones.size) + 1
    data.index = index

    local depth
    if adjusted_zones.reversed then
        depth = left_top_y <= zone_settings.zone_depth
    else
        depth = left_top_y >= -zone_settings.zone_depth
    end

    data.current_zone = index

    if data.forest_zone and not adjusted_zones.forest[index] then
        adjusted_zones.forest[index] = true
    end

    if data.scrap_zone and not adjusted_zones.scrap[index] then
        adjusted_zones.scrap[index] = true
    end

    if data.crystal_zone and not adjusted_zones.crystal[index] then
        adjusted_zones.crystal[index] = true
    end

    if data.frostbite_zone and not adjusted_zones.frostbite[index] then
        adjusted_zones.frostbite[index] = true
    end

    if data.volcanic_zone and not adjusted_zones.volcanic[index] then
        adjusted_zones.volcanic[index] = true
    end

    if data.tech_zone and not adjusted_zones.tech[index] then
        adjusted_zones.tech[index] = true
    end

    if data.fulgora_zone and not adjusted_zones.fulgora[index] then
        adjusted_zones.fulgora[index] = true
    end

    if data.gleba_zone and not adjusted_zones.gleba[index] then
        adjusted_zones.gleba[index] = {}
        adjusted_zones.gleba[index].main_tile = gleba_tiles[Math.random(1, size_of_gleba_tiles)]
        adjusted_zones.gleba[index].secondary_tile = gleba_harvest_tiles[Math.random(1, size_of_gleba_harvest_tiles)]
        adjusted_zones.gleba[index].water_tile = gleba_water_tiles[Math.random(1, size_of_gleba_water_tiles)]
        adjusted_zones.gleba[index].tree_raffle = gleba_tree_raffle
        adjusted_zones.gleba[index].size_of_tree_raffle = size_of_gleba_tree_raffle
    end

    if data.vulcanus_zone and not adjusted_zones.vulcanus[index] then
        adjusted_zones.vulcanus[index] = {}
        adjusted_zones.vulcanus[index].main_tile = start_vulcanus_tiles[Math.random(1, #start_vulcanus_tiles)]
        adjusted_zones.vulcanus[index].secondary_tile = start_vulcanus_tiles[Math.random(1, #start_vulcanus_tiles)]
        adjusted_zones.vulcanus[index].water_tile = 'lava-hot'
        adjusted_zones.vulcanus[index].tree_raffle = tree_raffle
        adjusted_zones.vulcanus[index].size_of_tree_raffle = size_of_tree_raffle
    end

    if data.aquilo_zone and not adjusted_zones.aquilo[index] then
        adjusted_zones.aquilo[index] = {}
        adjusted_zones.aquilo[index].main_tile = start_aquilo_tiles[Math.random(1, #start_aquilo_tiles)]
        adjusted_zones.aquilo[index].secondary_tile = start_aquilo_tiles[Math.random(1, #start_aquilo_tiles)]
        adjusted_zones.aquilo[index].water_tile = 'brash-ice'
        adjusted_zones.aquilo[index].tree_raffle = tree_raffle
        adjusted_zones.aquilo[index].size_of_tree_raffle = size_of_tree_raffle
    end

    local starting_planet = Public.get_planet()
    local void_or_tile = Public.get('void_or_tile')

    adjusted_zones.starting_planet = starting_planet
    local planet_callback = planets[adjusted_zones.starting_planet]

    if starting_planet == 'fulgora' then
        adjusted_zones.starting_tile = 'oil-ocean-shallow'
        adjusted_zones.rock_raffle = fulgora_rock_raffle
        adjusted_zones.size_of = size_of_fulgora_rock_raffle
        adjusted_zones.tiles_raffle = start_fulgora_tiles
    elseif starting_planet == 'vulcanus' then
        adjusted_zones.rock_raffle = vulcanus_rock_raffle
        adjusted_zones.size_of = size_of_vulcanus_rock_raffle
        adjusted_zones.starting_tile = 'fulgoran-machinery'
        adjusted_zones.tiles_raffle = start_vulcanus_tiles
    elseif starting_planet == 'gleba' then
        adjusted_zones.starting_tile = 'midland-cracked-lichen-dark'
        adjusted_zones.rock_raffle = gleba_rock_raffle
        adjusted_zones.size_of = size_of_gleba_rock_raffle
        adjusted_zones.tiles_raffle = gleba_tiles
    elseif starting_planet == 'aquilo' then
        adjusted_zones.starting_tile = 'snow-crests'
        adjusted_zones.rock_raffle = aquilo_rock_raffle
        adjusted_zones.size_of = size_of_aquilo_rock_raffle
        adjusted_zones.tiles_raffle = start_aquilo_tiles
    else
        adjusted_zones.starting_tile = base_tile
        adjusted_zones.rock_raffle = rock_raffle
        adjusted_zones.size_of = size_of_rock_raffle
        adjusted_zones.tiles_raffle = nil
    end

    local generate_zone
    if adjusted_zones.starting_zone and depth then
        generate_zone = Start.zone_1
    else
        if not adjusted_zones.zone_by_index then
            adjusted_zones.zone_by_index = {}
        end

        if not adjusted_zones.zone_by_index[index] then
            local purchased_zones = Public.get('purchased_zones')
            if purchased_zones and purchased_zones[index] then
                local zone_data = purchased_zones[index]
                local zone_name
                if type(zone_data) == 'table' then
                    zone_name = zone_data.zone
                else
                    zone_name = zone_data
                end
                if zone_name == 'gleba' then
                    generate_zone = Planets.zone_gleba_1
                    adjusted_zones.zone_by_index[index] = 'zone_gleba_1'
                elseif zone_name == 'aquilo' then
                    generate_zone = Planets.zone_aquilo_1
                    adjusted_zones.zone_by_index[index] = 'zone_aquilo_1'
                elseif zone_name == 'vulcanus' then
                    generate_zone = Planets.zone_vulcanus_1
                    adjusted_zones.zone_by_index[index] = 'zone_vulcanus_1'
                elseif zone_name == 'fulgora' then
                    generate_zone = Planets.zone_fulgora_tech_1
                    adjusted_zones.zone_by_index[index] = 'zone_fulgora_tech_1'
                else
                    generate_zone = zones[adjusted_zones.shuffled_zones[index]].fn
                    adjusted_zones.zone_by_index[index] = adjusted_zones.shuffled_zones[index]
                    if not generate_zone then
                        generate_zone = zones[adjusted_zones.shuffled_zones[adjusted_zones.size]].fn
                        adjusted_zones.zone_by_index[index] = adjusted_zones.shuffled_zones[adjusted_zones.size]
                    end
                end
            else
                generate_zone = zones[adjusted_zones.shuffled_zones[index]].fn
                adjusted_zones.zone_by_index[index] = adjusted_zones.shuffled_zones[index]
                if not generate_zone then
                    generate_zone = zones[adjusted_zones.shuffled_zones[adjusted_zones.size]].fn
                    adjusted_zones.zone_by_index[index] = adjusted_zones.shuffled_zones[adjusted_zones.size]
                end
            end
        else
            local zone_name = adjusted_zones.zone_by_index[index]
            if zone_name == 'zone_gleba_1' then
                generate_zone = Planets.zone_gleba_1
            elseif zone_name == 'zone_aquilo_1' then
                generate_zone = Planets.zone_aquilo_1
            elseif zone_name == 'zone_vulcanus_1' then
                generate_zone = Planets.zone_vulcanus_1
            elseif zone_name == 'zone_fulgora_tech_1' then
                generate_zone = Planets.zone_fulgora_tech_1
            else
                generate_zone = zones[zone_name].fn
                if not generate_zone then
                    generate_zone = zones[adjusted_zones.shuffled_zones[adjusted_zones.size]].fn
                end
            end
        end
    end

    local x = p.x
    local y = p.y

    planet_callback(x, y, data)
    generate_zone(x, y, data, void_or_tile, adjusted_zones)

    if is_modded_pt2 and data.index >= 3 then
        if Math.random(1, 30000) == 1 then
            local world_p = Orient.to_world(p)
            local surface = data.surface
            if surface and surface.valid then
                if surface.count_entities_filtered(
                        {
                            name = { 'small-demolisher', 'medium-demolisher' },
                            area = { { world_p.x - 256, world_p.y - 256 }, { world_p.x + 256, world_p.y + 256 } },
                            limit = 1
                        }
                    ) == 0 then
                    local name = 'small-demolisher'
                    if data.index >= 5 then
                        if Math.random(1, 4) ~= 1 then
                            name = 'medium-demolisher'
                        end
                    end
                    data.entities[#data.entities + 1] = { name = name, position = p, force = 'enemy', collision = true }
                end
            end
        end
    end
end

local function collect_border_chart_area(data, position)
    local area = data.border_chart_area
    if area then
        area[1][1] = Math.min(area[1][1], position.x - 32)
        area[1][2] = Math.min(area[1][2], position.y - 32)
        area[2][1] = Math.max(area[2][1], position.x + 32)
        area[2][2] = Math.max(area[2][2], position.y + 32)
    else
        data.border_chart_area = { { position.x - 32, position.y - 32 }, { position.x + 32, position.y + 32 } }
    end
end

local function border_chunk(p, data)
    local entities = data.entities
    local decoratives = data.decoratives
    local tiles = data.tiles
    local surface = data.surface

    local pos = p
    local world_pos = Orient.to_world(pos)

    local past_wall
    if data.reversed then
        past_wall = pos.y <= Orient.spawn_len(-74) - 1
    else
        past_wall = pos.y >= Orient.spawn_len(74) + 1
    end
    if past_wall then
        local noise = seasonal_noise('cave_rivers_2', pos, data.seed, 0)
        local index = Math.floor(noise * 32) % 10 + 1
        local tile = surface.get_tile(world_pos)
        local starting_planet = Public.get_planet()
        if tile and tile.valid and tile.name ~= 'black-refined-concrete' then
            if starting_planet == 'fulgora' then
                tiles[#tiles + 1] = { name = start_fulgora_tiles[index], position = pos }
            elseif starting_planet == 'aquilo' then
                tiles[#tiles + 1] = { name = start_aquilo_tiles[index], position = pos }
            else
                tiles[#tiles + 1] = { name = start_vulcanus_tiles[index], position = pos }
            end
        end
    end

    if Math.random(1, Math.ceil(Math.abs(pos.y) + Math.abs(pos.y)) + 64) == 1 then
        entities[#entities + 1] = { name = trees[Math.random(1, #trees)], position = pos }
    end

    collect_border_chart_area(data, world_pos)

    -- local noise = seasonal_noise('cave_rivers_2', pos, data.seed, 0)
    -- local index = Math.floor(noise * 32) % 10 + 1
    -- local tile = surface.get_tile(world_pos)
    -- local starting_planet = Public.get_planet()
    -- if tile and tile.valid and tile.name ~= 'black-refined-concrete' then
    --     if starting_planet == 'fulgora' then
    --         tiles[#tiles + 1] = { name = start_fulgora_tiles[index], position = pos }
    --     elseif starting_planet == 'aquilo' then
    --         tiles[#tiles + 1] = { name = start_aquilo_tiles[index], position = pos }
    --     elseif starting_planet == 'vulcanus' then
    --         tiles[#tiles + 1] = { name = start_vulcanus_tiles[index], position = pos }
    --     elseif starting_planet == 'fortress' then
    --         index = Math.floor(noise * 32) % 6 + 1
    --         tiles[#tiles + 1] = { name = 'dirt-' .. index, position = pos }
    --     end
    -- end

    -- local corpse_raffle = Public.get('corpses_raffle')
    -- if Math.random(1, Math.ceil(Math.abs(pos.y) + Math.abs(pos.y)) + 164) == 1 then
    --     local corpse = corpse_raffle[Math.random(1, #corpse_raffle)]

    --     entities[#entities + 1] =
    --     {
    --         name = corpse,
    --         position = pos,
    --         force = 'neutral',
    --         corpse_expires = false
    --     }
    -- end

    -- local scrap_mineable_entities, scrap_mineable_entities_index = get_scrap_mineable_entities(p)

    if not is_out_of_map(world_pos) then
        -- if Math.random(1, Math.ceil(Math.abs(pos.y) + Math.abs(pos.y)) + 32) == 1 then
        --     entities[#entities + 1] =
        --     {
        --         name = scrap_mineable_entities[Math.random(1, scrap_mineable_entities_index)],
        --         position = pos,
        --         force = 'neutral'
        --     }
        -- end

        local distance = Math.abs(pos.y)
        local rock_span = 1 + Math.ceil(Math.max(0, 20 - distance / 2))
        if prototypes.decorative['rock-medium'] and Math.random(1, distance + 2) == 1 then
            decoratives[#decoratives + 1] =
            {
                name = 'rock-medium',
                position = pos,
                amount = Math.random(1, rock_span)
            }
        end
        if prototypes.decorative['rock-small'] and Math.random(1, distance + 2) == 1 then
            decoratives[#decoratives + 1] =
            {
                name = 'rock-small',
                position = pos,
                amount = Math.random(1, rock_span)
            }
        end
        if prototypes.decorative['rock-tiny'] and Math.random(1, distance + 2) == 1 then
            decoratives[#decoratives + 1] =
            {
                name = 'rock-tiny',
                position = pos,
                amount = Math.random(1, rock_span)
            }
        end
        if Math.random(1, Math.ceil(distance + distance) + 2) == 1 then
            entities[#entities + 1] = { name = rock_raffle[Math.random(1, size_of_rock_raffle)], position = pos }
        end
    end
end

local function biter_chunk(p, data)
    local surface = data.surface
    local entities = data.entities
    local tiles = data.tiles
    local pos = p
    local world_pos = Orient.to_world(pos)
    local tile_positions = {}

    tile_positions[#tile_positions + 1] = world_pos

    local disable_spawners =
    {
        callback = Public.deactivate_callback
    }
    local disable_worms =
    {
        callback = Public.active_not_destructible_callback
    }

    collect_border_chart_area(data, world_pos)

    if Math.random(1, 128) == 1 then
        local position = surface.find_non_colliding_position('biter-spawner', tile_positions[Math.random(1, #tile_positions)], 16, 2)
        if position then
            entities[#entities + 1] =
            {
                name = spawner_raffle[Math.random(1, #spawner_raffle)],
                position = Orient.to_logical(position),
                force = 'enemy',
                callback = disable_spawners
            }
        end
    end

    if Math.random(1, 128) == 1 then
        local position = surface.find_non_colliding_position('small-worm-turret', tile_positions[Math.random(1, #tile_positions)], 16, 2)
        if position then
            entities[#entities + 1] =
            {
                name = 'small-worm-turret',
                position = Orient.to_logical(position),
                force = 'enemy',
                callback = disable_worms
            }
        end
    end

    local noise = seasonal_noise('cave_rivers_2', pos, data.seed, 0)
    local index = Math.floor(noise * 32) % 10 + 1
    local tile = surface.get_tile(world_pos)
    local starting_planet = Public.get_planet()
    if tile and tile.valid and tile.name ~= 'black-refined-concrete' then
        if starting_planet == 'fulgora' then
            tiles[#tiles + 1] = { name = start_fulgora_tiles[index], position = pos }
        elseif starting_planet == 'aquilo' then
            tiles[#tiles + 1] = { name = start_aquilo_tiles[index], position = pos }
        elseif starting_planet == 'vulcanus' then
            tiles[#tiles + 1] = { name = start_vulcanus_tiles[index], position = pos }
        else
            tiles[#tiles + 1] = { name = start_vulcanus_tiles[index], position = pos }
        end
    end
end

local function out_of_map(p, data)
    local tiles = data.tiles
    tiles[#tiles + 1] = { name = out_of_map_tile, position = p }
end

-- local function get_decoratives()
--     local decoratives_generated = Public.get('decoratives_generated')
--     if decoratives_generated then
--         return decoratives_generated
--     end

--     local game_decoratives = prototypes.decorative
--     local dec_tbl = {}
--     local names = {}

--     for _, decorative in pairs(game_decoratives) do
--         names[#names + 1] = decorative.name
--     end

--     local taken = {}
--     while #dec_tbl < 3 and #names > 0 do
--         local idx = Math.random(#names)
--         local name = names[idx]
--         if not taken[name] then
--             table.insert(dec_tbl, name)
--             taken[name] = true
--         end
--     end

--     Public.set('decoratives_generated', dec_tbl)
--     return dec_tbl
-- end

function Public.heavy_functions(data)
    local top_y = Orient.chunk_progression(data.top_x, data.top_y)
    local surface = data.surface
    local starting_planet = Public.get_planet()
    if string.sub(surface.name, 0, #starting_planet) ~= starting_planet then
        return
    end

    local adjusted_zones = Public.get('adjusted_zones')
    data.reversed = adjusted_zones.reversed

    local world_p = data.position
    if is_out_of_map(world_p) then
        return out_of_map(Orient.to_logical(world_p), data)
    end

    data.position = Orient.to_logical(world_p)
    data.x = data.position.x
    data.y = data.position.y

    local p = data.position

    local pre_final_battle = Public.get('pre_final_battle')
    if pre_final_battle then
        local tiles = data.tiles
        tiles[#tiles + 1] = { name = out_of_map_tile, position = p }
        return
    end

    if adjusted_zones.disable_terrain then
        return
    end

    init_terrain(adjusted_zones)
    if not adjusted_zones.season then
        adjusted_zones.season = Public.get_stateful('season')
    end

    if not data.seed then
        data.seed = Public.get('random_seed')
    end

    if data.reversed then
        if top_y % zone_settings.zone_depth == 0 and top_y > 0 then
            Public.set('left_top', data.left_top)
            return wall(p, data, adjusted_zones)
        end

        if top_y > -0 then
            return process_bits(p, data, adjusted_zones)
        end

        if p.y < Orient.spawn_len(-130) then
            return out_of_map(p, data)
        end

        if top_y < Orient.spawn_len(-150) then
            return out_of_map(p, data)
        end

        if top_y < Orient.spawn_len(-100) then
            return biter_chunk(p, data)
        end

        if top_y <= -0 then
            return border_chunk(p, data)
        end
    else
        if top_y % zone_settings.zone_depth == 0 and top_y < 0 then
            Public.set('left_top', data.left_top)
            return wall(p, data, adjusted_zones)
        end
        if top_y < 0 then
            return process_bits(p, data, adjusted_zones)
        end

        if p.y > Orient.spawn_len(130) then
            return out_of_map(p, data)
        end

        if top_y > Orient.spawn_len(120) then
            return out_of_map(p, data)
        end

        if top_y > Orient.spawn_len(74) then
            return biter_chunk(p, data)
        end

        if top_y >= 0 then
            return border_chunk(p, data)
        end
    end
end

Event.add(
    defines.events.on_chunk_generated,
    function (e)
        local surface = e.surface
        local starting_planet = Public.get_planet()
        if string.sub(surface.name, 0, #starting_planet) ~= starting_planet then
            return
        end

        local adjusted_zones = Public.get('adjusted_zones')
        if adjusted_zones and adjusted_zones.disable_terrain then
            return
        end

        local area = e.area
        local left_top = area.left_top
        if not surface then
            return
        end
        if not surface.valid then
            return
        end

        local pre_final_battle = Public.get('pre_final_battle')
        if pre_final_battle then
            local tiles = {}
            for x = 0, 31 do
                for y = 0, 31 do
                    tiles[#tiles + 1] = { name = out_of_map_tile, position = { left_top.x + x, left_top.y + y } }
                end
            end
            surface.set_tiles(tiles, false)
            return
        end

        local horizontal = Orient.is_horizontal()
        local half_width = Orient.zone_width() / 2
        local first_lateral_tile = horizontal and left_top.y or left_top.x
        if first_lateral_tile < -half_width or first_lateral_tile + 31 >= half_width then
            local tiles = {}
            for x = left_top.x, left_top.x + 31 do
                if horizontal or x < -half_width or x >= half_width then
                    for y = left_top.y, left_top.y + 31 do
                        if not horizontal or y < -half_width or y >= half_width then
                            tiles[#tiles + 1] = { name = 'out-of-map', position = { x = x, y = y } }
                        end
                    end
                end
            end
            surface.set_tiles(tiles, true)
        end

        local winter_mode = Public.get('winter_mode')
        if winter_mode then
            rendering.draw_sprite(
                {
                    sprite = 'tile/snow-tile',
                    x_scale = 32,
                    y_scale = 32,
                    target = left_top,
                    surface = surface,
                    tint = { r = 0.6, g = 0.6, b = 0.6, a = 0.6 },
                    render_layer = 'above-tiles'
                }
            )
        end

        if adjusted_zones.reversed then
            if Orient.progression(left_top) == 128 and Orient.lateral(left_top) == -128 then
                local locomotive = Public.get('locomotive')
                if locomotive and locomotive.valid then
                    local position = locomotive.position
                    local a = Orient.offset(position, -5, 6)
                    local b = Orient.offset(position, 5, -10)
                    local area_1 = { { Math.min(a.x, b.x), Math.min(a.y, b.y) }, { Math.max(a.x, b.x), Math.max(a.y, b.y) } }
                    for _, entity in pairs(surface.find_entities_filtered({ area = area_1, type = 'simple-entity' })) do
                        entity.destroy()
                    end
                end
            end

            if Orient.progression(left_top) > 32 then
                game.forces.player.chart(surface, { { left_top.x, left_top.y }, { left_top.x + 31, left_top.y + 31 } })
            end
        else
            if Orient.progression(left_top) == -128 and Orient.lateral(left_top) == -128 then
                local locomotive = Public.get('locomotive')
                if locomotive and locomotive.valid then
                    local position = locomotive.position
                    local a = Orient.offset(position, -5, -6)
                    local b = Orient.offset(position, 5, 10)
                    local area_1 = { { Math.min(a.x, b.x), Math.min(a.y, b.y) }, { Math.max(a.x, b.x), Math.max(a.y, b.y) } }
                    for _, entity in pairs(surface.find_entities_filtered({ area = area_1, type = 'simple-entity' })) do
                        entity.destroy()
                    end
                end
            end

            if Orient.progression(left_top) < -32 then
                game.forces.player.chart(surface, { { left_top.x, left_top.y }, { left_top.x + 31, left_top.y + 31 } })
            end
        end
    end
)

return Public
