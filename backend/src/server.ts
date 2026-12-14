import { createApp } from './app.js';
import { env } from './config/env.js';
import { pingDatabase } from './db/pool.js';

const app = createApp({ corsOrigin: env.CORS_ORIGIN, pingDatabase });

app.listen(env.PORT, () => {
  console.log(`API rodando em http://localhost:${env.PORT}`);
});
