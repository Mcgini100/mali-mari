// Shop: the pure logic behind shopping lists. Reference implementation, run in
// Node (tool/test_shop.js) and in design/shop.html. The Dart port must match it.
// Money is always integer minor units with a currency: { m: 1250, c: 'usd' }.
const Shop = (() => {
  const UNITS = 'kg|g|l|lt|ltr|ml|pack|pk|pcs|doz';

  const convert = (p, cur, rate) =>
    !p ? 0 : p.c === cur ? p.m : cur === 'zig' ? Math.round(p.m * rate) : Math.round(p.m / rate);

  /** "1 234,50" / "1,234.50" / "US$2" → minor units, or null. */
  function parseAmount(s) {
    let t = String(s).replace(/us\$|usd|zig|zwg|\$/gi, '').replace(/\s/g, '');
    if (/^\d{1,3}(,\d{3})+(\.\d+)?$/.test(t)) t = t.replace(/,/g, '');
    else t = t.replace(',', '.');
    if (!/^(\d+\.?\d*|\.\d+)$/.test(t)) return null;
    const m = Math.round(parseFloat(t) * 100);
    return m <= 99999999 ? m : null;
  }

  const key = (name) => name.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
  const tidy = (s) => { const t = s.replace(/\s+/g, ' ').replace(/^[\s\-–•*,.:]+|[\s\-–,:=@]+$/g, '').trim(); return t ? t[0].toUpperCase() + t.slice(1) : ''; };

  /** One typed line → { name, qty, unit, price } or null.
   *  "2 bread 1.10" · "bread x2 @ 1.10" · "mealie meal 10kg 6.50" · "1.5kg tomatoes 1.20/kg" · "sugar zig 45" */
  function parseLine(text, cur = 'usd') {
    let s = ' ' + String(text).replace(/\s+/g, ' ').replace(/^[\s\-–•*]*(?:\[[ xX]?\]\s*)?(?=\S)/, '').trim() + ' ';
    if (!/\p{L}/u.test(s)) return null;
    let qty = 1, unit = '', price = null, c = cur, hadQty = false, m;

    // price per unit: "1.20/kg", which also turns a weight into the quantity
    m = s.match(new RegExp(`(us\\$|usd|zig|zwg|\\$)?\\s?(\\d+(?:[.,]\\d+)?)\\s?(?:/|per )\\s?(kg|l|g) `, 'i'));
    if (m) {
      price = parseAmount(m[2]); if (m[1]) c = /z/i.test(m[1]) ? 'zig' : 'usd'; unit = m[3].toLowerCase();
      s = s.replace(m[0], ' ');
      const w = s.match(new RegExp(` (\\d+(?:[.,]\\d+)?)\\s?${unit} `, 'i'));
      if (w) { qty = parseFloat(w[1].replace(',', '.')); hadQty = true; s = s.replace(w[0], ' '); }
    }
    // "x2", "2x", "2 ×"
    m = s.match(/ (?:x|×)\s?(\d+(?:\.\d+)?) /i) || s.match(/ (\d+(?:\.\d+)?)\s?(?:x|×) /i);
    if (!hadQty && m) { qty = parseFloat(m[1]); hadQty = true; s = s.replace(m[0], ' '); }
    // leading count, but not a size such as "10kg" or "2 l"
    m = s.match(new RegExp(`^ (\\d+(?:\\.\\d+)?) (?!(?:${UNITS}) )(?=.*\\p{L})`, 'iu'));
    if (!hadQty && m) { qty = parseFloat(m[1]); hadQty = true; s = ' ' + s.slice(m[0].length); }
    // marked price anywhere, then a bare number at the end
    if (price == null) {
      m = s.match(/(us\$|usd|zig|zwg|\$|@)\s?(us\$|zig|\$)?\s?(\d[\d,]*(?:\.\d+)?) /i) || null;
      if (m) { if (/z/i.test(m[1] + (m[2] || ''))) c = 'zig'; else if (/[$u]/i.test(m[1] + (m[2] || ''))) c = 'usd'; price = parseAmount(m[3]); s = s.replace(m[0], ' '); }
      else if ((m = s.match(/ (\d[\d,]*(?:\.\d+)?) $/))) { price = parseAmount(m[1]); s = s.slice(0, m.index) + ' '; }
    }
    const name = tidy(s);
    if (!name || !(qty > 0) || qty > 9999) return null;
    return { name: name.slice(0, 60), qty: Math.round(qty * 1000) / 1000, unit, price: price == null ? null : { m: price, c } };
  }

  /** Rows from a note or a spreadsheet. Columns: name, [quantity], price, [total]. */
  function parsePaste(text, cur = 'usd') {
    const out = [];
    for (const raw of String(text).split(/\r?\n/)) {
      const line = raw.trim();
      if (!line || line.startsWith('=') || /^(grand |sub ?)?total\b/i.test(line)) continue;
      const cells = (line.includes('\t') ? line.split('\t') : line.includes(';') ? line.split(';') : / *, */.test(line) && /\p{L}[^,]*,/u.test(line) ? line.split(/,(?!\d{3}\b)/) : [line]).map((x) => x.trim()).filter(Boolean);
      if (cells.length === 1) { const p = parseLine(line, cur); if (p) out.push(p); continue; }
      const nameAt = cells.findIndex((x) => /\p{L}/u.test(x) && parseAmount(x) == null);
      if (nameAt < 0) continue;
      const nums = cells.filter((x, i) => i !== nameAt).map((x) => ({ m: parseAmount(x), c: /zig|zwg/i.test(x) ? 'zig' : /\$|usd/i.test(x) ? 'usd' : cur, marked: /[$.]|zig|usd/i.test(x) })).filter((n) => n.m != null);
      if (!nums.length) { if (cells.length === 1 || !/^(item|name|product|description)/i.test(cells[nameAt])) { const n = tidy(cells[nameAt]); if (n) out.push({ name: n, qty: 1, unit: '', price: null }); } continue; }
      let qty = 1, price;
      if (nums.length === 1) price = nums[0];
      else {
        // "name, price, qty, total" as well as "name, qty, price, total"
        const flip = nums[0].marked && !nums[1].marked;
        qty = (flip ? nums[1] : nums[0]).m / 100; price = flip ? nums[0] : nums[1];
      }
      const name = tidy(cells[nameAt]);
      if (name && qty > 0) out.push({ name: name.slice(0, 60), qty, unit: '', price: { m: price.m, c: price.c } });
    }
    return out;
  }

  const priceOf = (it) => it.act || it.est || null;
  const lineTotal = (it, cur, rate) => { const p = priceOf(it); return p ? Math.round(convert({ m: p.m * it.qty, c: p.c }, cur, rate)) : 0; };

  /** Everything the list screen shows, in [cur]. Set-aside items never count. */
  function totals(list, cur, rate) {
    let basket = 0, toGet = 0, planned = 0, unpriced = 0, nDone = 0, nLeft = 0;
    for (const it of list.items) {
      if (it.aside) continue;
      const t = lineTotal(it, cur, rate);
      if (it.done) { basket += t; nDone++; } else { toGet += t; nLeft++; }
      planned += it.est ? Math.round(convert({ m: it.est.m * it.qty, c: it.est.c }, cur, rate)) : 0;
      if (!priceOf(it)) unpriced++;
    }
    const budget = convert(list.budget, cur, rate);
    return { budget, basket, toGet, total: basket + toGet, planned, left: budget - basket - toGet, unpriced, nDone, nLeft };
  }

  /** Smallest set of "can wait" items that brings the list back under budget, or null. */
  function fit(list, cur, rate) {
    const over = -totals(list, cur, rate).left;
    if (over <= 0) return null;
    const c = list.items.filter((i) => i.wait && !i.done && !i.aside).map((i) => ({ i, t: lineTotal(i, cur, rate) })).filter((x) => x.t > 0).sort((a, b) => a.t - b.t);
    const one = c.find((x) => x.t >= over);
    if (one) return { items: [one.i], saves: one.t, enough: true };
    const pick = []; let sum = 0;
    for (const x of c.slice().reverse()) { if (sum >= over) break; pick.push(x.i); sum += x.t; }
    return pick.length ? { items: pick, saves: sum, enough: sum >= over } : null;
  }

  /** Price memory: past prices for a name, newest first. */
  const history = (prices, name) => (prices[key(name)]?.log || []).slice().sort((a, b) => b.at - a.at);
  /** What is being looked for, without the quantity and price typed around it. */
  const term = (q) => key(q.replace(/\d+([.,]\d+)?/g, ' ').replace(/\bzig\b|us\$|\$|@|\bx\b/gi, ' '));
  const rank = (name, k) => { const t = key(name); return t.startsWith(k) ? 0 : t.includes(' ' + k) ? 1 : 9; };
  function search(prices, q, n = 4) {
    const k = term(q); if (k.length < 2) return [];
    return Object.values(prices).map((p) => ({ p, r: rank(p.name, k) })).filter((x) => x.r < 9).sort((a, b) => a.r - b.r || b.p.log.length - a.p.log.length || a.p.name.localeCompare(b.p.name)).slice(0, n).map((x) => x.p);
  }

  /** Common groceries, so a new person can find things before there is any history. Names only, never prices. */
  const COMMON = 'Apples,Avocados,Baby wipes,Bacon,Baked beans,Bananas,Batteries,Beef,Biscuits,Bleach,Boerewors,Bread,Bread flour,Buns,Butter,Butternut,Cabbage,Candles,Carrots,Cereal,Cheese,Chicken,Chocolate,Coffee,Cooking oil,Covo,Crisps,Deodorant,Dish soap,Dried beans,Eggs,Fish,Garlic,Green peppers,Honey,Jam,Kapenta,Lemons,Light bulbs,Lotion,Margarine,Matches,Matemba,Mazoe,Mealie meal,Milk,Mince,Nappies,Oats,Onions,Orange juice,Oranges,Pasta,Peanut butter,Polony,Pork,Potatoes,Rape,Rice,Salt,Sanitary pads,Sausages,Shampoo,Soap,Soup,Spinach,Sugar,Sweets,Tea bags,Tinned fish,Toilet paper,Tomato sauce,Tomatoes,Toothpaste,Washing powder,Water,Yoghurt'.split(',');

  /** One search box, three places: on this list, bought before, common groceries. No name appears twice. */
  function find(list, prices, q, n = 3) {
    const k = term(q); if (k.length < 2) return { on: [], past: [], common: [] };
    const on = list.items.map((i) => ({ i, r: rank(i.name, k) })).filter((x) => x.r < 9).sort((a, b) => a.r - b.r).slice(0, n).map((x) => x.i);
    const here = new Set(list.items.map((i) => key(i.name)));
    const past = search(prices, q, 99).filter((p) => !here.has(key(p.name))).slice(0, n);
    const seen = [...here, ...Object.keys(prices)];
    const common = COMMON.map((name) => ({ name, r: rank(name, k) })).filter((x) => x.r < 9 && !seen.some((s) => s === key(x.name) || s.startsWith(key(x.name) + ' '))).sort((a, b) => a.r - b.r).slice(0, Math.max(0, n + 1 - on.length - past.length)).map((x) => x.name);
    return { on, past, common };
  }

  const AISLES = [
    ['fresh', /tomato|onion|potato|cabbage|covo|rape|veg|fruit|banana|apple|orange|avocado|carrot|garlic|lemon|spinach|pepper\b|butternut|greens/i],
    ['meat', /beef|chicken|pork|fish|kapenta|matemba|mince|sausage|boerewors|meat|bacon|liver|polony/i],
    ['dairy', /milk|egg|cheese|yog|(?<!peanut )butter\b|margarine|lacto|cream/i],
    ['bakery', /bread|bun|roll|cake|scone|loaf|biscuit/i],
    ['home', /soap|washing|bleach|candle|detergent|sponge|bin bag|battery|bulb|foil|polish|toilet|tissue|cleaner/i],
    ['care', /toothpaste|shampoo|lotion|deodorant|pads|nappies|diaper|vaseline|razor|sunscreen/i],
    ['drinks', /juice|water|coke|cola|drink|mazoe|beer|wine|tea\b|coffee|cocoa|soda/i],
    ['pantry', /meal|rice|sugar|salt|oil|flour|pasta|spaghetti|beans|peanut|cereal|oats|sauce|spice|jam|soup|samp|matches|sweets|chocolate|crisps|snack|honey/i],
  ];
  const aisleOf = (name) => (AISLES.find(([, re]) => re.test(name)) || ['other'])[0];

  /** Finish a trip: ticked items become a record and price memory; the rest can carry over. */
  function finish(list, prices, { shop, at, id }) {
    const bought = list.items.filter((i) => i.done && !i.aside);
    const next = JSON.parse(JSON.stringify(prices));
    for (const it of bought) {
      const p = priceOf(it); if (!p) continue;
      const k = key(it.name); (next[k] ||= { name: it.name, cat: it.cat, unit: it.unit || '', log: [] }).log.push({ at, shop, m: p.m, c: p.c });
    }
    const trip = { id, name: list.name, shop, at, budget: list.budget, items: bought.map((i) => ({ name: i.name, qty: i.qty, unit: i.unit, cat: i.cat, est: i.est, act: priceOf(i) })) };
    const rest = list.items.filter((i) => !i.done || i.aside).map((i) => ({ ...i, aside: false }));
    return { trip, prices: next, rest };
  }
  const tripTotal = (t, cur, rate) => t.items.reduce((s, i) => s + (i.act ? Math.round(convert({ m: i.act.m * i.qty, c: i.act.c }, cur, rate)) : 0), 0);

  /** Cost per base unit so two pack sizes can be compared. Null when the units don't match. */
  function comparePacks(a, b) {
    const base = { g: ['kg', 0.001], kg: ['kg', 1], ml: ['l', 0.001], l: ['l', 1], each: ['each', 1] };
    const x = [a, b].map((p) => (p.m > 0 && p.size > 0 && base[p.unit] ? { u: base[p.unit][0], per: p.m / (p.size * base[p.unit][1]) } : null));
    if (!x[0] || !x[1] || x[0].u !== x[1].u) return null;
    const [p, q] = [x[0].per, x[1].per], hi = Math.max(p, q);
    return { unit: x[0].u, per: [p, q], best: Math.abs(p - q) < 1e-9 ? -1 : p < q ? 0 : 1, percent: Math.round((Math.abs(p - q) / hi) * 100) };
  }

  return { convert, parseAmount, parseLine, parsePaste, key, priceOf, lineTotal, totals, fit, history, search, find, aisleOf, finish, tripTotal, comparePacks };
})();
if (typeof module !== 'undefined') module.exports = Shop;
