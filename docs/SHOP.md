# Shop (prototype)

Plan a shopping list against a budget, shop with it, and record the trip in the month's groceries.

- Try it: open `design/shop.html` (built from `design/shop.src.html` by `node tool/build_shop.js`). It has a phone and a PC layout; prices are samples.
- Logic: `tool/shop_reference.js`, checked by `node tool/test_shop.js`. The Dart version should match it, as with the parser and the month tree.

## Rules
- **One list, no modes.** Ticking an item puts it in the basket. "Left" always assumes everything on the list is bought.
- **The shelf.** The plank is the budget, each packet is as wide as its cost. Solid means in the basket. What doesn't fit hangs off the end.
- **Two prices per item**: the estimate, and what the shelf said. Changing a ticked item's price keeps the estimate, so the difference can be shown.
- **Can wait.** Over budget, Shop proposes the smallest set of "can wait" items that brings the list back under.
- **One box finds and adds.** It looks on this list, then in past prices, then in a built-in set of common groceries (names only).
- **Price memory** comes only from finished trips. An item added without a price takes the last one paid.
- Money is integer minor units with its own currency, converted for display.

## Open
- Where Shop sits in Mari's tab bar (Prices and Month are stand-in tabs here).
- The database tables for lists, items and price history (schema v3).
