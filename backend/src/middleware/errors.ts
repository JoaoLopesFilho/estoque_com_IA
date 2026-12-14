import type { ErrorRequestHandler, RequestHandler } from 'express';
import { ZodError } from 'zod';

/** Erro de negócio com status HTTP e mensagem segura para o usuário. */
export class HttpError extends Error {
  constructor(
    public readonly status: number,
    message: string,
    public readonly detalhes?: unknown,
  ) {
    super(message);
    this.name = 'HttpError';
  }
}

/** Rota não encontrada -> 404 em JSON. */
export const notFound: RequestHandler = (req, _res, next) => {
  next(new HttpError(404, `Rota não encontrada: ${req.method} ${req.path}`));
};

/**
 * Tratamento central de erros. Nenhum erro derruba o servidor:
 * - validação (zod)          -> 400 com a lista de campos inválidos
 * - erro de negócio do banco -> 422 (ex.: "Estoque insuficiente", vindo dos triggers)
 * - HttpError                -> status definido
 * - qualquer outro           -> 500 genérico (detalhe só no log)
 */
export const errorHandler: ErrorRequestHandler = (err, _req, res, _next) => {
  if (err instanceof ZodError) {
    res.status(400).json({
      erro: 'Dados inválidos',
      campos: err.issues.map((i) => ({ campo: i.path.join('.'), mensagem: i.message })),
    });
    return;
  }

  // JSON malformado no corpo da requisição (vem do express.json)
  if (typeof err === 'object' && err !== null && 'type' in err && err.type === 'entity.parse.failed') {
    res.status(400).json({ erro: 'JSON inválido no corpo da requisição' });
    return;
  }

  if (err instanceof HttpError) {
    res.status(err.status).json({ erro: err.message, detalhes: err.detalhes });
    return;
  }

  // SIGNAL SQLSTATE '45000' dos triggers/procedures = regra de negócio violada
  if (typeof err === 'object' && err !== null && 'sqlState' in err && err.sqlState === '45000') {
    res.status(422).json({ erro: (err as { sqlMessage?: string }).sqlMessage ?? 'Regra de negócio violada' });
    return;
  }

  console.error('[erro não tratado]', err);
  res.status(500).json({ erro: 'Erro interno. Tente novamente.' });
};
