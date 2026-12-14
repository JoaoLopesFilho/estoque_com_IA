import { describe, expect, it } from 'vitest';
import { loadEnv } from '../src/config/env.js';

describe('loadEnv', () => {
  it('aplica valores padrão quando a variável não existe', () => {
    const env = loadEnv({});
    expect(env.PORT).toBe(3000);
    expect(env.LLM_PROVIDER).toBe('anthropic');
    expect(env.AGENT_MAX_ITERATIONS).toBe(6);
  });

  it('recusa provedor de LLM desconhecido', () => {
    expect(() => loadEnv({ LLM_PROVIDER: 'inventado' })).toThrow(/LLM_PROVIDER/);
  });

  it('recusa limite de iterações fora do intervalo', () => {
    expect(() => loadEnv({ AGENT_MAX_ITERATIONS: '50' })).toThrow(/AGENT_MAX_ITERATIONS/);
  });
});
