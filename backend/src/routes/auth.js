const crypto = require('node:crypto');
const express = require('express');
const bcrypt = require('bcryptjs');

const { signUserToken } = require('../middleware/auth');
const {
  registerSchema,
  loginSchema,
  validateBody,
} = require('../middleware/validate');
const {
  ForbiddenError,
  UnauthorizedError,
} = require('../utils/errors');
const { nowManilaIso } = require('../utils/timeManila');

function safeEqualInviteCode(provided, expected) {
  const a = Buffer.from(String(provided || ''), 'utf8');
  const b = Buffer.from(String(expected || ''), 'utf8');
  if (a.length !== b.length || a.length === 0) {
    return false;
  }
  return crypto.timingSafeEqual(a, b);
}

function serializeUser(user) {
  return {
    id: user.id,
    email: user.email,
    display_name: user.display_name ?? user.displayName ?? null,
    currency_code: user.currency_code ?? user.currencyCode ?? 'PHP',
  };
}

function createAuthRouter({ config, repo, authLimiter, apiLimiter, requireAuth }) {
  const router = express.Router();

  router.get('/config', apiLimiter, (_req, res) => {
    return res.status(200).json({
      invite_code_required: Boolean(config.inviteCode),
      timezone: 'Asia/Manila',
    });
  });

  router.post(
    '/register',
    authLimiter,
    validateBody(registerSchema),
    async (req, res, next) => {
      try {
        const body = req.validatedBody;
        if (
          config.inviteCode &&
          !safeEqualInviteCode(body.invite_code, config.inviteCode)
        ) {
          throw new ForbiddenError('Valid invite code is required to register.');
        }

        const passwordHash = await bcrypt.hash(
          body.password,
          config.bcryptRounds,
        );
        const user = await repo.createUser({
          id: crypto.randomUUID(),
          email: body.email,
          displayName: body.display_name,
          passwordHash,
          currencyCode: body.currency_code,
          nowIso: nowManilaIso(),
        });
        const token = signUserToken(user, config);
        return res.status(201).json({
          token,
          user: serializeUser(user),
        });
      } catch (err) {
        return next(err);
      }
    },
  );

  router.post(
    '/login',
    authLimiter,
    validateBody(loginSchema),
    async (req, res, next) => {
      try {
        const body = req.validatedBody;
        const user = await repo.findUserByEmail(body.email);
        if (!user) {
          // Perform dummy compare to keep response timing uniform against enumeration.
          await bcrypt.compare(
            body.password,
            '$2a$10$CwTycUXWue0Thq9StjUM0uJ8lA6oJ7yU1cQ3a7R2oP1K5uW3pR8aK',
          );
          throw new UnauthorizedError('Invalid email or password.');
        }

        const valid = await bcrypt.compare(body.password, user.password_hash);
        if (!valid) {
          throw new UnauthorizedError('Invalid email or password.');
        }

        const token = signUserToken(user, config);
        return res.status(200).json({
          token,
          user: serializeUser(user),
        });
      } catch (err) {
        return next(err);
      }
    },
  );

  router.get('/me', apiLimiter, requireAuth, (req, res) => {
    return res.status(200).json({ user: serializeUser(req.user) });
  });

  return router;
}

module.exports = { createAuthRouter };
