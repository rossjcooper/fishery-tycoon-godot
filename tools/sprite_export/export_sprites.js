// Renders the web game's drawings into PNG sprite sheets for the Godot version.
// Usage (from the Godot project folder):
//   node tools/sprite_export/export_sprites.js ../fishery-tycoon/index.html assets/sprites
// Needs Node and Playwright (npm i -D playwright && npx playwright install chromium).
// Each sheet gets a .png (a grid of equal cells, safe to edit in any paint program as long
// as the grid stays put) and a .json listing every frame, its cell and its anchor point.
const fs = require('fs'), path = require('path');
const { chromium } = require('playwright');
const [indexPath, outDir = 'assets/sprites'] = process.argv.slice(2);
(async () => {
  let html = fs.readFileSync(indexPath, 'utf8');
  const marker = '/* ================= AUDIO';
  if (!html.includes(marker)) throw new Error('Could not find the AUDIO section in ' + indexPath);
  html = html.replace(marker, fs.readFileSync(path.join(__dirname, 'exporter_in_page.js'), 'utf8') + '\n' + marker);
  // Stop the game loop so it doesn't draw over the sheets.
  html = html.replace('<head>', '<head><script>window.requestAnimationFrame=()=>0</script>');
  const temp = path.join(path.dirname(path.resolve(indexPath)), '.sprite-export.html');
  fs.writeFileSync(temp, html);
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage();
    await page.route(/fonts\.(googleapis|gstatic)\.com/, route => route.abort());
    page.on('pageerror', e => console.error('Page error:', e.message));
    await page.goto('file://' + temp);
    await page.waitForFunction(() => typeof window.__exportSprites === 'function');
    const sheets = await page.evaluate(() => window.__exportSprites());
    fs.mkdirSync(outDir, { recursive: true });
    for (const [name, sheet] of Object.entries(sheets)) {
      fs.writeFileSync(path.join(outDir, name + '.png'), Buffer.from(sheet.png.split(',')[1], 'base64'));
      fs.writeFileSync(path.join(outDir, name + '.json'), JSON.stringify(sheet.meta, null, '\t') + '\n');
      console.log(`${name}: ${Object.keys(sheet.meta.frames).length} frames` + (sheet.warnings.length ? `  (touching the cell edge: ${sheet.warnings.join(', ')})` : ''));
    }
  } finally {
    await browser.close();
    fs.unlinkSync(temp);
  }
})();
