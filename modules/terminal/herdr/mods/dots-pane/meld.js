// meld: stacks, as the zellij plugin of that name made them. A stack is a
// column of panes of which one is open and the rest are folded down to their
// headers. herdr has no stacks of its own, so they are kept in shared state as
// ordered lists of panes and drawn with sizes: layout.resize takes tab panes
// too, so a folded pane is given a fixed height and the open one the stack's
// weight, which is the sum of its members' weights and so stays the same as
// panes open, fold and swap. [file:docs/manual/src/herdr.md]
//
// herdr doesn't tell mods where panes are or what size they have, but
// herdr-core keeps each tab's split tree on disk, written some 50 ms after a
// change; it is read once as an operation starts. Panes and focus a command
// changes show in panes() and focused() after one yield.

import * as fs from "fs/promises";
import { focused, home, panes, run, shared, setShared } from "herdr";

const KEY = "meld";
const BUSY = "meld.busy";
// A folded pane's height in logical px: its 32 px header, with room below.
const FOLDED = 34;
const TREE = () => `${home()}/.local/state/herdr-core/default/docs.json`;

// The stacks, without panes that have gone and stacks left with one pane.
export function stacks() {
  const live = new Set(panes().map(p => p.pane));
  return (shared(KEY) ?? [])
    .map(s => ({ panes: s.panes.filter(p => live.has(p)), open: s.open }))
    .filter(s => s.panes.length > 1)
    .map(s => ({ ...s, open: s.panes.includes(s.open) ? s.open : s.panes[0] }));
}

const save = all => setShared(KEY, all.filter(s => s.panes.length > 1));
export const stackOf = (all, pane) => all.find(s => s.panes.includes(pane));
// Cleared when an operation is done; the time limit only covers a lost one.
export const busy = () => Date.now() - (shared(BUSY) ?? 0) < 3000;

// Every pane of `pane`'s tab (only: each tab is laid out in shares of its
// own), where it is, its size ({weight} or {px}; none is weight 1) and the
// split it sits in.
async function tree(pane) {
  try {
    const doc = JSON.parse(await fs.readFile(TREE(), "utf8"));
    for (const space of doc?.["herdr-app"]?.value?.spaces ?? []) {
      for (const tab of space.tabs ?? []) {
        const out = {};
        lay(tab.root, 0, 0, 1, 1, out);
        if (out[pane]) return out;
      }
    }
  } catch {}
  return {};
}

// Rows share their width among their children by weight, columns their
// height. A folded pane is taken to have no height, and other fixed sizes
// (set by dragging a border) weight 1, as the tab's size in px is unknown.
const share = c => (c.size?.px != null ? (c.type === "block" && c.size.px <= FOLDED ? 0 : 1) : (c.size?.weight ?? 1));

function lay(node, x, y, w, h, out, parent = null) {
  if (!node) return;
  if (node.type === "block") {
    out[node.id] = { x, y, w, h, size: node.size, parent };
    return;
  }
  const kids = node.children ?? [];
  const total = kids.reduce((t, c) => t + share(c), 0) || 1;
  let at = 0;
  for (const c of kids) {
    const part = share(c) / total;
    if (node.type === "row") lay(c, x + at * w, y, part * w, h, out, node);
    else lay(c, x, y + at * h, w, part * h, out, node);
    at += part;
  }
}

// Only panes one above the other in the same column stack: a size is a share
// of the split its pane is in, so a folded height given to a pane in a row
// would be its width.
const column = (t, a, b) => t[a]?.parent?.type === "column" && t[a].parent === t[b]?.parent;

// The stacks, less those of this tab that span splits (made before that was
// checked), whose panes get their weight back.
function sound(t) {
  const all = stacks();
  const bad = all.filter(s => s.panes.every(p => t[p]) && !s.panes.every(p => column(t, p, s.panes[0])));
  for (const s of bad) for (const p of s.panes) size(p, { weight: 1 });
  return all.filter(s => !bad.includes(s));
}

const weight = (t, pane) => (t[pane]?.size?.px != null ? 0 : (t[pane]?.size?.weight ?? 1));
const stackWeight = (t, s) => s.panes.reduce((sum, p) => sum + weight(t, p), 0) || 1;

// The pane across the edge of `pane` in that direction that shares most of it.
function beside(t, pane, direction) {
  const me = t[pane];
  if (!me) return null;
  const tab = panes().find(p => p.pane === pane)?.tab;
  const live = new Set(panes().filter(p => p.tab === tab).map(p => p.pane));
  const near = (a, b) => Math.abs(a - b) < 1e-6;
  let best = null;
  let most = 1e-6;
  for (const [id, o] of Object.entries(t)) {
    const touches = { down: near(o.y, me.y + me.h), up: near(o.y + o.h, me.y), right: near(o.x, me.x + me.w), left: near(o.x + o.w, me.x) }[direction];
    if (id === pane || !touches || !live.has(id)) continue;
    const overlap = direction === "up" || direction === "down"
      ? Math.min(me.x + me.w, o.x + o.w) - Math.max(me.x, o.x)
      : Math.min(me.y + me.h, o.y + o.h) - Math.max(me.y, o.y);
    if (overlap > most) [best, most] = [id, overlap];
  }
  return best;
}

const size = (pane, s) => run("layout.resize", { id: pane, ...s });

// Draws a stack: the open pane gets weight `w`, the rest fold.
function draw(s, w) {
  for (const p of s.panes) size(p, p === s.open ? { weight: w } : { px: FOLDED });
}

// Opens a folded pane that gained focus. Busy meanwhile, so that a key
// pressed straight after waits for it.
export async function open(pane) {
  if (!stackOf(stacks(), pane)) return;
  setShared(BUSY, Date.now());
  try {
    const t = await tree(pane);
    const all = sound(t);
    const s = stackOf(all, pane);
    if (!s || s.open === pane) return;
    const w = stackWeight(t, s);
    s.open = pane;
    draw(s, w);
    save(all);
  } finally {
    setShared(BUSY, 0);
  }
}

// Out of the top or bottom of its stack, with half of the stack's weight.
function breakOut(all, s, pane, direction, w) {
  const i = s.panes.indexOf(pane);
  s.panes.splice(i, 1);
  s.open = s.panes[direction === "up" ? 0 : s.panes.length - 1];
  size(pane, { weight: w / 2 });
  if (s.panes.length > 1) draw(s, w / 2);
  else size(s.open, { weight: w / 2 });
  save(all);
}

// A lone pane joins the pane or stack next to it, on the side it came from,
// bringing its weight, if they share a column.
function join(all, t, pane, direction, other) {
  if (!column(t, pane, other)) return;
  const s = stackOf(all, other);
  if (s) {
    const edge = direction === "up" ? s.panes[s.panes.length - 1] : s.panes[0];
    if (edge !== other) return;
    const w = stackWeight(t, s) + weight(t, pane);
    direction === "up" ? s.panes.push(pane) : s.panes.unshift(pane);
    s.open = pane;
    draw(s, w);
  } else {
    const s = { panes: direction === "up" ? [other, pane] : [pane, other], open: pane };
    all.push(s);
    draw(s, weight(t, other) + weight(t, pane));
  }
  save(all);
}

// Into the column on that side, at the bottom of its stack. A pane only moves
// between columns by swapping places, so a placeholder is split off below the
// target's bottom pane to swap with. herdr focuses a new pane, so focus goes
// back in the same tick, before a frame shows it. The placeholder, left in the
// old place, is all but emptied before it closes: herdr hands a closed pane's
// weight to a neighbour, at some point after the old column is sized.
async function cross(cx, all, t, pane, direction) {
  const other = beside(t, pane, direction);
  if (!other) return;
  const target = stackOf(all, other);
  const anchor = target ? target.panes[target.panes.length - 1] : other;
  const old = stackOf(all, pane);
  const wTarget = target ? stackWeight(t, target) : weight(t, other);
  const wOld = old ? stackWeight(t, old) : 0;
  const before = new Set(panes().map(p => p.pane));
  run("pane.split", { pane: anchor, direction: "down", mod: "meld" });
  run("pane.focus", { pane });
  await cx.sleep(0);
  const slot = panes().find(p => !before.has(p.pane))?.pane;
  if (!slot) return;
  run("pane.swap", { pane, target: slot });
  const s = target ?? { panes: [other], open: other };
  if (!target) all.push(s);
  s.panes.push(pane);
  s.open = pane;
  draw(s, wTarget);
  size(slot, { weight: 1e-6 });
  run("pane.close", { pane: slot });
  if (old) {
    old.panes.splice(old.panes.indexOf(pane), 1);
    if (old.open === pane) old.open = old.panes[old.panes.length - 1];
    if (old.panes.length > 1) draw(old, wOld);
    else size(old.panes[0], { weight: wOld });
  }
  save(all);
}

// C-S-h/j/k/l. Up and down move a pane one place through its stack and out at
// its ends; a lone pane joins its neighbour. Left and right join the next
// column at the bottom.
async function move(cx, pane, direction) {
  const t = await tree(pane);
  const all = sound(t);
  if (direction === "left" || direction === "right") return cross(cx, all, t, pane, direction);
  const s = stackOf(all, pane);
  if (!s) {
    const other = beside(t, pane, direction);
    return other && join(all, t, pane, direction, other);
  }
  const w = stackWeight(t, s);
  const i = s.panes.indexOf(pane);
  const j = direction === "up" ? i - 1 : i + 1;
  if (j < 0 || j >= s.panes.length) return breakOut(all, s, pane, direction, w);
  run("pane.swap", { pane, target: s.panes[j] });
  [s.panes[i], s.panes[j]] = [s.panes[j], s.panes[i]];
  s.open = pane;
  draw(s, w);
  save(all);
}

// C-s t, as zellij's stacked new pane: a new pane, open at the bottom of the
// focused pane's stack, or stacked with the pane on its own. Split off below
// the bottom pane, it lands in the same column (a pane in a row is first put
// in a column of its own), and the stack keeps its weight.
async function add(cx, pane) {
  const t = await tree(pane);
  const all = sound(t);
  const s = stackOf(all, pane) ?? { panes: [pane], open: pane };
  const w = s.panes.length > 1 ? stackWeight(t, s) : weight(t, pane) || 1;
  const before = new Set(panes().map(p => p.pane));
  run("pane.split", { pane: s.panes[s.panes.length - 1], direction: "down" });
  await cx.sleep(0);
  const fresh = panes().find(p => !before.has(p.pane))?.pane;
  if (!fresh) return;
  if (s.panes.length === 1) all.push(s);
  s.panes.push(fresh);
  s.open = fresh;
  draw(s, w);
  save(all);
}

// Runs a stack key for `pane`. Every pane header receives it: the focused
// pane's runs it, after any operation still under way. While one is, focus
// moving to a folded pane doesn't open it.
export async function command(cx, name, pane) {
  if (focused()?.pane !== pane) return;
  while (busy()) await cx.sleep(5);
  setShared(BUSY, Date.now());
  try {
    if (name === "new") await add(cx, pane);
    const direction = name.startsWith("move-") && name.slice(5);
    if (["left", "down", "up", "right"].includes(direction)) await move(cx, pane, direction);
  } finally {
    setShared(BUSY, 0);
  }
}
