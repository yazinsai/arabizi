// Arabizi (Latin/number chat Arabic) -> Arabic script.
// Search the input against a trie of Arabic words, where each Latin chunk can
// become one of several Arabic spellings, each with a cost. Score = word frequency - cost.

// latin arabic cost [where]; "-" = no letter (short vowel).  where: "" any, "^" word start only, "$" word end only
export const RULES = `
b ب 0|p ب .5|v ف .5|f ف 0|m م 0|n ن 0|l ل 0|r ر 0|w و 0|y ي 0|j ج 0|q ق 0|x كس 1
t ت 0|t ط 1|t ة 1.2 $|th ث 0|th ذ 1|th ته 1.5|d د 0|d ض 1|dh ذ 0|dh ض .5|dh ظ 1
s س 0|s ص 1|s ث 1.6|sh ش 0|ch ش .5|z ز 0|z ظ 1|z ذ 1.2|k ك 0|k ق 1.2|kh خ 0
g ج .3|g ق .5|g غ 1|gh غ 0|h ه 0|h ح .6|h ة .8 $|c ك .5|c س 1|ck ك 0
2 ء 0|2 أ 0|2 إ .3|2 ئ .4|2 ؤ .5|2 آ .5|3 ع 0|3' غ 0|5 خ 0|6 ط 0|6' ظ 0
7 ح 0|7' خ 0|8 ق 0|8 غ .5|9 ص 0|9' ض 0|9 ق 1
a - .3|a ا .3|a ع 1.6|a ة .4 $|a ى .6 $|an اً 0 $|an ان .3 $|a ا .2 ^|a أ 0 ^|a إ 1 ^|a ع 1 ^|a آ 1 ^
aa ا 0|aa آ .3 ^|aa عا 1|ah ة .2 $|ah اه .8 $|eh ة .3 $|e ة .6 $|e ي .6 $
e - .1|e ي .8|e ا 1|e إ .3 ^|e ا .5 ^|e أ .6 ^|e ع 1.6
i - .2|i ي .3|i إ .2 ^|i ا .5 ^|i ع 1.6|ee ي 0|ii ي 0|ie ي .3
o - .3|o و .3|o أ .4 ^|o ا .7 ^|o ع 1.6|oo و 0|ou و 0|u - .3|u و .3|u أ .5 ^|uu و 0
il ال .4|el ال .4|al ال .2|ai ي 0|ai أي 0 ^|ay أي 0 ^|ai اي .5|ay ي 0|ay اي .4|ei ي 0|ey ي 0|aw و 0|au و 0|aw او .5|ow و .3
`.trim().split(/[|\n]/).map(r => {
  const [lat, ar, cost, where = ""] = r.trim().split(" ");
  return { lat, ar: ar === "-" ? "" : ar, cost: +cost, where };
});
const VOWELS = /[aeiou]/;
// Attached prefixes: w(a)- and, b(i)- with, l(i)- for, f(a)- so, al- the.
const PREFIXES = [["wal", "وال"], ["wil", "وال"], ["wel", "وال"], ["bil", "بال"], ["bel", "بال"], ["bal", "بال"],
  ["lil", "لل"], ["fil", "فال"], ["al", "ال"], ["el", "ال"], ["il", "ال"],
  ["wa", "و"], ["w", "و"], ["bi", "ب"], ["b", "ب"], ["li", "ل"], ["l", "ل"], ["fa", "ف"], ["f", "ف"]];
const MAX_COST = 4;

export function createTransliterator(wordsText, rules = RULES) {
  const root = new Map();
  for (const line of wordsText.split("\n")) {
    const [w, f] = line.split(" ");
    if (!w || !/^[ء-ي]+$/.test(w)) continue;
    let node = root;
    for (const ch of w) node.has(ch) || node.set(ch, new Map()), (node = node.get(ch));
    node.freq = +f;
  }

  const rulesAt = (s, i) => rules.filter(r =>
    s.startsWith(r.lat, i) &&
    // A vowel at the start or next to another vowel needs a letter.
    (r.ar || (i > 0 && !VOWELS.test(s[i - 1]) && !VOWELS.test(s[i + 1] || ""))) &&
    (r.where !== "^" || i === 0) &&
    (r.where !== "$" || i + r.lat.length === s.length));

  // Walk input and trie together; collect complete words.
  function search(s) {
    const found = new Map();
    const walk = (i, node, out, cost) => {
      if (cost > MAX_COST) return;
      if (i === s.length) {
        if (node.freq) {
          const score = Math.log(node.freq) - 3 * cost;
          if (!found.has(out) || found.get(out) < score) found.set(out, score);
        }
        return;
      }
      // Doubled consonant (shadda): "bb" may be written once.
      const skip = s[i] === s[i + 1] && !VOWELS.test(s[i]) ? [0, 1] : [0];
      for (const d of skip) for (const r of rulesAt(s, i + d)) {
        let n = node;
        for (const ch of r.ar) if (!(n = n.get(ch))) break;
        const j = i + d + r.lat.length;
        const dropEnd = !r.ar && j === s.length ? 0.5 : 0; // final vowels are usually written
        if (n) walk(j, n, out + r.ar, cost + r.cost + dropEnd + (d ? 0.2 : 0));
      }
    };
    walk(0, root, "", 0);
    return found;
  }

  // Cheapest spelling by rules alone, for words not in the dictionary.
  function spell(s) {
    const best = [""];
    const cost = [0];
    for (let i = 0; i < s.length; i++) {
      if (cost[i] === undefined) continue;
      for (const r of rulesAt(s, i)) {
        const j = i + r.lat.length, c = cost[i] + r.cost;
        if (cost[j] === undefined || c < cost[j]) (cost[j] = c), (best[j] = best[i] + r.ar);
      }
      // Unknown character: keep it.
      if (cost[i + 1] === undefined) (cost[i + 1] = cost[i] + 5), (best[i + 1] = best[i] + s[i]);
    }
    return best[s.length];
  }

  return function suggest(latin, n = 8) {
    const s = latin.toLowerCase();
    if (!s || /^\d+$/.test(s)) return [latin];
    const found = search(s);
    for (const [lat, ar] of PREFIXES) {
      if (!s.startsWith(lat) || s.length - lat.length < 2) continue;
      // ال before a word that already has it doubles it up; skip those.
      for (const [w, score] of search(s.slice(lat.length)))
        if (!((ar.endsWith("ال") || ar === "ل") && w.startsWith("ال")) && !(found.get(ar + w) >= score - 3)) found.set(ar + w, score - 3);
    }
    const out = [...found].sort((a, b) => b[1] - a[1]).map(([w]) => w);
    const fallback = spell(s);
    if (!out.includes(fallback)) out.push(fallback);
    return out.slice(0, n);
  };
}
