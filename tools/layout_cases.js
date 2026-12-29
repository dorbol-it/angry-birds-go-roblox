// How to bring each screen on the drawing board of tools/layout.js
const name = (L, cls, fn) => { const k = Object.keys(L.m.syms).find(n => n.startsWith(`_ZN${cls.length}${cls}${fn.length}${fn}E`)); if (!k) throw Error('no ' + cls + '::' + fn); return k; };
const make = (L, cls, size, ...a) => { const p = L.W.zero(size); L.m.call(Object.keys(L.m.syms).find(n => n.startsWith(`_ZN${cls.length}${cls}C1E`)), p, ...a); return p; };
const run = (L, cls, fn, ...a) => L.m.call(name(L, cls, fn), ...a);
const render = (L, cls, p, ...a) => { L.out.length = 0; run(L, cls, 'Render', p, ...a); };
const tick = (L, cls, p, n = 40, dt = 1 / 30) => { for (let i = 0; i < n; i++) run(L, cls, 'Process', p, { f: dt }); };
const base = L => { const p = make(L, 'CXGSFE_BaseScreen', 0x4000, L.m.mkstr('Base'), 0, 0, 0); L.now = p; L.m.hook('_ZN6CXGSFE9GetScreenEv', () => L.now); L.made.clear(); return p; };
const full = L => { L.m.w32(L.G.player + 9920, 12); L.m.w8(L.G.player + 0x28d8, 1); L.m.w8(L.G.player + 0x28d0, 1); L.m.call('_ZN11CPlayerInfo13UnlockEpisodeEi', L.G.player, 0); L.m.call('_ZN11CPlayerInfo10UnlockTierEii', L.G.player, 0, 0); }; // tutorial done, upgrades allowed
const screen = (cls, o = {}) => L => {
  base(L); if (!o.tutorial) full(L); if (o.first) o.first(L);
  const p = make(L, cls, 0x60000, L.m.mkstr(cls), 0, 0, ...(o.args || [])); L.now = p; if (o.before) o.before(L, p);
  run(L, cls, 'LayoutScreen', p); if (o.after) o.after(L, p); if (o.ticks) try { tick(L, cls, p, o.ticks); } catch (e) { console.log('process: ' + e.message); } if (o.last) o.last(L, p); render(L, cls, p);
};
// a window that opens over a screen
const sub = (cls, o = {}) => L => { const b = base(L); full(L); if (o.first) o.first(L); const p = make(L, cls, 0x60000, ...(o.args ? o.args(L, b) : [b, { f: 0.05 }])); run(L, cls, 'LayoutScreen', p); if (o.after) o.after(L, p); if (o.ticks !== 0) try { tick(L, cls, p, o.ticks || 40); } catch (e) { console.log('process: ' + e.message); } render(L, cls, p, 2); };
// a pop-up window by its number (ENotificationType)
const note = N => L => { const m = L.m, b = base(L); full(L); L.made.clear(); m.call(Object.keys(m.syms).find(n => n.startsWith('_ZN17CXGSFE_BaseScreen16ShowNotificationE')), b, N, L.W.zero(256), L.W.zero(256)); };
const NOTES = { refill: 6, powerups: 10, letsride: 15, jenga: 20, birdfull: 22, gained: 23, funds: 28, speech: 30, realrace: 32, slinghint: 29, early: 37, pigtalk: 39, forcebird: 33, birdselect: 34, controls: 35, bossintro: 38, quit: 43, lowcc: 44, warning: 45, ability: 31, multiability: 50, newtrack: 54, newbird: 55, levelup: 59, maxed: 60, doubler: 61, newepisode: 62, arrow: 49, facebook: 48, slalom: 66 };
// an event that is finished: its challenges
const challenges = L => { const m = L.m; m.call('_ZN17CChallengeManager6CreateEv'); const c = m.call('_ZN17CChallengeManager3GetEv'); m.call('_ZN17CChallengeManager4InitEPKc', c, m.mkstr('XMLPAK:GamePlay/Misc/Challenges.xml')); const st = m.call('_ZN11CPlayerInfo22GetEventStateByEventIDEiii', L.G.player, 0, 0, 0); m.w32(st, 4); m.w32(st + 8, 10); m.call('_ZN17CChallengeManager14SetActiveEventEPKcS1_', c, m.mkstr('episode_main_01'), m.mkstr('EventDef_Episode01_Event00_StageXX.xml')); };
module.exports = {
  challenges: L => { base(L); full(L); challenges(L); L.made.clear(); const p = make(L, 'CActiveChallengesPopup', 0x9000); run(L, 'CActiveChallengesPopup', 'Create', p, { f: 0.05 }); },
  boardchallenges: L => { base(L); full(L); challenges(L); const T = 'CXGSFE_TrackSelectScreen'; L.made.clear(); const p = make(L, T, 0x60000, L.m.mkstr(T), 0, 0); L.now = p; run(L, T, 'LayoutScreen', p); for (const [f, ...a] of [['OnPageChange'], ['OnEventChange', 0], ['ShowInfoBox']]) run(L, T, f, p, ...a); tick(L, T, p, 60); run(L, T, 'UpdateEventButtons', p, 1); run(L, T, 'UpdateInfoBox', p); render(L, T, p); },
  // screens of the features that stay disconnected
  weekly: L => { base(L); full(L); const T = 'CXGSFE_WeeklyTournamentScreen'; L.made.clear(); const p = make(L, T, 0x60000, L.m.mkstr(T), 0, 0); L.now = p; run(L, T, 'LayoutScreen', p); },
  jengascreen: L => { base(L); full(L); const T = 'CXGSFE_JengaScreen'; L.made.clear(); const p = make(L, T, 0x60000, L.m.mkstr(T), 0, 0); L.now = p; run(L, T, 'LayoutScreen', p); },
  telepod: L => { base(L); full(L); const T = 'CXGSFE_TelepodScreen'; L.made.clear(); const p = make(L, T, 0x60000, L.m.mkstr(T), 0, 0); L.now = p; run(L, T, 'LayoutScreen', p); },
  ...Object.fromEntries([['daily', 'CXGSFE_DailyEventScreen'], ['leaders', 'CXGSFE_LeaderboardSubScreen'], ['entercode', 'CXGSFE_EnterCodeSubScreen']].map(([k, T]) => [k, L => { const b = base(L); full(L); L.made.clear(); const p = make(L, T, 0x60000, b, { f: 0.05 }); run(L, T, 'LayoutScreen', p); }])),
  NOTES, ...Object.fromEntries(Object.entries(NOTES).map(([k, n]) => ['note_' + k, note(n)])),
  board: L => { const m = L.m; base(L); full(L); m.hook('_ZNK13CFEEnvManager26GetCharacterScreenPositionEi', o => { m.wf(o, 0); m.wf(o + 4, 0); return o; }); const T = 'CXGSFE_GarageScreen', p = make(L, T, 0x60000, m.mkstr('G'), 0, 0, 0); L.now = p; run(L, T, 'LayoutScreen', p); const old = new Map(L.everything().map(e => [e.p, JSON.stringify([e.x, e.y, e.pic, e.text, e.off])])); run(L, T, 'SetupBirdBoard', p, 0); L.fresh = p => old; },
  panel: L => { base(L); full(L); const p = make(L, 'CXGSFE_GarageScreen', 0x60000, L.m.mkstr('G'), 0, 0, 2); L.now = p; run(L, 'CXGSFE_GarageScreen', 'LayoutScreen', p); const q = p + 0xca04; L.m.call('_ZN15CKartStatsPanel10SetEnabledEb', q, 1); tick(L, 'CKartStatsPanel', q, 90); render(L, 'CKartStatsPanel', q, 2); },
  make, run, render, tick, base, full, screen, sub,
  top: L => { base(L); full(L); const p = make(L, 'CTopBarRender', 0x6000); L.m.call('_ZN13CTopBarRender12LayoutScreenEv', p); L.m.call('_ZN13CTopBarRender11SetupTopBarEbbbb', p, 1, 1, 1, 1); L.m.call('_ZN13CTopBarRender12UpdateWalletEbb', p, 1, 1); tick(L, 'CTopBarRender', p, 60); render(L, 'CTopBarRender', p); },
  results: screen('CXGSFE_ResultsScreen'), gifts: sub('CXGSFE_GiftsSubScreen', { ticks: 0 }), landing: screen('CXGSFE_LandingScreen'), garagebird: screen('CXGSFE_GarageScreen', { args: [0], ticks: 90 }), garagebird1: screen('CXGSFE_GarageScreen', { args: [1] }), garagekart: screen('CXGSFE_GarageScreen', { args: [2], ticks: 90 }), showroom: screen('CXGSFE_ShowroomScreen', { ticks: 60 }), episodes: screen('CXGSFE_EpisodeSelectScreen'), tracks: screen('CXGSFE_TrackSelectScreen'),
  trackboard: screen('CXGSFE_TrackSelectScreen', { after: (L, p) => { const T = 'CXGSFE_TrackSelectScreen'; for (const [f, ...a] of [['OnPageChange'], ['OnEventChange', 0], ['ShowInfoBox']]) run(L, T, f, p, ...a); tick(L, T, p, 60); run(L, T, 'UpdateEventButtons', p, 1); run(L, T, 'UpdateInfoBox', p); } }),
  prerace: sub('CXGSFE_PreRaceScreen', { args: (L, b) => [b] }), loading: screen('CXGSFE_LoadingScreen'), options: sub('CXGSFE_OptionsScreen'), credits: sub('CXGSFE_CreditsScreen', { ticks: 0 }), shop: sub('CXGSFE_ShopScreen', { args: (L, b) => [0, b, { f: 0.05 }], ticks: 0 }),
};
