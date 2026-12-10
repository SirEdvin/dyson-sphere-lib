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
        dysonsphere = {},  -- pool -> delivered satellites
        receiver_pool = {} -- receiver unit_number -> pool its assignment was made in
    }
    for k, v in pairs(defaults) do
        if storage[k] == nil then storage[k] = v end
    end
end

local sites -- prototype data is the same on every peer, so this cache cannot desync
local function get_sites()
    sites = sites or prototypes.mod_data["dyson-sphere-lib"].data
    return sites
end

-- Pool a surface draws from: its planet's, or for a platform the location it is at (while flying: the last one).
function pool_of(surface)
    local platform = surface.platform
    local location
    if platform then
        location = platform.space_location or platform.last_visited_space_location
    else
        location = surface.planet
    end
    return location and get_sites().pool_of[location.name] or get_sites().default
end

-- Returns the receiver's pool and the satellites it holds there. A receiver that entered another pool drops its
-- old assignment; outside every pool it keeps the assignment but gets nothing.
function receiver_assignment(entity)
    local uid, pool = entity.unit_number, pool_of(entity.surface)
    if not pool then return nil, 0 end
    if storage.receiver_pool[uid] ~= pool then
        storage.receiver_pool[uid], storage.receiver_satellites[uid] = pool, nil
    end
    return pool, storage.receiver_satellites[uid] or 0
end

function get_total_assigned(pool)
    init_storage_fields()
    local total = 0
    for uid, count in pairs(storage.receiver_satellites) do
        if storage.generators[uid] and storage.generators[uid].valid then
            if storage.receiver_pool[uid] == pool then total = total + count end
        else
            storage.receiver_satellites[uid] = nil
        end
    end
    return total
end

-- Satellites this receiver could hold: what its pool has free plus what it already holds.
function max_available(entity)
    local pool, old = receiver_assignment(entity)
    if not pool then return 0 end
    return math.max(0, (storage.dysonsphere[pool] or 0) - get_total_assigned(pool) + old)
end

-- Assign up to `count` satellites of the receiver's current pool to it. Returns the count assigned.
function assign_receiver(entity, count)
    init_storage_fields()
    if not (entity and entity.valid and storage.generators[entity.unit_number]) then return 0 end
    count = math.max(0, math.min(math.floor(tonumber(count) or 0), max_available(entity)))
    if pool_of(entity.surface) then storage.receiver_satellites[entity.unit_number] = count end
    change_output()
    return count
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
    local player = event.player_index and game.players[event.player_index]
    if not (player and player.admin) then return end -- it creates satellites from nothing

    if cmd == "dyson" then -- /dysonmod dyson <pool> set|add|get [n]
        local pool = parts[2]
        local action = parts[3]
        local num = tonumber(parts[4])
        if not pool then return end
        if action == "set" and num then
            storage.dysonsphere[pool] = num
            player.print("Number of dyson satellites in " .. pool .. " changed to " .. num)
            change_output()
        elseif action == "add" and num then
            storage.dysonsphere[pool] = (storage.dysonsphere[pool] or 0) + num
            player.print("Number of dyson satellites in " .. pool .. " changed to " .. storage.dysonsphere[pool])
            change_output()
        elseif action == "get" then
            player.print("Number of dyson satellites in " .. pool .. " is " .. (storage.dysonsphere[pool] or 0))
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
    if not platform then return end
    init_storage_fields()
    local pool = platform.space_location and get_sites().delivery[platform.space_location.name]
    if not pool then
        change_output(platform) -- its receivers follow the system it is in
        return
    end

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
        storage.dysonsphere[pool] = (storage.dysonsphere[pool] or 0) + total_taken
        change_output()

        local total = storage.dysonsphere[pool]
        local power = total * settings.global["ds-satellite-power"].value * 1000000
        local available = total - get_total_assigned(pool)
        for _, player in pairs(game.players) do
            if settings.get_player_settings(player.index)["ds-show-messages-dyson"].value then
                player.print({ "info-message.ds-sun2-detail", total, format_power(power), available })
            end
        end
    else
        change_output(platform)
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
        if storage.receiver_pool then storage.receiver_pool[uid] = nil end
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

-- only_platform: refresh just the receivers on that platform (its location changed).
function change_output(only_platform)
    init_storage_fields()
    local power_per_sat = settings.global["ds-satellite-power"].value * 1000000 / 60
    local relay_needed = settings.global["ds-relay-required"].value

    for uid, entity in pairs(storage.generators) do
        if entity and entity.valid and only_platform and entity.surface.platform ~= only_platform then
            -- untouched
        elseif entity and entity.valid then
            local pool, assigned = receiver_assignment(entity)
            local efficiency = get_efficiency(entity.name)

            local can_produce = (entity.name == "ds-energy-small-loader") or
                (entity.surface.platform ~= nil) or
                ((storage.dysonloader[entity.surface.name] or 0) >= relay_needed)

            local power = (can_produce and assigned > 0) and (assigned * power_per_sat * efficiency) or 0
            entity.power_production = power
            entity.electric_buffer_size = math.max(power, 1)
            update_receiver_display(entity, assigned, pool and storage.dysonsphere[pool] or 0, can_produce, relay_needed,
                efficiency, power_per_sat * 60)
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
            text = { "info-message.ds-receiver-efficiency", math.floor(efficiency * 100), format_power(power) },
            scale = 1, color = color, surface = entity.surface,
            target = { entity = entity, offset = { 0, -2.15 } },
            only_in_alt_mode = true, alignment = "center"
        }
    else
        local progress = math.floor(math.min((storage.dysonloader[entity.surface.name] or 0) / relay_needed, 1) * 100)
        storage.generators_text[uid] = rendering.draw_text {
            text = { "info-message.ds-receiver-building" }, scale = 1, color = color,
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
                local pool, assigned = receiver_assignment(entity)
                update_receiver_display(entity, assigned, pool and storage.dysonsphere[pool] or 0, false, required,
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
