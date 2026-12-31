-- one table to rule them all!
local Global = require 'utils.global'
local Server = require 'utils.server'
local Event = require 'utils.event'
local Task = require 'utils.task_token'
local Config = require 'utils.gui.config'
local Fullness = require 'modules.check_fullness'
local Color = require 'utils.color_presets'
local Math = require 'utils.math.math'

local stateful_settings =
{
    direction = 'south',
    reversed = false,
    current_planet = 'fortress',
    darkness = false
}

local planets =
{
    ['fortress'] = 'fortress',
    ['fulgora'] = 'fulgora',
    -- ['aquilo'] = 'aquilo',
    ['gleba'] = 'gleba',
    ['vulcanus'] = 'vulcanus',
    ['nauvis'] = 'nauvis'
}

local this =
{
    players = {},
    traps = {},
    scheduler =
    {
        start_after = 0,
        surface = nil,
        operation = nil,
        next_operation = nil
    },
    -- new initializer for scenario management because the old one sucked hard
    current_task =
    {
        state = 'clear_old_surface',
        surface_name = 'nauvis',
        starting_planet = 'fortress',
        default_task = 'clear_old_surface',
        show_messages = false,
    },
    adjusted_zones =
    {
        scrap = {},
        forest = {},
        crystal = {},
        frostbite = {},
        volcanic = {},
        tech = {},
        size = nil,
        shuffled_zones = nil,
        starting_zone = false,
        direction = stateful_settings.direction or 'south',
        reversed = stateful_settings.reversed,
        disable_terrain = false
    },
    random_planet_enabled = true,
}


local Public = {}
local dataset = 'scenario_settings'
local dataset_key = 'mtn_v3_table'
local dataset_key_dev = 'mtn_v3_table_dev'

Public.events =
{
    reset_map = Event.generate_event_name('reset_map'),
    on_entity_mined = Event.generate_event_name('on_entity_mined'),
    on_market_item_purchased = Event.generate_event_name('on_market_item_purchased'),
    on_locomotive_cargo_missing = Event.generate_event_name('on_locomotive_cargo_missing'),
}

Public.all_planets =
{
    'fortress',
    'fulgora',
    -- 'aquilo',
    'gleba',
    'vulcanus',
    'nauvis'
}


local init_name = 'init'
Public.init_name = init_name
local discord_name = 'Mtn Fortress'
Public.discord_name = discord_name

Public.is_modded = script.active_mods['MtnFortressAddons'] or false
Public.is_modded_pt2 = script.active_mods['MtnFortressAddonsPt2'] or false

Public.quality_per_level =
{
    [1] = { 'normal' },
    [4] = { 'normal', 'uncommon' },
    [6] = { 'normal', 'uncommon', 'rare' },
    [9] = { 'normal', 'uncommon', 'rare', 'epic' },
    [15] = { 'normal', 'uncommon', 'rare', 'epic', 'legendary' },
}

Public.quality_per_level_objectives =
{
    [1] = { 'normal' },
    [10] = { 'normal', 'uncommon' },
    [25] = { 'normal', 'uncommon', 'rare' },
    [50] = { 'normal', 'uncommon', 'rare', 'epic' },
    [75] = { 'normal', 'uncommon', 'rare', 'epic', 'legendary' },
}

Public.qualities =
{
    'normal',
    'uncommon',
    'rare',
    'epic',
    'legendary',
}

Global.register(
    this,
    function (tbl)
        this = tbl
    end
)

Global.register(
    stateful_settings,
    function (tbl)
        stateful_settings = tbl
    end
)

Config.register_scenario_module(
    {
        id = "mountain_fortress_v3",
        admin_only = true,
        gui_rows = Config.register_token(
            function (_, frame)
                local label = frame.add({ type = 'label', caption = { 'mtn_v3_gui.mountain_fortress_settings' } })
                label.style.font = 'default-bold'
                label.style.padding = 0
                label.style.left_padding = 10
                label.style.top_padding = 10
                label.style.horizontal_align = 'left'
                label.style.vertical_align = 'bottom'
                label.style.font_color = Color.green

                local switch_state = 'right'
                if Fullness.is_enabled() then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'disable_fullness', { 'mtn_v3_gui.disable_fullness' }, { 'mtn_v3_gui.disable_fullness_tooltip' })

                switch_state = 'right'
                if this.offline_players_enabled then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'offline_players', { 'mtn_v3_gui.offline_players' }, { 'mtn_v3_gui.offline_players_tooltip' })

                switch_state = 'right'
                if this.collapse_grace then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'collapse_grace', { 'mtn_v3_gui.collapse_grace' }, { 'mtn_v3_gui.collapse_grace_tooltip' })

                switch_state = 'right'
                if this.spill_items_to_surface then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'spill_items_to_surface', { 'mtn_v3_gui.spill_items_to_surface' }, { 'mtn_v3_gui.spill_items_to_surface_tooltip' })

                switch_state = 'right'
                if this.void_or_tile then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'void_or_tile', { 'mtn_v3_gui.void_or_tile' }, { 'mtn_v3_gui.void_or_tile_tooltip' })

                switch_state = 'right'
                if this.trusted_only_car_tanks then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'trusted_only_car_tanks', { 'mtn_v3_gui.trusted_only_car_tanks' }, { 'mtn_v3_gui.trusted_only_car_tanks_tooltip' })

                switch_state = 'right'
                if this.allow_decon then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'allow_decon', { 'mtn_v3_gui.allow_decon' }, { 'mtn_v3_gui.allow_decon_tooltip' })

                switch_state = 'right'
                if this.allow_decon_main_surface then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'allow_decon_main_surface', { 'mtn_v3_gui.allow_decon_main_surface' }, { 'mtn_v3_gui.allow_decon_main_surface_tooltip' })

                switch_state = 'right'
                if this.winter_mode then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'christmas_mode', { 'mtn_v3_gui.christmas_mode' }, { 'mtn_v3_gui.christmas_mode_tooltip' })

                switch_state = 'right'
                if not this.adjusted_zones.disable_terrain then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'disable_terrain', { 'mtn_v3_gui.disable_terrain' }, { 'mtn_v3_gui.disable_terrain_tooltip' })

                switch_state = 'right'
                if this.block_non_trusted_trigger_collapse then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'toggle_trusted_collapse', { 'mtn_v3_gui.toggle_trusted_collapse' }, { 'mtn_v3_gui.toggle_trusted_collapse_tooltip' })

                switch_state = 'right'
                if this.clear_train_area_biters ~= false then
                    switch_state = 'left'
                end
                Config.add_switch(frame, switch_state, 'clear_train_area_biters', { 'mtn_v3_gui.clear_train_area_biters' }, { 'mtn_v3_gui.clear_train_area_biters_tooltip' })
            end),
        handlers =
        {
            ['disable_fullness'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        Fullness.enable_fullness(true)
                        Config.get_actor(event, '[Fullness]', 'has enabled the inventory fullness function.', false, 'mtn_v3_gui.disable_fullness_enabled')
                    else
                        Fullness.enable_fullness(false)
                        Config.get_actor(event, '[Fullness]', 'has disabled the inventory fullness function.', false, 'mtn_v3_gui.disable_fullness_disabled')
                    end
                end),
            ['offline_players'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        this.offline_players_enabled = true
                        Config.get_actor(event, '[Offline Players]', 'has enabled the offline player function.', false, 'mtn_v3_gui.offline_players_enabled')
                    else
                        this.offline_players_enabled = false
                        Config.get_actor(event, '[Offline Players]', 'has disabled the offline player function.', false, 'mtn_v3_gui.offline_players_disabled')
                    end
                end),
            ['collapse_grace'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        this.collapse_grace = true
                        Config.get_actor(event, '[Collapse]', 'has enabled the collapse function. Collapse will occur after wave 100!', false, 'mtn_v3_gui.collapse_grace_enabled')
                    else
                        this.collapse_grace = false
                        Config.get_actor(event, '[Collapse]', 'has disabled the collapse function. You must breach the first zone for collapse to occur!', false, 'mtn_v3_gui.collapse_grace_disabled')
                    end
                end),
            ['spill_items_to_surface'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        this.spill_items_to_surface = true
                        Config.get_actor(event, '[Item Spill]', 'has enabled the ore spillage function. Ores now drop to surface when mining.', false, 'mtn_v3_gui.spill_items_to_surface_enabled')
                    else
                        this.spill_items_to_surface = false
                        Config.get_actor(event, '[Item Spill]', 'has disabled the item spillage function. Ores no longer drop to surface when mining.', false, 'mtn_v3_gui.spill_items_to_surface_disabled')
                    end
                end),
            ['void_or_tile'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        this.void_or_tile = 'out-of-map'
                        Config.get_actor(event, '[Void]', 'has changes the tiles of the zones to: out-of-map (void)', false, 'mtn_v3_gui.void_or_tile_enabled')
                    else
                        this.void_or_tile = 'lab-dark-2'
                        Config.get_actor(event, '[Void]', 'has changes the tiles of the zones to: dark-tiles (flammable tiles)', false, 'mtn_v3_gui.void_or_tile_disabled')
                    end
                end),
            ['trusted_only_car_tanks'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        this.trusted_only_car_tanks = true
                        Config.get_actor(event, '[Market]', 'has changed so only trusted people can buy car/tanks.', true, 'mtn_v3_gui.trusted_only_car_tanks_enabled')
                    else
                        this.trusted_only_car_tanks = false
                        Config.get_actor(event, '[Market]', 'has changed so everybody can buy car/tanks.', true, 'mtn_v3_gui.trusted_only_car_tanks_disabled')
                    end
                end),
            ['allow_decon'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        local limited_group = game.permissions.get_group('limited')
                        if limited_group then
                            limited_group.set_allows_action(defines.input_action.deconstruct, true)
                        end
                        this.allow_decon = true
                        Config.get_actor(event, '[Decon]', 'has allowed decon on car/tanks/trains.', true, 'mtn_v3_gui.allow_decon_enabled')
                    else
                        local limited_group = game.permissions.get_group('limited')
                        if limited_group then
                            limited_group.set_allows_action(defines.input_action.deconstruct, false)
                        end
                        this.allow_decon = false
                        Config.get_actor(event, '[Decon]', 'has disabled decon on car/tanks/trains.', true, 'mtn_v3_gui.allow_decon_disabled')
                    end
                end),
            ['allow_decon_main_surface'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        local near_locomotive_group = game.permissions.get_group('near_locomotive')
                        if near_locomotive_group then
                            near_locomotive_group.set_allows_action(defines.input_action.deconstruct, true)
                        end
                        local default_group = game.permissions.get_group('Default')
                        if default_group then
                            default_group.set_allows_action(defines.input_action.deconstruct, true)
                        end
                        local main_surface_group = game.permissions.get_group('main_surface')
                        if main_surface_group then
                            main_surface_group.set_allows_action(defines.input_action.deconstruct, true)
                        end
                        this.allow_decon_main_surface = true
                        Config.get_actor(event, '[Decon]', 'has allowed decon on main surface.', true, 'mtn_v3_gui.allow_decon_main_surface_enabled')
                    else
                        local near_locomotive_group = game.permissions.get_group('near_locomotive')
                        if near_locomotive_group then
                            near_locomotive_group.set_allows_action(defines.input_action.deconstruct, false)
                        end
                        local default_group = game.permissions.get_group('Default')
                        if default_group then
                            default_group.set_allows_action(defines.input_action.deconstruct, false)
                        end
                        local main_surface_group = game.permissions.get_group('main_surface')
                        if main_surface_group then
                            main_surface_group.set_allows_action(defines.input_action.deconstruct, false)
                        end
                        this.allow_decon_main_surface = false
                        Config.get_actor(event, '[Decon]', 'has disabled decon on main surface.', true, 'mtn_v3_gui.allow_decon_main_surface_disabled')
                    end
                end),
            ['christmas_mode'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        this.winter_mode = true
                        Config.get_actor(event, '[WinteryMode]', 'has enabled wintery mode.', true, 'mtn_v3_gui.christmas_mode_enabled')
                    else
                        this.winter_mode = false
                        Config.get_actor(event, '[WinteryMode]', 'has disabled wintery mode.', true, 'mtn_v3_gui.christmas_mode_disabled')
                    end
                end),
            ['disable_terrain'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        this.adjusted_zones.disable_terrain = false
                        Config.get_actor(event, '[TerrainGen]', 'has enabled terrain gen.', true, 'mtn_v3_gui.disable_terrain_enabled')
                    else
                        this.adjusted_zones.disable_terrain = true
                        Config.get_actor(event, '[TerrainGen]', 'has disabled terrain gen.', true, 'mtn_v3_gui.disable_terrain_disabled')
                    end
                end),
            ['toggle_trusted_collapse'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        this.block_non_trusted_trigger_collapse = true
                        Config.get_actor(event, '[Collapse]', 'has enabled that non-trusted players can trigger collapse.', true, 'mtn_v3_gui.toggle_trusted_collapse_enabled')
                    else
                        this.block_non_trusted_trigger_collapse = false
                        Config.get_actor(event, '[Collapse]', 'has disabled that non-trusted players can trigger collapse.', true, 'mtn_v3_gui.toggle_trusted_collapse_disabled')
                    end
                end),
            ['clear_train_area_biters'] = Config.register_token(
                function (_, event)
                    if event.element.switch_state == 'left' then
                        this.clear_train_area_biters = true
                        Config.get_actor(event, '[Train Area]', 'has enabled train area biter clearing.', true, 'mtn_v3_gui.clear_train_area_biters_enabled')
                    else
                        this.clear_train_area_biters = false
                        Config.get_actor(event, '[Train Area]', 'has disabled train area biter clearing.', true, 'mtn_v3_gui.clear_train_area_biters_disabled')
                    end
                end)
        }
    })

Public.zone_settings =
{
    zone_depth = 704,
    zone_width = 510
}

Public.valid_enemy_forces =
{
    ['enemy'] = true,
    ['aggressors'] = true,
    ['aggressors_frenzy'] = true
}

Public.pickaxe_upgrades =
{
    'Wood',
    'Plastic',
    'Bone',
    'Alabaster',
    'Lead',
    'Zinc',
    'Tin',
    'Salt',
    'Bauxite',
    'Borax',
    'Bismuth',
    'Amber',
    'Galena',
    'Calcite',
    'Aluminium',
    'Silver',
    'Gold',
    'Copper',
    'Marble',
    'Brass',
    'Flourite',
    'Platinum',
    'Nickel',
    'Iron',
    'Manganese',
    'Apatite',
    'Uraninite',
    'Turquoise',
    'Hematite',
    'Glass',
    'Magnetite',
    'Concrete',
    'Pyrite',
    'Steel',
    'Zircon',
    'Titanium',
    'Silicon',
    'Quartz',
    'Garnet',
    'Flint',
    'Tourmaline',
    'Beryl',
    'Topaz',
    'Chrysoberyl',
    'Chromium',
    'Tungsten',
    'Corundum',
    'Tungsten',
    'Diamond',
    'Penumbrite',
    'Meteorite',
    'Crimtane',
    'Obsidian',
    'Demonite',
    'Mythril',
    'Adamantite',
    'Chlorophyte',
    'Densinium',
    'Luminite'
}

function Public.localised_pickaxe_name(name)
    return { 'mtn_v3_pickaxe.' .. name:lower() }
end

Public.locomotive_warning_blueprint = [[
0eNqNU1tu2zAQvMt+U4GfSa2rBAFBSWt5Eb5AUk5VQwfoQXqxnqRLOqFbxGirL2ofM7PD5QU6PaEPZBO0F6De2Qjt8wUijVbpHLPKILSAGvsUqG/QYhjnhjswHFWPsAggO+BXaNfLiwC0iRLhFab8zNJOpsPABeIDLhMlZVPTO9ORVckFEOBd5F5nMy/jNbvVw17A/H5iIm5LwWnZ4UmdiXu4MLIwKrp/PzP5TdWyLOKTmE0V44MbgzJGdRqb6FG94j0128N/qOkp9BMlybmhdh8pxCRvnqbZF0+LIKg6EjH/eHIxwRW9WATtKv8Yr0KxqYWf33+UgneqnDDI13G1oLDIs+KLlRSlp9SfoD0qHVFATM5Lr9VMdpTRTXaINUfMFybDqiQNhdW6hOX8yAbCnzwZpFP9qzw7PWX5fLk1ZtyQBxq163hiAUpr9ya907M/OTtXymuvfDdS4yC7ufpUapbcjOHTlCfGK4nbaDnkrDTK19i11WCMasyC4N4ibOsFRMNCm7rqrBf/vgdr3oM7iDvx72dzB/fLByoP3U3HIwb24lu2dlW//MTeKJT39bwWa7ER6xeOUULDfLfnzOayVwV+/7g57A6H/dN2v909bZblF9amX4U=]]

local function sync_direction_settings()
    local direction = stateful_settings.direction
    if direction ~= 'north' and direction ~= 'south' and direction ~= 'east' and direction ~= 'west' then
        if stateful_settings.reversed then
            stateful_settings.direction = 'north'
        else
            stateful_settings.direction = 'south'
        end
        direction = stateful_settings.direction
    end
    stateful_settings.reversed = (direction == 'north' or direction == 'west')
end

function Public.reset_main_table()
    Server.output_script_data('Resetting Mtn main table')
    sync_direction_settings()
    -- @start
    this.default_surface = false
    this.space_age = script.active_mods['space-age'] or false
    this.modded = script.active_mods['MtnFortressAddons'] or false
    -- these 3 are in case of stop/start/reloading the instance.
    this.soft_reset = true
    this.restart = false
    this.shutdown = false
    this.announced_message = false
    this.notified_game_over = false
    this.game_reset_tick = nil
    this.find_void_tiles_and_replace = nil
    -- @end
    this.darkness = false
    this.breach_wall_warning = false
    this.icw_locomotive = nil
    this.game_lost = false
    this.loss_reason = nil
    this.charts =
    {
        tags = {}
    }
    this.statistics =
    {
        surfaces_produced = {}
    }
    this.death_mode = false
    this.collapse_started = false
    this.locomotive_position = nil
    this.locomotive_health = 10000
    this.locomotive_max_health = 10000
    this.toolbelt_researched_count = 0
    this.all_the_fish = false
    this.reverse_collapse_warning = false
    this.gap_between_zones =
    {
        set = false,
        gap = 900,
        neg_gap = 500,
        highest_pos = 0
    }
    this.gap_between_locomotive =
    {
        hinders = {},
        gap = 900,
        neg_gap = 4928, -- earlier 2112 (3 zones, whereas 704 is one zone)
        neg_gap_collapse = 5520, -- earlier 2112 (3 zones, whereas 704 is one zone) -- not in used
        highest_pos = nil
    }
    this.force_chunk = false
    this.bw = false
    this.debug_vars =
    {
        enabled = true,
        vars =
        {
            mining_chance = {}
        }
    }
    this.allow_decon = true
    this.block_non_trusted_opening_trains = true
    this.block_non_trusted_trigger_collapse = true
    this.allow_decon_main_surface = true
    this.spectate_button_disable = false
    this.flamethrower_damage = {}
    this.mined_scrap = 0
    this.print_tech_to_discord = true
    this.biters_killed = 0
    this.cleared_fortress = false
    this.locomotive_pos = { tbl = {} }
    this.trusted_only_car_tanks = true
    --!grief prevention
    this.enable_arties = 6 -- default to callback 6
    --!snip
    this.enemy_spawners =
    {
        spawners = {},
        enabled = true
    }
    this.poison_deployed = false
    this.robotics_deployed = false
    this.upgrades =
    {
        showed_text = false,
        burner_generator =
        {
            limit = 100,
            bought = 0
        },
        landmine =
        {
            limit = 25,
            bought = 0,
            built = 0
        },
        flame_turret =
        {
            limit = 6,
            bought = 0,
            built = 0
        },
        unit_number =
        {
            landmine = {},
            flame_turret = {}
        },
        has_upgraded_tile_when_mining = false,
        explosive_bullets_purchased = false,
        xp_points_upgrade = 0,
        aura_upgrades = 0,
        aura_upgrades_max = 12, -- = (aura_limit - locomotive_aura_radius) / 5
        locomotive_aura_radius = 40,
        train_upgrade_contribution = 0,
        xp_points = 0,
        health_upgrades = 0,
        aura_regeneration = 0,
        aura_speed = 0,
        train_shield =
        {
            charged = false,
            bought = 0,
            remaining = 0,
            expires = 0,
            ready_tick = 0
        },
        pickaxe_tier = 1,
        rpg_reset_skills_purchased = 0
    }
    this.orbital_strikes =
    {
        enabled = true
    }
    this.breach_position_checks = {}
    this.pickaxe_speed_per_purchase = 0.09
    this.breached_wall = 1
    this.pre_final_battle = false
    this.final_battle = false
    if remote.interfaces.tnt then
        remote.call("tnt", "set_module_status", false)
    end
    this.disable_link_chest_cheese_mode = true
    this.left_top =
    {
        x = 0,
        y = 0
    }
    this.biters =
    {
        amount = 0,
        limit = 512
    }
    this.traps = {}
    this.munch_time = true
    this.magic_requirement = 50
    this.loot_stats =
    {
        rare = 24,
        normal = 12
    }
    this.is_quality_from_production_enabled = false
    this.skip_enemies_on_daytime = true
    this.coin_amount = 1
    this.default_surface = true
    this.difficulty_set = false
    this.bonus_xp_on_join = 250
    this.main_market_items = {}
    this.spill_items_to_surface = false
    this.spectate = {}
    this.placed_trains_in_zone =
    {
        limit = 1,
        randomized = false,
        zones = {}
    }
    this.market_limits =
    {
        chests_outside_limit = 8,
        aura_limit = 100, -- limited to save UPS
        pickaxe_tier_limit = 59,
        health_upgrades_limit = 100,
        xp_points_limit = 40,
        aura_regeneration_limit = 5,
        aura_speed_limit = 5,
        train_shield_limit = 3,
        rpg_reset_skills_limit = 3
    }
    this.marked_fixed_prices =
    {
        chests_outside_cost = 3000,
        health_cost = 14000,
        pickaxe_cost = 3000,
        aura_cost = 4000,
        xp_point_boost_cost = 2500,
        aura_regeneration_cost = 6000,
        aura_speed_cost = 6000,
        train_shield_cost = 25000,
        explosive_bullets_cost = 10000,
        flamethrower_turrets_cost = 3000,
        land_mine_cost = 2,
        tile_when_mining_cost = Math.random(45000, 70000),
        roboport_cost = Math.random(750, 1500),
        construction_bot_cost = Math.random(150, 350),
        chest_cost = Math.random(400, 600),
        rpg_reset_skills_cost = Math.random(50000, 100000)
    }
    this.market_rpg_purchased = {}
    this.mystical_chest_price = nil
    this.collapse_grace = true
    this.clear_train_area_biters = true
    this.corpse_removal_disabled = true
    this.locomotive_biter = nil
    this.disconnect_wagon = false
    this.collapse_amount = false
    this.collapse_speed = false
    this.y_value_position = 20
    this.spawn_near_collapse =
    {
        active = true,
        total_pos = 35,
        compare = -150,
        compare_next = 200,
        distance_from = 2
    }
    this.spidertron_unlocked_at_zone = 11
    this.spidertron_unlocked_enabled = false
    -- this.void_or_tile = 'lab-dark-2'
    if Public.is_modded_pt2 then
        this.void_or_tile = 'lava'
    elseif Public.is_modded then
        this.void_or_tile = 'void-tile'
    else
        this.void_or_tile = 'out-of-map'
    end
    this.validate_spider = {}
    this.check_afk_players = true
    this.winter_mode = false
    this.icw_minimap_enabled = false
    this.sent_to_discord = false
    this.send_mvp_to_discord = false
    this.decoratives_generated = nil
    this.random_seed = Math.random(100000000, 1000000000)
    this.difficulty =
    {
        multiply = 0.25,
        highest = 10,
        lowest = 4
    }
    this.mining_bonus_till_wave = 225 -- changed from 100 to 225
    this.mining_bonus = 0
    this.previous_mining_bonus = 0
    this.disable_mining_boost = false
    this.market_announce = game.tick + 1200
    this.check_heavy_damage = true
    this.prestige_system_enabled = false
    this.mystical_chest_completed = 0
    this.mystical_chest_enabled = true
    this.check_if_threat_below_zero = true
    this.rocks_to_remove = nil
    this.tiles_to_replace = nil
    this.mc_rewards =
    {
        current = {},
        temp_boosts = {},
        active_boosts = {},
        started = game.tick
    }

    this.fishy_baits = {}
    this.mystical_rewards = {}

    this.adjusted_zones =
    {
        scrap = {},
        forest = {},
        crystal = {},
        frostbite = {},
        volcanic = {},
        tech = {},
        gleba = {},
        aquilo = {},
        vulcanus = {},
        fulgora = {},
        size = nil,
        shuffled_zones = nil,
        starting_zone = true,
        direction = stateful_settings.direction or 'south',
        reversed = stateful_settings.reversed,
        disable_terrain = false
    }
    this.alert_zone_1 = false -- alert the players
    this.radars_reveal_new_chunks = false -- allows for the player to explore the map instead,

    this.mining_utils =
    {
        rocks_yield_ore_maximum_amount = 500,
        type_modifier = 1,
        rocks_yield_ore_base_amount = 40,
        rocks_yield_ore_distance_modifier = 0.020
    }

    this.wagons_in_the_wild = {}
    this.player_market_settings = {}
    this.player_gui_settings = {}
    this.purchased_zones = {}

    this.better_loot_from_zone = Math.random(4, 6)

    this.quality_list =
    {
        'normal',
    }

    this.cleared_biters = nil
    this.final_battle_cleanup = nil

    this.buff_selection =
    {
        closing_timeout = 54000,
        buffs = {},
        tooltip = {},
        index = 1,
        all_votes = {},
        votes_enabled = true,
        voting_started = false,
        voting_closed = false
    }

    this.is_coin_quality_enabled = false

    this.game_won = false

    local corpses_raffle = {}
    for _, e in pairs(prototypes.entity) do
        if e.type == 'corpse' then
            table.insert(corpses_raffle, e.name)
        end
    end
    this.corpses_raffle = corpses_raffle

    Public.clear_platforms()

    for _, planet in pairs(game.planets) do
        if planet.surface then
            Server.output_script_data('Clearing surface: ' .. planet.surface.name)
            planet.surface.clear()
        end
    end

    this.enforce_wave_200_before_collapse = true

    for k, _ in pairs(this.players) do
        this.players[k] = {}
    end
end

function Public.enable_bw(state)
    this.bw = state or false
end

--- Returns the main table or a specific key from the main table.
---@param key any
---@return any
function Public.get(key)
    if key then
        return this[key]
    else
        return this
    end
end

function Public.get_stateful_settings(key)
    if key then
        return stateful_settings[key]
    else
        return stateful_settings
    end
end

function Public.get_planet()
    return stateful_settings.current_planet
end

function Public.get_planets()
    return planets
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

function Public.set_stateful_settings(key, value)
    if key and (value or value == false) then
        stateful_settings[key] = value
        if key == 'reversed' then
            local direction = stateful_settings.direction or 'south'
            if value then
                if direction == 'south' then
                    stateful_settings.direction = 'north'
                elseif direction == 'east' then
                    stateful_settings.direction = 'west'
                end
            else
                if direction == 'north' then
                    stateful_settings.direction = 'south'
                elseif direction == 'west' then
                    stateful_settings.direction = 'east'
                end
            end
            sync_direction_settings()
        elseif key == 'direction' then
            sync_direction_settings()
        end
    end
    Public.save_stateful_settings()
end

function Public.set_task(task, surface_name)
    surface_name = surface_name or 'nauvis'
    this.current_task.state = task
    this.current_task.surface_name = surface_name
    this.current_task.done = false
end

function Public.is_task_done()
    return this.current_task and this.current_task.done or false
end

function Public.set_loss_reason(reason)
    if this.loss_reason or this.game_won or not Public.is_task_done() then
        return
    end
    this.loss_reason = reason
end

function Public.teleport_player(player, position, surface)
    if not player or not player.valid or not position then
        return false
    end
    if player.controller_type == defines.controllers.remote and player.physical_controller_type ~= defines.controllers.remote then
        local body = player.physical_vehicle
        if not body or not body.valid then
            body = player.character
        end
        local teleported = body and body.valid and body.teleport(position, surface)
        if teleported then
            return true
        end
        player.exit_remote_view()
    end
    return player.teleport(position, surface)
end

function Public.set_show_messages(state)
    this.current_task.show_messages = state or false
end

function Public.remove(key, sub_key)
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

function Public.save_stateful_settings()
    local server_name_matches = Server.check_server_name(Public.discord_name)

    if server_name_matches then
        Server.set_data(dataset, dataset_key, stateful_settings)
    else
        Server.set_data(dataset, dataset_key_dev, stateful_settings)
    end

    Server.output_script_data('Stateful settings saved')
end

function Public.get_new_random_planet()
    local random_planet = Public.all_planets[Math.random(1, #Public.all_planets)]
    Server.output_script_data('Generating new random planet: ' .. random_planet)
    return random_planet
end

local apply_settings_token =
    Task.register(
        function (data)
            local server_name_matches = Server.check_server_name(Public.discord_name)
            local settings = data and data.value or nil

            Server.output_script_data('Applying settings token for stateful settings.')

            if not settings then
                if server_name_matches then
                    Server.set_data(dataset, dataset_key, stateful_settings)
                else
                    Server.set_data(dataset, dataset_key_dev, stateful_settings)
                end
            else
                for k, v in pairs(settings) do
                    if v and type(v) == 'string' and v == 'aquilo' then
                        v = 'nauvis'
                        Server.output_script_data('Setting aquilo to nauvis')
                    end
                    stateful_settings[k] = v
                end
                sync_direction_settings()
            end
            Server.get_start_data().stateful_settings_loaded = true

            Server.output_script_data('Mtn Modded Part 2: ' .. tostring(Public.is_modded_pt2))
            Server.output_script_data('Random planet enabled: ' .. tostring(this.random_planet_enabled))

            if type(Public.stateful_on_server_started) == "function" then
                Public.stateful_on_server_started()
            end
            Server.output_script_data('Stateful settings applied')
        end
    )

Event.add(
    ServerCommands.events.on_server_started,
    function ()
        local start_data = Server.get_start_data()

        if not start_data.initialized then
            Server.output_script_data('Server started event triggered')
            local server_name_matches = Server.check_server_name(Public.discord_name)

            if server_name_matches then
                Server.try_get_data(dataset, dataset_key, apply_settings_token)
            else
                Server.try_get_data(dataset, dataset_key_dev, apply_settings_token)
            end
            start_data.initialized = true
        end
    end
)

return Public
