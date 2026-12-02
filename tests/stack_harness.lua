-- Runs BoxStack on two simulated clients that trade with each other.  Usage: luajit tests/stack_harness.lua
local ITEMS = {   -- id = {name, max stack, classID, quality}
    [2589] = { "Linen Cloth", 20, 7, 1 },
    [765]  = { "Silverleaf", 20, 7, 1 },
    [2287] = { "Haunch of Meat", 20, 0, 1 },     -- consumable: stays
    [4865] = { "Ruined Pelt", 10, 15, 0 },       -- grey: stays
    [2770] = { "Copper Ore", 20, 7, 1 },
    [3164] = { "Discolored Worg Heart", 20, 12, 1 }, -- quest item: stays
    [6948] = { "Hearthstone", 1, 15, 1 },
    [2318] = { "Light Leather", 20, 7, 1 },
    [6291] = { "Raw Brilliant Smallfish", 20, 0, 1 },  -- food (consumable), but can be collected
    [6303] = { "Raw Slitherskin Mackerel", 20, 0, 1 },
}

local bus = {}          -- messages in flight: {to, prefix, text, sender}

local function client(name, other, bags, keep)
    local env = setmetatable({}, { __index = _G })
    local frames, printed, cursor = {}, {}, nil
    local trade = {}     -- trade slot -> {bag, slot}
    env.print = function(s) printed[#printed + 1] = s end
    env.UnitName = function() return name end
    env.GetUnitName = function(unit) if unit == "NPC" then return other end end
    env.IsInGroup = function() return true end
    env.GetTime = function() return 0 end
    env.C_Timer = { After = function() end }
    env.C_ChatInfo = {
        RegisterAddonMessagePrefix = function() end,
        SendAddonMessage = function(prefix, text) bus[#bus + 1] = { to = other, prefix = prefix, text = text, sender = name .. "-Realm" } end,
    }
    env.C_Item = {
        GetItemMaxStackSizeByID = function(id) return ITEMS[id][2] end,
        GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, ITEMS[id][3] end,
        GetItemNameByID = function(id) return ITEMS[id][1] end,
    }
    local function locked(b, s) for _, t in pairs(trade) do if t[1] == b and t[2] == s then return true end end end
    env.C_Container = {
        GetContainerNumSlots = function(bag) return bags[bag] and 16 or 0 end,
        GetContainerItemInfo = function(bag, slot)
            local it = bags[bag] and bags[bag][slot]
            if not it then return nil end
            local d = ITEMS[it[1]]
            return { itemID = it[1], stackCount = it[2], quality = d[4], isBound = it[3] or false, itemName = d[1],
                     isLocked = locked(bag, slot) or false }
        end,
        PickupContainerItem = function(bag, slot) cursor = { bag, slot } end,
    }
    env.GetCursorInfo = function() if cursor then return "item" end end
    env.ClearCursor = function() cursor = nil end
    env.ClickTradeButton = function(i) if cursor and not trade[i] then trade[i] = cursor cursor = nil end end
    env.GetTradePlayerItemInfo = function(i) if trade[i] then return "x" end end
    env.TradeFrame = { hooks = {} }
    function env.TradeFrame:HookScript(k, fn) self.hooks[k] = self.hooks[k] or {} table.insert(self.hooks[k], fn) end
    env.bagCalls = {}
    env.OpenAllBags = function(frame) env.bagCalls[#env.bagCalls + 1] = { "open", frame } end
    env.CloseAllBags = function(frame) env.bagCalls[#env.bagCalls + 1] = { "close", frame } end
    env.GameTooltip = { SetOwner = function() end, AddLine = function() end, Show = function() end, Hide = function() end,
                        GetItem = function() if env.hover then return ITEMS[env.hover][1], "|Hitem:" .. env.hover .. "::|h" end end }
    env.CreateFrame = function(kind, name)
        local f = { events = {}, scripts = {}, text = "", enabled = true }
        function f:RegisterEvent(e) self.events[e] = true end
        function f:SetScript(k, fn) self.scripts[k] = fn end
        function f:SetSize() end
        function f:SetPoint() end
        function f:SetText(t) self.text = t end
        function f:Enable() self.enabled = true end
        function f:Disable() self.enabled = false end
        function f:Show() end
        function f:Click() if self.enabled then self.scripts.OnClick(self) end end
        frames[#frames + 1] = f
        return f
    end
    env.SlashCmdList = {}
    local ns = {}
    local chunk = assert(loadfile("BoxStack/Keep.lua"))
    setfenv(chunk, env)("BoxStack", ns)
    if keep then env.BoxStackConfig.keep = keep end
    chunk = assert(loadfile("BoxStack/BoxStack.lua"))
    setfenv(chunk, env)("BoxStack", ns)
    env.ns = ns
    local c = { name = name, env = env, frames = frames, trade = trade, printed = printed }
    function c.fire(e, ...) frames[1].scripts.OnEvent(frames[1], e, ...) end
    function c.button() return frames[2] end
    function c.given()
        local out = {}
        for _, t in pairs(trade) do local it = bags[t[1]][t[2]] out[#out + 1] = ITEMS[it[1]][1] .. " " .. it[2] end
        table.sort(out)
        return table.concat(out, ", ")
    end
    return c
end

local function deliver(clients)
    while #bus > 0 do
        local m = table.remove(bus, 1)
        clients[m.to].fire("CHAT_MSG_ADDON", m.prefix, m.text, "PARTY", m.sender)
    end
end

-- Arden: more cloth, less silverleaf; Brisa the opposite. Both have partial copper (a tie).
local arden = client("Arden", "Brisa", {
    [0] = { { 2589, 20 }, { 2589, 12 }, { 765, 3 }, { 2287, 5 }, { 4865, 2 }, { 2770, 7 }, { 3164, 1 }, { 6948, 1 }, { 2318, 4, true } },
})
local brisa = client("Brisa", "Arden", {
    [0] = { { 2589, 6 }, { 765, 11 }, { 2287, 9 }, { 4865, 4 }, { 2770, 7 }, { 3164, 2 }, { 2318, 3 } },
})
local all = { Arden = arden, Brisa = brisa }
for _, c in pairs(all) do c.fire("PLAYER_LOGIN") end

-- Brisa's window opens first and her message arrives before Arden's window exists: the Q request recovers it
brisa.fire("TRADE_SHOW")
deliver(all)
arden.fire("TRADE_SHOW")
deliver(all)

assert(arden.button().enabled and brisa.button().enabled, "both have something to give")
arden.button():Click()
brisa.button():Click()
-- cloth: Arden 32 > Brisa 6 -> Brisa gives her 6. Silverleaf: Brisa 11 > Arden 3 -> Arden gives 3.
-- copper 7 = 7: the name sorting first (Arden) receives -> Brisa gives. Leather: Arden's is bound -> not mergeable.
-- meat (consumable), pelts (grey), quest item, hearthstone (no stack): never.
assert(arden.given() == "Silverleaf 3", "Arden gives: " .. arden.given())
assert(brisa.given() == "Copper Ore 7, Linen Cloth 6", "Brisa gives: " .. brisa.given())
assert(not arden.button().enabled and arden.button().text == "Partial stacks: all in", arden.button().text)

-- keep list: Brisa never gives copper
bus = {}
local d2 = client("Brisa", "Arden", { [0] = { { 2589, 6 }, { 2770, 7 } } }, { ["Copper Ore"] = true })
local a2 = client("Arden", "Brisa", { [0] = { { 2589, 12 }, { 2770, 7 } } })
local all2 = { Arden = a2, Brisa = d2 }
for _, c in pairs(all2) do c.fire("PLAYER_LOGIN") c.fire("TRADE_SHOW") end
deliver(all2)
d2.button():Click()
assert(d2.given() == "Linen Cloth 6", "keep list: " .. d2.given())
assert(a2.button().text == "No partial stacks to give", a2.button().text)

-- no BoxStack on the other side: the button says so and stays off
bus = {}
local lone = client("Arden", "Stranger", { [0] = { { 2589, 12 } } })
lone.fire("PLAYER_LOGIN")
lone.fire("TRADE_SHOW")
bus = {}
assert(not lone.button().enabled, "waits")

-- more than 6: the first six go in, the rest wait for the next trade
bus = {}
local many = {}
for i = 1, 8 do many[i] = { 2589, i } end
local a3 = client("Arden", "Brisa", { [0] = { { 2589, 20 }, { 2589, 20 }, { 2589, 20 } } })
local d3 = client("Brisa", "Arden", { [0] = many })
local all3 = { Arden = a3, Brisa = d3 }
for _, c in pairs(all3) do c.fire("PLAYER_LOGIN") c.fire("TRADE_SHOW") end
deliver(all3)
-- Arden has only full stacks of cloth, so he sent nothing to merge into: Brisa keeps hers
assert(d3.button().text == "No partial stacks to give", d3.button().text)
bus = {}
local a4 = client("Arden", "Brisa", { [0] = { { 2589, 20 }, { 2589, 19 } } })
local d4 = client("Brisa", "Arden", { [0] = many })
local all4 = { Arden = a4, Brisa = d4 }
for _, c in pairs(all4) do c.fire("PLAYER_LOGIN") c.fire("TRADE_SHOW") end
deliver(all4)
assert(d4.button().text == "Give 6 partial stacks", d4.button().text)
d4.button():Click()
local n = 0 for _ in pairs(d4.trade) do n = n + 1 end
assert(n == 6, "six in")
assert(d4.printed[#d4.printed]:find("2 more after this trade"), d4.printed[#d4.printed] or "no message")

-- in-game keep list: by name, by link, by the item under the mouse; kept on one side stops the merge both ways
bus = {}
local d5 = client("Brisa", "Arden", { [0] = { { 2589, 6 }, { 765, 2 }, { 2770, 3 } } })
local a5 = client("Arden", "Brisa", { [0] = { { 2589, 12 }, { 765, 9 }, { 2770, 9 } } })
local all5 = { Arden = a5, Brisa = d5 }
for _, c in pairs(all5) do c.fire("PLAYER_LOGIN") end
d5.env.SlashCmdList.BOXSTACK("keep silverleaf")
d5.env.SlashCmdList.BOXSTACK("keep |cffffffff|Hitem:2589::::|h[Linen Cloth]|h|r")
a5.env.hover = 2770
a5.env.SlashCmdList.BOXSTACK("keep")                     -- Arden keeps copper: Brisa must not give hers either
assert(d5.env.BoxStackDB.keep[765] == "Silverleaf" and d5.env.BoxStackDB.keep[2589] == "Linen Cloth", "kept on Brisa")
assert(a5.env.BoxStackDB.keep[2770] == "Copper Ore", "kept under the mouse")
for _, c in pairs(all5) do c.fire("TRADE_SHOW") end
deliver(all5)
assert(d5.button().text == "No partial stacks to give", d5.button().text)
d5.env.SlashCmdList.BOXSTACK("unkeep Linen Cloth")
for _, c in pairs(all5) do c.fire("TRADE_CLOSED") c.fire("TRADE_SHOW") end
deliver(all5)
d5.button():Click()
assert(d5.given() == "Linen Cloth 6", "unkeep: " .. d5.given())
d5.env.SlashCmdList.BOXSTACK("keep Nonsense Item")
assert(d5.printed[#d5.printed]:find("no \"Nonsense Item\" in your bags"), d5.printed[#d5.printed])

-- Alt+click on a bag item toggles keep; other clicks and right-clicks do nothing
do
    local env = d5.env
    local hooked
    env.HandleModifiedItemClick = function() end
    env.hooksecurefunc = function(name, fn) if name == "HandleModifiedItemClick" then hooked = fn end end
    env.IsAltKeyDown, env.IsShiftKeyDown, env.IsControlKeyDown = function() return env.alt end, function() return false end, function() return false end
    env.GetMouseButtonClicked = function() return env.mouse end
    local tipHook
    env.Enum = { TooltipDataType = { Item = 0 } }
    env.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) tipHook = fn end }
    local tipLines = {}
    env.GameTooltip.AddLine = function(_, t) tipLines[#tipLines + 1] = t end
    local chunk = assert(loadfile("BoxStack/BoxStack.lua"))
    setfenv(chunk, env)("BoxStack", env.ns)
    local f = d5.frames[#d5.frames]                      -- the reloaded addon's event frame
    f.scripts.OnEvent(f, "PLAYER_LOGIN")
    assert(hooked and tipHook, "hooks installed")
    local bagLoc = { IsBagAndSlot = function() return true end }
    local link = "|cffffffff|Hitem:2770::|h[Copper Ore]|h|r"
    env.alt, env.mouse = true, "RightButton"
    hooked(link, bagLoc)
    assert(not env.BoxStackDB.keep[2770], "alt+right-click ignored")
    env.alt, env.mouse = false, "LeftButton"
    hooked(link, bagLoc)
    assert(not env.BoxStackDB.keep[2770], "plain click ignored")
    env.alt = true
    hooked(link, { IsBagAndSlot = function() return false end })
    assert(not env.BoxStackDB.keep[2770], "not a bag item: ignored")
    hooked(link, bagLoc)
    assert(env.BoxStackDB.keep[2770] == "Copper Ore", "alt+click keeps")
    tipHook(env.GameTooltip, { id = 2770 })
    assert(tipLines[#tipLines] == "BoxStack: kept with each character", "tooltip says kept")
    hooked(link, bagLoc)
    assert(not env.BoxStackDB.keep[2770], "alt+click again un-keeps")
    env.HandleModifiedItemClick, env.hooksecurefunc, env.TooltipDataProcessor = nil, nil, nil
end

-- the options page: builds, lists the keep list, adds, removes, and its switches change what merges
do
    local function any() -- a stand-in for any frame, texture or font string: every method exists
        local o = { shown = false, scripts = {}, text = "", checked = false, focus = false }
        return setmetatable(o, { __index = function(t, k)
            if k == "SetScript" then return function(self, n, fn) self.scripts[n] = fn end end
            if k == "HookScript" then return function(self, n, fn) self.scripts[n] = fn end end
            if k == "SetText" then return function(self, v) self.text = v end end
            if k == "GetText" then return function(self) return self.text end end
            if k == "SetChecked" then return function(self, v) self.checked = v end end
            if k == "GetChecked" then return function(self) return self.checked end end
            if k == "IsShown" then return function(self) return self.shown end end
            if k == "Show" then return function(self) self.shown = true end end
            if k == "Hide" then return function(self) self.shown = false end end
            if k == "HasFocus" then return function(self) return self.focus end end
            if k == "GetStringWidth" then return function() return 100 end end
            if k:match("^Create") then return function() return any() end end
            return function() end
        end })
    end
    local made = {}
    local env = d5.env
    env.CreateFrame = function(kind, name, parent, template) local f = any() f.kind, f.template, f.parent = kind, template, parent made[#made + 1] = f return f end
    local category = { GetID = function() return 7 end }
    local opened
    env.Settings = { RegisterCanvasLayoutCategory = function(p) env.panel = p return category end,
                     RegisterAddOnCategory = function() end, OpenToCategory = function(id) opened = id end }
    env.ChatFrameUtil = { InsertLink = function() return false end }
    env.hooksecurefunc = function(t, k, fn) local orig = t[k] t[k] = function(...) local r = orig(...) fn(...) return r end end
    env.C_Item.GetItemIconByID = function() return 1 end
    local chunk = assert(loadfile("BoxStack/Options.lua"))
    setfenv(chunk, env)("BoxStack", env.ns)
    env.SlashCmdList.BOXSTACK("options")
    assert(opened == 7, "/bst options opens the page")
    env.panel:Show()
    env.panel.scripts.OnShow()
    local checks = {}
    for _, f in ipairs(made) do if f.kind == "CheckButton" then checks[#checks + 1] = f end end
    assert(#checks == 3 and checks[1].checked and checks[2].checked and checks[3].checked, "switches show the defaults")
    local function buttons(label)
        local out = {}
        for _, f in ipairs(made) do
            -- visible like in the game: shown itself and its row shown
            if f.kind == "Button" and f.text == label and f.shown and (not f.parent or f.parent.shown) then out[#out + 1] = f end
        end
        return out
    end
    for k in pairs(env.BoxStackDB.keep) do env.BoxStackDB.keep[k] = nil end
    env.panel.scripts.OnShow()
    -- Brisa's bags: Linen Cloth 6, Silverleaf 2, Copper Ore 3: three could merge, nothing kept
    assert(#buttons("Keep") == 3 and #buttons("Remove") == 0, "bag list: " .. #buttons("Keep") .. " keep buttons")
    buttons("Keep")[1].scripts.OnClick()                      -- sorted by name: Copper Ore
    assert(env.BoxStackDB.keep[2770] == "Copper Ore", "Keep from the bag list")
    assert(#buttons("Keep") == 2 and #buttons("Remove") == 1, "moved to the kept list")
    buttons("Remove")[1].scripts.OnClick()
    assert(not env.BoxStackDB.keep[2770] and #buttons("Keep") == 3, "Remove puts it back")
    assert(#buttons("Collect") == 3, "Collect buttons: " .. #buttons("Collect"))
    buttons("Collect")[1].scripts.OnClick()                   -- Copper Ore
    assert(env.BoxStackCharDB.collect[2770], "Collect from the bag list")
    assert(#buttons("Collect") == 2 and #buttons("Remove") == 1 and #buttons("Keep") == 3, "listed as collected")
    buttons("Remove")[1].scripts.OnClick()
    assert(not env.BoxStackCharDB.collect[2770] and #buttons("Collect") == 3, "Remove stops collecting")
    -- untick consumables: food now merges
    checks[1].checked = false
    checks[1].scripts.OnClick(checks[1])
    assert(env.ns.Setting("keepConsumables") == false, "switch saved")
    panel = env.panel
    panel.OnDefault()
    assert(env.ns.Setting("keepConsumables") == true, "defaults back to Keep.lua")
end

-- collecting: Brisa cooks, so she collects raw fish; Arden gives every stack of it, full ones too
do
    bus = {}
    local a = client("Arden", "Brisa", { [0] = { { 6291, 20 }, { 6291, 7 }, { 6303, 3 }, { 2589, 4 }, { 6291, 2, true } } })
    local b = client("Brisa", "Arden", { [0] = { { 6291, 5 }, { 2589, 12 } } })
    local both = { Arden = a, Brisa = b }
    for _, c in pairs(both) do c.fire("PLAYER_LOGIN") end
    b.env.SlashCmdList.BOXSTACK("collect Raw Brilliant Smallfish")
    assert(b.env.BoxStackCharDB.collect[6291] == "Raw Brilliant Smallfish", "collect saved per character")
    for _, c in pairs(both) do c.fire("TRADE_SHOW") end
    deliver(both)
    assert(a.button().text == "Give 3 stacks to Brisa", a.button().text)
    a.button():Click()
    -- the bound fish stays; the mackerel is not collected; cloth merges as usual (Arden has less)
    assert(a.given() == "Linen Cloth 4, Raw Brilliant Smallfish 20, Raw Brilliant Smallfish 7", "Arden gives: " .. a.given())
    assert(b.button().text == "No partial stacks to give", "Brisa never gives what she collects: " .. b.button().text)
    assert(a.button().text == "All in", a.button().text)

    -- both collect it: nobody gives it, and it does not merge either
    a.env.SlashCmdList.BOXSTACK("collect Raw Brilliant Smallfish")
    for _, c in pairs(both) do c.trade = nil end
    local a2 = client("Arden", "Brisa", { [0] = { { 6291, 7 } } })
    local b2 = client("Brisa", "Arden", { [0] = { { 6291, 5 } } })
    local both2 = { Arden = a2, Brisa = b2 }
    bus = {}
    for _, c in pairs(both2) do c.fire("PLAYER_LOGIN") c.env.BoxStackCharDB.collect[6291] = "x" c.env.ns.SetSetting("keepConsumables", false) end
    for _, c in pairs(both2) do c.fire("TRADE_SHOW") end
    deliver(both2)
    assert(a2.button().text == "No partial stacks to give" and b2.button().text == "No partial stacks to give",
        a2.button().text .. " / " .. b2.button().text)

    -- the giver keeps it: kept wins
    bus = {}
    local a3 = client("Arden", "Brisa", { [0] = { { 6291, 7 } } }, { [6291] = true })
    local b3 = client("Brisa", "Arden", { [0] = {} })
    local both3 = { Arden = a3, Brisa = b3 }
    for _, c in pairs(both3) do c.fire("PLAYER_LOGIN") end
    b3.env.BoxStackCharDB.collect[6291] = "Raw Brilliant Smallfish"
    for _, c in pairs(both3) do c.fire("TRADE_SHOW") end
    deliver(both3)
    assert(a3.button().text == "No partial stacks to give", "kept by the giver: " .. a3.button().text)

    -- the collect list arriving after the inventory still counts
    bus = {}
    local a4 = client("Arden", "Brisa", { [0] = { { 6291, 7 } } })
    local b4 = client("Brisa", "Arden", { [0] = {} })
    local both4 = { Arden = a4, Brisa = b4 }
    for _, c in pairs(both4) do c.fire("PLAYER_LOGIN") end
    b4.env.BoxStackCharDB.collect[6291] = "Raw Brilliant Smallfish"
    a4.fire("TRADE_SHOW")
    b4.fire("TRADE_SHOW")
    table.sort(bus, function(x, y) return x.text:sub(1, 1) > y.text:sub(1, 1) end)   -- Q and I before C
    deliver(both4)
    assert(a4.button().text == "Give 1 stack to Brisa", "late collect list: " .. a4.button().text)

    -- an older BoxStack (no collect messages): merging still works, nothing collected
    bus = {}
    local a5 = client("Arden", "Brisa", { [0] = { { 6291, 7 }, { 2589, 4 } } })
    local b5 = client("Brisa", "Arden", { [0] = { { 2589, 9 } } })
    local both5 = { Arden = a5, Brisa = b5 }
    for _, c in pairs(both5) do c.fire("PLAYER_LOGIN") end
    b5.env.BoxStackCharDB.collect[6291] = "Raw Brilliant Smallfish"
    for _, c in pairs(both5) do c.fire("TRADE_SHOW") end
    while #bus > 0 do                                   -- as if Brisa ran 0.1.0: no "C" messages ever arrive
        local m = table.remove(bus, 1)
        if m.text:sub(1, 1) ~= "C" then both5[m.to].fire("CHAT_MSG_ADDON", m.prefix, m.text, "PARTY", m.sender) end
    end
    assert(a5.button().text == "Give 1 partial stack", "old partner: " .. a5.button().text)

    -- Ctrl+Alt+click toggles collecting; the tooltip says so
    local env = b5.env
    local hooked, tipHook
    env.HandleModifiedItemClick = function() end
    env.hooksecurefunc = function(name, fn) if name == "HandleModifiedItemClick" then hooked = fn end end
    env.IsAltKeyDown, env.IsShiftKeyDown, env.IsControlKeyDown = function() return true end, function() return false end, function() return env.ctrl end
    env.Enum = { TooltipDataType = { Item = 0 } }
    env.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) tipHook = fn end }
    local tipLines = {}
    env.GameTooltip.AddLine = function(_, t) tipLines[#tipLines + 1] = t end
    local chunk = assert(loadfile("BoxStack/BoxStack.lua"))
    setfenv(chunk, env)("BoxStack", env.ns)
    local f = b5.frames[#b5.frames]
    f.scripts.OnEvent(f, "PLAYER_LOGIN")
    local bagLoc = { IsBagAndSlot = function() return true end }
    env.ctrl = true
    hooked("|Hitem:6303::|h[Raw Slitherskin Mackerel]|h", bagLoc)
    assert(env.BoxStackCharDB.collect[6303] and not env.BoxStackDB.keep[6303], "ctrl+alt+click collects (and does not keep)")
    tipHook(env.GameTooltip, { id = 6303 })
    assert(tipLines[#tipLines] == "BoxStack: collected by this character", tostring(tipLines[#tipLines]))
    hooked("|Hitem:6303::|h[Raw Slitherskin Mackerel]|h", bagLoc)
    assert(not env.BoxStackCharDB.collect[6303], "again: stops collecting")
end

-- the reagent bag (5) is scanned like any other bag
do
    bus = {}
    local a = client("Arden", "Brisa", { [0] = { { 2589, 12 } } })
    local b = client("Brisa", "Arden", { [0] = {}, [5] = { { 2589, 3 } } })
    local both = { Arden = a, Brisa = b }
    for _, c in pairs(both) do c.fire("PLAYER_LOGIN") c.fire("TRADE_SHOW") end
    deliver(both)
    b.button():Click()
    assert(b.given() == "Linen Cloth 3", "reagent bag: " .. b.given())
end

-- the bags open with a trade window and close with it (only if it opened them: CloseAllBags(TradeFrame) checks that).
-- Blizzard's functions themselves are the hooks, never a BoxStack function around them: that is what keeps the bank's
-- protected actions working (addon code calling OpenAllBags taints FRAME_THAT_OPENED_BAGS).
do
    local c = client("Arden", "Brisa", { [0] = { { 2589, 5 } } })
    local tf = c.env.TradeFrame
    c.fire("PLAYER_LOGIN")
    assert(#tf.hooks.OnShow == 1 and tf.hooks.OnShow[1] == c.env.OpenAllBags, "OnShow hook is OpenAllBags itself")
    assert(#tf.hooks.OnHide == 1 and tf.hooks.OnHide[1] == c.env.CloseAllBags, "OnHide hook is CloseAllBags itself")
    c.fire("TRADE_SHOW") c.fire("TRADE_CLOSED")
    assert(#c.env.bagCalls == 0, "BoxStack never calls them itself")
    c.env.ns.HookBags()
    assert(#tf.hooks.OnShow == 1, "hooked once")
    -- switched off before login: no hooks
    local d = client("Arden", "Brisa", { [0] = {} })
    d.env.BoxStackDB = { openBags = false }
    d.fire("PLAYER_LOGIN")
    assert(not d.env.TradeFrame.hooks.OnShow, "off: not hooked")
end

io.write("stack harness OK\n")
