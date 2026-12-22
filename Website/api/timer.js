'use strict';
const {parse,decide} = require('../decision.js');
module.exports = function timer(req,res) {
  res.setHeader('Cache-Control','private, no-store');
  if(req.method!=='POST') {
    res.setHeader('Allow','POST');
    return res.status(405).end();
  }
  if(!/^application\/json(?:;|$)/i.test(req.headers['content-type']||'')) return res.status(415).end();
  if(Number(req.headers['content-length'])>2048) return res.status(413).end();
  let result;
  try {
    const data=req.body;
    if(JSON.stringify(data).length>2048) return res.status(413).end();
    result=decide(data?.text===undefined?data:parse(data.text)?.request);
  } catch { return res.status(400).end(); }
  if(!result) return res.status(422).json({error:'unrecognized_timer'});
  return res.status(200).json(result);
};
