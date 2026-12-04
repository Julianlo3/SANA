import {
  Controller,
  Get,
  Header,
  StreamableFile,
  UseGuards,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiForbiddenResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiProduces,
  ApiTooManyRequestsResponse,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { OriginGuard } from '../guards/origin.guard.js';
import { RateLimitGuard } from '../guards/rate-limit.guard.js';
import { RolesGuard } from '../guards/roles.guard.js';
import { RateLimit } from '../middlewares/rate-limit.decorator.js';
import { Roles } from '../middlewares/roles.decorator.js';
import { Section } from '../middlewares/section.decorator.js';
import { UserRole } from '../models/user-role.enum.js';
import { ApiControllerDocs } from '../openapi/api-controller-docs.decorator.js';
import { ManualsService } from './manuals.service.js';

/**
 * Exposes download endpoints for the SANA user manual (public)
 * and technical manual (restricted to administrators).
 */
@Controller('manuals')
@ApiControllerDocs('Manuals')
export class ManualsController {
  constructor(private readonly manualsService: ManualsService) {}

  /**
   * Downloads the SANA user manual PDF. Accessible to any visitor without authentication.
   *
   * @returns A streamable PDF file for the user manual.
   */
  @Get('user')
  @UseGuards(RateLimitGuard)
  @RateLimit({ limit: 60, windowSeconds: 60 })
  @Header('Cache-Control', 'public, max-age=3600')
  @ApiOperation({ summary: 'Download the SANA user manual PDF' })
  @ApiProduces('application/pdf')
  @ApiOkResponse({
    description: 'SANA user manual PDF document.',
    schema: { type: 'string', format: 'binary' },
  })
  @ApiNotFoundResponse({
    description: 'The user manual PDF file is not available.',
  })
  @ApiTooManyRequestsResponse({
    description: 'Too many download requests.',
  })
  downloadUserManual(): Promise<StreamableFile> {
    return this.manualsService.getManualStream('user');
  }

  /**
   * Downloads the SANA technical manual PDF. Restricted to users with the administrator role.
   *
   * @returns A streamable PDF file for the technical manual.
   */
  @Get('technical')
  @Section('Manuals')
  @UseGuards(OriginGuard, JwtAuthGuard, RolesGuard, RateLimitGuard)
  @Roles(UserRole.Administrator)
  @RateLimit({ limit: 30, windowSeconds: 60 })
  @Header('Cache-Control', 'private, no-store')
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Download the SANA technical manual PDF (administrators only)',
  })
  @ApiProduces('application/pdf')
  @ApiOkResponse({
    description: 'SANA technical manual PDF document.',
    schema: { type: 'string', format: 'binary' },
  })
  @ApiUnauthorizedResponse({
    description: 'Authentication token is missing or invalid.',
  })
  @ApiForbiddenResponse({
    description:
      'Request origin is not allowed or the user does not have the administrator role.',
  })
  @ApiNotFoundResponse({
    description: 'The technical manual PDF file is not available.',
  })
  @ApiTooManyRequestsResponse({
    description: 'Too many download requests.',
  })
  downloadTechnicalManual(): Promise<StreamableFile> {
    return this.manualsService.getManualStream('technical');
  }
}
