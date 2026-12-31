import QtQuick
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "bitcuboTabs"

    SliderSetting {
        settingKey: "wideColumnPercent"
        label: I18n.trFor("bitcuboTabs", "Wide column width")
        description: I18n.trFor("bitcuboTabs", "Intermediate column width used by the tab button. Does not change niri's default 50% column width.")
        defaultValue: 65
        minimum: 55
        maximum: 90
        unit: "%"
        startIcon: "view_column"
        endIcon: "open_in_full"
    }
}
