// Run: node test.mjs
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
import { createTransliterator } from "./translit.js";
const suggest = createTransliterator(readFileSync(new URL("words.txt", import.meta.url), "utf8"));
const top = {
  salam: "سلام", marhaba: "مرحبا", shukran: "شكراً", "7abibi": "حبيبي", "3arabi": "عربي", kaifak: "كيفك",
  ya3ni: "يعني", b5air: "بخير", kteer: "كتير",
  bil3arabi: "بالعربي", lil3amal: "للعمل", "3'ali": "غالي", alyom: "اليوم", sayyara: "سيارة",
};
for (const [lat, ar] of Object.entries(top)) assert.equal(suggest(lat)[0], ar, lat);
assert.deepEqual(suggest("2024"), ["2024"]);            // plain numbers stay numbers
assert.ok(suggest("xqzv").length === 1);               // no dictionary match still spells something
console.log("ok");
