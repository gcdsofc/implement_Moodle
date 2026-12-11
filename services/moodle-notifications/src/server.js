'use strict';
const { criarApp } = require('./app');

const PORT = Number(process.env.PORT) || 3001;
const server = criarApp();

server.listen(PORT, () => {
  process.stdout.write(JSON.stringify({ ts: new Date().toISOString(), nivel: 'info',
    msg: `moodle-notifications ouvindo na porta ${PORT}` }) + '\n');
});

// encerramento gracioso (docker stop envia SIGTERM)
for (const sinal of ['SIGTERM', 'SIGINT']) {
  process.on(sinal, () => server.close(() => process.exit(0)));
}
