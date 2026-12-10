require("prototypes.sun-orbit")
require("prototypes.space-objs")
require("prototypes.dyson-sphere")
require("prototypes.tech")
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
  tag = "[space-location=slp-solar-system-sun2]",
  category = "space-age",
  order = data.raw["space-location"]["slp-solar-system-sun"].order,
  trigger = {
    type = "research",
    technology = "planet-discovery-sunorbit"
  },
  simulation = {
    init = require("lib.sunorbit-data")
  }
} })