// Read only the local gallery with a disposable Headless Shell profile.
const {chromium}=require('playwright');
const {pathToFileURL}=require('node:url');
const path=require('node:path');
const assert=require('node:assert/strict');
(async()=>{
 const browser=await chromium.launch({headless:true,args:['--disable-background-networking','--disable-sync','--disable-component-update','--disable-gpu','--mute-audio']});
 try{
  const page=await browser.newPage({serviceWorkers:'block'});
  const errors=[];
  page.on('pageerror',e=>errors.push(String(e)));
  page.on('requestfailed',r=>errors.push(r.url()));
  await page.route(/^https?:/,r=>r.abort());
  await page.goto(pathToFileURL(path.resolve(__dirname,'../../docs/coast/rc/index.html')).href);
  const check=async()=>page.evaluate(async()=>{
   await Promise.all([...document.images].map(x=>x.decode()));
   return [document.images.length,document.documentElement.scrollWidth<=innerWidth];
  });
  for(const [width,height] of [[1280,820],[390,844]]){
   await page.setViewportSize({width,height});
   await page.locator('#latest').click();
   assert.equal(await page.locator('#who option').count(),12);
   for(const key of await page.locator('#who option').evaluateAll(rows=>rows.map(r=>r.value))){
    await page.locator('#who').selectOption(key);
    for(const id of ['faceOld','faceStudio','faceWeb']){
     await page.locator('#'+id).click();
     assert.deepEqual(await check(),[13,true]);
    }
   }
   await page.locator('#added').click();
   assert.equal(await page.locator('#who option').count(),34);
   await page.locator('#everyone').click();
   assert.equal(await page.locator('#who option').count(),151);
   await page.locator('#who').selectOption('151');
   await page.locator('#next').click();
   assert.equal(await page.locator('#who').inputValue(),'1');
   await page.locator('#prev').click();
   await page.locator('#added').click();
   assert.equal(await page.locator('#location option').count(),51);
   assert.equal(await page.locator('#summary button').count(),51);
   for(const id of ['web','studio']){
    await page.locator('#'+id).click();
    await page.locator('#largest').click();
    assert.equal(await page.locator('#location').inputValue(),await page.evaluate(()=>rankedViews()[0].id));
    if(await page.locator('#reviewUp').isEnabled()){
     await page.locator('#reviewUp').click();
     assert(await page.evaluate(()=>rankedViews().find(r=>r.id===document.querySelector('#location').value).change>0));
    }
    for(const key of await page.locator('#location option').evaluateAll(rows=>rows.map(r=>r.value))){
     await page.locator('#location').selectOption(key);
     assert.deepEqual(await check(),[13,true]);
    }
   }
   await page.locator('#summary button').last().click();
   await page.locator('#studio').click();
   assert.match(await page.locator('#comparison img').last().getAttribute('src'),/-studio.webp$/);
   await page.locator('#web').click();
   assert.equal(await page.locator('#item option').count(),176);
   await page.locator('#lastModel').click();
   await page.locator('#nextModel').click();
   assert.deepEqual(await check(),[13,true]);
   console.log('Page ok',width,height);
  }
  assert.deepEqual(errors.filter(x=>!x.endsWith('.webp')&&!x.endsWith('.png')),[]);
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
