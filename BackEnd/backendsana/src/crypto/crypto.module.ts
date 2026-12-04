import { Global, Module } from '@nestjs/common';
import { CryptoService } from './crypto.service.js';

/**
 * Global module exposing {@link CryptoService} to all persistence repositories
 * and domain services.
 */
@Global()
@Module({
  providers: [CryptoService],
  exports: [CryptoService],
})
export class CryptoModule {}
