// Понимает любую просьбу клиента и подбирает фигурки. Всё работает в браузере, ничего не отправляется на сервер.
import {pipeline, env} from 'https://cdn.jsdelivr.net/npm/@huggingface/transformers@4.3.2';
env.allowLocalModels = false;

let items, V1, V2, E, G, D = 384;
let DP;
const data = () => DP ??= (async () => {
  const [a, b, c] = await Promise.all([
    fetch('emoji.json').then(r => r.json()),
    fetch('emoji-vec.bin').then(r => r.arrayBuffer()),
    fetch('emoji-vec-en.bin').then(r => r.arrayBuffer())
  ]);
  items = a; V1 = new Int8Array(b); V2 = new Int8Array(c);
})();
const prog = w => { const s = {}; return x => {
  if (x.status === 'progress' && x.total) { s[x.file] = [x.loaded, x.total]; let L = 0, T = 0; for (const k in s) { L += s[k][0]; T += s[k][1] } postMessage({t: 'p', w, p: L / T}) }
}};
const emb = () => E ??= pipeline('feature-extraction', 'Xenova/multilingual-e5-small', {dtype: 'q8', progress_callback: prog('e')});
const gen = () => G ??= pipeline('text-generation', 'onnx-community/Qwen2.5-0.5B-Instruct', {dtype: 'q4f16', device: 'wasm', progress_callback: prog('g')});
const vec = async t => (await (await emb())(['query: ' + t], {pooling: 'mean', normalize: true})).tolist()[0];
function best(v, n = 3) {
  const r = [];
  for (let i = 0; i < items.length; i++) {
    let a = 0, b = 0;
    for (let j = 0, o = i * D; j < D; j++) { a += V1[o + j] * v[j]; b += V2[o + j] * v[j] }
    r.push([i, Math.max(a, b) / 400]);
  }
  return r.sort((x, y) => y[1] - x[1]).slice(0, n);
}
const SYS = 'You turn a cake decoration request into 1-3 simple physical objects that a pastry chef could model as small figures and that exist as emoji. Answer with short English nouns separated by commas. No explanations.';
const EX = [['Криштиану Роналду', 'soccer ball, soccer player, Portugal flag'], ['день рождения дочки', 'birthday cake, balloon, princess'], ['Тачки', 'red race car, trophy'], ['для папы рыбака', 'fishing pole, fish'], ['Человек-паук', 'spider, spider web, superhero'], ['Майнкрафт', 'pick, green square, video game'], ['Русалочка', 'mermaid, fish, shell']];

let Q = Promise.resolve();
onmessage = ({data: m}) => { Q = Q.then(() => handle(m)) };
async function handle(m) {
  try {
    await data();
    if (m.t === 'warm') { await emb(); postMessage({t: 'ready', w: 'e'}); return }
    if (m.t === 'warmg') { await gen(); postMessage({t: 'ready', w: 'g'}); return }
    const [top] = best(await vec(m.q), 1);
    if (top[1] >= .903) { postMessage({t: 'res', id: m.id, r: [top[0]], via: 'смысл'}); return }
    let nouns = [];
    try {
      postMessage({t: 'think', id: m.id});
      const g = await gen();
      const o = await g([{role: 'system', content: SYS}, ...EX.flatMap(([a, b]) => [{role: 'user', content: a}, {role: 'assistant', content: b}]), {role: 'user', content: m.q}], {max_new_tokens: 24, do_sample: false});
      nouns = o[0].generated_text.at(-1).content.split(/[,\n]/).map(x => x.replace(/[^\p{L}\p{N} '-]/gu, '').trim()).filter(x => x.length > 1).slice(0, 3);
    } catch (e) { postMessage({t: 'warn', m: String(e)}) }
    const r = [];
    for (const n of nouns) { const [b] = best(await vec(n), 1); if (b[1] > .84 && !r.includes(b[0])) r.push(b[0]) }
    postMessage({t: 'res', id: m.id, r: r.length ? r : [top[0]], via: r.length ? 'ИИ' : 'смысл', words: nouns});
  } catch (e) { postMessage({t: 'err', id: m.id, m: String(e)}) }
}
