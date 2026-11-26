import re,html
md=open('/workspace/cluster/.github/REPL/fix.archive/context.engine.architecture.md').read()
svgs=[open(f'/tmp/chhk/arch/d{i}.svg').read() for i in range(2)]
k=[0]
def mermaid(m):
    s=svgs[k[0]]; k[0]+=1
    return f'<div class="fig fig{k[0]}">{s}</div>'
md=re.sub(r'```mermaid\n.*?```',mermaid,md,flags=re.S)
def inline(t):
    t=html.escape(t,quote=False)
    t=re.sub(r'`([^`]+)`',r'<code>\1</code>',t); t=re.sub(r'\*\*(.+?)\*\*',r'<b>\1</b>',t); return t
out=[];lines=md.split('\n');i=0
while i<len(lines):
    l=lines[i]
    if l.startswith('<div class="fig'):
        j=i
        while not lines[j].endswith('</div>'): j+=1
        out.append('\n'.join(lines[i:j+1])); i=j+1; continue
    if l.startswith('# '): out.append(f'<h1>{inline(l[2:])}</h1>')
    elif l.startswith('## '): out.append(f'<h2>{inline(l[3:])}</h2>')
    elif l.startswith('|'):
        rows=[]
        while i<len(lines) and lines[i].startswith('|'):
            c=[x.strip() for x in lines[i].strip('|').split('|')]
            if not all(re.fullmatch(r':?-+:?',x) for x in c): rows.append(c)
            i+=1
        out.append('<table>'+''.join('<tr>'+''.join((f'<th>{inline(x)}</th>' if r==0 else f'<td>{inline(x)}</td>') for x in row)+'</tr>' for r,row in enumerate(rows))+'</table>'); continue
    elif l.startswith('- '):
        items=[]
        while i<len(lines) and lines[i].startswith('- '):
            s=lines[i][2:]; i+=1
            while i<len(lines) and lines[i].startswith('  '): s+=' '+lines[i].strip(); i+=1
            items.append(f'<li>{inline(s)}</li>')
        out.append('<ul>'+''.join(items)+'</ul>'); continue
    elif l.strip()=='': pass
    else:
        s=l; i+=1
        while i<len(lines) and lines[i].strip() and not re.match(r'(#|\||- |<div)',lines[i]): s+=' '+lines[i]; i+=1
        out.append(f'<p>{inline(s)}</p>'); continue
    i+=1
css='''<style>@page{size:A4;margin:11mm 12mm}body{font:9.4px/1.38 "DejaVu Sans","Noto Sans CJK SC",sans-serif;color:#222}
h1{font-size:15px;margin:0 0 4px;border-bottom:2px solid #2b5797;padding-bottom:3px}h2{font-size:12px;color:#2b5797;margin:7px 0 3px}
p{margin:3px 0}table{border-collapse:collapse;width:100%;margin:4px 0}td,th{border:1px solid #bbb;padding:2px 5px;vertical-align:top}th{background:#e8eef7}
code{font-size:8.4px;background:#f2f2f2;padding:0 2px}ul{margin:2px 0 2px 16px;padding:0}li{margin:1px 0}
.fig{margin:4px 0;text-align:center}.fig svg{max-width:100%;height:auto}.fig1 svg{width:100%;max-height:none}.fig2 svg{max-height:300px}.pb{page-break-before:always}</style>'''
body='\n'.join(out).replace('<h2>2. bin2md: the two streams</h2>','<h2 class="pb">2. bin2md: the two streams</h2>')
open('/tmp/chhk/arch/arch.html','w').write('<!doctype html><html><head><meta charset="utf-8"><title>Context engine architecture</title>'+css+'</head><body>'+body+'</body></html>')
