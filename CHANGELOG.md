# Changelog

## 1.0.2

- **Fixed: your reagent bag wasn't counted.** Crafting reagents, such as thread, can now fill its empty slots and top up stacks already in it, so the box no longer says your bags are full when it has space. Other items still count only your normal bags, since the reagent bag won't take them. If you have a profession bag in that slot, it counts for the items it holds.
- **Fixed: space in quivers and ammo pouches might not be counted** for arrows and bullets.

## 1.0.1

The first release on CurseForge. The add-on works the same as 1.0.0.

## 1.0.0

The first release on its own. This was part of Auction House Profits 0.5.1.

- **Buy any amount from a merchant.** Shift-click an item and type how many, such as 200 Fine Thread: it buys a stack at a time until it has them all. **Max** fills in all you can afford, your bags take and the merchant has.
- **The total, before and after.** The box shows what it will come to. When it's done, or if it stops early, the chat says how many it bought and what they cost in total.
- **Fixed: the total could miss the last stack** if an error came up or the merchant closed while that stack was being bought.
- **Fixed: the box could come back at the next merchant** and buy whatever they sell in the same place. It closes with the merchant now, and only ever buys the item it shows.
