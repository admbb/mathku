import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import {DatabaseSync} from 'node:sqlite'
const raw=JSON.parse(fs.readFileSync('examples/content.json','utf8')).problems[0]
const sql=fs.readFileSync('contracts/reference.sql','utf8')
function fixture(t){
 const db=new DatabaseSync(':memory:');t.after(()=>db.close());db.exec(sql)
 const run=(s,...v)=>db.prepare(s).run(...v)
 const rows=(s,...v)=>db.prepare(s).all(...v)
 for(const revision of [1,2]){
 const p=structuredClone(raw);p.revision=revision;if(revision===2){p.change='substantive';p.solutions[2].steps[0]='先设两个非负数，令其和为 8。'}
 run("INSERT INTO problem_revision VALUES ('teacher_demo','path',?,?)",revision,JSON.stringify(p))
 for(const [kind,id] of [['whole',''],...p.parts.map(a=>['part',a.id]),...p.solutions.map(a=>['solution',a.id])])
 run("INSERT INTO target VALUES ('teacher_demo','path',?,?,?)",revision,kind,id)
 }
 const add=(id,user,kind,target)=>{
 db.exec('BEGIN')
 try{
 run("INSERT INTO card VALUES (?,?,'teacher_demo','path',1,?,?,'active',1,0)",id,user,kind,target)
 run("INSERT INTO cycle VALUES (?,1,'{}',100)",id)
 db.exec('COMMIT')
 }catch(e){db.exec('ROLLBACK');throw e}
 }
 add('a','alice','whole','');add('b','alice','part','p2');add('c','alice','solution','square');add('d','bob','solution','square')
 const event=(id,card='c',op=id,undo=null,rating=3)=>run(
 "INSERT INTO review_event SELECT ?,?,id,epoch,lineage,problem,revision,kind,target_id,?,?,?,100,'2026-12-26','{}','{}','v5','{}' FROM card WHERE id=?",
 id,op,undo?'undo':'rate',undo?null:rating,undo,card)
 return {db,run,rows,add,event}
}
test('当前档案同日三张卡，跨档案分离，重复建卡或悬空目标拒绝',t=>{
 const {rows,add}=fixture(t)
 assert.deepEqual(rows("SELECT id FROM active_queue WHERE profile='alice' AND due_ms<=100 ORDER BY id").map(r=>r.id),['a','b','c'])
 assert.throws(()=>add('e','alice','solution','square'),/UNIQUE/)
 assert.throws(()=>add('f','alice','solution','unknown'),/FOREIGN KEY/)
 assert.equal(rows('SELECT * FROM card').length,4)
})
test('评分改动只涉及一张卡，重复 opID 与非法评分拒绝',t=>{
 const {db,run,rows,event}=fixture(t)
 db.exec('BEGIN');event('r1');run("UPDATE cycle SET due_ms=200 WHERE card_id='c'");db.exec('COMMIT')
 assert.deepEqual(rows('SELECT due_ms FROM active_queue ORDER BY id').map(r=>r.due_ms),[100,100,200,100])
 assert.throws(()=>event('r2','c','r1'),/UNIQUE/)
 assert.throws(()=>event('r3','c','r3',null,4),/CHECK/)
})
test('撤销限定同卡且只能一次，原事件不可变',t=>{
 const {run,event,rows}=fixture(t)
 event('rate1');assert.throws(()=>event('wrong','d','wrong','rate1'),/wrong undo/)
 event('cancel1','c','cancel1','rate1')
 assert.throws(()=>event('cancel2','c','cancel2','rate1'),/UNIQUE/)
 assert.throws(()=>run("DELETE FROM review_event"),/append only/)
 assert.throws(()=>run("UPDATE review_event SET rating=1"),/append only/)
 assert.equal(rows("SELECT * FROM review_event e WHERE action='rate' AND NOT EXISTS(SELECT 1 FROM review_event u WHERE u.reverses=e.event_id)").length,0)
})
test('实质更新逐卡继承、待定、重学，旧记录和笔记仍指向旧修订',t=>{
 const {db,run,event,rows}=fixture(t);event('past')
 run("INSERT INTO annotation VALUES ('note','c',1,'teacher_demo','path',1,'solution','square','我的原稿',NULL)")
 db.exec('BEGIN')
 run("INSERT INTO upgrade_choice SELECT id,lineage,problem,kind,target_id,1,2,CASE id WHEN 'a' THEN 'inherit' WHEN 'b' THEN 'pending' ELSE 'restart' END FROM card WHERE profile='alice'")
 run("UPDATE card SET revision=2,version=version+1 WHERE id='a'")
 run("INSERT INTO cycle VALUES ('c',2,'{}',500)")
 run("UPDATE card SET revision=2,epoch=2,version=version+1 WHERE id='c'")
 db.exec('COMMIT')
 assert.deepEqual(rows("SELECT * FROM active_queue ORDER BY id").map(x=>[x.revision,x.epoch,x.due_ms]),[[2,1,100],[1,1,100],[2,2,500],[1,1,100]])
 assert.equal(rows("SELECT * FROM cycle WHERE card_id='c'").length,2)
 for(const table of ['review_event','annotation'])assert.equal(rows('SELECT revision FROM '+table)[0].revision,1)
 assert.throws(()=>event('wrong_epoch','c','wrong_epoch','past'),/wrong undo/)
 assert.deepEqual(rows('PRAGMA foreign_key_check'),[])
})
test('当前周期缺失时提交失败，故障回滚无半条评分',t=>{
 const {db,event,run,rows}=fixture(t)
 db.exec('BEGIN');event('r1');run("UPDATE card SET epoch=99 WHERE id='c'")
 assert.throws(()=>db.exec('COMMIT'),/FOREIGN KEY/);db.exec('ROLLBACK')
 assert.equal(rows("SELECT * FROM review_event").length,0)
 assert.equal(rows("SELECT * FROM active_queue").length,4)
})
test('旧修订不可原位改写，暂停卡不能判定',t=>{
 const {run,event}=fixture(t)
 assert.throws(()=>run("UPDATE problem_revision SET content_json='{}'"),/new revision/)
 run("UPDATE card SET status='paused' WHERE id='c'")
 assert.throws(()=>event('x'),/inactive or stale/)
})
