// Opens site/selftest.html in headless Chromium and waits for its five result boxes.
// Exit code 1 if any box says FAIL, a box never appears, or the page throws.
import { chromium } from "playwright";
import { pathToFileURL } from "node:url";
import path from "node:path";

const BOXES = ["SYSTEMS", "SLIDERS/RANGES", "STEP CHECKER", "PDE WORKING", "PDE SOLVER"];
const LIMIT_MS = Number(process.env.SELFTEST_LIMIT_MS || 300000);
const url = pathToFileURL(path.resolve("site/selftest.html")).href;

const browser = await chromium.launch(process.env.CHROME_PATH ? { executablePath: process.env.CHROME_PATH, args: ["--no-sandbox"] } : {});
const page = await browser.newPage({ viewport: { width: 1300, height: 900 } });
const errors = [];
page.on("pageerror", (e) => errors.push(String(e)));
await page.goto(url);

const t0 = Date.now();
let text = "", status = {};
while (Date.now() - t0 < LIMIT_MS) {
  await page.waitForTimeout(5000);
  text = await page.evaluate(() => Array.from(document.querySelectorAll("pre")).map((p) => p.textContent).join("\n-----\n"));
  status = {};
  for (const b of BOXES) {
    const m = new RegExp(b.replace("/", "\\/") + " (ALL ✓|FAIL)").exec(text);
    if (m) status[b] = m[1];
  }
  if (Object.keys(status).length === BOXES.length) break;
}
await browser.close();

let bad = false;
for (const b of BOXES) {
  const s = status[b] || "MISSING";
  console.log(`${b}: ${s}`);
  if (s !== "ALL ✓") bad = true;
}
console.log(`(${Math.round((Date.now() - t0) / 1000)} s)`);
if (bad) {
  console.log("\n--- failing lines ---");
  console.log(text.split("\n").filter((l) => /✗|FAIL|MISSING/.test(l)).slice(0, 60).join("\n"));
}
if (errors.length) { console.log("\n--- page errors ---\n" + errors.slice(0, 10).join("\n")); bad = true; }
process.exit(bad ? 1 : 0);
