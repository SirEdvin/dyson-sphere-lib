# Dyson Sphere Library

This is an AI-coded, unofficial library fork of [beomyo's SLP - Dyson Sphere Reworked Fork](https://mods.factorio.com/mod/slp-dyson-sphere-beomyo), itself a fork of [SLywnow's SLP - Dyson Sphere Reworked](https://mods.factorio.com/mod/slp-dyson-sphere-reworked). All credit for the original mod goes to its authors; report problems with this library here, not to them.

A Factorio 2.1 / Space Age library mod: Dyson sphere satellites, energy receivers, plasma items and their researches,
with **no sun of its own**. Another mod creates sun orbits with one function call, one per star if it wants, and each
gets its own pool of satellites.

Installed alone it does nothing: plasma only spawns around a sun, so nothing is craftable until a mod defines one.

Fork of [SLP - Dyson Sphere Reworked Fork](https://mods.factorio.com/mod/slp-dyson-sphere-beomyo) 1.0.3 by beomyo,
itself a fork of [SLP - Dyson Sphere Reworked](https://mods.factorio.com/mod/slp-dyson-sphere-reworked) by SLywnow.
MIT, see `dyson-sphere-lib/LICENSE`. Prototype names are upstream's (`slp-*`, `ds-*`), so the three upstream mods are
marked incompatible.

## Defining a sun (data stage)

Depend on `dyson-sphere-lib`, then in `data.lua`, `data-updates.lua` or `data-final-fixes.lua`:

```lua
dyson_sphere_lib.add_sun({
  pool = "correlium",
  outer = { name = "my-correlium-sun-orbit", distance = 6, orientation = 0.25 },
  inner = { name = "my-correlium-sun-core", distance = 4.5, orientation = 0.35 },
  connections = { { from = "vulcanus", length = 10000 } },
  members = { "vulcanus", "my-correlium-edge" },
})
```

| Field | Meaning |
|---|---|
| `pool` | Required string. Satellites delivered at this sun's inner location are counted in this pool. |
| `outer`, `inner` | Space-location prototype fields. `name` is required; any other field (icons, `distance`, `orientation`, `solar_power_in_space`, `asteroid_spawn_definitions`, `localised_name`, ...) overrides the default. The outer orbit is where plasma is harvested; the inner one is where satellites are delivered. |
| `connections` | List of space-connection fields for routes to the outer location. `from` is required. Defaults: `length = 10000`, `asteroid_spawn_definitions = dyson_sphere_lib.asteroid_spawns.travel`. |
| `inner_connection` | Space-connection fields for the outer → inner route. Defaults: `length = 5000`, `asteroid_spawns.inner_travel`. |
| `members` | Planet and space-location names whose surfaces and platforms use this pool. The sun's own two locations always belong to it. Omit it and the pool serves every location no other sun claims (at most one sun may do that). |
| `technologies` | `{outer = name, inner = name}`: the technology that unlocks each location. Defaults to the library's `planet-discovery-sunorbit` and `slp-solar-system-sun2`; `false` adds no unlock, for a mod that unlocks the location itself. |

`dyson_sphere_lib.asteroid_spawns` holds the default spawn tables: `outer`, `inner`, `travel`, `travel_far`,
`inner_travel`.

The researches, recipes and items are ordinary prototypes in `data.raw`; change them in your own data stage.

## Rules at runtime

- A platform that stops at a sun's inner location has every `slp-ds-satellite` in its hub and cargo bays added to that
  sun's pool.
- A receiver draws from the pool of its surface: its planet's pool, or for a platform the pool of the location it is
  at (while flying, the last one it passed). Players assign satellites to each receiver in its window.
- A platform receiver that enters another pool's system drops its satellites; assign again from the new pool. At a
  location that belongs to no pool it keeps the assignment but produces nothing.
- Ground receivers also need `ds-relay-required` relay satellites launched from a silo on their surface (upstream
  rule, unchanged).

Remote interface `dyson-sphere-lib`:

- `satellites(pool)` → number of satellites delivered to the pool.
- `assign(receiver_entity, count)` → assigns up to `count` satellites of the receiver's pool; returns the count assigned.

Admin command: `/dysonmod dyson <pool> set|add|get [n]`.

## Smoke test

`tests/smoke.sh <fresh output directory>` loads the library with `tests/fixture` (two suns) on a headless engine,
flies one ship to both suns and checks that the pools stay separate. Set `FACTORIO` to the headless binary.

Limits: surfaces with no planet and no platform (for example factory-floor mods) belong to the default pool, if any.
