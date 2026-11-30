-- Text lookup. English strings are their own keys; a translation file only has to
-- assign ns.locales[<locale>][<english>] = <translation>.
local _, ns = ...

ns.locales = {}

ns.L = setmetatable({}, {
    __index = function(_, english)
        local locale = GetLocale and GetLocale() or "enUS"
        local strings = ns.locales[locale]
        return strings and strings[english] or english
    end,
})
