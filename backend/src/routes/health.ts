import { Router } from 'express';

export interface HealthDeps {
  pingDatabase: () => Promise<boolean>;
}

/** GET /api/health -> status da API e do banco. Usado no deploy e no CI. */
export function healthRouter(deps: HealthDeps): Router {
  const router = Router();

  router.get('/', async (_req, res) => {
    const banco = await deps.pingDatabase();
    res.status(banco ? 200 : 503).json({
      status: banco ? 'ok' : 'degradado',
      banco: banco ? 'conectado' : 'indisponível',
      versao: process.env.npm_package_version ?? 'dev',
    });
  });

  return router;
}
