local Public = require 'maps.mountain_fortress_v3.table'
local Event = require 'utils.event'
local Gui = require 'utils.gui'
local Discord = require 'utils.discord'
local IC = require 'maps.mountain_fortress_v3.ic.table'
local ICMinimap = require 'maps.mountain_fortress_v3.ic.minimap'
local Group = require 'utils.gui.group'
local Server = require 'utils.server'
local Explosives = require 'modules.explosives'
local ICW = require 'maps.mountain_fortress_v3.icw.main'
local WD = require 'modules.wave_defense.table'
local LinkedChests = require 'maps.mountain_fortress_v3.icw.linked_chests'
local RPG = require 'modules.rpg.main'
local Score = require 'utils.gui.score'
local Poll = require 'utils.gui.poll'
local Collapse = require 'modules.collapse'
local Difficulty = require 'modules.difficulty_vote_by_amount'
local Task = require 'utils.task_token'
local BottomFrame = require 'utils.gui.bottom_frame'
local AntiGrief = require 'utils.antigrief'
local Misc = require 'utils.commands.misc'
local Modifiers = require 'utils.player_modifiers'
local BiterHealthBooster = require 'modules.biter_health_booster_v2'
local JailData = require 'utils.datastore.jail_data'
local OfflinePlayers = require 'modules.clear_vacant_players'
local Beam = require 'modules.render_beam'
local Commands = require 'utils.commands'
local RocksYieldOreVeins = require 'maps.mountain_fortress_v3.rocks_yield_ore_veins'
local SpawnersContainBiters = require 'modules.spawners_contain_biters'
local Session = require 'utils.datastore.session_data'
local RPG_Settings = require 'utils.datastore.rpg_data'
local Core = require 'utils.core'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local FlagMission = require 'maps.mountain_fortress_v3.flag_mission'
local RelayStation = require 'maps.mountain_fortress_v3.relay_station'
local Math = require 'utils.math.math'

local send_ping_to_channel = Discord.channel_names.mtn_channel
local role_to_mention = Discord.role_mentions.mtn_fortress
local reset_ping_cooldown = 12 * 60 * 60

local reset_messages =
{
    '** Mtn Fortress was just reset! **',
    '** The mountain has been rebuilt. The biters are already hungry! **',
    '** Fresh rocks, fresh ore, fresh biters. Mtn Fortress has reset! **',
    '** The locomotive is fueled up and ready to roll. New map is live! **',
    '** Someone forgot to feed the train again... Mtn Fortress has reset! **',
    '** The collapse has swallowed everything. Time for a new beginning! **',
    '** Grab your pickaxe, engineers! A new mountain awaits! **',
    '** The biters celebrated too early. Mtn Fortress is back! **',
    '** New map, same old biters. Mtn Fortress has reset! **',
    '** The fortress rises again! Who will carry the team this time? **',
    '** Rocks reloaded. Mtn Fortress was just reset! **',
    '** The train has respawned. Please keep your hands inside the wagon at all times! **',
    '** Another round, another chance to blame the collapse. Mtn Fortress has reset! **'
}

local planet_discovery_techs =
{
    'planet-discovery-fortress',
    'planet-discovery-gleba',
    'planet-discovery-vulcanus',
    'planet-discovery-fulgora',
    'planet-discovery-aquilo'
}

local research_planet_discovery_token =
    Task.register(
        function (event)
            local tech = game.forces.player.technologies[event.name]
            if tech and not tech.researched then
                tech.researched = true
            end
        end
    )

local init_bonus_drill_force = function ()
    local bonus_drill = game.forces.bonus_drill
    local player = game.forces.player
    if not bonus_drill then
        bonus_drill = game.create_force('bonus_drill')
    end
    bonus_drill.set_friend('player', true)
    player.set_friend('bonus_drill', true)
    bonus_drill.mining_drill_productivity_bonus = 0.5
end

function Public.clear_old_surface(current_task)
    Public.stop_all_cutscenes()
    if not Public.stateful.season_settings_ready() then
        return
    end
    Public.stateful.apply_startup_settings()
    local old_surface = game.surfaces[current_task.starting_planet]
    if old_surface then
        local removed = 0
        for _, unit in pairs(old_surface.get_segmented_units()) do
            if unit.valid then
                unit.destroy()
                removed = removed + 1
            end
        end
        if removed > 0 then
            current_task.message = { 'mtn_v3_reset.cleared_demolishers_from_old_fortress' }
            current_task.delay = game.tick + 60
            current_task.state = 'clear_old_surface'
            Server.output_script_data('Removed segmented units before surface reset: ' .. removed)
            return
        end
        local old_surface_index = old_surface.index
        if game.delete_surface(old_surface) then
            current_task.deleting_surface_index = old_surface_index
        end
        Public.set('active_surface_index', nil)
    end
    local next_planet = Public.get_stateful_settings('next_planet')
    if next_planet then
        Public.set_stateful_settings('current_planet', next_planet)
        Server.output_script_data('Setting current planet to next planet: ' .. next_planet)
    end
    current_task.message = { 'mtn_v3_reset.cleared_old_fortress' }
    current_task.state = 'create_default_surface'
    Server.output_script_data('Cleared old fortress!')
end

function Public.create_default_surface(current_task)
    local deleting_surface_index = current_task.deleting_surface_index
    if deleting_surface_index and game.get_surface(deleting_surface_index) then
        current_task.state = 'create_default_surface'
        return
    end
    current_task.deleting_surface_index = nil

    Public.set('active_surface_index', Public.create_surface(true))
    local active_surface_index = Public.get('active_surface_index')
    WD.set('surface_index', active_surface_index)

    local new_surface = game.get_surface(active_surface_index)
    if new_surface and new_surface.valid then
        Server.output_script_data('New surface created and set as active: ' .. new_surface.name)
    end

    local starting_planet = Public.get_planet()

    current_task.message = { 'mtn_v3_reset.created_custom_fortress_surface' }
    current_task.starting_planet = starting_planet
    current_task.surface_index = active_surface_index
    current_task.state = 'move_players'
    Server.output_script_data('Created custom fortress surface!')
end

function Public.move_players(current_task)
    local surface = game.get_surface(current_task.surface_index)
    if not surface or not surface.valid then
        Server.output_script_data('Failed to get surface! This should not happen.')
        return
    end

    local players = Public.get('players')
    Core.iter_players(function (player)
        if not player.connected then
            player.clear_items_inside()
            players[player.index] = nil
            Session.clear_player(player)
            Server.output_script_data('Removing offline player from init task: ' .. player.name)
        end
        if player.character and player.character ~= nil then
            player.character.destroy()
        end
        player.set_controller { type = defines.controllers.spectator }
    end)

    game.remove_offline_players()

    Core.iter_connected_players(function (player)
        if current_task.surface_name == 'init' then
            player.zoom = 0.1
        end
        player.clear_items_inside()

        if player.controller_type == defines.controllers.god or player.controller_type == defines.controllers.spectator then
            Event.raise(
                ServerCommands.events.bottom_quickbar_respawn_raise,
                {
                    player_index = player.index
                }
            )
        end

    end)
    current_task.message = { 'mtn_v3_reset.prepared_players_for_map_reset' }
    current_task.state = 'pre_init_task'
    Server.output_script_data('Prepared players for map reset!')
end

function Public.pre_init_task(current_task)
    RelayStation.reset()
    FlagMission.reset()
    local this = Public.get()
    game.speed = 1

    if this.health_text and this.health_text.valid then this.health_text.destroy() end
    if this.caption and this.caption.valid then this.caption.destroy() end
    if this.circle and this.circle.valid then this.circle.destroy() end
    if this.aura_render then
        for _, group in pairs({ this.aura_render.layers, this.aura_render.animated }) do
            for _, object in pairs(group) do
                if object.valid then object.destroy() end
            end
        end
        this.aura_render = nil
    end
    if this.current_season and this.current_season.valid then this.current_season.destroy() end
    if this.counter and this.counter.valid then this.counter.destroy() end
    if this.direction_attack and this.direction_attack.valid then this.direction_attack.destroy() end
    if this.zone1_text1 and this.zone1_text1.valid then this.zone1_text1.destroy() end
    if this.zone1_text2 and this.zone1_text2.valid then this.zone1_text2.destroy() end
    if this.zone1_text3 and this.zone1_text3.valid then this.zone1_text3.destroy() end

    for i = 1, 5 do
        if this['direction_' .. i] and this['direction_' .. i].valid then
            this['direction_' .. i].destroy()
        end
    end

    local force = game.forces.player
    force.manual_mining_speed_modifier = 0
    force.character_running_speed_modifier = 0
    force.manual_crafting_speed_modifier = 0
    force.friendly_fire = true

    local next_planet = Public.get_stateful_settings('next_planet')
    if next_planet then
        Public.set_stateful_settings('current_planet', next_planet)
        Server.output_script_data('Setting current planet to next planet: ' .. next_planet)
    end

    RocksYieldOreVeins.set_ore_raffle()

    for _, s in pairs(game.surfaces) do
        if s and s.valid then
            SpawnersContainBiters.add_surface(s.name)
        end
    end

    WD.reset_wave_defense()
    WD.alert_boss_wave(true)
    WD.enable_side_target(false)
    WD.remove_entities(true)
    WD.enable_threat_log(false)
    WD.check_collapse_position(true)
    WD.set_disable_threat_below_zero(true)
    WD.increase_boss_health_per_wave(true)
    WD.increase_damage_per_wave(true)
    WD.increase_health_per_wave(true)
    WD.increase_average_unit_group_size(true)
    WD.increase_max_active_unit_groups(true)
    WD.enable_random_spawn_positions(true)
    WD.enable_wave_pulse(true)
    WD.set_track_bosses_only(true)
    WD.set_pause_waves_custom_callback(Public.pause_waves_custom_callback_token)
    WD.set_threat_event_custom_callback(Public.check_if_spawning_near_train_custom_callback)
    WD.set_es_enabled(true)
    WD.set_es('force_name', 'aggressors')
    BiterHealthBooster.set_module_state(true)
    BiterHealthBooster.enable_damage_tracking(true)

    RPG.set_x_marks_the_spot_custom_callback(Public.x_marks_the_spot_custom_callback_token)
    RPG.set_magicka_custom_callback(Public.magicka_custom_callback_token)
    -- RPG.set_strength_custom_callback(Public.strength_custom_callback_token)
    -- RPG.set_dexterity_custom_callback(Public.dexterity_custom_callback_token)
    -- RPG.set_vitality_custom_callback(Public.vitality_custom_callback_token)

    WD.set('nest_building_density', 32)
    WD.set('spawn_position', Orient.world(0, Orient.spawn_len(84)))
    WD.set('game_lost', true)

    for _, player in pairs(game.players) do
        Score.init_player_table(player, true)
        Misc.insert_all_items(player)
        Modifiers.reset_player_modifiers(player)
        if player.gui.left['mvps'] then
            player.gui.left['mvps'].destroy()
        end
        WD.destroy_wave_gui(player)
        ICMinimap.kill_minimap(player)
        Event.raise(Public.events.reset_map, { player_index = player.index })
    end

    Public.reset_func_table()
    RPG.reset_table()
    Public.stateful.clear_all_frames()
    Public.sr_reset_forces()
    WD.set('wave_interval', 4500)
    Public.set_threat_values()
    Public.set_unit_raffle()
    Public.set_worm_raffle()
    if Public.is_modded then
        Public.set_xp_yield()
    end
    RPG.set_extra('modded_hotkeys', true)
    RPG.set_x_position(700, Orient.is_horizontal() and 'y' or 'x')
    Public.clear_all_chart_tags()
    Explosives.disable(false)

    RPG.set_surface_validation_token(Public.surface_validation_token)

    current_task.message = { 'mtn_v3_reset.pre_init_done' }
    current_task.state = 'init_stateful'
    Server.output_script_data('Pre init done!')
end

function Public.init_stateful(current_task)
    if not Public.stateful.season_settings_ready() then
        return
    end
    Public.stateful.apply_startup_settings()
    ICW.reset()
    Public.reset_main_table()
    Public.stateful.enable(true)
    Public.stateful.reset_stateful(false, true)

    -- if Public.is_modded then
    --     for _, player in pairs(game.connected_players) do
    --         Public.on_player_created({ player_index = player.index })
    --     end
    -- end

    current_task.message = { 'mtn_v3_reset.initialized_stateful' }
    current_task.state = 'reset_map'
    Server.output_script_data('Initialized stateful!')
end

function Public.reset_map(current_task)
    local this = Public.get()
    local force = game.forces.player

    Misc.reset()

    LinkedChests.reset()

    BottomFrame.reset()
    Public.reset_buried_biters()
    Poll.reset()
    ICW.set('default_surface', this.default_surface)
    IC.reset()
    IC.allowed_surface(game.surfaces[current_task.surface_index].name)
    game.reset_time_played()

    OfflinePlayers.init(current_task.surface_index)
    OfflinePlayers.set_enabled(true)
    -- OfflinePlayers.set_offline_players_surface_removal(true)

    Group.reset_groups()
    Group.alphanumeric_only(false)

    Public.disable_tech()

    local surface = game.surfaces[current_task.surface_index]

    if this.winter_mode then
        surface.daytime = 0.45
    end

    local current_planet = Public.get_planet()

    RelayStation.begin_round_surface(surface)

    current_task.starting_planet = current_planet


    surface.ignore_surface_conditions = true
    for i = 1, #planet_discovery_techs do
        Task.set_timeout_in_ticks(180 + (i - 1) * 60, research_planet_discovery_token, { name = planet_discovery_techs[i] })
    end

    -- surface.brightness_visual_weights = { 0.7, 0.7, 0.7 }

    JailData.set_valid_surface(tostring(surface.name))
    JailData.reset_vote_table()
    Explosives.set_surface_whitelist({ [surface.name] = true })
    Beam.reset_valid_targets()
    BiterHealthBooster.set_active_surface(tostring(surface.name))

    -- AntiGrief.whitelist_types('tree', true)

    AntiGrief.decon_surface_blacklist(surface.name)

    Score.reset_tbl()

    Difficulty.reset_difficulty_poll({ closing_timeout = game.tick + 36000 })
    Collapse.set_max_line_size(Orient.zone_width() + 110, true)
    Collapse.set_speed(8)
    Collapse.set_amount(1)
    Collapse.set_force_mode(false)
    Collapse.set_surface_index(surface.index)
    Collapse.start_now(false)
    Collapse.reverse_start_now(false, false)

    init_bonus_drill_force()

    Public.init_enemy_weapon_damage()

    force.set_ammo_damage_modifier('artillery-shell', -0.95)
    force.worker_robots_battery_modifier = force.worker_robots_battery_modifier + 4
    force.worker_robots_storage_bonus = force.worker_robots_storage_bonus + 15

    -- WD.set_es_unit_limit(400) -- moved to stateful
    Event.raise(ServerCommands.events.on_game_reset, {})

    Public.set_difficulty()
    Public.disable_creative()
    Public.boost_difficulty()
    Commands.restore_states()

    if this.adjusted_zones.reversed then
        game.forces.player.set_spawn_position(Orient.world(-27, -25), surface)
        WD.set_spawn_position(Orient.world(-16, Orient.spawn_len(-80)))
        if not Orient.is_horizontal() then
            WD.enable_inverted(true)
        else
            WD.enable_inverted(false)
        end
    else
        game.forces.player.set_spawn_position(Orient.world(-27, 25), surface)
        WD.set_spawn_position(Orient.world(-16, Orient.spawn_len(80)))
        WD.enable_inverted(false)
    end

    WD.set_spawn_along_x(Orient.is_horizontal())
    WD.set('wave_lane_width', Orient.zone_width())
    Explosives.set_growth_axis(Orient.is_horizontal() and 'x' or 'y')
    Explosives.set_sideways_limit(Orient.zone_width() / 2)

    if this.space_age then
        surface.destroy_decoratives({ name = "brown-cup", invert = true })
        surface.destroy_decoratives({ name = "small-sand-rock", invert = true })
    end

    Task.set_queue_speed(4)

    Public.get_scores()

    this.chunk_load_tick = nil
    this.market_announce = game.tick + 1200
    this.game_lost = false

    RPG.enable_health_and_mana_bars(true)
    RPG.enable_wave_defense(true)
    RPG.enable_mana(true)
    RPG.personal_tax_rate(0.4)
    RPG.enable_stone_path(true)
    RPG.enable_aoe_punch(true)
    RPG.enable_aoe_punch_globally(false)
    RPG.enable_range_buffs(true)
    RPG.enable_auto_allocate(true)
    RPG.enable_explosive_bullets_globally(true)
    RPG.enable_explosive_bullets(false)

    RPG.set_surface_name({ game.surfaces[this.active_surface_index].name })

    if _DEBUG then
        Collapse.start_now(false)
        WD.disable_spawning_biters(true)
    end

    game.forces.enemy.set_friend('player', false)
    game.forces.aggressors.set_friend('player', false)
    game.forces.aggressors_frenzy.set_friend('player', false)

    game.forces.player.set_friend('enemy', false)
    game.forces.player.set_friend('aggressors', false)
    game.forces.player.set_friend('aggressors_frenzy', false)

    local chunk_position = Orient.world(-20, this.adjusted_zones.reversed and -22 or 22)
    current_task.starting_chunks = Public.prepare_starting_chunks(surface, chunk_position)
    current_task.message = { 'mtn_v3_reset.reset_map_done' }
    current_task.state = 'post_init_task'
    Server.output_script_data('Reset map done!')
end

function Public.post_init_task(current_task)
    Public.stateful.increase_enemy_damage_and_health()

    if not Public.advance_starting_chunks(current_task.starting_chunks) then
        current_task.state = 'post_init_task'
        return
    end
    current_task.starting_chunks = nil

    current_task.message = { 'mtn_v3_reset.post_init_done' }
    current_task.state = 'create_locomotive'
    Server.output_script_data('Post init done!')
end

function Public.create_locomotive(current_task)
    local adjusted_zones = Public.get('adjusted_zones')
    local spawn_near_collapse = Public.get('spawn_near_collapse')
    local surface_index = Public.get('active_surface_index')
    local surface = game.surfaces[surface_index]
    if not surface or not surface.valid then return end

    if adjusted_zones.reversed then
        Explosives.check_growth_below_void(true)
        Explosives.set_void_sign(-1)
        spawn_near_collapse.compare = Math.abs(spawn_near_collapse.compare)
        Collapse.set_position(Orient.world(0, Orient.spawn_len(-130)))
        Collapse.set_direction(Orient.collapse_direction())
        Public.locomotive_spawn(surface, Orient.world(-18, -25), adjusted_zones.reversed)
    else
        Explosives.check_growth_below_void(true)
        Explosives.set_void_sign(1)
        spawn_near_collapse.compare = Math.abs(spawn_near_collapse.compare) * -1
        Collapse.set_position(Orient.world(0, Orient.spawn_len(130)))
        Collapse.set_direction(Orient.collapse_direction())
        Public.locomotive_spawn(surface, Orient.world(-18, 25), adjusted_zones.reversed)
    end

    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid then
        Server.output_script_data('Create locomotive: Locomotive not valid, retrying initialization.')
        return
    end
    Public.render_train_hp()
    Public.render_direction(surface, adjusted_zones.reversed)
    WD.set_main_target(locomotive)
    Core.iter_connected_players(function (player)
        Public.teleport_player(player, locomotive.position, surface)
    end)

    current_task.message = { 'mtn_v3_reset.created_locomotive' }
    current_task.state = 'announce_new_map'
    Server.output_script_data('Created locomotive!')
end

function Public.announce_new_map(current_task)
    if ICW.get('reconstruction_pending') or ICW.get('reconstruction') then
        current_task.state = 'announce_new_map'
        return
    end
    if not Public.get('disable_startup_notification') then
        local server_name = Server.check_server_name(Public.discord_name)
        if server_name then
            local now = Server.get_current_time()
            local start_data = Server.get_start_data()
            if not now or not start_data.stateful_settings_loaded then
                Server.output_script_data('Reset ping skipped, the saved settings are not loaded yet.')
            else
                local last_ping = Public.get_stateful_settings('last_reset_ping')
                if last_ping and now - last_ping < reset_ping_cooldown then
                    Server.output_script_data('Reset ping skipped, next one is allowed in ' .. Math.ceil((reset_ping_cooldown - (now - last_ping)) / 60) .. ' minutes.')
                else
                    Public.set_stateful_settings('last_reset_ping', now)
                    Server.to_discord_named_raw(send_ping_to_channel, role_to_mention .. ' ' .. reset_messages[Math.random(1, #reset_messages)])
                end
            end
        end
    end
    local starting_planet = Public.get_planet()
    current_task.message = { 'mtn_v3_reset.announced_new_map' }
    current_task.state = 'to_fortress'
    current_task.surface_name = starting_planet
    Server.output_script_data('Announced new map!')
end

function Public.to_fortress(current_task)
    local surface = game.get_surface(current_task.surface_name)
    if not surface or not surface.valid then
        Server.output_script_data('To Fortress: Surface not valid - please check this out!')
        return
    end
    local locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid or locomotive.surface ~= surface then
        Server.output_script_data('To Fortress: Locomotive not valid, recreating it before enabling wave defense.')
        current_task.state = 'create_locomotive'
        current_task.delay = game.tick + 60
        return
    end
    if Public.get('game_lost') then return end
    local adjusted_zones = Public.get('adjusted_zones')
    local position

    if adjusted_zones.reversed then
        local spawn = Orient.world(-27, -25)
        game.forces.player.set_spawn_position(spawn, surface)
        position = game.forces.player.get_spawn_position(surface)

        if not position then
            game.forces.player.set_spawn_position(spawn, surface)
            position = game.forces.player.get_spawn_position(surface)
        end
    else
        local spawn = Orient.world(-27, 25)
        game.forces.player.set_spawn_position(spawn, surface)
        position = game.forces.player.get_spawn_position(surface)

        if not position then
            game.forces.player.set_spawn_position(spawn, surface)
            position = game.forces.player.get_spawn_position(surface)
        end
    end

    RPG.rpg_reset_all_players()
    local starting_items = Public.get_func('starting_items')


    Core.iter_connected_players(function (player)
        local pos = surface.find_non_colliding_position('character', position, 5, 4)
        if pos then
            Public.teleport_player(player, { x = pos.x, y = pos.y }, surface)
        else
            Public.teleport_player(player, { x = position.x, y = position.y }, surface)
        end
        Public.add_player_to_permission_group(player, 'near_locomotive', true)

        RPG_Settings.fetch_rpg_settings(player)

        local restore_quickbar = player.controller_type == defines.controllers.god or player.controller_type == defines.controllers.spectator
        for _, ele in pairs(player.gui.top.children) do
            if ele and ele.valid and ele.name ~= Gui.main_toggle_button_name then
                ele.visible = true
            end
        end
        Public.equip_players(player, starting_items, false)

        if restore_quickbar then
            Event.raise(
                ServerCommands.events.bottom_quickbar_respawn_raise,
                {
                    player_index = player.index
                }
            )
        end
    end)

    Public.stateful.activate_delayed_techs(game.forces.player)
    locomotive = Public.get('locomotive')
    if not locomotive or not locomotive.valid or locomotive.surface ~= surface then
        Server.output_script_data('To Fortress: Locomotive not valid, recreating it before enabling wave defense.')
        current_task.state = 'create_locomotive'
        current_task.delay = game.tick + 60
        return
    end
    if Public.get('game_lost') then return end
    WD.set('target', locomotive)
    WD.get_es('target_settings').main_target = locomotive
    WD.set('game_lost', false)

    current_task.message = { 'mtn_v3_reset.moved_players_back_to_fortress' }
    current_task.done = true
    Server.output_script_data('Moved players back to fortress!')
end

local scenario_manager = function ()
    local current_task = Public.get('current_task')
    if not current_task or current_task.done then return end

    if #game.connected_players == 0 then
        return
    end

    if current_task.delay and game.tick < current_task.delay then
        return
    end
    current_task.delay = nil

    if Public[current_task.state] then
        local old_task = current_task.state
        current_task.state = 'idle'
        current_task.message = nil
        Public[old_task](current_task)
        if current_task.state == 'idle' and not current_task.done then
            current_task.state = old_task
            current_task.delay = game.tick + 20
            return
        end
        if current_task.message and current_task.show_messages then
            game.print({ 'mtn_v3_reset.task_message', current_task.message })
        end
    end
end

Event.add(defines.events.on_tick, scenario_manager)

return Public
