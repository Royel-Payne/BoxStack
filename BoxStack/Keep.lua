-- What BoxStack never moves between characters. The same file is used on both, so both agree.
BoxStackConfig = {
    -- Food, drink, potions, bandages, scrolls...: every character uses its own.
    keepConsumables = true,
    -- Grey items get sold anyway: only white (1) and better are merged.
    minQuality = 1,
    -- Open your bags when a trade window opens (and close them with it, if the trade opened them).
    openBags = true,
    -- Items to always leave where they are, by item ID or exact name:
    keep = {
        -- [2589] = true,            -- Linen Cloth
        -- ["Light Feather"] = true,
    },
}
