# Checks Competitive/Progress.luau and Highlights.luau outside Roblox.
# Both are written in the Lua 5.1 subset of Luau, so a plain Lua VM runs them.
#   pip install lupa
#   python3 tests/progress_test.py
import os, sys
import lupa

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
L = lupa.LuaRuntime(unpack_returned_tuples=True)

def load(rel):
    src = open(os.path.join(ROOT, 'src/shared', rel)).read()
    src = '\n'.join(l for l in src.split('\n') if not l.startswith('--!'))
    return L.execute(src)

cc = load('Competitive/CompetitiveConfig.lua')
P = load('Competitive/Progress.luau')
H = load('Competitive/Highlights.luau')
T = L.table_from
fails = 0

def check(name, cond, got=None):
    global fails
    if not cond:
        fails += 1
        print('FAIL', name, got)
    else:
        print('ok  ', name)

def lst(t):
    return [t[i] for i in range(1, len(t) + 1)] if t else []

def texts(t):
    return [x['text'] for x in lst(t)]

# rank snapshots
s = P.rankSnapshot(845, 0, cc)
check('Gale I at 845', s.label == 'Gale I' and s.nextLabel == 'Tempest III' and s.rpToNext == 55, (s.label, s.nextLabel, s.rpToNext))
s = P.rankSnapshot(1450, 0, cc)
check('Cyclone I aims at Stormbringer', s.label == 'Cyclone I' and s.nextLabel == 'Stormbringer' and s.rpToNext == 50, (s.label, s.nextLabel, s.rpToNext))
s = P.rankSnapshot(1620, 0, cc)
check('1620 not top500', s.label == 'Cyclone I' and s.rpToNext == 0 and 'top 500' in s.nextLabel, (s.label, s.nextLabel))
s = P.rankSnapshot(1620, 0, cc, True)
check('Stormbringer', s.label == 'Stormbringer')
s = P.rankSnapshot(0, 5, cc)
check('placing', s.placing and s.label == 'Pebble III')

def personal(**kw):
    p = P.newPersonal()
    for k, v in kw.items():
        p[k] = T(v) if isinstance(v, list) else v
    return p

base = dict(ranked=True, n=8, today=100)

# promotion + near-miss
r, np = P.build(T(dict(base, place=1, heightM=120, bestHeightBefore=100,
    rankBefore=T(dict(rp=690, placementsLeft=0, peakRp=690)), rankAfter=T(dict(rp=722, placementsLeft=0, peakRp=722)),
    personal=personal(BestPlace=2, Recent=[60, 70, 80]))), cc)
check('promoted to Gale II', r.promoted and r.headline == 'PROMOTED TO GALE II!', r.headline)
check('pbs on a big win', set(x['kind'] for x in lst(r.pbs)) >= {'height', 'firstWin', 'average', 'peak'}, texts(r.pbs))
check('streak started', np.WinStreak == 1 and np.BestPlace == 1)

# tier up
r, _ = P.build(T(dict(base, place=2, heightM=50, bestHeightBefore=100,
    rankBefore=T(dict(rp=895, placementsLeft=0, peakRp=900)), rankAfter=T(dict(rp=915, placementsLeft=0, peakRp=900)),
    personal=personal(BestPlace=1))), cc)
check('tier up into Tempest', r.promoted and r.tierUp and r.rankAfter.label == 'Tempest III', r.headline)

# bad game still has a positive line and a near miss
r, _ = P.build(T(dict(base, place=6, heightM=40, bestHeightBefore=200,
    rankBefore=T(dict(rp=810, placementsLeft=0, peakRp=900)), rankAfter=T(dict(rp=800, placementsLeft=0, peakRp=900)),
    aboveGap=T(dict(kind='time', value=1.42)),
    personal=personal(BestPlace=1, Recent=[50, 60, 70]))), cc)
check('6th: positive headline', r.headline == 'You outlasted 2 Hoppers', r.headline)
check('6th: near miss to 5th', lst(r.nearMisses)[0] == 'Outlasted by 1.4 s for 5th', lst(r.nearMisses))
check('6th: not demoted at floor', not r.demoted)

r, _ = P.build(T(dict(base, place=7, heightM=40, bestHeightBefore=200,
    rankBefore=T(dict(rp=802, placementsLeft=0, peakRp=900)), rankAfter=T(dict(rp=790, placementsLeft=0, peakRp=900)),
    personal=personal(BestPlace=1))), cc)
check('demoted flag', r.demoted)

r, _ = P.build(T(dict(base, place=3, heightM=95, bestHeightBefore=100,
    rankBefore=T(dict(rp=770, placementsLeft=0, peakRp=900)), rankAfter=T(dict(rp=785, placementsLeft=0, peakRp=900)),
    aboveGap=T(dict(kind='height', value=2.04)),
    personal=personal(BestPlace=1))), cc)
nm = lst(r.nearMisses)
check('height gap + RP gap + PB gap', nm[0] == '2 m from 2nd' and '15 RP to Gale I' in nm and any('off your best' in x for x in nm), nm)
check('podium headline', r.headline == 'PODIUM! 3RD', r.headline)

# placements reveal
r, _ = P.build(T(dict(base, place=2, heightM=60, bestHeightBefore=50,
    rankBefore=T(dict(rp=0, placementsLeft=1, peakRp=0)), rankAfter=T(dict(rp=640, placementsLeft=0, peakRp=640)),
    personal=personal())), cc)
check('rank revealed', r.revealed and r.headline == 'RANK REVEALED: GALE III', r.headline)
r, _ = P.build(T(dict(base, place=4, heightM=10, bestHeightBefore=50,
    rankBefore=T(dict(rp=0, placementsLeft=4, peakRp=0)), rankAfter=T(dict(rp=0, placementsLeft=3, peakRp=0)),
    personal=personal())), cc)
check('placing note', '3 placement matches until your rank is revealed' in lst(r.nearMisses), lst(r.nearMisses))

# win streak + clutch + today
p = personal(BestPlace=1, WinStreak=2, BestWinStreak=2, TodayDay=100, TodayBestM=80)
r, np = P.build(T(dict(base, ranked=False, place=1, heightM=90, bestHeightBefore=300, closestSquallM=0.4, personal=p)), cc)
k = [x['kind'] for x in lst(r.pbs)]
check('streak + clutch + today', 'streak' in k and 'clutch' in k and 'today' in k and np.BestWinStreak == 3, texts(r.pbs))
check('casual has no rank', r.rankAfter is None)
check('recent capped', len(lst(np.Recent)) == 1)

# board position
rows = T([T(dict(id=1, value=300)), T(dict(id=2, value=250)), T(dict(id=3, value=200))])
pos, gap = P.boardPosition(rows, 2, 250, 10)
check('board pos 2, 51 to pass', pos == 2 and gap == 51, (pos, gap))
pos, gap = P.boardPosition(rows, 9, 100, 3)
check('off board, 101 to enter', pos is None and gap == 101, (pos, gap))

# highlights
h = H.new(5)
def rows_at(hs, alive=None, dist=None):
    alive = alive or {}
    dist = dist or {}
    return T([T(dict(id=i, name='P%d' % i, heightM=v, alive=alive.get(i, True), distSquallM=dist.get(i, 10))) for i, v in hs.items()])
ev = h.update(h, 10, rows_at({1: 30, 2: 20, 3: 10, 4: 5, 5: 1}))
check('first lead call', [e['kind'] for e in lst(ev)] == ['lead'], texts(ev))
ev = h.update(h, 12, rows_at({1: 30, 2: 35, 3: 10, 4: 5, 5: 1}))
check('no lead call inside cooldown', 'lead' not in [e['kind'] for e in lst(ev)], texts(ev))
check('personal overtake to the lead', any(e['kind'] == 'overtake' and e['id'] == 2 for e in lst(ev)), texts(ev))
ev = h.update(h, 15, rows_at({1: 30, 2: 40, 3: 10, 4: 5, 5: 1}))
check('lead call after cooldown', any(e['kind'] == 'lead' and e['id'] == 2 for e in lst(ev)), texts(ev))
ev = h.update(h, 25, rows_at({1: 30, 2: 40, 3: 10, 4: 5, 5: 1}, alive={4: False, 5: False}, dist={3: 0.7}))
check('final 3', any(e['kind'] == 'final3' for e in lst(ev)), texts(ev))
ev = h.update(h, 26, rows_at({1: 30, 2: 40, 3: 18, 4: 5, 5: 1}, alive={4: False, 5: False}, dist={3: 7}))
check('clutch escape', any(e['kind'] == 'clutch' and e['id'] == 3 for e in lst(ev)), texts(ev))
check('closest escape stored', abs(h.closestEscape(h, 3) - 0.7) < 1e-9)
order = T([T(dict(id=2, name='P2')), T(dict(id=3, name='P3')), T(dict(id=1, name='P1'))])
pom = h.playOfMatch(h, order)
check('play of the match', pom == 'P3 escaped the Squall by 0.7 m', pom)

print('\n%d failure(s)' % fails)
sys.exit(1 if fails else 0)
