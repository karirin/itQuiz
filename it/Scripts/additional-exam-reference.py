"""Independent executable reference calculations for original quiz exercises."""
import ipaddress
import sqlite3
from fractions import Fraction


def build_reference():
    db = sqlite3.connect(':memory:')
    def scalar(sql):
        return db.execute(sql).fetchone()[0]
    def table(values):
        db.executescript('DROP TABLE IF EXISTS T; CREATE TABLE T(x INTEGER);')
        db.executemany('INSERT INTO T VALUES (?)', [(v,) for v in values])
    def joined(sql):
        return '、'.join(format(row[0], 'g') for row in db.execute(sql))
    table([10, None, 20])
    counts = db.execute('SELECT COUNT(*), COUNT(x), AVG(x) FROM T').fetchone()
    ref = {'dbSQL.001': f'{counts[0]}と{counts[1]}', 'dbSQL.002': format(counts[2], 'g')}
    table([1, 1, 2, None]); ref['dbSQL.011'] = str(scalar('SELECT COUNT(DISTINCT x) FROM T'))
    table([]); ref['dbSQL.012'] = str(scalar('SELECT COUNT(*) FROM T'))
    ref['dbSQL.013'] = 'NULL' if scalar('SELECT SUM(x) FROM T') is None else 'unexpected'
    ref['dbSQL.018'] = str(scalar('SELECT COALESCE(NULL,NULL,5,8)'))
    ref['dbSQL.019'] = 'NULL' if scalar('SELECT NULLIF(7,7)') is None else 'unexpected'
    ref['dbSQL.020'] = str(scalar('SELECT NULLIF(7,9)'))
    ref['dbSQL.021'] = scalar("SELECT CASE WHEN 85>=80 THEN 'A' WHEN 85>=60 THEN 'B' ELSE 'C' END")
    table([1, 2, None]); ref['dbSQL.026'] = str(scalar('SELECT COUNT(*) FROM T WHERE x NOT IN (1,NULL)'))+'行'
    db.executescript('CREATE TABLE C(id TEXT); INSERT INTO C VALUES (\'A\'),(\'B\'); CREATE TABLE O(id INTEGER PRIMARY KEY, cid TEXT); INSERT INTO O VALUES (1,\'A\'),(2,\'A\');')
    ref['dbSQL.030'] = str(scalar('SELECT COUNT(*) FROM C LEFT JOIN O ON C.id=O.cid'))+'行'
    ref['dbSQL.031'] = str(scalar("SELECT COUNT(*) FROM C LEFT JOIN O ON C.id=O.cid WHERE C.id='B'"))
    ref['dbSQL.032'] = str(scalar("SELECT COUNT(O.id) FROM C LEFT JOIN O ON C.id=O.cid WHERE C.id='B'"))
    table([1, None, None]); ref['dbSQL.042'] = str(scalar('SELECT COUNT(*) FROM (SELECT x FROM T GROUP BY x)'))+'個'
    table([10, None, 20]); ref['dbSQL.043'] = format(scalar('SELECT AVG(COALESCE(x,0)) FROM T'),'g'); ref['dbSQL.044'] = str(scalar('SELECT SUM(x) FROM T'))
    table([100, 200, 300]); ref['dbSQL.045'] = str(scalar('SELECT SUM(CASE WHEN x>=200 THEN 1 ELSE 0 END) FROM T'))
    ref['dbSQL.047'] = str(scalar('SELECT COUNT(*) FROM (SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 2 UNION ALL SELECT 3)'))+'行'
    table([100, 100, 90]); ref['dbSQL.055'] = joined('SELECT RANK() OVER (ORDER BY x DESC) FROM T ORDER BY x DESC'); ref['dbSQL.056'] = joined('SELECT DENSE_RANK() OVER (ORDER BY x DESC) FROM T ORDER BY x DESC')
    table([10, 20, 30]); ref['dbSQL.061'] = joined('SELECT SUM(x) OVER (ORDER BY rowid ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) FROM T ORDER BY rowid'); ref['dbSQL.062'] = joined('SELECT AVG(x) OVER (ORDER BY rowid ROWS BETWEEN 1 PRECEDING AND CURRENT ROW) FROM T ORDER BY rowid')
    table([1, 2, 3]); ref['dbSQL.085'] = str(scalar('SELECT x FROM T WHERE x>(SELECT AVG(x) FROM T)')); ref['dbSQL.088'] = str(scalar('SELECT SUM(CASE WHEN x<3 THEN x ELSE 0 END) FROM T'))
    table([2, 2, 4]); ref['dbSQL.086'] = str(scalar('SELECT SUM(DISTINCT x) FROM T'))
    table([None, None]); c = db.execute('SELECT COUNT(x), COUNT(*) FROM T').fetchone(); ref['dbSQL.087'] = f'{c[0]}と{c[1]}'
    table([100, 200, 200]); ref['dbSQL.089'] = str(scalar('SELECT COUNT(*) FROM (SELECT DISTINCT x FROM T WHERE x>=200)'))+'行'
    n = lambda value: f'{value:,}'
    ref.update({
        'sgPractice.062': f'{17-9}時間', 'sgPractice.063': '2時間以下',
        'sgPractice.064': f'{150-120}分', 'sgPractice.065': f'{(720-3.6)/720*100:g}％',
        'sgPractice.068': f'{43200*0.001:g}分', 'sgPractice.081': f'{500*0.2:g}万円',
        'sgPractice.082': f'{60-15-30}万円', 'sgPractice.083': str(4*3),
        'sgPractice.085': f'{200*0.1:g}万円',
        'sgPractice.087': f'{64/80*100:g}％', 'sgPractice.088': f'{8/40*100:g}％',
        'sgPractice.089': f'{15/20*100:g}％', 'sgPractice.090': f'{88/100*100:g}％',
        'scTechnology.087': f'{16*8}ビット', 'scTechnology.088': f'{10**8//10**6}倍',
        'scManagement.032': f'{50/200*100:g}％', 'scManagement.033': f'{30/40*100:g}％',
        'nwBasic.002': str(ipaddress.ip_interface('192.0.2.130/26').network.network_address),
        'nwBasic.003': str(ipaddress.ip_network('192.0.2.0/27').num_addresses-2),
        'nwBasic.030': f'{1500-20-20}バイト',
        'nwBasic.080': str(ipaddress.ip_interface('192.0.2.200/27').network.network_address),
        'nwBasic.081': str(ipaddress.ip_network('192.0.2.0/25').num_addresses-2),
        'nwBasic.082': str(ipaddress.ip_network('192.0.2.0/30').num_addresses-2),
        'nwBasic.083': str(len(list(ipaddress.ip_network('192.0.2.0/31').hosts()))),
        'nwBasic.084': str(ipaddress.ip_network('198.51.100.64/26').broadcast_address),
        'nwBasic.085': str(len(list(ipaddress.ip_network('192.0.2.0/24').subnets(new_prefix=26)))),
        'nwBasic.086': '/'+str(ipaddress.ip_network('0.0.0.0/255.255.255.224').prefixlen),
        'nwBasic.087': f'{32-26}ビット', 'nwBasic.088': str(ipaddress.ip_network('192.0.2.0/23',strict=False).num_addresses-2),
        'nwBasic.089': n(2**(64-48)), 'nwBasic.090': f'{128-64}ビット',
        'nwBasic.098': f'{1500-20-8}バイト',
        'nwDesign.009': str(list(ipaddress.collapse_addresses(ipaddress.ip_network(f'10.20.{i}.0/24') for i in range(8,12)))[0]),
        'nwDesign.012': '/'+str(32-(50+2).bit_length()), 'nwDesign.013': '/'+str(32-(120+2).bit_length()),
        'nwDesign.014': '/'+str(32-(25+2).bit_length()), 'nwDesign.015': str(list(ipaddress.ip_network('10.30.0.0/24').subnets(new_prefix=26))[-1]),
        'nwDesign.016': str(list(ipaddress.collapse_addresses(ipaddress.ip_network(f'10.0.{i}.0/24') for i in range(12,16)))[0]),
        'nwDesign.017': str(list(ipaddress.collapse_addresses(ipaddress.ip_network(f'172.16.{i}.0/24') for i in range(16,24)))[0]),
        'nwDesign.064': f'{48/10:g}対1', 'nwDesign.066': f'{1500+50}バイト', 'nwDesign.067': f'{1500-60}バイト',
        'nwDesign.072': f'{0.99*0.99*100:g}％', 'nwDesign.073': f'{(1-0.01*0.01)*100:g}％',
        'nwDesign.077': f'{64000*0.02/8:g}バイト', 'nwDesign.078': f'{(160+40)*50*8/1000:g}kbit/s',
        'nwDesign.079': f'{100*80000/10**6:g}Mbit/s', 'nwDesign.080': f'{100*0.05:g}件',
        'nwDesign.093': f'{30*12}W', 'nwDesign.094': f'{500/250:g}時間',
        'nwOperations.008': f'{100*10**6*8//(20*10**6)}秒',
        'nwOperations.057': f'{250*10**6*8//(100*10**6)}秒',
        'nwOperations.058': f'約{round(2**20*8/0.05/10**6)}Mbit/s',
        'nwOperations.059': f'{10**9*0.08/8/10**6:g}MB',
        'nwOperations.060': f'{1500*8/10**6*1000:g}ms',
        'nwOperations.061': f'{n(100*10**6//(1000*8))}個/秒',
        'nwOperations.062': f'約{n(round(100*10**6/(84*8)))}フレーム/秒',
        'nwOperations.063': f'{(10000-9950)/10000*100:g}％',
        'nwOperations.064': f'{100000*8/(80*10**6)*1000:g}ms',
        'nwOperations.065': f'約{2**32*8/10**9:.1f}秒',
        'nwOperations.067': f'{75000000*8/60/10**6:g}Mbit/s',
        'nwOperations.068': f'{80/100*100:g}％', 'nwOperations.070': f'{100/10:g}Mbit/s',
        'nwOperations.071': f'{900/(900+100)*100:g}％', 'nwOperations.072': f'{(15+30+45)/3:g}分',
        'nwOperations.073': f'{100/200000*1000:g}ms', 'nwOperations.074': f'{4*5}ms',
        'nwOperations.075': f'{min(100,1000,20)}Mbit/s',
        'nwOperations.076': f'約{64*1024*8/0.1/10**6:.2f}Mbit/s',
        'nwOperations.077': f'{300-180}秒', 'nwSecurity.087': f'{9/900*100:g}％', 'nwSecurity.088': f'{90/100*100:g}％',
        'dbBasic.038': f'{2*2}行', 'dbBasic.046': str(3*4), 'dbBasic.071': f'{2**2}通り', 'dbBasic.073': f'{3+2}行',
        'dbOperations.081': f'{100*1000//100}秒', 'dbOperations.082': f'{20*30}GB',
        'dbOperations.083': f'{(1000-700)//10}日', 'dbOperations.084': f'{35+15+10}分',
        'dbOperations.085': f'{40-0}分', 'dbOperations.086': f'{900/1000*100:g}％',
        'dbOperations.087': f'{4*500}ms', 'dbOperations.088': f'{3-0}分',
        'dbOperations.089': f'{200*1000000//1000000}MB', 'dbOperations.090': f'{50*7}GB',
    })
    # Functional-dependency closure and lossless join examples use a separate relational model.
    def closure(seed, dependencies):
        result = set(seed)
        while True:
            previous = result.copy()
            for left, right in dependencies:
                if set(left) <= result: result.update(right)
            if result == previous: return result
    assert closure('A',[('A','B'),('B','C'),('C','D')]) == set('ABCD')
    keys = [key for key in ['A','B','C','AB','AC','BC'] if closure(key,[('AB','C'),('C','B')]) == set('ABC')]
    assert keys == ['AB','AC']
    assert Fraction(99,100)**2 == Fraction(9801,10000)
    db.close()
    return ref
