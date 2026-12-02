-- BoxStack settings page: Options > AddOns > BoxStack, or /bst options.
-- Two switches (consumables, greys), opening the bags with a trade, and your lists: kept and collected items with Remove,
-- beside the items in your bags with Keep / Collect (this window closes the bags, so they are listed here; Alt+click and
-- Ctrl+Alt+click in the bags work too). Items from Keep.lua show but can only be changed in that file.
local _, ns = ...
if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end

local BOX_PAD, ROW, LIST_ROWS = 10, 24, 11

local function tooltip(owner, title, text)
    owner:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    owner:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A boxed section like Auctioneer's: gold title, grey line, then content.
local function section(parent, anchor, title, description, height)
    local heading = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14)
    heading:SetText(title)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -4)
    box:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
    box:SetHeight(height)
    box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                      edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    box:SetBackdropColor(0, 0, 0, 0.3)
    box:SetBackdropBorderColor(0.6, 0.5, 0.3, 0.8)
    local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", box, "TOPLEFT", BOX_PAD + 2, -BOX_PAD)
    text:SetPoint("RIGHT", box, "RIGHT", -BOX_PAD, 0)
    text:SetJustifyH("LEFT")
    text:SetTextColor(0.7, 0.7, 0.7)
    text:SetText(description)
    box.top = BOX_PAD + 14 + 6
    return box
end

local panel = CreateFrame("Frame")
panel:Hide()
local refreshers = {}
local function Refresh() for _, f in ipairs(refreshers) do f() end end
ns.RefreshOptions = function() if panel:IsShown() then Refresh() end end

local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
title:SetText("BoxStack")
local sub = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
sub:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 1)
sub:SetText("merges partial stacks between your characters in a trade   |cff808080/bst options opens this page|r")

-- What merges ------------------------------------------------------------------------------------------------------
local merges = section(panel, title, "What merges",
    "Items both characters carry a partial stack of go to whoever has more. These are never moved:", 2 * ROW + 40)

local function checkbox(box, y, label, help, get, set)
    local check = CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate")
    check:SetSize(26, 26)
    check:SetPoint("TOPLEFT", box, "TOPLEFT", BOX_PAD, -y)
    local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", check, "RIGHT", 4, 1)
    text:SetText(label)
    check:SetHitRectInsets(0, -(text:GetStringWidth() + 8), 0, 0)
    check:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    tooltip(check, label, help)
    refreshers[#refreshers + 1] = function() check:SetChecked(get()) end
end

checkbox(merges, merges.top, "Keep food, drink, potions and bandages with each character",
    "Every character eats, drinks and heals with its own. Untick to merge consumables too.",
    function() return ns.Setting("keepConsumables") ~= false end,
    function(on) ns.SetSetting("keepConsumables", on) end)
checkbox(merges, merges.top + ROW, "Keep grey items with each character",
    "Greys get sold anyway. Untick to merge them too, which frees bag slots until the next vendor.",
    function() return (ns.Setting("minQuality") or 1) >= 1 end,
    function(on) ns.SetSetting("minQuality", on and 1 or 0) end)

-- Trade window ------------------------------------------------------------------------------------------------------
local trade = section(panel, merges, "Trade window", "Any trade, not only with your other character.", ROW + 36)
checkbox(trade, trade.top, "Open your bags when a trade opens",
    "So you can click items into the trade right away. They close with the trade, unless they were open already. Switching it off takes effect after a /reload.",
    function() return ns.Setting("openBags") ~= false end,
    function(on)
        ns.SetSetting("openBags", on)
        if on then ns.HookBags()
        elseif ns.BagsHooked() then print("|cff66ccffBoxStack|r: bags stop opening with trades after a /reload.") end
    end)

-- Keep list: kept items (Remove) beside the items in your bags that could merge (Keep) ---------------------------
local kept = section(panel, trade, "Kept and collected items",
    "Kept: never merged by either character (Alt+click in your bags). Collect: your other character gives you all of " ..
    "it in a trade, e.g. raw fish to your cook (Ctrl+Alt+click; this character only).",
    30 + LIST_ROWS * ROW + 34 + 12)
kept.top = kept.top + 12

-- A scrolling list of rows: icon, name, note, and up to two buttons.
-- left, right: {point on the box, x offset} for the list's left and right edges.
local function List(parent, label, left, right)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOP", parent, "TOP", 0, -(parent.top + 20))
    scroll:SetPoint("BOTTOM", parent, "BOTTOM", 0, BOX_PAD)
    scroll:SetPoint("LEFT", parent, left[1], left[2], 0)
    scroll:SetPoint("RIGHT", parent, right[1], right[2], 0)
    local heading = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    heading:SetPoint("BOTTOMLEFT", scroll, "TOPLEFT", 4, 4)
    heading:SetText(label)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(260, 1)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(_, w) content:SetWidth(w) end)
    local empty = parent:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("TOPLEFT", scroll, "TOPLEFT", 6, -4)
    local rows = {}
    local function Row(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Frame", nil, content)
        r:SetHeight(ROW)
        r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW)
        r:SetPoint("RIGHT", content, "RIGHT", 0, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", r, "LEFT", 4, 0)
        r.buttons = {}
        for b = 1, 2 do
            local btn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
            btn:SetSize(58, 20)
            btn:SetPoint("RIGHT", r, "RIGHT", -2 - (b - 1) * 60, 0)
            r.buttons[b] = btn
        end
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.name:SetPoint("RIGHT", r.buttons[2], "LEFT", -34, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.note = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.note:SetPoint("RIGHT", r.buttons[2], "LEFT", -4, 0)
        rows[i] = r
        return r
    end
    -- items: { {id, name, note, buttons = { [column] = {text, onClick} }} }, column 1 is the rightmost: each kind of
    -- button stays in its own column, and a column with nothing to do on that row is left empty
    return function(items, emptyText)
        for i, it in ipairs(items) do
            local r = Row(i)
            r.icon:SetTexture(it.id and C_Item.GetItemIconByID(it.id) or 134400)
            r.name:SetText(it.name)
            r.note:SetText(it.note or "")
            for b, btn in ipairs(r.buttons) do
                local spec = it.buttons and it.buttons[b]   -- by column, may have gaps
                if spec then
                    btn:SetText(spec[1])
                    btn:SetScript("OnClick", spec[2])
                    btn:Show()
                else
                    btn:Hide()
                end
            end
            r:Show()
        end
        for i = #items + 1, #rows do rows[i]:Hide() end
        content:SetHeight(math.max(1, #items * ROW))
        empty:SetText(emptyText)
        if #items == 0 then empty:Show() else empty:Hide() end
    end
end

-- each list takes half the box; the scroll bars sit right of each list
local showKept = List(kept, "Your lists", { "LEFT", BOX_PAD }, { "CENTER", -30 })
local showBags = List(kept, "In your bags", { "CENTER", 10 }, { "RIGHT", -BOX_PAD - 22 })
-- a thin line between the two lists
do
    local mid = kept:CreateTexture(nil, "ARTWORK")
    mid:SetColorTexture(0.6, 0.5, 0.3, 0.4)
    mid:SetWidth(1)
    mid:SetPoint("TOP", kept, "TOP", 0, -(kept.top + 2))
    mid:SetPoint("BOTTOM", kept, "BOTTOM", 0, BOX_PAD)
end

refreshers[#refreshers + 1] = function()
    local items = {}
    for _, it in ipairs(ns.KeptList()) do
        items[#items + 1] = { id = it.id, name = it.name, note = it.fromFile and "kept, Keep.lua" or "kept",
                              buttons = not it.fromFile and { { "Remove", function() ns.Unkeep(it.id) Refresh() end } } or nil }
    end
    for _, it in ipairs(ns.CollectList()) do
        items[#items + 1] = { id = it.id, name = it.name, note = "collect",
                              buttons = { { "Remove", function() ns.Uncollect(it.id) Refresh() end } } }
    end
    showKept(items, "Nothing kept or collected yet.")
    local bags = {}
    for _, it in ipairs(ns.Candidates()) do
        local buttons, any = {}, false
        if it.collectable and not ns.Collects(it.id) then         -- right column: Collect
            buttons[1] = { "Collect", function() ns.Collect(it.id, it.name) Refresh() end }
            any = true
        end
        if it.merges then                                         -- left column: Keep
            buttons[2] = { "Keep", function() ns.Keep(it.id, it.name) Refresh() end }
            any = true
        end
        if any then bags[#bags + 1] = { id = it.id, name = it.name, note = "x" .. it.total, buttons = buttons } end
    end
    showBags(bags, "Nothing in your bags to keep or collect.")
end

panel.OnRefresh = Refresh
panel.OnDefault = function()
    ns.SetSetting("keepConsumables", nil)
    ns.SetSetting("minQuality", nil)
    ns.SetSetting("openBags", nil)
    Refresh()
end
panel:SetScript("OnShow", Refresh)

local category = Settings.RegisterCanvasLayoutCategory(panel, "BoxStack")
Settings.RegisterAddOnCategory(category)
ns.OpenOptions = function() Settings.OpenToCategory(category:GetID()) end
