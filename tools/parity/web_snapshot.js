// Parity test, web side: plays the web game's Sim with a policy and prints one
// JSON snapshot per day. tools/parity/run_parity.sh runs this and the Godot side
// (parity_snapshot.gd) with the same policy and seed, then compares them.
// Usage: node web_snapshot.js <path to web index.html> <policy> <years> <stock seed>
// Same policies as tools/balance_runner.gd, including "mixed" (stock + every other species).
const fs = require('fs');
const [file, policy = 'tend', years = '2', seedArg = '1'] = process.argv.slice(2);
const src = fs.readFileSync(file, 'utf8');
const start = src.indexOf('<script>') + 8, end = src.indexOf('/* ================= VIEW');
const Sim = new Function('document', 'localStorage', 'window', src.slice(start, end) + '\nreturn Sim;}')({ getElementById: () => null }, { getItem: () => null, setItem: () => {} }, {});

Sim.s = Sim.fresh(); Sim.s.stockSeed = +seedArg; Sim.initStock(Sim.s); Sim.gen(Sim.s.seed);
const s = Sim.s;
for (const t of Sim.map) { if (s.swims.length >= 6) break; if (Sim.canPlace(t.x, t.y).ok) Sim.place(t.x, t.y); }
const tend = ['tend', 'tendAer', 'stock', 'mixed'].includes(policy);
if (policy === 'stock' || policy === 'mixed') { Sim.net(); for (const p of ['singles', 'singles', 'doubles', 'doubles']) Sim.buy(p); }
if (policy === 'mixed') { s.money += 5000; for (const p of ['silvers100', 'perch', 'pike', 'barbel']) Sim.buy(p); }
const out = [];
for (let d = 0; d < +years * 120; d++) {
  for (let h = 0; h < 24; h++) {
    const ev = Sim.advance(60);
    for (const e of ev) if (e.t === 'raidStart' && tend) Sim.chase();
    if (tend || policy === 'accept') for (const q of [...s.requests]) Sim.accept(q.id);
  }
  if (tend) {
    for (let i = 0; i < 16; i++) if (s.fence[i] < 40) Sim.repair(i);
    if (policy === 'tendAer' && s.aer.n < 1 && s.money > 600) Sim.buyAer();
  }
  if (policy === 'neglect' && d === 0) s.feed = 0;
  out.push(JSON.stringify({
    day: s.day, money: s.money, rep: s.rep,
    fish: s.fish.map(f => [f.id, f.sp, f.lb, f.health, f.wary || 0, f.name]),
    shoals: s.shoals.map(g => [g.id, g.sp, g.n, g.lb]),
    anglers: s.anglers.length, bookings: s.bookings.length, requests: s.requests.length,
    inbox: s.inbox.length, reviews: s.reviews.length,
    oxygen: s.water.do, algae: s.water.algae, fence: s.fence.reduce((a, v) => a + v, 0),
    record: s.records.big ? s.records.big.lb : 0, otter: s.otter.state, nextAngler: s.nextAngler,
  }));
}
console.log(out.join('\n'));
