-- Buying more than a stack at once (200 thread is ten purchases of 20).
-- One purchase at a time: the next goes once the money for the last one has
-- left, so the vendor never gets more than one request ahead. Stops on any
-- error the game shows meanwhile (bags full, not enough money), if the
-- merchant closes, or if a purchase gets no answer.
local _, ns = ...
local B = {}
ns.Buy = B

-- Seconds to wait: for a purchase to be answered, between purchases, and for
-- the money of one already sent when something else ends the run.
B.TIMEOUT, B.GAP, B.SETTLE = 3, 0.1, 1
B.onChange, B.onEnd = nil, nil -- Core wires the box

local floor, max, min, huge = math.floor, math.max, math.min, math.huge
local function number(v) return type(v) == "number" and v == v and v ~= huge and v ~= -huge end
local function readable(v) return not (issecretvalue and issecretvalue(v)) end
local function money() return GetMoney and GetMoney() or nil end
local function changed() if B.onChange then B.onChange() end end

-- The game sells in lots of `per` units (1 for thread; arrows come 200 to a
-- lot) and up to `most` units a purchase. want: units asked for (rounded up to
-- whole lots); price: copper a lot; stock: lots left (nil or negative =
-- unlimited); room: units your bags can take (nil = unknown).
-- Returns { units, lots, cost, calls = { units per purchase... }, short }
-- where short says what cut it below what you asked for ("stock", "bags",
-- "gold"), or nil plus that reason when not even one lot can be bought.
function B.Split(want, per, most, price, stock, gold, room)
    per = number(per) and per >= 1 and floor(per) or 1
    if not number(want) or want < 1 or not number(price) or price <= 0 then return nil end
    local lots, short = math.ceil(want / per), nil
    local function cap(n, why) if n < lots then lots, short = max(0, n), why end end
    if number(stock) and stock >= 0 then cap(floor(stock), "stock") end
    if number(room) then cap(floor(room / per), "bags") end
    if number(gold) then cap(floor(gold / price), "gold") end
    if lots < 1 then return nil, short end
    local chunk = max(1, floor((number(most) and most or per) / per)) -- lots a purchase
    local calls, left = {}, lots
    while left > 0 do
        local n = min(chunk, left)
        calls[#calls + 1] = n * per
        left = left - n
    end
    return { units = lots * per, lots = lots, cost = lots * price, calls = calls, short = short }
end

local function merchantItem(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(i)
        return type(info) == "table" and info or nil
    end
    if GetMerchantItemInfo then -- older clients
        local name, texture, cost, qty, available, _, _, extended = GetMerchantItemInfo(i)
        if not name then return nil end
        return { name = name, texture = texture, price = cost, stackCount = qty, numAvailable = available, hasExtendedCost = extended }
    end
end

local function itemIDAt(i)
    local id = GetMerchantItemID and GetMerchantItemID(i)
    if number(id) and id > 0 then return id end
    local link = GetMerchantItemLink and GetMerchantItemLink(i)
    if link and C_Item and C_Item.GetItemInfoInstant then
        id = C_Item.GetItemInfoInstant(link)
        if number(id) and id > 0 then return id end
    end
end

-- Name, stack size, icon and where it can go, or nil until the client has them.
local function itemInfo(id)
    if not C_Item or not C_Item.GetItemInfo then return nil end
    local name, _, _, _, _, _, _, stack, _, icon, _, classID, _, _, _, _, reagent = C_Item.GetItemInfo(id)
    if not name then return nil end
    return { name = name, icon = icon, stack = number(stack) and stack >= 1 and stack or nil,
        classID = classID, reagent = reagent == true }
end

-- The kinds of special bag an item goes in (arrows: quivers), as bits. A bag's
-- own family is what it holds, not where it goes, so bags count as none.
local CONTAINER, QUIVER = 1, 11 -- Enum.ItemClass
local function itemFamily(id, info)
    if info.classID == CONTAINER or info.classID == QUIVER then return 0 end
    local get = C_Item.GetItemFamily or GetItemFamily
    local family = get and get(id)
    return number(family) and family or 0
end

-- Units of an item your bags can still take: empty slots in bags that can
-- hold it, plus the room left on stacks you already have. nil if unknown.
-- The reagent bag has no family of its own and takes only crafting reagents; a
-- profession bag in its slot has one, and goes by that like any other.
function B:Room(id)
    local info = itemInfo(id)
    if not info or not info.stack then return nil end
    if not C_Container or not C_Container.GetContainerNumFreeSlots or not C_Container.GetContainerNumSlots then return nil end
    local stack, family = info.stack, itemFamily(id, info)
    local reagentBag = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    local room = 0
    local function add(bag)
        local free, bagType = C_Container.GetContainerNumFreeSlots(bag)
        local fits
        if number(bagType) and bagType ~= 0 then
            fits = bit and bit.band and bit.band(family, bagType) ~= 0
        else
            fits = bag ~= reagentBag or info.reagent
        end
        if number(free) and free > 0 and fits then room = room + free * stack end
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local it = C_Container.GetContainerItemInfo(bag, slot)
            if it and it.itemID == id and number(it.stackCount) and it.stackCount < stack then
                room = room + stack - it.stackCount
            end
        end
    end
    local last = NUM_BAG_SLOTS or 4
    for bag = 0, last do add(bag) end
    if number(reagentBag) and reagentBag > last then add(reagentBag) end
    return room
end

-- What the merchant's item at `index` sells as: nil and why if it can't be
-- bought in bulk here (things that cost items or tokens keep Blizzard's box).
function B:Offer(index)
    local info, id = merchantItem(index), itemIDAt(index)
    if not info or not id then return nil, "That item isn't for sale here." end
    if info.hasExtendedCost or not readable(info.price) or not number(info.price) or info.price <= 0 then
        return nil, "Only items sold for gold."
    end
    local static = itemInfo(id) or {}
    local per = number(info.stackCount) and info.stackCount > 0 and info.stackCount or 1
    local most = GetMerchantItemMaxStack and GetMerchantItemMaxStack(index)
    if not number(most) or most < per then most = max(per, static.stack or per) end
    return { id = id, name = info.name or static.name, icon = info.texture or static.icon, per = per, most = most,
        price = info.price, stack = static.stack,
        stock = number(info.numAvailable) and info.numAvailable >= 0 and info.numAvailable or nil }
end

local NONE = { gold = "Not enough gold.", bags = "No room in your bags.", stock = "Sold out." }

-- What buying `want` units of item `id`, at `index`, would come to.
function B:Plan(index, id, want)
    local o, why = self:Offer(index)
    if not o then return nil, why end
    if o.id ~= id then return nil, "The merchant's list changed." end
    local plan, short = B.Split(want, o.per, o.most, o.price, o.stock, money(), self:Room(id))
    if not plan then return nil, NONE[short] or "Type how many to buy.", o end
    return plan, nil, o
end

function B:IsBuying() return self.run ~= nil end

function B:Start(index, id, want)
    if self.run then return false, "Already buying." end
    local plan, why, o = self:Plan(index, id, want)
    if not plan then return false, why end
    self.run = { index = index, id = id, name = o.name, calls = plan.calls, step = 1, units = plan.units, bought = 0, spent = 0 }
    self.last = nil
    self:Step()
    return true
end

function B:End(why)
    local run = self.run
    if not run then return end
    self.run, self.last = nil, run
    run.why = why
    if self.onEnd then self.onEnd(run) end
    changed()
end

-- End the run unless the purchase in flight is answered within `seconds`.
function B:Await(seconds, why)
    local run, wait = self.run, {}
    run.wait = wait
    C_Timer.After(seconds, function() if self.run == run and run.wait == wait then self:End(why) end end)
end

function B:Step()
    local run = self.run
    local units = run.calls[run.step]
    if not units then return self:End() end
    if itemIDAt(run.index) ~= run.id then return self:End("The merchant's list changed.") end
    local info = merchantItem(run.index)
    if info and info.numAvailable == 0 then return self:End("Sold out.") end
    run.before, run.waiting = money(), units
    self:Await(self.TIMEOUT, "The vendor didn't answer.")
    changed()
    BuyMerchantItem(run.index, units) -- the global, so other add-ons' hooks see each purchase
end

-- PLAYER_MONEY: the purchase in flight went through. What's counted as spent
-- is the money that left, not the price on the list.
function B:Answered()
    local run = self.run
    if not run or not run.waiting then return end
    local now = money()
    if not now or not run.before or now >= run.before then return end
    run.bought, run.spent = run.bought + run.waiting, run.spent + (run.before - now)
    run.waiting, run.wait, run.step = nil, nil, run.step + 1
    if run.stop then return self:End(run.stop) end
    changed()
    C_Timer.After(self.GAP, function() if self.run == run then self:Step() end end)
end

-- Buy nothing more. A purchase already sent may still go through, so its money
-- gets a moment to leave before the run ends: the total must include it.
function B:Halt(why, seconds)
    local run = self.run
    if not run then return end
    if not run.waiting then return self:End(why) end
    if run.stop then why = run.stop end
    run.stop = why
    if seconds then self:Await(seconds, why) end
    changed()
end

function B:Stop() self:Halt("Stopped.") end
function B:MerchantClosed() self:Halt("The merchant closed.", self.SETTLE) end

-- UI_ERROR_MESSAGE while a purchase is in flight: the game refused it.
function B:Refused(message)
    if not self.run or not self.run.waiting then return end
    self:Halt(type(message) == "string" and readable(message) and message ~= "" and message or "The vendor refused.", self.SETTLE)
end
