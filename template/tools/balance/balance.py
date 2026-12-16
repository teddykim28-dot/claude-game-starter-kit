#!/usr/bin/env python3
# 수치표(도감 '수치표' 탭) 도구 — data/*.gd 상수를 읽어 표로 내보내고, 사용자 제안 값을 같은 자리에 고쳐 넣는다.
# 원본은 저장소 data/*.gd 이고 도감은 사본이다. 게임 규칙의 근거가 아니다(기준은 Notion 게임 흐름·명세).
# 규칙: .claude/skills/next/board-catalog.md '4. 수치표'.
#
# 사용법
#   python3 tools/balance/balance.py dump  [<저장소 루트>] [<출력 json>]   기본 출력 build/balance/balance.json
#       → meta/balance 문서(표 목록·값·경로·사본 커밋). ArtifactData set의 file_path로 그대로 보낸다.
#   python3 tools/balance/balance.py apply <변경 json> [<저장소 루트>]
#       변경 json: [{"path": "BtlData.MONSTERS.slime.hp", "value": 14}, …]
#       값 자리만 바꾼다(주석·줄 배치 유지). 형식·범위가 안 맞으면 아무것도 쓰지 않고 종료 코드 1.
#   python3 tools/balance/balance.py check [<저장소 루트>]   표 정의가 data/*.gd와 맞는지, TUNE-01 생성 파일
#       data/tune/tune_table.gd가 지금 표와 같은지 본다(테스트용).
#   python3 tools/balance/balance.py tune  [<저장소 루트>]   TUNE-01 개발용 수치 조정 패널의 대상 목록
#       data/tune/tune_table.gd를 다시 만든다(표 정의·data를 바꾼 뒤 check가 실패하면 이것을 돌린다).
import json, os, re, subprocess, sys, time

# ── GDScript 상수 리터럴 파서(값의 글자 범위를 함께 기록) ──────────────────────────────

class P:
    def __init__(self, s, i):
        self.s, self.i, self.spans = s, i, {}

    def ws(self):
        s = self.s
        while self.i < len(s):
            c = s[self.i]
            if c in ' \t\r\n':
                self.i += 1
            elif c == '#':
                while self.i < len(s) and s[self.i] != '\n':
                    self.i += 1
            else:
                break

    def val(self, path):
        self.ws()
        s, i = self.s, self.i
        c = s[i]
        if c == '{':
            self.i += 1
            out = {}
            while True:
                self.ws()
                if s[self.i] == '}':
                    self.i += 1
                    return out
                k = self.val(None)
                k = k if isinstance(k, str) else str(k)
                self.ws()
                assert s[self.i] == ':', f'":" 없음 @{self.i}'
                self.i += 1
                out[k] = self.val(path + [k] if path is not None else None)
                self.ws()
                if s[self.i] == ',':
                    self.i += 1
        if c == '[':
            self.i += 1
            out = []
            while True:
                self.ws()
                if s[self.i] == ']':
                    self.i += 1
                    return out
                out.append(self.val(path + [str(len(out))] if path is not None else None))
                self.ws()
                if s[self.i] == ',':
                    self.i += 1
        if c == '"':
            j = s.index('"', i + 1)
            self.i = j + 1
            v = s[i + 1:j]
        else:
            m = SCALAR.match(s, i)
            if m:
                self.i = m.end()
                t = m.group(0)
                if t.startswith('Vector2i'):
                    v = f'{m.group(1)},{m.group(2)}'
                elif t in ('true', 'false'):
                    v = t == 'true'
                elif '.' in t:
                    v = float(t)
                else:
                    v = int(t)
            else:
                # 다른 상수 참조(MapData.MAP_ID, CITY_KEY)나 호출(Color(…))은 글자 그대로 둔다(표에서 고치는 값이 아님).
                m = IDENT.match(s, i)
                assert m, f'읽지 못한 값 @{i}: {s[i:i+20]!r}'
                self.i = m.end()
                if self.i < len(s) and s[self.i] == '(':
                    self.i = self.close_paren(self.i)
                v = s[i:self.i]
        if path is not None:
            self.spans['.'.join(path)] = (i, self.i)
        return v

    def close_paren(self, i):
        """s[i] == '(' 에서 짝이 맞는 ')' 다음 자리. 따옴표 안의 괄호는 세지 않는다."""
        s, depth = self.s, 0
        while i < len(s):
            c = s[i]
            if c == '"':
                i = s.index('"', i + 1)
            elif c == '(':
                depth += 1
            elif c == ')':
                depth -= 1
                if depth == 0:
                    return i + 1
            i += 1
        raise AssertionError('")" 없음')


SCALAR = re.compile(r'Vector2i\(\s*(-?\d+)\s*,\s*(-?\d+)\s*\)|-?\d+\.\d+|-?\d+|(?:true|false)\b')
IDENT = re.compile(r'[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*')


def read_gd(fp):
    """클래스 이름, {CONST: 값}, {경로: (파일, 시작, 끝)}, 읽지 못해 건너뛴 상수 이름들.

    식이 들어간 상수처럼 이 파서가 읽지 못하는 것은 그 상수만 건너뛴다(다른 표까지 막지 않게).
    수치표가 쓰는 상수가 건너뛰어지면 build_tables()에서 '없는 키'로 드러난다.
    """
    s = open(fp, encoding='utf-8').read()
    cls = re.search(r'^class_name\s+(\w+)', s, re.M).group(1)
    consts, spans, skipped = {}, {}, []
    for m in re.finditer(r'^const\s+(\w+)\s*(?::[^=\n]*)?=\s*', s, re.M):
        p = P(s, m.end())
        try:
            consts[m.group(1)] = p.val([cls, m.group(1)])
        except (AssertionError, ValueError, IndexError):
            skipped.append(f'{cls}.{m.group(1)}')
            continue
        for k, (a, b) in p.spans.items():
            spans[k] = (fp, a, b)
    return cls, consts, spans, skipped


def load_all(root):
    data, spans, skipped = {}, {}, []
    for d in sorted(os.listdir(os.path.join(root, 'data'))):
        dd = os.path.join(root, 'data', d)
        if not os.path.isdir(dd):
            continue
        if d == 'tune':
            continue  # TUNE-01 생성 파일(대상 목록)·패널 설정 — 수치표 원본이 아니다
        for f in sorted(os.listdir(dd)):
            if f.endswith('.gd'):
                cls, consts, sp, sk = read_gd(os.path.join(dd, f))
                data[cls] = consts
                spans.update(sp)
                skipped += sk
    return data, spans, skipped


class Stale(Exception):
    """표 정의(build_tables)가 가리키는 상수·키가 data/*.gd에 없다."""


def get(data, path):
    v = data
    for k in path.split('.'):
        try:
            v = v[int(k)] if isinstance(v, list) else v[k]
        except (KeyError, IndexError, ValueError, TypeError):
            raise Stale(f'{path} (없는 키 {k})')
    return v

# ── 표 정의 ─────────────────────────────────────────────────────────────────────────
# status: 임시값(도감에서 바꾸면 다음 /next·빌드 전에 바로 반영) / 확정(바꾸려면 명세 개정 — 사용자 결정으로 기록)
# unit: '%'(0~100 정수) · 'int'(0 이상 정수) · 'float'(0 이상 실수) · 'text'(글자) · 'ref'(다른 표의 키, 도감에서 못 바꿈)

PLAYER_COLS = [('max_hp', '최대 HP', 'int'), ('atk', '공격력', 'int'), ('accuracy', '명중', '%'), ('evasion', '회피', '%'),
               ('agility', '민첩', 'int'), ('crit_rate', '치명타', '%'), ('double_rate', '2회 공격', '%')]
MON_COLS = [('name', '이름', 'text'), ('hp', 'HP', 'int'), ('atk', '공격력', 'int'), ('accuracy', '명중', '%'),
            ('evasion', '회피', '%'), ('agility', '민첩', 'int'), ('crit_rate', '치명타', '%'),
            ('double_rate', '2회 공격', '%'), ('ambush_rate', '기습', '%'), ('money_min', '돈 최소', 'int'),
            ('money_max', '돈 최대', 'int'), ('chest_rate', '상자 드롭', '%'), ('chest_id', '상자 종류', 'ref')]
RULE_ROWS = [('hit_min', '명중률 하한', '%'), ('crit_percent_min', '치명타 배율 최소(%)', 'int'),
             ('crit_percent_max', '치명타 배율 최대(%)', 'int'), ('flee_base', '도망 기본', '%'), ('flee_per_agility', '민첩 1차이당 도망', '%'), ('flee_min', '도망 하한', '%'),
             ('flee_max', '도망 상한', '%'), ('ambush_per_agility', '민첩 1차이당 기습 감소', '%'),
             ('ambush_min', '기습 하한', '%'), ('ambush_max', '기습 상한', '%'), ('low_hp_ratio', 'HP 낮음 표시 비율', 'float'),
             ('crit_diff_center', '치명타 보정 기준 명중 차', 'int'), ('crit_rate_per_diff', '명중 차 1당 치명타 확률(÷100)', 'int'),
             ('crit_percent_per_diff', '명중 차 1당 배율 이동(%)', 'int'), ('crit_chance_min', '치명타 확률 하한', '%'),
             ('crit_chance_max', '치명타 확률 상한', '%')]
EXPED_COMBAT_LABELS = {'base_win_percent': '기본 이길 확률', 'win_per_combat': '전투 능력 1당 확률', 'win_per_atk': '공격력 1당 확률',
                       'win_per_accuracy': '명중 1당 확률', 'win_min_percent': '이길 확률 하한', 'win_max_percent': '이길 확률 상한',
                       'win_dmg_min': '이겼을 때 피해 최소', 'win_dmg_max': '이겼을 때 피해 최대', 'lose_dmg_min': '졌을 때 피해 최소',
                       'lose_dmg_max': '졌을 때 피해 최대', 'dmg_cut_per_evasion': '회피 1당 피해 감소'}
CHEST_ROWS = [('monster_rate', '몬스터가 나옴', '%'), ('trap_rate', '함정', '%'), ('oxygen_rate', '산소 보충', '%'),
              ('money_rate', '돈', '%'), ('trap_damage_min', '함정 피해 최소', 'int'),
              ('trap_damage_max', '함정 피해 최대', 'int'), ('oxygen_amount', '산소 보충량', 'int'),
              ('money_min', '돈 최소', 'int'), ('money_max', '돈 최대', 'int'), ('monster_id', '상자 몬스터', 'ref')]
# 상자 굴림 구간(합이 99 미만이어야 함 — data/evt/evt_data.gd CHEST_RULES 머리말)
CHEST_RATE_KEYS = ('monster_rate', 'trap_rate', 'oxygen_rate', 'money_rate')
CHEST_RATE_LIMIT = 99
# (최소 키, 최대 키) 짝: 최소 ≤ 최대여야 함
RANGE_PAIRS = [('EvtData.CHEST_RULES.trap_damage_min', 'EvtData.CHEST_RULES.trap_damage_max', '함정 피해'),
               ('EvtData.CHEST_RULES.money_min', 'EvtData.CHEST_RULES.money_max', '상자 돈'),
               ('BtlData.RULES.crit_percent_min', 'BtlData.RULES.crit_percent_max', '치명타 배율'),
               ('HuntBagData.LOSS_PERCENT_MIN', 'HuntBagData.LOSS_PERCENT_MAX', '잃는 비율'),
               ('PoisonData.TICK_MIN', 'PoisonData.TICK_MAX', '독 피해'),
               ('ExpedData.RULES.item_count_min', 'ExpedData.RULES.item_count_max', '탐험 아이템 개수'),
               ('ExpedData.RULES.gold_min', 'ExpedData.RULES.gold_max', '탐험 골드'),
               ('ExpedData.COMBAT.win_min_percent', 'ExpedData.COMBAT.win_max_percent', '탐험 이길 확률'),
               ('ExpedData.COMBAT.win_dmg_min', 'ExpedData.COMBAT.win_dmg_max', '탐험 이겼을 때 피해'),
               ('ExpedData.COMBAT.lose_dmg_min', 'ExpedData.COMBAT.lose_dmg_max', '탐험 졌을 때 피해'),
               ('DigData.RULES.item_count_min', 'DigData.RULES.item_count_max', '발굴 아이템 개수'),
               ('DigData.RULES.gold_min', 'DigData.RULES.gold_max', '발굴 골드'),
               ('BtlData.RULES.crit_chance_min', 'BtlData.RULES.crit_chance_max', '치명타 확률')]


def monster_bases(data):
    """몬스터 키 → 행이 있는 상수 경로(BTL-01 BtlData.MONSTERS 또는 MON-01 MonData.MONSTERS)."""
    out = {k: 'BtlData.MONSTERS' for k in get(data, 'BtlData.MONSTERS')}
    out.update({k: 'MonData.MONSTERS' for k in get(data, 'MonData.MONSTERS')})
    return out


def build_tables(data):
    T = []
    group = ['']

    def add(t):
        t['group'] = group[0]
        T.append(t)

    def kv(id_, title, sys_id, desc, rows, status='임시값'):
        add({'id': id_, 'title': title, 'sys': sys_id, 'desc': desc, 'layout': 'kv', 'status': status,
             'rows': [{'key': k, 'label': lab, 'unit': u, 'path': p, 'value': get(data, p),
                       **({'status': st} if st else {})} for (k, lab, u, p, st) in rows]})

    def table(id_, title, sys_id, desc, cols, rows, status='임시값', **extra):
        """cols: [(key, label, unit)], rows: [(key, label, {col: path}, {추가 필드})] — 경로가 없는 칸은 비워 둔다."""
        add({'id': id_, 'title': title, 'sys': sys_id, 'desc': desc, 'layout': 'grid', 'status': status, **extra,
             'cols': [{'key': c, 'label': lab, 'unit': u} for c, lab, u in cols],
             'rows': [{'key': rk, 'label': lab, **(more or {}),
                       'cells': [{'col': c, 'path': cp[c], 'value': get(data, cp[c])} for c, _, _ in cols if c in cp]}
                      for rk, lab, cp, more in rows]})

    def grid(id_, title, sys_id, desc, base, cols, row_label=None, status='임시값'):
        src = get(data, base)
        table(id_, title, sys_id, desc, cols,
              [(rk, (rv.get(row_label) if row_label else rk) or rk, {c: f'{base}.{rk}.{c}' for c, _, _ in cols if c in rv}, None)
               for rk, rv in src.items()], status=status)

    items = get(data, 'InvData.ITEMS')
    iname = lambda k: items.get(k, {}).get('name', k)

    def mat_cols(rows_src):
        keys = []
        for r in rows_src:
            for k in r:
                if k not in keys:
                    keys.append(k)
        return keys

    # ── 전투·몬스터 ─────────────────────────────────────────────
    group[0] = '전투·몬스터'
    kv('player', '플레이어 능력치', 'BTL-01', '탐사에 나가는 플레이어의 레벨 1 전투 능력치. 레벨이 오르면 레벨 표의 성장치가 더해진다.',
       [(k, lab, u, f'BtlData.PLAYER.{k}', None) for k, lab, u in PLAYER_COLS])

    pm = get(data, 'MonData.PLANET_MONSTERS')
    species, boss, chest_of = pm['species'], pm['boss_id'], pm['chest_monsters']
    bases = monster_bases(data)
    exp, poison = get(data, 'LevelData.MONSTER_EXP'), get(data, 'PoisonData.POISON_RATES')
    order = list(species) + [boss] + [chest_of[s] for s in species]
    order += [k for k in bases if k not in order]
    tag = {s: f'등급 {i + 1}' for i, s in enumerate(species)}
    tag[boss] = '보스'
    tag.update({c: '상자 몬스터' for c in chest_of.values()})
    mrows = []
    for k in order:
        base = bases[k]
        rv = get(data, f'{base}.{k}')
        cp = {c: f'{base}.{k}.{c}' for c, _, _ in MON_COLS if c in rv}
        if k in exp:
            cp['exp'] = f'LevelData.MONSTER_EXP.{k}'
        if k in poison:
            cp['poison'] = f'PoisonData.POISON_RATES.{k}'
        mrows.append((k, f"{rv.get('name', k)} · {tag.get(k, '기타')}", cp, {'base': f'{base}.{k}', 'tag': tag.get(k, '')}))
    table('monsters', '몬스터 표', 'BTL-01·MON-01·LEVEL-01·POISON-01',
          '몬스터마다 능력치·기습·보상·경험치·독. 등급 1~5는 첫 행성 출현 순서(MON-01), 보스는 가장 먼 구역에서 나온다. '
          '상자 몬스터 줄은 같은 종인데 기습·민첩만 다르다(상자에서 튀어나올 때). 슬라임·늑대 줄은 BtlData, 나머지는 MonData에 있다.',
          MON_COLS + [('exp', '경험치', 'int'), ('poison', '독 확률', '%')], mrows)

    sp = pm['spawn_weights']
    table('mon_spawn', '몬스터 출현 가중치 — 거리별', 'MON-01',
          '도시에서 구역까지 거리(맨해튼)마다 다섯 종이 나올 가중치. 오른쪽 참고 계산이 실제 확률(가중치 ÷ 합)이다.',
          [(str(i), get(data, f'{bases[s]}.{s}').get('name', s), 'int') for i, s in enumerate(species)],
          [(d, f'거리 {d}', {str(i): f'MonData.PLANET_MONSTERS.spawn_weights.{d}.{i}' for i in range(len(w))}, None)
           for d, w in sp.items()], rowPct=True)
    table('pack_count', '함께 나오는 마리 수 — 거리별', 'BTL-02',
          '구역 거리마다 1·2·3마리가 함께 나올 가중치(최대 3마리 확정).',
          [('0', '1마리', 'int'), ('1', '2마리', 'int'), ('2', '3마리', 'int')],
          [(d, f'거리 {d}', {str(i): f'PackData.COUNT_WEIGHTS.{d}.{i}' for i in range(len(w))}, None)
           for d, w in get(data, 'PackData.COUNT_WEIGHTS').items()], rowPct=True)
    kv('mon_misc', '보스·상자 몬스터', 'MON-01·EVT-01', '보스는 가장 먼 구역 탐사를 시작할 때 이 확률로 나온다.',
       [('boss_rate', '보스 출현', '%', 'MonData.PLANET_MONSTERS.boss_rate', None),
        ('CHEST_AMBUSH_PERCENT', '상자 몬스터 기습', '%', 'EvtData.CHEST_AMBUSH_PERCENT', None)])
    grid('won_chests', '이겼을 때 상자', 'BTL-01·SHIP-01', '몬스터 표의 상자 종류마다 이겼을 때 나오는 아이템과 개수.',
         'BtlData.WON_CHESTS', [('item_id', '아이템', 'ref'), ('count', '개수', 'int')])
    kv('poison', '독', 'POISON-01', '독 확률은 몬스터 표 ‘독 확률’ 칸. 독에 걸리면 한 칸 움직일 때마다 최소~최대 피해, 해독초로 푼다.',
       [('TICK_MIN', '독 피해 최소', 'int', 'PoisonData.TICK_MIN', None),
        ('TICK_MAX', '독 피해 최대', 'int', 'PoisonData.TICK_MAX', None)])
    kv('battle_rules', '전투 규칙', 'BTL-01',
       '명중 = max(하한, 100 − max(0, 상대 회피 − 공격자 명중))%. 치명타 데미지 = 공격력 × 배율%(최소~최대에서 고르게, 내림). '
       '명중 차 D(공격자 명중 − 상대 회피)가 기준보다 크면 치명타 확률·배율이 오른다. '
       '기습 = 몬스터 기습 − (플레이어 민첩 − 몬스터 민첩)×감소(하한~상한). 도망 = 기본 + 민첩 차×값(하한~상한).',
       [(k, lab, u, f'BtlData.RULES.{k}', None) for k, lab, u in RULE_ROWS])

    # ── 레벨·성장 ───────────────────────────────────────────────
    group[0] = '레벨·성장'
    kv('level_rules', '플레이어 레벨', 'LEVEL-01', '시작 레벨만 확정. 레벨이 1 오를 때마다 최대 HP·공격력에 성장치를 더한다.',
       [('START_LEVEL', '시작 레벨', 'int', 'LevelData.START_LEVEL', '확정'),
        ('max_hp', '레벨당 최대 HP', 'int', 'LevelData.GROWTH_PER_LEVEL.max_hp', None),
        ('atk', '레벨당 공격력', 'int', 'LevelData.GROWTH_PER_LEVEL.atk', None)])
    etn = get(data, 'LevelData.EXP_TO_NEXT')
    table('level_exp', '플레이어 레벨별 표', 'LEVEL-01',
          f'다음 레벨까지 필요한 경험치. 최대 레벨 = {len(etn) + 1}(줄 수 + 1). 아래 참고 계산이 레벨마다 누적 경험치·능력치·필요한 사냥 수.',
          [('exp', '다음 레벨까지 경험치', 'int')],
          [(str(i), f'Lv {i + 1} → {i + 2}', {'exp': f'LevelData.EXP_TO_NEXT.{i}'}, None) for i in range(len(etn))],
          levelOf='player')
    kv('crew_growth', '동료 성장', 'EXPED-01', '동료 탐험에서 동료가 얻는 레벨. 최대 체력 = 기본 + 성장 × (Lv − 1). 잠정 Q6.',
       [('base_hp', '기본 최대 체력', 'int', 'ExpedData.CREW_GROWTH.base_stats.max_hp', None),
        ('growth_hp', '레벨당 최대 체력', 'int', 'ExpedData.CREW_GROWTH.growth.max_hp', None)])
    cetn = get(data, 'ExpedData.CREW_GROWTH.exp_to_next')
    table('crew_exp', '동료 레벨별 표', 'EXPED-01', f'동료 다음 레벨까지 필요한 경험치. 최대 레벨 {len(cetn) + 1}.',
          [('exp', '다음 레벨까지 경험치', 'int')],
          [(str(i), f'Lv {i + 1} → {i + 2}', {'exp': f'ExpedData.CREW_GROWTH.exp_to_next.{i}'}, None) for i in range(len(cetn))],
          levelOf='crew')
    kv('crew_capacity', '동료 자리', 'CREW-04', '자리 = min(최대, 기본 + floor((레벨 − 1) ÷ 간격)). 확정값(사용자 결정 2026-12-04).',
       [('BASE', '기본 자리', 'int', 'CrewCapacityData.BASE', None),
        ('STEP', '자리 +1 레벨 간격', 'int', 'CrewCapacityData.STEP', None),
        ('MAX', '최대 자리', 'int', 'CrewCapacityData.MAX', None)], status='확정')

    # ── 탐사·상자 ───────────────────────────────────────────────
    group[0] = '탐사·상자'
    kv('oxygen', '산소', 'OXY-01', '확정값(사용자 지시 2026-11-25). 바꾸면 OXY-01 명세를 개정한 뒤 반영한다.',
       [('MAX_OXYGEN', '최대 산소', 'int', 'OxyData.MAX_OXYGEN', None),
        ('MOVE_COST', '한 칸 이동 비용', 'int', 'OxyData.MOVE_COST', None)], status='확정')
    lv = get(data, 'OxyTankData.LEVELS')
    mk = mat_cols([r.get('items', {}) for r in lv])
    table('oxy_tank', '산소통 강화 단계', 'OXY-02', '단계를 올릴 때 드는 돈·재료와 오른 뒤 최대 산소. 0단계 최대 산소는 산소 표의 값.',
          [('max_oxygen', '오른 뒤 최대 산소', 'int'), ('money', '돈', 'int')] + [(k, iname(k), 'int') for k in mk],
          [(str(i), f'{i}단계 → {i + 1}단계', {'max_oxygen': f'OxyTankData.LEVELS.{i}.max_oxygen', 'money': f'OxyTankData.LEVELS.{i}.money',
                                               **{k: f'OxyTankData.LEVELS.{i}.items.{k}' for k in r.get('items', {})}}, None)
           for i, r in enumerate(lv)])
    kv('oxy_reserve', '마을 산소 탱크', 'OXY-02·OXY-03', '',
       [('CLEAR_TARGET_LEVEL', '첫 구역을 한 번에 여는 산소통 단계', 'int', 'OxyTankData.CLEAR_TARGET_LEVEL', None),
        ('REGEN_SECONDS', '탱크 산소 1 차는 시간(초)', 'int', 'OxyReserveData.REGEN_SECONDS', None),
        ('INN_TANK_CAPACITY', '여관 탱크 최대', 'int', 'OxyReserveData.INN_TANK_CAPACITY', None)]
       + [(f'ship_{k}', f'우주선 탱크 최대 ({k})', 'int', f'OxyReserveData.SHIP_TANK_CAPACITY.{k}', None)
          for k in get(data, 'OxyReserveData.SHIP_TANK_CAPACITY')])
    kv('chest_open', '상자 열기 굴림', 'EVT-01',
       '상자를 열 때 굴림 1번을 몬스터 → 함정 → 산소 → 돈 → 아이템 순서로 나눈다. 아이템 = 100 − 앞의 넷(넷의 합은 99 미만). '
       '함정 피해와 돈 금액은 둘째 굴림으로 최소~최대.',
       [(k, lab, u, f'EvtData.CHEST_RULES.{k}', None) for k, lab, u in CHEST_ROWS])
    cells = get(data, 'EvtData.CELL_CONTENTS')
    cnt = {}
    for c in cells.values():
        k = c['kind'] + (':' + c['monster_id'] if c['kind'] == 'monster' else '')
        cnt[k] = cnt.get(k, 0) + 1
    add({'id': 'spawn', 'title': '첫 맵 칸 배치 — 센 값', 'sys': 'EVT-01', 'layout': 'count', 'status': '잠정',
         'desc': f'첫 맵은 확률이 아니라 고정 배치표(잠정 Q1)다. 맵 {len(cells)}칸(시작 칸 제외)에 무엇이 몇 칸 있는지. '
                 '여기서는 바꿀 수 없다 — 확률로 바꾸려면 EVT-01 명세 개정이 필요하다. 그 뒤 구역의 몬스터는 위 출현 가중치를 따른다.',
         'rows': [{'key': k, 'label': lab, 'count': n} for k, n in sorted(cnt.items())
                  for lab in [('몬스터 ' + get(data, bases.get(k.split(':')[1], 'BtlData.MONSTERS') + '.' + k.split(':')[1]).get('name', k))
                              if k.startswith('monster:') else {'chest': '상자', 'empty': '빈 칸'}.get(k, k)]]})

    # ── 장비·아이템·돈 ──────────────────────────────────────────
    group[0] = '장비·아이템·돈'
    eq = get(data, 'EquipData.EQUIPMENT')
    snames = get(data, 'EquipData.SLOT_NAMES')
    stn = get(data, 'EquipData.STAT_NAMES')
    table('equipment', '장비 능력치', 'EQUIP-01',
          '장비마다 더하는 능력치(빈 칸 = 0, 빈 칸에 새 능력치를 넣는 것은 명세 개정). 이름·가격은 아이템 값 표.',
          [('slot', '부위', 'ref')] + [(s, stn.get(s, s), '%' if s in ('accuracy', 'evasion', 'crit_rate', 'double_rate') else 'int')
                                      for s in get(data, 'EquipData.STAT_ORDER')],
          [(k, f"{iname(k)} · {snames.get(v['slot'], v['slot'])}",
            {'slot': f'EquipData.EQUIPMENT.{k}.slot', **{s: f'EquipData.EQUIPMENT.{k}.stats.{s}' for s in v['stats']}}, None)
           for k, v in eq.items()])
    grid('items', '아이템 값', 'INV-01', '마을에서 팔 때는 가격 × 판매 비율(내림).',
         'InvData.ITEMS', [('name', '이름', 'text'), ('price', '가격', 'int')])
    grid('appraise', '감정 결과', 'TOWN-01', '보물감정사가 미확인 아이템 하나를 감정하면 정해진 결과 아이템이 개수만큼 나온다.',
         'TownData.APPRAISE_TABLE', [('item_id', '결과 아이템', 'ref'), ('count', '개수', 'int')])
    kv('economy', '돈·가방·다이아', 'INV-01·INV-02·TOWN-01·GEM-01',
       '시작 돈, 감정 수수료, 판매 비율. 탐사를 포기하면 잃을지 한 번 판정하고, 걸리면 줄(아이템 종류·돈)마다 잃을지 판정해 '
       '걸린 줄에서 최소~최대 비율(올림)만큼 잃는다. 실패(패배)는 모두 잃는다.',
       [('START_MONEY', '시작 돈', 'int', 'InvData.START_MONEY', None),
        ('APPRAISE_FEE', '감정 수수료', 'int', 'TownData.APPRAISE_FEE', None),
        ('SELL_RATIO', '판매 비율', 'float', 'TownData.SELL_RATIO', None),
        ('ABANDON_LOSS_RATE', '포기 시 잃을지 판정', '%', 'HuntBagData.ABANDON_LOSS_RATE', None),
        ('LINE_LOSS_RATE', '줄마다 잃을 확률', '%', 'HuntBagData.LINE_LOSS_RATE', None),
        ('LOSS_PERCENT_MIN', '잃는 비율 최소', '%', 'HuntBagData.LOSS_PERCENT_MIN', None),
        ('LOSS_PERCENT_MAX', '잃는 비율 최대', '%', 'HuntBagData.LOSS_PERCENT_MAX', None),
        ('START_GEMS', '시작 다이아', 'int', 'GemData.START_GEMS', None),
        ('MAX_GEMS', '다이아 최대', 'int', 'GemData.MAX_GEMS', None)])

    # ── 마을 시설 ───────────────────────────────────────────────
    group[0] = '마을 시설'
    rec = [r for r in get(data, 'CraftData.RECIPES') if r.get('kind') == 'make']
    idx = {id(r): i for i, r in enumerate(get(data, 'CraftData.RECIPES'))}
    mk = mat_cols([r.get('items', {}) for r in rec])
    table('craft', '제련소 제작', 'CRAFT-01', '합금을 만들 때 드는 돈·재료와 나오는 개수. 산소통 강화 비용은 산소통 강화 단계 표.',
          [('money', '돈', 'int')] + [(k, iname(k), 'int') for k in mk] + [('output_count', '만드는 개수', 'int')],
          [(r['id'], r.get('name', r['id']), {'money': f'CraftData.RECIPES.{idx[id(r)]}.money',
                                               'output_count': f'CraftData.RECIPES.{idx[id(r)]}.output_count',
                                               **{k: f'CraftData.RECIPES.{idx[id(r)]}.items.{k}' for k in r.get('items', {})}}, None)
           for r in rec])
    ships = get(data, 'ShipData.SHIPS')
    kv('ship', '우주선', 'SHIP-01', '건조비와 탑승 정원.',
       [x for k, s in ships.items() for x in [(f'{k}_cost', f"{s['name']} 건조비", 'int', f'ShipData.SHIPS.{k}.build_cost', None),
                                               (f'{k}_cap', f"{s['name']} 탑승 정원", 'int', f'ShipData.SHIPS.{k}.capacity', None)]])
    parts = get(data, 'ShipData.PARTS')
    mk = mat_cols([p.get('materials', {}) for p in parts.values()])
    table('ship_parts', '우주선 부품', 'SHIP-01', '부품마다 제작비와 재료. 재료 종류를 바꾸는 것은 명세 개정(요구 성질 확정).',
          [('cost', '제작비', 'int')] + [(k, iname(k), 'int') for k in mk],
          [(k, p['name'], {'cost': f'ShipData.PARTS.{k}.cost', **{m: f'ShipData.PARTS.{k}.materials.{m}' for m in p.get('materials', {})}}, None)
           for k, p in parts.items()])
    tv = get(data, 'TavernData.FIRST_TAVERN')
    kv('tavern', '여관 술집 고용', 'CREW-03', '칸 수·교체 주기·등급별 기본 고용비·계약 기간은 확정.',
       [('max_slots', '손님 칸 수', 'int', 'TavernData.FIRST_TAVERN.max_slots', '확정'),
        ('refresh_sec', '손님 교체 주기(초)', 'int', 'TavernData.FIRST_TAVERN.refresh_sec', '확정'),
        ('contract_sec', '계약 기간(초)', 'int', 'TavernData.FIRST_TAVERN.contract_sec', '확정')]
       + [(f'hire_{g}', f'{g}등급 기본 고용비', 'int', f'TavernData.FIRST_TAVERN.hire_cost_base_by_grade.{g}', '확정')
          for g in tv['hire_cost_base_by_grade']])

    # ── 동료 탐험·발굴 ─────────────────────────────────────────
    group[0] = '동료 탐험·발굴'
    for pre, cid, sys_id, ttl, extra in [
            ('ExpedData.RULES', 'exped', 'EXPED-01', '동료 탐험',
             [('event_interval_sec', '사건 간격(초)', 'int'), ('max_parties', '동시 탐험대 수', 'int'), ('log_keep', '일지 보관 수', 'int'),
              ('revive_sec_per_gem', '부활: 다이아 1개당 탐험 초', 'int'), ('revive_min_gems', '최소 부활 다이아', 'int')]),
            ('DigData.RULES', 'dig', 'DIG-01', '발굴 탐사',
             [('duration_sec', '한 번 걸리는 시간(초)', 'int'), ('events_per_run', '한 번에 사건 수', 'int'),
              ('encounter_win_percent', '조우 몬스터를 물리칠 확률', '%')])]:
        r = get(data, pre)
        kv(cid, ttl + ' 규칙', sys_id, '사건은 종류 가중치로 고르고(아이템·골드·조우·없음), 아이템 개수·골드는 최소~최대.',
           [(k, lab, u, f'{pre}.{k}', '확정' if k == 'revive_sec_per_gem' else None) for k, lab, u in extra]
           + [(f'w_{k}', f'사건 가중치: {dict(item="아이템", gold="골드", encounter="조우", nothing="없음").get(k, k)}', 'int',
               f'{pre}.event_weights.{k}', None) for k in r['event_weights']]
           + [(k, lab, 'int', f'{pre}.{k}', None) for k, lab in [('item_count_min', '아이템 개수 최소'), ('item_count_max', '아이템 개수 최대'),
                                                                 ('gold_min', '골드 최소'), ('gold_max', '골드 최대')]]
           + [(f'loot_{i}', f"찾는 아이템 가중치: {iname(l['item_id'])}", 'int', f'{pre}.loot.{i}.weight', None)
              for i, l in enumerate(r['loot'])])
    kv('exped_combat', '동료 탐험 전투 식', 'EXPED-01', '이길 확률 = 기본 + 전투 횟수·공격력·명중 보정(하한~상한). 이기거나 지면 피해 최소~최대. 잠정 Q27.',
       [(k, EXPED_COMBAT_LABELS.get(k, k), '%' if k.endswith('percent') else 'int', f'ExpedData.COMBAT.{k}', None)
        for k in get(data, 'ExpedData.COMBAT')])
    return T


def all_paths(tables):
    out = {}
    for t in tables:
        for r in t.get('rows', []):
            if 'path' in r:
                out[r['path']] = (r['unit'], r.get('status', t['status']))
            for c in r.get('cells', []):
                unit = next(x['unit'] for x in t['cols'] if x['key'] == c['col'])
                out[c['path']] = (unit, t['status'])
    return out


def all_pairs(data):
    """(최소 경로, 최대 경로, 이름) — 고정 짝 + 몬스터마다 돈 짝."""
    return RANGE_PAIRS + [(f'{b}.{mk}.money_min', f'{b}.{mk}.money_max', f'{mk} 돈')
                          for mk, b in monster_bases(data).items()]


TUNE_UNITS = ('int', '%', 'float')
TUNE_FILE = os.path.join('data', 'tune', 'tune_table.gd')


def gd_str(v):
    return json.dumps(v, ensure_ascii=False)


def tune_table_text(tables, data):
    """TUNE-01 대상 목록(data/tune/tune_table.gd) 글. 단위 int·%·float 칸만 줄이 되고 ref·text 칸은 FIXED_PATHS."""
    out = ['## TUNE-01 개발용 수치 조정 패널의 대상 목록 — tools/balance/balance.py tune 이 만든 생성 파일. 손으로 고치지 않는다.',
           '## 표·줄 순서와 이름·단위·상태는 수치표(build_tables)와 같다. check가 data/*.gd와 어긋나면 실패한다.',
           'class_name TuneTable', 'extends RefCounted', '',
           '## [{"id", "title", "rows": [{"path", "label", "unit", "status"}]}] — 단위 int·%·float 칸만.',
           'const TABLES: Array = [']
    fixed = []
    names = set()
    for t in tables:
        rows = []
        for r in t.get('rows', []):
            if 'path' in r:
                rows.append((r['path'], r['label'], r['unit'], r.get('status', t['status'])))
            for c in r.get('cells', []):
                col = next(x for x in t['cols'] if x['key'] == c['col'])
                rows.append((c['path'], f"{r['label']} · {col['label']}", col['unit'], t['status']))
        keep = [x for x in rows if x[2] in TUNE_UNITS]
        fixed += [x[0] for x in rows if x[2] not in TUNE_UNITS]
        if not keep:
            continue
        out.append('\t{"id": %s, "title": %s, "rows": [' % (gd_str(t['id']), gd_str(t['title'])))
        for p, lab, u, st in keep:
            names.add('.'.join(p.split('.')[:2]))
            out.append('\t\t{"path": %s, "label": %s, "unit": %s, "status": %s},' % (gd_str(p), gd_str(lab), gd_str(u), gd_str(st)))
        out.append('\t]},')
    out.append(']')
    out += ['', '## 단위 ref·text 칸(바꿀 수 없는 칸).', 'const FIXED_PATHS: Array[String] = [']
    out += ['\t%s,' % gd_str(p) for p in fixed]
    out += [']', '', '## [최소 경로, 최대 경로, 이름] — 바꾼 뒤 최소 ≤ 최대.', 'const RANGE_PAIRS: Array = [']
    out += ['\t[%s, %s, %s],' % (gd_str(a), gd_str(b), gd_str(lab)) for a, b, lab in all_pairs(data)]
    out += [']', '', '## 상자 굴림 네 확률 경로. 바꾼 뒤 합 < CHEST_RATE_LIMIT.', 'const CHEST_RATE_PATHS: Array[String] = [']
    out += ['\t%s,' % gd_str(f'EvtData.CHEST_RULES.{k}') for k in CHEST_RATE_KEYS]
    out += [']', 'const CHEST_RATE_LIMIT: int = %d' % CHEST_RATE_LIMIT, '', '',
            '## {상수 이름: 원래 상수} — 대상 줄이 든 상수.', 'static func sources() -> Dictionary:', '\treturn {']
    out += ['\t\t%s: %s,' % (gd_str(n), n) for n in sorted(names)]
    out += ['\t}', '']
    return '\n'.join(out)


def check_value(unit, v):
    if unit == 'ref':
        return '다른 표의 키라 도감에서 못 바꿈'
    if unit == 'text':
        return None if isinstance(v, str) and v.strip() and '"' not in v and '\n' not in v else '글자가 비었거나 " 가 들어 있음'
    if unit == 'float':
        return None if isinstance(v, (int, float)) and not isinstance(v, bool) and v >= 0 else '0 이상 수가 아님'
    if not isinstance(v, int) or isinstance(v, bool):
        return '정수가 아님'
    if unit == '%' and not 0 <= v <= 100:
        return '0~100 밖'
    if unit == 'int' and v < 0:
        return '0보다 작음'
    return None


def gd_literal(unit, v):
    if unit == 'text':
        return '"' + v + '"'
    if unit == 'float':
        return repr(float(v))
    return str(int(v))


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else 'dump'
    if cmd == 'apply':
        changes = json.load(open(sys.argv[2], encoding='utf-8'))
        root = os.path.abspath(sys.argv[3] if len(sys.argv) > 3 else '.')
    else:
        root = os.path.abspath(sys.argv[2] if len(sys.argv) > 2 else '.')
    data, spans, skipped = load_all(root)
    try:
        tables = build_tables(data)
    except Stale as e:
        # 데이터 상수 이름·모양이 바뀌었는데 build_tables()가 옛 이름을 가리킨다 → 표 정의를 고친다.
        print(f'STALE 표 정의가 data/*.gd와 맞지 않음: {e}')
        if skipped:
            print('읽지 못해 건너뛴 상수: ' + ' '.join(skipped))
        sys.exit(1)
    paths = all_paths(tables)
    if cmd == 'check':
        miss = [p for p in paths if p not in spans]
        if miss:
            print('MISSING ' + ' '.join(miss))
            sys.exit(1)
        fp = os.path.join(root, TUNE_FILE)
        now = open(fp, encoding='utf-8').read().replace('\r\n', '\n') if os.path.exists(fp) else ''
        if now != tune_table_text(tables, data):
            print(f'STALE {TUNE_FILE} 이(가) 지금 수치표와 다름 — python3 tools/balance/balance.py tune 으로 다시 만든다')
            sys.exit(1)
        print('OK')
        sys.exit(0)
    if cmd == 'tune':
        fp = os.path.join(root, TUNE_FILE)
        os.makedirs(os.path.dirname(fp), exist_ok=True)
        open(fp, 'w', encoding='utf-8', newline='\n').write(tune_table_text(tables, data))
        print(fp)
        return
    if cmd == 'dump':
        out = sys.argv[3] if len(sys.argv) > 3 else os.path.join(root, 'build', 'balance', 'balance.json')
        os.makedirs(os.path.dirname(out), exist_ok=True)
        commit = subprocess.check_output(['git', '-C', root, 'rev-parse', '--short', 'HEAD']).decode().strip()
        doc = {'commit': commit, 'updatedAt': int(time.time() * 1000), 'tables': tables,
               'files': sorted({os.path.relpath(f, root) for (f, _, _) in spans.values()})}
        json.dump(doc, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
        print(out)
        return
    if cmd == 'apply':
        errs, edits = [], {}
        for ch in changes:
            p, v = ch['path'], ch['value']
            if p not in paths:
                errs.append(f'{p}: 수치표에 없는 경로')
                continue
            unit, st = paths[p]
            e = check_value(unit, v)
            if e:
                errs.append(f'{p}: {e}')
                continue
            f, a, b = spans[p]
            edits.setdefault(f, []).append((a, b, gd_literal(unit, v), p, st))
        # 상자 굴림 네 확률의 합(테스트 굴림 0.99가 늘 아이템): 바꾼 뒤 값으로 검사
        new = {ch['path']: ch['value'] for ch in changes}

        def after(p):
            return new.get(p, get(data, p))

        pairs = all_pairs(data)

        s4 = sum(after(f'EvtData.CHEST_RULES.{k}') for k in CHEST_RATE_KEYS)
        if s4 >= CHEST_RATE_LIMIT:
            errs.append(f'상자 굴림 몬스터+함정+산소+돈 = {s4} ({CHEST_RATE_LIMIT} 미만이어야 함)')
        for lo_p, hi_p, label in pairs:
            lo, hi = after(lo_p), after(hi_p)
            if lo > hi:
                errs.append(f'{label}: 최소 {lo} > 최대 {hi}')
        if errs:
            print('REJECTED\n' + '\n'.join(errs))
            sys.exit(1)
        for f, es in edits.items():
            s = open(f, encoding='utf-8').read()
            for a, b, lit, p, st in sorted(es, reverse=True):
                s = s[:a] + lit + s[b:]
            open(f, 'w', encoding='utf-8', newline='\n').write(s)
        for f, es in edits.items():
            for a, b, lit, p, st in es:
                print(f'APPLIED {p} = {lit}' + ('  (확정값 — 명세 개정 필요)' if st == '확정' else ''))
        return
    print('알 수 없는 명령: ' + cmd)
    sys.exit(2)


if __name__ == '__main__':
    main()
