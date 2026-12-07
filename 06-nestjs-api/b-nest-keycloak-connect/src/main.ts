// Stage 6B: NestJS 11 API protected with nest-keycloak-connect.
import 'reflect-metadata';
import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import { config } from './config';

async function bootstrap() {
  // Add 'verbose' to see the library's decisions: "Using token validation method: ONLINE", ...
  const logLevels = process.env.LOG_VERBOSE ? (['error', 'warn', 'log', 'verbose'] as const) : (['error', 'warn', 'log'] as const);
  const app = await NestFactory.create(AppModule, { logger: [...logLevels] });
  await app.listen(config.port);
  console.log(`Orders API (NestJS + nest-keycloak-connect) on http://localhost:${config.port}`);
  console.log(`Realm ${config.realm}, client ${config.clientId}, token validation ${config.tokenValidation.toUpperCase()}`);
  if (!config.verifyAudience) console.warn('WARNING: audience check is OFF (KC_VERIFY_AUDIENCE=false)');
}
bootstrap();
