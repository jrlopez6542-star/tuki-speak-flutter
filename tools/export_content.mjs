// tools/export_content.mjs — Exportación reproducible del contenido de la PWA
// tuki-speak a assets/content/course.json (misión TUKI-FLUTTER-F0, I-06).
//
// Fuente (SOLO LECTURA, nunca se edita): clon de jrlopez6542-star/tuki-speak,
// rama main, commit 6c96a03c (producción v2.45.1).
//
// Qué extrae (literales JS estáticos, por coincidencia de delimitadores
// balanceados + eval del literal; las cadenas se preservan byte-exactas: sin
// normalizar apóstrofos ’, IPA, «», — ni escapes; sin reordenar; sin recortar):
//   - COURSE            src/main.js  (literal inicial u0–u7 + COURSE.push(...) u8–u16)
//   - STORIES           src/content-new.js
//   - IDIOMS            src/content-new.js  (tuplas [en, es, exEn, exEs, reg])
//   - RADIO_EPISODES    src/content-new.js
//   - MOUTHS            src/ui.js    (diagramas de boca por id de lección)
//   - MOUTH_GUIDES      src/ui.js    (guías anatómicas th/v/r/l/sh)
//
// Derivaciones aplicadas (idénticas a la PWA, no inventadas):
//   - Lecciones vocabulario: ex/sents se precalculan como en src/main.js:553:
//       l.ex = items.map([i0, i1]);  l.sents = items.map([i2, i3]).
//   - Índice de lecciones como en src/main.js:565-567: cada lección recibe
//       unitId (su unidad), li (posición dentro de la unidad) e idx (índice
//       global 0..49 en el orden del curso).
//
// Excluido a propósito (D-07): TC_BANK (155 ítems, fuera del MVP). Este script
// NUNCA lo lee ni lo exporta.
//
// Uso:
//   node tools/export_content.mjs [--src /ruta/pwa] [--out ruta/course.json]
// Defaults: --src /tmp/tuki-f0-src, --out <repo>/assets/content/course.json
// El script falla (salida != 0) si algún conteo del contrato no coincide:
// 17 unidades, 50 lecciones (28 fonética + 12 diálogo + 10 vocabulario),
// 12 historias, 8 episodios de radio, 101 modismos, 76 preguntas quiz de
// lección. Los conteos se imprimen siempre al final.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// ---------------------------------------------------------------------------
// Argumentos
// ---------------------------------------------------------------------------
const toolsDir = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(toolsDir, '..');
const args = process.argv.slice(2);
function argValue(name, def) {
  const i = args.indexOf(name);
  return i >= 0 && i + 1 < args.length ? args[i + 1] : def;
}
const srcDir = argValue('--src', '/tmp/tuki-f0-src');
const outFile = path.resolve(
  argValue('--out', path.join(repoRoot, 'assets', 'content', 'course.json')),
);

// Conteos del contrato (PWA main 6c96a03c). Si la PWA cambia, estos conteos
// deben re-verificarse antes de actualizarlos (ACCEPTANCE-001, F0-T06).
const EXPECTED = {
  units: 17,
  lessons: 50,
  phonetic: 28,
  dialog: 12,
  vocab: 10,
  stories: 12,
  radio: 8,
  idioms: 101,
  lessonQuiz: 76,
  storyQuiz: 36,
  radioQuiz: 24,
  mouths: 18,
  mouthGuides: 5,
};

// ---------------------------------------------------------------------------
// Extracción de literales: escáner que salta strings ('..."...`...),
// comentarios // y /* */ y escapes, y empareja delimitadores [ ] { } ( ).
// Sin esto, un corchete dentro de una cadena (p. ej. «[en, es]» en un texto)
// cortaría el literal antes de tiempo.
// ---------------------------------------------------------------------------
function extractBalanced(src, startIdx) {
  const open = src[startIdx];
  const match = { '[': ']', '{': '}', '(': ')' };
  if (!(open in match)) throw new Error(`extractBalanced: no abre en ${startIdx}`);
  const stack = [open];
  let k = startIdx + 1;
  let quote = null;
  let esc = false;
  let lineComment = false;
  let blockComment = false;
  for (; k < src.length; k++) {
    const ch = src[k];
    const nx = src[k + 1];
    if (lineComment) {
      if (ch === '\n') lineComment = false;
      continue;
    }
    if (blockComment) {
      if (ch === '*' && nx === '/') {
        blockComment = false;
        k++;
      }
      continue;
    }
    if (quote) {
      if (esc) {
        esc = false;
        continue;
      }
      if (ch === '\\') {
        esc = true;
        continue;
      }
      if (ch === quote) quote = null;
      continue;
    }
    if (ch === '/' && nx === '/') {
      lineComment = true;
      k++;
      continue;
    }
    if (ch === '/' && nx === '*') {
      blockComment = true;
      k++;
      continue;
    }
    if (ch === "'" || ch === '"' || ch === '`') {
      quote = ch;
      continue;
    }
    if (ch === '[' || ch === '{' || ch === '(') {
      stack.push(ch);
    } else if (ch === ']' || ch === '}' || ch === ')') {
      const o = stack.pop();
      if (match[o] !== ch) throw new Error(`Delimitador no emparejado en offset ${k}`);
      if (stack.length === 0) break;
    }
  }
  if (stack.length !== 0) throw new Error('Literal sin cerrar');
  return { text: src.slice(startIdx, k + 1), end: k + 1 };
}

function extractAfter(src, marker) {
  const i = src.indexOf(marker);
  if (i < 0) throw new Error(`Marcador no encontrado: ${marker}`);
  let j = i + marker.length;
  while (j < src.length && src[j] !== '[' && src[j] !== '{') j++;
  if (j >= src.length) throw new Error(`Sin literal tras: ${marker}`);
  return extractBalanced(src, j);
}

// eval de un literal JS. Los literales de objeto necesitan paréntesis para
// que eval no los confunda con un bloque.
function evalLiteral(text) {
  const t = text.trim();
  return t.startsWith('{') ? eval(`(${t})`) : eval(t);
}

// ---------------------------------------------------------------------------
// Lectura de fuentes
// ---------------------------------------------------------------------------
const mainJs = fs.readFileSync(path.join(srcDir, 'src', 'main.js'), 'utf8');
const contentJs = fs.readFileSync(path.join(srcDir, 'src', 'content-new.js'), 'utf8');
const uiJs = fs.readFileSync(path.join(srcDir, 'src', 'ui.js'), 'utf8');

// COURSE: literal inicial (u0–u7) + cada COURSE.push(...) posterior (u8–u16).
// El literal inicial NO contiene el curso completo: hay un COURSE.push() con
// el «CONTENIDO ADICIONAL (v2)». Sin él solo se exportarían 8 unidades.
const course = evalLiteral(extractAfter(mainJs, 'export const COURSE').text);
{
  let from = 0;
  for (;;) {
    const i = mainJs.indexOf('COURSE.push(', from);
    if (i < 0) break;
    const paren = mainJs.indexOf('(', i);
    const r = extractBalanced(mainJs, paren);
    const pushed = evalLiteral(`[${r.text.slice(1, -1)}]`);
    course.push(...pushed);
    from = r.end;
  }
}

const stories = evalLiteral(extractAfter(contentJs, 'export const STORIES').text);
const idiomsRaw = evalLiteral(extractAfter(contentJs, 'export const IDIOMS').text);
const radio = evalLiteral(extractAfter(contentJs, 'export const RADIO_EPISODES').text);
const mouths = evalLiteral(extractAfter(uiJs, 'export const MOUTHS').text);
const mouthGuides = evalLiteral(extractAfter(uiJs, 'export const MOUTH_GUIDES').text);

// ---------------------------------------------------------------------------
// Transformación (derivaciones de la PWA, sin tocar los strings)
// ---------------------------------------------------------------------------
let lessonIdx = 0;
let lessonQuizTotal = 0;
const typeCount = { phonetic: 0, dialog: 0, vocab: 0 };
const units = course.map((u) => {
  const lessons = u.lessons.map((l, li) => {
    const type = l.type ?? 'phonetic';
    typeCount[type] = (typeCount[type] ?? 0) + 1;
    // src/main.js:553 — vocabulario: ex/sents se derivan de items.
    let ex = l.ex;
    let sents = l.sents;
    if (l.type === 'vocab') {
      ex = l.items.map((it) => [it[0], it[1]]);
      sents = l.items.map((it) => [it[2], it[3]]);
    }
    if (Array.isArray(l.quiz)) lessonQuizTotal += l.quiz.length;
    // Orden canónico de campos; solo se incluyen los que existen en origen
    // (más unitId/idx/li derivados y ex/sents precalculados en vocabulario).
    // type se omite en fonética, como en la PWA (sin type = fonética).
    const out = { id: l.id, unitId: u.id, idx: lessonIdx++, li };
    if (l.type !== undefined) out.type = l.type;
    out.sound = l.sound;
    out.title = l.title;
    out.icon = l.icon;
    if (l.expl !== undefined) out.expl = l.expl;
    if (l.mouth !== undefined) out.mouth = l.mouth;
    if (l.pairLabels !== undefined) out.pairLabels = l.pairLabels;
    if (ex !== undefined) out.ex = ex;
    if (l.pairs !== undefined) out.pairs = l.pairs;
    if (l.quiz !== undefined) out.quiz = l.quiz;
    if (sents !== undefined) out.sents = sents;
    if (l.scene !== undefined) out.scene = l.scene;
    if (l.lines !== undefined) out.lines = l.lines;
    if (l.items !== undefined) out.items = l.items;
    return out;
  });
  return {
    id: u.id,
    title: u.title,
    icon: u.icon,
    color: u.color,
    desc: u.desc,
    guide: u.guide,
    lessons,
  };
});

// IDIOMS: tupla [en, es, exEn, exEs, reg] -> objeto con index = posición.
// El orden es EXACTO y significativo (el «modismo del día» depende de él).
const idioms = idiomsRaw.map((e, index) => ({
  index,
  en: e[0],
  es: e[1],
  exEn: e[2],
  exEs: e[3],
  reg: e[4],
}));

const storyQuizTotal = stories.reduce((n, s) => n + s.qs.length, 0);
const radioQuizTotal = radio.reduce((n, r) => n + r.qs.length, 0);

const doc = {
  contentVersion: 1,
  appVersion: '2.45.1',
  units,
  stories,
  idioms,
  radio,
  mouths,
  mouthGuides,
};

// ---------------------------------------------------------------------------
// Verificación del contrato antes de escribir
// ---------------------------------------------------------------------------
const counts = {
  units: units.length,
  lessons: lessonIdx,
  phonetic: typeCount.phonetic,
  dialog: typeCount.dialog,
  vocab: typeCount.vocab,
  stories: stories.length,
  radio: radio.length,
  idioms: idioms.length,
  lessonQuiz: lessonQuizTotal,
  storyQuiz: storyQuizTotal,
  radioQuiz: radioQuizTotal,
  mouths: Object.keys(mouths).length,
  mouthGuides: Object.keys(mouthGuides).length,
};
const failures = Object.entries(EXPECTED)
  .filter(([k, v]) => counts[k] !== v)
  .map(([k, v]) => `  ${k}: esperado ${v}, obtenido ${counts[k]}`);
if (failures.length > 0) {
  console.error('CONTEOS NO COINCIDEN CON EL CONTRATO (PWA main 6c96a03c):');
  console.error(failures.join('\n'));
  console.error('No se escribió el archivo. Revisar la fuente antes de continuar.');
  process.exit(1);
}

fs.mkdirSync(path.dirname(outFile), { recursive: true });
fs.writeFileSync(outFile, `${JSON.stringify(doc, null, 2)}\n`, 'utf8');

console.log(`Fuente: ${srcDir}`);
console.log(`Salida: ${outFile}`);
console.log(`contentVersion: 1, appVersion: 2.45.1`);
console.log(`Unidades: ${counts.units}`);
console.log(`Lecciones: ${counts.lessons} (fonética ${counts.phonetic}, diálogo ${counts.dialog}, vocabulario ${counts.vocab})`);
console.log(`Historias: ${counts.stories} (preguntas: ${counts.storyQuiz})`);
console.log(`Radio: ${counts.radio} (preguntas: ${counts.radioQuiz})`);
console.log(`Modismos: ${counts.idioms}`);
console.log(`Preguntas quiz de lección: ${counts.lessonQuiz}`);
console.log(`Diagramas de boca (MOUTHS): ${counts.mouths} lecciones`);
console.log(`Guías de boca (MOUTH_GUIDES): ${counts.mouthGuides}`);
console.log('OK');
