// The page over the export. All game text is set with textContent, never as HTML.
"use strict";

const SIZE = 32;
const $ = (id) => document.getElementById(id);
const map = $("map");
const tabs = [...document.querySelectorAll("[role=tab]")];

let index;
// Speaker rows in the order of the list's options.
let speakers = [];
const levels = new Map();
let level = 0;
let square = null; // [x, y]
let cell;

async function read(path) {
  const response = await fetch("data/" + path);
  if (!response.ok) throw new Error(`${path}: ${response.status} ${response.statusText}`);
  return response.json();
}

function report(error) {
  $("error").textContent = `Could not show the game: ${error.message}`;
  $("error").hidden = false;
}

function element(tag, text) {
  const made = document.createElement(tag);
  if (text !== undefined) made.textContent = text;
  return made;
}

function shape(tag, attributes) {
  const made = document.createElementNS("http://www.w3.org/2000/svg", tag);
  for (const [name, value] of Object.entries(attributes)) made.setAttribute(name, value);
  return made;
}

function figures(pictures) {
  return pictures.map(({ src, caption }) => {
    const figure = element("figure");
    const image = element("img");
    image.src = "data/" + src;
    image.alt = "";
    figure.append(image, element("figcaption", caption));
    return figure;
  });
}

function showTab(tab) {
  for (const other of tabs) {
    const chosen = other === tab;
    other.setAttribute("aria-selected", chosen);
    other.tabIndex = chosen ? 0 : -1;
    $(other.getAttribute("aria-controls")).hidden = !chosen;
  }
}

function drawMarks(data) {
  map.replaceChildren(shape("image", { href: "data/" + data.picture, width: SIZE, height: SIZE }));
  for (const { layer, dot, picture } of data.marks) {
    map.append(shape("circle", {
      class: `dot ${layer}`, cx: dot.x, cy: dot.y, r: dot.r, fill: dot.colour,
    }));
    if (picture) {
      map.append(shape("image", {
        class: `picture ${layer}`, href: "data/" + picture.src,
        x: picture.x, y: picture.y, width: picture.w, height: picture.h,
      }));
    }
  }
  map.append(shape("rect", { class: "chosen" }));
}

function sizeMap() {
  map.setAttribute("width", cell * SIZE);
  map.setAttribute("height", cell * SIZE);
  map.classList.toggle("pictured", cell >= index.zoom.pictures_from);
  const chosen = map.querySelector(".chosen");
  if (!chosen) return;
  chosen.style.display = square ? "" : "none";
  if (square) {
    const side = 1 - 1 / cell;
    for (const [name, value] of Object.entries({ x: square[0], y: square[1], width: side, height: side })) {
      chosen.setAttribute(name, value);
    }
  }
}

function showSquare() {
  const data = levels.get(level);
  const here = data && square;
  $("square-pictures").replaceChildren(...figures(here ? data.pictures[square.join(",")] ?? [] : []));
  $("square-text").textContent = here ? data.squares[square[1] * SIZE + square[0]] : index.ui.pick_square;
  sizeMap();
}

// Shows level `n` with the square `at` chosen, fetching the level the first time.
// False if another level was picked before this one arrived.
async function go(n, at) {
  const changed = n !== level || !map.firstChild;
  level = n;
  square = at;
  $("levels").selectedIndex = n;
  $("level-text").textContent = index.levels[n].text;
  if (changed) {
    map.replaceChildren();
    showSquare(); // the text of the level left behind must not stay
  }
  if (!levels.has(n)) levels.set(n, await read(`levels/${n}.json`));
  if (level !== n) return false;
  if (!map.firstChild) drawMarks(levels.get(n));
  showSquare();
  $("error").hidden = true;
  return true;
}

// Shows what a speaker says and where they lie.
async function chooseSpeaker(i) {
  const row = speakers[i];
  $("speakers").selectedIndex = i;
  $("speaker-text").textContent = row.text;
  $("speaker-text").scrollTop = 0;
  if (!(await go(row.level, [row.x, row.y]))) return;
  const view = $("map-scroll");
  view.scrollLeft = (row.x + 0.5) * cell - view.clientWidth / 2;
  view.scrollTop = (row.y + 0.5) * cell - view.clientHeight / 2;
}

async function clicked(event) {
  if (!levels.has(level)) return;
  const box = map.getBoundingClientRect();
  const x = Math.floor((event.clientX - box.left) / cell);
  const y = Math.floor((event.clientY - box.top) / cell);
  if (x < 0 || y < 0 || x >= SIZE || y >= SIZE) return;
  square = [x, y];
  showSquare();
  const body = speakers.findIndex((s) => s.level === level && s.x === x && s.y === y);
  if (body >= 0) {
    showTab($("tab_speakers"));
    if ($("speakers").selectedIndex !== body) await chooseSpeaker(body);
  } else if (!$("page_speakers").hidden) {
    // Leave the other tabs be, but this one would now be stale.
    showTab($("tab_square"));
  }
}

function fillSet() {
  $("gallery").replaceChildren(...figures(index.sets[$("sets").selectedIndex]?.pictures ?? []));
  $("gallery").scrollTop = 0;
}

async function start() {
  index = await read("index.json");
  const { ui, zoom } = index;
  cell = zoom.start;

  for (const tab of tabs) tab.textContent = ui[tab.id];
  $("monsters-label").textContent = ui.monsters;
  $("items-label").textContent = ui.items;
  $("map-note").textContent = ui.map_note;
  $("speaker-text").textContent = ui.pick_speaker;
  $("game-text").textContent = index.game;

  $("levels").append(...index.levels.map((l) => element("option", l.label)));
  for (const { heading, rows } of index.speakers) {
    const group = element("optgroup");
    group.label = heading;
    group.append(...rows.map((r) => element("option", r.label)));
    $("speakers").append(group);
    speakers.push(...rows);
  }
  $("speakers").selectedIndex = -1;
  $("sets").append(...index.sets.map((s) => element("option", s.label)));
  fillSet();

  for (const tab of tabs) tab.addEventListener("click", () => showTab(tab));
  $("tabs").addEventListener("keydown", (event) => {
    const at = tabs.indexOf(event.target);
    const to = { ArrowLeft: at - 1, ArrowRight: at + 1, Home: 0, End: tabs.length - 1 }[event.key];
    if (at < 0 || to === undefined) return;
    event.preventDefault();
    const tab = tabs[(to + tabs.length) % tabs.length];
    showTab(tab);
    tab.focus();
  });
  showTab(tabs[0]);

  $("levels").addEventListener("change", () => go($("levels").selectedIndex, null).catch(report));
  $("speakers").addEventListener("change", () => chooseSpeaker($("speakers").selectedIndex).catch(report));
  $("sets").addEventListener("change", fillSet);
  map.addEventListener("click", (event) => clicked(event).catch(report));
  for (const [id, step] of [["zoom-out", -zoom.step], ["zoom-in", zoom.step]]) {
    $(id).addEventListener("click", () => {
      cell = Math.min(zoom.max, Math.max(zoom.min, cell + step));
      sizeMap();
    });
  }
  for (const layer of ["monsters", "items"]) {
    const show = () => map.classList.toggle(`no-${layer}`, !$(layer).checked);
    $(layer).addEventListener("change", show);
    show(); // a reloaded page may keep the box unticked
  }

  await go(0, null);
}

start().catch(report);
