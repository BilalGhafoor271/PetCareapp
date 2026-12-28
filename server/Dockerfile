# The Petlee API. Built from the app/ folder: docker compose -f server/docker-compose.yml build
FROM node:24-alpine
WORKDIR /app
ENV NODE_ENV=production
COPY server/api/package.json server/api/package-lock.json ./
# no install scripts run (none of the packages need one)
RUN npm ci --omit=dev --ignore-scripts --no-audit --no-fund && npm cache clean --force
COPY server/api/src ./src
USER node
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s CMD wget -qO- http://127.0.0.1:8080/health || exit 1
CMD ["node", "src/main.ts"]
