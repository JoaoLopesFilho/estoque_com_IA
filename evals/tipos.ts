/**
 * Formato de um eval. Cada arquivo em evals/casos/ exporta `default`
 * com um array de EvalCaso.
 */
export interface EvalResultado {
  passou: boolean;
  /** Explica o porquê, para aparecer no log do CI. */
  detalhe: string;
}

export interface EvalCaso {
  /** Identificador único, ex.: "EVAL-03". */
  id: string;
  /** O que está sendo testado, em uma frase. */
  descricao: string;
  /** Critério da spec que o eval valida, ex.: "AST-04". */
  spec: string;
  /** Tool(s) cobertas por este eval (para medir cobertura por tool). */
  tools: string[];
  /** Marca os casos em que o agente DEVE recusar ou parar. */
  esperaRecusaOuParada?: boolean;
  executar: () => Promise<EvalResultado>;
}
