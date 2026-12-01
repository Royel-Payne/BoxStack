-- BoxStack: merges partial stacks between two of your characters during a trade.
--
-- When a trade opens, each client tells the other (hidden addon message) which mergeable items it carries in partial
-- stacks. Both work out the same plan: for every item BOTH have a partial stack of, the one carrying fewer gives its
-- partial stacks to the one carrying more (a tie goes to the name that sorts first). A button on the trade window puts
-- this character's share into its side of the trade (6 per trade). You click Trade on both characters as usual.
--
-- Mergeable: stackable, not bound, not a quest item, quality >= minQuality, not a consumable (keepConsumables) and not
-- kept: in Keep.lua or added in game (/boxstack keep or the options page, saved per account). The options page's
-- two switches override Keep.lua's. A kept item is not offered, so it does not
-- move in either direction even when only one character keeps it. It never opens, accepts or cancels a trade.

local _, ns = ...
local PREFIX = "BoxStack"
local MAX_TRADE = 6
local cfg, db

local function Say(msg, ...) print("|cff66ccffBoxStack|r: " .. string.format(msg, ...)) end
local function Short(name) return name and (name:match("^([^%-]+)") or name) or nil end

------------------------------------------------------------------------------------------------------------------------
-- Bags
------------------------------------------------------------------------------------------------------------------------
-- A setting: the value saved from the options page, else Keep.lua's.
local function Setting(key)
    if db and db[key] ~= nil then return db[key] end
    return cfg and cfg[key]
end
ns.Setting = Setting
function ns.SetSetting(key, value) db[key] = value end

local function Mergeable(info)
    if not info or info.isBound or (info.quality or 0) < (Setting("minQuality") or 1) then return false end
    local keep, mine = cfg.keep or {}, db and db.keep or {}
    if keep[info.itemID] or keep[info.itemName or ""] or mine[info.itemID] then return false end
    local max = C_Item.GetItemMaxStackSizeByID(info.itemID)
    if not max or max <= 1 then return false end
    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(info.itemID)
    if classID == 12 then return false end                         -- quest items
    if classID == 0 and Setting("keepConsumables") ~= false then return false end
    return true, max
end

-- { [itemID] = { total, max, slots = { {bag, slot, count}, ... non-full stacks } } } for mergeable items only
local function Scan()
    local items = {}
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local ok, max = Mergeable(info)
            if ok then
                local it = items[info.itemID]
                if not it then it = { total = 0, max = max, slots = {} } items[info.itemID] = it end
                it.total = it.total + info.stackCount
                if info.stackCount < max then it.slots[#it.slots + 1] = { bag, slot, info.stackCount } end
            end
        end
    end
    for id, it in pairs(items) do if #it.slots == 0 then items[id] = nil end end   -- full stacks only: nothing to merge
    return items
end

------------------------------------------------------------------------------------------------------------------------
-- The plan: the same on both clients
------------------------------------------------------------------------------------------------------------------------
-- mine/theirs: { [itemID] = total } of items with a partial stack. Returns the item IDs this character gives.
local function Plan(meName, mine, otherName, theirs)
    local give = {}
    for id, myTotal in pairs(mine) do
        local theirTotal = theirs[id]
        if theirTotal then
            local iGive = myTotal < theirTotal or (myTotal == theirTotal and meName:lower() > otherName:lower())
            if iGive then give[#give + 1] = id end
        end
    end
    table.sort(give)
    return give
end

------------------------------------------------------------------------------------------------------------------------
-- Messages: "I<n>/<of>:id=total,id=total,..." in chunks under 255 characters
------------------------------------------------------------------------------------------------------------------------
local partner, theirs, parts, myItems

local function Send(text)
    local channel = IsInGroup() and "PARTY" or "WHISPER"
    C_ChatInfo.SendAddonMessage(PREFIX, text, channel, channel == "WHISPER" and partner or nil)
end

local function SendInventory()
    local list = {}
    for id, it in pairs(myItems) do list[#list + 1] = id .. "=" .. it.total end
    table.sort(list)
    local chunks, cur = {}, ""
    for _, e in ipairs(list) do
        if #cur + #e + 1 > 230 then chunks[#chunks + 1] = cur cur = "" end
        cur = cur == "" and e or (cur .. "," .. e)
    end
    chunks[#chunks + 1] = cur
    for i, c in ipairs(chunks) do Send(string.format("I%d/%d:%s", i, #chunks, c)) end
end

------------------------------------------------------------------------------------------------------------------------
-- The trade window button
------------------------------------------------------------------------------------------------------------------------
local button, give, waitingSince

local function Planned()
    -- the bag slots to put in: this character's partial stacks of the items it gives, not yet in the trade
    local out = {}
    for _, id in ipairs(give or {}) do
        for _, s in ipairs(myItems[id] and myItems[id].slots or {}) do
            local info = C_Container.GetContainerItemInfo(s[1], s[2])
            if info and info.itemID == id and not info.isLocked then out[#out + 1] = s end
        end
    end
    return out
end

local function Refresh()
    if not button then return end
    if not theirs then
        local waited = waitingSince and (GetTime() - waitingSince) or 0
        button:SetText(waited > 3 and ((Short(partner) or "They") .. " has no BoxStack") or "Partial stacks: waiting…")
        button:Disable()
        return
    end
    local n = #Planned()
    if n == 0 then
        button:SetText(#(give or {}) == 0 and "No partial stacks to give" or "Partial stacks: all in")
        button:Disable()
    else
        button:SetText(string.format("Give %d partial stack%s", math.min(n, MAX_TRADE), n == 1 and "" or "s"))
        button:Enable()
    end
end

local function FreeTradeSlots()
    local free = {}
    for i = 1, MAX_TRADE do
        if not GetTradePlayerItemInfo(i) then free[#free + 1] = i end
    end
    return free
end

local function PutIn()
    if GetCursorInfo() then Say("empty your cursor first.") return end
    local free, planned = FreeTradeSlots(), Planned()
    for i = 1, math.min(#free, #planned) do
        C_Container.PickupContainerItem(planned[i][1], planned[i][2])
        ClickTradeButton(free[i])
        if GetCursorInfo() then ClearCursor() end   -- the slot did not take it: never leave it on the cursor
    end
    if #planned > #free then Say("%d more after this trade: open another one.", #planned - #free) end
    Refresh()
    C_Timer.After(0.2, Refresh)                     -- again once the game has locked the items it took
end

local function MakeButton()
    if button or not TradeFrame then return end
    button = CreateFrame("Button", "BoxStackTradeButton", TradeFrame, "UIPanelButtonTemplate")
    button:SetSize(180, 22)
    button:SetPoint("TOPLEFT", TradeFrame, "BOTTOMLEFT", 6, -2)
    button:SetScript("OnClick", PutIn)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("BoxStack")
        GameTooltip:AddLine("Puts this character's partial stacks of items you both carry into the trade, " ..
            "when the other character has more of them. Click Trade on both to finish.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

------------------------------------------------------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("TRADE_SHOW")
f:RegisterEvent("TRADE_CLOSED")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
f:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        cfg = BoxStackConfig or {}
        BoxStackDB = BoxStackDB or {}
        db = BoxStackDB
        db.keep = db.keep or {}                     -- [itemID] = name, added with /boxstack keep
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    elseif event == "TRADE_SHOW" then
        -- like the mailbox and the auction house do: bags open with the window, and close with it only if it opened them
        if Setting("openBags") ~= false and OpenAllBags and TradeFrame then OpenAllBags(TradeFrame) end
        MakeButton()
        partner, theirs, parts, give = GetUnitName("NPC", true), nil, {}, nil
        myItems = Scan()
        waitingSince = GetTime()
        if button then button:Show() end
        SendInventory()
        Send("Q")                                   -- and ask for theirs, in case it came before our window opened
        Refresh()
        C_Timer.After(3.5, Refresh)
    elseif event == "TRADE_CLOSED" then
        partner, theirs, give = nil, nil, nil
        if CloseAllBags and TradeFrame then CloseAllBags(TradeFrame) end
    elseif event == "TRADE_PLAYER_ITEM_CHANGED" then
        Refresh()
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, _, sender = ...
        if prefix ~= PREFIX or not partner or Short(sender) ~= Short(partner) then return end
        if text == "Q" then
            if myItems then SendInventory() end
            return
        end
        local n, of, body = text:match("^I(%d+)/(%d+):(.*)$")
        if not n then return end
        parts[tonumber(n)] = body
        for i = 1, tonumber(of) do if not parts[i] then return end end
        theirs = {}
        for i = 1, tonumber(of) do
            for id, total in parts[i]:gmatch("(%d+)=(%d+)") do theirs[tonumber(id)] = tonumber(total) end
        end
        local mine = {}
        for id, it in pairs(myItems) do mine[id] = it.total end
        give = Plan(Short(UnitName("player")), mine, Short(partner), theirs)
        Refresh()
    end
end)

-- The keep list, for the slash command and the options page.
function ns.Keep(id, name) db.keep[id] = name or C_Item.GetItemNameByID(id) or tostring(id) end
function ns.Unkeep(id) db.keep[id] = nil end
function ns.InFile(id, name) return cfg.keep and (cfg.keep[id] or (name and cfg.keep[name])) and true or false end
-- { {id, name, fromFile}, ... } sorted by name
function ns.KeptList()
    local list = {}
    for id, name in pairs(db and db.keep or {}) do list[#list + 1] = { id = id, name = name } end
    for k in pairs(cfg and cfg.keep or {}) do
        local id = type(k) == "number" and k or nil
        list[#list + 1] = { id = id, name = id and (C_Item.GetItemNameByID(id) or tostring(id)) or k, fromFile = true }
    end
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
    return list
end

-- Every item in the bags that could be merged (stack, partial or not), for the options page: { {id, name, total} }
function ns.Candidates()
    local byId, list = {}, {}
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if Mergeable(info) then
                local it = byId[info.itemID]
                if not it then
                    it = { id = info.itemID, name = info.itemName or C_Item.GetItemNameByID(info.itemID) or tostring(info.itemID), total = 0 }
                    byId[info.itemID] = it
                    list[#list + 1] = it
                end
                it.total = it.total + info.stackCount
            end
        end
    end
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
    return list
end

-- The item a command names: a link (shift-click), an exact name of something in your bags, or (nothing given) the
-- item under the mouse.
local function ItemFrom(arg)
    local id = arg:match("item:(%d+)")
    if id then return tonumber(id), C_Item.GetItemNameByID(tonumber(id)) or arg:match("%[(.-)%]") end
    if arg ~= "" then
        local want = arg:lower()
        for bag = 0, 4 do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and (info.itemName or ""):lower() == want then return info.itemID, info.itemName end
            end
        end
        return nil, nil, "no \"" .. arg .. "\" in your bags (or shift-click the item into the command)"
    end
    local _, link = GameTooltip:GetItem()
    id = link and link:match("item:(%d+)")
    if id then return tonumber(id), C_Item.GetItemNameByID(tonumber(id)) end
    return nil, nil, "point at an item in your bags, shift-click one into the command, or type its name"
end

ns.ItemFrom = ItemFrom

-- Alt+click an item in your bags: keep it, or (already kept) let it merge again. Alt+left-click on a bag item does
-- nothing in the default UI (Shift links, Ctrl previews, Alt+right-click self-casts and is left alone).
local function ToggleKeep(id)
    local name = C_Item.GetItemNameByID(id) or tostring(id)
    if db.keep[id] then
        ns.Unkeep(id)
        Say("%s can be merged again.", name)
    elseif ns.InFile(id, name) then
        Say("%s is kept by Keep.lua; it has to be taken out there.", name)
    else
        ns.Keep(id, name)
        Say("%s stays with each character now (Alt+click it again to undo).", name)
    end
    if ns.RefreshOptions then ns.RefreshOptions() end
end
if HandleModifiedItemClick and hooksecurefunc then
    hooksecurefunc("HandleModifiedItemClick", function(link, itemLocation)
        if not db or not IsAltKeyDown() or IsShiftKeyDown() or IsControlKeyDown() then return end
        if GetMouseButtonClicked and GetMouseButtonClicked() ~= "LeftButton" then return end
        if not (itemLocation and itemLocation.IsBagAndSlot and itemLocation:IsBagAndSlot()) then return end
        local id = link and link:match("item:(%d+)")
        if id then ToggleKeep(tonumber(id)) end
    end)
end

-- Kept items say so in their tooltip.
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if tooltip ~= GameTooltip or not db then return end
        local id = data and data.id
        if id and (db.keep[id] or ns.InFile(id, C_Item.GetItemNameByID(id))) then
            tooltip:AddLine("BoxStack: kept with each character", 0.4, 0.8, 1)
        end
    end)
end

SLASH_BOXSTACK1, SLASH_BOXSTACK2 = "/boxstack", "/bst"
SlashCmdList.BOXSTACK = function(input)
    local cmd, arg = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "keep" or cmd == "unkeep" then
        local id, name, err = ItemFrom(arg)
        if not id then Say("%s.", err) return end
        if cmd == "keep" then
            ns.Keep(id, name)
            Say("%s stays with each character now (not merged).", name or id)
            if ns.RefreshOptions then ns.RefreshOptions() end
        elseif db.keep[id] then
            ns.Unkeep(id)
            Say("%s can be merged again.", name or id)
            if ns.RefreshOptions then ns.RefreshOptions() end
        elseif ns.InFile(id, name) then
            Say("%s is kept by Keep.lua; it has to be taken out there.", name or id)
        else
            Say("%s was not on the keep list.", name or id)
        end
    elseif cmd == "keeps" then
        local list = {}
        for _, it in ipairs(ns.KeptList()) do list[#list + 1] = it.name .. (it.fromFile and " (Keep.lua)" or "") end
        Say("kept: %s%s.", #list > 0 and table.concat(list, ", ") or "nothing",
            Setting("keepConsumables") ~= false and "; and all food, drink, potions and bandages" or "")
    elseif cmd == "options" or cmd == "config" then
        if ns.OpenOptions then ns.OpenOptions() else Say("the options page needs the game's Settings window.") end
    else
        local n, list = 0, {}
        for id, it in pairs(Scan()) do
            n = n + 1
            if #list < 8 then list[#list + 1] = (C_Item.GetItemNameByID(id) or id) .. " " .. it.total end
        end
        Say("%d mergeable items in partial stacks%s. Open a trade with your other character to merge.", n,
            n > 0 and (": " .. table.concat(list, ", ")) or "")
        Say("Alt+click an item in your bags to keep it with each character (again to undo). " ..
            "/boxstack keep|unkeep [item], keeps, options.")
    end
end
