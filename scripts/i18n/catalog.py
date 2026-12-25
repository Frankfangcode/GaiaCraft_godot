"""Extract runtime Chinese text for review; comments, paths and editor tools are excluded."""
import re,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
TOKEN=re.compile(r'#[^\n]*|""".*?"""|"(?:\\.|[^"\\])*"',re.S)
def files():
 paths=list((ROOT/'scripts').glob('*.gd'))+list((ROOT/'scripts/eco').glob('*.gd'))+list((ROOT/'scripts/fx').glob('*.gd'))+list((ROOT/'scripts/story').glob('*.gd'))+list((ROOT/'scripts/ui').glob('*.gd'))
 paths+=[p for p in (ROOT/'scenes').rglob('*.gd')]+[ROOT/'scripts/maps/Places.gd']
 paths+=[ROOT/p for p in ['scenes/main/TitleScene.tscn','scenes/main/TownMapScene.tscn','scenes/main/WatermapScene.tscn','scenes/maps/TownMapLayered.tscn','scenes/maps/WatermapLayered.tscn']]
 for d in ['npc','eco','story','items','plants','props','teleport']: paths+=list((ROOT/'scenes'/d).glob('*.tscn'))
 return sorted(set(p for p in paths if p.stem not in ['setup_autotile','trailer_capture','MapPainter','MapLayers','Language','LanguageMenu']))
def strings():
 result={}
 for p in files():
  source=p.read_text()
  for m in TOKEN.finditer(source):
   token=m.group()
   if token.startswith('#') or token.startswith('"""'): continue   # 三引號只用來放網頁腳本
   text=token[1:-1].replace('\\n','\n').replace('\\"','"').replace('\\t','\t').replace('\\\\','\\')
   line=source[source.rfind('\n',0,m.start())+1:m.start()]
   end=source.find('\n',m.end())
   if '# i18n-skip' in source[m.end():end if end>=0 else len(source)]: continue
   if not re.search(r'[\u3400-\u9fff]',text) or text.startswith(('res://','user://')): continue
   if any(x in line for x in ['print(', 'push_error(', 'push_warning(']): continue
   result.setdefault(text,[]).append(str(p.relative_to(ROOT)))
 # 大地圖的互動說明由 worldgen 寫進場景，從它的 JSON 來源收
 for name in ['story_props.json','info_props.json']:
  data=json.loads((ROOT/'map-source/worldgen'/name).read_text())
  for v in (data.values() if isinstance(data,dict) else data):
   for key in ['title','desc']:
    if v.get(key): result.setdefault(v[key],[]).append('map-source/worldgen/'+name)
 return result
if __name__=='__main__':
 result=strings(); records=[{'source':s,'files':f} for s,f in result.items()]
 (ROOT/'build/i18n-source.json').write_text(json.dumps(records,ensure_ascii=False,indent=2))
 for i,r in enumerate(records): print(i,json.dumps(r['source'],ensure_ascii=False))
 print('COUNT',len(records))
