// Crick Routes live follow page (decision #7). Reads one match by the id in the link, without
// signing in, while the scorer's link is live, and updates as each ball is scored. No analytics,
// no ads, no cookies: the only requests are this site, Google's Firebase library and Firestore.
import { initializeApp } from 'https://www.gstatic.com/firebasejs/12.19.0/firebase-app.js';
import { getFirestore, connectFirestoreEmulator, doc, collection, onSnapshot } from 'https://www.gstatic.com/firebasejs/12.19.0/firebase-firestore.js';
import { matchIdFromUrl, scoreboard, snapshotKind } from './follow-core.js';

const $ = (id) => document.getElementById(id);

function el(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text != null) node.textContent = text;  // never innerHTML: names come from the cloud
  return node;
}

function show(view) {
  for (const id of ['loading', 'message', 'live']) $(id).hidden = id !== view;
}

function message(title, body) {
  $('message-title').textContent = title;
  $('message-body').textContent = body;
  document.title = `${title} · Crick Routes`;
  show('message');
}

const EXPIRED = ['Link expired', 'This live link has expired or the scorer turned it off. Ask them for a new one.'];

let match = null;
let offline = false;
let lineup = {};
let stopAll = () => {};

function render() {
  if (!match) return;
  const board = scoreboard(match, lineup, Date.now());
  if (board.state !== 'live') {
    stopAll();
    return message(...EXPIRED);
  }
  document.title = `${board.title} · Live · Crick Routes`;
  $('title').textContent = board.title;
  $('status').textContent = board.result ?? board.status;
  $('status').dataset.live = String(board.status === 'Live' && !board.result);
  $('expiry').textContent = board.expiry;

  const totals = $('totals');
  totals.replaceChildren(...board.innings.map((inn) => {
    const row = el('div', 'total');
    row.append(el('span', 'team', inn.team), el('span', 'score', `${inn.score}`), el('span', 'overs', `(${inn.overs})`));
    return row;
  }));
  const chase = board.innings.at(-1)?.chase;
  $('chase').textContent = !board.result && chase ? chase : '';

  const current = $('current');
  current.hidden = !board.current;
  if (board.current) {
    const rows = [];
    for (const [who, star] of [[board.current.striker, ' *'], [board.current.nonStriker, '']]) {
      if (!who) continue;
      const row = el('div', 'line');
      row.append(el('span', null, who.name + star), el('span', 'num', `${who.runs} (${who.balls})`));
      rows.push(row);
    }
    if (board.current.bowler) {
      const row = el('div', 'line muted');
      row.append(el('span', null, board.current.bowler.name), el('span', 'num', board.current.bowler.figures));
      rows.push(row);
    }
    const over = el('div', 'over');
    over.setAttribute('aria-label', 'This over');
    for (const ball of board.thisOver) {
      over.append(el('span', `ball${ball.includes('W') ? ' wicket' : ball === '4' || ball === '6' ? ' boundary' : /wd|nb|b|lb/.test(ball) ? ' extra' : ''}`, ball));
    }
    current.replaceChildren(...rows, ...(board.thisOver.length ? [over] : []));
  }

  $('cards').replaceChildren(...board.innings.map((inn) => {
    const card = el('details', 'card');
    card.open = inn === board.innings.at(-1);
    card.append(el('summary', null, `${inn.team} ${inn.score} (${inn.overs})`));
    const bat = el('table', 'bat');
    bat.append(header(['Batter', 'R', 'B', '4s', '6s']));
    for (const b of inn.batters) {
      const tr = el('tr');
      const who = el('td');
      who.append(el('div', null, b.name + (b.onStrike ? ' *' : '')), el('div', 'how', b.how));
      tr.append(who, el('td', 'num', String(b.runs)), el('td', 'num', String(b.balls)), el('td', 'num', String(b.fours)), el('td', 'num', String(b.sixes)));
      bat.append(tr);
    }
    const bowl = el('table');
    bowl.append(header(['Bowler', 'O-M-R-W']));
    for (const w of inn.bowlers) {
      const tr = el('tr');
      tr.append(el('td', null, w.name), el('td', 'num', w.figures));
      bowl.append(tr);
    }
    card.append(bat, el('p', 'muted small', inn.extras), bowl);
    return card;
  }));
  if (offline) {
    $('updated').textContent = 'Offline: showing the last score received. It updates again when you\'re back online.';
  } else {
    $('updated').textContent = `Updated ${new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' })}`;
  }
  show('live');
}

function header(cells) {
  const tr = el('tr');
  cells.forEach((c, i) => tr.append(el('th', i === 0 ? null : 'num', c)));
  return tr;
}

async function start() {
  const id = matchIdFromUrl(location.href);
  if (!id) return message('No match in this link', 'Open the live link the scorer shared with you. It ends with ?m= and the match code.');
  let config;
  try {
    // Firebase Hosting serves this project's public web config here.
    config = await (await fetch('/__/firebase/init.json')).json();
  } catch {
    return message('Can\'t load the live score', 'The page couldn\'t connect. Check your internet and refresh.');
  }
  // The SDK's default memory cache, on purpose: no IndexedDB copy of the match left on a
  // viewer's device, and a reload costs only about 1 + players reads (docs/FIREBASE.md "Caching").
  const db = getFirestore(initializeApp(config));
  // Local preview against the Firestore emulator (firebase/README.md); never on the real site.
  if (['localhost', '127.0.0.1'].includes(location.hostname)) connectFirestoreEmulator(db, '127.0.0.1', 8080);
  const failed = () => { stopAll(); message(...EXPIRED); };
  // With metadata changes, the page also hears when it goes offline or comes back.
  const unsubMatch = onSnapshot(doc(db, 'matches', id), { includeMetadataChanges: true }, (snap) => {
    const kind = snapshotKind(snap.exists(), snap.metadata.fromCache);
    if (kind === 'gone') return failed();
    if (kind === 'waiting') {
      // Offline before the first answer: an unknown match isn't an expired one.
      if (!match) $('loading').querySelector('p').textContent = 'Waiting for a connection…';
      return;
    }
    offline = kind === 'offline';
    match = snap.data();
    render();
  }, failed);
  const unsubLineup = onSnapshot(collection(db, 'matches', id, 'lineup'), (snap) => {
    lineup = Object.fromEntries(snap.docs.map((d) => [d.id, d.data()]));
    render();
  }, () => {});
  // Notice expiry even when nothing is being scored.
  const timer = setInterval(render, 30_000);
  stopAll = () => { unsubMatch(); unsubLineup(); clearInterval(timer); };
}

start();
