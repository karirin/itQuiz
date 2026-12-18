#!/usr/bin/env node
// Operator-only. An authenticated dry run prints the confirmation for this exact draft.
const {execFileSync} = require('node:child_process');
const {readFileSync} = require('node:fs');
const {createHash} = require('node:crypto');
const project = 'itquiz-9b027';
const hash = parts => createHash('sha256').update(JSON.stringify(parts)).digest('hex');

async function run(args, request = fetch, getToken = () =>
  execFileSync('gcloud', ['auth', 'print-access-token'], {encoding: 'utf8'}).trim()) {
  const [uid, index, file, flag, confirm] = args;
  if (![3, 5].includes(args.length) || (args.length === 5 && flag !== '--send') ||
      !/^[A-Za-z0-9_-]{1,128}$/.test(uid) || !/^(0|[1-9]\d{0,7})$/.test(index)) {
    throw Error('node Scripts/support-reply.cjs UID 問い合わせ番号(0始まり) 本文.txt [--send 確認コード]');
  }
  const message = readFileSync(file, 'utf8').trim();
  if (!message || message.length > 5000) throw Error('本文は1〜5000文字にしてください');
  const headers = {Authorization: 'Bearer ' + getToken(), 'Content-Type': 'application/json'};
  const source = await request('https://' + project + '-default-rtdb.firebaseio.com/contacts/' +
    uid + '/' + index + '.json', {headers});
  if (!source.ok) throw Error('問い合わせ取得エラー ' + source.status);
  const inquiry = await source.json();
  if (typeof inquiry !== 'string' || !inquiry.trim() || inquiry.length > 100000) {
    throw Error('対象の問い合わせが見つかりません');
  }
  const id = hash([project, uid, index, inquiry]);
  const code = hash([id, message]).slice(0, 16);
  if (!flag) return {mode: '下書き・未送信', project, uid, index, inquiry, message, confirmation: code};
  if (confirm !== code) throw Error('宛先・問い合わせ・本文を再確認してください');
  const database = 'projects/' + project + '/databases/(default)/documents';
  const name = database + '/supportInboxes/' + uid + '/replies/' + id;
  const res = await request('https://firestore.googleapis.com/v1/' + database + ':commit', {
    method: 'POST', headers, body: JSON.stringify({writes: [{
      update: {name, fields: {message: {stringValue: message}, inquiry: {stringValue: inquiry}}},
      updateTransforms: [{fieldPath: 'sentAt', setToServerValue: 'REQUEST_TIME'}],
      currentDocument: {exists: false}
    }]})
  });
  if (res.status === 409) throw Error('送信済みのため重複送信しません');
  if (!res.ok) throw Error('Firestore 登録エラー ' + res.status);
  const {commitTime} = await res.json();
  return {mode: '返信を登録済み・受信未確認', uid, id, commitTime};
}
module.exports = {run};
if (require.main === module) run(process.argv.slice(2)).then(result => console.log(result))
  .catch(error => { console.error(error.message); process.exitCode = 1; });
