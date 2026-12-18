const {run} = require('./support-reply.cjs');
const assert = require('node:assert/strict');
const host = process.env.FIRESTORE_EMULATOR_HOST;
assert.match(host || '', /^127\.0\.0\.1:\d+$/);
const project = 'demo-itquiz-support';
const root = 'http://' + host + '/v1/projects/' + project + '/databases/(default)/documents';
const args = ['alice', '0', __dirname + '/support-story-reply.txt'];
let posts = 0;
function request(url, options) {
  if (!options.method) {
    assert.match(url, /contacts\/(alice|bob)\/0.json$/);
    return Response.json('問い合わせ例');
  }
  posts++;
  const body = options.body.replaceAll('projects/itquiz-9b027/', 'projects/' + project + '/');
  return fetch(root + ':commit', {...options, body});
}
const execute = inputs => run(inputs, request, () => 'owner');
function client(uid) {
  const enc = obj => Buffer.from(JSON.stringify(obj)).toString('base64url');
  const token = enc({alg: 'none',typ:'JWT'}) + '.' + enc({sub:uid,user_id:uid,aud:project,
    iss:'https://securetoken.google.com/'+project,iat:Math.floor(Date.now()/1000),exp:Math.floor(Date.now()/1000)+600}) + '.';
  return uid ? {Authorization:'Bearer '+token} : {};
}
(async () => {
  const {confirmation, message} = await execute(args);
  const send = [...args, '--send', confirmation];
  await assert.rejects(execute(['bob', ...send.slice(1)]), /再確認/);
  await assert.rejects(execute([...args, '--send', 'wrong']), /再確認/);
  assert.equal(posts, 0);
  const {id} = await execute(send);
  await assert.rejects(execute(send), /重複/);
  const path = root + '/supportInboxes/alice/replies';
  for (const uid of ['alice','bob',null]) {
    const headers = client(uid);
    const status = uid === 'alice' ? 200 : 403;
    const list = await fetch(path+'?orderBy=sentAt%20desc', {headers});
    assert.equal(list.status, status);
    const doc = await fetch(path+'/'+id, {headers});
    assert.equal(doc.status, status);
    if (status === 200) {
      const {documents} = await list.json();
      assert.equal(documents.length, 1);
      const {fields} = await doc.json();
      assert.equal(fields.message.stringValue, message);
      assert.equal(fields.inquiry.stringValue, '問い合わせ例');
      assert.ok(fields.sentAt.timestampValue);
    }
    for (const key of ['new',id]) {
      const result = await fetch(path+'/'+key,{method:'PATCH',headers,body:JSON.stringify({fields:{}})});
      assert.equal(result.status,403);
    }
    assert.equal((await fetch(path+'/'+id,{method:'DELETE',headers})).status,403);
  }
  console.log('PASS: preview, confirmation, create once, query, get, write protection');
})().catch(e => {console.error(e); process.exitCode=1});
