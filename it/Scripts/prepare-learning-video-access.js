#!/usr/bin/env node
// Read existing speech caches only. Never synthesize or rewrite source lessons.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const {execFileSync} = require('node:child_process');
const [source, manifestFile, destination, videoDirectory = path.join(source, "app_videos"), revision = "", cutoffReference] = process.argv.slice(2);
if (!source || !manifestFile || !destination) throw new Error('source manifest destination required');
const catalog = JSON.parse(fs.readFileSync(manifestFile));
const report = [];
const existingCutoffs = cutoffReference ? new Map(JSON.parse(fs.readFileSync(cutoffReference)).map(r => [r.topic, r.lastFreeSentence])) : new Map();
function voiceFile(beat) {
  const key = crypto.createHash('md5').update('aivis1406575360x1.25p0.4trim15' + 44100 + 1 + (beat.tts || beat.text)).digest('hex').slice(0, 12);
  return path.join(source, 'cache', key + '.wav');
}
function duration(beat) {
  const wav = fs.readFileSync(voiceFile(beat));
  for (let p = 12; p + 8 <= wav.length;) {
    const length = wav.readUInt32LE(p + 4);
    if (wav.toString('ascii', p, p + 4) === 'data') return length / 2 / 44100;
    p += 8 + length + length % 2;
  }
  throw new Error('Invalid WAV');
}
for (const topic of catalog.topics) {
  const original = require(path.resolve(source, 'episodes', topic.id + '.js'));
  const episode = {...original, beats: original.beats.filter(b => b.scene !== 'cta')};
  const shorts = require(path.resolve(source, 'episodes', topic.id + '_shorts.js'));
  const firstTexts = new Set(shorts[0].beats.filter(b => !['hook', 'cta'].includes(b.scene) && !b.hold).map(b => b.tts || b.text));
  const matches = episode.beats.map((b, i) => firstTexts.has(b.tts || b.text) ? i : -1).filter(i => i >= 0);
  if (!matches.length) throw new Error('No first-short correspondence: ' + topic.id);
  // Some shorts move the main video's final recap into part one. Stop before
  // material unique to parts two/three instead of exposing that entire middle.
  const paidTexts = new Set(shorts.slice(1).flatMap(s => s.beats)
    .filter(b => !['hook', 'cta'].includes(b.scene) && !b.hold)
    .map(b => b.tts || b.text).filter(text => !firstTexts.has(text)));
  const firstPaid = episode.beats.findIndex((b, i) => i > matches[0] && paidTexts.has(b.tts || b.text));
  const reference = existingCutoffs.get(topic.id);
  const last = reference ? episode.beats.findIndex(b => b.text === reference)
    : Math.max(...matches.filter(i => firstPaid < 0 || i < firstPaid));
  if (last < 0) throw new Error('Existing preview sentence missing: ' + topic.id);
  if (last >= episode.beats.length - 1) throw new Error('No paid continuation: ' + topic.id);
  let t = 0.6;
  const timeline = episode.beats.map(beat => { const start = t; const speechEnd = t + duration(beat); t = speechEnd + .35 + (beat.pause || 0); return {start, speechEnd, end: t}; });
  const total = episode.endPad != null ? timeline.at(-1).speechEnd + episode.endPad : t + .5;
  // App exports can trim the trailing pause; confirm the actual sentence audio.
  if (Math.abs(total - topic.main.seconds) > 1) throw new Error('Timeline differs from published edition: ' + topic.id + ': ' + total + ' / ' + topic.main.seconds);
  // Sub-millisecond rounding of sentence starts can shift consonants by half a
  // sample at 2 kHz. Check AP speech at finer resolution with the same tolerance.
  const rate = topic.id.startsWith('ap_') ? 8000 : 2000;
  function samples(file) {
    const pcm = execFileSync('ffmpeg', ['-v', 'error', '-threads', '1', '-i', file, '-vn', '-ac', '1', '-ar', String(rate), '-f', 's16le', 'pipe:1'], {maxBuffer: rate * 2 * Math.ceil(total + 2)});
    return new Int16Array(pcm.buffer, pcm.byteOffset, pcm.length / 2);
  }
  const audio = samples(path.join(videoDirectory, topic.main.file));
  const voice = samples(voiceFile(episode.beats[last]));
  const n = Math.min(rate, voice.length);
  const voiceStart = voice.length - n;
  const expected = Math.round(timeline[last].start * rate + voiceStart);
  let best = -1, position = 0;
  let voicePower = 0;
  for (let j = 0; j < n; j++) voicePower += voice[voiceStart + j] ** 2;
  for (let i = Math.max(0, expected - rate); i < Math.min(audio.length - n, expected + rate); i++) {
    let dot = 0, power = 0;
    for (let j = 0; j < n; j++) { const a = audio[i + j]; dot += a * voice[voiceStart + j]; power += a * a; }
    const score = dot / Math.sqrt(power * voicePower);
    if (score > best) { best = score; position = i; }
  }
  if (best < .60 || Math.abs(position - expected) > rate / 10) throw new Error('Published speech alignment failed: ' + topic.id + ' ' + best + ' offset=' + (position - expected));
  // End after the final matching sentence, before the following paid sentence.
  const seconds = Math.ceil(((position + n) / rate + .15) * 30) / 30;
  topic.main.access = 'premium';
  const suffix = revision ? '_' + revision : (['raid', 'pubkey'].includes(topic.id) ? '_v2' : '');
  topic.main.preview = {file: topic.id + '_preview' + suffix + '.mp4', seconds};
  if (revision) topic.main.file = topic.id + '_' + revision + '.mp4';
  topic.shorts.forEach((clip, i) => { clip.access = i === 0 ? 'free' : 'premium'; });
  report.push({topic: topic.id, seconds, matchedBeat: last, lastFreeSentence: episode.beats[last].text, nextSentence: episode.beats[last + 1].text, alignment: best, calculatedSeconds: total, publishedSeconds: topic.main.seconds});
}
fs.mkdirSync(destination, {recursive: true});
fs.writeFileSync(path.join(destination, 'manifest.json'), JSON.stringify(catalog, null, 2) + '\n');
fs.writeFileSync(path.join(destination, 'cutoffs.json'), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify({topics: report.length, previewSeconds: report.map(r => [r.topic, Number(r.seconds.toFixed(3))])}));
