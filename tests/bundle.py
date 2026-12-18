import sys, os
root = sys.argv[1]; test = sys.argv[2]; out = sys.argv[3]
mods = {}
for dp, dn, fn in os.walk(os.path.join(root, 'src/shared')):
    for f in fn:
        if f.endswith(('.lua', '.luau')) :
            full = os.path.join(dp, f)
            rel = os.path.relpath(full, os.path.join(root, 'src/shared'))
            name = rel.rsplit('.', 1)[0]
            if name.endswith('/init'): name = name[:-5]
            mods[name] = open(full).read()
parts = ['''
Vector3 = {new=function(x,y,z) return {X=x,Y=y,Z=z} end}
local __mods, __cache = {}, {}
local function __node(path) return setmetatable({__path=path}, {__index=function(t,k) local p = (path=="" and k) or (path.."/"..k); return __node(p) end}) end
local function require(node) local p = node.__path; if __cache[p] == nil then local f = __mods[p]; assert(f, "no module "..p); local parent = p:match("^(.*)/[^/]+$") or ""; __cache[p] = f(setmetatable({Parent=__node(parent)}, {__index=function(t,k) return __node(p.."/"..k) end})) end return __cache[p] end
SHARED = __node("")
''']
for name, src in mods.items():
    src = '\n'.join(l for l in src.split('\n') if not l.startswith('--!'))
    parts.append('__mods[%r] = function(script)\n%s\nend\n' % (name, src))
parts.append('do\n' + open(test).read() + '\nend\n')
open(out, 'w').write('\n'.join(parts).replace("__mods['", '__mods["').replace("'] = function", '"] = function'))
