// Renders the web game's drawings into PNG sprite sheets for the Godot version.
// Usage (from the Godot project folder):
//   node tools/sprite_export/export_sprites.js ../fishery-tycoon/index.html assets/sprites
// Needs Node, and either Playwright (npm i -D playwright && npx playwright install chromium)
// or an installed Chrome:  CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" node ...
// A last argument names the sheets to write (comma separated), so a hand-edited one isn't overwritten.
// Each sheet gets a .png (a grid of equal cells, safe to edit in any paint program as long
// as the grid stays put) and a .json listing every frame, its cell and its anchor point.
const fs = require('fs'), path = require('path'), os = require('os'), { execFileSync } = require('child_process');
const [indexPath, outDir = 'assets/sprites', only = ''] = process.argv.slice(2);
// Bobbins and floats move in game, so they're left out of the angler sprites: these swap their
// drawing code for a note of where they go.
const LEAVE_OUT = [
  ["ctx.strokeStyle='rgba(230,230,230,.6)';ctx.lineWidth=.5;ctx.beginPath();ctx.moveTo(hx,hy);ctx.lineTo(hx,hy+4-lift);ctx.stroke();", 'window.__gear.bobbins[i]=[hx,hy];'],
  ["ctx.fillStyle=i?'#3aa0ff':'#e8432e';ctx.fillRect(hx-.9,hy+3.5-lift,1.8,2.2);", ''],
  ["ctx.strokeStyle='rgba(235,235,235,.45)';ctx.lineWidth=.6;ctx.beginPath();ctx.moveTo(...tip);ctx.lineTo(fx,fy-1+bob);ctx.stroke();", 'window.__gear.float=[fx,fy];window.__gear.rod_tip=tip;'],
  ["ctx.fillStyle='rgba(255,255,255,.5)';ctx.beginPath();ctx.ellipse(fx,fy+bob,2.6,1.1,0,0,7);ctx.fill();ctx.fillStyle='#ff5a1f';ctx.fillRect(fx-.8,fy-3.2+bob,1.6,3);return", 'return'],
];
function renderWithChrome(html) {
  const folder = fs.mkdtempSync(path.join(os.tmpdir(), 'sprite-export-')), page = path.join(folder, 'page.html');
  fs.writeFileSync(page, html + '<script>document.title="";const out=document.createElement("pre");out.id="sheets";try{out.textContent=JSON.stringify(window.__exportSprites())}catch(error){out.textContent="Error: "+error.stack}document.body.replaceChildren(out)</script>');
  try {
    const dom = execFileSync(process.env.CHROME, ['--headless', '--disable-gpu', '--user-data-dir=' + path.join(folder, 'profile'), '--host-resolver-rules=MAP * ~NOTFOUND', '--dump-dom', 'file://' + page], { maxBuffer: 1 << 28, stdio: ['ignore', 'pipe', 'pipe'], timeout: 120000 }).toString();
    const found = dom.match(/<pre id="sheets">([^]*?)<\/pre>/);
    if (!found) throw new Error('Chrome did not render the sheets. It gave: ' + dom.slice(-300));
    if (found[1].startsWith('Error: ')) throw new Error(found[1]);
    return JSON.parse(found[1].replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&'));
  } finally { fs.rmSync(folder, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }); }
}
async function renderWithPlaywright(html) {
  const { chromium } = require('playwright');
  const temp = path.join(path.dirname(path.resolve(indexPath)), '.sprite-export.html');
  fs.writeFileSync(temp, html);
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage();
    await page.route(/fonts\.(googleapis|gstatic)\.com/, route => route.abort());
    page.on('pageerror', e => console.error('Page error:', e.message));
    await page.goto('file://' + temp);
    await page.waitForFunction(() => typeof window.__exportSprites === 'function');
    return await page.evaluate(() => window.__exportSprites());
  } finally {
    await browser.close();
    fs.unlinkSync(temp);
  }
}
(async () => {
  let html = fs.readFileSync(indexPath, 'utf8');
  const marker = '/* ================= AUDIO';
  if (!html.includes(marker)) throw new Error('Could not find the AUDIO section in ' + indexPath);
  html = html.replace(marker, fs.readFileSync(path.join(__dirname, 'exporter_in_page.js'), 'utf8') + '\n' + marker);
  // Stop the game loop so it doesn't draw over the sheets.
  html = html.replace('<head>', '<head><script>window.requestAnimationFrame=()=>0</script>');
  for (const [drawing, note] of LEAVE_OUT) {
    if (!html.includes(drawing)) throw new Error('The web game no longer draws this the same way: ' + drawing);
    html = html.replace(drawing, () => note);
  }
  const sheets = process.env.CHROME ? renderWithChrome(html) : await renderWithPlaywright(html);
  fs.mkdirSync(outDir, { recursive: true });
  for (const [name, sheet] of Object.entries(sheets)) {
    if (only && !only.split(',').includes(name)) continue;
    fs.writeFileSync(path.join(outDir, name + '.png'), Buffer.from(sheet.png.split(',')[1], 'base64'));
    fs.writeFileSync(path.join(outDir, name + '.json'), JSON.stringify(sheet.meta, null, '\t') + '\n');
    console.log(`${name}: ${Object.keys(sheet.meta.frames).length} frames` + (sheet.warnings.length ? `  (touching the cell edge: ${sheet.warnings.join(', ')})` : ''));
  }
})();
