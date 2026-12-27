import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync, readdirSync, mkdtempSync, rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {DatabaseSync} from 'node:sqlite'

const read = path => readFileSync(new URL('../' + path, import.meta.url), 'utf8').replaceAll('\r','')
const sql = Object.fromEntries([...read('Sources/SQLiteStore/ReviewSQL.swift')
  .matchAll(/static let (\w+) = """([\s\S]+?)"""/g)].map(([,key,value]) => [key,value]))

test('seed matches vetted sample and package edges respect modules.json', () => {
  assert.equal(read('Sources/FileExchange/content.json'), read('../../examples/deck/content.json'))
  const allowed = JSON.parse(read('../../contracts/modules.json'))
  const manifest = read('Package.swift')
  const sources = readdirSync(new URL('../Sources/', import.meta.url))
  for (const name of sources) {
    const deps = allowed.find(m => m.name === name).dependencies
    const target = manifest.split('\n').find(line => line.includes('.target(name: "' + name + '"'))
    assert.ok(target)
    const declared = JSON.parse(target.match(/dependencies: (\[.*?\])/)?.[1] ?? '[]')
    for (const dep of declared) assert.ok(deps.includes(dep))
    for (const file of readdirSync(new URL('../Sources/' + name, import.meta.url))) {
      if (!file.endsWith('.swift')) continue
      for (const [,dep] of read('Sources/' + name + '/' + file).matchAll(/^import (\w+)/gm)) {
        assert.ok(declared.includes(dep) || dep === 'Foundation' || (dep === 'SQLite3' && name === 'SQLiteStore'))
      }
    }
  }
})

test('execute Swift SQL with rollback, stale writer, isolated counts, undo and reopen', () => {
  const dir = mkdtempSync(join(tmpdir(),'mathku-'))
  const path = join(dir,'test.sqlite')
  let db = new DatabaseSync(path)
  const run = (name,...args) => db.prepare(sql[name]).run(...args)
  const row = (name,...args) => Object.values(db.prepare(sql[name]).get(...args))
  try {
    db.exec('PRAGMA foreign_keys=ON')
    db.exec(sql.cards)
    db.exec(sql.events)
    const inputs = [['whole',''],['part','p2'],['solution','square']]
    for (const [i,focus] of inputs.entries()) {
      const key = ['alpha','teacher_demo','path',...focus]
      const id = 'c'+i
      const identity = ['alpha',id,'1','1']
      run('create',id,...key,'1')
      run('create','duplicate',...key,'1')
      assert.deepEqual(row('find',...key),[id,1,1,0])
      db.exec('BEGIN IMMEDIATE')
      run('advance',...identity,'0')
      assert.throws(() => run('rate','bad',...identity,'a','0','4','100'))
      db.exec('ROLLBACK')
      assert.deepEqual(row('find',...key),[id,1,1,0])
      db.exec('BEGIN IMMEDIATE')
      assert.equal(run('advance',...identity,'0').changes,1)
      run('rate','op'+i,...identity,'a'+i,'0',String(i+1),'100')
      db.exec('COMMIT')
      assert.equal(run('advance',...identity,'0').changes,0)
      assert.deepEqual(row('lookup','op'+i),['alpha',id,1,1,'a'+i,0,i+1,100])
    }
    assert.deepEqual(row('count','alpha'),[3])
    assert.deepEqual(row('latest','alpha'),['op2'])
    db.exec('BEGIN IMMEDIATE')
    run('advance','alpha','c2','1','1','1')
    run('undo','undo1','alpha','c2','1','1','1','101','op2')
    db.exec('COMMIT')
    db.close()
    db = new DatabaseSync(path)
    assert.deepEqual(row('count','alpha'),[2])
    assert.deepEqual(row('count','beta'),[0])
    assert.equal(db.prepare('select count(*) as n from journal').get().n,4)
    assert.equal(row('find','alpha','teacher_demo','path','solution','square')[3],2)
  } finally {
    db.close()
    rmSync(dir,{recursive:true,force:true})
  }
})
