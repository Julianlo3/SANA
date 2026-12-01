import { Type } from 'class-transformer';
import {
  IsDateString,
  IsInt,
  IsOptional,
  IsString,
  Max,
  Min,
} from 'class-validator';
import { APPOINTMENT_DURATION_MINUTES } from '../../appointments/appointments.constants.js';

/**
 * DTO for querying secretary schedule slots within a 24-hour window.
 */
export class ScheduleAvailabilityQueryDto {
  /** ISO-8601 date and time from which to search for available slots. */
  @IsDateString()
  appointmentStart!: string;

  /** Appointment length in minutes; defaults to 40. */
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(480)
  duration?: number = APPOINTMENT_DURATION_MINUTES;

  /** Number of hours after the start time to include in the search window. */
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(24)
  delayHours!: number;

  /** Optional comma-separated psychologist identifiers to include. */
  @IsOptional()
  @IsString()
  psychologistIds?: string;
}
