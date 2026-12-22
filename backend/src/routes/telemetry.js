const crypto = require('node:crypto');
const express = require('express');
const { telemetrySchema, validateBody } = require('../middleware/validate');
const { nowManilaIso } = require('../utils/timeManila');

function createTelemetryRouter({ repo, optionalAuth }) {
  const router = express.Router();

  router.post(
    '/report',
    optionalAuth,
    validateBody(telemetrySchema),
    async (req, res, next) => {
      try {
        const id = crypto.randomUUID();
        const body = req.validatedBody;
        await repo.insertTelemetryLog({
          id,
          userId: req.user ? req.user.id : null,
          source: body.source,
          level: body.level,
          code: body.code,
          message: body.message,
          metadata: body.metadata,
          createdAt: nowManilaIso(),
        });
        return res.status(201).json({ ok: true, id });
      } catch (err) {
        return next(err);
      }
    },
  );

  return router;
}

module.exports = { createTelemetryRouter };
