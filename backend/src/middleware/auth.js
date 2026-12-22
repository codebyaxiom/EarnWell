const jwt = require('jsonwebtoken');
const { UnauthorizedError } = require('../utils/errors');

function signUserToken(user, config) {
  return jwt.sign(
    {
      sub: user.id,
      email: user.email,
      gtv: config.tokenVersion,
      tv: user.token_version,
    },
    config.jwtSecret,
    {
      expiresIn: '90d',
      algorithm: 'HS256',
    },
  );
}

function extractBearerToken(req) {
  const header = req.headers.authorization;
  if (!header || typeof header !== 'string') {
    return null;
  }
  const match = /^Bearer\s+(.+)$/i.exec(header.trim());
  return match ? match[1].trim() : null;
}

/**
 * Verifies JWT signature, global TOKEN_VERSION kill-switch, and live per-user
 * `users.token_version` from the database before populating `req.user`.
 */
function createAuthMiddleware({ config, repo }) {
  async function requireAuth(req, _res, next) {
    try {
      const token = extractBearerToken(req);
      if (!token) {
        throw new UnauthorizedError('Missing Bearer authentication token.');
      }

      let payload;
      try {
        payload = jwt.verify(token, config.jwtSecret, {
          algorithms: ['HS256'],
        });
      } catch {
        throw new UnauthorizedError('Invalid or expired authentication token.');
      }

      if (payload.gtv !== config.tokenVersion) {
        throw new UnauthorizedError('Session revoked. Please sign in again.');
      }

      const user = await repo.findUserById(payload.sub);
      if (!user || user.token_version !== payload.tv) {
        throw new UnauthorizedError('Session revoked. Please sign in again.');
      }

      req.user = {
        id: user.id,
        email: user.email,
        displayName: user.display_name,
        currencyCode: user.currency_code,
      };
      return next();
    } catch (err) {
      return next(err);
    }
  }

  async function optionalAuth(req, _res, next) {
    const token = extractBearerToken(req);
    if (!token) {
      return next();
    }
    try {
      const payload = jwt.verify(token, config.jwtSecret, {
        algorithms: ['HS256'],
      });
      if (payload.gtv === config.tokenVersion) {
        const user = await repo.findUserById(payload.sub);
        if (user && user.token_version === payload.tv) {
          req.user = {
            id: user.id,
            email: user.email,
            displayName: user.display_name,
            currencyCode: user.currency_code,
          };
        }
      }
    } catch {
      // Optional auth ignores invalid tokens cleanly.
    }
    return next();
  }

  return { requireAuth, optionalAuth };
}

module.exports = { signUserToken, createAuthMiddleware };
