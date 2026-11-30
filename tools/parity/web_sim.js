// Runs the web game's Sim in Node, without its drawing code. Shared by the parity
// test and the save fixtures.

// html: the text of the web game's index.html. savedText: what its load() finds in
// localStorage (null for no save). Returns the game's own { Sim, load }.
function loadWebGame(html, savedText = null) {
  const start = html.indexOf('<script>') + 8, end = html.indexOf('/* ================= VIEW');
  const documentStub = { getElementById: () => null };
  const storageStub = { getItem: () => savedText, setItem: () => {} };
  return new Function('document', 'localStorage', 'window', html.slice(start, end) + '\nreturn { Sim, load };}')(documentStub, storageStub, {});
}

// The numbers the tests compare. BalanceRunner.snapshot() is the Godot version.
function snapshot(Sim) {
  const s = Sim.s;
  return {
    day: s.day, money: s.money, rep: s.rep,
    fish: s.fish.map(f => [f.id, f.sp, f.lb, f.health, f.wary || 0, f.name]),
    shoals: s.shoals.map(g => [g.id, g.sp, g.n, g.lb]),
    anglers: s.anglers.length, bookings: s.bookings.length, requests: s.requests.length,
    inbox: s.inbox.length, reviews: s.reviews.length,
    oxygen: s.water.do, algae: s.water.algae, fence: s.fence.reduce((a, v) => a + v, 0),
    record: s.records.big ? s.records.big.lb : 0, otter: s.otter.state, nextAngler: s.nextAngler,
  };
}

module.exports = { loadWebGame, snapshot };
