'use strict';
// moodle-notifications — microserviço de notificações do Moodle (Aula 13)
// Recebe eventos do Moodle (matrícula, nota, prazo de atividade) e registra a
// notificação que seria enviada ao aluno (simula e-mail/SMS).
// Sem dependências externas: só o módulo http do Node.

const http = require('node:http');
const { randomUUID } = require('node:crypto');

const TIPOS = new Set(['enrolment', 'grade_released', 'assignment_due', 'course_updated']);
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const MAX_BODY = 16 * 1024;

function log(nivel, msg, extra = {}) {
  // log estruturado (JSON), uma linha por evento
  if (process.env.NODE_ENV === 'test') return;
  process.stdout.write(JSON.stringify({ ts: new Date().toISOString(), nivel, msg, ...extra }) + '\n');
}

function responder(res, status, corpo) {
  const json = JSON.stringify(corpo);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(json),
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(json);
}

function lerCorpo(req) {
  return new Promise((resolve, reject) => {
    let tamanho = 0;
    let partes = [];
    req.on('data', (c) => {
      tamanho += c.length;
      if (tamanho > MAX_BODY * 64) {
        req.destroy(); // abuso: corta a conexão sem ler o resto
        return;
      }
      // acima do limite: continua drenando (descartando) para conseguir responder 413
      if (tamanho > MAX_BODY) partes = [];
      else partes.push(c);
    });
    req.on('end', () => {
      if (tamanho > MAX_BODY) reject(Object.assign(new Error('payload muito grande'), { status: 413 }));
      else resolve(Buffer.concat(partes).toString('utf8'));
    });
    req.on('error', reject);
  });
}

function validar(dados) {
  const erros = [];
  if (!dados || typeof dados !== 'object' || Array.isArray(dados)) return ['corpo deve ser um objeto JSON'];
  if (!Number.isInteger(dados.courseId) || dados.courseId <= 0) erros.push('courseId deve ser inteiro positivo');
  if (typeof dados.userEmail !== 'string' || !EMAIL_RE.test(dados.userEmail)) erros.push('userEmail inválido');
  if (!TIPOS.has(dados.type)) erros.push(`type deve ser um de: ${[...TIPOS].join(', ')}`);
  if (typeof dados.message !== 'string' || !dados.message.trim() || dados.message.length > 500) {
    erros.push('message obrigatória (até 500 caracteres)');
  }
  return erros;
}

function criarApp({ versao = process.env.APP_VERSION || 'dev' } = {}) {
  const notificacoes = [];
  const inicio = Date.now();

  async function rotear(req, res) {
    const url = new URL(req.url, 'http://localhost');
    // aceita o prefixo usado pelo proxy do Moodle (/api/notifications/...)
    const caminho = url.pathname.replace(/^\/api/, '').replace(/\/+$/, '') || '/';

    if (req.method === 'GET' && (caminho === '/health' || caminho === '/notifications/health')) {
      return responder(res, 200, {
        status: 'ok',
        service: 'moodle-notifications',
        version: versao,
        uptime_s: Math.round((Date.now() - inicio) / 1000),
        total: notificacoes.length,
      });
    }

    if (req.method === 'POST' && caminho === '/notifications/send') {
      let dados;
      try {
        dados = JSON.parse(await lerCorpo(req));
      } catch (e) {
        return responder(res, e.status || 400, { error: e.status ? e.message : 'JSON inválido' });
      }
      const erros = validar(dados);
      if (erros.length) return responder(res, 400, { error: 'validação', detalhes: erros });

      const n = {
        id: randomUUID(),
        courseId: dados.courseId,
        userEmail: dados.userEmail,
        type: dados.type,
        message: dados.message.trim(),
        channel: 'email',
        status: 'sent',
        createdAt: new Date().toISOString(),
      };
      notificacoes.push(n);
      // e-mail mascarado no log (não vaza dado pessoal)
      log('info', 'notificacao enviada', { id: n.id, courseId: n.courseId, type: n.type,
        to: n.userEmail.replace(/^(.).*(@.*)$/, '$1***$2') });
      return responder(res, 201, n);
    }

    if (req.method === 'GET' && caminho === '/notifications') {
      const tipo = url.searchParams.get('type');
      const lista = tipo ? notificacoes.filter((n) => n.type === tipo) : notificacoes;
      return responder(res, 200, { total: lista.length, items: lista });
    }

    const m = caminho.match(/^\/notifications\/course\/(\d+)$/);
    if (req.method === 'GET' && m) {
      const lista = notificacoes.filter((n) => n.courseId === Number(m[1]));
      return responder(res, 200, { courseId: Number(m[1]), total: lista.length, items: lista });
    }

    return responder(res, 404, { error: 'rota não encontrada' });
  }

  return http.createServer((req, res) => {
    rotear(req, res).catch((e) => {
      log('error', 'erro interno', { erro: e.message });
      responder(res, 500, { error: 'erro interno' });
    });
  });
}

module.exports = { criarApp, validar };
