local Public = require 'maps.mountain_fortress_v3.table'
local Alert = require 'utils.alert'
local Server = require 'utils.server'
local Math = require 'utils.math.math'

local shield_trigger_ratio = 0.15
local shield_capacity_ratio = 0.10
local shield_duration = 600
local shield_cooldown = 108000

local function create_defense_system(position, name, target)
    local active_surface_index = Public.get('active_surface_index')
    local surface = game.surfaces[active_surface_index]

    local random_angles =
    {
        Math.rad(Math.random(359)),
        Math.rad(Math.random(359)),
        Math.rad(Math.random(359)),
        Math.rad(Math.random(359))
    }

    surface.create_entity(
        {
            name = name,
            position = { x = position.x, y = position.y },
            target = target,
            speed = 1.5,
            force = 'player'
        }
    )
    surface.create_entity(
        {
            name = name,
            position =
            {
                x = position.x + 12 * Math.cos(random_angles[1]),
                y = position.y + 12 * Math.sin(random_angles[1])
            },
            target = target,
            speed = 1.5,
            force = 'player'
        }
    )
    surface.create_entity(
        {
            name = name,
            position =
            {
                x = position.x + 12 * Math.cos(random_angles[2]),
                y = position.y + 12 * Math.sin(random_angles[2])
            },
            target = target,
            speed = 1.5,
            force = 'player'
        }
    )
    surface.create_entity(
        {
            name = name,
            position =
            {
                x = position.x + 12 * Math.cos(random_angles[3]),
                y = position.y + 12 * Math.sin(random_angles[3])
            },
            target = target,
            speed = 1.5,
            force = 'player'
        }
    )
    surface.create_entity(
        {
            name = name,
            position =
            {
                x = position.x + 12 * Math.cos(random_angles[4]),
                y = position.y + 12 * Math.sin(random_angles[4])
            },
            target = target,
            speed = 1.5,
            force = 'player'
        }
    )
end

function Public.enable_poison_defense(pos)
    local locomotive = Public.get('locomotive')
    if not locomotive then
        return
    end
    if not locomotive.valid then
        return
    end
    pos = pos or locomotive.position
    create_defense_system({ x = pos.x, y = pos.y }, 'poison-cloud', pos)
end

function Public.enable_robotic_defense(pos)
    local locomotive = Public.get('locomotive')
    if not locomotive then
        return
    end
    if not locomotive.valid then
        return
    end

    pos = pos or locomotive.position
    create_defense_system({ x = pos.x, y = pos.y }, 'destroyer-capsule', pos)
end

function Public.get_train_caption()
    local upgrades = Public.get('upgrades')
    local name = { 'mtn_v3_train.comfy_choo_choo' }
    if upgrades.train_shield.charged then
        return { '', name, ' [item=energy-shield-equipment]' }
    end
    return name
end

function Public.update_train_caption()
    local caption = Public.get('caption')
    if caption and caption.valid then
        caption.text = Public.get_train_caption()
    end
end

function Public.absorb_train_damage(damage)
    local this = Public.get()
    local shield = this.upgrades.train_shield
    if this.locomotive_health <= 0 then
        return damage
    end

    if shield.remaining > 0 and game.tick >= shield.expires then
        shield.remaining = 0
    end

    if shield.remaining <= 0 then
        if not shield.charged or this.locomotive_health - damage > this.locomotive_max_health * shield_trigger_ratio then
            return damage
        end

        local tick = game.tick
        shield.charged = false
        shield.remaining = this.locomotive_max_health * shield_capacity_ratio
        shield.expires = tick + shield_duration
        shield.ready_tick = tick + shield_cooldown
        Public.update_train_caption()

        local locomotive = this.locomotive
        this.train_shield_circle =
            rendering.draw_circle
            {
                surface = locomotive.surface,
                target = locomotive,
                color = { 0, 0.8, 1 },
                filled = false,
                radius = 6,
                width = 8,
                time_to_live = shield_duration
            }
        Alert.alert_all_players_location({ position = locomotive.position }, { 'entity.train_shield_activated' }, nil, nil, 'global')
        Server.to_discord_embed('The train is close to being nom\'d by the biters! The emergency shield has been activated!')
    end

    local absorbed = Math.min(damage, shield.remaining)
    shield.remaining = shield.remaining - absorbed
    if shield.remaining <= 0 then
        local circle = this.train_shield_circle
        if circle and circle.valid then
            circle.destroy()
        end
        this.train_shield_circle = nil
    end
    return damage - absorbed
end

function Public.get_train_shield_status()
    local this = Public.get()
    local shield = this.upgrades.train_shield
    if shield.charged then
        return 'charged'
    end
    if shield.bought >= this.market_limits.train_shield_limit then
        return 'limit'
    end
    if game.tick < shield.ready_tick then
        return 'cooldown', Math.ceil((shield.ready_tick - game.tick) / 3600)
    end
    return 'available'
end

return Public
