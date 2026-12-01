import { IsBoolean, IsDateString, IsIn, IsInt, IsOptional, IsPositive, IsString, MaxLength } from 'class-validator';

/**
 * DTO for assigning a psychologist and provisional time slot to an appointment request.
 */
export class AssignAppointmentDto {
  @IsInt()
  @IsPositive()
  psyId!: number;

  @IsDateString()
  appDate!: string;

  /** Appointment duration in minutes (defaults to 40). */
  @IsOptional()
  @IsInt()
  @IsPositive()
  appDuration?: number;

  /** Optional modality override (presencial or virtual) when assigning a schedule slot. */
  @IsOptional()
  @IsIn(['presencial', 'virtual'], {
    message: 'La modalidad de la cita debe ser presencial o virtual',
  })
  appType?: 'presencial' | 'virtual';

  @IsOptional()
  @IsString()
  @MaxLength(255)
  reassignmentReason?: string;

  /**
   * Allows the secretary to reserve an extraordinary slot agreed directly with the psychologist
   * without requiring a previously published availability block.
   */
  @IsOptional()
  @IsBoolean()
  allowExtraordinarySlot?: boolean;
}
