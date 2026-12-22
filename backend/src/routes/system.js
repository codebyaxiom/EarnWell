const express = require('express');
const { nowManilaIso } = require('../utils/timeManila');

function createSystemRouter({ repo }) {
  const router = express.Router();

  router.get('/health', async (_req, res) => {
    try {
      const dbMetrics = await repo.measureHealth();
      const mem = process.memoryUsage();
      return res.status(200).json({
        status: 'healthy',
        uptime: Number(process.uptime().toFixed(2)),
        db_read_ms: dbMetrics.db_read_ms,
        db_write_ms: dbMetrics.db_write_ms,
        memory: {
          rss_mb: Number((mem.rss / 1048576).toFixed(2)),
          heap_used_mb: Number((mem.heapUsed / 1048576).toFixed(2)),
        },
        timestamp_manila: nowManilaIso(),
      });
    } catch (err) {
      // eslint-disable-next-line no-console
      console.error('[EarnWell Health Error]', err && err.code, err && err.message);
      return res.status(503).json({
        status: 'unhealthy',
        timestamp_manila: nowManilaIso(),
      });
    }
  });

  return router;
}

module.exports = { createSystemRouter };
