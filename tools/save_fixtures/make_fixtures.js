// Makes the old saves that tests/test_saves.gd loads, and what the web game makes of them.
// Usage: node tools/save_fixtures/make_fixtures.js <path to the web game's git repo>
//
// tests/saves/<name>.json            a save from some version of the web game
// tests/saves/expected/<name>.json   { loaded, days }: the same save after the newest web
//                                    game's load(), then a snapshot after each day of play
//
// v6 and v7 saves are made by playing the version of index.html from that commit. The web
// repo's history starts at v6, so v1 to v5 are a v6 save with the later fields taken out.
const fs = require('fs'), path = require('path');
const { execFileSync } = require('child_process');
const { loadWebGame, snapshot } = require('../parity/web_sim');

const webRepo = process.argv[2];
const savesFolder = path.join(__dirname, '../../tests/saves');
const DAYS_TO_PLAY = 8;
const NEWEST = 'f53fca2';   // The web game the Godot sim matches.

const htmlAt = commit => execFileSync('git', ['-C', webRepo, 'show', commit + ':index.html'], { encoding: 'utf8', maxBuffer: 1e8 });

// The game rolls a few things with Math.random(); fix them so the fixtures are repeatable.
let randomState = 12345;
Math.random = () => (randomState = (randomState * 16807) % 2147483647) / 2147483647;

// Plays a fresh game: builds swims, accepts bookings and repairs the fence.
function play(commit, days, { packs = [], extraMoney = 0, answerRequests = true } = {}) {
  const { Sim } = loadWebGame(htmlAt(commit));
  Sim.s = Sim.fresh();
  if ('stockSeed' in Sim.s) { Sim.s.stockSeed = 1; Sim.initStock(Sim.s); }
  Sim.gen(Sim.s.seed);
  if (Sim.aerFix) Sim.aerFix();
  Sim.s.money += extraMoney;
  for (const t of Sim.map) { if (Sim.s.swims.length >= 6) break; if (Sim.canPlace(t.x, t.y).ok) Sim.place(t.x, t.y); }
  for (const pack of packs) { const result = Sim.buy(pack); if (!result.ok) throw new Error(`${pack}: ${result.why}`); }
  for (let day = 0; day < days; day++) {
    for (let hour = 0; hour < 24; hour++) {
      for (const event of Sim.advance(60)) if (event.t === 'raidStart') Sim.chase();
      if (answerRequests && day < days - 1) for (const request of [...Sim.s.requests]) Sim.accept(request.id);
    }
    for (let section = 0; section < 16; section++) if (Sim.s.fence[section] < 40) Sim.repair(section);
  }
  return Sim;
}

const copy = save => JSON.parse(JSON.stringify(save));
const without = (save, version, ...keys) => { const result = copy(save); result.v = version; for (const key of keys) delete result[key]; return result; };

const saves = {};

// v6, the oldest web game in the repo, and the versions before it.
saves.v6 = copy(play('0621c5a', 75, { packs: ['singles'], extraMoney: 1000 }).s);
saves.v5 = without(saves.v6, 5, 'water', 'aer', 'fence', 'otter', 'sec', 'poachWarn', 'incidents');
saves.v4 = without(saves.v5, 4, 'prices', 'peakPct', 'bookings', 'ledger', 'reviews', 'requests', 'inbox', 'autoAccept', 'nextMsg');
saves.v3 = without(saves.v4, 3, 'rep', 'anglers', 'nextAngler', 'records', 'stats');
saves.v2 = without(saves.v3, 2);
saves.v2.day = 500;
saves.v1 = without(saves.v2, 1, 'fish', 'nextFish', 'feed', 'spawnYr');

// v7 as it was when it was new, after other species arrived, and before species had equal records.
saves.v7_first = copy(play('d824577', 150).s);
let Sim = play('c5d1419^', 150, { packs: ['singles'], extraMoney: 3000 });
Sim.buyAer(); Sim.buyAer();
saves.v7_no_aerator_positions = copy(Sim.s);
saves.v7_one_record = copy(play('48b8029^', 150, { packs: ['singles', 'silvers100', 'perch'], extraMoney: 5000 }).s);

// The newest web game with as much going on as possible.
Sim = play(NEWEST, 280, { packs: ['singles', 'doubles', 'silvers100', 'perch', 'pike', 'barbel'], extraMoney: 9000 });
// Play on until a float angler is on the bank with a catch.
for (let hour = 0; hour < 480 && !Sim.s.anglers.some(a => a.st === 'float' && a.catches.length); hour++) {
  for (const request of Sim.s.requests.slice(0, -2)) Sim.accept(request.id);
  Sim.advance(60);
}
if (!Sim.s.anglers.some(a => a.st === 'float')) throw new Error('No float angler for v7_busy');
Sim.renameLake('Mill  Pool');
Sim.rename(Sim.s.fish.find(f => f.seen && f.name).id, 'Old Nosey');
Sim.s.pauseMenus = false;
Sim.s.speed = 10;
Sim.buySec('gate');
saves.v7_busy = copy(Sim.s);

Sim = play(NEWEST, 40, { packs: ['singles', 'silvers100'], extraMoney: 3000 });
Sim.net();
Sim.debug('raid'); Sim.debug('otterIn'); Sim.debug('tip');
Sim.s.water.dead = [{ name: 'A common carp', lb: 7.25 }];
saves.v7_netting_and_raid = copy(Sim.s);

Sim = play(NEWEST, 106, { packs: ['singles'], extraMoney: 3000 });
if (!Sim.s.snow) Sim.s.snow = 0.6;
Sim.s.autoAccept = true;
Sim.s.feed = 0; Sim.s.unfed = 20;
Sim.shut();
saves.v7_closed_by_owner = copy(Sim.s);

const fresh = loadWebGame(htmlAt(NEWEST)).Sim;
fresh.s = fresh.fresh(); fresh.s.stockSeed = 77; fresh.initStock(fresh.s); fresh.gen(fresh.s.seed); fresh.aerFix();
saves.v7_new_game = copy(fresh.s);

fs.mkdirSync(path.join(savesFolder, 'expected'), { recursive: true });
const newestHtml = htmlAt(NEWEST);
for (const [name, save] of Object.entries(saves)) {
  const text = JSON.stringify(save);
  // The same steps as the web game's start-up: load, map, aerators.
  const game = loadWebGame(newestHtml, text);
  game.Sim.s = game.load();
  if (game.Sim.s.day === 0 && save.day !== 0) throw new Error(`The web game couldn't load ${name}`);
  if (![0, 1, 10, 50].includes(game.Sim.s.speed)) game.Sim.s.speed = 1;
  game.Sim.gen(game.Sim.s.seed);
  for (const swim of game.Sim.s.swims) { const tile = game.Sim.tile(swim.x, swim.y); if (tile) tile.tree = false; }
  game.Sim.aerFix();
  const loaded = copy(game.Sim.s), days = [];
  for (let day = 0; day < DAYS_TO_PLAY; day++) {
    for (let hour = 0; hour < 24; hour++) game.Sim.advance(60);
    days.push(snapshot(game.Sim));
  }
  fs.writeFileSync(path.join(savesFolder, name + '.json'), text + '\n');
  fs.writeFileSync(path.join(savesFolder, 'expected', name + '.json'), JSON.stringify({ loaded, days }) + '\n');
  const s = loaded;
  console.log(`${name}: ${text.length} bytes, day ${s.day}, ${s.fish.length} fish, ${s.shoals.length} shoals, ${s.anglers.length} anglers, ${s.bookings.length} bookings, ${s.requests.length} requests, raid ${!!s.raid}, closed ${!!s.closed}, shut ${!!s.shut}, snow ${(s.snow || 0).toFixed(2)}`);
}
