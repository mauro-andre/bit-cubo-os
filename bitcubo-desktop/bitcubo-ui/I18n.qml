pragma Singleton

import QtQuick
import "i18n/I18nCatalog.js" as Catalog

// i18n do Bit Cubo: fonte em inglês (en_US), tradução pt_BR, fallback inglês.
// O shell define `locale` (resolvido de Config.language + locale do sistema).
QtObject {
    id: root

    property string locale: "en_US"
    readonly property string language: root.locale === "pt_BR" ? "pt_BR" : "en_US"

    function tr(key) {
        var dict = Catalog.catalogs[root.language] || ({});
        var en = Catalog.catalogs["en_US"] || ({});
        var value = dict[key];
        if (value === undefined)
            value = en[key];
        if (value === undefined)
            value = String(key);
        for (var i = 1; i < arguments.length; i++)
            value = value.replace("%" + i, String(arguments[i]));
        return value;
    }

    function formatCompactDate(d) {
        var info = Catalog.date[root.language] || Catalog.date["en_US"];
        var days = info.daysShort || Catalog.date["en_US"].daysShort;
        var months = info.monthsShort || Catalog.date["en_US"].monthsShort;
        var day = days[d.getDay()] || "";
        var month = months[d.getMonth()] || "";
        var s = day + ", " + String(d.getDate()).padStart(2, "0") + " " + month;
        return s.length > 0 ? s.charAt(0).toUpperCase() + s.slice(1) : s;
    }
}
