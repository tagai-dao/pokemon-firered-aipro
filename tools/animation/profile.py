"""Instrument a local copy of the prepared Godot player. Never shipped."""
from pathlib import Path
web = Path(__file__).resolve().parents[2]/'web'
page = (web/'index.html').read_text()
assert 'startLocalGame' in page
probe = """<script>
(()=>{
 const meter=document.createElement('output')
 meter.style='position:fixed;top:6px;left:6px;background:#08161de6;color:#91ffcc;padding:5px;z-index:9999;pointer-events:none;font:12px monospace'
 document.addEventListener('DOMContentLoaded',()=>document.body.append(meter))
 let draws=0,last=0,frames=[]
 const proto=WebGL2RenderingContext.prototype
 for(const key of ['drawArrays','drawElements','drawArraysInstanced','drawElementsInstanced']){
  const draw=proto[key]
  proto[key]=function(...args){draws++;return draw.apply(this,args)}
 }
 function sample(t){
  if(draws){
   if(last)frames.push(t-last)
   last=t
   if(frames.length>120)frames.shift()
   if(frames.length){
    const p95=frames.slice().sort((a,b)=>a-b)[Math.floor(.95*frames.length)]
    meter.textContent= Math.round(1000*frames.length/frames.reduce((a,b)=>a+b))+' FPS | P95 '+p95.toFixed(1)+' ms | '+draws+' draws | n='+frames.length
   }
   draws=0
  }
  requestAnimationFrame(sample)
 }
 document.addEventListener('visibilitychange',()=>{last=0;frames=[]})
 requestAnimationFrame(sample)
})()
</script>"""
(web/'motion-profile.html').write_text(page.replace('</head>',probe+'</head>'))
