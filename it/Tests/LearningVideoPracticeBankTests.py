"""Cross-check the packaged questions independently of the content compiler."""

import ipaddress
import json
from math import sqrt
from pathlib import Path
import re
from statistics import pstdev
import sys

root = Path(__file__).resolve().parents[1]
filename = Path(sys.argv[1]) if len(sys.argv) > 1 else root / 'Quiz/LearningVideoPracticeBank.json'
pools = json.loads(filename.read_text())
verified = set()


def check(q, expected):
    answer = q['choices'][q['correctAnswerIndex']]
    assert answer == str(expected), (q['question'], answer, expected)
    verified.add(q['id'])


def questions(*topics):
    for topic in topics:
        for group in pools[topic]:
            yield from group


assert len(pools) == 115
for exam in ['', '-fe']:
    path = root / f'Tests/Fixtures/learning-videos{exam}-access-manifest.json'
    for topic in json.loads(path.read_text())['topics']:
        if topic['id'] not in pools:
            # Added lessons without a reviewed pool use their video question alone.
            continue
        items = list(questions(topic['id']))
        assert len(items) == len({item['question'] for item in items}) == 29
        assert len(topic['shorts']) == 3 and topic['main']
        for q in items:
            assert len(q['choices']) == len(set(q['choices'])) == 4 and 0 <= q['correctAnswerIndex'] < 4
            assert all(s.strip() for s in [q['question'], q['explanation'], *q['choices']])
            assert 'None' not in q['question']
            if all(c.endswith('％') for c in q['choices']):
                assert all(0 <= float(c[:-1]) <= 100 for c in q['choices'])

for q in questions('subnet', 'fe_cidr'):
    text = q['question']
    ip = re.match(r'[0-9.]+/\d+', text)
    if ip:
        network = ipaddress.ip_interface(ip.group()).network
        check(q, network.broadcast_address if 'ブロードキャスト' in text else network.network_address)
    else:
        prefix = int(re.findall(r'/(\d+)', text)[-1])
        network = ipaddress.ip_network(f'192.168.1.0/{prefix}')
        if '端末' in text:
            check(q, f'{len(list(network.hosts()))}個')
        elif 'マスク' in text:
            check(q, network.netmask)
        elif 'ホスト部' in text:
            check(q, f'{int(network.hostmask).bit_length()}ビット')
        else:
            check(q, f'{len(list(network.supernet(new_prefix=24).subnets(new_prefix=prefix)))}個')

for q in questions('fe_radix'):
    number = re.search(r'(\d+)進数の([0-9A-F]+)を(\d+)進数', q['question'])
    src, value, dst = number.groups()
    result = int(value, int(src))
    for index, choice in enumerate(q['choices']):
        assert (int(choice, int(dst)) == result) == (index == q['correctAnswerIndex'])
    verified.add(q['id'])

for q in questions('logic', 'fe_bitmask'):
    text = q['question']
    bits = re.findall('[01]{4}', text)
    a = bits[0]
    if 'NOT' in text:
        answer = a.translate(str.maketrans('01', '10'))
    elif '下位' in text:
        answer = '00' + a[2:]
    else:
        op = (min if 'AND' in text else (lambda x, y: str(int(x != y))) if 'XOR' in text else max)
        answer = ''.join(op(x, y) for x, y in zip(a, bits[1]))
        if text.startswith('('):
            answer = answer[:2] + '11'
    check(q, answer)

for q in questions('fe_lp'):
    if q['question'].startswith('x、yは非負。'):
        u, v = map(int, re.findall(r'≦(\d+)', q['question']))
        candidates = [3*x+2*y for x in range(20) for y in range(20) if x+y <= u and 2*x+y <= v]
        check(q, max(candidates))

for q in questions('fe_stats'):
    text = q['question']
    if text.startswith('母集団'):
        check(q, int(pstdev([int(s) for s in re.findall(r'\d+', text)[:2]])))

for q in questions('fe_eoq'):
    text = q['question']
    if text.startswith('年間需要'):
        demand, cost, holding = map(int, re.search(r'年間需要(\d+)個、発注費1回(\d+)円、年間保管費1個(\d+)円', text).groups())
        check(q, f'{int(sqrt(2*demand*cost/holding))}個')

for q in questions('fe_automaton'):
    text = q['question']
    start, seq = re.search('初期状態は(\\d).*入力([01]+)の後', text).groups()
    state = int(start)
    for bit in seq:
        if '入力に関係なく' in text:
            state += 1
        elif bit == '1':
            state += -1 if '1で1戻り' in text else 1 if '1で1進み' in text else 0
        elif '0で初期状態' in text:
            state = int(start)
        elif '0で1戻る' in text:
            state -= 1
        elif '0で1進み' in text:
            state += 1
        state %= 4
    check(q, state)

for q in questions('fe_errdetect'):
    text = q['question']
    if 'パリティ' in text:
        word = re.search(r'[01]{8}', text).group()
        answers = [s for s in q['choices'] if s.startswith(word) and s.count('1') % 2 == int('奇数' in text)]
        assert len(answers) == 1
        check(q, answers[0])

for q in questions('fe_rpn'):
    if '逆ポーランド' in q['question']:
        stack = []
        for token in re.search('「(.+)」', q['question']).group(1).split():
            if token.isnumeric():
                stack.append(int(token))
            else:
                b, a = stack.pop(), stack.pop()
                stack.append({'+': a+b, '−': a-b, '×': a*b, '÷': a//b}[token])
        check(q, stack[0])

print(f'PASS: 115 video topics, 3335 additions, {len(verified)} independently recalculated answers')
