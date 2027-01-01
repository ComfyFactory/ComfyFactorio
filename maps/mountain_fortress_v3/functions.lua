local Event = require 'utils.event'
local Public = require 'maps.mountain_fortress_v3.table'
local Server = require 'utils.server'
local Task = require 'utils.task_token'
local Color = require 'utils.color_presets'
local ICW = require 'maps.mountain_fortress_v3.icw.main'
local Global = require 'utils.global'
local Alert = require 'utils.alert'
local WD = require 'modules.wave_defense.table'
local RPG = require 'modules.rpg.main'
local Collapse = require 'modules.collapse'
local Difficulty = require 'modules.difficulty_vote_by_amount'
local ICW_Func = require 'maps.mountain_fortress_v3.icw.functions'
local math2d = require 'math2d'
local Misc = require 'utils.commands.misc'
local Core = require 'utils.core'
local Beams = require 'modules.render_beam'
local Modifiers = require 'utils.player_modifiers'

local Session = require 'utils.datastore.session_data'
local ICMinimap = require 'maps.mountain_fortress_v3.ic.minimap'
local Score = require 'utils.gui.score'
local Gui = require 'utils.gui'
local FunctionColor = { r = 0.98, g = 0.66, b = 0.22 }
local Orient = require 'maps.mountain_fortress_v3.orientation'
local Math = require 'utils.math.math'

local remove_boost_movement_speed_on_respawn
local de = defines.events
local is_modded = Public.is_modded

local remove = table.remove
local magic_crafters_per_tick = 3
local magic_fluid_crafters_per_tick = 8
local tile_damage = 50

local notice_frame_name = Gui.uid_name()
local close_notice_frame_name = Gui.uid_name()

local spectator_tag = '[img=utility/create_ghost_on_entity_death_modifier_icon]'

local this =
{
    spectator_tags = {},
    power_sources = { index = 1 },
    refill_turrets = { index = 1 },
    magic_crafters = { index = 1 },
    magic_fluid_crafters = { index = 1 },
    art_table = { index = 1 },
    editor_mode = {},
    techs = {},
    limit_types = {},
    starting_items =
    {
        ['pistol'] =
        {
            count = 1
        },
        ['firearm-magazine'] =
        {
            count = 16
        },
        ['rail'] =
        {
            count = 16
        },
        ['wood'] =
        {
            count = 16
        },
        ['explosives'] =
        {
            count = 32
        }
    }
}

local disabled_ents =
{
    ['rail-support'] = true,
    ['rail-ramp'] = true,
    ['railgun-turret'] = false,
}

local random_respawn_messages =
{
    'mtn_v3_map.respawn_1',
    'mtn_v3_map.respawn_2',
    'mtn_v3_map.respawn_3',
    'mtn_v3_map.respawn_4',
    'mtn_v3_map.respawn_5',
    'mtn_v3_map.respawn_6',
    'mtn_v3_map.respawn_7'
}

local health_values =
{
    '0.35',
    '0.40',
    '0.45',
    '0.50',
    '0.55',
    '0.60',
    '0.65',
    '0.70',
    '0.75',
    '0.80',
    '0.85',
    '0.90',
    '0.95',
    '1'
}

Global.register(
    this,
    function (t)
        this = t
    end
)

local quality_rank =
{
    ['quality-module'] =
    {
        'uncommon',
        'rare',
    },
    ['epic-quality'] =
    {
        'epic',
    },
    ['legendary-quality'] =
    {
        'legendary',
    }
}

local artillery_target_entities =
{
    'character',
    'tank',
    'car',
    'radar',
    'lab',
    'stone-furnace',
    'locomotive',
    'cargo-wagon',
    'fluid-wagon',
    'artillery-wagon',
    'artillery-turret',
    'laser-turret',
    'gun-turret',
    'flamethrower-turret',
    'rocket-silo',
    'spidertron'
}

local fishy_callback_token =
    Task.register(
        function (event)
            local entity = event.entity
            if not entity or not entity.valid then
                return
            end
            if entity.type ~= 'item-entity' then
                return
            end
            local fishy_baits = Public.get('fishy_baits')
            if entity.stack and entity.stack.name == 'cooked-fish' then
                local fish_nom_cooldown = WD.get('fish_nom_cooldown') or 0
                local fish_alert_cooldown = WD.get('fish_alert_cooldown') or 0

                if game.tick >= fish_nom_cooldown then
                    WD.set('fish_nom_cooldown', game.tick + 400)
                    local threat = WD.get('threat')
                    WD.set('threat', threat + 100)
                    fishy_baits['cooked_fish'] = fishy_baits['cooked_fish'] and fishy_baits['cooked_fish'] + 1 or 1

                    if game.tick >= fish_alert_cooldown then
                        WD.set('fish_alert_cooldown', game.tick + 4000)
                        local msg = { 'mtn_v3_map.cooked_fish_threat' }
                        Alert.alert_all_players(60, msg, nil, nil, nil, 'global')
                    end
                end
            end
            if entity.stack and entity.stack.name == 'grilled-fish' then
                local fish_nom_cooldown = WD.get('fish_nom_cooldown') or 0
                local fish_alert_cooldown = WD.get('fish_alert_cooldown') or 0

                if game.tick >= fish_nom_cooldown then
                    WD.set('fish_nom_cooldown', game.tick + 50) -- 50 ticks = 2.5 seconds, decreased from 400 ticks = 20 seconds
                    local threat = WD.get('threat')
                    WD.set('threat', threat + 200)
                    fishy_baits['grilled_fish'] = fishy_baits['grilled_fish'] and fishy_baits['grilled_fish'] + 1 or 1

                    if game.tick >= fish_alert_cooldown then
                        WD.set('fish_alert_cooldown', game.tick + 4000)
                        local msg = { 'mtn_v3_map.grilled_fish_threat' }
                        Alert.alert_all_players(60, msg, nil, nil, nil, 'global')
                    end
                end
            end
        end
    )

local surface_validation_token =
    Task.register(
        function (event)
            local player_index = event.player_index
            local player = game.get_player(player_index)
            if not player or not player.valid then
                return
            end

            if not Orient.is_interior(player.physical_position) then
                return true
            else
                return false
            end
        end
    )

local exit_editor_mode_token =
    Task.register(
        function (event)
            local player_index = event.player_index
            this.editor_mode[player_index] = nil
        end
    )

local custom_surface_funcs_token =
    Task.register(
        function ()
            local active_surface_index = Public.get('active_surface_index')
            if not active_surface_index then return end
            local surface = game.get_surface(active_surface_index)
            if not (surface and surface.valid) then
                return
            end

            if not Public.is_modded_pt2 then
                return
            end

            if surface.name == 'fortress' then
                local entities = surface.find_entities_filtered { name = artillery_target_entities, force = 'player' }
                if #entities == 0 then
                    return
                end

                local entity = entities[Math.random(#entities)]
                if entity and entity.valid then
                    local position = { x = entity.position.x + Math.random(-120, 120), y = entity.position.y + Math.random(-120, 120) }
                    surface.create_entity({ name = 'lightning', position = position, force = 'enemy' })
                end
            end
        end
    )

local function debug_str(msg)
    local debug = Public.get('debug')
    if not debug then
        return
    end
    Server.output_script_data('Mtn: ' .. msg)
end

local function draw_notice_frame(player)
    if not this.show_wip then
        return
    end

    local main_frame, inside_table = Gui.add_main_frame_with_toolbar(player, 'screen', notice_frame_name, nil, close_notice_frame_name, 'Notice', true, 2)

    if not main_frame or not inside_table then
        return
    end


    local main_frame_style = main_frame.style
    main_frame_style.width = 600
    main_frame.auto_center = true

    local content_flow = inside_table.add { type = 'flow', direction = 'horizontal' }
    content_flow.style.top_padding = 16
    content_flow.style.bottom_padding = 16
    content_flow.style.left_padding = 24
    content_flow.style.right_padding = 24
    content_flow.style.horizontally_stretchable = false

    local sprite_flow = content_flow.add { type = 'flow' }
    sprite_flow.style.vertical_align = 'center'
    sprite_flow.style.vertically_stretchable = false

    sprite_flow.add { type = 'sprite', sprite = 'utility/warning_icon' }

    local label_flow = content_flow.add { type = 'flow' }
    label_flow.style.horizontal_align = 'left'
    label_flow.style.top_padding = 10
    label_flow.style.left_padding = 24

    local info_message = '[font=heading-1]Work in progress - balance not guaranteed[/font]\n\nPlease note that this experience is a work in progress, and the gameplay balance may vary significantly.\nSome features are still being fine-tuned, so expect occasional bugs or unbalanced elements.\nPlease post your feedbacks in #mount-fortress.\n\nEnjoy and explore, but proceed with caution! ☺\n\n/Gerkiz'

    label_flow.style.horizontally_stretchable = false
    local label = label_flow.add { type = 'label', caption = info_message }
    label.style.single_line = false
    label.style.font = 'heading-2'

    player.opened = main_frame
end

local function show_text(msg, pos, surface, player)
    surface.create_entity(
        {
            name = 'compi-speech-bubble',
            position = pos,
            text = msg,
            source = player.character,
            lifetime = 30
        })
end

local function fast_remove(tbl, index)
    local count = #tbl
    if index > count then
        return
    elseif index < count then
        tbl[index] = tbl[count]
    end

    tbl[count] = nil
end

local pause_waves_custom_callback_token =
    Task.register(
        function (event)
            local final_battle = Public.get('final_battle')
            if final_battle then
                return
            end

            local wave_number = WD.get_wave()
            if wave_number >= 200 then
                Collapse.start_now(event.start, not event.start)
                local message = event.start and { 'mtn_v3_map.collapse_resumed' } or { 'mtn_v3_map.collapse_stopped' }
                Alert.alert_all_players(30, message, nil, 'achievement/tech-maniac', 0.6, 'global')
            end
        end
    )

local magicka_custom_callback_token =
    Task.register(
        function (event)
            if not event then
                return
            end

            local player = event.player
            if not player or not player.valid then
                return
            end

            local mc_rewards = Public.get('mc_rewards')
            if not mc_rewards or not mc_rewards.active_boosts then
                return
            end

            local rpg_t = event.rpg_t
            if not rpg_t then
                return
            end

            if rpg_t.magicka < 10 then
                rpg_t.magicka = 10
            end

            if mc_rewards.active_boosts.lucky then
                if not rpg_t.previous_magicka then
                    rpg_t.previous_magicka = rpg_t.magicka
                    rpg_t.magicka = rpg_t.magicka + 100
                end
            else
                if rpg_t.previous_magicka then
                    rpg_t.magicka = rpg_t.magicka - 100
                    if rpg_t.magicka < 10 then
                        rpg_t.magicka = 10
                    end
                    rpg_t.previous_magicka = nil
                end
            end
        end
    )

local x_marks_the_spot_custom_callback_token =
    Task.register(
        function (event)
            local player = game.get_player(event.player_index)
            if not player or not player.valid then
                return
            end

            Public.changed_surface(player)
        end
    )

local function do_refill_turrets()
    local refill_turrets = this.refill_turrets
    local index = refill_turrets.index

    if index > #refill_turrets then
        refill_turrets.index = 1
        return
    end

    local turret_data = refill_turrets[index]
    local turret = turret_data.turret

    if not turret.valid then
        fast_remove(refill_turrets, index)
        return
    end

    refill_turrets.index = index + 1

    local data = turret_data.data
    if data.liquid then
        turret.set_fluid(1, data)
    elseif data then
        turret.insert(data)
    end
end

local function do_magic_crafters()
    local magic_crafters = this.magic_crafters
    local limit = #magic_crafters
    if limit == 0 then
        return
    end

    local index = magic_crafters.index

    for _ = 1, magic_crafters_per_tick do
        if index > limit then
            index = 1
        end

        local data = magic_crafters[index]

        local entity = data.entity
        if not entity.valid then
            fast_remove(magic_crafters, index)
            limit = limit - 1
            if limit == 0 then
                return
            end
        else
            index = index + 1

            local tick = game.tick
            local last_tick = data.last_tick
            local rate = data.rate

            local count = (tick - last_tick) * rate

            local fcount = Math.floor(count)

            if fcount > 1 then
                fcount = 1
            end

            if fcount > 0 then
                if entity.get_output_inventory().can_insert({ name = data.item, count = fcount, quality = data.quality }) then
                    entity.get_output_inventory().insert { name = data.item, count = fcount, quality = data.quality }
                    entity.products_finished = entity.products_finished + fcount
                    data.last_tick = Math.round(tick - (count - fcount) / rate)
                end
            end
        end
    end

    magic_crafters.index = index
end

local function do_magic_fluid_crafters()
    local magic_fluid_crafters = this.magic_fluid_crafters
    local limit = #magic_fluid_crafters

    if limit == 0 then
        return
    end

    local index = magic_fluid_crafters.index

    for _ = 1, magic_fluid_crafters_per_tick do
        if index > limit then
            index = 1
        end

        local data = magic_fluid_crafters[index]

        local entity = data.entity
        if not entity.valid then
            fast_remove(magic_fluid_crafters, index)
            limit = limit - 1
            if limit == 0 then
                return
            end
        else
            index = index + 1

            local tick = game.tick
            local last_tick = data.last_tick
            local rate = data.rate

            local count = (tick - last_tick) * rate

            local fcount = Math.floor(count)

            if fcount > 0 then
                local fluidbox_index = data.fluidbox_index

                local fluid = entity.get_fluid(fluidbox_index)
                local amount = (fluid and fluid.amount or 0) + fcount
                entity.set_fluid(fluidbox_index, { name = (fluid and fluid.name) or data.item, amount = amount, temperature = fluid and fluid.temperature })

                entity.products_finished = entity.products_finished + fcount

                data.last_tick = tick - (count - fcount) / rate
            end
        end
    end

    magic_fluid_crafters.index = index
end

local artillery_target_callback =
    Task.register(
        function (data)
            local position = data.position
            local entity = data.entity
            local index = data.index

            local art_table = this.art_table
            local outpost = art_table[index]
            if not outpost then
                return
            end

            if not entity.valid then
                outpost.last_fire_tick = 0
                return
            end

            local tx, ty = position.x, position.y
            local fired_at_target = false

            local pos = entity.position
            local x, y = pos.x, pos.y
            local dx, dy = tx - x, ty - y
            local d = dx * dx + dy * dy
            if d >= 1024 and d <= 441398 then -- 704 in depth~
                if entity.name == 'character' then
                    entity.surface.create_entity
                    {
                        name = 'artillery-projectile',
                        position = position,
                        target = entity,
                        force = 'enemy',
                        speed = 1.5
                    }
                    fired_at_target = true
                elseif entity.name ~= 'character' then
                    entity.surface.create_entity
                    {
                        name = 'rocket',
                        position = position,
                        target = entity,
                        force = 'enemy',
                        speed = 1.5
                    }
                    fired_at_target = true
                end
            end

            if not fired_at_target then
                outpost.last_fire_tick = 0
            end
        end
    )

local function do_beams_away()
    local wave_number = WD.get_wave()
    local orbital_strikes = Public.get('orbital_strikes')
    if not orbital_strikes or not orbital_strikes.enabled then
        return
    end

    if wave_number > 500 then
        local difficulty_index = Difficulty.get('index')
        local wave_nth = 9999
        if difficulty_index == 1 then
            wave_nth = 500
        elseif difficulty_index == 2 then
            wave_nth = 250
        elseif difficulty_index == 3 then
            wave_nth = 100
        end

        if wave_number % wave_nth == 0 then
            local active_surface_index = Public.get('active_surface_index')
            local surface = game.get_surface(active_surface_index)

            if not orbital_strikes[wave_number] then
                orbital_strikes[wave_number] = true
                Beams.new_beam_delayed(surface, Math.random(500, 3000))
            end
        end
    end
end

local function do_clear_enemy_spawners()
    local tick = game.tick
    if tick % 500 ~= 0 then
        return
    end

    local enemy_spawners = Public.get('enemy_spawners')
    if not enemy_spawners or not enemy_spawners.enabled then
        return
    end

    for unit_number, spawner in pairs(enemy_spawners.spawners) do
        local entity = spawner.entity

        if entity and entity.valid then
            entity.health = entity.health - 15
            entity.surface.create_entity({ name = 'blood-explosion-small', position = entity.position })
            if entity.health <= 1 then
                entity.die('enemy')
                enemy_spawners.spawners[unit_number] = nil
            end
        else
            enemy_spawners.spawners[unit_number] = nil
        end
    end
end

local function do_clear_rocks_slowly()
    local rocks_to_remove = Public.get('rocks_to_remove')
    if not rocks_to_remove or not next(rocks_to_remove) then
        return
    end

    local batch_size = 300
    local collection = Public.get_stateful('collection')
    local deadline = collection and collection.gather_time_timer
    if deadline then
        local ticks_left = Math.max(35, deadline - 600 - game.tick)
        batch_size = Math.clamp(Math.ceil(#rocks_to_remove * 35 / ticks_left), 300, 5000)
    end

    local chunks = {}
    for _ = 1, Math.min(#rocks_to_remove, batch_size) do
        local entity = table.remove(rocks_to_remove, #rocks_to_remove)

        if entity and entity.valid then
            local position = entity.position
            for x = Math.floor((position.x - 2) / 32), Math.floor((position.x + 2) / 32) do
                for y = Math.floor((position.y - 2) / 32), Math.floor((position.y + 2) / 32) do
                    chunks[x .. ':' .. y] = { x = x, y = y }
                end
            end
            entity.destroy()
        end
    end

    local active_surface_index = Public.get('active_surface_index')
    local surface = game.get_surface(active_surface_index)
    if not (surface and surface.valid) then
        return
    end

    local force = game.forces.player
    for _, chunk in pairs(chunks) do
        if force.is_chunk_charted(surface, chunk) then
            local x, y = chunk.x * 32, chunk.y * 32
            force.chart(surface, { { x, y }, { x + 1, y + 1 } })
        end
    end
end

local function do_replace_tiles_slowly()
    local active_surface_index = Public.get('active_surface_index')
    if not active_surface_index then return end
    local surface = game.get_surface(active_surface_index)
    if not (surface and surface.valid) then
        return
    end

    local tiles_to_replace = Public.get('tiles_to_replace')
    if not tiles_to_replace or not next(tiles_to_replace) then
        return
    end

    for _ = 1, 1000 do
        local tile = table.remove(tiles_to_replace, #tiles_to_replace)
        if tile and tile.valid then
            surface.set_tiles({ { name = 'water-shallow', position = tile.position } }, true)
        end
    end
end


local function do_custom_surface_funcs()
    if not Public.get('do_custom_surface_funcs') then
        return
    end

    Task.set_timeout_in_ticks(30, custom_surface_funcs_token)
end

local function do_season_fix()
    local active_surface_index = Public.get('active_surface_index')
    local surface = game.surfaces[active_surface_index]
    if not (surface and surface.valid) then
        return
    end

    local current_season = Public.get('current_season')

    if current_season and current_season.valid then
        current_season.destroy()
    end

    local welcome_target = Orient.world(0, 10)
    local season_dy = 4
    if Public.get('soft_reset_counter') then
        season_dy = 6
    end

    Public.set(
        'current_season',
        rendering.draw_text
        {
            text = { 'mtn_v3_map.season', Public.get_stateful('season') },
            surface = surface,
            target = { x = welcome_target.x, y = welcome_target.y + season_dy },
            color = { r = 0.98, g = 0.77, b = 0.22 },
            scale = 3,
            font = 'heading-1',
            alignment = 'center',
            scale_with_zoom = false
        }
    )
end

local do_season_fix_token = Task.register(do_season_fix)

local elements = { "piercing", "acid", "explosive", "poison", "fire" }

local enemy_unit_types =
{
    biter =
    {
        small = { t1 = { 1, 100 }, t2 = { 100, 250 }, t3 = { 250, 300 } },
        medium = { t1 = { 100, 300 }, t2 = { 300, 350 }, t3 = { 350, 400 } },
        big = { t1 = { 300, 550 }, t2 = { 550, 600 }, t3 = { 600, 800 } },
        behemoth = { t1 = { 600, 900 }, t2 = { 900, 1000 }, t3 = { 1000, 1400 } },
    },

    spitter =
    {
        small = { t1 = { 1, 100 }, t2 = { 100, 250 }, t3 = { 250, 300 } },
        medium = { t1 = { 100, 300 }, t2 = { 300, 350 }, t3 = { 350, 400 } },
        big = { t1 = { 300, 550 }, t2 = { 550, 600 }, t3 = { 600, 800 } },
        behemoth = { t1 = { 600, 900 }, t2 = { 900, 1000 }, t3 = { 1000, 1400 } },
    },

    space_age =
    {
        wriggler =
        {
            small = { t1 = { 1, 100 }, t2 = { 50, 300 } },
            medium = { t1 = { 150, 450 }, t2 = { 450, 550 } },
            big = { t1 = { 400, 600 } }
        },
        strafer =
        {
            small = { t1 = { 200, 750 } },
            medium = { t1 = { 750, 900 } },
            big = { t1 = { 900, 1050 } }
        },
        stomper =
        {
            small = { t1 = { 600, 1100 } },
            medium = { t1 = { 1100, 1200 } },
            big = { t1 = { 1200, 1300 } }
        }
    },

    boss =
    {
        biter =
        {
            t1 = { 200, 900 },
            t2 = { 900, 1000 },
            t3 = { 1000, 1100 },
            t4 = { 1100, 1200 },
            t5 = { 1200, 1300 },
            t6 = { 1300, 1400 },
            t7 = { 1400, 1500 }
        },
        spitter =
        {
            t1 = { 200, 900 },
            t2 = { 900, 1000 },
            t3 = { 1000, 1100 },
            t4 = { 1100, 1200 },
            t5 = { 1200, 1300 },
            t6 = { 1300, 1400 },
            t7 = { 1400, 1500 }
        },
        -- demolisher =
        -- {
        --     small = { t1 = { 1300, 1600 } },
        --     medium = { t1 = { 1600, 1700 } },
        --     big = { t1 = { 1700, 1800 } }
        -- }
    }
}


local function level_weight(level, min, max, multiplier)
    if not min or not max or min >= max then
        return 0
    end
    if level < min then
        return 0
    end

    if level >= max then
        return Math.round((max - min) * (multiplier or 2.75), 6)
    end

    local progress = (level - min) / (max - min)
    local eased = progress ^ 1.25
    return Math.round(eased * (max - min) * (multiplier or 2.75), 6)
end


local function fill_raffles(level)
    level = Math.max(level, 2)
    local raffles =
    {
        biter_raffle = {},
        spitter_raffle = {},
        boss_raffle = {}
    }

    local function add_weight(raffle, name, weight)
        if weight > 0 and prototypes.entity[name] then
            raffle[name] = (raffle[name] or 0) + weight
        end
    end

    local current_planet = Public.get_stateful_settings('current_planet')
    local excluded_families = {}

    if current_planet == "gleba" then
        excluded_families.biter = true
    end


    for family, groups in pairs(enemy_unit_types) do
        if excluded_families[family] then
            goto skip_family
        end

        if family == "boss" then
            for boss_kind, tiers in pairs(groups) do
                for tier, range in pairs(tiers) do
                    for _, element in ipairs(elements) do
                        local weight = level_weight(level, range[1], range[2], 2.75)
                        local name = string.format("mtn-addon-boss-%s-%s-%s", element, boss_kind, tier)
                        add_weight(raffles.boss_raffle, name, weight)
                    end
                end
            end
        elseif family == "space_age" then
            if Public.is_modded_pt2 then
                for type_name, sizes in pairs(groups) do
                    for size, tiers in pairs(sizes) do
                        local tier_names = {}
                        for tier in pairs(tiers) do
                            tier_names[#tier_names + 1] = tier
                        end
                        table.sort(tier_names)
                        for _, tier in ipairs(tier_names) do
                            local range = tiers[tier]
                            local weight = level_weight(level, range[1], range[2], 2.75)
                            local proto_name = string.format("%s-%s-pentapod", size, type_name)
                            if type_name == "demolisher" then
                                proto_name = string.format("%s-%s", size, type_name)
                            end
                            add_weight(raffles.biter_raffle, proto_name, weight)
                        end
                    end
                end
            end
        else
            for size, tiers in pairs(groups) do
                for tier, range in pairs(tiers) do
                    for _, element in ipairs(elements) do
                        local weight = level_weight(level, range[1], range[2], 2.75)
                        local name = string.format("mtn-addon-%s-%s-%s-%s", size, element, family, tier)
                        add_weight(raffles[family .. "_raffle"], name, weight)
                    end
                end
            end
        end
        ::skip_family::
    end


    if not excluded_families.biter then
        local armored_weights =
        {
            small = level_weight(level, 1, 300, 2.75),
            medium = level_weight(level, 100, 400, 2.75),
            big = level_weight(level, 300, 800, 2.75),
            behemoth = level_weight(level, 600, 1400, 2.75)
        }
        for size, weight in pairs(armored_weights) do
            local name = string.format('mtn-addon-%s-armored-biter', size)
            add_weight(raffles.biter_raffle, name, weight)
        end
        local flanker_weights =
        {
            small = level_weight(level, 1, 300, 2.75),
            medium = level_weight(level, 100, 400, 2.75),
            big = level_weight(level, 300, 800, 2.75)
        }
        for size, weight in pairs(flanker_weights) do
            local name = string.format('mtn-addon-%s-flanker-biter', size)
            add_weight(raffles.biter_raffle, name, weight)
        end
    end

    return raffles
end


local set_unit_raffle_token =
    Task.register(function (event)
        local level = Math.max(event.level, 0)
        local raffles

        if not is_modded then
            raffles =
            {
                biter_raffle =
                {
                    ['small-biter'] = Math.round(1000 - level * 1.75, 6),
                    ['medium-biter'] = Math.round(level, 6),
                },
                spitter_raffle =
                {
                    ['small-spitter'] = Math.round(1000 - level * 1.75, 6),
                    ['medium-spitter'] = Math.round(level, 6),
                }
            }

            if level > 500 then
                raffles.biter_raffle['big-biter'] = Math.round((level - 500) * 2, 6)
                raffles.spitter_raffle['big-spitter'] = Math.round((level - 500) * 2, 6)
            end

            if level > 800 then
                raffles.biter_raffle['behemoth-biter'] = Math.round((level - 800) * 2.75, 6)
                raffles.spitter_raffle['behemoth-spitter'] = Math.round((level - 800) * 2.75, 6)
            end
        else
            raffles = fill_raffles(level)

            raffles.biter_raffle = raffles.biter_raffle or {}
            raffles.spitter_raffle = raffles.spitter_raffle or {}
            raffles.boss_raffle = raffles.boss_raffle or {}
        end

        for _, tbl in pairs(raffles) do
            for k, v in pairs(tbl) do
                if not v or v <= 0 then
                    tbl[k] = nil
                end
            end
        end

        for k, v in pairs(raffles) do
            WD.set(k, v)
        end
    end)


local set_worm_raffle_token =
    Task.register(function (event)
        local level = Math.min(Math.max(event.level, 0), 1000)
        local worm_raffle = {}
        local tiers =
        {
            { 'small', Math.round(1000 - level * 1.75, 6) },
            { 'medium', Math.round(level <= 500 and level or 1000 - level, 6) },
            { 'big', Math.round(Math.max(level - 500, 0) * 2, 6) },
            { 'behemoth', Math.round(Math.max(level - 800, 0) * 3, 6) }
        }
        local worm_elements = { 'explosive', 'fire', 'piercing', 'poison', 'electric' }

        for _, tier in ipairs(tiers) do
            local size, weight = tier[1], tier[2]
            if weight > 0 then
                local names = {}
                local name = size .. '-worm-turret'
                if prototypes.entity[name] then
                    names[#names + 1] = name
                end
                if is_modded then
                    local custom_size = size == 'behemoth' and 'big' or size
                    if size ~= 'big' then
                        for _, element in ipairs(worm_elements) do
                            name = 'mtn-addon-' .. custom_size .. '-' .. element .. '-worm-turret'
                            if prototypes.entity[name] then
                                names[#names + 1] = name
                            end
                        end
                    end
                end
                for _, variant in ipairs(names) do
                    worm_raffle[variant] = weight / #names
                end
            end
        end
        WD.set('worm_raffle', worm_raffle)
    end)

local artillery_outpost_radius = 32

local function do_artillery_turrets_targets()
    local art_table = this.art_table
    local index = art_table.index

    if index > #art_table then
        art_table.index = 1
        return
    end

    art_table.index = index + 1

    local outpost = art_table[index]

    local now = game.tick
    if now - outpost.last_fire_tick < 480 then
        return
    end

    local turrets = outpost.artillery_turrets
    for i = #turrets, 1, -1 do
        local turret = turrets[i]
        if not turret.valid then
            fast_remove(turrets, i)
        end
    end

    local count = #turrets
    if count == 0 then
        fast_remove(art_table, index)
        return
    end

    local turret = turrets[1]
    local area = outpost.artillery_area
    local surface = turret.surface

    local entities = surface.find_entities_filtered { area = area, name = artillery_target_entities, force = 'player' }

    if #entities == 0 then
        return
    end

    local position = turret.position

    outpost.last_fire_tick = now

    for i = 1, count do
        local entity = entities[Math.random(#entities)]
        if entity and entity.valid then
            local data = { position = position, entity = entity, index = index }
            Task.set_timeout_in_ticks(i * 60, artillery_target_callback, data)
        end
    end
end

local function add_magic_crafter_output(entity, output, distance, quality)
    local magic_fluid_crafters = this.magic_fluid_crafters
    local magic_crafters = this.magic_crafters
    local rate = output.min_rate + output.distance_factor * distance

    local fluidbox_index = output.fluidbox_index
    local data =
    {
        entity = entity,
        quality = quality,
        last_tick = game.tick,
        base_rate = Math.round(rate, 8),
        rate = Math.round(rate, 8),
        item = output.item,
        fluidbox_index = fluidbox_index
    }

    if fluidbox_index then
        magic_fluid_crafters[#magic_fluid_crafters + 1] = data
    else
        magic_crafters[#magic_crafters + 1] = data
    end
end

Public.deactivate_callback =
    Task.register(
        function (entity)
            if entity and entity.valid then
                entity.disabled_by_script = true
                entity.operable = false
                entity.destructible = false
            end
        end
    )

Public.neutral_force =
    Task.register(
        function (entity)
            if entity and entity.valid then
                entity.force = 'neutral'
            end
        end
    )

Public.enemy_force =
    Task.register(
        function (entity)
            if entity and entity.valid then
                entity.force = 'enemy'
            end
        end
    )

Public.active_not_destructible_callback =
    Task.register(
        function (entity)
            if entity and entity.valid then
                entity.disabled_by_script = false
                entity.operable = false
                entity.destructible = false
            end
        end
    )

Public.disable_minable_callback =
    Task.register(
        function (entity)
            if entity and entity.valid then
                entity.minable_flag = false
            end
        end
    )

Public.disable_minable_and_ICW_callback =
    Task.register(
        function (entity)
            if entity and entity.valid then
                local wagons_in_the_wild = Public.get('wagons_in_the_wild')
                entity.minable_flag = false
                entity.destructible = false
                ICW.register_wagon(entity, true)

                wagons_in_the_wild[entity.unit_number] = entity
            end
        end
    )

Public.remove_colliding_entities_callback =
    Task.register(
        function (data)
            local entity = data.entity

            if not (entity and entity.valid) then
                return
            end

            local surface = entity.surface
            local position = entity.position
            local radius = data.radius or 6

            local entities = surface.find_entities_filtered { position = position, radius = radius, type = data.type or 'simple-entity' }
            for _, e in pairs(entities) do
                if e ~= entity and e.valid then
                    e.destroy()
                end
            end
        end
    )

Public.disable_destructible_callback =
    Task.register(
        function (entity)
            if entity and entity.valid then
                entity.destructible = false
                entity.minable_flag = false
            end
        end
    )
Public.disable_active_callback =
    Task.register(
        function (entity)
            if entity and entity.valid then
                entity.disabled_by_script = true
            end
        end
    )

local disable_active_callback = Public.disable_active_callback

Public.refill_turret_callback =
    Task.register(
        function (turret, data)
            local refill_turrets = this.refill_turrets
            local callback_data = data.callback_data
            turret.direction = 3

            refill_turrets[#refill_turrets + 1] = { turret = turret, data = callback_data }
        end
    )

Public.refill_artillery_turret_callback =
    Task.register(
        function (turret, data)
            local refill_turrets = this.refill_turrets
            local art_table = this.art_table

            turret.disabled_by_script = true
            turret.direction = 3

            refill_turrets[#refill_turrets + 1] = { turret = turret, data = data.callback_data }

            local artillery_data
            for _, outpost in ipairs(art_table) do
                for _, other in pairs(outpost.artillery_turrets) do
                    if other.valid and other.surface == turret.surface and math2d.position.distance(other.position, turret.position) <= artillery_outpost_radius then
                        artillery_data = outpost
                        break
                    end
                end
                if artillery_data then
                    break
                end
            end
            artillery_data = artillery_data or {}

            local artillery_turrets = artillery_data.artillery_turrets
            if not artillery_turrets then
                artillery_turrets = {}
                artillery_data.artillery_turrets = artillery_turrets

                local pos = turret.position
                local x, y = Orient.lateral(pos), Orient.progression(pos)
                local adjusted_zones = Public.get('adjusted_zones')
                if adjusted_zones.reversed then
                    artillery_data.artillery_area = Orient.aabb(x - 112, y - 212, x + 112, y)
                else
                    artillery_data.artillery_area = Orient.aabb(x - 112, y, x + 112, y + 212)
                end
                artillery_data.last_fire_tick = 0

                art_table[#art_table + 1] = artillery_data
            end

            artillery_turrets[#artillery_turrets + 1] = turret
        end
    )

Public.refill_liquid_turret_callback =
    Task.register(
        function (turret, data)
            local refill_turrets = this.refill_turrets
            local callback_data = data.callback_data
            callback_data.liquid = true

            refill_turrets[#refill_turrets + 1] = { turret = turret, data = callback_data }
        end
    )

Public.power_source_callback =
    Task.register(
        function (turret)
            local power_sources = this.power_sources
            power_sources[#power_sources + 1] = turret
        end
    )



Public.magic_item_crafting_callback =
    Task.register(
        function (entity, data)
            local callback_data = data.callback_data
            if not (entity and entity.valid) then
                return
            end

            entity.minable_flag = false
            entity.destructible = false
            entity.operable = false

            local force = game.forces.player

            local tech = callback_data.tech
            if callback_data.testing == nil then
                if tech then
                    if not force.technologies[tech].researched then
                        entity.destroy()
                        return
                    end
                end
            end

            local quality_buildings = Public.get_stateful('quality_buildings')
            local quality = 'normal'

            if Math.random(1, 32) == 1 then
                quality = quality_buildings or 'normal'
            end

            -- if not Public.has_correct_quality_unlocked(quality) then
            --     quality = 'normal'
            -- end


            local recipe = callback_data.recipe
            local fluid = callback_data.fluid
            if recipe then
                if fluid then
                    entity.set_recipe(recipe, 'normal')
                else
                    entity.set_recipe(recipe, quality)
                end
            else
                local furance_item = callback_data.furance_item
                if furance_item then
                    local item_stack = { name = furance_item, count = 1, quality = quality }
                    local inv = entity.get_inventory(defines.inventory.crafter_output)
                    inv.insert(item_stack)
                end
            end

            local p = entity.position
            local x, y = p.x, p.y
            local distance = Math.sqrt(x * x + y * y)

            local output = callback_data.output
            if #output == 0 then
                add_magic_crafter_output(entity, output, distance, quality)
            else
                for i = 1, #output do
                    local o = output[i]
                    add_magic_crafter_output(entity, o, distance, quality)
                end
            end

            if not callback_data.keep_active then
                Task.set_timeout_in_ticks(2, disable_active_callback, entity) -- causes problems with refineries.
            end
        end
    )

Public.magic_item_crafting_callback_weighted =
    Task.register(
        function (entity, data)
            local callback_data = data.callback_data
            if not (entity and entity.valid) then
                return
            end

            local weights = callback_data.weights
            local loot = callback_data.loot
            local destructible = callback_data.destructible

            if not destructible then
                entity.destructible = false
            end

            entity.minable_flag = false
            entity.operable = false

            local p = entity.position

            local i = Math.random() * weights.total

            local index = table.binary_search(weights, i)
            if (index < 0) then
                index = bit32.bnot(index)
            end

            local stack = loot[index].stack
            if not stack then
                return
            end

            local force = game.forces.player
            local tech = stack.tech
            if stack.testing == nil then
                if tech then
                    if force.technologies[tech] then
                        if not force.technologies[tech].researched then
                            entity.destroy()
                            return
                        end
                    end
                end
            end

            local quality_buildings = Public.get_stateful('quality_buildings')
            local quality = 'normal'

            if Math.random(1, 32) == 1 then
                quality = quality_buildings or 'normal'
            end

            -- if not Public.has_correct_quality_unlocked(quality) then
            --     quality = 'normal'
            -- end

            local recipe = stack.recipe
            local fluid = stack.fluid
            if recipe then
                if fluid then
                    entity.set_recipe(recipe, 'normal')
                else
                    entity.set_recipe(recipe, quality)
                end
            else
                local furance_item = stack.furance_item
                if furance_item then
                    local item_stack = { name = furance_item, count = 1, quality = quality }
                    local inv = entity.get_inventory(defines.inventory.crafter_output)
                    inv.insert(item_stack)
                end
            end

            local x, y = p.x, p.y
            local distance = Math.sqrt(x * x + y * y)

            local output = stack.output
            if #output == 0 then
                add_magic_crafter_output(entity, output, distance, quality)
            else
                for o_i = 1, #output do
                    local o = output[o_i]
                    add_magic_crafter_output(entity, o, distance, quality)
                end
            end

            if not callback_data.keep_active then
                Task.set_timeout_in_ticks(2, disable_active_callback, entity) -- causes problems with refineries.
            end
        end
    )

function Public.prepare_weighted_loot(loot)
    local total = 0
    local weights = {}

    for i = 1, #loot do
        local v = loot[i]
        total = total + v.weight
        weights[#weights + 1] = total
    end

    weights.total = total

    return weights
end

function Public.do_random_loot(entity, weights, loot)
    if not entity.valid then
        return
    end

    entity.operable = false
    --entity.destructible = false

    local i = Math.random() * weights.total

    local index = table.binary_search(weights, i)
    if (index < 0) then
        index = bit32.bnot(index)
    end

    local stack = loot[index].stack
    if not stack then
        return
    end

    local df = stack.distance_factor
    local count
    if df then
        local p = entity.position
        local x, y = p.x, p.y
        local d = Math.sqrt(x * x + y * y)

        count = stack.count + d * df
    else
        count = stack.count
    end

    entity.insert { name = stack.name, count = count }
end

local function calc_players()
    local players = game.connected_players
    local check_afk_players = Public.get('check_afk_players')
    if not check_afk_players then
        return #players
    end
    local total = 0
    Core.iter_connected_players(
        function (player)
            if player.afk_time < 36000 then
                total = total + 1
            end
        end
    )
    if total <= 0 then
        total = #players
    end
    return total
end

remove_boost_movement_speed_on_respawn =
    Task.register(
        function (data)
            local player = data.player
            if not player or not player.valid then
                return
            end


            Modifiers.update_single_modifier(player, 'character_running_speed_modifier', 'v3_move_boost')
            Modifiers.update_player_modifiers(player)

            if not Public.is_task_done() then return end
            player.print({ 'mtn_v3_map.movement_speed_bonus_removed' }, { color = Color.info })
            local rpg_t = RPG.get_value_from_player(player.index)
            if not rpg_t then
                return
            end

            rpg_t.has_boost_on_respawn = nil
        end
    )

local boost_movement_speed_on_respawn =
    Task.register(
        function (data)
            local player = data.player
            if not player or not player.valid then
                return
            end
            if not player.character or not player.character.valid then
                return
            end

            local rpg_t = RPG.get_value_from_player(player.index)
            if not rpg_t then
                return
            end

            if rpg_t.has_boost_on_respawn then
                return
            end

            rpg_t.has_boost_on_respawn = true

            Modifiers.update_single_modifier(player, 'character_running_speed_modifier', 'v3_move_boost', 1)
            Modifiers.update_player_modifiers(player)

            Task.set_timeout_in_ticks(800, remove_boost_movement_speed_on_respawn, { player = player })
            player.print({ 'mtn_v3_map.movement_speed_bonus_applied' }, { color = Color.info })
        end
    )

local function on_wave_created(event)
    if not event or not event.wave_number then
        return
    end

    local wave_number = event.wave_number

    if wave_number % 50 == 0 then
        if wave_number >= 1500 then
            WD.set_pause_wave_in_ticks(Math.random(36000, 54000))
        else
            WD.set_pause_wave_in_ticks(Math.random(18000, 54000))
        end
    end
end

local function on_primary_target_missing()
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        return
    end

    WD.set('target', locomotive)
    local target_settings = WD.get_es('target_settings')
    target_settings.main_target = locomotive
    WD.set_main_target(locomotive)
end

local function on_player_cursor_stack_changed(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local item = player.cursor_stack

    if not item then
        return
    end

    if not item.valid_for_read then
        return
    end

    if string.find(item.name, 'tnt') then
        local message
        if Public.get('final_battle') then
            message = { 'mtn_v3_map.tnt_cannot_be_used_during_the_final_battle' }
        elseif Orient.is_interior(player.physical_position) then
            message = { 'mtn_v3_map.tnt_cannot_be_used_when_inside_the_locomotive' }
        end

        if message then
            player.print(message, { color = Color.warning })
            local stack = { name = item.name, count = item.count, quality = item.quality.name }
            item.clear()
            stack.count = stack.count - player.insert(stack)
            if stack.count > 0 then
                player.physical_surface.spill_item_stack({ position = player.physical_position, stack = stack })
            end
            return
        end
    end

    local name = item.name

    local blacklisted_spawn_items =
    {
        ['spidertron-remote'] = true,
        ['artillery-targeting-remote'] = true,
    }

    if blacklisted_spawn_items[name] then
        player.print({ 'mtn_v3_map.you_are_not_allowed_to_use_this_item' }, { color = Color.warning })
        player.cursor_stack.clear()
        return
    end
end

local function on_chart_tag_added(event)
    local tag = event.tag
    if not tag then return end
    local force = event.force
    if not force then return end

    local charts = Public.get('charts')
    if not charts then return end
    if not charts.tags then return end


    charts.tags[#charts.tags + 1] = tag
end

function Public.clear_all_chart_tags()
    local charts = Public.get('charts')
    if not charts then return end
    if not charts.tags then return end

    for i = 1, #charts.tags do
        local tag = charts.tags[i]
        if tag and tag.valid then
            tag.destroy()
        end
    end

    charts.tags = {}
end

function Public.set_unit_raffle()
    local unit_settings = WD.get('unit_settings')
    unit_settings.custom_unit_raffle = set_unit_raffle_token
end

function Public.get_rpg_from_player(player)
    local rpg_t = RPG.get_value_from_player(player.index)
    if not rpg_t then
        return
    end
    return rpg_t
end

function Public.set_xp_yield()
    RPG.set_rpg_xp_yield(
        {
            ['biter-spawner'] = 64,
            ['spitter-spawner'] = 64,
            ['behemoth-biter'] = 64,
            ['behemoth-spitter'] = 64,
            ['big-biter'] = 8,
            ['big-spitter'] = 8,
            ['medium-biter'] = 4,
            ['medium-spitter'] = 4,
            ['small-wriggler-pentapod'] = 1,
            ['medium-wriggler-pentapod'] = 4,
            ['big-wriggler-pentapod'] = 8,
            ['small-wriggler-pentapod-premature'] = 1,
            ['medium-wriggler-pentapod-premature'] = 4,
            ['big-wriggler-pentapod-premature'] = 8,
            ['small-strafer-pentapod'] = 10,
            ['medium-strafer-pentapod'] = 20,
            ['big-strafer-pentapod'] = 40,
            ['small-stomper-pentapod'] = 40,
            ['medium-stomper-pentapod'] = 80,
            ['big-stomper-pentapod'] = 160,
            ['small-demolisher'] = 100,
            ['medium-demolisher'] = 200,
            ['big-demolisher'] = 400,
            ['small-biter'] = 1,
            ['small-spitter'] = 1,
            ['small-worm-turret'] = 16,
            ['medium-worm-turret'] = 32,
            ['big-worm-turret'] = 64,
            ['behemoth-worm-turret'] = 128,
            ['mtn-addon-small-piercing-biter-t1'] = 2,
            ['mtn-addon-small-piercing-biter-t2'] = 3,
            ['mtn-addon-small-piercing-biter-t3'] = 4,
            ['mtn-addon-small-acid-biter-t1'] = 2,
            ['mtn-addon-small-acid-biter-t2'] = 3,
            ['mtn-addon-small-acid-biter-t3'] = 4,
            ['mtn-addon-small-explosive-biter-t1'] = 2,
            ['mtn-addon-small-explosive-biter-t2'] = 3,
            ['mtn-addon-small-explosive-biter-t3'] = 4,
            ['mtn-addon-small-poison-biter-t1'] = 2,
            ['mtn-addon-small-poison-biter-t2'] = 3,
            ['mtn-addon-small-poison-biter-t3'] = 4,
            ['mtn-addon-small-fire-biter-t1'] = 2,
            ['mtn-addon-small-fire-biter-t2'] = 3,
            ['mtn-addon-small-fire-biter-t3'] = 4,
            ['mtn-addon-small-piercing-spitter-t1'] = 2,
            ['mtn-addon-small-piercing-spitter-t2'] = 3,
            ['mtn-addon-small-piercing-spitter-t3'] = 4,
            ['mtn-addon-small-acid-spitter-t1'] = 2,
            ['mtn-addon-small-acid-spitter-t2'] = 3,
            ['mtn-addon-small-acid-spitter-t3'] = 4,
            ['mtn-addon-small-explosive-spitter-t1'] = 2,
            ['mtn-addon-small-explosive-spitter-t2'] = 3,
            ['mtn-addon-small-explosive-spitter-t3'] = 4,
            ['mtn-addon-small-poison-spitter-t1'] = 2,
            ['mtn-addon-small-poison-spitter-t2'] = 3,
            ['mtn-addon-small-poison-spitter-t3'] = 4,
            ['mtn-addon-small-fire-spitter-t1'] = 2,
            ['mtn-addon-small-fire-spitter-t2'] = 3,
            ['mtn-addon-small-fire-spitter-t3'] = 4,
            ['mtn-addon-medium-piercing-biter-t1'] = 6,
            ['mtn-addon-medium-piercing-biter-t2'] = 7,
            ['mtn-addon-medium-piercing-biter-t3'] = 8,
            ['mtn-addon-medium-acid-biter-t1'] = 6,
            ['mtn-addon-medium-acid-biter-t2'] = 7,
            ['mtn-addon-medium-acid-biter-t3'] = 8,
            ['mtn-addon-medium-explosive-biter-t1'] = 6,
            ['mtn-addon-medium-explosive-biter-t2'] = 7,
            ['mtn-addon-medium-explosive-biter-t3'] = 8,
            ['mtn-addon-medium-poison-biter-t1'] = 6,
            ['mtn-addon-medium-poison-biter-t2'] = 7,
            ['mtn-addon-medium-poison-biter-t3'] = 8,
            ['mtn-addon-medium-fire-biter-t1'] = 6,
            ['mtn-addon-medium-fire-biter-t2'] = 7,
            ['mtn-addon-medium-fire-biter-t3'] = 8,
            ['mtn-addon-medium-piercing-spitter-t1'] = 6,
            ['mtn-addon-medium-piercing-spitter-t2'] = 7,
            ['mtn-addon-medium-piercing-spitter-t3'] = 8,
            ['mtn-addon-medium-acid-spitter-t1'] = 6,
            ['mtn-addon-medium-acid-spitter-t2'] = 7,
            ['mtn-addon-medium-acid-spitter-t3'] = 8,
            ['mtn-addon-medium-explosive-spitter-t1'] = 6,
            ['mtn-addon-medium-explosive-spitter-t2'] = 7,
            ['mtn-addon-medium-explosive-spitter-t3'] = 8,
            ['mtn-addon-medium-poison-spitter-t1'] = 6,
            ['mtn-addon-medium-poison-spitter-t2'] = 7,
            ['mtn-addon-medium-poison-spitter-t3'] = 8,
            ['mtn-addon-medium-fire-spitter-t1'] = 6,
            ['mtn-addon-medium-fire-spitter-t2'] = 7,
            ['mtn-addon-medium-fire-spitter-t3'] = 8,
            ['mtn-addon-big-piercing-biter-t1'] = 10,
            ['mtn-addon-big-piercing-biter-t2'] = 12,
            ['mtn-addon-big-piercing-biter-t3'] = 14,
            ['mtn-addon-big-acid-biter-t1'] = 10,
            ['mtn-addon-big-acid-biter-t2'] = 12,
            ['mtn-addon-big-acid-biter-t3'] = 14,
            ['mtn-addon-big-explosive-biter-t1'] = 10,
            ['mtn-addon-big-explosive-biter-t2'] = 12,
            ['mtn-addon-big-explosive-biter-t3'] = 14,
            ['mtn-addon-big-poison-biter-t1'] = 10,
            ['mtn-addon-big-poison-biter-t2'] = 12,
            ['mtn-addon-big-poison-biter-t3'] = 14,
            ['mtn-addon-big-fire-biter-t1'] = 10,
            ['mtn-addon-big-fire-biter-t2'] = 12,
            ['mtn-addon-big-fire-biter-t3'] = 14,
            ['mtn-addon-big-piercing-spitter-t1'] = 10,
            ['mtn-addon-big-piercing-spitter-t2'] = 12,
            ['mtn-addon-big-piercing-spitter-t3'] = 14,
            ['mtn-addon-big-acid-spitter-t1'] = 10,
            ['mtn-addon-big-acid-spitter-t2'] = 12,
            ['mtn-addon-big-acid-spitter-t3'] = 14,
            ['mtn-addon-big-explosive-spitter-t1'] = 10,
            ['mtn-addon-big-explosive-spitter-t2'] = 12,
            ['mtn-addon-big-explosive-spitter-t3'] = 14,
            ['mtn-addon-big-poison-spitter-t1'] = 10,
            ['mtn-addon-big-poison-spitter-t2'] = 12,
            ['mtn-addon-big-poison-spitter-t3'] = 14,
            ['mtn-addon-big-fire-spitter-t1'] = 10,
            ['mtn-addon-big-fire-spitter-t2'] = 12,
            ['mtn-addon-big-fire-spitter-t3'] = 14,
            ['mtn-addon-behemoth-piercing-biter-t1'] = 20,
            ['mtn-addon-behemoth-piercing-biter-t2'] = 22,
            ['mtn-addon-behemoth-piercing-biter-t3'] = 24,
            ['mtn-addon-behemoth-acid-biter-t1'] = 20,
            ['mtn-addon-behemoth-acid-biter-t2'] = 22,
            ['mtn-addon-behemoth-acid-biter-t3'] = 24,
            ['mtn-addon-behemoth-explosive-biter-t1'] = 20,
            ['mtn-addon-behemoth-explosive-biter-t2'] = 22,
            ['mtn-addon-behemoth-explosive-biter-t3'] = 24,
            ['mtn-addon-behemoth-poison-biter-t1'] = 20,
            ['mtn-addon-behemoth-poison-biter-t2'] = 22,
            ['mtn-addon-behemoth-poison-biter-t3'] = 24,
            ['mtn-addon-behemoth-fire-biter-t1'] = 20,
            ['mtn-addon-behemoth-fire-biter-t2'] = 22,
            ['mtn-addon-behemoth-fire-biter-t3'] = 24,
            ['mtn-addon-behemoth-piercing-spitter-t1'] = 20,
            ['mtn-addon-behemoth-piercing-spitter-t2'] = 22,
            ['mtn-addon-behemoth-piercing-spitter-t3'] = 24,
            ['mtn-addon-behemoth-acid-spitter-t1'] = 20,
            ['mtn-addon-behemoth-acid-spitter-t2'] = 22,
            ['mtn-addon-behemoth-acid-spitter-t3'] = 24,
            ['mtn-addon-behemoth-explosive-spitter-t1'] = 20,
            ['mtn-addon-behemoth-explosive-spitter-t2'] = 22,
            ['mtn-addon-behemoth-explosive-spitter-t3'] = 24,
            ['mtn-addon-behemoth-poison-spitter-t1'] = 20,
            ['mtn-addon-behemoth-poison-spitter-t2'] = 22,
            ['mtn-addon-behemoth-poison-spitter-t3'] = 24,
            ['mtn-addon-behemoth-fire-spitter-t1'] = 20,
            ['mtn-addon-behemoth-fire-spitter-t2'] = 22,
            ['mtn-addon-behemoth-fire-spitter-t3'] = 24,
            ['mtn-addon-small-explosive-worm-turret'] = 20,
            ['mtn-addon-small-fire-worm-turret'] = 20,
            ['mtn-addon-small-piercing-worm-turret'] = 20,
            ['mtn-addon-small-poison-worm-turret'] = 20,
            ['mtn-addon-small-electric-worm-turret'] = 20,
            ['mtn-addon-medium-explosive-worm-turret'] = 30,
            ['mtn-addon-medium-fire-worm-turret'] = 30,
            ['mtn-addon-medium-piercing-worm-turret'] = 30,
            ['mtn-addon-medium-poison-worm-turret'] = 30,
            ['mtn-addon-medium-electric-worm-turret'] = 30,
            ['mtn-addon-big-explosive-worm-turret'] = 40,
            ['mtn-addon-big-fire-worm-turret'] = 40,
            ['mtn-addon-big-piercing-worm-turret'] = 40,
            ['mtn-addon-big-poison-worm-turret'] = 40,
            ['mtn-addon-big-electric-worm-turret'] = 40,
            ['mtn-addon-giant-worm-turret'] = 80
        })
end

function Public.set_threat_values()
    WD.set('threat_values',
        {
            ['mtn-addon-small-flanker-biter'] = 1,
            ['mtn-addon-medium-flanker-biter'] = 4,
            ['mtn-addon-big-flanker-biter'] = 16,
            ['mtn-addon-small-armored-biter'] = 1,
            ['mtn-addon-medium-armored-biter'] = 4,
            ['mtn-addon-big-armored-biter'] = 16,
            ['mtn-addon-behemoth-armored-biter'] = 64,
            ['biter-spawner'] = 128,
            ['spitter-spawner'] = 128,
            ['behemoth-biter'] = 64,
            ['behemoth-spitter'] = 64,
            ['big-biter'] = 16,
            ['big-spitter'] = 16,
            ['medium-biter'] = 4,
            ['medium-spitter'] = 4,
            ['small-biter'] = 1,
            ['small-spitter'] = 1,
            ['small-worm-turret'] = 16,
            ['medium-worm-turret'] = 32,
            ['big-worm-turret'] = 64,
            ['behemoth-worm-turret'] = 128,

            -- space age
            ['small-wriggler-pentapod'] = 1,
            ['medium-wriggler-pentapod'] = 4,
            ['big-wriggler-pentapod'] = 16,
            ['small-wriggler-pentapod-premature'] = 1,
            ['medium-wriggler-pentapod-premature'] = 4,
            ['big-wriggler-pentapod-premature'] = 16,

            ['small-strafer-pentapod'] = 10,
            ['medium-strafer-pentapod'] = 20,
            ['big-strafer-pentapod'] = 40,

            ['small-stomper-pentapod'] = 40,
            ['medium-stomper-pentapod'] = 80,
            ['big-stomper-pentapod'] = 160,

            ['small-demolisher'] = 100,
            ['medium-demolisher'] = 200,
            ['big-demolisher'] = 400,

            -- custom biters/spitters
            ['mtn-addon-small-piercing-biter-t1'] = 2,
            ['mtn-addon-small-piercing-biter-t2'] = 3,
            ['mtn-addon-small-piercing-biter-t3'] = 4,
            ['mtn-addon-small-acid-biter-t1'] = 2,
            ['mtn-addon-small-acid-biter-t2'] = 3,
            ['mtn-addon-small-acid-biter-t3'] = 4,
            ['mtn-addon-small-explosive-biter-t1'] = 2,
            ['mtn-addon-small-explosive-biter-t2'] = 3,
            ['mtn-addon-small-explosive-biter-t3'] = 4,
            ['mtn-addon-small-poison-biter-t1'] = 2,
            ['mtn-addon-small-poison-biter-t2'] = 3,
            ['mtn-addon-small-poison-biter-t3'] = 4,
            ['mtn-addon-small-fire-biter-t1'] = 2,
            ['mtn-addon-small-fire-biter-t2'] = 3,
            ['mtn-addon-small-fire-biter-t3'] = 4,
            ['mtn-addon-small-piercing-spitter-t1'] = 2,
            ['mtn-addon-small-piercing-spitter-t2'] = 3,
            ['mtn-addon-small-piercing-spitter-t3'] = 4,
            ['mtn-addon-small-acid-spitter-t1'] = 2,
            ['mtn-addon-small-acid-spitter-t2'] = 3,
            ['mtn-addon-small-acid-spitter-t3'] = 4,
            ['mtn-addon-small-explosive-spitter-t1'] = 2,
            ['mtn-addon-small-explosive-spitter-t2'] = 3,
            ['mtn-addon-small-explosive-spitter-t3'] = 4,
            ['mtn-addon-small-poison-spitter-t1'] = 2,
            ['mtn-addon-small-poison-spitter-t2'] = 3,
            ['mtn-addon-small-poison-spitter-t3'] = 4,
            ['mtn-addon-small-fire-spitter-t1'] = 2,
            ['mtn-addon-small-fire-spitter-t2'] = 3,
            ['mtn-addon-small-fire-spitter-t3'] = 4,

            ['mtn-addon-medium-piercing-biter-t1'] = 6,
            ['mtn-addon-medium-piercing-biter-t2'] = 7,
            ['mtn-addon-medium-piercing-biter-t3'] = 8,
            ['mtn-addon-medium-acid-biter-t1'] = 6,
            ['mtn-addon-medium-acid-biter-t2'] = 7,
            ['mtn-addon-medium-acid-biter-t3'] = 8,
            ['mtn-addon-medium-explosive-biter-t1'] = 6,
            ['mtn-addon-medium-explosive-biter-t2'] = 7,
            ['mtn-addon-medium-explosive-biter-t3'] = 8,
            ['mtn-addon-medium-poison-biter-t1'] = 6,
            ['mtn-addon-medium-poison-biter-t2'] = 7,
            ['mtn-addon-medium-poison-biter-t3'] = 8,
            ['mtn-addon-medium-fire-biter-t1'] = 6,
            ['mtn-addon-medium-fire-biter-t2'] = 7,
            ['mtn-addon-medium-fire-biter-t3'] = 8,
            ['mtn-addon-medium-piercing-spitter-t1'] = 6,
            ['mtn-addon-medium-piercing-spitter-t2'] = 7,
            ['mtn-addon-medium-piercing-spitter-t3'] = 8,
            ['mtn-addon-medium-acid-spitter-t1'] = 6,
            ['mtn-addon-medium-acid-spitter-t2'] = 7,
            ['mtn-addon-medium-acid-spitter-t3'] = 8,
            ['mtn-addon-medium-explosive-spitter-t1'] = 6,
            ['mtn-addon-medium-explosive-spitter-t2'] = 7,
            ['mtn-addon-medium-explosive-spitter-t3'] = 8,
            ['mtn-addon-medium-poison-spitter-t1'] = 6,
            ['mtn-addon-medium-poison-spitter-t2'] = 7,
            ['mtn-addon-medium-poison-spitter-t3'] = 8,
            ['mtn-addon-medium-fire-spitter-t1'] = 6,
            ['mtn-addon-medium-fire-spitter-t2'] = 7,
            ['mtn-addon-medium-fire-spitter-t3'] = 8,

            ['mtn-addon-big-piercing-biter-t1'] = 24,
            ['mtn-addon-big-piercing-biter-t2'] = 26,
            ['mtn-addon-big-piercing-biter-t3'] = 28,
            ['mtn-addon-big-acid-biter-t1'] = 24,
            ['mtn-addon-big-acid-biter-t2'] = 26,
            ['mtn-addon-big-acid-biter-t3'] = 28,
            ['mtn-addon-big-explosive-biter-t1'] = 24,
            ['mtn-addon-big-explosive-biter-t2'] = 26,
            ['mtn-addon-big-explosive-biter-t3'] = 28,
            ['mtn-addon-big-poison-biter-t1'] = 24,
            ['mtn-addon-big-poison-biter-t2'] = 26,
            ['mtn-addon-big-poison-biter-t3'] = 28,
            ['mtn-addon-big-fire-biter-t1'] = 24,
            ['mtn-addon-big-fire-biter-t2'] = 26,
            ['mtn-addon-big-fire-biter-t3'] = 28,
            ['mtn-addon-big-piercing-spitter-t1'] = 24,
            ['mtn-addon-big-piercing-spitter-t2'] = 26,
            ['mtn-addon-big-piercing-spitter-t3'] = 28,
            ['mtn-addon-big-acid-spitter-t1'] = 24,
            ['mtn-addon-big-acid-spitter-t2'] = 26,
            ['mtn-addon-big-acid-spitter-t3'] = 28,
            ['mtn-addon-big-explosive-spitter-t1'] = 24,
            ['mtn-addon-big-explosive-spitter-t2'] = 26,
            ['mtn-addon-big-explosive-spitter-t3'] = 28,
            ['mtn-addon-big-poison-spitter-t1'] = 24,
            ['mtn-addon-big-poison-spitter-t2'] = 26,
            ['mtn-addon-big-poison-spitter-t3'] = 28,
            ['mtn-addon-big-fire-spitter-t1'] = 24,
            ['mtn-addon-big-fire-spitter-t2'] = 26,
            ['mtn-addon-big-fire-spitter-t3'] = 28,

            ['mtn-addon-behemoth-piercing-biter-t1'] = 110,
            ['mtn-addon-behemoth-piercing-biter-t2'] = 120,
            ['mtn-addon-behemoth-piercing-biter-t3'] = 130,
            ['mtn-addon-behemoth-acid-biter-t1'] = 110,
            ['mtn-addon-behemoth-acid-biter-t2'] = 120,
            ['mtn-addon-behemoth-acid-biter-t3'] = 130,
            ['mtn-addon-behemoth-explosive-biter-t1'] = 110,
            ['mtn-addon-behemoth-explosive-biter-t2'] = 120,
            ['mtn-addon-behemoth-explosive-biter-t3'] = 130,
            ['mtn-addon-behemoth-poison-biter-t1'] = 110,
            ['mtn-addon-behemoth-poison-biter-t2'] = 120,
            ['mtn-addon-behemoth-poison-biter-t3'] = 130,
            ['mtn-addon-behemoth-fire-biter-t1'] = 110,
            ['mtn-addon-behemoth-fire-biter-t2'] = 120,
            ['mtn-addon-behemoth-fire-biter-t3'] = 130,
            ['mtn-addon-behemoth-piercing-spitter-t1'] = 110,
            ['mtn-addon-behemoth-piercing-spitter-t2'] = 120,
            ['mtn-addon-behemoth-piercing-spitter-t3'] = 130,
            ['mtn-addon-behemoth-acid-spitter-t1'] = 110,
            ['mtn-addon-behemoth-acid-spitter-t2'] = 120,
            ['mtn-addon-behemoth-acid-spitter-t3'] = 130,
            ['mtn-addon-behemoth-explosive-spitter-t1'] = 110,
            ['mtn-addon-behemoth-explosive-spitter-t2'] = 120,
            ['mtn-addon-behemoth-explosive-spitter-t3'] = 130,
            ['mtn-addon-behemoth-poison-spitter-t1'] = 110,
            ['mtn-addon-behemoth-poison-spitter-t2'] = 120,
            ['mtn-addon-behemoth-poison-spitter-t3'] = 130,
            ['mtn-addon-behemoth-fire-spitter-t1'] = 110,
            ['mtn-addon-behemoth-fire-spitter-t2'] = 120,
            ['mtn-addon-behemoth-fire-spitter-t3'] = 130,

            ['mtn-addon-boss-piercing-biter-t1'] = 170,
            ['mtn-addon-boss-acid-biter-t1'] = 170,
            ['mtn-addon-boss-explosive-biter-t1'] = 170,
            ['mtn-addon-boss-poison-biter-t1'] = 170,
            ['mtn-addon-boss-fire-biter-t1'] = 170,
            ['mtn-addon-boss-piercing-spitter-t1'] = 170,
            ['mtn-addon-boss-acid-spitter-t1'] = 170,
            ['mtn-addon-boss-explosive-spitter-t1'] = 170,
            ['mtn-addon-boss-poison-spitter-t1'] = 170,
            ['mtn-addon-boss-fire-spitter-t1'] = 170,
            ['mtn-addon-boss-piercing-biter-t2'] = 190,
            ['mtn-addon-boss-acid-biter-t2'] = 190,
            ['mtn-addon-boss-explosive-biter-t2'] = 190,
            ['mtn-addon-boss-poison-biter-t2'] = 190,
            ['mtn-addon-boss-fire-biter-t2'] = 190,
            ['mtn-addon-boss-piercing-spitter-t2'] = 190,
            ['mtn-addon-boss-acid-spitter-t2'] = 190,
            ['mtn-addon-boss-explosive-spitter-t2'] = 190,
            ['mtn-addon-boss-poison-spitter-t2'] = 190,
            ['mtn-addon-boss-fire-spitter-t2'] = 190,
            ['mtn-addon-boss-piercing-biter-t3'] = 210,
            ['mtn-addon-boss-acid-biter-t3'] = 210,
            ['mtn-addon-boss-explosive-biter-t3'] = 210,
            ['mtn-addon-boss-poison-biter-t3'] = 210,
            ['mtn-addon-boss-fire-biter-t3'] = 210,
            ['mtn-addon-boss-piercing-spitter-t3'] = 210,
            ['mtn-addon-boss-acid-spitter-t3'] = 210,
            ['mtn-addon-boss-explosive-spitter-t3'] = 210,
            ['mtn-addon-boss-poison-spitter-t3'] = 210,
            ['mtn-addon-boss-fire-spitter-t3'] = 210,
            ['mtn-addon-boss-piercing-biter-t4'] = 230,
            ['mtn-addon-boss-acid-biter-t4'] = 230,
            ['mtn-addon-boss-explosive-biter-t4'] = 230,
            ['mtn-addon-boss-poison-biter-t4'] = 230,
            ['mtn-addon-boss-fire-biter-t4'] = 230,
            ['mtn-addon-boss-piercing-spitter-t4'] = 230,
            ['mtn-addon-boss-acid-spitter-t4'] = 230,
            ['mtn-addon-boss-explosive-spitter-t4'] = 230,
            ['mtn-addon-boss-poison-spitter-t4'] = 230,
            ['mtn-addon-boss-fire-spitter-t4'] = 230,
            ['mtn-addon-boss-piercing-biter-t5'] = 250,
            ['mtn-addon-boss-acid-biter-t5'] = 250,
            ['mtn-addon-boss-explosive-biter-t5'] = 250,
            ['mtn-addon-boss-poison-biter-t5'] = 250,
            ['mtn-addon-boss-fire-biter-t5'] = 250,
            ['mtn-addon-boss-piercing-spitter-t5'] = 250,
            ['mtn-addon-boss-acid-spitter-t5'] = 250,
            ['mtn-addon-boss-explosive-spitter-t5'] = 250,
            ['mtn-addon-boss-poison-spitter-t5'] = 250,
            ['mtn-addon-boss-fire-spitter-t5'] = 250,
            ['mtn-addon-boss-piercing-biter-t6'] = 270,
            ['mtn-addon-boss-acid-biter-t6'] = 270,
            ['mtn-addon-boss-explosive-biter-t6'] = 270,
            ['mtn-addon-boss-poison-biter-t6'] = 270,
            ['mtn-addon-boss-fire-biter-t6'] = 270,
            ['mtn-addon-boss-piercing-spitter-t6'] = 270,
            ['mtn-addon-boss-acid-spitter-t6'] = 270,
            ['mtn-addon-boss-explosive-spitter-t6'] = 270,
            ['mtn-addon-boss-poison-spitter-t6'] = 270,
            ['mtn-addon-boss-fire-spitter-t6'] = 270,
            ['mtn-addon-boss-piercing-biter-t7'] = 290,
            ['mtn-addon-boss-acid-biter-t7'] = 290,
            ['mtn-addon-boss-explosive-biter-t7'] = 290,
            ['mtn-addon-boss-poison-biter-t7'] = 290,
            ['mtn-addon-boss-fire-biter-t7'] = 290,
            ['mtn-addon-boss-piercing-spitter-t7'] = 290,
            ['mtn-addon-boss-acid-spitter-t7'] = 290,
            ['mtn-addon-boss-explosive-spitter-t7'] = 290,
            ['mtn-addon-boss-poison-spitter-t7'] = 290,
            ['mtn-addon-boss-fire-spitter-t7'] = 290,

            -- worms
            ['mtn-addon-small-explosive-worm-turret'] = 20,
            ['mtn-addon-small-fire-worm-turret'] = 20,
            ['mtn-addon-small-piercing-worm-turret'] = 20,
            ['mtn-addon-small-poison-worm-turret'] = 20,
            ['mtn-addon-small-electric-worm-turret'] = 20,
            ['mtn-addon-medium-explosive-worm-turret'] = 40,
            ['mtn-addon-medium-fire-worm-turret'] = 40,
            ['mtn-addon-medium-piercing-worm-turret'] = 40,
            ['mtn-addon-medium-poison-worm-turret'] = 40,
            ['mtn-addon-medium-electric-worm-turret'] = 40,
            ['mtn-addon-big-explosive-worm-turret'] = 80,
            ['mtn-addon-big-fire-worm-turret'] = 80,
            ['mtn-addon-big-piercing-worm-turret'] = 80,
            ['mtn-addon-big-poison-worm-turret'] = 80,
            ['mtn-addon-big-electric-worm-turret'] = 80,
            ['mtn-addon-giant-worm-turret'] = 120,
        })

    local unit_settings = WD.get('unit_settings')
    unit_settings.scale_units_by_health =
    {
        ['mtn-addon-small-flanker-biter'] = 1,
        ['mtn-addon-medium-flanker-biter'] = 0.75,
        ['mtn-addon-big-flanker-biter'] = 0.5,
        ['mtn-addon-small-armored-biter'] = 1,
        ['mtn-addon-medium-armored-biter'] = 0.75,
        ['mtn-addon-big-armored-biter'] = 0.5,
        ['mtn-addon-behemoth-armored-biter'] = 0.25,
        ['small-wriggler-pentapod'] = 1,
        ['medium-wriggler-pentapod'] = 0.75,
        ['big-wriggler-pentapod'] = 0.5,

        ['small-wriggler-pentapod-premature'] = 1,
        ['medium-wriggler-pentapod-premature'] = 0.75,
        ['big-wriggler-pentapod-premature'] = 0.5,

        ['small-strafer-pentapod'] = 0.7,
        ['medium-strafer-pentapod'] = 0.5,
        ['big-strafer-pentapod'] = 0.3,

        ['small-stomper-pentapod'] = 0.7,
        ['medium-stomper-pentapod'] = 0.5,
        ['big-stomper-pentapod'] = 0.3,

        ['small-demolisher'] = 0.4,
        ['medium-demolisher'] = 0.3,
        ['big-demolisher'] = 0.1,

        ['small-biter'] = 1,
        ['medium-biter'] = 0.75,
        ['big-biter'] = 0.5,
        ['behemoth-biter'] = 0.25,
        ['small-spitter'] = 1,
        ['medium-spitter'] = 0.75,
        ['big-spitter'] = 0.5,
        ['behemoth-spitter'] = 0.25,
        ['mtn-addon-small-piercing-biter-t1'] = 0.50,
        ['mtn-addon-small-piercing-biter-t2'] = 0.50,
        ['mtn-addon-small-piercing-biter-t3'] = 0.50,
        ['mtn-addon-small-acid-biter-t1'] = 0.50,
        ['mtn-addon-small-acid-biter-t2'] = 0.50,
        ['mtn-addon-small-acid-biter-t3'] = 0.50,
        ['mtn-addon-small-explosive-biter-t1'] = 0.50,
        ['mtn-addon-small-explosive-biter-t2'] = 0.50,
        ['mtn-addon-small-explosive-biter-t3'] = 0.50,
        ['mtn-addon-small-poison-biter-t1'] = 0.50,
        ['mtn-addon-small-poison-biter-t2'] = 0.50,
        ['mtn-addon-small-poison-biter-t3'] = 0.50,
        ['mtn-addon-small-fire-biter-t1'] = 0.50,
        ['mtn-addon-small-fire-biter-t2'] = 0.50,
        ['mtn-addon-small-fire-biter-t3'] = 0.50,

        ['mtn-addon-small-piercing-spitter-t1'] = 0.50,
        ['mtn-addon-small-piercing-spitter-t2'] = 0.50,
        ['mtn-addon-small-piercing-spitter-t3'] = 0.50,
        ['mtn-addon-small-acid-spitter-t1'] = 0.50,
        ['mtn-addon-small-acid-spitter-t2'] = 0.50,
        ['mtn-addon-small-acid-spitter-t3'] = 0.50,
        ['mtn-addon-small-explosive-spitter-t1'] = 0.50,
        ['mtn-addon-small-explosive-spitter-t2'] = 0.50,
        ['mtn-addon-small-explosive-spitter-t3'] = 0.50,
        ['mtn-addon-small-poison-spitter-t1'] = 0.50,
        ['mtn-addon-small-poison-spitter-t2'] = 0.50,
        ['mtn-addon-small-poison-spitter-t3'] = 0.50,
        ['mtn-addon-small-fire-spitter-t1'] = 0.50,
        ['mtn-addon-small-fire-spitter-t2'] = 0.50,
        ['mtn-addon-small-fire-spitter-t3'] = 0.50,

        ['mtn-addon-medium-piercing-biter-t1'] = 0.25,
        ['mtn-addon-medium-piercing-biter-t2'] = 0.25,
        ['mtn-addon-medium-piercing-biter-t3'] = 0.25,
        ['mtn-addon-medium-acid-biter-t1'] = 0.25,
        ['mtn-addon-medium-acid-biter-t2'] = 0.25,
        ['mtn-addon-medium-acid-biter-t3'] = 0.25,
        ['mtn-addon-medium-explosive-biter-t1'] = 0.25,
        ['mtn-addon-medium-explosive-biter-t2'] = 0.25,
        ['mtn-addon-medium-explosive-biter-t3'] = 0.25,
        ['mtn-addon-medium-poison-biter-t1'] = 0.25,
        ['mtn-addon-medium-poison-biter-t2'] = 0.25,
        ['mtn-addon-medium-poison-biter-t3'] = 0.25,
        ['mtn-addon-medium-fire-biter-t1'] = 0.25,
        ['mtn-addon-medium-fire-biter-t2'] = 0.25,
        ['mtn-addon-medium-fire-biter-t3'] = 0.25,
        ['mtn-addon-medium-piercing-spitter-t1'] = 0.25,
        ['mtn-addon-medium-piercing-spitter-t2'] = 0.25,
        ['mtn-addon-medium-piercing-spitter-t3'] = 0.25,
        ['mtn-addon-medium-acid-spitter-t1'] = 0.25,
        ['mtn-addon-medium-acid-spitter-t2'] = 0.25,
        ['mtn-addon-medium-acid-spitter-t3'] = 0.25,
        ['mtn-addon-medium-explosive-spitter-t1'] = 0.25,
        ['mtn-addon-medium-explosive-spitter-t2'] = 0.25,
        ['mtn-addon-medium-explosive-spitter-t3'] = 0.25,
        ['mtn-addon-medium-poison-spitter-t1'] = 0.25,
        ['mtn-addon-medium-poison-spitter-t2'] = 0.25,
        ['mtn-addon-medium-poison-spitter-t3'] = 0.25,
        ['mtn-addon-medium-fire-spitter-t1'] = 0.25,
        ['mtn-addon-medium-fire-spitter-t2'] = 0.25,
        ['mtn-addon-medium-fire-spitter-t3'] = 0.25,

        ['mtn-addon-big-piercing-biter-t1'] = 0.25,
        ['mtn-addon-big-piercing-biter-t2'] = 0.25,
        ['mtn-addon-big-piercing-biter-t3'] = 0.25,
        ['mtn-addon-big-acid-biter-t1'] = 0.25,
        ['mtn-addon-big-acid-biter-t2'] = 0.25,
        ['mtn-addon-big-acid-biter-t3'] = 0.25,
        ['mtn-addon-big-explosive-biter-t1'] = 0.25,
        ['mtn-addon-big-explosive-biter-t2'] = 0.25,
        ['mtn-addon-big-explosive-biter-t3'] = 0.25,
        ['mtn-addon-big-poison-biter-t1'] = 0.25,
        ['mtn-addon-big-poison-biter-t2'] = 0.25,
        ['mtn-addon-big-poison-biter-t3'] = 0.25,
        ['mtn-addon-big-fire-biter-t1'] = 0.25,
        ['mtn-addon-big-fire-biter-t2'] = 0.25,
        ['mtn-addon-big-fire-biter-t3'] = 0.25,
        ['mtn-addon-big-piercing-spitter-t1'] = 0.25,
        ['mtn-addon-big-piercing-spitter-t2'] = 0.25,
        ['mtn-addon-big-piercing-spitter-t3'] = 0.25,
        ['mtn-addon-big-acid-spitter-t1'] = 0.25,
        ['mtn-addon-big-acid-spitter-t2'] = 0.25,
        ['mtn-addon-big-acid-spitter-t3'] = 0.25,
        ['mtn-addon-big-explosive-spitter-t1'] = 0.25,
        ['mtn-addon-big-explosive-spitter-t2'] = 0.25,
        ['mtn-addon-big-explosive-spitter-t3'] = 0.25,
        ['mtn-addon-big-poison-spitter-t1'] = 0.25,
        ['mtn-addon-big-poison-spitter-t2'] = 0.25,
        ['mtn-addon-big-poison-spitter-t3'] = 0.25,
        ['mtn-addon-big-fire-spitter-t1'] = 0.25,
        ['mtn-addon-big-fire-spitter-t2'] = 0.25,
        ['mtn-addon-big-fire-spitter-t3'] = 0.25,

        ['mtn-addon-behemoth-piercing-biter-t1'] = 0.25,
        ['mtn-addon-behemoth-piercing-biter-t2'] = 0.25,
        ['mtn-addon-behemoth-piercing-biter-t3'] = 0.25,
        ['mtn-addon-behemoth-acid-biter-t1'] = 0.25,
        ['mtn-addon-behemoth-acid-biter-t2'] = 0.25,
        ['mtn-addon-behemoth-acid-biter-t3'] = 0.25,
        ['mtn-addon-behemoth-explosive-biter-t1'] = 0.25,
        ['mtn-addon-behemoth-explosive-biter-t2'] = 0.25,
        ['mtn-addon-behemoth-explosive-biter-t3'] = 0.25,
        ['mtn-addon-behemoth-poison-biter-t1'] = 0.25,
        ['mtn-addon-behemoth-poison-biter-t2'] = 0.25,
        ['mtn-addon-behemoth-poison-biter-t3'] = 0.25,
        ['mtn-addon-behemoth-fire-biter-t1'] = 0.25,
        ['mtn-addon-behemoth-fire-biter-t2'] = 0.25,
        ['mtn-addon-behemoth-fire-biter-t3'] = 0.25,
        ['mtn-addon-behemoth-piercing-spitter-t1'] = 0.25,
        ['mtn-addon-behemoth-piercing-spitter-t2'] = 0.25,
        ['mtn-addon-behemoth-piercing-spitter-t3'] = 0.25,
        ['mtn-addon-behemoth-acid-spitter-t1'] = 0.25,
        ['mtn-addon-behemoth-acid-spitter-t2'] = 0.25,
        ['mtn-addon-behemoth-acid-spitter-t3'] = 0.25,
        ['mtn-addon-behemoth-explosive-spitter-t1'] = 0.25,
        ['mtn-addon-behemoth-explosive-spitter-t2'] = 0.25,
        ['mtn-addon-behemoth-explosive-spitter-t3'] = 0.25,
        ['mtn-addon-behemoth-poison-spitter-t1'] = 0.25,
        ['mtn-addon-behemoth-poison-spitter-t2'] = 0.25,
        ['mtn-addon-behemoth-poison-spitter-t3'] = 0.25,
        ['mtn-addon-behemoth-fire-spitter-t1'] = 0.25,
        ['mtn-addon-behemoth-fire-spitter-t2'] = 0.25,
        ['mtn-addon-behemoth-fire-spitter-t3'] = 0.25,

        ['mtn-addon-boss-piercing-biter-t1'] = 0.10,
        ['mtn-addon-boss-acid-biter-t1'] = 0.10,
        ['mtn-addon-boss-explosive-biter-t1'] = 0.10,
        ['mtn-addon-boss-poison-biter-t1'] = 0.10,
        ['mtn-addon-boss-fire-biter-t1'] = 0.10,
        ['mtn-addon-boss-piercing-spitter-t1'] = 0.10,
        ['mtn-addon-boss-acid-spitter-t1'] = 0.10,
        ['mtn-addon-boss-explosive-spitter-t1'] = 0.10,
        ['mtn-addon-boss-poison-spitter-t1'] = 0.10,
        ['mtn-addon-boss-fire-spitter-t1'] = 0.10,
        ['mtn-addon-boss-piercing-biter-t2'] = 0.10,
        ['mtn-addon-boss-acid-biter-t2'] = 0.10,
        ['mtn-addon-boss-explosive-biter-t2'] = 0.10,
        ['mtn-addon-boss-poison-biter-t2'] = 0.10,
        ['mtn-addon-boss-fire-biter-t2'] = 0.10,
        ['mtn-addon-boss-piercing-spitter-t2'] = 0.10,
        ['mtn-addon-boss-acid-spitter-t2'] = 0.10,
        ['mtn-addon-boss-explosive-spitter-t2'] = 0.10,
        ['mtn-addon-boss-poison-spitter-t2'] = 0.10,
        ['mtn-addon-boss-fire-spitter-t2'] = 0.10,
        ['mtn-addon-boss-piercing-biter-t3'] = 0.10,
        ['mtn-addon-boss-acid-biter-t3'] = 0.10,
        ['mtn-addon-boss-explosive-biter-t3'] = 0.10,
        ['mtn-addon-boss-poison-biter-t3'] = 0.10,
        ['mtn-addon-boss-fire-biter-t3'] = 0.10,
        ['mtn-addon-boss-piercing-spitter-t3'] = 0.10,
        ['mtn-addon-boss-acid-spitter-t3'] = 0.10,
        ['mtn-addon-boss-explosive-spitter-t3'] = 0.10,
        ['mtn-addon-boss-poison-spitter-t3'] = 0.10,
        ['mtn-addon-boss-fire-spitter-t3'] = 0.10,
        ['mtn-addon-boss-piercing-biter-t4'] = 0.10,
        ['mtn-addon-boss-acid-biter-t4'] = 0.10,
        ['mtn-addon-boss-explosive-biter-t4'] = 0.10,
        ['mtn-addon-boss-poison-biter-t4'] = 0.10,
        ['mtn-addon-boss-fire-biter-t4'] = 0.10,
        ['mtn-addon-boss-piercing-spitter-t4'] = 0.10,
        ['mtn-addon-boss-acid-spitter-t4'] = 0.10,
        ['mtn-addon-boss-explosive-spitter-t4'] = 0.10,
        ['mtn-addon-boss-poison-spitter-t4'] = 0.10,
        ['mtn-addon-boss-fire-spitter-t4'] = 0.10,
        ['mtn-addon-boss-piercing-biter-t5'] = 0.10,
        ['mtn-addon-boss-acid-biter-t5'] = 0.10,
        ['mtn-addon-boss-explosive-biter-t5'] = 0.10,
        ['mtn-addon-boss-poison-biter-t5'] = 0.10,
        ['mtn-addon-boss-fire-biter-t5'] = 0.10,
        ['mtn-addon-boss-piercing-spitter-t5'] = 0.10,
        ['mtn-addon-boss-acid-spitter-t5'] = 0.10,
        ['mtn-addon-boss-explosive-spitter-t5'] = 0.10,
        ['mtn-addon-boss-poison-spitter-t5'] = 0.10,
        ['mtn-addon-boss-fire-spitter-t5'] = 0.10,
        ['mtn-addon-boss-piercing-biter-t6'] = 0.10,
        ['mtn-addon-boss-acid-biter-t6'] = 0.10,
        ['mtn-addon-boss-explosive-biter-t6'] = 0.10,
        ['mtn-addon-boss-poison-biter-t6'] = 0.10,
        ['mtn-addon-boss-fire-biter-t6'] = 0.10,
        ['mtn-addon-boss-piercing-spitter-t6'] = 0.10,
        ['mtn-addon-boss-acid-spitter-t6'] = 0.10,
        ['mtn-addon-boss-explosive-spitter-t6'] = 0.10,
        ['mtn-addon-boss-poison-spitter-t6'] = 0.10,
        ['mtn-addon-boss-fire-spitter-t6'] = 0.10,
        ['mtn-addon-boss-piercing-biter-t7'] = 0.10,
        ['mtn-addon-boss-acid-biter-t7'] = 0.10,
        ['mtn-addon-boss-explosive-biter-t7'] = 0.10,
        ['mtn-addon-boss-poison-biter-t7'] = 0.10,
        ['mtn-addon-boss-fire-biter-t7'] = 0.10,
        ['mtn-addon-boss-piercing-spitter-t7'] = 0.10,
        ['mtn-addon-boss-acid-spitter-t7'] = 0.10,
        ['mtn-addon-boss-explosive-spitter-t7'] = 0.10,
        ['mtn-addon-boss-poison-spitter-t7'] = 0.10,
        ['mtn-addon-boss-fire-spitter-t7'] = 0.10,
    }
    unit_settings.scale_worms_by_health =
    {
        ['land-mine'] = 0.5, -- not active as of now
        ['gun-turret'] = 0.5, -- not active as of now
        ['flamethrower-turret'] = 0.4, -- not active as of now
        ['artillery-turret'] = 0.25, -- not active as of now
        ['small-worm-turret'] = 0.8,
        ['medium-worm-turret'] = 0.6,
        ['big-worm-turret'] = 0.3,
        ['behemoth-worm-turret'] = 0.3,
        ['mtn-addon-small-explosive-worm-turret'] = 0.50,
        ['mtn-addon-small-fire-worm-turret'] = 0.50,
        ['mtn-addon-small-piercing-worm-turret'] = 0.50,
        ['mtn-addon-small-poison-worm-turret'] = 0.50,
        ['mtn-addon-small-electric-worm-turret'] = 0.50,
        ['mtn-addon-medium-explosive-worm-turret'] = 0.25,
        ['mtn-addon-medium-fire-worm-turret'] = 0.25,
        ['mtn-addon-medium-piercing-worm-turret'] = 0.25,
        ['mtn-addon-medium-poison-worm-turret'] = 0.25,
        ['mtn-addon-medium-electric-worm-turret'] = 0.25,
        ['mtn-addon-big-explosive-worm-turret'] = 0.1,
        ['mtn-addon-big-fire-worm-turret'] = 0.1,
        ['mtn-addon-big-piercing-worm-turret'] = 0.1,
        ['mtn-addon-big-poison-worm-turret'] = 0.1,
        ['mtn-addon-big-electric-worm-turret'] = 0.1,
        ['mtn-addon-giant-worm-turret'] = 0.05,
    }
end

function Public.set_worm_raffle()
    local unit_settings = WD.get('unit_settings')
    unit_settings.custom_worm_raffle = set_worm_raffle_token
end

function Public.find_rocks_and_slowly_remove()
    local active_surface_index = Public.get('active_surface_index')
    local surface = game.get_surface(active_surface_index)
    if not (surface and surface.valid) then
        return
    end

    local ents = surface.find_entities_filtered({ type = 'simple-entity' })
    if ents and #ents > 0 then
        Public.set('rocks_to_remove', ents)
    end
end

function Public.are_rocks_cleared(collection)
    local rocks_to_remove = Public.get('rocks_to_remove')
    if rocks_to_remove and next(rocks_to_remove) then
        return false
    end
    if collection.clear_rocks then
        return true
    end

    collection.clear_rocks = true
    Public.find_rocks_and_slowly_remove()
    rocks_to_remove = Public.get('rocks_to_remove')
    return not rocks_to_remove or not next(rocks_to_remove)
end

function Public.find_void_tiles_and_replace()
    local active_surface_index = Public.get('active_surface_index')
    local surface = game.get_surface(active_surface_index)
    if not (surface and surface.valid) then
        return
    end

    if not Public.get('find_void_tiles_and_replace') then
        Public.set('find_void_tiles_and_replace', true)

        local cp = Collapse.get_position()
        local rp = Collapse.get_reverse_position()
        if not cp or not rp then
            return
        end

        local area = Orient.named_aabb((-Orient.zone_width() / 2) + 10, Orient.progression(rp), (Orient.zone_width() / 2) - 10, Orient.progression(cp))

        local tiles = surface.find_tiles_filtered({ area = area, name = { 'out-of-map', 'water', 'deepwater', 'water-green', 'deepwater-green', 'void-tile', 'lava-hot' } })
        if tiles and #tiles > 0 then
            Public.set('tiles_to_replace', tiles)
        end
    end
end

local difficulty_balance =
{
    [1] = { max_active_biters = 768, threat_gain = 1.2, early_wave_interval = 4500, late_wave_interval = 3600, player_step = 60, minimum_wave_interval = 2000 },
    [2] = { max_active_biters = 845, threat_gain = 2, early_wave_interval = 3000, late_wave_interval = 2600, player_step = 45, minimum_wave_interval = 1800 },
    [3] = { max_active_biters = 1000, threat_gain = 4, early_wave_interval = 2600, late_wave_interval = 2200, player_step = 30, minimum_wave_interval = 1600 }
}

local function get_difficulty_balance(index)
    return difficulty_balance[index] or difficulty_balance[2]
end

local function should_skip_difficulty_update()
    return Public.get('final_battle') or Public.get('pre_final_battle') or Public.get('game_lost')
end

local function get_difficulty_context()
    local Diff = Difficulty.get()
    if not Diff then
        return
    end

    local difficulty = Public.get('difficulty')
    if not difficulty then
        return
    end

    if not Diff.value then
        Diff.value = 0.1
    end

    local wave_defense_table = WD.get_table()
    local player_count = calc_players()

    return
    {
        Diff = Diff,
        balance = get_difficulty_balance(Diff.index),
        difficulty = difficulty,
        wave_defense_table = wave_defense_table,
        check_if_threat_below_zero = Public.get('check_if_threat_below_zero'),
        collapse_amount = Public.get('collapse_amount'),
        collapse_speed = Public.get('collapse_speed'),
        mining_bonus_till_wave = Public.get('mining_bonus_till_wave'),
        mining_bonus = Public.get('mining_bonus'),
        disable_mining_boost = Public.get('disable_mining_boost'),
        wave_number = WD.get_wave(),
        player_count = player_count
    }
end

local function apply_max_active_biters(context)
    local wave_defense_table = context.wave_defense_table
    if wave_defense_table.enforce_max_active_biters then
        return
    end

    local max_active_biters = context.balance.max_active_biters + context.player_count * (90 * context.Diff.value)
    if max_active_biters >= 4000 then
        max_active_biters = 4000
    end
    wave_defense_table.max_active_biters = max_active_biters
end

local function apply_threat_gain_multiplier(context)
    context.wave_defense_table.threat_gain_multiplier = context.balance.threat_gain + context.player_count * context.Diff.value * 0.1
end

local function compute_collapse_amount(context)
    local amount = context.player_count * context.difficulty.multiply + 2
    amount = Math.floor(amount)

    if amount < context.difficulty.lowest then
        amount = context.difficulty.lowest
    elseif amount > context.difficulty.highest then
        amount = context.difficulty.highest
    end

    if Orient.is_horizontal() then
        amount = Math.floor(amount * Orient.zone_width() / Public.zone_settings.zone_width + 0.5)
        if amount < 1 then
            amount = 1
        end
    end

    return amount
end

local function compute_wave_interval(context)
    local wave_interval = context.balance.late_wave_interval - context.player_count * context.balance.player_step
    if context.wave_number < 100 then
        wave_interval = context.balance.early_wave_interval - context.player_count * context.balance.player_step
    end

    local threat_floor_applied = false
    local threat_check = false
    if context.check_if_threat_below_zero then
        threat_check = context.wave_defense_table.threat <= 0
    end

    if wave_interval < context.balance.minimum_wave_interval then
        wave_interval = context.balance.minimum_wave_interval
        threat_floor_applied = true
    end

    if threat_check then
        wave_interval = context.balance.minimum_wave_interval
        threat_floor_applied = true
    end

    return wave_interval, threat_check, threat_floor_applied
end

local function log_wave_interval(context, wave_interval, threat_check, threat_floor_applied)
    local debug_key =
        table.concat(
            {
                tostring(context.Diff.index or 'nil'),
                tostring(context.player_count or 'nil'),
                tostring(wave_interval or 'nil'),
                tostring(threat_check),
                tostring(threat_floor_applied)
            },
            ':'
        )

    local previous_debug_key = Public.get('difficulty_wave_interval_debug')
    local should_log = previous_debug_key ~= debug_key

    if context.player_count < 0 then
        should_log = true
    end

    if context.Diff.index ~= 1 and context.Diff.index ~= 2 and context.Diff.index ~= 3 then
        should_log = true
    end

    if should_log then
        Public.set('difficulty_wave_interval_debug', debug_key)
        Server.output_script_data(
            'Difficulty interval: diff='
            .. tostring(context.Diff.index)
            .. ', wave='
            .. tostring(context.wave_number)
            .. ', players='
            .. tostring(context.player_count)
            .. ', interval='
            .. tostring(wave_interval)
            .. ', threat_check='
            .. tostring(threat_check)
            .. ', threat_floor='
            .. tostring(threat_floor_applied)
        )
    end
end

local function apply_collapse_settings(context, amount)
    if context.collapse_amount then
        Collapse.set_amount(context.collapse_amount)
    else
        Collapse.set_amount(amount)
    end

    if context.collapse_speed then
        Collapse.set_speed(context.collapse_speed)
        return
    end

    if context.player_count >= 1 and context.player_count <= 8 then
        Collapse.set_speed(8)
    elseif context.player_count > 8 and context.player_count <= 20 then
        Collapse.set_speed(7)
    elseif context.player_count > 20 and context.player_count <= 35 then
        Collapse.set_speed(6)
    elseif context.player_count > 35 then
        Collapse.set_speed(5)
    end
end

local function apply_mining_bonus(context)
    if context.player_count < 1 or context.disable_mining_boost then
        return
    end

    local force = game.forces.player
    local previous_mining_bonus = Public.get('previous_mining_bonus') or 0
    local mining_bonus = 0

    force.manual_mining_speed_modifier = force.manual_mining_speed_modifier - previous_mining_bonus
    if force.manual_mining_speed_modifier < 0 then
        force.manual_mining_speed_modifier = 0
    end

    if context.wave_number >= context.mining_bonus_till_wave then
        Server.output_script_data('Mining bonus is disabled, as the wave number is ' .. context.wave_number .. ' and mining_bonus_till_wave is ' .. context.mining_bonus_till_wave)
        Server.output_script_data('Force manual mining speed modifier is now: ' .. force.manual_mining_speed_modifier)
        Public.set('disable_mining_boost', true)
        Public.set('previous_mining_bonus', 0)
        return
    end

    if context.player_count <= 10 then
        mining_bonus = mining_bonus + 3
    elseif context.player_count <= 20 then
        mining_bonus = mining_bonus + 1
    else
        mining_bonus = mining_bonus + 0
    end

    if mining_bonus ~= previous_mining_bonus then
        Server.output_script_data('Mining bonus changed from ' .. previous_mining_bonus .. ' to ' .. mining_bonus)
    end

    force.manual_mining_speed_modifier = force.manual_mining_speed_modifier + mining_bonus
    if force.manual_mining_speed_modifier < 0 then
        force.manual_mining_speed_modifier = 0
    end

    Public.set('previous_mining_bonus', mining_bonus)
    Public.set('mining_bonus', mining_bonus)
end

function Public.has_correct_quality_unlocked(quality)
    local force = game.forces.player

    if quality == 'normal' then
        return true
    end

    for tech_name, qualities in pairs(quality_rank) do
        for _, q in pairs(qualities) do
            if q == quality then
                local tech = force.technologies[tech_name]
                return tech and tech.researched
            end
        end
    end

    return false
end

function Public.set_difficulty()
    if should_skip_difficulty_update() then
        return
    end

    local context = get_difficulty_context()
    if not context then
        return
    end

    apply_max_active_biters(context)
    apply_threat_gain_multiplier(context)

    local amount = compute_collapse_amount(context)
    local wave_interval, threat_check, threat_floor_applied = compute_wave_interval(context)
    context.wave_defense_table.wave_interval = wave_interval
    log_wave_interval(context, wave_interval, threat_check, threat_floor_applied)

    apply_collapse_settings(context, amount)
    apply_mining_bonus(context)
end

function Public.render_direction(surface, reversed)
    local counter = Public.get('soft_reset_counter')
    local text = { 'mtn_v3_map.welcome' }

    local welcome_target = Orient.world(0, 10)
    local season_dy = 4
    if counter then
        season_dy = 6
    end
    local season_target = { x = welcome_target.x, y = welcome_target.y + season_dy }

    Public.set(
        'current_season',
        rendering.draw_text
        {
            text = { 'mtn_v3_map.season', Public.get_stateful('season') },
            surface = surface,
            target = season_target,
            color = { r = 0.98, g = 0.77, b = 0.22 },
            scale = 3,
            font = 'heading-1',
            alignment = 'center',
            scale_with_zoom = false
        }
    )

    Task.set_timeout_in_ticks(25, do_season_fix_token, {})
    Task.set_timeout_in_ticks(50, do_season_fix_token, {})

    if counter then
        Public.set('counter',
            rendering.draw_text
            {
                text = { 'mtn_v3_map.welcome_run', counter },
                surface = surface,
                target = welcome_target,
                color = FunctionColor,
                scale = 3,
                font = 'heading-1',
                alignment = 'center',
                scale_with_zoom = false
            })
    else
        Public.set('counter', rendering.draw_text
            {
                text = text,
                surface = surface,
                target = welcome_target,
                color = FunctionColor,
                scale = 3,
                font = 'heading-1',
                alignment = 'center',
                scale_with_zoom = false
            })
    end

    local x_min = -Orient.zone_width() / 2
    local x_max = Orient.zone_width() / 2
    local arrow = Orient.arrow_text()
    local attack_pos = Orient.world(0, reversed and Orient.spawn_len(-70) or Orient.spawn_len(70))
    if Orient.is_horizontal() then
        local mid = Orient.world(0, reversed and Orient.spawn_len(-40) or Orient.spawn_len(40))
        attack_pos = { x = mid.x, y = mid.y - 6 }
    end

    if reversed then
        local inc = 0
        for i = 1, 5 do
            Public.set('direction_' .. i,
                rendering.draw_text
                {
                    text = arrow,
                    surface = surface,
                    target = Orient.world(0, Orient.spawn_len(-20) - inc),
                    color = FunctionColor,
                    scale = 3,
                    font = 'heading-1',
                    alignment = 'center',
                    scale_with_zoom = false
                })
            inc = inc + Orient.spawn_len(10)
        end
        Public.set('direction_attack', rendering.draw_text
            {
                text = { 'mtn_v3_map.biters_will_attack_this_area' },
                surface = surface,
                target = attack_pos,
                color = FunctionColor,
                scale = 3,
                font = 'heading-1',
                alignment = 'center',
                scale_with_zoom = false
            })
        local beam_a = Orient.world(x_min, Orient.spawn_len(-74))
        local beam_b = Orient.world(x_max, Orient.spawn_len(-74))
        surface.create_entity({ name = 'electric-beam', position = beam_a, source = beam_a, target = beam_b })
        surface.create_entity({ name = 'electric-beam', position = beam_a, source = beam_a, target = beam_b })
    else
        local inc = 0
        for i = 1, 5 do
            Public.set('direction_' .. i, rendering.draw_text
                {
                    text = arrow,
                    surface = surface,
                    target = Orient.world(0, Orient.spawn_len(20) + inc),
                    color = FunctionColor,
                    scale = 3,
                    font = 'heading-1',
                    alignment = 'center',
                    scale_with_zoom = false
                })
            inc = inc + Orient.spawn_len(10)
        end
        Public.set('direction_attack', rendering.draw_text
            {
                text = { 'mtn_v3_map.biters_will_attack_this_area' },
                surface = surface,
                target = attack_pos,
                color = FunctionColor,
                scale = 3,
                font = 'heading-1',
                alignment = 'center',
                scale_with_zoom = false
            })
        local beam_a = Orient.world(x_min, Orient.spawn_len(74))
        local beam_b = Orient.world(x_max, Orient.spawn_len(74))
        surface.create_entity({ name = 'electric-beam', position = beam_a, source = beam_a, target = beam_b })
        surface.create_entity({ name = 'electric-beam', position = beam_a, source = beam_a, target = beam_b })
    end
end

function Public.boost_difficulty()
    local difficulty_set = Public.get('difficulty_set')
    if difficulty_set then
        return
    end

    local force = game.forces.player

    force.character_running_speed_modifier = force.character_running_speed_modifier + 0.15
    force.manual_crafting_speed_modifier = force.manual_crafting_speed_modifier + 0.15
    Public.set('coin_amount', 1)
    Public.set('upgrades').flame_turret.limit = 12
    Public.set('upgrades').landmine.limit = 50
    Public.set('locomotive_health', 10000)
    Public.set('locomotive_max_health', 10000)
    Public.set('bonus_xp_on_join', 500)
    WD.set('next_wave', game.tick + 3600 * 15)
    Public.set('spidertron_unlocked_at_zone', 10)
    WD.set_normal_unit_current_health(1.2)
    WD.set_unit_health_increment_per_wave(0.30)
    WD.set_boss_unit_current_health(2)
    WD.set_boss_health_increment_per_wave(1.5)
    WD.set('death_mode', false)
    Public.set('difficulty_set', true)
end

function Public.set_wd_surface_index()
    local active_surface_index = Public.get('active_surface_index')
    WD.set('surface_index', active_surface_index)
end

function Public.set_spawn_position()
    local collapse_pos = Collapse.get_position()
    local locomotive = Public.get('locomotive')
    local final_battle = Public.get('final_battle')
    if final_battle then
        return
    end
    if not locomotive or not locomotive.valid then
        return
    end
    --TODO check if final battle
    local l = locomotive.position

    local retries = 0

    local function check_tile(surface, tile, tbl, inc)
        if not (surface and surface.valid) then
            return false
        end
        if not tile then
            return false
        end
        local get_tile = surface.get_tile(tile)
        if not get_tile or not get_tile.valid or get_tile.name == 'out-of-map' or get_tile.name == 'void-tile' then
            remove(tbl, inc - inc + 1)
            return true
        else
            return false
        end
    end

    ::retry::

    local y_value_position = Public.get('y_value_position')
    local locomotive_positions = Public.get('locomotive_pos')
    local total_pos = #locomotive_positions.tbl

    local active_surface_index = Public.get('active_surface_index')
    local surface = game.surfaces[active_surface_index]
    if not (surface and surface.valid) then
        return
    end

    local spawn_near_collapse = Public.get('spawn_near_collapse')

    if spawn_near_collapse.active then
        local collapse_position = surface.find_non_colliding_position('rocket-silo', collapse_pos, 64, 2)
        if not collapse_position then
            collapse_position = surface.find_non_colliding_position('solar-panel', collapse_pos, 32, 2)
        end
        if not collapse_position then
            collapse_position = surface.find_non_colliding_position('steel-chest', collapse_pos, 32, 2)
        end
        local sizeof = locomotive_positions.tbl[total_pos - total_pos + 1]
        if not sizeof then
            goto continue
        end

        if check_tile(surface, sizeof, locomotive_positions.tbl, total_pos) then
            retries = retries + 1
            if retries == 2 then
                goto continue
            end
            goto retry
        end

        local locomotive_position = surface.find_non_colliding_position('steel-chest', sizeof, 128, 1)
        local distance_from = Math.floor(math2d.position.distance(locomotive_position, locomotive.position))
        local l_y = Orient.progression(l)
        local t_y = Orient.progression(locomotive_position)
        local c_y = Orient.progression(collapse_pos)
        local adjusted_zones = Public.get('adjusted_zones')

        local compare_pos
        local compare_next
        if adjusted_zones.reversed then
            compare_pos = l_y - t_y >= spawn_near_collapse.compare
            compare_next = c_y - t_y >= spawn_near_collapse.compare_next
        else
            compare_pos = l_y - t_y <= spawn_near_collapse.compare
            compare_next = c_y - t_y <= spawn_near_collapse.compare_next
        end

        if total_pos > spawn_near_collapse.total_pos then
            if compare_pos then
                if locomotive_position then
                    if check_tile(surface, sizeof, locomotive_positions.tbl, total_pos) then
                        debug_str('total_pos was higher - found oom')
                        retries = retries + 1
                        if retries == 2 then
                            goto continue
                        end
                        goto retry
                    end
                    debug_str('total_pos was higher - spawning at locomotive_position')
                    WD.set_spawn_position(locomotive_position)
                end
            elseif compare_next then
                if distance_from >= spawn_near_collapse.distance_from then
                    local success = check_tile(surface, locomotive_position, locomotive_positions.tbl, total_pos)
                    if success then
                        debug_str('distance_from was higher - found oom')
                        return
                    end
                    debug_str('distance_from was higher - spawning at locomotive_position')
                    WD.set_spawn_position(Orient.offset(collapse_pos, Orient.lateral(locomotive_position), -y_value_position))
                else
                    debug_str('distance_from was lower - spawning at locomotive_position')
                    WD.set_spawn_position(Orient.offset(collapse_pos, Orient.lateral(locomotive_position), -y_value_position))
                end
            else
                if collapse_position then
                    debug_str('total_pos was higher - spawning at collapse_position')
                    collapse_position = Orient.offset(collapse_position, 0, -y_value_position)
                    WD.set_spawn_position(collapse_position)
                end
            end
        else
            if collapse_position then
                debug_str('total_pos was lower - spawning at collapse_position')
                collapse_position = Orient.offset(collapse_position, 0, -y_value_position)
                WD.set_spawn_position(collapse_position)
            end
        end
    end

    ::continue::
end

local function on_marked_for_deconstruction(event)
    local entity = event.entity
    if not entity or not entity.valid then
        return
    end

    if not event.player_index then
        return
    end

    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    if player.surface.name:find('platform') then
        return
    end


    if player.controller_type == defines.controllers.remote then
        entity.cancel_deconstruction(player.force, player)
        player.print({ 'mtn_v3_map.you_cannot_deconstruct_while_in_remote_view' }, { r = 1, g = 0.5, b = 0.5 })
    end
end


function Public.on_player_joined_game(event)
    local players = Public.get('players')
    local player = game.players[event.player_index]
    local starting_planet = Public.get_planet()

    Difficulty.clear_top_frame(player)
    Modifiers.update_player_modifiers(player)
    local active_surface_index = Public.get('active_surface_index')
    local surface = game.surfaces[active_surface_index or starting_planet]

    local current_task = Public.get('current_task')
    if not current_task.done then
        Score.init_player_table(player, true)
        Modifiers.reset_player_modifiers(player)
        WD.destroy_wave_gui(player)
        ICMinimap.kill_minimap(player)
        Event.raise(Public.events.reset_map, { player_index = player.index })
        Public.add_player_to_permission_group(player, 'init_island', true)
    end

    if player.online_time < 1 then
        if not players[player.index] then
            players[player.index] = {}
        end
        local message = ({ 'main.greeting', player.name })
        Alert.alert_player(player, 15, message, nil, nil, nil, 'personal')
        if Public.get('death_mode') then
            local death_message = ({ 'main.death_mode_warning' })
            Alert.alert_player(player, 15, death_message, nil, nil, nil, 'personal')
        end
        player.clear_items_inside()
        -- if Public.is_modded then
        --     draw_notice_frame(player)
        -- end

        for item, data in pairs(this.starting_items) do
            local stack = { name = item, count = data.quality and 1 or data.count }
            if data.quality then
                stack.quality = data.quality
            end
            player.insert(stack)
        end
    end

    ICW_Func.is_minimap_valid(player, surface)

    if not surface or not surface.valid then
        Server.output_script_data_error('No surface found for player ' .. player.name)
        Server.output_script_data_error('current_task: ' .. serpent.block(current_task))
        return
    end

    if current_task.done then
        -- This has to exist until the desync is fixed...
        if not players[player.index] then
            players[player.index] = {}
        end
        if not players[player.index].got_start_kit then
            Public.equip_players(player, Public.get_func('starting_items'), false)
        end
    end

    if player.online_time < 1 then
        local pos = surface.find_non_colliding_position('character', game.forces.player.get_spawn_position(surface), 3, 0)
        if pos then
            Public.teleport_player(player, pos, surface)
        else
            pos = game.forces.player.get_spawn_position(surface)
            Public.teleport_player(player, pos, surface)
        end
    else
        if player.physical_surface and player.physical_surface.valid and player.physical_surface.index == surface.index and Collapse.has_collapse_started() then
            local p = { x = player.physical_position.x, y = player.physical_position.y }
            local get_tile = player.physical_surface.get_tile(p.x, p.y)
            if not get_tile or not get_tile.valid or get_tile.name == 'out-of-map' or get_tile.name == 'void-tile' then
                local pos = surface.find_non_colliding_position('character', game.forces.player.get_spawn_position(surface), 3, 0)
                if pos then
                    Public.teleport_player(player, pos, surface)
                else
                    pos = game.forces.player.get_spawn_position(surface)
                    Public.teleport_player(player, pos, surface)
                end
            end
        end
    end

    local locomotive = Public.get('locomotive')

    if not locomotive or not locomotive.valid then
        return
    end

    if player.online_time < 1 or (player.physical_surface and player.physical_surface.valid and player.physical_surface.index == surface.index and Collapse.has_collapse_started()) then
        local adjusted_zones = Public.get('adjusted_zones')
        local distance_from_train
        if adjusted_zones.reversed then
            distance_from_train = Orient.progression(player.physical_position) < Orient.progression(locomotive.position)
        else
            distance_from_train = Orient.progression(player.physical_position) > Orient.progression(locomotive.position)
        end

        if distance_from_train then
            local pos = surface.find_non_colliding_position('character', game.forces.player.get_spawn_position(surface), 3, 0)
            if pos then
                Public.teleport_player(player, pos, surface)
            else
                pos = game.forces.player.get_spawn_position(surface)
                Public.teleport_player(player, pos, surface)
            end
        end
    end

    -- if player.surface.name == 'nauvis' or player.surface.index == '1' then
    --     local pos = surface.find_non_colliding_position('character', game.forces.player.get_spawn_position(surface), 3, 0)
    --     if pos then
    --         player.teleport(pos, surface)
    --     else
    --         pos = game.forces.player.get_spawn_position(surface)
    --         player.teleport(pos, surface)
    --     end
    -- end
end

function Public.on_player_created(event)
    local player = game.players[event.player_index]
    draw_notice_frame(player)
end

function Public.on_player_left_game()
    Public.set_difficulty()
end

function Public.is_creativity_mode_on()
    local creative_enabled = Misc.get('creative_enabled')
    if creative_enabled then
        WD.set('next_wave', 1000)
        Public.set_difficulty()
    end
end

local train_spawner_names

function Public.check_for_spawners_on_train()
    local carriages = ICW.get('carriages')
    local icw_locomotive = Public.get('icw_locomotive')
    local surface = icw_locomotive and icw_locomotive.surface
    if not carriages or not surface or not surface.valid then
        return
    end

    if not train_spawner_names then
        train_spawner_names = {}
        local spawners = prototypes.get_entity_filtered({ { filter = 'type', type = 'unit-spawner' } })
        for name in pairs(spawners) do
            train_spawner_names[#train_spawner_names + 1] = name
        end
        local captive = prototypes.entity['captive-biter-spawner']
        if captive and captive.type ~= 'unit-spawner' then
            train_spawner_names[#train_spawner_names + 1] = captive.name
        end
    end
    if #train_spawner_names == 0 then
        return
    end

    for _, carriage in pairs(carriages) do
        local new_area = carriage.new_area
        if new_area and carriage.top_y then
            local area =
            {
                left_top = { x = new_area.left_top.x, y = new_area.left_top.y },
                right_bottom = { x = new_area.right_bottom.x, y = carriage.top_y }
            }
            local entities = surface.find_entities_filtered({ area = area, name = train_spawner_names })
            for _, entity in pairs(entities) do
                if entity.valid then
                    entity.destroy()
                end
            end
        end
    end
end

function Public.disable_creative()
    Misc.set('creative_enabled', false)
end

function Public.on_player_respawned(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local starting_planet = Public.get_planet()
    if starting_planet ~= 'nauvis' then
        if player.physical_surface.name == 'nauvis' then
            local active_surface_index = Public.get('active_surface_index')
            local surface = game.surfaces[active_surface_index]
            if not surface or not surface.valid then
                return
            end

            local pos = surface.find_non_colliding_position('character', game.forces.player.get_spawn_position(surface), 3, 0)
            if pos then
                Public.teleport_player(player, pos, surface)
            else
                pos = game.forces.player.get_spawn_position(surface)
                Public.teleport_player(player, pos, surface)
            end
        end
    end

    if player.character and player.character.valid then
        Task.set_timeout_in_ticks(15, boost_movement_speed_on_respawn, { player = player })
        player.character.health = Math.round(player.character.health * health_values[Math.random(1, #health_values)])
        player.print({ random_respawn_messages[Math.random(1, #random_respawn_messages)] })
    end
end

function Public.on_player_driving_changed_state(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local entity = event.entity
    if not entity or not entity.valid then
        return
    end

    local unit_number = entity.unit_number

    local wagons_in_the_wild = Public.get('wagons_in_the_wild')
    if not wagons_in_the_wild or not next(wagons_in_the_wild) then
        return
    end

    local wagon = wagons_in_the_wild[unit_number]
    if not wagon or not wagon.valid then
        wagons_in_the_wild[unit_number] = nil
        return
    end

    wagon.destructible = true

    wagons_in_the_wild[unit_number] = nil
end

function Public.on_pre_player_toggled_map_editor(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    if player.name == 'Gerkiz' or not game.is_multiplayer() then
        return
    end

    if this.editor_mode[player.index] then
        return
    end

    this.editor_mode[player.index] = true

    player.toggle_map_editor()
    Task.set_timeout_in_ticks(5, exit_editor_mode_token, { player_index = player.index })
end

function Public.on_player_changed_surface(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    local force = game.forces.player
    if force.technologies['rocket-silo'].researched then
        return
    end

    if player.controller_type == defines.controllers.remote then
        return
    end

    if player.controller_type == defines.controllers.spectator then
        return
    end

    local surface_index = event.surface_index
    if not surface_index then
        Server.output_script_data('No surface index found - old one was removed.')
    end

    -- local starting_planet = Public.get_planet()

    -- local active_surface_index = Public.get('active_surface_index')
    -- local surface = game.surfaces[active_surface_index or starting_planet]

    -- if player.physical_surface.name == 'nauvis' or player.physical_surface.index == '1' then
    --     local pos = surface.find_non_colliding_position('character', game.forces.player.get_spawn_position(surface), 3, 0)
    --     if pos then
    --         player.teleport(pos, surface)
    --     else
    --         pos = game.forces.player.get_spawn_position(surface)
    --         player.teleport(pos, surface)
    --     end
    -- end
end

function Public.hinder_buildings_on_planet(event)
    local entity = event.entity
    if not entity or not entity.valid then
        return
    end

    local starting_planet = Public.get_planet()

    if string.sub(entity.surface.name, 0, #starting_planet) == Public.init_name then
        entity.destroy()
        return
    end

    if string.sub(entity.surface.name, 0, #starting_planet) ~= starting_planet then
        return
    end

    local position = entity.position

    if disabled_ents[entity.name] then
        if event.player_index then
            local player = game.get_player(event.player_index)
            if player and player.valid then
                player.create_local_flying_text(
                    {
                        position = entity.position,
                        text = { 'mtn_v3_map.cannot_build_on_main_surface', entity.localised_name },
                        color = { 255, 0, 0 },
                    }
                )

                player.physical_surface.spill_item_stack({ position = position, stack = { name = entity.name, count = 1, quality = 'normal' } })
            end
        else
            local robot = event.robot
            if robot and robot.valid then
                robot.surface.create_entity(
                    {
                        name = 'compi-speech-bubble',
                        position = entity.position,
                        text = { 'mtn_v3_map.cannot_build_on_main_surface', entity.localised_name },
                        source = robot,
                        lifetime = 200
                    }
                )
                robot.surface.spill_item_stack({ position = entity.position, stack = { name = entity.name, count = 1 } })
            end
        end

        entity.destroy()
        return
    end
end

function Public.on_player_changed_position(event)
    local active_surface_index = Public.get('active_surface_index')
    if not active_surface_index then
        return
    end
    local player = game.players[event.player_index]
    if not player or not player.valid then
        return
    end

    local position = player.physical_position

    if Orient.is_interior(position) then
        return
    end

    if not Orient.in_map_width(position) then
        return
    end

    if player.controller_type == defines.controllers.spectator or player.controller_type == defines.controllers.cutscene then
        return
    end
    local starting_planet = Public.get_planet()

    if string.sub(player.physical_surface.name, 0, #starting_planet) ~= starting_planet then
        return
    end

    local surface = game.surfaces[active_surface_index]
    local adjusted_zones = Public.get('adjusted_zones')

    local p = { x = player.physical_position.x, y = player.physical_position.y }
    local config_tile = Public.get('void_or_tile')
    if config_tile == 'lab-dark-2' then
        local get_tile = surface.get_tile(p.x, p.y)
        if get_tile and get_tile.valid and get_tile.name == 'lab-dark-2' then
            if Math.random(1, 2) == 1 then
                if Math.random(1, 2) == 1 then
                    show_text('This path is not for players!', p, surface, player)
                end
                player.physical_surface.create_entity({ name = 'fire-flame', position = player.physical_position })
                player.character.health = player.character.health - tile_damage
                if player.character.health == 0 then
                    player.character.die()
                    local message = ({ 'main.death_message_' .. Math.random(1, 7), player.name })
                    game.print(message, { color = FunctionColor })
                end
            end
        end
    end

    if adjusted_zones.reversed then
        if Orient.progression(position) < Orient.spawn_len(-74) and Orient.in_map_width(position) then
            if player.character ~= nil then
                Public.teleport_player(player, Orient.offset(position, 0, 1), surface)
            end
            player.print(({ 'main.forcefield' }), { color = FunctionColor })
            if player.character then
                player.character.health = player.character.health - 5
                player.character.surface.create_entity({ name = 'water-splash', position = position })
                if player.character.health <= 0 then
                    player.character.die('enemy')
                end
            end
        end
    else
        if Orient.progression(position) >= Orient.spawn_len(74) and Orient.in_map_width(position) then
            if player.character ~= nil then
                Public.teleport_player(player, Orient.offset(position, 0, -1), surface)
            end
            player.print(({ 'main.forcefield' }), { color = FunctionColor })
            if player.character then
                player.character.health = player.character.health - 5
                player.character.surface.create_entity({ name = 'water-splash', position = position })
                if player.character.health <= 0 then
                    player.character.die('enemy')
                end
            end
        end
    end
end

local disable_recipes = function (force)
    force.recipes['cargo-wagon'].enabled = false
    force.recipes['fluid-wagon'].enabled = false
    force.recipes['car'].enabled = false
    force.recipes['tank'].enabled = false
    force.recipes['artillery-wagon'].enabled = false
    force.recipes['artillery-turret'].enabled = false
    force.recipes['artillery-shell'].enabled = false
    force.recipes['locomotive'].enabled = false
    force.recipes['pistol'].enabled = false
    force.recipes['discharge-defense-equipment'].enabled = false

    -- local current_planet = Public.get_planet()
    -- if Public.is_modded_pt2 and current_planet == 'fortress' then
    --     force.recipes['thruster'].enabled = false
    -- end
end

function Public.disable_tech()
    local force = game.forces.player
    if not Public.is_modded_pt2 then
        force.technologies['landfill'].enabled = false
    end
    force.technologies['spidertron'].enabled = false
    force.technologies['spidertron'].researched = false
    force.technologies['atomic-bomb'].enabled = false
    force.technologies['atomic-bomb'].researched = false
    force.technologies['artillery'].enabled = false
    force.technologies['artillery'].researched = false
    force.technologies['artillery-shell-range-1'].enabled = false
    force.technologies['artillery-shell-range-1'].researched = false
    force.technologies['artillery-shell-speed-1'].enabled = false
    force.technologies['artillery-shell-speed-1'].researched = false
    local space_age = Public.get('space_age')
    if space_age then
        force.technologies['artillery-shell-damage-1'].enabled = false
        force.technologies['artillery-shell-damage-1'].researched = false
        force.technologies['elevated-rail'].enabled = false
        force.technologies['elevated-rail'].researched = false
        force.technologies['rail-support-foundations'].enabled = false
        force.technologies['rail-support-foundations'].researched = false
        force.recipes['railgun-turret'].enabled = false
        force.recipes['thruster'].enabled = false
    end
    force.technologies['lamp'].researched = true
    force.technologies['railway'].researched = true
    force.technologies['land-mine'].enabled = false
    force.technologies['fluid-wagon'].enabled = false
    force.technologies['cliff-explosives'].enabled = false

    disable_recipes(force)
end

local disable_tech = Public.disable_tech

---@param event EventData.on_research_finished
function Public.on_research_finished(event)
    disable_tech()

    local research = event.research
    local bonus_drill = game.forces.bonus_drill
    local player = game.forces.player

    local research_name = research.name
    local force = research.force

    if event.tick > 2000 then
        if Public.get('print_tech_to_discord') and force.name == 'player' then
            Server.to_discord_embed_raw('<a:Modded:835932131036364810> ' .. research_name:gsub('^%l', string.upper) .. ' has been researched!')
        end
    end

    if research.name == 'toolbelt' then
        Public.set('toolbelt_researched_count', 10)
    end

    if research.name == 'rocket-silo' then
        for _, f in pairs(game.forces) do
            f.set_surface_hidden(game.surfaces.nauvis, false)
        end
    end



    if script.active_mods.quality and force.name == 'player' then
        local quality_list = Public.get('quality_list')
        if research.name == 'quality-module' then
            bonus_drill.technologies['quality-module'].researched = true
            quality_list[#quality_list + 1] = 'uncommon'
        end
        if research.name == 'quality-module-2' then
            bonus_drill.technologies['quality-module-2'].researched = true
            quality_list[#quality_list + 1] = 'rare'
        end
        if research.name == 'epic-quality' then
            bonus_drill.technologies['epic-quality'].researched = true
            quality_list[#quality_list + 1] = 'epic'
        end
        if research.name == 'legendary-quality' then
            bonus_drill.technologies['legendary-quality'].researched = true
            quality_list[#quality_list + 1] = 'legendary'
        end
    end

    local slots_bonus = 0
    for _, key in pairs({ 'buffs_collected', 'permanent_buffs_collected' }) do
        local collected = Public.get_stateful(key)
        if collected and collected.character_inventory_slots_bonus then
            slots_bonus = slots_bonus + collected.character_inventory_slots_bonus.count
        end
    end

    local toolbelt_researched_count = Public.get('toolbelt_researched_count') or 0
    research.force.character_inventory_slots_bonus = (player.mining_drill_productivity_bonus * 50) + toolbelt_researched_count + slots_bonus
    if bonus_drill and force ~= bonus_drill then
        bonus_drill.mining_drill_productivity_bonus = bonus_drill.mining_drill_productivity_bonus + 0.03
        if bonus_drill.mining_drill_productivity_bonus >= 3 then
            bonus_drill.mining_drill_productivity_bonus = 3
        end
    end

    local players = game.connected_players
    for i = 1, #players do
        local p = players[i]
        Modifiers.update_player_modifiers(p)
    end

    if research.name == 'steel-axe' then
        local msg = { 'mtn_v3_map.steel_axe_researched' }
        Alert.alert_all_players(30, msg, nil, 'achievement/tech-maniac', 0.6, 'global')
    end

    local force_name = research.force.name
    if not force_name then
        return
    end
    local flamethrower_damage = Public.get('flamethrower_damage')
    flamethrower_damage[force_name] = flamethrower_damage[force_name] or -0.85
    if research.name == 'military' then
        game.forces[force_name].set_turret_attack_modifier('flamethrower-turret', flamethrower_damage[force_name])
        game.forces[force_name].set_ammo_damage_modifier('flamethrower', flamethrower_damage[force_name])
    end

    if string.sub(research.name, 0, 18) == 'refined-flammables' then
        flamethrower_damage[force_name] = flamethrower_damage[force_name] + 0.10
        game.forces[force_name].set_turret_attack_modifier('flamethrower-turret', flamethrower_damage[force_name])
        game.forces[force_name].set_ammo_damage_modifier('flamethrower', flamethrower_damage[force_name])
    end
end

function Public.set_player_to_god(player)
    if player.character and player.character.valid then
        return false
    end

    if not player.character and player.controller_type ~= defines.controllers.spectator then
        player.print({ 'mtn_v3_map.spectate_character_required' }, { color = Color.warning })
        return false
    end

    local spectate = Public.get('spectate')

    if spectate[player.index] and spectate[player.index].delay and spectate[player.index].delay > game.tick then
        local cooldown = Math.floor((spectate[player.index].delay - game.tick) / 60) + 1 .. ' seconds!'
        player.print({ 'mtn_v3_map.retry_again_in', cooldown }, { color = Color.warning })
        return false
    end

    if spectate[player.index] then
        local old_group = game.permissions.get_group(spectate[player.index].old_group)
        if old_group then
            old_group.add_player(player)
        end
    end

    spectate[player.index] = nil

    local active_surface_index = Public.get('active_surface_index')
    local surface = game.get_surface(active_surface_index)
    if not surface or not surface.valid then
        Server.output_script_data('No surface found for player ' .. player.name .. '!')
        return false
    end

    local pos = surface.find_non_colliding_position('character', game.forces.player.get_spawn_position(surface), 3, 0)
    if pos then
        Public.teleport_player(player, pos, surface)
    else
        pos = game.forces.player.get_spawn_position(surface)
        Public.teleport_player(player, pos, surface)
    end

    player.set_controller({ type = defines.controllers.god })
    player.create_character()


    Event.raise(
        ServerCommands.events.bottom_quickbar_respawn_raise,
        {
            player_index = player.index
        }
    )

    Public.clear_spec_tag(player)

    game.print({ 'mtn_v3_map.is_no_longer_spectating', player.name })
    Server.to_discord_bold(table.concat { '*** ', '[Spectate] ' .. player.name .. ' is no longer spectating!', ' ***' })
    return true
end

function Public.set_player_to_spectator(player)
    if player.in_combat then
        player.print({ 'mtn_v3_map.you_are_in_combat_try_again_soon' }, { color = Color.warning })
        return false
    end


    if player.driving then
        return player.print({ 'mtn_v3_map.please_exit_the_vehicle_before_continuing' }, { color = Color.warning })
    end

    local spectate = Public.get('spectate')

    if not spectate[player.index] then
        spectate[player.index] =
        {
            verify = false
        }
        player.print({ 'mtn_v3_map.spectate_confirm' }, { color = Color.warning })
        return false
    end

    if player.character and player.character.valid then
        player.character.die()
    end

    spectate[player.index].old_group = player.permission_group.name

    local spectate_group = game.permissions.get_group('spectator')
    if spectate_group then
        spectate_group.add_player(player)
    end

    if player.tag ~= spectator_tag then
        this.spectator_tags[player.name] = player.tag
    end
    player.tag = spectator_tag
    player.set_controller({ type = defines.controllers.spectator })
    game.print({ 'mtn_v3_map.is_now_spectating', player.name })
    Server.to_discord_bold(table.concat { '*** ', '[Spectate] ' .. player.name .. ' is now spectating.', ' ***' })

    if spectate[player.index] and not spectate[player.index].delay then
        spectate[player.index].verify = true
        spectate[player.index].delay = game.tick + 3600
    end


    return true
end

Public.firearm_magazine_ammo = { name = 'firearm-magazine', count = 200 }
Public.piercing_rounds_magazine_ammo = { name = 'piercing-rounds-magazine', count = 200 }
Public.uranium_rounds_magazine_ammo = { name = 'uranium-rounds-magazine', count = 200 }
Public.light_oil_ammo = { name = 'light-oil', amount = 100 }
Public.artillery_shell_ammo = { name = 'artillery-shell', count = 15 }
Public.laser_turrent_power_source = { buffer_size = 2400000, power_production = 40000 }
Public.pause_waves_custom_callback_token = pause_waves_custom_callback_token
Public.x_marks_the_spot_custom_callback_token = x_marks_the_spot_custom_callback_token
Public.magicka_custom_callback_token = magicka_custom_callback_token
Public.fishy_callback_token = fishy_callback_token
Public.surface_validation_token = surface_validation_token

function Public.get_func(key)
    if key then
        return this[key]
    else
        return this
    end
end

function Public.show_all_gui(player)
    for _, child in pairs(player.gui.top.children) do
        child.visible = true
    end
end

function Public.clear_spec_tag(player)
    if player.tag == spectator_tag then
        player.tag = this.spectator_tags[player.name] or ''
    end
    this.spectator_tags[player.name] = nil
end

function Public.equip_players(player, starting_items, recreate)
    local players = Public.get('players')

    if player.character and player.character.valid then
        player.character.destroy()
    end
    player.clear_items_inside()
    if player.connected then
        if not players[player.index] then
            players[player.index] = {}
        end
        players[player.index].got_start_kit = true
        if not player.character then
            player.set_controller({ type = defines.controllers.god })
            player.create_character()
        end
        if player.character ~= nil then
            player.character.destructible = true
        end
        Modifiers.update_player_modifiers(player)
        if not recreate then
            starting_items = starting_items or this.starting_items
            if starting_items['modular-armor'] then
                local armor_data = starting_items['modular-armor']
                local armor_stack = { name = 'modular-armor', count = 1 }
                if armor_data.quality then
                    armor_stack.quality = armor_data.quality
                end
                player.insert(armor_stack)
            end

            for item, item_data in pairs(starting_items) do
                if item ~= 'modular-armor' then
                    local equip = prototypes.equipment[item]
                    local stack = { name = item, count = item_data.quality and 1 or item_data.count }
                    if item_data.quality then
                        stack.quality = item_data.quality
                    end
                    if equip then
                        local p_armor = player.get_inventory(defines.inventory.character_armor)
                        if p_armor and p_armor.valid and p_armor[1] and p_armor[1].valid_for_read and p_armor[1].grid and p_armor[1].grid.valid then
                            local put_count = item_data.quality and 1 or item_data.count
                            for _ = 1, put_count do
                                local put_stack = { name = item }
                                if item_data.quality then
                                    put_stack.quality = item_data.quality
                                end
                                p_armor[1].grid.put(put_stack)
                            end
                        else
                            player.insert(stack)
                        end
                    else
                        player.insert(stack)
                    end
                end
            end
        end
        Public.show_all_gui(player)
        Public.clear_spec_tag(player)
    else
        if player.character then
            player.character.destructible = true
        end
        players[player.index] = nil
        Session.clear_player(player)
        game.remove_offline_players({ player.index })
    end
end

function Public.reset_func_table()
    this.power_sources = { index = 1 }
    this.refill_turrets = { index = 1 }
    this.magic_crafters = { index = 1 }
    this.magic_fluid_crafters = { index = 1 }
    this.techs = {}
    this.limit_types = {}
    this.starting_items =
    {
        ['pistol'] =
        {
            count = 1
        },
        ['firearm-magazine'] =
        {
            count = 16
        },
        ['rail'] =
        {
            count = 16
        },
        ['wood'] =
        {
            count = 16
        },
        ['explosives'] =
        {
            count = 32
        }
    }
end

Gui.on_click(
    close_notice_frame_name,
    function (event)
        local player = event.player
        if not player or not player.valid then
            return
        end

        local screen = player.gui.screen[notice_frame_name]

        if screen and screen.valid then
            screen.destroy()
        end
    end)

local on_player_joined_game = Public.on_player_joined_game
local on_player_left_game = Public.on_player_left_game
local on_research_finished = Public.on_research_finished
local on_player_changed_position = Public.on_player_changed_position
local hinder_buildings_on_planet = Public.hinder_buildings_on_planet
local on_player_respawned = Public.on_player_respawned
local on_player_driving_changed_state = Public.on_player_driving_changed_state
local on_pre_player_toggled_map_editor = Public.on_pre_player_toggled_map_editor
local on_player_changed_surface = Public.on_player_changed_surface
local set_difficulty = Public.set_difficulty

Event.add(de.on_player_joined_game, on_player_joined_game)
Event.add(de.on_player_left_game, on_player_left_game)
Event.add(de.on_research_finished, on_research_finished)
Event.add(de.on_player_changed_position, on_player_changed_position)
Event.add(de.on_built_entity, hinder_buildings_on_planet)
Event.add(de.on_robot_built_entity, hinder_buildings_on_planet)
Event.add(de.on_player_respawned, on_player_respawned)
Event.add(de.on_player_driving_changed_state, on_player_driving_changed_state)
Event.add(de.on_pre_player_toggled_map_editor, on_pre_player_toggled_map_editor)
Event.add(de.on_player_changed_surface, on_player_changed_surface)
Event.add(de.on_player_cursor_stack_changed, on_player_cursor_stack_changed)
Event.add(de.on_chart_tag_added, on_chart_tag_added)
Event.add(de.on_marked_for_deconstruction, on_marked_for_deconstruction)
Event.on_nth_tick(10, do_refill_turrets)
Event.on_nth_tick(10, do_magic_crafters)
Event.on_nth_tick(10, do_magic_fluid_crafters)
Event.on_nth_tick(60, do_artillery_turrets_targets)
Event.on_nth_tick(25, do_beams_away)
Event.on_nth_tick(30, do_clear_enemy_spawners)
Event.on_nth_tick(35, do_clear_rocks_slowly)
Event.on_nth_tick(35, do_replace_tiles_slowly)
Event.on_nth_tick(200, do_custom_surface_funcs)
Event.on_nth_tick(60, set_difficulty)
Event.add(ServerCommands.events.on_wave_created, on_wave_created)
Event.add(ServerCommands.events.on_primary_target_missing, on_primary_target_missing)

return Public
