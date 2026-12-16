#!/usr/bin/env python3
# [보류] 아직 이 게임에 없음 — 아래가 읽는 data/ JSON(item·merc·monster…)이 이 저장소에 없어 지금은 돌지 않는다(2026-11-30).
# 도감 카드(board-catalog.md 1~3절)를 이 게임에 맞출 때 data/*.gd 기준으로 다시 쓴다. 지금 쓰는 것은 tools/balance/balance.py.
# 도감 보드(__CODEX_URL__) 사본 만들기 — 저장소 data/ JSON을 읽기만 한다.
# 사용법: python3 tools/catalog/build.py [<저장소 루트>] [<출력 폴더>]   (기본: 현재 저장소, build/catalog)
# 출력: <출력 폴더>/docs/<컬렉션>-<문서 id>.json 과 <출력 폴더>/writes.json(ArtifactData batch의 writes 목록, file_path는 절대 경로).
# meta/catalog의 pending(진행 중 안내)은 비워서 만든다 — 메인 세션이 그때 상황에 맞게 채운다.
# 규칙은 .claude/skills/next/board-catalog.md. 게임 규칙의 근거가 아니다.
import json, sys, os, subprocess, time
R = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else '.')
OUT = os.path.abspath(sys.argv[2] if len(sys.argv) > 2 else os.path.join(R, 'build', 'catalog'))
def L(p): return json.load(open(os.path.join(R, 'data', p), encoding='utf-8'))
commit = subprocess.check_output(['git','-C',R,'rev-parse','--short','HEAD']).decode().strip()
now = int(time.time()*1000)
items = L('item/items.json')['items']
istats = {s['item_id']: s['stats'] for s in L('item/item_stats.json')['item_stats']}
rar = {r['rarity_id']: r.get('_name', r['rarity_id']) for r in L('rarity/rarities.json')['rarities']}
wv = L('visual/weapons.json'); weapons = {w['weapon_id']: w for w in wv['weapons']}
enh = L('enhance/enhances.json'); el = {e['element_id']: e for e in enh['elements']}
enh_by = {w['item_def_id']: w['elements'] for w in enh['weapons']}
drops = {d['drop_table_id']: d['entries'] for d in L('monster/drop_tables.json')['drop_tables']}
mons = L('monster/monsters.json')['monsters']
mstats = {m['monster_id']: m['stats'] for m in L('monster/monster_stats.json')['monster_stats']}
mvis = {m['monster_id']: m for m in L('visual/monster_visuals.json')['monsters']}
roles = L('party/roles.json'); mrole = {m['merc_id']: m['base_role'] for m in roles['mercs']}; mrange = {m['monster_id']: m['range'] for m in roles['monsters']}
mercs = L('merc/mercs.json')['mercs']; ms = {m['merc_id']: m for m in L('merc/merc_stats.json')['mercs']}
skins = {s['skin_id']: s.get('name', s['skin_id']) for s in L('visual/skins.json')['skins']}
acts = L('visual/actions.json'); anch = L('visual/anchors.json'); manch = L('visual/monster/anchors.json')
# 재련·찢기 표(CRAFT-02·05·06·07·08·09): 무기 종류 → 공정, 방식별 판정 수치, 희귀도별 횟수, 찢기 시간·도안·규칙
wref = {w['weapon_kind']: w['processes'] for w in L('craft/weapon_refines.json')['weapon_refines']}
methods = L('craft/refine_methods.json')['methods']
rcount = {}
for r in L('craft/rarity_refines.json')['rarity_refines']:
    rcount.setdefault(r['method_id'], {})[r['rarity_id']] = {'count': r['count'], 'windowScale': r['window_scale']}
tdes = L('tear/tear_designs.json'); trule = L('tear/tear_rules.json')
tdesign = {d['weapon_kind']: d for d in tdes['designs']}
ttime = {}
for t in L('tear/tear_times.json')['times']:
    ttime.setdefault(t['weapon_kind'], {})[t['rarity_id']] = t['seconds']
CRAFT_FILES = ['data/craft/weapon_refines.json','data/craft/refine_methods.json','data/craft/rarity_refines.json',
    'data/tear/tear_designs.json','data/tear/tear_rules.json','data/tear/tear_times.json']
item_name = {i['item_id']: i.get('name', i['item_id']) for i in items}
dropped_by = {}
for m in mons:
    for e in drops.get(m['drop_table_id'], []):
        dropped_by.setdefault(e['item_id'], []).append(m['monster_id'])
docs = []
def doc(kind, id_, data, files):
    data.update({'kind': kind, 'id': id_, 'files': files, 'commit': commit, 'updatedAt': now})
    docs.append({'op': 'set', 'collection': 'entries', 'doc_id': f'{kind}-{id_}', 'data': data})
for i in items:
    d = {'name': i.get('name',''), 'itemKind': i['kind'], 'category': i.get('category',''), 'rarity': i.get('rarity_id',''),
         'rarityName': rar.get(i.get('rarity_id',''), ''), 'stats': istats.get(i['item_id']),
         'statsNote': '' if i['item_id'] in istats else 'ITEM-02 능력치 표 대상 아님(무기만)',
         'droppedBy': dropped_by.get(i['item_id'], [])}
    files = ['data/item/items.json']
    if i['item_id'] in istats:
        files.append('data/item/item_stats.json')
    if i.get('weapon_id'):
        w = weapons.get(i['weapon_id'], {})
        d['look'] = {'weaponId': i['weapon_id'], 'weaponKind': i.get('weapon_kind',''), 'animSet': w.get('anim_set',''),
                     'hands': w.get('hands', 0), 'size': w.get('size', [])}
        files.append('data/visual/weapons.json')
    wk = i.get('weapon_kind','')
    if wk in wref:
        d['refine'] = {'weaponKind': wk, 'processes': [{'method': m, 'count': rcount.get(m, {}).get(i.get('rarity_id',''), {}).get('count')} for m in wref[wk]],
                       'tearSeconds': ttime.get(wk, {}).get(i.get('rarity_id',''))}
        files.append('data/craft/weapon_refines.json')
    key = i['item_id']
    if key in enh_by:
        d['enhance'] = [{'id': e, 'name': el[e].get('_name', e), 'stat': el[e]['stat_id'], 'perLevel': el[e]['per_level'], 'maxLevel': el[e]['max_level']} for e in enh_by[key]]
        files.append('data/enhance/enhances.json')
    if i['kind'] == 'RECIPE':
        d['recipe'] = {'result': i.get('result_item_id',''), 'resultName': item_name.get(i.get('result_item_id',''), ''), 'uses': i.get('uses', 0)}
    doc('item', i['item_id'], d, files)
for m in mercs:
    s = ms.get(m['merc_id'], {})
    doc('merc', m['merc_id'], {'name': m.get('name',''), 'role': mrole.get(m['merc_id'], ''),
        'stats': s.get('base'), 'growth': s.get('growth'),
        'look': {'skinId': m.get('skin_id',''), 'skinName': skins.get(m.get('skin_id',''), ''), 'bodyId': m.get('body_id',''), 'rig': 'humanoid(출전자 공용 배치)'},
        'animRole': acts.get('roles',{}).get('fighter',{}).get('required', [])},
        ['data/merc/mercs.json','data/merc/merc_stats.json','data/party/roles.json'])
for m in mons:
    v = mvis.get(m['monster_id'], {}); w = weapons.get(v.get('weapon_id',''), {})
    doc('monster', m['monster_id'], {'name': m['monster_id'], 'range': mrange.get(m['monster_id'], ''),
        'stats': mstats.get(m['monster_id']), 'strikes': m['strikes'], 'strikesByQuality': m['strikes_by_quality'],
        'drops': [{'itemId': e['item_id'], 'itemName': item_name.get(e['item_id'], e['item_id']), 'count': e['count'], 'chance': e.get('chance', 1.0)} for e in drops.get(m['drop_table_id'], [])],
        'look': {'rig': v.get('rig',''), 'skinId': v.get('skin_id',''), 'bodyId': v.get('body_id',''), 'weaponId': v.get('weapon_id',''), 'animSet': w.get('anim_set',''), 'scale': v.get('scale', 1)},
        'animRole': acts.get('roles',{}).get('monster',{}).get('required', [])},
        ['data/monster/monsters.json','data/monster/monster_stats.json','data/monster/drop_tables.json','data/visual/monster_visuals.json','data/party/roles.json'])
def sets(a):
    out = {}
    for r in a['layout']: out.setdefault(r['anim_set'], []).append(r['action'])
    return out
docs.append({'op': 'set', 'collection': 'meta', 'doc_id': 'anim', 'data': {
    'actions': acts['actions'], 'roles': acts['roles'], 'fighterSets': sets(anch), 'monsterSets': sets(manch),
    'animSetHands': {k: v.get('one_handed', False) for k, v in wv['anim_sets'].items()},
    'frameSize': anch.get('frame_size'), 'files': ['data/visual/actions.json','data/visual/anchors.json','data/visual/monster/anchors.json','data/visual/weapons.json'],
    'commit': commit, 'updatedAt': now}})
docs.append({'op': 'set', 'collection': 'meta', 'doc_id': 'craft', 'data': {
    'rarities': list(rar.keys()), 'rarityNames': rar,
    'weapons': [{'weaponKind': k, 'processes': p, 'tearSeconds': ttime.get(k, {}),
                 'paper': tdesign.get(k, {}).get('paper'), 'design': tdesign.get(k, {}).get('design'),
                 'items': [{'id': i['item_id'], 'name': i.get('name','')} for i in items if i.get('weapon_kind') == k]} for k, p in wref.items()],
    'methods': [{'method': m['method_id'], 'judge': m['judge'], 'params': {k: v for k, v in m.items() if k not in ('method_id','judge')},
                 'counts': rcount.get(m['method_id'], {}), 'usedBy': [k for k, p in wref.items() if m['method_id'] in p]} for m in methods],
    'tearRules': trule['rules'], 'tearBoards': trule['boards'], 'retear': tdes.get('retear', {}),
    'files': CRAFT_FILES, 'commit': commit, 'updatedAt': now}})
docs.append({'op': 'set', 'collection': 'meta', 'doc_id': 'catalog', 'data': {'commit': commit, 'updatedAt': now,
    'counts': {'item': len(items), 'merc': len(mercs), 'monster': len(mons)}, 'statIds': ['hp','atk','def','spd'],
    'note': '저장소 data/ JSON의 사본. 원본은 저장소이고 반영은 /next가 한다.',
    'pending': []}})
os.makedirs(os.path.join(OUT, 'docs'), exist_ok=True)
writes = []
for x in docs:
    p = os.path.join(OUT, 'docs', f"{x['collection']}-{x['doc_id']}.json")
    json.dump(x['data'], open(p, 'w', encoding='utf-8'), ensure_ascii=False)
    writes.append({'op': 'set', 'collection': x['collection'], 'doc_id': x['doc_id'], 'file_path': p})
json.dump(writes, open(os.path.join(OUT, 'writes.json'), 'w', encoding='utf-8'), ensure_ascii=False)
print(f"{len(writes)}개 문서, 커밋 {commit} -> {os.path.join(OUT, 'writes.json')}")
