// Which screens go into Data/Layouts.luau. all: also what is hidden at first; not / only: pictures or texts; dx, dy: from the slide-in position to rest
const first = (e, f, n) => { const seen = {}; return e.filter(x => { const k = f(x); seen[k] = (seen[k] || 0) + 1; return seen[k] <= n; }); };
const notes = Object.fromEntries(Object.keys(require('./layout_cases.js').NOTES).map(k => ['note_' + k, { case: 'note_' + k, all: true }]));
module.exports = {
  weekly: { case: 'weekly', all: true }, jengascreen: { case: 'jengascreen', all: true }, daily: { case: 'daily', all: true }, leaders: { case: 'leaders', all: true }, entercode: { case: 'entercode', all: true },
  telepod: { case: 'telepod', all: true, only: /popup_high|button_cancel|generic_device|telepods.(box|kart|arrow|camera)|Place the base/, pick: e => e.slice(0, 13) },
  challenges: { case: 'challenges', all: true }, boardchallenges: { case: 'boardchallenges', all: true, only: /tick|Finish 3rd|Collect 40|Hit an opponent/ },
  ...notes, board: { case: 'board', all: true, only: /no_funds|trigger_|^Red$|Ready|button_confirm|garage\/selection/ },
  top: { case: 'top' },
  landing: { case: 'landing', all: true, not: /top_bar|^\d+$/ },
  episodes: { case: 'episodes', all: true, not: /top_bar/, pick: e => e.filter(x => !(x.x === 0 && x.y === 0) && !/popup_special|bulb|kart_christmas/.test(x.pic || '') && x.z > 0.03) },
  tracks: { case: 'trackboard', all: true, not: /top_bar/ },
  panel: { case: 'panel', all: true, only: /./, pick: e => e.filter(x => x.y !== 0 || /button_0|coin_big|Free|\+/.test(x.pic || x.text)) },
  garage: { case: 'garagekart', all: true, only: /arrow_|back_|button_1|button_ffwd|garage\/selection/ },
  showroom: { case: 'showroom', all: true, only: /back_up|arrow_small|button_0_green|currency|^\d+$|Buy|\/8|button_confirm|new_content/ },
  shop: { case: 'shop', all: true, not: /none/, dy: -1080, pick: e => e.map(x => /arrow_small/.test(x.pic || '') ? { ...x, y: x.y + 1080 } : x) },
  prerace: { case: 'prerace' }, loading: { case: 'loading' }, options: { case: 'options', all: true, dy: -1080 }, credits: { case: 'credits', not: /logo/ },
};
