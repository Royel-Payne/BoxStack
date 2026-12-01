# BoxStack

A small World of Warcraft addon for people who play two characters together (dual-boxing). Both characters pick up
the same loot, so both end up carrying half-empty stacks of the same cloth, herbs and ore. BoxStack merges them in
one trade: a button on the trade window puts each character's partial stacks in, toward the character that already
has more of that item.

It only fills the trade window when you click its button. It never opens, accepts or cancels a trade: you still
click **Trade** on both characters, like any trade.

Made for **WoW: Forever**. Not tested on other WoW versions.

## Install

1. Open [**Releases**](../../releases/latest) and download **`BoxStack-<version>.zip`** (not "Source code").
2. Unzip it into your AddOns folder, so you get `...\World of Warcraft\_forever_\Interface\AddOns\BoxStack\`.
3. Do this for **both** game installs if your characters run from different ones. Both characters need BoxStack.
4. Restart WoW (a `/reload` is not enough for a new addon). If it shows as out of date, tick
   **Load out of date AddOns** on the character screen.

## Use

1. Open a trade between your two characters.
2. Under each trade window a button reads **Give N partial stacks**. Click it on both characters.
3. Click **Trade** on both. A trade holds 6 items per side: if there are more, chat says so; open another trade.

Other button texts: **No partial stacks to give** (this character has nothing to send this time),
**Partial stacks: all in**, and **… has no BoxStack** (the other character doesn't run it, so nothing happens).

Any trade window (with anyone) also opens your bags, so you can click items in right away. They close again with the
trade, unless they were already open. Switch it off on the settings page ("Open your bags when a trade opens").

### What moves

For every item **both** characters carry a partial stack of, the one carrying fewer gives its partial stacks to the
one carrying more (a tie goes to the name that sorts first). Full stacks never move, and nothing moves when the other
character has only full stacks of it, so no bag slot is ever wasted.

Never moved: bound items, quest items, things that don't stack, and by default grey items and consumables (food,
drink, potions, bandages: each character keeps its own).

### Keeping items with each character

- **Alt+click** an item in your bags to keep it (again to undo). Kept items say so in their tooltip.
- Or open the settings page: *Options > AddOns > BoxStack* (or `/bst options`). It lists what you keep, with
  **Remove**, beside the items in your bags that could merge, with **Keep**. Two switches there decide whether greys
  and consumables merge too.
- Keeping an item on **either** character is enough: it then doesn't move in either direction.
- The list is saved per WoW account. `Keep.lua` in the addon folder holds defaults you can edit by hand.

### Commands

| Command | Does |
|---|---|
| `/bst` or `/boxstack` | lists what could merge right now |
| `/bst keep [item]` / `/bst unkeep [item]` | keep or un-keep: shift-click the item into the command, type its exact name, or give nothing to use the item under the mouse |
| `/bst keeps` | lists what is kept |
| `/bst options` | opens the settings page |

## How it works

When a trade opens, each character sends the other a short hidden addon message listing the items it holds in
partial stacks. Both work out the same plan from the two lists, so they agree on who gives what without any extra
step. The button then picks each item up from the bags and drops it into a free trade slot, the same thing you would
do by hand.

## Develop

```
luajit tests/stack_harness.lua   # runs the addon on two simulated clients trading with each other
tools/package.sh                 # builds dist/BoxStack-<version>.zip
```

## License

MIT, see [LICENSE](LICENSE).
