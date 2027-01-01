local Event = require 'utils.event'
local Global = require 'utils.global'
local Commands = require 'utils.commands'
local Task = require 'utils.task_token'
local WPT = require 'maps.mountain_fortress_v3.table'
local WD = require 'modules.wave_defense.table'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local Buried = require 'maps.mountain_fortress_v3.buried_enemies'
local Rewards = require 'maps.mountain_fortress_v3.flag_rewards'
local RPG = require 'modules.rpg.main'
local Session = require 'utils.datastore.session_data'
local Alert = require 'utils.alert'
local Token = require 'utils.token'
local Math = require 'utils.math.math'
local Public = {}


local post_name = 'mtn-addon-mission-flag-post-medium'
local frame_name, pickup_name, deliver_name = 'mtn_flag_mission', 'mtn_flag_pickup', 'mtn_flag_deliver'
local max_flags_to_spawn = 3
local min_flag_spacing = 64
local wait_ticks = 36000
local spawn_delay_ticks = 7200
local max_delivery_cooldown_ticks = 108000
local quick_delivery_ticks = 36000
local this = { run = 1, serial = 0 }
local debug_warned = false

Global.register(this,
    function (saved)
        this = saved
    end
)

local function is_enabled()
    local enabled = prototypes and prototypes.entity[post_name]
    if _DEBUG and not enabled and not debug_warned then
        debug_warned = true
        log('Flag mission debug: missing prototype ' .. post_name)
    end
    return enabled
end

local function train_target()
    local task = WPT.get('current_task')
    local loco = WPT.get('locomotive')
    if WPT.get('game_lost') or not (task and task.done) then
        return
    end
    if loco and loco.valid and loco.surface.index == WPT.get('active_surface_index') then
        return loco
    end
end

local function is_near(a, b)
    return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 <= 9
end

local function migrate()
    this.missions = this.missions or {}
    this.run = this.run or 1
    this.serial = this.serial or 0
    if not this.settings then
        this.settings =
        {
            enabled = true,
            max_flags = max_flags_to_spawn,
            cooldown = spawn_delay_ticks / 3600,
            max_cooldown = max_delivery_cooldown_ticks / 3600,
            reward = 100
        }
    end
    if this.active then
        local m = this.active
        this.missions[m.id] = m
        this.serial = Math.max(this.serial, tonumber(m.id) or 0)
        this.active = nil
    end
    for _, m in pairs(this.missions) do
        if not m.post_position and m.post and m.post.valid then
            m.post_position = { x = m.post.position.x, y = m.post.position.y }
        end
    end
end

function Public.is_carrying_active_flag(player)
    migrate()
    if not (player and player.valid) then
        return false
    end
    for _, m in pairs(this.missions) do
        if m.carrier == player.index and m.phase == 'carried' and m.issued and not m.redeemed
            and m.run_id == tostring(this.run) and m.deadline_tick and game.tick < m.deadline_tick then
            return true
        end
    end
    return false
end

RPG.register_spell_cast_validator(
    Token.register(function (player)
        if Public.is_carrying_active_flag(player) then
            return false, 'You cannot cast RPG spells while carrying the active mission flag.'
        end
        return true
    end)
)

local function remove_gui(player)
    local frame = player.gui.screen[frame_name]
    if frame then
        frame.destroy()
    end
end

local function cleanup(m)
    if m.post and m.post.valid then
        m.post.destroy()
    end
    if m.tag and m.tag.valid then
        m.tag.destroy()
    end
    m.carrier = nil
    for _, player in pairs(game.players) do
        remove_gui(player)
    end
end

local function close(m, phase)
    if not m then
        return
    end
    m.phase = phase
    if m.encounter_context then
        m.encounter_context.cancelled = true
    end
    this.missions[m.id] = nil
    this.last = m
    cleanup(m)
end

function Public.reset()
    migrate()
    this.run = this.run + 1
    local missions = this.missions
    this.missions = {}
    for _, m in pairs(missions) do
        m.phase = 'cancelled'
        if m.encounter_context then
            m.encounter_context.cancelled = true
        end
    end
    for _, m in pairs(missions) do
        cleanup(m)
    end
    this.last = nil
    this.next_tick = game.tick + wait_ticks
    this.next_spawn_tick = nil
    this.quick_delivery_tick = nil
    this.quick_deliveries = nil
    for _, player in pairs(game.players) do
        remove_gui(player)
    end
end

local function eligible(player, m)
    return player and player.valid and player.controller_type == defines.controllers.character
        and player.character and player.character.valid and player.character.health > 0
        and player.character.force.index == m.force_index
        and player.character.surface.index == m.surface_index
        and player.surface.index == m.surface_index and player.force.index == m.force_index
end

-- do not redeeem!
local function valid_mission(loco, m)
    if not m then
        return
    end
    if m.redeemed or m.phase == 'redeeming' then
        m.redeemed = true
        close(m, 'reward_unknown')
        return
    end
    if not loco or m.run_id ~= tostring(this.run) or not m.deadline_tick or game.tick >= m.deadline_tick
        or (m.phase ~= 'available' and m.phase ~= 'carried')
        or loco.surface.index ~= m.surface_index or loco.force.index ~= m.force_index
        or (m.phase == 'available' and not (m.post and m.post.valid and m.post.unit_number == m.post_unit)) then
        close(m, 'cancelled')
        return
    end
    if not m.reward then
        m.reward = Rewards.create(true)
    end
    return m
end

local function mission_count()
    local count = 0
    for _ in pairs(this.missions) do
        count = count + 1
    end
    return count
end

local function separated(pos, surface_index)
    for _, m in pairs(this.missions) do
        local other = m.post_position
        if other and m.surface_index == surface_index
            and (pos.x - other.x) ^ 2 + (pos.y - other.y) ^ 2 < min_flag_spacing ^ 2 then
            return false
        end
    end
    return true
end

local function spawn(loco)
    if not _DEBUG and WD.get_wave() < 200 then
        return
    end
    if mission_count() >= this.settings.max_flags then
        return
    end
    local surface = loco.surface

    local candidates = {}
    if _DEBUG then
        for distance = 8, 48, 8 do
            for lateral = -96, 96, 16 do
                candidates[#candidates + 1] = Orient.offset(loco.position, lateral, -Orient.sign() * distance)
            end
        end
    end
    for distance = 256, 511, 32 do
        for lateral = -96, 95, 16 do
            candidates[#candidates + 1] = Orient.offset(loco.position,
                Math.random(lateral, lateral + 15), -Orient.sign() * Math.random(distance, distance + 31))
        end
    end
    for i = #candidates, 2, -1 do
        local j = Math.random(1, i)
        candidates[i], candidates[j] = candidates[j], candidates[i]
    end
    for _, pos in ipairs(candidates) do
        if separated(pos, surface.index) and surface.is_chunk_generated({ x = Math.floor(pos.x / 32), y = Math.floor(pos.y / 32) })
            and surface.can_place_entity { name = 'character', position = pos, force = loco.force }
            and surface.can_place_entity { name = post_name, position = pos, force = loco.force } then
            local post = surface.create_entity { name = post_name, position = pos, force = loco.force }
            if post and post.valid then
                post.minable_flag, post.destructible = false, false
                if _DEBUG then
                    this.debug_retry_tick = nil
                end
                this.serial = this.serial + 1
                local reward = Rewards.create()
                local reward_scale = this.settings.reward / 100
                reward.coins = Math.max(1, Math.floor(reward.coins * reward_scale))
                reward.xp = Math.floor(reward.xp * reward_scale)
                reward.count = Math.max(1, Math.floor(reward.count * reward_scale))
                local m =
                {
                    run_id = tostring(this.run),
                    id = tostring(this.serial),
                    generation = 1,
                    phase = 'available',
                    issued = false,
                    redeemed = false,
                    reward = reward,
                    deadline_tick = game.tick + Math.random(15, 25) * 3600,
                    force_index = loco.force.index,
                    surface_index = surface.index,
                    post_position = { x = pos.x, y = pos.y },
                    post = post,
                    post_unit = post.unit_number
                }
                this.missions[m.id] = m
                this.next_spawn_tick = Math.max(this.next_spawn_tick or 0, game.tick + this.settings.cooldown * 3600)
                this.next_tick = this.next_spawn_tick
                Alert.alert_force(loco.force, 15, { 'mtn_v3_ctf.mission_started', Rewards.describe(m.reward), (m.deadline_tick - game.tick) / 3600 }, 'minor')
                return m
            end
        end
    end
    this.next_tick = game.tick + 600
    if _DEBUG then
        this.debug_retry_tick = game.tick + 600
    end
end

Commands.new('mtn_spawn_flag', { 'mtn_v3_ctf.spawn_flag_help' })
    :require_admin()
    :callback(
        function (player)
            migrate()
            if not is_enabled() then
                Alert.alert_player(player, 10, { 'mtn_v3_ctf.missing_prototypes' }, nil, nil, nil, 'personal')
                return
            end
            local loco = train_target()
            if not loco then
                Alert.alert_player(player, 10, { 'mtn_v3_ctf.mission_unavailable' }, nil, nil, nil, 'personal')
                return
            end
            for _, m in pairs(this.missions) do
                valid_mission(loco, m)
            end
            if mission_count() >= this.settings.max_flags then
                Alert.alert_player(player, 10, { 'mtn_v3_ctf.slots_full', this.settings.max_flags }, nil, nil, nil, 'personal')
                return
            end
            if spawn(loco) then
                Alert.alert_player(player, 10, { 'mtn_v3_ctf.mission_spawned' }, nil, nil, nil, 'personal')
            else
                Alert.alert_player(player, 10, { 'mtn_v3_ctf.invalid_placement' }, nil, nil, nil, 'personal')
            end
        end
    )

local function gui(player, m, loco)
    local visible = false
    if eligible(player, m) then
        if m.phase == 'available' then
            visible = m.post and m.post.valid and m.post.unit_number == m.post_unit
                and is_near(player.character.position, m.post.position)
                and Session.get_trusted_player(player)
        elseif m.phase == 'carried' and m.carrier == player.index and m.issued and loco and loco.valid
            and is_near(player.character.position, loco.position) then
            visible = true
        end
    end
    if not visible then
        return false
    end
    local frame = player.gui.screen[frame_name]
    if not frame then
        frame = player.gui.screen.add { type = 'frame', name = frame_name, direction = 'vertical', caption = { 'mtn_v3_ctf.capture_the_flag' } }
        frame.force_auto_center()
        frame.add { type = 'label', name = 'status', caption = '' }
        frame.status.style.single_line = false
        frame.add { type = 'button', name = pickup_name, caption = { 'mtn_v3_ctf.pick_up_flag_within_3_tiles' } }
        frame.add { type = 'button', name = deliver_name, caption = { 'mtn_v3_ctf.deliver_flag_at_locomotive' } }
    end
    frame[pickup_name].visible = m.phase == 'available'
    frame[deliver_name].visible = m.phase == 'carried'
    if frame.tags.mission_id ~= m.id then
        frame.tags = { mission_id = m.id }
        frame[pickup_name].tags = { mission_id = m.id }
        frame[deliver_name].tags = { mission_id = m.id }
    end
    local minutes_left = Math.ceil((m.deadline_tick - game.tick) / 3600)
    local status_tags = frame.status.tags or {}
    if status_tags.mission_id ~= m.id or status_tags.phase ~= m.phase or status_tags.minutes_left ~= minutes_left then
        local key = m.phase == 'available' and 'mtn_v3_ctf.retrieve_status' or 'mtn_v3_ctf.deliver_status'
        frame.status.caption = { key, minutes_left, Rewards.describe(m.reward) }
        frame.status.tags = { mission_id = m.id, phase = m.phase, minutes_left = minutes_left }
    end
    return true
end

local spawn_clock
spawn_clock = Task.register(function ()
    migrate()
    local stale = {}
    for _, m in pairs(this.missions) do
        if m.phase == 'carried' and not m.carrier then
            stale[#stale + 1] = m
        end
    end
    for i = 1, #stale do
        close(stale[i], 'failed')
    end
    local loco = is_enabled() and train_target() or nil
    if loco then
        for _, m in pairs(this.missions) do
            valid_mission(loco, m)
        end
        if not this.next_tick then
            this.next_tick = game.tick + wait_ticks
        end
        local pre_final_battle = WPT.get('pre_final_battle')
        local final_battle = WPT.get('final_battle')
        local game_won = WPT.get('game_won')
        local final_battle_reached = pre_final_battle or final_battle or game_won
        local next_tick = _DEBUG and (this.debug_retry_tick or 0) or this.next_tick
        if this.settings.enabled and not final_battle_reached and game.tick >= next_tick and game.tick >= (this.next_spawn_tick or 0) and mission_count() < this.settings.max_flags then
            spawn(loco)
        end
    end
    Task.set_timeout_in_ticks(600, spawn_clock)
end)

local function click(event)
    migrate()
    local element = event.element
    if not (element and element.valid and (element.name == pickup_name or element.name == deliver_name)) then
        return
    end
    if not is_enabled() then
        return
    end
    local loco = train_target()
    local id = element.tags and element.tags.mission_id
    local m = valid_mission(loco, id and this.missions[id])
    local player = game.get_player(event.player_index)
    if not m or not eligible(player, m) then
        return
    end
    if element.name == pickup_name then
        if not Session.get_trusted_player(player) then
            Alert.alert_player(player, 10, { 'mtn_v3_ctf.only_trusted' }, nil, nil, nil, 'personal')
            return
        end
        if m.phase ~= 'available' or m.issued or m.carrier or not is_near(player.character.position, m.post.position) then
            return
        end
        m.issued, m.phase, m.carrier = true, 'carried', player.index
        if m.post and m.post.valid then
            m.post.destroy()
        end
        for _, other in pairs(game.connected_players) do
            remove_gui(other)
        end
        Alert.alert_force(loco.force, 15, { 'mtn_v3_ctf.flag_picked_up', player.name, m.id }, 'minor')
        return
    end
    if m.phase == 'carried' and m.carrier == player.index and m.issued and not m.redeemed and is_near(player.character.position, loco.position) then
        m.redeemed, m.phase = true, 'redeeming'
        WPT.record_flag_delivery(m.run_id, m.id, m.generation)
        local ok, err = pcall(Rewards.deliver, loco, m.reward)
        m.reward_error = not ok and tostring(err) or nil
        if not ok then
            log('Flag mission reward failed (no retry): ' .. tostring(err))
        end
        close(m, ok and 'completed' or 'reward_failed')
        if ok then
            local quick_delivery_tick = this.quick_delivery_tick or 0
            local quick_deliveries = 0
            if game.tick < quick_delivery_tick then
                quick_deliveries = (this.quick_deliveries or 0) + 1
            end
            local cooldown = Math.min(this.settings.max_cooldown, this.settings.cooldown * 2 ^ quick_deliveries) * 3600
            this.quick_deliveries = quick_deliveries
            this.quick_delivery_tick = game.tick + cooldown + quick_delivery_ticks
            this.next_spawn_tick = Math.max(this.next_spawn_tick or 0, game.tick + cooldown)
            Alert.alert_force(loco.force, 15, { 'mtn_v3_ctf.mission_completed', Rewards.describe(m.reward) }, 'minor')
            Alert.alert_force(loco.force, 15, { 'mtn_v3_ctf.reward_delivered' }, 'minor')
        else
            Alert.alert_force(loco.force, 15, { 'mtn_v3_ctf.reward_failed' }, 'minor')
        end
    end
end

local function player_dying(event)
    migrate()
    local player = game.get_player(event.player_index)
    if not (player and player.valid) then
        return
    end
    local failed = {}
    for _, m in pairs(this.missions) do
        if m.carrier == player.index and m.phase == 'carried' then
            failed[#failed + 1] = m
        end
    end
    for i = 1, #failed do
        local m = failed[i]
        m.carrier = nil
        Alert.alert_all_players(15, { 'mtn_v3_ctf.carrier_died', player.name, m.id }, nil, nil, nil, 'minor')
        close(m, 'failed')
    end
end

local function position_changed(event)
    if not this.missions then
        return
    end
    local player = game.get_player(event.player_index)
    if not (player and player.valid) then
        return
    end
    local character = player.character
    local vehicle = player.vehicle
    local moving = player.walking_state and player.walking_state.walking
    if vehicle and vehicle.valid then
        moving = true
    end
    if character and character.valid and moving then
        for _, m in pairs(this.missions) do
            if m.phase == 'carried' and m.carrier == player.index and m.issued and not m.redeemed
                and m.run_id == tostring(this.run) and m.deadline_tick and game.tick < m.deadline_tick
                and eligible(player, m) then
                local previous = m.movement
                local p = character.position
                m.movement = { player = player.index, character = character, x = p.x, y = p.y, walking = true }
                if previous and previous.walking and previous.player == player.index and previous.character == character then
                    local distance = Math.sqrt((p.x - previous.x) ^ 2 + (p.y - previous.y) ^ 2)
                    if distance <= 16 then
                        m.walked_distance = (m.walked_distance or 0) + distance
                        m.encounter_distance = (m.encounter_distance or 0) + distance
                        if m.encounter_distance >= 8 and game.tick >= (m.next_encounter_tick or 0) then
                            m.encounters = (m.encounters or 0) + 1
                            m.encounter_distance = 0
                            m.next_encounter_tick = game.tick + 180
                            m.encounter_context = m.encounter_context or {}
                            local ramp = Math.min(1000, (m.encounters - 1) * 40 + m.walked_distance * 0.5)
                            local wave_number = WD.get_wave()
                            local max_biters = Math.clamp(4 + Math.floor((wave_number - 1000) / 250), 4, 12)
                            local biter_count = Math.min(max_biters, m.encounters)
                            if vehicle and vehicle.valid then
                                biter_count = biter_count * 2
                            end
                            local spawn_position = p
                            if vehicle and vehicle.valid and distance > 0 then
                                local lead = Math.min(80, Math.abs(vehicle.speed) * 60 + 10)
                                local ahead = { x = p.x + (p.x - previous.x) / distance * lead, y = p.y + (p.y - previous.y) / distance * lead }
                                spawn_position = character.surface.find_non_colliding_position('behemoth-biter', ahead, 16, 1) or p
                            end
                            Buried.buried_biter(character.surface, spawn_position, biter_count, nil,
                                {
                                    difficulty = Math.floor(Math.abs(Orient.progression(p))) * 0.20 + ramp,
                                    cancellation = m.encounter_context
                                })
                        end
                    end
                end
            end
        end
    end
    local loco = train_target()
    if not loco then
        remove_gui(player)
        return
    end
    local origin = character and character.valid and character.position
    local best, best_d
    if origin then
        for _, m in pairs(this.missions) do
            if m.deadline_tick and game.tick < m.deadline_tick and m.run_id == tostring(this.run) then
                local pos
                if m.phase == 'available' then
                    pos = m.post_position
                elseif m.phase == 'carried' and m.carrier == player.index then
                    pos = loco.position
                end
                if pos then
                    local d = (origin.x - pos.x) ^ 2 + (origin.y - pos.y) ^ 2
                    if d <= 9 and (not best_d or d < best_d or (d == best_d and tonumber(m.id) < tonumber(best.id))) then
                        best, best_d = m, d
                    end
                end
            end
        end
    end
    if not (best and gui(player, best, loco)) then
        remove_gui(player)
    end
end

local function surface_removed(event)
    migrate()
    local removed = {}
    for _, m in pairs(this.missions) do
        if m.surface_index == event.surface_index then
            removed[#removed + 1] = m
        end
    end
    for i = 1, #removed do
        close(removed[i], 'cancelled')
    end
end

local function arm_clock()
    migrate()
    if this.clock then
        return
    end
    this.clock = true
    Task.set_timeout_in_ticks(60, spawn_clock)
end

Event.on_init(arm_clock)
Event.add(defines.events.on_player_joined_game, arm_clock)
Event.add(defines.events.on_gui_click, click)
Event.add(defines.events.on_pre_player_died, player_dying)
Event.add(defines.events.on_player_changed_position, position_changed)
Event.add(defines.events.on_pre_surface_deleted, surface_removed)
Event.add(defines.events.on_pre_surface_cleared, surface_removed)

return Public
