import 'reflect-metadata';
import {
  ExecutionContext,
  ForbiddenException,
  StreamableFile,
} from '@nestjs/common';
import { GUARDS_METADATA } from '@nestjs/common/constants.js';
import { Reflector } from '@nestjs/core';
import { describe, expect, it, vi } from 'vitest';
import { JwtAuthGuard } from '../../src/auth/jwt-auth.guard.js';
import { OriginGuard } from '../../src/guards/origin.guard.js';
import { RateLimitGuard } from '../../src/guards/rate-limit.guard.js';
import { RolesGuard } from '../../src/guards/roles.guard.js';
import { ManualsController } from '../../src/manuals/manuals.controller.js';
import type { ManualsService } from '../../src/manuals/manuals.service.js';
import { UserRole } from '../../src/models/user-role.enum.js';

function createRoleContext(
  handlerName: 'downloadUserManual' | 'downloadTechnicalManual',
  role?: UserRole,
): ExecutionContext {
  const request = {
    user: role
      ? { userId: 1, email: `${role}@example.com`, roles: [role] }
      : undefined,
    method: 'GET',
    originalUrl:
      handlerName === 'downloadUserManual'
        ? '/api/v1/manuals/user'
        : '/api/v1/manuals/technical',
  };

  return {
    getHandler: () => ManualsController.prototype[handlerName],
    getClass: () => ManualsController,
    switchToHttp: () => ({ getRequest: () => request }),
  } as unknown as ExecutionContext;
}

describe('ManualsController', () => {
  it('delegates user and technical manual downloads to ManualsService', async () => {
    const fakeUserPdf = new StreamableFile(Buffer.from('%PDF-user'));
    const fakeTechPdf = new StreamableFile(Buffer.from('%PDF-tech'));
    const manualsService = {
      getManualStream: vi.fn((type: 'user' | 'technical') =>
        Promise.resolve(type === 'user' ? fakeUserPdf : fakeTechPdf),
      ),
    } as unknown as ManualsService;

    const controller = new ManualsController(manualsService);

    await expect(controller.downloadUserManual()).resolves.toBe(fakeUserPdf);
    await expect(controller.downloadTechnicalManual()).resolves.toBe(
      fakeTechPdf,
    );
    expect(manualsService.getManualStream).toHaveBeenNthCalledWith(1, 'user');
    expect(manualsService.getManualStream).toHaveBeenNthCalledWith(
      2,
      'technical',
    );
  });

  it('keeps the user manual endpoint public (only rate limited)', () => {
    const guards = Reflect.getMetadata(
      GUARDS_METADATA,
      ManualsController.prototype.downloadUserManual,
    ) as unknown[];

    expect(guards).toEqual([RateLimitGuard]);

    const securityLogService = {
      logRoleMismatch: vi.fn().mockResolvedValue(undefined),
    };
    const rolesGuard = new RolesGuard(
      new Reflector(),
      securityLogService as never,
    );

    expect(
      rolesGuard.canActivate(createRoleContext('downloadUserManual')),
    ).toBe(true);
  });

  it('restricts the technical manual endpoint strictly to administrators', () => {
    const guards = Reflect.getMetadata(
      GUARDS_METADATA,
      ManualsController.prototype.downloadTechnicalManual,
    ) as unknown[];

    expect(guards).toEqual([
      OriginGuard,
      JwtAuthGuard,
      RolesGuard,
      RateLimitGuard,
    ]);

    const securityLogService = {
      logRoleMismatch: vi.fn().mockResolvedValue(undefined),
    };
    const rolesGuard = new RolesGuard(
      new Reflector(),
      securityLogService as never,
    );

    expect(
      rolesGuard.canActivate(
        createRoleContext('downloadTechnicalManual', UserRole.Administrator),
      ),
    ).toBe(true);

    const deniedRoles: UserRole[] = [
      UserRole.Secretary,
      UserRole.Psychologist,
      UserRole.Marketing,
      UserRole.Requester,
      UserRole.Pending,
    ];

    for (const role of deniedRoles) {
      expect(() =>
        rolesGuard.canActivate(
          createRoleContext('downloadTechnicalManual', role),
        ),
      ).toThrow(ForbiddenException);
    }

    expect(securityLogService.logRoleMismatch).toHaveBeenCalledTimes(
      deniedRoles.length,
    );
  });
});
