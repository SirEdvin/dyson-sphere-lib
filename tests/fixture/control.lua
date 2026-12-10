-- Smoke driver (test only, never shipped). Shortcuts: the locations are unlocked and the ship is built by script,
-- its thrusters are topped up by script, the routes carry no asteroids and the satellites are inserted into the hub.
-- The flights and the delivery on arrival are the engine's and the library's own.
local UNIT = 12e6 / 60 -- one satellite at the default ds-satellite-power, in joules per tick
local LOCATIONS = { "smoke-a-outer", "smoke-a-inner", "smoke-b-outer", "smoke-b-inner" }

local function lib(name, ...) return remote.call("dyson-sphere-lib", name, ...) end

local function check(what, got, want)
  if type(want) == "number" and type(got) == "number" then
    if math.abs(got - want) > 1e-6 * math.max(1, math.abs(want)) then
      error("DYSON_SMOKE_FAIL " .. what .. ": got " .. got .. ", want " .. want)
    end
  elseif got ~= want then
    error("DYSON_SMOKE_FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
  end
  log("DYSON_SMOKE_PASS " .. what .. " = " .. tostring(got))
end

local function unlocks(technology, location)
  for _, effect in pairs(prototypes.technology[technology].effects) do
    if effect.type == "unlock-space-location" and effect.space_location == location then return true end
  end
  return false
end

local function fly(station)
  local platform = storage.ship.platform
  platform.schedule = { current = 1, records = { { station = station, wait_conditions = { { type = "time", compare_type = "or", ticks = 36000 } } } } }
  platform.paused = false
end

local function at(station)
  local here = storage.ship.platform.space_location
  return here ~= nil and here.name == station
end

local function satellites_aboard()
  return storage.ship.platform.hub.get_inventory(defines.inventory.hub_main).get_item_count("slp-ds-satellite")
end

local steps = {
  function() -- build
    local force = game.forces.player
    for _, name in pairs(LOCATIONS) do force.unlock_space_location(name) end
    local platform = force.create_space_platform({ name = "smoke-ship", planet = "nauvis", starter_pack = "space-platform-starter-pack" })
    platform.apply_starter_pack()
    local tiles = {}
    for x = -10, 9 do for y = -8, 24 do tiles[#tiles + 1] = { name = "space-platform-foundation", position = { x, y } } end end
    platform.surface.set_tiles(tiles)
    local thrusters = {}
    for _, x in pairs({ -5, 5 }) do
      local pos = platform.surface.find_non_colliding_position("thruster", { x, 16 }, 8, 1)
      thrusters[#thrusters + 1] = platform.surface.create_entity({ name = "thruster", position = pos, force = force })
    end
    local spot = platform.surface.find_non_colliding_position("ds-energy-small-loader", { 0, -5 }, 8, 1)
    local receiver = platform.surface.create_entity({ name = "ds-energy-small-loader", position = spot, force = force, raise_built = true })
    local nauvis = game.surfaces.nauvis
    local ground = nauvis.create_entity({ name = "ds-energy-loader-mk1", force = force, raise_built = true,
      position = nauvis.find_non_colliding_position("ds-energy-loader-mk1", { 0, 0 }, 64, 1) })
    storage.ship = { platform = platform, thrusters = thrusters, receiver = receiver, ground = ground }

    check("default research unlocks site a", unlocks("planet-discovery-sunorbit", "smoke-a-outer")
      and unlocks("slp-solar-system-sun2", "smoke-a-inner"), true)
    check("technologies = false adds no unlock", unlocks("planet-discovery-sunorbit", "smoke-b-outer"), false)
    check("pool a starts empty", lib("satellites", "a"), 0)
    check("nothing to assign yet", lib("assign", receiver, 1), 0)
    check("hub took 3 satellites", platform.hub.insert({ name = "slp-ds-satellite", count = 3 }), 3)
    fly("smoke-a-inner")
    return true
  end,
  function() -- delivered at sun a
    if not (at("smoke-a-inner") and satellites_aboard() == 0) then return false end
    local ship = storage.ship
    ship.platform.paused = true
    check("pool a after delivery", lib("satellites", "a"), 3)
    check("pool b untouched", lib("satellites", "b"), 0)
    check("platform receiver clamped to pool a", lib("assign", ship.receiver, 5), 3)
    check("platform receiver output", ship.receiver.power_production, 3 * UNIT)
    check("pool a exhausted for the ground receiver", lib("assign", ship.ground, 1), 0)
    check("platform receiver releases one", lib("assign", ship.receiver, 2), 2)
    check("ground receiver takes the free one", lib("assign", ship.ground, 5), 1)
    check("ground receiver without relays gives no power", ship.ground.power_production, 0)
    fly("smoke-b-outer")
    return true
  end,
  function() -- entered system b: the platform receiver changed pool. Loaded here, not at a delivery location.
    if not at("smoke-b-outer") then return false end
    local ship = storage.ship
    ship.platform.paused = true
    check("assignment dropped on entering system b", ship.receiver.power_production, 0)
    check("pool b still empty", lib("assign", ship.receiver, 5), 0)
    check("hub took 2 satellites", ship.platform.hub.insert({ name = "slp-ds-satellite", count = 2 }), 2)
    fly("smoke-b-inner")
    return true
  end,
  function() -- delivered at sun b
    if not (at("smoke-b-inner") and satellites_aboard() == 0) then return false end
    local ship = storage.ship
    ship.platform.paused = true
    check("pool b after delivery", lib("satellites", "b"), 2)
    check("pool a unchanged", lib("satellites", "a"), 3)
    check("platform receiver clamped to pool b", lib("assign", ship.receiver, 5), 2)
    check("platform receiver output from pool b", ship.receiver.power_production, 2 * UNIT)
    check("pool a is free again for the ground receiver", lib("assign", ship.ground, 5), 3)
    log("DYSON_SMOKE_OK tick " .. game.tick)
    return true
  end,
}

script.on_init(function() storage.step = 1 end)

script.on_nth_tick(15, function()
  local step = steps[storage.step]
  if not step then return end
  if game.tick > 60 * 60 * 8 then
    local p = storage.ship and storage.ship.platform
    error("DYSON_SMOKE_FAIL timeout in step " .. storage.step .. " at "
      .. tostring(p and p.space_location and p.space_location.name) .. ", state " .. tostring(p and p.state))
  end
  if step() then storage.step = storage.step + 1 end
end)

script.on_nth_tick(10, function()
  for _, t in pairs(storage.ship and storage.ship.thrusters or {}) do
    if t.valid then
      for i = 1, t.fluids_count do
        local filter = t.get_fluid_filter(i)
        if filter then t.insert_fluid({ name = filter.name, amount = t.get_fluid_capacity(i) }) end
      end
    end
  end
end)
