local Global = require 'utils.global'
local Event = require 'utils.event'

local this = {}
Global.register(
    this,
    function (tbl)
        this = tbl
    end
)

local Public =
{
    events =
    {
        on_player_used_door = Event.generate_event_name('on_player_used_door'),
    }
}

function Public.reset()
    if this.surfaces then
        for _, surface in pairs(this.surfaces) do
            if surface and surface.valid then
                game.delete_surface(surface)
            end
        end
    end
    for k, _ in pairs(this) do
        this[k] = nil
    end
    this.doors = {}
    this.wagons = {}
    this.speed = 0.1
    this.offsets = 560
    this.room_clearings = {}
    this.offset_increment = 560
    this.default_surface = false
    this.final_battle = false
    this.hazardous_debris = true
    this.current_wagon_index = nil
    this.trains = {}
    this.carriages = {}
    this.carriages_id = 1
    this.players = {}
    this.surfaces = {}
    this.multiple_chests = true
    this.wagon_types =
    {
        ['cargo-wagon'] = true,
        ['artillery-wagon'] = true,
        ['fluid-wagon'] = true,
        ['locomotive'] = true
    }

    this.wagon_areas =
    {
        ['cargo-wagon'] = { left_top = { x = -60, y = 0 }, right_bottom = { x = 60, y = 100 } },
        ['artillery-wagon'] = { left_top = { x = -60, y = 0 }, right_bottom = { x = 60, y = 100 } },
        ['fluid-wagon'] = { left_top = { x = -60, y = 0 }, right_bottom = { x = 60, y = 100 } },
        ['locomotive'] = { left_top = { x = -60, y = 0 }, right_bottom = { x = 60, y = 100 } }
    }

    this.move_robots_with_player_enabled = false
end

function Public.get(key)
    if key then
        return this[key]
    else
        return this
    end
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

function Public.set_wagon_area(tbl)
    if not tbl then
        return
    end

    this.wagon_areas = tbl
end

return Public
