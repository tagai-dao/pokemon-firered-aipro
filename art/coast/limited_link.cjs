"use strict";
const {Transform} = require("node:stream");

// One loopback server per test. Share 12 Mbit/s across responses, with
// 100 ms before each body. Browser timers and physics run at normal speed.
let nextByteAt=0;
class LimitedLink extends Transform {
  _transform(chunk,encoding,done) {
    nextByteAt=Math.max(nextByteAt,performance.now())+chunk.length/1500;
    setTimeout(()=>done(null,chunk),Math.ceil(nextByteAt-performance.now()));
  }
}

module.exports=function pipeLimited(stream,res) {
  const link=new LimitedLink();
  res.on("close",()=>link.destroy());
  setTimeout(()=>{if(!res.destroyed)stream.pipe(link).pipe(res);},100);
};
