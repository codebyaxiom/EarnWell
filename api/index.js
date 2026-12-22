const { loadEnv } = require('../backend/src/config/env');
const { createRepository } = require('../backend/src/db/repository');
const { createApp } = require('../backend/src/app');

let cachedAppPromise = null;

async function getApp() {
  if (!cachedAppPromise) {
    cachedAppPromise = (async () => {
      const config = loadEnv();
      const repo = createRepository(config);
      await repo.init();
      return createApp({ config, repo });
    })().catch((err) => {
      cachedAppPromise = null;
      throw err;
    });
  }
  return cachedAppPromise;
}

module.exports = async function handler(req, res) {
  const app = await getApp();
  return app(req, res);
};
