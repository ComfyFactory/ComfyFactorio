local Event = require 'utils.event'
local Public = require 'maps.mountain_fortress_v3.table'
local ICW = require 'maps.mountain_fortress_v3.icw.main'
local WD = require 'modules.wave_defense.table'
local Session = require 'utils.datastore.session_data'
local RPG = require 'modules.rpg.main'
local Gui = require 'utils.gui'
local Server = require 'utils.server'
local Alert = require 'utils.alert'
local Math2D = require 'math2d'
local SpamProtection = require 'utils.spam_protection'
local LinkedChests = require 'maps.mountain_fortress_v3.icw.linked_chests'
local Orient = require 'maps.mountain_fortress_v3.orientation'
local Math = require 'utils.math.math'

local format_number = require 'util'.format_number

local concat = table.concat
local main_frame_name = Gui.uid_name()
local close_market_gui_name = Gui.uid_name()

local shopkeeper = '[color=blue]Shopkeeper:[/color]\n'

local space =
{
    minimal_height = 10,
    top_padding = 0,
    bottom_padding = 0
}

local function add_style(frame, style)
    for k, v in pairs(style) do
        frame.style[k] = v
    end
end

local function add_space(frame)
    add_style(frame.add { type = 'line', direction = 'horizontal' }, space)
end

local function add_mystical_chest(surface)
    local this = Public.get()

    if this.mystical_chest_enabled then
        if this.mystical_chest and this.mystical_chest.valid then
            this.mystical_chest.destroy()
        end

        local position = { x = this.market.position.x, y = this.market.position.y + 2 }
        local req_chest = surface.find_entities_filtered { name = 'requester-chest', position = position }

        this.mystical_chest = req_chest[#req_chest] or surface.create_entity { name = 'requester-chest', position = position, force = 'neutral' }
        this.mystical_chest.minable_flag = false
        this.mystical_chest.destructible = false
        if not this.mystical_chest_price then
            Public.add_mystical_chest()
        end
        rendering.draw_text
        {
            text = { 'mtn_v3_market.mystical_chest' },
            surface = surface,
            target = this.mystical_chest,
            scale = 1.2,
            color = { r = 0.98, g = 0.66, b = 0.22 },
            alignment = 'center'
        }
    end
end

local function get_player_data(player, remove)
    local storage_data = Public.get('player_market_settings')
    if not storage_data then
        Public.set('player_market_settings', {})
        storage_data = Public.get('player_market_settings')
    end

    local data = storage_data[player.name]
    if remove and data then
        storage_data[player.name] = nil
        return
    end

    if not storage_data[player.name] then
        storage_data[player.name] =
        {
            quality = 1,
        }
    end

    return storage_data[player.name]
end

local function get_player_quality(player)
    if not player or not player.valid then
        return 'normal'
    end

    local quality_list = Public.get('quality_list')

    local player_data = get_player_data(player)
    local quality = quality_list[player_data.quality]
    return string.lower(quality)
end

local function get_player_quality_int(player)
    if not player or not player.valid then
        return 1
    end

    local is_coin_quality_enabled = Public.get('is_coin_quality_enabled')
    if not is_coin_quality_enabled then
        return 1
    end

    local player_data = get_player_data(player)
    return player_data.quality
end

local function get_currency_quality(player)
    if Public.get('is_coin_quality_enabled') then
        return get_player_quality(player)
    end
    return 'normal'
end

local function get_item_count(player, name)
    if not player or not player.valid then
        return 0
    end

    return player.get_main_inventory().get_item_count({ name = name, quality = get_currency_quality(player) })
end

local function remove_item_count(player, name, count)
    if not player or not player.valid then
        return 0
    end
    player.remove_item({ name = name, count = count, quality = get_currency_quality(player) })
end

local function get_items(player)
    local market_limits = Public.get('market_limits')
    local main_market_items = table.deepcopy(Public.get('main_market_items'))
    local flame_turret = Public.get('upgrades').flame_turret.bought
    local upgrades = Public.get('upgrades')
    local fixed_prices = Public.get('marked_fixed_prices')
    local market_rpg_purchased = Public.get('market_rpg_purchased')

    local health_cost = Math.round(fixed_prices.health_cost * (1 + upgrades.health_upgrades))
    local pickaxe_cost = Math.round(fixed_prices.pickaxe_cost * (0.1 + upgrades.pickaxe_tier / 2))
    local aura_cost = Math.round(fixed_prices.aura_cost * (1 + upgrades.aura_upgrades))
    local xp_point_boost_cost = Math.round(fixed_prices.xp_point_boost_cost * (1 + upgrades.xp_points_upgrade))
    local explosive_bullets_cost = Math.round(fixed_prices.explosive_bullets_cost)
    local flamethrower_turrets_cost = Math.round(fixed_prices.flamethrower_turrets_cost * (1 + flame_turret))
    local land_mine_cost = Math.round(fixed_prices.land_mine_cost * (1 + upgrades.landmine.bought))
    local upgraded_tile_when_mining_cost = fixed_prices.tile_when_mining_cost

    local pickaxe_upgrades = Public.pickaxe_upgrades

    local quality_price = get_player_quality_int(player)

    local offer = pickaxe_upgrades[upgrades.pickaxe_tier]

    if upgrades.pickaxe_tier >= market_limits.pickaxe_tier_limit then
        main_market_items['upgrade_pickaxe'] =
        {
            stack = 1,
            value = 'coin',
            price = pickaxe_cost,
            tooltip = ({ 'main_market.sold_out' }),
            sprite = 'achievement/delivery-service',
            enabled = false,
            upgrade = true,
            static = true
        }
    else
        main_market_items['upgrade_pickaxe'] =
        {
            stack = 1,
            value = 'coin',
            price = pickaxe_cost,
            tooltip = ({ 'main_market.purchase_pickaxe', Public.localised_pickaxe_name(offer), upgrades.pickaxe_tier, market_limits.pickaxe_tier_limit }),
            sprite = 'achievement/delivery-service',
            enabled = true,
            upgrade = true,
            static = true
        }
    end

    if upgrades.health_upgrades >= market_limits.health_upgrades_limit then
        main_market_items['locomotive_max_health'] =
        {
            stack = 1,
            value = 'coin',
            price = health_cost,
            tooltip = ({ 'locomotive.limit_reached' }),
            sprite = 'achievement/getting-on-track',
            enabled = false,
            upgrade = true,
            static = true
        }
    else
        main_market_items['locomotive_max_health'] =
        {
            stack = 1,
            value = 'coin',
            price = health_cost,
            tooltip = ({ 'main_market.locomotive_max_health', upgrades.health_upgrades, market_limits.health_upgrades_limit }),
            sprite = 'achievement/getting-on-track',
            enabled = true,
            upgrade = true,
            static = true
        }
    end

    if upgrades.locomotive_aura_radius == market_limits.aura_limit then
        main_market_items['locomotive_aura_radius'] =
        {
            stack = 1,
            value = 'coin',
            price = aura_cost,
            tooltip = ({ 'locomotive.limit_reached' }),
            sprite = 'achievement/tech-maniac',
            enabled = false,
            upgrade = true,
            static = true
        }
    else
        main_market_items['locomotive_aura_radius'] =
        {
            stack = 1,
            value = 'coin',
            price = aura_cost,
            tooltip = ({ 'main_market.locomotive_aura_radius', upgrades.aura_upgrades, upgrades.aura_upgrades_max }),
            sprite = 'achievement/tech-maniac',
            enabled = true,
            upgrade = true,
            static = true
        }
    end

    if upgrades.has_upgraded_tile_when_mining then
        main_market_items['upgraded_tile_when_mining_cost'] =
        {
            stack = 1,
            value = 'coin',
            price = upgraded_tile_when_mining_cost,
            tooltip = ({ 'main_market.sold_out' }),
            sprite = 'achievement/run-forrest-run',
            enabled = false,
            upgrade = true,
            static = true
        }
    else
        main_market_items['upgraded_tile_when_mining_cost'] =
        {
            stack = 1,
            value = 'coin',
            price = upgraded_tile_when_mining_cost,
            tooltip = ({ 'main_market.tile_when_mining' }),
            sprite = 'achievement/run-forrest-run',
            enabled = true,
            upgrade = true,
            static = true
        }
    end

    if upgrades.xp_points_upgrade >= market_limits.xp_points_limit then
        main_market_items['xp_points_boost'] =
        {
            stack = 1,
            value = 'coin',
            price = xp_point_boost_cost,
            tooltip = ({ 'locomotive.limit_reached' }),
            sprite = 'achievement/trans-factorio-express',
            enabled = false,
            upgrade = true,
            static = true
        }
    else
        main_market_items['xp_points_boost'] =
        {
            stack = 1,
            value = 'coin',
            price = xp_point_boost_cost,
            tooltip = ({ 'main_market.xp_points_boost', upgrades.xp_points_upgrade, market_limits.xp_points_limit }),
            sprite = 'achievement/trans-factorio-express',
            enabled = true,
            upgrade = true,
            static = true
        }
    end

    local aura_regeneration_available = upgrades.aura_regeneration < market_limits.aura_regeneration_limit
    main_market_items['aura_regeneration'] =
    {
        stack = 1,
        value = 'coin',
        price = Math.round(fixed_prices.aura_regeneration_cost * (1 + upgrades.aura_regeneration)),
        tooltip = aura_regeneration_available and { 'main_market.aura_regeneration', upgrades.aura_regeneration, market_limits.aura_regeneration_limit } or { 'locomotive.limit_reached' },
        sprite = 'item/raw-fish',
        enabled = aura_regeneration_available,
        upgrade = true,
        static = true
    }

    local aura_speed_available = upgrades.aura_speed < market_limits.aura_speed_limit
    main_market_items['aura_speed'] =
    {
        stack = 1,
        value = 'coin',
        price = Math.round(fixed_prices.aura_speed_cost * (1 + upgrades.aura_speed)),
        tooltip = aura_speed_available and { 'main_market.aura_speed', upgrades.aura_speed, market_limits.aura_speed_limit } or { 'locomotive.limit_reached' },
        sprite = 'item/exoskeleton-equipment',
        enabled = aura_speed_available,
        upgrade = true,
        static = true
    }

    local shield_status, shield_minutes = Public.get_train_shield_status()
    local train_shield_available = shield_status == 'available'
    main_market_items['train_shield'] =
    {
        stack = 1,
        value = 'coin',
        price = Math.round(fixed_prices.train_shield_cost * (1 + upgrades.train_shield.bought)),
        tooltip = train_shield_available and { 'main_market.train_shield', market_limits.train_shield_limit } or { 'main_market.train_shield_' .. shield_status, shield_minutes },
        sprite = 'item/energy-shield-equipment',
        enabled = train_shield_available,
        upgrade = true,
        static = true
    }

    if upgrades.explosive_bullets_purchased then
        main_market_items['explosive_bullets'] =
        {
            stack = 1,
            value = 'coin',
            price = explosive_bullets_cost,
            tooltip = ({ 'main_market.sold_out' }),
            sprite = 'achievement/steamrolled',
            enabled = false,
            upgrade = true,
            static = true
        }
    else
        main_market_items['explosive_bullets'] =
        {
            stack = 1,
            value = 'coin',
            price = explosive_bullets_cost,
            tooltip = ({ 'main_market.explosive_bullets' }),
            sprite = 'achievement/steamrolled',
            enabled = true,
            upgrade = true,
            static = true
        }
    end

    main_market_items['flamethrower_turrets'] =
    {
        stack = 1,
        value = 'coin',
        price = flamethrower_turrets_cost,
        tooltip = ({ 'main_market.flamethrower_turret', flame_turret }),
        sprite = 'achievement/pyromaniac',
        enabled = true,
        upgrade = true,
        static = true
    }
    main_market_items['land_mine'] =
    {
        stack = 1,
        value = 'coin',
        price = land_mine_cost,
        tooltip = ({ 'main_market.land_mine', upgrades.landmine.bought }),
        sprite = 'achievement/watch-your-step',
        enabled = true,
        upgrade = true,
        static = true
    }

    if game.forces.player.technologies['logistics'].researched then
        main_market_items['loader'] =
        {
            stack = 1,
            value = 'coin',
            price = 128,
            tooltip = ({ 'entity-name.loader' }),
            upgrade = false,
            static = true
        }
    end
    if game.forces.player.technologies['logistics-2'].researched then
        main_market_items['fast-loader'] =
        {
            stack = 1,
            value = 'coin',
            price = 256,
            tooltip = ({ 'entity-name.fast-loader' }),
            upgrade = false,
            static = true
        }
    end
    if game.forces.player.technologies['logistics-3'].researched then
        main_market_items['express-loader'] =
        {
            stack = 1,
            value = 'coin',
            price = 512,
            tooltip = ({ 'entity-name.express-loader' }),
            upgrade = false,
            static = true
        }
    end
    if game.forces.player.technologies['turbo-transport-belt'] and game.forces.player.technologies['turbo-transport-belt'].researched then
        main_market_items['turbo-loader'] =
        {
            stack = 1,
            value = 'coin',
            price = 1024,
            tooltip = ({ 'entity-name.turbo-loader' }),
            upgrade = false,
            static = true
        }
    end
    local current_planet = Public.get_stateful_settings('current_planet')
    if current_planet == 'aquilo' then
        main_market_items['heating-tower'] =
        {
            stack = 1,
            value = 'coin',
            price = 128,
            tooltip = ({ 'entity-name.heating-tower' }),
            upgrade = false,
            static = true
        }
    elseif current_planet == 'fulgora' then
        main_market_items['lightning-rod'] =
        {
            stack = 1,
            value = 'coin',
            price = 128,
            tooltip = ({ 'entity-name.lightning-rod' }),
            upgrade = false,
            static = true
        }
    end
    main_market_items['linked-chest'] =
    {
        stack = 1,
        value = 'coin',
        price = 500,
        tooltip = ({ 'entity-name.linked-chest' }),
        upgrade = false,
        static = true
    }

    main_market_items['small-lamp'] =
    {
        stack = 1,
        value = 'coin',
        price = 5,
        tooltip = ({ 'entity-name.small-lamp' }),
        upgrade = false,
        static = false
    }

    if game.forces.player.technologies['discharge-defense-equipment'].researched then
        main_market_items['discharge-defense-equipment'] =
        {
            stack = 1,
            value = 'coin',
            price = 9216,
            tooltip = ({ 'equipment-name.discharge-defense-equipment' }),
            upgrade = false,
            static = false
        }
        main_market_items['discharge-defense-remote'] =
        {
            stack = 1,
            value = 'coin',
            price = 1024,
            tooltip = ({ 'item-name.discharge-defense-remote' }),
            upgrade = false,
            static = false
        }
    end

    if script.active_mods['space-age'] and game.forces.player.technologies['planet-discovery-vulcanus'].researched then
        main_market_items['tungsten-ore'] =
        {
            stack = 50,
            value = 'coin',
            price = 12,
            tooltip = ({ 'item-name.tungsten-ore' }),
            upgrade = false,
            static = false
        }
        main_market_items['calcite'] =
        {
            stack = 50,
            value = 'coin',
            price = 12,
            tooltip = ({ 'item-name.calcite' }),
            upgrade = false,
            static = false
        }
    end

    if game.forces.player.technologies['artillery'].researched then
        main_market_items['artillery-turret'] =
        {
            stack = 1,
            value = 'coin',
            price = 9216,
            tooltip = ({ 'item-name.artillery-turret' }),
            upgrade = false,
            static = false
        }
        main_market_items['artillery-shell'] =
        {
            stack = 1,
            value = 'coin',
            price = 1024,
            tooltip = ({ 'item-name.artillery-shell' }),
            upgrade = false,
            static = false
        }
    end

    main_market_items['wood'] =
    {
        stack = 50,
        value = 'coin',
        price = 12,
        tooltip = ({ 'item-name.wood' }),
        upgrade = false,
        static = false
    }
    main_market_items['iron-ore'] =
    {
        stack = 50,
        value = 'coin',
        price = 12,
        tooltip = ({ 'item-name.iron-ore' }),
        upgrade = false,
        static = false
    }
    main_market_items['copper-ore'] =
    {
        stack = 50,
        value = 'coin',
        price = 12,
        tooltip = ({ 'item-name.copper-ore' }),
        upgrade = false,
        static = false
    }
    main_market_items['stone'] =
    {
        stack = 50,
        value = 'coin',
        price = 12,
        tooltip = ({ 'item-name.stone' }),
        upgrade = false,
        static = false
    }
    main_market_items['coal'] =
    {
        stack = 50,
        value = 'coin',
        price = 12,
        tooltip = ({ 'item-name.coal' }),
        upgrade = false,
        static = false
    }
    main_market_items['uranium-ore'] =
    {
        stack = 50,
        value = 'coin',
        price = 12,
        tooltip = ({ 'item-name.uranium-ore' }),
        upgrade = false,
        static = false
    }
    main_market_items['land-mine'] =
    {
        stack = 1,
        value = 'coin',
        price = 10,
        tooltip = ({ 'entity-name.land-mine' }),
        upgrade = false,
        static = false
    }

    if Public.is_modded then
        main_market_items['raw-fish'] =
        {
            stack = 1,
            value = 'coin',
            price = 20,
            tooltip = ({ 'item-name.raw-fish' }),
            upgrade = false,
            static = false
        }
    else
        main_market_items['raw-fish'] =
        {
            stack = 1,
            value = 'coin',
            price = 4,
            tooltip = ({ 'item-name.raw-fish' }),
            upgrade = false,
            static = false
        }
    end
    main_market_items['firearm-magazine'] =
    {
        stack = 1,
        value = 'coin',
        price = 5,
        tooltip = ({ 'item-name.firearm-magazine' }),
        upgrade = false,
        static = false
    }
    main_market_items['crude-oil-barrel'] =
    {
        stack = 1,
        value = 'coin',
        price = 8,
        tooltip = ({ 'item-name.crude-oil-barrel' }),
        upgrade = false,
        static = false
    }
    if upgrades.burner_generator.bought >= upgrades.burner_generator.limit then
        main_market_items['burner-generator'] =
        {
            stack = 1,
            value = 'coin',
            price = 300,
            tooltip = ({ 'main_market.sold_out' }),
            enabled = false,
            upgrade = false,
            static = true
        }
    else
        main_market_items['burner-generator'] =
        {
            stack = 1,
            value = 'coin',
            price = 300,
            tooltip = { 'mtn_v3_market.burner_generator_bought', { 'item-name.burner-generator' }, upgrades.burner_generator.bought, upgrades.burner_generator.limit },
            upgrade = false,
            static = true
        }
    end

    main_market_items['car'] =
    {
        stack = 1,
        value = 'coin',
        price = 4500,
        tooltip = ({ 'main_market.car' }),
        upgrade = false,
        static = true
    }

    main_market_items['tank'] =
    {
        stack = 1,
        value = 'coin',
        price = 12000,
        tooltip = ({ 'main_market.tank' }),
        upgrade = false,
        static = true
    }
    local wave_number = WD.get_wave()

    if wave_number >= 650 then
        main_market_items['tank-cannon'] =
        {
            stack = 1,
            value = 'coin',
            price = 25000,
            tooltip = ({ 'item-name.tank-cannon' }),
            upgrade = false,
            static = true,
            enabled = true
        }
    else
        main_market_items['tank-cannon'] =
        {
            stack = 1,
            value = 'coin',
            price = 25000,
            tooltip = ({ 'main_market.tank_cannon_na', 650 }),
            upgrade = false,
            static = true,
            enabled = false
        }
    end
    if wave_number >= 100 then
        main_market_items['vehicle-machine-gun'] =
        {
            stack = 1,
            value = 'coin',
            price = 500,
            tooltip = ({ 'item-name.vehicle-machine-gun' }),
            upgrade = false,
            static = true,
            enabled = true
        }
    else
        main_market_items['vehicle-machine-gun'] =
        {
            stack = 1,
            value = 'coin',
            price = 500,
            tooltip = ({ 'main_market.vehicle_machine_gun_na', 100 }),
            upgrade = false,
            static = true,
            enabled = false
        }
    end

    main_market_items['roboport'] =
    {
        stack = 1,
        value = 'coin',
        price = fixed_prices.roboport_cost,
        tooltip = ({ 'entity-name.roboport' }),
        upgrade = false,
        static = true
    }

    main_market_items['construction-robot'] =
    {
        stack = 1,
        value = 'coin',
        price = fixed_prices.construction_bot_cost,
        tooltip = ({ 'entity-name.construction-robot' }),
        upgrade = false,
        static = true
    }

    main_market_items['storage-chest'] =
    {
        stack = 1,
        value = 'coin',
        price = fixed_prices.chest_cost,
        tooltip = ({ 'entity-name.storage-chest' }),
        upgrade = false,
        static = true
    }

    if not market_rpg_purchased[player.index] then
        market_rpg_purchased[player.index] = 0
    end

    if market_rpg_purchased[player.index] >= market_limits.rpg_reset_skills_limit then
        main_market_items['rpg_reset_skills'] =
        {
            stack = 1,
            value = 'coin',
            price = fixed_prices.rpg_reset_skills_cost,
            tooltip = ({ 'main_market.sold_out' }),
            sprite = 'achievement/minions',
            upgrade = false,
            player_upgrade = true,
            static = true,
            enabled = false
        }
    else
        main_market_items['rpg_reset_skills'] =
        {
            stack = 1,
            value = 'coin',
            price = fixed_prices.rpg_reset_skills_cost,
            sprite = 'achievement/minions',
            tooltip = ({ 'main_market.rpg_reset_skills', market_rpg_purchased[player.index], market_limits.rpg_reset_skills_limit }),
            upgrade = false,
            player_upgrade = true,
            static = true
        }
    end

    local purchased_zones = Public.get('purchased_zones')
    if not purchased_zones then
        Public.set('purchased_zones', {})
        purchased_zones = Public.get('purchased_zones')
    end

    local max_zone_reached = 0
    for _, p in pairs(game.connected_players) do
        local rpg_data = RPG.get_value_from_player(p.index, 'max_zone')
        if rpg_data and rpg_data > max_zone_reached then
            max_zone_reached = rpg_data
        end
    end

    local zone_purchase_price = 50000
    local zone_purchase_enabled = Public.is_modded_pt2 and max_zone_reached >= 3

    local function get_next_available_index()
        local adjusted_zones = Public.get('adjusted_zones')
        local max_index = adjusted_zones.size or 132
        local start_index = max_zone_reached + 1
        if start_index < 3 then
            start_index = 3
        end
        for i = start_index, max_index do
            if not purchased_zones[i] then
                if not adjusted_zones.zone_by_index or not adjusted_zones.zone_by_index[i] then
                    return i
                end
            end
        end
        return nil
    end

    local function get_zone_purchase_count(zone_name)
        local count = 0
        for _, zone_data in pairs(purchased_zones) do
            local zone = zone_data
            if type(zone_data) == 'table' then
                zone = zone_data.zone
            end
            if zone == zone_name then
                count = count + 1
            end
        end
        return count
    end

    local next_index = get_next_available_index()

    if zone_purchase_enabled and next_index then
        local gleba_count = get_zone_purchase_count('gleba')
        if gleba_count < 1 then
            main_market_items['purchase_zone_gleba'] =
            {
                stack = 1,
                value = 'coin',
                price = zone_purchase_price,
                tooltip = { 'mtn_v3_market.purchase_zone', { 'space-location-name.gleba' }, next_index, gleba_count },
                sprite = 'space-location/gleba',
                upgrade = true,
                static = true,
                enabled = true,
                zone_purchase = true,
                zone_name = 'gleba'
            }
        end

        local aquilo_count = get_zone_purchase_count('aquilo')
        if aquilo_count < 1 then
            main_market_items['purchase_zone_aquilo'] =
            {
                stack = 1,
                value = 'coin',
                price = zone_purchase_price,
                tooltip = { 'mtn_v3_market.purchase_zone', { 'space-location-name.aquilo' }, next_index, aquilo_count },
                sprite = 'space-location/aquilo',
                upgrade = true,
                static = true,
                enabled = true,
                zone_purchase = true,
                zone_name = 'aquilo'
            }
        end

        local vulcanus_count = get_zone_purchase_count('vulcanus')
        if vulcanus_count < 1 then
            main_market_items['purchase_zone_vulcanus'] =
            {
                stack = 1,
                value = 'coin',
                price = zone_purchase_price,
                tooltip = { 'mtn_v3_market.purchase_zone', { 'space-location-name.vulcanus' }, next_index, vulcanus_count },
                sprite = 'space-location/vulcanus',
                upgrade = true,
                static = true,
                enabled = true,
                zone_purchase = true,
                zone_name = 'vulcanus'
            }
        end

        local fulgora_count = get_zone_purchase_count('fulgora')
        if fulgora_count < 1 then
            main_market_items['purchase_zone_fulgora'] =
            {
                stack = 1,
                value = 'coin',
                price = zone_purchase_price,
                tooltip = { 'mtn_v3_market.purchase_zone', { 'space-location-name.fulgora' }, next_index, fulgora_count },
                sprite = 'space-location/fulgora',
                upgrade = true,
                static = true,
                enabled = true,
                zone_purchase = true,
                zone_name = 'fulgora'
            }
        end
    end

    for _, item in pairs(main_market_items) do
        if not item.upgrade and not item.player_upgrade then
            item.price = item.price * quality_price
        end
    end

    return main_market_items
end

---comment
---@param player any
---@return boolean
local function validate_player(player)
    if not player then
        return false
    end
    if not player.valid then
        return false
    end
    if not player.character then
        return false
    end
    if not player.connected then
        return false
    end
    if not game.get_player(player.name) then
        return false
    end
    return true
end

local function close_market_gui(player)
    local players = Public.get('players')

    local element = player.gui.screen
    local data = players[player.index].data
    if not data then
        return
    end

    local frame = element[main_frame_name]
    Public.close_gui_player(frame)
    if data then
        players[player.index].data = nil
    end
end

local function normalize_search(text)
    return (text:lower():gsub('-', ' '):gsub('%s+', ' '):match('^%s*(.-)%s*$'))
end

local function redraw_market_items(gui, player, search_text)
    if not validate_player(player) then
        return
    end
    local players = Public.get('players')
    if not players then
        return
    end

    if gui and gui.valid then
        gui.clear()
    end

    local player_item_count

    if not (gui and gui.valid) then
        return
    end

    local upgrades_label =
        gui.add(
            {
                type = 'label',
                caption = ({ 'locomotive.upgrades' })
            }
        )
    upgrades_label.style.font = 'heading-2'

    local upgrade_table = gui.add({ type = 'table', column_count = 6 })

    local currency_quality = get_currency_quality(player)
    local query = search_text and search_text.valid and normalize_search(search_text.text) or ''

    local prototype_data_disk_bonus = Public.get('prototype_data_disk_bonus')
    local player_items = get_items(player)
    for item, data in pairs(player_items) do
        if data.upgrade then
            if query ~= '' and not normalize_search(item):find(query, 1, true) then
                goto continue
            end
            local item_count = data.stack
            local item_cost = data.price

            if prototype_data_disk_bonus then
                item_cost = item_cost * prototype_data_disk_bonus
            end

            local frame = upgrade_table.add({ type = 'flow' })
            frame.style.vertical_align = 'bottom'

            player_item_count = get_item_count(player, data.value)

            local button =
                frame.add(
                    {
                        type = 'sprite-button',
                        ---@diagnostic disable-next-line: ambiguity-1
                        sprite = data.sprite or 'item/' .. item,
                        number = item_count,
                        name = item,
                        tooltip = data.tooltip,
                        style = 'slot_button',
                        enabled = data.enabled
                    }
                )
            local label =
                frame.add(
                    {
                        type = 'label',
                        caption = concat { '[item=', data.value, ',quality=normal]: ' } .. format_number(Math.floor(item_cost), true)
                    }
                )
            label.style.font = 'default-bold'

            if player_item_count < item_cost then
                button.enabled = false
            end
            ::continue::
        end
    end

    local items_label =
        gui.add(
            {
                type = 'label',
                caption = ({ 'locomotive.items' })
            }
        )
    items_label.style.font = 'heading-2'

    local slider_value = Math.ceil(players[player.index].data.slider.slider_value)
    local items_table = gui.add({ type = 'table', column_count = 6 })

    for item, data in pairs(player_items) do
        if not data.upgrade and not data.player_upgrade then
            if query ~= '' and not normalize_search(item):find(query, 1, true) then
                goto continue
            end
            local quantity = item == 'burner-generator' and 1 or slider_value
            local item_count = data.stack * quantity
            local item_cost = data.price

            if prototype_data_disk_bonus then
                item_cost = item_cost * prototype_data_disk_bonus
            end
            item_cost = Math.floor(item_cost * quantity)

            local frame = items_table.add({ type = 'flow' })
            frame.style.vertical_align = 'bottom'

            player_item_count = get_item_count(player, data.value)

            local button =
                frame.add(
                    {
                        type = 'sprite-button',
                        ---@diagnostic disable-next-line: ambiguity-1
                        sprite = data.sprite or 'item/' .. item,
                        number = item_count,
                        name = item,
                        tooltip = data.tooltip,
                        style = 'slot_button',
                        enabled = data.enabled
                    }
                )
            if Public.get('trusted_only_car_tanks') then
                local trustedPlayer = Session.get_trusted_player(player)
                if not trustedPlayer then
                    if item == 'tank' then
                        button.enabled = false
                        button.tooltip = ({ 'locomotive.not_trusted' })
                    end
                    if item == 'car' then
                        button.enabled = false
                        button.tooltip = ({ 'locomotive.not_trusted' })
                    end
                end
            end

            local label =
                frame.add(
                    {
                        type = 'label',
                        caption = concat { '[item=', data.value, ',quality=' .. currency_quality .. ']: ' } .. format_number(item_cost, true)
                    }
                )
            label.style.font = 'default-bold'

            if player_item_count < item_cost then
                button.enabled = false
            end
            ::continue::
        end
    end

    local player_upgrades_label =
        gui.add(
            {
                type = 'label',
                caption = ({ 'locomotive.player_upgrades' })
            }
        )
    player_upgrades_label.style.font = 'heading-2'

    local player_upgrades_table = gui.add({ type = 'table', column_count = 6 })

    for item, data in pairs(player_items) do
        if data.player_upgrade then
            if query ~= '' and not normalize_search(item):find(query, 1, true) then
                goto continue
            end
            local item_cost = data.price

            if prototype_data_disk_bonus then
                item_cost = item_cost * prototype_data_disk_bonus
            end

            local frame = player_upgrades_table.add({ type = 'flow' })
            frame.style.vertical_align = 'bottom'

            player_item_count = get_item_count(player, data.value)

            local button =
                frame.add(
                    {
                        type = 'sprite-button',
                        ---@diagnostic disable-next-line: ambiguity-1
                        sprite = data.sprite or 'item/' .. item,
                        number = 1,
                        name = item,
                        tooltip = data.tooltip,
                        style = 'slot_button',
                        enabled = data.enabled
                    }
                )

            local label =
                frame.add(
                    {
                        type = 'label',
                        caption = concat { '[item=', data.value, ',quality=normal]: ' } .. format_number(Math.floor(item_cost), true)
                    }
                )
            label.style.font = 'default-bold'

            if player_item_count < item_cost then
                button.enabled = false
            end
            ::continue::
        end
    end
end

local function redraw_coins_left(gui, player)
    if not validate_player(player) then
        return
    end

    gui.clear()
    local player_item_count = get_item_count(player, 'coin')

    local coinsleft =
        gui.add(
            {
                type = 'label',
                caption = ({ 'locomotive.coins_left', format_number(player_item_count, true) })
            }
        )

    add_space(coinsleft)
end

local function slider_changed(event)
    local player = game.players[event.player_index]
    local players = Public.get('players')
    local entry = players and players[event.player_index]
    local data = entry and entry.data
    local element = event.element
    if not (data and element and element.valid and element == data.slider and data.text_input and data.text_input.valid) then
        return
    end

    local is_spamming = SpamProtection.is_spamming(player, 2, 'Locomotive Slider Change')
    if is_spamming then
        return
    end
    data.text_input.text = tostring(Math.ceil(element.slider_value))
    redraw_market_items(data.item_frame, player, data.search_text)
end

local function text_changed(event)
    local element = event.element
    if not element then
        return
    end
    if not element.valid then
        return
    end

    local players = Public.get('players')
    local entry = players and players[event.player_index]
    local data = entry and entry.data
    if not data then
        return
    end

    local player = game.players[event.player_index]

    if element == data.search_text then
        redraw_market_items(data.item_frame, player, element)
        return
    end
    if element ~= data.text_input or not (data.slider and data.slider.valid) then
        return
    end

    local value = tonumber(element.text)

    if not value then
        return
    end

    if (value > 1e2) then
        data.text_input.text = '100'
        value = 1e2
    elseif (value <= 0) then
        data.text_input.text = '1'
        value = 1
    end

    data.slider.slider_value = value

    redraw_market_items(data.item_frame, player, data.search_text)
end

local function gui_opened(event)
    local market = Public.get('market')

    if not event.gui_type == defines.gui_type.entity then
        return
    end

    local entity = event.entity
    if not entity then
        return
    end

    if entity ~= market then
        return
    end

    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end

    if player.controller_type == defines.controllers.remote then
        return
    end

    if player.controller_type == defines.controllers.spectator then
        return
    end

    if not validate_player(player) then
        return
    end

    local player_item_count = get_item_count(player, 'coin')

    local players = Public.get('players')
    if not players then
        return
    end

    if not players[player.index].data then
        players[player.index].data = {}
    end

    local data = players[player.index].data

    if data.frame then
        data.frame = nil
    end

    local frame, inside_table = Gui.add_main_frame_with_toolbar(player, 'screen', main_frame_name, nil, close_market_gui_name, 'Market')
    if not inside_table then
        return
    end
    frame.auto_center = true

    player.opened = frame

    local search_table = inside_table.add({ type = 'table', column_count = 2 })
    local search_name = search_table.add({ type = 'label', caption = ({ 'locomotive.search_text' }) })
    search_name.style.font = 'heading-2'
    local search_text = search_table.add({ type = 'textfield' })
    search_text.style.width = 140

    add_space(inside_table)

    local pane =
        inside_table.add
        {
            type = 'scroll-pane',
            direction = 'vertical',
            vertical_scroll_policy = 'always',
            horizontal_scroll_policy = 'never'
        }
    pane.style.maximal_height = 200
    pane.style.horizontally_stretchable = true
    pane.style.minimal_height = 200
    pane.style.right_padding = 0

    local flow = inside_table.add({ type = 'flow' })

    add_space(flow)

    local bottom_grid = inside_table.add({ type = 'table', column_count = 4 })
    bottom_grid.style.vertically_stretchable = false

    local bg = bottom_grid.add({ type = 'label', caption = ({ 'locomotive.quantity_text' }) })
    bg.style.font = 'default-bold'

    local text_input =
        bottom_grid.add(
            {
                type = 'text-box',
                text = 1
            }
        )
    text_input.style.maximal_height = 28

    local slider =
        inside_table.add(
            {
                type = 'slider',
                minimum_value = 1,
                maximum_value = 1e2,
                value = 1
            }
        )
    slider.style.width = 115
    text_input.style.width = 60

    local coinsleft = inside_table.add({ type = 'flow' })

    coinsleft.add(
        {
            type = 'label',
            caption = ({ 'locomotive.coins_left', format_number(player_item_count, true) })
        }
    )

    local is_coin_quality_enabled = Public.get('is_coin_quality_enabled')

    if script.active_mods.quality and is_coin_quality_enabled then
        if game.forces.player.technologies['quality-module'].researched then
            local quality_list = Public.get('quality_list')
            local bg_right = bottom_grid.add({ type = 'label', caption = ({ 'locomotive.quality_text' }) })
            bg_right.style.font = 'default-bold'

            local player_data = get_player_data(player)

            local qual = {}
            for _, quality in pairs(quality_list) do
                qual[#qual + 1] = quality:gsub("^%l", string.upper)
            end

            local text_input_right =
                bottom_grid.add(
                    {
                        name = 'quality_text',
                        type = 'drop-down',
                        items = qual,
                        selected_index = player_data and player_data.quality or 1,
                    }
                )
            text_input_right.style.maximal_height = 28
        end
    end

    players[player.index].data.search_text = search_text
    players[player.index].data.text_input = text_input
    players[player.index].data.slider = slider
    players[player.index].data.frame = inside_table
    players[player.index].data.item_frame = pane
    players[player.index].data.coins_left = coinsleft

    redraw_market_items(pane, player, search_text)
end

local function gui_click(event)
    local players = Public.get('players')
    if not players then
        return
    end

    local element = event.element
    local player = game.players[event.player_index]
    if not validate_player(player) then
        return
    end

    if not players[player.index] then
        return
    end

    local data = players[player.index].data
    if not data then
        return
    end

    if not (element and element.valid) then
        return
    end
    local name = element.name

    local frame = player.gui.screen[main_frame_name]
    if not (frame and frame.valid and player.opened == frame) then
        return
    end

    local is_spamming = SpamProtection.is_spamming(player, nil, 'Locomotive Gui Clicked')
    if is_spamming then
        return
    end

    local item = get_items(player)[name]
    if not item then
        return
    end

    local price = item.price
    local prototype_data_disk_bonus = Public.get('prototype_data_disk_bonus')
    if prototype_data_disk_bonus then
        price = price * prototype_data_disk_bonus
    end

    local player_item_count = get_item_count(player, item.value)
    local this = Public.get()

    if (item.upgrade or item.player_upgrade) and (item.enabled == false or player_item_count < price) then
        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)
        return
    end

    if name == 'upgrade_pickaxe' then
        remove_item_count(player, item.value, price)

        Event.raise(Public.events.on_market_item_purchased, { player_index = player.index, cost = price })

        this.upgrades.pickaxe_tier = this.upgrades.pickaxe_tier + item.stack

        local pickaxe_upgrades = Public.pickaxe_upgrades
        local offer = pickaxe_upgrades[this.upgrades.pickaxe_tier]

        local message = (
            {
                'locomotive.pickaxe_bought_info',
                shopkeeper,
                player.name,
                Public.localised_pickaxe_name(offer),
                format_number(price, true)
            })
        Alert.alert_all_players(5, message, nil, nil, nil, 'global')
        Server.to_discord_bold(
            table.concat
            {
                player.name .. ' has upgraded the teams pickaxe to tier ' .. this.upgrades.pickaxe_tier .. ' for ' .. format_number(price, true) .. ' coins.'
            }
        )

        local force = game.forces.player

        force.manual_mining_speed_modifier = force.manual_mining_speed_modifier + this.pickaxe_speed_per_purchase
        this.upgrades.train_upgrade_contribution = this.upgrades.train_upgrade_contribution + price

        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)

        return
    end
    if name == 'locomotive_max_health' then
        if this.game_lost or this.locomotive_health <= 0 then
            return
        end
        remove_item_count(player, item.value, price)

        local health_per_upgrade = 20000
        this.locomotive_max_health = this.locomotive_max_health + health_per_upgrade
        Public.sync_train_health(this.locomotive_health + health_per_upgrade)

        this.upgrades.train_upgrade_contribution = this.upgrades.train_upgrade_contribution + price
        this.upgrades.health_upgrades = this.upgrades.health_upgrades + item.stack

        local message = ({ 'locomotive.health_bought_info', shopkeeper, player.name, format_number(price, true) })

        Event.raise(Public.events.on_market_item_purchased, { player_index = player.index, cost = price })

        Alert.alert_all_players(5, message, nil, nil, nil, 'global')
        Server.to_discord_bold(
            table.concat
            {
                player.name .. ' has upgraded the train health for ' .. format_number(price, true) .. ' coins.'
            }
        )

        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)

        return
    end
    if name == 'locomotive_aura_radius' then
        if this.upgrades.locomotive_aura_radius == this.market_limits.aura_limit then
            redraw_market_items(data.item_frame, player, data.search_text)
            player.print(({ 'locomotive.limit_reached' }), { r = 0.98, g = 0.66, b = 0.22 })
            return
        end
        remove_item_count(player, item.value, price)


        Event.raise(Public.events.on_market_item_purchased, { player_index = player.index, cost = price })

        local message = ({ 'locomotive.aura_bought_info', shopkeeper, player.name, format_number(price, true) })

        Alert.alert_all_players(5, message, nil, nil, nil, 'global')
        Server.to_discord_bold(
            table.concat
            {
                player.name .. ' has upgraded the train aura radius for ' .. format_number(price, true) .. ' coins.'
            }
        )
        this.upgrades.locomotive_aura_radius = this.upgrades.locomotive_aura_radius + 5
        this.upgrades.aura_upgrades = this.upgrades.aura_upgrades + item.stack
        this.upgrades.train_upgrade_contribution = this.upgrades.train_upgrade_contribution + price

        Public.render_aura()

        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)

        return
    end

    if name == 'xp_points_boost' then
        remove_item_count(player, item.value, price)
        local message = ({ 'locomotive.xp_bought_info', shopkeeper, player.name, format_number(price, true) })

        Event.raise(Public.events.on_market_item_purchased, { player_index = player.index, cost = price })

        Alert.alert_all_players(5, message, nil, nil, nil, 'minor', 'xp')
        Server.to_discord_bold(
            table.concat
            {
                player.name .. ' has upgraded the train aura XP modifier for ' .. format_number(price) .. ' coins.'
            }
        )
        this.upgrades.xp_points = this.upgrades.xp_points + 0.5
        this.upgrades.xp_points_upgrade = this.upgrades.xp_points_upgrade + item.stack
        this.upgrades.train_upgrade_contribution = this.upgrades.train_upgrade_contribution + price

        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)

        return
    end

    if name == 'aura_regeneration' or name == 'aura_speed' or name == 'train_shield' then
        remove_item_count(player, item.value, price)

        Event.raise(Public.events.on_market_item_purchased, { player_index = player.index, cost = price })

        local upgrade_name
        if name == 'aura_regeneration' then
            upgrade_name = 'train aura regeneration'
            this.upgrades.aura_regeneration = this.upgrades.aura_regeneration + item.stack
        elseif name == 'aura_speed' then
            upgrade_name = 'train aura movement speed'
            this.upgrades.aura_speed = this.upgrades.aura_speed + item.stack
        else
            upgrade_name = 'an emergency train shield'
            this.upgrades.train_shield.charged = true
            this.upgrades.train_shield.bought = this.upgrades.train_shield.bought + 1
            Public.update_train_caption()
        end
        this.upgrades.train_upgrade_contribution = this.upgrades.train_upgrade_contribution + price

        local message = ({ 'locomotive.' .. name .. '_bought_info', shopkeeper, player.name, format_number(price, true) })
        Alert.alert_all_players(5, message, nil, nil, nil, 'global')
        Server.to_discord_bold(
            table.concat
            {
                player.name .. ' has bought ' .. upgrade_name .. ' for ' .. format_number(price, true) .. ' coins.'
            }
        )

        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)

        return
    end

    if name == 'explosive_bullets' then
        remove_item_count(player, item.value, price)
        local message = (
            {
                'locomotive.explosive_bullet_bought_info',
                shopkeeper,
                player.name,
                format_number(price, true)
            })

        Event.raise(Public.events.on_market_item_purchased, { player_index = player.index, cost = price })

        Alert.alert_all_players(5, message, nil, nil, nil, 'global')
        Server.to_discord_bold(
            table.concat
            {
                player.name .. ' has bought the explosive bullet modifier for ' .. format_number(price) .. ' coins.'
            }
        )
        RPG.enable_explosive_bullets(true)
        this.upgrades.explosive_bullets_purchased = true

        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)

        return
    end

    if name == 'upgraded_tile_when_mining_cost' then
        remove_item_count(player, item.value, price)
        local message = (
            {
                'locomotive.tile_upgrade_bought_info',
                shopkeeper,
                player.name,
                format_number(price, true)
            })

        Event.raise(Public.events.on_market_item_purchased, { player_index = player.index, cost = price })

        Alert.alert_all_players(5, message, nil, nil, nil, 'global')
        Server.to_discord_bold(
            table.concat
            {
                player.name .. ' the global tile replacement from stone-path to concrete-tile for ' .. format_number(price) .. ' coins.'
            }
        )
        this.upgrades.has_upgraded_tile_when_mining = true

        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)

        return
    end

    if name == 'flamethrower_turrets' then
        remove_item_count(player, item.value, price)
        Event.raise(Public.events.on_market_item_purchased, { player_index = player.index, cost = price })

        if item.stack >= 1 then
            local message = (
                {
                    'locomotive.one_flamethrower_bought_info',
                    shopkeeper,
                    player.name,
                    format_number(price, true)
                })
            Alert.alert_all_players(5, message, nil, nil, nil, 'global')
            Server.to_discord_bold(
                table.concat
                {
                    player.name .. ' has bought a flamethrower-turret slot for ' .. format_number(price, true) .. ' coins.'
                }
            )
        else
            local message = (
                {
                    'locomotive.multiple_flamethrower_bought_info',
                    shopkeeper,
                    player.name,
                    item.stack,
                    format_number(price, true)
                })
            Alert.alert_all_players(5, message, nil, nil, nil, 'global')
            Server.to_discord_bold(
                table.concat
                {
                    player.name .. ' has bought ' .. item.stack .. ' flamethrower-turret slots for ' .. format_number(price, true) .. ' coins.'
                }
            )
        end
        this.upgrades.flame_turret.limit = this.upgrades.flame_turret.limit + item.stack
        this.upgrades.flame_turret.bought = this.upgrades.flame_turret.bought + item.stack

        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)

        return
    end
    if name == 'land_mine' then
        remove_item_count(player, item.value, price)


        Event.raise(Public.events.on_market_item_purchased, { player_index = player.index, cost = price })

        if item.stack >= 1 and this.upgrades.landmine.bought % 10 == 0 then
            local message = (
                {
                    'locomotive.landmine_bought_info',
                    shopkeeper,
                    player.name,
                    format_number(price, true)
                })

            Alert.alert_all_players(3, message, nil, nil, nil, 'global')

            if price >= 1000 then
                Server.to_discord_bold(
                    table.concat
                    {
                        player.name .. ' has bought ' .. item.stack .. ' landmine slots for ' .. format_number(price, true) .. ' coins.'
                    }
                )
            end
        end

        this.upgrades.landmine.limit = this.upgrades.landmine.limit + item.stack
        this.upgrades.landmine.bought = this.upgrades.landmine.bought + item.stack

        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)
        return
    end

    if name == 'rpg_reset_skills' then
        local rpg_t = RPG.get_value_from_player(player.index)
        if not rpg_t then
            return
        end
        if not rpg_t.reset then
            player.print(({ 'locomotive.rpg_reset_skill_not_used' }), { color = { r = 0.98, g = 0.66, b = 0.22 } })
            return
        end

        local market_rpg_purchased = Public.get('market_rpg_purchased')
        local market_limits = Public.get('market_limits')
        if market_rpg_purchased[player.index] >= market_limits.rpg_reset_skills_limit then
            player.print(({ 'locomotive.rpg_reset_skills_limit_reached' }), { color = { r = 0.98, g = 0.66, b = 0.22 } })
            return
        end
        market_rpg_purchased[player.index] = market_rpg_purchased[player.index] + 1

        remove_item_count(player, item.value, price)
        local message = ({ 'locomotive.rpg_reset_skills_bought_info', shopkeeper, player.name, format_number(price, true) })
        Alert.alert_all_players(5, message, nil, nil, nil, 'global')
        Server.to_discord_bold(
            table.concat
            {
                player.name .. ' has bought the RPG reset skills for ' .. format_number(price, true) .. ' coins.'
            }
        )


        rpg_t.reset = false

        this.upgrades.rpg_reset_skills_purchased = this.upgrades.rpg_reset_skills_purchased + 1
        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)
        return
    end

    if item.zone_purchase then
        local purchased_zones = Public.get('purchased_zones')
        if not purchased_zones then
            Public.set('purchased_zones', {})
            purchased_zones = Public.get('purchased_zones')
        end

        local function get_next_available_index()
            local max_zone_reached = 0
            for _, p in pairs(game.connected_players) do
                local rpg_data = RPG.get_value_from_player(p.index, 'max_zone')
                if rpg_data and rpg_data > max_zone_reached then
                    max_zone_reached = rpg_data
                end
            end
            local adjusted_zones = Public.get('adjusted_zones')
            local max_index = adjusted_zones.size or 132
            local start_index = max_zone_reached + 1
            if start_index < 3 then
                start_index = 3
            end
            for i = start_index, max_index do
                if not purchased_zones[i] then
                    if not adjusted_zones.zone_by_index or not adjusted_zones.zone_by_index[i] then
                        return i
                    end
                end
            end
            return nil
        end

        local function get_zone_purchase_count(zone_name)
            local count = 0
            for _, zone_data in pairs(purchased_zones) do
                local zone = zone_data
                if type(zone_data) == 'table' then
                    zone = zone_data.zone
                end
                if zone == zone_name then
                    count = count + 1
                end
            end
            return count
        end

        local zone_count = get_zone_purchase_count(item.zone_name)
        if zone_count >= 1 then
            player.print({ 'mtn_v3_market.this_zone_type_has_already_been_purchased_1' }, { color = { r = 0.98, g = 0.66, b = 0.22 } })
            return
        end

        local next_index = get_next_available_index()
        if not next_index then
            player.print({ 'mtn_v3_market.all_zone_slots_are_already_purchased' }, { color = { r = 0.98, g = 0.66, b = 0.22 } })
            return
        end

        local adjusted_zones = Public.get('adjusted_zones')
        if adjusted_zones and adjusted_zones.zone_by_index and adjusted_zones.zone_by_index[next_index] then
            player.print({ 'mtn_v3_market.this_zone_has_already_been_generated' }, { color = { r = 0.98, g = 0.66, b = 0.22 } })
            return
        end

        local zone_player_item_count = get_item_count(player, item.value)
        if zone_player_item_count < price then
            player.print({ 'mtn_v3_market.not_enough_coins' }, { color = { r = 0.98, g = 0.66, b = 0.22 } })
            return
        end

        remove_item_count(player, item.value, price)
        purchased_zones[next_index] = { zone = item.zone_name, player = player.name }

        local message = ({ 'locomotive.zone_purchased', shopkeeper, player.name, { 'space-location-name.' .. item.zone_name }, next_index, format_number(price, true) })
        Alert.alert_all_players(5, message, nil, nil, nil, 'global')
        Server.to_discord_bold(
            table.concat
            {
                player.name .. ' has purchased ' .. item.zone_name .. ' zone for index ' .. next_index .. ' for ' .. format_number(price, true) .. ' coins.'
            }
        )

        Event.raise(Public.events.on_market_item_purchased, { player_index = player.index, cost = price })
        redraw_market_items(data.item_frame, player, data.search_text)
        redraw_coins_left(data.coins_left, player)
        return
    end

    local burner_generator = name == 'burner-generator' and this.upgrades.burner_generator
    if burner_generator and burner_generator.bought >= burner_generator.limit then
        redraw_market_items(data.item_frame, player, data.search_text)
        player.print(({ 'locomotive.limit_reached' }), { r = 0.98, g = 0.66, b = 0.22 })
        return
    end

    local quantity = burner_generator and 1 or Math.ceil(data.slider.slider_value)
    local item_count = item.stack * quantity
    local cost = Math.floor(price * quantity)
    if player_item_count < cost then
        return
    end

    local quality = burner_generator and 'normal' or get_player_quality(player)
    local inserted_count = player.insert({ name = name, count = item_count, quality = quality })
    if inserted_count == 0 then
        player.play_sound({ path = 'utility/cannot_build', volume_modifier = 0.65 })
        if Math.random(1, 10) > 1 then
            player.print(({ 'locomotive.notify_full_inventory_1' }), { r = 0.98, g = 0.66, b = 0.22 })
        end
        player.print(({ 'locomotive.notify_full_inventory_2' }), { r = 0.98, g = 0.66, b = 0.22 })
        return
    end

    player.play_sound({ path = 'entity-close/stone-furnace', volume_modifier = 0.65 })
    if inserted_count < item_count then
        player.play_sound({ path = 'utility/cannot_build', volume_modifier = 0.65 })
        player.print(({ 'locomotive.full_inventory', inserted_count, prototypes.item[item.value].localised_name }), { r = 0.98, g = 0.66, b = 0.22 })
        player.print(({ 'locomotive.change_returned' }), { r = 0.98, g = 0.66, b = 0.22 })
        cost = Math.min(cost, Math.ceil(price * (inserted_count / item.stack)))
    end
    if cost > 0 then
        remove_item_count(player, item.value, cost)
    end
    if name == 'linked-chest' then
        local converted_chests = LinkedChests.get('converted_chests')
        LinkedChests.set('converted_chests', converted_chests + inserted_count)
    elseif burner_generator then
        burner_generator.bought = burner_generator.bought + inserted_count
        this.upgrades.train_upgrade_contribution = this.upgrades.train_upgrade_contribution + cost
    end

    Event.raise(Public.events.on_market_item_purchased, { player_index = player.index, cost = cost })
    redraw_market_items(data.item_frame, player, data.search_text)
    redraw_coins_left(data.coins_left, player)
end

local function gui_closed(event)
    local player = game.players[event.player_index]
    local players = Public.get('players')
    if not players then
        return
    end

    if not Public.is_task_done() then
        return
    end

    local type = event.gui_type

    if type == defines.gui_type.custom then
        local data = players[player.index].data
        if not data then
            return
        end
        close_market_gui(player)
    end
end

local function on_gui_selection_state_changed(event)
    if not event.element or not event.element.valid then
        return
    end

    local name = event.element.name
    local player = game.get_player(event.player_index)
    local selected_index = event.element.selected_index
    if name == 'quality_text' then
        local player_data = get_player_data(player)
        player_data.quality = selected_index
    end

    local players = Public.get('players')
    if not players then
        return
    end
    local data = players[player.index].data
    if not data then
        return
    end
    redraw_market_items(data.item_frame, player, data.search_text)
end

local function on_player_changed_position(event)
    local players = Public.get('players')
    if not players then
        return
    end
    local player = game.players[event.player_index]
    if not players[player.index] then
        return
    end
    local data = players[player.index].data

    local position = player.physical_position

    if not Orient.is_interior(position) then
        return
    end

    local market = Public.get('market')

    if not (market and market.valid) then
        return
    end

    if data and data.frame and data.frame.valid then
        local pos = market.position
        local area =
        {
            left_top = { x = pos.x - 10, y = pos.y - 10 },
            right_bottom = { x = pos.x + 10, y = pos.y + 10 }
        }
        if Math2D.bounding_box.contains_point(area, player.physical_position) then
            return
        end
        if not data then
            return
        end
        close_market_gui(player)
    end
end

local function create_market(data, rebuild)
    local surface = data.surface
    local this = Public.get()

    if not this.locomotive then
        return
    end

    if not this.locomotive.valid then
        return
    end



    local locomotive = this.icw_locomotive
    if not locomotive then
        return
    end

    local loco_surface = this.icw_locomotive.surface

    if not loco_surface.valid then
        return
    end

    local center_position =
    {
        x = locomotive.area.left_top.x + (locomotive.area.right_bottom.x - locomotive.area.left_top.x) * 0.5,
        y = locomotive.area.left_top.y + (locomotive.area.right_bottom.y - locomotive.area.left_top.y) * 0.5
    }

    if rebuild then
        local radius = 512
        local area = { { x = center_position.x - radius, y = center_position.y - radius }, { x = center_position.x + radius, y = center_position.y + radius } }
        for _, entity in pairs(surface.find_entities_filtered { area = area, name = 'market' }) do
            entity.destroy()
        end
        for _, entity in pairs(surface.find_entities_filtered { area = area, type = 'item-entity', name = 'item-on-ground' }) do
            entity.destroy()
        end
        for _, entity in pairs(surface.find_entities_filtered { area = area, type = 'unit' }) do
            entity.destroy()
        end
        this.market = nil
    end

    if not this.icw_area then
        this.icw_area = center_position
    end

    this.market = surface.create_entity { name = 'market', position = center_position, force = 'player' }

    local sprite = 'item/coin'
    if Public.is_modded_pt2 then
        sprite = 'item/tungsten-carbide'
    end

    for y = -1, 0, 0.05 do
        local scale = Math.random(50, 100) * 0.01
        rendering.draw_sprite(
            {
                sprite = sprite,
                orientation = Math.random(0, 100) * 0.01,
                x_scale = scale,
                y_scale = scale,
                tint = { Math.random(60, 255), Math.random(60, 255), Math.random(60, 255) },
                render_layer = 'selection-box',
                target = { entity = this.market, offset = { -0.7 + Math.random(0, 140) * 0.01, y } },
                surface = surface
            }
        )
    end



    Public.wintery(this.market, 5.5)

    rendering.draw_text
    {
        text = { 'locomotive.market_name' },
        surface = surface,
        target = { entity = this.market, offset = { 0, -2 } },
        scale = 1.5,
        color = { r = 0.98, g = 0.66, b = 0.22 },
        alignment = 'center'
    }

    this.market.destructible = false

    Public.spawn_biter()

    local loco_market_tiles = {}
    for dx = -7, 7, 1 do
        for dy = -7, 7, 1 do
            if Math.max(Math.abs(dx), Math.abs(dy)) >= 6 then
                loco_market_tiles[#loco_market_tiles + 1] = { name = 'stone-path', position = { x = center_position.x + dx, y = center_position.y + dy } }
            end
        end
    end
    loco_surface.set_tiles(loco_market_tiles, true)

    for x = center_position.x - 5, center_position.x + 5, 1 do
        for y = center_position.y - 5, center_position.y + 5, 1 do
            if Math.random(1, 2) == 1 then
                loco_surface.spill_item_stack { position = { x = x + Math.random(0, 9) * 0.1, y = y + Math.random(0, 9) * 0.1 }, stack = { name = 'raw-fish', count = 1 } }
            end
            loco_surface.set_tiles({ { name = 'blue-refined-concrete', position = { x = x, y = y } } }, true)
        end
    end
    for x = center_position.x - 3, center_position.x + 3, 1 do
        for y = center_position.y - 3, center_position.y + 3, 1 do
            if Math.random(1, 2) == 1 then
                loco_surface.spill_item_stack { position = { x = x + Math.random(0, 9) * 0.1, y = y + Math.random(0, 9) * 0.1 }, stack = { name = 'raw-fish', count = 1 } }
            end
            loco_surface.set_tiles({ { name = 'cyan-refined-concrete', position = { x, y } } }, true)
        end
    end
end

local function place_market()
    local locomotive = Public.get('locomotive')
    if not locomotive then
        return
    end

    if not locomotive.valid then
        return
    end

    local icw_table = ICW.get_table()
    local unit_surface = locomotive.unit_number
    if not icw_table.wagons[unit_surface] then
        return
    end
    local surface = game.surfaces[icw_table.wagons[unit_surface].surface.index]
    local market = Public.get('market')

    local data =
    {
        surface = surface
    }
    if not market then
        create_market(data)
    elseif not market.valid then
        create_market(data, true)
    end
end

local function place_chest()
    local locomotive = Public.get('locomotive')
    if not locomotive then
        return
    end

    if not locomotive.valid then
        return
    end

    local icw_table = ICW.get_table()
    local unit_surface = locomotive.unit_number
    if not icw_table.wagons[unit_surface] then
        return
    end

    local surface = game.surfaces[icw_table.wagons[unit_surface].surface.index]
    local mystical_chest = Public.get('mystical_chest')

    if not mystical_chest or not mystical_chest.valid or mystical_chest.surface.index ~= surface.index then
        add_mystical_chest(surface)
    end
end

function Public.close_gui_player(frame)
    if not frame then
        return
    end

    if frame then
        frame.destroy()
    end
end

function Public.refresh_gui()
    local players = game.connected_players
    for i = 1, #players do
        local player = players[i]

        local gui = player.gui
        local screen = gui.screen

        local player_data = Public.get('players')
        if not players then
            return
        end
        local data = player_data[player.index].data

        if screen and data and data.frame then
            redraw_market_items(data.item_frame, player, data.search_text)
        end
    end
end

local function tick()
    local ticker = game.tick

    if ticker % 30 == 0 then
        place_market()
        place_chest()
    end
end

Gui.on_click(
    close_market_gui_name,
    function (event)
        local player = event.player
        if not player or not player.valid or not player.character then
            return
        end
        close_market_gui(player)
    end
)

Event.on_nth_tick(5, tick)
Event.add(defines.events.on_gui_click, gui_click)
Event.add(defines.events.on_gui_value_changed, slider_changed)
Event.add(defines.events.on_gui_text_changed, text_changed)
Event.add(defines.events.on_player_changed_position, on_player_changed_position)
Event.add(defines.events.on_gui_selection_state_changed, on_gui_selection_state_changed)
Event.add(defines.events.on_gui_opened, gui_opened)
Event.add(defines.events.on_gui_closed, gui_closed)

Public.get_player_data = get_player_data

Public.create_market = create_market

return Public
