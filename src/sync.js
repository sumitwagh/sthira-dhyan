/* Sthira sync: merges two copies of the user's data (this device + cloud) without losing anything.
   The same rules are implemented in the iOS app (Core/Sync.swift) — keep them in step.
   Doc shape: { S: state, J: { entries:[], deleted:{id:ms} } }, timestamps in ms.
   - lists of events (sessions, journal, tests) are unioned
   - "first time" records (badges, wisdom read, daily challenge, lesson completion) keep the earliest time
   - settings come from whichever copy was edited most recently (S.prefsAt)
   - "reset all" (S.resetAt) wins over older data */
const SthiraMerge = (function(){
  const isObj = x => x && typeof x === "object" && !Array.isArray(x);
  const minDef = (a, b) => a == null ? b : b == null ? a : Math.min(a, b);
  const clone = x => JSON.parse(JSON.stringify(x == null ? null : x));
  function unionBy(a, b, key){
    const m = new Map();
    (a || []).forEach(x => { if (x) m.set(key(x), x); });
    (b || []).forEach(x => { if (x && !m.has(key(x))) m.set(key(x), x); });
    return [...m.values()];
  }
  function earliestMap(a, b){
    const o = {}; const ks = new Set([...Object.keys(a || {}), ...Object.keys(b || {})]);
    ks.forEach(k => { const v = minDef((a||{})[k], (b||{})[k]); if (v != null) o[k] = v; });
    return o;
  }
  function since(doc, R){
    const S = (doc && doc.S) || {}, J = (doc && doc.J) || {};
    return { S: { sessions: (S.sessions || []).filter(s => s.at > R) }, J: { entries: (J.entries || []).filter(e => e.at > R), deleted: {} } };
  }
  function merge(local, remote){
    if (!remote || !remote.S || !Object.keys(remote.S).length) return clone(local);
    if (!local || !local.S || !Object.keys(local.S).length) return clone(remote);
    let a = local, b = remote;
    const ra = a.S.resetAt || 0, rb = b.S.resetAt || 0;
    if (ra !== rb) { const R = Math.max(ra, rb); if (ra > rb) b = since(b, R); else a = since(a, R); }
    const A = a.S, B = b.S;
    const onA = !!(A.profile || {}).onboarded, onB = !!(B.profile || {}).onboarded;
    // a copy that has finished onboarding always beats a fresh, never-set-up one
    const newer = onA !== onB ? (onA ? A : B) : ((A.prefsAt || 0) >= (B.prefsAt || 0) ? A : B), older = newer === A ? B : A;
    const S = Object.assign({}, clone(older), clone(newer)); // keep fields only one app knows about
    S.prefsAt = Math.max(A.prefsAt || 0, B.prefsAt || 0) || undefined;
    S.resetAt = Math.max(ra, rb) || undefined;
    if (isObj(A.profile) || isObj(B.profile)) {
      S.profile = Object.assign({}, clone(older.profile) || {}, clone(newer.profile) || {});
      S.profile.onboarded = !!((A.profile||{}).onboarded || (B.profile||{}).onboarded);
      const c = minDef((A.profile||{}).createdAt, (B.profile||{}).createdAt); if (c != null) S.profile.createdAt = c;
    }
    S.sessions = unionBy(A.sessions, B.sessions, s => Math.round(s.at) + "|" + s.kind).sort((x, y) => x.at - y.at);
    const lessons = {}; new Set([...Object.keys(A.lessons || {}), ...Object.keys(B.lessons || {})]).forEach(id => {
      const x = (A.lessons || {})[id] || {}, y = (B.lessons || {})[id] || {}; const r = {};
      if (x.done || y.done) r.done = true;
      const at = minDef(x.done ? x.at : null, y.done ? y.at : null); if (at != null) r.at = at;
      if (x.quiz || y.quiz) r.quiz = true;
      if (x.ex || y.ex) r.ex = true;
      lessons[id] = r;
    });
    S.lessons = lessons;
    S.badges = earliestMap(A.badges, B.badges);
    S.daily = earliestMap(A.daily, B.daily);
    const WA = A.wisdom || {}, WB = B.wisdom || {};
    const chal = {}; new Set([...Object.keys(WA.chal || {}), ...Object.keys(WB.chal || {})]).forEach(id => {
      const x = (WA.chal || {})[id] || {}, y = (WB.chal || {})[id] || {}; const r = {};
      const acc = minDef(x.acc, y.acc), done = minDef(x.done, y.done);
      if (acc != null) r.acc = acc; if (done != null) r.done = done; chal[id] = r;
    });
    const quiz = {}; [WA.quiz, WB.quiz].forEach(q => Object.keys(q || {}).forEach(k => { if (q[k]) quiz[k] = true; }));
    S.wisdom = { read: earliestMap(WA.read, WB.read), quiz, chal,
      tests: unionBy(WA.tests, WB.tests, x => Math.round(x.at) + "|" + x.s + "|" + x.t).sort((x, y) => x.at - y.at).slice(-200) };
    const JA = a.J || {}, JB = b.J || {};
    const deleted = {}; [JA.deleted, JB.deleted].forEach(d => Object.keys(d || {}).forEach(k => { deleted[k] = Math.max(deleted[k] || 0, d[k]); }));
    const entries = unionBy(JA.entries, JB.entries, e => String(e.id)).filter(e => !deleted[String(e.id)]).sort((x, y) => x.at - y.at);
    Object.keys(S).forEach(k => { if (S[k] === undefined) delete S[k]; });
    return { S, J: { entries, deleted } };
  }
  function stable(x){
    if (Array.isArray(x)) return "[" + x.map(stable).join(",") + "]";
    if (isObj(x)) return "{" + Object.keys(x).filter(k => x[k] !== undefined).sort().map(k => JSON.stringify(k) + ":" + stable(x[k])).join(",") + "}";
    return JSON.stringify(x === undefined ? null : x);
  }
  return { merge, same: (a, b) => stable(a) === stable(b) };
})();
