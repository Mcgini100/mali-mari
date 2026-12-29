// node tool/test_shop.js
const assert = require('assert');
const S = require('./shop_reference.js');
const usd = (m) => ({ m, c: 'usd' }), zig = (m) => ({ m, c: 'zig' });
let n = 0; const t = (name, f) => { try { f(); n++; } catch (e) { console.error(`✗ ${name}\n  ${e.message}`); process.exitCode = 1; } };
const fx = require('../test/fixtures/shop.json'); // shared with test/shop_test.dart
for (const { text, ...want } of fx.lines) t(`line: ${text}`, () => assert.deepStrictEqual(S.parseLine(text), want));
for (const text of fx.notItems) t(`not an item: ${text}`, () => assert.strictEqual(S.parseLine(text), null));
for (const { text, items } of fx.pastes) t(`paste: ${text.slice(0, 20)}`, () => assert.deepStrictEqual(S.parsePaste(text), items));
for (const [text, want] of Object.entries(fx.amounts)) t(`amount: ${text}`, () => assert.strictEqual(S.parseAmount(text), want));
for (const [name, want] of Object.entries(fx.aisles)) t(`aisle: ${name}`, () => assert.strictEqual(S.aisleOf(name), want));
const it = (o) => ({ id: o.name, qty: 1, unit: '', est: null, act: null, done: false, wait: false, aside: false, cat: 'other', ...o });
const list = { name: 'L', budget: usd(1000), items: [it({ name: 'A', qty: 2, est: usd(150), act: usd(175), done: true }), it({ name: 'B', est: usd(400) }), it({ name: 'C', est: usd(500), wait: true }), it({ name: 'D', est: usd(200), wait: true }), it({ name: 'E' }), it({ name: 'F', est: usd(9900), aside: true })] };
t('totals', () => assert.deepStrictEqual(S.totals(list, 'usd', 25), { budget: 1000, basket: 350, toGet: 1100, total: 1450, planned: 1400, left: -450, unpriced: 1, nDone: 1, nLeft: 4 }));
t('fit takes the smallest single item that is enough', () => { const f = S.fit(list, 'usd', 25); assert.deepStrictEqual([f.items.map((i) => i.name), f.saves, f.enough], [['C'], 500, true]); });
t('fit combines', () => { const l = { ...list, budget: usd(800) }; const f = S.fit(l, 'usd', 25); assert.deepStrictEqual([f.items.map((i) => i.name), f.enough], [['C', 'D'], true]); });
t('fit says when it is not enough', () => assert.strictEqual(S.fit({ ...list, budget: usd(100) }, 'usd', 25).enough, false));
t('no fit under budget', () => assert.strictEqual(S.fit({ ...list, budget: usd(5000) }, 'usd', 25), null));
t('mixed currency', () => assert.strictEqual(S.totals({ budget: usd(1000), items: [it({ name: 'A', est: zig(2500) }), it({ name: 'B', est: usd(100) })] }, 'usd', 25).total, 200));
t('no float drift', () => assert.strictEqual(S.lineTotal(it({ name: 'A', qty: 3, est: usd(10) }), 'usd', 25), 30));
t('weights round to a cent', () => assert.strictEqual(S.lineTotal(it({ name: 'A', qty: 1.255, est: usd(199) }), 'usd', 25), 250));
t('finish', () => {
  const before = { a: { name: 'A', cat: 'other', unit: '', log: [{ at: 1, shop: 'X', m: 150, c: 'usd' }] } };
  const r = S.finish(list, before, { shop: 'Market', at: 2, id: 't' });
  assert.strictEqual(S.tripTotal(r.trip, 'usd', 25), 350); assert.strictEqual(r.rest.length, 5); assert(r.rest.every((i) => !i.aside));
  assert.deepStrictEqual(S.history(r.prices, 'a').map((p) => p.m), [175, 150]); assert.strictEqual(before.a.log.length, 1);
});
t('search ignores the numbers you type', () => assert.strictEqual(S.search({ bread: { name: 'Bread', log: [] } }, '2 bre')[0].name, 'Bread'));
t('find looks on the list, in past prices, then in common groceries', () => {
  const l = { items: [it({ name: 'Bread', qty: 2 })] }, pr = { bread: { name: 'Bread', log: [] }, 'brown bread': { name: 'Brown bread', log: [] }, 'milk 1l': { name: 'Milk 1L', log: [] } };
  const f = S.find(l, pr, '2 bread 1.10');
  assert.deepStrictEqual([f.on.map((i) => i.name), f.past.map((p) => p.name), f.common], [['Bread'], ['Brown bread'], ['Bread flour']]);
  assert.deepStrictEqual(S.find(l, pr, 'milk').common, []);
  assert.deepStrictEqual(S.find(l, pr, 'b'), { on: [], past: [], common: [] });
});
t('packs', () => { const r = S.comparePacks({ m: 420, size: 2, unit: 'l' }, { m: 180, size: 750, unit: 'ml' }); assert.deepStrictEqual([r.best, r.unit, r.percent], [0, 'l', 13]); assert.strictEqual(S.comparePacks({ m: 1, size: 1, unit: 'kg' }, { m: 1, size: 1, unit: 'l' }), null); });
console.log(`${n} shop checks passed`);
