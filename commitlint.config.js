/**
 * Regra determinística de Conventional Commits.
 * Roda no hook commit-msg (Husky) e de novo no CI, para os commits do PR.
 *
 * Formato: tipo(escopo opcional): descrição
 * Ex.: feat(agente): adiciona tool listar_lotes_vencendo
 */
export default {
  extends: ['@commitlint/config-conventional'],
  rules: {
    'type-enum': [
      2,
      'always',
      ['feat', 'fix', 'docs', 'test', 'refactor', 'chore', 'ci', 'build', 'perf', 'style', 'revert', 'eval'],
    ],
    'scope-enum': [
      1, // aviso: escopos sugeridos, não obrigatórios
      'always',
      ['backend', 'frontend', 'agente', 'db', 'evals', 'e2e', 'specs', 'docs', 'ci', 'deps'],
    ],
    'subject-case': [0],
    'header-max-length': [2, 'always', 100],
  },
};
