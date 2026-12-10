local RECEIVER_EFFICIENCY = {
    ["ds-energy-small-loader"] = 1.0,
    ["ds-energy-loader-mk1"] = 0.25,
    ["ds-energy-loader-mk2"] = 0.50,
    ["ds-energy-loader-mk3"] = 1.0,
}

function get_efficiency(name) return RECEIVER_EFFICIENCY[name] or 1.0 end

function format_power(watts)
    watts = watts or 0
    if watts >= 1e12 then
        return string.format("%.2f TW", watts / 1e12)
    elseif watts >= 1e9 then
        return string.format("%.2f GW", watts / 1e9)
    elseif watts >= 1e6 then
        return string.format("%.1f MW", watts / 1e6)
    elseif watts >= 1e3 then
        return string.format("%.1f kW", watts / 1e3)
    else
        return string.format("%.0f W", watts)
    end
end

local function init_storage_fields()
    local defaults = {
        receiver_satellites = {},
        generators = {},
        generators_light = {},
        generators_anim = {},
        generators_text = {},
        generators_text2 = {},
        dysonloader = {},
        dysonloaderdone = {},
        dysonsphere = 0
    }
    for k, v in pairs(defaults) do
        if storage[k] == nil then storage[k] = v end
    end
end

function get_total_assigned()
    init_storage_fields()
    local total = 0
    for uid, count in pairs(storage.receiver_satellites) do
        if storage.generators[uid] and storage.generators[uid].valid then
            total = total + count
        else
            storage.receiver_satellites[uid] = nil
        end
    end
    return total
end

function splitString(input, delimiter)
    local result = {}
    for word in string.gmatch(input, string.format("([^%s]+)", delimiter)) do
        table.insert(result, word)
    end
    return result
end

function command(event)
    if event.command ~= "dysonmod" then return end
    init_storage_fields()

    local parts = splitString(event.parameters, " ")
    local cmd = parts[1]
    local player = game.players[event.player_index]

    if cmd == "dyson" then
        local action = parts[2]
        local num = tonumber(parts[3])
        if action == "set" and num then
            storage.dysonsphere = num
            player.print("Number of dyson satellites changed to " .. storage.dysonsphere)
            change_output()
        elseif action == "add" and num then
            storage.dysonsphere = storage.dysonsphere + num
            player.print("Number of dyson satellites changed to " .. storage.dysonsphere)
            change_output()
        elseif action == "get" then
            player.print("Number of dyson satellites is " .. storage.dysonsphere)
        end
    elseif cmd == "planet" then
        local planet = parts[2]
        local action = parts[3]
        local num = tonumber(parts[4])
        if storage.dysonloader[planet] ~= nil then
            if action == "set" and num then
                storage.dysonloader[planet] = num
                player.print("Number of planet satellites changed in " .. planet .. " to " .. num)
            elseif action == "add" and num then
                storage.dysonloader[planet] = storage.dysonloader[planet] + num
                player.print("Number of planet satellites changed in " .. planet .. " to " .. storage.dysonloader
                    [planet])
            elseif action == "get" then
                player.print("Number of planet satellites in " .. planet .. " is " .. storage.dysonloader[planet])
            end
        else
            player.print("Failed to get planet " .. planet .. ". You need to launch at least one energy retranslator")
        end
    end
end

function platformArrived(event)
    local platform = event.platform
    if not (platform and platform.space_location and platform.space_location.name == "slp-solar-system-sun2") then return end
    init_storage_fields()

    local total_taken = 0
    local hub = platform.hub
    if hub and hub.valid then
        local hub_inv = hub.get_inventory(defines.inventory.hub_main)
        if hub_inv then
            local c = hub_inv.get_item_count("slp-ds-satellite")
            if c > 0 then
                total_taken = total_taken + c
                hub_inv.remove({ name = "slp-ds-satellite", count = c })
            end
        end

        if hub.get_cargo_bays then
            for _, bay in pairs(hub.get_cargo_bays() or {}) do
                if bay and bay.valid then
                    local bay_inv = bay.get_inventory(defines.inventory.chest) or
                        bay.get_inventory(defines.inventory.cargo_unit) or
                        bay.get_inventory(defines.inventory.item_main)
                    if bay_inv then
                        local bc = bay_inv.get_item_count("slp-ds-satellite")
                        if bc > 0 then
                            total_taken = total_taken + bc
                            bay_inv.remove({ name = "slp-ds-satellite", count = bc })
                        end
                    end
                end
            end
        end
    end

    if total_taken > 0 then
        storage.dysonsphere = storage.dysonsphere + total_taken
        change_output()

        local power = storage.dysonsphere * settings.global["ds-satellite-power"].value * 1000000
        local available = storage.dysonsphere - get_total_assigned()
        for _, player in pairs(game.players) do
            if settings.get_player_settings(player.index)["ds-show-messages-dyson"].value then
                player.print({ "info-message.ds-sun2-detail", storage.dysonsphere, format_power(power), available })
            end
        end
    end

end

function rocketLaunched(event)
    local rocket = event.rocket
    if not (rocket and rocket.valid and rocket.cargo_pod) then return end
    init_storage_fields()

    if rocket.cargo_pod.get_item_count("slp-ds-planet-satellite") > 0 then
        rocket.cargo_pod.clear_items_inside()
        local surf_name = event.rocket_silo.surface.name
        storage.dysonloader[surf_name] = (storage.dysonloader[surf_name] or 0) + 1
        if storage.dysonloaderdone[surf_name] == nil then
            storage.dysonloaderdone[surf_name] = false
        end
        check_planet(event.rocket_silo.surface)
    end
end

function UpdateAll(entity, add)
    if not entity then return end
    init_storage_fields()

    local is_small = (entity.name == "ds-energy-small-loader")
    local is_big = (entity.name == "ds-energy-loader-mk1" or entity.name == "ds-energy-loader-mk2" or entity.name == "ds-energy-loader-mk3")

    if not (is_small or is_big) then return end

    if add then
        storage.generators[entity.unit_number] = entity
        if is_small then
            if storage.generators_light[entity.unit_number] then storage.generators_light[entity.unit_number].destroy() end
            if storage.generators_anim[entity.unit_number] then storage.generators_anim[entity.unit_number].destroy() end
            storage.generators_light[entity.unit_number] = rendering.draw_light {
                sprite = "utility/light_medium", scale = 1, color = { 253, 233, 16 },
                surface = entity.surface, target = entity
            }
            storage.generators_anim[entity.unit_number] = rendering.draw_animation {
                animation = "ds-energy-small-loader-anim", target = entity,
                surface = entity.surface, render_layer = "object"
            }
        else
            if entity.surface.platform then
                add_big_anim(entity)
            else
                set_big_off_anim(entity)
                if getpersentofretrans(entity.surface.name) >= 100 then add_big_anim(entity) end
            end
        end
    else
        remove_entity(entity)
    end
    change_output()
end

function remove_entity(entity)
    if not entity then return end
    local uid = entity.unit_number
    if entity.valid then
        if storage.receiver_satellites then storage.receiver_satellites[uid] = nil end
        if storage.generators then storage.generators[uid] = nil end

        local function destroy(k)
            if storage[k] and storage[k][uid] then
                storage[k][uid].destroy(); storage[k][uid] = nil
            end
        end
        destroy("generators_light"); destroy("generators_anim")
        destroy("generators_text"); destroy("generators_text2")
    else
        for ind, val in pairs(storage.generators or {}) do
            if not val.valid then
                storage.generators[ind] = nil
                if storage.receiver_satellites then storage.receiver_satellites[ind] = nil end
            end
        end
        for _, key in ipairs({ "generators_light", "generators_anim", "generators_text", "generators_text2" }) do
            for ind, val in pairs(storage[key] or {}) do
                if not val.valid then
                    val.destroy(); storage[key][ind] = nil
                end
            end
        end
    end
end

function change_output()
    init_storage_fields()
    local power_per_sat = settings.global["ds-satellite-power"].value * 1000000 / 60
    local relay_needed = settings.global["ds-relay-required"].value

    for uid, entity in pairs(storage.generators) do
        if entity and entity.valid then
            local assigned = storage.receiver_satellites[uid] or 0
            local efficiency = get_efficiency(entity.name)

            local can_produce = (entity.name == "ds-energy-small-loader") or
                (entity.surface.platform ~= nil) or
                ((storage.dysonloader[entity.surface.name] or 0) >= relay_needed)

            local power = (can_produce and assigned > 0) and (assigned * power_per_sat * efficiency) or 0
            entity.power_production = power
            entity.electric_buffer_size = math.max(power, 1)
            update_receiver_display(entity, assigned, storage.dysonsphere or 0, can_produce, relay_needed, efficiency,
                power_per_sat * 60)
        elseif entity then
            remove_entity(entity)
        end
    end
end

function update_receiver_display(entity, assigned, total_sats, can_produce, relay_needed, efficiency, power_per_sat)
    local uid = entity.unit_number
    local function clear_texts()
        for _, key in ipairs({ "generators_text", "generators_text2" }) do
            if storage[key] and storage[key][uid] then
                storage[key][uid].destroy()
                storage[key][uid] = nil
            end
        end
    end
    clear_texts()

    local color = { 120, 200, 200 }
    local is_small = (entity.name == "ds-energy-small-loader")

    if is_small then
        local power = assigned * power_per_sat * efficiency
        storage.generators_text[uid] = rendering.draw_text {
            text = assigned .. "/" .. total_sats, scale = 1, color = { 255, 239, 161 },
            surface = entity.surface, target = { entity = entity, offset = { 0, -1.8 } },
            only_in_alt_mode = true, alignment = "center"
        }
        storage.generators_text2[uid] = rendering.draw_text {
            text = format_power(power), scale = 1, color = { 255, 239, 161 },
            surface = entity.surface, target = { entity = entity, offset = { 0, -1.42 } },
            only_in_alt_mode = true, alignment = "center"
        }
    elseif can_produce then
        local power = assigned * power_per_sat * efficiency
        storage.generators_text[uid] = rendering.draw_text {
            text = assigned .. "/" .. total_sats, scale = 1, color = color,
            surface = entity.surface, target = { entity = entity, offset = { 0, -2.55 } },
            only_in_alt_mode = true, alignment = "center"
        }
        storage.generators_text2[uid] = rendering.draw_text {
            text = string.format("效率 %d%% %s", math.floor(efficiency * 100), format_power(power)),
            scale = 1, color = color, surface = entity.surface,
            target = { entity = entity, offset = { 0, -2.15 } },
            only_in_alt_mode = true, alignment = "center"
        }
    else
        local progress = math.floor(math.min((storage.dysonloader[entity.surface.name] or 0) / relay_needed, 1) * 100)
        storage.generators_text[uid] = rendering.draw_text {
            text = "建设中:", scale = 1, color = color,
            surface = entity.surface, target = { entity = entity, offset = { 0, -2.55 } },
            only_in_alt_mode = true, alignment = "center"
        }
        storage.generators_text2[uid] = rendering.draw_text {
            text = progress .. "%", scale = 1, color = color,
            surface = entity.surface, target = { entity = entity, offset = { 0, -2.15 } },
            only_in_alt_mode = true, alignment = "center"
        }
    end
end

function getpersentofretrans(name)
    local launched = storage.dysonloader[name] or 0
    local required = settings.global["ds-relay-required"].value
    return math.min(math.floor(launched / required * 100), 100)
end

function check_planet(surface)
    init_storage_fields()
    local name = surface.name
    local launched = storage.dysonloader[name] or 0
    local required = settings.global["ds-relay-required"].value

    if storage.dysonloaderdone[name] then return end

    if launched >= required then
        for _, entity in pairs(storage.generators) do
            if entity and entity.valid and entity.surface == surface then
                add_big_anim(entity)
            end
        end
        change_output()
        for _, player in pairs(game.players) do
            if settings.get_player_settings(player)["ds-show-messages-planet"].value then
                player.print({ "info-message.plst-done", surface.localised_name or name })
            end
        end
        storage.dysonloaderdone[name] = true
    else
        for _, entity in pairs(storage.generators) do
            if entity and entity.valid and entity.surface == surface then
                local assigned = storage.receiver_satellites[entity.unit_number] or 0
                update_receiver_display(entity, assigned, storage.dysonsphere or 0, false, required,
                    get_efficiency(entity.name), settings.global["ds-satellite-power"].value * 1000000)
            end
        end
        for _, player in pairs(game.players) do
            if settings.get_player_settings(player)["ds-show-messages-planet"].value then
                player.print({ "info-message.plst-launched", launched .. "/" .. required, surface.name })
            end
        end
    end
end

function add_big_anim(entity)
    local anim_name = "ds-energy-big-anim-mk1"
    if entity.name == "ds-energy-loader-mk1" then
        anim_name = "ds-energy-big-anim-mk1"
    elseif entity.name == "ds-energy-loader-mk2" then
        anim_name = "ds-energy-big-anim-mk2"
    elseif entity.name == "ds-energy-loader-mk3" then
        anim_name = "ds-energy-big-anim-mk3"
    end

    if storage.generators_light[entity.unit_number] then storage.generators_light[entity.unit_number].destroy() end
    if storage.generators_anim[entity.unit_number] then storage.generators_anim[entity.unit_number].destroy() end

    storage.generators_anim[entity.unit_number] = rendering.draw_animation {
        animation = anim_name, target = entity, surface = entity.surface, render_layer = "object"
    }
    storage.generators_light[entity.unit_number] = rendering.draw_light {
        sprite = "utility/light_medium", scale = 2, color = { 190, 255, 255 },
        surface = entity.surface, target = entity
    }
end

function set_big_off_anim(entity)
    if storage.generators_light[entity.unit_number] then storage.generators_light[entity.unit_number].destroy() end
    if storage.generators_anim[entity.unit_number] then storage.generators_anim[entity.unit_number].destroy() end

    storage.generators_anim[entity.unit_number] = rendering.draw_animation {
        animation = "ds-energy-big-anim-off", target = entity, surface = entity.surface, render_layer = "object"
    }
    storage.generators_light[entity.unit_number] = rendering.draw_light {
        sprite = "utility/light_medium", scale = 2, color = { 190, 255, 255 },
        surface = entity.surface, target = entity
    }
end
