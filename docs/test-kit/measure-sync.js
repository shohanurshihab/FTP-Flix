const {chromium}=require('playwright');const sleep=ms=>new Promise(r=>setTimeout(r,ms));
(async()=>{const b=await chromium.launch({args:['--autoplay-policy=no-user-gesture-required']});
const c=await b.newContext({proxy:{server:'http://127.0.0.1:1',bypass:'*'},viewport:{width:800,height:500}});
await c.addInitScript(()=>{const ce=document.createElement.bind(document);window.__cv=[];document.createElement=function(t,...a){const e=ce(t,...a);if(String(t).toLowerCase()==='canvas')window.__cv.push(e);return e};
 const oc=AudioNode.prototype.connect;window.__ae=[];let last=0;
 AudioNode.prototype.connect=function(d,...r){try{if(d instanceof AudioDestinationNode&&!this.__an){const an=this.context.createAnalyser();an.fftSize=512;oc.call(this,an);this.__an=an;const buf=new Float32Array(512);setInterval(()=>{an.getFloatTimeDomainData(buf);let m=0;for(const x of buf)m=Math.max(m,Math.abs(x));window.__pk=window.__pk||[];window.__pk.push([performance.now(),+m.toFixed(2)]);const on=m>0.05;if(on&&!last)window.__ae.push(performance.now());last=on},5)}}catch(e){}return oc.call(this,d,...r)};
});
const p=await c.newPage();p.on('pageerror',e=>console.log('PE',e.message.slice(0,120)));
await p.goto('http://localhost:8102/index.html?v='+Date.now());await sleep(500);
const f=process.env.F||'beep.mkv',u=process.env.U||'http://localhost:8100/';
await p.evaluate(([n,u,rs])=>{if(rs)S.prog[u]={t:+rs,d:60};window.__ve=[];Player.open({movie:{t:'T',u:'x'+n,f:false,r:n,tv:false,y:'2020'},vids:[{name:n,url:u,size:0}],idx:0,subs:[],folder:null})},[f,u+f,process.env.RESUME||'']);
// find canvas/video in the iframe and sample brightness
await sleep(1500);
const fr=p.frames().find(x=>/compat/.test(x.url()));
await fr.evaluate(()=>{const t=document.createElement('canvas');t.width=8;t.height=8;const g=t.getContext('2d',{willReadFrequently:true});let last=0;setInterval(()=>{try{const el=(window.__cv||[]).find(x=>x.width>=100&&x.width<=1920&&x.height>=60)||document.querySelector('video');if(!el)return;g.drawImage(el,0,0,8,8);const d=g.getImageData(0,0,8,8).data;const on=d[0]>120;if(on&&!last)(window.__ve=window.__ve||[]).push(performance.now());last=on}catch(e){window.__err=String(e)}},5)});
if(process.env.SEEK){await sleep(9000);await p.evaluate(()=>{window.__mark=performance.now()});await p.evaluate(t=>{document.querySelector('#v').currentTime=t},+process.env.SEEK);console.log('seeked at media',process.env.SEEK)}
await sleep(+process.env.WAIT||14000);
const ae=await fr.evaluate(()=>window.__ae).catch(()=>null),ae2=await p.evaluate(()=>window.__ae),ve=(await fr.evaluate(()=>window.__ve))||[],er=await fr.evaluate(()=>window.__err+' '+(window.__el&&window.__el.tagName));
const A=(ae&&ae.length?ae:ae2)||[];console.log('el',er,'audio edges',A.length,'video edges',ve.length);
// pair each audio edge with nearest video edge
const mk=await p.evaluate(()=>window.__mark||0);console.log('state',await p.evaluate(()=>document.querySelector('#v').currentTime+' paused='+document.querySelector('#v').paused));const A2=mk?A.filter(a=>a>mk):A,ve2=mk?ve.filter(a=>a>mk):ve;console.log('after mark: audio',A2.length,'video',ve2.length);console.log(A2.slice(0,30).map(a=>{const v=ve2.reduce((m,x)=>Math.abs(x-a)<Math.abs(m-a)?x:m,ve2[0]);return Math.round(a-v)}).join(','),'(ms, audio minus video; + = audio late)');
const pk=(await fr.evaluate(()=>window.__pk)||[]);if(pk.length){const t0=pk[0][0];let line='';for(let k=0;k<160;k++){const seg=pk.filter(x=>x[0]-t0>=k*100&&x[0]-t0<(k+1)*100);const mx=Math.max(0,...seg.map(x=>x[1]));line+=mx>0.3?'#':mx>0.05?'+':mx>0.005?'.':'_'}console.log('audio energy per 100ms:');console.log(line)}
await b.close()})()
