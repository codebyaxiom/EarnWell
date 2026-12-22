const { loadEnv } = require('./config/env');
const { createRepository } = require('./db/repository');
const { createApp } = require('./app');

async function startServer() {
  const config = loadEnv();
  const repo = createRepository(config);
  await repo.init();

  const app = createApp({ config, repo });
  const server = app.listen(config.port, () => {
    // eslint-disable-next-line no-console
    console.log(
      `EarnWell API listening on http://localhost:${config.port} (driver=${config.dbDriver}, tz=${config.tz})`,
    );
  });

  const shutdown = async () => {
    server.close(async () => {
      await repo.close();
      process.exit(0);
    });
  };

  process.on('SIGINT', shutdown);
  process.on('SIGTERM', shutdown);
}

startServer().catch((err) => {
  // eslint-disable-next-line no-console
  console.error('Failed to start EarnWell API:', err);
  process.exit(1);
});
