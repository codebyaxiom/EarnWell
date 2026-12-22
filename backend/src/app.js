const express = require('express');
const helmet = require('helmet');
const cors = require('cors');

const { createLimiters } = require('./middleware/rateLimiter');
const { createAuthMiddleware } = require('./middleware/auth');
const { createSystemRouter } = require('./routes/system');
const { createTelemetryRouter } = require('./routes/telemetry');
const { createAuthRouter } = require('./routes/auth');
const { createSyncRouter } = require('./routes/sync');
const { AppError } = require('./utils/errors');

function createApp({ config, repo }) {
  const app = express();

  // Required behind Vercel / reverse proxies so req.ip reflects the real client IP.
  app.set('trust proxy', 1);
  app.disable('x-powered-by');

  app.use(helmet());
  if (config.corsOrigins.length > 0) {
    app.use(
      cors({
        origin: config.corsOrigins,
        credentials: false,
      }),
    );
  }
  app.use(express.json({ limit: '2mb' }));

  const limiters = createLimiters();
  const { requireAuth, optionalAuth } = createAuthMiddleware({ config, repo });

  app.use('/api/system', limiters.apiLimiter, createSystemRouter({ repo }));
  app.use(
    '/api/telemetry',
    limiters.apiLimiter,
    createTelemetryRouter({ repo, optionalAuth }),
  );
  app.use(
    '/api/auth',
    createAuthRouter({
      config,
      repo,
      authLimiter: limiters.authLimiter,
      apiLimiter: limiters.apiLimiter,
      requireAuth,
    }),
  );
  app.use(
    '/api/sync',
    createSyncRouter({
      repo,
      requireAuth,
      syncLimiter: limiters.syncLimiter,
    }),
  );

  app.use((_req, res) => {
    return res.status(404).json({
      error: 'NOT_FOUND',
      message: 'Endpoint not found.',
    });
  });

  // eslint-disable-next-line no-unused-vars
  app.use((err, _req, res, _next) => {
    if (err && err.type === 'entity.parse.failed') {
      return res.status(400).json({
        error: 'BAD_JSON',
        message: 'Malformed JSON request body.',
      });
    }
    if (err instanceof AppError) {
      return res.status(err.statusCode).json({
        error: err.code,
        message: err.message,
        ...(err.details ? { details: err.details } : {}),
      });
    }

    if (!config.isProduction) {
      // eslint-disable-next-line no-console
      console.error('[EarnWell API Error]', err);
    }
    return res.status(500).json({
      error: 'INTERNAL_ERROR',
      message: 'Internal server error.',
    });
  });

  return app;
}

module.exports = { createApp };
