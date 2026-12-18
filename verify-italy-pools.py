"""Check Italy rail pool sizes at the two sites that exhausted 0.2.0.9."""
from pathlib import Path
import collections, json, math, sys, zipfile
sys.path[:0] = ['.checks', '../lab-0.2.0.7/.checks']
from lupa.luajit21 import LuaRuntime

levels = Path(sys.argv[1] if len(sys.argv)>1 else 'D:/SteamLibrary/steamapps/common/BeamNG.drive/content/levels')
rail_names = {'basic': 'italy', 'basic_concrete': 'italy_concrete', 'common_section': 'italy_common',
              'common_end': 'italy_common_end', 'basic_end_ccw': 'italy_end_l', 'basic_end_cw': 'italy_end_r',
              'highway_bridge_heavy': 'bridge_heavy'}
entries = []
with zipfile.ZipFile(levels/'italy.zip') as archive:
    for name,key in rail_names.items():
        path = f'levels/italy/forest/italy_guardrails_{name}.forest4.json'
        for line in archive.read(path).splitlines():
            record = json.loads(line)
            if abs(record['scale']-1) <= .065:
                entries.append({'key':key,'position':dict(zip('xyz',record['pos']))})
hist = collections.Counter(entry['key'] for entry in entries)

def check_pool(source):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f"package.path='{source.as_posix()}/mod/lua/common/?.lua;'..package.path")
    lua.globals().entries = lua.table_from(entries,recursive=True)
    lua.globals().hist = lua.table_from({'rail':dict(hist),'tree':{},'pole':{}},recursive=True)
    return dict(lua.execute('''local c=require('neiroLab/catalog')
        local specs=c.plan(hist,c.clean({maxSections=21}),entries)
        local pools={}
        for _,s in ipairs(specs) do pools[s.family]=(pools[s.family] or 0)+s.count end
        return pools'''))

current = check_pool(Path('.'))
print('Italy pools:',current)
assert current['italy'] == 22 and current['italy_common'] >= 13
assert current['italy_common_end'] >= 2 and current['bridge_heavy'] == 13
assert current['italy_end_l'] <= 4 and current['italy_end_r'] <= 4
old_source=Path('../lab-0.2.0.9')
if old_source.is_dir():
    old=check_pool(old_source)
    print('Previous pools:', old)
    assert current['italy']>old['italy'] and current['italy_common_end']>old['italy_common_end']
for family, site, radius in [('italy',(-1867.606934,-385.977539,151.548431),24),
                            ('italy_common_end',(755.009888,-1918.878052,149.612244),18)]:
    demand=sum(math.dist(tuple(entry['position'].values()),site)<=radius for entry in entries
               if entry['key']==family or family=='italy' and entry['key']=='italy_concrete')
    print(f'{family}: {demand} nearby, {current[family]} pool')
    assert current[family]>=demand+2
