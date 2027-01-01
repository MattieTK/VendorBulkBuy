-- Loads Vendor Bulk Buy against the WoW boundary mock and drives it: the sums,
-- the box, purchases one at a time, and the total it reports however a run ends.
-- This proves wiring and logic, not native rendering or taint behaviour.
local W = dofile("tests/snd_wow.lua")
local methods = getmetatable(UIParent).__index
for _, name in ipairs({ "SetClampedToScreen", "SetNumeric", "SetMaxLetters", "HighlightText" }) do methods[name] = function() end end

function GetBuildInfo() return "1.60.1", "70888", "Nov 10 2026", 16001 end
DEFAULT_CHAT_FRAME = { lines = {} }
function DEFAULT_CHAT_FRAME:AddMessage(m) self.lines[#self.lines + 1] = m end
UIErrorsFrame = { AddMessage = function() end }
C_CurrencyInfo = { GetCoinTextureString = function(n) return "C" .. n end }
local timers = {}
C_Timer = { After = function(s, fn) timers[#timers + 1] = { at = W.time + s, fn = fn } end }
local function wait(seconds)
    for _ = 1, seconds * 10 + 1 do
        W.time = W.time + 0.1
        local due = timers
        timers = {}
        for _, t in ipairs(due) do if t.at <= W.time then t.fn() else timers[#timers + 1] = t end end
    end
end

local NAMES = { [2320] = "Coarse Thread", [14047] = "Runecloth", [2515] = "Sharp Arrow" }
local AMMO, HERBS = 1, 32 -- bag families
local CLASS = { [2515] = 6, [2101] = 11 } -- arrows; a quiver. The rest are trade goods
NAMES[2101] = "Light Quiver"
C_Item = {
    GetItemInfo = function(id)
        local class = CLASS[id] or 7
        return NAMES[id], nil, 1, 1, 1, "", "", id == 2515 and 200 or id == 2101 and 1 or 20, "", 1, 2, class, 0, 1, 0, nil, class == 7
    end,
    GetItemFamily = function(id) return (id == 2515 or id == 2101) and AMMO or 0 end,
}
Enum = Enum or {}
Enum.BagIndex = { ReagentBag = 5 }
bit = bit or { band = function(a, b) -- the client's; plain Lua 5.1 has none
    local r, p = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then r = r + p end
        a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
    end
    return r
end }
local function sells(id, price, lot, stock)
    return { id = id, info = { name = NAMES[id], price = price, stackCount = lot, numAvailable = stock, hasExtendedCost = false } }
end
local SHOP = { sells(2320, 7, 1, -1), sells(14047, 1440, 1, 5), sells(2515, 50, 200, -1) }
local shop = SHOP
C_MerchantFrame = { GetItemInfo = function(i) return shop[i] and shop[i].info end }
function GetMerchantItemID(i) return shop[i] and shop[i].id end
function GetMerchantItemMaxStack(i) return shop[i].id == 2515 and 200 or 20 end
local wallet, freeSlots, buys = 100000, 20, {}
function GetMoney() return wallet end
function BuyMerchantItem(index, qty) buys[#buys + 1] = { index, qty } end
-- Bags besides the backpack: [index] = { free = empty slots, family, items = { { itemID, stackCount }... } }
local bags = {}
C_Container = {
    GetContainerNumSlots = function(bag) return bags[bag] and bags[bag].items and #bags[bag].items or 0 end,
    GetContainerItemInfo = function(bag, slot) return bags[bag].items[slot] end,
    GetContainerNumFreeSlots = function(bag)
        if bag == 0 then return freeSlots, 0 end
        if bags[bag] then return bags[bag].free, bags[bag].family end
        return 0
    end,
}
MerchantFrame = CreateFrame("Frame")
MerchantFrame.selectedTab = 1
StackSplitFrame = CreateFrame("Frame")
StackSplitFrame:Hide()
function StackSplitFrame:OpenStackSplitFrame() self:Show() end
local function itemButton(name, id)
    local b = CreateFrame("Button")
    function b:GetName() return name end
    function b:GetID() return id end
    return b
end
local slots = {}
for i = 1, 3 do slots[i] = itemButton("MerchantItem" .. i .. "ItemButton", i) end
local bagButton = itemButton("ContainerFrame1Item1", 1)

local ns = {}
for line in io.lines("VendorBulkBuy/VendorBulkBuy.toc") do
    if line:match("%.lua$") then assert(loadfile("VendorBulkBuy/" .. line))("VendorBulkBuy", ns) end
end
W.event("PLAYER_LOGIN")
local B, V = ns.Buy, ns.Box

local total = 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then error(name .. ": " .. tostring(err), 0) end
    total = total + 1
    print("PASS " .. name)
end
local function has(text, part) assert(text:find(part, 1, true), text) end
local function said(part) has(DEFAULT_CHAT_FRAME.lines[#DEFAULT_CHAT_FRAME.lines], part) end
local function shiftClick(button) StackSplitFrame:OpenStackSplitFrame(20, button, "BOTTOMLEFT", "TOPLEFT", 1) end
local function enter(n) V.box:SetText(n); V.box.scripts.OnTextChanged(V.box) end
local function press() V.buyButton.scripts.OnClick(V.buyButton) end
local function paid(copper) wallet = wallet - copper; W.event("PLAYER_MONEY") end
local function start(n)
    buys, shop = {}, SHOP
    shiftClick(slots[1]); enter(n); press()
    assert(B:IsBuying() and #buys == 1)
end

test("splitting an amount into purchases", function()
    local b = B.Split(200, 1, 20, 100, -1, 100000, nil)
    assert(b.units == 200 and b.cost == 20000 and #b.calls == 10 and b.calls[10] == 20 and not b.short, "ten purchases of 20")
    b = B.Split(45, 1, 20, 100)
    assert(b.units == 45 and #b.calls == 3 and b.calls[3] == 5, "the last purchase is the rest")
    b = B.Split(500, 200, 200, 50)
    assert(b.units == 600 and b.lots == 3 and b.cost == 150 and #b.calls == 3, "whole lots of 200, rounded up")
    b = B.Split(200, 1, 20, 100, -1, 5050)
    assert(b.units == 50 and b.short == "gold", "as many as you can afford")
    b = B.Split(200, 1, 20, 100, -1, 100000, 130)
    assert(b.units == 130 and b.short == "bags" and #b.calls == 7, "as many as your bags take")
    b = B.Split(200, 1, 20, 100, 4)
    assert(b.units == 4 and b.short == "stock", "limited stock")
    local none, why = B.Split(10, 1, 20, 100, -1, 99)
    assert(none == nil and why == "gold")
    none, why = B.Split(10, 1, 20, 100, -1, 1000, 0)
    assert(none == nil and why == "bags")
    assert(B.Split(0, 1, 20, 100) == nil and B.Split(5, 1, 20, 0) == nil)
end)

test("buys any amount, a stack at a time, and reports the total", function()
    shiftClick(slots[1])
    assert(V.frame:IsShown() and not StackSplitFrame:IsShown(), "ours instead of the one-stack box")
    assert(V.box:GetText() == "20" and V.name:GetText() == "Coarse Thread", "a stack to start")
    V.plus.scripts.OnClick(V.plus)
    assert(V.box:GetText() == "40")
    enter(200)
    has(V.summary:GetText(), "200 for C1400"); has(V.summary:GetText(), "(10 purchases)")
    assert(V.buyButton:GetText() == "Buy 200" and V.buyButton:IsEnabled())
    V.box.scripts.OnEnterPressed(V.box)
    assert(#buys == 1 and buys[1][1] == 1 and buys[1][2] == 20, "one purchase at a time")
    assert(V.buyButton:GetText() == "Stop"); has(V.summary:GetText(), "Buying 0 of 200")
    wait(1)
    assert(#buys == 1, "the next waits for the money to leave")
    for i = 1, 10 do paid(140); wait(0.5); assert(#buys == math.min(10, i + 1), "purchase " .. i) end
    assert(not B:IsBuying() and not V.frame:IsShown(), "closes when it's all bought")
    said("Bought 200 Coarse Thread for C1400.")
    assert(#DEFAULT_CHAT_FRAME.lines == 1, "one line for the lot")
    wait(5)
    assert(#DEFAULT_CHAT_FRAME.lines == 1, "old timers do nothing")
end)

test("goods sold in lots", function()
    buys = {}
    shiftClick(slots[3]); enter(300)
    has(V.summary:GetText(), "400 for C100"); has(V.summary:GetText(), "Sold 200 at a time.")
    press(); paid(50); wait(0.5); paid(50); wait(0.5)
    assert(#buys == 2 and buys[2][2] == 200)
    said("Bought 400 Sharp Arrow for C100.")
end)

test("bags fill up part way: stops, with the total so far", function()
    start(100)
    paid(140); wait(0.5)
    W.event("UI_ERROR_MESSAGE", 3, "Inventory is full."); wait(1)
    assert(not B:IsBuying() and #buys == 2)
    said("Bought 20 of 100 Coarse Thread for C140: Inventory is full.")
    has(V.summary:GetText(), "Bought 20 of 100 for C140: Inventory is full.")
    shiftClick(slots[1])
    assert(V.box:GetText() == "100", "remembers the last amount")
    assert(not V.summary:GetText():find("Inventory", 1, true), "but not the last result")
    V:Close()
end)

test("the total includes a purchase answered after an error or the merchant closing", function()
    start(100)
    W.event("UI_ERROR_MESSAGE", 3, "Can't do that yet.")
    paid(140); wait(2)
    assert(not B:IsBuying() and #buys == 1)
    said("Bought 20 of 100 Coarse Thread for C140: Can't do that yet.")
    start(100)
    paid(140); wait(0.5)
    W.event("MERCHANT_CLOSED")
    paid(140); wait(2)
    assert(not B:IsBuying() and #buys == 2)
    said("Bought 40 of 100 Coarse Thread for C280: The merchant closed.")
end)

test("Stop and Close let the purchase in flight finish", function()
    for _, stop in ipairs({ press, function() V:Close() end }) do
        start(100); stop()
        assert(B:IsBuying())
        paid(140); wait(1)
        assert(not B:IsBuying() and #buys == 1)
        said("Bought 20 of 100 Coarse Thread for C140: Stopped.")
    end
end)

test("no answer from the vendor", function()
    start(100); wait(4)
    assert(not B:IsBuying() and #buys == 1)
    said("Bought nothing: The vendor didn't answer.")
end)

test("never buys a different item than the box shows", function()
    shiftClick(slots[1])
    W.event("MERCHANT_CLOSED")
    assert(not V.frame:IsShown(), "gone before the next merchant")
    shiftClick(slots[1]); buys = {}
    shop = { sells(14047, 1440, 1, -1) }
    press()
    assert(#buys == 0 and not B:IsBuying())
    has(V.summary:GetText(), "The merchant's list changed.")
    start(100); shop = { sells(14047, 1440, 1, -1) }
    paid(140); wait(0.5)
    assert(#buys == 1 and not B:IsBuying())
    said("Bought 20 of 100 Coarse Thread for C140: The merchant's list changed.")
    shop = SHOP
end)

test("your bags, gold and the merchant's stock cap it", function()
    shiftClick(slots[1])
    freeSlots = 3; enter(100)
    assert(V.buyButton:GetText() == "Buy 60"); has(V.summary:GetText(), "Only 60: all your bags take.")
    local saved = wallet
    wallet = 7 * 25 + 3
    V.most.scripts.OnClick(V.most)
    assert(V.box:GetText() == "25" and V.buyButton:GetText() == "Buy 25", "Max: all you can afford")
    enter(30); has(V.summary:GetText(), "Only 25: all you can afford.")
    wallet = 5; enter(10)
    has(V.summary:GetText(), "Not enough gold."); assert(not V.buyButton:IsEnabled())
    wallet, freeSlots = saved, 20
    shiftClick(slots[2]); enter(20)
    assert(V.buyButton:GetText() == "Buy 5"); has(V.summary:GetText(), "all in stock")
    V:Close()
end)

test("the reagent bag counts, for what goes in it", function()
    local thread, arrows, quiver = 2320, 2515, 2101
    freeSlots = 3
    assert(B:Room(thread) == 60, "no reagent bag")
    for _, family in ipairs({ 0, false }) do -- it may report 0 or nothing
        bags = { [5] = { free = 10, family = family or nil } }
        assert(B:Room(thread) == 260, "3 slots in the backpack and 10 in the reagent bag")
        assert(B:Room(arrows) == 600, "arrows don't go in it")
    end
    shiftClick(slots[1]); enter(200)
    assert(V.buyButton:GetText() == "Buy 200"); assert(not V.summary:GetText():find("Only", 1, true), V.summary:GetText())
    V:Close()
    freeSlots = 0
    assert(B:Room(thread) == 200 and B:Room(arrows) == 0, "only the reagent bag has space")
    bags[5] = { free = 0, items = { { itemID = thread, stackCount = 5 }, { itemID = 14047, stackCount = 1 }, { itemID = thread, stackCount = 20 } } }
    assert(B:Room(thread) == 15, "room on a stack already in it")
    bags[5] = { free = 10, family = HERBS }
    assert(B:Room(thread) == 0, "a herb bag in that slot takes only herbs")
    bags, freeSlots = {}, 20
end)

test("quivers count for arrows", function()
    bags, freeSlots = { [4] = { free = 6, family = AMMO } }, 1
    assert(B:Room(2515) == 1400 and B:Room(2320) == 20)
    assert(B:Room(2101) == 1, "a quiver doesn't go in a quiver")
    bags, freeSlots = {}, 20
end)

test("bag items and token items keep the game's box", function()
    shiftClick(bagButton)
    assert(not V.frame:IsShown() and StackSplitFrame:IsShown())
    StackSplitFrame:Hide()
    SHOP[1].info.hasExtendedCost = true
    shiftClick(slots[1])
    assert(not V.frame:IsShown() and StackSplitFrame:IsShown())
    SHOP[1].info.hasExtendedCost = false
end)

print(total .. " bulk buy tests passed")
