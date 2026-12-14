import cors from 'cors';
import express, { type Express } from 'express';
import { errorHandler, notFound } from './middleware/errors.js';
import { healthRouter, type HealthDeps } from './routes/health.js';

export interface AppDeps extends HealthDeps {
  corsOrigin: string;
}

/**
 * Monta a aplicação Express. As dependências (banco etc.) entram por
 * parâmetro para que os testes possam trocar por versões falsas.
 */
export function createApp(deps: AppDeps): Express {
  const app = express();

  app.use(cors({ origin: deps.corsOrigin }));
  app.use(express.json({ limit: '1mb' }));

  app.use('/api/health', healthRouter(deps));
  // Próximas rotas (dia 13): /api/estoque, /api/lotes, /api/notas, /api/alertas
  // Agente (dia 14): /api/assistente

  app.use(notFound);
  app.use(errorHandler);

  return app;
}
