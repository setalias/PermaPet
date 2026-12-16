// Checks every game event name GoFish listens to against Forever's event list
// (tools/forever-api/forever-api.json). Event names are written in UPPER_SNAKE_CASE string
// literals passed to PYB.On(...) or listed in a table of events (*_EVENTS = { ... }).
// Adapted from BagsNasty's tools/check-events.js.
// Usage: node tools/check-events.js <addon folder>
const fs = require("fs");
const path = require("path");

const api = JSON.parse(fs.readFileSync(path.join(__dirname, "forever-api", "forever-api.json"), "utf8"));
const events = new Set(api.events);
const internal = new Set([]);

const root = process.argv[2] || ".";
let problems = 0;
let checked = 0;
for (const file of fs.readdirSync(root)) {
  if (!file.endsWith(".lua")) continue;
  const src = fs.readFileSync(path.join(root, file), "utf8");
  const names = new Set();
  for (const m of src.matchAll(/\bOn\(\s*"([A-Z0-9_]+)"/g)) names.add(m[1]);
  for (const block of src.matchAll(/_EVENTS\s*=\s*\{([^}]*)\}/g)) {
    for (const m of block[1].matchAll(/"([A-Z0-9_]+)"/g)) names.add(m[1]);
  }
  for (const name of names) {
    checked++;
    if (!events.has(name) && !internal.has(name)) {
      console.log(`${file}: unknown event ${name}`);
      problems++;
    }
  }
}
if (problems) process.exit(1);
console.log(`check-events: ${checked} event names known to Forever ${api.version}`);
