'use strict';
process.env.NODE_ENV = 'test';
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { criarApp, validar } = require('../src/app');

let server;
let base;

before(async () => {
  server = criarApp({ versao: 'test' });
  await new Promise((r) => server.listen(0, r));
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => server.close());

const valido = {
  courseId: 42,
  userEmail: 'aluna@unifaat.edu.br',
  type: 'grade_released',
  message: 'Sua nota da P2 de DevOps foi publicada',
};

const post = (corpo, rota = '/notifications/send') =>
  fetch(base + rota, { method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: typeof corpo === 'string' ? corpo : JSON.stringify(corpo) });

test('GET /health responde ok com versão', async () => {
  const r = await fetch(`${base}/health`);
  assert.equal(r.status, 200);
  const b = await r.json();
  assert.equal(b.status, 'ok');
  assert.equal(b.service, 'moodle-notifications');
  assert.equal(b.version, 'test');
});

test('POST /notifications/send cria notificação (201)', async () => {
  const r = await post(valido);
  assert.equal(r.status, 201);
  const b = await r.json();
  assert.match(b.id, /^[0-9a-f-]{36}$/);
  assert.equal(b.status, 'sent');
  assert.equal(b.courseId, 42);
});

test('aceita o prefixo /api usado pelo proxy', async () => {
  const r = await post({ ...valido, courseId: 7, type: 'enrolment' }, '/api/notifications/send');
  assert.equal(r.status, 201);
});

test('GET /notifications lista e filtra por tipo', async () => {
  const todas = await (await fetch(`${base}/notifications`)).json();
  assert.ok(todas.total >= 2);
  const notas = await (await fetch(`${base}/notifications?type=grade_released`)).json();
  assert.ok(notas.items.every((n) => n.type === 'grade_released'));
});

test('GET /notifications/course/:id filtra pelo curso', async () => {
  const b = await (await fetch(`${base}/notifications/course/7`)).json();
  assert.equal(b.courseId, 7);
  assert.equal(b.total, 1);
  assert.equal(b.items[0].type, 'enrolment');
});

test('rejeita JSON inválido (400)', async () => {
  const r = await post('{nao-e-json');
  assert.equal(r.status, 400);
});

test('rejeita payload sem campos obrigatórios (400 com detalhes)', async () => {
  const r = await post({ courseId: -1, userEmail: 'x', type: 'spam', message: '' });
  assert.equal(r.status, 400);
  const b = await r.json();
  assert.equal(b.detalhes.length, 4);
});

test('rejeita payload maior que 16 KB (413)', async () => {
  const r = await post({ ...valido, message: 'a'.repeat(20000) });
  assert.equal(r.status, 413);
});

test('rota desconhecida retorna 404', async () => {
  const r = await fetch(`${base}/nao-existe`);
  assert.equal(r.status, 404);
});

test('validar() aceita payload correto e recusa array', () => {
  assert.deepEqual(validar(valido), []);
  assert.deepEqual(validar([]), ['corpo deve ser um objeto JSON']);
});

test('health também responde pela rota do proxy (/api/notifications/health)', async () => {
  const r = await fetch(`${base}/api/notifications/health`);
  assert.equal(r.status, 200);
});
