const express = require('express');
const { syncSchema, validateBody } = require('../middleware/validate');
const { nowManilaIso } = require('../utils/timeManila');

function createSyncRouter({ repo, requireAuth, syncLimiter }) {
  const router = express.Router();

  router.post(
    '/',
    requireAuth,
    syncLimiter,
    validateBody(syncSchema),
    async (req, res, next) => {
      try {
        const { since, changes } = req.validatedBody;
        const result = await repo.syncUserData({
          userId: req.user.id,
          since,
          changes,
          serverNowIso: nowManilaIso(),
        });
        return res.status(200).json(result);
      } catch (err) {
        return next(err);
      }
    },
  );

  return router;
}

module.exports = { createSyncRouter };
