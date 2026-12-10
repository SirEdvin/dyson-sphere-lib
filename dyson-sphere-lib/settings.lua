data:extend({
    -- 是否显示戴森球消息（每用户）
    {
        type = "bool-setting",
        name = "ds-show-messages-dyson",
        setting_type = "runtime-per-user",
        default_value = true
    },
    -- 是否显示中继器消息（每用户）
    {
        type = "bool-setting",
        name = "ds-show-messages-planet",
        setting_type = "runtime-per-user",
        default_value = true
    },
    -- 每个戴森球部件提供的功率（单位：瓦，运行时全局）
    {
        type = "int-setting",
        name = "ds-satellite-power",
        setting_type = "runtime-global",
        default_value = 12,
        minimum_value = 1,
        maximum_value = 10000
    },
    -- 每个行星需要的中继器数量（运行时全局）
    {
        type = "int-setting",
        name = "ds-relay-required",
        setting_type = "runtime-global",
        default_value = 100,
        minimum_value = 1,
        maximum_value = 100000
    }
})
