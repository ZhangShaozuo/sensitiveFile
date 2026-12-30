"""Python >= 3.9, no third-party modules. Read HAP or Node exported CSV."""
import csv, sys, statistics, math
from pathlib import Path

def rate(a,b):
    return f'{100*a/b:.2f}%' if b else '—'

def summary(rows):
    n=len(rows)
    print(f'完成样本 {n}')
    for key in ['bank_pred','bank_guarded']:
        expected=sum(int(r['bank_gold']) for r in rows)
        tp=sum(r['bank_gold']==r[key]=='1' for r in rows)
        fp=sum(r['bank_gold']=='0' and r[key]=='1' for r in rows)
        print(key, 'TP',tp,'FP',fp,'FN',expected-tp,'召回',rate(tp,expected),'误报率',rate(fp,n-expected))
    if all(r['elapsed_ms'] for r in rows):
        times=sorted(float(r['elapsed_ms']) for r in rows)
        print(f'单条耗时 ms   mean {statistics.mean(times):.3f}   P50 {statistics.median(times):.3f}   P95 {times[math.ceil(n*0.95)-1]:.3f}')
    labels=[c[:-3] for c in rows[0] if c.endswith('_tp')]
    print('实体类别 / TP / FP / FN / 精确率 / 召回率 / F1')
    total=[0,0,0]
    for label in labels+['micro']:
        vals=total if label=='micro' else [sum(int(r[label+'_'+name]) for r in rows) for name in ('tp','fp','fn')]
        a,b,c=vals
        if label!='micro':total=[x+y for x,y in zip(total,vals)]
        if a+b+c:print(label,a,b,c,rate(a,a+b),rate(a,a+c),rate(2*a,2*a+b+c))

def main(file):
    with open(file,encoding='utf-8-sig',newline='') as stream: rows=list(csv.DictReader(stream))
    if not rows or len({r['engine'] for r in rows})!=1 or len({r['id'] for r in rows})!=len(rows):
        raise ValueError('空文件、引擎混合或样本重复')
    print('引擎',rows[0]['engine'])
    for key in ['formal','chat','combined']:
        group=[r for r in rows if r['source']==key or key=='combined']
        if group:
            print('\n'+key)
            summary(group)
    if len(rows)!=8000:print('注意，本次未覆盖全部 8000 条。')
    if rows[0]['engine']!='node_regex':
        with (Path(__file__).resolve().parents[1]/'results'/'node_rows.csv').open(encoding='utf-8') as f:
            base={r['id']:r for r in csv.DictReader(f)}
        for key in ('bank_pred','bank_guarded'):
            delta=[r['id'] for r in rows if r[key]!=base[r['id']][key]]
            print(key,'与 Node 基线不一致的条数',len(delta),'前十个 ID',delta[:10])
if __name__=='__main__':
    main(sys.argv[1] if len(sys.argv)>1 else Path(__file__).resolve().parents[1]/'results'/'node_rows.csv')
