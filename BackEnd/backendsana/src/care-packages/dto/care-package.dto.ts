import { Type } from 'class-transformer';
import {
  IsBoolean,
  IsEnum,
  IsDateString,
  IsInt,
  IsNotEmpty,
  IsOptional,
  IsPositive,
  IsString,
  Max,
  MaxLength,
  Min,
} from 'class-validator';
import { APPOINTMENT_DURATION_MINUTES } from '../../appointments/appointments.constants.js';

/**
 * Query parameters for package availability over a 30-day window.
 */
export class CarePackageAvailabilityQueryDto {
  /** ISO-8601 datetime from which to search. */
  @IsDateString()
  appointmentStart!: string;

  /** Appointment length in minutes; defaults to 40. */
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(480)
  duration?: number = APPOINTMENT_DURATION_MINUTES;

  /** Number of hours after the start time, up to 30 days. */
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(720)
  delayHours!: number;
}

export const MIN_CARE_PACKAGE_SESSIONS = 3;
export const MAX_CARE_PACKAGE_SESSIONS = 12;

export class SuggestCarePackageDto {
  @IsInt()
  @IsPositive()
  assessmentAppointmentId!: number;

  @IsInt()
  @Min(MIN_CARE_PACKAGE_SESSIONS, {
    message: `El paquete debe tener mínimo ${MIN_CARE_PACKAGE_SESSIONS} sesiones`,
  })
  @Max(MAX_CARE_PACKAGE_SESSIONS, {
    message: `El paquete debe tener máximo ${MAX_CARE_PACKAGE_SESSIONS} sesiones`,
  })
  sessionLimit!: number;

  @IsEnum(['alta', 'media', 'baja'] as const)
  priority!: 'alta' | 'media' | 'baja';

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  comment?: string;
}

export class CreateCarePackageDto {
  @IsInt()
  @IsPositive()
  assessmentAppointmentId!: number;

  @IsInt()
  @Min(MIN_CARE_PACKAGE_SESSIONS, {
    message: `El paquete debe tener mínimo ${MIN_CARE_PACKAGE_SESSIONS} sesiones`,
  })
  @Max(MAX_CARE_PACKAGE_SESSIONS, {
    message: `El paquete debe tener máximo ${MAX_CARE_PACKAGE_SESSIONS} sesiones`,
  })
  sessionLimit!: number;

  @IsEnum(['alta', 'media', 'baja'] as const)
  priority!: 'alta' | 'media' | 'baja';

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  comment?: string;
}

export class ApproveCarePackageDto {
  @IsOptional()
  @IsInt()
  @Min(MIN_CARE_PACKAGE_SESSIONS, {
    message: `El paquete debe tener mínimo ${MIN_CARE_PACKAGE_SESSIONS} sesiones`,
  })
  @Max(MAX_CARE_PACKAGE_SESSIONS, {
    message: `El paquete debe tener máximo ${MAX_CARE_PACKAGE_SESSIONS} sesiones`,
  })
  sessionLimit?: number;

  @IsOptional()
  @IsEnum(['alta', 'media', 'baja'] as const)
  priority?: 'alta' | 'media' | 'baja';
}

export class RejectCarePackageDto {
  @IsString()
  @IsNotEmpty({ message: 'El motivo de rechazo es obligatorio' })
  @MaxLength(1000)
  reason!: string;
}

export class SchedulePackageAppointmentDto {
  /**
   * ISO-8601 datetime selected from the treating psychologist's availability.
   * May be omitted to create a pending-confirmation request only when the
   * treating psychologist currently has no available slots.
   */
  @IsOptional()
  @IsDateString(
    {},
    { message: 'appDate debe tener formato de fecha/hora válido (ISO)' },
  )
  appDate?: string;

  /**
   * Allows a secretary to schedule an extraordinary slot agreed directly with the
   * treating psychologist without requiring a published availability block.
   * Ignored for requester calls.
   */
  @IsOptional()
  @IsBoolean()
  allowExtraordinarySlot?: boolean;
}

export class CloseCarePackageDto {
  @IsOptional()
  @IsString()
  @MaxLength(1000)
  reason?: string;
}

/**
 * DTO for a consultant to schedule a new follow-up valuation appointment
 * with the same treating psychologist after completing a care package.
 */
export class ScheduleFollowUpValuationDto {
  /**
   * ISO-8601 datetime selected from the treating psychologist's availability.
   * May be omitted to create a pending-confirmation request only when the
   * treating psychologist currently has no available slots.
   */
  @IsOptional()
  @IsDateString(
    {},
    { message: 'appDate debe tener formato de fecha/hora válido (ISO)' },
  )
  appDate?: string;

  /** Modality of the new valuation appointment (defaults to the previous valuation's modality if omitted). */
  @IsOptional()
  @IsEnum(['presencial', 'virtual'] as const, {
    message: 'La modalidad de la cita debe ser presencial o virtual',
  })
  appType?: 'presencial' | 'virtual';

  /** Optional reason or observation for the new valuation appointment. */
  @IsOptional()
  @IsString()
  @MaxLength(1000)
  appReason?: string;
}

