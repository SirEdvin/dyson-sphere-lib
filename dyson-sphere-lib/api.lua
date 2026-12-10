-- Data-stage API, published by data.lua as the global `dyson_sphere_lib`. See README.md.
local spawns = require("prototypes.sun-orbit")
local SITES = "dyson-sphere-lib" -- mod-data read by scripts/updateEntitys.lua

data:extend({ { type = "mod-data", name = SITES, data = { delivery = {}, pool_of = {} } } })

local MOD = "__dyson-sphere-lib__"
local DEFAULTS = {
	outer = {
		icon = MOD .. "/graphics/icons/sun_icon.png",
		starmap_icon = MOD .. "/graphics/orbit/sun.png",
		starmap_icon_size = 512,
		localised_name = { "space-location-name.slp-solar-system-sun" },
		localised_description = { "space-location-description.slp-solar-system-sun" },
		order = "b[solar-system-edge]",
		subgroup = "planets",
		gravity_pull = 20,
		distance = 6,
		orientation = 0.25,
		magnitude = 1.0,
		label_orientation = 0.15,
		asteroid_spawn_influence = 1,
		asteroid_spawn_definitions = spawns.outer,
		solar_power_in_space = 5000,
	},
	inner = {
		icon = MOD .. "/graphics/icons/sun2.png",
		icon_size = 512,
		starmap_icon = MOD .. "/graphics/orbit/sun2.png",
		starmap_icon_size = 512,
		localised_name = { "space-location-name.slp-solar-system-sun2" },
		localised_description = { "space-location-description.slp-solar-system-sun2" },
		order = "c[solar-system-edge]",
		subgroup = "planets",
		gravity_pull = 70,
		distance = 4.5,
		orientation = 0.35,
		magnitude = 1.0,
		label_orientation = 0.15,
		asteroid_spawn_influence = 1,
		asteroid_spawn_definitions = spawns.inner,
		solar_power_in_space = 15000,
	},
	technologies = { outer = "planet-discovery-sunorbit", inner = "slp-solar-system-sun2" },
}

-- Caller fields win over the defaults; the caller's table is left untouched.
local function with_defaults(defaults, given)
	local out = table.deepcopy(defaults)
	for k, v in pairs(given or {}) do out[k] = v end
	return out
end

local api = { asteroid_spawns = spawns }

--- Create one sun site and record it for the runtime.
-- def.pool             string: satellites delivered at this site's inner location are counted in this pool.
-- def.outer, def.inner space-location fields; `name` is required, every other field overrides the default.
-- def.connections      list of space-connection fields to the outer location; `from` is required
--                      (defaults: length 10000, asteroid_spawns.travel).
-- def.inner_connection space-connection fields for outer -> inner (defaults: length 5000, asteroid_spawns.inner_travel).
-- def.members          planet and space-location names whose surfaces and platforms draw from this pool.
--                      The site's own two locations always belong to it. Omitted: this pool serves every
--                      location no other site claims (one site at most).
-- def.technologies     {outer = name, inner = name}: technology that unlocks each location. Defaults to the
--                      library's researches; false adds no unlock.
function api.add_sun(def)
	assert(type(def.pool) == "string", "dyson_sphere_lib.add_sun: pool must be a string")
	assert(def.outer and def.outer.name and def.inner and def.inner.name,
		"dyson_sphere_lib.add_sun: outer.name and inner.name are required")
	local sites = data.raw["mod-data"][SITES].data
	local outer = with_defaults(DEFAULTS.outer, def.outer)
	local inner = with_defaults(DEFAULTS.inner, def.inner)
	outer.type, inner.type = "space-location", "space-location"
	local new = { outer, inner, with_defaults({
		type = "space-connection",
		name = outer.name .. "-to-" .. inner.name,
		subgroup = "planet-connections",
		from = outer.name,
		to = inner.name,
		length = 5000,
		asteroid_spawn_definitions = spawns.inner_travel,
	}, def.inner_connection) }
	for _, c in pairs(def.connections or {}) do
		assert(c.from, "dyson_sphere_lib.add_sun: every connection needs `from`")
		new[#new + 1] = with_defaults({
			type = "space-connection",
			name = c.from .. "-to-" .. outer.name,
			subgroup = "planet-connections",
			to = outer.name,
			length = 10000,
			asteroid_spawn_definitions = spawns.travel,
		}, c)
	end
	data:extend(new)

	local members = { outer.name, inner.name }
	for _, m in pairs(def.members or {}) do members[#members + 1] = m end
	for _, m in pairs(members) do
		local taken = sites.pool_of[m]
		assert(not taken or taken == def.pool, "dyson_sphere_lib.add_sun: " .. m .. " already belongs to pool " .. tostring(taken))
		sites.pool_of[m] = def.pool
	end
	sites.delivery[inner.name] = def.pool
	if not def.members then
		assert(not sites.default or sites.default == def.pool,
			"dyson_sphere_lib.add_sun: only one pool may omit members, " .. tostring(sites.default) .. " already does")
		sites.default = def.pool
	end

	local technologies = with_defaults(DEFAULTS.technologies, def.technologies)
	for key, location in pairs({ outer = outer.name, inner = inner.name }) do
		local name = technologies[key]
		if name then
			local technology = assert(data.raw.technology[name], "dyson_sphere_lib.add_sun: no technology " .. name)
			technology.effects = technology.effects or {}
			table.insert(technology.effects, 1,
				{ type = "unlock-space-location", space_location = location, use_icon_overlay_constant = true })
		end
	end
end

return api
