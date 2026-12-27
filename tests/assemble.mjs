import fs from 'node:fs'
import {createHash} from 'node:crypto'
const read=p=>fs.readFileSync(p,'utf8')
const docs=fs.readdirSync('docs').filter(x=>x.endsWith('.md')).sort()
const all=docs.map(x=>read('docs/'+x).trim()).join('\n\n---\n\n')+'\n'
const toc=docs.map(x=>read('docs/'+x).match(/^## .*$/m)[0].slice(3)).join('  \n')
fs.writeFileSync('mathku-v2.0.md',all.replace('## 01　','**章节导航**\n\n'+toc+'\n\n## 01　'))
const c=JSON.parse(read('examples/content.json'))
const {lineage,release,version,categories,decks,retired}=c
const root='examples/deck/'
fs.mkdirSync(root+'sources',{recursive:true})
const put=(path,data)=>{
 fs.writeFileSync(root+path,data)
 const buf=fs.readFileSync(root+path)
 return {path,bytes:buf.length,sha256:createHash('sha256').update(buf).digest('hex')}
}
let files=[put('content.json',read('examples/content.json')),put('sources/catalog.json',JSON.stringify({lineage,release,version,categories,decks,retired},null,2)+'\n')]
for(const p of c.problems){
 const {stem,parts,solutions,scene,...meta}=p
 const {source,...descriptor}=scene
 const head={version,lineage,...meta,parts:parts.map(({id,links})=>({id,links})),solutions:solutions.map(({id,partIds,label})=>({id,partIds,label})),scene:descriptor}
 const md=['---',...Object.entries(head).map(([k,v])=>k+': '+JSON.stringify(v)),'---','','## Stem',stem]
 for(const a of parts)md.push('','## Part '+a.id,a.prompt)
 for(const s of solutions)md.push('','## Solution '+s.id,'### L1',s.hint,'### L2',...s.steps.map(x=>'- '+x),'### L3',s.proof,'### Pitfall',s.pitfall)
 md.push('','```ggb',...source.commands,'```','')
 files.push(put('sources/'+p.id+'.md',md.join('\n')))
}
put('manifest.json',JSON.stringify({format:1,kind:'deck',lineage,release,files},null,2)+'\n')
console.log(docs.length,'chapters,',all.match(/^\| [A-F]\d\d \|/gm).length,'acceptance cases,',files.length,'deck entries')
