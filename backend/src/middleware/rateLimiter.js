/**
 * Per-client partitioned in-memory fixed-window rate limiter.
 * Never shares one global bucket across clients (Door 6 AppSec invariant).
 */
function createPerClientRateLimiter({
  windowMs,
  max,
  keyFn,
  message = 'Too many requests. Please slow down and retry later.',
}) {
  const buckets = new Map();
  let lastPrune = Date.now();

  function pruneExpired(now) {
    if (now - lastPrune < windowMs && buckets.size < 2000) {
      return;
    }
    lastPrune = now;
    for (const [key, bucket] of buckets.entries()) {
      if (now >= bucket.resetAt) {
        buckets.delete(key);
      }
    }
  }

  return function rateLimitMiddleware(req, res, next) {
    const now = Date.now();
    pruneExpired(now);

    const key = String(keyFn(req) || req.ip || 'unknown');
    let bucket = buckets.get(key);
    if (!bucket || now >= bucket.resetAt) {
      bucket = { count: 0, resetAt: now + windowMs };
      buckets.set(key, bucket);
    }

    bucket.count += 1;
    const remaining = Math.max(0, max - bucket.count);
    res.setHeader('X-RateLimit-Limit', String(max));
    res.setHeader('X-RateLimit-Remaining', String(remaining));
    res.setHeader('X-RateLimit-Reset', String(Math.ceil(bucket.resetAt / 1000)));

    if (bucket.count > max) {
      const retryAfterSeconds = Math.max(1, Math.ceil((bucket.resetAt - now) / 1000));
      res.setHeader('Retry-After', String(retryAfterSeconds));
      return res.status(429).json({
        error: 'RATE_LIMITED',
        message,
        retry_after_seconds: retryAfterSeconds,
      });
    }

    return next();
  };
}

function createLimiters() {
  return {
    authLimiter: createPerClientRateLimiter({
      windowMs: 5 * 60 * 1000,
      max: 10,
      keyFn: (req) => `auth:${req.ip}`,
      message: 'Too many authentication attempts. Try again shortly.',
    }),
    syncLimiter: createPerClientRateLimiter({
      windowMs: 60 * 1000,
      max: 60,
      keyFn: (req) => `sync:${req.user ? req.user.id : req.ip}`,
      message: 'Sync rate limit exceeded. Retrying with backoff is recommended.',
    }),
    apiLimiter: createPerClientRateLimiter({
      windowMs: 60 * 1000,
      max: 200,
      keyFn: (req) => `api:${req.user ? req.user.id : req.ip}`,
    }),
  };
}

module.exports = { createPerClientRateLimiter, createLimiters };
