// Stage 6A: NestJS 12 API protected by our own Keycloak guard (jose).
import 'reflect-metadata';
import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module.js';
import { config } from './config.js';

const app = await NestFactory.create(AppModule, { logger: ['error', 'warn', 'log'] });
await app.listen(config.port);
console.log(`Orders API (NestJS + jose guard) on http://localhost:${config.port}`);
console.log(`Accepting tokens from ${config.issuer} with aud=${config.audience}`);
