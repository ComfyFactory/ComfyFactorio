local Public = require 'maps.mountain_fortress_v3.table'

local is_modded = Public.is_modded
local is_modded_pt2 = Public.is_modded_pt2

local zone_settings = Public.zone_settings
local worm_level_modifier = 0.19
local base_tile = 'grass-1'

local vanilla_start_ground_tiles =
{
    'grass-1',
    'grass-1',
    'grass-2',
    'sand-2',
    'grass-1',
    'grass-4',
    'sand-2',
    'grass-3',
    'grass-4',
    'grass-2',
    'sand-3',
    'grass-4'
}

local start_vulcanus_tiles =
{
    'volcanic-jagged-ground',
    'volcanic-folds-warm',
    'volcanic-soil-light',
    'volcanic-smooth-stone-warm',
    'volcanic-folds-warm',
    'volcanic-jagged-ground',
    'volcanic-soil-dark',
    'volcanic-smooth-stone-warm',
    'volcanic-soil-dark',
    'volcanic-folds-warm',
    'volcanic-soil-light',
    'volcanic-smooth-stone-warm',
}

local start_fulgora_tiles =
{
    'fulgoran-machinery',
    'fulgoran-conduit',
    'fulgoran-machinery',
    'fulgoran-paving',
    'fulgoran-walls',
    'fulgoran-machinery',
    'fulgoran-conduit',
    'fulgoran-walls',
    'fulgoran-conduit',
    'fulgoran-walls',
    'fulgoran-paving',
    'fulgoran-walls',
}

local start_aquilo_tiles =
{
    'snow-flat',
    'snow-lumpy',
    'snow-crests',
    'snow-flat',
    'snow-crests',
    'snow-patchy',
    'snow-lumpy',
    'snow-crests',
    'snow-flat',
    'snow-patchy',
    'snow-lumpy',
    'snow-patchy',
}

if not ServerCommands.has_space_age() then
    start_vulcanus_tiles = vanilla_start_ground_tiles
    start_aquilo_tiles = vanilla_start_ground_tiles
    start_fulgora_tiles = vanilla_start_ground_tiles
end

local out_of_map_tile = 'out-of-map'
if is_modded then
    out_of_map_tile = 'void-tile'
end

local custom_stone_wall = 'stone-wall'
if is_modded then
    custom_stone_wall = 'steel-wall'
end

local nuclear_tiles =
{
    'nuclear-ground',
    'nuclear-ground',
    'black-refined-concrete',
    'tutorial-grid',
    'nuclear-ground',
    'red-refined-concrete',
    'tutorial-grid',
    'red-refined-concrete',
    'black-refined-concrete',
    'red-refined-concrete'
}

if is_modded_pt2 then
    nuclear_tiles =
    {
        'volcanic-cracks-warm',
        'volcanic-folds',
        'volcanic-cracks-warm',
        'volcanic-jagged-ground',
        'volcanic-folds',
        'volcanic-jagged-ground',
        'dust-patchy',
        'fulgoran-machinery',
        'dust-patchy',
        'fulgoran-machinery',
    }
end

local wagon_raffle =
{
    'cargo-wagon',
    'locomotive',
    'cargo-wagon',
    'fluid-wagon',
    'cargo-wagon',
    'locomotive',
    'cargo-wagon',
    'locomotive',
    'fluid-wagon',
    'locomotive',
    'fluid-wagon',
    'locomotive',
    'fluid-wagon',
    'cargo-wagon',
    'fluid-wagon'
}

local nauvis_rock_raffle =
{
    'big-sand-rock',
    'big-sand-rock',
    'big-rock',
    'big-rock',
    'big-rock',
    'big-rock',
    'big-rock',
    'big-rock',
    'big-rock',
    'big-rock',
    'huge-rock'
}
local size_of_nauvis_rock_raffle = #nauvis_rock_raffle

local rock_raffle = nauvis_rock_raffle

if is_modded then
    rock_raffle =
    {
        'huge-rock-crisp',
        'big-rock-crisp',
        'big-sand-rock-crisp',
        'huge-rock-crisp-1',
        'big-rock-crisp-1',
        'big-sand-rock-crisp-1',
        'huge-rock-crisp-2',
        'big-rock-crisp-2',
        'big-sand-rock-crisp-2',

    }
end

if is_modded_pt2 then
    rock_raffle =
    {
        'huge-rock-crisp-stra-1',
        'big-rock-crisp-stra-1',
        'huge-rock-crisp-stra-2',
        'big-rock-crisp-stra-2',
        'huge-rock-crisp-stra-3',
        'big-rock-crisp-stra-3',
        'huge-rock-crisp-volc-1',
        'copper-stromatolite',
        'big-rock-crisp-volc-1',
        'iron-stromatolite',
        'big-volcanic-rock',
        'iron-stromatolite',
        'big-volcanic-rock',
        'copper-stromatolite',
    }
end
local size_of_rock_raffle = #rock_raffle

local snowy_rock_raffle =
{
    'huge-rock-snowy',
    'big-rock-snowy',
    'big-sand-rock-snowy',
}

if is_modded_pt2 then
    table.insert(snowy_rock_raffle, 'lithium-iceberg-big')
    table.insert(snowy_rock_raffle, 'lithium-iceberg-huge')
end

local size_of_snowy_rock_raffle = #snowy_rock_raffle

local aquilo_rock_raffle =
{
    'lithium-iceberg-big',
    'lithium-iceberg-huge',
    'lithium-iceberg-big',
    'lithium-iceberg-huge',
}
-- table.add_all(aquilo_rock_raffle, rock_raffle)
local size_of_aquilo_rock_raffle = #aquilo_rock_raffle

local gleba_rock_raffle =
{
    'copper-stromatolite',
    'iron-stromatolite',
    'copper-stromatolite',
    'iron-stromatolite'
}
table.add_all(gleba_rock_raffle, rock_raffle)
local size_of_gleba_rock_raffle = #gleba_rock_raffle

local vulcanus_rock_raffle =
{
    'big-volcanic-rock',
    'huge-volcanic-rock',
    'big-volcanic-rock',
    'huge-volcanic-rock',
}
table.add_all(vulcanus_rock_raffle, rock_raffle)
local size_of_vulcanus_rock_raffle = #vulcanus_rock_raffle

local fulgora_rock_raffle =
{
    'fulgoran-ruin-small',
    'fulgoran-ruin-small',
    'fulgoran-ruin-small',
    'fulgoran-ruin-small',
    'fulgoran-ruin-small',
}

table.add_all(fulgora_rock_raffle, rock_raffle)
local size_of_fulgora_rock_raffle = #fulgora_rock_raffle

local tree_raffle =
{
    'dry-tree',
    'tree-01',
    'tree-02-red',
    'tree-04',
    'tree-08-brown'
}

local size_of_tree_raffle = #tree_raffle

local gleba_tree_raffle =
{
    'stingfrond',
    'teflilly',
    'boompuff',
    'sunnycomb',
    'lickmaw',
    'teflilly',
    'hairyclubnub',
    'funneltrunk',
    'slipstack',
    'cuttlepop',
    'water-cane'
}

local size_of_gleba_tree_raffle = #gleba_tree_raffle

local gleba_harvest_tiles =
{
    'natural-jellynut-soil',
    'artificial-jellynut-soil',
    'natural-yumako-soil',
    'artificial-yumako-soil',
    'wetland-yumako',
    'wetland-jellynut',
}

local size_of_gleba_harvest_tiles = #gleba_harvest_tiles

local water_tiles =
{
    'water',
    'deepwater',
    'gleba-deep-lake',
    'wetland-blue-slime',
    'ammoniacal-ocean',
    'ammoniacal-ocean-2'
}

local size_of_water_tiles = #water_tiles

local gleba_tiles =
{
    'lowland-olive-blubber',
    'lowland-olive-blubber-2',
    'lowland-olive-blubber-3',
    'lowland-brown-blubber',
    'lowland-pale-green',
    'lowland-cream-cauliflower-2',
    'lowland-cream-cauliflower',
    'lowland-dead-skin',
    'lowland-dead-skin-2',
    'lowland-cream-red',
    'lowland-red-vein-2',
    'lowland-red-vein',
    'lowland-red-vein-3',
    'lowland-red-vein-4',
    'lowland-red-vein-dead',
    'lowland-red-infection',
    'midland-cracked-lichen',
    'midland-cracked-lichen-dull',
    'midland-cracked-lichen-dark',
    'midland-turquoise-bark-2',
    'midland-turquoise-bark',
    'midland-yellow-crust-3',
    'midland-yellow-crust-2',
    'midland-yellow-crust',
    'midland-yellow-crust-4',
    'highland-dark-rock',
    'highland-dark-rock-2',
    'highland-yellow-rock',
    'pit-rock'
}

local size_of_gleba_tiles = #gleba_tiles

local gleba_required_trees =
{
    'jellystem',
    'yumako-tree'
}
local size_of_gleba_required_trees = #gleba_required_trees

local gleba_water_tiles =
{
    'wetland-dead-skin',
    'wetland-light-dead-skin',
    'wetland-green-slime',
    'wetland-light-green-slime',
    'wetland-red-tentacle',
    'wetland-pink-tentacle',
    'wetland-blue-slime'
}

local size_of_gleba_water_tiles = #gleba_water_tiles

local scrap_entities =
{
    'crash-site-spaceship-wreck-small-1',
    'crash-site-spaceship-wreck-small-6',
    'crash-site-spaceship-wreck-small-1',
    'crash-site-spaceship-wreck-small-6',
    'crash-site-spaceship-wreck-small-1',
    'crash-site-spaceship-wreck-small-6',
    'crash-site-spaceship-wreck-small-1',
    'crash-site-spaceship-wreck-small-6'
}

local scrap_entities_index = #scrap_entities

local scrap_entities_friendly =
{
    'crash-site-chest-1',
    'crash-site-chest-2',
    'crash-site-chest-1',
    'crash-site-chest-2',
    'crash-site-chest-1',
    'crash-site-chest-2'
}

local scrap_entities_friendly_index = #scrap_entities_friendly

local spawner_raffle =
{
    'biter-spawner',
    'biter-spawner',
    'biter-spawner',
    'spitter-spawner'
}

if is_modded_pt2 then
    spawner_raffle =
    {
        'biter-spawner',
        'biter-spawner',
        'biter-spawner',
        'biter-spawner',
        'biter-spawner',
        'spitter-spawner',
        'spitter-spawner',
        'spitter-spawner',
        'gleba-spawner-small',
        'gleba-spawner'
    }
end

local trees =
{
    'dead-tree-desert',
    'dead-dry-hairy-tree',
    'dry-hairy-tree',
    'tree-06',
    'tree-06-brown',
    'dry-tree'
}

local rand_chests =
{
    'active-provider-chest',
    'passive-provider-chest',
    'storage-chest',
    'buffer-chest',
    'requester-chest',
}

local canyon_layers = { 'red-desert-0', 'sand-1', 'dirt-5', 'red-desert-2' }

local crater_size = 112

local ruin_block = 36
local ruin_street = 8

local hive_size = 52
local hive_row = hive_size * 0.866

local maze_cell = 24
local maze_wall = 8

local vortex_size = 176

local pillar_size = 26

local drift_gap = 64
local shaft_gap = 88

local wildwood_trees = { 'tree-01', 'tree-02-red', 'tree-04', 'tree-08-brown', 'tree-02-red' }

local plantation_x = 58
local plantation_y = 44
local plantation_trees = { 'tree-01', 'tree-02-red', 'tree-03', 'tree-04', 'tree-08-brown' }

local burnt_trees = { 'dead-tree-desert', 'dead-dry-hairy-tree', 'dry-hairy-tree', 'dry-tree' }

local heap_x = 40
local heap_y = 30

local thicket_plot = 64
local thicket_trees = { 'tree-03', 'tree-05', 'tree-07', 'tree-09', 'tree-02' }

local depot_x = 56
local depot_y = 47
local depot_aisle = 8

local forest_weight = is_modded_pt2 and 50 or 100

local chunk_tile_vectors = {}
for x = 0, 31, 1 do
    for y = 0, 31, 1 do
        chunk_tile_vectors[#chunk_tile_vectors + 1] = { x, y }
    end
end

local loading_chunk_vectors = {}
for _, v in pairs(chunk_tile_vectors) do
    if v[2] == 16 or v[2] == 17 then
        table.insert(loading_chunk_vectors, v)
    end
end

return
{
    is_modded = is_modded,
    is_modded_pt2 = is_modded_pt2,
    zone_settings = zone_settings,
    worm_level_modifier = worm_level_modifier,
    base_tile = base_tile,
    start_vulcanus_tiles = start_vulcanus_tiles,
    start_fulgora_tiles = start_fulgora_tiles,
    start_aquilo_tiles = start_aquilo_tiles,
    out_of_map_tile = out_of_map_tile,
    custom_stone_wall = custom_stone_wall,
    nuclear_tiles = nuclear_tiles,
    wagon_raffle = wagon_raffle,
    nauvis_rock_raffle = nauvis_rock_raffle,
    size_of_nauvis_rock_raffle = size_of_nauvis_rock_raffle,
    rock_raffle = rock_raffle,
    size_of_rock_raffle = size_of_rock_raffle,
    snowy_rock_raffle = snowy_rock_raffle,
    size_of_snowy_rock_raffle = size_of_snowy_rock_raffle,
    aquilo_rock_raffle = aquilo_rock_raffle,
    size_of_aquilo_rock_raffle = size_of_aquilo_rock_raffle,
    gleba_rock_raffle = gleba_rock_raffle,
    size_of_gleba_rock_raffle = size_of_gleba_rock_raffle,
    vulcanus_rock_raffle = vulcanus_rock_raffle,
    size_of_vulcanus_rock_raffle = size_of_vulcanus_rock_raffle,
    fulgora_rock_raffle = fulgora_rock_raffle,
    size_of_fulgora_rock_raffle = size_of_fulgora_rock_raffle,
    tree_raffle = tree_raffle,
    size_of_tree_raffle = size_of_tree_raffle,
    gleba_tree_raffle = gleba_tree_raffle,
    size_of_gleba_tree_raffle = size_of_gleba_tree_raffle,
    gleba_harvest_tiles = gleba_harvest_tiles,
    size_of_gleba_harvest_tiles = size_of_gleba_harvest_tiles,
    water_tiles = water_tiles,
    size_of_water_tiles = size_of_water_tiles,
    gleba_tiles = gleba_tiles,
    size_of_gleba_tiles = size_of_gleba_tiles,
    gleba_required_trees = gleba_required_trees,
    size_of_gleba_required_trees = size_of_gleba_required_trees,
    gleba_water_tiles = gleba_water_tiles,
    size_of_gleba_water_tiles = size_of_gleba_water_tiles,
    scrap_entities = scrap_entities,
    scrap_entities_index = scrap_entities_index,
    scrap_entities_friendly = scrap_entities_friendly,
    scrap_entities_friendly_index = scrap_entities_friendly_index,
    spawner_raffle = spawner_raffle,
    trees = trees,
    rand_chests = rand_chests,
    canyon_layers = canyon_layers,
    crater_size = crater_size,
    ruin_block = ruin_block,
    ruin_street = ruin_street,
    hive_size = hive_size,
    hive_row = hive_row,
    maze_cell = maze_cell,
    maze_wall = maze_wall,
    vortex_size = vortex_size,
    pillar_size = pillar_size,
    drift_gap = drift_gap,
    shaft_gap = shaft_gap,
    wildwood_trees = wildwood_trees,
    plantation_x = plantation_x,
    plantation_y = plantation_y,
    plantation_trees = plantation_trees,
    burnt_trees = burnt_trees,
    heap_x = heap_x,
    heap_y = heap_y,
    thicket_plot = thicket_plot,
    thicket_trees = thicket_trees,
    depot_x = depot_x,
    depot_y = depot_y,
    depot_aisle = depot_aisle,
    forest_weight = forest_weight
}
