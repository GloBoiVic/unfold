// Small helpers so each board reads as a list of screens. Icons are simple
// stand-ins for SF Symbols. All entries shown are fictional (from the #49
// benchmark journal); durations and play positions are made up.

const svg = (d, extra = "") =>
  `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" ${extra}>${d}</svg>`;

const I = {
  search: svg('<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>'),
  mic: svg('<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>'),
  book: svg('<path d="M4 5a2 2 0 0 1 2-2h13v16H6a2 2 0 0 0-2 2z"/><path d="M4 21V5"/>'),
  play: svg('<path d="M7 4v16l13-8z" fill="currentColor" stroke="none"/>'),
  pause: svg('<path d="M7 4h4v16H7zM14 4h4v16h-4z" fill="currentColor" stroke="none"/>'),
  lock: svg('<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>'),
  ai: svg('<path d="M12 3c.6 3.9 2.1 5.4 6 6-3.9.6-5.4 2.1-6 6-.6-3.9-2.1-5.4-6-6 3.9-.6 5.4-2.1 6-6z"/><path d="M19 15c.3 1.8 1 2.6 2.8 2.9-1.8.3-2.5 1-2.8 2.8-.3-1.8-1-2.5-2.8-2.8 1.8-.3 2.5-1.1 2.8-2.9z"/>'),
  chev: svg('<path d="m6 9 6 6 6-6"/>'),
  right: svg('<path d="m9 6 6 6-6 6"/>'),
  back: svg('<path d="m15 6-6 6 6 6"/>'),
  clock: svg('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
  info: svg('<circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.5v.5"/>'),
  alert: svg('<circle cx="12" cy="12" r="9"/><path d="M12 7v6M12 16.5v.5"/>'),
  question: svg('<circle cx="12" cy="12" r="9"/><path d="M9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-.7.3-1 .9-1 1.7M12 17v.2"/>'),
  wave: svg('<path d="M3 12h2M7 8v8M11 5v14M15 8v8M19 10v4M21 12h0"/>'),
  calendar: svg('<rect x="4" y="5" width="16" height="16" rx="2"/><path d="M4 10h16M9 3v4M15 3v4"/>'),
  link: svg('<path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1"/><path d="M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"/>'),
  more: svg('<circle cx="5" cy="12" r="1.3" fill="currentColor"/><circle cx="12" cy="12" r="1.3" fill="currentColor"/><circle cx="19" cy="12" r="1.3" fill="currentColor"/>'),
  faceid: svg('<path d="M4 8V6a2 2 0 0 1 2-2h2M16 4h2a2 2 0 0 1 2 2v2M20 16v2a2 2 0 0 1-2 2h-2M8 20H6a2 2 0 0 1-2-2v-2M9 9v1M15 9v1M12 9v4h-1M9 16c1.7 1.3 4.3 1.3 6 0"/>'),
  quote: svg('<path d="M7 7h4v4c0 3-1.5 5-4 6M14 7h4v4c0 3-1.5 5-4 6"/>'),
  list: svg('<path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/>'),
  timeline: svg('<path d="M6 3v18"/><circle cx="6" cy="7" r="2"/><circle cx="6" cy="17" r="2"/><path d="M10 7h10M10 17h7"/>'),
  compare: svg('<rect x="3" y="5" width="7" height="14" rx="1.5"/><rect x="14" y="5" width="7" height="14" rx="1.5"/>'),
  share: svg('<path d="M12 3v12M8 7l4-4 4 4"/><path d="M5 12v7a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-7"/>'),
  doc: svg('<path d="M6 3h8l4 4v14H6z"/><path d="M14 3v4h4"/>'),
  stack: svg('<path d="M12 3 3 8l9 5 9-5z"/><path d="m3 13 9 5 9-5"/>'),
  sliders: svg('<path d="M4 7h10M18 7h2M4 17h4M12 17h8"/><circle cx="16" cy="7" r="2"/><circle cx="10" cy="17" r="2"/>'),
  gear: svg('<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.6 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.6-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>'),
};

const statusBar = () => `
  <div class="island"></div>
  <div class="status"><span>9:41</span><span class="r">
    <svg width="18" height="12" viewBox="0 0 18 12"><rect x="0" y="8" width="3" height="4" rx="1" fill="currentColor"/><rect x="5" y="5" width="3" height="7" rx="1" fill="currentColor"/><rect x="10" y="2" width="3" height="10" rx="1" fill="currentColor"/><rect x="15" y="0" width="3" height="12" rx="1" fill="currentColor"/></svg>
    <svg width="26" height="13" viewBox="0 0 26 13"><rect x=".5" y=".5" width="22" height="12" rx="3.5" fill="none" stroke="currentColor" opacity=".4"/><rect x="2" y="2" width="17" height="9" rx="2" fill="currentColor"/><rect x="24" y="4" width="2" height="5" rx="1" fill="currentColor" opacity=".4"/></svg>
  </span></div>`;

function phone({ dark = false, ax = false, body = "", bottom = "", overlay = "" }) {
  return `<div class="phone ${dark ? "dark" : ""} ${ax ? "ax" : ""}">${statusBar()}
    <div class="screen">${body}</div>${bottom}${overlay}</div>`;
}

// iOS 26 tab bar with Record and Journal, plus the separate search-role tab (Explore).
const tabs = (on = "record", extra = "") => `<div class="bottom">
  <div class="tabbar">
    <div class="tab ${on === "record" ? "on" : ""}">${I.mic}Record</div>
    <div class="tab ${on === "journal" ? "on" : ""}">${I.book}Journal</div>${extra}
  </div>
  <div class="roundbtn ${on === "explore" ? "on" : ""}">${I.search}</div></div>`;

// Explore selected: the tab bar folds into one button and the search field takes the bottom.
const exploreBottom = (q = "", { typing = false, ph = "Search your entries" } = {}) => `<div class="bottom">
  <div class="roundbtn">${I.book}</div>
  <div class="searchfield">${I.search}${q ? `<span class="q">${q}</span>${typing ? '<span class="caret"></span>' : ""}<span class="x"></span>` : `<span class="ph">${ph}</span>${typing ? '<span class="caret"></span>' : ""}`}</div></div>`;

const nav = (left = "", title = "", right = "") => `<div class="navbar">
  <div>${left}</div><div class="inline">${title}</div><div>${right}</div></div>`;
const navBtn = (icon) => `<div class="btn">${icon}</div>`;

const play = (t) => `<span class="play">${I.play}${t}</span>`;

function card({ date, when = "", play: p = "", txt, ft = "" }) {
  return `<div class="card"><div class="hd"><span class="date">${date}</span><span class="when">${when}</span>${p ? play(p) : ""}</div>
    <div class="txt">${txt}</div>${ft ? `<div class="ft">${ft}</div>` : ""}</div>`;
}

function quote({ date, when = "", play: p = "", txt, tag = "" }) {
  return `<div class="quote"><div class="qd"><b>${date}</b>${when ? `<span>${when}</span>` : ""}${tag ? `<span class="pill">${tag}</span>` : ""}${p ? play(p) : ""}</div>
    <div class="qt">“${txt}”</div></div>`;
}

const aiNote = (txt, label = "Written by on-device AI") =>
  `<div class="ai"><div class="al">${I.ai}${label}</div><div class="at">${txt}</div></div>`;

const scope = (label = "All time", extra = "") =>
  `<div class="scope"><span class="chip">${I.calendar}${label}${I.chev}</span>${extra}</div>`;

const lens = (on = "match") =>
  `<div class="seg"><div class="${on === "match" ? "on" : ""}">Best match</div><div class="${on === "time" ? "on" : ""}">Over time</div></div>`;

const askBtn = (t = "Answer from my entries", s = "On-device AI picks quotes from the matches below") =>
  `<div class="askbtn"><div class="ic">${I.ai}</div><div><div class="t">${t}</div><div class="s">${s}</div></div></div>`;

function col(phoneHtml, caption, { wide = false } = {}) {
  return `<div class="col ${wide ? "wide" : ""}">${phoneHtml}<div class="cap">${caption}</div></div>`;
}

function board(title, lede, rows) {
  document.body.innerHTML = `<div class="board"><h1>${title}</h1><p class="lede">${lede}</p>${rows
    .map((r) => `<div class="row">${r.join("")}</div>`)
    .join("")}</div>`;
}
