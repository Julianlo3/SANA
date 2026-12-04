import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module.js';
import { RateLimitGuard } from '../guards/rate-limit.guard.js';
import { RolesGuard } from '../guards/roles.guard.js';
import { SecurityLogModule } from '../security-logs/security-log.module.js';
import { ManualsController } from './manuals.controller.js';
import { ManualsService } from './manuals.service.js';

/**
 * Registers the manuals download endpoints (public user manual and
 * administrator-only technical manual).
 */
@Module({
  imports: [AuthModule, SecurityLogModule],
  controllers: [ManualsController],
  providers: [ManualsService, RolesGuard, RateLimitGuard],
})
export class ManualsModule {}
