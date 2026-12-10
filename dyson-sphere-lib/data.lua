require("prototypes.space-objs")
require("prototypes.dyson-sphere")
require("prototypes.tech")
dyson_sphere_lib = require("api") -- global: other mods call dyson_sphere_lib.add_sun{...} in their data stage
table.insert(data.raw.lab["lab"].inputs, "slp-sun-science-pack")
table.insert(data.raw.lab["biolab"].inputs, "slp-sun-science-pack")
data:extend({
    {
        type = "custom-input",
        name = "dyson-receiver-click",
        key_sequence = "mouse-button-1",
        consuming = "none",
        include_selected_prototype = true
    }
})
data:extend({ {
  type = "tips-and-tricks-item",
  name = "sunorbit-beomyo",
  category = "space-age",
  order = "b[solar-system-edge]",
  trigger = {
    type = "research",
    technology = "planet-discovery-sunorbit"
  },
  simulation = {
    init = require("lib.sunorbit-data")
  }
} })