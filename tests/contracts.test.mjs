import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import {createHash} from 'node:crypto'
import Ajv from 'ajv/dist/2020.js'
const read=p=>fs.readFileSync(p,'utf8'), json=p=>JSON.parse(read(p)),hash=buf=>createHash('sha256').update(buf).digest('hex')
const ajv=new Ajv({strict:true})
const validate={}
for (const n of ['scene','content','manifest','focus','bridge']) validate[n]=ajv.compile(json('contracts/'+n+'.schema.json'))
const root='examples/deck/',c=json(root+'content.json'),m=json(root+'manifest.json'),b=json('examples/bridge.json'),f=json('examples/focus.json')
const ok=(k,x)=>assert.ok(validate[k](x),JSON.stringify(validate[k].errors))
const unique=xs=>{assert.equal(new Set(xs).size,xs.length);return new Set(xs)}
function graph(nodes) {
 const done=new Set(),visiting=new Set()
 function visit(n){
  assert.ok(nodes.has(n),'missing '+n);assert.ok(!visiting.has(n),'cycle '+n)
  if(done.has(n))return
  visiting.add(n);for(const k of nodes.get(n))visit(k)
  visiting.delete(n);done.add(n)
 }
 for(const n of nodes.keys())visit(n)
}
function check(c){
 ok('content',c)
 const cat=unique(c.categories.map(x=>x.id)),ids=unique(c.problems.map(p=>p.id))
 unique(c.decks.map(d=>d.id))
 graph(new Map(c.categories.map(a=>[a.id,a.parentId?[a.parentId]:[]])))
 for(const a of c.categories)if(a.parentId)assert.equal(c.categories.find(x=>x.id===a.parentId).axis,a.axis)
 for(const d of c.decks)for(const id of unique(d.problemIds))assert.ok(ids.has(id))
 for(const id of unique(c.retired))assert.ok(!ids.has(id))
 const g=new Map()
 for(const p of c.problems){
  for(const id of unique(p.categoryIds))assert.ok(cat.has(id))
  const parts=unique(p.parts.map(x=>x.id)),sols=unique(p.solutions.map(x=>x.id))
  for(const s of p.solutions)for(const id of unique(s.partIds))assert.ok(parts.has(id))
  for(const id of parts)assert.ok(p.solutions.some(x=>!x.partIds.length||x.partIds.includes(id)))
  for(const item of [{id:'',links:p.links},...p.parts]){
   let list=[];g.set(p.id+'/'+item.id,list)
   for(const l of item.links){
    let t=c.problems.find(a=>a.id===l.problemId)
    assert.ok(t&&(!l.partId||t.parts.some(a=>a.id===l.partId)))
    if(l.kind==='requires')list.push(t.id+'/'+(l.partId??''))
   }
  }
  if(p.scene){
   const {bounds:v,parameters,layers}=p.scene
   assert.ok(v.xmin<v.xmax&&v.ymin<v.ymax)
   unique(parameters.map(a=>a.id))
   for(const a of parameters)assert.ok(a.min<a.max&&a.min<=a.initial&&a.initial<=a.max)
   for(const l of layers)assert.ok(sols.has(l.solutionId))
  }
 }
 graph(g)
}
test('原稿摘要保持不变',()=>assert.equal(hash(fs.readFileSync('baseline/mathku-v1.0.md')),'868f854aa91d89210c9617c844374b514d15a734297d58aba70a68bb911b3f3c'))
test('模块清单闭合、无环，业务核心不依赖适配器',()=>{
 const items=json('contracts/modules.json'),names=unique(items.map(x=>x.name))
 assert.equal(names.size,18);graph(new Map(items.map(x=>[x.name,x.dependencies])))
 const core=['Model','Scheduling','Study','Publishing','Continuity','PresentationPorts']
 for(const x of items.filter(x=>core.includes(x.name)))for(const d of x.dependencies)assert.ok(core.includes(d))
})
test('文档与模块一致，验收用例共 40 个',()=>{
 const doc=read('mathku-v2.0.md')
 for(const n of json('contracts/modules.json'))assert.ok(doc.includes('| '+n.name+' |'))
 assert.equal(unique(doc.match(/^\| [A-F]\d\d \|/gm)).size,40)
})
test('题包、分类树、前置关系与解法覆盖有效',()=>check(c))
test('拒绝悬空解法、循环前置、非法图层与越界初值',()=>{
 for(const mutate of [p=>p.solutions[1].partIds=['bad'],p=>p.parts[0].links=[{kind:'requires',problemId:p.id,partId:'p2'}],p=>p.scene.layers[0].solutionId='bad',p=>p.scene.parameters[0].initial=9]){
 const x=structuredClone(c);mutate(x.problems[0]);assert.throws(()=>check(x))}
})
test('教师内容拒收学习记录及浏览字段',()=>{
 for(const k of ['profile','fsrs','viewedSolution','notes','ink']){const x=structuredClone(c);x.problems[0][k]='private';assert.equal(validate.content(x),false)}
})
test('题包清单与文件一一对应，摘要与字节数正确',()=>{
 ok('manifest',m);assert.equal(m.lineage,c.lineage);assert.equal(m.release,c.release)
 const paths=fs.readdirSync(root,{recursive:true}).filter(p=>fs.statSync(root+p).isFile()&&p!=='manifest.json').map(p=>p.replaceAll('\\','/'))
 assert.deepEqual(paths.sort(),m.files.map(x=>x.path).sort())
 for(const x of m.files){const data=fs.readFileSync(root+x.path);assert.equal(hash(data),x.sha256);assert.equal(data.length,x.bytes)}
})
test('题包路径拒收穿越和私有分区，备份必须声明正确类型与父版本',()=>{
 for(const path of ['../a.md','private/study.json','assets/file.js','C:/a.md']){
 const x=structuredClone(m);x.files[0].path=path;assert.equal(validate.manifest(x),false)}
 let delta={format:1,kind:'backup',snapshot:'b2',mode:'delta',removed:[],files:[]}
 assert.equal(validate.manifest(delta),false);ok('manifest',{...delta,base:'b1',baseDigest:'a'.repeat(64)})
 ok('manifest',{format:1,kind:'backup',snapshot:'b1',mode:'full',files:[{path:'private/cards.json',bytes:2,sha256:hash('[]')}]})
})
test('三种建卡范围互斥，解法覆盖目标正确',()=>{
 for(const request of f)ok('focus',request)
 assert.deepEqual(f.map(x=>x.focus.kind),['whole','part','solution'])
 assert.deepEqual(c.problems[0].solutions.find(s=>s.id===f[2].focus.solutionId).partIds,[f[1].focus.partId])
 assert.equal(validate.focus({...f[0],focus:{kind:'whole',partId:'p2'}}),false)
})
test('双向桥消息与题面一致，距离数值吻合，拒绝错误方向和协议',()=>{
 for(const x of b)ok('bridge',x)
 assert.deepEqual(b[0].payload.scene,c.problems[0].scene)
 for(const i of [1,3]){assert.equal(b[i].replyTo,b[i-1].seq);let x=b[i].payload.values[0].value
 assert.ok(Math.abs(b[i].payload.metrics[0].value-Math.hypot(x,3)-Math.hypot(8-x,3))<1e-9)}
 assert.equal(validate.bridge({...b[0],direction:'toNative'}),false);assert.equal(validate.bridge({...b[3],version:2}),false)
})
test('公式基准 R(S,S)=0.9 且区间反解一致',()=>{
 for(const s of [0.2,1,10,365])for(const r of [0.75,0.85,0.9,0.95]){
 const R=t=>Math.pow(1+19*t/(81*s),-0.5)
 assert.ok(Math.abs(R(s)-0.9)<1e-12&&Math.abs(R(81*s/19*(r**-2-1))-r)<1e-12)}
})
test('评分只接收三态，拒绝浏览路径、解法和提示层级字段',()=>{
 const rate=ajv.compile(json('contracts/rating.schema.json')),sample=json('examples/rating.json')
 for(const rating of [1,2,3])assert.ok(rate({...sample,rating}))
 for(const extra of [{rating:4},{visited:['mirror']},{solutionId:'square'},{level:2},{readTime:1000}])assert.equal(rate({...sample,...extra}),false)
})
