const {chromium}=require('playwright');const sleep=ms=>new Promise(r=>setTimeout(r,ms));
(async()=>{const b=await chromium.launch({args:['--autoplay-policy=no-user-gesture-required']});
const c=await b.newContext({proxy:{server:'http://127.0.0.1:1',bypass:'*'},viewport:{width:800,height:500}});
const p=await c.newPage();p.on('pageerror',e=>console.log('PE',e.message.slice(0,120)));
await p.goto('http://localhost:8102/index.html?v='+Date.now());await sleep(500);
const f=process.env.F,u='http://localhost:8100/'+f;
await p.evaluate(([n,u,rs])=>{if(rs)S.prog[u]={t:+rs,d:60};Player.open({movie:{t:'T',u:'x'+n,f:false,r:n,tv:false,y:'2020'},vids:[{name:n,url:u,size:0}],idx:0,subs:[],folder:null})},[f,u,process.env.RESUME||'']);
for(let i=0;i<8;i++){await sleep(2000);console.log(i*2+2,JSON.stringify(await p.evaluate(()=>{const f=document.querySelector('#pl iframe');const a=f&&f.contentDocument.querySelector('avbridge-video');return {t:a&&+a.currentTime.toFixed(2),paused:a&&a.paused,st:a&&a.strategy,msg:document.querySelector('#pMsg').innerText.slice(0,80),log:(f&&f.contentWindow.__log||[]).slice(-2)}})))}
await b.close()})()
