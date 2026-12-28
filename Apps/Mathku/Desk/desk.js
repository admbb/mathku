'use strict';
const $=id=>document.getElementById(id);
const send=value=>window.webkit?.messageHandlers?.study?.postMessage(value);
const add=(parent,tag,text='')=>{
  const el=document.createElement(tag);parent.append(el);
  let afterDisplay=false;
  text.split('$').forEach((s,i)=>{
    if(i%2){
      const wrap=document.createElement('span');wrap.className='math';
      const block=s.length>27 && tag==='p';
      afterDisplay=block;
      if(block){
        wrap.classList.add('equation');
        const lines={
          '(PA+PB)^2\\ge u^2+v^2+18+2(uv+9)=(u+v)^2+36=100':
            String.raw`\begin{aligned}(PA+PB)^2&\ge u^2+v^2+18+2(uv+9)\\&=(u+v)^2+36\\&=100\end{aligned}`,
          'PA+PB=PM+PB\\ge MB=\\sqrt{8^2+6^2}=10':
            String.raw`\begin{aligned}PA+PB&=PM+PB\\&\ge MB=\sqrt{8^2+6^2}=10\end{aligned}`
        };
        s=lines[s]??s;
      }
      katex.render(s,wrap,{displayMode:block,trust:false,throwOnError:true});el.append(wrap);
    }else el.append(afterDisplay?s.replace(/^[，。]/,''):s);
  });
  return el;
};
add($('stem'),'div',problem.stem);
function selectMethod(i){
  showGuide(false);
  $('guide').setAttribute('aria-pressed','false');
  [...$('methods').children].forEach((el,j)=>el.classList.toggle('on',i===j));
  const solution=problem.solutions[i];
  [...$('methods').children].forEach((el,j)=>el.setAttribute('aria-pressed',String(i===j)));
  $('layers').replaceChildren();
  [['题眼与提示',[solution.hint]],['推导步骤',solution.steps],['完整解析',[solution.proof,'易错点　'+solution.pitfall]]].forEach(([title,lines],j)=>{
    const row=add($('layers'),'details'),summary=add(row,'summary');
    summary.setAttribute('aria-label',title);add(summary,'b','L'+(j+1));summary.append(title);
    lines.forEach(line=>add(row,'p',line));
    if(solution.id==='mirror' && j>0)row.ontoggle=()=>{
      if(row.isConnected)showGuide([...$('layers').children].slice(1).some(r=>r.open));
    };
  });
}
['距离公式','轴对称','代数法'].forEach((title,i)=>add($('methods'),'button',title).onclick=()=>selectMethod(i));
let token='',active=false;
function study(focus,id){
  end(true);token=id;active=!!id;
  $('paper').querySelector('aside').textContent=active?'← 左滑重来　 · 　右滑掌握 →':'本卡已评分，可撤销或继续下一张';
  if(!active){stop();return;}
  $('parts').replaceChildren();
  const method=problem.solutions.findIndex(s=>s.id===focus);
  problem.parts.forEach((part,i)=>{
    const p=add($('parts'),'p');add(p,'b','0'+(i+1));add(p,'span',part.prompt);
    if(part.id===focus||problem.solutions[method]?.partIds.includes(part.id)){
      p.style.background='#f0f8f4';p.style.borderRadius='8px';
    }
  });
  selectMethod(method>=0?method:focus==='p2'?1:0);
  document.querySelector('main').classList.remove('focus');$('full').textContent='⛶ 全屏';
  $('paper').scrollTop=0;
  reset();
}
let x=2,playing=false,guide=false,dir=1,frame,last=0,ggb=null;
let mark=null,speed=1;
const lengthAt=t=>Math.hypot(t,3)+Math.hypot(8-t,3);
function compare(){
  $('recall').hidden=mark===null;
  $('pin').textContent=mark===null?'记下当前长度':'清除对照';
  if(mark===null){
    $('difference').textContent='移动 P，比较两次的折线长度';
    return;
  }
  const diff=lengthAt(x)-lengthAt(mark);
  const change=Math.abs(diff)<0.0005?'差值 < 0.001':(diff<0?'缩短 ':'增加 ')+Math.abs(diff).toFixed(3);
  $('difference').textContent='原长 '+lengthAt(mark).toFixed(3)+' · '+change;
}
$('pin').onclick=()=>{stop();mark=mark===null?x:null;compare()};
$('recall').onclick=()=>{if(mark!==null){stop();draw(mark)}};
$('speed').onclick=()=>{
  speed=speed===1?0.5:speed===0.5?2:1;
  $('speed').textContent=speed+'×';
};
function draw(value,notify=true){
  x=Math.min(8,Math.max(0,value));const px=68+x*48;
  $('point').setAttribute('transform','translate('+px+' 205)');
  $('line').setAttribute('d','M68 61L'+px+' 205L452 61');
  $('area').setAttribute('d',$('line').getAttribute('d')+'Z');
  $('mp').setAttribute('d','M68 349L'+px+' 205');
  $('slider').value=x;$('xval').textContent=x.toFixed(2);
  $('sum').textContent=lengthAt(x).toFixed(3);
  if(mark!==null)compare();
  if(notify)ggb?.contentWindow.postMessage({x,guide},'*');
}
function stop(){playing=false;cancelAnimationFrame(frame);$('play').textContent='▶ 播放'}
function tick(now){
  if(!playing)return;
  draw(x+dir*speed*Math.min(50,now-last)*.0016);last=now;
  if(x===0||x===8)dir=-dir;frame=requestAnimationFrame(tick);
}
$('play').onclick=()=>{
  if(playing)return stop();
  playing=true;last=performance.now();$('play').textContent='Ⅱ 暂停';frame=requestAnimationFrame(tick);
};
document.addEventListener('visibilitychange',()=>{if(document.hidden)stop()});
function showGuide(on){
  $('guide').setAttribute('aria-pressed',String(on));guide=on;$('mirror').setAttribute('visibility',on?'visible':'hidden');
  $('guide').classList.toggle('on',on);draw(x);
}
function reset(){stop();mark=null;compare();dir=1;draw(2);showGuide(false)}
$('reset').onclick=reset;
$('guide').onclick=()=>showGuide(!guide);
$('slider').oninput=e=>{stop();draw(+e.target.value)};
$('full').onclick=()=>{$('full').textContent=document.querySelector('main').classList.toggle('focus')?'退出全屏':'⛶ 全屏'};
const svg=document.querySelector('svg');
function drag(e){
  const pt=new DOMPoint(e.clientX,e.clientY).matrixTransform(svg.getScreenCTM().inverse());
  draw((pt.x-68)/48);
}
svg.onpointerdown=e=>{stop();svg.setPointerCapture(e.pointerId);drag(e)};
svg.onpointermove=e=>{if(svg.hasPointerCapture(e.pointerId))drag(e)};
function offline(label){
  ggb?.remove();ggb=null;$('ggb').textContent='GeoGebra ↗';$('engine').textContent=label;
}
$('ggb').onclick=()=>{
  if(ggb)return offline('动态几何');
  const frame=document.createElement('iframe');ggb=frame;
  frame.sandbox='allow-scripts allow-same-origin';frame.title='GeoGebra 动态几何';
  frame.src='geometry.html';frame.style.visibility='hidden';$('plane').append(frame);
  $('engine').textContent='正在加载 GeoGebra…';$('ggb').textContent='返回离线';
  setTimeout(()=>{if(ggb===frame&&frame.style.visibility==='hidden')offline('连接超时 · 离线图')},30000);
};
window.addEventListener('message',e=>{
  if(!ggb||e.source!==ggb.contentWindow)return;
  if(e.data==='ready'){
    $('engine').textContent='GeoGebra';ggb.style.visibility='visible';draw(x);
  }else if(e.data==='error')offline('加载失败 · 离线图');
  else if(e.data==='touch')stop();
  else if(Number.isFinite(e.data)&&!playing)draw(e.data,false);
});
const paper=$('paper'),stamp=$('stamp');
let start=null,delta=0;
paper.onpointerdown=e=>{
  if(!e.isPrimary){end(true);return}
  if(!active||e.pointerType==='pen'||e.button!==0||e.target.closest('button,summary,.math'))return;
  start=[e.clientX,e.clientY,token,e.pointerId];delta=0;
};
paper.onpointermove=e=>{
  if(!start||start[3]!==e.pointerId)return;
  const dx=e.clientX-start[0],dy=e.clientY-start[1];
  if(!delta&&Math.abs(dy)>10&&Math.abs(dx)<1.3*Math.abs(dy)){start=null;return}
  if(!delta&&Math.abs(dx)<14)return;
  paper.setPointerCapture(e.pointerId);delta=dx*.72;
  paper.style.transition='none';paper.style.transform='translateX('+delta+'px) rotate('+Math.max(-6,Math.min(6,delta*.028))+'deg)';
  stamp.style.display='block';stamp.style.color=delta>0?'#147665':'#b34d38';
  stamp.textContent=delta>0?'掌握':'重来';
};
function end(cancel){
  if(!start)return;
  const id=start[2];start=null;paper.style.transition='';paper.style.transform='';stamp.style.display='none';
  if(!cancel&&Math.abs(delta)>85&&active&&id===token)send({id,rating:delta>0?3:1});
}
paper.onpointerup=e=>end(e.pointerId!==start?.[3]);
paper.onpointercancel=()=>end(true);
// Touch capture moves from the title to the article. Ignore loss on descendants.
paper.onlostpointercapture=e=>{if(e.target===paper&&start?.[3]===e.pointerId)end(true)};
window.addEventListener('blur',()=>end(true));
document.addEventListener('pointerdown',e=>{if(!e.isPrimary)end(true)},true);
study('whole','preview');
document.fonts.ready.then(()=>send('ready'));
