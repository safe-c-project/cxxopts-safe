// usage: bun safe-cxx/count.ts <clang++> <sdk>
// Counts include/cxxopts.hpp's code lines (non-blank, not comment-only) and how many of them the checked build
// checks. A line is unchecked when the checked translation unit does not compile it (another preprocessor
// branch, or a #directive), when it is inside the body of a CXXOPTS_UNSAFE function, or when it is a template
// the checked translation unit never instantiates (listed below by signature).
import { readFileSync } from "fs";
import { spawnSync } from "child_process";

const [cxx, sdk] = process.argv.slice(2);
const root = new URL("..", import.meta.url).pathname;
const header = `${root}include/cxxopts.hpp`;
const lines = readFileSync(header, "utf8").split("\n");

// Lines the checked translation unit compiles: those the preprocessor emits for the header.
const pp = spawnSync(cxx, ["-E", "-fsafe-cxx", "-std=c++20", "-isysroot", sdk, `-I${root}include`,
  `${root}safe-cxx/cxxopts.cpp`], { encoding: "utf8", maxBuffer: 1 << 30 });
if (pp.status !== 0) throw new Error(pp.stderr);
const active = new Set<number>();
let file = "", line = 0;
for (const l of pp.stdout.split("\n")) {
  const m = l.match(/^# (\d+) "([^"]*)"/);
  if (m) { line = Number(m[1]); file = m[2]; continue; }
  if (file === header && l.trim() !== "") active.add(line);
  line++;
}

// Code lines: strip comments, skip blank ones.
const code: boolean[] = [];
let inBlock = false;
for (const raw of lines) {
  let l = raw;
  if (inBlock) { const e = l.indexOf("*/"); if (e < 0) { code.push(false); continue; } l = l.slice(e + 2); inBlock = false; }
  l = l.replace(/\/\*.*?\*\//g, "");
  const s = l.indexOf("/*"); if (s >= 0) { l = l.slice(0, s); inBlock = true; }
  l = l.replace(/\/\/.*$/, "").trim();
  code.push(l !== "");
}

// Body of the function whose declaration starts at line i: from i to the brace that closes its first '{'.
function bodyEnd(i: number): number {
  let depth = 0, opened = false;
  for (let j = i; j < lines.length; j++) {
    for (const c of lines[j].replace(/\/\/.*$/, "").replace(/'.'/g, "")) {
      if (c === "{") { depth++; opened = true; }
      else if (c === "}") { depth--; if (opened && depth === 0) return j; }
    }
    if (!opened && /;\s*$/.test(lines[j])) return j; // a declaration only
  }
  throw new Error(`no body end from line ${i + 1}`);
}

const unsafe = new Set<number>(), uninstantiated = new Set<number>();
const notInstantiated = [
  /^stringAppend\(String& s, Iterator begin, Iterator end\)/,
  /^\s*parse_positional\(Iterator begin, Iterator end/,
];
lines.forEach((l, i) => {
  if (/\bCXXOPTS_UNSAFE\b/.test(l) && !/^\s*#/.test(l) && !/^\s*\/\//.test(l)) {
    // The declaration may start on the line before (a template head stays checked).
    for (let j = i; j <= bodyEnd(i); j++) unsafe.add(j);
  }
  if (notInstantiated.some((r) => r.test(l))) {
    const start = /^\s*template/.test(lines[i - 1]) ? i - 1 : /^\s*template/.test(lines[i - 2]) ? i - 2 : i;
    for (let j = start; j <= bodyEnd(i); j++) uninstantiated.add(j);
  }
});

let total = 0, inactive = 0, nUnsafe = 0, nUninst = 0, checked = 0;
code.forEach((isCode, i) => {
  if (!isCode) return;
  total++;
  if (!active.has(i + 1)) inactive++;
  else if (unsafe.has(i)) nUnsafe++;
  else if (uninstantiated.has(i)) nUninst++;
  else checked++;
});
const pct = (n: number) => ((100 * n) / total).toFixed(1);
console.log(`code lines            ${total}`);
console.log(`not compiled (other branches, #directives) ${inactive} (${pct(inactive)}%)`);
console.log(`in CXXOPTS_UNSAFE bodies                   ${nUnsafe} (${pct(nUnsafe)}%)`);
console.log(`templates not instantiated                 ${nUninst} (${pct(nUninst)}%)`);
console.log(`checked               ${checked} (${pct(checked)}%)`);
