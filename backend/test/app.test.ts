import request from 'supertest';
import { describe, expect, it } from 'vitest';
import { createApp } from '../src/app.js';

const appCom = (bancoOk: boolean) =>
  createApp({ corsOrigin: '*', pingDatabase: async () => bancoOk });

describe('GET /api/health', () => {
  it('retorna 200 quando o banco responde', async () => {
    const res = await request(appCom(true)).get('/api/health');
    expect(res.status).toBe(200);
    expect(res.body).toMatchObject({ status: 'ok', banco: 'conectado' });
  });

  it('retorna 503 quando o banco está fora, sem derrubar a API', async () => {
    const res = await request(appCom(false)).get('/api/health');
    expect(res.status).toBe(503);
    expect(res.body).toMatchObject({ status: 'degradado' });
  });
});

describe('tratamento de erros', () => {
  it('responde 404 em JSON para rota inexistente', async () => {
    const res = await request(appCom(true)).get('/api/nao-existe');
    expect(res.status).toBe(404);
    expect(res.body.erro).toContain('Rota não encontrada');
  });

  it('responde 400 para JSON malformado', async () => {
    const res = await request(appCom(true))
      .post('/api/health')
      .set('Content-Type', 'application/json')
      .send('{ invalido');
    expect(res.status).toBe(400);
  });
});
