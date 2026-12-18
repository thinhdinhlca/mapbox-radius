#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

node --input-type=module <<'NODE'
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";
const read = file => readFileSync(file, "utf8");

const manifest = JSON.parse(read("glide.json"));
assert.equal(manifest.kind, "column");
assert.ok(Array.isArray(manifest.params) && manifest.result?.type);
const names = manifest.params.map(param => param.name);
assert.ok(names.every(name => typeof name === "string" && name.length > 0));
assert.equal(new Set(names).size, names.length, "Duplicate Glide parameter");

const scripts = [...read("index.html").matchAll(/<script\b[^>]*\bsrc=["']([^"']+)["']/gi)];
assert.deepEqual(scripts.map(match => match[1]), ["function.js", "driver.js"]);
let listener;
const window = { addEventListener(type, fn) { if (type === "message") listener = fn; } };
const context = vm.createContext({ window });
for (const [, filename] of scripts) {
  vm.runInContext(read(filename), context, { filename, timeout: 1000 });
}
assert.equal(typeof window.function, "function");
assert.equal(window.function.length, names.length, "Glide parameter count differs from function.js");
assert.equal(typeof listener, "function", "The driver must receive Glide messages");
let reply;
await listener({
  data: { key: "probe", params: names.map(() => ({ value: null })) },
  source: { postMessage(message) { reply = message; } },
});
assert.equal(reply?.key, "probe");
assert.ok(!reply.error && reply.result?.value?.startsWith("data:text/html"), "Expected an HTML data URI");
console.log("Verified the Glide definition, loader and a complete column request.");
NODE
