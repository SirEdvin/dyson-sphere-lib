local RECEIVER_SET = {
    ["ds-energy-small-loader"] = true,
    ["ds-energy-loader-mk1"] = true,
    ["ds-energy-loader-mk2"] = true,
    ["ds-energy-loader-mk3"] = true,
}

local function get_uid() return storage.receiver_gui_entity end
local function get_max() return storage.receiver_gui_max end

local function get_total_assigned()
    local total = 0
    for uid, count in pairs(storage.receiver_satellites or {}) do
        local entity = storage.generators[uid]
        if entity and entity.valid then
            total = total + count
        else
            storage.receiver_satellites[uid] = nil
        end
    end
    return total
end

local function calc_max_available(uid)
    local total = storage.dysonsphere or 0
    local assigned = get_total_assigned()
    local old = storage.receiver_satellites[uid] or 0
    return math.max(0, total - assigned + old)
end

local function find_child(element, name)
    if not element or not element.valid then return nil end
    if element.name == name then return element end
    for _, child in pairs(element.children or {}) do
        local found = find_child(child, name)
        if found then return found end
    end
    return nil
end

local function refresh_power_label(frame, entity, count)
    local label = find_child(frame, "ds_est_power_label")
    if label and label.valid then
        local efficiency = get_efficiency(entity.name)
        local power = settings.global["ds-satellite-power"].value * 1000000
        label.caption = { "gui.ds-receiver-gui-power", format_power(count * power * efficiency) }
    end
end

function open_receiver_gui(player, entity)
    if not (player and player.valid and entity and entity.valid) then return end
    close_receiver_gui(player)

    local uid = entity.unit_number
    local assigned = storage.receiver_satellites[uid] or 0
    local max_avail = calc_max_available(uid)
    local efficiency = get_efficiency(entity.name)
    local power_per_sat = settings.global["ds-satellite-power"].value * 1000000

    get_uid()[player.index] = uid
    get_max()[player.index] = max_avail

    local frame = player.gui.screen.add({
        type = "frame",
        name = "ds_receiver_gui",
        caption = { "gui.ds-receiver-gui-title" },
        direction = "vertical"
    })
    frame.auto_center = true

    local tbl = frame.add({ type = "table", column_count = 2, style = "bordered_table" })
    tbl.add({ type = "label", caption = { "gui.ds-receiver-gui-entity-label" }, style = "bold_label" })
    tbl.add({ type = "label", caption = { "entity-name." .. entity.name } })
    tbl.add({ type = "label", caption = { "gui.ds-receiver-gui-efficiency-label" }, style = "bold_label" })
    tbl.add({ type = "label", caption = { "gui.ds-receiver-gui-efficiency-value", math.floor(efficiency * 100) } })
    tbl.add({ type = "label", caption = { "gui.ds-receiver-gui-total-sats-label" }, style = "bold_label" })
    tbl.add({ type = "label", name = "ds_total_sats_label", caption = tostring(storage.dysonsphere or 0) })
    tbl.add({ type = "label", caption = { "gui.ds-receiver-gui-available-label" }, style = "bold_label" })
    tbl.add({ type = "label", name = "ds_available_label", caption = tostring(max_avail) })

    frame.add({ type = "label", caption = { "gui.ds-receiver-gui-assigned-label" }, style = "bold_label" })

    local slider_flow = frame.add({ type = "flow", name = "ds_assign_flow", direction = "horizontal" })
    local safe_val = math.min(assigned, max_avail)

    if max_avail > 0 then
        slider_flow.add({
            type = "slider",
            name = "ds_satellite_slider",
            minimum_value = 0,
            maximum_value = max_avail,
            value = safe_val,
            value_step = 1,
            discrete_slider = true
        })
    else
        slider_flow.add({
            type = "slider",
            name = "ds_satellite_slider",
            minimum_value = 0,
            maximum_value = 1,
            value = 0,
            value_step = 1,
            discrete_slider = true,
            enabled = false
        })
    end
    slider_flow.add({
        type = "textfield",
        name = "ds_satellite_count",
        numeric = true,
        allow_negative = false,
        text = tostring(safe_val),
        style = "short_number_textfield"
    })

    frame.add({
        type = "label",
        name = "ds_est_power_label",
        caption = { "gui.ds-receiver-gui-power", format_power(safe_val * power_per_sat * efficiency) },
        style = "bold_label"
    })

    local btn_flow = frame.add({ type = "flow", direction = "horizontal" })
    btn_flow.style.horizontal_spacing = 8
    btn_flow.add({ type = "button", name = "ds_receiver_confirm", caption = { "gui.ds-receiver-gui-confirm" } })
    btn_flow.add({ type = "button", name = "ds_receiver_close", caption = { "gui.ds-receiver-gui-close" } })

    player.opened = frame
end

function close_receiver_gui(player)
    local frame = player.gui.screen["ds_receiver_gui"]
    if frame and frame.valid then frame.destroy() end
    if get_uid() then get_uid()[player.index] = nil end
    if get_max() then get_max()[player.index] = nil end
end

function apply_receiver_assignment(player)
    local uid = get_uid() and get_uid()[player.index]
    if not uid then
        close_receiver_gui(player); return
    end

    local entity = storage.generators[uid]
    if not (entity and entity.valid) then
        close_receiver_gui(player); return
    end

    local frame = player.gui.screen["ds_receiver_gui"]
    if not (frame and frame.valid) then return end

    local slider = frame["ds_assign_flow"] and frame["ds_assign_flow"]["ds_satellite_slider"]
    local new_count = slider and slider.valid and math.floor(slider.slider_value) or 0
    new_count = math.min(new_count, calc_max_available(uid))

    storage.receiver_satellites[uid] = new_count
    change_output()
    close_receiver_gui(player)
    player.print({ "info-message.ds-receiver-assigned", new_count })
end

function on_receiver_click_handler(event)
    local player = game.players[event.player_index]
    local selected = player.selected
    if selected and selected.valid and RECEIVER_SET[selected.name] then
        open_receiver_gui(player, selected)
    end
end

function on_gui_closed_handler(event)
    local elem = event.element
    if elem and elem.valid and elem.name == "ds_receiver_gui" then
        close_receiver_gui(game.players[event.player_index])
    end
end

function on_gui_click_handler(event)
    local elem = event.element
    if not (elem and elem.valid) then return end
    local player = game.players[event.player_index]
    if elem.name == "ds_receiver_close" then
        close_receiver_gui(player)
    elseif elem.name == "ds_receiver_confirm" then
        apply_receiver_assignment(player)
    end
end

function on_gui_value_changed_handler(event)
    local elem = event.element
    if not (elem and elem.valid and elem.name == "ds_satellite_slider") then return end

    local player = game.players[event.player_index]
    local frame = player.gui.screen["ds_receiver_gui"]
    if not (frame and frame.valid) then return end

    local count = math.floor(elem.slider_value)
    local assign_flow = frame["ds_assign_flow"]
    if assign_flow and assign_flow["ds_satellite_count"] and assign_flow["ds_satellite_count"].valid then
        assign_flow["ds_satellite_count"].text = tostring(count)
    end

    local uid = get_uid() and get_uid()[player.index]
    if uid then
        local entity = storage.generators[uid]
        if entity and entity.valid then refresh_power_label(frame, entity, count) end
    end
end

function on_gui_text_changed_handler(event)
    local elem = event.element
    if not (elem and elem.valid and elem.name == "ds_satellite_count") then return end

    local player = game.players[event.player_index]
    local frame = player.gui.screen["ds_receiver_gui"]
    if not (frame and frame.valid) then return end

    local max_val = (get_max() and get_max()[player.index]) or 0
    local count = math.max(0, math.min(tonumber(elem.text) or 0, max_val))

    local assign_flow = frame["ds_assign_flow"]
    if assign_flow and assign_flow["ds_satellite_slider"] and assign_flow["ds_satellite_slider"].valid then
        assign_flow["ds_satellite_slider"].slider_value = count
    end

    local uid = get_uid() and get_uid()[player.index]
    if uid then
        local entity = storage.generators[uid]
        if entity and entity.valid then refresh_power_label(frame, entity, count) end
    end
end
