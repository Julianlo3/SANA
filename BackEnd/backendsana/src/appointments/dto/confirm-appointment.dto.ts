import { IsBoolean, IsDateString, IsInt, IsOptional, IsPositive } from 'class-validator';

/** 
 * DTO for the secretary to confirm an appointment request.
 * The secretary assigns the psychologist, the definitive date and duration.
 */
export class ConfirmAppointmentDto {
  @IsInt()
  @IsPositive()
  psyId!: number;

  @IsDateString()
  appDate!: string;

  /** Appointment duration in minutes (defaults to 40 for new pending appointments). */
  @IsOptional()
  @IsInt()
  @IsPositive()
  appDuration?: number;

  /**
   * Allows the secretary to confirm an extraordinary slot agreed directly with the psychologist
   * without requiring a previously published availability block.
   */
  @IsOptional()
  @IsBoolean()
  allowExtraordinarySlot?: boolean;
}
