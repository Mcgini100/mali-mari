// Builds design/prototype.html from design/prototype.src.html by inlining the
// reference parser, the parser templates, the month-tree generator and the
// display font, so the prototype runs the same logic, data and type the app ships with.
// Usage: node tool/build_prototype.js
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..');
const src = fs.readFileSync(path.join(root, 'design/prototype.src.html'), 'utf8');
const parser = fs.readFileSync(path.join(__dirname, 'parser_reference.js'), 'utf8');
const tree = fs.readFileSync(path.join(__dirname, 'month_tree.js'), 'utf8');
const templates = JSON.stringify(JSON.parse(fs.readFileSync(path.join(root, 'assets/parser/templates.json'), 'utf8')));
const font = (name) => fs.readFileSync(path.join(root, 'assets/fonts', name)).toString('base64');

const marks = ['/*@@PARSER@@*/', '/*@@TEMPLATES@@*/', '/*@@TREE@@*/', '/*@@FONT600@@*/', '/*@@FONT500@@*/'];
for (const m of marks) if (!src.includes(m)) throw new Error(`placeholder ${m} missing from prototype.src.html`);
const out = src
  .replace('/*@@PARSER@@*/', () => parser)
  .replace('/*@@TEMPLATES@@*/', () => templates)
  .replace('/*@@TREE@@*/', () => tree)
  .replace('/*@@FONT600@@*/', () => font('Fraunces-SemiBold.ttf'))
  .replace('/*@@FONT500@@*/', () => font('Fraunces-Medium.ttf'));
fs.writeFileSync(path.join(root, 'design/prototype.html'), out);
console.log(`design/prototype.html written (${(out.length / 1024).toFixed(1)} KB)`);
