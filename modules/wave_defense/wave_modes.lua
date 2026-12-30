-- by gerkiz for Comfy
local Public = require 'modules.wave_defense.table'
local Event = require 'utils.event'
local Alert = require 'utils.alert'
local Server = require 'utils.server'
local Math = require 'utils.math.math'

local default_mode = 'classic'
local update_ticks = 30

local mode_names = { 'classic', 'calm', 'siege', 'breach', 'surprise' }

local modes =
{
    classic = {},
    calm =
    {
        rest = 60 * 240,
        warning = 60 * 20,
        attack_min = 60 * 90,
        attack_max = 60 * 240,
        end_threat = 0.25
    },
    siege =
    {
        rest = 60 * 150,
        warning = 60 * 20,
        attack_min = 60 * 120,
        attack_max = 60 * 300,
        end_threat = 0.25
    },
    breach =
    {
        rest = 60 * 210,
        warning = 60 * 20,
        attack_min = 60 * 120,
        attack_max = 60 * 300,
        end_threat = 0.25,
        breach_waves = 3
    },
    surprise =
    {
        rest = 60 * 90,
        rest_max = 60 * 300,
        warning = 60 * 10,
        warning_max = 60 * 35,
        random_attacks = true
    }
}

local attacks =
{
    normal = { attack_min = 60 * 120, attack_max = 60 * 300, end_threat = 0.25, groups = 1 },
    rush = { attack_min = 60 * 45, attack_max = 60 * 120, end_threat = 0.25, groups = 3 },
    long = { attack_min = 60 * 240, attack_max = 60 * 480, end_threat = 0.1, groups = 1 },
    bosses = { attack_min = 60 * 90, attack_max = 60 * 240, end_threat = 0.25, groups = 1, boss_groups = 2 },
    ambush = { attack_min = 60 * 60, attack_max = 60 * 180, end_threat = 0.25, groups = 2 }
}

local attack_chances =
{
    { name = 'normal', weight = 30, from_wave = 0 },
    { name = 'long', weight = 15, from_wave = 0 },
    { name = 'false_alarm', weight = 10, from_wave = 20 },
    { name = 'rush', weight = 20, from_wave = 30 },
    { name = 'ambush', weight = 13, from_wave = 50 },
    { name = 'bosses', weight = 12, from_wave = 100 }
}

local hints = { 'normal', 'rush', 'long', 'bosses' }

local function update_phase()
    local mode = modes[Public.get_wave_mode()]
    local wave_number = Public.get('wave_number')
    if not mode.rest or wave_number == 0 then
        return
    end

    local paused = Public.get('paused')
    local game_lost = Public.get('game_lost')
    local final_battle = Public.get('final_battle')
    if paused or game_lost or final_battle then
        return
    end

    local threat = Public.get('threat')
    local phase = Public.get('wave_phase')
    if not phase then
        phase = { name = 'attack', left = mode.attack_max, passed = 0, start_threat = threat }
        if mode.random_attacks then
            phase.attack = 'normal'
            phase.left = attacks.normal.attack_max
        end
        Public.set('wave_phase', phase)
        return
    end

    phase.left = phase.left - update_ticks
    phase.passed = phase.passed + update_ticks

    local boss_wave = Public.get('boss_wave')
    local attack = attacks[phase.attack]
    if phase.name == 'attack' then
        local settings = attack or mode
        if phase.left > 0 and (phase.passed < settings.attack_min or threat > phase.start_threat * settings.end_threat) then
            return
        end
    elseif phase.left > 0 and not (phase.name == 'rest' and boss_wave) then
        return
    end

    local next_phase = { passed = 0, start_threat = threat }
    if phase.name == 'attack' or phase.attack == 'false_alarm' then
        next_phase.name = 'rest'
        next_phase.left = mode.rest
        if mode.rest_max then
            next_phase.left = Math.random(mode.rest, mode.rest_max)
        end
    elseif phase.name == 'warning' then
        next_phase.name = 'attack'
        next_phase.left = mode.attack_max
        if attack then
            next_phase.left = attack.attack_max
            next_phase.attack = phase.attack
            next_phase.boss_groups = attack.boss_groups
        end
    elseif mode.random_attacks then
        local name = 'normal'
        if not boss_wave then
            local last_attack = Public.get('last_attack')
            local choices = {}
            local total = 0
            for _, choice in ipairs(attack_chances) do
                if wave_number >= choice.from_wave and choice.name ~= last_attack then
                    choices[#choices + 1] = choice
                    total = total + choice.weight
                end
            end

            local roll = Math.random(1, total)
            for _, choice in ipairs(choices) do
                roll = roll - choice.weight
                if roll <= 0 then
                    name = choice.name
                    break
                end
            end
        end
        Public.set('last_attack', name)

        next_phase.attack = name
        if name == 'ambush' then
            next_phase.name = 'attack'
            next_phase.left = attacks.ambush.attack_max
        else
            next_phase.name = 'warning'
            next_phase.left = Math.random(mode.warning, mode.warning_max)
            local hint = name
            if name == 'false_alarm' then
                hint = hints[Math.random(1, #hints)]
            end
            Alert.alert_all_players(15, { 'wave_defense.hint_' .. hint }, nil, 'achievement/tech-maniac', 0.75)
        end
    else
        next_phase.name = 'warning'
        next_phase.left = mode.warning
        local message = { 'wave_defense.attack_warning', math.floor(mode.warning / 60), math.floor(threat) }
        local direction = Public.get('wave_direction')
        if direction then
            message = { '', message, ' ', { 'wave_defense.attack_direction', { 'wave_defense.direction_' .. direction } } }
        end
        Alert.alert_all_players(15, message, nil, 'achievement/tech-maniac', 0.75)
    end
    Public.set('wave_phase', next_phase)
end

function Public.get_wave_mode()
    local name = Public.get('wave_mode')
    if not modes[name] then
        return default_mode
    end
    return name
end

function Public.get_wave_mode_names()
    return mode_names
end

function Public.set_wave_mode(name)
    if not modes[name] then
        return false
    end
    Public.set('wave_mode', name)
    Public.set('wave_phase', 'nil')
    Server.output_script_data('[Wave Defense] mode set to: ' .. name)
    return true
end

function Public.get_wave_phase()
    if not modes[Public.get_wave_mode()].rest then
        return
    end
    return Public.get('wave_phase')
end

function Public.is_wave_resting()
    local phase = Public.get_wave_phase()
    return phase ~= nil and phase.name ~= 'attack'
end

function Public.hides_wave_plan()
    return modes[Public.get_wave_mode()].random_attacks or false
end

function Public.spawn_wave_groups(spawn)
    local phase = Public.get_wave_phase()
    local attack = phase and attacks[phase.attack]
    if not attack then
        spawn()
        return
    end

    for _ = 1, attack.groups do
        local bosses = (phase.boss_groups or 0) > 0
        if spawn(nil, bosses) and bosses then
            phase.boss_groups = phase.boss_groups - 1
        end
    end
end

function Public.on_wall_breached()
    local mode = modes[Public.get_wave_mode()]
    local wave_number = Public.get('wave_number')
    local final_battle = Public.get('final_battle')
    if not mode.breach_waves or wave_number == 0 or final_battle then
        return
    end

    local threat = Public.get('threat')
    local threat_gain_multiplier = Public.get('threat_gain_multiplier')
    threat = threat + math.floor(wave_number * threat_gain_multiplier * mode.breach_waves)
    Public.set('threat', threat)

    local phase = Public.get('wave_phase')
    if not phase or phase.name ~= 'rest' then
        return
    end

    Public.set('wave_phase', { name = 'warning', left = mode.warning, passed = 0, start_threat = threat })
    local message = { 'wave_defense.attack_warning', math.floor(mode.warning / 60), math.floor(threat) }
    local direction = Public.get('wave_direction')
    if direction then
        message = { '', message, ' ', { 'wave_defense.attack_direction', { 'wave_defense.direction_' .. direction } } }
    end
    Alert.alert_all_players(15, message, nil, 'achievement/tech-maniac', 0.75)
end

Event.on_nth_tick(update_ticks, update_phase)

return Public
