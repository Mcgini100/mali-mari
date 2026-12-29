// Builds design/shop.html from design/shop.src.html by inlining the shop logic
// (tool/shop_reference.js) and the display font. Usage: node tool/build_shop.js
const fs = require('fs'), path = require('path');
const at = (p) => path.join(__dirname, '..', p);
let out = fs.readFileSync(at('design/shop.src.html'), 'utf8');
for (const [mark, text] of [['/*@@SHOP@@*/', fs.readFileSync(at('tool/shop_reference.js'), 'utf8')], ['/*@@FONT600@@*/', fs.readFileSync(at('assets/fonts/Fraunces-SemiBold.ttf')).toString('base64')]]) {
  if (!out.includes(mark)) throw new Error(`placeholder ${mark} missing`);
  out = out.replace(mark, () => text);
}
fs.writeFileSync(at('design/shop.html'), out);
console.log(`design/shop.html written (${(out.length / 1024).toFixed(1)} KB)`);
