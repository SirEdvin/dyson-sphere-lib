-- Two suns with separate pools. Every route and location is empty of asteroids so the unarmed test ship survives.
local quiet = {}
dyson_sphere_lib.add_sun({
  pool = "a",
  outer = { name = "smoke-a-outer", asteroid_spawn_definitions = quiet },
  inner = { name = "smoke-a-inner", asteroid_spawn_definitions = quiet },
  connections = { { from = "nauvis", length = 1000, asteroid_spawn_definitions = quiet } },
  inner_connection = { length = 500, asteroid_spawn_definitions = quiet },
  members = { "nauvis" },
})
dyson_sphere_lib.add_sun({ -- no members: the pool of every location site "a" does not claim
  pool = "b",
  outer = { name = "smoke-b-outer", orientation = 0.6, asteroid_spawn_definitions = quiet },
  inner = { name = "smoke-b-inner", orientation = 0.7, asteroid_spawn_definitions = quiet },
  connections = { { from = "smoke-a-outer", length = 1000, asteroid_spawn_definitions = quiet } },
  inner_connection = { length = 500, asteroid_spawn_definitions = quiet },
  technologies = { outer = false, inner = false },
})
