import 'dotenv/config';
import { z } from 'zod';

/**
 * Todas as variáveis de ambiente passam por aqui e são validadas na
 * inicialização. Se faltar algo obrigatório, o servidor nem sobe.
 * Segredos NUNCA vão para o código nem para o frontend: só para o .env.
 */
const schema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().int().positive().default(3000),
  CORS_ORIGIN: z.string().default('http://localhost:5173'),

  DB_HOST: z.string().default('localhost'),
  DB_PORT: z.coerce.number().int().positive().default(3306),
  DB_USER: z.string().default('root'),
  DB_PASSWORD: z.string().default(''),
  DB_NAME: z.string().default('estoque_ia'),

  // Provedor e modelo do LLM são configuráveis (requisito do projeto)
  LLM_PROVIDER: z.enum(['anthropic', 'openai']).default('anthropic'),
  LLM_MODEL: z.string().default('claude-haiku-4-5'),
  LLM_API_KEY: z.string().optional(),
  AGENT_MAX_ITERATIONS: z.coerce.number().int().min(1).max(20).default(6),
});

export type Env = z.infer<typeof schema>;

export function loadEnv(source: NodeJS.ProcessEnv = process.env): Env {
  const parsed = schema.safeParse(source);
  if (!parsed.success) {
    const problemas = parsed.error.issues
      .map((i) => `  - ${i.path.join('.')}: ${i.message}`)
      .join('\n');
    throw new Error(`Variáveis de ambiente inválidas:\n${problemas}`);
  }
  return parsed.data;
}

export const env = loadEnv();
