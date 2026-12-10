require "util"
require "scripts.updateEntitys"
require "scripts.receiverGui"

local function init_storage()
    local defaults = {
        receiver_satellites = {},
        receiver_gui_entity = {},
        receiver_gui_max = {},
        dysonloaderdone = {},
        dysonloader = {},
        generators = {},
        generators_light = {},
        generators_anim = {},
        generators_text = {},
        generators_text2 = {},
        dysonsphere = 0
    }
    for k, v in pairs(defaults) do
        if storage[k] == nil then storage[k] = v end
    end
end

script.on_configuration_changed(init_storage)
script.on_init(init_storage)

script.on_event("dyson-receiver-click", on_receiver_click_handler)
script.on_event(defines.events.on_space_platform_changed_state, function(e) platformArrived(e) end)
script.on_event(defines.events.on_rocket_launched, function(e) rocketLaunched(e) end)
script.on_event(defines.events.on_rocket_launch_ordered, function(e) rocketLaunched(e) end)
script.on_event(defines.events.on_console_command, function(e) command(e) end)

local built_events = {
    defines.events.on_robot_built_entity,
    defines.events.on_built_entity,
    defines.events.script_raised_built,
    defines.events.on_space_platform_built_entity
}
for _, event in pairs(built_events) do
    script.on_event(event, function(e) UpdateAll(e.entity, true) end)
end

local removed_events = {
    defines.events.on_player_mined_entity,
    defines.events.on_robot_pre_mined,
    defines.events.on_entity_died,
    defines.events.script_raised_destroy,
    defines.events.on_space_platform_mined_entity
}
for _, event in pairs(removed_events) do
    script.on_event(event, function(e) UpdateAll(e.entity, false) end)
end

script.on_event(defines.events.on_gui_closed, on_gui_closed_handler)
script.on_event(defines.events.on_gui_click, on_gui_click_handler)
script.on_event(defines.events.on_gui_value_changed, on_gui_value_changed_handler)
script.on_event(defines.events.on_gui_text_changed, on_gui_text_changed_handler)