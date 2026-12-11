# moodle-notifications — imagem de produção (Aula 13)
# Sem dependências npm: uma única etapa enxuta já basta (nada para compilar).
FROM node:22-alpine

# patches de segurança do Alpine (o scan do ECR na aula 09 mostrou CVEs na base sem isso)
RUN apk upgrade --no-cache

ENV NODE_ENV=production PORT=3001
WORKDIR /app

COPY --chown=node:node package.json ./
COPY --chown=node:node src ./src

ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION}
LABEL org.opencontainers.image.title="moodle-notifications" \
      org.opencontainers.image.source="https://github.com/gcdsofc/implement_Moodle"

# usuário sem privilégios (já existe na imagem oficial do Node)
USER node
EXPOSE 3001

HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:3001/health || exit 1

CMD ["node", "src/server.js"]
