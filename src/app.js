(function(){
"use strict";
/* ---------- helpers ---------- */
const $ = (s, r=document) => r.querySelector(s);
const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;","\"":"&quot;","'":"&#39;"}[c]));
const DUR = [5,10,15,20,30,45];
const DAY = 864e5;
const dayKey = d => { const x = new Date(d); return x.getFullYear()+"-"+String(x.getMonth()+1).padStart(2,"0")+"-"+String(x.getDate()).padStart(2,"0"); };
const startOfDay = d => { const x = new Date(d); x.setHours(0,0,0,0); return x.getTime(); };
const fmtClock = s => { s = Math.max(0, Math.round(s)); return D(Math.floor(s/60)+":"+String(s%60).padStart(2,"0")); };
const D = x => L() === "en" ? String(x) : String(x).replace(/[0-9]/g, d => "०१२३४५६७८९"[d]);
const uid = () => Date.now().toString(36)+Math.random().toString(36).slice(2,7);

/* ---------- state ---------- */
const DEFAULT = () => ({ v:1, profile:{ onboarded:false, lang:"mr", name:"", exp:"never", goals:[], avail:10, tech:"breath", tod:"morning", createdAt:Date.now() },
  theme:"system", reminder:{ on:true, time:"07:00" }, weekly:5,
  plan:{ min:5, since:Date.now(), dismissedAt:0 },
  lessons:{}, saved:[], sessions:[], lastPos:null, guidedPos:{}, badges:{}, wisdom:{ read:{}, quiz:{}, chal:{}, tests:[] }, sound:{ music:"tanpura", nature:"river" }, mix:{ voice:90, music:55, nature:50, bell:70 }, voiceName:"female", daily:{}, cv:2 });
let S = DEFAULT();
let J = { entries:[] };
const ui = { wCat:"", wSrc:"", wQ:"", wl:null, wPick:null, wt:null, view:"today", lesson:null, step:0, learnTab:"course", techQ:"", techTag:"", ob:0, quizPick:null, timer:{min:10, interval:0, amb:"none", silent:false}, confirm:null };

/* ---------- i18n ---------- */
const L = () => (S && S.profile && S.profile.lang === "en") ? "en" : "mr";
const LOC = () => L() === "en" ? "en-IN" : "mr-IN";
const t = (k, v) => { let s = (STR[L()] || {})[k]; if (s == null) s = STR.mr[k]; if (s == null) return k; if (v) for (const n in v) s = s.split("{"+n+"}").join(D(v[n])); return s; };
const C = () => CONTENT[L()] || CONTENT.mr;
const lessonsArr = () => COURSE.lessons;

/* ---------- content language: Marathi originals + English overlay (EN, from src/en/*.json) ---------- */
const BASE = { COURSE: JSON.parse(JSON.stringify(COURSE)), WISDOM: JSON.parse(JSON.stringify(WISDOM)), SCRIPTS: JSON.parse(JSON.stringify(SCRIPTS)), TECH: JSON.parse(JSON.stringify(CONTENT.mr.techniques)) };
function overlay(base, over){
  if (over == null) return JSON.parse(JSON.stringify(base));
  if (Array.isArray(base)) {
    if (!base.length || base.every(x => x == null || typeof x !== "object")) return Array.isArray(over) && over.length ? over.slice() : base.slice();
    return base.map((x, i) => overlay(x, Array.isArray(over) ? over[i] : (x && x.id != null ? over[x.id] : null)));
  }
  if (base && typeof base === "object") { const o = {}; Object.keys(base).forEach(k => { o[k] = overlay(base[k], over[k]); }); return o; }
  return (typeof over === typeof base && over !== "") ? over : base;
}
let contentLang = "mr";
function applyContentLang(){
  const lang = L(); if (lang === contentLang) return; contentLang = lang;
  const en = lang === "en" && typeof EN !== "undefined" ? EN : {};
  const c = overlay(BASE.COURSE, en.course); COURSE.levels = c.levels; COURSE.books = c.books; COURSE.lessons = c.lessons;
  const w = overlay(BASE.WISDOM, en.wisdom); WISDOM.cats = w.cats; WISDOM.srcs = w.srcs; WISDOM.lessons = w.lessons;
  const sc = overlay(BASE.SCRIPTS, en.scripts); Object.keys(sc).forEach(k => { SCRIPTS[k] = sc[k]; });
  CONTENT.en = { techniques: overlay(BASE.TECH, en.techniques) }; CONTENT.mr = Object.assign(CONTENT.mr, { techniques: BASE.TECH });
}
const lessonIdx = id => lessonsArr().findIndex(l => l.id === id);

/* ---------- persistence ---------- */
const LS_KEY = "sthira.v1";
const Store = {
  mode:"local", db:null, uid:null, name:"", chain:Promise.resolve(), timer:null, jtimer:null, failed:false,
  readLocal(){ try { const r = localStorage.getItem(LS_KEY); return r ? JSON.parse(r) : null; } catch(e){ return null; } },
  writeLocal(){ try { localStorage.setItem(LS_KEY, JSON.stringify({ S, J })); } catch(e){} },
  async connect(){
    try {
      if (!window.claude || !window.claude.use) return false;
      const [db, user] = await Promise.all([window.claude.use("db"), window.claude.use("user")]);
      if (!db || !user) return false;
      const id = await user.id(); if (!id) return false;
      this.db = db; this.uid = id; this.mode = "cloud";
      try { const me = await user.me(); this.name = me.name || ""; } catch(e){}
      return true;
    } catch(e){ return false; }
  },
  ref(k){ return this.db.doc("data/users/"+this.uid+"/"+k); },
  async loadRemote(){
    const [a, b] = await Promise.all([this.ref("state").get(), this.ref("journal").get()]);
    return { S: a.exists ? a.data() : null, J: b.exists ? b.data() : null };
  },
  queue(which){
    this.writeLocal();
    if (this.mode !== "cloud") return;
    const key = which === "journal" ? "jtimer" : "timer";
    clearTimeout(this[key]);
    this[key] = setTimeout(() => this.push(which), 700);
  },
  push(which){
    const body = JSON.parse(JSON.stringify(which === "journal" ? J : S));
    this.chain = this.chain.then(() => this.ref(which === "journal" ? "journal" : "state").set(body)).then(() => { this.failed = false; }).catch(e => {
      if (!this.failed) toast(t("sync_err")); this.failed = true;
      if (e && e.code === "unavailable") setTimeout(() => this.push(which), 4000 + Math.random()*2000);
    });
  }
};
const save = () => { S.prefsAt = Date.now(); Store.queue("state"); Cloud.schedule(); };
const saveJ = () => { Store.queue("journal"); Cloud.schedule(); };

/* ---------- account + sync (Supabase: email/password auth, one row per user) ---------- */
const SB = { url: "https://fibzdavatlvqdtzwhlhx.supabase.co", key: "sb_publishable_mG3M1Y3ArJoCxCnbFIyQFQ_CKHKpksf" };
const AUTH_KEY = "sthira.auth";
const Cloud = {
  sess: null, busy: false, again: false, timer: null, lastSync: 0, status: "idle",
  init(){ try { this.sess = JSON.parse(localStorage.getItem(AUTH_KEY) || "null"); this.lastSync = +localStorage.getItem(AUTH_KEY + ".last") || 0; } catch(e){} },
  keep(){ try { this.sess ? localStorage.setItem(AUTH_KEY, JSON.stringify(this.sess)) : localStorage.removeItem(AUTH_KEY); localStorage.setItem(AUTH_KEY + ".last", String(this.lastSync)); } catch(e){} },
  get on(){ return !!(this.sess && this.sess.user); },
  async call(path, { method = "GET", body, token, headers = {} } = {}){
    let r;
    try {
      r = await fetch(SB.url + path, { method, headers: Object.assign({ apikey: SB.key, "Content-Type": "application/json", Authorization: "Bearer " + (token || SB.key) }, headers), body: body ? JSON.stringify(body) : undefined });
    } catch(e){ const err = new Error("net"); err.code = "network"; throw err; }
    const txt = await r.text(); let j = null; try { j = txt ? JSON.parse(txt) : null; } catch(e){}
    if (!r.ok) { const err = new Error((j && (j.msg || j.message || j.error_description)) || ("HTTP " + r.status)); err.status = r.status; err.code = (j && (j.error_code || j.code || j.error)) || ""; throw err; }
    return j;
  },
  adopt(j){
    if (!j || !j.access_token) return false;
    this.sess = { access_token: j.access_token, refresh_token: j.refresh_token, expires_at: j.expires_at || Math.floor(Date.now()/1000) + (j.expires_in || 3600), user: { id: j.user.id, email: j.user.email } };
    this.keep(); return true;
  },
  async token(){
    if (!this.sess) throw Object.assign(new Error("signed out"), { code: "signed_out" });
    if (this.sess.expires_at - 60 > Date.now()/1000) return this.sess.access_token;
    try { const j = await this.call("/auth/v1/token?grant_type=refresh_token", { method: "POST", body: { refresh_token: this.sess.refresh_token } }); this.adopt(j); return this.sess.access_token; }
    catch(e){ if (e.status === 400 || e.status === 401) { this.sess = null; this.keep(); toast(t("ac_expired")); render(); } throw e; }
  },
  async signIn(email, password){
    const j = await this.call("/auth/v1/token?grant_type=password", { method: "POST", body: { email, password } });
    this.adopt(j); await this.sync(true); return "in";
  },
  async signUp(email, password){
    const j = await this.call("/auth/v1/signup?redirect_to=" + encodeURIComponent(location.origin + location.pathname), { method: "POST", body: { email, password } });
    if (this.adopt(j)) { await this.sync(true); return "in"; }
    if (j && j.identities && j.identities.length === 0) { const e = new Error("exists"); e.code = "user_already_exists"; throw e; }
    return "confirm";
  },
  async fromLink(){
    const h = new URLSearchParams((location.hash || "").replace(/^#/, ""));
    const tok = h.get("access_token"); if (!tok) return null;
    const type = h.get("type") || "";
    try { history.replaceState(null, "", location.pathname + location.search); } catch(e){}
    try {
      const user = await this.call("/auth/v1/user", { token: tok });
      this.adopt({ access_token: tok, refresh_token: h.get("refresh_token"), expires_at: +h.get("expires_at") || 0, expires_in: +h.get("expires_in") || 3600, user });
      return type || "signin";
    } catch(e){ return null; }
  },
  async setPassword(password){ const tok = await this.token(); await this.call("/auth/v1/user", { method: "PUT", token: tok, body: { password } }); },
  async forgot(email){ await this.call("/auth/v1/recover?redirect_to=" + encodeURIComponent(location.origin + location.pathname), { method: "POST", body: { email } }); },
  async signOut(){
    const tok = this.sess && this.sess.access_token; this.sess = null; this.lastSync = 0; this.keep();
    if (tok) this.call("/auth/v1/logout", { method: "POST", token: tok }).catch(()=>{});
  },
  schedule(){ if (!this.on) return; clearTimeout(this.timer); this.timer = setTimeout(() => this.sync(), 2500); },
  async sync(loud){
    if (!this.on) return;
    if (this.busy) { this.again = true; return; }
    this.busy = true; this.status = "busy"; paintSync();
    try {
      const tok = await this.token(); const uid = this.sess.user.id;
      const rows = await this.call("/rest/v1/sthira_sync?select=state,journal&user_id=eq." + uid, { token: tok });
      const remote = rows && rows[0] ? { S: rows[0].state, J: rows[0].journal } : null;
      const local = { S, J };
      const m = SthiraMerge.merge(local, remote);
      const changedHere = !SthiraMerge.same(m, local);
      if (changedHere) { S = normalize(m.S); J = { entries: m.J.entries || [], deleted: m.J.deleted || {} }; Store.writeLocal(); }
      if (!remote || !SthiraMerge.same(m, remote)) {
        await this.call("/rest/v1/sthira_sync?on_conflict=user_id", { method: "POST", token: tok, headers: { Prefer: "resolution=merge-duplicates,return=minimal" }, body: { user_id: uid, state: S, journal: J, device: "web" } });
      }
      this.lastSync = Date.now(); this.keep(); this.status = "ok";
      if (changedHere) render(); else paintSync();
      if (loud) toast(t(changedHere ? "ac_welcome_back" : "ac_synced"));
    } catch(e){
      this.status = "err"; paintSync();
      if (loud || e.code === "network") { if (e.code !== "signed_out") toast(e.code === "network" ? t("ac_err_net") : t("sync_err")); }
    } finally {
      this.busy = false;
      if (this.again) { this.again = false; this.schedule(); }
    }
  }
};
function syncLine(){
  if (!Cloud.on) return "";
  if (Cloud.status === "busy") return t("ac_syncing");
  if (Cloud.status === "err") return t("ac_sync_failed");
  return Cloud.lastSync ? t("ac_last") + " " + new Date(Cloud.lastSync).toLocaleString(LOC(), { day: "numeric", month: "short", hour: "numeric", minute: "2-digit" }) : t("ac_never");
}
function paintSync(){ const el = document.getElementById("sync-line"); if (el) el.textContent = syncLine(); }
function authErr(e){
  const c = e.code || "";
  if (c === "network") return t("ac_err_net");
  if (c === "invalid_credentials" || c === "invalid_grant") return t("ac_err_cred");
  if (c === "user_already_exists" || c === "email_exists") return t("ac_err_exists");
  if (c === "weak_password") return t("ac_err_weak");
  if (c === "email_not_confirmed") return t("ac_err_confirm");
  if (c === "over_email_send_rate_limit" || e.status === 429) return t("ac_err_rate");
  if (c === "email_address_invalid" || c === "validation_failed") return t("ac_err_email");
  return t("ac_err") + " " + e.message;
}
function accountPanel(compact){
  const a = ui.auth || (ui.auth = { mode: "in", msg: "", ok: false, busy: false, email: "" });
  if (Cloud.on && ui.recovery) return `<form class="stack" id="pw-form"><p class="small">${t("ac_set_pass_sub")}</p>
    <label class="field">${t("ac_new_pass")}<input type="password" id="pw-new" autocomplete="new-password" minlength="6" required></label>
    ${a.msg ? `<p class="small" role="status" style="color:var(--warn, #a66a2c)">${esc(a.msg)}</p>` : ""}
    <div class="row"><button class="btn primary small" type="submit">${t("ac_set_pass")}</button></div></form>`;
  if (Cloud.on) return `<div class="stack"><p class="small">${t("ac_signed_as")} <b>${esc(Cloud.sess.user.email)}</b></p>
    <p class="xs muted" id="sync-line">${esc(syncLine())}</p>
    <div class="row"><button class="btn small" data-act="ac-sync">${t("ac_sync_now")}</button><button class="btn ghost small" data-act="ac-out">${t("ac_out")}</button></div>
    <p class="xs muted">${t("ac_out_note")}</p></div>`;
  return `<form class="stack" id="ac-form" novalidate>
    ${compact ? "" : `<p class="small muted">${t("ac_sub")}</p>`}
    <label class="field">${t("ac_email")}<input type="email" id="ac-email" autocomplete="email" inputmode="email" value="${esc(a.email)}" required></label>
    <label class="field">${t("ac_pass")}<input type="password" id="ac-pass" autocomplete="${a.mode === "up" ? "new-password" : "current-password"}" minlength="6" required></label>
    ${a.msg ? `<p class="small" role="status" style="color:${a.ok ? "var(--sage-deep, var(--sage))" : "var(--warn, #a66a2c)"}">${esc(a.msg)}</p>` : ""}
    <div class="row"><button class="btn primary small" type="submit" ${a.busy ? "disabled" : ""}>${a.busy ? t("ac_wait") : (a.mode === "up" ? t("ac_signup") : t("ac_signin"))}</button>
    <button class="btn ghost small" type="button" data-act="ac-mode">${a.mode === "up" ? t("ac_to_in") : t("ac_to_up")}</button></div>
    ${a.mode === "in" ? `<button class="btn ghost small" type="button" data-act="ac-forgot" style="align-self:flex-start">${t("ac_forgot")}</button>` : ""}
  </form>`;
}
function bindAccount(){
  const pw = $("#pw-form");
  if (pw) pw.addEventListener("submit", async e => {
    e.preventDefault(); const v = $("#pw-new").value || "";
    if (v.length < 6) { ui.auth.msg = t("ac_err_weak"); render(); return; }
    try { await Cloud.setPassword(v); ui.recovery = false; ui.auth.msg = ""; toast(t("ac_pass_changed")); }
    catch(err){ ui.auth.msg = authErr(err); }
    render();
  });
  const f = $("#ac-form"); if (!f) return;
  f.addEventListener("submit", async e => {
    e.preventDefault();
    const a = ui.auth; const email = ($("#ac-email").value || "").trim(), pass = $("#ac-pass").value || "";
    a.email = email;
    if (!email || !pass) { a.msg = t("ac_need_email"); a.ok = false; render(); return; }
    if (a.mode === "up" && pass.length < 6) { a.msg = t("ac_err_weak"); a.ok = false; render(); return; }
    a.busy = true; a.msg = ""; render();
    try {
      const r = a.mode === "up" ? await Cloud.signUp(email, pass) : await Cloud.signIn(email, pass);
      if (r === "confirm") { a.msg = t("ac_confirm"); a.ok = true; a.mode = "in"; }
      else { a.msg = ""; if (!S.profile.onboarded && Cloud.on) { /* new account from onboarding: keep going */ } }
    } catch(err){ a.msg = authErr(err); a.ok = false; }
    a.busy = false; render();
  });
}
function normalize(s){ const d = DEFAULT(); const o = Object.assign(d, s || {}); o.profile = Object.assign(DEFAULT().profile, (s||{}).profile||{}); o.plan = Object.assign(DEFAULT().plan, (s||{}).plan||{}); o.reminder = Object.assign(DEFAULT().reminder, (s||{}).reminder||{}); o.wisdom = Object.assign(DEFAULT().wisdom, (s||{}).wisdom||{}); o.profile.lang = o.profile.lang === "en" ? "en" : "mr"; o.sound = Object.assign(DEFAULT().sound, (s||{}).sound||{}); o.mix = Object.assign(DEFAULT().mix, (s||{}).mix||{});
  if (!(s||{}).cv) { const MAP = { l1:"1.1", l2:"1.3", l3:"1.4", l4:"1.5", l5:"1.6", l6:"1.2" }; Object.entries(MAP).forEach(([a,b]) => { if (o.lessons[a] && o.lessons[a].done) o.lessons[b] = Object.assign({ quiz:true }, o.lessons[a]); }); ["l1","l2","l3","l4","l5","l6","l7","l8","l9"].forEach(k => delete o.lessons[k]); o.lastPos = null; o.saved = (o.saved||[]).filter(x=>!/^l\d$/.test(x)); o.cv = 2; }
  return o; }

/* ---------- derived stats ---------- */
function stats(){
  const ses = S.sessions;
  const total = Math.round(ses.reduce((a,s)=>a+s.min,0));
  const days = new Set(ses.map(s=>dayKey(s.at)));
  let streak = 0; let d = startOfDay(Date.now());
  if (!days.has(dayKey(d))) d -= DAY;
  while (days.has(dayKey(d))) { streak++; d -= DAY; }
  const practicedToday = days.has(dayKey(Date.now()));
  const wkStart = (() => { const x = new Date(); x.setHours(0,0,0,0); const dow = (x.getDay()+6)%7; return x.getTime() - dow*DAY; })();
  const wk = ses.filter(s=>s.at>=wkStart);
  const wkDays = new Set(wk.map(s=>dayKey(s.at))).size;
  const wkMin = Math.round(wk.reduce((a,s)=>a+s.min,0));
  const mStart = new Date(); mStart.setDate(1); mStart.setHours(0,0,0,0);
  const mDays = new Set(ses.filter(s=>s.at>=mStart.getTime()).map(s=>dayKey(s.at))).size;
  const lessonsDone = COURSE.lessons.filter(l=>S.lessons[l.id]&&S.lessons[l.id].done).length;
  let bestStreak = 0, run = 0, prevD = null; [...days].sort().forEach(k => { const dd = new Date(k+'T00:00:00').getTime(); run = (prevD!=null && Math.round((dd-prevD)/DAY)===1) ? run+1 : 1; prevD = dd; if (run > bestStreak) bestStreak = run; });
  const xp = lessonsDone*50 + total + J.entries.length*10 + ses.length*5;
  const longest = ses.reduce((a,s)=>Math.max(a,s.min),0);
  return { bestStreak, total, streak, practicedToday, wkDays, wkMin, wkStart, mDays, lessonsDone, xp, count: ses.length, longest, days };
}
const BADGES = [
  ["first","sit",st=>st.count>=1],["three","sun",st=>st.streak>=3],["seven","sun",st=>st.streak>=7],["ten","sit",st=>st.count>=10],
  ["60","leaf",st=>st.total>=60],["300","leaf",st=>st.total>=300],["1000","tree",st=>st.total>=1000],["long","clock",st=>st.longest>=20],
  ["lesson","book",st=>st.lessonsDone>=1],["lv1","award",()=>levelDone(1)],["lv2","award",()=>levelDone(2)],["lv3","award",()=>levelDone(3)],["lv4","award",()=>levelDone(4)],["lv5","award",()=>levelDone(5)],["chal7","sun",()=>Object.keys(S.daily||{}).length>=7],["voice","vol",()=>S.sessions.some(x=>x.kind==="guided")],["journal","pen",()=>J.entries.length>=1],
  ["wfirst","wisdom",()=>wstats().read>=1],["wten","wisdom",()=>wstats().read>=10],["wsrc","book",()=>wstats().srcFull],["wall","award",()=>wstats().read>=WL().length],["wchal","sun",()=>wstats().chalDone>=5],["wtest","award",()=>wstats().perfect]
];
function checkBadges(){
  const st = stats(); let changed = false;
  BADGES.forEach(([id,,fn]) => { if (!S.badges[id] && fn(st)) { S.badges[id] = Date.now(); changed = true; toast(t("new_badge",{b:t("b_"+id)})); } });
  if (changed) save();
}

/* ---------- plan ---------- */
function planInit(){
  const p = S.profile; let m = 5;
  if (p.exp === "some") m = Math.min(10, p.avail);
  if (p.exp === "regular") m = Math.min(15, p.avail);
  S.plan = { min: Math.max(5, m), since: Date.now(), dismissedAt: 0 };
}
function nextDur(m){ return DUR.find(d=>d>m) || m; }
function prevDur(m){ const r = DUR.filter(d=>d<m); return r.length ? r[r.length-1] : 5; }
function planSuggestion(){
  const m = S.plan.min, n = nextDur(m);
  if (n === m || n > Math.max(S.profile.avail, m)) return null;
  if (S.plan.dismissedAt && Date.now() - S.plan.dismissedAt < 3*DAY) return null;
  const recent = S.sessions.filter(s=>s.at>=S.plan.since && s.min >= m*0.8);
  if (recent.length < 4) return null;
  if (recent.some(s=>s.feel==="long")) return null;
  if (new Set(recent.map(s=>dayKey(s.at))).size < 3) return null;
  return { a:m, b:n };
}
function applyFeel(feel){
  if (feel === "long" && S.plan.min > 5) { S.plan.min = prevDur(S.plan.min); S.plan.since = Date.now(); }
}
function stage(){ const m = S.plan.min, done = stats().lessonsDone; if (done>=lessonsArr().length) return 3; if (m>=15) return 2; if (m>=10) return 1; return 0; }

/* ---------- audio engine: voice + music + nature, with ducking ---------- */
const Audio = {
  ctx:null, master:null, bus:{}, rev:null, music:null, nature:null, voiceQ:[], voiceSrc:null, packs:{}, duckN:0,
  ensure(){
    if (!this.ctx) { try { this.ctx = new (window.AudioContext||window.webkitAudioContext)(); } catch(e){ return null; }
      const c = this.ctx; this.master = c.createGain(); this.master.gain.value = 1; this.master.connect(c.destination);
      this.rev = this.makeReverb(3.2);
      ["voice","music","nature","fx"].forEach(k => { const g = c.createGain(); g.connect(this.master); this.bus[k] = g; });
      const revOut = c.createGain(); revOut.gain.value = .55; this.rev.connect(revOut); revOut.connect(this.bus.music);
      this.applyMix(); }
    if (this.ctx.state === "suspended") this.ctx.resume();
    return this.ctx;
  },
  applyMix(){ if (!this.ctx) return; const m = S.mix || {}; const now = this.ctx.currentTime;
    this.bus.voice.gain.setTargetAtTime((m.voice ?? 90)/100, now, .05);
    this.bus.fx.gain.setTargetAtTime((m.bell ?? 70)/100, now, .05);
    this.setDuck(this.duckN > 0, true); },
  setDuck(on, instant){ if (!this.ctx) return; const m = S.mix || {}; const k = on ? .32 : 1; const now = this.ctx.currentTime; const tc = instant ? .05 : (on ? .25 : 1.2);
    this.bus.music.gain.setTargetAtTime(k*(m.music ?? 55)/100, now, tc); this.bus.nature.gain.setTargetAtTime(k*(m.nature ?? 55)/100, now, tc); },
  makeReverb(sec){ const c = this.ctx, len = c.sampleRate*sec, b = c.createBuffer(2, len, c.sampleRate);
    for (let ch=0; ch<2; ch++){ const d = b.getChannelData(ch); for (let i=0;i<len;i++) d[i] = (Math.random()*2-1) * Math.pow(1 - i/len, 2.6); }
    const cv = c.createConvolver(); cv.buffer = b; return cv; },
  noiseBuf(kind){ this._nb = this._nb || {}; if (this._nb[kind]) return this._nb[kind]; const c = this.ctx, len = c.sampleRate*6, b = c.createBuffer(1,len,c.sampleRate), d = b.getChannelData(0);
    let b0=0,b1=0,b2=0,b3=0,b4=0,b5=0,b6=0,last=0;
    for (let i=0;i<len;i++){ const w = Math.random()*2-1;
      if (kind==="white") d[i]=w*.5;
      else if (kind==="pink"){ b0=.99886*b0+w*.0555179; b1=.99332*b1+w*.0750759; b2=.969*b2+w*.153852; b3=.8665*b3+w*.3104856; b4=.55*b4+w*.5329522; b5=-.7616*b5-w*.016898; d[i]=(b0+b1+b2+b3+b4+b5+b6+w*.5362)*.11; b6=w*.115926; }
      else { last=(last+.02*w)/1.02; d[i]=last*3.2; } }
    // crossfade loop seam
    const f = Math.floor(c.sampleRate*.25); for (let i=0;i<f;i++){ const a=i/f; d[i]=d[i]*a + d[len-f+i]*(1-a); }
    return this._nb[kind] = b; },
  src(kind){ const s = this.ctx.createBufferSource(); s.buffer = this.noiseBuf(kind); s.loop = true; return s; },
  /* ---- bells ---- */
  bell(vol=.35){ const c = this.ensure(); if (!c) return; const now = c.currentTime; const out = c.createGain(); out.gain.value = vol; out.connect(this.bus.fx); out.connect(this.rev);
    [[196,1,7],[392*1.003,.5,5],[588*1.01,.28,3.5],[784*0.997,.18,2.6],[1046,.08,1.8]].forEach(([f,a,d]) => { const o = c.createOscillator(), g = c.createGain(); o.frequency.value=f; g.gain.setValueAtTime(0,now); g.gain.linearRampToValueAtTime(a,now+.015); g.gain.exponentialRampToValueAtTime(.0001,now+d); o.connect(g); g.connect(out); o.start(now); o.stop(now+d+.1); }); },
  tone(kind){ const c = this.ctx; if (!c) return; const now = c.currentTime; const o = c.createOscillator(), g = c.createGain(); o.type = "sine";
    const [a,b] = kind==="in" ? [220,330] : [330,220]; o.frequency.setValueAtTime(a,now); o.frequency.exponentialRampToValueAtTime(b,now+.6);
    g.gain.setValueAtTime(0,now); g.gain.linearRampToValueAtTime(.07,now+.08); g.gain.exponentialRampToValueAtTime(.0001,now+1.1); o.connect(g); g.connect(this.bus.fx); o.start(now); o.stop(now+1.2); },
  /* ---- music ---- */
  startMusic(kind){ this.stopMusic(); if (!kind || kind==="none") return; const c = this.ensure(); if (!c) return;
    const out = c.createGain(); out.gain.setValueAtTime(0,c.currentTime); out.gain.linearRampToValueAtTime(1,c.currentTime+4); out.connect(this.bus.music);
    const st = { out, nodes:[], timers:[], alive:true }; this.music = st;
    const send = c.createGain(); send.gain.value = .5; out.connect(send); send.connect(this.rev);
    if (kind==="tanpura" || kind==="bansuri") this.tanpura(st, kind==="bansuri" ? .45 : 1);
    if (kind==="bansuri") this.bansuri(st);
    if (kind==="nad") this.nad(st);
  },
  stopMusic(){ const st = this.music; if (!st || !this.ctx) return; st.alive = false; st.timers.forEach(clearTimeout); const c = this.ctx;
    st.out.gain.cancelScheduledValues(c.currentTime); st.out.gain.setValueAtTime(st.out.gain.value,c.currentTime); st.out.gain.linearRampToValueAtTime(0,c.currentTime+2);
    setTimeout(()=>{ st.nodes.forEach(n=>{ try{n.stop();}catch(e){} }); try{ st.out.disconnect(); }catch(e){} }, 2300); this.music = null; },
  pluck(st, f, when, vol){ const c = this.ctx; const real = new Float32Array(16), imag = new Float32Array(16);
    for (let h=1; h<16; h++) imag[h] = h<4 ? 1/h : 0;
    const realB = new Float32Array(18), imagB = new Float32Array(18); for (let h=4; h<18; h++) imagB[h] = (1/h) * (h%2 ? 1 : .7);
    const body = c.createOscillator(), buzz = c.createOscillator(); body.setPeriodicWave(c.createPeriodicWave(real, imag)); buzz.setPeriodicWave(c.createPeriodicWave(realB, imagB));
    body.frequency.value = f; buzz.frequency.value = f*1.0015;
    const g1 = c.createGain(), g2 = c.createGain(), lp = c.createBiquadFilter(); lp.type="lowpass"; lp.frequency.value = 3200;
    g1.gain.setValueAtTime(0,when); g1.gain.linearRampToValueAtTime(vol,when+.01); g1.gain.exponentialRampToValueAtTime(vol*.25,when+2.5); g1.gain.exponentialRampToValueAtTime(.0001,when+7);
    g2.gain.setValueAtTime(0,when); g2.gain.linearRampToValueAtTime(vol*.18,when+.02); g2.gain.linearRampToValueAtTime(vol*.32,when+.9); g2.gain.exponentialRampToValueAtTime(.0001,when+5.5);
    body.connect(g1); buzz.connect(g2); g1.connect(lp); g2.connect(lp); lp.connect(st.out); body.start(when); buzz.start(when); body.stop(when+7.2); buzz.stop(when+7.2); },
  tanpura(st, vol){ const SA = 138.59; const seq = [SA*.75, SA, SA, SA*.5]; // Pa (mandra), Sa, Sa, Sa (kharaj)
    const loop = () => { if (!st.alive) return; const c = this.ctx, t0 = c.currentTime + .05;
      seq.forEach((f,i) => this.pluck(st, f, t0 + i*1.25 + (Math.random()*.06), (i===3 ? .07 : .055)*vol));
      st.timers.push(setTimeout(loop, 1250*4 + 1100)); };
    loop(); },
  bansuri(st){ const c = this.ctx; const SA = 554.37; const scale = [0,2,4,7,9,12,14,16]; // Bhupali: S R G P D S' R' G'
    const play = () => { if (!st.alive) return;
      const len = 3 + Math.floor(Math.random()*4); let idx = 2 + Math.floor(Math.random()*3); let t = c.currentTime + .1;
      const o = c.createOscillator(), o2 = c.createOscillator(), g = c.createGain(), vib = c.createOscillator(), vg = c.createGain();
      o.type = "sine"; o2.type = "triangle"; const g2 = c.createGain(); g2.gain.value = .18;
      vib.frequency.value = 5.2; vg.gain.value = 0; vib.connect(vg); vg.connect(o.frequency); vg.connect(o2.frequency);
      const nz = this.src("white"), bp = c.createBiquadFilter(), ng = c.createGain(); bp.type="bandpass"; bp.Q.value = 8; ng.gain.value = 0;
      nz.connect(bp); bp.connect(ng); ng.connect(st.out);
      o.connect(g); o2.connect(g2); g2.connect(g); g.connect(st.out);
      g.gain.setValueAtTime(0, t);
      for (let n=0; n<len; n++) { const step = Math.random() < .5 ? -1 : 1; idx = Math.max(0, Math.min(scale.length-1, idx + step*(Math.random()<.25?2:1))); if (n===len-1) idx = [0,3,5][Math.floor(Math.random()*3)];
        const f = SA * Math.pow(2, scale[idx]/12); const d = n===len-1 ? 3 + Math.random()*2 : .9 + Math.random()*1.8;
        if (n===0) { o.frequency.setValueAtTime(f,t); o2.frequency.setValueAtTime(f,t); } else { o.frequency.setTargetAtTime(f,t,.06); o2.frequency.setTargetAtTime(f,t,.06); }
        bp.frequency.setTargetAtTime(f,t,.05);
        g.gain.setTargetAtTime(.05, t, n===0 ? .12 : .04); ng.gain.setTargetAtTime(.012, t, .05);
        vg.gain.setValueAtTime(0, t); vg.gain.linearRampToValueAtTime(f*.006, t + d*.8);
        t += d; }
      g.gain.setTargetAtTime(0, t, .35); ng.gain.setTargetAtTime(0, t, .2);
      [o,o2,vib,nz].forEach(n=>{ n.start(); n.stop(t+2); });
      st.timers.push(setTimeout(play, (t - c.currentTime)*1000 + 3500 + Math.random()*6000)); };
    st.timers.push(setTimeout(play, 3500)); },
  nad(st){ const c = this.ctx; [[65.41,.05],[98,.03],[130.81,.025],[196.2,.012]].forEach(([f,a],i)=>{ ["sawtooth","sawtooth"].forEach((tp,k)=>{
      const o = c.createOscillator(), g = c.createGain(), lp = c.createBiquadFilter(), lfo = c.createOscillator(), lg = c.createGain();
      o.type = tp; o.frequency.value = f*(k? 1.003 : .997); lp.type = "lowpass"; lp.frequency.value = 380; lfo.frequency.value = .05 + i*.02 + k*.013; lg.gain.value = 160; lfo.connect(lg); lg.connect(lp.frequency);
      g.gain.value = a; o.connect(lp); lp.connect(g); g.connect(st.out); o.start(); lfo.start(); st.nodes.push(o, lfo); }); }); },
  /* ---- nature ---- */
  startNature(kind){ this.stopNature(); if (!kind || kind==="none") return; const c = this.ensure(); if (!c) return;
    const out = c.createGain(); out.gain.setValueAtTime(0,c.currentTime); out.gain.linearRampToValueAtTime(1,c.currentTime+4); out.connect(this.bus.nature);
    const st = { out, nodes:[], timers:[], alive:true }; this.nature = st;
    const layer = (kind2, type, f, q, gain, lfoRate, lfoDepth) => { const s = this.src(kind2), fl = c.createBiquadFilter(), g = c.createGain(); fl.type = type; fl.frequency.value = f; if (q) fl.Q.value = q; g.gain.value = gain;
      s.connect(fl); fl.connect(g); g.connect(out); s.start(); st.nodes.push(s);
      if (lfoRate) { const l = c.createOscillator(), lg = c.createGain(); l.frequency.value = lfoRate; lg.gain.value = lfoDepth; l.connect(lg); lg.connect(g.gain); l.start(); st.nodes.push(l); } return g; };
    if (kind==="rain") { layer("pink","highpass",500,0,.22); layer("white","bandpass",2600,.7,.05); this.drops(st); }
    if (kind==="river") { layer("brown","lowpass",900,0,.5,.11,.12); layer("pink","bandpass",650,1.2,.10,.33,.05); layer("white","bandpass",2200,2,.012,.7,.008); }
    if (kind==="waterfall") { layer("pink","lowpass",3800,0,.42); layer("brown","lowpass",260,0,.55); }
    if (kind==="ocean") { const g = layer("pink","lowpass",1100,0,.0); const l = c.createOscillator(), lg = c.createGain(); l.frequency.value = .085; lg.gain.value = .22; l.connect(lg); lg.connect(g.gain); g.gain.value = .24; l.start(); st.nodes.push(l); layer("brown","lowpass",300,0,.25); }
    if (kind==="birds") { layer("pink","bandpass",500,.6,.035,.07,.02); this.birds(st, 1); this.koel(st); }
    if (kind==="forest") { layer("pink","bandpass",420,.5,.06,.05,.04); this.birds(st, .45); this.crickets(st); }
  },
  stopNature(){ const st = this.nature; if (!st || !this.ctx) return; st.alive = false; st.timers.forEach(clearTimeout); const c = this.ctx;
    st.out.gain.cancelScheduledValues(c.currentTime); st.out.gain.setValueAtTime(st.out.gain.value,c.currentTime); st.out.gain.linearRampToValueAtTime(0,c.currentTime+2);
    setTimeout(()=>{ st.nodes.forEach(n=>{ try{n.stop();}catch(e){} }); try{ st.out.disconnect(); }catch(e){} }, 2300); this.nature = null; },
  drops(st){ const c = this.ctx; const go = () => { if (!st.alive) return; const n = 3 + Math.floor(Math.random()*6);
      for (let i=0;i<n;i++){ const t = c.currentTime + Math.random()*.5, o = c.createOscillator(), g = c.createGain(); o.frequency.setValueAtTime(1800+Math.random()*2400,t); o.frequency.exponentialRampToValueAtTime(600,t+.03);
        g.gain.setValueAtTime(.0001,t); g.gain.linearRampToValueAtTime(.012+Math.random()*.012,t+.003); g.gain.exponentialRampToValueAtTime(.0001,t+.05); o.connect(g); g.connect(st.out); o.start(t); o.stop(t+.06); }
      st.timers.push(setTimeout(go, 400 + Math.random()*500)); }; go(); },
  chirp(st, t, f0, f1, dur, vol){ const c = this.ctx, o = c.createOscillator(), g = c.createGain(), p = c.createStereoPanner ? c.createStereoPanner() : null;
    o.frequency.setValueAtTime(f0,t); o.frequency.exponentialRampToValueAtTime(f1,t+dur); g.gain.setValueAtTime(.0001,t); g.gain.linearRampToValueAtTime(vol,t+dur*.2); g.gain.exponentialRampToValueAtTime(.0001,t+dur);
    o.connect(g); if (p) { p.pan.value = st._pan || 0; g.connect(p); p.connect(st.out); } else g.connect(st.out); o.start(t); o.stop(t+dur+.02); },
  birds(st, density){ const c = this.ctx; const go = () => { if (!st.alive) return; st._pan = Math.random()*1.6-.8; let t = c.currentTime + .05;
      const type = Math.random(); const n = 2 + Math.floor(Math.random()*5); const base = 2600 + Math.random()*1800;
      for (let i=0;i<n;i++){ if (type < .5) this.chirp(st, t, base, base*1.35, .07, .02); else if (type < .8) this.chirp(st, t, base*1.3, base*.85, .11, .018); else { this.chirp(st, t, base, base*1.5, .05, .015); this.chirp(st, t+.06, base*1.5, base, .05, .015); } t += .09 + Math.random()*.12; }
      st.timers.push(setTimeout(go, (1500 + Math.random()*5000)/density)); }; st.timers.push(setTimeout(go, 800)); },
  koel(st){ const c = this.ctx; const call = () => { if (!st.alive) return; st._pan = Math.random()*1.2-.6; let t = c.currentTime + .1; const reps = 3 + Math.floor(Math.random()*3); let f = 780;
      for (let i=0;i<reps;i++){ // "कु-हू": short low note then rising longer note
        this.chirp(st, t, f, f*1.05, .16, .03); this.chirp(st, t+.22, f*1.12, f*1.42, .34, .036); t += .85; f *= 1.06; }
      st.timers.push(setTimeout(call, 14000 + Math.random()*22000)); }; st.timers.push(setTimeout(call, 5000)); },
  crickets(st){ const c = this.ctx; const o = c.createOscillator(), am = c.createOscillator(), amg = c.createGain(), g = c.createGain(), gate = c.createGain();
    o.frequency.value = 4400; am.frequency.value = 32; amg.gain.value = .5; gate.gain.value = 0; am.connect(amg); amg.connect(gate.gain); g.gain.value = .008; o.connect(gate); gate.connect(g); g.connect(st.out); o.start(); am.start(); st.nodes.push(o, am);
    const pulse = () => { if (!st.alive) return; const t = c.currentTime; g.gain.setValueAtTime(.0001,t); g.gain.linearRampToValueAtTime(.009,t+.05); g.gain.setValueAtTime(.009,t+.5); g.gain.linearRampToValueAtTime(.0001,t+.6); st.timers.push(setTimeout(pulse, 900 + Math.random()*500)); }; pulse(); },
  /* ---- recorded voice ---- */
  voiceName(){ return S.voiceName === "male" ? "male" : "female"; },
  async loadPack(pack){ const v = this.voiceName(); const key = v + "/" + pack; if (this.packs[key]) return this.packs[key];
    this.packs[key] = (async () => { const r = await fetch("audio/" + key + ".mp3"); if (!r.ok) throw new Error("pack"); const ab = await r.arrayBuffer(); return await this.ensure().decodeAudioData(ab); })();
    try { return await this.packs[key]; } catch(e) { delete this.packs[key]; throw e; } },
  clipFor(text){ const m = VM()[text.trim()]; return m ? { pack: m[0], start: m[1], dur: m[2] } : null; },
  preload(texts){ const packs = new Set(); texts.forEach(x => { const m = this.clipFor(x); if (m) packs.add(m.pack); }); return Promise.all([...packs].map(p => this.loadPack(p).catch(()=>null))); },
  async say(text, onEnd){ const clip = this.clipFor(text); const c = this.ensure();
    const device = () => { if (c) this.setDuck(true); Voice.speak(text, 1, () => { if (c && !this.voiceSrc) this.setDuck(false); if (onEnd) onEnd(); }); };
    if (!clip || !c) { device(); return; }
    let buf; try { buf = await this.loadPack(clip.pack); } catch(e) { device(); return; }
    this.voiceQ.push({ buf, clip, onEnd }); if (!this.voiceSrc) this.nextVoice(); },
  nextVoice(){ const it = this.voiceQ.shift(); if (!it) { this.voiceSrc = null; this.duckN = 0; this.setDuck(false); return; }
    const c = this.ctx, s = c.createBufferSource(); s.buffer = it.buf; s.connect(this.bus.voice); this.voiceSrc = s; this.duckN = 1; this.setDuck(true);
    s.onended = () => { if (this.voiceSrc === s) { this.voiceSrc = null; if (it.onEnd) it.onEnd(); this.nextVoice(); } };
    s.start(0, it.clip.start, it.clip.dur); },
  stopVoice(){ this.voiceQ = []; const s = this.voiceSrc; this.voiceSrc = null; if (s) { try { s.onended = null; s.stop(); } catch(e){} } this.duckN = 0; this.setDuck(false); Voice.stop(); },
  stopAll(){ this.stopVoice(); this.stopMusic(); this.stopNature(); }
};

/* ---------- fallback speech (browser voice) ---------- */
const Voice = {
  voices:[], init(){ if (!("speechSynthesis" in window)) return; const load=()=>{ this.voices = speechSynthesis.getVoices() || []; }; load(); try { speechSynthesis.onvoiceschanged = load; } catch(e){} },
  pick(){ const v = this.voices; const en = L() === "en"; const nice = x => /natural|online|neural|google|enhanced|premium|siri/i.test(x.name) ? 5 : 0;
    const score = x => { const l = (x.lang||"").toLowerCase(); if (en) return l === "en-in" ? 12 + nice(x) : l.startsWith("en-gb") || l.startsWith("en-us") ? 10 + nice(x) : l.startsWith("en") ? 8 : 0;
      return l.startsWith("mr") ? 10 + nice(x) : l.startsWith("hi") ? 3 : 0; };
    const best = [...v].sort((a,b)=>score(b)-score(a))[0]; return best && score(best) > 0 ? best : null; },
  speak(text, rate, onEnd){ if (!("speechSynthesis" in window)) { if (onEnd) onEnd(); return; } try { speechSynthesis.cancel(); const u = new SpeechSynthesisUtterance(text); if (onEnd) { let fired = false; u.onend = u.onerror = () => { if (!fired) { fired = true; onEnd(); } }; } const p = this.pick(); if (p) { u.voice = p; u.lang = p.lang; } else u.lang = L() === "en" ? "en-IN" : "mr-IN"; u.rate = (L() === "en" ? .9 : .82)*(rate||1); speechSynthesis.speak(u); } catch(e){} },
  stop(){ try { if ("speechSynthesis" in window) speechSynthesis.cancel(); } catch(e){} }
};

/* ---------- timeline builder ---------- */
const VM = () => L() === "en" ? {} : (VOICE_MAP[Audio.voiceName()] || {});
const clipDur = text => { const m = VM()[(text||"").trim()]; return m ? m[2] : Math.max(1.5, (text||"").length / (L() === "en" ? 13 : 12)); };
function buildTimeline(key, min){
  const sc = SCRIPTS[key] || SCRIPTS.settle; const total = Math.round(min*60); const ev = [];
  const say = (t, text) => { ev.push({ t, kind:"voice", text }); return t + clipDur(text); };
  if (sc.kind === "seq") {
    let t = 2; sc.open.forEach(x => { t = say(t, x) + 2.5; });
    const closeLen = sc.close.reduce((a,x)=>a+clipDur(x)+3, 0) + 4;
    const partsMin = sc.parts.reduce((a,p)=>a+p[1],0); const scale = (total - t - closeLen) / (partsMin*60);
    sc.parts.forEach(([k, m]) => { const sub = buildTimeline(k, m*scale); sub.events.forEach(e => ev.push(Object.assign({}, e, { t: e.t + t }))); t += sub.total; });
    t += 1; sc.close.forEach(x => { t = say(t, x) + 3; });
    return { events: ev.sort((a,b)=>a.t-b.t), total: Math.max(total, Math.ceil(t + 2)) };
  }
  if (sc.kind === "paced") {
    let t = 1.5; sc.open.forEach(x => { t = say(t, x) + 2.2; });
    const closeLen = sc.close.reduce((a,x)=>a+clipDur(x)+2.5, 0) + 3;
    const cyc = sc.cycle.reduce((a,c)=>a+c[1],0); const rounds = Math.max(1, Math.floor((total - t - closeLen) / cyc)); let ri = 0;
    for (let r=0; r<rounds; r++) {
      if (r >= sc.voiced && (r - sc.voiced) % sc.every === 0) { ev.push({ t: t + .2, kind:"voice", text: sc.remind[ri++ % sc.remind.length], soft:true }); }
      sc.cycle.forEach(([text, d, ph]) => { ev.push({ t, kind:"phase", phase: ph, dur: d, voiced: r < sc.voiced }); if (r < sc.voiced && text) ev.push({ t: t + .05, kind:"voice", text }); t += d; });
    }
    t += 1; sc.close.forEach(x => { t = say(t, x) + 2.5; });
    return { events: ev.sort((a,b)=>a.t-b.t), total: Math.max(Math.ceil(t + 1), Math.round(min*60)) };
  }
  // flow
  let t = 3; sc.open.forEach(x => { t = say(t, x) + 5; });
  const closeLen = sc.close.reduce((a,x)=>a+clipDur(x)+6, 0) + 6; const closeAt = total - closeLen;
  const pool = sc.pool || []; const midStart = t + 12, midEnd = closeAt - 10;
  if (midEnd > midStart && pool.length) {
    const span = midEnd - midStart; let n;
    if (sc.ordered) n = pool.length; else { const gap = sc.sparse ? Math.max(120, span / Math.max(1, pool.length)) : Math.min(140, Math.max(40, span / pool.length)); n = Math.max(1, Math.round(span / gap)); }
    const step = span / n; for (let i=0; i<n; i++) { if (sc.ordered && i >= pool.length) break; say(midStart + i*step, pool[i % pool.length]); }
  }
  let tc = Math.max(closeAt, t + 4); sc.close.forEach(x => { tc = say(tc, x) + 6; });
  return { events: ev.sort((a,b)=>a.t-b.t), total: Math.max(total, Math.ceil(tc)) };
}

/* ---------- icons ---------- */
const I = {
  today:'<path d="M12 3v2M12 19v2M4.2 4.2l1.4 1.4M18.4 18.4l1.4 1.4M3 12h2M19 12h2M4.2 19.8l1.4-1.4M18.4 5.6l1.4-1.4"/><circle cx="12" cy="12" r="4"/>',
  learn:'<path d="M4 5.5A2.5 2.5 0 0 1 6.5 3H20v15H6.5A2.5 2.5 0 0 0 4 20.5z"/><path d="M4 20.5A2.5 2.5 0 0 0 6.5 23H20v-5"/>',
  practice:'<circle cx="12" cy="13" r="8"/><path d="M12 9v4l2.5 2.5M9 2h6"/>',
  journal:'<path d="M5 3h11l3 3v15H5z"/><path d="M9 8h6M9 12h6M9 16h4"/>',
  progress:'<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
  settings:'<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
  play:'<path d="M8 5v14l11-7z" fill="currentColor" stroke="none"/>', pause:'<path d="M7 5h3v14H7zM14 5h3v14h-3z" fill="currentColor" stroke="none"/>',
  back15:'<path d="M3 12a9 9 0 1 0 3-6.7L3 8"/><path d="M3 3v5h5"/>', x:'<path d="M6 6l12 12M18 6L6 18"/>',
  check:'<path d="M5 12.5l4.5 4.5L19 7"/>', wisdom:'<path d="M3.5 14.5h17c0 3.3-3.8 5.5-8.5 5.5s-8.5-2.2-8.5-5.5z"/><path d="M12 11.5c-1.8-1.6-1.8-4 0-7 1.8 3 1.8 5.4 0 7z"/>', lock:'<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
  bookmark:'<path d="M6 3h12v18l-6-4-6 4z"/>', chevL:'<path d="M15 6l-6 6 6 6"/>', chevR:'<path d="M9 6l6 6-6 6"/>',
  sit:'<circle cx="12" cy="5" r="2.5"/><path d="M12 8v6M7 20c1-3 3-5 5-6 2 1 4 3 5 6M6 13l6 1 6-1"/>', sun:'<circle cx="12" cy="12" r="4"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/>',
  leaf:'<path d="M5 19c0-9 6-14 15-14 0 9-5 15-14 15"/><path d="M5 19L14 10"/>', tree:'<path d="M12 22v-8M12 14l-4-4M12 14l4-4M12 3a6 6 0 0 1 6 6c0 3-3 5-6 5s-6-2-6-5a6 6 0 0 1 6-6z"/>',
  clock:'<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>', book:'<path d="M4 5h7v15H4zM13 5h7v15h-7z"/>', award:'<circle cx="12" cy="9" r="6"/><path d="M8.5 14L7 22l5-3 5 3-1.5-8"/>', pen:'<path d="M4 20l4-1 11-11-3-3L5 16z"/>',
  music:'<path d="M9 18V5l11-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="17" cy="16" r="3"/>',
  cc:'<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M10 10.5a2 2 0 1 0 0 3M17 10.5a2 2 0 1 0 0 3"/>', vol:'<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M16 9a4 4 0 0 1 0 6"/>', mute:'<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M17 9l4 6M21 9l-4 6"/>'
};
const ic = (k, extra="") => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" '+extra+'>'+I[k]+'</svg>';
const orb = (cls="breathe") => '<div class="orb '+cls+'"><span></span><span></span><span></span><span></span></div>';
const mark = '<svg class="brand-mark" viewBox="0 0 32 32" aria-hidden="true"><circle cx="16" cy="16" r="15" fill="var(--sage-soft)"/><circle cx="16" cy="16" r="9" fill="var(--sage)" opacity=".45"/><circle cx="16" cy="16" r="4.5" fill="var(--sage)"/></svg>';

/* ---------- demos (original illustrations) ---------- */
function demoSVG(kind){
  const st = 'stroke="var(--sage-deep)" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round"';
  const fs = 'font-family="var(--f-body)" font-size="13" fill="var(--muted)"';
  const L3 = L()==="en" ? ["Nostrils","Chest","Belly"] : L()==="hi" ? ["नथुने","छाती","पेट"] : ["नाकपुड्या","छाती","पोट"];
  switch(kind){
    case "breath": return `<svg viewBox="0 0 400 250" role="img" aria-label="${esc(t("demo_breath"))}"><circle cx="130" cy="125" r="80" fill="var(--sage)" opacity=".12" class="dm-breath"/><circle cx="130" cy="125" r="55" fill="var(--sage)" opacity=".25" class="dm-breath"/><circle cx="130" cy="125" r="28" fill="var(--sage)" opacity=".7" class="dm-breath"/>
      <g ${st}><circle cx="300" cy="52" r="16"/><path d="M300 68v14M268 120c8-22 20-34 32-36 12 2 24 14 32 36M300 84v58M262 196c10-26 22-40 38-46 16 6 28 20 38 46"/></g>
      <circle cx="300" cy="56" r="4" fill="var(--clay)" class="dm-pulse"/><circle cx="300" cy="104" r="5" fill="var(--clay)" class="dm-pulse" style="animation-delay:1s"/><circle cx="300" cy="136" r="6" fill="var(--clay)" class="dm-pulse" style="animation-delay:2s"/>
      <g ${fs}><text x="324" y="60">${L3[0]}</text><text x="324" y="108">${L3[1]}</text><text x="324" y="140">${L3[2]}</text></g></svg>`;
    case "posture": return `<svg viewBox="0 0 400 250" role="img" aria-label="${esc(t("demo_posture"))}"><line x1="130" y1="20" x2="130" y2="230" stroke="var(--clay)" stroke-width="1.5" class="dm-dash"/>
      <g ${st}><circle cx="130" cy="48" r="17"/><path d="M130 65v86"/><path d="M104 84c10-6 18-8 26-8s16 2 26 8"/><path d="M104 84l-6 50 22 14M156 84l6 50-22 14"/><path d="M70 196c20-24 40-34 60-36 20 2 40 12 60 36"/><rect x="74" y="196" width="112" height="16" rx="8"/></g>
      <g ${st}><circle cx="300" cy="52" r="15"/><path d="M300 67v78M278 84l22-6 22 6M278 84l-4 42 18 6M322 84l4 42-18 6"/><path d="M270 145h60v8h-60zM276 153v60M324 153v60M300 145v0M300 145l-14 0"/><path d="M286 145l-10 0"/><path d="M276 213h-14M324 213h14"/></g>
      </svg>`;
    case "space": return `<svg viewBox="0 0 400 250" role="img" aria-label="${esc(t("demo_space"))}"><path d="M40 210h320M80 210V40" stroke="var(--line)" stroke-width="2"/>
      <rect x="230" y="40" width="90" height="100" rx="6" fill="var(--surface)" stroke="var(--sage-deep)" stroke-width="2"/><path d="M275 40v100M230 90h90" stroke="var(--sage-deep)" stroke-width="1.5"/>
      <circle cx="275" cy="88" r="60" fill="#F3D9A4" opacity=".18" class="dm-pulse"/>
      <ellipse cx="170" cy="198" rx="62" ry="13" fill="var(--sage)" opacity=".85"/><ellipse cx="170" cy="190" rx="44" ry="10" fill="var(--sage)" />
      <path d="M100 205c-6-14 0-28 18-30" stroke="var(--clay)" stroke-width="2" fill="none"/><rect x="96" y="176" width="40" height="30" rx="8" fill="var(--clay)" opacity=".5"/>
      <g ${st}><rect x="330" y="180" width="18" height="28" rx="4"/><path d="M336 186h6"/><path d="M322 172l34 44" stroke="var(--clay)"/></g></svg>`;
    case "thoughts": return `<svg viewBox="0 0 400 250" role="img" aria-label="${esc(t("demo_thoughts"))}">
      <g class="dm-cloud"><ellipse cx="60" cy="60" rx="34" ry="16" fill="var(--sunk)" stroke="var(--line)"/><ellipse cx="80" cy="52" rx="20" ry="14" fill="var(--sunk)" stroke="var(--line)"/></g>
      <g class="dm-cloud c2"><ellipse cx="40" cy="104" rx="30" ry="14" fill="var(--surface)" stroke="var(--line)"/><ellipse cx="58" cy="97" rx="18" ry="12" fill="var(--surface)" stroke="var(--line)"/></g>
      <g class="dm-cloud c3"><ellipse cx="50" cy="40" rx="26" ry="12" fill="var(--surface)" stroke="var(--line)"/></g>
      <circle cx="200" cy="185" r="38" fill="var(--sage)" opacity=".18" class="dm-breath"/><circle cx="200" cy="185" r="16" fill="var(--sage)" opacity=".8"/>
      <path d="M200 140v-14" stroke="var(--line)" stroke-dasharray="2 4" stroke-width="2"/></svg>`;
    case "wave": return `<svg viewBox="0 0 400 250" role="img" aria-label="${esc(t("demo_wave"))}"><rect x="0" y="30" width="400" height="50" fill="var(--clay)" opacity=".1"/><rect x="0" y="170" width="400" height="50" fill="var(--sage)" opacity=".1"/>
      <rect x="0" y="100" width="400" height="50" fill="var(--sage)" opacity=".18"/>
      <g class="dm-wave"><path d="M0 125 C 50 40, 100 40, 150 125 S 250 210, 300 125 S 400 40, 450 125 S 550 210, 600 125" stroke="var(--sage-deep)" stroke-width="2.5" fill="none"/></g>
      <g ${fs}><text x="12" y="52">↑</text><text x="12" y="200">↓</text></g></svg>`;
    case "chart": return `<svg viewBox="0 0 400 250" role="img" aria-label="${esc(t("demo_chart"))}"><path d="M40 210h330M40 210V30" stroke="var(--line)" stroke-width="2"/>
      ${[0,1,2,3,4,5,6,7,8,9,10,11].map(i=>{ const h=18+i*12+(i%3===1?-14:i%4===2?10:0); return `<rect class="dm-grow" style="animation-delay:${i*.08}s" x="${52+i*26}" y="${210-h}" width="16" height="${h}" rx="3" fill="var(--sage)" opacity="${.35+i*.05}"/>`; }).join("")}
      <path d="M60 190 C 140 170, 240 120, 360 60" stroke="var(--clay)" stroke-width="2" fill="none" stroke-dasharray="5 5"/></svg>`;
    case "steps": return `<svg viewBox="0 0 400 250" role="img" aria-label="${esc(t("demo_steps"))}">${[5,10,15,20,30].map((m,i)=>`<g class="dm-rise" style="animation-delay:${i*.3}s"><rect x="${30+i*72}" y="${190-i*34}" width="60" height="${30+i*34}" rx="8" fill="var(--sage)" opacity="${.25+i*.15}"/><text x="${60+i*72}" y="${182-i*34}" text-anchor="middle" font-family="var(--f-display)" font-size="18" fill="var(--sage-deep)">${D(m)}</text></g>`).join("")}</svg>`;
    case "calendar": { const W = L()==="en"?["M","T","W","T","F","S","S"]:L()==="hi"?["सो","मं","बु","गु","शु","श","र"]:["सो","मं","बु","गु","शु","श","र"]; const on=[1,1,0.4,1,1,0.4,1];
      return `<svg viewBox="0 0 400 250" role="img" aria-label="${esc(t("demo_calendar"))}">${W.map((d,i)=>`<g><circle cx="${50+i*50}" cy="120" r="${on[i]===1?20:12}" fill="var(--sage)" opacity="${on[i]===1?.85:.35}" class="dm-pulse" style="animation-delay:${i*.4}s"/><text x="${50+i*50}" y="175" text-anchor="middle" ${fs}>${d}</text></g>`).join("")}<path d="M30 70h340" stroke="var(--line)"/></svg>`; }
  }
  return demo2(kind);
}
function demo2(kind){
  const st = 'stroke="var(--sage-deep)" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round"';
  const fs = 'font-family="var(--f-body)" font-size="13" fill="var(--muted)"';
  const lab = t("demo_"+kind) || "";
  const wrap = inner => `<svg viewBox="0 0 400 250" role="img" aria-label="${esc(lab)}">${inner}</svg>`;
  switch(kind){
    case "nostril": return wrap(`<g ${st}><path d="M150 40c-30 10-40 60-30 110 6 30 20 50 40 60M250 40c30 10 40 60 30 110-6 30-20 50-40 60"/><path d="M185 150c-10 6-12 16-4 20 6 3 12 0 19-4 7 4 13 7 19 4 8-4 6-14-4-20"/></g>
      <circle cx="186" cy="168" r="6" fill="var(--kesar)" class="dm-pulse"/><circle cx="214" cy="168" r="6" fill="var(--sage)" class="dm-pulse" style="animation-delay:1.5s"/>
      <path d="M186 200 C 160 230, 120 230, 110 200" stroke="var(--kesar)" stroke-width="2" fill="none" class="dm-dash"/><path d="M214 200 C 240 230, 280 230, 290 200" stroke="var(--sage)" stroke-width="2" fill="none" class="dm-dash"/>
      <g ${fs}><text x="84" y="222">${esc(t("demo_left"))}</text><text x="282" y="222">${esc(t("demo_right"))}</text></g>`);
    case "bee": return wrap(`<circle cx="200" cy="120" r="34" fill="var(--sage)" opacity=".2"/>${[50,75,100].map((r,i)=>`<circle cx="200" cy="120" r="${r}" fill="none" stroke="var(--sage)" stroke-width="2" opacity="${.5-i*.12}" class="dm-breath" style="animation-delay:${i*.4}s"/>`).join("")}
      <g ${st}><circle cx="200" cy="105" r="18"/><path d="M182 140c4-10 10-14 18-14s14 4 18 14"/></g><path d="M196 112h8" stroke="var(--kesar)" stroke-width="3" stroke-linecap="round"/>`);
    case "lying": return wrap(`<rect x="40" y="170" width="320" height="14" rx="7" fill="var(--sage)" opacity=".25"/><g ${st}><circle cx="80" cy="150" r="14"/><path d="M94 156h120l40 0M214 156l40 0 40 4M254 156l56 6"/><path d="M120 156l20 14M160 156l20 14"/></g>
      ${[0,1,2,3,4,5].map(i=>`<circle cx="${110+i*38}" cy="140" r="5" fill="var(--kesar)" class="dm-pulse" style="animation-delay:${i*.5}s"/>`).join("")}`);
    case "senses": return wrap(`${(L()==="en"?["Ears","Skin","Eyes","Nose","Tongue"]:["कान","त्वचा","डोळे","नाक","जीभ"]).map((w,i)=>{ const a = -Math.PI/2 + i*2*Math.PI/5; const x = 200+Math.cos(a)*92, y = 125+Math.sin(a)*92; return `<g><circle cx="${x}" cy="${y}" r="24" fill="var(--surface)" stroke="var(--line)"/><text x="${x}" y="${y+5}" text-anchor="middle" ${fs}>${w}</text><path d="M${x} ${y} L${200+(x-200)*.45} ${125+(y-125)*.45}" stroke="var(--sage)" stroke-width="2" class="dm-dash"/></g>`; }).join("")}<circle cx="200" cy="125" r="22" fill="var(--sage)" opacity=".8" class="dm-breath"/>`);
    case "point": return wrap(`${[90,64,40].map((r,i)=>`<circle cx="200" cy="125" r="${r}" fill="none" stroke="var(--line)" stroke-width="1.5"/>`).join("")}<circle cx="200" cy="125" r="6" fill="var(--kesar)" class="dm-pulse"/>
      <circle cx="200" cy="125" r="18" fill="none" stroke="var(--sage)" stroke-width="2" class="dm-breath"/>`);
    case "om": return wrap(`<circle cx="200" cy="125" r="80" fill="var(--sage)" opacity=".1" class="dm-breath"/><text x="200" y="160" text-anchor="middle" font-family="var(--f-sa)" font-size="110" fill="var(--sage-deep)">ॐ</text>`);
    case "heart": return wrap(`${[0,1,2].map(i=>`<circle cx="200" cy="125" r="${40+i*34}" fill="none" stroke="var(--kesar)" stroke-width="2" opacity="${.5-i*.14}" class="dm-breath" style="animation-delay:${i*.6}s"/>`).join("")}<path d="M200 150c-30-20-46-36-46-54 0-12 10-22 22-22 10 0 18 6 24 14 6-8 14-14 24-14 12 0 22 10 22 22 0 18-16 34-46 54z" fill="var(--kesar)" opacity=".75"/>`);
    case "chariot": return wrap(`<g ${st}><circle cx="250" cy="180" r="28"/><path d="M250 152v56M222 180h56"/><path d="M230 150h80v-40h-80z"/><path d="M230 130 L150 120"/></g>
      ${[0,1,2,3,4].map(i=>`<g class="dm-rise" style="animation-delay:${i*.2}s"><path d="M${60+i*18} ${100+i*10} l24 0 l6 16 l-4 22 M${66+i*18} ${116+i*10} l-4 22" stroke="var(--sage)" stroke-width="2" fill="none"/></g>`).join("")}
      <path d="M150 120 C 120 115, 100 110, 80 112" stroke="var(--kesar)" stroke-width="2" fill="none"/><g ${fs}><text x="60" y="80">${esc(t("demo_horses"))}</text><text x="120" y="150">${esc(t("demo_reins"))}</text><text x="236" y="98">${esc(t("demo_charioteer"))}</text></g>`);
    case "lamp": return wrap(`<path d="M150 190h100c0 18-22 30-50 30s-50-12-50-30z" fill="var(--kesar)" opacity=".75"/><path d="M200 182c-14-14-14-36 0-62 14 26 14 48 0 62z" fill="#F2B84B" opacity=".9"/><path d="M200 176c-6-6-6-16 0-28 6 12 6 22 0 28z" fill="#FFF3C9"/>
      <circle cx="200" cy="150" r="70" fill="#F2B84B" opacity=".12" class="dm-pulse"/>`);
    case "mirror": return wrap(`<ellipse cx="200" cy="120" rx="70" ry="90" fill="var(--paper)" stroke="var(--line)" stroke-width="2"/><circle cx="200" cy="110" r="22" fill="none" stroke="var(--sage-deep)" stroke-width="2" opacity=".5" class="dm-pulse"/><text x="200" y="215" text-anchor="middle" font-family="var(--f-display)" font-size="18" fill="var(--sage-deep)">${esc(t("demo_whoami"))}</text>`);
    case "steps8": { const L8 = L()==="en" ? ["Yama","Niyama","Asana","Pranayama","Pratyahara","Dharana","Dhyana","Samadhi"] : ["यम","नियम","आसन","प्राणायाम","प्रत्याहार","धारणा","ध्यान","समाधी"]; return wrap(L8.map((w,i)=>`<g class="dm-rise" style="animation-delay:${i*.15}s"><rect x="${12+i*47}" y="${200-i*20}" width="44" height="${20+i*20}" rx="6" fill="var(--sage)" opacity="${.2+i*.09}"/><text x="${34+i*47}" y="${194-i*20}" text-anchor="middle" font-family="var(--f-body)" font-size="11" fill="var(--sage-deep)">${w}</text></g>`).join("")); }
    case "ocean": return wrap(`<rect x="0" y="120" width="400" height="130" fill="var(--sage)" opacity=".12"/><rect x="0" y="180" width="400" height="70" fill="var(--sage)" opacity=".2"/><g class="dm-wave"><path d="M0 120 C 50 105, 100 135, 150 120 S 250 105, 300 120 S 400 135, 450 120 S 550 105, 600 120" stroke="var(--sage-deep)" stroke-width="2" fill="none"/></g>
      ${[60,180,320].map((x,i)=>`<path d="M${x} 40 C ${x+10} 70, ${x-10} 90, ${x+20} 118" stroke="var(--kesar)" stroke-width="2" fill="none" class="dm-dash" style="animation-delay:${i*.5}s"/>`).join("")}`);
    case "clock": return wrap(`<circle cx="200" cy="125" r="80" fill="none" stroke="var(--line)" stroke-width="3"/><path d="M200 125 L200 65" stroke="var(--sage-deep)" stroke-width="3" stroke-linecap="round"/><g style="transform-origin:200px 125px" class="dm-spin"><path d="M200 125 L250 125" stroke="var(--kesar)" stroke-width="3" stroke-linecap="round"/></g><circle cx="200" cy="125" r="5" fill="var(--sage-deep)"/><text x="200" y="230" text-anchor="middle" ${fs}>३०–४५</text>`);
    case "paths": return wrap(`<circle cx="200" cy="50" r="18" fill="var(--kesar)" opacity=".8" class="dm-pulse"/>${[60,140,260,340].map((x,i)=>`<path d="M${x} 230 C ${x} 150, 200 120, 200 70" stroke="var(--sage)" stroke-width="2.5" fill="none" class="dm-dash" style="animation-delay:${i*.3}s"/>`).join("")}<g ${fs}><text x="30" y="246">राजयोग</text><text x="112" y="246">विपश्यना</text><text x="240" y="246">जप</text><text x="318" y="246">भक्ती</text></g>`);
  }
  return demoSVG("breath");
}


/* ---------- toast ---------- */
function toast(msg){ const box = $("#toasts"); if (!box) return; const el = document.createElement("div"); el.className="toast"; el.textContent = msg; box.appendChild(el); setTimeout(()=>{ el.style.opacity="0"; el.style.transition="opacity .4s"; setTimeout(()=>el.remove(),450); }, 3600); }

/* ---------- theme ---------- */
let hostTheme = null;
function applyTheme(){ const r = document.documentElement; if (S.theme==="system") { if (hostTheme) r.setAttribute("data-theme",hostTheme); else r.removeAttribute("data-theme"); } else r.setAttribute("data-theme",S.theme); }
function applyLang(){ applyContentLang(); document.documentElement.lang = L(); document.title = t("doc_title"); }

/* ---------- render: shell ---------- */
const NAV = ["today","learn","wisdom","practice","journal","progress"];
function render(){
  applyLang(); applyTheme();
  const root = $("#app");
  if (!Cloud.on || ui.recovery) { root.innerHTML = renderGate(); bindAccount(); return; }
  if (!S.profile.onboarded) { root.innerHTML = renderOnboarding(); bindOb(); return; }
  const tabs = v => NAV.map(n => `<button class="tab" data-act="nav" data-arg="${n}" ${ui.view===n?'aria-current="page"':""}>${ic(n)}<span>${t("nav_"+n)}</span></button>`).join("");
  const view = ui.view==="lesson" ? "learn" : (ui.view==="wlesson"||ui.view==="wtest") ? "wisdom" : ui.view;
  root.innerHTML = `<div class="shell"><nav class="rail" aria-label="${esc(t("rail_label"))}"><div class="brand">${mark}<span>${t("app")}</span></div>${NAV.map(n=>`<button class="tab" data-act="nav" data-arg="${n}" ${view===n?'aria-current="page"':""}>${ic(n)}<span>${t("nav_"+n)}</span></button>`).join("")}<div class="spacer"></div><button class="tab" data-act="nav" data-arg="settings" ${ui.view==="settings"?'aria-current="page"':""}>${ic("settings")}<span>${t("nav_settings")}</span></button></nav>
    <main class="main" id="main"><div class="col">${renderView()}</div></main>
    <nav class="tabbar" aria-label="${esc(t("rail_label"))}">${NAV.map(n=>`<button class="tab" data-act="nav" data-arg="${n}" ${view===n?'aria-current="page"':""}>${ic(n)}<span>${t("nav_"+n)}</span></button>`).join("")}</nav></div>`;
  afterRender();
}
function topbar(title){ return `<div class="topbar"><div class="brand">${mark}<span>${t("app")}</span></div><button class="iconbtn settings-btn" data-act="nav" data-arg="settings" aria-label="${esc(t("nav_settings"))}">${ic("settings")}</button></div>${title?`<h1>${esc(title)}</h1>`:""}`; }
function renderView(){
  switch(ui.view){ case "today": return vToday(); case "learn": return vLearn(); case "lesson": return vLesson(); case "wisdom": return vWisdom(); case "wlesson": return vWLesson(); case "wtest": return vWTest(); case "practice": return vPractice(); case "journal": return vJournal(); case "progress": return vProgress(); case "settings": return vSettings(); }
  return vToday();
}

const LANG_PICK = () => `<div class="pick" role="group" aria-label="Language / भाषा">${["mr","en"].map(l=>`<button class="opt" data-act="set-lang" data-arg="${l}" aria-pressed="${L()===l}" lang="${l}">${l==="en"?"English":"मराठी"}</button>`).join("")}</div>`;
/* ---------- sign-in gate (shown before anything else) ---------- */
function renderGate(){
  const a = ui.auth || (ui.auth = { mode: "in", msg: "", ok: false, busy: false, email: "" });
  const title = ui.recovery ? t("ac_set_pass") : a.mode === "up" ? t("gate_up_title") : t("gate_in_title");
  return `<div class="ob gate"><div class="ob-inner">${LANG_PICK()}
    <div class="gate-brand"><div class="ob-orb gate-orb">${orb()}</div><p class="eyebrow">${t("app")} · ${esc(t("tagline"))}</p></div>
    <div class="stack"><h1>${title}</h1>${ui.recovery ? "" : `<p class="muted">${t("gate_sub")}</p>`}</div>
    <section class="panel">${accountPanel(true)}</section>
    <p class="xs muted">${t("gate_note")}</p></div></div>`;
}

/* ---------- onboarding ---------- */
const OB_STEPS = ["welcome","exp","goals","time","tech","tod","safety","ready"];
function renderOnboarding(){
  const step = OB_STEPS[ui.ob]; const p = S.profile; let body = ""; let canNext = true;
  const prog = `<div class="ob-prog">${OB_STEPS.map((s,i)=>`<i class="${i<=ui.ob?"on":""}"></i>`).join("")}</div>`;
  if (step==="lang") { body = `<h1>${t("ob_lang_title")}</h1><p class="muted">${t("ob_lang_sub")}</p><div class="langs">${["en","mr","hi"].map(l=>`<button class="card-opt" data-act="ob-lang" data-arg="${l}" aria-pressed="${L()===l}">${STR[l]["lang_"+l]}<span class="small muted" style="font-family:var(--f-body)">${STR[l].tagline}</span></button>`).join("")}</div>`; }
  if (step==="welcome") body = `${LANG_PICK()}<div class="ob-orb">${orb()}</div><h1>${t("ob_welcome_title")}</h1><p class="muted">${t("ob_welcome_body")}</p><label class="field">${t("ob_name")}<input type="text" id="ob-name" value="${esc(p.name||Store.name)}" placeholder="${esc(t("ob_name_ph"))}" autocomplete="given-name"></label>`;
  if (step==="exp") body = `<h1>${t("ob_exp_title")}</h1><div class="stack">${["never","some","regular"].map(e=>`<button class="card-opt" data-act="ob-set" data-k="exp" data-arg="${e}" aria-pressed="${p.exp===e}"><b>${t("exp_"+e)}</b><span class="small muted">${t("exp_"+e+"_d")}</span></button>`).join("")}</div>`;
  if (step==="goals") { body = `<h1>${t("ob_goals_title")}</h1><p class="muted">${t("ob_goals_sub")}</p><div class="pick">${["relax","focus","emotion","aware","sleep","spirit","wisdom"].map(g=>`<button class="opt" data-act="ob-goal" data-arg="${g}" aria-pressed="${p.goals.includes(g)}">${t("goal_"+g)}</button>`).join("")}</div>`; canNext = p.goals.length>0; }
  if (step==="time") body = `<h1>${t("ob_time_title")}</h1><p class="muted">${t("ob_time_sub")}</p><div class="pick">${[5,10,15,20,30,45].map(m=>`<button class="opt num" data-act="ob-set" data-k="avail" data-arg="${m}" aria-pressed="${p.avail===m}">${t("min_short",{n:m})}</button>`).join("")}</div>`;
  if (step==="tech") body = `<h1>${t("ob_tech_title")}</h1><div class="stack">${["breath","body","guided","unsure"].map(e=>`<button class="card-opt" data-act="ob-set" data-k="tech" data-arg="${e}" aria-pressed="${p.tech===e}"><b>${t("tech_"+e)}</b></button>`).join("")}</div>`;
  if (step==="tod") body = `<h1>${t("ob_tod_title")}</h1><div class="pick">${["morning","afternoon","evening"].map(e=>`<button class="opt" data-act="ob-tod" data-arg="${e}" aria-pressed="${p.tod===e}">${t("tod_"+e)}</button>`).join("")}</div><label class="field">${t("s_reminder_time")}<input type="time" id="ob-time" value="${S.reminder.time}"></label>`;
  if (step==="safety") body = `<h1>${t("ob_safety_title")}</h1><ul class="safety stack" style="padding-left:1.2em;margin:0">${[1,2,3].map(i=>`<li>${t("ob_safety_"+i)}</li>`).join("")}</ul>`;
  if (step==="ready") { planInit(); body = `<div class="ob-orb">${orb()}</div><h1>${t("ob_ready_title")}</h1><p class="muted">${t("ob_ready_body",{min:S.plan.min})}</p>`; }
  const nextLabel = step==="safety" ? t("ob_safety_ack") : step==="ready" ? t("start") : t("next");
  return `<div class="ob"><div class="ob-inner">${prog}<div class="ob-body">${body}</div><div class="ob-foot">${ui.ob>0?`<button class="btn ghost" data-act="ob-back">${t("back")}</button>`:"<span></span>"}<button class="btn primary" data-act="ob-next" ${canNext?"":"disabled"}>${nextLabel}</button></div></div></div>`;
}
function bindOb(){ bindAccount(); const n = $("#ob-name"); if (n) n.addEventListener("input", e=>{ S.profile.name = e.target.value.slice(0,40); }); const tm = $("#ob-time"); if (tm) tm.addEventListener("change", e=>{ S.reminder.time = e.target.value || "07:00"; }); }

/* ---------- today ---------- */
function greeting(){ const h = new Date().getHours(); return h<12 ? t("greet_morning") : h<17 ? t("greet_afternoon") : t("greet_evening"); }
function prefScript(){ return { breath:"breath", body:"body", guided:"breath", unsure:"breath" }[S.profile.tech] || "breath"; }
function reminderText(){
  if (!S.reminder.on) return null; const [hh,mm] = S.reminder.time.split(":").map(Number); const now = new Date(); const at = new Date(); at.setHours(hh,mm,0,0);
  const tStr = D(S.reminder.time);
  const st = stats(); const when = (at>now && !st.practicedToday) ? t("today_reminder_today",{t:tStr}) : t("today_reminder_tomorrow",{t:tStr});
  return st.practicedToday ? t("today_reminder_done",{when}) : t("today_reminder_next",{when});
}
function renderPlan(){
  const s = stage(); const mins = ["5","10","10–15", "15+"];
  return `<section class="section"><div class="section-h"><h3>${t("plan_title")}</h3><span class="xs muted">${t("plan_later")}</span></div><div class="ladder">${[1,2,3,4].map((n,i)=>`<div class="rung ${i===s?"now":i<s?"past":""}"><span class="xs">${i===s?t("plan_now"):"&nbsp;"}</span><span class="m num">${D(mins[i])}</span><span class="d">${t("plan_stage_"+n)}</span></div>`).join("")}</div></section>`;
}
function firstSentence(s){ const m = String(s).match(/^.*?[.।?!](\s|$)/); return m ? m[0].trim() : s; }
function relDate(ts){ const d = startOfDay(Date.now()) - startOfDay(ts); if (d<=0) return t("date_today"); if (d<=DAY) return t("date_yesterday"); return new Date(ts).toLocaleDateString(L()==="en"?"en-IN":L()+"-IN",{day:"numeric",month:"short"}); }

/* ---------- learn ---------- */
function techCard(x){ return `<article class="tcard"><div class="row between" style="flex-wrap:nowrap"><h3>${esc(x.name)}</h3><button class="bm" data-act="bm" data-arg="${x.id}" aria-pressed="${S.saved.includes(x.id)}" aria-label="${esc(t("save_item"))}">${ic("bookmark", S.saved.includes(x.id)?'fill="currentColor"':"")}</button></div><p class="small">${esc(x.purpose)}</p><div class="row" style="gap:6px"><span class="chip sage">${esc(x.level)}</span>${x.tags.map(g=>`<span class="chip">${esc(g)}</span>`).join("")}</div><p class="xs muted">${t("tech_full_module")}</p></article>`; }
function techLib(){
  const all = C().techniques; const tags = [...new Set(all.flatMap(x=>x.tags))];
  const q = ui.techQ.trim().toLowerCase();
  const list = all.filter(x=>(!ui.techTag || x.tags.includes(ui.techTag)) && (!q || (x.name+" "+x.purpose+" "+x.tags.join(" ")).toLowerCase().includes(q)));
  return `<input type="search" id="tech-q" placeholder="${esc(t("search_tech"))}" value="${esc(ui.techQ)}" aria-label="${esc(t("search_tech"))}">
   <div class="segs">${[""].concat(tags).map(g=>`<button class="seg" data-act="ttag" data-arg="${esc(g)}" aria-selected="${ui.techTag===g}">${g?esc(g):t("all")}</button>`).join("")}</div>
   <div class="tgrid" id="tech-list">${list.map(techCard).join("") || `<p class="muted">—</p>`}</div>`;
}

/* ---------- lesson ---------- */
/* ---------- practice ---------- */
/* ---------- journal ---------- */
function vJournal(){
  const es = [...J.entries].sort((a,b)=>b.at-a.at);
  const draft = ui.jDraft || { mood:0, text:"" };
  return `${topbar(t("journal_title"))}<p class="muted">${t("journal_sub")}</p>
  <section class="panel stack"><h3>${t("j_new")}</h3><div class="pick" role="group" aria-label="${esc(t("j_mood"))}">${[1,2,3,4,5].map(m=>`<button class="opt" data-act="jmood" data-arg="${m}" aria-pressed="${draft.mood===m}">${t("mood_"+m)}</button>`).join("")}</div>
   <label class="sr" for="j-text">${t("j_new")}</label><textarea id="j-text" placeholder="${esc(t("j_ph"))}">${esc(draft.text)}</textarea><div><button class="btn primary" data-act="jsave">${t("save")}</button></div></section>
  <section class="section">${es.length? es.map(e=>`<article class="entry"><div class="row between"><span class="xs muted">${relDate(e.at)} · ${D(String(new Date(e.at).getHours()).padStart(2,"0")+":"+String(new Date(e.at).getMinutes()).padStart(2,"0"))}${e.min?" · "+t("j_session",{n:e.min}):""}</span>${e.mood?`<span class="chip clay">${t("mood_"+e.mood)}</span>`:""}</div>${e.text?`<p>${esc(e.text)}</p>`:""}
    <div>${ui.confirm===e.id?`<span class="row"><span class="small">${t("confirm_delete")}</span><button class="btn small" data-act="jdel-yes" data-arg="${e.id}">${t("yes_delete")}</button><button class="btn ghost small" data-act="jdel-no">${t("cancel")}</button></span>`:`<button class="btn ghost small" data-act="jdel" data-arg="${e.id}">${t("delete")}</button>`}</div></article>`).join("") : `<p class="muted">${t("j_empty")}</p>`}</section>`;
}

/* ---------- progress ---------- */
function vProgress(){
  const st = stats(); const N = lessonsArr().length;
  const last7 = [...Array(7)].map((_,i)=>{ const d = startOfDay(Date.now()) - (6-i)*DAY; const m = Math.round(S.sessions.filter(s=>startOfDay(s.at)===d).reduce((a,s)=>a+s.min,0)); return { d, m }; });
  const max = Math.max(10, ...last7.map(x=>x.m));
  const bars = last7.map(x=>`<div class="bar ${x.m?"":"zero"}"><b class="num">${x.m?D(x.m):""}</b><i style="height:${Math.max(2,(x.m/max)*100)}%"></i><small>${new Date(x.d).toLocaleDateString(L()==="en"?"en-IN":L()+"-IN",{weekday:"narrow"})}</small></div>`).join("");
  const wk0 = (()=>{ const x=new Date(); x.setHours(0,0,0,0); return x.getTime() - ((x.getDay()+6)%7)*DAY - 11*7*DAY; })();
  const byDay = {}; S.sessions.forEach(s=>{ const k=dayKey(s.at); byDay[k]=(byDay[k]||0)+s.min; });
  const heat = [...Array(12)].map((_,w)=>`<div class="heat-col">${[...Array(7)].map((_,d)=>{ const ts = wk0 + (w*7+d)*DAY; const v = byDay[dayKey(ts)]||0; const lv = ts>Date.now()?"":v>=20?"l3":v>=10?"l2":v>0?"l1":""; return `<i class="${lv}" title="${D(dayKey(ts))} · ${D(Math.round(v))} ${t("min")}"></i>`; }).join("")}</div>`).join("");
  const moods = J.entries.filter(e=>e.mood).sort((a,b)=>a.at-b.at).slice(-21);
    return `${topbar(t("progress_title"))}
  <p class="muted">${esc(t("week_summary",{d:st.wkDays,m:st.wkMin}))}</p>
  <div class="stat-line">${[[st.total,"p_total_min"],[st.count,"p_sessions"],[st.streak,"p_streak"],[st.lessonsDone+"/"+N,"p_lessons"],[st.xp,"p_xp"]].map(([v,k])=>`<div class="stat"><span class="v num">${D(v)}</span><span class="k">${t(k)}</span></div>`).join("")}</div>
  <section class="section"><div class="section-h"><h3>${t("p_last7")}</h3><span class="xs muted">${t("min")}</span></div><div class="bars">${bars}</div></section>
  <div class="split"><section class="section"><div class="section-h"><h3>${t("p_weeks")}</h3></div><div class="heat">${heat}</div></section>
   <section class="section"><h3>${t("p_month")}</h3><p class="num" style="font-family:var(--f-display);font-size:var(--t-xl)">${D(st.mDays)}<span class="small muted" style="font-family:var(--f-body)"> / ${D(S.weekly*4)} ${t("p_days")}</span></p><div class="jstep" style="display:block;padding:0"><div class="meter"><i style="width:${Math.min(100,st.mDays/(S.weekly*4)*100)}%"></i></div></div></section></div>
  <section class="section"><h3>${t("p_mood")}</h3>${moods.length?`<div class="moods" aria-label="${esc(t("p_mood"))}">${moods.map(e=>`<i style="height:${e.mood*20}%" title="${esc(t("mood_"+e.mood))}"></i>`).join("")}</div><div class="row between xs muted"><span>${t("mood_1")}</span><span>${t("mood_5")} ↑</span></div>`:`<p class="small muted">${t("p_no_mood")}</p>`}<p class="xs muted">${t("p_mood_note")}</p></section>
${vProgressCourse()}
  ${vProgressWisdom()}
  <section class="section"><h3>${t("p_badges")}</h3><div class="badges">${BADGES.map(([id,icn])=>`<div class="badge ${S.badges[id]?"got":""}"><span class="ic">${ic(icn)}</span><b class="small">${t("b_"+id)}</b><span class="xs muted">${t("b_"+id+"_d")}</span>${S.badges[id]?`<span class="xs muted">${relDate(S.badges[id])}</span>`:""}</div>`).join("")}</div></section>
`;
}
/* ---------- course (5 levels) ---------- */
const lessonGet = id => COURSE.lessons.find(l => l.id === id);
const lvlLessons = n => COURSE.lessons.filter(l => l.lvl === n);
const lnum = l => D(l.id);
function lessonState(l){ const i = lessonIdx(l.id); if (S.lessons[l.id]&&S.lessons[l.id].done) return "done"; if (i===0) return "next"; const prev = lessonsArr()[i-1]; return (S.lessons[prev.id]&&S.lessons[prev.id].done) ? "next" : "locked"; }
function lessonRow(l){ const s = lessonState(l); const sv = S.saved.includes(l.id);
  return `<div class="li ${s==="locked"?"locked":""}" style="padding-right:0"><button class="li" style="border:0;padding:0" data-act="open-lesson" data-arg="${l.id}" ${s==="locked"?`aria-disabled="true" title="${esc(t("locked"))}"`:""}><span class="ls ${s} num">${s==="done"?ic("check"):s==="locked"?ic("lock"):lnum(l)}</span><span class="grow"><span class="title">${esc(l.title)}</span><br><span class="xs muted num">${t("lesson_n",{n:l.id})} · ${esc(SCRIPTS[l.guided.script].name)} · ${t("min_short",{n:l.guided.min})}${s==="next"?" · "+t("up_next"):""}</span></span></button><button class="bm" data-act="bm" data-arg="${l.id}" aria-pressed="${sv}" aria-label="${esc(sv?t("saved_item"):t("save_item"))}">${ic("bookmark", sv?'fill="currentColor"':"")}</button></div>`; }
function courseMap(){
  return COURSE.levels.map(lv => { const ls = lvlLessons(lv.n); const d = ls.filter(l=>S.lessons[l.id]&&S.lessons[l.id].done).length; const open = lessonState(ls[0]) !== "locked"; const books = COURSE.books.filter(b=>b.lvl===lv.n);
    return `<section class="section level ${open?"":"lv-locked"}"><div class="level-head"><span class="level-badge ${open?"":"off"} num">${D(lv.n)}</span><div class="grow"><h2>${esc(lv.name)}</h2><p class="small muted num">${esc(lv.sub)} · ${t("lessons_count",{d,t:ls.length})}</p></div>${d===ls.length?`<span class="chip sage">${t("completed")}</span>`:open?"":`<span class="chip">${ic("lock",'style="width:13px;height:13px;vertical-align:-2px"')} ${t("lvl_locked")}</span>`}</div>
      <p class="small">${esc(lv.desc)}</p><div class="meter lv-meter"><i style="width:${d/ls.length*100}%"></i></div>
      <div class="list">${ls.map(lessonRow).join("")}</div>
      ${books.length?`<p class="xs muted">${t("further_reading")}: ${books.map(b=>esc(b.t)+" ("+esc(b.a)+")").join(", ")}</p>`:""}</section>`; }).join("");
}
function vRefs(){
  return `<section class="section"><h2>${t("refs_title")}</h2><p class="small muted">${t("refs_sub")}</p>
    <div class="list">${COURSE.books.map((b,i)=>`<div class="li"><span class="ls num">${D(i+1)}</span><span class="grow"><span class="title">${esc(b.t)}</span><br><span class="small muted">${esc(b.a)} · ${t("level",{n:b.lvl})}</span></span></div>`).join("")}</div>
    <p class="xs muted">${t("refs_note")}</p></section>
   <section class="section"><h3>${t("refs_primary")}</h3><ul class="benefits">${t("refs_primary_list").map(x=>`<li>${esc(x)}</li>`).join("")}</ul></section>
   <section class="section"><h3>${t("refs_modern")}</h3><p class="small">${t("refs_modern_note")}</p></section>`;
}
function vLearn(){
  const tabs = ["course","tech","refs","saved","done"];
  const seg = `<div class="segs" role="tablist">${tabs.map(x=>`<button class="seg" role="tab" data-act="ltab" data-arg="${x}" aria-selected="${ui.learnTab===x}">${t("tab_"+x)}</button>`).join("")}</div>`;
  let body = "";
  if (ui.learnTab==="course") body = courseMap();
  if (ui.learnTab==="tech") body = techLib();
  if (ui.learnTab==="refs") body = vRefs();
  if (ui.learnTab==="saved") { const ls = lessonsArr().filter(l=>S.saved.includes(l.id)); const ts = C().techniques.filter(x=>S.saved.includes(x.id)); const wsv = WL().filter(x=>S.saved.includes(x.id)); body = (ls.length||ts.length||wsv.length) ? `<div class="list">${ls.map(lessonRow).join("")}${wsv.map(wRow).join("")}</div>${ts.length?`<div class="tgrid">${ts.map(techCard).join("")}</div>`:""}` : `<p class="muted">${t("saved_empty")}</p>`; }
  if (ui.learnTab==="done") { const ls = lessonsArr().filter(l=>S.lessons[l.id]&&S.lessons[l.id].done); body = ls.length ? `<div class="list">${ls.map(lessonRow).join("")}</div>` : `<p class="muted">${t("done_empty")}</p>`; }
  return `${topbar(t("learn_title"))}<p class="muted">${t("learn_sub")}</p>${seg}${body}`;
}

/* ---------- lesson page ---------- */
const SECS = ["intro","obj","concept","example","demo","steps","guided","tips","mistakes","practice","quiz","complete"];
function narrBtn(l){ return (VM()[l.intro.trim()] || (L() === "en" && "speechSynthesis" in window)) ? `<button class="btn small narr" data-act="narrate" data-arg="${l.id}" aria-pressed="${N.playing===l.id}">${ic(N.playing===l.id?"pause":"play")} ${N.playing===l.id?t("narr_stop"):t("narr_play")}</button>` : ""; }
function safetyBox(l){ return l.safety ? `<aside class="safety-box" role="note"><b>${t("safety_title")}</b><ul>${l.safety.map(x=>`<li>${esc(x)}</li>`).join("")}</ul></aside>` : ""; }
function vLesson(){
  const l = lessonGet(ui.lesson); if (!l) { ui.view="learn"; return vLearn(); }
  const i = lessonIdx(l.id); const s = ui.step; const sec = SECS[s]; const rec = S.lessons[l.id] || {}; const lv = COURSE.levels[l.lvl-1];
  let b = "";
  if (sec==="intro") b = `<div class="teacher"><div class="teacher-av">${orb()}</div><div class="stack-s"><p class="eyebrow">${t("teacher_says")}</p>${narrBtn(l)}</div></div><p class="spoken">${esc(l.intro)}</p>${l.source?`<p class="eyebrow">${t("w_sec_verse")} <span class="tagm src">${t("w_tag_source")}</span></p>${verseBlock(l.source.verse, l.source.ref, true)}<p class="tr">${esc(l.source.tr)}</p>`:""}${safetyBox(l)}`;
  if (sec==="obj") b = `<ul class="benefits">${l.objectives.map(o=>`<li>${esc(o)}</li>`).join("")}</ul>`;
  if (sec==="concept") { b = l.concept.map(p=>`<p>${esc(p)}</p>`).join(""); const wl = l.wisdom && wGet(l.wisdom); if (wl) b += `<button class="link-card" data-act="open-w" data-arg="${wl.id}"><span class="eyebrow">${t("w_linked")} · ${esc(WISDOM.srcs[wl.src].name)}</span>${wl.verse?`<span class="sa" lang="sa">${esc(wl.verse.split("\n")[0])}</span>`:""}<span class="small">${esc(wl.title)}</span><span class="small sage-t">${t("w_open")} →</span></button>`; }
  if (sec==="example") b = `<div class="example"><b>${esc(l.example.title)}</b><p>${esc(l.example.text)}</p></div><p class="xs muted">${t("example_note")}</p>`;
  if (sec==="demo") b = `<p class="eyebrow">${t("demo_label")}</p><div class="demo">${demoSVG(l.demo)}</div>`;
  if (sec==="steps") b = `<ol class="steps-list">${l.steps.map(x=>`<li><span>${esc(x)}</span></li>`).join("")}</ol>${safetyBox(l)}`;
  if (sec==="guided") { const tl = buildTimeline(l.guided.script, l.guided.min); const sc = SCRIPTS[l.guided.script];
    b = `<div class="hero" style="grid-template-columns:1fr"><div class="orb-wrap">${orb()}</div><div class="hero-body"><p class="eyebrow num">${t("guided_len",{n:Math.round(tl.total/60)})}</p><h2>${esc(sc.name)}</h2><div><button class="btn primary" data-act="guided" data-script="${l.guided.script}" data-min="${l.guided.min}" data-lesson="${l.id}">${ic("play")}${t("play_guided")}</button></div><p class="xs muted">${t("guided_audio_note")}</p></div></div>
      <details class="transcript"><summary>${t("transcript")}</summary><ol>${tl.events.filter(e=>e.kind==="voice").map(c=>`<li><span class="num">${fmtClock(c.t)}</span> · ${esc(c.text)}</li>`).join("")}</ol></details>`; }
  if (sec==="tips") b = `<ul class="benefits">${l.tips.map(x=>`<li>${esc(x)}</li>`).join("")}</ul>`;
  if (sec==="mistakes") b = `<div class="mlist">${l.mistakes.map(([m,f])=>`<div class="mrow"><p class="mm">${ic("x",'style="width:16px;height:16px;vertical-align:-3px"')} ${esc(m)}</p><p class="mf">${ic("check",'style="width:16px;height:16px;vertical-align:-3px"')} ${esc(f)}</p></div>`).join("")}</div>`;
  if (sec==="practice") b = `<div class="panel stack"><p class="eyebrow">${t("daily_rec")}</p><p>${esc(l.daily)}</p></div>
     <div class="stack"><p class="eyebrow">${t("assignment")}</p><p>${esc(l.assignment)}</p><label class="check"><input type="checkbox" id="ex-did" ${rec.ex?"checked":""}> <span>${t("ex_did")}</span></label></div>
     <div class="panel stack"><p class="eyebrow">${t("reflect")}</p><p>${esc(l.reflect)}</p><div><button class="btn small" data-act="reflect" data-arg="${l.id}">${ic("pen")}${t("reflect_write")}</button></div></div>`;
  if (sec==="quiz") { const pk = ui.quizPick; const answered = pk!=null; const right = answered && pk===l.quiz.a;
    b = `<p class="lead">${esc(l.quiz.q)}</p><div class="quiz-opts">${l.quiz.opts.map((o,k)=>`<button class="qopt ${answered&&k===pk?(right?"right":"wrong"):""} ${rec.quiz&&k===l.quiz.a&&!answered?"right":""}" data-act="quiz" data-arg="${k}">${esc(o)}</button>`).join("")}</div>
      ${answered?`<div class="feedback" role="status"><b>${right?t("quiz_correct"):t("quiz_wrong")}</b>${right?" "+esc(l.quiz.why):""}</div>`:""}`; }
  if (sec==="complete") { const can = rec.quiz; const done = rec.done; const nx = lessonsArr()[i+1]; const lvDone = levelDone(l.lvl);
    b = done ? `<div class="stack" style="align-items:flex-start"><div class="ob-orb" style="width:120px;height:120px">${orb()}</div><h2>${t("lesson_done_title")}</h2><p class="muted">${t("lesson_done_body")}</p>${lvDone?`<div class="suggest"><b>${t("lvl_done_title",{n:l.lvl})}</b><p class="small">${t("lvl_done_body")}</p></div>`:""}<div class="row">${nx?`<button class="btn primary" data-act="open-lesson" data-arg="${nx.id}">${t("next_lesson")}</button>`:""}<button class="btn" data-act="nav" data-arg="learn">${t("back_to_course")}</button>${Store.dl?`<button class="btn ghost" data-act="guide-dl" data-arg="${l.id}">${t("download_guide")}</button>`:""}</div></div>`
      : `<p>${can?"":esc(t("need_quiz"))}</p><div class="row"><button class="btn primary" data-act="complete" data-arg="${l.id}" ${can?"":"disabled"}>${ic("check")}${t("mark_complete")}</button>${can?"":`<button class="btn" data-act="lstep" data-arg="${SECS.indexOf("quiz")}">${t("sec_quiz")}</button>`}</div>`; }
  return `<div class="lesson-top"><div class="row between"><button class="btn ghost small" data-act="nav" data-arg="learn">${ic("chevL")}${t("learn_title")}</button><button class="bm" data-act="bm" data-arg="${l.id}" aria-pressed="${S.saved.includes(l.id)}" aria-label="${esc(t("save_item"))}">${ic("bookmark", S.saved.includes(l.id)?'fill="currentColor"':"")}</button></div>
    <p class="eyebrow num">${t("level",{n:l.lvl})} · ${esc(lv.name)} · ${t("lesson_n",{n:l.id})}</p><h1>${esc(l.title)}</h1>
    <div class="dots" aria-label="${esc(t("step_of",{a:s+1,b:SECS.length}))}">${SECS.map((x,k)=>`<button data-act="lstep" data-arg="${k}" class="${k===s?"cur":k<s||rec.done?"done":""}" aria-label="${esc(t("sec_"+x))}"></button>`).join("")}</div></div>
    <article class="lesson-body"><p class="eyebrow num">${t("step_of",{a:s+1,b:SECS.length})}</p><h2>${t("sec_"+sec)}</h2>${b}</article>
    <div class="lesson-nav"><button class="btn" data-act="lstep" data-arg="${s-1}" ${s===0?"disabled":""}>${ic("chevL")}${t("back")}</button>${s<SECS.length-1?`<button class="btn primary" data-act="lstep" data-arg="${s+1}">${t("next")}${ic("chevR")}</button>`:"<span></span>"}</div>`;
}
function guideText(id){ const l = lessonGet(id); const H = k => "\n\n"+t("sec_"+k)+"\n";
  return `${t("app")} — ${t("lesson_n",{n:l.id})}: ${l.title}\n${COURSE.levels[l.lvl-1].name}`+H("intro")+l.intro+(l.source?"\n\n"+l.source.verse+"\n— "+l.source.ref+"\n"+l.source.tr:"")+H("obj")+l.objectives.map(x=>"• "+x).join("\n")+H("concept")+l.concept.join("\n\n")+H("example")+l.example.title+": "+l.example.text+H("steps")+l.steps.map((x,i)=>D(i+1)+". "+x).join("\n")+H("tips")+l.tips.map(x=>"• "+x).join("\n")+H("mistakes")+l.mistakes.map(([m,f])=>"✗ "+m+"\n✓ "+f).join("\n")+H("practice")+l.daily+"\n"+l.assignment+"\n"+t("reflect")+": "+l.reflect+(l.safety?"\n\n"+t("safety_title")+"\n"+l.safety.map(x=>"• "+x).join("\n"):"")+"\n"; }

/* ---------- today ---------- */
function nextLesson(){ return lessonsArr().find(l=>!(S.lessons[l.id]&&S.lessons[l.id].done)); }
function todayChallenge(){ const nl = nextLesson() || lessonsArr()[lessonsArr().length-1]; return { l: nl, text: nl.daily }; }
function weekSummary(){ const st = stats(); const prevStart = st.wkStart - 7*DAY; const prev = S.sessions.filter(s=>s.at>=prevStart && s.at<st.wkStart); const pm = Math.round(prev.reduce((a,s)=>a+s.min,0));
  const lessonsWk = Object.values(S.lessons).filter(v=>v.done && v.at>=st.wkStart).length; const chal = Object.keys(S.daily||{}).filter(k=>k>=dayKey(st.wkStart)).length;
  const msg = st.wkMin === 0 ? t("ws_msg_0") : st.wkMin >= pm ? t("ws_msg_up") : t("ws_msg_steady");
  return `<section class="week-sum"><div class="row between"><h3>${t("ws_title")}</h3><span class="xs muted">${t("ws_vs",{m:pm})}</span></div>
    <div class="stat-line">${[[st.wkMin,"ws_min"],[st.wkDays,"ws_days"],[lessonsWk,"ws_lessons"],[chal,"ws_chal"]].map(([v,k])=>`<div class="stat"><span class="v num">${D(v)}</span><span class="k">${t(k)}</span></div>`).join("")}</div><p class="small">${esc(msg)}</p></section>`; }
function vToday(){
  const st = stats(); const nl = nextLesson(); const name = S.profile.name || Store.name || "";
  const sug = planSuggestion(); const m = S.plan.min;
  const rec = nl ? nl.guided : { script: prefScript(), min: m }; const recMin = nl ? Math.max(rec.min, 0) : m; const sc = SCRIPTS[rec.script];
  const lastPos = S.lastPos && S.lastPos.lesson === (nl&&nl.id) && S.lastPos.step>0 ? S.lastPos.step : 0;
  const wkLabels = L()==="en" ? ["M","T","W","T","F","S","S"] : ["सो","मं","बु","गु","शु","श","र"]; const todayIdx = (new Date().getDay()+6)%7;
  const dots = wkLabels.map((d,i)=>{ const k = dayKey(st.wkStart + i*DAY); return `<span class="wd ${st.days.has(k)?"on":""} ${i===todayIdx?"today":""}"><i></i>${d}</span>`; }).join("");
  const rem = reminderText(); const ch = todayChallenge(); const chDone = !!(S.daily||{})[dayKey(Date.now())];
  const streakTxt = st.streak>0 ? t("streak",{n:st.streak}) : (S.sessions.length ? t("streak_paused") : t("streak_0"));
  const lv = nl ? COURSE.levels[nl.lvl-1] : null;
  return `${topbar()}
  <div class="greet stack-s"><p class="eyebrow">${new Date().toLocaleDateString(LOC(),{weekday:"long",day:"numeric",month:"long"})}</p><h1>${esc(greeting())}${name?", "+esc(name):""}</h1><p class="muted">${t("today_sub")}</p></div>
  ${sug?`<div class="suggest"><h3>${t("plan_suggest_title")}</h3><p class="small">${t("plan_suggest_body",sug)}</p><div class="row"><button class="btn primary small" data-act="plan-accept">${t("plan_accept",sug)}</button><button class="btn ghost small" data-act="plan-stay">${t("plan_stay",sug)}</button></div></div>`:""}
  <section class="hero" aria-label="${esc(t("today_rec"))}"><div class="orb-wrap">${orb()}</div><div class="hero-body">
    <p class="eyebrow">${t("today_rec")}</p><h2>${esc(sc.name)}</h2>
    <div class="meta"><span class="chip sage num">${t("min_short",{n:recMin})}</span><span class="chip">${esc(streakTxt)}</span></div>
    <div class="row"><button class="btn primary" data-act="guided" data-script="${rec.script}" data-min="${recMin}" ${nl?`data-lesson="${nl.id}"`:""}>${ic("play")}${t("start_session",{n:recMin})}</button><button class="btn ghost" data-act="nav" data-arg="practice">${t("nav_practice")}</button></div></div></section>
  ${nl?`<section class="section"><div class="section-h"><h2>${t("today_continue")}</h2><span class="xs muted num">${t("lessons_count",{d:st.lessonsDone,t:lessonsArr().length})}</span></div>
    <button class="li" data-act="open-lesson" data-arg="${nl.id}"><span class="ls next num">${lnum(nl)}</span><span class="grow"><span class="xs muted">${t("level",{n:nl.lvl})} · ${esc(lv.name)}</span><br><span class="title">${esc(nl.title)}</span><br><span class="small muted">${esc(firstSentence(nl.objectives[0]))}</span></span><span class="chip sage">${lastPos?t("resume_lesson",{n:lastPos+1}):t("open_lesson")}</span></button></section>`
   : `<section class="panel"><p>${t("all_done")}</p></section>`}
  <section class="chal-card"><div class="row between"><p class="eyebrow">${t("daily_chal")}</p><span class="xs muted">${t("lesson_n",{n:ch.l.id})}</span></div><p>${esc(ch.text)}</p>
    <div>${chDone?`<span class="chip sage">${ic("check",'style="width:14px;height:14px"')} ${t("chal_done")}</span>`:`<button class="btn small primary" data-act="daily-done">${t("chal_mark")}</button>`}</div></section>
  ${dailyCard(true)}
  ${weekSummary()}
  <div class="split">
    <section class="section"><h3>${t("today_week")}</h3><div class="weekdots">${dots}</div><p class="small muted num">${t("today_days_practised",{n:st.wkDays,g:S.weekly})}</p></section>
    <section class="section"><h3>${t("today_reminder")}</h3>${rem?`<p class="small">${esc(rem)}</p>`:`<p class="small muted">${t("today_reminder_off")}</p><div><button class="btn small" data-act="nav" data-arg="settings">${t("set_time")}</button></div>`}</section>
  </div>
  <section class="section"><h3>${t("today_quick")}</h3><p class="small muted">${t("today_quick_sub")}</p><div class="pick">${[5,10,15,20].map(n=>`<button class="opt num" data-act="guided" data-script="breath" data-min="${n}">${t("min_short",{n})}</button>`).join("")}</div></section>`;
}

/* ---------- practice library ---------- */
const PRACTICE_GROUPS = [["pg_med", ["settle","breath","count","thoughts","mindful","witness","dharana","mantra","maitri"]], ["pg_breath", ["deep","anulom","bhramari","routine"]], ["pg_relax", ["body","nidra"]], ["pg_trad", ["pratyahara","gita","inquiry","ocean","silence","sadhana"]]];
const SCRIPT_MINS = { deep:[5,10], anulom:[5,10], bhramari:[5], routine:[15], sadhana:[30,45], nidra:[20,30], silence:[30,45], body:[10,20], posture:[5] };
function scriptUnlocked(k){ const l = COURSE.lessons.find(x=>x.guided.script===k); return !l || lessonState(l) !== "locked"; }
function vPractice(){
  const tm = ui.timer;
  return `${topbar(t("nav_practice"))}
  <section class="section"><h2>${t("guided_title")}</h2><p class="small muted">${t("guided_sub2")}</p>
   ${PRACTICE_GROUPS.map(([g, ks]) => `<p class="eyebrow">${t(g)}</p><div class="list">${ks.map(k => { const ok = scriptUnlocked(k); const mins = SCRIPT_MINS[k] || [5,10,15,20];
     return `<div class="li ${ok?"":"locked"}"><span class="grow"><span class="title">${esc(SCRIPTS[k].name)}</span>${ok?"":`<br><span class="xs muted">${t("unlock_by_lesson",{n:COURSE.lessons.find(x=>x.guided.script===k).id})}</span>`}</span><div class="pick">${ok?mins.map(n=>`<button class="opt num" style="padding:8px 12px" data-act="guided" data-script="${k}" data-min="${n}">${D(n)}</button>`).join(""):ic("lock",'style="width:18px;height:18px;color:var(--faint)"')}</div></div>`; }).join("")}</div>`).join("")}
   <p class="xs muted">${t("min")}</p></section>
  <section class="panel stack"><h2>${t("snd_title")}</h2><p class="small muted">${t("snd_sub")}</p>${soundPicker("pr")}
   <div class="row"><button class="btn small" data-act="snd-preview">${ic("play")} ${t("snd_preview")}</button><button class="btn ghost small" data-act="snd-stop">${t("snd_stop")}</button></div></section>
  <section class="panel stack" aria-labelledby="timer-h"><h2 id="timer-h">${t("timer_title")}</h2><p class="small muted">${t("timer_sub")}</p>
   <p class="eyebrow">${t("t_duration")}</p><div class="pick">${DUR.map(n=>`<button class="opt num" data-act="tset" data-k="min" data-arg="${n}" aria-pressed="${tm.min===n}">${t("min_short",{n})}</button>`).join("")}<label class="sr" for="t-custom">${t("t_custom")}</label><input id="t-custom" type="number" min="1" max="120" style="width:96px;min-height:44px" placeholder="${esc(t("t_custom"))}" value="${DUR.includes(tm.min)?"":tm.min}"></div>
   <p class="eyebrow">${t("t_interval")}</p><div class="pick">${[0,1,2,5,10].map(n=>`<button class="opt" data-act="tset" data-k="interval" data-arg="${n}" aria-pressed="${tm.interval===n}" ${tm.silent?"disabled":""}>${n?t("t_every",{n}):t("t_off")}</button>`).join("")}</div>
   <label class="switch"><span><b>${t("t_silent")}</b><br><span class="small muted">${t("t_silent_d")}</span></span><input type="checkbox" class="toggle" id="t-silent" ${tm.silent?"checked":""}></label>
   <p class="xs muted">${t("t_sound_from")}</p>
   <button class="btn primary block" data-act="timer-start">${ic("play")}${t("t_start")}</button></section>`;
}

/* ---------- progress: levels, certificates, rewards ---------- */
function vProgressCourse(){
  const lv = COURSE.levels;
  const journey = `<section class="section"><h3>${t("p_journey")}</h3><div class="journey">${lv.map(x=>{ const ls = lvlLessons(x.n); const d = ls.filter(l=>S.lessons[l.id]&&S.lessons[l.id].done).length; const open = lessonState(ls[0])!=="locked"; return `<div class="jstep"><span class="level-badge ${open?"":"off"} num">${D(x.n)}</span><div><b>${esc(x.name)}</b><p class="xs muted num">${esc(x.sub)} · ${t("lessons_count",{d,t:ls.length})}</p><div class="meter"><i style="width:${d/ls.length*100}%"></i></div></div></div>`; }).join("")}</div></section>`;
  const certs = lv.filter(x=>levelDone(x.n));
  const certSec = `<section class="section"><h3>${t("cert_title")}</h3>${certs.length ? certs.map(x=>`<div class="cert">${certSVG(x.n)}</div>${Store.dl?`<div><button class="btn small" data-act="cert-dl" data-arg="${x.n}">${t("cert_save")}</button></div>`:""}`).join("") : `<p class="small muted">${t("cert_locked2")}</p>`}</section>`;
  const rewards = `<section class="section"><h3>${t("rw_title")}</h3><p class="small muted">${t("rw_sub")}</p><div class="badges">${Object.keys(REWARDS).map(k=>{ const ok = unlocked(k); const grp = MUSIC.includes(k)?"mu_":"na_"; return `<div class="badge ${ok?"got":""}"><span class="ic">${ic(ok?"music":"lock")}</span><b class="small">${t(grp+k)}</b><span class="xs muted">${esc(rewardHint(k))}</span></div>`; }).join("")}</div></section>`;
  return journey + rewards + certSec;
}
function certSVG(n){
  n = n || 1; const lv = COURSE.levels[n-1]; const name = esc(S.profile.name || Store.name || "");
  const ats = lvlLessons(n).map(l=>(S.lessons[l.id]||{}).at||0); const when = new Date(Math.max(...ats, 1)).toLocaleDateString(LOC(),{day:"numeric",month:"long",year:"numeric"});
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 520" role="img" aria-label="${esc(t("cert_title"))}"><rect width="800" height="520" fill="#FBF8F1"/><rect x="24" y="24" width="752" height="472" fill="none" stroke="#566E51" stroke-width="2"/><rect x="34" y="34" width="732" height="452" fill="none" stroke="#D9CFBC"/>
   <circle cx="400" cy="112" r="44" fill="#DDE4D3"/><circle cx="400" cy="112" r="26" fill="#566E51" opacity=".45"/><circle cx="400" cy="112" r="12" fill="#566E51"/>
   <text x="400" y="200" text-anchor="middle" font-family="Tiro Devanagari Marathi, Georgia, serif" font-size="22" fill="#5F6757">${esc(t("app"))} · ${esc(t("cert_title"))}</text>
   <text x="400" y="270" text-anchor="middle" font-family="Tiro Devanagari Marathi, Georgia, serif" font-size="46" fill="#283025">${name || "—"}</text>
   <text x="400" y="314" text-anchor="middle" font-family="Mukta, sans-serif" font-size="20" fill="#5F6757">${esc(t("cert_line"))}</text>
   <text x="400" y="360" text-anchor="middle" font-family="Tiro Devanagari Marathi, Georgia, serif" font-size="30" fill="#3A4D35">${esc(t("level",{n}))} · ${esc(lv.name)}</text>
   <text x="400" y="440" text-anchor="middle" font-family="Mukta, sans-serif" font-size="18" fill="#5F6757">${esc(when)}</text></svg>`;
}

/* ---------- wisdom (ज्ञान) ---------- */
const WL = () => WISDOM.lessons;
const wIdx = id => WL().findIndex(x => x.id === id);
const wGet = id => WL()[wIdx(id)];
const SRC_ORDER = ["gita","veda","ramayana","mahabharata","chanakya","yoga","ayurveda"];
const CAT_ORDER = ["jeevan","atma","karma","yoga","arogya","neeti","adhyatma"];
const MED_LINK = { l1:"w-g2", l2:"w-y1", l4:"w-y4", l6:"w-v2", l7:"w-g2", l8:"w-y2", l9:"w-a1", l5:"w-v1" };
function dailyWisdom(){ const n = Math.floor(startOfDay(Date.now()) / DAY); return WL()[((n % WL().length) + WL().length) % WL().length]; }
function wstats(){
  const W = S.wisdom; const read = Object.keys(W.read).filter(id => wGet(id));
  const chalDone = Object.values(W.chal).filter(c => c && c.done).length;
  const best = W.tests.reduce((a, x) => (x.s / x.t > a.r ? { r: x.s / x.t, s: x.s, t: x.t } : a), { r: -1, s: 0, t: 0 });
  const days = new Set();
  Object.values(W.read).forEach(ts => days.add(dayKey(ts)));
  Object.values(W.chal).forEach(c => { if (c && c.done) days.add(dayKey(c.done)); });
  W.tests.forEach(x => days.add(dayKey(x.at)));
  let streak = 0; let d = startOfDay(Date.now()); if (!days.has(dayKey(d))) d -= DAY; while (days.has(dayKey(d))) { streak++; d -= DAY; }
  const srcFull = SRC_ORDER.some(s => WL().filter(x => x.src === s).every(x => W.read[x.id]));
  return { read: read.length, total: WL().length, chalDone, best, streak, srcFull, perfect: W.tests.some(x => x.s === x.t && x.t >= 3) };
}
function srcChip(x){ return `<span class="chip kesar">${esc(WISDOM.srcs[x.src].name)}</span>`; }
function catChip(x){ return `<span class="chip">${esc(WISDOM.cats[x.cat])}</span>`; }
function verseBlock(verse, ref, small){
  const lines = verse.split("\n").map(l => `<span>${esc(l)}</span>`).join("");
  return `<figure class="verse ${small ? "small" : ""}"><blockquote lang="sa">${lines}</blockquote><figcaption>${esc(ref)}</figcaption></figure>`;
}
function wRow(x){
  const read = !!S.wisdom.read[x.id]; const sv = S.saved.includes(x.id);
  return `<div class="li" style="padding-right:0"><button class="li" style="border:0;padding:0" data-act="open-w" data-arg="${x.id}"><span class="ls ${read ? "done" : ""}">${read ? ic("check") : ic("wisdom")}</span><span class="grow"><span class="title">${esc(x.title)}</span><br><span class="row" style="gap:6px;margin-top:4px">${srcChip(x)}${catChip(x)}</span></span></button><button class="bm" data-act="bm" data-arg="${x.id}" aria-pressed="${sv}" aria-label="${esc(sv ? t("saved_item") : t("save_item"))}">${ic("bookmark", sv ? 'fill="currentColor"' : "")}</button></div>`;
}
function dailyCard(compact){
  const x = dailyWisdom(); const c = S.wisdom.chal[x.id] || {};
  const firstLine = (x.verse || "").split("\n").slice(0, 2).join("\n");
  return `<section class="daily" aria-label="${esc(t("w_daily"))}">
    <div class="row between"><p class="eyebrow">${t("w_daily")}</p>${srcChip(x)}</div>
    ${x.verse ? verseBlock(compact ? firstLine : x.verse, x.ref, true) : `<p class="story-lead">${esc(x.title)}</p>`}
    <p class="tr">${esc(x.tr)}</p>
    <div class="chal"><p class="eyebrow">${t("w_challenge_today")} · <span class="tagm">${t("w_tag_practice")}</span></p><p>${esc(x.challenge)}</p>
      <div class="row">${c.done ? `<span class="chip sage">${ic("check", 'style="width:14px;height:14px"')} ${t("w_chal_done")}</span>` : c.acc ? `<button class="btn primary small" data-act="w-chal-done" data-arg="${x.id}">${t("w_mark_chal_done")}</button><span class="chip">${t("w_accepted")}</span>` : `<button class="btn primary small" data-act="w-chal-acc" data-arg="${x.id}">${t("w_accept")}</button>`}
      <button class="btn ghost small" data-act="open-w" data-arg="${x.id}">${t("w_read_full")}</button></div></div>
  </section>`;
}
function vWisdom(){
  const ws = wstats(); const q = (ui.wQ || "").trim().toLowerCase();
  const list = WL().filter(x => (!ui.wCat || x.cat === ui.wCat) && (!ui.wSrc || x.src === ui.wSrc) && (!q || (x.title + " " + x.tr + " " + x.ref + " " + (x.verse || "")).toLowerCase().includes(q)));
  const srcInfo = ui.wSrc ? `<p class="small muted">${esc(WISDOM.srcs[ui.wSrc].about)}</p>` : "";
  return `${topbar(t("w_title"))}<p class="muted">${t("w_sub")}</p>
  <div class="stat-line">${[[ws.read + "/" + ws.total, "p_w_read"], [ws.streak, "p_w_streak"], [ws.chalDone, "p_w_chal"]].map(([v, k]) => `<div class="stat"><span class="v num">${D(v)}</span><span class="k">${t(k)}</span></div>`).join("")}</div>
  ${dailyCard(false)}
  <section class="test-card"><div class="grow"><h3>${t("w_test")}</h3><p class="small muted">${ws.read >= 3 ? t("w_test_sub") + (ws.best.r >= 0 ? " · " + t("w_test_best", { s: ws.best.s, t: ws.best.t }) : "") : t("w_test_need", { n: ws.read })}</p></div><button class="btn ${ws.read >= 3 ? "primary" : ""} small" data-act="w-test" ${ws.read >= 3 ? "" : "disabled"}>${t("w_test_start")}</button></section>
  <section class="section"><p class="eyebrow">${t("w_cats")}</p><div class="segs">${[""].concat(CAT_ORDER).map(c => `<button class="seg" data-act="w-cat" data-arg="${c}" aria-selected="${(ui.wCat || "") === c}">${c ? esc(WISDOM.cats[c]) : t("w_all")}</button>`).join("")}</div>
   <p class="eyebrow">${t("w_srcs")}</p><div class="segs">${[""].concat(SRC_ORDER).map(c => `<button class="seg" data-act="w-src" data-arg="${c}" aria-selected="${(ui.wSrc || "") === c}">${c ? esc(WISDOM.srcs[c].name) : t("w_all")}</button>`).join("")}</div>${srcInfo}
   <label class="sr" for="w-q">${t("w_search")}</label><input type="search" id="w-q" placeholder="${esc(t("w_search"))}" value="${esc(ui.wQ || "")}">
   <p class="xs muted">${t("w_count", { n: list.length })}</p>
   ${list.length ? `<div class="list">${list.map(wRow).join("")}</div>` : `<p class="muted">${t("w_empty")}</p>`}</section>
  <details class="panel about"><summary><b>${t("w_about")}</b></summary><div class="stack" style="margin-top:12px">${SRC_ORDER.map(s => `<div><b>${esc(WISDOM.srcs[s].name)}</b><p class="small muted">${esc(WISDOM.srcs[s].about)}</p></div>`).join("")}<p class="xs muted">${t("w_about_note")}</p><p class="xs muted">${t("w_note")}</p></div></details>`;
}
function vWLesson(){
  const x = wGet(ui.wl); if (!x) { ui.view = "wisdom"; return vWisdom(); }
  const read = !!S.wisdom.read[x.id]; const c = S.wisdom.chal[x.id] || {}; const sv = S.saved.includes(x.id);
  const pk = ui.wPick; const answered = pk != null; const right = answered && pk === x.quiz.a;
  const nx = WL()[(wIdx(x.id) + 1) % WL().length];
  const tag = k => `<span class="tagm ${k === "w_tag_source" || k === "w_tag_tr" ? "src" : ""}">${t(k)}</span>`;
  return `<div class="row between"><button class="btn ghost small" data-act="nav" data-arg="wisdom">${ic("chevL")}${t("w_back")}</button><button class="bm" data-act="bm" data-arg="${x.id}" aria-pressed="${sv}" aria-label="${esc(t("save_item"))}">${ic("bookmark", sv ? 'fill="currentColor"' : "")}</button></div>
  <header class="stack-s"><div class="row" style="gap:6px">${srcChip(x)}${catChip(x)}${read ? `<span class="chip sage">${t("w_read_done")}</span>` : ""}</div><h1>${esc(x.title)}</h1></header>
  <article class="wbody">
   ${x.verse ? `<section class="wsec"><h2>${t("w_sec_verse")} ${tag("w_tag_source")}</h2>${verseBlock(x.verse, x.ref)}</section>` : `<section class="wsec"><h2>${t("w_sec_story")} ${tag("w_tag_source")}</h2><p class="xs muted">${esc(x.ref)}</p><p class="xs muted">${esc(x.storyNote || "")}</p></section>`}
   <section class="wsec"><h2>${x.verse ? t("w_sec_tr") : t("w_sec_story")} ${tag("w_tag_tr")}</h2><p class="tr big">${esc(x.tr)}</p></section>
   ${x.related ? `<section class="wsec"><h2>${t("w_sec_related")} ${tag("w_tag_source")}</h2>${verseBlock(x.related.verse, x.related.ref, true)}<p class="tr">${esc(x.related.tr)}</p></section>` : ""}
   <section class="wsec"><h2>${t("w_sec_explain")}</h2><p>${esc(x.explain)}</p></section>
   <section class="wsec modern"><h2>${t("w_sec_modern")} ${tag("w_tag_modern")}</h2><p>${esc(x.modern)}</p></section>
   <section class="wsec"><h2>${t("w_sec_steps")} ${tag("w_tag_practice")}</h2><ol class="steps-list">${x.steps.map(s => `<li><span>${esc(s)}</span></li>`).join("")}</ol></section>
   <section class="wsec"><h2>${t("w_sec_example")} ${tag("w_tag_modern")}</h2><div class="example"><b>${esc(x.example.title)}</b><p>${esc(x.example.text)}</p></div></section>
   <section class="wsec"><h2>${t("w_sec_benefits")}</h2><ul class="benefits">${x.benefits.map(b => `<li>${esc(b)}</li>`).join("")}</ul></section>
   ${x.med ? `<section class="wsec"><h2>${t("w_sec_med")}</h2><div><button class="btn" data-act="guided" data-script="${x.med.script}" data-min="${x.med.min}">${ic("play")}${t("w_listen_med", { n: x.med.min })}</button></div></section>` : ""}
   <section class="wsec chal"><h2>${t("w_challenge_today")} ${tag("w_tag_practice")}</h2><p>${esc(x.challenge)}</p><div class="row">${c.done ? `<span class="chip sage">${t("w_chal_done")}</span>` : c.acc ? `<button class="btn primary small" data-act="w-chal-done" data-arg="${x.id}">${t("w_mark_chal_done")}</button>` : `<button class="btn small" data-act="w-chal-acc" data-arg="${x.id}">${t("w_accept")}</button>`}</div></section>
   <section class="wsec"><h2>${t("w_sec_quiz")}</h2><p class="lead">${esc(x.quiz.q)}</p><div class="quiz-opts">${x.quiz.opts.map((o, k) => `<button class="qopt ${answered && k === pk ? (right ? "right" : "wrong") : ""} ${!answered && S.wisdom.quiz[x.id] && k === x.quiz.a ? "right" : ""}" data-act="w-quiz" data-arg="${k}">${esc(o)}</button>`).join("")}</div>${answered ? `<div class="feedback" role="status"><b>${right ? t("quiz_correct") : t("quiz_wrong")}</b>${right ? " " + esc(x.quiz.why) : ""}</div>` : ""}</section>
   <p class="xs muted note">${t("w_note")}</p>
  </article>
  <div class="lesson-nav">${read ? `<span class="chip sage">${ic("check", 'style="width:14px;height:14px"')} ${t("w_read_done")}</span>` : `<button class="btn primary" data-act="w-read" data-arg="${x.id}">${ic("check")}${t("w_mark_read")}</button>`}<button class="btn" data-act="open-w" data-arg="${nx.id}">${t("w_next")}${ic("chevR")}</button></div>`;
}
function startTest(){
  const pool = WL().filter(x => S.wisdom.read[x.id]).map(x => x.id);
  for (let i = pool.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [pool[i], pool[j]] = [pool[j], pool[i]]; }
  ui.wt = { qs: pool.slice(0, Math.min(5, pool.length)), i: 0, picks: [], done: false };
  ui.view = "wtest"; render(); window.scrollTo(0, 0);
}
function vWTest(){
  const T2 = ui.wt; if (!T2) { ui.view = "wisdom"; return vWisdom(); }
  const n = T2.qs.length;
  if (T2.done) {
    const s = T2.picks.filter((p, i) => p === wGet(T2.qs[i]).quiz.a).length;
    return `<div class="row between"><button class="btn ghost small" data-act="nav" data-arg="wisdom">${ic("chevL")}${t("w_back")}</button></div><h1>${t("w_test")}</h1>
     <div class="daily" style="align-items:flex-start"><p class="score num">${D(s)} / ${D(n)}</p><p>${t("w_test_score", { s, t: n })}</p><div class="row"><button class="btn primary" data-act="w-test">${t("w_test_again")}</button></div></div>
     <section class="section"><h3>${t("w_test_review")}</h3><div class="list">${T2.qs.map((id, i) => { const x = wGet(id); const ok = T2.picks[i] === x.quiz.a; return `<button class="li" data-act="open-w" data-arg="${id}"><span class="ls ${ok ? "done" : ""}">${ok ? ic("check") : ic("x")}</span><span class="grow"><span class="title">${esc(x.quiz.q)}</span><br><span class="small muted">${esc(x.quiz.opts[x.quiz.a])}</span><br><span class="xs muted">${t("w_test_from", { r: x.title })}</span></span></button>`; }).join("")}</div></section>`;
  }
  const x = wGet(T2.qs[T2.i]); const pk = T2.picks[T2.i]; const answered = pk != null; const right = answered && pk === x.quiz.a;
  return `<div class="row between"><button class="btn ghost small" data-act="nav" data-arg="wisdom">${ic("x")}${t("w_test_exit")}</button><span class="small muted num">${t("w_test_q", { a: T2.i + 1, b: n })}</span></div>
   <div class="dots">${T2.qs.map((_, i) => `<button tabindex="-1" class="${i === T2.i ? "cur" : i < T2.i ? "done" : ""}" aria-hidden="true"></button>`).join("")}</div>
   <h1 class="qhead">${esc(x.quiz.q)}</h1><p class="xs muted">${srcChip(x)}</p>
   <div class="quiz-opts">${x.quiz.opts.map((o, k) => `<button class="qopt ${answered && k === pk ? (right ? "right" : "wrong") : answered && k === x.quiz.a ? "right" : ""}" data-act="wt-pick" data-arg="${k}" ${answered ? "disabled" : ""}>${esc(o)}</button>`).join("")}</div>
   ${answered ? `<div class="feedback" role="status"><b>${right ? t("quiz_correct") : ""}</b> ${esc(x.quiz.why)}</div><div class="lesson-nav"><span></span><button class="btn primary" data-act="wt-next">${T2.i < n - 1 ? t("w_test_next") : t("w_test_finish")}${ic("chevR")}</button></div>` : ""}`;
}
function wActivity(){ checkBadges(); save(); render(); }

function vProgressWisdom(){
  const ws = wstats(); const W = S.wisdom;
  const bar = (label, ids) => { const d = ids.filter(id=>W.read[id]).length; return `<div class="pbar"><div class="row between small"><span>${esc(label)}</span><span class="muted num">${D(d)}/${D(ids.length)}</span></div><div class="meter"><i style="width:${ids.length?d/ids.length*100:0}%"></i></div></div>`; };
  return `<section class="section"><h3>${t("p_wisdom")}</h3>
   <div class="stat-line">${[[ws.read+"/"+ws.total,"p_w_read"],[ws.streak,"p_w_streak"],[ws.chalDone,"p_w_chal"],[ws.best.r>=0?ws.best.s+"/"+ws.best.t:"—","p_w_best"]].map(([v,k])=>`<div class="stat"><span class="v num">${D(v)}</span><span class="k">${t(k)}</span></div>`).join("")}</div>
   <div class="split"><div class="stack"><p class="eyebrow">${t("p_w_cats")}</p>${CAT_ORDER.map(c=>bar(WISDOM.cats[c], WL().filter(x=>x.cat===c).map(x=>x.id))).join("")}</div>
   <div class="stack"><p class="eyebrow">${t("p_w_srcs")}</p>${SRC_ORDER.map(c=>bar(WISDOM.srcs[c].name, WL().filter(x=>x.src===c).map(x=>x.id))).join("")}</div></div></section>`;
}

/* ---------- settings ---------- */
function vSettings(){
  const p = S.profile;
  return `${topbar(t("settings_title"))}
  <section class="section"><h3>${t("s_lang")} · ${L()==="en"?"भाषा":"Language"}</h3>${LANG_PICK()}<p class="xs muted">${t("s_lang_note")}</p></section>
  <section class="section"><h3>${t("ac_title")}</h3>${accountPanel(false)}</section>
  <section class="section"><h3>${t("s_voice")}</h3><p class="small muted">${t("s_voice_sub")}</p><div class="pick">${["female","male"].map(v=>`<button class="opt" data-act="set-voice" data-arg="${v}" aria-pressed="${(S.voiceName||"female")===v}">${t("v_"+v)}</button>`).join("")}</div></section>
  <section class="section"><h3>${t("snd_title")}</h3>${soundPicker("st")}</section>
  <section class="section"><h3>${t("s_theme")}</h3><div class="pick">${["system","light","dark"].map(x=>`<button class="opt" data-act="set-theme" data-arg="${x}" aria-pressed="${S.theme===x}">${t("th_"+x)}</button>`).join("")}</div></section>
  <section class="section"><h3>${t("s_reminder")}</h3><label class="switch"><span>${t("s_reminder_on")}</span><input type="checkbox" class="toggle" id="rem-on" ${S.reminder.on?"checked":""}></label><label class="field">${t("s_reminder_time")}<input type="time" id="rem-time" value="${S.reminder.time}"></label><p class="xs muted">${t("s_reminder_note")}</p></section>
  <section class="section"><h3>${t("s_weekly")}</h3><div class="pick">${[3,4,5,6,7].map(n=>`<button class="opt" data-act="set-weekly" data-arg="${n}" aria-pressed="${S.weekly===n}">${t("s_weekly_v",{n})}</button>`).join("")}</div></section>
  <section class="section"><h3>${t("s_daily")}</h3><div class="pick">${DUR.map(n=>`<button class="opt num" data-act="set-avail" data-arg="${n}" aria-pressed="${p.avail===n}">${t("min_short",{n})}</button>`).join("")}</div>
   <h3>${t("s_plan")}</h3><div class="pick">${DUR.map(n=>`<button class="opt num" data-act="set-plan" data-arg="${n}" aria-pressed="${S.plan.min===n}">${t("min_short",{n})}</button>`).join("")}</div></section>
  <section class="section"><h3>${t("s_goals")}</h3><div class="pick">${["relax","focus","emotion","aware","sleep","spirit","wisdom"].map(g=>`<button class="opt" data-act="set-goal" data-arg="${g}" aria-pressed="${p.goals.includes(g)}">${t("goal_"+g)}</button>`).join("")}</div>
   <label class="field">${t("ob_name")}<input type="text" id="set-name" value="${esc(p.name)}" placeholder="${esc(t("ob_name_ph"))}"></label></section>
  <section class="panel stack"><h3>${t("s_safety")}</h3><ul style="margin:0;padding-left:1.2em" class="stack small">${t("safety_full").map(x=>`<li>${esc(x)}</li>`).join("")}</ul></section>
  <section class="section"><h3>${t("s_account")}</h3><p class="small muted">${Cloud.on?esc(t("ac_device_cloud")):Store.mode==="cloud"?esc(t("s_cloud",{name:Store.name?" · "+Store.name:""})):esc(t("s_local"))}</p>
   ${ui.confirm==="reset"?`<div class="suggest"><p class="small">${t("s_reset_q")}</p><div class="row"><button class="btn small" data-act="reset-yes">${t("s_reset_yes")}</button><button class="btn ghost small" data-act="reset-no">${t("cancel")}</button></div></div>`:`<div><button class="btn ghost" data-act="reset">${t("s_reset")}</button></div>`}</section>`;
}

/* ---------- after render bindings (inputs) ---------- */
function afterRender(){
  bindAccount();
  bindMixers(document.getElementById("app"));
  const wq = $("#w-q"); if (wq) wq.addEventListener("input", e=>{ ui.wQ = e.target.value; const pos = e.target.selectionStart; render(); const n=$("#w-q"); if(n){ n.focus(); try{n.setSelectionRange(pos,pos);}catch(_){} } });
  const q = $("#tech-q"); if (q) q.addEventListener("input", e=>{ ui.techQ = e.target.value; const pos = e.target.selectionStart; render(); const n=$("#tech-q"); if(n){ n.focus(); try{n.setSelectionRange(pos,pos);}catch(_){} } });
  const ex = $("#ex-did"); if (ex) ex.addEventListener("change", e=>{ const r = S.lessons[ui.lesson] = S.lessons[ui.lesson]||{}; r.ex = e.target.checked; save(); });
  const ts = $("#t-silent"); if (ts) ts.addEventListener("change", e=>{ ui.timer.silent = e.target.checked; render(); });
  const tc = $("#t-custom"); if (tc) tc.addEventListener("change", e=>{ const v = Math.round(+e.target.value); if (v>=1 && v<=120) ui.timer.min = v; render(); });
  const jt = $("#j-text"); if (jt) jt.addEventListener("input", e=>{ ui.jDraft = Object.assign(ui.jDraft||{mood:0}, { text:e.target.value }); });
  const ro = $("#rem-on"); if (ro) ro.addEventListener("change", e=>{ S.reminder.on = e.target.checked; save(); });
  const rt = $("#rem-time"); if (rt) rt.addEventListener("change", e=>{ if (e.target.value) { S.reminder.time = e.target.value; save(); toast(t("saved_toast")); } });
  const sn = $("#set-name"); if (sn) sn.addEventListener("change", e=>{ S.profile.name = e.target.value.slice(0,40); save(); toast(t("saved_toast")); });
}

/* ---------- soundscapes, rewards, mixer ---------- */
const MUSIC = ["none","tanpura","bansuri","nad"];
const NATURE = ["none","rain","river","waterfall","ocean","birds","forest"];
const REWARDS = { bansuri: { lvl: 1 }, waterfall: { streak: 3 }, ocean: { lvl: 2 }, nad: { streak: 7 } };
function levelDone(n){ return COURSE.lessons.filter(l=>l.lvl===n).every(l=>S.lessons[l.id]&&S.lessons[l.id].done); }
function unlocked(k){ const r = REWARDS[k]; if (!r) return true; if (r.lvl) return levelDone(r.lvl); if (r.streak) return stats().bestStreak >= r.streak; return true; }
function rewardHint(k){ const r = REWARDS[k]; return r.lvl ? t("rw_lvl",{n:r.lvl}) : t("rw_streak",{n:r.streak}); }
function soundPicker(prefix){
  const s = S.sound; const chip = (grp, k) => { const ok = unlocked(k); return `<button class="opt ${ok?"":"lockd"}" data-act="snd" data-grp="${grp}" data-arg="${k}" aria-pressed="${s[grp]===k}" ${ok?"":`disabled title="${esc(rewardHint(k))}"`}>${ok?"":ic("lock",'style="width:14px;height:14px;vertical-align:-2px"')+" "}${t((grp==="music"?"mu_":"na_")+k)}</button>`; };
  const sl = (k) => `<label class="slider"><span>${t("mix_"+k)}</span><input type="range" min="0" max="100" step="5" value="${(S.mix||{})[k] ?? 60}" data-mix="${k}" id="${prefix}-mix-${k}"></label>`;
  return `<div class="stack"><p class="eyebrow">${t("snd_music")}</p><div class="pick">${MUSIC.map(k=>chip("music",k)).join("")}</div>
   <p class="eyebrow">${t("snd_nature")}</p><div class="pick">${NATURE.map(k=>chip("nature",k)).join("")}</div>
   <div class="sliders">${["voice","music","nature","bell"].map(sl).join("")}</div>
   <p class="xs muted">${t("snd_note")}</p></div>`;
}
function bindMixers(root){ (root||document).querySelectorAll("[data-mix]").forEach(r => r.addEventListener("input", e => { S.mix = Object.assign({}, S.mix, { [e.target.dataset.mix]: +e.target.value }); Audio.applyMix(); clearTimeout(bindMixers._t); bindMixers._t = setTimeout(save, 600); })); }
function applySound(){ if (P.on || T.on) { Audio.startMusic(S.sound.music); Audio.startNature(S.sound.nature); } }

/* ---------- player (guided) ---------- */
const P = { on:false };
const PHASE_TXT = { in:"ph_in", out:"ph_out", hum:"ph_hum", rest:"ph_rest" };
function openGuided(script, min, lessonId){
  Audio.ensure(); closeOverlay();
  const tl = buildTimeline(script, min); const key = script+"-"+min;
  Object.assign(P, { on:true, script, min, lessonId, ev: tl.events, total: tl.total, key, el:0, playing:false, speed:1, captions:true, voice:true, lastIdx:-1, lastTick:0, raf:null, wake:null, paced: tl.events.some(e=>e.kind==="phase") });
  const resumeAt = S.guidedPos[key]; const sc = SCRIPTS[script];
  const ov = document.createElement("div"); ov.className = "overlay player-ov"; ov.id = "ov"; ov.setAttribute("role","dialog"); ov.setAttribute("aria-label", sc.name);
  ov.innerHTML = `<div class="player"><div class="player-top"><span class="eyebrow">${esc(sc.name)} · <span class="num">${t("min_short",{n:Math.round(tl.total/60)})}</span></span><button class="iconbtn" data-act="pl-end" aria-label="${esc(t("pl_end"))}">${ic("x")}</button></div>
   <div class="player-orb">${orb(P.paced ? "paced" : "breathe still")}<span class="time num" id="pl-time">${fmtClock(tl.total)}</span></div>
   <p class="phase" id="pl-phase" aria-live="polite"></p>
   <p class="caption" id="pl-cap" aria-live="polite">${resumeAt?esc(t("pl_resume_q",{t:fmtClock(resumeAt)})):esc(t("pl_loading"))}</p>
   <div class="stack" style="width:100%;align-items:center;gap:16px"><div class="progressbar"><i id="pl-bar"></i></div>
   ${resumeAt?`<div class="row" id="pl-resume"><button class="btn primary" data-act="pl-resume">${t("pl_resume")}</button><button class="btn" data-act="pl-restart">${t("pl_restart")}</button></div>`:""}
   <div class="ctrl" id="pl-ctrl" ${resumeAt?"hidden":""}><button class="iconbtn" data-act="pl-back" aria-label="${esc(t("pl_back15"))}">${ic("back15")}</button><button class="bigplay" data-act="pl-toggle" id="pl-btn" aria-label="${esc(t("pl_play"))}">${ic("play")}</button><button class="opt num" data-act="pl-speed" id="pl-speed" aria-label="${esc(t("pl_speed"))}">${D(1)}×</button></div>
   <div class="row" style="justify-content:center"><button class="opt" data-act="pl-cc" aria-pressed="true">${ic("cc",'style="width:18px;height:18px;vertical-align:-4px"')} ${t("pl_captions")}</button><button class="opt" data-act="pl-voice" aria-pressed="true">${ic("vol",'style="width:18px;height:18px;vertical-align:-4px"')} ${t("pl_voice")}</button><button class="opt" data-act="pl-sound" aria-expanded="false">${ic("music",'style="width:18px;height:18px;vertical-align:-4px"')} ${t("pl_sound")}</button></div>
   <div class="sound-panel" id="pl-sound" hidden>${soundPicker("pl")}</div>
   <p class="notice">${t("pl_stop_any")}</p></div></div>`;
  document.body.appendChild(ov); bindMixers(ov);
  Audio.startMusic(S.sound.music); Audio.startNature(S.sound.nature);
  Audio.preload(tl.events.filter(e=>e.kind==="voice").map(e=>e.text)).then(() => { if (!P.on) return; const cap = $("#pl-cap"); if (cap && !resumeAt && !P.playing) cap.textContent = t("pl_stop_any"); if (!resumeAt && !P.playing) plPlay(); });
}
function plUI(){ const rem = P.total - P.el; const tm = $("#pl-time"); if (tm) tm.textContent = fmtClock(rem); const bar = $("#pl-bar"); if (bar) bar.style.width = (P.el/P.total*100)+"%"; const b = $("#pl-btn"); if (b) { b.innerHTML = ic(P.playing?"pause":"play"); b.setAttribute("aria-label", P.playing?t("pl_pause"):t("pl_play")); } const o = $("#ov .orb"); if (o && !P.paced) o.classList.toggle("still", !P.playing); }
function plPhase(e){ const o = $("#ov .orb"); const ph = $("#pl-phase"); if (ph) ph.textContent = e.phase==="rest" ? "" : t(PHASE_TXT[e.phase]);
  if (o) { o.style.transition = `transform ${e.dur/P.speed}s ease-in-out`; o.style.transform = e.phase==="in" ? "scale(1)" : e.phase==="rest" ? o.style.transform : "scale(.62)"; }
  if (!e.voiced && (e.phase==="in" || e.phase==="out")) Audio.tone(e.phase); }
function plCue(silent){ let idx = -1; for (let i=0;i<P.ev.length;i++) if (P.ev[i].t <= P.el) idx = i; else break;
  if (idx === P.lastIdx) return; const from = P.lastIdx; P.lastIdx = idx;
  for (let i = Math.max(0, from + 1); i <= idx; i++) { const e = P.ev[i]; if (i < idx && e.kind === "voice" && idx - from > 2) continue;
    if (e.kind === "phase") { if (!silent) plPhase(e); continue; }
    const cap = $("#pl-cap"); if (cap) { cap.textContent = e.text; cap.classList.toggle("hide", !P.captions); }
    if (P.voice && P.playing && !silent) Audio.say(e.text); } }
function plTick(now){ if (!P.on || !P.playing) return; const dt = (now - P.lastTick)/1000; P.lastTick = now; P.el = Math.min(P.total, P.el + dt*P.speed); plCue(); plUI(); if (P.el >= P.total) { plFinish(); return; } P.raf = requestAnimationFrame(plTick); }
async function plPlay(){ Audio.ensure(); if (P.el < .5) Audio.bell(.3); P.playing = true; P.lastTick = performance.now(); plUI(); P.raf = requestAnimationFrame(plTick); try { if (navigator.wakeLock && !P.wake) P.wake = await navigator.wakeLock.request("screen"); } catch(e){} }
function plPause(){ P.playing = false; cancelAnimationFrame(P.raf); Audio.stopVoice(); plUI(); }
function releaseWake(){ try { if (P.wake) P.wake.release(); } catch(e){} P.wake = null; }
function plFinish(){ P.playing = false; cancelAnimationFrame(P.raf); Audio.bell(.35); delete S.guidedPos[P.key]; save(); const min = Math.round(P.total/60), lessonId = P.lessonId, script = P.script; releaseWake(); P.on=false; setTimeout(()=>{ Audio.stopMusic(); Audio.stopNature(); }, 5000); setTimeout(()=>openFeel(min, "guided", script, lessonId), 1200); }
function plEnd(){ const el = P.el, key = P.key; plPause(); releaseWake(); P.on = false; Audio.stopAll(); closeOverlay();
  if (el > 20 && el < P.total - 5) { S.guidedPos[key] = Math.floor(el); save(); }
  if (el >= 60) openFeel(Math.round(el/60), "guided", P.script, P.lessonId); }
function plSeek(to){ P.el = Math.max(0, to); Audio.stopVoice(); let idx = -1; for (let i=0;i<P.ev.length;i++) if (P.ev[i].t <= P.el) idx = i; else break;
  let v = idx; while (v >= 0 && P.ev[v].kind !== "voice") v--; P.lastIdx = v - 1; plCue(); plUI(); }

/* ---------- timer run ---------- */
const T = { on:false };
function openTimer(){
  Audio.ensure(); closeOverlay(); const tm = ui.timer; const total = tm.min*60;
  Object.assign(T, { on:true, total, el:0, playing:true, last:performance.now(), nextBell: tm.interval? tm.interval*60 : Infinity, raf:null });
  const ov = document.createElement("div"); ov.className = "overlay player-ov"; ov.id = "ov"; ov.setAttribute("role","dialog"); ov.setAttribute("aria-label", t("timer_title"));
  const R = 140, CIRC = 2*Math.PI*R;
  ov.innerHTML = `<div class="player"><div class="player-top"><span class="eyebrow">${t("timer_title")} · <span class="num">${t("min_short",{n:tm.min})}</span></span><button class="iconbtn" data-act="tm-end" aria-label="${esc(t("pl_end"))}">${ic("x")}</button></div>
   <div class="player-orb"><svg viewBox="0 0 320 320" style="position:absolute;inset:0;width:100%;height:100%;transform:rotate(-90deg)"><circle cx="160" cy="160" r="${R}" fill="none" stroke="var(--line)" stroke-width="3"/><circle id="tm-ring" cx="160" cy="160" r="${R}" fill="none" stroke="var(--sage)" stroke-width="3" stroke-linecap="round" stroke-dasharray="${CIRC}" stroke-dashoffset="0"/></svg><div style="position:absolute;inset:16%">${orb()}</div><span class="time num" id="tm-time">${fmtClock(total)}</span></div>
   <p class="caption small" id="tm-state" style="font-size:var(--t-m)">${t("remaining")}</p>
   <div class="ctrl"><button class="bigplay" data-act="tm-toggle" id="tm-btn" aria-label="${esc(t("pl_pause"))}">${ic("pause")}</button></div>
   ${tm.silent?"":`<div class="row" style="justify-content:center"><button class="opt" data-act="pl-sound" aria-expanded="false">${ic("music",'style="width:18px;height:18px;vertical-align:-4px"')} ${t("pl_sound")}</button></div><div class="sound-panel" id="pl-sound" hidden>${soundPicker("tm")}</div>`}
   <p class="notice">${t("pl_stop_any")}</p></div>`;
  document.body.appendChild(ov); T.circ = CIRC; bindMixers(ov);
  if (!tm.silent) { Audio.bell(.35); Audio.startMusic(S.sound.music); Audio.startNature(S.sound.nature); }
  navigator.wakeLock && navigator.wakeLock.request("screen").then(w=>T.wake=w).catch(()=>{});
  T.raf = requestAnimationFrame(tmTick);
}
function tmTick(now){ if (!T.on) return; if (T.playing) { T.el = Math.min(T.total, T.el + (now - T.last)/1000); if (T.el >= T.nextBell && T.el < T.total - 2) { if (!ui.timer.silent) Audio.bell(.22); T.nextBell += ui.timer.interval*60; } } T.last = now;
  const tEl = $("#tm-time"); if (tEl) tEl.textContent = fmtClock(T.total - T.el); const ring = $("#tm-ring"); if (ring) ring.setAttribute("stroke-dashoffset", String(T.circ * (T.el/T.total)));
  if (T.el >= T.total) { tmFinish(); return; } T.raf = requestAnimationFrame(tmTick); }
function tmToggle(){ T.playing = !T.playing; T.last = performance.now(); const b = $("#tm-btn"); if (b) { b.innerHTML = ic(T.playing?"pause":"play"); b.setAttribute("aria-label", T.playing?t("pl_pause"):t("pl_play")); } const s = $("#tm-state"); if (s) s.textContent = T.playing?t("remaining"):t("paused"); const o = $("#ov .orb"); if (o) o.classList.toggle("still", !T.playing); }
function tmFinish(){ T.on = false; cancelAnimationFrame(T.raf); if (!ui.timer.silent) Audio.bell(.35); try{ T.wake && T.wake.release(); }catch(e){} setTimeout(()=>{ Audio.stopMusic(); Audio.stopNature(); }, 4000); setTimeout(()=>openFeel(Math.round(T.total/60), "timer"), 900); }
function tmEnd(){ const el = T.el; T.on = false; cancelAnimationFrame(T.raf); Audio.stopAll(); try{ T.wake && T.wake.release(); }catch(e){} closeOverlay(); if (el >= 60) openFeel(Math.round(el/60), "timer"); }

/* ---------- lesson narration ---------- */
const N = { playing:null };
function narrate(id){ const l = lessonGet(id); if (!l) return; if (N.playing === id) { Audio.stopVoice(); N.playing = null; updNarr(); return; }
  Audio.stopVoice(); N.playing = id; updNarr(); Audio.say(l.intro, () => { N.playing = null; updNarr(); }); }
function updNarr(){ document.querySelectorAll("[data-act=narrate]").forEach(b => { const on = N.playing === b.dataset.arg; b.innerHTML = ic(on?"pause":"play") + " " + (on ? t("narr_stop") : t("narr_play")); b.setAttribute("aria-pressed", on); }); }

/* ---------- feel / log session ---------- */
const F = {};
function openFeel(min, kind, ref, lessonId){
  closeOverlay(); Object.assign(F, { min, kind, ref, lessonId, feel:"right", mood:0, note:"" });
  const ov = document.createElement("div"); ov.className = "overlay dim"; ov.id = "ov"; ov.setAttribute("role","dialog"); ov.setAttribute("aria-label", t("feel_title"));
  ov.innerHTML = `<div class="sheet"><h2>${t("feel_title")}</h2><p class="muted">${t("feel_sub",{n:min})}</p>
   <div class="pick" id="f-feel">${["long","right","more"].map(f=>`<button class="opt" data-act="f-feel" data-arg="${f}" aria-pressed="${f==="right"}">${t("feel_"+f)}</button>`).join("")}</div>
   <p class="small muted">${t("mood_q")}</p><div class="pick" id="f-mood">${[1,2,3,4,5].map(m=>`<button class="opt" data-act="f-mood" data-arg="${m}" aria-pressed="false">${t("mood_"+m)}</button>`).join("")}</div>
   <label class="sr" for="f-note">${t("note_ph")}</label><textarea id="f-note" placeholder="${esc(t("note_ph"))}" style="min-height:80px"></textarea>
   <button class="btn primary block" data-act="f-save">${t("feel_save")}</button></div>`;
  document.body.appendChild(ov);
}
function saveFeel(){
  const note = ($("#f-note")||{}).value || "";
  const at = Date.now();
  S.sessions.push({ at, min:F.min, kind:F.kind, ref:F.ref||null, feel:F.feel, mood:F.mood||null });
  if (S.sessions.length > 1500) S.sessions = S.sessions.slice(-1500);
  applyFeel(F.feel);
  if (F.mood || note.trim()) { J.entries.push({ id:uid(), at, mood:F.mood||null, text:note.trim().slice(0,4000), min:F.min }); saveJ(); }
  save(); closeOverlay(); checkBadges(); render();
}
function closeOverlay(){ const o = $("#ov"); if (o) o.remove(); }

/* ---------- download ---------- */
async function download(filename, data){
  try { const d = Store.dl; if (!d) return; await d.save({ filename, data }); toast(t("downloaded")); }
  catch(e){ if (e && e.code==="declined") toast(t("dl_declined")); }
}
/* ---------- actions ---------- */
document.addEventListener("click", e => {
  const b = e.target.closest("[data-act]"); if (!b || b.disabled || b.getAttribute("aria-disabled")==="true") return;
  const a = b.dataset.act, arg = b.dataset.arg;
  switch(a){
    case "ob-lang": ui.obLang = arg; S.profile.lang = arg; render(); break;
    case "ob-set": S.profile[b.dataset.k] = b.dataset.k==="avail" ? +arg : arg; render(); break;
    case "ob-goal": { const g = S.profile.goals; const i = g.indexOf(arg); i>=0 ? g.splice(i,1) : g.push(arg); render(); break; }
    case "ob-tod": S.profile.tod = arg; S.reminder.time = { morning:"07:00", afternoon:"13:30", evening:"19:00" }[arg]; render(); break;
    case "ob-back": ui.ob = Math.max(0, ui.ob-1); render(); break;
    case "ob-next": if (ui.ob < OB_STEPS.length-1) { if (!S.profile.lang) S.profile.lang = L(); ui.ob++; render(); } else { S.profile.onboarded = true; S.profile.createdAt = Date.now(); save(); ui.view = "today"; render(); window.scrollTo(0,0); } break;
    case "open-w": ui.wl = arg; ui.wPick = null; ui.view = "wlesson"; render(); window.scrollTo(0,0); break;
    case "w-cat": ui.wCat = arg; render(); break;
    case "w-src": ui.wSrc = arg; render(); break;
    case "w-read": S.wisdom.read[arg] = Date.now(); wActivity(); break;
    case "w-quiz": { ui.wPick = +arg; const x = wGet(ui.wl); if (+arg === x.quiz.a) { S.wisdom.quiz[x.id] = true; if (!S.wisdom.read[x.id]) S.wisdom.read[x.id] = Date.now(); save(); checkBadges(); } render(); break; }
    case "w-chal-acc": S.wisdom.chal[arg] = Object.assign({}, S.wisdom.chal[arg], { acc: Date.now() }); save(); render(); break;
    case "w-chal-done": S.wisdom.chal[arg] = Object.assign({ acc: Date.now() }, S.wisdom.chal[arg], { done: Date.now() }); wActivity(); break;
    case "w-test": startTest(); break;
    case "wt-pick": ui.wt.picks[ui.wt.i] = +arg; render(); break;
    case "wt-next": if (ui.wt.i < ui.wt.qs.length - 1) { ui.wt.i++; render(); } else { ui.wt.done = true; const sc = ui.wt.picks.filter((p,i)=>p===wGet(ui.wt.qs[i]).quiz.a).length; S.wisdom.tests.push({ at: Date.now(), s: sc, t: ui.wt.qs.length }); if (S.wisdom.tests.length > 200) S.wisdom.tests = S.wisdom.tests.slice(-200); wActivity(); } window.scrollTo(0,0); break;
    case "nav": if (N.playing) { Audio.stopVoice(); N.playing = null; } if (ui.preview) { ui.preview = false; Audio.stopAll(); } ui.view = arg; ui.confirm = null; render(); window.scrollTo(0,0); break;
    case "ltab": ui.learnTab = arg; render(); break;
    case "ttag": ui.techTag = arg; render(); break;
    case "bm": { const i = S.saved.indexOf(arg); i>=0 ? S.saved.splice(i,1) : S.saved.push(arg); save(); render(); break; }
    case "open-lesson": { if (N.playing) { Audio.stopVoice(); N.playing = null; } const l = lessonsArr()[lessonIdx(arg)]; if (!l || lessonState(l)==="locked") { toast(t("locked")); break; } ui.lesson = arg; ui.quizPick = null; ui.step = (S.lastPos && S.lastPos.lesson===arg && !(S.lessons[arg]&&S.lessons[arg].done)) ? S.lastPos.step : 0; ui.view = "lesson"; render(); window.scrollTo(0,0); break; }
    case "lstep": { if (N.playing) { Audio.stopVoice(); N.playing = null; } const n = Math.max(0, Math.min(SECS.length-1, +arg)); ui.step = n; if (SECS[n]!=="quiz") ui.quizPick = null; S.lastPos = { lesson: ui.lesson, step: n }; save(); render(); const top = $(".lesson-top"); if (top) top.scrollIntoView({block:"start"}); break; }
    case "quiz": { ui.quizPick = +arg; const l = lessonsArr()[lessonIdx(ui.lesson)]; if (+arg === l.quiz.a) { const r = S.lessons[ui.lesson] = S.lessons[ui.lesson]||{}; r.quiz = true; save(); } render(); break; }
    case "complete": { const r = S.lessons[arg] = S.lessons[arg]||{}; r.done = true; r.at = Date.now(); S.lastPos = null; save(); checkBadges(); render(); break; }
    case "reflect": { const l = lessonsArr()[lessonIdx(arg)]; ui.jDraft = { mood:0, text: l.reflect+"\n" }; ui.view = "journal"; render(); window.scrollTo(0,0); const ta = $("#j-text"); if (ta) { ta.focus(); ta.setSelectionRange(ta.value.length, ta.value.length); } break; }
    case "guide-dl": { const l = lessonsArr()[lessonIdx(arg)]; download("sthira-"+arg+"-"+L()+".txt", guideText(arg)); break; }
    case "cert-dl": download("sthira-level"+(arg||1)+"-certificate.svg", certSVG(+arg||1)); break;
    case "guided": openGuided(b.dataset.script, +b.dataset.min, b.dataset.lesson||null); break;
    case "pl-toggle": P.playing ? plPause() : plPlay(); break;
    case "pl-back": plSeek(P.el-15); break;
    case "pl-sound": { const pnl = $("#pl-sound"); if (pnl) { pnl.hidden = !pnl.hidden; b.setAttribute("aria-expanded", !pnl.hidden); } break; }
    case "snd": { S.sound[b.dataset.grp] = arg; save(); document.querySelectorAll(`[data-act=snd][data-grp=${b.dataset.grp}]`).forEach(x=>x.setAttribute("aria-pressed", x.dataset.arg===arg)); if (P.on || T.on || ui.preview) { if (b.dataset.grp==="music") Audio.startMusic(arg); else Audio.startNature(arg); } break; }
    case "snd-preview": ui.preview = true; Audio.ensure(); Audio.startMusic(S.sound.music); Audio.startNature(S.sound.nature); break;
    case "snd-stop": ui.preview = false; Audio.stopAll(); break;
    case "narrate": narrate(arg); break;
    case "daily-done": S.daily = Object.assign({}, S.daily, { [dayKey(Date.now())]: Date.now() }); save(); checkBadges(); toast(t("chal_toast")); render(); break;
    case "set-voice": S.voiceName = arg; save(); render(); break;
    case "set-lang": if (arg !== L()) { Audio.stopVoice(); S.profile.lang = arg === "en" ? "en" : "mr"; if (S.profile.onboarded) save(); render(); } break;
    case "pl-speed": { const sp = [0.75,1,1.25]; P.speed = sp[(sp.indexOf(P.speed)+1)%sp.length]; b.textContent = D(P.speed)+"×"; break; }
    case "pl-cc": P.captions = !P.captions; b.setAttribute("aria-pressed", P.captions); { const c = $("#pl-cap"); if (c) c.classList.toggle("hide", !P.captions); } break;
    case "pl-voice": P.voice = !P.voice; b.setAttribute("aria-pressed", P.voice); b.innerHTML = ic(P.voice?"vol":"mute",'style="width:18px;height:18px;vertical-align:-4px"')+" "+t("pl_voice"); if (!P.voice) Audio.stopVoice(); break;
    case "pl-resume": $("#pl-resume").remove(); $("#pl-ctrl").hidden = false; plSeek(S.guidedPos[P.key] || 0); plPlay(); break;
    case "pl-restart": P.el = 0; delete S.guidedPos[P.key]; $("#pl-resume").remove(); $("#pl-ctrl").hidden = false; plPlay(); break;
    case "pl-end": plEnd(); break;
    case "tset": ui.timer[b.dataset.k] = b.dataset.k==="amb" ? arg : +arg; render(); break;
    case "timer-start": openTimer(); break;
    case "tm-toggle": tmToggle(); break;
    case "tm-end": tmEnd(); break;
    case "f-feel": F.feel = arg; document.querySelectorAll("#f-feel .opt").forEach(x=>x.setAttribute("aria-pressed", x.dataset.arg===arg)); break;
    case "f-mood": F.mood = F.mood===+arg ? 0 : +arg; document.querySelectorAll("#f-mood .opt").forEach(x=>x.setAttribute("aria-pressed", +x.dataset.arg===F.mood)); break;
    case "f-save": saveFeel(); break;
    case "jmood": ui.jDraft = ui.jDraft || { mood:0, text:"" }; ui.jDraft.text = ($("#j-text")||{}).value || ui.jDraft.text; ui.jDraft.mood = ui.jDraft.mood===+arg ? 0 : +arg; render(); break;
    case "jsave": { const txt = (($("#j-text")||{}).value||"").trim(); const mood = (ui.jDraft||{}).mood||0; if (!txt && !mood) break; J.entries.push({ id:uid(), at:Date.now(), mood:mood||null, text:txt.slice(0,4000) }); ui.jDraft = null; saveJ(); checkBadges(); toast(t("saved_toast")); render(); break; }
    case "jdel": ui.confirm = arg; render(); break;
    case "jdel-no": case "reset-no": ui.confirm = null; render(); break;
    case "jdel-yes": J.entries = J.entries.filter(x=>x.id!==arg); (J.deleted = J.deleted || {})[arg] = Date.now(); ui.confirm = null; saveJ(); render(); break;
    case "ac-mode": ui.auth.mode = ui.auth.mode === "up" ? "in" : "up"; ui.auth.msg = ""; ui.auth.email = (($("#ac-email")||{}).value||"").trim(); render(); break;
    case "ac-forgot": { const em = (($("#ac-email")||{}).value||"").trim(); ui.auth.email = em; if (!em) { ui.auth.msg = t("ac_need_email_only"); ui.auth.ok = false; render(); break; }
      Cloud.forgot(em).then(()=>{ ui.auth.msg = t("ac_forgot_sent"); ui.auth.ok = true; }).catch(e=>{ ui.auth.msg = authErr(e); ui.auth.ok = false; }).then(()=>{ render(); }); break; }
    case "ac-sync": Cloud.sync(true); break;
    case "ac-out": { b.disabled = true; const lang = L();
      Cloud.sync().catch(()=>{}).then(() => Cloud.signOut()).then(() => {
        S = DEFAULT(); S.profile.lang = lang; J = { entries:[], deleted:{} }; Store.writeLocal();
        ui.auth = null; ui.view = "today"; ui.ob = 0; ui.confirm = null; toast(t("ac_out_done")); render(); window.scrollTo(0,0); });
      break; }
    case "plan-accept": { const s = planSuggestion(); if (s) { S.plan.min = s.b; S.plan.since = Date.now(); save(); render(); } break; }
    case "plan-stay": S.plan.dismissedAt = Date.now(); S.plan.since = Date.now(); save(); render(); break;
    case "set-lang": S.profile.lang = arg; save(); render(); break;
    case "set-theme": S.theme = arg; save(); render(); break;
    case "set-weekly": S.weekly = +arg; save(); render(); break;
    case "set-avail": S.profile.avail = +arg; save(); render(); break;
    case "set-plan": S.plan.min = +arg; S.plan.since = Date.now(); save(); render(); break;
    case "set-goal": { const g = S.profile.goals; const i = g.indexOf(arg); i>=0 ? g.splice(i,1) : g.push(arg); save(); render(); break; }
    case "reset": ui.confirm = "reset"; render(); break;
    case "reset-yes": { const lang = S.profile.lang; S = DEFAULT(); S.profile.lang = lang; S.resetAt = Date.now(); J = { entries:[], deleted:{} }; ui.confirm = null; ui.ob = 0; save(); saveJ(); render(); break; }
  }
});
document.addEventListener("keydown", e => { if (e.key===" " && P.on && e.target===document.body) { e.preventDefault(); P.playing ? plPause() : plPlay(); } if (e.key==="Escape" && $("#ov")) { if (P.on) plEnd(); else if (T.on) tmEnd(); } });

/* ---------- reminder check while open ---------- */
let remindedFor = "";
setInterval(() => { if (!S.profile.onboarded || !S.reminder.on) return; const now = new Date(); const hm = String(now.getHours()).padStart(2,"0")+":"+String(now.getMinutes()).padStart(2,"0"); const k = dayKey(now)+hm; if (hm === S.reminder.time && remindedFor !== k && !stats().practicedToday) { remindedFor = k; toast(t("reminder_toast")); } }, 20000);

/* ---------- boot ---------- */
async function boot(){
  hostTheme = document.documentElement.getAttribute("data-theme");
  Voice.init();
  Cloud.init();
  document.addEventListener("visibilitychange", () => { if (document.visibilityState === "visible") Cloud.sync(); });
  window.addEventListener("online", () => Cloud.sync());
  const local = Store.readLocal();
  if (local) { S = normalize(local.S); J = local.J && local.J.entries ? local.J : { entries:[] }; }
  const showSplash = !local;
  if (showSplash) $("#app").innerHTML = `<div class="splash"><div class="splash-in"><div class="ob-orb">${orb()}</div><p class="muted">${STR.mr.loading}</p></div></div>`;
  else render();
  if (window.claude && window.claude.use) window.claude.use("downloads").then(d => { if (d) { Store.dl = d; if (S.profile.onboarded) render(); } }).catch(()=>{});
  const connecting = Store.connect();
  const quick = await Promise.race([connecting, new Promise(r=>setTimeout(()=>r("wait"),2500))]);
  const finish = async () => {
    if (Store.mode === "cloud") {
      try { const r = await Store.loadRemote();
        if (r.S && r.S.profile && r.S.profile.onboarded) { S = normalize(r.S); J = r.J && r.J.entries ? r.J : { entries:[] }; Store.writeLocal(); }
        else if (S.profile.onboarded) { Store.push("state"); Store.push("journal"); }
      } catch(e){}
    }
    render();
  };
  if (quick === "wait") { render(); connecting.then(ok => { if (ok) finish(); }); }
  else await finish();
  const link = await Cloud.fromLink();
  if (link === "recovery") { ui.recovery = true; render(); }
  if (Cloud.on) Cloud.sync(!!link && link !== "recovery");
}
window.__sthira = { Audio, P, openGuided, plSeek, plEnd, get S(){ return S; } };
boot();
})();
